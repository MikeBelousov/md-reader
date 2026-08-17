#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="mdReader"
BUNDLE_ID="com.mihailbelousov.mdreader"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
INFO_PLIST_SOURCE="$ROOT_DIR/Config/Info.plist"
ICON_SOURCE="$ROOT_DIR/mdreader-icon-2d-transparent.png"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

case "$MODE" in
  run|--verify|--debug|--logs)
    ;;
  *)
    echo "Использование: $0 [run|--verify|--debug|--logs]" >&2
    exit 2
    ;;
esac

if [[ "$ROOT_DIR" == "/" || "$APP_BUNDLE" != "$ROOT_DIR/dist/mdReader.app" ]]; then
  echo "Небезопасный путь bundle: $APP_BUNDLE" >&2
  exit 1
fi

for required_file in "$INFO_PLIST_SOURCE" "$ICON_SOURCE"; do
  if [[ ! -f "$required_file" ]]; then
    echo "Не найден обязательный файл: $required_file" >&2
    exit 1
  fi
done

VERIFY_PID=""
STAGING_DIR=""

cleanup() {
  if [[ -n "$VERIFY_PID" ]] && /bin/kill -0 "$VERIFY_PID" >/dev/null 2>&1; then
    /bin/kill "$VERIFY_PID" >/dev/null 2>&1 || true
  fi

  if [[ -n "$STAGING_DIR" && "$STAGING_DIR" == "$DIST_DIR"/.mdReader-staging.* && -d "$STAGING_DIR" ]]; then
    /bin/rm -rf -- "$STAGING_DIR"
  fi
}
trap cleanup EXIT INT TERM

stop_running_app() {
  /usr/bin/pkill -x "$APP_NAME" >/dev/null 2>&1 || true

  local attempt
  for attempt in {1..20}; do
    if ! /usr/bin/pgrep -x "$APP_NAME" >/dev/null 2>&1; then
      return
    fi
    /bin/sleep 0.1
  done

  /usr/bin/pkill -KILL -x "$APP_NAME" >/dev/null 2>&1 || true
}

find_web_resources() {
  local build_bin_path="$1"
  local candidate

  for candidate in \
    "$build_bin_path/${APP_NAME}_${APP_NAME}.bundle/Contents/Resources/Web" \
    "$build_bin_path/${APP_NAME}_${APP_NAME}.bundle/Web" \
    "$build_bin_path/${APP_NAME}_${APP_NAME}.resources/Web" \
    "$ROOT_DIR/Sources/mdReader/Resources/Web"; do
    if [[ -d "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  return 1
}

make_icon() {
  local destination="$1"
  local iconset_dir="$STAGING_DIR/mdReader.iconset"
  local filename
  local size

  /bin/mkdir -p "$iconset_dir"

  while IFS=' ' read -r filename size; do
    /usr/bin/sips -z "$size" "$size" "$ICON_SOURCE" --out "$iconset_dir/$filename" >/dev/null
  done <<'ICON_SIZES'
icon_16x16.png 16
icon_16x16@2x.png 32
icon_32x32.png 32
icon_32x32@2x.png 64
icon_128x128.png 128
icon_128x128@2x.png 256
icon_256x256.png 256
icon_256x256@2x.png 512
icon_512x512.png 512
icon_512x512@2x.png 1024
ICON_SIZES

  /usr/bin/iconutil -c icns "$iconset_dir" -o "$destination"
}

validate_metadata() {
  local plist="$1"
  local actual_bundle_id
  local actual_executable

  /usr/bin/plutil -lint "$plist"
  actual_bundle_id="$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$plist")"
  actual_executable="$(/usr/bin/plutil -extract CFBundleExecutable raw -o - "$plist")"

  if [[ "$actual_bundle_id" != "$BUNDLE_ID" || "$actual_executable" != "$APP_NAME" ]]; then
    echo "Некорректные метаданные bundle в $plist" >&2
    exit 1
  fi
}

launch_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

verify_launch() {
  local attempt
  local process_ids

  launch_app

  for attempt in {1..50}; do
    if process_ids="$(/usr/bin/pgrep -x "$APP_NAME" 2>/dev/null)"; then
      VERIFY_PID="${process_ids%%$'\n'*}"
      break
    fi
    /bin/sleep 0.1
  done

  if [[ -z "$VERIFY_PID" ]]; then
    echo "Проверка запуска не пройдена: процесс $APP_NAME не появился за 5 секунд." >&2
    exit 1
  fi

  for attempt in {1..30}; do
    /bin/sleep 0.1
    if ! /bin/kill -0 "$VERIFY_PID" >/dev/null 2>&1; then
      echo "Проверка запуска не пройдена: $APP_NAME завершился сразу после старта." >&2
      VERIFY_PID=""
      exit 1
    fi
  done

  echo "Проверка запуска пройдена: $APP_NAME (PID $VERIFY_PID)."
  /bin/kill "$VERIFY_PID" >/dev/null 2>&1 || true

  for attempt in {1..20}; do
    if ! /bin/kill -0 "$VERIFY_PID" >/dev/null 2>&1; then
      VERIFY_PID=""
      return
    fi
    /bin/sleep 0.1
  done

  /bin/kill -KILL "$VERIFY_PID" >/dev/null 2>&1 || true
  VERIFY_PID=""
}

stop_running_app

cd "$ROOT_DIR"
swift build --configuration debug --product "$APP_NAME"
BUILD_BIN_PATH="$(swift build --configuration debug --show-bin-path)"
BUILD_EXECUTABLE="$BUILD_BIN_PATH/$APP_NAME"

if [[ ! -x "$BUILD_EXECUTABLE" ]]; then
  echo "SwiftPM не создал исполняемый файл: $BUILD_EXECUTABLE" >&2
  exit 1
fi

if ! WEB_SOURCE="$(find_web_resources "$BUILD_BIN_PATH")"; then
  echo "Не найдены Web-ресурсы ни в bundle SwiftPM, ни в Sources/mdReader/Resources/Web." >&2
  exit 1
fi

/bin/mkdir -p "$DIST_DIR"
STAGING_DIR="$(/usr/bin/mktemp -d "$DIST_DIR/.mdReader-staging.XXXXXX")"
STAGED_APP="$STAGING_DIR/$APP_NAME.app"
STAGED_CONTENTS="$STAGED_APP/Contents"
STAGED_MACOS="$STAGED_CONTENTS/MacOS"
STAGED_RESOURCES="$STAGED_CONTENTS/Resources"

/bin/mkdir -p "$STAGED_MACOS" "$STAGED_RESOURCES"
/bin/cp "$BUILD_EXECUTABLE" "$STAGED_MACOS/$APP_NAME"
/bin/chmod +x "$STAGED_MACOS/$APP_NAME"
/bin/cp "$INFO_PLIST_SOURCE" "$STAGED_CONTENTS/Info.plist"
/usr/bin/ditto "$WEB_SOURCE" "$STAGED_RESOURCES/Web"
make_icon "$STAGED_RESOURCES/mdReader.icns"

validate_metadata "$STAGED_CONTENTS/Info.plist"
/usr/bin/codesign --force --deep --sign - "$STAGED_APP"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$STAGED_APP"

if [[ -e "$APP_BUNDLE" ]]; then
  /bin/rm -rf -- "$APP_BUNDLE"
fi
/bin/mv "$STAGED_APP" "$APP_BUNDLE"
/bin/rm -rf -- "$STAGING_DIR"
STAGING_DIR=""

validate_metadata "$APP_BUNDLE/Contents/Info.plist"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
"$LSREGISTER" -f "$APP_BUNDLE"

case "$MODE" in
  run)
    launch_app
    ;;
  --verify)
    verify_launch
    ;;
  --debug)
    /usr/bin/lldb -- "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
    ;;
  --logs)
    launch_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
esac
