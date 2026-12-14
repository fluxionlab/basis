#!/bin/bash
# Against the exact same MoonBit static library as the six-root gate.
set -euo pipefail
ulimit -c 0
out=$PWD/_build/hosts
scratch=$(mktemp -d "$PWD/_build/tmp/caption-c.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cp -R platforms/shared "$scratch/"
h=$scratch/shared/canvas_caption_test.h
compile() {
    clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -I"$scratch/shared" -I"$out" \
        -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
        -DBASIS_ROOT=5 "$scratch"/shared/{basis,editor,canvas,canvas_roundtrip}.c \
        "$out/canvas/button_native.a" -lm -o "$scratch/replay"
}
reject() {
    compile
    python3 - "$scratch/replay" "$1" "$2" <<'PY'
import signal, subprocess, sys
r = subprocess.run(sys.argv[1:2], capture_output=True, text=True)
print(sys.argv[2], 'returncode', r.returncode, r.stderr.strip())
assert r.returncode == -signal.SIGABRT and sys.argv[3] in r.stderr
PY
    cp platforms/shared/{canvas_caption_test.h,canvas.c} "$scratch/shared"
}
sed -i '' 's/line->reading || //' "$h"
reject early 'p.pool[1] == a'
sed -i '' '/static void graph_line.*{/a\
    if (change == -2) return;
' "$h"
reject missing-retirement '!p.pool[2]'
sed -i '' 's/if (b->paragraph) {/if (0) {/' "$h"
reject missing-ink 'p->pixels[i] == ink'
sed -i '' 's/number(p+104) ||//' "$scratch/shared/canvas.c"
reject malformed-decoration '!canvas_decode'
sed -i '' 's/p->candidate = p->pool\[c.paragraph\]/p->candidate = NULL/' "$h"
reject missing-object 'p->candidate->id == b->paragraph'
compile
"$scratch/replay" >"$scratch/log"
cmp "$out/canvas/roundtrip.txt" "$scratch/log"
python3 scripts/check-canvas.py c11 "$scratch/log" "$out/canvas/memory.txt" | grep '^CanvasE4 K1'
