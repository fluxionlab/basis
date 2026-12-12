#!/usr/bin/env bash
# Run after CI on macOS. Change one observation at a time in real output.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
dir="_build/hosts/editor"
out=$(mktemp -d "$PWD/_build/a1-check.XXXXXX")
trap 'rm -rf "$out"' EXIT
check() {
    local source=$1 original=$2 expression=$3 expected=$4 rc=0
    sed "$expression" "$original" > "$out/mutant.txt"
    ! cmp -s "$original" "$out/mutant.txt"
    python3 scripts/check-adaptive.py "$source" "$out/mutant.txt" > "$out/result" 2>&1 || rc=$?
    test "$rc" = 1
    grep -F "$expected" "$out/result"
}
check ios "$dir/ios.txt" '/^Docked keyboard /s/guide=[0-9.]*/guide=1/' 'keyboard and viewport disagree'
check ios "$dir/ios.txt" '/^XCTest discovered /s/testRegistration/testRemoved/' 'missing XCTest'
check ios "$dir/ios.txt" '/^Adaptive A1 step=5 /s/focus=14/focus=0/' 'unexpected A1 frame'
check ios "$dir/ios.txt" '/^Adaptive A1 step=8 /s/native=.*/native=0,0,0/' 'wrong native work'
check c11 "$dir/roundtrip.txt" '/^Adaptive A1 step=4 /s/base=3/base=4/' 'unexpected A1 frame'
check c11 "$dir/roundtrip.txt" '/^Adaptive A1 step=5 /s/A1/A9/' 'unexpected A1 frame'
check c11 "$dir/roundtrip.txt" '/^Adaptive A1 step=2 /s/calls=0/calls=1/' 'unexpected A1 frame'
check c11 "$dir/roundtrip.txt" '/^Adaptive A1 step=10 /s/work=1,32/work=1,33/' 'unexpected A1 frame'
python3 scripts/check-adaptive.py ios "$dir/ios.txt"
python3 scripts/check-adaptive.py c11 "$dir/roundtrip.txt"
