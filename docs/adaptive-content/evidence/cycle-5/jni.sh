#!/usr/bin/env bash
# Recompile the two earlier desktop peers with the extended JNI descriptors.
set -euo pipefail
mkdir -p _build
for n in 1 2; do
    sed -e 's/double size) {/double size, double[] runs) {/' \
        -e '/boolean applyEditors/s/) {/, int paragraph, int permille) {/' \
        -e 's|bash docs/adaptive-content/evidence/cycle-1/jni.sh|bash _build/article-1.sh|' \
        "docs/adaptive-content/evidence/cycle-$n/jni.sh" > "_build/article-$n.sh"
done
bash _build/article-2.sh
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
cat > "$out/ArticleProbe.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
import java.util.HashMap;
final class ArticleProbe extends Native {
    int generation, step, calls, measured, retired, token, scale;
    HashMap<Integer,Double> tree = new HashMap<>();
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && text.length()==5;
        assert Arrays.equals(runs, new double[]{0,1,16,0, 1,3,18,1, 3,5,16,0});
        assert size==(step==1 ? 20 : 16);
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
        if (step==6) {
            assert order && values.length==0 && changes[0]==-1 && paragraph==0 && permille==0;
            assert boxes[0][1]==94;
        } else {
            assert values.length==16 && changes[0]==1 && changes[10]==47 && changes[11]==326;
            assert changes[12]==390 && changes[13]==95 && tree.get(paragraph)==16.0*permille/1000;
            if (step==0) {
                assert order && boxes[0][1]==190;
                for (int i=0;i<16;i++) {
                    assert values[i].equals("行"+(i+1)+"·5");
                    assert boxes[i+1][1]==96*i;
                }
            } else {
                assert !order && boxes[0]==null;
                for (int i=0;i<16;i++) assert values[i]==null && boxes[i+1]==null;
                if (step==1) {
                    assert permille==1250 && scale==1000 && token!=paragraph;
                    return false;
                }
            }
        }
        token=paragraph;
        scale=permille;
        return true;
    }
    void run() {
        generation = open(390,844,2);
        assert generation>0 && !fontScale(generation,1250);
        for(step=0;step<EditorJourney.A3.length;step++) {
            int[] input=EditorJourney.A3[step];
            calls=0;
            switch(input[0]) {
            case 0: assert editorViewport(generation,390,844,2,0,47,0,34,0); break;
            case 1: case 3:
                assert !fontScale(generation-1,input[1]) && !fontScale(generation,499);
                assert !fontScale(generation,4001) && !documentEvent(generation,13);
                assert fontScale(generation,input[1]);
                break;
            case 2: break;
            case 4: assert fixture(generation,129); break;
            default: throw new AssertionError();
            }
            assert tick(generation)==(step!=1);
            assert calls==(step==4||step==5 ? 0 : 1);
            assert scale==(step==2 ? 1250 : step==6 ? 0 : 1000);
            assert stat(generation,10)==new int[]{1,1,2,3,3,3,4}[step];
            assert tree.size()==(step==6 ? 0 : 2);
        }
        assert !fontScale(generation,1000) && stat(generation,30)==1;
        assert measured==6 && retired==6 && close(generation);
    }
    public static void main(String[] args) {
        ArticleProbe owner = new ArticleProbe();
        int root = owner.open(390,844,2);
        for(int i=0;i<32;i++) {
            assert owner.nextWindow(root,7);
            new ArticleProbe().run();
            assert owner.sessions()==1;
        }
        assert owner.close(root) && owner.sessions()==0;
        System.out.println("Desktop JNI A3 x32, 224 ticks, 192 measurements and retirements, no sessions after close");
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/ArticleProbe.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.ArticleProbe
