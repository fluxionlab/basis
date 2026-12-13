#!/bin/bash
# Run from the repository root after ci.sh. Keep the simulator jobs serial.
set -euo pipefail
export TMPDIR="$PWD/_build/tmp" PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
base="$PWD/docs/embedded-canvas/evidence"
out="$PWD/_build/e4-checks"
mkdir -p "$out"
run() {
    local name
    for name in "$@"; do
        local log="$out/cycle-${name%/*}-${name#*/}.txt"
        local rc=0
        bash "$base/cycle-$name.sh" >"$log" 2>&1 || rc=$?
        echo "cycle-$name.sh exit=$rc"
        if [[ $rc != 0 ]]; then tail -14 "$log" | cut -c1-300; exit "$rc"; fi
    done
}
case "$1" in
    independent)
        run 3/compile-android 7/accept7-preview 6/accept6-chain 7/ordinary 7/negative 6/registrations \
            6/qualify 8/negative 8/paths 8/accept8 9/recovery 9/negative ;;
    native)
        run 9/coverage 7/jni 9/jni 7/negative-jni 6/accept6-android 7/geometry 7/chain 7/negative-native \
            6/ownership 6/negative-android 5/edge 7/accept7-grid 8/archive 7/prior ;;
    simulator) run 7/negative-ios ;;
    *) exit 1 ;;
esac
