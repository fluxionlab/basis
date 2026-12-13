#!/usr/bin/env bash
# Supplemental transport check for macOS. Does not run any Android View.
set -euo pipefail
out="$PWD/_build/chart-java"
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH" TMPDIR="$out"
cat > "$out/Wire.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.Arrays;
final class Wire extends Native {
    int step, batches, generation;
    void feedback() { throw new AssertionError(); }
    boolean applyEditors(boolean b, double[] d, String[] s, int p, int m, int n, int page, int drawer, int id, double v, String e) { throw new AssertionError(); }
    double[] measure(String text, double size, double[] runs) { throw new AssertionError(); }
    void retire(int id) { throw new AssertionError(); }
    boolean apply(int c, int p, int ink, double[] b, int tag, int flags) { throw new AssertionError(); }
    boolean applyCanvas(int tag, int count, double[] data) {
        assert tag == 65538 && count == 1;
        int y = step == 0 ? 80 : step == 3 ? 64 : 48;
        boolean full = step == 0 || step == 5;
        double[] expected = {320, 640, 2.625, 32, 48, 288, 208,
           full ? 0 : 52, full ? 0 : y-12, full ? 256 : 24, full ? 160 : 40,
           0, 0, 256, 160, 0xeaf1faffL, 62, 8, 4, 144, 0x93abc9ffL, 52, y-12, 24, 24, 0x1768eaffL};
        assert Arrays.equals(data, expected) : Arrays.toString(data);
        System.out.println("desktop JNI " + step + " " + Arrays.toString(data));
        batches++;
        return step != 4;
    }
    void run() {
        generation = open(320, 480, 2.625);
        assert generation > 0 && sessions() == 1;
        int inputs = 0;
        for (int[] row : CanvasJourney.E1) {
            int kind = row[0];
            if (kind > 0) {
                int result = chartInput(generation, 65538, row[1], kind, row[2], row[3]);
                assert result == (kind < 3 ? 7 : 1);
                assert stat(generation, 17) == ++inputs;
                assert stat(generation, 19) == (kind < 3 ? 1 : 0);
            }
            if (row[4] == 0) continue;
            int before = batches;
            assert tick(generation) == (row[4] == 1);
            assert batches - before == (step == 0 || (step >= 3 && step <= 5) ? 1 : 0);
            assert stat(generation, 10) == (step < 3 ? 1 : step < 5 ? 2 : 3);
            step++;
        }
        assert step == 11 && batches == 4 && inputs == 6;
        assert close(generation) && sessions() == 0;
        assert chartInput(generation, 65538, 7, 1, 64, 48) == -1;
        System.out.println("macOS JVM transport calls="+inputs+" batches="+batches+" ticks="+step+" sessions="+sessions());
    }
    public static void main(String[] args) { new Wire().run(); }
}
JAVA
javac -cp "$out/main" -d "$out/tests" "$out/CanvasJourney.java" "$out/Wire.java"
clang -dynamiclib -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native \
    "$out/jni.o" platforms/shared/{basis,editor,canvas}.c _build/hosts/canvas/button_native.a -o "$out/libbasis.dylib"
java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$out" -Djava.library.path="$out" -cp "$out/main:$out/tests" lab.fluxion.basis.Wire
