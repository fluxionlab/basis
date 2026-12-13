#!/usr/bin/env bash
# Additional macOS JDK check. Run after the native runner has produced both archives.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
export PATH="$jdk/bin:$PATH"
out=$(mktemp -d "$PWD/_build/button-jvm.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out"
src=platforms/android/app/src
classpath="$out:$deps/junit.jar:$deps/hamcrest.jar"
python3 scripts/journey.py "$out/Journey.java" > "$out/journey.h"
cat > "$out/CounterWire.java" <<'JAVA'
package lab.fluxion.basis;

import java.util.Arrays;
import java.util.HashMap;

final class CounterWire extends Native {
    final HashMap<Integer,String> pool = new HashMap<>();
    int measured, tag, commits;
    String text;
    void feedback() { throw new AssertionError(); }
    boolean applyCanvas(int a, int b, double[] c, int d, int e, double[] f, double[] g) {
        throw new AssertionError();
    }
    void canvasHold(int id) { throw new AssertionError(); }
    boolean applyEditors(boolean a,double[] b,String[] c,int d,int e,int f,int g,int h,int i,double j,String k) {
        throw new AssertionError();
    }
    double[] measure(String value, double size, double[] runs) {
        assert runs == null && size == 36;
        pool.put(++measured, value);
        return new double[]{measured, 20 * value.length(), size, size * .8};
    }
    void retire(int id) { assert pool.remove(id) != null; }
    boolean apply(int changed, int id, int ink, double[] boxes, int button, int flags) {
        assert (flags & 1) == 1 && button != 0;
        if (commits == 0) {
            assert changed == 14;
            assert boxes[10]-boxes[8] == 160 && boxes[11]-boxes[9] == 56;
        }
        if ((changed & 4) != 0) text = pool.get(id);
        tag = button;
        commits++;
        return true;
    }
    void replay(int root) {
        int gen = open(320, 480, 2);
        assert gen > 0 && sessions() == 1;
        int index = 0;
        for (int[] row : Journey.ROWS) {
            switch (row[0]) {
                case 0: break;
                case 3: assert buttonEvent(gen,tag,0,1);
                case 1: assert buttonEvent(gen,tag,0,1); break;
                case 2: assert send(gen,3,null); break;
                default: throw new AssertionError();
            }
            assert tick(gen);
            assert text.equals(Integer.toString(row[root])) && measured == row[5] && pool.size() == 1;
            int[] stats = new int[17];
            for (int i=0;i<stats.length;i++) stats[i] = stat(gen,i);
            assert commits == row[4] && stats[10] == commits && stats[9] == 32*commits + 48*(commits+2);
            assert stats[1] == row[3] && stats[4] == row[5] && stats[15] == 0 && stats[16] == 0;
            System.out.println("desktop JNI root="+root+" row="+index+++" text="+text+" "+Arrays.toString(stats));
        }
        assert close(gen) && sessions() == 0 && pool.isEmpty() && !buttonEvent(gen,tag,0,1);
        System.out.println("desktop JNI closed root="+root+" sessions="+sessions()+" pool="+pool.size());
    }
    public static void main(String[] args) { new CounterWire().replay(Integer.parseInt(args[0])); }
}
JAVA
javac -Werror -cp "$classpath" -d "$out" -h "$out" \
  "$src/main/java/lab/fluxion/basis/"{Native,Bounds}.java \
  "$src/test/java/lab/fluxion/basis/BoundsTest.java" "$out"/*.java
java -XX:-UsePerfData -cp "$classpath" org.junit.runner.JUnitCore lab.fluxion.basis.BoundsTest
for sample in counter pairs; do
  root=1
  if [[ $sample == pairs ]]; then root=2; fi
  clang -dynamiclib -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native \
    -Iplatforms/shared -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" \
    platforms/android/bridge.c platforms/shared/{basis,editor,canvas}.c \
    "_build/hosts/$sample/button_native.a" -o "$out/libbasis.dylib"
  python3 scripts/check-jni.py nm "$out/libbasis.dylib"
  java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$out" -Djava.library.path="$out" \
       -cp "$out" lab.fluxion.basis.CounterWire "$root"
done
