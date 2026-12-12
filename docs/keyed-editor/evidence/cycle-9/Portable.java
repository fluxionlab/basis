package lab.fluxion.basis;

import java.util.Arrays;

// Additional desktop JNI round-trip only. Does not create or simulate an Android View.
public final class Portable extends Native {
    double[] last;
    String[] values;
    boolean reject;
    int calls;
    @Override double[] measure(String text, double size) { throw new AssertionError(); }
    @Override void retire(int id) { throw new AssertionError(); }
    @Override boolean apply(int a, int b, int c, double[] d, int e, int f) { throw new AssertionError(); }
    @Override boolean applyEditors(boolean order, double[] rows, String[] texts) {
        assert rows.length == (texts.length + 1) * 14;
        calls++;
        if (reject) return false;
        last = rows;
        values = texts;
        return true;
    }
    public static void main(String[] args) {
        for (int pass = 0; pass < 32; pass++) {
            Portable h = new Portable();
            int g = h.open(320, 120, 2);
            assert g > 0 && h.tick(g) && h.sessions() == 1;
            assert Arrays.equals(h.values, new String[]{"A","","C"});
            assert h.last[28] == 66 && h.last[29] == 2 && h.last[31] == 48;
            assert h.last[4] == 320 && h.last[5] == 120 && h.last[7] == 144;
            assert !h.snapshot(g,2,1,"\ud83d",0,0,-1,-1,true);
            assert !h.snapshot(g,2,1,"x".repeat(257),0,0,-1,-1,true);
            assert !h.move(g,2,3);
            assert h.snapshot(g,2,1,"",0,0,-1,-1,true) && h.tick(g);
            assert h.snapshot(g,2,2,"ni",2,2,0,2,true) && h.tick(g);
            assert h.fixture(g,74) && h.tick(g) && h.stat(g,33) == 1;
            h.reject = true;
            assert h.move(g,2,0) && !h.tick(g);
            assert h.stat(g,10) == 1 && h.stat(g,1000) == 66;
            assert h.calls == 2;
            Portable replacement = new Portable();
            int fresh = replacement.replace(h, g, 320,120,2);
            assert fresh != g && fresh > 0 && replacement.tick(fresh);
            assert replacement.values[0].equals("ni");
            assert Arrays.equals(Arrays.copyOfRange(replacement.last,22,28),new double[]{2,2,2,0,2,1});
            assert !h.tick(g) && !replacement.snapshot(g,2,3,"旧",1,1,-1,-1,true);
            assert replacement.stat(fresh,33) == 0;
            String value = "你\0😀";
            assert replacement.snapshot(fresh,2,3,value,2,4,-1,-1,true) && replacement.tick(fresh);
            assert replacement.stat(fresh,1012) == 4;
            for (int i=0;i<4;i++) assert replacement.stat(fresh,1013+i) == value.charAt(i);
            assert !replacement.fixture(fresh,75);
            assert replacement.fixture(fresh,76) && replacement.tick(fresh);
            assert replacement.values[0].equals("好");
            assert replacement.close(fresh) && replacement.sessions() == 0;
        }
        System.out.println("Desktop JNI x32 OK, active composition, stale, UTF-16, rejected reorder, reconnect, write, teardown");
    }
}
