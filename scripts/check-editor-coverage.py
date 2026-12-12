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


def check_window(log, native, ios_scale=None):
    """Reference works on physical edges, scanning the full source.
    Only the reference sees all rows on a scroll. Both replays additionally
    check committed frames, physical identity, editing values, and N=32
    against a newly built full LayoutEngine inside the fixture.
    """
    records = [line for line in log.splitlines() if line.startswith('W')]
    actions = [-1, -1, 96, 122, 965, -2, 122, 0]
    sizes = (32, 1000, 10000)
    if len(records) != len(sizes)*(len(actions)+1):
        fail(f'missing or extra window records: {len(records)}', True)
    scale = ios_scale or 2

    def snap(half_points):
        return (half_points * scale + 1) // 2

    for n in sizes:
        half_points = 0
        edges = [0]
        for key in range(1, n+1):
            half_points += 96 if key % 2 else 97
            edges.append(snap(half_points))
        layouts = measures = 0
        old = []
        tags = {}
        offset = inputs = mounts = boxes = commits = commands = size = hits = misses = 0
        peak = peak_nodes = projected = probes = allocated = recycled = 0
        for step, action in enumerate(actions):
            line = records.pop(0)
            if not line.startswith(f'W1 n={n} step={step} action={action} '):
                fail(f'unknown window record {line!r}', True)
            if action >= 0:
                offset = snap(action)
                inputs += 1
            visible = [k for k in range(1, n+1)
                       if edges[k] > offset and edges[k-1] < offset+120*scale]
            keys = list(range(max(1, visible[0]-1), min(n, visible[-1]+1)+1))
            gaps = (keys[0] > 1) + (keys[-1] < n)
            live = len(keys)
            nodes = live+1+gaps
            peak = max(peak, live)
            peak_nodes = max(peak_nodes, nodes)
            new = [k for k in keys if k not in old]
            for k in new:
                mounts += 1
                tags[k] = mounts
            rebound = min(len(new), len(set(old)-set(keys)))
            allocated += len(new)-rebound
            recycled += rebound
            called = int(keys != old)
            if called:
                # A new order changes both the root's child list and every
                # omitted stretch on this trace. Retained rows are cache hits.
                commits += 1
                hits += live-len(new)
                misses += 1+gaps+len(new)
                boxes += len(new) + (step == 0)
                commands += 1+2*len(new)+2*(step == 0)
                size += 32 + 8 + 8*live + (64+40)*len(new) + (64+24)*(step == 0)
            old = keys
            if ios_scale:
                counters = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)', line)
                if not counters:
                    fail(f'unknown UIKit counters {line!r}', True)
                current, measured, snapshots, decisions, scrolls, corrections = map(int, counters.groups()[1:])
                if (current < max(layouts, allocated) or measured < measures or snapshots or decisions
                        or scrolls != inputs or corrections
                        or (not called and (current != layouts or measured != measures))):
                    fail(f'unexpected UIKit work {line!r}')
                layouts, measures = current, measured
                line = counters[1]
            match = re.search(r' stats=([0-9,]+)$', line)
            if not match or len(match[1].split(',')) != 41:
                fail(f'unknown window counters {line!r}', True)
            actual_probes = int(match[1].split(',')[35])
            if step == 0 or action >= 0:
                projected += live
                if not 1 <= actual_probes-probes <= n.bit_length():
                    fail(f'window lookup outside logarithmic bound {line!r}')
                probes = actual_probes
            # Active runtime and engine diagnostics, allocation high water,
            # projection counters and the actual first visible business key.
            stats = [1, inputs, mounts, 0, commits, hits, misses, boxes, commands,
                     size, commits, 7+3*live+gaps, 1+live, 1+live, nodes, 0, 0,
                     mounts, 0, 0, 1, live, 0, 0, 0, 0, 0, 0, 0, mounts-live, 0,
                     1+live, 1+live, 0, n, probes, projected, peak, peak_nodes, gaps, visible[0]]
            rows = '/'.join(f'{k}:{tags[k]}:{edges[k-1]}:{edges[k]-edges[k-1]}:{320*scale}:{edges[k-1]-offset}'
                            for k in keys)
            work = [called, 0, boxes, mounts, allocated, recycled, rebound, peak]
            expected = (f'W1 n={n} step={step} action={action} offset={offset} content={320*scale},{edges[-1]} '
                        f'rows={rows} work=' + ','.join(map(str, work)) + ' stats=' + ','.join(map(str, stats)))
            if line != expected:
                fail(f'unexpected W1 record {line!r}, expected {expected!r}')
        events = 1 << (1 + native['EditorEvent'].index('EDITOR_SCROLL'))
        commands = mask(native['EditorCommand'])
        close = f'W1Close n={n} clean=1' if ios_scale else (
            f'W1Close n={n} events={events} invalid={events} commands={commands} rejected={commands} clean=1')
        if records.pop(0) != close:
            fail(f'missing W1 teardown or wire coverage n={n}')
        if ios_scale:
            print(f'UIKit W1 n={n} scale={scale} layouts={layouts} measures={measures} scrolls={inputs}')
        print(f'K1/K2 W1 n={n} passed={len(actions)} failed=0 unknown=0 peak={peak} nodes={peak_nodes} '
              f'allocations={allocated} recycled={recycled} probes={probes} projected={projected}')


def check_edges(log):
    # The fourth row starts at (48 + 48.5 + 48) * 3 = 433.5,
    # snapped up to 434. Equality at the viewport bottom is not visible.
    rows = [line for line in log.splitlines() if line.startswith('PixelEdge')]
    expected = [f'PixelEdge n={n} px={px} y4={434-px} keys=1,2,3,4' + (',5' if px > 74 else '')
                for n in (32, 1000, 10000) for px in (73, 74, 75, 74, 73)]
    if rows != expected:
        fail(f'wrong or missing physical edge rows {rows}', len(rows) != len(expected))
    print(f'PixelEdge passed={len(rows)} failed=0 unknown=0')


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
        frame = re.fullmatch(r'BasisWindow mode=([02]) scale=([23]) (W1(?:Close)? .+)', line)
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
    gesture = re.fullmatch(r'BasisWindow coast 1 (\d+) (\d+) 1 (\d+) 0 (\d+) (\d+\.\d+)', '\n'.join(coast))
    if not gesture:
        fail(f'missing or invalid UIKit deceleration {coast!r}', True)
    samples, batches, reused, first = map(int, gesture.groups()[:4])
    y = float(gesture[5])
    if not (samples >= batches >= 2 and reused > 0 and first > 1 and y > 48):
        fail(f'no window updates during UIKit deceleration {coast!r}')
    print(f'UIKit gesture drag=1 samples={samples} batches={batches} reused={reused} first={first} offset={y}')


if sys.argv[1] == '--ios':
    check_ios(Path(sys.argv[2]).read_text())
else:
    check(Path(sys.argv[1]).read_text())
