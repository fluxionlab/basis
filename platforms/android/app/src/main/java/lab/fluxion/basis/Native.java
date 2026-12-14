package lab.fluxion.basis;

/** All operations and callbacks are synchronous on the Activity's UI thread. */
abstract class Native {
    static { System.loadLibrary("basis"); }

    final native int open(double width, double height, double scale);
    final native int replace(Native previous, int generation, double width, double height, double scale);
    final native boolean viewport(int generation, double width, double height, double scale);
    final native boolean editorViewport(int generation, double width, double height, double scale, double left, double top, double right, double bottom, double keyboard);
    final native boolean buttonEvent(int generation, int tag, int sequence, int kind);
    final native boolean snapshot(int generation, int tag, int version, String text, int start, int end, int mark, int limit, boolean focused);
    final native boolean move(int generation, int tag, int destination);
    final native boolean picture(int generation, int tag, int request, boolean completed, int width, int height);
    final native boolean fontScale(int generation, int permille);
    final native boolean documentEvent(int generation, int event);
    final boolean back(int generation, int page, int event, int transaction, double progress) {
        return back(generation, page, event, transaction, progress, 0);
    }
    final native boolean back(int generation, int page, int event, int transaction, double progress, int sequence);
    final native boolean scroll(int generation, double offset);
    final native boolean offsetCurrent(int generation);
    final native boolean nextWindow(int generation, int count);
    final native boolean fixture(int generation, int action);
    final native int chartInput(int generation, int tag, int pointer, int kind, double x, double y);
    final native int sessions();
    final native boolean send(int generation, int kind, String text);
    final native boolean tick(int generation);
    final native int stat(int generation, int field);
    final native boolean close(int generation);

    abstract boolean applyCanvas(int tag, int damageCount, double[] frame, int boardTag, int boardCount, double[] board, double[] caption);
    abstract void canvasHold(int change);
    abstract void feedback();
    abstract boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph, int permille, int mask, int page, int drawerId, int transaction, double progress, String excerpt);
    abstract double[] measure(String text, double size, double[] runs);
    abstract void retire(int id);
    abstract boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags);
}
