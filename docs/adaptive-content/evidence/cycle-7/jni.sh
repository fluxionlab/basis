#!/usr/bin/env bash
# Local desktop JNI check. Uses javac's declarations and the actual replay
# archive. Android Views and BitmapFactory remain device tests.
set -euo pipefail
bash docs/adaptive-content/evidence/cycle-6/jni.sh
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
cat > "$out/ImageProbe.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
final class ImageProbe extends Native {
    int g, step, calls, measured, retired, tag, token, pending, request, height, scroll;
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && size == 16;
        return new double[]{++measured,64,24,16};
    }
    void retire(int id) { retired++; }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] values, int paragraph, int permille) {
        assert ++calls == 1;
        int n = (values.length+1)*Bounds.EDITOR_STRIDE;
        assert changes.length == n || changes.length == n+14;
        int[][] boxes = Bounds.editor(Arrays.copyOf(changes,n),values.length,2);
        assert boxes != null;
        int first = values.length == 0 ? 0 : (int)changes[14];
        int next = first == 1 ? (int)changes[15] : 0;
        if (changes.length > n) {
            int id = (int)changes[n+1];
            assert changes[n] == next && changes[n+3] == 0;
            assert changes[n+4] == (step == 15 ? 0 : 80);
            assert changes[n+5] == (step == 15 ? 0 : id == 0 ? 40 : id == 6 ? 64 : 88);
            if (next != 0) {
                int[] edges = Bounds.pixels(2, Arrays.copyOfRange(changes,n+2,n+14),2);
                assert edges != null && edges[2] == 160 && edges[3] == 2*changes[n+5];
            }
            if (step == 7) {
                assert token == 0 && id == 7 && scroll == 98;
                assert changes[8] == 1 && changes[9] == 146 && boxes[2][1] == 272;
                return false;
            }
            token = id;
            height = (int)changes[n+5];
        }
        if (changes[8] == 1) scroll = (int)changes[9];
        tag = next;
        if (step == 13) assert tag > 18;
        for (int i = 0; i < values.length; i++) {
            int key = (int)changes[14*(i+1)];
            assert key == first+i;
            if (values[i] != null) assert values[i].equals("行"+key+"·5");
            if (boxes[i+1] != null) assert boxes[i+1][1] == 2*((key-1)*48+height);
        }
        return true;
    }
    void replay() {
        g = open(390,844,2);
        assert g != 0;
        for (int[] input: EditorJourney.A5) {
            calls = 0;
            int op = input[0], value = input[1];
            switch (op) {
                case 0: assert editorViewport(g,390,844,2,0,47,0,34,0); break;
                case 1:
                    pending = request = value;
                    assert !picture(g-1,tag,request,false,0,0);
                    assert !picture(g,tag,request,false,1,1);
                    assert picture(g,tag,request,false,0,0);
                    assert !picture(g,tag,request,false,0,0);
                    break;
                case 2: case 4:
                    assert !picture(g,tag+1,request,true,80,64);
                    assert !picture(g,tag,request,true,0,64);
                    assert picture(g,tag,request,true,value == 0 ? 0 : 80,value);
                    pending = 0;
                    break;
                case 3: assert scroll(g,value); scroll = value; break;
                case 5: break;
                case 6: assert fixture(g,129); break;
                default: throw new AssertionError();
            }
            assert tick(g) == (op != 4);
            assert calls == (step == 2 || step == 3 || step == 14 ? 0 : 1);
            assert stat(g,46) == pending && stat(g,47) == (step == 7 ? 7 : token);
            assert scroll == (step == 7 || step == 6 ? 98 : step == 8 ? 146 : step == 12 ? 909 : 0);
            step++;
        }
        assert stat(g,30) == 1 && height == 0 && token == 0 && tag == 0;
        assert measured == retired && measured == 2;
        assert close(g) && !tick(g);
    }
    public static void main(String[] args) {
        ImageProbe owner = new ImageProbe();
        int generation = owner.open(390,844,2);
        for (int i=0;i<32;i++) {
            assert owner.nextWindow(generation,7);
            new ImageProbe().replay();
            assert owner.sessions() == 1;
        }
        assert owner.close(generation) && owner.sessions() == 0;
        System.out.println("Desktop JNI A5 x32, 512 ticks, verified image records, rejected publication, anchors, tags and no sessions after close");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/ImageProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.ImageProbe
