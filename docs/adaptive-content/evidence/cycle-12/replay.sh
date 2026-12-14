#!/usr/bin/env bash
set -euo pipefail
P=docs/adaptive-content/evidence/cycle-11
D=docs/adaptive-content/evidence/cycle-12
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
mkdir -p "$TMPDIR"
prefix=${1:-after}
run_case() {
    local label=$1 result=0
    shift
    "$@" > "$D/$prefix-$label.txt" 2>&1 || result=$?
    echo "$label exit $result"
    tail -3 "$D/$prefix-$label.txt"
    if [[ $prefix == before ]]; then
        [[ $result != 0 ]]
    else
        [[ $result == 0 ]]
    fi
}
run_case matrix bash "$P/accept11-matrix.sh"
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared platforms/shared/{basis,editor}.c "$P/accept11-focus.c" _build/hosts/article/button_native.a -lm -o _build/accept11-focus
run_case focus _build/accept11-focus
bash "$P/java.sh" > "$D/$prefix-java.txt" 2>&1
run_case jni bash "$P/accept11-jni.sh"
run_case ios bash "$P/accept11-ios.sh"
