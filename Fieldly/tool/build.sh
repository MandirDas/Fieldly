#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v flutter >/dev/null; then
  sdk=$(mktemp -d)
  git clone --depth 1 --branch 3.50.0 https://github.com/flutter/flutter.git "$sdk"
  export PATH="$sdk/bin:$PATH"
fi
flutter pub get
dart run sqflite_common_ffi_web:setup
flutter build web --release --no-wasm-dry-run --no-web-resources-cdn
node tool/cache.mjs
