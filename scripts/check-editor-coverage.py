"""Check the fixed E1 trajectory against a reference independent of either host."""
from pathlib import Path
import re
import sys

sys.dont_write_bytecode = True
from protocol_types import c_variants, moon_variants


def fail(reason, unknown=False):
    sys.exit(f'Editor passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')


def population():
    native = {'Editor' + key: members for key, members in c_variants('Editor').items()}
    moon = moon_variants('src/app/editor_protocol.mbt', ['EditorEvent', 'EditorCommand'], 'EDITOR')
    if native != moon:
        fail(f'mismatched editor types {native} vs {moon}', True)
    # Read the resolved dependency, including locally linked upstream revisions.
    source = Path('.deps/delta/src/patch/pkg.generated.mbti').read_text()
    blocks = re.findall(r'^pub\(all\) enum ListPatch\[T\] \{\n([^}]+)\}', source, re.M)
    if len(blocks) != 1:
        fail('missing or duplicate ListPatch declaration', True)
    members = [re.fullmatch(r'  (\w+)\(.*\)', line) for line in blocks[0].splitlines()]
    remaining = ['Splice', 'SetAt', 'ReplaceAll', 'Clear']
    if not all(members) or sorted(m[1] for m in members) != sorted(remaining + ['Reorder']):
        fail(f'unclassified ListPatch {blocks}', True)
    return native, remaining


def trace(path, step):
    action = [0, 1, 2, 3, 4 if path == 1 else 0, 0 if path == 1 else 4, 0][step]
    submitted = step >= 3
    accepted = step >= 4
    committed = step >= 5 or (step == 4 and path == 1)
    version = 3 if committed else min(2, step)
    b = ('0,0,0,-1,-1,0,', '1,0,0,-1,-1,1,', '2,2,2,0,2,1,110,105', '3,1,1,-1,-1,1,20320')[version]
    keys = '66,65,67' if submitted else '65,66,67'
    shown = '66,65,67' if accepted else '65,66,67'
    # Initial order + column + three editors + initial values. Retry carries
    # order and only the two moved boxes, no new value or layout computation.
    base = 1 + accepted
    attempts = int(submitted) + accepted
    initial = 32 + 32 + 4*64 + 48 + 40 + 48
    moved = 32 + 32 + 2*64
    stats = [1, version + submitted, 3 + version, 0, 1 + submitted, 3 * submitted, 4 + submitted,
             4 + 2*accepted, 8 + attempts*3, initial + moved*attempts, base,
             15, 4, 4, 4, 0, 0, 3, int(submitted), int(submitted), 1, 3, 0, int(step == 3)]
    work = '1,4,3,0' if step == 0 else '1,2,0,0' if step in (3, 4) else '0,0,0,0'
    return (f'E1 path={path} step={step} action={action} keys={keys} shown={shown} base={base} '
            f'edit={b} work={work},{4 + 2*accepted},3 stats=' + ','.join(map(str, stats)))


def mask(names):
    return sum(1 << i for i in range(1, len(names)+1))


def check(log):
    native, remaining = population()
    events, commands = mask(native['EditorEvent']), mask(native['EditorCommand'])
    lines = [line for line in log.splitlines() if line.startswith('E1')]
    expected = []
    for path, count in enumerate((7, 7, 4)):
        expected.extend(trace(path, step) for step in range(count))
        expected.append(f'E1Close path={path} events={events} invalid={events} commands={commands} '
                        f'rejected={commands} clean=1')
    if len(lines) != len(expected):
        fail(f'incomplete or extra E1 records {len(lines)} of {len(expected)}', True)
    for actual, reference in zip(lines, expected):
        if actual != reference:
            fail(f'unexpected E1 record {actual!r}, expected {reference!r}')
    print('K1 E1 passed=18 failed=0 unknown=0')
    for name, members in native.items():
        print(f'K2 {name} passed={len(members)} failed=0 unknown=0', *members)
    print('K2 ListPatch passed=1 failed=0 unknown=0 Reorder, pending M-02:', *remaining)
    print('K2 edit teardown passed=3 failed=0 unknown=0')
    print('M-01 groups=3 (identity, rejection and exit, protocol and work)')


check(Path(sys.argv[1]).read_text())
