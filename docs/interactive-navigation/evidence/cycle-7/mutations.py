"""Replay one deliberate fault at a time on real N3 output."""
from pathlib import Path
import subprocess
import tempfile

# Each index is zero-based in the matching log field. These are changes
# relative to a control log, not expectations inferred from it.
def mutate(source, path, cases):
    real = path.read_text().splitlines()
    with tempfile.TemporaryDirectory(dir='_build') as tmp:
        trial = Path(tmp) / 'changed.txt'
        for step, name, index, diagnostic in cases:
            rows = real.copy()
            line, = [j for j, row in enumerate(real) if row.startswith(f'N3 frame cap=1 step={step} ')]
            fields = rows[line].split()
            field, = [j for j, item in enumerate(fields) if item.startswith(name+'=')]
            values = fields[field].split('=')[1].split(',')
            values[index] = str(int(values[index]) + 1)
            fields[field] = name + '=' + ','.join(values)
            rows[line] = ' '.join(fields)
            trial.write_text('\n'.join(rows)+'\n')
            result = subprocess.run(['python3', 'scripts/check-navigation.py', source, trial],
                                    capture_output=True, text=True)
            assert result.returncode == 1 and diagnostic in result.stderr, result
            print(f'{source} step={step} {name}[{index}] rejected by {diagnostic}')
    subprocess.run(['python3', 'scripts/check-navigation.py', source, path], check=True,
                   stdout=subprocess.DEVNULL)
    print(f'{source} restored control passed')

identity = 'wrong edit snapshot'
work = 'wrong edit lifecycle'
frame = 'wrong edit presentation'
mutate('moon', Path('_build/n3-native.txt'), [
    (2, 'edit', 15, identity), (3, 'edit', 0, identity),
    (4, 'edit', 3, identity), (5, 'edit', 5, identity),
    (10, 'edit', 12, identity), (11, 'work', 1, work),
    (12, 'work', 54, work), (16, 'edit', 7, identity),
    (18, 'work', 51, work), (20, 'work', 57, work),
    (21, 'calls', 0, frame), (22, 'work', 49, work),
    (23, 'work', 23, work), (24, 'work', 50, work),
    (25, 'work', 10, work), (26, 'work', 4, work),
    (27, 'work', 11, work), (28, 'work', 55, work),
])
mutate('ios', Path('_build/hosts/article/ios.txt'), [
    (2, 'native', 6, 'wrong native input arbitration'),
    (3, 'native', 7, 'wrong native input arbitration'),
    (10, 'native', 5, 'unexpected edit traversal'),
    (21, 'native', 4, 'unexpected edit traversal'),
    (22, 'drawer', 1, frame), (23, 'native', 2, work),
])
