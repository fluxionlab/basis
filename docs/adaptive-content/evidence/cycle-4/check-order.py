"""Run at repo root with BASIS_JAVA_DEPS pointing to JDK 17 and API 35.
The required-job branch is probed only up to the first diagnostic, without an SDK.
"""
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

deps = Path(os.environ["BASIS_JAVA_DEPS"]).resolve()
jdk = deps / "jdk/Contents/Home/bin"
with tempfile.TemporaryDirectory(dir="_build") as folder:
    root = Path(folder).resolve()
    for part in ("scripts", "platforms", "src"):
        shutil.copytree(part, root / part)
    (root / "_build").mkdir()
    java = root / "platforms/android/app/src/main/java/lab/fluxion/basis"
    native = java / "Native.java"
    toolbar = java / "DocumentToolbar.java"
    original = native.read_text()
    subprocess.run([jdk / "javac", "-Werror", "-h", root, "-d", root, native], check=True)
    header = (root / "lab_fluxion_basis_Native.h").read_text()
    compiled = subprocess.check_output([jdk / "javap", "-p", "-classpath", root,
                                        "lab.fluxion.basis.Native"], text=True)
    exports = re.findall(r"JNICALL Java_lab_fluxion_basis_Native_(\w+)", header)
    callbacks = re.findall(r"abstract [^ ]+ (\w+)\(", compiled)
    assert len(exports) == 17 and len(callbacks) == 4
    print("javac -h", exports)
    print("javap", callbacks)

    def reject(pattern):
        run = subprocess.run(["bash", "scripts/test-native-hosts.sh"], cwd=root, env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        hits = [line for line in run.stdout.splitlines() if re.search(pattern, line)]
        assert run.returncode == 1 and hits, run.stdout[-1500:]
        return hits[0]

    for mode in ("absent", "explicit", "required-no-sdk", "auto"):
        env = os.environ.copy()
        for key in ("BASIS_JAVA_DEPS", "BASIS_ANDROID", "ANDROID_HOME"):
            env.pop(key, None)
        if mode == "auto":
            (root / "_build/android-source-check").symlink_to(deps)
        if mode == "explicit":
            env["BASIS_JAVA_DEPS"] = str(deps)
        if mode == "required-no-sdk":
            env["BASIS_ANDROID"] = "required"
        for name in exports:
            source, n = re.subn(r"final native \w+ " + name + r"\(",
                                "final native double " + name + "(", original)
            assert n == 1 and source != original
            native.write_text(source)
            conflict = reject(r"bridge.c:.*conflicting types for .*Native_" + name + r"\b")
            if name == "open":
                print(mode, conflict)
        for name in callbacks:
            source, n = re.subn(r"abstract [^ ]+ " + name + r"\(", "abstract int " + name + "(", original)
            assert n == 1 and source != original
            native.write_text(source)
            reject("JNI callback mismatch:.*" + name)
        native.write_text(original.replace("native int open(", "native int renamedOpen("))
        reject("JNI symbol mismatch:.*renamedOpen")
        native.write_text(original)
        print(mode, "17/17 C prototype, 4/4 callback, 1/1 symbol conflicts, all exit 1")
        if mode == "required-no-sdk":
            print(mode, "restored JNI", reject("Android SDK required"))
        if mode in ("auto", "explicit"):
            good = toolbar.read_text()
            toolbar.write_text(good.replace("static final class Preview", "final class Preview"))
            print(mode, "restored JNI", reject(r"Android ownership violation: .*Preview.this"))
            toolbar.write_text(good)
