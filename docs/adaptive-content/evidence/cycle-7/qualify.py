"""Exercise the real adaptive classifier, after the editor replay has run."""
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

# step, observed, counterexample
faults = [
    (0, 'rows=16', 'rows=15'),
    (1, 'image=5,0,0,40,1,1', 'image=5,0,0,0,1,1'),
    (2, 'image=0,0,0,40,1,1', 'image=5,0,0,40,1,1'),
    (3, 'calls=0', 'calls=2'),
    (4, 'image=0,6,6,64', 'image=0,6,6,88'),
    (5, 'image=7,0,0,40', 'image=7,0,6,64'),
    (6, 'anchor=98,2,-10', 'anchor=146,2,-10'),
    (7, 'image=0,7,0,40', 'image=0,7,7,88'),
    (7, 'base=5', 'base=6'),
    (8, 'anchor=146,2,-10', 'anchor=146,2,-9'),
    (8, 'work=7,21,1,1,1,6', 'work=7,21,1,1,1,7'),
    (9, 'anchor=0,1,0', 'anchor=48,1,-48'),
    (10, 'image=8,0,0,40', 'image=8,7,7,88'),
    (11, 'image=0,8,8,88', 'image=0,8,7,88'),
    (12, 'anchor=909,18,-5', 'anchor=910,18,-6'),
    (12, 'image=0,8,8,88,0,0', 'image=0,8,8,88,1,1'),
    (13, 'image=0,8,8,88,1,1', 'image=0,8,8,88,1,2'),
    (14, 'native=', 'missing='),
    (15, 'image=0,0,0,0', 'image=0,8,8,88'),
    (16, 'clean=1', 'clean=0'),
]
with tempfile.TemporaryDirectory(dir='_build') as directory:
    path = Path(directory) / 'trial.txt'
    for source, text in sources.items():
        command = ['python3', 'scripts/check-adaptive.py', source, str(path)]
        rows = [s for s in text.splitlines() if s.startswith('Adaptive A5 ')]
        assert len(rows) == 17
        extra = ([(16, 'worker=4', 'worker=3'), (16, 'ui=4', 'ui=3')]
                 if source == 'ios' else [(16, 'invalid=49152', 'invalid=0'), (16, 'rejected=64', 'rejected=0')])
        for i, old, new in faults + extra:
            assert rows[i].count(old) == 1 and text.count(rows[i]) == 1
            path.write_text(text.replace(rows[i], rows[i].replace(old, new)))
            trial = run(command, capture_output=True, text=True)
            reason = 'unknown A5 record' if i == 14 else 'wrong A5 exit' if i == 16 else 'wrong A5 frame'
            assert trial.returncode == 1 and 'K3 A5 passed=0' in trial.stderr and reason in trial.stderr, trial.stderr
            print(source, i, old, '->', new, trial.stderr.split(' Adaptive A5')[0].strip())
        path.write_text(text)
        times = []
        for _ in range(5):
            start = monotonic()
            result = check_output(command, text=True)
            times.append(monotonic() - start)
        print(result.splitlines()[-1], 'median', round(median(times), 3), 's')
