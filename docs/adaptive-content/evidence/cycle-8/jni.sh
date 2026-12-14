#!/usr/bin/env bash
# Compile Android and run the existing desktop path, then vary the repair time.
set -euo pipefail
prior=docs/adaptive-content/evidence/cycle-7
bash "$prior/jni.sh"
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
sed -e 's/len(cases) == 20/len(cases) == 22/' \
    -e "s/'articlePictures', 'articleCoalescedClear'/'articleSourceRecovery', 'articleStagedRelease'/" \
    "$prior/reports.py" > "$out/reports.py"
python3 "$out/reports.py"
cat > "$out/RecoveryProbe.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
final class RecoveryProbe extends Native {
    int g, tag, offset, token, height, calls, measured, retired;
    boolean refuse;
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && size == 16;
        return new double[]{++measured,64,24,16};
    }
    void retire(int id) { retired++; }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] texts, int paragraph, int permille) {
        assert ++calls == 1;
        int n = (texts.length+1)*Bounds.EDITOR_STRIDE;
        assert changes.length == n || changes.length == n+14;
        assert Bounds.editor(Arrays.copyOf(changes,n),texts.length,2) != null;
        for (int i=0; i<texts.length; i++) {
            int row=(i+1)*14;
            if (changes[row] == 1) {
                int next=(int)changes[row+1];
                if (tag==0) tag=next;
                assert tag==next;
            }
        }
        if (refuse) {
            assert changes.length == n+14 && changes[n+1] == 5 && changes[n+3] == 48 && changes[n+5] == 112;
            assert changes[8] == 1 && changes[9] == 170;
            return false;
        }
        if (changes[8] == 1) offset=(int)changes[9];
        if (changes.length > n) {
            token=(int)changes[n+1];
            height=(int)(changes[n+5]-changes[n+3]);
            if (height>0) assert changes[n]==tag;
        }
        return true;
    }
    void frame(boolean good) {
        calls=0;
        assert tick(g)==good;
    }
    void replay(int refusals, int repair) {
        g=open(390,844,2);
        assert g!=0;
        frame(true);
        assert fixture(g,9);
        frame(true);
        assert picture(g,tag,5,false,0,0);
        frame(true);
        assert scroll(g,146);
        offset=146;
        frame(true);
        assert picture(g,tag,5,true,80,64) && fixture(g,9);
        frame(false);
        assert calls==0 && height==40 && token==0 && offset==146 && stat(g,47)==5;
        // Repair before, during, or after the first successful submission.
        for (int i=0; i<=refusals+1; ++i) {
            if (repair==i) assert fixture(g,19);
            refuse=i<refusals;
            frame(!refuse);
            if (i<=refusals) assert calls==1;
            assert height==(refuse ? 40 : 64) && token==(refuse ? 0 : 5);
            assert offset==(refuse ? 146 : 170);
        }
        frame(true);
        assert calls==0 && stat(g,28)==1;
        assert fixture(g,129);
        frame(true);
        assert height==0 && token==0 && measured==retired;
        assert close(g) && !tick(g);
    }
    public static void main(String[] args) {
        RecoveryProbe owner = new RecoveryProbe();
        int generation = owner.open(390,844,2), count=0;
        for (int repeat=0;repeat<8;repeat++)
            for (int refused=0;refused<3;refused++)
                for (int repair=0;repair<=refused+1;repair++) {
                    assert owner.nextWindow(generation,7);
                    new RecoveryProbe().replay(refused,repair);
                    assert owner.sessions()==1;
                    count++;
                }
        assert count==72 && owner.close(generation) && owner.sessions()==0;
        System.out.println("JNI source recovery x72, refusal depth 0..2 and all repair times, anchor, identity, idle and release");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/RecoveryProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.RecoveryProbe
