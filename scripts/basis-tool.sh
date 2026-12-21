#!/usr/bin/env bash
set -euo pipefail

BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.moon/bin:$PATH"

TOOL_DIR="$BASIS_ROOT/tools/basis_tool"
if [[ ! -d "$TOOL_DIR" && -d "$BASIS_ROOT/../../tools/basis_tool" ]]; then
  TOOL_DIR="$(cd "$BASIS_ROOT/../../tools/basis_tool" && pwd)"
fi
if [[ ! -d "$TOOL_DIR" ]]; then
  echo "error: basis_tool directory not found under $BASIS_ROOT/tools/basis_tool" >&2
  exit 1
fi
TARGET_DIR="${BASIS_TOOL_TARGET_DIR:-}"
if [[ -z "$TARGET_DIR" ]]; then
  if mkdir -p "$BASIS_ROOT/_build/basis_tool" 2>/dev/null && [[ -w "$BASIS_ROOT/_build/basis_tool" ]]; then
    TARGET_DIR="$BASIS_ROOT/_build/basis_tool"
  else
    TARGET_DIR="${TMPDIR:-/tmp}/fluxionlab-basis-tool-build"
    mkdir -p "$TARGET_DIR"
  fi
fi

TOOL_BIN="$TARGET_DIR/native/release/build/basis_tool.exe"
STAMP_FILE="$TARGET_DIR/.basis_tool_src.cksum"
CURRENT_STAMP="$(LC_ALL=C cksum "$TOOL_DIR/moon.mod" "$TOOL_DIR"/src/* 2>/dev/null || true)"
NEED_BUILD=0
if [[ ! -x "$TOOL_BIN" || ! -f "$STAMP_FILE" || -z "$CURRENT_STAMP" ]]; then
  NEED_BUILD=1
elif [[ "$(cat "$STAMP_FILE" 2>/dev/null || true)" != "$CURRENT_STAMP" ]]; then
  NEED_BUILD=1
fi

if [[ "$NEED_BUILD" -eq 1 ]]; then
  rm -rf "$TARGET_DIR/native" "$STAMP_FILE"
  (
    cd "$TOOL_DIR"
    moon build --target native --release --deny-warn --target-dir "$TARGET_DIR" >&2
  )
  printf '%s\n' "$CURRENT_STAMP" > "$STAMP_FILE"
fi

exec "$TOOL_BIN" "$@"
