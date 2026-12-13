"""Check the editor's one-time-code trace without recording any field contents."""
from pathlib import Path
import re
import sys


def fill():
    for step, action in enumerate([0, 1, 81, 82, 0, 3, 83, 19, 18]):
        edits = min(step, 2)
        moved, removed = int(step >= 5), int(step >= 7)
        n = 3 - removed
        # Order + four boxes + three values. Moving changes two boxes,
        # then removing the first row changes both survivors and the column.
        boxes = 4 + 2*moved + 3*removed
        commands = 8 + 3*moved + 4*removed
        size = (32+32+4*64+48+40+48) + (32+32+2*64)*moved + (32+24+3*64)*removed
        changes = moved + removed
        stats = [1, edits+moved, 3+edits, 0, 1+changes, 3*moved+2*removed, 4+changes,
                 boxes, commands, size, 1+changes, 7+3*n, n+1, n+1, n+1, 0, 0,
                 3, changes, moved, 1, n, 0, 0, removed, 0, 0, 0, 0, removed, 0, n+1, n+1, 0]
        calls = int(step in (0, 5, 7))
        yield (f'Code F step={step} action={action} tag={0 if removed else 2} '
               f'work={calls},0,{boxes},3 stats=' + ','.join(map(str, stats)))
    yield 'Code F clean=1'


def check(mode, lines):
    expected = list(fill())
    observed = [line for line in lines if line.startswith('Code F ')]
    window = [line for line in lines if line.startswith('Code W ')]
    if len(observed) != len(expected) or len(observed) + len(window) != len(lines):
        sys.exit('Missing or unknown code records')
    layouts = measures = decisions = 0
    for step, (line, reference) in enumerate(zip(observed, expected)):
        if mode != 'moon' and ' step=' in reference:
            match = re.fullmatch(r'(.+) native=(\d+),(\d+),(\d+),(\d+)', line)
            if not match:
                sys.exit(f'Missing native counters at F step {step}')
            line = match[1]
            count, measured, edits, checks = map(int, match.groups()[1:])
            if (count < max(3, layouts) or measured < measures or edits != min(step, 2)
                    or checks < decisions or (mode == 'android' and measured < 3)
                    or (mode == 'ios' and step >= 2 and not checks)):
                sys.exit(f'Code native mismatch at F step {step}')
            layouts, measures, decisions = count, measured, checks
        if line != reference:
            sys.exit(f'Code mismatch at F step {step}, expected {reference}')
    # W1 geometry, identities, work and teardown are checked by check-editor-coverage.
    expected_window = []
    if mode != 'moon':
        actions = [-1, -1, 96, 122, 965, -2, 122, 0]
        for step, tag in enumerate([1, 1, 1, 1, 0, 0, 11, 11]):
            expected_window.append(f'Code W step={step} action={actions[step]} tag={tag}')
    if window != expected_window:
        sys.exit('Code mismatch at W reuse or tag retirement')
    print(f'One-time code {mode} F={len(observed)-1} exits=1 W={len(window)} failed=0 unknown=0')


mode, path = sys.argv[1:]
if mode not in ('moon', 'ios', 'android'):
    sys.exit('Unknown code replay mode')
check(mode, [line for line in Path(path).read_text().splitlines() if line.startswith('Code ')])
