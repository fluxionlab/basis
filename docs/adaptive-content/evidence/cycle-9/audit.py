"""Compare all five local paths and retain the previous named negatives."""
from collections import Counter
from pathlib import Path
import re
import sys

base = Path(__file__).resolve().parent
log = Path(sys.argv[1]).read_text().splitlines()
for n, length in enumerate([11, 18, 7, 10, 16, 75], 1):
    rows = [line for line in log if line.startswith(f'Adaptive A{n} step=')]
    assert len(rows) == 5 * length
    for i, host in enumerate(('native','js','wasm-gc','c11','ios')):
        for step in range(length):
            row = rows[i*length + step]
            assert row.startswith(f'Adaptive A{n} step={step} ')
            assert row.partition(' native=')[0] == rows[step].partition(' native=')[0]
        print('A'+str(n), host, length, 'records match before native counters')
a5 = [row for row in log if row.startswith('Adaptive A5 ')]
expected = [row for row in (base.parent/'cycle-8/gates.txt').read_text().splitlines()
            if row.startswith('Adaptive A5 ')]
assert len(a5) == 85 and a5 == expected
print('All 85 A5 rows match cycle 8 including native and exit counters.')
def mutations(lines):
    return Counter(s.partition(' (exit ')[0] for s in lines if s.startswith('Rejected '))
old = mutations((base.parent/'cycle-7/gates.txt').read_text().splitlines())
old.update(['Rejected picture missing '+path+' source recovery' for path in ('moon','c11','ios')])
new = mutations(log)
assert not old-new and sum(old.values()) == 153 and sum(new.values()) == 168
print('Retained all 153 negatives. New:', new-old)
assert not any(re.search(r'\bwarning:', s, re.I) for s in log)
assert log[-1] == 'ci exit 0' and '==> All basis CI gates passed.' in log
assert log.count('Total tests: 87, passed: 87, failed: 0.') == 3
assert log.count('Passed XCTest passed 27 of 27') == 1 and log.count('Passed XCTest passed 9 of 9') == 2
with (base/'gates.txt').open('w') as out:
    print('BASIS_JAVA_DEPS="$PWD/_build/android-source-check" bash scripts/ci.sh', file=out)
    print(log[0], 'to', log[-2], 'exit 0 warnings=0 retained=153 added=15 missing=0', file=out)
    for line in log:
        if line.startswith(('==>', 'Total tests:', 'MoonBit discovery', 'Editor atom', 'Window size',
                            'K1 ', 'K2 ', 'K3 ', 'K1/K2 W3Refusal ', 'Passed XCTest', 'XCTest discovered',
                            'JNI:', 'Android ownership', 'Android device tests', 'ABI exports=', 'Platform ',
                            'A5 refused producer', 'Adaptive A6 ', 'Rejected image race ')):
            print(line.rstrip(), file=out)
