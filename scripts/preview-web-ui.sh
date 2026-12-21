#!/usr/bin/env bash
# Launch or build the Basis Phase 2 Web live-preview host (--target js + POSIX C11
# HTTP/SSE hot-reload server) without python3 or npm dependencies.
set -euo pipefail

caller_pwd="$PWD"
BASIS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.moon/bin:$PATH"

resolve_caller_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$caller_pwd" "$1" ;;
  esac
}

usage() {
  cat >&2 <<'EOF'
Usage:
  scripts/preview-web-ui.sh [options]
  scripts/preview-web-ui.sh --custom <mbt-file> <fn-name> [options]
  scripts/preview-web-ui.sh --external-mod <dir> --entry-pkg <pkg> --entry-fn <fn> [options]

Options:
  --custom <mbt-file> <fn-name>  Preview a single-file custom ViewCtx root
  --external-mod <dir>           Preview an external read-only multi-package MoonBit repo
  --entry-pkg <pkg>              Entry package in external module (requires --external-mod)
  --entry-fn <fn>                Entry pub fn in entry package (requires --external-mod)
  --assets-dir <dir>             Static asset directory mounted at /__assets/ (default: platforms/shared/assets)
  --port <port>                  Listen port on 127.0.0.1 (0 assigns an ephemeral port; default: 8080)
  --watch                        Watch source and asset fingerprints for incremental SSE hot-reload
  --open                         Open the listening preview URL in the default browser
  --build-only                   Compile the --target js bundle and exit without starting HTTP server
  --out <dir>                    Output directory for compiled bundle.js
EOF
  exit 2
}

tool_args=(serve-web --basis-root "$BASIS_ROOT")

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom)
      [[ $# -ge 3 && -n "$2" && -n "$3" ]] || usage
      tool_args+=(--custom "$(resolve_caller_path "$2")" "$3")
      shift 3
      ;;
    --external-mod)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--external-mod "$(resolve_caller_path "$2")")
      shift 2
      ;;
    --entry-pkg)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--entry-pkg "$2")
      shift 2
      ;;
    --entry-fn)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--entry-fn "$2")
      shift 2
      ;;
    --assets-dir)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--assets-dir "$(resolve_caller_path "$2")")
      shift 2
      ;;
    --port)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--port "$2")
      shift 2
      ;;
    --watch)
      tool_args+=(--watch)
      shift
      ;;
    --open)
      tool_args+=(--open)
      shift
      ;;
    --build-only)
      tool_args+=(--build-only)
      shift
      ;;
    --out)
      [[ $# -ge 2 && -n "$2" ]] || usage
      tool_args+=(--out "$(resolve_caller_path "$2")")
      shift 2
      ;;
    -h|--help)
      usage
      ;;
    *)
      usage
      ;;
  esac
done

exec bash "$BASIS_ROOT/scripts/basis-tool.sh" "${tool_args[@]}"
