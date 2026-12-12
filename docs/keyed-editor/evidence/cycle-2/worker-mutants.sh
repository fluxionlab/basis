set -euo pipefail
root=$PWD
fixture=$(mktemp -d "$PWD/_build/editor-replay.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src platforms moon.mod moon.work README.mbt.md "$fixture/"
ln -s "$PWD/.deps" "$fixture/.deps"
cd "$fixture"
case_check() {
    local code=0
    sed "$2" "$root/src/app/editor.mbt" > src/app/editor.mbt
    moon test ./src/app --target native --filter '*E*' > test.txt 2>&1 || code=$?
    echo "$1 exit=$code"
    if [[ "$code" == 0 ]]; then
        python3 "$root/scripts/check-editor-coverage.py" test.txt > result.txt 2>&1 || code=$?
        grep 'unexpected batch record' result.txt
    else
        grep 'app/editor_batch_wbtest.mbt:.*failed:' test.txt
        grep 'Total tests: .* failed: [1-9]' test.txt
    fi
    test "$code" != 0
}
case_check wrong-owner 's/try_create_child_scope(owner=self.parent)/try_create_child_scope(owner=app.owner)/'
case_check missed-disposal 's/row.owner.dispose()/ignore(row.owner.is_alive())/'
case_check missed-refresh 's/row.input != text/row.input == text/'
case_check missed-patch 's/self.sets += 1/self.sets += 0/'
cp "$root/src/app/editor.mbt" src/app/editor.mbt
moon test ./src/app --target native --filter '*E*' > test.txt 2>&1
grep 'Total tests: 2, passed: 2, failed: 0' test.txt
python3 "$root/scripts/check-editor-coverage.py" test.txt
