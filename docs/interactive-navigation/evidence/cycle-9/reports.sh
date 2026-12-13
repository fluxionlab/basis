#!/usr/bin/env bash
# Prove the reporting gate requires the compiled overlay test. No device.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out=$(mktemp -d "$PWD/_build/overlay-reports.XXXXXX")
export TMPDIR="$out"
# Get the exact output directory from the same compile run.
sed '/^out=$(mktemp/c\
out=$TMPDIR
' docs/interactive-navigation/evidence/cycle-6/java-check.sh > "$out/compile.sh"
bash "$out/compile.sh" > "$out/compiled"
python3 - "$out" <<'PY'
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as E
folder = Path(sys.argv[1])
classes = folder / 'classes-4'
records = (folder / 'compiled').read_text().splitlines()
tests = [s.split() for s in records if any(k in s for k in ('.ArticleTest ', '.NavigationTest ', '.SystemBackTest '))]
case, = [pair for pair in tests if pair[1] == 'overlayGeometry']
report = folder / 'reports'
report.mkdir()
for name, rows in (('missing',[row for row in tests if row != case]),('duplicate',tests+[case]),('complete',tests)):
    suite = E.Element('testsuite', tests=str(len(rows)))
    for owner, method in rows:
        E.SubElement(suite,'testcase', classname=owner, name=method)
    E.ElementTree(suite).write(report / 'TEST-app.xml')
    result = subprocess.run(['python3','scripts/check-android-results.py','articleTest',report,classes],
                            capture_output=True, text=True)
    print('synthetic', name, 'exit', result.returncode)
    if name == 'complete':
        print(result.stdout.strip())
        assert result.returncode == 0 and result.stdout.count('overlayGeometry') == 2
    else:
        print(result.stderr.strip())
        assert result.returncode == 1 and 'missing, duplicate or unknown Android tests' in result.stderr
PY
