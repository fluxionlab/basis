#!/bin/bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
out=_build/hosts/canvas
mkdir -p "$out"
bash scripts/build-button-root.sh canvas
python3 scripts/canvas-journey.py >_build/hosts/canvas_journey.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts platforms/shared/{basis,editor,canvas,canvas_roundtrip}.c "$out/button_native.a" -lm -o "$out/roundtrip"
"$out/roundtrip" > "$out/roundtrip.txt"
moon test --target native ./src/app/canvas_wbtest.mbt -v > "$out/memory.txt"
diff -u <(grep ^CanvasE "$out/memory.txt") "$out/roundtrip.txt" | cut -c1-160
python3 scripts/check-canvas.py c11 "$out/roundtrip.txt" "$out/memory.txt"
