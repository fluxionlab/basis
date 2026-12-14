from pathlib import Path
import sys
import subprocess
from tempfile import TemporaryDirectory
e = Path(__file__).resolve().parent
earlier = e.parent/'cycle-7'/'accept-qualify.py'
exec(compile(earlier.read_text(), str(earlier), 'exec'))
transfers = [r for r in log.splitlines() if r.startswith('Handover ')]
assert len(transfers)==28
for batch in range(4):
    assert transfers[7*batch:7*batch+7] == transfers[-7:]
print('All four sources agree on 7 handovers.')
before = [74, 3, 2, 63, 62, 4, 0]
after = [4, 62, 63, 0, 0, 0, 4]
ended = ['你', '', 'ni', 'ni', '', '你', '你']
actual = transfers[-7:]
for index, row in enumerate(actual):
    mark = '0,2' if after[index] else '-1,-1'
    version = 2 if after[index] else 3
    assert row == f'Handover path={index} before={before[index]} after={after[index]} version={version} mark={mark} ended={ended[index]} write=好 clean=1'
with TemporaryDirectory(dir='_build') as temp:
    probe = Path(temp)/'transfer.log'
    def expect(data, code):
        probe.write_text('\n'.join(data)+'\n')
        run = subprocess.run([sys.executable, 'scripts/check-editor-handover.py', str(probe)], capture_output=True, text=True)
        assert run.returncode == code and not 'Traceback' in run.stderr, run
    expect(actual,0)
    for i, r in enumerate(actual):
        expect(actual[:i]+actual[i+1:],1)
        if i: expect(actual[:i-1]+[r,actual[i-1]]+actual[i+1:],1)
        for field in ['path','before','after','version','mark','ended','write','clean']:
            edited = actual.copy()
            edited[i] = ' '.join((field+'='+('-1,-1' if after[i] else '0,2') if field=='mark' else field+'=9') if f.startswith(field+'=') else f for f in r.split(' '))
            expect(edited,1)
    expect(actual+['Handover path=unknown'],1)
    expect(actual,0)
    print('Rejected 7 deletions, 6 adjacent swaps, 56 changes (including KE-C7-01 on 4 rows) and 1 unknown handover.')
