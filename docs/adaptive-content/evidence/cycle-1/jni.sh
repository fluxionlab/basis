#!/usr/bin/env bash
# Supplemental macOS-only probe. Run from the repository after the editor
# replay archive is built. This never instantiates Android framework Views.
set -euo pipefail
d="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out="$PWD/_build/a1-jdk"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"
jdk="$d/jdk/Contents/Home"
cp="$d/api35.jar:$d/core-1.6.1.jar:$d/annotation.jar:$d/junit.jar:$d/hamcrest.jar:$d/junit-1.2.1.jar:$d/runner-1.6.2.jar"
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=3; }' > "$out/BuildConfig.java"
python3 scripts/editor-journey.py "$out/EditorJourney.java" > "$out/editor_journey.h"
"$jdk/bin/javac" -version
"$jdk/bin/javac" -Werror -Xlint:deprecation -d "$out" -h "$out" -classpath "$cp" "$out/BuildConfig.java" "$out/EditorJourney.java" platforms/android/app/src/{main,editorTest,test}/java/lab/fluxion/basis/*.java
"$jdk/bin/java" -classpath "$out:$cp" org.junit.runner.JUnitCore lab.fluxion.basis.BoundsTest
clang -Wall -Wextra -Werror -std=c11 -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=1 -I"$jdk/include" \
    -I"$jdk/include/darwin" -I"$out" -Isrc/button_native -Iplatforms/shared -I"$HOME/.moon/include" \
    -dynamiclib platforms/android/bridge.c platforms/shared/{basis,editor}.c \
    _build/hosts/editor/button_native.a -o "$out/libbasis.dylib"
python3 scripts/check-jni.py nm "$out/libbasis.dylib"
cat > "$out/InsetsProbe.java" <<'JAVA'
package lab.fluxion.basis;
final class InsetsProbe extends Native {
    int generation, tag, calls, step, y, height, offset;
    double[] measure(String s, double size) { throw new AssertionError(); }
    void retire(int id) { throw new AssertionError(); }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] text) {
        assert ++calls == 1;
        int[][] boxes = Bounds.editor(changes, text.length, 2);
        assert boxes != null && boxes[0] != null;
        if (step == 3) {
            assert boxes[0][3] == 1088 && changes[9] == 175;
            return false;
        }
        y = boxes[0][1];
        height = boxes[0][3] - y;
        if (changes[8] == 1) {
            assert offsetCurrent(generation);
            offset = (int)changes[9];
        }
        for (int i = 0; i < text.length; i++) {
            int k = (int)changes[(i+1)*14], current = (int)changes[(i+1)*14+1];
            if (k == 14) {
                if (tag == 0) {
                    tag = current;
                    assert text[i].equals("行14·5");
                } else assert tag == current && text[i] == null;
            }
        }
        return true;
    }
    void run() {
        int[] heights = {844,763,763,763,497,210,369,763,763,763,763};
        int[] offsets = {0,0,0,0,175,462,462,462,462,462,0};
        generation = open(390,844,2);
        assert generation != 0;
        assert !editorViewport(generation-1,390,844,2,0,0,0,0,0);
        assert !editorViewport(generation,390,844,2,0,47,0,34,Double.NaN);
        for (step=0; step<EditorJourney.A1.length; step++) {
            calls=0;
            int[] v=EditorJourney.A1[step];
            switch (v[0]) {
            case 0: case 2:
                assert editorViewport(generation,v[1],v[2],2,v[3],v[4],v[5],v[6],v[7]);
                break;
            case 1: assert snapshot(generation,tag,1,"行14·5好",6,6,-1,-1,true); break;
            case 3: break;
            case 4: assert fixture(generation,16); break;
            default: throw new AssertionError();
            }
            assert tick(generation) == (step != 3);
            assert height == 2*heights[step] && offset == offsets[step];
            assert y == (step == 0 || step == 5 || step == 6 ? 0 : 94);
            assert calls == (step==2 || step==8 || step==9 ? 0 : 1);
        }
        assert stat(generation,30)==1 && close(generation);
        assert !editorViewport(generation,390,844,2,0,0,0,0,0);
    }
    public static void main(String[] args) {
        InsetsProbe owner = new InsetsProbe();
        int root = owner.open(390,844,2);
        for (int i=0; i<32; ++i) {
            assert owner.nextWindow(root,5);
            new InsetsProbe().run();
            assert owner.sessions()==1;
        }
        assert owner.close(root) && owner.sessions()==0;
        System.out.println("Desktop JNI A1 x32, 352 ticks, no sessions after close");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/InsetsProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.InsetsProbe
