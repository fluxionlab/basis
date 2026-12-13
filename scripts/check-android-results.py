"""Require each test declared in the Android project to run and pass once."""
from pathlib import Path
import re
import subprocess
import sys
from xml.etree import ElementTree

kind, folder, *classes = sys.argv[1:]
expected = []
for path in Path('platforms/android/app/src', kind).rglob('*.java'):
    source = path.read_text()
    methods = re.findall(r'@Test\s+public void (\w+)\(\)', source)
    if len(methods) != source.count('@Test'):
        sys.exit(f'unknown test declaration in {path}')
    package = re.search(r'package ([\w.]+);', source)[1]
    expected.extend((package + '.' + path.stem, name) for name in methods)

# The device gate also supplies the javac output from this exact Gradle
# invocation. Keep report-only checks usable for isolated negative tests.
if classes:
    directory, = classes
    methods = subprocess.check_output([
        'java', '--add-exports', 'java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED',
        '--add-exports', 'java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED',
        'scripts/AndroidTests.java', directory], text=True)
    compiled = [tuple(line.split()) for line in methods.splitlines()]
    print(f'{kind} compiled: {compiled}')
    if not compiled or sorted(compiled) != sorted(expected):
        sys.exit(f'unknown or missing compiled Android tests, expected {expected}')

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
    for name in ['PasskeyTest.login', 'EditorTest.oneTimeCode', 'WindowTest.windows', 'WindowTest.adaptiveWindow', 'WindowTest.documentToolbar', 'WindowTest.articleTitle', 'WindowTest.articleDraws', 'WindowTest.articlePictures', 'WindowTest.articleFocus', 'WindowTest.articleRaces', 'WindowTest.articleRejectedRemoval', 'WindowTest.articleCoalescedClear', 'WindowTest.articleSourceRecovery', 'WindowTest.articleStagedRelease', 'WindowTest.systemFontScale', 'EditorTest.registration']:
        if tuple(('lab.fluxion.basis.' + name).rsplit('.', 1)) not in expected:
            sys.exit(f'missing editor test {name}')
if kind == 'articleTest' and sorted(expected) != [
        ('lab.fluxion.basis.ArticleTest', 'article'), ('lab.fluxion.basis.NavigationTest', 'navigation'),
        ('lab.fluxion.basis.NavigationTest', 'overlayGeometry'), ('lab.fluxion.basis.SystemBackTest', 'ordinaryBack')]:
    sys.exit('missing or unknown ordinary article test')
if kind == 'canvasTest' and sorted(expected) != [
        ('lab.fluxion.basis.ChartTest', 'board'), ('lab.fluxion.basis.ChartTest', 'gestures'),
        ('lab.fluxion.basis.ChartTest', 'interaction'), ('lab.fluxion.basis.ChartTest', 'journey'),
        ('lab.fluxion.basis.ChartTest', 'sharedParagraph'), ('lab.fluxion.basis.ChartTest', 'surfaceLoss')]:
    sys.exit('missing or unknown ordinary chart test')
minimum = {"canvasTest": 6, "test": 4, "androidTest": 6, "editorTest": 13, "articleTest": 4}
if len(expected) < minimum[kind] or sorted(expected) != sorted(found):
    sys.exit(f'missing, duplicate or unknown Android tests, expected {expected}')
