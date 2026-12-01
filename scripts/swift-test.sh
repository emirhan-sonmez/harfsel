#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../Packages/HarfselKit"
SWIFT="${SWIFT:-$HOME/.local/swift/usr/bin/swift}"
export XDG_CACHE_HOME="$PWD/.build/xdg-cache"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-module-cache"
export TMPDIR="${TMPDIR:-$PWD/.build/tmp}"
mkdir -p "$XDG_CACHE_HOME" "$CLANG_MODULE_CACHE_PATH" "$TMPDIR"
exec "$SWIFT" test --disable-sandbox \
  --cache-path "$PWD/.build/spm-cache" \
  --config-path "$PWD/.build/spm-config" \
  --security-path "$PWD/.build/spm-security" \
  "$@"
