#!/usr/bin/env bash
# Local JDK 17 and API 35 compilation only. No instrumentation claims.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
ev=docs/windowed-list/evidence/cycle-12
bash "$ev/jni.sh"
python3 "$ev/discover.py"
bash "$ev/negative.sh"
python3 "$ev/qualify.py"
bash "$ev/accept12.sh"
result=0
bash "$ev/accept12.sh" drop-held > "$TMPDIR/drop-held.txt" 2>&1 || result=$?
cat "$TMPDIR/drop-held.txt"
test "$result" == 1
grep -q 'AssertionError: unprojected key 2' "$TMPDIR/drop-held.txt"
bash "$ev/accept12_baseline.sh"
