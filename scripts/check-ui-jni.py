#!/usr/bin/env python3
"""Check the Phase 2 Android UI Java/C JNI boundary without requiring a local Android SDK."""
from pathlib import Path
import re
import subprocess
import sys

android_ui = Path('platforms/android_ui')
src_path = android_ui / 'app/src/main/java/lab/fluxion/basis/ui/UiNative.java'
bridge_path = android_ui / 'bridge_ui.c'

src = src_path.read_text(encoding='utf-8')
bridge = bridge_path.read_text(encoding='utf-8')

pkg_match = re.search(r'package\s+([\w.]+);', src)
if not pkg_match:
    sys.exit(f'missing package declaration in {src_path}')
prefix = 'Java_' + pkg_match[1].replace('.', '_') + '_UiNative_'

codes = {
    'int': 'I',
    'double': 'D',
    'boolean': 'Z',
    'String': 'Ljava/lang/String;',
    'byte[]': '[B',
    'int[]': '[I',
    'double[]': '[D',
    'void': 'V',
}
c_types = {
    'void': 'void',
    'int': 'jint',
    'double': 'jdouble',
    'boolean': 'jboolean',
    'String': 'jstring',
    'byte[]': 'jbyteArray',
    'int[]': 'jintArray',
    'double[]': 'jdoubleArray',
}

exports = set()
callbacks = set()
prototypes = [
    '#ifndef LAB_FLUXION_BASIS_UI_UINATIVE_H',
    '#define LAB_FLUXION_BASIS_UI_UINATIVE_H',
    '#include <jni.h>',
]

src_no_comments = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
src_no_comments = re.sub(r'//.*', '', src_no_comments)

for line in src_no_comments.splitlines():
    if not re.search(r'\b(native|abstract)\b', line) or ' class ' in line:
        continue
    m = re.fullmatch(r'\s*(final native|static native|abstract)\s+(\S+)\s+(\w+)\(([^)]*)\);', line)
    if not m:
        sys.exit(f'unrecognized JNI declaration in {src_path}: {line.strip()}')
    kind, result, name, params = m.groups()
    fields = [p.strip().split()[0] for p in params.split(',')] if params.strip() else []
    for t in [result, *fields]:
        if t not in codes or t not in c_types:
            sys.exit(f'unsupported JNI type {t!r} in {name}')
    if kind == 'abstract':
        sig = '(' + ''.join(codes[t] for t in fields) + ')' + codes[result]
        callbacks.add((name, sig))
    else:
        exports.add(prefix + name)
        receiver = 'jclass' if kind == 'static native' else 'jobject'
        args = ', '.join(['JNIEnv *', receiver] + [c_types[t] for t in fields])
        prototypes.append(f'JNIEXPORT {c_types[result]} JNICALL {prefix}{name}({args});')

prototypes.append('#endif')

# Check bridge_ui.c does not reference Phase 1 Native symbols or headers.
if 'lab_fluxion_basis_Native' in bridge:
    sys.exit(f'Phase 1 isolation violation in {bridge_path}: references lab_fluxion_basis_Native')
m_forbidden = re.search(r'(?<![\w])(?:basis|editor|canvas)\.h\b', bridge)
if m_forbidden:
    sys.exit(f'Phase 1 isolation violation in {bridge_path}: references {m_forbidden.group(0)}')

calls = re.findall(r'GetMethodID\(env,\s*cls,\s*"(\w+)",\s*"([^"]+)"\)', bridge)
if not callbacks or sorted(callbacks) != sorted(calls):
    sys.exit(f'UI JNI callback mismatch: expected {sorted(callbacks)}, found {sorted(calls)}')

expected_native = {
    'nativeCreateHost',
    'nativeDestroyHost',
    'nativeSelectRoot',
    'nativeMount',
    'nativeTick',
    'nativeReconnect',
    'nativeReconnectExt',
    'nativeDispose',
    'nativeBindWake',
    'nativeUnbindWake',
    'nativeRequestFrame',
    'nativeRequestFrameForInstance',
    'nativeStat',
    'nativeEnqueuePress',
    'nativeEnqueuePointer',
    'nativeEnqueueImageLoaded',
    'nativeEnqueueImageFailed',
    'nativeEnqueueEnvironment',
    'nativeEnqueueScroll',
    'nativeEnqueueTextInputSnapshot',
    'nativeEnqueueTextInputFocus',
    'nativeEnqueueTextInputSubmit',
    'nativeEnqueueNavTransaction',
    'nativeEnqueueCanvasA11yAction',
    'nativeEnqueueCanvasBackingLost',
    'nativeCanvasPointer',
    'nativeComputeCanvasBackingSize',
    'nativeDecodeLocusWire',
    'nativeSubmitFrame',
    'nativeSetRejectNext',
    'nativeMeasureDirect',
    'nativeReleaseLayout',
    'nativeViewAcquire',
    'nativeViewRetire',
    'nativeBeginDrawFlight',
    'nativeEndDrawFlight',
    'nativeAcquireDrawTicket',
    'nativeFinishDrawTicket',
    'nativePoolStats',
    'nativePoolHolders',
    'nativeJniDiagnostics',
    'nativeVerifyBorrowEnqueue',
}
expected_callbacks = {'onMeasure', 'onPhysicalDestroy', 'onApplyFrame', 'onDecodedLocusFrame', 'onWake'}

if exports != {prefix + n for n in expected_native} or {n for n, _ in callbacks} != expected_callbacks:
    sys.exit(
        f'unknown or missing UI JNI coverage: exports={sorted(exports)} callbacks={sorted(callbacks)}'
    )

if len(sys.argv) == 1:
    print('\n'.join(prototypes))
else:
    symbols = subprocess.check_output([*sys.argv[1:-1], '-g', sys.argv[-1]], text=True)
    found = sorted(re.findall(r'\bT _?(Java_\w+)$', symbols, re.M))
    if sorted(exports) != found:
        sys.exit(f'UI JNI symbol mismatch: expected {sorted(exports)}, found {found}')
    print(f'UI JNI verified: methods={len(found)} callbacks={len(calls)} failed=0 unknown=0')
