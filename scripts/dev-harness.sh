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

cat > "$MOCKBIN/sudo" <<'EOF'
#!/usr/bin/env bash
echo "mock sudo: intentional failure for partial mode" >&2
exit 1
EOF

cat > "$MOCKBIN/stat" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "-f" && "$2" == "%Su" && "$3" == "/dev/console" ]]; then
  echo "${USER:-ubuntu}"
  exit 0
fi
if [[ "$1" == "-f" && "$2" == "%Lp" ]]; then
  echo 644
  exit 0
fi
/usr/bin/stat "$@"
EOF

cat > "$MOCKBIN/networksetup" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "-listallhardwareports" ]]; then
  cat <<'OUT'
Hardware Port: Wi-Fi
Device: en0
Ethernet Address: 02:00:00:00:00:00
OUT
  exit 0
fi
if [[ "$1" == "-setdhcp" || "$1" == "-setairportpower" ]]; then
  exit 0
fi
exit 0
EOF

cat > "$MOCKBIN/open" <<'EOF'
#!/usr/bin/env bash
echo "mock open: $*"
exit 0
EOF

cat > "$MOCKBIN/pkill" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

chmod +x "$MOCKBIN/"*

ZOOMDATA="$HOME/Library/Application Support/zoom.us/data"
mkdir -p "$ZOOMDATA"
ENC_FILE="$ZOOMDATA/harness_test.enc.db"
INI_FILE="$ZOOMDATA/viper.ini"
printf '%s\n' "dummy database content" > "$ENC_FILE"
printf '%s\n' "dummy config content" > "$INI_FILE"

HARNESS_ENV=(env "PATH=$MOCKBIN:$PATH" "SUDO_USER=${USER}" "USER=${USER}")

set +e
VERSION_OUTPUT="$("${HARNESS_ENV[@]}" bash "$APP_PATH" --version 2>&1)"
VERSION_STATUS=$?
RUN_OUTPUT="$("${HARNESS_ENV[@]}" bash "$APP_PATH" 2>&1)"
RUN_STATUS=$?
set -e

ENC_SIZE=$(wc -c < "$ENC_FILE")
INI_SIZE=$(wc -c < "$INI_FILE")

mkdir -p "$(dirname "$LOG_PATH")"
cat > "$LOG_PATH" <<EOF
### zoomrecovery --version
EXIT_CODE: $VERSION_STATUS
$VERSION_OUTPUT

### zoomrecovery (mocked macOS harness)
EXIT_CODE: $RUN_STATUS
$RUN_OUTPUT

POST_WIPE_SIZES: harness_test.enc.db=$ENC_SIZE, viper.ini=$INI_SIZE
EOF

echo "[*] Harness log written to: $LOG_PATH"
echo "[*] Version exit code: $VERSION_STATUS"
echo "[*] Run exit code: $RUN_STATUS"
echo "[*] Post wipe sizes: harness_test.enc.db=$ENC_SIZE, viper.ini=$INI_SIZE"

if [[ $VERSION_STATUS -ne 0 ]]; then
  echo "[!] Version command failed in harness run" >&2
  exit 1
fi

if [[ $RUN_STATUS -ne 0 ]]; then
  echo "[!] Main command failed in harness run" >&2
  exit 1
fi

if ! grep -Fq "[✔] Zoom recovery complete." <<< "$RUN_OUTPUT"; then
  echo "[!] Missing completion marker in harness run output" >&2
  exit 1
fi

if [[ $ENC_SIZE -ne 0 || $INI_SIZE -ne 0 ]]; then
  echo "[!] Expected wiped files to be zero bytes" >&2
  exit 1
fi

echo "[✔] Harness validation passed."
