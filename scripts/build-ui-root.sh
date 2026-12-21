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
  bash "$source_dir/scripts/basis-tool.sh" validate-custom-root "$custom_file" "$custom_fn"

  source_dir="$(mktemp -d "$TMPDIR/build.XXXXXX")"
  cleanup_dir="$source_dir"
  cp -R src moon.mod moon.work README.mbt.md "$source_dir/"
  ln -s "$PWD/.deps" "$source_dir/.deps"

  mkdir -p "$source_dir/src/custom_root"
  cp "$custom_file" "$source_dir/src/custom_root/root.mbt"
  bash "$PWD/scripts/basis-tool.sh" gen-custom-root-pkg "$source_dir/src/custom_root/root.mbt" "$source_dir/src/custom_root/moon.pkg"

  bash "$PWD/scripts/basis-tool.sh" patch-custom-root-host "$source_dir/src/ui_native/moon.pkg" "$source_dir/src/ui_native/entry.mbt" "$custom_fn"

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

  bash "$PWD/scripts/basis-tool.sh" gen-external-wrapper "$PWD" "$external_mod" "$entry_pkg" "$entry_fn" "$wrapper_dir"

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
bash scripts/check-ui-abi.sh "$out"

clang "${common[@]}" "${strict[@]}" \
  "$out/basis_text_pool.o" \
  "$out/basis_ui_wire.o" \
  "$out/basis_ui_canvas.o" \
  "$out/basis_ui_host.o" \
  "$out/basis_ui_roundtrip.o" \
  "$out/ui_native.a" \
  -pthread -lm -o "$out/basis_ui_roundtrip"

echo "Built single-archive UI v2 root: out=$out archive=$out/ui_native.a generated=$out/ui_native.c roundtrip=$out/basis_ui_roundtrip moonbit_init=1"
