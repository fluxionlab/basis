#!/usr/bin/env bash
# After compile-android.sh and desktop-jni.sh. No device is claimed by this test.
set -euo pipefail
root=$PWD
scratch=$(mktemp -d "$PWD/_build/qualify-contact.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
deps="${BASIS_JAVA_DEPS:-$root/_build/android-source-check}"
export BASIS_JAVA_DEPS="$deps" PATH="$deps/jdk/Contents/Home/bin:$PATH" TMPDIR="$scratch"
source=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
probe="$root/docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh"
mkdir -p "$scratch/_build"
cp -R _build/chart-java "$scratch/_build/"
compile() {
    javac -Werror -cp "_build/chart-java/main:$deps/api35.jar" -d "$scratch/_build/chart-java/main" "$scratch/Chart.java"
}
reject() {
    local code=0
    compile
    (cd "$scratch" && bash "$probe") > "$scratch/result" 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" == 1
    grep "terminal dropped in $2/12" "$scratch/result"
}
git show b07a96e:"$source" > "$scratch/Chart.java"
reject old 4
for kind in 3 4; do
    sed "/boolean active = contacts.get/i\\
        if (image == null && kind == $kind) return false;
" "$source" > "$scratch/Chart.java"
    reject "skip-$kind" 2
done
cp "$source" "$scratch/Chart.java"
compile
(cd "$scratch" && bash "$probe") > "$scratch/result"
test "$(grep -c 'result=true contacts=0 pointers=0 captures=0 disallow=false nextDown=7' "$scratch/result")" == 12
echo "restored 12/12"
# Validate execution/discovery checks with explicit synthetic reports.
# Only the compiled Android declaration inventory is real in this section.
python3 - "$scratch" <<'PY'
import subprocess,sys
from pathlib import Path
p = Path(sys.argv[1])
methods = ['gestures','journey','surfaceLoss','board']
def report(cases):
    rows = ''.join(f'<testcase classname="lab.fluxion.basis.ChartTest" name="{c}"/>' for c in cases)
    (p/'TEST-check.xml').write_text('<testsuite>'+rows+'</testsuite>')
    return subprocess.run(['python3','scripts/check-android-results.py','canvasTest',str(p),
                           '_build/chart-java/tests'],text=True,capture_output=True)
print('Synthetic XML and logcat parser fixtures only')
real = report(methods)
assert not real.returncode, real.stderr
print(real.stdout.splitlines()[0])
for rows in [methods[:2]+methods[3:],methods+['extra'],methods+[methods[2]]]:
    r=report(rows)
    assert r.returncode==1 and 'missing, duplicate or unknown Android tests' in r.stderr, r
    print('rejected XML',rows)
base = real.stdout
for line in Path('docs/embedded-canvas/evidence/cycle-4/ios.txt').read_text().splitlines():
    if not line.startswith(('ChartE1 ','ChartE2 ')):continue
    row=line.split()
    if row[1]=='frame':
        if row[0]=='ChartE1': row[11]='1'
        else: row[10]='2'
    base+=' '.join(row)+'\n'
for phase in range(3):
    for end in (1,3):
        for x in (56,140):
            base+=f'ChartLoss {phase} {end} {x} 2 7\n'
def check(text):
    (p/'test.log').write_text(text)
    return subprocess.run(['python3','scripts/check-canvas.py','android',str(p/'test.log'),
        'docs/embedded-canvas/evidence/cycle-4/roundtrip.txt'],capture_output=True,text=True)
r=check(base)
assert not r.returncode, r.stderr
print('complete synthetic fixture accepted')
one='ChartLoss 1 3 56 2 7\n'
for label,trace,reason in [
    ('missing end',base.replace(one,''),'wrong loss callbacks'),
    ('late repeat',base+one,'wrong loss callbacks'),
    ('unknown',base+'ChartLoss 3 1 56 2 7\n','wrong loss callbacks'),
    ('wrong count',base.replace(one,one.replace('2 7','1 7')),'wrong loss callbacks'),
    ('missing method',base.replace('surfaceLoss','other'),'unknown android chart tests')]:
    r=check(trace)
    assert r.returncode==1 and reason in r.stderr, r.stderr
    print('rejected log',label,reason)
PY
