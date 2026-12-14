package lab.fluxion.basis;

// Desktop JNI transport only. No Android Views or framework stubs at runtime.
public final class WindowJNI extends Native {
    int generation;
    double[] last;
    Runnable during;
    boolean current, reject;
    @Override double[] measure(String text, double size) { throw new AssertionError(); }
    @Override void retire(int id) { throw new AssertionError(); }
    @Override boolean apply(int a, int b, int c, double[] d, int e, int f) { throw new AssertionError(); }
    @Override boolean applyEditors(boolean reordered, double[] rows, String[] values) {
        assert rows.length == 14*(values.length+1);
        if (during != null) during.run();
        current = offsetCurrent(generation);
        if (reject) return false;
        last = rows;
        return true;
    }
    public static void main(String[] args) {
        WindowJNI driver = new WindowJNI();
        int host = driver.open(320,120,2);
        assert driver.tick(host) && !driver.scroll(host, 48);
        for (int n : EditorJourney.WINDOW_SIZES) for (int scale : new int[]{2,3}) {
            assert driver.nextWindow(host,n);
            WindowJNI h = new WindowJNI();
            int g = h.generation = h.open(320,120,scale);
            assert g > 0 && !h.scroll(g,48) && h.tick(g);
            assert h.last[7] == n*48.25 && h.last[8] == 1 && h.last[9] == 0 && h.current;
            assert !h.offsetCurrent(g) && !h.scroll(g-1,61) && !h.scroll(g,Double.NaN) && !h.scroll(g,-1);
            assert h.last[14] == 1 && h.last.length == 70;
            for (int i = 2; i < EditorJourney.W1.length; ++i) {
                int action = EditorJourney.W1[i];
                if (action == -2) {
                    assert !h.snapshot(g,1,99,"旧",1,1,-1,-1,false);
                } else {
                    assert h.scroll(g,Math.round(action*scale/2.)/(double)scale);
                }
                assert h.tick(g) && !h.current && h.fixture(g,90);
                if (action == 965) assert h.last[14] == 10 && h.stat(g,40)==11;
            }
            assert h.last[14]==1 && h.last[15]!=1 && h.scroll(g,48) && h.close(g);
            assert !h.scroll(g,0) && h.sessions()==1;
            System.out.println("JNI W1 n="+n+" scale="+scale+" clean=1");
        }
        for (boolean scroll : new boolean[]{false,true}) {
            assert driver.nextWindow(host,32);
            WindowJNI h = new WindowJNI();
            int g = h.generation = h.open(320,120,2);
            assert h.tick(g) && h.scroll(g,120) && h.snapshot(g,3,1,"",0,0,-1,-1,true) && h.tick(g);
            assert h.fixture(g,101);
            h.reject=true;
            assert !h.tick(g) && h.current;
            h.reject=false;
            h.during=()->{
                assert h.snapshot(g,3,2,"新",1,1,-1,-1,true);
                if (scroll) assert h.scroll(g,61);
            };
            assert h.tick(g) && h.current != scroll && h.last[8]==1 && h.last[9]==170;
            h.during=null;
            assert h.tick(g) && h.stat(g,40)==(scroll ? 1 : 3) && h.fixture(g,90);
            assert h.close(g) && h.sessions()==1;
            System.out.println("JNI W4 publication edit + scroll="+scroll+" clean=1");
        }
        assert driver.nextWindow(host,32);
        WindowJNI h = new WindowJNI();
        int g = h.generation = h.open(320,120,2);
        assert h.tick(g) && h.scroll(g,61) && h.tick(g);
        for (int scale : new int[]{3,2}) {
            assert h.viewport(g,320,120,scale);
            h.reject=true;
            assert !h.tick(g);
            h.reject=false;
            assert h.tick(g) && h.fixture(g,90);
            System.out.println("Density "+scale+" column="+h.last[4]+" first="+h.last[18]+" correction="+h.last[8]+" y="+h.last[9]);
            assert h.last[4]==320 && h.current && h.last[9]==61 : "missing physical projection";
            for (int i=14;i<h.last.length;i+=14) assert h.last[i+4]==320;
        }
        assert h.close(g);
        assert driver.close(host) && driver.sessions()==0;
    }
}
