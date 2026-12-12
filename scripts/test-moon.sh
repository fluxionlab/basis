#!/usr/bin/env bash
# Moon currently succeeds even if no tests were executed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p _build
results=$(mktemp -d "$PWD/_build/discovery.XXXXXX")
trap 'rm -rf "$results"' EXIT
moon test "$@" --outline > "$results/outline"
moon test "$@" 2>&1 | tee "$results/run"
python3 - "$results" <<'PY'
from pathlib import Path
import re
import sys
out = Path(sys.argv[1])
lines = (out / 'outline').read_text().splitlines()
if not lines or any(not re.match(r'\s*\d+\. fluxionlab/basis(?:/\S+)? .* index=\d+', line) for line in lines):
    sys.exit('empty or unrecognized MoonBit suite')
# Retain the root smoke/upstream cases and the app replay suite, even when
# the other package still has a non-empty discovery result.
for package, minimum in [('fluxionlab/basis', 6), ('fluxionlab/basis/app', 5)]:
    if sum(line.split()[1] == package for line in lines) < minimum:
        sys.exit(f'incomplete MoonBit suite: {package}')
totals = re.findall(r'^Total tests: (\d+), passed: (\d+), failed: (\d+)\.$', (out / 'run').read_text(), re.M)
if totals != [(str(len(lines)), str(len(lines)), '0')]:
    sys.exit(f'MoonBit discovery disagrees with results: {len(lines)} vs {totals}')
PY
