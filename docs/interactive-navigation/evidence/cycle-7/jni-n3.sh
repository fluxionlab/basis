#!/usr/bin/env bash
# Run after CI builds its article archive. Desktop JVM only, no Views.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
out=$(mktemp -d "$PWD/_build/n3-jni.XXXXXX")
export TMPDIR="$out" PATH="$jdk/bin:$PATH"
python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h"
cat > "$out/Probe.java" <<'JAVA'
package lab.fluxion.basis;
final class Probe extends Native {
    int generation, page, drawer, tx, calls, pulses, measured, retired, refuse;
    double progress;
    @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
            int permille, int commands, int id, int modal, int transaction, double amount, String excerpt) {
        assert ++calls == 1;
        if (commands == 128) assert values.length == 0 && changes.length == 14;
        if (id != -1 && id != 0 && transaction == 0) assert "中🙂文".equals(excerpt);
        if (refuse != 0) {
            assert page == 1 && drawer == 2 && id == 1 && modal == 0;
            assert !back(generation,drawer,19,refuse,0,17);
            assert back(generation,drawer,19,refuse,0,18);
            refuse = 0;
            return false;
        }
        if (id != -1) {
            page = id;
            drawer = modal;
            tx = id == 0 ? 0 : transaction;
            progress = amount;
        } else if (values.length > 0) {
            int index = commands == 62 ? 2 : 3;
            assert changes[(index+1)*14] == 3 && changes[(index+1)*14+1] == 3;
            if (commands == 62) assert "行3·5".equals(values[index]);
            else assert values[index] == null;
        }
        return true;
    }
    @Override double[] measure(String text, double size, double[] runs) {
        assert "A中文🙂".equals(text) && runs.length == 12;
        return new double[]{++measured,64,24,16};
    }
    @Override void retire(int token) { assert token > 0 && token <= measured; retired++; }
    @Override boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags) {
        throw new AssertionError();
    }
    @Override void feedback() { assert drawer == 0; pulses++; }
    void run() {
        assert sessions() == 0;
        generation = open(390,844,2);
        assert generation > 0 && sessions() == 1;
        int base = 0;
        int[][] trace = NavigationJourney.N3;
        for (int i = 0; i < trace.length; i++) {
            int[] input = trace[i];
            int op = input[0], id = input[1], value = input[2], top = drawer != 0 ? drawer : page;
            int seq = stat(generation,1);
            calls = 0;
            switch(op) {
                case -2:
                    assert close(generation) && sessions() == 0 && retired == measured && measured == 2;
                    assert !back(generation,1,19,4,0);
                    System.out.println("exit sessions=0 retired=" + retired + " feedback=" + pulses);
                    return;
                case 0: assert editorViewport(generation,390,844,2,0,47,0,34,0); break;
                case 1: assert snapshot(generation,id,value+1,value == 0 ? "行3·5" : "中🙂文",
                                       value,3*value,-1,-1,true); break;
                case 2: assert move(generation,id,value); break;
                case 3: assert scroll(generation,value); break;
                case 12: assert documentEvent(generation,op); break;
                case 16: case 17: case 18: case 19: case 20:
                    assert !back(generation,top,op,id,value/100.0,seq+2);
                    assert back(generation,top,op,id,value/100.0,seq+1);
                    break;
                case -4: assert !back(generation,top,17,id,value/100.0,seq); break;
                case -5: assert !back(generation,1,19,id,0); break;
                case -6: assert !back(generation+1,top,19,id,0); break;
                case -7: assert !back(generation,top,17,id,value/100.0); break;
                case -8: refuse = id; assert back(generation,top,19,id,0); break;
                case -1: break;
                case -9: assert !back(generation,2,19,id,0); break;
                case -10: case -12:
                    assert back(generation,top,16,id,0);
                    assert back(generation,top,op == -10 ? 17 : 18,id,value/100.0);
                    break;
                case -11: assert !back(generation,1,17,id,value/100.0); break;
                default: throw new AssertionError("unknown " + op);
            }
            assert tick(generation) == (op != -8) && refuse == 0;
            if (op != -8) base += calls;
            assert stat(generation,10) == base;
            assert stat(generation,16) == (op == -8 ? 1 : 0);
            assert stat(generation,23) == (op == -8 ? 1 : 0);
            assert stat(generation,1) == seq + (op == -8 || op == -10 || op == -12 ? 2 : op > 0 ? 1 : 0);
            assert page == (i >= 5 && i < 27 ? 1 : 0) && drawer == (i >= 6 && i < 23 ? 2 : 0);
            assert tx == (i >= 9 && i < 16 ? 1 : i >= 18 && i < 23 ? 2 : i == 26 ? 4 : 0);
            assert progress == ((i >= 10 && i < 16) || i == 26 ? .5 : i == 21 || i == 22 ? .75 : 0);
            assert pulses == (i < 23 ? 0 : i < 27 ? 1 : 2) && stat(generation,49) == pulses;
            if (i >= 2) {
                int row = 1000 + (i >= 3 ? 3 : 2)*512;
                assert stat(generation,row) == 3 && stat(generation,row+6) == 2 && stat(generation,row+7) == 1;
                assert stat(generation,row+8) == 3 && stat(generation,row+11) == 1;
                for (int j=0;j<4;j++) assert stat(generation,row+13+j) == "中🙂文".charAt(j);
            }
            System.out.printf("step=%d op=%d calls=%d base=%d input=%d top=%d tx=%d pct=%.0f feedback=%d%n",
                i,op,calls,base,stat(generation,1),drawer != 0 ? drawer : page,tx,100*progress,pulses);
        }
        throw new AssertionError("missing exit");
    }
    public static void main(String[] args) { new Probe().run(); }
}
JAVA
javac -Werror -h "$out" -d "$out" platforms/android/app/src/main/java/lab/fluxion/basis/Native.java "$out"/*.java
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -dynamiclib \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
    platforms/android/bridge.c platforms/shared/{basis,editor}.c _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
python3 scripts/check-jni.py nm "$out/libbasis.dylib"
java -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.Probe
