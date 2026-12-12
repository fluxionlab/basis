#!/usr/bin/env bash
# Verify the real archive and bridge on desktop. No Android Views involved.
set -euo pipefail
bash docs/adaptive-content/evidence/cycle-5/jni.sh
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
cat > "$out/DrawProbe.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
import java.util.HashMap;
final class DrawProbe extends Native {
    int generation, step, calls, measured, retired, shown;
    HashMap<Integer,Double> tree = new HashMap<>();
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && text.length()==5;
        assert Arrays.equals(runs, new double[]{0,1,16,0, 1,3,18,1, 3,5,16,0});
        assert step==0 || step==3 || step==5;
        assert size==(step==0 ? 16 : 20);
        tree.put(++measured,size);
        return new double[]{measured,4*size,1.5*size,size};
    }
    void retire(int id) {
        assert tree.remove(id)!=null;
        retired++;
    }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] values, int paragraph, int permille) {
        assert ++calls==1;
        int[][] boxes = Bounds.editor(changes,values.length,2);
        assert boxes != null;
        if (step==9) {
            assert order && values.length==0 && changes[0]==-1 && paragraph==0 && permille==0;
            assert boxes[0][1]==94;
        } else {
            assert values.length==16 && changes[0]==(step==0 ? 1 : 5);
            assert changes[10]==47 && changes[11]==326 && changes[12]==390 && changes[13]==95;
            assert tree.get(paragraph)==16.0*permille/1000;
            if (step==0 || step==5) {
                assert order && boxes[0][1]==190;
                for(int i=0;i<16;i++) {
                    assert values[i].equals("行"+(i+1)+"·5");
                    assert boxes[i+1][1]==96*i;
                }
            } else {
                assert !order && boxes[0]==null;
                for(int i=0;i<16;i++) assert values[i]==null && boxes[i+1]==null;
                if (step==3) {
                    assert permille==1250 && shown==2 && paragraph==4;
                    return false;
                }
            }
        }
        shown=paragraph;
        return true;
    }
    static void replay() {
        DrawProbe old = new DrawProbe(), h=old;
        h.generation=h.open(390,844,2);
        for (int[] input: EditorJourney.A4) {
            int op=input[0];
            if (op==5) {
                h=new DrawProbe();
                h.generation=h.replace(old,old.generation,390,844,2);
                assert h.generation>old.generation && old.measured==4 && old.retired==4 && old.tree.isEmpty();
                assert !old.tick(old.generation) && !old.close(old.generation);
                assert !h.tick(old.generation) && !h.fontScale(old.generation,1000);
            }
            h.step=op;
            h.calls=0;
            int g=h.generation;
            switch(op) {
            case 0: case 5: assert h.editorViewport(g,390,844,2,0,47,0,34,0); break;
            case 1: case 4: case 6: case 7: case 8: break;
            case 2: assert h.documentEvent(g,9); break;
            case 3: assert h.fontScale(g,input[1]); break;
            case 9: assert h.fixture(g,129); break;
            case 10:
                assert h.stat(g,30)==1 && h.measured==2 && h.retired==2 && h.tree.isEmpty();
                assert h.close(g) && !h.tick(g);
                continue;
            default: throw new AssertionError();
            }
            assert h.tick(g)==(op!=3);
            assert h.calls==new int[]{1,0,1,1,1,1,0,0,0,1}[op];
            assert h.shown==(op==4 ? 4 : op==9 ? 0 : 2);
            assert h.stat(g,10)==new int[]{1,1,2,2,3,1,1,1,1,2}[op];
            assert h.tree.size()==(op==9 ? 0 : 2);
        }
    }
    public static void main(String[] args) {
        DrawProbe owner=new DrawProbe();
        int g=owner.open(390,844,2);
        for (int i=0;i<32;i++) {
            assert owner.nextWindow(g,7);
            replay();
            assert owner.sessions()==1;
        }
        assert owner.close(g) && owner.sessions()==0;
        System.out.println("Desktop JNI A4 x32, 320 active ticks, old session rejected, 192 measurements and retirements, no sessions after close");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/DrawProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.DrawProbe
