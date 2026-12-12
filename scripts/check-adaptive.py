"""Check A1 against a full document and the editor wire sizes, independently of the window index."""
import ast
from pathlib import Path
import re
import subprocess
import sys

sys.dont_write_bytecode = True
from protocol_types import c_variants, moon_variants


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
    if c != moon or c != dict(EditorEvent=['EDITOR_SNAPSHOT', 'EDITOR_MOVE', 'EDITOR_SCROLL'],
                             EditorCommand=['EDITOR_ORDER', 'EDITOR_BOX', 'EDITOR_VALUE', 'EDITOR_WINDOW']):
        fail(f'unclassified editor types {c} {moon}', True)
    print('A1 types', moon)
    if source == 'moon':
        tests = re.findall(r'^\[fluxionlab/basis\] test app/adaptive_wbtest.mbt:\d+ \("(.+)"\) ok$', log, re.M)
        if sorted(tests) != ['A1 safe area, focus, refused keyboard, rotation and release',
                            'invalid insets, coalesced focus and geometry-only shifts']:
            fail(f'MoonBit observations {tests}', True)
    elif source == 'ios':
        tests = ['EditorTests/test' + case for case in ('WindowSafeArea', 'AdaptiveWindow', 'Registration')]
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
        tests = ['WindowTest.adaptiveWindow', 'EditorTest.registration']
    else:
        fail(f'unclassified host {source}', True)
    print('A1 required', source, tests)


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


def check(source, log):
    population(source, log)
    records = [s for s in log.splitlines() if s.startswith('Adaptive ')]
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


if __name__ == '__main__':
    check(sys.argv[1], Path(sys.argv[2]).read_text())
