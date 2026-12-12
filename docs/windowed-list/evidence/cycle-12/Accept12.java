package lab.fluxion.basis;

// Independent desktop JNI exercise. Only the transport and the actual
// app frame are observed here, never the device traversal.
public final class Accept12 {
    static int[] keySet(WindowJNI h) {
        int n = h.stat(h.generation,21);
        int[] keys = new int[n];
        for (int i=0;i<n;i++) keys[i] = h.stat(h.generation,1000+512*i);
        return keys;
    }

    static void check(WindowJNI driver, int host, int n, double a, double b, int refusals, boolean newer) {
        assert driver.nextWindow(host,n);
        WindowJNI h = new WindowJNI();
        int g = h.generation = h.open(320,120,a);
        assert h.tick(g) && h.fixture(g,90);
        int tag = (int) h.last[29];
        assert h.snapshot(g,tag,1,"ni",2,2,0,2,true);
        double y = Math.round(483*a)/a;
        assert h.scroll(g,y) && h.tick(g) && h.fixture(g,90);
        assert java.util.Arrays.equals(keySet(h), new int[]{2,10,11,12,13,14});
        assert h.stat(g,1001)==tag;
        int base=h.stat(g,10), mounts=h.stat(g,17);
        assert h.viewport(g,320,120,b);
        h.reject=true;
        for (int i=0;i<refusals;i++) {
            assert !h.tick(g) && h.current;
            assert h.stat(g,10)==base && h.stat(g,17)==mounts;
        }
        h.reject=false;
        h.during=()->{
            assert h.snapshot(g,tag,2,"你",1,1,-1,-1,true);
            if (newer) assert h.scroll(g,Math.round(61*b)/b);
        };
        assert h.tick(g);
        h.during=null;
        assert h.stat(g,10)==base+1 && h.stat(g,17)==mounts;
        assert h.current!=newer && h.last[8]==1 && Math.round(h.last[9]*b)==Math.round(y*b);
        assert h.last[4]==320 && Math.round(h.last[7]*b)==Math.round(n*48.25*b);
        for (int i=14;i<h.last.length;i+=14) {
            int k=(int)h.last[i];
            double top=(k-1)*48+(k-1)/2*0.5, end=k*48+k/2*0.5;
            assert h.last[i+4]==320 && Math.round(h.last[i+3]*b)==Math.round(top*b)
                    && Math.round(h.last[i+5]*b)==Math.round(end*b) : "unprojected key "+k;
        }
        assert h.tick(g) && h.fixture(g,90) && h.stat(g,40)==(newer?2:11);
        int p=1000+(newer?1:0)*512;
        assert h.stat(g,p)==2 && h.stat(g,p+1)==tag && h.stat(g,p+6)==2 && h.stat(g,p+11)==1;
        assert h.stat(g,p+7)==1 && h.stat(g,p+8)==1 && h.stat(g,p+9)==-1 && h.stat(g,p+10)==-1;
        assert h.stat(g,p+12)==1 && h.stat(g,p+13)=='你';
        base=h.stat(g,10);
        assert h.tick(g) && h.stat(g,10)==base;
        assert h.close(g) && driver.sessions()==1;
    }

    public static void main(String[] args) {
        WindowJNI driver=new WindowJNI();
        int host=driver.open(320,120,2);
        assert driver.tick(host);
        int count=0, failed=0;
        double[] scales={2,2.625,3};
        for (int n: EditorJourney.WINDOW_SIZES) for (double a:scales) for (double b:scales) {
            if (a==b) continue;
            for (int r=0;r<=2;r++) for (boolean newer:new boolean[]{false,true}) {
                count++;
                try { check(driver,host,n,a,b,r,newer); }
                catch (AssertionError error) {
                    failed++;
                    System.out.println("failed n="+n+" scales="+a+">"+b+" refusals="+r+" newer="+newer);
                    throw error;
                }
            }
        }
        assert driver.close(host) && driver.sessions()==0;
        System.out.println("JNI density/interleaving passed="+(count-failed)+" failed="+failed+" sessions="+driver.sessions());
    }
}
