#!/bin/bash
# After cycle-7/jni.sh. Exercise the real C11/JNI session and array transfer
# under -Xcheck:jni. This does not run Android graphics or touch dispatch.
set -euo pipefail
out="$PWD/_build/chart-java"
export PATH="$BASIS_JAVA_DEPS/jdk/Contents/Home/bin:$PATH" TMPDIR="$out"
cat >"$out/Recover.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.*;
public final class Recover extends Lease {
    int step, calls;
    boolean repeat;
    @Override boolean applyCanvas(int tag,int count,double[] data,int boardTag,int n,double[] sheet,double[] caption) {
        int k=step, scale=k<5?1:2, x=k<4?32:48;
        int id=k==0||k>=7?1:k<5?2:3;
        int ink=(k==6||k==9)?0:id;
        boolean full=k==0||k==2||k==4||k==5||k==7;
        assert !repeat||k==0;
        assert tag==65538 && boardTag==65539 && ++calls==1;
        assert tree.equals(Set.of(id)) && graph.equals(tree);
        assert Arrays.equals(caption,new double[]{65540,id,id,16,488,48,520,ink,ink==0?0:112,ink==0?0:16});
        assert n==(full||k==6?1:0) && count==(k==6?0:1);
        if (count==0) assert data==null;
        else {
            double[] box = Arrays.copyOfRange(data,7,11);
            double[] damage=full?new double[]{0,0,256,160}:k==1?new double[]{112,16,32,32}:new double[]{52,52,24,40};
            assert Arrays.equals(box,damage);
            assert Arrays.equals(Arrays.copyOf(data,7),new double[]{2*x+256,640,scale,x,48,x+256,208});
        }
        if(n==0) assert sheet==null;
        else assert Arrays.equals(sheet,new double[]{2*x+256,640,scale,x,304,x+256,464,0,0,256,160});
        if (k==1) {assert shown==1;return false;}
        shown=id;
        return true;
    }
    static void replay(int run) {
        Recover h=new Recover();
        h.repeat=run>0;
        h.start();
        int old=h.gen;
        for (int[] row:run==0?CanvasJourney.E4B:CanvasJourney.E4C) {
            int kind=row[0],id=row[1],x=row[2],y=row[3],tick=row[4];
            if(kind==-3) {assert h.viewport(h.gen,x,480,1);}
            if(kind==-4) {assert h.viewport(h.gen,352,480,x);}
            if(kind==-5) {
                Recover next=new Recover();
                next.step=h.step;
                next.gen=next.replace(h,old,352,480,2);
                assert next.gen>old && h.tree.isEmpty() && h.graph.isEmpty();
                System.out.println("departing "+h.trace);
                h=next;
            }
            if(kind==-6) assert h.chartInput(old,65538,id,1,x,y)==-1;
            if(kind>0) {
                int tag=kind==16?65540:kind==9?65539:65538;
                assert h.chartInput(h.gen,tag,id,kind,x,y)==(kind<=2?7:1);
                assert h.stat(h.gen,19)==(kind<=2?1:0);
            }
            if(tick==0) continue;
            int k=h.step;
            h.calls=0;
            assert h.tick(h.gen)==(tick!=2);
            assert h.calls==(k==0||run==0&&(k==1||k==2||k>=4&&k<=7||k==9)?1:0);
            assert h.shown==(k<2||k>=7?1:k<5?2:3);
            assert h.stat(h.gen,23)==(k<9?80:64);
            h.step++;
        }
        assert h.stat(h.gen,19)==(run==0?0:1);
        assert h.close(h.gen) && h.sessions()==0 && h.graph.isEmpty() && h.tree.isEmpty();
        assert h.chartInput(h.gen,65538,7,3,64,80)==-1;
        System.out.println("run="+run+" frames="+h.step+h.trace+" sessions="+h.sessions());
    }
    public static void main(String[] args) {
        for(int run=0;run<=3;++run) replay(run);
    }
}
JAVA
javac -Werror -cp "$out/main:$out/tests" -d "$out/tests" "$out/Recover.java"
java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$out" -Djava.library.path="$out" -cp "$out/main:$out/tests" lab.fluxion.basis.Recover
