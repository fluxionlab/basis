#!/usr/bin/env bash
# Build a single release foreign_library archive (moonbit_init == 1) for the
# active Phase 2 ViewCtx default root (either directly from src/ui_native or by
# injecting a custom isomorphic .mbt root into a disposable build copy without
# modifying any host code or dirtying the working tree).
set -euo pipefail

caller_pwd="$PWD"
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

resolve_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$caller_pwd" "$1" ;;
  esac
}

custom_file=""
custom_fn=""
external_mod=""
entry_pkg=""
entry_fn=""
out="$PWD/_build/hosts/ui_custom"

usage() {
  cat >&2 <<'EOF'
Usage:
  scripts/build-ui-root.sh [--out <dir>]
  scripts/build-ui-root.sh --custom <mbt-file> <fn-name> [--out <dir>]
  scripts/build-ui-root.sh --external-mod <dir> --entry-pkg <pkg> --entry-fn <fn> [--out <dir>]
EOF
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --custom)
      [[ $# -ge 3 && -n "$2" && -n "$3" ]] || usage
      custom_file="$(resolve_path "$2")"
      custom_fn="$3"
      shift 3
      ;;
    --external-mod)
      [[ $# -ge 2 && -n "$2" ]] || usage
      external_mod="$(resolve_path "$2")"
      shift 2
      ;;
    --entry-pkg)
      [[ $# -ge 2 ]] || usage
      entry_pkg="$2"
      shift 2
      ;;
    --entry-fn)
      [[ $# -ge 2 ]] || usage
      entry_fn="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 && -n "$2" ]] || usage
      out="$(resolve_path "$2")"
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

if [[ -n "$custom_file" && ( -n "$external_mod" || -n "$entry_pkg" || -n "$entry_fn" ) ]]; then
  echo "Cannot combine --custom with --external-mod/--entry-pkg/--entry-fn" >&2
  usage
fi

if [[ -n "$external_mod" ]]; then
  if [[ -z "$entry_pkg" || -z "$entry_fn" ]]; then
    echo "--external-mod requires both --entry-pkg <pkg> and --entry-fn <fn>" >&2
    usage
  fi
elif [[ -n "$entry_pkg" || -n "$entry_fn" ]]; then
  echo "--entry-pkg and --entry-fn require --external-mod <dir>" >&2
  usage
fi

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
    ("@headless.", '"fluxionlab/headless"'),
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

if [[ -n "$external_mod" ]]; then
  if [[ ! "$entry_fn" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo "Invalid MoonBit entry function identifier: $entry_fn" >&2
    exit 1
  fi
  if [[ ! -d "$external_mod" || ! -f "$external_mod/moon.mod" ]]; then
    echo "External module directory must exist and contain moon.mod: $external_mod" >&2
    exit 1
  fi

  wrapper_dir="$(mktemp -d "$TMPDIR/ext-wrapper.XXXXXX")"
  cleanup_dir="$wrapper_dir"

  python3 - "$PWD" "$external_mod" "$entry_pkg" "$entry_fn" "$wrapper_dir" <<'PY'
from pathlib import Path
import re
import sys

basis_root = Path(sys.argv[1]).resolve()
ext_dir = Path(sys.argv[2]).resolve()
raw_entry_pkg = sys.argv[3].strip()
entry_fn = sys.argv[4].strip()
wrapper_dir = Path(sys.argv[5]).resolve()

def strip_line_comments(text: str) -> str:
    return "\n".join(re.sub(r"//.*", "", line) for line in text.splitlines())

def read_mod_field(text: str, key: str) -> str | None:
    m = re.search(rf'^\s*{re.escape(key)}\s*=\s*"([^"]+)"', strip_line_comments(text), re.M)
    return m.group(1) if m else None

ext_mod_text = (ext_dir / "moon.mod").read_text(encoding="utf-8")
ext_name = read_mod_field(ext_mod_text, "name")
if not ext_name:
    sys.exit(f"Missing `name = \"...\"` in {ext_dir / 'moon.mod'}")
ext_version = read_mod_field(ext_mod_text, "version") or "0.1.0"
ext_source = read_mod_field(ext_mod_text, "source") or "."

basis_mod_text = (basis_root / "moon.mod").read_text(encoding="utf-8")
basis_name = read_mod_field(basis_mod_text, "name") or "fluxionlab/basis"
basis_version = read_mod_field(basis_mod_text, "version") or "0.1.0"

if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_./-]*", raw_entry_pkg) or ".." in raw_entry_pkg.split("/"):
    sys.exit(f"Invalid --entry-pkg value: {raw_entry_pkg!r}")
if raw_entry_pkg.startswith("/") or raw_entry_pkg.endswith("/"):
    sys.exit(f"Invalid --entry-pkg value: {raw_entry_pkg!r}")

src_root = (ext_dir / ext_source).resolve()
if raw_entry_pkg == ext_name:
    full_entry_pkg = ext_name
    pkg_dir = src_root
elif raw_entry_pkg.startswith(ext_name + "/"):
    full_entry_pkg = raw_entry_pkg
    rel = raw_entry_pkg[len(ext_name) + 1:]
    pkg_dir = (src_root / rel).resolve()
else:
    cand = (src_root / raw_entry_pkg).resolve()
    if (cand / "moon.pkg").is_file() or (cand / "moon.pkg.json").is_file():
        full_entry_pkg = f"{ext_name}/{raw_entry_pkg}"
        pkg_dir = cand
    else:
        sys.exit(
            f"Entry package {raw_entry_pkg!r} not found under module {ext_name!r} "
            f"(checked {cand})"
        )

try:
    pkg_dir.relative_to(ext_dir)
except ValueError:
    sys.exit(f"Entry package path escapes external module root: {pkg_dir}")

if not ((pkg_dir / "moon.pkg").is_file() or (pkg_dir / "moon.pkg.json").is_file()):
    sys.exit(f"Missing moon.pkg in resolved entry package directory: {pkg_dir}")

dep_paths = []
for dep_name in ("delta", "layout", "locus", "headless"):
    dep = (basis_root / ".deps" / dep_name).resolve()
    if not (dep / "moon.mod").is_file():
        sys.exit(f"Missing upstream dependency {dep_name} at {dep}; run bash scripts/ensure-deps.sh")
    dep_paths.append(dep)

extra_members: list[Path] = []
ext_work = ext_dir / "moon.work"
if ext_work.is_file():
    work_text = strip_line_comments(ext_work.read_text(encoding="utf-8"))
    m = re.search(r"members\s*=\s*\[([^\]]*)\]", work_text, re.S)
    if m:
        for item in re.findall(r'"([^"]+)"', m.group(1)):
            resolved = (ext_dir / item).resolve()
            if (resolved / "moon.mod").is_file():
                extra_members.append(resolved)

ordered_members: list[str] = ["."]
seen_paths = {wrapper_dir}
for member in [ext_dir, *extra_members, basis_root, *dep_paths]:
    if member not in seen_paths:
        seen_paths.add(member)
        ordered_members.append(str(member))

def moon_quote(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

wrapper_mod = (
    'name = "basis_bridge/app_entry"\n'
    'version = "0.1.0"\n'
    'source = "src"\n'
    'preferred_target = "native"\n'
    '\n'
    'import {\n'
    f'  {moon_quote(f"{basis_name}@{basis_version}")},\n'
    f'  {moon_quote(f"{ext_name}@{ext_version}")},\n'
    '}\n'
)
(wrapper_dir / "moon.mod").write_text(wrapper_mod, encoding="utf-8")

wrapper_work = (
    "members = [\n"
    + "".join(f"  {moon_quote(m)},\n" for m in ordered_members)
    + "]\n"
)
(wrapper_dir / "moon.work").write_text(wrapper_work, encoding="utf-8")

entry_dir = wrapper_dir / "src" / "entry"
entry_dir.mkdir(parents=True, exist_ok=True)
(entry_dir / "moon.pkg").write_text(
    "import {\n"
    f'  {moon_quote(f"{basis_name}/ui_native")},\n'
    f'  {moon_quote(full_entry_pkg)} @app_entry_pkg,\n'
    "}\n\n"
    'supported_targets = "native"\n\n'
    'pkgtype(kind: "foreign_library")\n',
    encoding="utf-8",
)

entry_mbt = f"""///|
fn init {{
  @ui_native.register_app_root(@app_entry_pkg.{entry_fn})
}}

///|
#export_name("basis_ui_select_root")
pub fn select_root(root_kind : Int32) -> Int32 {{
  @ui_native.select_root(root_kind)
}}

///|
#export_name("basis_ui_mount")
pub fn mount(
  host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
) -> Int32 {{
  @ui_native.mount(
    host_gen, width, height, scale, dark_mode, safe_top, safe_left, safe_bottom,
    safe_right,
  )
}}

///|
#borrow(event)
#export_name("basis_ui_enqueue_event")
pub fn enqueue_event(instance : Int32, event : Bytes, length : Int32) -> Int32 {{
  @ui_native.enqueue_event(instance, event, length)
}}

///|
#export_name("basis_ui_canvas_pointer")
pub fn canvas_pointer(
  instance : Int32,
  host_gen : Int32,
  view_id : Int32,
  pointer_id : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {{
  @ui_native.canvas_pointer(
    instance, host_gen, view_id, pointer_id, kind, x, y,
  )
}}

///|
#export_name("basis_ui_flush")
pub fn flush(instance : Int32) -> Int32 {{
  @ui_native.flush(instance)
}}

///|
#export_name("basis_ui_reconnect_ext")
pub fn reconnect_ext(
  instance : Int32,
  new_host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
  keyboard_inset : Double,
  font_scale : Double,
) -> Int32 {{
  @ui_native.reconnect_ext(
    instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left,
    safe_bottom, safe_right, keyboard_inset, font_scale,
  )
}}

///|
#export_name("basis_ui_reconnect")
pub fn reconnect(
  instance : Int32,
  new_host_gen : Int32,
  width : Double,
  height : Double,
  scale : Double,
  dark_mode : Int32,
  safe_top : Double,
  safe_left : Double,
  safe_bottom : Double,
  safe_right : Double,
) -> Int32 {{
  @ui_native.reconnect(
    instance, new_host_gen, width, height, scale, dark_mode, safe_top, safe_left,
    safe_bottom, safe_right,
  )
}}

///|
#export_name("basis_ui_dispose")
pub fn dispose(instance : Int32) -> Int32 {{
  @ui_native.dispose(instance)
}}

///|
#export_name("basis_ui_stat")
pub fn stat(instance : Int32, field : Int32) -> Int32 {{
  @ui_native.stat(instance, field)
}}
"""
(entry_dir / "entry.mbt").write_text(entry_mbt, encoding="utf-8")
PY

  echo "==> [ui_root] Building single release foreign_library archive via read-only external module wrapper ($entry_pkg::$entry_fn)..."
  (
    cd "$wrapper_dir"
    moon build --target native --release --deny-warn ./src/entry
    artifact="_build/native/release/build/basis_bridge/app_entry/entry/entry"
    for ext in .a .c; do
      if [[ ! -s "${artifact}${ext}" ]]; then
        echo "Missing external wrapper release artifact: ${artifact}${ext}" >&2
        exit 1
      fi
      cp "${artifact}${ext}" "$out/ui_native${ext}"
    done
  )
else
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
fi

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
