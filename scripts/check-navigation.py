"""N1/N2/N3/N4. Check each ordinary article host against the frozen input and frame rules."""
import ast
from pathlib import Path
import re
import sys
import time

sys.dont_write_bytecode = True
from protocol_types import EDITOR_VOCABULARY, c_variants, moon_variants


def fail(reason, unknown=False):
    sys.exit(f'navigation passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')


def discover(source, log):
    if source not in ('moon', 'c11', 'ios', 'android'):
        fail(f'unknown source {source}', True)
    native = {'Editor' + k: v for k, v in c_variants('Editor').items()}
    resolved = moon_variants('src/app/editor_protocol.mbt', ['EditorEvent', 'EditorCommand'], 'EDITOR')
    if native != resolved or native != EDITOR_VOCABULARY:
        fail(f'unclassified protocol {native} {resolved}', True)
    if source == 'moon':
        cases = re.findall(r'^\[fluxionlab/basis\] test app/navigation_wbtest.mbt:\d+ \("(.+)"\) ok$', log, re.M)
        if sorted(cases) != ['N1 host replacement retains only the accepted page and pending edits',
                             'N1 invalid callbacks and malformed navigation do not publish',
                             'N1 preview owns a page until the host confirms',
                             'N1 shared article replay', 'N2 shared drawer replay',
                             'N3 shared edit and rejection replay',
                             'N4 outer navigation extents survive unchanged list geometry',
                             'N4 shared interruption replacement and teardown replay']:
            fail(f'missing or unknown MoonBit navigation test {cases}', True)
    elif source == 'ios':
        results = [case for line in log.splitlines() if line.startswith('XCTest discovered ')
                   for case in ast.literal_eval(line.removeprefix('XCTest discovered '))]
        expected_tests = ['ArticleTests/testArticle', 'NavigationTests/testNavigation',
                          'WindowGestureTests/testArticleEdge']
        if sorted(results) != [(case, 'Passed') for case in expected_tests]:
            fail(f'missing or unknown iOS article test {results}', True)
    elif source == 'c11' and log.splitlines().count('Standalone article rows=32 image=288x96 edits=1 actions=1 clean=1') != 1:
        fail('missing ordinary article', True)

    if source == 'c11' and log.splitlines().count('Drawer submit callback inputs=5 mounts=2 closes=1 clean=1') != 1:
        fail('missing drawer callback check', True)
    if source in ('ios', 'android'):
        # Ordinary entry, separate from the fixed-size N1/N2 replay host.
        # iOS has six terminals per recognizer. Android has five touch starts
        # and respectively 0/2/1 system starts. A drawer then exits to detail.
        routes = [(6, 1), (7, 2), (7, 2)] if source == 'ios' else [
            (5, 1), (7, 1), (6, 1), (6, 2), (8, 2), (7, 2)]
        actual = [line for line in log.splitlines() if line.startswith('Article back ')]
        if actual != [f'Article back route={i} starts={starts} removed={removed}'
                      for i, (starts, removed) in enumerate(routes)]:
            fail(f'missing or incorrect ordinary back routes {actual}', True)
    # Earlier dialects are exercised by the E, W and A gates. Require concrete
    # back-event and navigation-command observations for every later variant.
    events, commands = native['EditorEvent'], native['EditorCommand']
    back = [events.index('EDITOR_BACK' + phase) + 1
            for phase in ('START', 'PROGRESS', 'CANCEL', 'COMMIT')]
    nav = commands.index('EDITOR_NAVIGATION') + 1
    drawer = events.index('EDITOR_OPENDRAWER') + 1
    if back + [drawer] != list(range(events.index('EDITOR_DECODED') + 2, len(events) + 1)) or \
            nav != len(commands) or nav != commands.index('EDITOR_ILLUSTRATION') + 2:
        fail('unclassified navigation extension', True)
    start, progress, cancel, commit = back
    expected = [(0, 0, 0), (4, 0, 0), (5, 0, 0), (4, 0, 0), (6, 0, 0),
                (start, 1, 0), (progress, 1, 50), (cancel, 1, 0), (-1, 0, 0),
                (start, 2, 0), (progress, 2, 50), (commit, 2, 0), (-1, 0, 0), (-2, 0, 0)]
    source_table = Path('src/app/navigation_wbtest.mbt').read_text()
    tables = re.findall(r'^let n1 : [^=]+ = (\[[^\]]*\])', source_table, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != expected:
        fail('changed or missing input', True)
    print(f'N1 {source} types events={len(events)} commands={len(commands)} back={back} navigation={nav}')
    modal = [(0, 0, 0), (3, 0, 48), (12, 0, 0), (drawer, 0, 0),
             (start, 1, 0), (progress, 1, 50), (cancel, 1, 0),
             (start, 2, 0), (progress, 2, 75), (commit, 2, 0), (drawer, 0, 0),
             (start, 3, 0), (progress, 3, 50), (cancel, 3, 0),
             (-3, 4, 0), (-3, 5, 0), (-1, 0, 0), (-2, 0, 0)]
    tables = re.findall(r'^let n2 : [^=]+ = (\[[^\]]*\])', source_table, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != modal:
        fail('changed or missing drawer input', True)
    snapshot, move, scroll, activate = [events.index('EDITOR_' + op) + 1
                                        for op in ('SNAPSHOT', 'MOVE', 'SCROLL', 'ACTIVATE')]
    editing = [(0, 0, 0), (snapshot, 3, 0), (snapshot, 3, 1), (move, 3, 3), (scroll, 0, 48),
               (activate, 0, 0), (drawer, 0, 0), (progress, 1, 25), (commit, 1, 0),
               (start, 1, 0), (progress, 1, 50), (-4, 1, 25), (-5, 1, 0), (-6, 1, 0),
               (-7, 1, 101), (-7, 1, -1), (cancel, 1, 0), (commit, 1, 0),
               (start, 2, 0), (cancel, 1, 0), (commit, 1, 0), (progress, 2, 75),
               (-8, 2, 0), (-1, 0, 0), (-9, 2, 0), (-12, 3, 0),
               (-10, 4, 50), (commit, 4, 0), (-11, 4, 75), (-2, 0, 0)]
    tables = re.findall(r'^let n3 : [^=]+ = (\[[^\]]*\])', source_table, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != editing:
        fail('changed or missing edit input', True)
    # Every N4 case starts cold and must reach the very same edit and
    # detail publication as N3. Reuse transaction 1 on the replacement to
    # make a stale terminal distinguishable only by its original generation.
    drag = [(start, 1, 0), (progress, 1, 50)]
    half = [(drawer, 0, 0)] + drag
    rejected = half + [(-8, 1, 0)]
    replacement = [(start, 1, 0), (-16, 1, 0), (commit, 1, 0)]
    recovery = {
        'n4': drag + [(-13, 0, 0), (-14, 0, 0), (cancel, 1, 0),
                      (start, 2, 0), (progress, 2, 50), (-15, 0, 0), (-16, 2, 0)] + replacement,
        'n4_half': half,
        'n4_refused': rejected,
        'n4_replace': rejected + [(-15, 0, 0), (-16, 1, 0)] + replacement + [(-3, 2, 0)],
        'n4_repeat': drag + [(7, 1, 0), (8, 0, 0), (commit, 1, 0), (drawer, 0, 0), (-3, 2, 0),
                             (-3, 3, 0), (activate, 0, 0), (drawer, 0, 0), (-3, 4, 0), (-3, 5, 0)]
    }
    traces = []
    for name, suffix in recovery.items():
        trace = editing[:6] + suffix + [(-2, 0, 0)]
        tables = re.findall(r'^let ' + name + r' : [^=]+ = (\[[^\]]*\])', source_table, re.M)
        if len(tables) != 1 or ast.literal_eval(tables[0]) != trace:
            fail(f'changed or missing recovery input {name}', True)
        traces.append(trace)
    return expected, modal, editing, traces, 1 << nav


def handover(records):
    # Retain c1 examples 0..10, then cover rejected open, accepted close,
    # pending open and a pending edit interleaved with a stale gesture.
    inputs = [(0, 0, 0), (16, 0, 0), (17, 0, 0), (19, 0, 0), (16, 1, 0), (17, 1, 0),
              (19, -1, 0), (0, 0, 2), (0, 0, 1), (0, 0, -1), (18, 0, 0),
              (12, -1, 2), (19, 1, -1), (12, 0, 0), (20, 0, -1)]
    if len(records) != len(inputs):
        fail(f'missing or extra handover record {len(records)}', True)
    for case, ((op, old, middle), line) in enumerate(zip(inputs, records)):
        mounted = int(op != 12 or old != 0)
        closed = int(op == 19 and old == 1)
        retained = int(op != 12 and not closed)
        expected = (f'N1 handover case={case} input={op},{old},{middle} page={retained} tx={retained} '
                    f'edit={int(op == 20)} mounts={mounted} closes={closed} disposals={mounted-retained} '
                    f'feedback={closed} clean=1')
        if line != expected:
            fail(f'wrong handover {line}, expected {expected}')
    return len(inputs)


def check(source, log):
    data, modal, editing, recovery, navigation = discover(source, log)
    rows = [line for line in log.splitlines() if re.match(r'^N\d', line)]
    platform = source in ('ios', 'android')
    extra = 0
    if not platform:
        extra = handover([line for line in rows if line.startswith('N1 handover ')])
        rows = [line for line in rows if not line.startswith('N1 handover ')]
    drawers = [line for line in rows if line.startswith('N2 ')]
    rows = [line for line in rows if not line.startswith('N2 ')]
    edits = [line for line in rows if line.startswith('N3 ')]
    rows = [line for line in rows if not line.startswith('N3 ')]
    recovered = [line for line in rows if line.startswith('N4 ')]
    rows = [line for line in rows if not line.startswith('N4 ')]
    if len(edits) != 2*len(editing):
        fail(f'missing or extra edit record {len(edits)}', True)
    if len(rows) != 2*len(data) or len(drawers) != 2*len(modal):
        fail(f'missing or extra navigation record {len(rows)}', True)
    for cap in (0, 1):
        sequence = base = count = size = 0
        first = owner = baseline = traversal = None
        for i, (op, _, _) in enumerate(data):
            line = rows[cap*len(data) + i]
            if op == -2:
                if line != f'N1 exit cap={cap} clean=1 retired=2 feedback={cap}':
                    fail(f'wrong exit {line}')
                continue
            # Prefix fields are positional to reject duplicate, missing or
            # unrecognized diagnostics, including extra rows inside a group.
            match = re.fullmatch(r'(.*) row=([-0-9,]+) work=([-0-9,]+) native=([-0-9,]+)', line)
            if not match:
                fail(f'unrecognized frame {line}', True)
            prefix, row, work, host = match.groups()
            row, work, host = [list(map(int, field.split(','))) for field in (row, work, host)]
            if len(row) != 13 or len(work) != 57 or len(host) != (6 if platform else 4):
                fail(f'unknown counter schema {line}', True)
            live = int(4 <= i <= 10)
            closed = int(i >= 11)
            start = int(i >= 4)
            tx = 1 if i in (5, 6) else 2 if i in (9, 10) else 0
            half = int(i in (6, 10))
            calls = int(op != -1)
            flags = 3 if i in (1, 3) else 1
            sequence += op > 0
            base += calls
            mask = 62 if i == 0 else (32 if i <= 4 else 0) | (navigation if calls and i >= 4 else 0)
            expected = (f'N1 frame cap={cap} step={i} op={op} calls={calls} mask={mask} flags={flags} '
                        f'page={live},{tx},{50*half},{195*half},{4*live} feedback={closed*cap} offset=0')
            if prefix != expected:
                fail(f'wrong presentation {prefix}, expected {expected}')

            # 715 points below the bar cover 15 rows, plus one prefetched.
            # Order, toolbar, column, boxes, values, initial offset. Subsequent
            # batches carry a toolbar and/or one transform, never editor work.
            if i == 0:
                count = 4 + 2*16
                size = 32 + (8 + 8*16) + 64 + 17*64 + 9*48 + 7*56 + 24
                first, baseline = row, work.copy()
                if row[:2] != [1, 1] or min(row[2:6]) < 0 or row[6:] != [0, 0, 0, -1, -1, 0, 4]:
                    fail(f'wrong initial edit {row}')
                if (min(work[55:]) < 0 or work[55:] == row[2:4] or work[:8] != [1, 0, 18, 1, 1, 0, 24, 20] or
                        work[11:23] != [65, 20, 21, 23, 0, 0, 18, 0, 0, 1, 16, 0] or
                        work[23:35] != [0, 0, 0, 0, 0, 0, 2, 0, 17, 17, 0, 32] or
                        work[35:43] != [12, 34, 18, 25, 1, 1, 0, 31]):
                    fail(f'wrong initial resources {work}')
            elif calls:
                count += (i <= 4) + (i >= 4)
                size += 32 + 64*(i <= 4) + 32*(i >= 4) + 8*(i == 4)
            if i == 4:
                owner = work[51:53]
                if min(owner) < 0 or owner in (row[2:4],work[55:]):
                    fail(f'missing page scope {owner}')
            ref = baseline.copy()
            ref[1] = sequence
            ref[8:12] = [count, size, base, baseline[11] + live]
            ref[43:55] = [start, 1, 1 + min(i, 4), 0, 0, start, closed, closed,
                        *(owner if live else [-1, -1]), live, tx]
            decisions = int(i >= 5) + int(i >= 9) if platform else 0
            if work != ref or row != first or host[:4] != [2, 17, 16, decisions]:
                fail(f'wrong lifecycle or work {line} expected row={first} work={ref}')
            if platform:
                # Compare actual native measurement and layout counters. View
                # installation/removal can trigger an ancestor traversal.
                if host[4] < 0 or host[5] <= 0 or (source == 'android' and host[4] <= 0):
                    fail(f'missing native work {line}')
                if traversal and (any(a < b for a, b in zip(host[4:], traversal))
                                  or (i not in (4, 11) and host[4:] != traversal)):
                    fail(f'unexpected native traversal {traversal} -> {host[4:]} at {line}')
                traversal = host[4:]
    if not platform:
        print(f'K2 N1 handover {source} passed={extra} failed=0 unknown=0 cases=0..{extra-1}')
    check_drawers(source, drawers, modal, navigation)
    check_edits(source, edits, editing, navigation)
    check_recovery(source, recovered, recovery, edits, len(editing), navigation)
    return len(rows)+extra, len(drawers), len(edits), len(recovered)


def check_drawers(source, rows, modal, navigation):
    platform = source in ('ios', 'android')
    for cap in (0, 1):
        count = 4 + 2*16
        size = 32 + (8 + 8*16) + 64 + 17*64 + 9*48 + 7*56 + 24
        sequence = base = decisions = 0
        traversal = previous_drawer = None
        for i, (op, _, _) in enumerate(modal):
            line = rows[cap*len(modal) + i]
            if op == -2:
                if line != f'N2 exit cap={cap} clean=1 retired=2 feedback={3*cap}':
                    fail(f'wrong exit {line}')
                continue
            match = re.fullmatch(r'(.*) row=([-0-9,]+) work=([-0-9,]+) native=([-0-9,]+)', line)
            if not match:
                fail(f'unrecognized frame {line}', True)
            prefix, row, work, host = match.groups()
            row, work, host = [list(map(int, field.split(','))) for field in (row, work, host)]
            if len(row) != 13 or len(work) != 59 or len(host) != (6 if platform else 4):
                fail(f'unknown counter schema {line}', True)
            detail = int(2 <= i <= 14)
            drawer = 2 if 3 <= i <= 8 else 3 if 10 <= i <= 13 else 0
            tx = 1 if i in (4, 5) else 2 if i in (7, 8) else 3 if i in (11, 12) else 0
            pct = {5: 50, 8: 75, 12: 50}.get(i, 0)
            closed = (i >= 9) + (i >= 14) + (i >= 15)
            mounts = (i >= 2) + (i >= 3) + (i >= 10)
            calls = int(op != -1)
            sequence += 2 if op == -3 else int(op > 0)
            base += calls
            if platform and op in (16, -3):
                decisions += 1
            mask = 62 if i == 0 else 14 if i == 1 else calls*navigation
            expected = (f'N2 frame cap={cap} step={i} op={op} calls={calls} mask={mask} flags=1 '
                        f'page={detail},{tx},{pct},0,{4*detail} drawer={drawer},{320*pct//100} '
                        f'feedback={closed*cap} offset={48 if i else 0}')
            if prefix != expected:
                fail(f'wrong presentation {prefix}, expected {expected}')
            if i == 0:
                first, parent = row, work[55:57]
                if (row[:2] != [1, 1] or min(row[2:6] + parent) < 0 or parent == row[2:4] or
                        row[6:] != [0, 0, 0, -1, -1, 0, 4]):
                    fail(f'wrong drawer baseline {line}')
            elif i == 1:
                # One new prefetch row. All old fields remain in place.
                count += 3
                size += 32 + (8 + 8*17) + 64 + 56
            elif calls:
                count += 1
                size += 64 + 8*(i == 2)
            if i == 2:
                page_owner = work[51:53]
                if min(page_owner) < 0 or page_owner in (parent, first[2:4]):
                    fail(f'wrong detail scope {line}')
            if i in (3, 10):
                drawer_owner = work[57:]
                if min(drawer_owner) < 0 or drawer_owner in (page_owner, parent, first[2:4], previous_drawer):
                    fail(f'wrong drawer scope {line}')
                previous_drawer = drawer_owner
            scrolled = int(i > 0)
            active = mounts - closed
            ref = [1, sequence, 18+scrolled, 1, 1+scrolled, 17*scrolled, 24+4*scrolled, 20+scrolled,
                   count, size, base, 65+3*scrolled+active, 20+scrolled, 21+scrolled, 23+scrolled,
                   0, 0, 18+scrolled, 0, 0, 1, 16+scrolled, 0, 0, 0, 0, 0, 0, 0,
                   2, 0, 17+scrolled, 17+scrolled, 0, 32, 12+6*scrolled, 34+17*scrolled,
                   18, 25, 1, 1+scrolled, 0, 31, int(i>=2), 1, 1, 0, 0, mounts, closed, closed,
                   *(page_owner if detail else [-1, -1]), drawer or detail, tx, *parent,
                   *(drawer_owner if drawer else [-1, -1])]
            if row != first or work != ref or host[:4] != [2, 17+scrolled, 16+scrolled, decisions]:
                fail(f'wrong lifecycle or work {line} expected row={first} work={ref}')
            if platform:
                if host[4] < 0 or host[5] <= 0 or (source == 'android' and host[4] <= 0):
                    fail(f'missing native work {line}')
                if traversal and (any(a < b for a, b in zip(host[4:], traversal))
                                  or (i not in (1, 2, 3, 9, 10, 14, 15) and host[4:] != traversal)):
                    fail(f'unexpected native traversal {traversal} -> {host[4:]} at {line}')
                traversal = host[4:]


def check_edits(source, rows, trace, navigation):
    """K2. A native snapshot is already visible, a move changes two boxes,
    and scrolling one row adds just one new prefetched field. From there
    every attempt, including the refused one, is a single navigation record.
    """
    platform = source in ('ios', 'android')
    for cap in (0, 1):
        sequence = base = decisions = count = size = 0
        traversal = None
        for i, (op, _, _) in enumerate(trace):
            line = rows[cap*len(trace) + i]
            if op == -2:
                if line != f'N3 exit cap={cap} clean=1 retired=2 feedback={2*cap}':
                    fail(f'wrong edit exit {line}')
                continue
            match = re.fullmatch(r'(.*) edit=([-0-9,]+) row=([-0-9,]+) work=([-0-9,]+) native=([-0-9,]+)', line)
            if not match:
                fail(f'unrecognized edit frame {line}', True)
            edit, row, work, host = [list(map(int, field.split(','))) for field in match.groups()[1:]]
            if len(edit) != 18 or len(row) != 13 or len(work) != 59 or len(host) != (8 if platform else 4):
                fail(f'unknown edit schema {line}', True)

            moved, scrolled, rejected = int(i >= 3), int(i >= 4), int(i == 22)
            detail, drawer = int(5 <= i < 27), 2*int(6 <= i < 23)
            tx = 1 if 9 <= i < 16 else 2 if 18 <= i < 23 else 4 if i == 26 else 0
            pct = 50 if 10 <= i < 16 or i == 26 else 75 if i in (21, 22) else 0
            mounts = (i >= 5) + (i >= 6)
            closed = (i >= 23) + (i >= 27)
            mask = {0: 62, 3: 6, 4: 14}.get(i, navigation if i in (5,6,9,10,16,18,21,22,23,26,27) else 0)
            calls = int(mask != 0)
            sequence += 2 if op in (-8, -10, -12) else int(op > 0)
            base += calls - rejected
            decisions += int(platform and i in (9, 18, 25, 26))
            expected = (f'N3 frame cap={cap} step={i} op={op} calls={calls} mask={mask} flags=1 '
                        f'page={detail},{tx},{pct},{195 if i == 26 else 0},{4*detail} '
                        f'drawer={drawer},{320*pct//100 if drawer else 0} feedback={closed*cap} '
                        f'offset={48*scrolled} anchor={1+scrolled},0')
            if match[1] != expected:
                fail(f'wrong edit presentation {match[1]}, expected {expected}')

            if i == 0:
                count = 4 + 2*16
                size = 32 + (8 + 8*16) + 64 + 17*64 + 9*48 + 7*56 + 24
                first, identity, parent = row, edit[1:7], work[55:57]
                if (row[:2] != [1, 1] or row[6:] != [0, 0, 0, -1, -1, 0, 4] or
                        identity[:2] != [3, 3] or min(row[2:6] + identity[2:] + parent) < 0 or
                        identity[4:] == first[4:6] or parent == first[2:4] or
                        identity[2:4] in (first[2:4], parent)):
                    fail(f'wrong edit identities {line}')
            elif i == 3:
                count += 3
                size += 32 + (8 + 8*16) + 2*64
            elif i == 4:
                count += 3
                size += 32 + (8 + 8*17) + 64 + 56
            elif calls:
                count += 1
                size += 64 + 8*(i == 5)
            if i == 5:
                page_owner = work[51:53]
                if min(page_owner) < 0 or page_owner in (parent, first[2:4], identity[2:4]):
                    fail(f'wrong edit detail scope {line}')
            if i == 6:
                drawer_owner = work[57:]
                if min(drawer_owner) < 0 or drawer_owner in (parent, first[2:4], identity[2:4], page_owner):
                    fail(f'wrong edit drawer scope {line}')
            text = '行3·5' if i < 2 else '中🙂文'
            utf16 = text.encode('utf-16-le')
            units = [int.from_bytes(utf16[k:k+2], 'little') for k in range(0, len(utf16), 2)]
            snapshot = [96 + 48*moved, *identity, min(i, 2), int(i >= 2), 3*int(i >= 2),
                        -1, -1, int(i > 0), len(units), *units]
            if edit != snapshot or row != first:
                fail(f'wrong edit snapshot {line}, expected {snapshot} and {first}')
            # Work for one adjacent move, then one scroll. The callback in
            # submit is pending for exactly one tick, alongside the retry.
            ref = [1, sequence, 18+min(i, 2)+scrolled, 1, 1+moved+scrolled,
                   18*moved+17*scrolled, 24+2*moved+4*scrolled, 20+2*moved+scrolled,
                   count, size, base, 65+3*scrolled+mounts-closed, 20+scrolled, 21+scrolled,
                   23+scrolled, 0, rejected, 18+scrolled, moved, moved, 1, 16+scrolled,
                   0, rejected, 0, 0, 0, 0, 0, 2, 0, 17+scrolled, 17+scrolled, 0,
                   32+2*moved, 12+6*(moved+scrolled), 34+16*moved+17*scrolled, 18, 25, 1,
                   1+scrolled, 0, 31+5*moved, int(i>=5), 1, 1, 0, 0, mounts, closed, closed,
                   *(page_owner if detail else [-1, -1]), drawer or detail, tx, *parent,
                   *(drawer_owner if drawer else [-1, -1])]
            if work != ref or host[:4] != [2, 17+2*moved+scrolled, 16+scrolled, decisions]:
                fail(f'wrong edit lifecycle or work {line}, expected {ref}')
            if platform:
                if host[4] < 0 or host[5] <= 0 or (source == 'android' and host[4] <= 0):
                    fail(f'missing edit native work {line}')
                if host[6:] != [int(i >= 2), min(2, i)]:
                    fail(f'wrong native input arbitration or snapshots {line}')
                if traversal and (any(a < b for a, b in zip(host[4:6], traversal)) or
                                  (i > 6 and i not in (23, 27) and host[4:6] != traversal)):
                    fail(f'unexpected edit traversal {traversal} -> {host[4:6]} at {line}')
                traversal = host[4:6]


def check_recovery(source, records, traces, edits, edit_length, navigation):
    platform = source in ('ios', 'android')
    # Detach is recorded separately, before a new host acquires any holds.
    if len(records) != 2*sum(len(trace) + sum(op == -15 for op, _, _ in trace) for trace in traces):
        fail(f'missing or extra recovery record {len(records)}', True)
    stream = iter(records)
    for trace in traces:
        for cap in (0, 1):
            used = set()
            traversal = None
            restored = False
            page = 1
            drawer = tx = pct = 0
            for step, (op, number, value) in enumerate(trace):
                if op == -15:
                    line = next(stream)
                    if line != f'N4 detach cap={cap} step={step} clean=1 retired={measures} feedback=0':
                        fail(f'wrong detached generation {line}')
                line = next(stream)
                if op == -2:
                    if line != f'N4 exit cap={cap} clean=1 retired={measures} feedback={cap*work[50]}':
                        fail(f'wrong recovery exit {line}')
                    continue
                match = re.fullmatch(r'(.*) edit=([-0-9,]+) row=([-0-9,]+) work=([-0-9,]+) native=([-0-9,]+)', line)
                if not match:
                    fail(f'unrecognized recovery frame {line}', True)
                snapshot, row, observed, host = [list(map(int, part.split(','))) for part in match.groups()[1:]]
                if len(host) != (8 if platform else 4) or len(observed) != 59:
                    fail(f'unknown recovery schema {line}', True)
                if step < 6:
                    # N3 was checked against the literal UTF-16 input, expected
                    # geometry, scope relationships and counters above.
                    reference = edits[cap * edit_length + step].replace('N3 ', 'N4 ', 1)
                    if line.split(' native=')[0] != reference.split(' native=')[0]:
                        fail(f'wrong recovery edit prefix {line}')
                    work, field, first = observed, snapshot, row
                    measures, layouts, writes, decisions = 2, 17 + 2*(step >= 3) + (step >= 4), 16 + (step >= 4), 0
                    if step == 5:
                        used.update(map(tuple, (first[2:4], field[3:5], work[51:53], work[55:57])))
                else:
                    if snapshot != field or row != first:
                        fail(f'wrong recovered editing identity {line}')
                    work[1] += 2 if op in (-3, -8, 7) else int(op > 0)
                    decisions += int(platform and op in (16, -3))
                    work[16] = work[23] = int(op == -8)
                    mask = navigation
                    if op in (-13, -14):
                        # 321 / 48 rounds up to seven visible, plus two
                        # prefetched. The eight departures return on portrait.
                        wide = op == -13
                        mask = 38 if wide else 46
                        n = 9 if wide else 17
                        difference = n - work[21]
                        work[2] += max(0, difference)
                        work[4] += 1
                        work[5] += 1 if wide else 2
                        work[6] += 16 if wide else 23
                        work[7] += 4+n
                        work[8] += 3+n+max(0, difference)
                        work[9] += 32 + (8 + 8*n) + 64*(n+2) + 56*max(0, difference)
                        work[11] += difference*3
                        for index in (12, 13, 14, 21, 31, 32):
                            work[index] += difference
                        work[17] += max(0, difference)
                        work[29] += max(0, -difference)
                        work[35] += 6
                        work[36] += n
                        measures += int(wide)
                        layouts += n+1
                        writes += max(0, difference)
                    elif op == -15:
                        # A fresh pool and controls, the same logical owners.
                        mask = navigation | 62
                        work[4] += 1
                        work[5] += 19
                        work[6] += 5
                        work[7] += 21
                        work[8] += 5 + 2*17
                        work[9] += 32 + (8+8*17) + 64 + 18*64 + 9*48 + 8*56 + 24 + 40
                        work[10] = 0
                        tx = pct = decisions = 0
                        measures, layouts, writes = 2, 18, 17
                        traversal, restored = None, True
                    elif op in (-16, 8) or (op == 19 and tx != number):
                        mask = 0
                    else:
                        work[8] += 1
                        work[9] += 64 + 8*(op == 12)
                        if op == 16:
                            tx = number
                        elif op == 17:
                            pct = value
                        elif op in (7, 18):
                            tx = pct = 0
                        elif op in (12, 20):
                            offset = 51 if op == 12 else 57
                            scope = tuple(observed[offset:offset+2])
                            if min(scope) < 0 or scope in used:
                                fail(f'reused navigation owner {line}')
                            used.add(scope)
                            work[offset:offset+2] = scope
                            work[11] += 1
                            work[48] += 1
                            if op == 12:
                                work[43] += 1
                                page = work[48]
                            else:
                                drawer = work[48]
                        elif op in (-3, 19):
                            work[11] -= 1
                            work[49] += 1
                            work[50] += 1
                            tx = pct = 0
                            if drawer:
                                drawer = 0
                                work[57:59] = [-1, -1]
                            else:
                                page = 0
                                work[51:53] = [-1, -1]
                        elif op != -8:
                            fail(f'unclassified recovery action {op}', True)
                    calls = int(bool(mask))
                    work[10] += calls - (op == -8)
                    work[53:55] = [drawer or page, tx]
                    width = 844 if op == -13 else 390
                    x = 0 if drawer else width*pct//100
                    y = 320*pct//100 if drawer else 0
                    prefix = (f'N4 frame cap={cap} step={step} op={op} calls={calls} mask={mask} flags=1 '
                              f'page={page},{tx},{pct},{x},{4*bool(page)} drawer={drawer},{y} '
                              f'feedback={cap*work[50]} offset=48 anchor=2,0')
                    if match[1] != prefix:
                        fail(f'wrong recovery presentation {match[1]}, expected {prefix}')
                    if observed != work:
                        fail(f'wrong recovery lifecycle {line}, expected {work}')
                if host[:4] != [measures, layouts, writes, decisions]:
                    fail(f'wrong recovery host work {line}')
                if platform:
                    expected_inputs = [0, 0] if restored else [int(step >= 2), min(2, step)]
                    if host[6:] != expected_inputs or host[4] < int(source == 'android') or host[5] <= 0:
                        fail(f'wrong recovery controls {line}')
                    if traversal and (any(a < b for a, b in zip(host[4:6], traversal)) or
                                      (step > 5 and op not in (-13, -14, -3, 12, 20, 19)
                                       and host[4:6] != traversal)):
                        fail(f'unexpected recovery traversal {line}')
                    traversal = host[4:6]


started = time.perf_counter()
source, path = sys.argv[1:]
n1, n2, n3, n4 = check(source, Path(path).read_text())
unit = (time.perf_counter()-started)*1000/(n1+n2+n3+n4)
for group, total in [('N1', n1), ('N2', n2), ('N3', n3), ('N4', n4)]:
    print(f'K1/K2 {group} {source} passed={total} failed=0 unknown=0 ms/record={unit:.3f}')
