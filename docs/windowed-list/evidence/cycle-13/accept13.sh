#!/usr/bin/env bash
# After CI, run at the clean checkout root. Use its non-replay application archive.
set -euo pipefail
ev=$(cd "$(dirname "$0")" && pwd)
export TMPDIR="$PWD/_build/tmp"
out=_build/hosts/windowed
work=$(mktemp -d "$PWD/_build/accept13.XXXXXXXX")
probe="$ev/accept13.c"
if [[ ${1:-} == lose-focus ]]; then
    # Model an input transport which drops the composing field's focus bit.
    sed "s/ni={1,2,2,0,2,1,2/ni={1,2,2,0,2,0,2/" "$probe" > "$work/changed.c"
    probe="$work/changed.c"
fi
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native \
    -Iplatforms/shared "$probe" "$out"/{basis.o,editor.o,button_native.a} -lm -o "$work/probe"
ulimit -c 0
"$work/probe"
