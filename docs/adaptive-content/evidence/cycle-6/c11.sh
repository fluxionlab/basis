#!/usr/bin/env bash
# Instrument the C11 host boundary. The linked MoonBit archive is untouched.
set -euo pipefail
export TMPDIR="$PWD/_build/tmp"
dir=$(mktemp -d "$PWD/_build/a4-c11.XXXXXX")
trap 'rm -rf "$dir"' EXIT
python3 scripts/editor-journey.py > "$dir/editor_journey.h"
clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$dir" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
    -DBASIS_ROOT=3 -fsanitize=address,undefined -fno-sanitize-recover=all \
    platforms/shared/{basis,editor,editor_roundtrip}.c _build/hosts/editor/button_native.a -lm -o "$dir/check"
"$dir/check" > "$dir/run"
python3 scripts/check-adaptive.py c11 "$dir/run"
