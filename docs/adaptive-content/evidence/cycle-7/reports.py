"""Check only the XML classifier against compiled signatures, after jni.sh."""
from pathlib import Path
from subprocess import check_output, run
from tempfile import TemporaryDirectory
from xml.etree import ElementTree as xml
import os
import re

deps = Path(os.environ.get('BASIS_JAVA_DEPS', '_build/android-source-check'))
cases = []
for name in ('WindowTest', 'EditorTest'):
    cls = 'lab.fluxion.basis.' + name
    result = check_output([deps/'jdk/Contents/Home/bin/javap', '-classpath', '_build/a1-jdk',
                           '-public', cls], text=True)
    cases += [(cls, method) for method in re.findall(r'public void (\w+)\(\);', result)]
print('Compiled public cases', cases)
assert len(cases) == 20
with TemporaryDirectory(dir='_build') as folder:
    for name in ('articlePictures', 'articleCoalescedClear'):
        assert sum(n == name for _, n in cases) == 1
        for fault in ('missing', 'duplicate', 'unknown', 'skipped', 'failure', 'correct'):
            suite = xml.Element('testsuite')
            for cls, method in cases:
                if name == method and fault == 'missing':
                    continue
                node = xml.SubElement(suite, 'testcase', classname=cls, name=method)
                if name != method:
                    continue
                if fault == 'duplicate':
                    xml.SubElement(suite, 'testcase', classname=cls, name=method)
                if fault == 'unknown':
                    node.set('name', 'unknown')
                if fault == 'skipped':
                    node.set('status', 'skipped')
                if fault == 'failure':
                    xml.SubElement(node, 'failure')
            xml.ElementTree(suite).write(Path(folder)/'TEST-synthetic.xml')
            p = run(['python3', 'scripts/check-android-results.py', 'editorTest', folder],
                    capture_output=True, text=True)
            assert p.returncode == int(fault != 'correct'), p.stderr
            if fault != 'correct':
                assert ('incomplete Android case' if fault in ('failure', 'skipped')
                        else 'missing, duplicate or unknown Android tests') in p.stderr, p.stderr
            print('Synthetic XML', name, fault, 'exit', p.returncode)
