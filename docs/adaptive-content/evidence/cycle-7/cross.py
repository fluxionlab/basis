"""Compare all five A5 replays in a complete scripts/ci.sh transcript."""
from pathlib import Path
from collections import Counter
from subprocess import check_output
import re
import sys

base = Path(__file__).resolve().parent
lines = Path(sys.argv[1]).read_text().splitlines()
labels = ['native', 'js', 'wasm-gc', 'c11', 'ios']
for group, count in enumerate((11, 18, 7, 10, 16), 1):
    rows = [s for s in lines if s.startswith(f'Adaptive A{group} step=')]
    assert len(rows) == count * len(labels), len(rows)
    expected = [s.split(' native=')[0] for s in rows[:count]]
    for i, label in enumerate(labels):
        part = rows[i*count:(i+1)*count]
        for step, s in enumerate(part):
            assert s.startswith(f'Adaptive A{group} step={step} ') and ' native=' in s, s
            assert s.split(' native=')[0] == expected[step], (label, expected[step], s)
        print(f'A{group} {label} equals native before native=, {len(part)} steps')
frames = [s for s in lines if s.startswith('Adaptive A5 ')]
assert len(frames) == 85
with (base/'frames.txt').open('w') as f:
    for i, label in enumerate(labels):
        print(label, *frames[17*i:17*(i+1)], sep='\n', file=f)
previous = (base.parent/'cycle-6/gates.txt').read_text().splitlines()
def negatives(log):
    return Counter(s.split(' (exit ')[0] for s in log if s.startswith('Rejected '))
a, b = negatives(previous), negatives(lines)
print('Added', b-a, 'Missing', a-b)
assert not a-b and sum(a.values()) == 140 and sum(b.values()) == 150
warnings = [s for s in lines if re.search(r'\bwarning:', s, re.I)]
assert not warnings, warnings
assert lines[-1] == 'ci exit 0' and '==> All basis CI gates passed.' in lines
assert sum(s.startswith('Total tests: 84, passed: 84, failed: 0.') for s in lines) == 3
with (base/'gates.txt').open('w') as f:
    head = check_output(['git', 'rev-parse', '--short', 'HEAD'], text=True).strip()
    print(head, '· BASIS_JAVA_DEPS=$PWD/_build/android-source-check bash scripts/ci.sh · exit 0', file=f)
    print(lines[0], 'to', lines[-2], file=f)
    print(f'warnings={len(warnings)} rejected={sum(b.values())} retained={sum(a.values())} added={sum((b-a).values())} missing=0', file=f)
    for s in lines:
        if s.startswith(('==>', 'Platform ', 'Total tests:', 'Editor atom', 'Window size', 'K1 ', 'K2 ', 'K3 ', 'MoonBit discovery', 'Passed XCTest', 'XCTest discovered', 'JNI:', 'Android ', 'ABI ', 'Standalone')):
            print(s.rstrip(), file=f)
        if s.startswith('Rejected '):
            if s.startswith('Rejected picture '):
                print(s.rstrip(), file=f)
            else:
                print(s.split('):')[0]+')', file=f)
