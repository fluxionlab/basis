#!/usr/bin/env bash
# In an independent checkout with bash scripts/ensure-deps.sh already run.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
copy=$(mktemp -d "$PWD/_build/c7-probe.XXXXXX")
trap 'rm -rf "$copy"' EXIT
cp -R src moon.mod moon.work README.mbt.md "$copy/"
ln -s "$PWD/.deps" "$copy/.deps"
cp docs/adaptive-content/evidence/cycle-7/accept7_wbtest.mbt.txt "$copy/src/app/accept7_wbtest.mbt"
cd "$copy"
status=0
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/editor_window_wbtest.mbt -f 'refused sources cannot swallow*' -v
    moon test --target "$target" src/app/adaptive_wbtest.mbt -f 'A5 *' -v
    rc=0
    moon test --target "$target" src/app/accept7_wbtest.mbt -v || rc=$?
    echo "probe exit $rc"
    if [[ $rc != 0 ]]; then status=$rc; fi
done
exit "$status"
