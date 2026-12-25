import Foundation
import Darwin
import SystemConfiguration

/// Live throughput of the interface carrying the primary IPv4 route, measured from the
/// kernel's 64-bit interface byte counters. Loopback and tunnel overhead are not added on top.
final class NetworkSampler {
    private struct Counters {
        let interface: String
        let received: UInt64
        let sent: UInt64
    }

    private let store: SCDynamicStore?
    private var previous: Counters?
    private var previousTime: TimeInterval?
    private var smoothedDownload: Double = 0
    private var smoothedUpload: Double = 0
    private var hasMeasuredRate = false
    private var lastInterface = ""
    private var lastCounters: Counters?

    init() {
        store = SCDynamicStoreCreate(nil, "com.pulsedeck.network" as CFString, nil, nil)
    }

    func reset() {
        previous = nil
        previousTime = nil
        smoothedDownload = 0
        smoothedUpload = 0
        hasMeasuredRate = false
        lastInterface = ""
        lastCounters = nil
    }

    func sample() -> NetworkReading {
        guard let current = currentCounters() else {
            previous = nil
            previousTime = nil
            smoothedDownload = 0
            smoothedUpload = 0
            hasMeasuredRate = false
            // Preserve the last interface name and lifetime counters for context while offline.
            lastInterface = lastCounters?.interface ?? lastInterface
            return NetworkReading(
                interfaceName: lastInterface,
                downloadRate: 0,
                uploadRate: 0,
                receivedBytes: lastCounters?.received ?? 0,
                sentBytes: lastCounters?.sent ?? 0
            )
        }

        let now = ProcessInfo.processInfo.systemUptime
        lastInterface = current.interface
        lastCounters = current

        guard let old = previous, let oldTime = previousTime, old.interface == current.interface else {
            // First sample, interface switch, or link reconnected: establish a fresh baseline.
            previous = current
            previousTime = now
            smoothedDownload = 0
            smoothedUpload = 0
            hasMeasuredRate = false
            return NetworkReading(
                interfaceName: current.interface,
                downloadRate: 0,
                uploadRate: 0,
                receivedBytes: current.received,
                sentBytes: current.sent
            )
        }

        let elapsed = now - oldTime
        guard elapsed > 0.05 else {
            return NetworkReading(
                interfaceName: current.interface,
                downloadRate: smoothedDownload,
                uploadRate: smoothedUpload,
                receivedBytes: current.received,
                sentBytes: current.sent
            )
        }
        previous = current
        previousTime = now

        // Counters can reset when an interface reconnects; never report a negative rate.
        let receivedDelta = current.received >= old.received ? current.received - old.received : 0
        let sentDelta = current.sent >= old.sent ? current.sent - old.sent : 0
        let rawDownload = Double(receivedDelta) / elapsed
        let rawUpload = Double(sentDelta) / elapsed
        if hasMeasuredRate {
            smoothedDownload = rawDownload * 0.72 + smoothedDownload * 0.28
            smoothedUpload = rawUpload * 0.72 + smoothedUpload * 0.28
        } else {
            smoothedDownload = rawDownload
            smoothedUpload = rawUpload
            hasMeasuredRate = true
        }

        return NetworkReading(
            interfaceName: current.interface,
            downloadRate: smoothedDownload,
            uploadRate: smoothedUpload,
            receivedBytes: current.received,
            sentBytes: current.sent
        )
    }

    private func currentCounters() -> Counters? {
        guard let interface = primaryInterfaceName() else { return nil }
        return Self.readInterfaceCounters()[interface]
    }

    private func primaryInterfaceName() -> String? {
        let key = "State:/Network/Global/IPv4" as CFString
        guard let store,
              let value = SCDynamicStoreCopyValue(store, key) as? [String: Any],
              let interface = value["PrimaryInterface"] as? String,
              !interface.isEmpty else { return nil }
        return interface
    }

    /// Parses `NET_RT_IFLIST2` routing messages and extracts `if_data64` byte counters by name.
    private static func readInterfaceCounters() -> [String: Counters] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, u_int(mib.count), &buffer, &length, nil, 0) == 0, length > 0 else { return [:] }

        var result: [String: Counters] = [:]
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr2>.size <= length {
                let header = raw.baseAddress!.advanced(by: offset).assumingMemoryBound(to: if_msghdr2.self).pointee
                let messageLength = Int(header.ifm_msglen)
                guard messageLength > 0, offset + messageLength <= length else { break }
                defer { offset += messageLength }
                guard header.ifm_type == RTM_IFINFO2 else { continue }

                var nameBuffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard if_indextoname(UInt32(header.ifm_index), &nameBuffer) != nil else { continue }
                let name = String(cString: nameBuffer)
                let data = header.ifm_data
                result[name] = Counters(interface: name, received: data.ifi_ibytes, sent: data.ifi_obytes)
            }
        }
        return result
    }
}
