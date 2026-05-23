#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Rmitting"
PROJECT_PATH="Rmitting.xcodeproj"
SCHEME="Rmitting"
CONFIGURATION="${RMITTING_CONFIGURATION:-Debug}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA_PATH="${RMITTING_DERIVED_DATA:-/tmp/Rmitting-DerivedData}"
APP_BUNDLE="$DERIVED_DATA_PATH/Build/Products/$CONFIGURATION/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

usage() {
  echo "usage: $0 [run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--package|package]" >&2
}

case "$MODE" in
  run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--package|package)
    ;;
  *)
    usage
    exit 2
    ;;
esac

stop_existing_app() {
  local resolved_binary
  resolved_binary="$(realpath "$APP_BINARY" 2>/dev/null || printf '%s' "$APP_BINARY")"

  while IFS= read -r pid; do
    local args
    args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
    if [[ "$args" == "$APP_BINARY"* || "$args" == "$resolved_binary"* || "$args" == *"/$APP_NAME.app/Contents/MacOS/$APP_NAME"* ]]; then
      kill "$pid" >/dev/null 2>&1 || true
    fi
  done < <(pgrep -x "$APP_NAME" || true)
}

ensure_project() {
  if [[ -d "$ROOT_DIR/$PROJECT_PATH" ]]; then
    return 0
  fi

  if command -v xcodegen >/dev/null 2>&1 && [[ -f "$ROOT_DIR/project.yml" ]]; then
    (cd "$ROOT_DIR" && xcodegen generate)
    return 0
  fi

  echo "missing Xcode project: $ROOT_DIR/$PROJECT_PATH" >&2
  exit 1
}

build_app() {
  ensure_project
  xcodebuild \
    -project "$ROOT_DIR/$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    build
}

if [[ "$MODE" != "--package" && "$MODE" != "package" ]]; then
  stop_existing_app
fi

build_app

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

verify_launched_bundle() {
  local deadline=$((SECONDS + 10))

  while (( SECONDS < deadline )); do
    while IFS= read -r pid; do
      local args
      args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
      if [[ "$args" == "$APP_BINARY"* || "$args" == *"/$APP_NAME.app/Contents/MacOS/$APP_NAME"* ]]; then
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
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"com.local.Rmitting\""
    ;;
  --verify|verify)
    open_app
    verify_launched_bundle
    ;;
  --package|package)
    ;;
esac
