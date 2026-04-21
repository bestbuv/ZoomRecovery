#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_PATH="$REPO_ROOT/zoomrecovery"

if [[ ! -f "$APP_PATH" ]]; then
  echo "[!] Could not find zoomrecovery at: $APP_PATH" >&2
  exit 1
fi

HARNESS_ROOT="${HARNESS_ROOT:-/tmp/zoomrecovery-dev-harness}"
MOCKBIN="$HARNESS_ROOT/mockbin"
LOG_PATH="${1:-$HARNESS_ROOT/zoomrecovery_dev_harness.log}"

rm -rf "$HARNESS_ROOT"
mkdir -p "$MOCKBIN"

cat > "$MOCKBIN/uname" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-s" ]]; then
  echo "Darwin"
  exit 0
fi
/usr/bin/uname "$@"
EOF

chmod +x "$MOCKBIN/"*

# Create fixture files/directories that the script should remove.
FIXTURE_DIR="$HOME/Library/Application Support/zoom.us"
FIXTURE_PREF="$HOME/Library/Preferences/us.zoom.xos.plist"
FIXTURE_LOG_DIR="$HOME/Library/Logs/zoom.us"
mkdir -p "$FIXTURE_DIR" "$(dirname "$FIXTURE_PREF")" "$FIXTURE_LOG_DIR"
printf '%s\n' "dummy zoom state" > "$FIXTURE_DIR/state.db"
printf '%s\n' "dummy pref data" > "$FIXTURE_PREF"
printf '%s\n' "dummy log data" > "$FIXTURE_LOG_DIR/zoom.log"

HARNESS_ENV=(env "PATH=$MOCKBIN:$PATH" "USER=${USER}")

set +e
HELP_OUTPUT="$("${HARNESS_ENV[@]}" bash "$APP_PATH" --help 2>&1)"
HELP_STATUS=$?
RUN_OUTPUT="$("${HARNESS_ENV[@]}" bash "$APP_PATH" --yes --no-backup --keep-keychain --no-relaunch 2>&1)"
RUN_STATUS=$?
set -e

SCRIPT_LOG_PATH="$(grep -Eo '/tmp/zoomrecovery-[0-9]{8}-[0-9]{6}\.log' <<<"$RUN_OUTPUT" | head -n 1 || true)"
SCRIPT_LOG_EXISTS=0
if [[ -n "$SCRIPT_LOG_PATH" && -f "$SCRIPT_LOG_PATH" ]]; then
  SCRIPT_LOG_EXISTS=1
fi

FIXTURE_DIR_EXISTS=0
FIXTURE_PREF_EXISTS=0
FIXTURE_LOG_DIR_EXISTS=0
[[ -e "$FIXTURE_DIR" ]] && FIXTURE_DIR_EXISTS=1
[[ -e "$FIXTURE_PREF" ]] && FIXTURE_PREF_EXISTS=1
[[ -e "$FIXTURE_LOG_DIR" ]] && FIXTURE_LOG_DIR_EXISTS=1

mkdir -p "$(dirname "$LOG_PATH")"
cat > "$LOG_PATH" <<EOF
### zoomrecovery --help
EXIT_CODE: $HELP_STATUS
$HELP_OUTPUT

### zoomrecovery (mocked macOS harness)
EXIT_CODE: $RUN_STATUS
$RUN_OUTPUT

SCRIPT_LOG_PATH: ${SCRIPT_LOG_PATH:-<missing>}
SCRIPT_LOG_EXISTS: $SCRIPT_LOG_EXISTS
POST_CLEANUP_EXISTS:
  - $FIXTURE_DIR => $FIXTURE_DIR_EXISTS
  - $FIXTURE_PREF => $FIXTURE_PREF_EXISTS
  - $FIXTURE_LOG_DIR => $FIXTURE_LOG_DIR_EXISTS
EOF

echo "[*] Harness log written to: $LOG_PATH"
echo "[*] Help exit code: $HELP_STATUS"
echo "[*] Run exit code: $RUN_STATUS"
echo "[*] Script log exists: $SCRIPT_LOG_EXISTS"
echo "[*] Fixture exists after run: dir=$FIXTURE_DIR_EXISTS pref=$FIXTURE_PREF_EXISTS log_dir=$FIXTURE_LOG_DIR_EXISTS"

if [[ $HELP_STATUS -ne 0 ]]; then
  echo "[!] Help command failed in harness run" >&2
  exit 1
fi

if [[ $RUN_STATUS -ne 0 ]]; then
  echo "[!] Main command failed in harness run" >&2
  exit 1
fi

if ! grep -Fq "Starting Zoom Recovery for" <<< "$RUN_OUTPUT"; then
  echo "[!] Missing startup marker in run output" >&2
  exit 1
fi

if ! grep -Fq "[ OK ] Done." <<< "$RUN_OUTPUT"; then
  echo "[!] Missing successful completion marker in run output" >&2
  exit 1
fi

if [[ $SCRIPT_LOG_EXISTS -ne 1 ]]; then
  echo "[!] Script did not create its own log file as expected" >&2
  exit 1
fi

if [[ $FIXTURE_DIR_EXISTS -ne 0 || $FIXTURE_PREF_EXISTS -ne 0 || $FIXTURE_LOG_DIR_EXISTS -ne 0 ]]; then
  echo "[!] Expected fixture Zoom paths to be removed" >&2
  exit 1
fi

echo "[✔] Harness validation passed."
