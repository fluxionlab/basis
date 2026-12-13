#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
fixture=$(mktemp -d "$PWD/_build/field-test.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R scripts src platforms moon.mod moon.work README.mbt.md "$fixture/"
ln -s "$PWD/.deps" "$fixture/.deps"
sed -n '/^expect_failure() {/,/^}/p' scripts/test-host-failures.sh > "$fixture/mutations.sh"
for file in editor editor_window; do
    git show "7c5543b:src/app/$file.mbt" > "$fixture/src/app/$file.mbt"
done
echo "expect_failure 'original article clipping' 2 'A5 focused field fits.*failed:.*FAILED:' moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focused field fits*'" >> "$fixture/mutations.sh"
echo 'cp ../../src/app/{editor,editor_window}.mbt src/app/' >> "$fixture/mutations.sh"
sed -n '/^moon test .*adaptive_wbtest.mbt -v > adaptive.txt/,/^mv focus.original/p' scripts/test-host-failures.sh >> "$fixture/mutations.sh"
echo 'cp src/app/editor_window.mbt original-window.mbt' >> "$fixture/mutations.sh"
sed -n '/^sed .*item.height - item.picture_height/,/^expect_failure .article focus offset via alias/p' scripts/test-host-failures.sh >> "$fixture/mutations.sh"
(cd "$fixture" && bash -eu mutations.sh)
for target in native js wasm-gc; do
    moon test --target "$target" ./src/app/adaptive_wbtest.mbt -v > "_build/field-$target.txt"
    grep 'A5 focus' "_build/field-$target.txt"
    python3 scripts/check-adaptive.py moon "_build/field-$target.txt" | grep -E 'K[1-3] A[1-6] moon passed='
done
