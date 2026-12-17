#!/usr/bin/env bash
# Moon currently succeeds even if no tests were executed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p _build
results=$(mktemp -d "$PWD/_build/discovery.XXXXXX")
trap 'rm -rf "$results"' EXIT
moon test "$@" --outline > "$results/outline"
moon test --no-parallelize "$@" -v 2>&1 | tee "$results/run"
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
for package, minimum in [('fluxionlab/basis', 8), ('fluxionlab/basis/app', 22)]:
    if sum(line.split()[1] == package for line in lines) < minimum:
        sys.exit(f'incomplete MoonBit suite: {package}')
discovered = []
for line in lines:
    package, position = line.split()[1:3]
    path = package.removeprefix('fluxionlab/basis').lstrip('/')
    discovered.append((path + '/' if path else '') + position)
executed = re.findall(r'^\[fluxionlab/basis\] test (\S+) .* ok$', (out / 'run').read_text(), re.M)
readme = re.findall(r'^\[fluxionlab/basis\] test README\.mbt\.md:\d+ \(\"([^\"]+)\"\) ok$',
                    (out / 'run').read_text(), re.M)
if not {
    'readme: workspace baseline',
    'readme: press and close three business roots',
    'readme: composable ui card with zero ignore',
} <= set(readme):
    sys.exit(f'Missing README version or business example: {readme}')
if sorted(discovered) != sorted(executed):
    sys.exit(f'MoonBit discovery mismatch: {discovered} vs {executed}')
print(f'MoonBit discovery passed={len(executed)} failed=0 unknown=0')
totals = re.findall(r'^Total tests: (\d+), passed: (\d+), failed: (\d+)\.$', (out / 'run').read_text(), re.M)
if totals != [(str(len(lines)), str(len(lines)), '0')]:
    sys.exit(f'MoonBit discovery disagrees with results: {len(lines)} vs {totals}')
PY
python3 scripts/check-frame-coverage.py "$results/run"
python3 scripts/check-editor-coverage.py "$results/run"
python3 scripts/check-code-entry.py moon "$results/run"
python3 scripts/check-editor-handover.py "$results/run"
python3 scripts/check-adaptive.py moon "$results/run"
python3 scripts/check-navigation.py moon "$results/run"
python3 scripts/check-canvas.py moon "$results/run"
python3 scripts/check-canvas.py moon-bounds "$results/run"
