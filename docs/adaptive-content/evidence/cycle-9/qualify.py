"""Run the A6 checker against individual faults in actual frame observations."""
from collections import Counter
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import re
import runpy
import sys

sys.path.insert(0, 'scripts')
check = runpy.run_path('scripts/check-adaptive.py')['check_races']
log = Path(sys.argv[1]).read_text()
records = re.findall('^Adaptive A6 .+$', log, re.M)
assert len(records)==375
for i, host in enumerate(('native','js','wasm-gc','c11','ios')):
    rows = records[i*75:(i+1)*75]
    source = host if i >= 3 else 'moon'
    def validate(lines):
        check(source,'\n'.join(lines))
    def reject(lines,reason):
        try:
            with redirect_stdout(StringIO()):
                validate(lines)
        except SystemExit as exc:
            assert str(exc).startswith('K3 A6 passed=0') and reason in str(exc), exc
        else:
            raise AssertionError(lines)
        counts[reason] += 1
    counts = Counter()
    for step,row in enumerate(rows):
        assert row.startswith(f'Adaptive A6 step={step} case=')
        assert row.split(' native=')[0] == records[step].split(' native=')[0]
        reject(rows[:step]+rows[step+1:], 'incomplete A6')
        reject(rows[:step]+[row]+rows[step:], 'incomplete A6')
        if 'clean=' in row:
            reject(rows[:step]+[row.replace('clean=1','clean=0')]+rows[step+1:], 'wrong A6 exit')
        else:
            content = row.partition(' native=')[0]
            for field in re.finditer(r'(?<=[=,])\d+',content):
                fault = row[:field.start()]+str(int(field.group())+1)+row[field.end():]
                reject(rows[:step]+[fault]+rows[step+1:], 'wrong A6 frame')
            reject(rows[:step]+[row.replace(' native=',' other=')]+rows[step+1:], 'unknown A6 record')
            fault = content+' native=0,0,1'
            reject(rows[:step]+[fault]+rows[step+1:], 'wrong A6 native work' if i==4 else 'wrong A6 host work')
    print(host, 'single faults rejected',sum(counts.values()),dict(counts))
    validate(rows)
