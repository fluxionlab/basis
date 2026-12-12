"""Run in the clean c3 checkout with BASIS_JAVA_DEPS set. Keep mutations under _build."""
from pathlib import Path
import subprocess
import tempfile
import shutil

src = Path('platforms/android/app/src/main')
with tempfile.TemporaryDirectory(dir='_build') as tmp:
    root = Path(tmp)
    shutil.copytree(src, root / src)
    (root / 'scripts').mkdir()
    for name in ('check-android-owners.sh', 'AndroidOwners.java'):
        shutil.copy(Path('scripts') / name, root / 'scripts')
    def verify(name, match=None):
        proc = subprocess.run(['bash', 'scripts/check-android-owners.sh'], cwd=root,
                              capture_output=True, text=True)
        msg = proc.stdout + proc.stderr
        if match is None:
            assert proc.returncode == 0 and 'violations=0' in msg, msg
            print(name, proc.stdout.splitlines()[-1])
        else:
            lines = [line for line in msg.splitlines()
                     if 'Android ownership violation:' in line and match in line]
            assert proc.returncode == 1 and lines, msg
            print(name, 'exit=1', lines[0])
    def mutate(file, name, old, new, pattern):
        path = root / src / 'java/lab/fluxion/basis' / (file+'.java')
        original = path.read_text()
        assert original.count(old) == 1, old
        changed = original.replace(old, new)
        if name == 'explicit-owner-field':
            changed = changed.replace('preview = new Preview(context);',
                                      'preview = new Preview(context); preview.parentBar = this;')
        path.write_text(changed)
        verify(name, pattern)
        path.write_text(original)
    bar, screen = 'DocumentToolbar', 'CounterActivity'
    mutate(bar, 'explicit-owner-field', 'Preview(Context context) { super(context); }',
           'DocumentToolbar parentBar; Preview(Context context) { super(context); }',
           'Preview.parentBar DocumentToolbar')
    mutate(bar, 'strong-handler-array', 'Input(Host host) { owner = new WeakReference<>(host); }',
           'private final Host[] pinned = new Host[1]; Input(Host host) { owner = new WeakReference<>(host); pinned[0] = host; }',
           'Input.pinned CounterActivity$Host[]')
    mutate(bar, 'anonymous-handler', 'preview.setOnTouchListener(input);',
           '''preview.setOnTouchListener(new View.OnTouchListener() {
               public boolean onTouch(View v, MotionEvent m) { return input.onTouch(v,m); }
           });''', 'this$0 DocumentToolbar')
    mutate(bar, 'lost-click-cleanup', 'preview.setOnClickListener(null);', '',
           'missing listeners [DocumentToolbar.setOnClickListener null]')
    mutate(bar, 'swapped-touch-unbind', 'preview.setOnTouchListener(null);',
           'indicator.setOnTouchListener(null);', 'DocumentToolbar.setOnTouchListener null')
    mutate(screen, 'posted-activity', 'a.attachScreen(frame);',
           'activity.attachScreen(frame);', 'captures Llab/fluxion/basis/CounterActivity;')
    mutate(screen, 'button-reference', 'view == current.button && view.isShown()\n                            && current.buttonEvent(source, tag, 0, 1)',
           'view == button && view.isShown()\n                            && current.buttonEvent(source, tag, 0, 1)',
           'attach captures Llab/fluxion/basis/CounterActivity$Host;')
    mutate('EditorColumn', 'extra-watcher-field', 'Marks(Field field) {',
           'final Field pinned; Marks(Field field) { pinned = field;',
           'Marks.pinned EditorColumn$Field')
    verify('original')
