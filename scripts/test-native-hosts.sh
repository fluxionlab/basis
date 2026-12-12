#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"
hosts="$PWD/_build/hosts"
mkdir -p "$hosts/tmp"
export TMPDIR="$hosts/tmp"
python3 scripts/journey.py > "$hosts/journey.h"
common=(-std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$hosts"
        -fwrapv -fno-strict-aliasing -ffp-contract=off)
strict=(-Wall -Wextra -Werror -Wswitch-enum)
clang "${common[@]}" "${strict[@]}" -fsyntax-only src/button_native/stub.c
for name in counter pairs; do
    root=1
    if [[ $name == pairs ]]; then root=2; fi
    bash scripts/build-button-root.sh "$name"
    out="$hosts/$name"
    clang "${common[@]}" -Wno-unused-value -include src/button_native/abi.h \
        -c "$out/button_native.c" -o "$out/generated.o"
    for unit in basis roundtrip; do
        clang "${common[@]}" "${strict[@]}" -DBASIS_ROOT="$root" \
            -c "platforms/shared/$unit.c" -o "$out/$unit.o"
    done
    python3 scripts/check-button-abi.py "$out"
    clang "${common[@]}" "${strict[@]}" "$out"/{basis.o,roundtrip.o,button_native.a} -lm -o "$out/roundtrip"
    "$out/roundtrip" | tee "$out/roundtrip.txt"
    grep -q "^C11 root=$root .* clean=1$" "$out/roundtrip.txt"
    if [[ $(uname -s) == Darwin ]]; then
        bash scripts/test-ios.sh "$out/button_native.c" "$root"
    fi
done
