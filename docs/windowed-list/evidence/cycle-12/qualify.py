"""Parser unit experiment only. No Android View results are produced or claimed."""
from pathlib import Path
import re
import subprocess
import tempfile

# Use the just-executed device-independent inputs and observations. Provide
# deliberately artificial Android work fields to exercise only the parser
# locally. Actual device gates never read these fixtures.
print('Parser-only test with synthetic Android counters. Not a device replay.')
source = Path('_build/hosts/editor/ios.txt').read_text()
fixture = []
for line in source.splitlines():
    if line.startswith(('Publication ', 'PixelEdge ')):
        fixture.append(line)
    if not line.startswith('BasisWindow mode='):
        continue
    line = re.sub(r'mode=\d ', '', line)
    if ' native=' in line:
        body, tail = line.split(' native=')
        edits, decisions, scrolls, corrections = tail.split(',')[2:]
        fields = dict(pair.split('=') for pair in body.split() if '=' in pair)
        if fields['step'] == '0' or fields['action'] == '-15':
            work = 0
        if fields['work'][0] == '1' and not (' W4Head ' in line and fields['action'] == '-101'):
            work += 6
        line = body + ' android=' + ','.join(map(str,[work,work,edits,decisions,scrolls,corrections,work,work,work]))
    fixture.append(line)
fixture += ['BasisWindow coast 1 10 6 1 0 3 202', 'BasisWindow density=2.0 edges=56 clean=1']
assert {line.split()[1] for line in fixture if line.startswith('BasisWindow scale=')} == {'scale=2','scale=3'}
script = Path('scripts/test-host-failures.sh').read_text().split('    android=../hosts/editor/android.txt\n')[1].split('\nfi\n')[0]
with tempfile.TemporaryDirectory(dir='_build') as directory:
    path = Path(directory) / 'checker-only'
    path.write_text('\n'.join(fixture))
    def check(file, error=''):
        result = subprocess.run(['python3','scripts/check-editor-coverage.py','--android',str(file)],text=True,capture_output=True)
        if result.returncode != int(bool(error)) or error not in result.stderr:
            raise AssertionError(result.stderr)
    check(path)
    print('Positive format accepted. Fault injections from test-host-failures.sh:')
    for mutation, name, expected in re.findall(r"sed '([^']+)' .*?\n    expect_failure '([^']+)' 1 '([^']+)'",script):
        bad = Path(directory) / 'negative'
        bad.write_bytes(subprocess.check_output(['sed',mutation,str(path)]))
        check(bad,expected)
        print('Rejected',name,expected)
