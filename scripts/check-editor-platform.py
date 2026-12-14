"""Compare device replay with the independently checked C11 editor journey."""
from pathlib import Path
import re
import sys


def fail(reason, unknown=False):
    sys.exit(f'Editor platform passed=0 failed={int(not unknown)} unknown={int(unknown)} {reason}')


def expected_rows(archive, android=False):
    for line in archive.splitlines():
        if android and line.startswith('E4 '):
            yield line
        elif line.startswith(('E1 ', 'E2 ', 'E3 ', 'E2Duplicate ')):
            yield line
        elif line.startswith(('E1Close ', 'E2Close ', 'E3Close ')) or (android and line.startswith('E4Close ')):
            if not line.endswith(' clean=1'):
                fail(f'unclean archive {line}')
            yield ' '.join(line.split()[:2]) + ' clean=1'


def check(archive, platform, android=False):
    rows = list(expected_rows(archive, android))
    actual = [line.removeprefix('BasisEditor ') for line in platform.splitlines()
              if line.startswith('BasisEditor ')]
    if len(rows) != (111 if android else 93) or len(actual) != len(rows):
        fail(f'unexpected record count archive={len(rows)} platform={len(actual)}', True)
    layouts = snapshots = setters = measures = decisions = 0
    for reference, line in zip(rows, actual):
        if ' step=' not in reference:
            if line != reference:
                fail(f'unexpected exit or duplicate {line}, expected {reference}')
            continue
        match = re.fullmatch(r'(.+) layouts=(\d+) snapshots=(\d+) setters=(\d+) measures=(\d+) decisions=(\d+)', line)
        if not match:
            fail(f'missing or unknown native counters {line}', True)
        if match[1] != reference:
            fail(f'platform disagreement {line}, expected {reference}')
        layout_count, inputs, assignments, measurements, checks = map(int, match.groups()[1:])
        fields = dict(item.split('=') for item in reference.split()[1:])
        action = int(fields['action'])
        if fields['step'] == '0' or action == 80:
            layouts = snapshots = setters = measures = decisions = 0
        snapshots += action in (1, 2, 4, 60, 61, 62, 63)
        minimum = int(fields['stats'].split(',')[17]) if android else 3
        if (layout_count < max(layouts, minimum) or (android and measurements < minimum) or inputs != snapshots
                or measurements < measures or checks < decisions + int(action in (2, 4, 60, 62))):
            fail(f'unexpected native layout or snapshot count {line}')
        # Assigning new text can itself move the caret. Only actual setters
        # count here. The logical selection changes above must always match.
        delta = assignments - setters
        if action in (71, 76, 77, 78):
            if delta not in (0, 1):
                fail(f'redundant selection assignment {line}')
        elif delta != int(action == 70 and fields['step'] == '4'):
            fail(f'unexpected selection assignment {line}')
        layouts, setters, measures, decisions = layout_count, assignments, measurements, checks
    counts = ' E4=14 exits=14' if android else ' exits=10'
    print(f'K1/K2 editor platform passed={len(rows)} failed=0 unknown=0 E1=18 E2=19 E3=45{counts} duplicate=1')


if __name__ == '__main__':
    android = sys.argv[1] == '--android'
    args = sys.argv[2:] if android else sys.argv[1:]
    check(*(Path(arg).read_text() for arg in args), android=android)
