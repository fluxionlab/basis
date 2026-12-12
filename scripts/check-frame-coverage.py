"""Match actual replay coverage to the compiler's protocol and control types."""
import json
from pathlib import Path
import re
import subprocess
import sys


def moon_variants():
    # Resolve both types through the compiler, including private Command.
    definitions = json.loads(subprocess.check_output([
        'moon', 'ide', 'peek-def', 'Event', 'Command', '--loc', 'src/app/protocol.mbt', '--json']))
    args = ['moon', 'ide', 'hover', '--json']
    for definition in definitions:
        loc, = definition['result']
        args.extend(['--loc', loc['path'] + ':' + loc['range'].split('-')[0]])
    types = {}
    for item in json.loads(subprocess.check_output(args)):
        lines = item['result']['contents'][0].splitlines()
        if lines[0] != '```moonbit' or lines[-2:] != ['}', '```']:
            sys.exit(f'unknown MoonBit type format: {lines}')
        kind = re.fullmatch(r'enum (\w+) \{', lines[1])[1]
        types[kind] = ['BASIS_' + re.fullmatch(r'  (\w+)(?:\(.*\))?', line)[1].upper()
                       for line in lines[2:-2]]
    if set(types) != {'Event', 'Command'}:
        sys.exit(f'unknown protocol types: {types}')
    return types


def c_variants():
    ast = json.loads(subprocess.check_output([
        'clang', '-std=c11', '-I' + str(Path.home()/'.moon/include'), '-Isrc/button_native',
        '-Xclang', '-ast-dump=json', '-fsyntax-only', '-x', 'c', 'platforms/shared/basis.h']))
    types = {}
    for node in ast['inner']:
        if node['kind'] != 'EnumDecl' or not node.get('name', '').startswith('Basis'):
            continue
        name = node['name'][5:]
        if name in types:
            sys.exit(f'duplicate protocol declaration: {name}')
        types[name] = []
        for i, field in enumerate(node['inner'], 1):
            if field['kind'] != 'EnumConstantDecl' or i >= 32:
                sys.exit(f'unknown protocol member: {field}')
            # Both wire vocabularies are dense and one-based. Reject aliases,
            # gaps and reordered codes even if a bitset alone would hide them.
            if 'inner' in field:
                value, = field['inner']
                if int(value['value']) != i:
                    sys.exit(f'wrong protocol code: {field["name"]}')
            elif i == 1:
                sys.exit(f'zero protocol code: {name}')
            types[name].append(field['name'])
    return types


log = Path(sys.argv[1]).read_text()
population = c_variants()
moon = moon_variants()
if set(population) != {'Event', 'Command', 'Slot'} or any(
        population[k] != names for k, names in moon.items()):
    sys.exit(f'unknown or mismatched protocol: {population} vs {moon}')
records = re.findall(r'^K2 events=(\d+) commands=(\d+) controls=(\d+) rejected=(\d+)$', log, re.M)
if len(records) != 1:
    sys.exit(f'missing or duplicate K2 run: {records}')
for key, actual in zip(('Event', 'Command', 'Slot', 'Command'), records[0]):
    members = population[key]
    if not members or int(actual) != sum(1 << i for i in range(1, len(members)+1)):
        sys.exit(f'unknown or missing K2 coverage: {key} {members} mask={actual}')
for kind, members in population.items():
    print(f'K2 {kind} passed={len(members)} failed=0 unknown=0', *members)

roots = [int(sys.argv[2])] if len(sys.argv) == 3 else [1, 2]
actual = re.findall(r'^S1 root=(\d+) retry=(\d+) row=(\d+) ', log, re.M)
expected = [(str(root), str(retry), str(row)) for root in roots for retry in (0, 1) for row in range(5)]
if sorted(actual) != sorted(expected):
    sys.exit(f'unknown or missing S1 rows: {actual}')
print(f'S1 passed={len(actual)} failed=0 unknown=0')

# Both memory and C11 use the deterministic digit metric. Verify the entire
# per-row counter vector independently of both implementations. A rotation may
# leave two live tree entries (one for each constraint) until the pool change.
def work(path, row, root):
    if path == 2:
        first = row in (0, 2, 3, 4)
        failed = row in (0, 2)
        presses = [0, 1, 0, 2, 2, 2][row]
        inputs = 4 if first else presses
        queued = 2 if row == 0 else 0
        base = [1, 2, 1, 2, 2, 3][row]
        batches = [2, 2, 3, 4, 4, 3][row]
        commands = [5, 4, 7, 9, 9, 5][row]
        reads = solves = measured = 2 if row < 2 else 3
        retired, freed = measured - 1, measured - 1 - failed
        colors = 2 if first else 1
        tint = int(first and not failed)
        hits, misses = solves - 1, 1 + 3 * solves
        boxes = 3 + (presses if root == 1 and not first else 0)
    else:
        presses = 2 if row == 6 else 1
        inputs, queued, colors, tint = presses + 1, 0, 2, 1
        base = [2, 3, 4, 1, 1, 1, 2][row]
        batches = solves = [2, 3, 4, 5, 6, 6, 7][row]
        commands = [5, 8, 11, 15, 19, 19, 20][row]
        reads = [2, 2, 2, 3, 4, 4, 5][row]
        measured = [2, 3, 3, 1, 1, 1, 2][row]
        retired = freed = 1 if row < 3 or row == 6 else 0
        hits = [1, 1, 2, 2, 2, 2, 3][row]
        misses = 4 * solves - hits
        boxes = 3 * (1 + min(row, 4)) + (presses if root == 1 else 0)
    value = presses if root == 1 else 10 + 2 * presses
    stats = [1, inputs, reads, colors, solves, hits, misses, boxes, commands,
             32 * batches + 48 * commands, base, 7, 2, 3, 3, 0, queued]
    return [value, tint, base, measured, retired, freed, *stats]


pattern = (r'S([23]) root=(\d+) row=(\d+) value=(\d+) tint=(\d+) base=(\d+) '
           r'measured=(\d+) retired=(\d+) freed=(\d+) stats=(\d+(?:,\d+)*)')
observed = set()
for line in log.splitlines():
    if not line.startswith(('S2 ', 'S3 ')):
        continue
    match = re.fullmatch(pattern, line)
    if not match:
        sys.exit(f'unknown recovery trace: {line}')
    path, root, row, *actual = map(int, match.groups()[:-1])
    key = path, root, row
    if root not in roots or key in observed or row >= (6 if path == 2 else 7):
        sys.exit(f'unknown or duplicate S{path} row: {line}')
    observed.add(key)
    actual.extend(map(int, match[10].split(',')))
    expected = work(path, row, root)
    if actual != expected:
        sys.exit(f'unexpected S{path} row: {line} expected {expected}')
for path, count in [(2, 6), (3, 7)]:
    missing = {(path, root, i) for root in roots for i in range(count)} - observed
    if missing:
        sys.exit(f'missing or duplicate S{path} rows: {sorted(missing)}')
    print(f'S{path} passed={count * len(roots)} failed=0 unknown=0')

# S4 and S5 use the same digit font. Check the source-specific holds and all
# counters, including zero work on the last idle tick and A's reacquisition
# after a rejected B. These vectors come from the frozen action sequences.
def structure_work(path, row, root):
    if path == 4:
        tag = 7 if row < 6 else 0
        order = [23, 23, 2, 23, 32, 32, 2, 2, 2][row]
        shown = measured = reads = 1 if row == 0 else 2
        title = draws = 0
        retired = freed = measured - 1
        inputs = min(row + 1, 8)
        solves = min(row + 2, 8)
        colors = 1 + (row >= 7)
        hits = [0, 1, 3, 5, 8, 8, 10, 10, 10][row]
        misses = [4, 7, 8, 10, 11, 11, 12, 12, 12][row]
        boxes = [3, 3, 4, 5, 7, 7, 8, 8, 8][row] + (root == 1 and row >= 1)
        commands = [4, 5, 7, 9, 12, 13, 15, 16, 16][row]
        batches = inputs + 1
        base = batches - (row >= 5)
        nodes = 3 - (row >= 6)
        scopes, effects, edges = 4 + nodes, 2, 3
    else:
        tag = 3 if row < 5 else 0
        order = [23, 23, 23, 23, 23, 2, 0][row]
        shown = [1, 1, 1, 4, 1, 1, 0][row]
        title = shown if row < 5 else 0
        draws = 2
        inputs, solves, colors = row + 1, row + 2, 1
        measured = reads = min(inputs, 5)
        retired = measured - (row < 6)
        freed = [0, 0, 1, 1, 2, 2, 2][row]
        hits = [0, 1, 2, 3, 4, 6, 6][row]
        misses = [4, 7, 10, 13, 16, 17, 18][row]
        boxes = 3 + (row >= 5) + (min(2, max(0, row - 2)) if root == 1 else 0)
        commands = [4, 5, 5, 6, 7, 9, 10][row]
        batches = solves - (row >= 2)
        base = batches - (row >= 1)
        nodes = min(3, 7 - row)
        scopes, effects = 4 + nodes - (row == 6), 2 - (row == 6)
        edges = [3, 2, 2, 3, 2, 2, 1][row]
    return [tag, order, shown, title, draws, measured, retired, freed,
            1, inputs, reads, colors, solves, hits, misses, boxes, commands,
            32 * batches + 48 * commands, base, scopes, effects, edges, nodes, 0, 0]


counts = {4: 9, 5: 7}
fields = 'root row tag order shown title draws measured retired freed'.split()
pattern = r'S([45]) ' + ''.join(name + r'=(\d+) ' for name in fields) + r'stats=(\d+(?:,\d+)*)'
for line in log.splitlines():
    if not re.match(r'^S\d+ ', line) or line.startswith(('S1 ', 'S2 ', 'S3 ')):
        continue
    match = re.fullmatch(pattern, line)
    if not match:
        sys.exit(f'unknown topology trace: {line}')
    path, root, row, *actual = map(int, match.groups()[:-1])
    key = path, root, row
    if root not in roots or key in observed or row >= counts[path]:
        sys.exit(f'unknown or duplicate S{path} row: {line}')
    observed.add(key)
    actual.extend(map(int, match.groups()[-1].split(',')))
    expected = structure_work(path, row, root)
    if actual != expected:
        sys.exit(f'unexpected S{path} row: {line} expected {expected}')
for path, count in counts.items():
    missing = {(path, root, i) for root in roots for i in range(count)} - observed
    if missing:
        sys.exit(f'missing or duplicate S{path} rows: {sorted(missing)}')
    print(f'S{path} passed={count * len(roots)} failed=0 unknown=0')

# FR-02 first attachment. Derive the tested and eligible event masks from
# the actual protocol population and an independent source classification.
sources = {
    'button': {'BASIS_PRESS', 'BASIS_CANCEL'},
    'label': {'BASIS_TINT', 'BASIS_CAPTION'},
    'column': {'BASIS_REBIND', 'BASIS_HIDE', 'BASIS_SHOW', 'BASIS_REORDER',
               'BASIS_REMOVEBUTTON', 'BASIS_SHARE', 'BASIS_REMOVELABEL'},
}
events = population['Event']
if sorted(name for names in sources.values() for name in names) != sorted(events):
    sys.exit('unclassified or duplicate callback source')
masks = {kind: sum(1 << (events.index(name) + 1) for name in names)
         for kind, names in sources.items()}
both = masks['column'] | masks['label'] | masks['button']
no_button = masks['column'] | masks['label']
# First mount, default replacement, rebound, hidden, removed button,
# removed label, hidden rebound button, both controls removed.
eligible = [both, both, both, no_button, no_button,
            masks['column'] | masks['button'], no_button, masks['column']]
expected = [(root, row, abort, both, mask) for root in roots
            for row, mask in enumerate(eligible) for abort in (0, 1)]
actual = []
for line in log.splitlines():
    if line.startswith('FR02 '):
        match = re.fullmatch(r'FR02 root=(\d+) row=(\d+) abort=(\d+) tried=(\d+) accepted=(\d+)', line)
        if not match:
            sys.exit(f'unknown FR02 trace: {line}')
        actual.append(tuple(map(int, match.groups())))
if sorted(actual) != expected:
    sys.exit(f'wrong or incomplete FR02 attachment coverage: {set(expected) - set(actual)}')
print(f'FR02 passed={len(actual) * len(events)} failed=0 unknown=0')

# FR-03. Preserve the independent counterexample set, including its ordinary
# positive control. Each replay prints only after the replacement pool drains.
expected = [f"FR03 root={root} row={row} unit={ord(char)}" for root in roots
            for row, char in enumerate("\u200b\u200d\nA")]
actual = [line for line in log.splitlines() if line.startswith("FR03 ")]
if sorted(actual) != sorted(expected):
    sys.exit(f"wrong or incomplete FR03 captions: {actual}")
print(f"FR03 passed={len(actual)} failed=0 unknown=0")
