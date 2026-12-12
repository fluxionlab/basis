#!/usr/bin/env bash
# Compile the app, instrumented tests and native callbacks on macOS as in S1.
# Use a real javac header and the actual app archive, without Android Views.
set -euo pipefail
d="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
bash docs/adaptive-content/evidence/cycle-1/jni.sh
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="$d/jdk/Contents/Home"
cat > "$out/DocumentProbe.java" <<'JAVA'
package lab.fluxion.basis;
final class DocumentProbe extends Native {
    int step, generation, flags, calls, accepted;
    double[] measure(String text, double size) { throw new AssertionError(); }
    void retire(int token) { throw new AssertionError(); }
    boolean apply(int a, int b, int c, double[] boxes, int d, int e) { throw new AssertionError(); }
    boolean applyEditors(boolean reordered, double[] batch, String[] values) {
        assert ++calls == 1;
        assert Bounds.editor(batch, values.length, 2) != null;
        int next = (int)batch[0];
        if (step == 10) {
            assert !reordered && next == 5 && flags == 1;
            return false;
        }
        if (next > 0) {
            boolean landscape = step == 1;
            assert batch[1] == (landscape ? 47 : 0) && batch[10] == (landscape ? 0 : 47);
            assert batch[11] == (landscape ? 733 : 326) && batch[12] == batch[11]+64;
            assert batch[13] == batch[10]+48;
            if (step > 2) {
                assert !reordered && batch[4] == 0 && batch[5] == 0 && batch[8] == 0;
                for (int i=0;i<values.length;i++) {
                    assert values[i] == null;
                    int p = (i+1)*14;
                    assert batch[p+4] == 0 && batch[p+5] == 0;
                }
            }
        }
        if (next != 0) flags = next;
        accepted++;
        return true;
    }
    void run() {
        generation = open(390,844,2);
        assert generation > 0 && !documentEvent(generation,4);
        int[] expected = {1,1,1,3,1,3,1,3,1,1,1,5,13,5,5,5,5,-1};
        for (step=0;step<EditorJourney.A2.length;step++) {
            calls = 0;
            int[] v = EditorJourney.A2[step];
            switch(v[0]) {
            case 0:
                assert v[1]==390 ? editorViewport(generation,390,844,2,0,47,0,34,0)
                                 : editorViewport(generation,844,390,2,47,0,47,21,0);
                break;
            case 1: break;
            case 2: assert scroll(generation,v[1]); break;
            case 3: assert fixture(generation,129); break;
            default:
                assert !documentEvent(generation-1,v[0]);
                assert !documentEvent(generation,13);
                assert documentEvent(generation,v[0]);
            }
            assert tick(generation) == (step != 10);
            assert flags == expected[step] && stat(generation,43)==(step>=6 ? 1 : 0);
            assert calls == (step==9 || step==16 ? 0 : 1);
            assert stat(generation,10) == accepted;
            if (step>=2 && step<=13) assert stat(generation,4)==3;
        }
        assert accepted==15 && stat(generation,30)==1;
        assert !documentEvent(generation,12);
        assert close(generation) && !documentEvent(generation,4);
    }
    public static void main(String[] args) {
        DocumentProbe owner = new DocumentProbe();
        int root = owner.open(390,844,2);
        for (int i=0;i<32;i++) {
            assert owner.nextWindow(root,6);
            new DocumentProbe().run();
            assert owner.sessions()==1;
        }
        assert owner.close(root) && owner.sessions()==0;
        System.out.println("Desktop JNI A2 x32, 576 ticks, 480 commits, no sessions after close");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/DocumentProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.DocumentProbe
