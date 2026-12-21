#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"

c11_only=0
if [[ $# -eq 1 && "$1" == "--c11-only" ]]; then
  c11_only=1
elif [[ $# -ne 0 ]]; then
  echo "Usage: $0 [--c11-only]" >&2
  exit 2
fi

out="$PWD/_build/hosts/ui_native"
mkdir -p "$out/tmp"
if [[ -z "${BASIS_EXTERNAL_TMPDIR:-}" && -n "${TMPDIR:-}" ]]; then
  ext_tmpdir_candidate=$(python3 - "$PWD" "$TMPDIR" <<'PY'
from pathlib import Path
import os
import sys

basis = Path(sys.argv[1]).resolve()
cand = Path(sys.argv[2]).expanduser().resolve()
if (
    cand != basis
    and basis not in cand.parents
    and cand not in basis.parents
    and cand.is_dir()
    and os.access(cand, os.W_OK)
):
    print(cand)
PY
  )
  if [[ -n "$ext_tmpdir_candidate" ]]; then
    export BASIS_EXTERNAL_TMPDIR="$ext_tmpdir_candidate"
  fi
fi
export TMPDIR="$out/tmp"

common=(-std=c11 -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
        -fwrapv -fno-strict-aliasing -ffp-contract=off)
strict=(-Wall -Wextra -Werror -Wswitch-enum)

echo "==> [ui_native] Checking UI public facade invariants..."
python3 scripts/check-ui-facade.py

echo "==> [ui_native] Checking portable ISO C11 stub..."
clang "${common[@]}" "${strict[@]}" -fsyntax-only src/ui_native/stub.c

echo "==> [ui_native] Building foreign_library archive (release, --deny-warn)..."
moon build --target native --release --deny-warn ./src/ui_native
artifact="_build/native/release/build/fluxionlab/basis/ui_native/ui_native"
for ext in .a .c; do
  if [[ ! -s "${artifact}${ext}" ]]; then
    echo "Missing release artifact: ${artifact}${ext}" >&2
    exit 1
  fi
  cp "${artifact}${ext}" "$out/"
done

echo "==> [ui_native] Verifying generated C against src/ui_native/abi.h..."
clang "${common[@]}" -Wno-unused-value -include src/ui_native/abi.h \
  -c "$out/ui_native.c" -o "$out/generated.o"

echo "==> [ui_native] Compiling shared C11 pool, wire codec, canvas, host, and roundtrip..."
for unit in basis_text_pool basis_ui_wire basis_ui_canvas basis_ui_host basis_ui_roundtrip; do
  clang "${common[@]}" "${strict[@]}" \
    -c "platforms/shared/${unit}.c" -o "$out/${unit}.o"
done

echo "==> [ui_native] Checking archive ABI, single moonbit_init, and #borrow boundaries..."
bash scripts/check-ui-abi.sh "$out"

echo "==> [ui_native] Linking and running C11 roundtrip + Q-01 (15-step), Q-02 (18-step), Q-03 (19-step) golden trajectories + 50,000-row scale + 200-round RSS endurance..."
clang "${common[@]}" "${strict[@]}" \
  "$out/basis_text_pool.o" \
  "$out/basis_ui_wire.o" \
  "$out/basis_ui_canvas.o" \
  "$out/basis_ui_host.o" \
  "$out/basis_ui_roundtrip.o" \
  "$out/ui_native.a" \
  -pthread -lm -o "$out/basis_ui_roundtrip"

"$out/basis_ui_roundtrip" \
  --golden-json "$out/c11_golden.json" \
  --list-editor-golden-json "$out/c11_list_editor_golden.json" \
  --nav-canvas-golden-json "$out/c11_nav_canvas_golden.json" | tee "$out/roundtrip.txt"
grep -q "endurance_rounds=200 .*rss_stable=1 asan=0 clean=1" "$out/roundtrip.txt"
python3 scripts/check-ui-golden.py "$out/c11_golden.json" | tee "$out/golden_check.txt"
python3 scripts/check-ui-list-editor-golden.py "$out/c11_list_editor_golden.json" | tee "$out/list_editor_golden_check.txt"
python3 scripts/check-ui-nav-canvas-golden.py "$out/c11_nav_canvas_golden.json" | tee "$out/nav_canvas_golden_check.txt"

echo "==> [ui_native] Compiling and running C11 roundtrip under ASan + UBSan..."
san_flags=(-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -g)
for unit in basis_text_pool basis_ui_wire basis_ui_canvas basis_ui_host basis_ui_roundtrip; do
  clang "${common[@]}" "${strict[@]}" "${san_flags[@]}" \
    -c "platforms/shared/${unit}.c" -o "$out/${unit}.asan.o"
done
clang "${common[@]}" "${strict[@]}" "${san_flags[@]}" \
  "$out/basis_text_pool.asan.o" \
  "$out/basis_ui_wire.asan.o" \
  "$out/basis_ui_canvas.asan.o" \
  "$out/basis_ui_host.asan.o" \
  "$out/basis_ui_roundtrip.asan.o" \
  "$out/ui_native.a" \
  -pthread -lm -o "$out/basis_ui_roundtrip_asan"
ASAN_OPTIONS="detect_leaks=0:halt_on_error=1" UBSAN_OPTIONS="print_stacktrace=1:halt_on_error=1" \
  "$out/basis_ui_roundtrip_asan" | tee "$out/roundtrip_asan.txt"
grep -q "endurance_rounds=200 .*asan=1 clean=1" "$out/roundtrip_asan.txt"

if [[ $c11_only -eq 1 ]]; then
  exit 0
fi

case ${BASIS_ANDROID:-} in
  ""|required) ;;
  *) echo "Unknown BASIS_ANDROID option: ${BASIS_ANDROID}" >&2; exit 1 ;;
esac

echo "==> [ui_native] Checking Android UI JNI boundary and strict C11 bridge..."
python3 scripts/check-ui-jni.py > "$out/lab_fluxion_basis_ui_UiNative.h"
clang "${common[@]}" "${strict[@]}" -I"$out" -Iplatforms/android_ui/check \
  -c platforms/android_ui/bridge_ui.c -o "$out/bridge_ui.o"
python3 scripts/check-ui-jni.py nm "$out/bridge_ui.o"

if [[ ${BASIS_IOS:-} == required && $(uname -s) != Darwin ]]; then
  echo "Required iOS UI job needs macOS (Darwin)" >&2
  exit 1
fi

if [[ $(uname -s) == Darwin ]]; then
  bash scripts/test-ios-ui.sh "$out/ui_native.c" | tee "$out/ios_ui.txt"
fi

if [[ ${BASIS_ANDROID:-} == required ]]; then
  bash scripts/build-android-ui.sh test | tee "$out/android_ui.txt"
else
  echo "Android UI device tests not run locally. Set BASIS_ANDROID=required with SDK, Gradle, JDK and API 35 device."
fi

echo "==> [ui_native] Running out-of-repo external multi-package app end-to-end verification..."
bash scripts/test-external-app.sh | tee "$out/external_app.txt"

echo "==> [ui_native] Running Web live-preview host end-to-end verification..."
bash scripts/test-web-ui.sh | tee "$out/web_ui.txt"
