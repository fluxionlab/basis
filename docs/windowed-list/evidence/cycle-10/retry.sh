#!/usr/bin/env bash
# Run the same three retry tests against the old implementation or the checkout.
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/c10-retry.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
if [ "${1:-}" = before ]; then
    for file in app.mbt editor.mbt editor_window.mbt; do
        git show "f0c69d5:src/app/$file" > "$work/src/app/$file"
    done
    # The old implementation has no such map. Skip only the new internal
    # post-cleanup assertions. All observable checks remain the same.
    for file in editor_fixture_wbtest.mbt editor_retry_wbtest.mbt; do
        sed '/departing.is_empty()/d' "src/app/$file" > "$work/src/app/$file"
    done
fi
cd "$work"
result=0
for target in native js wasm-gc; do
    echo "$target"
    moon test ./src/app/editor_retry_wbtest.mbt --target "$target" -v || result=$?
done
exit "$result"
