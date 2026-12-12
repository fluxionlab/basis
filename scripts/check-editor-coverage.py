"""Check the fixed editor trajectories against a reference independent of either host."""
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
    if not all(members) or len({m[1] for m in members}) != len(members):
        fail(f'unclassified ListPatch {blocks}', True)
    return native, {m[1] for m in members}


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
             16, 4, 4, 4, 0, 0, 3, int(submitted), int(submitted), 1, 3, 0, int(step == 3)]
    work = '1,4,3,0' if step == 0 else '1,2,0,0' if step in (3, 4) else '0,0,0,0'
    return (f'E1 path={path} step={step} action={action} keys={keys} shown={shown} base={base} '
            f'edit={b} work={work},{4 + 2*accepted},3 stats=' + ','.join(map(str, stats)))


def mask(names):
    return sum(1 << i for i in range(1, len(names)+1))


def batch_reference(path, population):
    # Frozen business outputs. Patches here describe actual RxList operations,
    # including both writes in the refused batch. Reference layout, resource
    # counts and command sizes are derived from the old and new keys below.
    overlap = 5 <= path < 10
    repair = path >= 10
    target = 'Z' if path == 8 or 22 <= path <= 25 else 'B'
    commit_at = 6
    fresh_at = 8 if overlap else None
    if path == 30:
        # Archive counterexample. Reorder B with refusal and retry. Restore
        # uniqueness by popping the duplicate, without resupplying B.
        steps = [(0, 'ABC', ''), (1, 'ABC', ''), (2, 'ABC', ''),
                 (3, 'BAC', 'R'), (0, 'BAC', ''), (5, 'BAC', 'S'),
                 (50, 'BAC', 'SI'), (11, 'BAC', 'I'), (0, 'BAC', '')]
    elif repair:
        route, timing = divmod(path-10, 4)
        keys = 'ABCZ' if target == 'Z' else 'ABC'
        supply = ['S', 'A', 'I', '', 'CI'][route]
        commit_at = 4 if timing == 1 else 3
        if timing == 3:
            fresh_at = 4
        steps = [(0, keys, ''), (1, keys, ''), (2, keys, ''),
                 (41+route, keys, supply+'S')]
        if timing == 1:
            steps.append((4, keys, ''))
        if timing == 2:
            steps.append((46, keys, 'S'))
        if timing != 3:
            steps.append((47, keys, 'S'))
        elif target == 'Z':
            steps.append((49, keys, 'S'))
        else:
            steps.append((48, keys, 'SS'))
        steps.append((0, keys, ''))
    elif overlap:
        # KE-C2-01. All payload-producing ListPatch variants, a conditional
        # sibling, and a mixed clear/reinsert retaining B in the same batch.
        refresh = ['S', 'A', 'I', '', 'CI'][path-5]
        suffix = 'Z' if target == 'Z' else ''
        steps = [(action, ('ABC' if i < 3 else 'BAC') + suffix, patches)
                 for i, (action, patches) in enumerate([
                     (0, ''), (1, ''), (2, ''), (3, 'R'), (0, ''), (5, 'S'),
                     (16 + path, refresh), (0, ''), (26 + path, refresh), (0, '')])]
    elif path == 0:
        steps = [(0, 'ABC', ''), (1, 'ABC', ''), (2, 'ABC', ''),
                 (3, 'BAC', 'R'), (0, 'BAC', ''), (5, 'BAC', 'S'),
                 (6, 'BAC', 'S'), (7, 'BACZ', ''), (8, 'BAC', ''),
                 (9, 'DBAC', 'I'), (10, 'DBEC', 'S'), (11, 'DBE', 'I'),
                 (12, 'EBF', 'A'), (13, 'BGEF', 'ISR'), (14, 'BGEF', 'SS'),
                 (15, 'BGEH', 'A'), (16, '', 'C'), (17, 'B', 'I'), (18, 'B', '')]
    elif path <= 2:
        steps = [(0, 'A', ''), (17, 'AB', 'I'), (7, 'ABZ', ''), (8, 'AB', ''),
                 (19, 'B', 'I'), (19, '', 'I')]
    else:
        steps = [(0, 'A' if path == 3 else '', '')]
    track = 'KE3' if repair else 'KE2' if overlap else 'E4' if path else 'E2'
    old = displayed = seen = ''
    tag = {}
    mounts = solves = hits = misses = reads = boxes = writes = commands = size = 0
    events = commits = batches = refused = 0
    for step, (action, keys, patches) in enumerate(steps):
        seen += patches
        batches += bool(patches)
        refused += action == 14 or 41 <= action <= 46 or action == 50
        events += action in (1, 2, 3) or (overlap and step in (6, 8))
        if repair and step == commit_at:
            events += 1
            reads += 1
        new = [k for k in keys if k not in old]
        for key in new:
            mounts += 1
            tag[key] = mounts
        n = len(keys)
        # One cached layout per retained fixed-size child. The column itself
        # and each inserted child require a visit on topology changes.
        if not step or keys != old:
            solves += 1
            hits += n - len(new)
            misses += 1 + len(new)
        old = keys
        reads += len(new) + (action in (1, 2, 5, 13, 15))
        order = not step or displayed != keys
        changed = int(not step or len(displayed) != n)
        changed += sum(displayed.find(k) != i for i, k in enumerate(keys))
        values = new + {5: ['A'], 13: ['E'], 15: ['G']}.get(action, [])
        if overlap:
            # At step 6 the newer commit wins. Only C's independent text
            # change in the mixed batch is sent. A duplicate native event
            # at step 8 cannot suppress the subsequent legitimate refresh.
            if step == 6:
                reads += 1
                if path == 9:
                    values.append('C')
                    reads += 1
            if step == 8:
                reads += 1
                values.append(target)
        if repair and action in (48, 49):
            reads += 1
            values.append(target)
        called = int(order or changed or bool(values))
        commands += int(order) + changed + len(values)
        size += 32*called + (8 + 8*n)*order + 64*changed
        size += sum(40 if k in new and k in ('B', target) else 48 for k in values)
        if action != 3:
            commits += called
            displayed = keys
            writes += len(values)
            boxes += changed
        shown = []
        for key in displayed:
            text = key
            state = '0,0,0,-1,-1,0'
            if (overlap or repair) and key == target:
                text = ''
                if step == 1:
                    state = '1,0,0,-1,-1,1'
                elif 2 <= step < commit_at:
                    text, state = 'ni', '2,2,2,0,2,1'
                elif step >= commit_at:
                    fresh = fresh_at is not None and step >= fresh_at
                    text = '新' if fresh else '你'
                    state = '3,1,1,-1,-1,1'
            elif key == 'B':
                text = ''
                if not path and 1 <= step < 16:
                    text = 'ni' if step >= 2 else ''
                    state = '2,2,2,0,2,1' if text else '1,0,0,-1,-1,1'
            elif not path or overlap or path == 30:
                if path == 9 and step >= 6 and key == 'C':
                    text = '丙'
                if key == 'A' and step >= 5:
                    text = '甲'
                if key == 'E' and step >= 13:
                    text = '乙'
                if key == 'G' and step >= 15:
                    text = '正'
            units = ','.join(str(ord(c)) for c in text)
            shown.append(f'{ord(key)}:{tag[key]}:{units}:{state}')
        # The dedicated empty parent owns only row scopes. Each live row
        # adds owner, managed layout, and binding scopes; one effect and edge.
        stats = [1, events, reads, 0, solves, hits, misses, boxes, commands, size, commits,
                 7+3*n, n+1, n+1, n+1, 0, 0, mounts, batches, seen.count('R'), 1, n,
                 0, int(action == 3), *[seen.count(k) for k in 'ISAC'], refused,
                 mounts-n, int(not n), n+1, n+1]
        logical = ','.join(str(ord(k)) for k in keys)
        yield (f'{track} path={path} step={step} action={action} keys={logical} shown={"/".join(shown)} '
               f'content={320 if n else 0},{48*n} work={called},0,{boxes},{writes} stats=' +
               ','.join(map(str, stats)))
    if path == 0:
        exercised = dict(zip(('Reorder', 'Splice', 'SetAt', 'ReplaceAll', 'Clear'),
                             [seen.count(k) for k in 'RISAC']))
        if set(exercised) != population or not all(exercised.values()):
            fail(f'unknown or missing ListPatch coverage {exercised} vs {population}', True)
    yield f'{track}Close path={path} mounts={mounts} batches={batches} clean=1'


def check_batches(log, population):
    expected = [line for path in range(5) for line in batch_reference(path, population)]
    expected.append('E2Duplicate refused=1')
    actual = [line for line in log.splitlines() if line.startswith(('E2', 'E4'))]
    if len(actual) != len(expected):
        fail(f'incomplete or extra batch records {len(actual)} of {len(expected)}', True)
    for line, reference in zip(actual, expected):
        if line != reference:
            fail(f'unexpected batch record {line!r}, expected {reference!r}')
    overlap = [line for line in log.splitlines() if line.startswith('KE2')]
    expected = [line for path in range(5, 10) for line in batch_reference(path, population)]
    expected.append('KE2Submit late=1 writes=0 clean=1')
    if len(overlap) != len(expected):
        fail(f'incomplete or extra KE2 records {len(overlap)} of {len(expected)}', True)
    for line, reference in zip(overlap, expected):
        if line != reference:
            fail(f'unexpected KE2 record {line!r}, expected {reference!r}')
    repairs = [line for line in log.splitlines() if line.startswith('KE3')]
    expected = [line for path in range(10, 31) for line in batch_reference(path, population)]
    if len(repairs) != len(expected):
        fail(f'incomplete or extra KE3 records {len(repairs)} of {len(expected)}', True)
    bad = [(a, e) for a, e in zip(repairs, expected) if a != e]
    if bad:
        paths = sorted({line.split()[1] for _, line in bad})
        fail(f'unexpected KE3 records paths={paths}, first={bad[0]}')
    print('KE-C3-01 passed=139 exits=21 failed=0 unknown=0 sources=5 timings=4 pop=1')
    print('KE-C2-01 passed=50 exits=5 submit=1 failed=0 unknown=0 SetAt ReplaceAll Splice branch Clear+Splice')
    print('K1/K2 E2 passed=19 duplicate=1 failed=0 unknown=0')
    print('K2 E4 passed=14 failed=0 unknown=0 plus E1 path 2')
    print('K2 ListPatch passed=5 failed=0 unknown=0', *sorted(population))


def editing_reference():
    # E3 includes focus as revision 1. Native actions supply the expected
    # post-state. Program changes keep the last native revision. Captured
    # late callbacks 64/65 enter the FIFO but cannot advance that revision.
    native = {
        1: ('', 1, 0, 0, -1, -1), 2: ('ni', 2, 2, 2, 0, 2),
        4: ('你', 3, 1, 1, -1, -1), 60: ('中😀文', 2, 4, 4, -1, -1),
        61: ('中😀文', 3, 1, 3, -1, -1), 62: ('', 3, 0, 0, -1, -1),
        63: ('ni', 3, 2, 2, -1, -1),
    }
    programs = {70: ('中😀文', 3), 71: ('新😀', 3), 76: ('好', 1), 77: ('正', 1), 78: ('准', 1)}
    paths = [
        [0, 1, 60, 61, 70, 70, 71, 72, 73, 0],
        [0, 1, 2, 74, 4, 75, 76, 0],
        [0, 1, 2, 74, 62, 77, 0],
        [0, 1, 2, 74, 63, 78, 0],
        [0, 1, 60, 61, 64, 65, 80, 66, 0],
        [0, 1, 2, 74],
    ]
    for path, actions in enumerate(paths):
        state = ('', 0, 0, 0, -1, -1)
        inputs = writes = texts = selections = replaced = 0
        for step, action in enumerate(actions):
            accepted = action not in (66, 72, 73, 75)
            inputs += action in native or action in (64, 65)
            changed = False
            if action in native:
                state = native[action]
            if action in programs:
                text, cursor = programs[action]
                changed = state[:4] != (text, 3, cursor, cursor)
                texts += text != state[0]
                selections += state[2:4] != (cursor, cursor)
                writes += changed
                state = (text, 3, cursor, cursor, -1, -1)
            if action == 80:
                replaced = 1
            text, version, start, end, mark, limit = state
            encoded = text.encode('utf-16-le')
            units = ','.join(str(int.from_bytes(encoded[i:i+2], 'little')) for i in range(0, len(encoded), 2))
            value = f'{version},{start},{end},{mark},{limit},{int(step > 0)},{units}'
            calls = int(not step or changed or action == 80)
            # A full installation sends three values, four boxes and one
            # order. B is empty on first mount and has four units on replace.
            installs = 1 + replaced
            size = (32 + 32 + 4*64 + 3*48)*installs - 8 + 80*writes
            stats = [1, inputs, 3+version+writes, 0, installs, 0, 4, 4*installs,
                     8*installs+writes, size, 1+writes, 16, 4, 4, 4, 0, 0, 3,
                     0, 0, 1, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, int(action == 74)]
            yield (f'E3 path={path} step={step} action={action} accepted={int(accepted)} edit={value} '
                   f'work={calls},0,4,{3+writes},{texts},{selections} stats=' + ','.join(map(str, stats)))
        yield f'E3Close path={path} clean=1'


def check_edits(log):
    expected = list(editing_reference()) + ['E3Invalid refused=12 clean=1']
    actual = [line for line in log.splitlines() if line.startswith('E3')]
    if len(actual) != len(expected):
        fail(f'incomplete or extra E3 records {len(actual)} of {len(expected)}', True)
    for line, reference in zip(actual, expected):
        if line != reference:
            fail(f'unexpected E3 record {line!r}, expected {reference!r}')
    print(f'K1/K2 E3 passed={len(expected)-7} exits=6 invalid=12 failed=0 unknown=0 composition=commit,cancel,retain')
    print('M-02 groups=3 (E2, E4, E3)')


def check_window(log, native, device_scale=None, android=False):
    """Independent full-order scan. Distances are integer half-points,
    visibility and anchor preservation use absolute device pixels.
    """
    records = [line for line in log.splitlines() if line.startswith('W')]
    traces = {
        'W1': [-1, -1, 96, 122, 965, -2, 122, 0],
        'W2': [-1, 122, -101, -102, -103, -104, -105, -106, -3, -107, 122, 0],
        'W2Width': [-1, 122, -101, -102, -103, -113, -114, -115, -116, -117],
        'W2Pixel': [-1, 122, -101, -102, -118, -104, -1, -119, -120, -121, -3, -1, -122],
        'W3Commit': [-1, -4, -5, 965, -123, 0, -6, -8, 965, -2, 0, -4, 965, -124, -125, -2, 0],
        'W3Cancel': [-1, -4, -5, 965, -123, 0, -7, -8, 965, -2, 0, -4, 965, -124, -125, -2, 0],
        'W3Refusal': [-1, -4, -5, 965, -10, -1, -126, -9, -1, -2, -126, 0,
                      -11, -1, -2, -126, 0, -12, -1, -126, 0],
        'W4Head': [-1, 240, -13, -101, -14, -1],
        'W4Batch': [-1, 122, -108, -109, -110, -111, -15, -16, -112, -2],
    }
    sizes = (32, 1000, 10000)
    if len(records) != len(sizes)*sum(len(actions)+1 for actions in traces.values()):
        fail(f'missing or extra window records: {len(records)}', True)
    for name, actions in traces.items():
        for n in sizes:
            group = [line for line in records if line.startswith((f'{name} n={n} ', f'{name}Close n={n} '))]
            if len(group) != len(actions)+1:
                fail(f'unknown window record or missing {name} n={n}', True)
            window_reference(name, actions, n, group, native, device_scale, android)


def window_reference(name, actions, n, records, native, device_scale, android):
    scale = device_scale or 2

    def snap(half_points):
        return (half_points * scale + 1) // 2

    # The effective lengths of this corpus are exact half pixels. Apply
    # the one-pixel floor before summing, never to a rounded edge delta.
    def half_pixels(half_points):
        units = max(2, half_points * scale)
        if int(units) != units:
            fail(f'unsupported half-pixel length {units}', True)
        return int(units)

    def breadth(k):
        return half_pixels(2 * widths.get(k, 320))

    editing = name in ('W3Commit', 'W3Cancel', 'W3Refusal', 'W4Head')
    target = 3 if name == 'W4Head' else 2
    revision = edits = decisions_before = 0
    focused = False
    text = ''

    def detail(key):
        if not editing:
            return '' if name == 'W1' else f':{chars.get(key, 0)}'
        if key != target:
            return ':0:0:0:-1:-1:0:'
        mark = '0:2' if text == 'ni' else '-1:-1'
        units = ','.join(str(ord(c)) for c in text)
        return f':{revision}:{len(text)}:{len(text)}:{mark}:{int(focused)}:{units}'

    data = list(range(1, n+1))
    heights = {k: 96 if k % 2 else 97 for k in range(1, n+4)}
    widths, chars, tags = {}, {}, {}
    old, old_gaps, old_rect, old_style, old_chars = [], [], {}, {}, {}
    old_total = old_width = None
    if name == 'W2Width':
        widths = {k: 299 for k in range(1, n+2) if k != n}
    # An attempted solve can differ from the confirmed display. Keep
    # separate counters for logical work and this generation's controls.
    requests = passes = traversals = 0
    host_boxes = host_writes = host_peak = scroll_base = 0
    old_allocations = old_reuse = old_layouts = old_measures = 0
    width_reads = width_updates = 0
    layouts = measures = writes = corrections = solves = 0
    offset = inputs = mounts = boxes = commits = commands = size = hits = misses = 0
    peak = peak_nodes = projected = probes = allocated = recycled = 0
    indexed = n
    batches = reorders = splices = sets = replaces = clears = refused = 0
    for step, action in enumerate(actions):
        line = records[step]
        if not line.startswith(f'{name} n={n} step={step} action={action} '):
            fail(f'unknown window record {line!r}', True)
        reported = offset
        reject = name == 'W4Head' and action == -101
        reconnect = action == -15
        if reconnect:
            old_allocations += allocated
            old_reuse += recycled
            old_layouts += layouts
            old_measures += measures
            commits = allocated = recycled = host_boxes = host_writes = host_peak = 0
            layouts = measures = corrections = 0
            requests = passes = traversals = decisions_before = 0
            scroll_base = inputs-edits
            reported = 0
        conflict = action in (-9, -10, -11, -12)
        pending = reject or action in (-9, -11, -12)
        retry = action == -1 and step > 0 and actions[step-1] in (-9, -11, -12)
        if conflict:
            batches += 1
            sets += 1
            indexed += 1
            refused += 1
        snapshot = action in (-4, -5, -6, -7, -8, -9, -10, -12, -13, -14)
        if snapshot:
            revision += 1
            edits += 1
            inputs += 1
            focused = action not in (-8, -9)
            text = {-5: 'ni', -6: '你', -7: '', -10: '你', -14: '新'}.get(action, text)
        if action in (-11, -12, -14):
            offset = reported = snap(122 if action == -14 else 965)
            inputs += 1
        elif action >= 0 or action == -3:
            offset = reported = snap(action) if action >= 0 else old_total - 120*scale
            inputs += 1
        elif action <= -101:
            batches += 1
            # The old visible row owns the anchor. Preserve its offset even
            # when deletion transfers ownership to a surviving neighbour.
            prior, intra = data.copy(), offset - edges[first]
            if action == -101:
                data.insert(0, n+1)
                heights[n+1] = 100
                splices += 1
                indexed += n+1
            elif action == -102:
                heights[n+1] += 24
                sets += 1
                indexed += n+1
            elif action in (-103, -107):
                widths[data[-1]] = 299 if action == -103 else 298
                sets += 1
                indexed += 1
            elif action in (-113, -114):
                widths[n if action == -113 else 1] = 350
                sets += 1
                indexed += 1
            elif action in (-115, -116):
                data.remove(n if action == -115 else 1)
                splices += 1
                if action == -116:
                    indexed += n-2
            elif action == -117:
                data.append(n)
                splices += 1
                indexed += 1
            elif action in (-118, -119, -120, -121, -122):
                key = n if action >= -120 else n-1
                w, h = {-118: (0.125, 48.5), -119: (0.125, 0.125),
                        -120: (0.5, 0.5), -121: (0.25, 0.25), -122: (320, 48)}[action]
                propagate = half_pixels(2*h) != half_pixels(heights[key])
                widths[key], heights[key] = w, 2*h
                indexed += len(data)-data.index(key) if propagate else 1
                sets += 1
            elif action == -126:
                sets += 1
                indexed += 1
            elif action == -123:
                data.append(data.pop(0))
                reorders += 1
                indexed += n
            elif action in (-124, -125):
                if action == -124:
                    data.remove(2)
                    revision, text, focused = 0, '', False
                else:
                    data.insert(0, 2)
                splices += 1
                indexed += len(data)
            elif action == -104:
                data.insert(data.index(2), data.pop())
                reorders += 1
                indexed += n-1
            elif action == -105:
                data.remove(2)
                data.insert(n//2, 2)
                reorders += 1
                indexed += n//2 - 2
            elif action == -106:
                data.remove(2)
                splices += 1
                indexed += n//2
            elif action == -108:
                chars[2] = ord('甲')
                data = [n, 1, 2, 3, n+1, n+2] + list(range(6, n))
                sets += 2
                splices += 1
                reorders += 1
                indexed += n
            elif action == -109:
                # A duplicate affects only the producer and refusal counters.
                sets += 1
                refused += 1
                indexed += 1
            elif action == -110:
                chars[3] = ord('乙')
                sets += 1
                indexed += 1
            elif action == -111:
                data = [3, 2, n+3, 1]
                replaces += 1
                indexed += len(data)
            elif action == -112:
                data = []
                clears += 1
            else:
                fail(f'unknown reference action {action}', True)
        raw = [0]
        # Only the cache key uses unrounded logical lengths. Two
        # mathematically equal gaps can differ by an ULP after subtraction.
        logical = [0.0]
        for key in data:
            units = half_pixels(heights[key])
            raw.append(raw[-1] + units)
            logical.append(logical[-1] + units/(2*scale))
        edges = [(y+1)//2 for y in raw]
        if action <= -101:
            ranks = {k: i for i, k in enumerate(data)}
            anchor = next((ranks[k] for k in prior[first:] + prior[:first][::-1] if k in ranks), None)
            offset = 0 if anchor is None else min(edges[anchor]+intra, edges[anchor+1]-1)
            offset = min(offset, max(0, edges[-1]-120*scale))
        visible = [i for i in range(len(data)) if edges[i+1] > offset and edges[i] < offset+120*scale]
        # The failed tick publishes no order. Native state and the screen
        # translation have advanced, but the first confirmed rank and all
        # controls stay put until the very next (input-free) tick.
        if conflict:
            ranks = [data.index(k) for k in old]
        else:
            first = visible[0] if visible else 0
            start, limit = max(first-1, 0), min(visible[-1]+2, len(data)) if visible else 0
            ranks = sorted(set(range(start, limit)) | ({data.index(target)} if focused else set()))
        keys = [data[i] for i in ranks]
        # Width is a cross-axis maximum, not the viewport. The reference
        # scans all rows even though the production solve is sparse.
        width = (max(map(breadth, data), default=0)+1)//2
        gaps = [(logical[b]-logical[a], max(map(breadth, data[a:b])))
                for a, b in zip([0] + [i+1 for i in ranks], ranks + [len(data)]) if b > a]
        live = len(keys)
        nodes = live+1+len(gaps)
        peak = max(peak, live)
        peak_nodes = max(peak_nodes, nodes)
        new = [k for k in keys if k not in old]
        for k in new:
            mounts += 1
            tags[k] = mounts
        rebound = min(len(new), len(set(old)-set(keys)))
        host_peak = max(host_peak, live)
        allocated += live if reconnect else len(new)-rebound
        recycled += rebound
        style = {k: (half_pixels(heights[k]), breadth(k)) for k in keys}
        rect = {k: (edges[i], edges[i+1]-edges[i], (breadth(k)+1)//2)
                for i, k in zip(ranks, keys)}
        if reconnect:
            # Same tree, clean layout cache, new frame baseline.
            solves += 1
        elif style != old_style or gaps != old_gaps or old != keys:
            solves += 1
            cached = sum(old_style.get(k) == style[k] for k in keys)
            cached += sum(x == y for x, y in zip(gaps, old_gaps))
            hits += cached
            misses += nodes-cached
        changed = (edges[-1] != old_total or width != old_width) + sum(old_rect.get(k) != rect[k] for k in keys)
        resized = sum(k in old_rect and old_rect[k][1:] != rect[k][1:] for k in keys)
        values = [k for k in keys if k in new or chars.get(k) != old_chars.get(k)]
        correction = offset != reported
        order = reconnect or old != keys
        if reconnect:
            changed, values = 1+live, keys
        count = changed + len(values) + order + (correction or step == 0)
        called = int(count != 0)
        if called:
            commands += count
            if not reject:
                commits += 1
                boxes += changed
                host_boxes += changed
                host_writes += len(values)
                if not reconnect:
                    writes += len(values)
            size += 32 + order*(8+8*live) + changed*64 + (correction or step == 0)*24
            size += sum(48 if k in chars or (k == target and text) else 40 for k in values)
        old_gaps, old_style = gaps, style
        if reject:
            if keys != old or offset != 170*scale or reported != 120*scale:
                fail('unexpected rejected W4 candidate', True)
        else:
            old, old_rect, old_chars = keys, rect, chars.copy()
            old_total, old_width = edges[-1], width
        display = reported if reject else offset
        if android:
            counters = re.fullmatch(r'(.+) android=([0-9]+(?:,[0-9]+){8})', line)
            if not counters:
                fail(f'unknown Android counters {line!r}', True)
            current, measured, snapshots, decisions, scrolls, corrected, asks, measured_tree, laid_out = (
                map(int, counters[2].split(',')))
            # An exact frame is required for every entrant and size change.
            # Field-local checks on the device also distinguish pure moves
            # from unrelated EditText work in a frame that does real work.
            minimum = 0 if reject else live if reconnect else len(new) + resized
            mutation = not reject and (order or changed > 0)
            idle = not snapshot and not mutation and not values
            explicit = not reject and correction and bool(data)
            decision_delta = decisions - decisions_before
            if (current < layouts + minimum or measured < measures + minimum or snapshots != edits
                    or (decision_delta < 1 if action in (-5, -6, -7, -10, -14) else decision_delta != 0)
                    or scrolls != inputs-edits-scroll_base or corrected != corrections + explicit
                    or asks < requests + (0 if reject or reconnect else resized)
                    or measured_tree < passes + int(mutation) or laid_out < traversals + int(mutation)
                    or (idle and (current, measured, asks) != (layouts, measures, requests))):
                fail(f'unexpected Android work {line!r}')
            layouts, measures, corrections, decisions_before = current, measured, corrected, decisions
            requests, passes, traversals = asks, measured_tree, laid_out
            line = counters[1]
        elif device_scale:
            counters = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)', line)
            if not counters:
                fail(f'unknown UIKit counters {line!r}', True)
            current, measured, snapshots, decisions, scrolls, corrected = map(int, counters.groups()[1:])
            # These fixed-size fields need no intrinsic measurement on
            # update, including the visible and off-window tail changes.
            # Clearing content clamps UIScrollView to zero as soon as its
            # size changes. The wire command is present but no setter runs.
            explicit = not reject and correction and bool(data)
            decision_delta = decisions - decisions_before
            if (current < max(layouts, allocated) or measured < measures or snapshots != edits
                    or (decision_delta < 1 if action in (-5, -6, -7, -10, -14) else decision_delta != 0)
                    or ((editing or action <= -101) and measured != measures)
                    or scrolls != inputs-edits-scroll_base or corrected != corrections + explicit
                    or (not called and not snapshot and (current != layouts or measured != measures))):
                fail(f'unexpected UIKit work {line!r}')
            layouts, measures, corrections, decisions_before = current, measured, corrected, decisions
            line = counters[1]
        match = re.search(r' stats=([0-9,]+)$', line)
        if not match or len(match[1].split(',')) != 43:
            fail(f'unknown window counters {line!r}', True)
        counters = list(map(int, match[1].split(',')))
        actual_probes = counters[35]
        # For contiguous dirty positions, count intersected parent ranges
        # at each power of two. A removed tail may leave a partial pair.
        length = len(data)
        levels = (length-1).bit_length() if length else 0
        span = {-101: (0, length), -102: (0, 1), -103: (n, n+1),
                -104: (2, length), -105: (3, n//2+1), -106: (n//2, length),
                -107: (n-1, n), -108: (0, n), -110: (3, 4), -111: (0, length),
                -113: (n, n+1), -114: (1, 2), -115: (length, length),
                -116: (1, length), -117: (length-1, length),
                -118: (n, n+1), -119: (2, 3), -120: (2, 3),
                -121: (n, n+1), -122: (n, n+1), -123: (0, length),
                -124: (0, length), -125: (0, length), -126: (3, 4)}
        a, b = (0, n) if step == 0 else span.get(action, (0, 0))
        for power in range(1, levels+1):
            block = 1 << power
            width_updates += (b + block - 1)//block - a//block
        if step == 0 or retry or action >= 0 or action in (-3, -14) or (action <= -101 and action != -109):
            projected += live
            if not len(gaps) <= counters[41]-width_reads <= 2*(levels+1)*len(gaps):
                fail(f'width lookup outside logarithmic bound {line!r}')
            width_reads = counters[41]
            if not int(bool(data)) <= actual_probes-probes <= len(data).bit_length():
                fail(f'window lookup outside logarithmic bound {line!r}')
            probes = actual_probes
        stats = [1, inputs, writes+edits, 0, solves, hits, misses, boxes, commands,
                 size, commits, 7+3*live+len(gaps), 1+live, 1+live, nodes, 0, 0,
                 mounts, batches, reorders, 1, live, 0, int(pending), splices, sets, replaces, clears,
                 refused, mounts-live, int(not live), 1+live, 1+live, 0, indexed, probes,
                 projected, peak, peak_nodes, len(gaps), data[first] if data else 0, width_reads, width_updates]
        rows = '/'.join(f'{k}:{tags[k]}:{y}:{h}:{w}:{y-display}{detail(k)}'
                        for k, (y, h, w) in old_rect.items())
        work = [called, 0, host_boxes, host_writes, allocated, recycled, rebound, host_peak]
        expected = (f'{name} n={n} step={step} action={action} offset={display} '
                    f'content={old_width},{old_total} rows={rows} work=' +
                    ','.join(map(str, work)) + ' stats=' + ','.join(map(str, stats)))
        if line != expected:
            fail(f'unexpected {name} record {line!r}, expected {expected!r}')
    events = 1 << (1 + native['EditorEvent'].index('EDITOR_SCROLL'))
    if editing:
        events |= 1 << (1 + native['EditorEvent'].index('EDITOR_SNAPSHOT'))
    commands = mask(native['EditorCommand'])
    close = f'{name}Close n={n} clean=1' if device_scale else (
        f'{name}Close n={n} events={events} invalid={events} commands={commands} rejected={commands} clean=1')
    if records[-1] != close:
        fail(f'missing {name} teardown or wire coverage n={n}')
    if device_scale:
        device = 'Android' if android else 'UIKit'
        print(f'{device} {name} n={n} scale={scale} layouts={layouts+old_layouts} measures={measures+old_measures} scrolls={inputs-edits} snapshots={edits}')
    print(f'K1/K2 {name} n={n} passed={len(actions)} failed=0 unknown=0 peak={peak} nodes={peak_nodes} '
          f'allocations={allocated+old_allocations} recycled={recycled+old_reuse} probes={probes} projected={projected} indexed={indexed} '
          f'widthReads={width_reads} widthUpdates={width_updates}')


def check_edges(log):
    # The fourth row starts at (48 + 48.5 + 48) * 3 = 433.5,
    # snapped up to 434. Equality at the viewport bottom is not visible.
    rows = [line for line in log.splitlines() if line.startswith('PixelEdge')]
    expected = [f'PixelEdge n={n} px={px} y4={434-px} keys=1,2,3,4' + (',5' if px > 74 else '')
                for n in (32, 1000, 10000) for px in (73, 74, 75, 74, 73)]
    if rows != expected:
        fail(f'wrong or missing physical edge rows {rows}', len(rows) != len(expected))
    print(f'PixelEdge passed={len(rows)} failed=0 unknown=0')


def check_publication(log, device=False):
    rows = [line for line in log.splitlines() if line.startswith('Publication')]
    # Inputs are delivered during refusal, before retry, during successful
    # retry, after release, or during direct success. Only the last three
    # leave a queue after publication. The device hosts sample focus and blur separately.
    expected = []
    for scale in (2, 3):
        for stage in range(5):
            for source, event in ((128, 1), (128, 2), (101, 1), (101, 3), (101, 4), (128, 5), (101, 6)):
                moved = source == 128
                stale = moved and stage == 3
                front = event in (2, 5) and not stale
                edit = event not in (2, 3) and not stale
                queued = 0 if stale or stage < 2 else 1 + int(event >= 4) + 2 * int(device and moved and edit)
                version = (2 if device and not moved else 3) if edit else int(not moved)
                offset = (0 if front else 1424) if moved else (170 if event == 1 else 61)
                y = (0 if front else 1495.5) if moved else 146.5
                expected.append(f'Publication scale={scale} stage={stage} source={source} input={event} '
                                f'queued={queued} offset={offset} key={2 if moved else 3} '
                                f'y={int(y * scale + .5)} version={version}')
    if len(rows) != len(expected):
        fail(f'incomplete or extra publication records {len(rows)} of {len(expected)}', True)
    for actual, reference in zip(rows, expected):
        if actual != reference:
            fail(f'unexpected publication record {actual!r}, expected {reference!r}')
    print(f'Publication passed={len(rows)} failed=0 unknown=0')


def check(log):
    native, patches = population()
    for line in log.splitlines():
        if re.match(r'^(?:KE|E)\d', line) and not re.match(r'^(?:E[1-4]|KE[23])(?:Close|Invalid|Duplicate|Submit)? ', line):
            fail(f'unknown editor record {line!r}', True)
    # E1 is the fully mounted dialect. W1 adds the scroll event and
    # anchored offset command. Do not let a new unclassified opcode escape.
    if (native['EditorEvent'] != ['EDITOR_SNAPSHOT', 'EDITOR_MOVE', 'EDITOR_SCROLL'] or
            native['EditorCommand'] != ['EDITOR_ORDER', 'EDITOR_BOX', 'EDITOR_VALUE', 'EDITOR_WINDOW']):
        fail(f'unknown editor protocol {native!r}', True)
    events = mask(native['EditorEvent'][:-1])
    commands = mask(native['EditorCommand'][:-1])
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
    check_window(log, native)
    check_edges(log)
    check_publication(log)
    for name, members in native.items():
        print(f'K2 {name} passed={len(members)} failed=0 unknown=0', *members)
    check_batches(log, patches)
    check_edits(log)
    print('K2 edit teardown passed=3 failed=0 unknown=0')
    print('M-01 groups=3 (identity, rejection and exit, protocol and work)')


def check_ios(log):
    native, _ = population()
    modes = {2: [], 0: []}
    scales = {2: 2}
    coast = []
    for line in log.splitlines():
        if not line.startswith('BasisWindow'):
            continue
        if line.startswith('BasisWindow coast '):
            coast.append(line)
            continue
        frame = re.fullmatch(r'BasisWindow mode=([02]) scale=([23]) (W(?:1|2|2Width|2Pixel|3Commit|3Cancel|3Refusal|4Head|4Batch)(?:Close)? .+)', line)
        if not frame:
            fail(f'unknown UIKit frame {line!r}', True)
        mode, scale = map(int, frame.groups()[:2])
        if scales.setdefault(mode, scale) != scale:
            fail(f'inconsistent display scale {line!r}')
        modes[mode].append(frame[3])
    for mode, frames in modes.items():
        if not frames:
            fail(f'missing UIKit mode {mode}', True)
        check_window('\n'.join(frames), native, scales[mode])
    check_edges(log)
    check_publication(log, device=True)
    gesture = re.fullmatch(r'BasisWindow coast 1 (\d+) (\d+) 1 (\d+) 0 (\d+) (\d+\.\d+)', '\n'.join(coast))
    if not gesture:
        fail(f'missing or invalid UIKit deceleration {coast!r}', True)
    samples, batches, reused, first = map(int, gesture.groups()[:4])
    y = float(gesture[5])
    if not (samples >= batches >= 2 and reused > 0 and first > 1 and y > 48):
        fail(f'no window updates during UIKit deceleration {coast!r}')
    print(f'UIKit gesture drag=1 samples={samples} batches={batches} reused={reused} first={first} offset={y}')


def check_android(log):
    native, _ = population()
    modes = {2: [], 3: []}
    coast, density = [], []
    for line in log.splitlines():
        if not line.startswith('BasisWindow'):
            continue
        if line.startswith('BasisWindow coast '):
            coast.append(line)
        elif line.startswith('BasisWindow density='):
            density.append(line)
        else:
            frame = re.fullmatch(r'BasisWindow scale=([23]) (W\w* .+)', line)
            if not frame:
                fail(f'unknown Android frame {line!r}', True)
            modes[int(frame[1])].append(frame[2])
    for scale, frames in modes.items():
        check_window('\n'.join(frames), native, scale, android=True)
    check_edges(log)
    check_publication(log, device=True)
    physical = re.fullmatch(r'BasisWindow density=(\d+\.\d+) edges=56 clean=1', '\n'.join(density))
    if not physical or not 0 < float(physical[1]) <= 64:
        fail(f'unknown Android density replay {density!r}', True)
    gesture = re.fullmatch(r'BasisWindow coast 1 (\d+) (\d+) (\d+) 0 (\d+) (\d+)', '\n'.join(coast))
    if not gesture:
        fail(f'missing or invalid Android deceleration {coast!r}', True)
    samples, batches, reused, first, y = map(int, gesture.groups())
    if not (samples >= batches >= 2 and reused > 0 and first > 1 and y > 48*float(physical[1])):
        fail(f'no window updates during Android deceleration {coast!r}')
    print(f'Android density={physical[1]} edges=56 fling=1 samples={samples} batches={batches} '
          f'reused={reused} first={first} offset={y}')


if sys.argv[1] == '--android':
    check_android(Path(sys.argv[2]).read_text())
elif sys.argv[1] == '--ios':
    check_ios(Path(sys.argv[2]).read_text())
else:
    check(Path(sys.argv[1]).read_text())
