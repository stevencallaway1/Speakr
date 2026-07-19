#!/bin/bash
# Downloads sherpa-onnx prebuilt libraries and the Kokoro TTS model.
# Everything is fetched over HTTPS from the official k2-fsa GitHub releases.
set -euo pipefail
cd "$(dirname "$0")/.."
VER=1.13.4
MODEL=kokoro-int8-multi-lang-v1_0
mkdir -p Vendor
cd Vendor

if [ ! -d sherpa-onnx ]; then
  echo "Fetching sherpa-onnx v$VER (shared libs, arm64)..."
  curl -fL -o sherpa.tar.bz2 "https://github.com/k2-fsa/sherpa-onnx/releases/download/v$VER/sherpa-onnx-v$VER-osx-arm64-shared.tar.bz2"
  tar xjf sherpa.tar.bz2
  mv "sherpa-onnx-v$VER-osx-arm64-shared" sherpa-onnx
  rm sherpa.tar.bz2
fi

if [ ! -d "$MODEL" ]; then
  echo "Fetching Kokoro model ($MODEL)..."
  curl -fL -o model.tar.bz2 "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$MODEL.tar.bz2"
  tar xjf model.tar.bz2
  rm model.tar.bz2
fi
# The release dylibs carry signatures that fail local page validation on
# arm64; re-sign ad-hoc so dev builds can load them (release builds re-sign
# again inside the app bundle).
codesign --force -s - sherpa-onnx/lib/*.dylib 2>/dev/null || true

echo "Done. Vendor contents:"
ls -la
