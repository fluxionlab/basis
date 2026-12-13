"""Validate compiled JUnit discovery and XML accounting. No device results here."""
from pathlib import Path
import subprocess
import tempfile
from xml.etree import ElementTree as xml

root = Path('_build/s7-java')
for suite in ('articleTest', 'test', 'editorTest', 'androidTest'):
    cases = [line.split() for line in (root / (suite + '.txt')).read_text().splitlines()]
    with tempfile.TemporaryDirectory(dir=root) as folder:
        for fault in ('correct', 'missing', 'duplicate', 'unknown', 'skipped', 'failure', 'wrongBytecode'):
            data = xml.Element('testsuite')
            for i, (cls, name) in enumerate(cases):
                if not i and fault == 'missing':
                    continue
                node = xml.SubElement(data, 'testcase', classname=cls, name=name)
                if i:
                    continue
                if fault == 'duplicate':
                    xml.SubElement(data, 'testcase', classname=cls, name=name)
                elif fault == 'unknown':
                    node.set('name', 'unknown')
                elif fault == 'skipped':
                    node.set('status', 'skipped')
                elif fault == 'failure':
                    xml.SubElement(node, 'failure')
            xml.ElementTree(data).write(Path(folder) / 'TEST-synthetic.xml')
            classes = root / (('test' if suite == 'articleTest' else 'articleTest')
                              if fault == 'wrongBytecode' else suite)
            result = subprocess.run(['python3', 'scripts/check-android-results.py', suite, folder, classes],
                                    capture_output=True, text=True)
            assert result.returncode == int(fault != 'correct'), result
            if fault == 'wrongBytecode':
                assert 'unknown or missing compiled' in result.stderr, result
            elif fault in ('skipped', 'failure'):
                assert 'incomplete Android case' in result.stderr, result
            elif fault != 'correct':
                assert 'missing, duplicate or unknown' in result.stderr, result
            print('Synthetic XML', suite, len(cases), fault, 'exit', result.returncode)
