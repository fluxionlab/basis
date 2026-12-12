"""Run from the project root after CI. Mutate one real observation at a time."""
from pathlib import Path
from statistics import median
from subprocess import check_output, run
from time import monotonic
import tempfile

sources = {
    'moon': check_output(['moon', 'test', '--target', 'native', './src/app/adaptive_wbtest.mbt', '-v'], text=True),
    'c11': Path('_build/hosts/editor/roundtrip.txt').read_text(),
    'ios': Path('_build/hosts/editor/ios.txt').read_text(),
}
# step, original, replacement, expected rejecting clause
faults = [
    (0, 'step=0', 'step=1', 'order'),
    (1, 'base=1', 'base=2', 'presentation'),
    (1, 'calls=0', 'calls=2', 'presentation'),
    (2, 'paint=1,3', 'paint=2,3', 'paint'),
    (3, 'candidate=4', 'candidate=2', 'candidate'),
    (3, 'pool=4,2,3,1,1,0', 'pool=4,2,2,2,1,0', 'ownership'),
    (4, 'paint=2,4', 'paint=1,4', 'paint'),
    (4, 'work=2,18,2', 'work=2,36,2', 'work'),
    (5, 'shown=2', 'shown=4', 'candidate'),
    (5, 'rows=16', 'rows=15', 'presentation'),
    (5, 'pool=2,0,2,0,0,1', 'pool=2,0,2,0,0,2', 'ownership'),
    (7, 'pool=2,0,2,0,1,0', 'pool=2,0,2,0,0,0', 'ownership'),
    (8, 'paint=3,6', 'paint=3,7', 'paint'),
    (9, 'y=47', 'y=95', 'presentation'),
    (9, 'shown=0', 'shown=2', 'candidate'),
    (9, 'native=', 'missing=', 'unknown A4'),
    (10, 'clean=1', 'clean=0', 'incomplete A4'),
]
with tempfile.TemporaryDirectory(dir='_build') as directory:
    path = Path(directory) / 'trial.txt'
    for source, text in sources.items():
        command = ['python3', 'scripts/check-adaptive.py', source, str(path)]
        rows = [s for s in text.splitlines() if s.startswith('Adaptive A4 ')]
        assert len(rows) == 11
        extra = [(4, 'native=0,35,0,32', 'native=0,35,0,16', 'native work')] if source == 'ios' else [
            (3, 'native=0,17,0,0', 'native=0,17,0,16', 'host work')]
        for i, old, new, reason in faults + extra:
            assert rows[i].count(old) == 1 and text.count(rows[i]) == 1
            path.write_text(text.replace(rows[i], rows[i].replace(old, new)))
            trial = run(command, capture_output=True, text=True)
            assert trial.returncode == 1 and 'K2 A4 passed=0' in trial.stderr and reason in trial.stderr, trial.stderr
            print(source, i, old, '->', new, trial.stderr.split(' Adaptive A4')[0].strip())
        path.write_text(text)
        times = []
        for _ in range(5):
            start = monotonic()
            result = check_output(command, text=True)
            times.append(monotonic() - start)
        print(result.splitlines()[-1], 'median', round(median(times), 3), 's')
