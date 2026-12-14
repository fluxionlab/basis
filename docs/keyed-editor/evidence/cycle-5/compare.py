"""Cross-check all records from G and test each repair path independently."""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

records = Path(__file__).with_name('worker-ci.txt').read_text().splitlines()
archive = [row for row in records if row.startswith(('E1', 'E2', 'E4', 'KE2', 'KE3'))][-276:]
for prefix, size in [('E1', 21), ('E2', 21), ('E4', 18), ('KE2', 56), ('KE3', 160)]:
    rows = [row for row in records if row.startswith(prefix)]
    assert len(rows) == 4*size, (prefix, len(rows))
    reference = rows[-size:]
    for i in range(3):
        assert rows[i*size:(i+1)*size] == reference, (prefix, i)
    print(f'{prefix} Native = JS = Wasm-GC = C11, records per backend = {size}')
    assert [row for row in archive if row.startswith(prefix)] == reference
print(f'Total per backend = {len(archive)}')
with TemporaryDirectory(dir='_build') as d:
    trace = Path(d) / 'repair.txt'
    def check(lines, wanted):
        trace.write_text('\n'.join(lines)+'\n')
        result = subprocess.run([sys.executable, 'scripts/check-editor-coverage.py', str(trace)],
                                capture_output=True, text=True)
        assert result.returncode == wanted, result
        return result.stdout + result.stderr
    check(archive, 0)
    for path in range(10, 31):
        rows = archive.copy()
        i = next(i for i, row in enumerate(rows)
                 if row.startswith(f'KE3 path={path} ') and row.split()[3] in
                 ('action=47', 'action=48', 'action=49', 'action=11'))
        expected, wrong = ((':26032:3,', ':20320:3,') if path in (13, 17, 21, 25, 29)
                           else (':20320:3,', ':110,105:3,'))
        rows[i] = rows[i].replace(expected, wrong)
        assert f"unexpected KE3 records paths=['path={path}']" in check(rows, 1)
        print(f'path={path} repair value mutation rejected')
    check(archive, 0)
    print('Unmodified archive accepted before and after all mutations.')
