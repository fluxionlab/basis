"""N1/N2. Check each ordinary article host against the frozen input and frame rules."""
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
                             'N1 shared article replay', 'N2 shared drawer replay']:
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
    return expected, modal, 1 << nav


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
    data, modal, navigation = discover(source, log)
    rows = [line for line in log.splitlines() if re.match(r'^N\d', line)]
    platform = source in ('ios', 'android')
    extra = 0
    if not platform:
        extra = handover([line for line in rows if line.startswith('N1 handover ')])
        rows = [line for line in rows if not line.startswith('N1 handover ')]
    drawers = [line for line in rows if line.startswith('N2 ')]
    rows = [line for line in rows if not line.startswith('N2 ')]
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
    return len(rows)+extra, len(drawers)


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


started = time.perf_counter()
source, path = sys.argv[1:]
n1, n2 = check(source, Path(path).read_text())
unit = (time.perf_counter()-started)*1000/(n1+n2)
for group, total in [('N1', n1), ('N2', n2)]:
    print(f'K1/K2 {group} {source} passed={total} failed=0 unknown=0 ms/record={unit:.3f}')
