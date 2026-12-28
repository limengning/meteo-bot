#!/usr/bin/env bash
# Builds the bundled word engine (PyInstaller onedir of server/engine.py).
# Run on each target OS (CI matrix: windows, macos, linux). Requires Python >=3.10.
# Output: the repo's resources/office-engine/<platform>/word-engine/ when this plugin lives in an
# AICloud checkout (bundled layout), else the plugin's own server/engine/<platform>/ (standalone dev).
set -euo pipefail
cd "$(dirname "$0")/../.."   # plugin root

ROOT="$(pwd)"
PLATFORM="${1:-auto}"
case "$PLATFORM" in
  auto) case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*|Windows_NT) PLATFORM=win ;; Darwin) PLATFORM=mac ;; *) PLATFORM=linux ;; esac ;;
esac

if [ -d "$ROOT/../../../plugins/launch" ]; then
  DIST="$(cd "$ROOT/../../.." && pwd)/office-engine/$PLATFORM"
else
  DIST="$ROOT/server/engine/$PLATFORM"
fi
BUILD="${TMPDIR:-${TEMP:-/tmp}}/orca-word-engine-build"
VENV="$BUILD/venv"

if [ ! -x "$VENV/Scripts/python.exe" ] && [ ! -x "$VENV/bin/python" ]; then
  python -m venv "$VENV"
fi
if [ -x "$VENV/Scripts/python.exe" ]; then PY="$VENV/Scripts/python.exe"; else PY="$VENV/bin/python"; fi

"$PY" -m pip install --quiet --disable-pip-version-check \
  -i "${PIP_INDEX_URL:-https://mirrors.aliyun.com/pypi/simple/}" \
  python-docx pyinstaller
"$PY" -m PyInstaller --noconfirm --clean \
  --distpath "$DIST" \
  --workpath "$BUILD/work" \
  "$ROOT/server/engine-build/word-engine.spec"

echo "engine built: $DIST/word-engine/"
