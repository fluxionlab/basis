"""From a clean clone, with BASIS_JAVA_DEPS pointing to JDK 17 and API 35 jars.
Challenge the order of the existing checks. No Android device is used.
"""
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

deps = Path(os.environ["BASIS_JAVA_DEPS"]).resolve()
with tempfile.TemporaryDirectory(dir="_build") as d:
    root = Path(d).resolve()
    for sub in ("platforms", "scripts", "src"):
        shutil.copytree(sub, root / sub, symlinks=True)
    main = root / "platforms/android/app/src/main/java/lab/fluxion/basis"
    bar = main / "DocumentToolbar.java"
    native = main / "Native.java"
    original = native.read_text()
    # Restore both previous ownership mistakes alongside each ABI conflict.
    bar.write_text(re.sub(r"static final class (Title|Preview) ", r"final class \1 ", bar.read_text()))
    app = root / "_build"
    app.mkdir()
    # Use only the available compile-time classpath to reach the required branch.
    jar = app / "platforms/android-35/android.jar"
    jar.parent.mkdir(parents=True)
    jar.symlink_to(deps / "api35.jar")
    for mode in ("explicit", "required-classpath", "auto"):
        env = os.environ.copy()
        env.pop("BASIS_ANDROID", None)
        env.pop("BASIS_JAVA_DEPS", None)
        if mode == "explicit":
            env["BASIS_JAVA_DEPS"] = str(deps)
        elif mode == "required-classpath":
            env["BASIS_ANDROID"] = "required"
            env["ANDROID_HOME"] = str(app)
            env["PATH"] = str(deps / "jdk/Contents/Home/bin") + ":" + env["PATH"]
        else:
            (app / "android-source-check").symlink_to(deps)
        def run():
            result = subprocess.run(["bash", "scripts/test-native-hosts.sh"], cwd=root, env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            assert result.returncode == 1, result.stdout[-1000:]
            return result.stdout
        # Parameter changes to the two new editor methods. The Java call sites
        # cannot pass the new types/arity, and both controls own the toolbar.
        for name, old, new in [
            ("documentEvent", "documentEvent(int generation, int event)", "documentEvent(int generation)"),
            ("editorViewport", "double right, double bottom, double keyboard", "double right, boolean bottom, double keyboard"),
        ]:
            assert original.count(old) == 1
            native.write_text(original.replace(old, new))
            output = run()
            conflict = next(line for line in output.splitlines()
                            if "conflicting types for" in line and "Native_" + name in line)
            assert "javac " not in output and "ownership violation" not in output
            print(mode, "exit=1", conflict)
        native.write_text(original)
        output = run()
        assert "JNI: 17 Java methods, 4 callbacks" in output
        for name in ("Title", "Preview"):
            violation = next(line for line in output.splitlines()
                             if "Android ownership violation:" in line and name + ".this" in line)
            print(mode, "restored ABI exit=1", violation)
