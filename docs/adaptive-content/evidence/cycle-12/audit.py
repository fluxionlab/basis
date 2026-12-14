"""Audit a fresh macOS gate log, including its standalone archive and test outputs."""
from collections import Counter
from pathlib import Path
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, 'scripts')
from protocol_types import c_variants, moon_variants

base = Path(__file__).resolve().parent
rows = Path(sys.argv[1]).read_text().splitlines()
assert rows[-1] == 'ci exit 0' and '==> All basis CI gates passed.' in rows
assert not any(re.search(r'\bwarning:', s, re.I) for s in rows)
assert rows.count('Total tests: 92, passed: 92, failed: 0.') == 3
assert rows.count('Passed XCTest passed 29 of 29') == 1
assert rows.count('Passed XCTest passed 9 of 9') == 2
assert rows.count('Passed XCTest passed 1 of 1') == 1
assert rows.count('Ordinary article passed=1 failed=0 unknown=0') == 1
assert rows.count('ABI exports=10 callbacks=6 failed=0 unknown=0') == 1
assert rows.count('ABI exports=9 callbacks=6 failed=0 unknown=0') == 4
assert rows.count('ABI basis_editor_fixture x1') == 1
for n, size in enumerate([12, 19, 8, 11, 17, 75], 1):
    records = [line for line in rows if line.startswith(f'Adaptive A{n} ')]
    assert len(records) == 5 * size
    for i, backend in enumerate(('native', 'js', 'wasm-gc', 'c11', 'ios')):
        for step in range(size - int(n != 6)):
            line = records[i*size+step]
            assert line.startswith(f'Adaptive A{n} step={step} ')
            assert line.partition(' native=')[0] == records[step].partition(' native=')[0]
            if 'clean=' not in line:
                assert re.search(r' calls=[01] ', line), line
        assert 'clean=1' in records[(i+1)*size-1]
        source = 'moon' if i < 3 else backend
        prefix = f'K{(n+1)//2} A{n} {source} passed={size} failed=0 unknown=0 '
        assert sum(s.startswith(prefix) for s in rows) == (3 if i < 3 else 1)
    print(f'A{n}: matched 5 paths, {size} observations per path, <=1 submit per frame')

# Compare both type authorities against the union of accepted and rejected
# observations. Illustration success also requires the actual 80x64 decode.
types = {'Editor'+k:v for k,v in c_variants('Editor').items()}
assert types == moon_variants('src/app/editor_protocol.mbt', ['EditorEvent', 'EditorCommand'], 'EDITOR')
for i, source in enumerate(('native', 'js', 'wasm-gc', 'c11')):
    totals = dict(events=0,invalid=0,commands=0,rejected=0)
    for prefix in ('E1Close path=1 ', 'W1Close n=32 ', 'Adaptive A2 clean=1 events=',
                   'A3 validation ', 'Adaptive A5 clean=1 events='):
        matches = [line for line in rows if line.startswith(prefix)]
        assert len(matches) == 4
        for key, value in re.findall(r'(events|invalid|commands|rejected)=(\d+)',matches[i]):
            totals[key] |= int(value)
    accepted = [line for line in rows if line.startswith('Adaptive A5 step=4 ')]
    assert ' image=0,6,6,64,1,1 ' in accepted[i]
    totals['commands'] |= 1 << (1 + types['EditorCommand'].index('EDITOR_ILLUSTRATION'))
    assert totals['events'] == totals['invalid'] == (2 << len(types['EditorEvent'])) - 2
    assert totals['commands'] == totals['rejected'] == (2 << len(types['EditorCommand'])) - 2
    print(source, totals)
print(types)

def negatives(lines):
    return Counter(s.partition(' (exit ')[0] for s in lines if s.startswith('Rejected '))

old = negatives((base.parent / 'cycle-11/gates.txt').read_text().splitlines())
new = negatives(rows)
assert not old-new and sum(old.values()) == 179 and sum(new.values()) == 187
print('Retained all 179 negatives. New:', new-old)
for name in ['focus correction survives', 'focused field fits', 'focus reveal respects']:
    assert sum('A5 '+name in line and line.endswith(' ok') for line in rows) >= 3
assert sum("('EditorTests/testArticleFocus', 'Passed')" in line for line in rows) == 1
print('Three additional geometry cases per backend, including refused reveal and later scrolling, plus UIKit')
for file, prefixes in [('gates', ('==>', 'Total tests:', 'MoonBit discovery', 'Editor atom', 'Window size', 'Window offset',
                                   'Confirmed control routing', 'K1 ', 'K2 ', 'K3 ', 'K1/K2 W3Refusal ',
                                   'Passed XCTest', 'XCTest discovered', 'JNI:', 'Android ownership',
                                   'Android device tests', 'ABI ', 'Platform ', 'A6 refused removal:',
                                   'Standalone ', 'Ordinary ', 'Rejected ')),
                       ('frames', ('E1Close path=1 ', 'W1Close n=32 ', 'Adaptive A', 'A3 ', 'Docked keyboard '))]:
    with (base / (file + '.txt')).open('w') as output:
        print('BASIS_JAVA_DEPS="$PWD/_build/android-source-check" bash scripts/ci.sh', file=output)
        print(rows[0], 'to', rows[-2], 'exit 0 warnings=0', file=output)
        for line in rows:
            if line.startswith(prefixes):
                print(line.rstrip(), file=output)
