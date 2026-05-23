#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Rmitting"
BUNDLE_ID="com.local.Rmitting"
MIN_SYSTEM_VERSION="26.0"
APP_VERSION="${RMITTING_VERSION:-0.1.0}"
APP_BUILD="${RMITTING_BUILD:-1}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
APP_ICON_SOURCE="$ROOT_DIR/Resources/AppIcon.icns"
APP_ICON_NAME="AppIcon"

usage() {
  echo "usage: $0 [run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--package|package]" >&2
}

validate_version_values() {
  if [[ ! "$APP_VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "invalid RMITTING_VERSION: $APP_VERSION" >&2
    exit 2
  fi

  if [[ ! "$APP_BUILD" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "invalid RMITTING_BUILD: $APP_BUILD" >&2
    exit 2
  fi
}

case "$MODE" in
  run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--package|package)
    ;;
  *)
    usage
    exit 2
    ;;
esac

validate_version_values

stop_existing_app() {
  while IFS= read -r pid; do
    local args
    args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
    if [[ "$args" == "$APP_BINARY"* ]]; then
      kill "$pid" >/dev/null 2>&1 || true
    fi
  done < <(pgrep -x "$APP_NAME" || true)
}

if [[ "$MODE" != "--package" && "$MODE" != "package" ]]; then
  stop_existing_app
fi

swift_build() {
  if [[ -n "${SWIFT_BUILD_SCRATCH:-}" ]]; then
    swift build --scratch-path "$SWIFT_BUILD_SCRATCH" "$@"
  else
    swift build "$@"
  fi
}

swift_build
BUILD_BINARY="$(swift_build --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

if [[ -f "$APP_ICON_SOURCE" ]]; then
  mkdir -p "$APP_RESOURCES"
  cp "$APP_ICON_SOURCE" "$APP_RESOURCES/$APP_ICON_NAME.icns"
else
  echo "missing app icon: $APP_ICON_SOURCE" >&2
  exit 1
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh-Hans</string>
  <key>CFBundleIconFile</key>
  <string>$APP_ICON_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$APP_BUILD</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>Rmitting 需要读写提醒事项，用于同步待办、备注、优先级和截止时间。</string>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 Rmitting. 保留一切权利。</string>
</dict>
</plist>
PLIST

plutil -lint "$INFO_PLIST" >/dev/null

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE" >/dev/null

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

verify_launched_bundle() {
  local deadline=$((SECONDS + 10))

  while (( SECONDS < deadline )); do
    while IFS= read -r pid; do
      local args
      args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
      if [[ "$args" == "$APP_BINARY"* ]]; then
        return 0
      fi
    done < <(pgrep -x "$APP_NAME" || true)

    sleep 0.5
  done

  echo "$APP_NAME did not launch from $APP_BUNDLE" >&2
  return 1
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    verify_launched_bundle
    ;;
  --package|package)
    ;;
esac
