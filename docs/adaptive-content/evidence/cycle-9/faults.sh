#!/usr/bin/env bash
# Inject one fault at a time into an isolated copy. The .deps members
# stay read-only and only package-scoped test commands run here.
set -euo pipefail
root="$PWD"
dir=$(mktemp -d "$PWD/_build/s6-faults.XXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/_build/tmp"
export TMPDIR="$dir/_build/tmp"
cp -R moon.mod moon.work README.mbt.md src "$dir/"
ln -s "$root/.deps" "$dir/.deps"
cp docs/adaptive-content/evidence/cycle-9/recapture.mbt.txt "$dir/src/app/race_probe_wbtest.mbt"
python3 scripts/editor-journey.py > "$dir/editor_journey.h"
ulimit -c 0
for trial in wrongInstance current restored; do
    case $trial in
      wrongInstance) sed 's/host->instance != instance/(int32_t)instance == 0/' platforms/shared/basis.c > "$dir/basis.c" ;;
      current) sed '/^int editor_picture(/,/^}/s/host->generation != generation/generation == 0/; /^int editor_picture(/,/^}/s/2, length, generation,/2, length, host->generation,/' platforms/shared/basis.c > "$dir/basis.c" ;;
      restored) cp platforms/shared/basis.c "$dir/" ;;
    esac
    clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$dir" \
        -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
        -DBASIS_ROOT=3 -fsanitize=address,undefined -fno-sanitize-recover=all \
        "$dir/basis.c" platforms/shared/{editor,editor_roundtrip}.c _build/hosts/editor/button_native.a -lm -o "$dir/check"
    rc=0
    "$dir/check" > "$dir/out" 2> "$dir/err" || rc=$?
    echo "$trial exit $rc"
    cat "$dir/err"
    if [[ $trial == restored ]]; then
        test "$rc" == 0
        python3 scripts/check-adaptive.py c11 "$dir/out" | grep '^K3 '
    else
        test "$rc" != 0
        grep -q 'function image_races' "$dir/err"
    fi
done
cd "$dir"
for trial in foreign stale release restored; do
    cp "$root"/src/app/{editor_memory,picture,editor}.mbt src/app/
    case $trial in
      foreign) sed 's/physical_equal(receiver, current.receiver)/physical_equal(receiver, receiver)/' "$root/src/app/editor_memory.mbt" > src/app/editor_memory.mbt ;;
      stale) sed 's/if request == self.pending/if request > 0/' "$root/src/app/picture.mbt" > src/app/picture.mbt ;;
      release) sed 's/window.picture.pending = 0/window.picture.pending = window.picture.pending/' "$root/src/app/editor.mbt" > src/app/editor.mbt ;;
    esac
    rc=0
    moon test --target native src/app/adaptive_wbtest.mbt -f 'A6*' -v > "$dir/out" 2>&1 || rc=$?
    echo "$trial exit $rc"
    if [[ $trial == restored ]]; then
        test "$rc" == 0
        tail -2 "$dir/out"
        for backend in native js wasm-gc; do
            moon test --target "$backend" src/app/race_probe_wbtest.mbt -v
        done
    elif [[ $trial == release ]]; then
        test "$rc" == 0
        # Missed cancellation only shows up in the pending-request count.
        status=0
        (cd "$root" && python3 - "$dir/out" <<'PY'
import sys, runpy
from pathlib import Path
sys.path.insert(0,'scripts')
runpy.run_path('scripts/check-adaptive.py')['check_races']('moon', Path(sys.argv[1]).read_text())
PY
        ) > "$dir/check.log" 2>&1 || status=$?
        test "$status" == 1
        grep 'wrong A6 frame Adaptive A6 step=18' "$dir/check.log"
    else
        test "$rc" != 0
        tail -4 "$dir/out"
        grep -q 'Total tests: 1, passed: 0, failed: 1' "$dir/out"
    fi
done
