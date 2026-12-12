#!/usr/bin/env bash
# Native Java peer and bridge on desktop. Does not emulate Views or BitmapFactory.
set -euo pipefail
bash docs/adaptive-content/evidence/cycle-7/jni.sh
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
sed -e 's/len(cases) == 20/len(cases) == 23/' \
    -e "s/'articlePictures', 'articleCoalescedClear'/'articleRaces',/" \
    docs/adaptive-content/evidence/cycle-7/reports.py > "$out/reports.py"
python3 "$out/reports.py"
cat > "$out/RaceProbe.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
final class RaceProbe extends Native {
    int g, tag, token, height, calls, measured, retired, op, first, count, offset;
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && size == 16;
        return new double[]{++measured,64,24,16};
    }
    void retire(int id) { retired++; }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] texts, int paragraph, int permille) {
        assert ++calls == 1;
        int n = (texts.length+1)*Bounds.EDITOR_STRIDE;
        assert changes.length==n || changes.length==n+14;
        assert Bounds.editor(Arrays.copyOf(changes,n),texts.length,2) != null;
        if (op==12) {
            assert changes.length==n+14 && changes[n+1]==5 && changes[n+5]==64 && height==40;
            return false;
        }
        count=texts.length;
        first=count==0 ? 0 : (int)changes[14];
        tag=first==1 ? (int)changes[15] : 0;
        if (changes[8]==1) offset=(int)changes[9];
        if (changes.length>n) {
            token=(int)changes[n+1];
            assert changes[n]==tag;
            height=tag==0 ? 0 : (int)(changes[n+5]-changes[n+3]);
            assert height==(tag==0 ? 0 : token==0 ? 40 : token==5 ? 64 : 88);
        }
        return true;
    }
    RaceProbe start() {
        assert nextWindow(g,7);
        RaceProbe h=new RaceProbe();
        h.g=h.open(390,844,2);
        assert h.g>0;
        return h;
    }
    void replay(int repeat) {
        RaceProbe h=null, origin=null;
        int original=0, step=0;
        for (int[] row: EditorJourney.A6) {
            int branch=row[0], action=row[1];
            if (action==0) h=start();
            if (action==9) {
                h=new RaceProbe();
                h.g=h.replace(origin,origin.g,390,844,2);
                assert h.g>origin.g && origin.measured==origin.retired;
            }
            int gen=h.g;
            h.calls=0;
            h.op=action;
            int accepted=0;
            switch(action) {
            case 0: case 9: assert h.editorViewport(gen,390,844,2,0,47,0,34,0); break;
            case 1:
                original=h.tag;
                origin=h;
                assert h.picture(gen,original,5,false,0,0);
                assert !picture(gen,original,5,true,80,64);
                break;
            case 2:
                assert h.picture(gen,h.tag,6,false,0,0);
                if (branch==4) assert !h.picture(gen,original,6,true,80,64);
                if (branch==6) {
                    assert !origin.picture(gen,h.tag,6,true,80,64);
                    assert !h.picture(origin.g,h.tag,6,true,80,64);
                    assert !origin.picture(origin.g,h.tag,6,true,80,64);
                }
                break;
            case 3: case 12:
                accepted=h.picture(origin.g,original,5,true,branch==2 ? 0 : 80,branch==2 ? 0 : 64) ? 1 : 0;
                assert !h.picture(origin.g,original,5,true,0,0);
                break;
            case 4: accepted=h.picture(gen,h.tag,6,true,80,88) ? 1 : 0; break;
            case 5: assert h.scroll(gen,861); h.offset=861; break;
            case 6: case 7: assert h.fixture(gen,action==6 ? 19 : 130); break;
            case 8: {
                RaceProbe other=start();
                assert other.tick(other.g) && other.tag==original;
                assert other.picture(other.g,original,5,false,0,0);
                assert !other.picture(gen,original,5,true,80,64);
                assert !h.picture(other.g,original,5,true,80,64);
                assert other.stat(other.g,46)==5 && h.stat(gen,46)==5;
                assert other.close(other.g) && other.measured==other.retired;
                break;
            }
            case 10: case 11: assert h.documentEvent(gen,action-3); break;
            case 13: break;
            case 14: assert h.fixture(gen,129); break;
            case 15: case 16:
                assert h.close(gen) && h.measured==h.retired && sessions()==1;
                assert !h.picture(gen,original,5,true,0,0) && !h.tick(gen);
                step++;
                continue;
            default: throw new AssertionError();
            }
            assert h.tick(gen)==(action!=12);
            if (repeat==0) System.out.printf("%d %d %d %d %d %d %d %d %d %d %d%n",step,h.stat(gen,46),
                h.stat(gen,47),h.token,h.height,accepted,h.first,h.count,h.offset,h.stat(gen,10),h.calls);
            step++;
        }
        assert step==75;
    }
    public static void main(String[] args) {
        RaceProbe owner=new RaceProbe();
        owner.g=owner.open(390,844,2);
        for (int n=0;n<32;n++) owner.replay(n);
        assert owner.close(owner.g) && owner.sessions()==0;
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/RaceProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.RaceProbe > "$out/observed.txt"
python3 - "$out/observed.txt" <<'PY'
from pathlib import Path
import sys, re, runpy
sys.path.insert(0,'scripts')
ref = runpy.run_path('scripts/check-adaptive.py')
expected=[]
for row, _, _ in ref['race_reference']():
    if 'clean=' in row: continue
    values = list(map(int,re.findall(r'\d+',row.split(' work=')[0])))
    expected.append([values[i] for i in (1,3,4,5,6,8,10,11,12,13,14)])
observed = [list(map(int,row.split())) for row in Path(sys.argv[1]).read_text().splitlines()]
assert len(observed)==len(expected)==65
for a,b in zip(observed,expected): assert a==b,(a,b)
print('Desktop JNI A6 x32, 320 branches, checked 65 frames against independent reference, no sessions after close')
PY
