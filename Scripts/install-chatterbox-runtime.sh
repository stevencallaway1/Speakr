#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SUPPORT_DIR="$HOME/Library/Application Support/Speakr/Chatterbox"
VENV_DIR="$SUPPORT_DIR/.venv"
PYTHON_BIN="${PYTHON_BIN:-$(command -v python3.11 || true)}"

if [[ -z "$PYTHON_BIN" ]]; then
  cat >&2 <<EOF
Python 3.11 is required for the Chatterbox runtime.

Install it first:
  brew install python@3.11

Then run this again:
  Scripts/install-chatterbox-runtime.sh
EOF
  exit 1
fi

PYTHON_VERSION="$("$PYTHON_BIN" -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
if [[ "$PYTHON_VERSION" != "3.11" ]]; then
  echo "Expected Python 3.11, found Python $PYTHON_VERSION at $PYTHON_BIN" >&2
  exit 1
fi

mkdir -p "$SUPPORT_DIR"

if [[ ! -x "$VENV_DIR/bin/python" ]]; then
  "$PYTHON_BIN" -m venv "$VENV_DIR"
fi

"$VENV_DIR/bin/python" -m pip install --upgrade pip
"$VENV_DIR/bin/python" -m pip install chatterbox-tts

cat <<EOF
Chatterbox runtime installed.

Next:
1. Save a permitted 5-10 second WAV voice reference here:
   $SUPPORT_DIR/reference.wav
2. Reopen /Applications/Speakr.app
3. Choose "Chatterbox Turbo — Premium Local" in Speakr Settings.

Tip: Use only a voice you own or have permission to clone.
EOF
