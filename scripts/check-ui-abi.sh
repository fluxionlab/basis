#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: scripts/check-ui-abi.sh <out-dir>" >&2
  exit 2
fi

BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$1"
case "$OUT_DIR" in
  /*) ;;
  *) OUT_DIR="$PWD/$OUT_DIR" ;;
esac

TMP_NM_DIR="$(mktemp -d "${TMPDIR:-/tmp}/basis-ui-abi.XXXXXX")"
trap 'rm -rf "$TMP_NM_DIR"' EXIT

nm -g "$OUT_DIR/ui_native.a" > "$TMP_NM_DIR/archive.nm"
nm -g "$OUT_DIR/generated.o" > "$TMP_NM_DIR/generated.nm"
nm -g "$OUT_DIR/basis_ui_host.o" > "$TMP_NM_DIR/host.nm"
nm -g "$OUT_DIR/basis_ui_roundtrip.o" > "$TMP_NM_DIR/roundtrip.nm"

PLATFORM="other"
if [[ "$(uname -s)" == "Darwin" ]]; then
  PLATFORM="darwin"
fi

bash "$BASIS_ROOT/scripts/basis-tool.sh" check-ui-abi \
  "$BASIS_ROOT/src/ui_native" \
  "$PLATFORM" \
  "$TMP_NM_DIR/archive.nm" \
  "$TMP_NM_DIR/generated.nm" \
  "$TMP_NM_DIR/host.nm" \
  "$TMP_NM_DIR/roundtrip.nm"
