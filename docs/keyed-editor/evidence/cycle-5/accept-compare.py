"""Read only the current cycle's acceptance run. Compare observations against c4."""
from pathlib import Path
import subprocess as sp

log = Path(__file__).with_name('accept-ci.txt').read_text().splitlines()
prefixes = ('E1','E2','E4','KE2','KE3')
rows = [line for line in log if line.startswith(prefixes)]
archive = rows[-276:]
for name in prefixes:
    part = [line for line in rows if line.startswith(name)]
    expected = [line for line in archive if line.startswith(name)]
    assert part == 4 * expected and expected
    print(name, len(expected), 'Native = JS = Wasm-GC = archive')
assert len(rows) == 4*276
trace = Path('_build/accept-compare.txt')
def validate(lines, message=None):
    trace.write_text('\n'.join(lines)+'\n')
    test = sp.run(['python3','scripts/check-editor-coverage.py',str(trace)],text=True,capture_output=True)
    if message is None:
        assert test.returncode == 0
    else:
        assert test.returncode == 1 and message in test.stderr
validate(archive)
for path in range(10,31):
    sample = [line for line in archive if line.startswith(f'KE3 path={path} ')]
    def fields(line):
        return dict(p.split('=') for p in line.split()[1:])
    before, repair, idle = map(fields, sample[-3:])
    target = '90:4:' if path in range(22,26) else '66:2:'
    new = path in [13,17,21,25,29]
    final = target+('26032' if new else '20320')+':3,1,1,-1,-1,1'
    assert target+'20320:3,1,1,-1,-1,1' in before['shown']
    assert final in repair['shown'] and final in idle['shown']
    def writes(r):
        return int(r['work'].split(',')[3])
    assert writes(idle) == writes(repair) == writes(before)+int(new)
    assert int(idle['stats'].split(',')[28]) == 1+int(path in [12,16,20,24,28])
    index = archive.index(sample[-2])
    mutant = archive.copy()
    mutant[index] = mutant[index].replace(final,final[:-1]+'0')
    validate(mutant,f"unexpected KE3 records paths=['path={path}']")
    print(path, 'actions', ','.join(fields(line)['action'] for line in sample),
          'repair+idle', final, 'delta writes', int(new), 'defocus rejected')
validate([line for line in archive if not line.startswith('KE3Close path=22 ')], 'unknown=1')
validate(archive)
print('Missing exit unknown. Original accepted before and after.')
