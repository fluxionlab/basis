```text
status: 已完成
design-round: 2/3
cycle: 7/6
current-milestone: M-04
milestones: 4/4
risks: 6/6
progress: remaining-gates(down): 14, 9, 7, 6, 5, 5, 4, 0
reentries: 0
next-step: 无（终验通过，任务已完成）
```

# 设计文档：外部独立多包业务工程接入与 iOS/Android 独立应用打包

## 1. 背景与基线

- **任务来源**：队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md` 中的 **Q-03 正文**（含「各项共同约定」），关闭 `[Basis-P1-1]` 与 `[P2-2]`。
- **基线 Git Revision**：`2cff934719d7f2fb2ecef75ef7a720366012f89e`（分支 `external-app-packaging-and-ios-build`，隔离 worktree `/Users/draco/Work/fluxionlab/basis/external-app-packaging-and-ios-build`，切出自 `origin/main`）。
- **工具链与上游基线**（实测证据：`evidence/d0/exp-e03-baseline-slice.txt`）：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`、`Node v26.13.0`。
  - `.deps/delta`（`7a803b7`，`dirty=0`）、`.deps/layout`（`4639a57`，`dirty=0`）、`.deps/locus`（`51ecabf`，`dirty=0`），均为只读符号链接。
  - 本机已启动 iOS Simulator：`iPhone 18 Pro`（UDID `72082763-F9D0-4597-9569-6E702C6D3097`）。本机无 Android SDK/NDK，Android 侧在本地跑 Clang 严格 C11 + `scripts/check-ui-jni.py`，在远端 GitHub Actions `ubuntu-24.04` API 35 模拟器作业完成真机 APK 打包、单测、仪器测试与外部 APK 烟测。
- **既有代码现状核实**：
  - `src/ui_native/entry.mbt` 已有 `pub fn set_root(root : (@ui.ViewCtx) -> Unit) -> Unit`（第 113 行），尚无 `register_app_root` 命名入口；`scripts/build-ui-root.sh` 仅支持单文件 `--custom <mbt-file> <fn-name>` 拷贝注入，不支持仓库外独立多包 `moon.mod`。
  - 实测负向对照（`evidence/d0/exp-e01-external-mod.txt`）证实：MoonBit `1.0.0-rc2` 编译依赖 `fluxionlab/basis/ui_native` 的外部 `foreign_library` 包时，若根包未自身声明 `#export_name`，全部 9 个 MoonBit `basis_ui_*` 导出符号被 DCE 裁剪（仅剩 `_moonbit_init` 与 C 桩符号）；而薄转发 `foreign_library` 根包可完整保留全部 10 个导出符号（`_moonbit_init == 1` + 9 个 `basis_ui_*`）并自动链接 `stub.c`，100% 通过 `scripts/check-ui-abi.py` 与 `basis_ui_roundtrip --verify-default-root`。
  - `platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj` 的 `E00000000000000000000003`（Project Release）尚未配置 `OTHER_CFLAGS = ("-fwrapv", "-fno-strict-aliasing", "-ffp-contract=off")`；`platforms/ios_ui/BasisUIHost.m`（12 处 `_nextEventSeq++`）、`platforms/shared/basis_ui_host.c`（12 处 `host->next_event_seq++`）、`platforms/android_ui/bridge_ui.c`（13 处 `h->next_event_seq++`）均缺少 `INT32_MAX` 饱和保护。
  - `platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java` 第 111/213/508 行仅在 `Build.VERSION.SDK_INT >= 34` 注册 `OnBackAnimationCallback`，而 `AndroidManifest.xml` 已启用 `android:enableOnBackInvokedCallback="true"`，导致 Android 13（`SDK_INT == 33`）上 `onBackPressed()` 停用且未注册 `OnBackInvokedCallback`。
  - `platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/UiNative.java` 与 `BasisUIHost.java` 目前仅有实例方法 `requestFrame(int)` / `nativeRequestFrame(int)`，缺少静态辅助入口 `requestFrameForInstance(int)`。
  - 尚无 `scripts/build-ios-ui.sh`；`scripts/build-android-ui.sh` 尚不支持 `--assets-dir` 与外部 APK 烟测；CI 尚无 `$TMPDIR` 仓库外多包综合业务端到端门禁。
- **基线切片实测通过**（`evidence/d0/exp-e03-baseline-slice.txt`）：
  - `scripts/check-ui-facade.py` + `--self-test-mutations`（17 项负向变异全拒，`leaked=0 ignore_hits=0 unknown=0`，`<1s`）。
  - `scripts/check-ui-jni.py` + Clang 严格编译 `bridge_ui.c`（`methods=41 callbacks=5 failed=0 unknown=0`，`<1s`）。
  - `scripts/build-ui-root.sh --custom docs/ui-v2/custom_root_template.mbt custom_orders_root` + `basis_ui_roundtrip --verify-default-root`（`clean=1`，`10s`）。

## 2. 目标与完成定义

- **核心目标 1**（`REQ-01`、`REQ-02`）：由契约 `K-1` 确立——`$TMPDIR` 仓库外只读多包 `moon.mod` 工程通过公开 `@ui_native.register_app_root` 与薄转发 `foreign_library` 构建出单一归档（`moonbit_init=1`），`check-ui-abi.py` 与严格 C11 `basis_ui_roundtrip --verify-default-root` 全通，且既有 `scripts/build-ui-root.sh --custom` 单文件快捷模式零退化。
- **核心目标 2**（`REQ-03`、`REQ-04`、`REQ-05`、`REQ-06`）：由契约 `K-2` 确立——`scripts/build-ios-ui.sh` 构建独立 Simulator `.app`（支持 `--custom-root`、`--assets-dir`、可选 Bundle ID/应用名，无 `BasisUIHostTests` 耦合，`_moonbit_init=1`）并通过 `--smoke-test`；`scripts/build-android-ui.sh` 支持 `--assets-dir` 资产打入 APK `assets/` 与 API 35 `smoke` 安装启动烟测；Xcode `-fwrapv -fno-strict-aliasing` 与三处 `event_seq` 饱和保护、Android API 33 `OnBackInvokedCallback` 兼容、静态 `requestFrameForInstance(int)` 全部落地并测试通过。
- **核心目标 3**（`REQ-07`、`REQ-08`、`REQ-09`、`REQ-10`）：由契约 `K-3` 确立——自动化外部多包综合业务端到端脚本（覆盖粗体、`secure` 密码、`asset://` PNG、触控 `@ui.canvas`、`NavStack`+`BottomSheet`、异步 `wake`）接入 CI 并经 C11 / macOS Simulator / Android API 35 全通；`README.mbt.md`（同步 `src/README.mbt.md`）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 同步更新；Phase 1 锁定文件零改动、`.deps/*` 零污染、既有 3 套黄金四端 `exact_match=1`；本机 7/7 `bash scripts/ci.sh` 与远端三平台 CI 全绿后 `--merge` 合入 `origin/main` 并经 `origin/main` 干净克隆终验。
- **完成定义**：全部核心目标契约（`K-1..K-3`）通过，全部 6 条风险（`R-01..R-06`）退休，全部 4 个里程碑（`M-01..M-04`）状态为 `已完成`，`remaining-gates(down)` 归零（`14 -> 0`），无未闭合阻塞缺陷。

## 3. 决定登记

### D-01：公开业务根注册 API 与只读外部多包 `moon.mod` 薄 `foreign_library` 桥接方案
- **结论**：
  1. 在 `src/ui_native/entry.mbt` 新增公开入口 `pub fn register_app_root(root : (@ui.ViewCtx) -> Unit) -> Unit`（更新 `active_root.val`），保留 `pub fn set_root` 委托调用以保持 100% 向后兼容；
  2. 在 `scripts/build-ui-root.sh` 新增 `--external-mod <dir> --entry-pkg <pkg> --entry-fn <fn> [--out <dir>]` 模式：在 `$out/tmp`（完全位于 `_build` 下，对外部仓库与 `basis` 仓库均严格只读）生成薄 `foreign_library` 包装模块（含 `moon.work` 纳入外部模块、外部模块自有 `moon.work` 本地成员（如有）、`basis` 根与 `.deps/{delta,layout,locus}` 真实路径，以及薄 `entry.mbt` 在 `fn init` 调用 `@ui_native.register_app_root(@app_entry_pkg.<fn>)` 并转发全部 9 个 `#export_name("basis_ui_*")` 符号），执行 `moon build --target native --release --deny-warn`、拷贝 `.a`/`.c` 至 `$out/ui_native.{a,c}`、运行 `scripts/check-ui-abi.py "$out"` 并链接 C11 验证器 `basis_ui_roundtrip`；同时文档化外部工程亦可直接在自有仓库声明薄 `foreign_library` 包调用 `@ui_native.register_app_root` 后将产出的 `.c` 传给 `--custom-root`。
- **理由**：实测负向对照（`evidence/d0/exp-e01-external-mod.txt`）证实 MoonBit `1.0.0-rc2` 会 DCE 依赖子包中声明的 `#export_name`；实测正向实验（`evidence/d0/exp-e01c-readonly-wrapper.txt`）在 `chmod -R a-w` 只读外部仓库条件下 11s 编译通过、`moonbit_init=1 exports=10 callbacks=7` 全过 `check-ui-abi.py` 与 `basis_ui_roundtrip --verify-default-root`。
- **证据位置**：`evidence/d0/exp-e01-external-mod.txt`、`evidence/d0/exp-e01c-readonly-wrapper.txt`。
- **被否替代方案**：(a) 把外部多包源码递归拷贝进 `basis/src/`——会污染依赖路径、无法处理外部自有 `moon.mod`/子包命名空间；(b) 让外部包仅 `import "fluxionlab/basis/ui_native"` 不转发 `#export_name`——已实测被 `moonc` DCE 裁掉全部 9 个导出符号，链接必败。
- **若错了的返工后果**：外部工程 ABI 符号表缺失导致 Android `-Wl,--no-undefined`、iOS 链接与 `check-ui-abi.py` 全部失败，需重做 `M-01..M-03`。

### D-02：独立 iOS `.app` 打包脚本 `scripts/build-ios-ui.sh` 与 Simulator `--smoke-test` 协议
- **结论**：
  1. 新增 `scripts/build-ios-ui.sh`，参数接口：`[--custom-root <c-file>] [--assets-dir <dir>] [--bundle-id <id>] [--app-name <name>] [--out <dir>] [--smoke-test]`（未传 `--custom-root` 时自动编译默认 `src/ui_native`）。
  2. 为 `iphonesimulator`（以及可选未签名 `iphoneos` 检查，默认不阻塞 Simulator 打包）交叉编译独立 `libbasis_ui.a` 至 `$out/iphonesimulator/libbasis_ui.a`，调用 `xcodebuild -project platforms/ios_ui/BasisUI.xcodeproj -scheme BasisUI -configuration Release -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$out/DerivedData" ONLY_ACTIVE_ARCH=YES PRODUCT_BUNDLE_IDENTIFIER=... INFOPLIST_KEY_CFBundleDisplayName=... OTHER_LDFLAGS="$out/iphonesimulator/libbasis_ui.a -framework ..." build` 仅构建 `BasisUI.app`（不构建、不挂载 `BasisUIHostTests.xctest`），将产品复制到 `$out/<AppName>.app`（或 `$out/BasisUI.app`）。
  3. 若传入 `--assets-dir <dir>`，将目录内全部资源保留相对路径复制到 `<App>.app/assets/`（`BasisUIHost.m` 已支持 `resRoot/assets/<relPath>` 解析 `asset://`，避免覆盖 `.app` 根目录二进制与 `Info.plist`），随后执行 `codesign --force --sign - "<App>.app"`（ad-hoc 零费用签名）并核验 `_moonbit_init == 1`、`Info.plist` 字段与资产文件存在。
  4. 在 `BasisUIHostViewController`（`platforms/ios_ui/BasisUIHost.m`）挂载成功并完成首帧 `tickInstance:` 后输出单行确定性诊断 `BASIS_UI_IOS_SMOKE mounted=1 views=<n> accepted_frames=<f> instance=<id>`（`fflush(stdout)`），并在任何 `asset://` 图像异步解码完成后输出 `BASIS_UI_IOS_ASSET_LOADED source=<src> width=<w> height=<h>`；当环境变量 `BASIS_SMOKE_TEST=1` 时，`scripts/build-ios-ui.sh --smoke-test` 通过 `SIMCTL_CHILD_BASIS_SMOKE_TEST=1 xcrun simctl launch --stdout="$out/smoke.stdout" --stderr="$out/smoke.stderr"` 安装启动 `.app`，轮询确认 `BASIS_UI_IOS_SMOKE mounted=1`、`views > 0`（及若传入 `--expect-asset <uri>` 则确认对应 `BASIS_UI_IOS_ASSET_LOADED` 与非零尺寸）、确认进程存活无崩溃，再 `xcrun simctl terminate` + `uninstall` 干净收尾。
- **理由**：实测实验 `evidence/d0/exp-e02-ios-standalone.txt` 证实 `-scheme BasisUI ... build` 12s 完成独立打包且 `NO_TEST_BUNDLE_ATTACHED=1`、`moonbit_init_count=1`、`simctl install/launch --stdout` 可直接采集应用 stdout 并验证活进程与零崩溃。
- **证据位置**：`evidence/d0/exp-e02-ios-standalone.txt`、`platforms/ios_ui/BasisUIHost.m:574-592`、`platforms/ios_ui/BasisUIHost.m:2840-2893`。
- **被否替代方案**：(a) 复用 `scripts/test-ios-ui.sh` 跑 `BasisUIHostTests`——依赖内置 Showcase `select_root(1..4)` 且强耦合测试 target，违反 `REQ-03`；(b) 把 `--assets-dir` 直接平铺拷进 `.app/` 根——可能覆盖 `Info.plist` 或可执行文件。
- **若错了的返工后果**：iOS 外部应用打包耦合测试目标或资产加载失败，需返工 `M-02`、`M-03`。

### D-03：`scripts/build-android-ui.sh` 外部资产打包与 API 35 外部 APK 烟测方案
- **结论**：
  1. 在 `platforms/android_ui/app/build.gradle` 读取可选 Gradle 属性 `basisAssetsDir`（`-PbasisAssetsDir=<abs_dir>`）：存在时将其追加到 `android.sourceSets.main.assets.srcDirs`（只读引用外部/临时目录，绝不向 `platforms/android_ui/app/src/main/assets/` 写文件，零 Git 污染）；同时支持可选 `-PbasisApplicationId=<id>`（如需独立安装不覆盖主包，默认保持 `lab.fluxion.basis.ui`）。
  2. 在 `scripts/build-android-ui.sh` 保持既有 `[build|test] [--custom-root <c-file>]` 100% 兼容，新增 `smoke` 模式与 `--assets-dir <dir>` / `--expect-asset <uri>` 参数：
     - `build` / `smoke` 传入 `--assets-dir <dir>` 时经 `-PbasisAssetsDir=...` 打包并校验 APK 内 `assets/<relpath>` 存在以及双 ABI（`arm64-v8a` / `x86_64`）`libbasis_ui.so` 通过 `check-ui-jni.py` 与 `moonbit_init == 1`；
     - `smoke` 模式在已连接 API 35 模拟器执行 `adb install -r`、`adb logcat` 采集 `BasisUI:I`、`adb shell am start -W -n <pkg>/lab.fluxion.basis.ui.BasisUIActivity`，校验 `BASIS_UI_ANDROID_SMOKE mounted=1 views=<n> instance=<id>`（`views > 0`）、若指定 `--expect-asset` 则校验 `BASIS_UI_ANDROID_ASSET_LOADED` 非零尺寸、校验进程存活零 FATAL 崩溃，最后 `adb shell am force-stop` 干净收尾。
  3. 在 `BasisUIActivity.java` `mountIfNeeded()` 完成首帧 `tickInstance` 后写入 `Log.i("BasisUI", "BASIS_UI_ANDROID_SMOKE mounted=1 views=... instance=...")`，在 `BasisUIHost.java` `asset://` 解码成功回调写入 `Log.i("BasisUI", "BASIS_UI_ANDROID_ASSET_LOADED source=... width=... height=...")`（仅 `Log.i` 轻日志，不影响既有 3 套黄金 logcat 块提取）。
- **理由**：Gradle `sourceSets.main.assets.srcDirs` 是官方零拷贝资产合并机制，零工作树污染；`BasisUI` logcat 通道已被 `build-android-ui.sh` 验证稳定可靠。
- **证据位置**：`platforms/android_ui/app/build.gradle:8-42`、`scripts/build-android-ui.sh:106-157`。
- **被否替代方案**：将外部资产直接复制进 `platforms/android_ui/app/src/main/assets/`——会污染 Git 工作树且并发/中途失败易遗留脏文件。
- **若错了的返工后果**：Android 外部资产缺失或污染工作树导致 `ci.sh` 与 API 35 烟测失败，需返工 `M-02`、`M-03`。

### D-04：Xcode 确定性编译标志、全宿主 `event_seq` 饱和保护、Android API 33 返回兼容与静态唤醒入口
- **结论**：
  1. `platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj` 在 Project Release（`E00000000000000000000003`）新增 `OTHER_CFLAGS = ("-fwrapv", "-fno-strict-aliasing", "-ffp-contract=off");`，与 C11 及 Android `CMakeLists.txt:24` 完全一致。
  2. 同类一次处理事件序列号递增：在 `platforms/ios_ui/BasisUIHost.m`（新增辅助函数/方法 `nextEventSeq`）、`platforms/shared/basis_ui_host.c`（`static int32_t next_event_seq(BasisUiHost *host)`）与 `platforms/android_ui/bridge_ui.c`（`static int32_t next_event_seq(AndroidUiHost *h)`）统一改为饱和递增（`int32_t seq = cur; if (cur < INT32_MAX) cur += 1; return seq;`），消除全部 37 处有符号 `++` 溢出风险，并在 C11 / iOS / Android 测试中验证 `INT32_MAX - 1 -> INT32_MAX -> INT32_MAX` 饱和行为。
  3. `platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java` 导入 `android.window.OnBackInvokedCallback`：在 `onCreate` 中 `SDK_INT >= 34` 保留 `OnBackAnimationCallback`，`else if (SDK_INT == 33)` 注册 `(OnBackInvokedCallback) () -> handleLegacyBackPressed()`；在 `syncPredictiveBackRegistration()` 与 `onDestroy()` 将判断阈值放宽为 `Build.VERSION.SDK_INT >= 33` 且类型检查改为 `instanceof OnBackInvokedCallback`，提取纯逻辑可测方法供 JVM 单测覆盖 API 30/33/34/35 全分支。
  4. 在 `UiNative.java` 新增 `static native int nativeRequestFrameForInstance(int instance);` 与 `public static int requestFrameForInstance(int instance)`，在 `BasisUIHost.java` 新增 `public static int requestFrameForInstance(int instance)` 委托调用（保留既有实例方法 `requestFrame(int)` 与 `nativeRequestFrame(int)` 100% 兼容）；在 `platforms/android_ui/bridge_ui.c` 实现 `Java_lab_fluxion_basis_ui_UiNative_nativeRequestFrameForInstance(JNIEnv *, jclass, jint)`；升级 `scripts/check-ui-jni.py` 支持解析 `static native`（生成 `(JNIEnv *, jclass, ...)` 原型）并将 `nativeRequestFrameForInstance` 纳入 `expected_native` 白名单（41 -> 42 个 JNI 导出方法）。
- **理由**：直接闭合 Q-03 第 2 项全部宿主加固项，并通过同类一次处理消除 C11/iOS/Android 三端 `event_seq` 溢出漂移。
- **证据位置**：`platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj:23-41`、`platforms/ios_ui/BasisUIHost.m:1622-1935`、`platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java:111-233,507-524`、`platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/UiNative.java:22`、`scripts/check-ui-jni.py:55-133`。
- **被否替代方案**：将既有实例方法 `nativeRequestFrame` 直接改为 `static`——虽可减少 1 个 JNI 导出，但会破坏已存在的 `host.nativeRequestFrame` 调用与签名历史；保留旧实例方法并新增清晰命名的静态方法 `requestFrameForInstance(int)` 既向后兼容又 100% 满足 Q-03 方法名要求。
- **若错了的返工后果**：`check-ui-jni.py` 或 Android API 35 编译/单测失败，返工局限于 `M-01`。

### D-05：仓库外综合多包业务端到端 CI 门禁（`scripts/test-external-app.sh`）与仓外 `TMPDIR` 强制解析
- **结论**：新增 `scripts/test-external-app.sh` 并从 `scripts/test-ui-native.sh` 末尾调用（覆盖本地 `ci.sh` 与远端 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35 三平台）。严禁修改范围外的 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`；仅在范围边界内做两处协同防线：
  1. 在 `scripts/test-ui-native.sh` 覆写 `TMPDIR` 前，若调用方原 `TMPDIR` 非空且不在 `$PWD` 仓内，则保留导出至 `BASIS_EXTERNAL_TMPDIR`；
  2. `scripts/test-external-app.sh` 显式用 Python `Path.resolve()` 解析仓外根目录：若 `BASIS_EXTERNAL_TMPDIR` 非空且与 `$BASIS_ROOT` 存在父子包含重叠则直接报错退出（非零）；否则按序检查 `$TMPDIR`、`$RUNNER_TEMP`（GitHub Actions 仓外临时目录）及系统 `/tmp`，选取首个非空且严格位于 `$BASIS_ROOT` 之外（无父子包含重叠）的目录，并在创建临时目录后以 `Path.relative_to()` 硬断言外部工程真实路径严格不在 `$BASIS_ROOT` 子树内且不覆盖 `$BASIS_ROOT` 祖先目录。
  脚本在该仓外目录中生成真实多包工程 `acme/field_notes`：
  - `moon.mod`（只读依赖 `fluxionlab/basis@0.1.0`、`fluxionlab/delta@0.1.0`、`fluxionlab/layout@0.1.0`、`fluxionlab/locus@0.1.0`）
  - 子包 1 `src/models/`（业务状态服务：`Atom` 计数器、密码/登录表单状态、导航与抽屉控制状态、画布标记坐标与异步 `wake` 请求状态）
  - 子包 2 `src/pages/`（综合 UI 蓝图，0 非注释 `ignore(`：粗体标题 `font_weight(Bold)`、`secure(true)` 密码输入框与 `on_submit`、`asset://icons/badge.png` 真实 PNG 图标、可触控 `@ui.canvas`、`navigation_stack` + `bottom_sheet` 及异步 `ctx.request_frame()` 刷新触发）
  - 外部资产目录 `$EXT_DIR/assets/icons/badge.png`（由 Python 生成有效非空 PNG 图标，不写入 `basis` 仓库）
  - 依次执行：① `scripts/build-ui-root.sh --external-mod`（验证只读外部目录 `chmod -R a-w` 下 `moon build --target native --release --deny-warn`、`check-ui-abi.py`、`moonbit_init=1`）；② C11 `basis_ui_roundtrip --verify-default-root` 交互与 `clean=1`；③ macOS 上运行 `scripts/build-ios-ui.sh --custom-root ... --assets-dir ... --bundle-id lab.fluxion.external.fieldnotes --app-name FieldNotes --expect-asset asset://icons/badge.png --smoke-test`；④ `BASIS_ANDROID=required` 时运行 `scripts/build-android-ui.sh smoke --custom-root ... --assets-dir ... --expect-asset asset://icons/badge.png`。
- **理由**：单脚本统一覆盖三平台 CI，避免 `.github/workflows/ci.yml` 逻辑分裂；强制仓外路径解析与防重叠硬断言经最小实验（`evidence/d1/exp-d1-b01-tmpdir.txt`）证实：即使在 `TMPDIR="$PWD/_build/hosts/ui_native/tmp"` 污染下仍稳定落于 `/private/tmp/basis-ext-e2e.*`，显式传入仓内目录时立即非零拒止。
- **证据位置**：`scripts/ci.sh:15`、`scripts/test-native-hosts.sh:7`、`scripts/test-ui-native.sh:17,105-118`、`.github/workflows/ci.yml:60-92`、`evidence/d1/exp-d1-b01-tmpdir.txt`。
- **被否替代方案**：把示例工程永久提交进 `basis/examples/`——无法证明「完全位于 `basis` 仓库目录之外」且会增加仓库维护面。
- **若错了的返工后果**：若仅放仓库内则不满足 `REQ-07`「在 `$TMPDIR`（完全位于 `basis` 仓库外）动态创建」硬要求，会被验收者退回。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与归属里程碑 | 状态 |
|---|---|---|---|---|
| R-01 | MoonBit `1.0.0-rc2` 对只读外部 `moon.mod` + 薄 `foreign_library` 包装包的 `#export_name` 与 `stub.c` 链接行为 | D-01 | 立项期以最小实验 `exp-e01-external-mod.txt` + `exp-e01c-readonly-wrapper.txt`（含负向 DCE 对照与 `chmod a-w` 只读正向验证）证实；**已退休** | 已退休（d0） |
| R-02 | `scripts/build-ui-root.sh --external-mod` 处理多子包（含 `@locus`/`@delta`/`@layout`/`@ui`）以及保留 `--custom` 向后兼容的边界行为 | D-01 | 在 `M-01` 实测 `--external-mod` 与 `--custom` 双路径均通过 `check-ui-abi.py` 与 C11 `basis_ui_roundtrip` | 已退休（c1） |
| R-03 | Android API 33 `OnBackInvokedCallback` 兼容、静态 `requestFrameForInstance(int)`（42 个 JNI 方法）在远端 `ubuntu-24.04` API 35 模拟器真库加载与仪器测试中零回归 | D-04 | 在 `M-01` 推送检查点并开启草稿 PR，已在最终合并提交 `84b4e62`（`run 50154725412` `job 154682666333`）实测全绿：`UI JNI verified: methods=42 callbacks=5`、`unit_tests=8`（含 `androidBackDispatchAndRegistrationCoversApi30Through35`）、`android_tests=33`（含 `staticRequestFrameForInstanceWakesAndRejectsInvalid`）、`golden_reconciled=3`；**已退休** | 已退休（c7） |
| R-04 | `scripts/build-ios-ui.sh --assets-dir ... --smoke-test` 在本机与 `macos-latest` CI Simulator 上 ad-hoc 重签、安装启动、`asset://` 异步解码与 stdout 诊断采集的稳定性 | D-02 | 在 `M-02` 本机 Simulator 实测连续运行通过；在 `M-04` 经 `macos-latest` CI 确认；若 `simctl launch --stdout` 在 `macos-latest` 有缓冲延迟，使用 `fflush(stdout)` + 文件轮询（上限 30s）保证确定性 | 已退休（c3） |
| R-05 | `scripts/build-android-ui.sh --assets-dir` 与 `smoke` 模式在 `ubuntu-24.04` API 35 模拟器上安装启动外部多包 APK、验证 `asset://` PNG 解码与日志捕获无超时的稳定性 | D-03、D-05 | 在 `M-03` 接入 CI 并在 `M-04`（或 `M-03` 草稿 PR 推送）于 `ubuntu-24.04` API 35 模拟器实测全绿（`run 50148576611` `job 154639778327` 实测 `BASIS_UI_ANDROID_SMOKE_OK pkg=lab.fluxion.external.fieldnotes ... assets=asset://icons/badge.png(24x24) alive=1`）；**已退休** | 已退休（c6） |
| R-06 | 本机全量 `bash scripts/ci.sh`（尤其嵌套 `test-host-failures.sh` 连续跑 Phase 1 XCUITest）与远端三平台 CI 矩阵的稳定性及无冲突合入 `main` | D-05 | 在 `M-04` 完成无冲突合并 `origin/main`（`88c846e`）、远端三平台 `run 50154725412`（`ubuntu-latest` / `ubuntu-24.04` API 35 / `macos-latest` 全量 `bash scripts/ci.sh`）100% 全绿及 `origin/main` 干净克隆终验；本机 iOS 27.2 Simulator 上 Phase 1 锁定用例 `WindowGestureTests/testInertialScroll` 3 分钟超时已在未改动基线 `2cff934` 独立复现并按概念 8 登记为范围外既有基线项；**已退休** | 已退休（c7） |

## 5. 验收契约（A 类）

### K-1：核心目标 1（外部独立多包业务根注册与可链接原生构建）
- **适用条件、应有结果与结束依据**：任何符合 `moon.mod` 规范、位于 `basis` 仓库外且以只读方式依赖 `fluxionlab/basis` 的多包业务工程（含 `>= 2` 子包），经公开 `@ui_native.register_app_root` + 薄 `foreign_library` 构建后产出合法原生归档（`moonbit_init=1`、全量 `basis_ui_*` 导出与 `#borrow` 正确），且既有单文件 `--custom` 兼容不退化；全部下述命令零警告退出 0 即结束。
- **人口的权威来源**：`src/ui_native/entry.mbt` 全部 `#export_name`/`extern "C"` 声明、`src/ui_native/pkg.generated.mbti`、仓外 `$TMPDIR` 多包业务工程与既有 `docs/ui-v2/custom_root_template.mbt`。
- **信任基**：MoonBit `1.0.0-rc2+ca74ebe6d` 工具链、Clang C11 编译器、仓库既有 `scripts/check-ui-abi.py` 与 `platforms/shared/basis_ui_roundtrip.c`。
- **未知即失败**：`check-ui-abi.py` 对任何缺失、重复或未登记符号退出非零；`basis_ui_roundtrip --verify-default-root` 对任何未匹配标签或非零残留退出非零。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向（只读仓外多包薄转发构建 + 单文件 `--custom` 回归）与负向对照（无转发 `#export_name` 时 `nm`/`check-ui-abi.py` 必拒，已在 `evidence/d0/exp-e01-external-mod.txt` 实测）。
- **命令清单与预期结果**：
  1. `moon test --target native ./src/ui_native -v` -> 全部通过（含 `register_app_root` 测试）。
  2. `bash scripts/build-ui-root.sh --custom docs/ui-v2/custom_root_template.mbt custom_orders_root` + `_build/hosts/ui_custom/basis_ui_roundtrip --verify-default-root --expect-button "Add Order" --expect-label "Order Summary" --expect-before "Orders: 0" --expect-after "Orders: 1"` -> `moonbit_init=1`、`clean=1`。
  3. macOS 下执行 `bash scripts/test-ios-ui.sh --custom-root _build/hosts/ui_custom/ui_native.c --expect-button "Add Order" --expect-label "Order Summary" --expect-before "Orders: 0" --expect-after "Orders: 1"` -> `BASIS_UI_IOS_CUSTOM_ROOT ... reconnect=1 label_matched=1 clean=1` 且 `iOS UI custom root verification passed: sdks=2 moonbit_init=1 tests=1 failed=0 unknown=0`（覆盖 `REQ-02` 单文件快捷模式在 iOS 宿主的完整向后兼容）。
  4. `bash scripts/build-ui-root.sh --external-mod <tmp_ext_dir> --entry-pkg <pkg> --entry-fn <fn>` + `python3 scripts/check-ui-abi.py <out>` + `<out>/basis_ui_roundtrip --verify-default-root ...` -> `moonbit_init=1 exports=10 callbacks=7 failed=0 unknown=0`、`clean=1`。
- **立项真实切片运行与单位成本**（`evidence/d0/exp-e01-external-mod.txt`、`exp-e01c-readonly-wrapper.txt`、`exp-e03-baseline-slice.txt`、`evidence/d1/exp-d1-b02-ios-custom-root.txt`）：
  - 切片通过/失败/未知：4/4 切片通过（负向 DCE 对照按预期缺 9 符号；只读仓外包装构建通过 `11s`；既有 `--custom` C11 回归通过 `10s`；既有 `test-ios-ui.sh --custom-root` iOS 双 SDK + `BasisUICustomRootTests` 回归通过 `26s`），失败 `0`，未知 `0`。
  - 实测单位成本：单次外部多包 native 构建 + ABI + C11 验证约 `10–11s`；`test-ios-ui.sh --custom-root` 双 SDK + Simulator 实测约 `26s`。

### K-2：核心目标 2（独立 iOS/Android 打包脚本、资源链路与双端宿主加固）
- **适用条件、应有结果与结束依据**：独立外部多包产物与外部 `--assets-dir` 分别打入 iOS Simulator `.app` 与 Android 双 ABI `.apk`，两宿主无内置 Showcase 依赖即可真实安装启动、加载 `asset://` 资产且零崩溃；Xcode 编译标志、全宿主 `event_seq` 饱和、Android API 33 返回与静态 `requestFrameForInstance(int)` 全部有实测断言；全部命令通过即结束。
- **人口的权威来源**：`platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj`、`platforms/ios_ui/BasisUIHost.m`、`platforms/shared/basis_ui_host.c`、`platforms/android_ui/bridge_ui.c`、`platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/{BasisUIActivity,BasisUIHost,UiNative}.java`、`scripts/{build-ios-ui.sh,build-android-ui.sh,check-ui-jni.py}`。
- **信任基**：Xcode / `xcrun simctl`、Clang、Gradle 8.9 / Android NDK 27.2 / API 35 模拟器、`scripts/check-ui-jni.py`。
- **未知即失败**：`check-ui-jni.py` 未知 JNI 方法/回调即失败；`build-ios-ui.sh` / `build-android-ui.sh` 缺少 `_moonbit_init == 1`、缺失资产、未捕获 `mounted=1` 或进程崩溃即失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向（外部资产独立 `.app` / `.apk` 构建与烟测、全量 iOS/Android 宿主测试）与负向校验（缺少预期资产或非法路径时脚本返回非零；`check-ui-jni.py` 校验精确符号集合）。
- **命令清单与预期结果**：
  1. `bash scripts/build-ios-ui.sh --custom-root <c-file> --assets-dir <dir> --bundle-id <id> --app-name <name> --expect-asset <uri> --smoke-test` -> 产出独立 `.app`（无 `BasisUIHostTests.xctest`、`_moonbit_init=1`、资产存在）、`BASIS_UI_IOS_SMOKE mounted=1`、`BASIS_UI_IOS_ASSET_LOADED` 与零崩溃退出。
  2. `bash scripts/test-ios-ui.sh` -> 全量 `BasisUIHostTests`（含序列号饱和测试与 `-fwrapv -fno-strict-aliasing` 编译）全绿、3 套黄金 `exact_match=1`、200 轮长稳 `weak_remaining=0 clean=1`。
  3. 本地 `python3 scripts/check-ui-jni.py` + 严格 Clang 编译 `platforms/android_ui/bridge_ui.c` + `python3 scripts/check-ui-jni.py nm ...` -> `methods=42 callbacks=5 failed=0 unknown=0`。
  4. 远端 `ubuntu-24.04` API 35：`bash scripts/build-android-ui.sh test`（含 API 33 返回单测、静态 `requestFrameForInstance` 与序列号饱和测试）及 `bash scripts/build-android-ui.sh smoke --custom-root <c-file> --assets-dir <dir> --expect-asset <uri>` -> 双 ABI `.so` 校验通过、APK 含资产、模拟器安装启动 `BASIS_UI_ANDROID_SMOKE mounted=1` + `BASIS_UI_ANDROID_ASSET_LOADED` + 零崩溃。
- **立项真实切片运行与单位成本**（`evidence/d0/exp-e02-ios-standalone.txt`、`exp-e03-baseline-slice.txt`）：
  - 切片通过/失败/未知：2/2 切片通过（独立 iOS `BasisUI.app` 打包 + `simctl install/launch` 烟测 `12s`；Android JNI Clang + 符号门禁 `<1s`），失败 `0`，未知 `0`。
  - 实测单位成本：独立 iOS `.app` 构建 + 烟测约 `12–20s`；完整 `scripts/test-ios-ui.sh` 约 `3–5 min`（取前序任务 Q-02 实测均值）。

### K-3：核心目标 3（仓库外多包综合业务 CI 端到端门禁、文档同步与三平台全绿合入 `main`）
- **适用条件、应有结果与结束依据**：仓库外 `$TMPDIR` 综合多包业务工程在三平台 CI 端到端打包运行全绿，文档准确同步，Phase 1 与 `.deps/*` 零污染，经 PR 全绿合入 `origin/main` 并由验收者在 `origin/main` 干净克隆终验通过即结束。
- **人口的权威来源**：全仓 `src/**`（三后端）、`README.mbt.md`（及 `src/README.mbt.md`）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md`、Phase 1 锁定文件全集、`.deps/{delta,layout,locus}` 及 GitHub Actions 三平台矩阵。
- **信任基**：仓库既有 `scripts/ci.sh`（7/7 阶段）、`scripts/check-ui-facade.py`（含 17 项负向变异自测）、GitHub Actions 托管三平台 runner。
- **未知即失败**：任何门禁警告、`.mbti` 漂移、facade 未知导出/非注释 `ignore(`、Phase 1 锁定文件改动、`.deps/*` 污染或任一远端作业非 `SUCCESS` 即失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`scripts/check-ui-facade.py --self-test-mutations`（17 项负向变异全拒）+ `scripts/test-host-failures.sh`（故障注入传播校验）+ 三平台真实端到端执行。
- **命令清单与预期结果**：
  1. `bash scripts/test-external-app.sh` -> 在 `$TMPDIR`（仓外）动态生成多包工程并完成 C11 + macOS iOS `.app` `--smoke-test`（+ `BASIS_ANDROID=required` 时 Android API 35 `smoke`）全部通过。
  2. `bash scripts/ci.sh` -> 7/7 阶段零警告全绿（`==> All basis CI gates passed.`），且 `git diff --name-only <base>...HEAD` 中 Phase 1 锁定文件改动数为 `0`、`.deps/*` 改动数为 `0`。
  3. `gh pr checks external-app-packaging-and-ios-build --watch` -> `check (ubuntu-latest)`、`check (macos-latest)`、`check (ubuntu-24.04, true)` 三作业全绿后 `gh pr merge external-app-packaging-and-ios-build --merge`（不传 `--delete-branch`）。
  4. 验收者在 `origin/main` 干净克隆上复验 `bash scripts/ci.sh` / 全量门禁与远端三平台日志核验全通。
- **立项真实切片运行与单位成本**（`evidence/d0/exp-e03-baseline-slice.txt` 及 Q-02 `docs/native-image-typography-and-forms/retro.md` 实测值）：
  - 切片通过/失败/未知：基线 `check-ui-facade.py` + `--self-test-mutations`（17/17 负向变异全拒，`<1s`）通过。
  - 实测单位成本：本机完整 `bash scripts/ci.sh` 约 `10–18 min`；远端三平台 GitHub Actions 并行等待约 `20–45 min`（偶发 `macos-latest` 排队可达 `60–90 min`，参考 Q-02 实测）。

## 6. 圈计划

进度量统一采用 `remaining-gates(down)`，对应 14 项可二元判定门禁（`G-01..G-14`，初值 `14`）：
- `G-01`：`src/ui_native/` 公开 `@ui_native.register_app_root`（兼容 `set_root`），`.mbti` 零漂移，`check-ui-facade.py`（+ 变异自测）全绿
- `G-02`：`scripts/build-ui-root.sh --external-mod` 只读构建仓外多包 `moon.mod` 通过 `check-ui-abi.py` 与 C11 `basis_ui_roundtrip --verify-default-root`，且 `--custom` C11 与 macOS `scripts/test-ios-ui.sh --custom-root` 向后兼容回归全绿
- `G-03`：`project.pbxproj` 补齐 `-fwrapv -fno-strict-aliasing`，iOS / C11 / Android C 桥接 `event_seq` 饱和保护落地并有测试覆盖
- `G-04`：`BasisUIActivity.java` 补齐 Android 13（`SDK_INT == 33`）`OnBackInvokedCallback` 注册/反注册及单测
- `G-05`：`UiNative`/`BasisUIHost`/`bridge_ui.c`/`check-ui-jni.py` 补齐静态 `requestFrameForInstance(int)` 并通过严格 Clang 与 JNI 符号校验（42 方法）
- `G-06`：`scripts/build-ios-ui.sh` 构建独立 Simulator `.app`（支持 `--custom-root`、`--assets-dir`、可选 Bundle ID/应用名，无 `BasisUIHostTests`，`_moonbit_init=1`，含资产）
- `G-07`：`scripts/build-ios-ui.sh --smoke-test` 在本机 Simulator 安装启动、校验首屏挂载、`asset://` 加载与零崩溃退出
- `G-08`：`scripts/build-android-ui.sh` 支持 `--assets-dir` 资产打入 APK 与 API 35 `smoke` 模式，保持 `build`/`test` 兼容且零工作树污染
- `G-09`：`scripts/test-external-app.sh` 在 `$TMPDIR`（仓外）构建综合多包业务工程并接入 `scripts/test-ui-native.sh`，本地通过 C11 + iOS `.app` `--smoke-test`
- `G-10`：`README.mbt.md`（同步 `src/README.mbt.md` 与三后端 doctest）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 更新完成
- `G-11`：本机 7/7 `bash scripts/ci.sh` 全绿零警告，Phase 1 锁定文件与 `.deps/*` 零改动
- `G-12`：远端 `ubuntu-24.04` Android API 35 CI 全绿（含单元/仪器测试 + API 33/静态唤醒 + 外部多包 APK 打包与安装启动烟测）
- `G-13`：远端 `ubuntu-latest` 与 `macos-latest` CI 全绿（含外部多包 C11 与 iOS `.app` `--smoke-test`）
- `G-14`：PR `--merge` 合入 `origin/main`（保留分支），验收者在 `origin/main` 干净克隆终验通过

### M-01（竖切主干）：公开注册 API、仓外多包桥接构建与双端宿主底层加固 [状态：已完成]
- **可观察结果**：外部只读多包 `moon.mod` 工程可一键构建出通过 `check-ui-abi.py` 与 C11 验证器的原生产物；Xcode 确定性标志与三端 `event_seq` 饱和、Android API 33 返回兼容与静态 `requestFrameForInstance(int)` 全部落地；分支推送并开启草稿 PR 启动远端 API 35 早期验证。
- **覆盖要求**：`REQ-01`、`REQ-02`、`REQ-05`、`REQ-06`（闭合 `G-01..G-05`，`14 -> 9`）。
- **前置里程碑**：无。
- **验收命令**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`
  - `moon test --target native ./src/ui_native -v`
  - `bash scripts/build-ui-root.sh --custom docs/ui-v2/custom_root_template.mbt custom_orders_root` + C11 验证 + macOS `bash scripts/test-ios-ui.sh --custom-root _build/hosts/ui_custom/ui_native.c --expect-button "Add Order" --expect-label "Order Summary" --expect-before "Orders: 0" --expect-after "Orders: 1"`
  - `bash scripts/build-ui-root.sh --external-mod <tmp_ext> --entry-pkg ... --entry-fn ...` + `check-ui-abi.py` + C11 验证
  - `bash scripts/test-ui-native.sh`（覆盖 C11 Release/ASan、Android JNI Clang + `check-ui-jni.py` 42 方法、本机 iOS Simulator 全量 `BasisUIHostTests`）
- **退休风险**：`R-02`（同步在草稿 PR 推动 `R-03` 早期验证）。
- **进度量**：`remaining-gates(down)`（预期 `14 -> 9`）。
- **估算圈数及依据**：`1` 圈（参考 Q-02 `M-01`/`M-02` 实测单步主动墙钟 `16–35 min` + 增量干净克隆验收 `6 min`）。
- **量反映不了的完成条件**：草稿 PR 已创建（`gh pr create --draft --base main --head external-app-packaging-and-ios-build --fill`），Phase 1 锁定文件零改动。
- **初始步划分**：
  - `M-01-S1`：实现 `@ui_native.register_app_root`、`scripts/build-ui-root.sh --external-mod`、Xcode `-fwrapv -fno-strict-aliasing` 与三端 `event_seq` 饱和保护、Android API 33 `OnBackInvokedCallback` 与 `requestFrameForInstance(int)`（含测试与 `check-ui-jni.py`），跑通本地验证并推送分支开草稿 PR，标 `M-01` `待审`。

### M-02：独立 iOS 应用构建与烟测脚本 + Android 外部资产打包与烟测增强 [状态：已完成]
- **可观察结果**：`scripts/build-ios-ui.sh` 可独立构建带自定义 `--assets-dir` 与 Bundle ID/应用名的 Simulator `.app` 并在本机 Simulator 完成安装启动首屏挂载、资产解码与零崩溃烟测；`scripts/build-android-ui.sh` 支持 `--assets-dir` 与 `smoke` 模式且不污染 Git 工作树。
- **覆盖要求**：`REQ-03`、`REQ-04`（闭合 `G-06..G-08`，`9 -> 6`）。
- **前置里程碑**：`M-01`。
- **验收命令**：
  - `bash scripts/build-ios-ui.sh --custom-root ... --assets-dir ... --bundle-id lab.fluxion.test.standalone --app-name StandaloneDemo --expect-asset asset://icon.png --smoke-test`
  - `bash -n scripts/build-ios-ui.sh scripts/build-android-ui.sh` 及 `scripts/build-android-ui.sh` 参数校验/负向路径自测
  - `bash scripts/test-ui-native.sh`（确认 iOS `BasisUIHostTests` 与 C11/JNI 零退化）
- **退休风险**：`R-04`。
- **进度量**：`remaining-gates(down)`（预期 `9 -> 6`）。
- **估算圈数及依据**：`1` 圈（参考 E-02b 实测 12s + 脚本/诊断开发约 `25 min` + 验收 `8 min`）。
- **量反映不了的完成条件**：iOS `.app` 产物不含 `BasisUIHostTests.xctest`；`platforms/android_ui/app/src/main/assets/` 无任何新增外部临时文件。
- **初始步划分**：
  - `M-02-S1`：实现 `scripts/build-ios-ui.sh`（含 `BasisUIHostViewController` 烟测诊断日志）、增强 `scripts/build-android-ui.sh` + `platforms/android_ui/app/build.gradle` + `BasisUIActivity`/`BasisUIHost` 烟测日志，完成本机 Simulator 实测与回归验证并推送草稿 PR，标 `M-02` `待审`。

### M-03：仓库外多包综合业务端到端 CI 门禁与开发者文档 [状态：已完成]
- **可观察结果**：`scripts/test-external-app.sh` 在 `$TMPDIR`（仓外）动态生成综合多包业务工程并接入 `scripts/test-ui-native.sh`，本地跑通 C11 + macOS iOS `.app` `--smoke-test`；`README.mbt.md`（同步 `src/README.mbt.md`）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 完整更新且三后端 doctest 零警告全绿。
- **覆盖要求**：`REQ-07`、`REQ-08`、`REQ-09`（闭合 `G-09..G-10`，`6 -> 4`）。
- **前置里程碑**：`M-02`。
- **验收命令**：
  - `bash scripts/test-external-app.sh`
  - `for target in native js wasm-gc; do moon test --target "$target" ./src -v || exit 1; done`
  - `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`
  - `bash scripts/test-ui-native.sh`
- **退休风险**：`R-05`（推送草稿 PR 验证远端 `ubuntu-24.04` API 35 外部 APK 打包与烟测）。
- **进度量**：`remaining-gates(down)`（预期 `6 -> 4`）。
- **估算圈数及依据**：`1` 圈（开发与验证约 `30 min` + 验收 `8 min`）。
- **量反映不了的完成条件**：综合多包业务工程严格在 `$BASIS_ROOT` 之外的真实仓外目录生成（经 `TMPDIR="$PWD/_build/hosts/ui_native/tmp"` 污染场景及负向仓内目录拒止验证）且包含 `>= 2` 业务子包并同时演练粗体标题、`secure` 密码框、`asset://` PNG、触控 `@ui.canvas`、`NavStack`+`BottomSheet`、异步 `wake` 刷新；`src/README.mbt.md -ef README.mbt.md` 成立。
- **初始步划分**：
  - `M-03-S1`：实现 `scripts/test-external-app.sh` 并接入 `scripts/test-ui-native.sh`（及检查 `.github/workflows/ci.yml`），更新 `README.mbt.md`、`docs/mobile-architecture-overview.md` 与 `docs/ui-v2/run.md`，跑通本地全量外部端到端验证与三后端 README doctest 并推送草稿 PR，标 `M-03` `待审`。

### M-04：全仓 7/7 CI、远端三平台全绿与 PR 合入 `main` [状态：已完成]
- **可观察结果**：分支合并最新 `origin/main` 后本机 7/7 `bash scripts/ci.sh` 全绿零警告；PR 转正并经 GitHub Actions `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35（含外部多包 APK 打包与安装启动烟测）三作业全绿后以 `--merge` 合入 `origin/main`（保留分支）；验收者在 `origin/main` 干净克隆上完成终验。
- **覆盖要求**：`REQ-09`、`REQ-10`（闭合 `G-11..G-14`，`4 -> 0`）。
- **前置里程碑**：`M-03`。
- **验收命令**：
  - `git fetch origin && git merge --no-edit origin/main`
  - `bash scripts/ci.sh`
  - `gh pr checks external-app-packaging-and-ios-build --watch`（三平台全绿）
  - `gh pr merge external-app-packaging-and-ios-build --merge`（不传 `--delete-branch`）
  - 验收者在 `origin/main` 干净克隆上复验全量门禁、Phase 1 零改动、`.deps/*` 零污染及远端三平台日志证据。
- **退休风险**：`R-03`、`R-05`、`R-06`。
- **进度量**：`remaining-gates(down)`（预期 `4 -> 0`）。
- **估算圈数及依据**：`1` 圈（参考 Q-02 `M-04` 实测：本地主动投入 `~20 min` + 远端三平台 CI 等待 `25–60 min` + 验收者干净克隆终验 `15–22 min`）。
- **量反映不了的完成条件**：`git merge-base --is-ancestor external-app-packaging-and-ios-build origin/main` 返回 `0`，远端与本地分支均未删除；三套既有黄金轨迹四端 `exact_match=1`。
- **初始步划分**：
  - `M-04-S1`：合入最新 `origin/main`、运行本机 7/7 `bash scripts/ci.sh`、推送并转正 PR、等待三平台 CI 全绿（如远端 API 35 暴露缺陷则本步修复重跑至全绿）、执行 `gh pr merge --merge` 合入 `main`，标 `M-04` `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C`**：`6` 圈（4 个里程碑正常需 4 圈，预留 2 圈缓冲覆盖远端 API 35 模拟器或 macOS CI 首次联动可能暴露的局部问题）。
  - **单位成本依据**（取本项目上一个任务 Q-02 `docs/native-image-typography-and-forms/retro.md` 终态实测值 + 本任务 `d0` 切片实测值）：
    - 单步工作者主动墙钟：约 `20–35 min`（不含远端 CI 等待）；
    - 增量干净克隆验收者墙钟：约 `6–10 min`；终验干净克隆约 `15–22 min`；
    - 独立评审（首次立项）：约 `5 min`；历史复评频率 `0/4`；
    - 外部多包原生编译 + ABI + C11 验证切片：`10–11s`；独立 iOS `.app` 打包 + Simulator 烟测切片：`12s`。
  - **下一次核对点**：`M-01`（`c1`）验收结束后核对实际圈耗与草稿 PR 远端 API 35 反馈。
- **用户硬预算（单独列明，不随估算上调）**：
  - **付费验证上限**：`0 美元`（来源：队列文档 `docs/basis-v3/basis-v3.md`「各项共同约定」；已用量：`0 美元`）。
  - **圈数/时间硬上限**：未规定硬上限（遵循 `C = 6` 作为进度参照）。
