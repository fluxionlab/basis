#!/bin/bash
# Keep the previous probe inputs and verdicts. Add Q to independent cold
# rasters and expose Android MotionEvent flags to the desktop test doubles.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/prior.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp" BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
base=docs/embedded-canvas/evidence
python3 - "$tmp" <<'PY'
from pathlib import Path
import sys
d=Path(sys.argv[1])
base=Path('docs/embedded-canvas/evidence')
def old(n,name):
    return (base/f'cycle-{n}/{name}.sh').read_text()
def save(name,text):
    (d/(name+'.sh')).write_text(text)
wire=old(4,'desktop-jni')
q='190,8,4,144,0x93abc9ffL,180,68,24,24,0x1768eaffL'
wire=wire.replace('52,68,24,24,0x1768eaffL}', '52,68,24,24,0x1768eaffL,'+q+'}')
wire=wire.replace('        assert Arrays.equals(data, expected)', '''        if (full) {
            int end=expected.length;
            expected=Arrays.copyOf(expected,end+10);
            System.arraycopy(new double[]{'''+q+'''},0,expected,end,10);
        }
        assert Arrays.equals(data, expected)''')
save('desktop-jni',wire)
save('qualify-jni',old(4,'qualify-jni'))
loss=old(4,'accept4-loss').replace('    public int getActionIndex()', '    public int getFlags(){return 0;}\n    public int getActionIndex()')
save('loss',loss)
for name in ['contact','accept5-id','qualify']:
    text=old(5,name).replace('$root/docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh',str(d/'loss.sh')).replace('docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh',str(d/'loss.sh'))
    text=text.replace("'surfaceLoss','board'", "'surfaceLoss','board','interaction'").replace("('ChartE1 ','ChartE2 ')", "('ChartE1 ','ChartE2 ','ChartE3 ')").replace("else: row[10]='2'", "elif row[0]=='ChartE2': row[10]='2'").replace('docs/embedded-canvas/evidence/cycle-4/ios.txt','_build/hosts/canvas/ios.txt').replace('docs/embedded-canvas/evidence/cycle-4/roundtrip.txt','_build/hosts/canvas/roundtrip.txt')
    save(name,text)
prior=old(4,'prior').replace('if j>0 && j!=y0', 'if j>0 && j!=top(68) && j!=top(92) && j!=y0')
prior=prior.replace('if marker && x >= x0', '''if j>=top(68) && j<top(92) && x>=left(180) && x<left(204) {
              0x1768EAFFU
            } else if track && x>=left(190) && x<left(194) {
              0x93ABC9FFU
            } else if marker && x >= x0''')
prior=prior.replace('bash "$scratch/accept1.sh"', '''sed -i '' 's/self.value = pos.y().max(12).min(148)/self.value = y/g' "$scratch/accept2.sh"
bash "$scratch/accept1.sh"''')
save('prior',prior)
save('coverage',old(4,'coverage').replace('==63','==157').replace('mbt:0-3','mbt:0-4').replace("return\"') == 3", "return\"') == 4"))
PY
for name in "$@"; do
    echo ">>> $name"
    bash "$tmp/$name.sh"
    echo "exit=0"
done
