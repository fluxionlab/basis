"""Check the restored identity, ordering and work diagnostics on all hosts."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

modes = [(mode, 'moon', Path('_build/n3-'+mode+'.txt')) for mode in ('native','js','wasm-gc')]
modes += [(mode, mode, Path('_build/hosts/article') / name)
          for mode, name in [('c11', 'roundtrip.txt'), ('ios', 'ios.txt')]]

cases = [
    # Independent, zero-based field indexes in the observed publications.
    (13, -15, 'edit', 3, 'wrong recovered editing identity'),
    (13, -15, 'edit', 12, 'wrong recovered editing identity'),
    (10, -15, 'work', 58, 'wrong recovery lifecycle'),
    (10, -15, 'work', 51, 'wrong recovery lifecycle'),
    (10, -15, 'work', 10, 'wrong recovery lifecycle'),
    (10, -15, 'feedback', 0, 'wrong recovery presentation'),
    (16, -16, 'work', 1, 'wrong recovery lifecycle'),
    (17, -3, 'work', 49, 'wrong recovery lifecycle'),
    (9, -14, 'native', 1, 'wrong recovery host work'),
    (8, -13, 'work', 29, 'wrong recovery lifecycle'),
]

for mode, source, path in modes:
    original = path.read_text().splitlines()
    with TemporaryDirectory(dir='_build') as tmp:
        changed = Path(tmp) / 'trial.txt'
        for step, op, field, index, diagnosis in cases:
            lines = original.copy()
            row, = [i for i, line in enumerate(lines)
                    if line.startswith(f'N4 frame cap=1 step={step} op={op} ')]
            columns = lines[row].split()
            column, = [i for i, token in enumerate(columns) if token.startswith(field+'=')]
            data = columns[column].split('=')[1].split(',')
            data[index] = str(int(data[index]) + 1)
            columns[column] = field + '=' + ','.join(data)
            lines[row] = ' '.join(columns)
            changed.write_text('\n'.join(lines)+'\n')
            result = subprocess.run(['python3','scripts/check-navigation.py',source,changed],
                                    capture_output=True, text=True)
            assert result.returncode == 1 and diagnosis in result.stderr, result
            print(f'{mode} step={step} op={op} {field}[{index}] rejected by {diagnosis}')
    subprocess.run(['python3','scripts/check-navigation.py',source,path],check=True,stdout=subprocess.DEVNULL)
    print(f'{mode} restored control passed')
