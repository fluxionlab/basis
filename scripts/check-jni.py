"""Check the Java/C boundary even without a local SDK. The Android build uses javac -h."""
from pathlib import Path
import re
import subprocess
import sys

android = Path('platforms/android')
src = (android/'app/src/main/java/lab/fluxion/basis/Native.java').read_text()
bridge = (android/'bridge.c').read_text()
prefix = 'Java_' + re.search(r'package ([\w.]+);', src)[1].replace('.', '_') + '_Native_'
codes = {'int': 'I', 'double': 'D', 'boolean': 'Z', 'String': 'Ljava/lang/String;',
         'String[]': '[Ljava/lang/String;', 'double[]': '[D', 'void': 'V'}
types = {'Native': 'jobject', 'String': 'jstring', 'int': 'jint', 'double': 'jdouble', 'boolean': 'jboolean'}
exports = set()
callbacks = set()
prototypes = []
for line in src.splitlines():
    if not re.search(r'\b(native|abstract)\b', line) or ' class ' in line:
        continue
    kind, result, name, params = re.fullmatch(
        r'\s*(final native|abstract) (\S+) (\w+)\(([^)]*)\);', line).groups()
    fields = [p.split()[0] for p in params.split(',')] if params else []
    if kind == 'abstract':
        callbacks.add((name, '(' + ''.join(codes[t] for t in fields) + ')' + codes[result]))
    else:
        exports.add(prefix + name)
        args = ', '.join(['JNIEnv *', 'jobject'] + [types[t] for t in fields])
        prototypes.append(f'JNIEXPORT {types[result]} JNICALL {prefix}{name}({args});')
calls = re.findall(r'GetMethodID\(env, cls, "(\w+)", "([^"]+)"\)', bridge)
if not callbacks or sorted(callbacks) != sorted(calls):
    sys.exit(f'JNI callback mismatch: expected {callbacks}, found {calls}')
# Each group has a real host replay. Fail closed on an extra declaration
# even if a matching C implementation and object export were both added.
common = {'open', 'replace', 'viewport', 'buttonEvent', 'sessions', 'send', 'tick', 'stat', 'close'}
editor = {'editorViewport', 'snapshot', 'move', 'picture', 'fontScale', 'documentEvent',
          'scroll', 'offsetCurrent', 'nextWindow', 'fixture'}
if exports != {prefix + name for name in common | editor | {'back', 'chartInput'}} or \
        {name for name, _ in callbacks} != {'applyEditors', 'applyCanvas', 'canvasHold', 'feedback', 'measure', 'retire', 'apply'}:
    sys.exit('unknown or missing JNI coverage')
if len(sys.argv) == 1:
    print('\n'.join(prototypes))
else:
    symbols = subprocess.check_output([*sys.argv[1:-1], '-g', sys.argv[-1]], text=True)
    found = sorted(re.findall(r'\bT _?(Java_\w+)$', symbols, re.M))
    if sorted(exports) != found:
        sys.exit(f'JNI symbol mismatch: expected {exports}, found {found}')
    print(f'JNI: {len(found)} Java methods, {len(calls)} callbacks')
