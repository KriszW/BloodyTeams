#!/usr/bin/env bash
# Downloads, SHA-256 verifies, and installs the pinned Blood toolchain for CI and local dev.
# Usage: scripts/install-toolchain.sh [linux-x86_64|linux-arm64|macos-arm64|windows-x86_64] [--dest DIR]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/toolchain.sh
source "$ROOT/scripts/toolchain.sh"

ARCH=""
DEST_ROOT="$ROOT"

while [ $# -gt 0 ]; do
  case "$1" in
    linux-x86_64|linux-arm64|macos-arm64|windows-x86_64)
      ARCH="$1"
      shift
      ;;
    --dest)
      [ $# -ge 2 ] || { echo "install-toolchain.sh: --dest requires a directory" >&2; exit 2; }
      DEST_ROOT="$2"
      shift 2
      ;;
    *)
      echo "usage: scripts/install-toolchain.sh [linux-x86_64|linux-arm64|macos-arm64|windows-x86_64] [--dest DIR]" >&2
      exit 2
      ;;
  esac
done

if [ -z "$ARCH" ]; then
  case "$(uname -s)/$(uname -m)" in
    Darwin/arm64) ARCH="macos-arm64" ;;
    Linux/x86_64) ARCH="linux-x86_64" ;;
    Linux/aarch64|Linux/arm64) ARCH="linux-arm64" ;;
    MINGW*/x86_64|MSYS*/x86_64|CYGWIN*/x86_64) ARCH="windows-x86_64" ;;
    *)
      echo "install-toolchain.sh: unsupported host $(uname -s)/$(uname -m)" >&2
      exit 2
      ;;
  esac
fi

case "$ARCH" in
  linux-x86_64)
    EXPECTED_SHA="$BLOOD_SHA256_LINUX_X86_64"
    ARCHIVE="blood-$BLOOD_VERSION-$ARCH.tar.gz"
    ;;
  linux-arm64)
    EXPECTED_SHA="$BLOOD_SHA256_LINUX_ARM64"
    ARCHIVE="blood-$BLOOD_VERSION-$ARCH.tar.gz"
    ;;
  macos-arm64)
    EXPECTED_SHA="$BLOOD_SHA256_MACOS_ARM64"
    ARCHIVE="blood-$BLOOD_VERSION-$ARCH.tar.gz"
    ;;
  windows-x86_64)
    EXPECTED_SHA="$BLOOD_SHA256_WINDOWS_X86_64"
    ARCHIVE="blood-$BLOOD_VERSION-$ARCH.zip"
    ;;
esac

TC_DIR="$DEST_ROOT/.toolchain/$BLOOD_VERSION"
if [ "$ARCH" = "windows-x86_64" ] && [ -f "$TC_DIR/bin/blood.exe" ]; then
  echo "Blood $BLOOD_VERSION already installed at $TC_DIR"
  exit 0
elif [ "$ARCH" != "windows-x86_64" ] && [ -x "$TC_DIR/blood" ]; then
  echo "Blood $BLOOD_VERSION already installed at $TC_DIR"
  exit 0
fi

URL="https://github.com/$BLOOD_REPO/releases/download/v$BLOOD_VERSION/$ARCHIVE"
TMP_BASE="${RUNNER_TEMP:-${TMPDIR:-${TEMP:-/tmp}}}"
mkdir -p "$TMP_BASE" "$DEST_ROOT/.toolchain"
TMP_DIR="$(mktemp -d "$TMP_BASE/bloodyteams-tc.XXXXXX")"
STAGE="$(mktemp -d "$DEST_ROOT/.toolchain/.stage.XXXXXX")"
cleanup() {
  chmod -R u+w "$STAGE" 2>/dev/null || true
  rm -rf "$TMP_DIR" "$STAGE"
}
trap cleanup EXIT

ARCHIVE_PATH="$TMP_DIR/$ARCHIVE"
echo "Downloading $URL..."
curl -fsSL --retry 3 --retry-delay 2 "$URL" -o "$ARCHIVE_PATH"

if [ "$(uname -s)" = "Darwin" ]; then
  printf '%s  %s\n' "$EXPECTED_SHA" "$ARCHIVE_PATH" | shasum -a 256 -c -
else
  printf '%s  %s\n' "$EXPECTED_SHA" "$ARCHIVE_PATH" | sha256sum -c -
fi

mkdir -p "$STAGE/current"
if [ "$ARCH" = "windows-x86_64" ]; then
  if command -v unzip >/dev/null 2>&1; then
    unzip -qo "$ARCHIVE_PATH" -d "$STAGE/current"
  else
    # Git Bash's own tar can't read zip files and takes "D:" for a host name. Windows' tar does neither.
    "$(cygpath -u "${SYSTEMROOT:-C:\\Windows}")/System32/tar.exe" -xf "$(cygpath -w "$ARCHIVE_PATH")" -C "$(cygpath -w "$STAGE/current")"
  fi
  [ -f "$STAGE/current/bin/blood.exe" ] || { echo "Expected bin/blood.exe in $ARCHIVE" >&2; exit 1; }
else
  tar -xzf "$ARCHIVE_PATH" -C "$STAGE/current"
  chmod +x "$STAGE/current/blood"
fi

if [ -e "$TC_DIR" ]; then
  chmod -R u+w "$TC_DIR" 2>/dev/null || true
  rm -rf "$TC_DIR"
fi
mv "$STAGE/current" "$TC_DIR"
echo "Installed Blood $BLOOD_VERSION into $TC_DIR"
