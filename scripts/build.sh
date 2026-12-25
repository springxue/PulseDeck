#!/usr/bin/env bash
# Build, ad-hoc sign and package PulseDeck without Xcode.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="PulseDeck"
VERSION="1.3.0"
BUILD_DIR="$ROOT/.build"
DIST_DIR="$ROOT/dist"
APP="$DIST_DIR/$APP_NAME.app"
BIN="$BUILD_DIR/bin/$APP_NAME"

log() { printf '  %s\n' "$1"; }

printf '\n▸ PulseDeck %s · build\n' "$VERSION"
mkdir -p "$BUILD_DIR/bin" "$BUILD_DIR/module-cache" "$DIST_DIR"

# The Command Line Tools on some machines contain a newer SDK than the bundled
# compiler can read. Prefer the user's selection, then fall back to compatible
# SDKs already installed on this machine.
SDK="${PULSEDECK_SDK:-}"
if [[ -z "$SDK" ]]; then
  for candidate in \
    /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk \
    /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk \
    "$(xcrun --show-sdk-path 2>/dev/null || true)" \
    /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk; do
    if [[ -n "$candidate" && -f "$candidate/usr/lib/swift/Swift.swiftmodule/arm64e-apple-macos.swiftinterface" ]]; then
      if [[ "$candidate" == */MacOSX27.* || "$candidate" == */MacOSX.sdk ]]; then
        continue
      fi
      SDK="$candidate"
      break
    fi
  done
fi
if [[ -z "$SDK" || ! -d "$SDK" ]]; then
  echo "找不到可用的 macOS SDK；可通过 PULSEDECK_SDK 指定。" >&2
  exit 1
fi
log "SDK: $SDK"

ARCH="$(uname -m)"
TARGET="$ARCH-apple-macos14.0"
log "Target: $TARGET"

SWIFT_FLAGS=(
  -O -whole-module-optimization -swift-version 5 -parse-as-library
  -sdk "$SDK" -target "$TARGET"
  -module-cache-path "$BUILD_DIR/module-cache"
  -framework AppKit -framework SwiftUI -framework Combine -framework IOKit
  -framework SystemConfiguration
)

# Compilation diagnostics go to a log; errors are always shown.
set +e
swiftc "${SWIFT_FLAGS[@]}" "$ROOT"/Sources/*.swift -o "$BIN" >"$BUILD_DIR/compile.log" 2>&1
STATUS=$?
set -e
if [[ $STATUS -ne 0 ]]; then
  grep -v 'MacSec\\|logdir' "$BUILD_DIR/compile.log" >&2 || cat "$BUILD_DIR/compile.log" >&2
  echo "编译失败，详见 $BUILD_DIR/compile.log" >&2
  exit $STATUS
fi
WARNINGS=$(grep -E 'warning:' "$BUILD_DIR/compile.log" | grep -v 'MacSec\|logdir' || true)
if [[ -n "$WARNINGS" ]]; then log "Compiler warnings:"; printf '%s\n' "$WARNINGS"; fi
log "Compiled $(du -h "$BIN" | cut -f1) executable"

# Assemble a proper .app bundle.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signing makes the local bundle launchable on Apple Silicon.
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1
log "Signed ad-hoc: $APP"

if [[ "${1:-}" != "--no-zip" ]]; then
  ZIP="$DIST_DIR/$APP_NAME-$VERSION.zip"
  rm -f "$ZIP"
  (cd "$DIST_DIR" && ditto -c -k --keepParent "$APP_NAME.app" "$ZIP")
  log "Packaged: $ZIP"
fi
printf '✓ Build complete. Launch with: open "%s"\n\n' "$APP"
