#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"
out="$PWD/_build/hosts"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"
pkg=src/button_native
artifact="$PWD/_build/native/release/build/fluxionlab/basis/button_native/button_native"
moon build --target native --release --deny-warn "./$pkg"
for file in "$artifact.a" "$artifact.c"; do
    if [[ ! -s $file ]]; then echo "Missing release artifact: $file" >&2; exit 1; fi
done
nm -g "$artifact.a" > "$out/symbols"
for name in moonbit_init $(sed -n 's/^#export_name("\([^"]*\)")/\1/p' "$pkg"/*.mbt); do
    awk -v name="$name" '$2 == "T" && ($3 == name || $3 == "_"name) { print; n++ }
                         END { exit n != 1 }' "$out/symbols"
done
common=(-std=c11 -I"$HOME/.moon/include" -I"$pkg" -Iplatforms/shared -fwrapv -fno-strict-aliasing -ffp-contract=off)
# Compile the actual generated declarations and the ABI header together.
clang "${common[@]}" -Wno-unused-value -include "$pkg/abi.h" -fsyntax-only "$artifact.c"
clang "${common[@]}" -Wall -Wextra -Werror -fsyntax-only "$pkg/stub.c"
clang "${common[@]}" -Wall -Wextra -Werror platforms/shared/{basis,roundtrip}.c "$artifact.a" -lm -o "$out/roundtrip"
"$out/roundtrip" | tee "$out/roundtrip.txt"
grep -q '^C11 .* clean=1$' "$out/roundtrip.txt"
if [[ $(uname -s) == Darwin ]]; then
    bash scripts/test-ios.sh "$artifact.c"
fi
