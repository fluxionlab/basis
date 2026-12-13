#!/usr/bin/env bash
# Exercise the real session bridge against the ordinary archive on macOS.
# No Activity, Views or emulated callbacks from a platform dispatcher.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
out=$(mktemp -d "$PWD/_build/n4-jni.XXXXXX")
export TMPDIR="$out" PATH="$jdk/bin:$PATH"
python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h"
cat > "$out/Recovery.java" <<'JAVA'
package lab.fluxion.basis;
import static lab.fluxion.basis.NavigationJourney.*;
import java.util.HashSet;

final class Recovery extends Native {
    int gen, page, drawer, transaction, calls, pulses, measured, refuse;
    double progress;
    HashSet<Integer> held = new HashSet<>();
    @Override double[] measure(String text, double size, double[] runs) {
        assert "A中文🙂".equals(text) && runs.length == 12;
        assert held.add(++measured);
        return new double[]{measured,64,24,16};
    }
    @Override void retire(int id) { assert held.remove(id); }
    @Override boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags) {
        throw new AssertionError();
    }
    @Override void feedback() { assert drawer == 0; pulses++; }
    @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
            int permille, int mask, int id, int modal, int tx, double fraction, String excerpt) {
        assert ++calls == 1;
        if (refuse != 0) {
            assert !tick(gen) && id == 1 && modal == 0 && drawer == 2;
            assert back(gen,drawer,19,refuse,0);
            refuse = 0;
            return false;
        }
        if (mask == 190) {
            assert reordered && changes[8] == 1 && changes[9] == 48;
            assert values.length == 17 && values[3].equals("中🙂文");
            int r = 4*14;
            assert changes[r] == 3 && changes[r+1] == 3 && changes[r+3] == 144;
            assert changes[r+8] == 2 && changes[r+9] == 1 && changes[r+10] == 3;
            assert changes[r+11] == -1 && changes[r+12] == -1 && changes[r+13] == 1;
            assert tx == 0 && fraction == 0 && id == 1 && excerpt.equals("中🙂文");
        }
        if (id >= 0) {
            page = id;
            drawer = modal;
            transaction = page == 0 ? 0 : tx;
            progress = fraction;
        }
        return true;
    }
    int stat(int field) { return stat(gen,field); }
    static void run(int[][] trace, int closes, int remaining) {
        Recovery h = new Recovery(), old = null;
        assert h.sessions() == 0;
        h.gen = h.open(390,844,2);
        assert h.gen > 0 && h.sessions() == 1;
        int base = 0;
        for (int i = 0; i < trace.length; i++) {
            int op = trace[i][0], id = trace[i][1], value = trace[i][2];
            int top = h.drawer == 0 ? h.page : h.drawer;
            int seq = h.stat(1);
            h.calls = 0;
            switch (op) {
                case -2:
                    assert h.stat(48) == remaining+closes && h.stat(49) == closes && h.stat(50) == closes;
                    assert h.pulses == closes && h.stat(11) == 68 + remaining;
                    assert h.close(h.gen) && h.held.isEmpty() && h.sessions() == 0;
                    assert !h.back(h.gen,top,19,1,0);
                    System.out.printf("N4 JNI steps=%d closes=%d disposedAtRoot=%d sessions=0 held=0%n",
                            trace.length,closes,remaining);
                    return;
                case 0: case -14:
                    assert h.editorViewport(h.gen,390,844,2,0,47,0,34,0); break;
                case -13:
                    assert h.editorViewport(h.gen,844,390,2,47,0,47,21,0); break;
                case -15:
                    old = h;
                    h = new Recovery();
                    h.gen = h.replace(old,old.gen,390,844,2);
                    assert h.gen > old.gen && h.sessions() == 1 && old.held.isEmpty() && old.pulses == 0;
                    assert h.editorViewport(h.gen,390,844,2,0,47,0,34,0);
                    assert !h.back(h.gen,top,16,1,0);
                    base = 0;
                    break;
                case -16:
                    assert !old.back(old.gen,top,19,id,0);
                    assert !old.back(h.gen,top,19,id,0);
                    assert !h.back(old.gen,top,19,id,0);
                    break;
                case 1:
                    assert h.snapshot(h.gen,id,value+1,value == 0 ? "行3·5" : "中🙂文",
                                      value,3*value,-1,-1,true);
                    break;
                case 2: assert h.move(h.gen,id,value); break;
                case 3: assert h.scroll(h.gen,value); break;
                case 7: assert h.back(h.gen,top,18,id,0) && h.documentEvent(h.gen,op); break;
                case 8: case 12: assert h.documentEvent(h.gen,op); break;
                case 16: case 17: case 18: case 19: case 20:
                    assert h.back(h.gen,top,op,id,value/100.0,seq+1);
                    break;
                case -8: h.refuse = id; assert h.back(h.gen,top,19,id,0); break;
                case -3: assert h.back(h.gen,top,16,id,0) && h.back(h.gen,top,19,id,0); break;
                default: throw new AssertionError("unknown " + op);
            }
            assert h.tick(h.gen) == (op != -8) && h.refuse == 0;
            if (op != -8) base += h.calls;
            assert h.stat(10) == base && h.stat(1) == seq + (op == -8 || op == -3 || op == 7 ? 2 : op > 0 ? 1 : 0);
            assert h.stat(16) == (op == -8 ? 1 : 0) && h.stat(23) == h.stat(16);
            assert h.stat(53) == (h.drawer == 0 ? h.page : h.drawer) && h.stat(54) == h.transaction;
            assert h.stat(49) == h.pulses && h.stat(50) == h.pulses;
            if (op == -15) assert h.stat(53) == top && h.transaction == 0 && h.progress == 0 && h.pulses == 0;
            if (op == -16) assert h.calls == 0 && h.pulses == 0;
            if (i >= 2) {
                int row = 1000 + (i >= 3 ? 3 : 2)*512;
                assert h.stat(row) == 3 && h.stat(row+6) == 2 && h.stat(row+7) == 1;
                assert h.stat(row+8) == 3 && h.stat(row+11) == 1;
                for (int j=0;j<4;j++) assert h.stat(row+13+j) == "中🙂文".charAt(j);
            }
        }
        throw new AssertionError("missing exit");
    }
    public static void main(String[] args) {
        run(N4,1,0); run(N4_HALF,0,2); run(N4_REFUSED,0,2);
        run(N4_REPLACE,2,0); run(N4_REPEAT,4,0);
    }
}
JAVA
javac -Werror -h "$out" -d "$out" platforms/android/app/src/main/java/lab/fluxion/basis/Native.java "$out"/*.java
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -dynamiclib \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
    platforms/android/bridge.c platforms/shared/{basis,editor}.c _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
python3 scripts/check-jni.py nm "$out/libbasis.dylib"
java -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.Recovery
