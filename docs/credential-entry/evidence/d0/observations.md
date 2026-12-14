# 立项实测

2026-12-14，本地 4a727ff3782ea28eb81f26e1bd3fcb2bc2a115cd，git status 初始仅分支 codex/basis-integration。macOS arm64，Node 26.13.0、Apple clang 21、Xcode 27.2 (27B52)、moonc v1.0.0-rc2+ca74ebe6d、moon 0.1.20261207。按任务共同约定依次运行 ensure-deps、moon version --all、git rev-parse HEAD 与 status --porcelain、test-native-host-gate，均退出 0，依赖干净。

- delta 77b41bbb4c6d8ce8a9a72b0c7fe42b8c5525eb06，core 接口有 Runtime::try_create_child_scope 与 RetainedDiagnostics::is_clean。
- layout c36d709db611daa51ce74a2422cce39eb9185dd3，根与 tree 接口有 release_retired_shaped_texts 与 is_clean。L2 接缝 §2–3 要求 UTF-16 偏移、代际、批提交和释放。
- locus bb7d9189293deb9def8e8677265867bb1a46705d，scene、input 接口有 is_strictly_clean。认证不创建画布。

## 绑定编译探针

在仓库根，使用现有 _build/android-source-check 下 JDK 17、api35.jar、annotation.jar（SHA256 97dc45afefe3a1e421da42b8b6e9f90491477c45fc6178203e3a5e8a05ee8553）。仅运行编译与链接，不执行请求。

```bash
d=_build/credential-entry
mkdir -p "$d/tmp"
cp docs/credential-entry/evidence/d0/{BuildConfig.java,Surface.java,Surface.m,run.sh} "$d/"
curl -fLsS https://dl.google.com/dl/android/maven2/androidx/credentials/credentials/1.5.0/credentials-1.5.0.aar -o "$d/cred.aar"
echo "00162f3d0244a42a8b9527f3cc6fb3bf36d655960c65b979bef250e5116f1453  $d/cred.aar" | shasum -a 256 -c -
unzip -p "$d/cred.aar" classes.jar > "$d/credentials.jar"
bash "$d/run.sh"
```

第一次 javac 缺 annotation.jar，-Werror 拒绝 RestrictTo.Scope 枚举警告。加真实注解库后通过。对两份 Surface 同轮 probe 做方法名负控，分别替换 createCredentialAssertionRequestWithChallenge 为 createCredentialAssertionRequestWithMissing，getCredentialAsync 为 getCredentialMissing，重编分别报 no visible @interface declares the selector 与 cannot find symbol。恢复后正向编译本仓头、生产 Java 全集 + 实际 SDK。iOS 设备、模拟器动态链接与 Android 编译三项 3/0/0（通过/失败/未知），整组独立五次 1167.61、1134.16、1123.33、1275.03、1184.80 ms，中位 1167.61 ms。两种字段和两种请求均在这些编译单元中，未调系统选择器。

## 真实交接与编辑路径

CI 生成 _build/hosts/editor 的 roundtrip.txt 与 ios.txt 后，在根执行下列命令。五次独立进程墙钟，含启动。

- python3 scripts/check-editor-platform.py _build/hosts/editor/{roundtrip,ios}.txt，E1=18、E2=19、E3=45、exits=10、duplicate=1，93/0/0。20.61、20.22、20.48、20.55、21.44 ms，中位 20.55 ms（0.221 ms/条）。ios.txt 副本中 BasisEditor E1 path=1 step=1 的 edit 首值 1 改 0，退出 1，platform disagreement。
- python3 scripts/check-editor-handover.py _build/hosts/editor/ios.txt，Handover path=0..6 共 7/0/0。17.40、16.92、17.01、17.28、16.46 ms，中位 17.01 ms（2.43 ms/条）。副本 path=0 的 clean=1 改 0，退出 1，wrong handover result。

编辑与交接是实际主机接缝。尚无验证码和认证运行结果。真实服务、关联域、签名测试身份、隔离测试设备未提供，未读取任何身份或短信。缺完整 Android SDK、NDK、Gradle、adb，未运行 Gradle、模拟器与 Android 安装，Linux、远端 CI 和真机未跑。

## 完整门禁

00:24:59–00:40:58 bash scripts/ci.sh 退出 0，15 分 59 秒，零警告。三后端各 119/119，ABI 六根各 7 回调，editor 回放 11 导出，其余 10。C/JNI、Android 三组所有权、Apple 设备及模拟器链接通过，iOS editor、article、counter、pairs、canvas XCTest 分别 29、3、9、9、5 项通过。331 条 Rejected，最后为零 XCTest 拒绝。原始本地输出 _build/credential-entry/baseline.log，复验以当次运行结果为准。
