"""Compare all four replays, then corrupt each E3 branch independently."""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

records = Path(__file__).with_name("accept-ci.txt").read_text().splitlines()
archive = [row for row in records if row.startswith(('E1', 'E2', 'E4', 'KE2', 'KE3', 'E3'))][-328:]
for prefix, size in [('E1', 21), ('E2', 21), ('E4', 18), ('KE2', 56), ('KE3', 160), ('E3', 52)]:
    rows = [row for row in records if row.startswith(prefix)]
    assert len(rows) == 4*size, (prefix, len(rows))
    reference = rows[-size:]
    for i in range(3):
        assert rows[i*size:(i+1)*size] == reference, (prefix, i)
    assert [row for row in archive if row.startswith(prefix)] == reference
    print(f'{prefix} Native = JS = Wasm-GC = C11, records per backend = {size}')
print(f'Total per backend = {len(archive)}')
with TemporaryDirectory(dir='_build') as d:
    trace = Path(d) / 'e3.txt'
    def check(lines, wanted, needle):
        trace.write_text('\n'.join(lines)+'\n')
        result = subprocess.run([sys.executable, 'scripts/check-editor-coverage.py', str(trace)],
                                capture_output=True, text=True)
        assert result.returncode == wanted, result
        assert needle in result.stdout + result.stderr, result
    check(archive, 0, 'K1/K2 E3 passed=45')
    for path, step, old, bad in [
        (0, 3, '3,1,3', '3,1,2'),
        (0, 5, 'work=0', 'work=1'),
        (0, 8, 'accepted=0', 'accepted=1'),
        (1, 4, '20320', '25311'),
        (2, 4, '3,0,0', '3,1,1'),
        (3, 4, '3,2,2', '2,2,2'),
        (4, 7, 'accepted=0', 'accepted=1'),
        (5, 3, ',4,4,1', ',4,4,0'),
    ]:
        test = archive.copy()
        i = next(i for i, row in enumerate(test) if row.startswith(f'E3 path={path} step={step} '))
        test[i] = test[i].replace(old, bad, 1)
        check(test, 1, 'unexpected E3 record')
        print(f'{path=} {step=} rejected {old} -> {bad}')
    test = archive.copy()
    test[-5], test[-4] = test[-4], test[-5]
    check(test, 1, 'unexpected E3 record')
    check(archive[:-1], 1, 'unknown=1 incomplete or extra E3')
    check(archive+['E9 path=0 step=0'], 1, 'unknown=1 unknown editor record')
    print('Rejected reordered steps, missing invalid-input report, and unknown E9.')
    check(archive, 0, 'K1/K2 E3 passed=45')
    print('Unmodified archive accepted before and after all mutations.')
    corruptions = 0
    for i, line in enumerate(archive):
        if line.startswith('E3 path='):
            bad = archive.copy()
            before, after = line.split(' edit=')
            fields = after.split(',')
            fields[5] = str(1 - int(fields[5]))
            bad[i] = before + ' edit=' + ','.join(fields)
            check(bad, 1, 'unexpected E3 record')
            corruptions += 1
    assert corruptions == 45
    print('Single focus error detected at each of 45 E3 points.')
    check(archive, 0, 'K1/K2 E3 passed=45')
