"""Production and test API-35 compilation inventory, not an instrumentation report."""
from pathlib import Path
import re
import subprocess

home = Path('_build/android-source-check/jdk/Contents/Home')
root = Path('platforms/android/app/src')
classes = Path('_build/android-window/classes')
for suite in ['test', 'androidTest', 'editorTest']:
    expected, found = [], []
    for path in sorted((root/suite).rglob('*.java')):
        code = path.read_text()
        package = re.search(r'package ([\w.]+);', code)[1]
        name = package + '.' + path.stem
        methods = re.findall(r'@Test\s+public void (\w+)\(\)', code)
        assert len(methods) == code.count('@Test')
        expected += [name+'.'+method for method in methods]
        bytecode = subprocess.check_output([home/'bin/javap', '-J-XX:-UsePerfData', '-classpath', classes, '-v', name],text=True)
        for method in bytecode.split('  public void ')[1:]:
            if 'org.junit.Test\n' in method.split('  public ',1)[0]:
                found.append(name+'.'+method.split('(')[0])
    print(suite, 'compiled',len(found), 'declared',len(expected))
    assert sorted(expected)==sorted(found) and found, (expected,found)
    print(*found,sep='\n')
