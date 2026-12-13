"""Exercise the ordinary-root dispatch checks using real macOS logs and synthetic Android XML."""
from pathlib import Path
from xml.etree import ElementTree as xml
import os
import subprocess
import tempfile
import sys

log = Path(sys.argv[1]).read_text().splitlines()
records = [line for line in log if line.startswith(('Standalone article ', 'XCTest discovered '))]
with tempfile.TemporaryDirectory(dir='_build') as folder:
    out = Path(folder)
    test = xml.Element('testsuite')
    xml.SubElement(test, 'testcase', classname='lab.fluxion.basis.ArticleTest', name='article')
    xml.ElementTree(test).write(out/'TEST-synthetic.xml')
    simulated = subprocess.check_output(['python3', 'scripts/check-android-results.py', 'articleTest',
                                        folder, '_build/s7-java/articleTest'], text=True).splitlines()
    environment = dict(os.environ, BASIS_ANDROID='required')
    lines = records + simulated
    changes = 0
    def check(data, expected):
        (out/'log').write_text('\n'.join(data))
        got = subprocess.run(['python3', 'scripts/check-article.py', out/'log'], env=environment,
                             text=True, capture_output=True)
        assert got.returncode == expected, got
        if expected:
            assert 'Missing or' in got.stderr, got
    check(lines, 0)
    for i, line in enumerate(lines):
        if not ('ArticleTest' in line or 'Standalone article' in line):
            continue
        for op, replacement in (('remove', []), ('repeat', [line, line]), ('wrong', [line.replace('ArticleTest', 'OtherTest').replace('288x96', '96x288')])):
            check(lines[:i]+replacement+lines[i+1:], 1)
            changes += 1
            print(op, line, 'exit 1')
    assert changes == 12
    check(lines, 0)
    print('Restored C11, XCTest, simulated Android report. Dispatch check exit 0.')
