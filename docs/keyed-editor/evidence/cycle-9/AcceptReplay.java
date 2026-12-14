package lab.fluxion.basis;
import static lab.fluxion.basis.EditorJourney.*;
import java.nio.file.*;
import java.util.*;
public final class AcceptReplay extends Native {
    boolean reject;
    int calls, g;
    @Override double[] measure(String s, double n){throw new AssertionError();}
    @Override void retire(int n){throw new AssertionError();}
    @Override boolean apply(int a,int b,int c,double[] x,int d,int f){throw new AssertionError();}
    @Override boolean applyEditors(boolean order,double[] changes,String[] values){
        assert changes.length == (values.length+1)*14;
        assert ++calls==1;
        return !reject;
    }
    public static void main(String[] args) throws Exception {
        var root=new AcceptReplay();
        root.g=root.open(320,120,2);
        assert root.g>0 && root.tick(root.g);
        AcceptReplay h=null;
        int old=0, rows=0, exits=0, stats=0;
        for(String line : Files.readAllLines(Path.of(args[0]))){
            if(line.startsWith("E2Duplicate ")) {
                assert root.fixture(root.g,-2);
                assert new AcceptReplay().open(320,120,2)==0;
            }
            if(line.matches("^E[1-4]Close .*")){
                assert h!=null;
                if(line.startsWith("E4Close path=3 ")) assert h.fixture(h.g,17);
                if(line.startsWith("E4Close path=4 ")) assert h.fixture(h.g,20);
                assert h.close(h.g)&&h.sessions()==1;
                h=null; exits++;
                continue;
            }
            if(!line.matches("^E[1-4] .*")) continue;
            String[] tokens=line.split(" ");
            Map<String,String> data=new HashMap<>();
            for(int i=1;i<tokens.length;i++) {
                String[] pair=tokens[i].split("=",2);
                data.put(pair[0],pair[1]);
            }
            int path=Integer.parseInt(data.get("path")), a=Integer.parseInt(data.get("action"));
            boolean ok=true;
            if(h==null) {
                if(line.startsWith("E4 ")) assert root.fixture(root.g,path==4?-3:-1);
                h=new AcceptReplay(); h.g=h.open(320,120,2);
                old=h.g;
                assert h.g>0;
            } else if(a==80) {
                AcceptReplay previous=h;
                h=new AcceptReplay(); h.g=h.replace(previous,previous.g,320,120,2);
                assert h.g>0 && h.g!=old && h.sessions()==2;
            } else if(a==3) ok=h.move(h.g,2,0);
            else if(a==18 || a<SAMPLE.length&&SAMPLE[a]!=null) {
                int s=a==18?66:a;
                int[] v=SAMPLE[s];
                ok=h.snapshot(old,2,v[0],TEXT[s],v[1],v[2],v[3],v[4],true);
            } else if(a!=0) ok=h.fixture(h.g,a);
            assert ok==data.getOrDefault("accepted",a==18?"0":"1").equals("1"):line;
            h.calls=0; h.reject=a==3;
            assert h.tick(h.g)==(a!=3 && a!=14):line;
            assert h.calls==Integer.parseInt(data.get("work").split(",")[0]):line;
            String[] expected=data.get("stats").split(",");
            for(int i=0;i<expected.length;i++) {
                assert h.stat(h.g,i)==Integer.parseInt(expected[i]):line+" stats["+i+"]";
                stats++;
            }
            rows++;
        }
        assert rows==96 && exits==14 && root.close(root.g) && root.sessions()==0;
        System.out.println("Desktop JNI from checked C11 E1–E4 actions. Rows="+rows+" exits="+exits+" stats="+stats+" duplicate=1 sessions=0. No Android Views.");
    }
}
