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
    boolean board;
    static final long G=0x808080ffL, R=0xff000080L, B=0x0000ff80L;
    double[] boardExpected(double scale) {
        double[] damage = switch (step) {
            case 0,6,7 -> new double[]{0,0,256,160};
            case 1,10 -> new double[]{8,16,240,128};
            case 2,12 -> new double[]{40,48,48,48};
            case 3 -> new double[]{64,64,48,48};
            case 4 -> new double[]{40,48,56,48};
            case 5 -> new double[]{64,64,48,48,176,64,48,48};
            case 8 -> new double[]{176,64,48,48};
            case 9 -> new double[]{48,48,48,48};
            default -> throw new AssertionError();
        };
        double[] fills = switch (step) {
            case 0,10 -> new double[]{};
            case 1,8,9 -> new double[]{8,16,240,128,G};
            case 2 -> new double[]{8,16,240,128,G,40,48,48,48,R};
            case 3,4,5,6,7 -> new double[]{8,16,240,128,G,step==3?40:48,48,48,48,R,step<5?64:176,64,48,48,B};
            case 12 -> new double[]{40,48,48,48,R};
            default -> throw new AssertionError();
        };
        double[] expected = Arrays.copyOf(new double[]{320,640,scale,32,304,288,464},7+damage.length+fills.length);
        System.arraycopy(damage,0,expected,7,damage.length);
        System.arraycopy(fills,0,expected,7+damage.length,fills.length);
        return expected;
    }
    void feedback() { throw new AssertionError(); }
    boolean applyEditors(boolean b, double[] d, String[] s, int p, int m, int n, int page, int drawer, int id, double v, String e) { throw new AssertionError(); }
    double[] measure(String text, double size, double[] runs) { throw new AssertionError(); }
    void retire(int id) { throw new AssertionError(); }
    boolean apply(int c, int p, int ink, double[] b, int tag, int flags) { throw new AssertionError(); }
    boolean applyCanvas(int tag, int count, double[] data,int boardTag,int boardCount,double[] sheet) {
        assert boardTag == 65539 && tag == 65538;
        if (board) {
            double scale = step < 6 ? 2.625 : 5.25;
            assert boardCount == (step==5?2:1);
            assert Arrays.equals(sheet,boardExpected(scale)) : Arrays.toString(sheet);
            if (step==0 || step==6) {
                assert count == 1 && Arrays.equals(data,new double[]{320,640,scale,32,48,288,208,0,0,256,160,
                   0,0,256,160,0xeaf1faffL,62,8,4,144,0x93abc9ffL,52,68,24,24,0x1768eaffL});
            } else assert count == 0 && data == null;
            System.out.println("desktop JNI board "+step+" "+Arrays.toString(sheet));
            batches++;
            return true;
        }
        if (step == 0 || step == 5) {
            assert boardCount == 1 && Arrays.equals(sheet,new double[]{320,640,2.625,32,304,288,464,0,0,256,160});
        } else assert boardCount==0 && sheet==null;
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
    void runBoard() {
        step = batches = 0;
        board = true;
        generation = open(320,480,2.625);
        assert generation > 0 && sessions() == 1;
        int inputs = 0;
        for (int[] row : CanvasJourney.E2) {
            if (row[0] == -2) assert viewport(generation,320,480,5.25);
            if (row[0] > 0) {
                int flags = chartInput(generation,65539,row[1],row[0],row[2],row[3]);
                assert flags == (row[0] <= 2 ? 7 : 1);
                assert stat(generation,1)==++inputs;
            }
            if (row[4]==0) continue;
            int start = batches;
            assert tick(generation);
            assert stat(generation,10) == batches && stat(generation,23) == 80;
            assert stat(generation,18) == 0 && stat(generation,19) == 0;
            assert batches-start == (step==11 ? 0 : 1);
            step++;
        }
        assert step == 13 && batches == 12 && inputs == 14;
        assert close(generation) && sessions() == 0;
        assert chartInput(generation,65539,0,6,0,0) == -1;
        System.out.println("macOS JVM board calls="+inputs+" batches="+batches+" ticks="+step+" sessions="+sessions());
    }
    public static void main(String[] args) { Wire w = new Wire(); w.run(); w.runBoard(); }
}
JAVA
javac -cp "$out/main" -d "$out/tests" "$out/CanvasJourney.java" "$out/Wire.java"
clang -dynamiclib -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native \
    "$out/jni.o" platforms/shared/{basis,editor,canvas}.c _build/hosts/canvas/button_native.a -o "$out/libbasis.dylib"
java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$out" -Djava.library.path="$out" -cp "$out/main:$out/tests" lab.fluxion.basis.Wire
