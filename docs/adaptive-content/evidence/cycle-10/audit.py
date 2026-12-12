"""Compare the five local replays and negative gates against the accepted baseline."""
from collections import Counter
from pathlib import Path
import re
import sys

base = Path(__file__).resolve().parent
log = Path(sys.argv[1]).read_text().splitlines()
prior = (base.parent / 'cycle-9/gates.txt').read_text().splitlines()
assert log[-1] == 'ci exit 0' and '==> All basis CI gates passed.' in log
assert not any(re.search(r'\bwarning:', s, re.I) for s in log)
assert log.count('Total tests: 89, passed: 89, failed: 0.') == 3
assert log.count('Passed XCTest passed 28 of 28') == 1
assert log.count('Passed XCTest passed 9 of 9') == 2
assert sum(s.startswith('A6 refused removal:') for s in log) == 1
for n, length in enumerate([11, 18, 7, 10, 16, 75], 1):
    rows = [line for line in log if line.startswith(f'Adaptive A{n} step=')]
    assert len(rows) == 5 * length
    for i, backend in enumerate(('native', 'js', 'wasm-gc', 'c11', 'ios')):
        for step in range(length):
            row = rows[i*length+step]
            assert row.startswith(f'Adaptive A{n} step={step} ')
            assert row.partition(' native=')[0] == rows[step].partition(' native=')[0]
        source = 'moon' if i < 3 else backend
        count = length + (n != 6)
        prefix = f'K{(n+1)//2} A{n} {source} passed={count} failed=0 unknown=0 '
        assert sum(s.startswith(prefix) for s in log) == (3 if i < 3 else 1)
    print('A'+str(n), 'five paths match before native counters, checks per path', count)

rows = [s for s in log if s.startswith('Adaptive A6 ')]
assert rows == [s for s in prior if s.startswith('Adaptive A6 ')]
print('All 375 A6 rows match cycle 9 including native and exit counters.')

def negatives(lines):
    return Counter(s.partition(' (exit ')[0] for s in lines if s.startswith('Rejected '))

old = negatives((base.parent / 'cycle-7/gates.txt').read_text().splitlines())
old.update(['Rejected picture missing '+path+' source recovery' for path in ('moon','c11','ios')])
old.update(negatives(prior))
new = negatives(log)
assert not old-new and sum(old.values()) == 168 and sum(new.values()) == 173
print('Retained all 168 negatives. New:', new-old)
with (base / 'gates.txt').open('w') as out:
    print('BASIS_JAVA_DEPS="$PWD/_build/android-source-check" bash scripts/ci.sh', file=out)
    print(log[0], 'to', log[-2], 'exit 0 warnings=0 retained=168 added=5 missing=0', file=out)
    for line in log:
        if line.startswith(('==>', 'Total tests:', 'MoonBit discovery', 'Editor atom', 'Window size',
                            'Confirmed control routing', 'K1 ', 'K2 ', 'K3 ', 'K1/K2 W3Refusal ',
                            'Passed XCTest', 'XCTest discovered', 'JNI:', 'Android ownership',
                            'Android device tests', 'ABI exports=', 'Platform ', 'A6 refused removal:',
                            'Rejected image removal ')) or ('Rejected removal' in line and line.endswith(' ok')):
            print(line.rstrip(), file=out)
