#!/bin/bash
# Compile the real Chart.Element against API 35 first. Supply simple Java
# carriers for its Android input/output fields, then call the actual compiled
# actions, JNI and MoonBit archive on macOS. This is not Android traversal.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/semantics.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
base=docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh
awk '/^cat > Lost.java/{exit}1' "$base" >"$tmp/check.sh"
cat >>"$tmp/check.sh" <<'SOURCE'
mkdir -p android/view/accessibility
cat > android/view/accessibility/AccessibilityNodeInfo.java <<'JAVA'
package android.view.accessibility;
import java.util.LinkedHashMap;
public class AccessibilityNodeInfo {
    public static final class AccessibilityAction {
        public static final AccessibilityAction ACTION_SCROLL_FORWARD=new AccessibilityAction(4096,"forward");
        public static final AccessibilityAction ACTION_SCROLL_BACKWARD=new AccessibilityAction(8192,"backward");
        final int id; final String label;
        public AccessibilityAction(int i,CharSequence name){id=i;label=name.toString();}
    }
    public LinkedHashMap<Integer,String> actions=new LinkedHashMap<>();
    public void setClassName(CharSequence name){}
    public void setClickable(boolean b){}
    public void setScrollable(boolean b){}
    public void addAction(AccessibilityAction action){assert actions.put(action.id,action.label)==null;}
}
JAVA
cat > android/view/View.java <<'JAVA'
package android.view;
import android.view.accessibility.AccessibilityNodeInfo;
public class View {
    public ViewParent parent;
    public static boolean disallow;
    public CharSequence label;
    public View(android.content.Context ctx){}
    public android.content.Context getContext(){return null;}
    public android.content.res.Resources getResources(){ return new android.content.res.Resources(); }
    public static int generateViewId(){return 1;}
    public void setId(int id){}
    public void setImportantForAccessibility(int n){}
    public void setFocusable(boolean b){}
    public void setContentDescription(CharSequence s){label=s;}
    public ViewParent getParent(){return parent;}
    public boolean performAccessibilityAction(int action,android.os.Bundle args){return false;}
    public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info){}
}
JAVA
cat > Lost.java <<'JAVA'
package lab.fluxion.basis;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.FrameLayout;
final class Lost extends CounterActivity.Host {
    Lost(){super(new FrameLayout(null));}
    @Override void schedule() {}
    @Override boolean applyCanvas(int tag,int count,double[] frame,int boardTag,int n,double[] sheet) {
        if (chart==null) chart=new Chart(this,tag);
        if (board==null) board=new Chart(this,boardTag);
        return true;
    }
    Chart.Element check(Chart parent,int id,String label,String actions) {
        Chart.Element element=new Chart.Element(null,id,parent==chart);
        element.parent=parent;
        AccessibilityNodeInfo info=new AccessibilityNodeInfo();
        element.onInitializeAccessibilityNodeInfo(info);
        assert label.equals(element.label) : "label "+element.label;
        assert String.join(",",info.actions.values()).equals(actions) : "actions "+info.actions;
        assert !element.performAccessibilityAction(65535,null);
        System.out.println(element.label+" "+info.actions);
        return element;
    }
    void run() {
        generation=open(320,480,1);
        assert generation>0 && tick(generation);
        Chart.Element p=check(chart,1,"标记 P","forward,backward"), q=check(chart,2,"标记 Q","forward,backward");
        Chart.Element op=check(board,0,"白板操作区","添加红块");
        assert p.performAccessibilityAction(8192,null) && tick(generation) && stat(generation,23)==64;
        assert op.performAccessibilityAction(16,null) && tick(generation) && stat(generation,33)==40;
        String moves="向右移动,向左移动,向上移动,向下移动,删除";
        Chart.Element r=check(board,1,"红色方块",moves);
        assert r.performAccessibilityAction(Chart.Element.RIGHT,null) && tick(generation);
        assert stat(generation,33)==48 && stat(generation,34)==48 : "first increment";
        assert r.performAccessibilityAction(Chart.Element.DELETE,null) && tick(generation) && stat(generation,33)==-1;
        r.parent=null;
        assert op.performAccessibilityAction(16,null) && tick(generation);
        assert !r.performAccessibilityAction(Chart.Element.DELETE,null);
        assert q.performAccessibilityAction(4096,null) && tick(generation) && stat(generation,31)==96;
        assert boardAction(7)==1 && tick(generation);
        Chart.Element b=check(board,2,"蓝色方块",moves);
        int field=33;
        for (Chart.Element tool:new Chart.Element[]{check(board,1,"红色方块",moves),b}) {
            for (int a=0;a<4;++a) {
                int x=stat(generation,field),y=stat(generation,field+1);
                assert tool.performAccessibilityAction(Chart.Element.RIGHT+a,null) && tick(generation);
                assert stat(generation,field)==x+new int[]{8,-8,0,0}[a];
                assert stat(generation,field+1)==y+new int[]{0,0,-8,8}[a];
            }
            assert tool.performAccessibilityAction(Chart.Element.DELETE,null) && tick(generation);
            assert stat(generation,field)==-1;
            field+=2;
        }
        assert close(generation) && sessions()==0;
        assert !p.performAccessibilityAction(4096,null);
        System.out.println("desktop semantic handlers: E3e + Q/B + direction/erase + stale targets clean");
    }
    public static void main(String[] args) {new Lost().run();}
}
JAVA
SOURCE
tail -2 "$base" >>"$tmp/check.sh"
bash "$tmp/check.sh"
