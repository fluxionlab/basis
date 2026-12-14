"""Compare committed app and simulator traces, qualify the transfer check."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys

log = Path(__file__).with_name('worker-ci.txt').read_text()
traces = [r for r in log.splitlines() if r.startswith('Handover ')]
assert len(traces) == 28, len(traces)
for i, backend in enumerate(['native', 'js', 'wasm-gc']):
    assert traces[7*i:7*i+7] == traces[21:], backend
    print(f'{backend} and UIKit match on 7/7 handovers')
ios = traces[21:]
with TemporaryDirectory(dir='_build') as d:
    probe = Path(d) / 'check.txt'
    def check(lines, status, reason):
        probe.write_text('\n'.join(lines)+'\n')
        result = subprocess.run([sys.executable, 'scripts/check-editor-handover.py', str(probe)],
                                text=True, capture_output=True)
        assert result.returncode == status and reason in result.stdout + result.stderr, result
    check(ios, 0, 'passed=7')
    for i in range(7):
        check(ios[:i]+ios[i+1:], 1, 'unknown or missing')
        for old, new in [('clean=1','clean=0'), ('write=好','write=拟'), ('ended=', 'ended=迟'),
                         ('version=', 'version=9'), ('mark=0,2','mark=-1,-1') if i in (0, 1, 2, 6)
                         else ('mark=-1,-1', 'mark=0,2')]:
            changed = ios.copy()
            changed[i] = changed[i].replace(old,new)
            check(changed, 1, 'wrong handover result')
    check(ios+['Handover path=unknown'], 1, 'unknown or missing')
    print('Rejected each deletion and 35 incorrect status values, including KE-C7-01, plus one unknown row')
    check(ios, 0, 'passed=7')
    print('Unmodified simulator sample accepted before and after')
