#!/usr/bin/env bash
# Mutate copies of live C11 and UIKit output, preserving registrations,
# compiler-resolved type discovery and the full original A1/A2 input.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
hosts=_build/hosts/editor
out=$(mktemp -d "$PWD/_build/a2-check.XXXXXX")
trap 'rm -rf "$out"' EXIT
check() {
    local host=$1 src=$2 pattern=$3 expected=$4 rc=0
    sed "$pattern" "$hosts/$src" > "$out/changed"
    ! cmp -s "$hosts/$src" "$out/changed"
    python3 scripts/check-adaptive.py "$host" "$out/changed" > "$out/result" 2>&1 || rc=$?
    test "$rc" = 1
    grep -F "$expected" "$out/result"
}
check c11 roundtrip.txt '/^Adaptive A2 step=1 /s/split=733/split=732/' 'unexpected A2 frame'
check c11 roundtrip.txt '/^Adaptive A2 step=4 /s/actions=0/actions=1/' 'unexpected A2 frame'
check c11 roundtrip.txt '/^Adaptive A2 step=11 /s/calls=1/calls=2/' 'unexpected A2 frame'
check c11 roundtrip.txt '/^Adaptive A2 step=13 /s/flags=5/flags=1/' 'unexpected A2 frame'
check c11 roundtrip.txt '/^Adaptive A2 clean=/s/rejected=62/rejected=30/' 'incomplete A2'
check c11 roundtrip.txt '/^Adaptive A1 step=5 /s/A1/A9/' 'missing or extra adaptive group'
check ios ios.txt '/^XCTest discovered /s/testDocumentToolbar/testUnknown/' 'missing XCTest'
check ios ios.txt '/^Adaptive A2 step=7 /s/flags=3/flags=1/' 'unexpected A2 frame'
check ios ios.txt '/^Adaptive A2 step=8 /s/flags=1/flags=3/' 'unexpected A2 frame'
check ios ios.txt '/^Adaptive A2 step=12 /s/native=.*/native=0,9999,0/' 'unexpected A2 native work'
check ios ios.txt '/^Adaptive A2 step=15 /s/visible=1,2/visible=2,1/' 'unexpected A2 frame'
check ios ios.txt '/^Adaptive A2 clean=/d' 'incomplete A2'
python3 scripts/check-adaptive.py c11 "$hosts/roundtrip.txt"
python3 scripts/check-adaptive.py ios "$hosts/ios.txt"
