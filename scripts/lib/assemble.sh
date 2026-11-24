# Sourced by bundle.sh (and later a release script). Builds the release binary and
# assembles an UNSIGNED build/LaunchLens.app. Caller must cd to the package root first.

APP="build/LaunchLens.app"

assemble_app() {
  local version="$1"
  swift build -c release
  local bin
  bin="$(swift build -c release --show-bin-path)/LaunchLensApp"

  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp "$bin" "$APP/Contents/MacOS/LaunchLens"

  cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>LaunchLens</string>
    <key>CFBundleDisplayName</key><string>LaunchLens</string>
    <key>CFBundleIdentifier</key><string>io.github.kyoangel.launchlens</string>
    <key>CFBundleExecutable</key><string>LaunchLens</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>${version}</string>
    <key>CFBundleShortVersionString</key><string>${version}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
}
