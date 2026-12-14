"""Exercise Field.bind against the API 35 View ID methods on a host JDK.

The Android instrumentation test covers actual attachment and dispatch.
This smaller check catches stale IDs on development hosts without a device.
"""
import base64
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

url = ('https://android.googlesource.com/platform/frameworks/base/+/'
       'android-15.0.0_r1/core/java/android/view/View.java?format=TEXT')
digest = '66c6b9875036a782bf07508cbca5cfc69df794f8b38f1d996874f79ebff995e7'
cache = Path('_build/credential-libs/View-api35.source')
cache.parent.mkdir(parents=True, exist_ok=True)
if not cache.exists():
    encoded = subprocess.check_output(['curl', '-fsSL', '--retry', '3', url])
    data = base64.b64decode(encoded, validate=True)
    if hashlib.sha256(data).hexdigest() != digest:
        sys.exit('Unexpected API 35 View source')
    cache.write_bytes(data)
data = cache.read_bytes()
if hashlib.sha256(data).hexdigest() != digest:
    sys.exit('Unexpected cached API 35 View source')
view = data.decode()
column = Path('platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java').read_text()


def method(source, signature, indent):
    start = source.index(signature)
    return source[start:source.index('\n' + ' '*indent + '}', start) + indent + 2]


api = '\n'.join(method(view, signature, 4) for signature in [
    'public final AutofillId getAutofillId()', 'public int getAutofillViewId()',
    'public void setAutofillId(@Nullable AutofillId id)',
    'public <T extends View> T findViewByAutofillIdTraversal(int autofillId)'])
flags = '\n'.join(next(line for line in view.splitlines() if declaration in line) for declaration in [
    'private static final int PFLAG3_AUTOFILLID_EXPLICITLY_SET =', 'private int mAutofillViewId = NO_ID;'])
bind = method(column, 'void bind(int key, int tag, int selected)', 8)
# The only platform inputs here are a detached View and a source of unique
# IDs. All caching, explicit assignment, reset and lookup are from AOSP.
source = """
import java.util.HashSet;
@SuppressWarnings("unchecked")
class View {
    @interface Nullable {}
    static class Log {
        static int VERBOSE = 1;
        static boolean isLoggable(String tag, int level) { return false; }
        static void v(String tag, String text) {}
    }
    record AutofillId(int id) {
        int getViewId() { return id; }
        boolean isNonVirtual() { return true; }
    }
    static class Context {
        int id;
        int getNextAutofillId() { return ++id; }
    }
    static final Context mContext = new Context();
    static final int NO_ID = -1;
    static final String AUTOFILL_LOG_TAG = "";
    private int mPrivateFlags3;
    private AutofillId mAutofillId;
    boolean isAttachedToWindow() { return false; }
""" + flags + '\n' + api + """
    int key, tag;
    Object last;
    enum BufferType { EDITABLE }
    void updateOneTimeCodeKey(int k) {}
    void setText(String value, BufferType type) {}
    void scrollTo(int x, int y) {}
    void watchMarks() {}
""" + bind + """
    public static void main(String[] args) {
        boolean failed = false;
        for (int selected : new int[]{1, 0}) {
            View[] retained = new View[5];
            HashSet<AutofillId> old = new HashSet<>();
            for (int step : new int[]{3, 4, 6}) {
                var ids = new HashSet<AutofillId>();
                int matches = 0;
                for (int i = 0; i < 5; i++) {
                    if (step == 3) retained[i] = new View();
                    View f = retained[i];
                    f.bind((step == 4 ? 10 : 1) + i, (step == 3 ? 1 : step == 4 ? 6 : 11) + i, selected);
                    f.last = new Object();
                    AutofillId current = f.getAutofillId();
                    if (!ids.add(current) || f.findViewByAutofillIdTraversal(current.id()) != f)
                        throw new AssertionError("Invalid live identity");
                    for (var id : old) if (f.findViewByAutofillIdTraversal(id.id()) != null) matches++;
                }
                int count = old.size();
                old.addAll(ids);
                System.out.printf("API35 W selected=%d step=%d live=%d stale=%d oldHits=%d distinct=%d%n",
                        selected, step, ids.size(), count + ids.size() - old.size(), matches, old.size());
                if (matches != 0 || old.size() != count + 5) failed = true;
            }
            if (old.size() != 15) failed = true;
        }
        if (failed) throw new AssertionError("Reused autofill identity");
    }
}
"""
with tempfile.TemporaryDirectory(dir='_build') as folder:
    path = Path(folder) / 'View.java'
    path.write_text(source)
    sys.exit(subprocess.run(['java', str(path)]).returncode)
