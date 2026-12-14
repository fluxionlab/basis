#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export TMPDIR="$PWD" PATH="$HOME/.moon/bin:$PATH"
moon build --target native --release --deny-warn ./src/app_native
lib=_build/native/release/build/review/probes/app_native/app_native.a
nm -g "$lib" | grep -E ' T _moonbit_init$| T _review_bridge$| U _check_'
clang -std=c11 -O2 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off -I "$HOME/.moon/include" witness.c "$lib" -lm -o _build/check
_build/check
