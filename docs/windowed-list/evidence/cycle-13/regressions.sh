#!/usr/bin/env bash
# Run from a verified clean checkout after ci.sh, using this build's C objects.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
ev=docs/windowed-list/evidence
for probe in 4/run-anchor-probe 7/replay 7/mixed 8/accept-repro 8/probe 9/matrix 10/retry 10/accept-repro 11/accept11; do
    echo "==> cycle-$probe"
    bash "$ev/cycle-$probe.sh"
    echo "$probe exit=0"
done
