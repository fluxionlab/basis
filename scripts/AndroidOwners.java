// JDK 17's bundled class reader inspects every javac output, including
// synthetic fields, anonymous classes and lambda call sites. No Android VM.
import java.nio.file.*;
import java.util.*;
import jdk.internal.org.objectweb.asm.*;
import jdk.internal.org.objectweb.asm.tree.*;

class AndroidOwners {
    static final String APP = "lab/fluxion/basis/";
    static final String WEAK = "Ljava/lang/ref/WeakReference;";
    static final String BAR = "DocumentToolbar", INPUT = BAR + "$Input";
    static final String HOST = "CounterActivity$Host";
    static final Set<String> seen = new TreeSet<>();
    static final Set<String> windowListeners = new TreeSet<>(), resizeCallers = new TreeSet<>();
    static int bad, captures, fields;
    static final Set<Integer> pointerActions = new TreeSet<>();
    static final Set<String> chartEntries = new TreeSet<>();
    static int semanticActions;

    static void check(boolean pass, String detail) {
        if (!pass) {
            System.err.println("Android ownership violation: " + detail);
            bad++;
        }
    }

    // Views and listener implementations are leaves unless reviewed here.
    // Do not follow Android's own fields (parent, context, etc.).
    static void field(String owner, FieldNode f) {
        Type type = Type.getType(f.desc);
        if (type.getSort() < Type.ARRAY) return;
        fields++;
        String edge = owner + "." + f.name + " " + type.getClassName().replace("lab.fluxion.basis.", "");
        System.out.println("field " + edge);
        if (f.desc.equals(WEAK)) return;
        switch (owner) {
            case "CounterActivity", HOST -> { return; } // roots owning the controls
        }
        check(switch (edge) {
            // A mounted host owns at most one request. The two service
            // callbacks and the SDK receiver only hold weak references.
            case "Passkey.request java.util.UUID",
                 "Passkey.domain java.lang.String",
                 "Passkey.service Passkey$Service",
                 "Passkey.completion java.util.function.Consumer",
                 "Passkey.picker android.os.CancellationSignal",
                 "Passkey$Result.SUCCESS Passkey$Result",
                 "Passkey$Result.CANCELLED Passkey$Result",
                 "Passkey$Result.UNAVAILABLE Passkey$Result",
                 "Passkey$Result.ERROR Passkey$Result",
                 "Passkey$Result.$VALUES Passkey$Result[]",
                 "Chart.image android.graphics.Bitmap",
                 "Chart.contacts android.util.SparseBooleanArray",
                 "ArticleDetail.sheet android.widget.FrameLayout",
                 "ArticleDetail.back android.widget.Button",
                 "ArticleDetail.openDrawer android.widget.Button",
                 "ArticleDetail.excerpt android.widget.TextView",
                 "ArticleDetail.system ArticleDetail$SystemBack",
                 "DocumentToolbar.title DocumentToolbar$Title",
                 "DocumentToolbar.preview DocumentToolbar$Preview",
                 "DocumentToolbar.indicator android.view.View",
                 "DocumentToolbar.input DocumentToolbar$Input",
                 "CounterActivity$Label.paragraph android.text.StaticLayout",
                 "DocumentToolbar$Title.paragraph android.text.StaticLayout",
                 "CounterActivity$Host$Decode.bytes byte[]",
                 "CounterActivity$Host$Decode.pixels android.graphics.Bitmap",
                 "EditorColumn.fields android.util.SparseArray",
                 "EditorColumn.dirty java.util.LinkedHashSet",
                 "EditorColumn$Field.connections java.util.Set",
                 "EditorColumn$Field.INACTIVE android.view.inputmethod.InputConnection",
                 "EditorColumn$Field.marks EditorColumn$Marks",
                 "EditorColumn$Field.last EditorColumn$Value",
                 "EditorColumn$Value.text java.lang.String" -> true;
            default -> false;
        }, edge);
    }

    static final Set<String> expected = new HashSet<>(List.of(
        HOST + ".showPasskey getCredentialAsync", "Passkey.challenge showPasskey",
        HOST + ".resize place detail", HOST + ".resize place drawer",
        HOST + ".applyNavigation place detail", HOST + ".applyNavigation place drawer",
        HOST + ".resize write overlayInsets", HOST + ".<init> write overlayInsets",
        "ArticleDetail.setOnClickListener lambda back", "ArticleDetail.setOnClickListener null back",
        "ArticleDetail.setOnClickListener lambda openDrawer", "ArticleDetail.setOnClickListener null openDrawer",
        "ArticleDetail.<init> register", "ArticleDetail.detach unregister",
        "ArticleDetail.cover unregister", "ArticleDetail.cover register",
        "ArticleDetail.interrupt unregister", "ArticleDetail.interrupt register",
        "CounterActivity.onBackPressed systemClose", "CounterActivity.onPause interrupt",
        "ArticleDetail$SystemBack.onBackInvoked systemClose",
        "ArticleDetail$PredictiveBack.onBackStarted end", "ArticleDetail$PredictiveBack.onBackStarted begin",
        "ArticleDetail$PredictiveBack.onBackProgressed getProgress",
        "ArticleDetail$PredictiveBack.onBackProgressed move",
        "ArticleDetail$PredictiveBack.onBackCancelled interrupt",
        "ArticleDetail$PredictiveBack.onBackInvoked end",
        "ArticleDetail$PredictiveBack.onBackInvoked onBackInvoked",
        HOST + ".announceNavigation performAccessibilityAction",
        "Chart.focusOperations performAccessibilityAction",
        "Chart$Element.performAccessibilityAction performAccessibilityAction",
        HOST + ".hasHaptics isHapticFeedbackEnabled", HOST + ".hasHaptics hasVibrator",
        HOST + ".playFeedback performHapticFeedback",
        "ArticleDetail$SystemBack.register registerOnBackInvokedCallback",
        "ArticleDetail$SystemBack.unregister unregisterOnBackInvokedCallback",
        HOST + ".measure RelativeSizeSpan", HOST + ".measure StyleSpan",
        HOST + ".schedule postFrameCallback", HOST + ".flush removeFrameCallback",
        HOST + ".detach removeFrameCallback", "EditorColumn$Field.watchMarks setSpan",
        "EditorColumn$Field.detach removeSpan", "EditorColumn$Field.<clinit> newProxyInstance",
        "CounterActivity.addOnLayoutChangeListener lambda", "CounterActivity.post lambda",
        HOST + ".setOnApplyWindowInsetsListener lambda", HOST + ".setOnApplyWindowInsetsListener null",
        HOST + ".setOnClickListener lambda", HOST + ".setOnClickListener null",
        "Chart.setOnClickListener lambda", "Chart.setOnClickListener null",
        HOST + ".setOnTouchListener lambda", HOST + ".setOnTouchListener null",
        BAR + ".setOnClickListener input", BAR + ".setOnClickListener null",
        BAR + ".setOnTouchListener input", BAR + ".setOnTouchListener null"));

    static AbstractInsnNode before(AbstractInsnNode insn) {
        do { insn = insn.getPrevious(); } while (insn.getOpcode() < 0);
        return insn;
    }

    static boolean read(AbstractInsnNode insn, String name, String type) {
        return insn instanceof FieldInsnNode f && f.getOpcode() == Opcodes.GETFIELD
                && f.owner.equals(APP + BAR) && f.name.equals(name) && f.desc.equals("L" + APP + type + ";");
    }

    static void instruction(String owner, String method, AbstractInsnNode insn) {
        if (insn instanceof FieldInsnNode f && f.owner.equals(APP + HOST)) {
            if (f.getOpcode() == Opcodes.PUTFIELD && f.name.equals("overlayInsets")) {
                String site = owner + "." + method + " write " + f.name;
                check(expected.remove(site), site);
            }
            if (owner.equals("ArticleDetail") && method.equals("place"))
                check(Set.of("overlayInsets", "screen", "scale").contains(f.name), "overlay reads " + f.name);
        }
        if (insn instanceof InvokeDynamicInsnNode lambda
                && lambda.bsm.getOwner().equals("java/lang/invoke/LambdaMetafactory")) {
            System.out.println("lambda " + owner + "." + method + " " + lambda.desc);
            for (Type arg : Type.getArgumentTypes(lambda.desc)) {
                captures++;
                check(arg.getSort() < Type.ARRAY || arg.getDescriptor().equals(WEAK),
                        owner + "." + method + " captures " + arg);
            }
        }
        if (!(insn instanceof MethodInsnNode call)) return;
        if (call.owner.equals(APP + HOST) && call.name.equals("resize")
                && !(owner.equals(HOST) && (method.equals("start") || method.equals("connect"))))
            resizeCallers.add(owner + "." + method);
        if (call.owner.equals(APP + "ArticleDetail") && call.name.equals("place")) {
            // Both layers are placed on creation and accepted viewport changes.
            // An editor batch cannot be the trigger for repositioning them.
            AbstractInsnNode host = before(call);
            String target = before(host) instanceof FieldInsnNode f && f.getOpcode() == Opcodes.GETFIELD
                    && f.owner.equals(APP + HOST) ? f.name : "unknown";
            String site = owner + "." + method + " place " + target;
            System.out.println("overlay " + site);
            check(host instanceof VarInsnNode v && v.getOpcode() == Opcodes.ALOAD && v.var == 0
                    && expected.remove(site), site);
        }
        // Resolve actual call sites in both the ordinary and replay builds.
        // A cancelled predictive receiver cannot be reused for button back.
        if (call.name.equals("performAccessibilityAction") || call.name.equals("performHapticFeedback")
                || call.name.equals("isHapticFeedbackEnabled") || call.name.equals("hasVibrator")
                || call.owner.equals("android/window/BackEvent")
                || call.owner.equals(APP + "ArticleDetail$SystemBack") && call.name.equals("onBackInvoked")
                || call.owner.equals(APP + "ArticleDetail") && (call.name.equals("systemClose")
                    || call.name.equals("interrupt") || owner.equals("ArticleDetail$PredictiveBack"))) {
            String site = owner + "." + method + " " + call.name;
            System.out.println("navigation " + site);
            check(expected.remove(site), site);
            if (call.name.equals("performAccessibilityAction") && owner.equals("Chart$Element")) {
                check(call.getOpcode() == Opcodes.INVOKESPECIAL && call.owner.equals("android/view/View"),
                        "unknown canvas action fallback");
            } else if (call.name.equals("performAccessibilityAction")) {
                check(before(call).getOpcode() == Opcodes.ACONST_NULL
                        && before(before(call)) instanceof IntInsnNode action && action.operand == 64,
                        "expected ACTION_ACCESSIBILITY_FOCUS");
            }
            if (call.name.equals("performHapticFeedback")) {
                check(before(call) instanceof IntInsnNode action && action.operand == 16,
                        "expected CONFIRM feedback");
            }
        }
        // The two immutable platform metric spans own only primitive values.
        // Require their direct constructors immediately before the three
        // range/flag operands. A watcher or an escaped span is still unknown.
        if (call.owner.equals("android/text/SpannableString") && call.name.equals("setSpan")
                && owner.equals(HOST) && method.equals("measure")) {
            AbstractInsnNode flags = before(call), end = before(flags), start = before(end);
            if (flags.getOpcode() == Opcodes.BIPUSH && end.getOpcode() == Opcodes.ILOAD
                    && start.getOpcode() == Opcodes.ILOAD && before(start) instanceof MethodInsnNode init
                    && init.getOpcode() == Opcodes.INVOKESPECIAL && init.name.equals("<init>")
                    && ((init.owner.equals("android/text/style/RelativeSizeSpan") && init.desc.equals("(F)V"))
                    || (init.owner.equals("android/text/style/StyleSpan") && init.desc.equals("(I)V")))) {
                String site = owner + "." + method + " " + init.owner.substring(init.owner.lastIndexOf('/') + 1);
                check(expected.remove(site), site);
                return;
            }
        }
        // The scheduler owns pending frames, the editable owns the weak span
        // watcher, and the inactive proxy has a capture-free handler.
        if (call.desc.contains("Callback;") || call.desc.contains("InvocationHandler;")
                || call.name.equals("setSpan") || call.name.equals("removeSpan")) {
            String site = owner + "." + method + " " + call.name;
            if (call.owner.equals("android/window/OnBackInvokedDispatcher")) {
                check(before(call) instanceof VarInsnNode local && local.getOpcode() == Opcodes.ALOAD
                        && local.var == 0, site + " registered foreign callback");
            }
            System.out.println("callback " + site);
            check(expected.remove(site), site);
            return;
        }
        if (call.owner.equals(APP + "ArticleDetail$SystemBack") &&
                (call.name.equals("register") || call.name.equals("unregister"))) {
            String site = owner + "." + method + " " + call.name;
            check(before(call) instanceof FieldInsnNode f && f.getOpcode() == Opcodes.GETFIELD
                    && f.owner.equals(APP + owner) && f.name.equals("system"), site);
            check(expected.remove(site), site);
        }
        if (!call.desc.contains("Listener;") && !call.desc.contains("Ljava/lang/Runnable;")) return;
        AbstractInsnNode arg = before(call);
        if ((call.name.equals("addOnLayoutChangeListener") || call.name.equals("setOnApplyWindowInsetsListener"))
                && arg instanceof InvokeDynamicInsnNode lambda && lambda.bsmArgs[1] instanceof Handle target)
            windowListeners.add(target.getOwner().substring(APP.length()) + "." + target.getName());
        String kind = arg instanceof InvokeDynamicInsnNode ? "lambda"
                : arg.getOpcode() == Opcodes.ACONST_NULL ? "null"
                : read(arg, "input", INPUT) ? "input" : "unknown";
        String site = owner + "." + call.name + " " + kind;
        if (owner.equals("ArticleDetail")) {
            boolean bind = kind.equals("lambda");
            AbstractInsnNode receiver = bind ? before(before(arg)) : before(arg);
            check(method.equals(bind ? "<init>" : "detach")
                && receiver instanceof FieldInsnNode f && f.getOpcode() == Opcodes.GETFIELD
                && f.owner.equals(APP + owner), site);
            if (receiver instanceof FieldInsnNode field) site += " " + field.name;
        }
        System.out.println("listener " + site + " in " + method);
        check(expected.remove(site), site);
        if (owner.equals(BAR)) {
            // Both registration and clearing must target the same preview.
            boolean bind = kind.equals("input");
            check(method.equals(bind ? "<init>" : "detach")
                    && read(bind ? before(before(arg)) : before(arg), "preview", BAR + "$Preview"), site);
        }
    }

    public static void main(String[] args) throws Exception {
        try (var files = Files.walk(Path.of(args[0]))) {
            for (Path file : files.filter(p -> p.toString().endsWith(".class")).sorted().toList()) {
                ClassNode c = new ClassNode();
                new ClassReader(Files.readAllBytes(file)).accept(c, ClassReader.SKIP_DEBUG | ClassReader.SKIP_FRAMES);
                String owner = c.name.startsWith(APP) ? c.name.substring(APP.length()) : c.name;
                seen.add(owner);
                for (FieldNode f : c.fields) field(owner, f);
                for (MethodNode m : c.methods) {
                    boolean chart = owner.equals("Chart") || owner.startsWith("Chart$");
                    if (chart && (m.name.contains("TouchEvent") || m.name.contains("Accessibility")))
                        check(chartEntries.add(owner+"."+m.name), "ambiguous chart callback "+m.name);
                    for (AbstractInsnNode insn : m.instructions) {
                        instruction(owner, m.name, insn);
                        if (owner.equals("Chart") && m.name.equals("onTouchEvent")
                                && insn instanceof TableSwitchInsnNode table) {
                            for (int i=0; i<table.labels.size(); ++i)
                                if (table.labels.get(i)!=table.dflt) pointerActions.add(i+table.min);
                        }
                        if (chart && insn instanceof MethodInsnNode call && call.name.equals("addAction"))
                            semanticActions++;
                    }
                }
            }
        }
        check(seen.containsAll(List.of("ArticleDetail", "ArticleDetail$SystemBack", "ArticleDetail$PredictiveBack")),
                "missing article back handler");
        check(windowListeners.size() == 2 && windowListeners.equals(resizeCallers),
                "window listeners " + windowListeners + " resize callers " + resizeCallers);
        check(expected.isEmpty(), "missing listeners " + expected);
        System.out.println("canvas callbacks "+chartEntries+" inputs="+pointerActions+" actions="+semanticActions);
        check(chartEntries.equals(Set.of("Chart.onTouchEvent","Chart$Element.onTouchEvent",
                "Chart$Element.onInitializeAccessibilityNodeInfo","Chart$Element.performAccessibilityAction",
                "Chart$Page.requestDisallowInterceptTouchEvent")), "unknown chart callback");
        check(pointerActions.equals(Set.of(0,1,2,3,5,6)) && semanticActions == 8,
                "unknown chart input or semantic registration");
        check(seen.containsAll(List.of(BAR, BAR + "$Title", BAR + "$Preview", INPUT, "Chart", "Chart$Page")), "missing control");
        System.out.println("Android ownership classes=" + seen + " reference fields=" + fields
                + " captures=" + captures + " violations=" + bad);
        if (bad != 0) System.exit(1);
    }
}
