"""Parser qualification. Android counters and XML below are synthetic, not device evidence."""
from pathlib import Path
import contextlib
import io
import re
import runpy
import subprocess
import tempfile
from xml.etree import ElementTree as ET

directory = Path('_build/android-source-check').resolve()
script = runpy.run_path('scripts/check-editor-platform.py')
archive = Path('_build/hosts/editor/roundtrip.txt').read_text()
ios = Path('_build/hosts/editor/ios.txt').read_text()
script['check'](archive, ios)
rows = [r for r in ios.splitlines() if r.startswith('BasisEditor ')]
android = []
for row in script['expected_rows'](archive, True):
    if ' step=' not in row:
        android.append('BasisEditor ' + row)
        continue
    fields = dict(p.split('=') for p in row.split()[1:])
    mounts = int(fields['stats'].split(',')[17])
    if row.startswith('E4 '):
        counters = f'layouts={mounts} snapshots=0 setters=0 measures={mounts} decisions=0'
    else:
        same, = [p for p in rows if p.startswith('BasisEditor ' + row + ' layouts=')]
        counters = re.sub('measures=[0-9]+', f'measures={mounts}', 'layouts=' + same.split(' layouts=')[1])
    android.append(f'BasisEditor {row} {counters}')

def check(lines, is_android):
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            script['check'](archive, '\n'.join(lines), android=is_android)
        return True
    except SystemExit:
        return False

for tests, device in ((rows,False),(android,True)):
    assert check(tests, device)
    changes = 0
    for i, row in enumerate(tests):
        assert not check(tests[:i]+tests[i+1:], device)
        if i:
            assert not check(tests[:i-1]+[row,tests[i-1]]+tests[i+1:], device)
        for match in re.finditer('[^ ]+=[^ ]*', row):
            mutated = row[:match.end()] + 'x' + row[match.end():]
            assert not check(tests[:i]+[mutated]+tests[i+1:],device)
            changes += 1
        if ' step=' in row:
            corrupted = re.sub('snapshots=[0-9]+','snapshots=123',row)
            assert not check(tests[:i]+[corrupted]+tests[i+1:],device)
    assert not check(tests + ['BasisEditor Unknown'],device)
    print('Checker only', 'Android synthetic counters' if device else 'UIKit',
          'deleted',len(tests),'swapped',len(tests)-1,'changed fields', changes, 'bad counters and unknown rejected')

with tempfile.TemporaryDirectory(dir=directory) as reports:
    filename = Path(reports,'TEST-fixture.xml')
    for kind, java in (('test','BoundsTest'), ('androidTest','CounterTest'), ('editorTest','EditorTest')):
        cls = 'lab.fluxion.basis.' + java
        bytecode = subprocess.check_output([directory/'jdk/Contents/Home/bin/javap','-J-XX:-UsePerfData',
            f'-J-Duser.home={directory}', '-classpath',directory/'classes','-v',cls],text=True)
        tests = []
        for line in bytecode.splitlines():
            method = re.fullmatch('  public void (\\w+)\\(\\);',line)
            if method: name = method[1]
            if line.strip() == 'org.junit.Test': tests.append(name)
        print('Compiled',kind,tests)
        def accepted(cases):
            suite = ET.Element('testsuite')
            for case in cases:
                ET.SubElement(suite,'testcase',classname=cls,name=case)
            ET.ElementTree(suite).write(filename)
            return not subprocess.run(['python3','scripts/check-android-results.py',kind,reports],
                                      capture_output=True).returncode
        assert accepted(tests)
        assert not accepted(tests + ['unknown'])
        for i in range(len(tests)):
            assert not accepted(tests[:i] + tests[i+1:])
            assert not accepted(tests + [tests[i]])
        print('Synthetic XML omitted, duplicate, unknown rejected')
