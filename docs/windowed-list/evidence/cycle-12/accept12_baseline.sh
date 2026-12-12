#!/usr/bin/env bash
# Run from the clean clone. Only the small list already existed in d7507e9.
set -euo pipefail
ev=$(cd "$(dirname "$0")" && pwd)
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
for commit in d7507e9 HEAD; do
    work=$(mktemp -d "$PWD/_build/density.XXXXXXXX")
    git archive "$commit" moon.mod moon.work README.mbt.md src | tar -xf - -C "$work"
    ln -s "$PWD/.deps" "$work/.deps"
    cp "$ev/accept12_baseline.mbt" "$work/src/app/accept12_baseline_wbtest.mbt"
    result=0
    (cd "$work" && moon test --target native ./src/app/accept12_baseline_wbtest.mbt -v) || result=$?
    echo "small list $commit exit=$result"
    if [[ $commit == HEAD ]]; then test "$result" = 0; else test "$result" = 2; fi
done
