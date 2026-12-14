"""Check K1, K2 and K3 against a full document and the editor wire sizes, independently of the window index."""
import ast
from pathlib import Path
import re
import subprocess
import sys

sys.dont_write_bytecode = True
from protocol_types import EDITOR_VOCABULARY, c_variants, moon_variants


def fail(reason, unknown=False):
    sys.exit(f'K1 A1 passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')


# Freeze the observed environment, including the safe inset hidden under the IME.
portrait = (0, 390, 844, 0, 47, 0, 34, 0)
idle = (3, 0, 0, 0, 0, 0, 0, 0)
inputs = [(0, 390, 844, 0, 0, 0, 0, 0), portrait, (1, *idle[1:]),
          (2, 390, 844, 0, 47, 0, 30, 300), idle,
          (0, 844, 390, 47, 0, 47, 21, 180), (0, 844, 390, 47, 0, 47, 21, 0),
          portrait, portrait, idle, (4, *idle[1:])]


def population(source, log):
    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a1 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != inputs:
        fail('missing or changed A1 input', True)
    # The existing editor gate checks every event (including Move and Scroll)
    # and malformed command against these same resolved definitions.
    c = {'Editor' + key: values for key, values in c_variants('Editor').items()}
    moon = moon_variants('src/app/editor_protocol.mbt', ['EditorEvent', 'EditorCommand'], 'EDITOR')
    if c != moon or c != EDITOR_VOCABULARY:
        fail(f'unclassified editor types {c} {moon}', True)
    print('K1 types', moon)
    if source == 'moon':
        tests = re.findall(r'^\[fluxionlab/basis\] test app/adaptive_wbtest.mbt:\d+ \("(.+)"\) ok$', log, re.M)
        if sorted(tests) != ['A1 safe area, focus, refused keyboard, rotation and release',
                            'A2 document geometry, preview, palette and traversal',
                            'A2 input validation, cancellation and lifecycle boundaries',
                            'A3 UTF-16 run and scale boundaries',
                            'A3 article title, native edit scale and confirmation',
                            'A3 fixed text propagates its baseline through a wrapper',
                            'A3 large type reserves vertical space through reconnect and restore',
                            'A3 unconfirmed local removal retires into the old pool on reconnect',
                            'A4 candidate, adoption and late draws across pools',
                            'A4 refused scale can be superseded by removal, close or a new pool',
                            'A5 focus correction survives an intervening completion',
                            'A5 focus reveal respects active and earlier native scrolling',
                            'A5 focused field fits after picture, keyboard and type changes',
                            'A5 illustration sizing, rejection, anchor and rebind',
                            'A5 picture releases when header alone leaves or the root closes',
                            'A5 refused source cannot swallow an accepted illustration',
                            'A5 refused source retains header effects even if decoding fails',
                            'A6 out of order, reuse, cancellation and late delivery',
                            'Rejected removal distinguishes batch and publication boundaries',
                            'Rejected removal gates picture input by the surviving binding',
                            'invalid insets, coalesced focus and geometry-only shifts']:
            fail(f'MoonBit observations {tests}', True)
    elif source == 'ios':
        tests = ['EditorTests/test' + case for case in ('WindowSafeArea', 'AdaptiveWindow', 'Registration', 'DocumentToolbar', 'DocumentAppearanceAndActivation', 'ArticleTitle', 'ArticleDraws', 'ArticlePictures', 'ArticleFocus', 'ArticleRaces', 'ArticleRejectedRemoval', 'ArticleCoalescedClear', 'ArticleSourceRecovery', 'ArticleStagedRelease', 'SystemFontScale')]
        if any(log.count(f"('{name}', 'Passed')") != 1 for name in tests):
            fail(f'missing XCTest {tests}', True)
        docked = re.findall(r'^Docked keyboard bottom=([\d.]+) shown=([\d.]+) guide=([\d.]+) restored=([\d.]+) focus=(\d+)$', log, re.M)
        if len(docked) != 1:
            fail('missing docked keyboard observation', True)
        before, shown, guide, restored, focus = map(float, docked[0])
        if abs(shown - guide) >= 0.5 or before - shown <= 80 or abs(before - restored) >= 0.5 or focus <= 0:
            fail(f'keyboard and viewport disagree {docked}')
    elif source == 'c11':
        # check-button-abi.py checks the complete archive, object and source
        # before this step. Require this path in particular even if removed
        # simultaneously from both sides of that general check.
        tests = ['basis_editor_resize']
        symbols = subprocess.check_output(['nm', '-g', '_build/hosts/editor/generated.o'], text=True)
        if len(re.findall(r' T _?basis_editor_resize$', symbols, re.M)) != 1:
            fail('missing editor resize export', True)
    elif source == 'android':
        # check-android-results.py also requires both in the device XML.
        tests = ['WindowTest.adaptiveWindow', 'WindowTest.documentToolbar', 'WindowTest.articleTitle', 'WindowTest.articleDraws', 'WindowTest.articlePictures', 'WindowTest.articleFocus', 'WindowTest.articleRaces', 'WindowTest.articleRejectedRemoval', 'WindowTest.articleCoalescedClear', 'WindowTest.articleSourceRecovery', 'WindowTest.articleStagedRelease', 'WindowTest.systemFontScale', 'EditorTest.registration']
    else:
        fail(f'unclassified host {source}', True)
    print('K1 required', source, tests)


def reference():
    # Model the full list, selecting every intersecting row and one neighbor
    # on either side. A refusal changes candidate work but commits no boxes.
    base = reads = solves = misses = boxes = commands = size = 0
    previous = None
    shown = []
    offset = 0
    for step, (action, w, h, left, top, right, bottom, keyboard) in enumerate(inputs):
        if action in (0, 2):
            rect = (left, top, w - left - right, h - top - max(bottom, keyboard))
        width, height = rect[2:]
        count = 0 if action == 4 else 32
        focused = 14 if step >= 2 and count else 0
        candidate = max(offset, focused * 48 - height) if count else 0
        visible = [k for k in range(1, count+1) if (k-1)*48 < candidate+height and k*48 > candidate]
        keys = list(range(max(1, min(visible)-1), min(count, max(visible)+1)+1)) if visible else []
        gaps = int(bool(keys) and keys[0] > 1) + int(bool(keys) and keys[-1] < count)
        nodes = len(keys) + 1 + gaps
        fresh = set(keys) - set(shown)
        calls = int(rect != previous or keys != shown or candidate != offset)
        if action == 1:
            reads += 1
        if calls:
            if step != 4:  # retry reuses the candidate
                solves += 1
                misses += nodes
                reads += len(fresh)
            changed = 1 + (len(keys) if not previous or previous[2] != width else len(fresh))
            correction = int(not previous or offset != candidate)
            order = int(keys != shown)
            commands += order + changed + len(fresh) + correction
            values = sum((47 + 2*len(f'行{k}·5')) & ~7 for k in fresh)
            size += 32 + order*8*(len(keys)+1) + changed*64 + values + correction*24
            if action != 2:
                base += 1
                boxes += changed
                previous, shown, offset = rect, keys, candidate
        n = len(keys)
        work = [int(step >= 2), reads, solves, 0, misses, boxes, commands, size,
                int(action == 4), 7 + 3*n + gaps, 1+n, 1+n, nodes, 0, 0]
        yield (f'Adaptive A1 step={step} rect={",".join(map(str, previous))} offset={offset} '
               f'rows={shown[0] if shown else 0},{len(shown)} focus={focused} base={base} '
               f'calls={calls} work={",".join(map(str, work))}'), boxes


# Down/cancel, down/release, down/background/foreground, refuse accent,
# retry, dark/light, bottom/top, idle and local unmount.
document = [(0, 390), (0, 844), (0, 390), (4, 0), (5, 0), (4, 0), (6, 0),
            (4, 0), (7, 0), (8, 0), (9, 0), (1, 0), (10, 0), (11, 0),
            (2, 821), (2, 0), (1, 0), (3, 0)]


def document_reference():
    # At open, the outer size is known before the initial insets arrive.
    # There are 17 intersecting rows plus one prefetched at that point.
    reads = 18
    ink = background = pressed = 1
    base = inputs = solves = boxes = row_boxes = commands = size = offset = 0
    old = []
    for i, (op, arg) in enumerate(document):
        live = op != 3
        x, y, w, h = (47, 48, 750, 321) if i == 1 else ((0, 95, 390, 715) if live else (0, 47, 390, 763))
        if op == 2:
            offset = arg
        visible = [key for key in range(1, 33)
                   if live and (key-1)*48 < offset+h and key*48 > offset]
        keys = list(range(max(1, visible[0]-1), min(32, visible[-1]+1)+1)) if visible else []
        fresh = set(keys) - set(old)
        if i:
            reads += len(fresh)
        inputs += int(op == 2 or op >= 4)
        ink += int(op in (9, 10, 11))
        background += int(op in (10, 11))
        pressed += int(3 <= i <= 8)
        calls = int(i not in (9, 16))
        flags = 0 if not live else 1 + 2*(i in (3, 5, 7)) + 4*(i >= 11) + 8*(i == 12)
        if calls:
            order = int(keys != old)
            geometry = int(op in (0, 3))
            solves += int(op in (0, 2, 3))
            base += int(op != 9)
            updates = geometry + (len(keys) if geometry else len(fresh))
            row_boxes += updates
            boxes += updates + 3*(op == 0)
            commands += order + updates + len(fresh) + int(i == 0) + int(op != 2)
            size += 32 + order*8*(len(keys)+1) + updates*64 + 24*(i == 0)
            size += sum((47 + 2*len(f'行{k}·5')) & ~7 for k in fresh)
            size += 0 if op == 2 else (56 if live else 16)
        old = keys
        n = len(keys)
        # Layout diagnostics from the fixed input include the extra flex
        # probes. Pin the observed cache work independently of patch counts.
        hits, misses = [(0, 24), (1, 39), (3, 61), (5, 79), (7, 97), (7, 98)][solves-1]
        work = [inputs, reads, ink, background, pressed, solves, hits, misses, boxes, commands, size,
                int(not live), 7+3*n+10*live, 1+n+3*live, 1+n+4*live, 1+n+6*live, 0, 0]
        yield (f'Adaptive A2 step={i} rect={x},{y},{w},{h} split={x+w-64 if live else 0} '
               f'flags={flags} actions={int(i >= 6)} offset={offset} visible={",".join(map(str, visible))} '
               f'base={base} calls={calls} work={",".join(map(str, work))}'), row_boxes


def check_document(source, log):
    def reject(reason, unknown=False):
        sys.exit(f'K1 A2 passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')

    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a2 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != document:
        reject('missing or changed A2 input', True)
    rows = [line for line in log.splitlines() if line.startswith('Adaptive A2 ')]
    close = 'Adaptive A2 clean=1'
    if source in ('moon', 'c11'):
        event_names = EDITOR_VOCABULARY['EditorEvent']
        commands_end = EDITOR_VOCABULARY['EditorCommand'].index('EDITOR_TOOLBAR') + 2
        events = sum(1 << i for i in range(event_names.index('EDITOR_DOWN')+1, event_names.index('EDITOR_ACTIVATE')+2))
        commands = sum(1 << i for i in range(1, commands_end))
        close += f' events={events} invalid={events} commands={commands} rejected={commands}'
    if len(rows) != len(document)+1 or rows[-1] != close:
        reject(f'incomplete A2, exit or wire coverage {len(rows)}', True)
    prior = (0, 0, 0)
    for i, (expected, row_boxes) in enumerate(document_reference()):
        line = rows[i]
        match = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+)', line)
        if not match:
            reject(f'unclassified A2 observation {line}', True)
        if match[1] != expected:
            reject(f'unexpected A2 frame {line} expected {expected}')
        native = tuple(map(int, match.groups()[1:]))
        if source in ('moon', 'c11'):
            if native != (0, row_boxes, 0):
                reject(f'unexpected A2 host work {line}')
        elif (any(x < y for x, y in zip(native, prior)) or native[1] < 16 or
              (source == 'android' and native[0] < 16) or
              ((3 <= i <= 13 or i == 16) and native != prior)):
            reject(f'unexpected A2 native work {line}')
        prior = native
    print(f'K1 A2 {source} passed={len(rows)} failed=0 unknown=0 steps=0..17,close')


# Scale is carried as integer thousandths of the unscaled base.
article = [(0, 1000), (1, 1250), (2, 0), (3, 1000), (3, 1000), (2, 0), (4, 0)]


def check_article(source, log):
    def reject(reason, unknown=False):
        sys.exit(f'K2 A3 passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')

    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a3 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != article:
        reject('missing or changed A3 input', True)
    lines = log.splitlines()
    rows = [line for line in lines if line.startswith('Adaptive A3 ')]
    meta = [line for line in lines if line.startswith('A3 ')]
    if len(rows) != len(article)+1 or rows[-1] != 'Adaptive A3 clean=1':
        reject(f'incomplete A3 or exit {len(rows)}', True)
    mask = 1 << (EDITOR_VOCABULARY['EditorEvent'].index('EDITOR_FONTSCALE') + 1)
    if source in ('moon', 'c11'):
        expected = [f'A3 validation events={mask} invalid={mask} runs=1']
        if source == 'moon':
            for i, ascent in enumerate([10, 18, 10]):
                expected.append(f'A3 baseline step={i} ascent={ascent} gap={14-ascent} cold=4 probes={1+int(i==0)}')
        if meta != expected:
            reject(f'wrong A3 validation or baseline {meta}')
    else:
        fonts = re.findall(r'^A3 fonts base=([\d.]+) actual=(\S+)$', log, re.M)
        system = re.findall(r'^A3 system category=(\S+) size=([\d.]+)$', log, re.M)
        if len(system) != 2 or (len(fonts) != (8 if source == 'ios' else 6)) or len(meta) != len(system)+len(fonts):
            reject(f'missing A3 native metrics {meta}', True)
        if system[0][0] == system[1][0] or not 16 < float(system[0][1]) < 64 or float(system[1][1]) != 16:
            reject(f'wrong system size {system}')
        # The platform test also checks UTF-16 boundaries, weight, nonzero glyphs
        # and actual fonts relative to Latin at the same size and weight.
        for i, (size, names) in enumerate(fonts):
            face = names.split(',')
            if len(face) < 3 or any(name in ('', 'null') for name in face) or face[0] in face[1:]:
                reject(f'wrong A3 fallback {names}')
            if i < 6 and float(size) != (20 if i == 2 else 16):
                reject(f'wrong A3 style {i} {size}')
    # 15 visible rows + one prefetch. The 64-byte extended toolbar carries
    # a shaped token and font scale. No edit or geometry write for scaling.
    count = 16
    size = 32 + 8*(count+1) + 64 + 64*(count+1) + 24
    size += sum((47 + len(f'行{k}·5')*2) & ~7 for k in range(1, count+1))
    prior = (0, 0, 0)
    for i, row in enumerate(rows[:-1]):
        parsed = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+)', row)
        if not parsed:
            reject(f'unknown A3 frame {row}', True)
        live = i < 6
        updates = int(i >= 1) + int(i >= 3)
        signals = updates + int(i >= 4)
        base = 1 + int(i >= 2) + int(i >= 3) + int(not live)
        scale = (1250 if i == 2 else 1000) if live else 0
        frames = min(3, i)
        # Each changed scale probes layout twice. Fixed-input cache work
        # comes from SolverStats, independent of the changed host boxes.
        work = [signals, 18, 1, 1, 1, 1+updates+int(not live), 2*updates, 24+4*updates+int(not live),
                20+int(not live), 36+frames+3*(not live), size+96*frames+120*(not live), int(not live),
                *([65,20,21,23] if live else [7,1,1,1]), 0, 0]
        pool = (2+2*updates, 2*updates+2*(not live), (2+int(i == 1))*live)
        expected = (f'Adaptive A3 step={i} scale={scale} y={95 if live else 47} rows={count*live} '
                    f'base={base} calls={int(i not in (4,5))} work={",".join(map(str, work))} '
                    f'pool={",".join(map(str, pool))}')
        if parsed[1] != expected:
            reject(f'unexpected A3 frame {row} expected {expected}')
        native = tuple(map(int, parsed.groups()[1:]))
        if source in ('moon', 'c11'):
            if native != (0, 17+int(not live), 0):
                reject(f'wrong A3 work {row}')
        elif (any(x < y for x, y in zip(native, prior)) or native[1] < count
              or (source == 'android' and native[0] < count)
              or (i in (1,4,5) and native != prior)
              or (i in (2,3) and native[1] < prior[1]+count)):
            reject(f'wrong A3 native work {row}')
        prior = native
    print(f'K2 A3 {source} passed={len(rows)} failed=0 unknown=0 steps=0..6,close extra={len(meta)}')


# The drawing steps are actions on the last confirmed presentation, not
# coordinator inputs. Only a font change, mount or removal may dirty layout.
drawing = [(0, 1000), (1, 0), (2, 0), (3, 1250), (4, 0), (5, 0),
           (6, 0), (7, 0), (8, 0), (9, 0), (10, 0)]


def check_draws(source, log):
    def reject(reason, unknown=False):
        sys.exit(f'K2 A4 passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')

    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a4 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != drawing:
        reject('missing or changed A4 input', True)
    records = [line for line in log.splitlines() if line.startswith('Adaptive A4 ')]
    if len(records) != len(drawing) or records[-1] != 'Adaptive A4 clean=1':
        reject(f'incomplete A4 or exit {len(records)}', True)

    # All three presentations have the same row geometry. Each fresh pool
    # requires an order, root and row boxes, values, toolbar and offset.
    count = 16
    install = 32 + 8*(count+1) + 64 + 64*(count+1) + 24
    install += sum((47 + len(f'行{k}·5')*2) & ~7 for k in range(1, count+1))
    adoptions = draws = signals = changes = base = 0
    previous = None
    for i, row in enumerate(records[:-1]):
        match = re.fullmatch(
            r'Adaptive A4 step=(\d+) epoch=(\d+) candidate=(\d+) shown=(\d+) y=(\d+) '
            r'rows=(\d+) base=(\d+) calls=(\d+) work=([\d,]+) pool=(\d+),(\d+),(\d+),(\d+),(\d+),(\d+) '
            r'paint=(\d+),(\d+) native=(\d+),(\d+),(\d+),(\d+)', row)
        if not match:
            reject(f'unknown A4 frame {row}', True)
        step, epoch, candidate, shown, y, rows, actual_base, calls = map(int, match.groups()[:8])
        if step != i:
            reject(f'wrong A4 order {row}')
        live = i != 9
        fresh = i in (0, 5)
        changed = i in (2, 3, 4)
        signals += int(i in (2, 3))
        changes += int(changed)
        adoptions += int(fresh or i == 4)
        draws += int(i in (0, 1, 2, 4, 5, 7))
        base = 1 if fresh else base + int(i in (2, 4, 9))
        active = 1 + int(i >= 5)
        expected = (active, 95 if live else 47, count*live, base, int(fresh or changed or not live))
        if (epoch, y, rows, actual_base, calls) != expected:
            reject(f'wrong A4 presentation {row}')
        solves = active + int(i >= 3) + int(not live)
        hits, misses = [(0, 24), (2, 28), (20, 33), (20, 34)][solves-1]
        work = [signals, 18, 1+int(i >= 2), 1, 1, solves, hits, misses, 20*active+int(not live),
                36*active+changes+3*(not live), install*active+96*changes+120*(not live), int(not live),
                *([65,20,21,23] if live else [7,1,1,1]), 0, 0]
        if match[9] != ','.join(map(str, work)):
            reject(f'wrong A4 work {row}')

        # Shape IDs are local to a pool. For this input all hosts allocate
        # monotonically and the final probe supplies the adopted ID. Observe
        # the probe count separately at each scale, without equating platforms.
        measured, retired, alive, freed, held, old = map(int, match.groups()[9:15])
        if fresh:
            if not measured:
                reject(f'missing A4 measurement {row}')
            probes = measured
            tree_retired = 0
            token = measured
        elif i == 3:
            if measured <= probes:
                reject(f'missing A4 scale measurement {row}')
            tree_retired = probes
            probes = measured
        if i == 4:
            token = probes
        if not live:
            tree_retired = probes
            token = 0
        if measured != probes or shown != token or candidate != (probes if changed or fresh else 0):
            reject(f'wrong A4 candidate or adoption {row}')
        # P is outside the old tree from refusal to replacement. R leaves
        # the new tree on removal. Both still have an outstanding reader.
        live_count = probes - tree_retired + int(i in (3, 4, 9))
        pool = (tree_retired, live_count, probes-live_count, int(i <= 4 or i >= 7), int(i == 5))
        if (retired, alive, freed, held, old) != pool:
            reject(f'wrong A4 ownership {row}')
        if (int(match[16]), int(match[17])) != (adoptions, draws):
            reject(f'wrong A4 paint {row}')

        native = tuple(map(int, match.groups()[17:]))
        if source in ('moon', 'c11'):
            if native != (0, 17+int(not live), 0, 0):
                reject(f'wrong A4 host work {row}')
        elif (native[3] < count or native[1] < native[3] or native[2] or
              (source == 'android' and native[0] < count) or
              (not fresh and any(x < y for x, y in zip(native, previous))) or
              (i in (1,2,3,6,7,8) and native != previous) or
              (i == 4 and native[3] < previous[3]+count)):
            reject(f'wrong A4 native work {row}')
        previous = native
    print(f'K2 A4 {source} passed={len(records)} failed=0 unknown=0 steps=0..9,close')


pictures = [(0, 0), (1, 5), (2, 0), (1, 6), (2, 64), (1, 7), (3, 98), (4, 88),
            (5, 0), (3, 0), (1, 8), (2, 88), (3, 909), (3, 0), (5, 0), (6, 0)]


def picture_reference():
    # Full document in unscrolled coordinates. Track candidate and confirmed
    # content independently, including the refusal and the idle retry.
    offset = height = token = pending = base = signals = solves = boxes = commands = size = 0
    old_height = layouts = 0
    old_keys = []
    reads = 18
    # Fixed solver probes from the 390x844, 2x run. Count these independently
    # from host layout writes and the number of fresh text bindings.
    probes = [(0, 24), (18, 27), (34, 31), (50, 36), (68, 41), (88, 44),
              (105, 47), (121, 52), (137, 56), (138, 75), (139, 94), (139, 95)]
    for step, (op, arg) in enumerate(pictures):
        live = op != 6
        signals += int(op in (1, 2, 3, 4))
        if op == 1:
            pending, token, height = arg, 0, 40
        if op in (2, 4):
            token, pending, height = pending if arg else 0, 0, arg or 40
        if op == 3:
            offset = arg
        if not live:
            token = height = 0
        # An anchor in the first row stays fixed. All following rows shift
        # by the change in illustration height. The bottom clamps at 909.
        candidate = offset + (height-old_height if offset >= old_height+48 else 0)
        candidate = max(0, min(candidate, 32*48+height-715))
        first = max(1, (candidate-height)//48 + 1) if live else 0
        last = min(32, (candidate+715-height+47)//48)
        keys = list(range(max(1, first-1), min(32, last+1)+1)) if live else []
        gaps = int(bool(keys) and keys[0] > 1) + int(bool(keys) and keys[-1] < 32)
        fresh = set(keys) - set(old_keys)
        order = keys != old_keys
        bound = int(height > 0 and 1 in keys)
        geometry = step == 0 or height != old_height
        illustration = int(height != old_height or bound != (old_height > 0 and 1 in old_keys))
        calls = int(order or geometry or illustration)
        if calls:
            if step != 8:
                solves += 1
                if step:
                    reads += len(fresh)
            correction = int(not step or candidate != offset)
            update = (1 + len(keys)) if geometry else len(fresh)
            commands += int(step == 0 or not live) + order + illustration + update + len(fresh) + correction
            size += 32 + (64 if step == 0 else 16 if not live else 0) + 8*order*(len(keys)+1)
            size += illustration*(40 if live else 16) + 64*update + 24*correction
            size += sum((47 + len(f'行{k}·5')*2) & ~7 for k in fresh)
            if op != 4:
                base += 1
                layouts += update
                boxes += update + 3*(step == 0) + bound*illustration
                old_height, old_keys, offset, shown = height, keys, candidate, token
        n = len(keys)
        work = [signals, reads, 1, 1, 1, solves, *probes[solves-1], boxes, commands, size,
                int(not live), 7+3*n+9*live+gaps+bound, 1+n+3*live, 1+n+4*live,
                1+n+5*live+gaps+bound, 0, 0]
        top = (first-1)*48 + old_height - offset if first > 1 else 0
        visible = int(bound and offset < old_height)
        image = (pending, token, shown, old_height, bound, visible)
        yield (f'Adaptive A5 step={step} image={",".join(map(str, image))} anchor={offset},{first},{top} '
               f'rows={n} base={base} calls={calls} work={",".join(map(str, work))}'), layouts


def check_pictures(source, log):
    def reject(reason, unknown=False):
        sys.exit(f'K3 A5 passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')

    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a5 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != pictures:
        reject('missing or changed A5 input', True)
    recovery = 'A5 refused producer recovery: accepted and refused host retry, anchor and binding verified'
    if source == 'c11' and log.splitlines().count(recovery) != 1:
        reject('missing C11 picture source recovery', True)
    records = [line for line in log.splitlines() if line.startswith('Adaptive A5 ')]
    if len(records) != len(pictures)+1:
        reject('incomplete A5', True)
    end = 'Adaptive A5 clean=1'
    if source in ('moon', 'c11'):
        events = sum(1 << (1 + EDITOR_VOCABULARY['EditorEvent'].index(name))
                     for name in ('EDITOR_REQUEST', 'EDITOR_DECODED'))
        image = 1 << (1 + EDITOR_VOCABULARY['EditorCommand'].index('EDITOR_ILLUSTRATION'))
        end += f' events={events} invalid={events} rejected={image}'
    else:
        end += ' worker=4 ui=4'
    if records[-1] != end:
        reject(f'wrong A5 exit, delivery or wire coverage {records[-1]}')
    prior = (0, 0, 0)
    for i, (expected, layouts) in enumerate(picture_reference()):
        row = records[i]
        match = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+)', row)
        if not match:
            reject(f'unknown A5 record {row}', True)
        if match[1] != expected:
            reject(f'wrong A5 frame {row} expected {expected}')
        native = tuple(map(int, match.groups()[1:]))
        if source in ('moon', 'c11'):
            if native != (0, layouts, 0):
                reject(f'wrong A5 host work {row}')
        elif (any(x < y for x, y in zip(native, prior)) or native[1] < 16 or native[2]
              or (source == 'android' and native[0] < 16)
              or (i in (2, 3, 7, 14) and native != prior)):
            reject(f'wrong A5 native work {row}')
        prior = native
    print(f'K3 A5 {source} passed={len(records)} failed=0 unknown=0 steps=0..15,close')


# Each branch starts on a fresh article. A and B are two independent
# outstanding callbacks, even after the current request has been cancelled.
races = []
for case, actions in enumerate(((2,4,3), (2,4,3), (5,3), (6,7,2,3,4),
                               (8,3), (9,2,3,4), (10,11,12,13), (12,2,4),
                               (14,3), (16,)), 1):
    tail = (13,14,15) if case < 9 else (13,15) if case == 9 else ()
    races.extend((case, op) for op in (0,1) + actions + tail)


def race_reference():
    for step, (case, op) in enumerate(races):
        prefix = f'Adaptive A6 step={step} case={case} '
        fresh = op in (0, 9)
        if op == 0:
            pending = wanted = height = held = signals = solves = hits = misses = 0
            boxes = commands = size = splices = 0
            reads = 2  # initial title + action
            logical = []
            items = list(range(1, 33))
        if fresh:
            shown = old_height = offset = base = layouts = pending = 0
            old = []
        if op in (15, 16):
            assert held == int(op == 16)
            yield prefix + 'clean=1', None, False
            continue

        accepted = 0
        prior_height = height
        prior_offset = offset
        if op in (1, 2):
            pending, wanted, height = op+4, 0, 40
            held += 1
        elif op in (3, 4, 12):
            held -= 1
            request = 6 if op == 4 else 5
            if request == pending:
                wanted, height = request, 88 if request == 6 else 64
                accepted, pending = 1, 0
        elif op == 5:
            # The first binding and its request leave the confirmed window.
            prior_offset = offset = 32*48 + height - 715
            pending = 0
        elif op == 6:
            items.pop(0)
            pending = height = 0
        elif op == 7:
            items.insert(0, 1)
        elif op == 14:
            items.clear()
            pending = wanted = height = 0
        splices += int(op in (6, 7))
        signals += accepted + int(op in (1,2,5,10,11))
        # The same-key insertion keeps row 2 at the top. Its anchor moves
        # with the picture even while the first row is only prefetched.
        offset = (48+height if case == 4 and items and (op == 7 or prior_offset)
                  else prior_offset if items else 0)
        visible = [i for i, key in enumerate(items)
                   if (i+1)*48 + height > offset and (0 if key == 1 else i*48 + height) < offset+715]
        keys = items[max(0,visible[0]-1):visible[-1]+2] if items else []
        live, n = int(bool(items)), len(keys)
        bound = int(height > 0 and 1 in keys)
        if fresh or keys != logical or height != prior_height:
            # Cache probes for these fixed layout transitions. Count the
            # logical tree separately from any refused display transaction.
            if op == 0: delta = (0,24)
            elif op == 9: delta = (19,5)
            elif op == 14: delta = (0,1)
            elif op == 5: delta = (1,19)
            elif op == 7: delta = (18,3)
            elif n == 17: delta = (19,3)
            elif n == 15 or op == 6: delta = (16,4)
            elif prior_height == 64: delta = (16,5)
            else: delta = (18,3)
            solves += 1
            hits += delta[0]
            misses += delta[1]
            reads += len(set(keys)-set(logical))
            logical = keys

        insert = set(keys)-set(old)
        order = keys != old
        image = int(height != old_height or bound != (old_height > 0 and 1 in old))
        update = n+1 if fresh or height != old_height or op in (6,7,14) else len(insert)
        correction = int(fresh or prior_offset != offset)
        calls = int(order or image or update or correction)
        if calls:
            commands += int(fresh or not live) + order + image + update + correction + len(insert)
            size += 32 + (64 if fresh else 16 if not live else 0) + 8*order*(n+1)
            size += image*(40 if height else 16) + 64*update + 24*correction
            size += sum((47 + len(f'行{k}·5')*2) & ~7 for k in insert)
            if op != 12:
                layouts += update
                boxes += update + 3*fresh + bound*image
                base += 1
                old, shown, old_height = keys, wanted, height
        displayed = int(old_height > 0 and 1 in old)
        work = [signals, reads, 1, 1, 1, solves, hits, misses, boxes, commands, size,
                splices+int(not live), 0, splices, 0, 0, int(not live),
                7+3*n+10*live+bound, 1+n+3*live, 1+n+4*live,
                1+n+6*live+bound, 0, 0]
        row = (prefix + f'image={pending},{wanted},{shown},{old_height*displayed},{displayed} '
               f'delivery={accepted},{held} rows={old[0] if old else 0},{len(old)},{offset} '
               f'base={base} calls={calls} work={",".join(map(str, work))}')
        yield row, layouts, bool(calls and op != 12)


def check_races(source, log):
    def reject(why, unknown=False):
        sys.exit(f'K3 A6 passed=0 failed={int(not unknown)} unknown={int(unknown)} {why}')

    data = Path('src/app/adaptive_wbtest.mbt').read_text()
    tables = re.findall(r'^let a6 : [^=]+ = (\[[^\]]*\])', data, re.M)
    if len(tables) != 1 or ast.literal_eval(tables[0]) != races:
        reject('missing or changed A6 input', True)
    rows = [s for s in log.splitlines() if s.startswith('Adaptive A6 ')]
    if len(rows) != len(races):
        reject('incomplete A6', True)
    previous = None
    for (case, op), row, (expected, layouts, applied) in zip(races, rows, race_reference()):
        if layouts is None:
            if row != expected:
                reject(f'wrong A6 exit {row}')
            continue
        match = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+)', row)
        if not match:
            reject(f'unknown A6 record {row}', True)
        if match[1] != expected:
            reject(f'wrong A6 frame {row} expected {expected}')
        native = tuple(map(int, match.groups()[1:]))
        if source in ('moon', 'c11'):
            if native != (0, layouts, 0):
                reject(f'wrong A6 host work {row}')
        elif (native[1] < 16 or native[2] or (source == 'android' and native[0] < 16)
              or (op not in (0, 9) and any(x < y for x, y in zip(native, previous)))
              or (not applied and native != previous)):
            reject(f'wrong A6 native work {row}')
        previous = native
    print(f'K3 A6 {source} passed={len(rows)} failed=0 unknown=0 cases=1..10 steps=0..{len(rows)-1}')


def check(source, log):
    population(source, log)
    records = [s for s in log.splitlines() if s.startswith('Adaptive A1 ')]
    if any(line.startswith('Adaptive ') and not line.startswith(('Adaptive A1 ', 'Adaptive A2 ', 'Adaptive A3 ', 'Adaptive A4 ', 'Adaptive A5 ', 'Adaptive A6 '))
           for line in log.splitlines()):
        fail('missing or extra adaptive group', True)
    if len(records) != len(inputs)+1 or records[-1] != 'Adaptive A1 clean=1':
        fail(f'missing or extra adaptive records or exit ({len(records)})', True)
    prior = (0, 0, 0)
    for step, (expected, boxes) in enumerate(reference()):
        line = records[step]
        match = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+)', line)
        if not match:
            fail(f'unclassified record {line}', True)
        if match[1] != expected:
            fail(f'unexpected A1 frame {line}, expected {expected}')
        native = tuple(map(int, match.groups()[1:]))
        if source in ('c11', 'moon'):
            if native != (0, boxes, 0):
                fail(f'wrong host work {line}')
        elif (any(x < y for x, y in zip(native, prior)) or native[1] < 19 or
              (source == 'android' and native[0] < 19) or native[2] < int(step >= 2) or
              (step in (8, 9) and native != prior)):
            fail(f'wrong native work {line}')
        prior = native
    print(f'K1 A1 {source} passed={len(records)} failed=0 unknown=0 steps=0..10,close')
    check_document(source, log)
    check_article(source, log)
    check_draws(source, log)
    check_pictures(source, log)
    removal = 'A6 refused removal: stale tags and mixed request numbers rejected, anchor retained'
    if source == 'c11' and log.splitlines().count(removal) != 1:
        sys.exit('K3 A6 passed=0 failed=0 unknown=1 missing C11 rejected removal')
    check_races(source, log)


if __name__ == '__main__':
    check(sys.argv[1], Path(sys.argv[2]).read_text())
