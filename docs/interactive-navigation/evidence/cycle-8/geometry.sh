#!/usr/bin/env bash
# Restrict writes to the disposable clone, using the same N4 checks on both
# the c7 implementation and the new one (including asymmetric insets).
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
out=$(mktemp -d "$PWD/_build/n4-geometry.XXXXXX")
export TMPDIR="$out"
cp -R src moon.mod moon.work README.mbt.md "$out/"
ln -s "$PWD/.deps" "$out/.deps"
for version in before after; do
    if [[ $version == before ]]; then
        git archive d3be052 src/app/{app,navigation,editor_memory}.mbt | tar -xf - -C "$out"
    else
        cp src/app/{app,navigation,editor_memory}.mbt "$out/src/app/"
    fi
    for backend in native js wasm-gc; do
        echo "$version $backend"
        code=0
        (cd "$out" && moon test --target "$backend" ./src/app/navigation_wbtest.mbt -v) > "$out/check.log" 2>&1 || code=$?
        if [[ $version == before ]]; then
            test "$code" != 0
            grep -E 'N4 shared .*375 != 422' "$out/check.log"
            grep -E 'N4 outer .*195 != 215' "$out/check.log"
        else
            test "$code" = 0
            grep -E '^N4 frame cap=1 .*op=-13 .*page=1,1,50,422' "$out/check.log" | cut -d' ' -f1-10
            grep 'N4 outer .* ok' "$out/check.log"
        fi
        grep 'Total tests:' "$out/check.log"
    done
done
