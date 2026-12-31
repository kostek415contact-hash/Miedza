#!/bin/sh
# Puts the llama.cpp server for Android (64-bit ARM) among the native libraries,
# so that the APK holds it. Run before "flutter build apk". Licence: MIT,
# assets/llama/LICENSE.
set -e
BUILD=b11669
SUM=640f870f795b3b2939ed40d1a31ce529ecc4865abfc5d0f5153168bc4b82e5c8
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/llama.tar.gz" \
  "https://github.com/ggml-org/llama.cpp/releases/download/$BUILD/llama-$BUILD-bin-android-arm64.tar.gz"
echo "$SUM  $tmp/llama.tar.gz" | sha256sum -c -
tar -xzf "$tmp/llama.tar.gz" -C "$tmp"
from="$tmp/llama-$BUILD"
to=android/app/src/main/jniLibs/arm64-v8a
rm -rf "$to"
mkdir -p "$to"
# Android unpacks and runs only files named lib*.so
cp "$from/llama-server" "$to/libllama_server.so"
for f in libllama-server-impl libllama-common libmtmd libllama libggml libggml-base; do
  cp "$from/$f.so" "$to/"
done
cp "$from"/libggml-cpu-*.so "$to/"
