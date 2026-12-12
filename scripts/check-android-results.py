"""Require each test declared in the Android project to run and pass once."""
from pathlib import Path
import re
import sys
from xml.etree import ElementTree

kind, folder = sys.argv[1:]
expected = []
for path in Path('platforms/android/app/src', kind).rglob('*.java'):
    source = path.read_text()
    methods = re.findall(r'@Test\s+public void (\w+)\(\)', source)
    if len(methods) != source.count('@Test'):
        sys.exit(f'unknown test declaration in {path}')
    package = re.search(r'package ([\w.]+);', source)[1]
    expected.extend((package + '.' + path.stem, name) for name in methods)

found = []
for path in Path(folder).rglob('TEST-*.xml'):
    report = ElementTree.parse(path)
    for suite in report.iter('testsuite'):
        if any(int(suite.get(key, '0')) for key in ('errors', 'failures', 'skipped', 'disabled')):
            sys.exit(f'unsuccessful Android tests in {path}')
    for case in report.iter('testcase'):
        if list(case) or case.get('status', 'run') != 'run':
            sys.exit(f'incomplete Android case in {path}: {case.attrib}')
        found.append((case.get('classname'), case.get('name')))
print(f'{kind} discovered: {found}')
if kind == 'editorTest':
    for name in ['WindowTest.adaptiveWindow', 'WindowTest.documentToolbar', 'WindowTest.articleTitle', 'WindowTest.articleDraws', 'WindowTest.articlePictures', 'WindowTest.articleRaces', 'WindowTest.articleRejectedRemoval', 'WindowTest.articleCoalescedClear', 'WindowTest.articleSourceRecovery', 'WindowTest.articleStagedRelease', 'WindowTest.systemFontScale', 'EditorTest.registration']:
        if tuple(('lab.fluxion.basis.' + name).rsplit('.', 1)) not in expected:
            sys.exit(f'missing adaptive test {name}')
minimum = {"test": 4, "androidTest": 6, "editorTest": 13}
if len(expected) < minimum[kind] or sorted(expected) != sorted(found):
    sys.exit(f'missing, duplicate or unknown Android tests, expected {expected}')
