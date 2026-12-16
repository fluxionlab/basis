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
export TMPDIR="$out/tmp"

common=(-std=c11 -I"$HOME/.moon/include" -Isrc/ui_native -Iplatforms/shared
        -fwrapv -fno-strict-aliasing -ffp-contract=off)
strict=(-Wall -Wextra -Werror -Wswitch-enum)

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

echo "==> [ui_native] Compiling shared C11 pool, wire codec, host, and roundtrip..."
for unit in basis_text_pool basis_ui_wire basis_ui_host basis_ui_roundtrip; do
  clang "${common[@]}" "${strict[@]}" \
    -c "platforms/shared/${unit}.c" -o "$out/${unit}.o"
done

echo "==> [ui_native] Checking archive ABI, single moonbit_init, and #borrow boundaries..."
python3 scripts/check-ui-abi.py "$out"

echo "==> [ui_native] Linking and running C11 roundtrip + 15-step golden trajectory..."
clang "${common[@]}" "${strict[@]}" \
  "$out/basis_text_pool.o" \
  "$out/basis_ui_wire.o" \
  "$out/basis_ui_host.o" \
  "$out/basis_ui_roundtrip.o" \
  "$out/ui_native.a" \
  -lm -o "$out/basis_ui_roundtrip"

"$out/basis_ui_roundtrip" --golden-json "$out/c11_golden.json" | tee "$out/roundtrip.txt"
python3 scripts/check-ui-golden.py "$out/c11_golden.json" | tee "$out/golden_check.txt"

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
