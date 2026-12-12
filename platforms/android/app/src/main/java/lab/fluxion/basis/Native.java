package lab.fluxion.basis;

/** All operations and callbacks are synchronous on the Activity's UI thread. */
abstract class Native {
    static { System.loadLibrary("basis"); }

    final native int open(double width, double height, double scale);
    final native boolean send(int generation, int kind, String text);
    final native boolean tick(int generation);
    final native int stat(int generation, int field);
    final native boolean close(int generation);

    abstract double[] measure(String text, double size);
    abstract void retire(int id);
    abstract boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags);
}
