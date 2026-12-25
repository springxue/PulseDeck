import AppKit
import Foundation

@main
struct PulseDeckMain {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--help") || arguments.contains("-h") {
            CommandLineTool.printHelp()
            return
        }
        if arguments.contains("--version") {
            print("PulseDeck \(CommandLineTool.version)")
            return
        }
        if arguments.contains("--telemetry") {
            exit(CommandLineTool.runTelemetry(arguments: arguments))
        }
        let application = NSApplication.shared
        let delegate = AppDelegate(arguments: arguments)
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
