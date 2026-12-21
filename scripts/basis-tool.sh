#!/usr/bin/env bash
set -euo pipefail

BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.moon/bin:$PATH"

TOOL_DIR="$BASIS_ROOT/tools/basis_tool"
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
NEED_BUILD=0
if [[ ! -x "$TOOL_BIN" ]]; then
  NEED_BUILD=1
elif [[ -n "$(find "$TOOL_DIR/moon.mod" "$TOOL_DIR/src" -type f -newer "$TOOL_BIN" -print -quit 2>/dev/null || true)" ]]; then
  NEED_BUILD=1
fi

if [[ "$NEED_BUILD" -eq 1 ]]; then
  (
    cd "$TOOL_DIR"
    moon build --target native --release --deny-warn --target-dir "$TARGET_DIR" >&2
  )
fi

exec "$TOOL_BIN" "$@"
