#!/usr/bin/env bash
# After the editor archive has been built, run with exclusive simulator access.
set -euo pipefail
root="$PWD"
prior=docs/adaptive-content/evidence/cycle-7
scratch=$(mktemp -d "$root/_build/c8-comparison.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/$prior" "$scratch/_build/tmp"
ln -s "$root/.deps" "$scratch/.deps"
cp -R moon.mod moon.work README.mbt.md scripts platforms "$scratch/"
cp "$prior"/{accept7-ios.sh,ios-faults.sh} "$scratch/$prior/"
git archive e220f74 src | tar -x -C "$scratch"
(
    cd "$scratch"
    export TMPDIR="$scratch/_build/tmp"
    echo 'e220f74 coordinator with repaired host'
    bash scripts/build-button-root.sh editor replay
    bash "$prior/accept7-ios.sh" > legacy.txt
    cat legacy.txt
    grep -q 'C7 idle=1 calls=0 target=5 shown=0 staged=1 height=40' legacy.txt
    grep -q 'C7 repair=1 again=1 calls=1 target=5 shown=5 staged=0 height=64' legacy.txt
)
echo 'current coordinator, d99ffc5 host'
result=0
C7_OLD=1 bash "$prior/accept7-ios.sh" > "$scratch/reverted.txt" || result=$?
cat "$scratch/reverted.txt"
test "$result" = 65
grep -q 'error: .*testArticleCoalescedClear.*stagedImage' "$scratch/reverted.txt"
grep -q 'testAcceptedImageWithInvalidSource.*passed' "$scratch/reverted.txt"
echo 'restored'
bash "$prior/accept7-ios.sh" > "$scratch/restored.txt"
cat "$scratch/restored.txt"
grep -q 'C7 idle=1 calls=1 target=5 shown=5 staged=0 height=64' "$scratch/restored.txt"
grep -q 'C7 repair=1 again=1 calls=1 target=5 shown=5 staged=0 height=64' "$scratch/restored.txt"
