#!/bin/bash
# Run after compile-android.sh and the native gate. The JVM supplies field
# carriers and deterministic metrics. No Android rendering is assumed.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out="$PWD/_build/chart-java"
export PATH="$deps/jdk/Contents/Home/bin:$PATH" TMPDIR="$out"
base=docs/embedded-canvas/evidence
# Adapt the pre-caption transport probe to the extra JNI parameter and
# reject any unexpected text hold on the old E1/E2 input.
sed '/^save(.*desktop-jni.*,wire)/i\
wire=wire.replace("double[] sheet) {","double[] sheet,double[] caption) { assert caption == null;").replace("    void retire(int id)", "    void canvasHold(int change){throw new AssertionError();}\\n    void retire(int id)")
' "$base/cycle-6/legacy.sh" >"$out/legacy.sh"
bash "$out/legacy.sh" desktop-jni
cat >"$out/Lease.java" <<'JAVA'
package lab.fluxion.basis;
import java.util.*;
public class Lease extends Native {
    int gen, key, shown, batch;
    String trace="";
    Set<Integer> tree=new TreeSet<>(), graph=new TreeSet<>();
    boolean refuse;
    public void feedback(){throw new AssertionError();}
    boolean applyEditors(boolean b, double[] d, String[] s, int p, int m, int n, int page, int drawer, int id, double v, String e){throw new AssertionError();}
    boolean apply(int c, int p, int ink, double[] b, int tag, int flags){throw new AssertionError();}
    double[] measure(String text, double size, double[] runs){
        assert size==16 && runs==null;
        trace+=" M"+text;
        assert tree.add(++key);
        return new double[]{key,16,20,16};
    }
    void retire(int id){trace+=" R"+id;assert tree.remove(id);}
    void canvasHold(int change){
        trace+=" H"+change;
        if(change>0) assert tree.contains(change) && graph.add(change);
        else assert graph.remove(-change);
    }
    boolean applyCanvas(int tag,int count,double[] data,int boardTag,int n,double[] sheet,double[] caption){
        assert tag==65538 && boardTag==65539;
        if (caption==null) {
            assert count==-1 && n==0 && shown==0;
            trace+=" X";
        } else {
            int label=(int)caption[2], id=(int)caption[1];
            trace+=" C"+label;
            assert graph.equals(Set.of(id));
            assert label==0 || (label==id && tree.contains(id));
            int expected = data==null ? 0 : id;
            assert Arrays.equals(caption,new double[]{batch==0||refuse?65540:131076,id,label,16,488,48,520,expected,
                            expected==0?0:112,expected==0?0:16}) : Arrays.toString(caption);
            if (refuse) {assert shown==1 && id==2;return false;}
            shown=label;
        }
        batch++;
        return true;
    }
    void start(){gen=open(320,480,1);assert gen>0;}
    void run(){
        start();
        for(int[] row:CanvasJourney.E4A){
            if(row[0]!=0)assert chartInput(gen,row[1],0,row[0],0,0)==row[3];
            if(row[4]!=0)assert tick(gen);
        }
        assert close(gen) && sessions()==0 && graph.isEmpty() && tree.isEmpty() && batch==4;
        System.out.println("JVM E4a"+trace);
        assert trace.equals(" M甲 H1 C1 M乙 H2 R2 H-2 C1 C0 R1 X H-1") : trace;
    }
    void replaceRejected(){
        start();
        assert chartInput(gen,65538,0,13,0,0)==1 && tick(gen);
        refuse=true;
        assert chartInput(gen,65540,0,16,0,0)==1 && !tick(gen);
        assert shown==1 && graph.equals(Set.of(2)) && tree.equals(Set.of(2));
        Lease next=new Lease();
        next.gen=next.replace(this,gen,320,480,1);
        assert next.gen>gen && tree.isEmpty() && graph.isEmpty();
        assert next.tick(next.gen) && next.shown==1;
        assert next.chartInput(gen,65540,0,16,0,0)==-1;
        assert next.close(next.gen) && sessions()==0 && next.graph.isEmpty() && next.tree.isEmpty();
        assert next.trace.equals(" M乙 H1 C1 H-1 R1");
        System.out.println("JVM old"+trace+" new"+next.trace+" sessions="+sessions());
    }
    public static void main(String[] args){new Lease().run();new Lease().replaceRejected();}
}
JAVA
javac -Werror -cp "$out/main:$out/tests" -d "$out/tests" "$out/Lease.java"
java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$out" -Djava.library.path="$out" -cp "$out/main:$out/tests" lab.fluxion.basis.Lease
