#!/usr/bin/env bash
# Build a single release foreign_library archive (moonbit_init == 1) for the
# active Phase 2 ViewCtx default root (either directly from src/ui_native or by
# injecting a custom isomorphic .mbt root into a disposable build copy without
# modifying any host code or dirtying the working tree).
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

custom_file=""
custom_fn=""
out="$PWD/_build/hosts/ui_custom"

usage() {
  cat >&2 <<'EOF'
Usage:
  scripts/build-ui-root.sh [--out <dir>]
  scripts/build-ui-root.sh --custom <mbt-file> <fn-name> [--out <dir>]
EOF
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom)
      [[ $# -ge 3 ]] || usage
      custom_file="$2"
      custom_fn="$3"
      shift 3
      ;;
    --out)
      [[ $# -ge 2 ]] || usage
      out="$2"
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

case "$out" in
  /*) ;;
  *) out="$PWD/$out" ;;
esac

mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"

source_dir="$PWD"
cleanup_dir=""
cleanup() {
  if [[ -n "$cleanup_dir" && -d "$cleanup_dir" ]]; then
    rm -rf "$cleanup_dir"
  fi
}
trap cleanup EXIT

if [[ -n "$custom_file" ]]; then
  [[ -s "$custom_file" ]] || { echo "Missing custom root source: $custom_file" >&2; exit 1; }
  if [[ ! "$custom_fn" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "Invalid MoonBit function identifier: $custom_fn" >&2
    exit 1
  fi
  python3 - "$custom_file" "$custom_fn" <<'PY'
from pathlib import Path
import re, sys

src = Path(sys.argv[1]).read_text(encoding="utf-8")
fn_name = sys.argv[2]

def strip_comments_and_strings(line: str) -> str:
    """Strip // comments, #| multiline strings, char literals, and string bodies
    while preserving code inside MoonBit \\{...} string interpolations."""
    if line.lstrip().startswith("#|"):
        return ""
    out: list[str] = []
    # Stack entries: ("code", brace_depth) or ("str", 0)
    stack: list[list] = [["code", 0]]
    i = 0
    n = len(line)
    while i < n:
        mode = stack[-1][0]
        ch = line[i]
        if mode == "str":
            if ch == "\\":
                if i + 1 < n and line[i + 1] == "{":
                    out.append(" ")
                    stack.append(["code", 1])
                    i += 2
                    continue
                i += 2
                continue
            if ch == '"':
                out.append('""')
                stack.pop()
                i += 1
                continue
            i += 1
            continue
        # mode == "code"
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            break
        if ch == '"':
            stack.append(["str", 0])
            i += 1
            continue
        if ch == "'":
            out.append("''")
            i += 1
            escaped = False
            while i < n:
                c = line[i]
                if escaped:
                    escaped = False
                elif c == "\\":
                    escaped = True
                elif c == "'":
                    i += 1
                    break
                i += 1
            continue
        if ch == "{" and len(stack) > 1:
            stack[-1][1] += 1
            out.append(ch)
            i += 1
            continue
        if ch == "}" and len(stack) > 1:
            stack[-1][1] -= 1
            if stack[-1][1] == 0:
                out.append(" ")
                stack.pop()
            else:
                out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)

ignore_lines = [
    i for i, raw in enumerate(src.splitlines(), 1)
    if "ignore(" in strip_comments_and_strings(raw)
]
if ignore_lines:
    sys.exit(f"Custom business root {sys.argv[1]} must have 0 non-comment ignore(: found on lines {ignore_lines}")
cleaned_src = "\n".join(strip_comments_and_strings(line) for line in src.splitlines())
if not re.search(rf"^\s*pub\s+fn\s+{re.escape(fn_name)}\s*\(", cleaned_src, re.M):
    sys.exit(f"Custom business root {sys.argv[1]} does not define `pub fn {fn_name}(...)`")
PY

  source_dir="$(mktemp -d "$TMPDIR/build.XXXXXX")"
  cleanup_dir="$source_dir"
  cp -R src moon.mod moon.work README.mbt.md "$source_dir/"
  ln -s "$PWD/.deps" "$source_dir/.deps"

  mkdir -p "$source_dir/src/custom_root"
  cp "$custom_file" "$source_dir/src/custom_root/root.mbt"
  python3 - "$source_dir/src/custom_root/root.mbt" "$source_dir/src/custom_root/moon.pkg" <<'PY'
from pathlib import Path
import re, sys

def strip_comments_and_strings(line: str) -> str:
    if line.lstrip().startswith("#|"):
        return ""
    out: list[str] = []
    stack: list[list] = [["code", 0]]
    i = 0
    n = len(line)
    while i < n:
        mode = stack[-1][0]
        ch = line[i]
        if mode == "str":
            if ch == "\\":
                if i + 1 < n and line[i + 1] == "{":
                    out.append(" ")
                    stack.append(["code", 1])
                    i += 2
                    continue
                i += 2
                continue
            if ch == '"':
                out.append('""')
                stack.pop()
                i += 1
                continue
            i += 1
            continue
        if ch == "/" and i + 1 < n and line[i + 1] == "/":
            break
        if ch == '"':
            stack.append(["str", 0])
            i += 1
            continue
        if ch == "'":
            out.append("''")
            i += 1
            escaped = False
            while i < n:
                c = line[i]
                if escaped:
                    escaped = False
                elif c == "\\":
                    escaped = True
                elif c == "'":
                    i += 1
                    break
                i += 1
            continue
        if ch == "{" and len(stack) > 1:
            stack[-1][1] += 1
            out.append(ch)
            i += 1
            continue
        if ch == "}" and len(stack) > 1:
            stack[-1][1] -= 1
            if stack[-1][1] == 0:
                out.append(" ")
                stack.pop()
            else:
                out.append(ch)
            i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)

raw_src = Path(sys.argv[1]).read_text(encoding="utf-8")
cleaned_src = "\n".join(strip_comments_and_strings(line) for line in raw_src.splitlines())
imports = ['"fluxionlab/basis/ui"']
optional_pkgs = [
    ("@ui_wire.", '"fluxionlab/basis/ui_wire"'),
    ("@delta.", '"fluxionlab/delta"'),
    ("@core.", '"fluxionlab/delta/core"'),
    ("@list.", '"fluxionlab/delta/list"'),
    ("@layout.", '"fluxionlab/layout"'),
    ("@style.", '"fluxionlab/layout/style"'),
    ("@text.", '"fluxionlab/layout/text"'),
    ("@geom.", '"fluxionlab/layout/geom"'),
    ("@locus.", '"fluxionlab/locus"'),
    ("@scene.", '"fluxionlab/locus/scene"'),
    ("@input.", '"fluxionlab/locus/input"'),
    ("@math.", '"fluxionlab/locus/math"'),
]
for prefix, pkg in optional_pkgs:
    if re.search(r"(?<![A-Za-z0-9_])" + re.escape(prefix), cleaned_src):
        imports.append(pkg)
body = "import {\n" + "".join(f"  {pkg},\n" for pkg in sorted(set(imports))) + "}\n"
Path(sys.argv[2]).write_text(body, encoding="utf-8")
PY

  python3 - "$source_dir/src/ui_native/moon.pkg" "$source_dir/src/ui_native/entry.mbt" "$custom_fn" <<'PY'
from pathlib import Path
import sys

pkg_path = Path(sys.argv[1])
entry_path = Path(sys.argv[2])
fn_name = sys.argv[3]

pkg_text = pkg_path.read_text(encoding="utf-8")
if '"fluxionlab/basis/custom_root"' not in pkg_text:
    updated_pkg = pkg_text.replace(
        '"fluxionlab/basis/ui",',
        '"fluxionlab/basis/custom_root",\n  "fluxionlab/basis/ui",',
        1,
    )
    if updated_pkg == pkg_text:
        sys.exit("Failed to inject fluxionlab/basis/custom_root into src/ui_native/moon.pkg")
    pkg_path.write_text(updated_pkg, encoding="utf-8")

entry_text = entry_path.read_text(encoding="utf-8")
needle = "Ref(@ui_demos.showcase_card_root)"
if needle not in entry_text:
    sys.exit("Expected default root anchor `Ref(@ui_demos.showcase_card_root)` in src/ui_native/entry.mbt")
entry_path.write_text(
    entry_text.replace(needle, f"Ref(@custom_root.{fn_name})", 1),
    encoding="utf-8",
)
PY

  echo "==> [ui_root] Typechecking custom root across native, js, wasm-gc (--deny-warn)..."
  (
    cd "$source_dir"
    for target in native js wasm-gc; do
      moon check --deny-warn --target "$target" ./src/custom_root
    done
  )
fi

echo "==> [ui_root] Building single release foreign_library archive (src/ui_native)..."
(
  cd "$source_dir"
  moon build --target native --release --deny-warn ./src/ui_native
  artifact="_build/native/release/build/fluxionlab/basis/ui_native/ui_native"
  for ext in .a .c; do
    if [[ ! -s "${artifact}${ext}" ]]; then
      echo "Missing release artifact: ${artifact}${ext}" >&2
      exit 1
    fi
    cp "${artifact}${ext}" "$out/"
  done
)

common=(-std=c11 -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
        -fwrapv -fno-strict-aliasing -ffp-contract=off)
strict=(-Wall -Wextra -Werror -Wswitch-enum)

echo "==> [ui_root] Compiling generated C and shared C11 verifier..."
clang "${common[@]}" -Wno-unused-value -include src/ui_native/abi.h \
  -c "$out/ui_native.c" -o "$out/generated.o"
for unit in basis_text_pool basis_ui_wire basis_ui_canvas basis_ui_host basis_ui_roundtrip; do
  clang "${common[@]}" "${strict[@]}" \
    -c "platforms/shared/${unit}.c" -o "$out/${unit}.o"
done

echo "==> [ui_root] Verifying single moonbit_init and #borrow ABI boundaries..."
python3 scripts/check-ui-abi.py "$out"

clang "${common[@]}" "${strict[@]}" \
  "$out/basis_text_pool.o" \
  "$out/basis_ui_wire.o" \
  "$out/basis_ui_canvas.o" \
  "$out/basis_ui_host.o" \
  "$out/basis_ui_roundtrip.o" \
  "$out/ui_native.a" \
  -pthread -lm -o "$out/basis_ui_roundtrip"

echo "Built single-archive UI v2 root: out=$out archive=$out/ui_native.a generated=$out/ui_native.c roundtrip=$out/basis_ui_roundtrip moonbit_init=1"
