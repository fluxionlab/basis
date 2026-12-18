#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"

ALL_PKGS=()
ISOMORPHIC_PKGS=()
NATIVE_FFI_PKGS=()
while IFS= read -r pkg_file; do
  pkg_dir="$(dirname "$pkg_file")"
  ALL_PKGS+=("$pkg_dir")
  if [[ "$pkg_dir" == ./src/ffi || "$pkg_dir" == ./src/ffi/* || "$pkg_dir" == ./src/*_native || "$pkg_dir" == ./src/*_native/* ]] || grep -Eq 'supported_targets[[:space:]]*=[[:space:]]*"native"|foreign_library' "$pkg_file"; then
    if grep -Eq 'foreign_library' "$pkg_file"; then
      NATIVE_FFI_PKGS+=("$pkg_dir")
    fi
  else
    ISOMORPHIC_PKGS+=("$pkg_dir")
  fi
done < <(find ./src -name "moon.pkg" | sort)

echo "==> [0/7] Ensuring local workspace dependencies (.deps/{delta,layout,locus,headless})..."
bash scripts/ensure-deps.sh "$ROOT_DIR"
export HEADLESS_DIR="$(cd "$ROOT_DIR/.deps/headless" && pwd -P)"

echo "==> [1/7] Checking formatting (moon fmt --check ./src README.mbt.md)..."
moon fmt --check ./src README.mbt.md

echo "==> [2/7] Updating & verifying package interfaces (.mbti)..."
moon info "${ALL_PKGS[@]}"
UNTRACKED_MBTI="$(git ls-files --others --exclude-standard -- 'src/*.mbti' 'src/**/*.mbti')"
if ! git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti' || [[ -n "$UNTRACKED_MBTI" ]]; then
  echo "error: .mbti interface files under src/ are out of date or untracked. Run 'bash scripts/update-mbti.sh' and commit the updated .mbti files." >&2
  if [[ -n "$UNTRACKED_MBTI" ]]; then
    echo "untracked .mbti files:" >&2
    echo "$UNTRACKED_MBTI" >&2
  fi
  exit 1
fi

python3 scripts/check-ui-facade.py
python3 scripts/check-ui-facade.py --self-test-mutations

# Moon ignores a package-external README argument. The root package includes
# the actual README through a relative link so every target runs its examples.
[[ src/README.mbt.md -ef README.mbt.md ]] || { echo "Missing root README test link" >&2; exit 1; }
echo "==> [3/7] Typechecking across targets (moon check --deny-warn)..."
moon check --deny-warn --target native "${ALL_PKGS[@]}"
if [[ ${#ISOMORPHIC_PKGS[@]} -gt 0 ]]; then
  moon check --deny-warn --target js "${ISOMORPHIC_PKGS[@]}"
  moon check --deny-warn --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
fi

python3 scripts/check-editor-writer.py

echo "==> [4/7] Running test suite on native backend (and building foreign_library archives)..."
bash scripts/test-moon.sh --target native "${ALL_PKGS[@]}"
if [[ ${#NATIVE_FFI_PKGS[@]} -gt 0 ]]; then
  moon build --target native "${NATIVE_FFI_PKGS[@]}"
fi

if [[ ${#ISOMORPHIC_PKGS[@]} -gt 0 ]]; then
  echo "==> [5/7] Running isomorphic test suite on js backend..."
  bash scripts/test-moon.sh --target js "${ISOMORPHIC_PKGS[@]}"

  echo "==> [6/7] Running isomorphic test suite on wasm-gc backend..."
  bash scripts/test-moon.sh --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
fi

echo "==> [7/7] Checking native gate dispatch and running required C-ABI & host tests..."
bash scripts/test-native-host-gate.sh
NATIVE_PKG_COUNT=$((${#ALL_PKGS[@]} - ${#ISOMORPHIC_PKGS[@]}))
host_results=$(mktemp "$TMPDIR/host-results.XXXXXX")
trap 'rm -f "$host_results"' EXIT
bash scripts/check-native-hosts.sh "$NATIVE_PKG_COUNT" | tee "$host_results"
python3 scripts/check-article.py "$host_results"
python3 scripts/check-canvas.py report "$host_results"
echo "==> Verifying failure propagation in an isolated fixture..."
bash scripts/test-host-failures.sh

for dep in delta layout locus headless; do
  if [[ -e ".deps/$dep" ]] && git -C ".deps/$dep" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ -n "$(git -C ".deps/$dep" status --porcelain)" ]]; then
      echo "error: upstream .deps/$dep working tree was unexpectedly modified or polluted!" >&2
      git -C ".deps/$dep" status --short >&2
      exit 1
    fi
  fi
done

echo "==> All basis CI gates passed."
