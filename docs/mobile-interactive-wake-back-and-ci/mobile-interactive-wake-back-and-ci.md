```text
status: 已完成
design-round: 2/3
cycle: 4/5
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: remaining-gates(down): 15, 10, 8, 6, 0
reentries: 0
next-step: 无（已完成）
```

# 设计文档：移动端实时交互刷帧、异步唤醒、Android 宿主生命周期与 CI 竞态修复

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md` 的 `Q-01`（`mobile-interactive-wake-back-and-ci`）。
- **起始 Git 基线**：分支 `mobile-interactive-wake-back-and-ci`，提交 `0673b88`，工作树干净（仅新增本任务文档目录）。
- **只读上游基线**：`.deps/delta` @ `7a803b7`，`.deps/layout` @ `7467dbd`，`.deps/locus` @ `86bb2d8`（均指向本地只读检出目录）。
- **执行环境与工具链**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`，`node v26.13.0`，`gh` 已认证可用，macOS 本机已启动 iOS Simulator `iPhone 18 Pro`（UDID `72082763-F9D0-4597-9569-6E702C6D3097`）。
  - 本机未安装 Android SDK / NDK / JDK（`ANDROID_HOME=unset`，`NO_JAVAC`）；Android 真机编译与 API 35 模拟器仪器测试由 GitHub Actions `ubuntu-24.04` 作业（`BASIS_ANDROID=required bash scripts/ci.sh`）执行。
- **立项基线实测结果**（证据见 `docs/mobile-interactive-wake-back-and-ci/evidence/d0/baseline.txt` 与 `docs/mobile-interactive-wake-back-and-ci/evidence/d1/experiments.txt`）：
  - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`（`<1s`）。
  - `moon test --no-parallelize --target native ./src/ui ./src/ui_native`：44/44 通过，耗时 `3s`。
  - `bash scripts/test-ui-native.sh --c11-only`：Release + ASan/UBSan + 三套黄金轨迹（`exact_match=1`）+ 200 轮 RSS 稳态压测全部通过，耗时 `13s`；ABI 统计 `moonbit_init=1 exports=10 callbacks=5`。
  - `bash scripts/test-ios-ui.sh _build/hosts/ui_native/ui_native.c`：`sdks=2 moonbit_init=1 tests=23 golden_reconciled=3 failed=0 unknown=0`，耗时 `60s`。
  - Android C11/JNI 严格编译与 `scripts/check-ui-jni.py`：`methods=37 callbacks=4 failed=0 unknown=0`（`<1s`）。
  - `R-02` 并发原型实测（macOS 严格 C11 + `-pthread` 及 iOS `iphoneos`/`iphonesimulator` SDK `-Werror`）：`R02_WAKE_PROTO wakes=400 after_unreg=0`，双 iOS SDK 编译 `OK`。
  - `R-03` 控制器全集：`src/ui/pkg.generated.mbti` 仅含 `BottomSheetController`、`CanvasController`、`NavController` 三类控制器；`physical_equal` 在 `src/app/` 广泛使用。
  - `WindowGestureTests.m` 基线方法选择器集合：严格为 `testChartGestures`、`testArticleEdge`、`testInertialScroll`、`testButton` 共 4 项。
  - `scripts/ensure-deps.sh` 负向基线实测：当 `.deps/delta` 为指向 `*/_build/delta` 的有效符号链接时，现行脚本直接早退并保留陈旧软链。

## 2. 目标与完成定义

| 核心目标 / 要求 | 承重关系 | 确立方式 |
|---|---|---|
| 核心目标 1（CI 竞态与 `.deps` 自愈） | — | 契约 `K-01`（门禁 `G-01`–`G-03`） |
| 核心目标 2（画布触控自动刷帧、线程安全 `wake`、控制器零泄漏） | — | 契约 `K-02`（门禁 `G-04`–`G-08`、`G-10`） |
| 核心目标 3（Android 返回/Edge-to-Edge/`BottomSheet`/热重连与合入 `main`） | — | 契约 `K-03`（门禁 `G-09`、`G-11`–`G-15`） |
| `REQ-01` | 承重：核心目标 1 | `G-01`：`scripts/test-moon.sh` 保留顶格 `--outline` 并改为 `--no-parallelize`；`scripts/test-host-failures.sh` 全绿 |
| `REQ-02` | 承重：核心目标 1 | `G-02`：`platforms/ios/WindowGestureTests.m` 仅改方法体、4 个 `test*` 选择器集合零变化；Phase 1 `test-ios.sh` `article`（`testArticleEdge`）与 `3`（`editor replay`，`testInertialScroll`）全绿 |
| `REQ-03` | 承重：核心目标 1 | `G-03`：`scripts/ensure-deps.sh` 检测 `-L` 且目标含 `/_build/` 自动重链，真实目录不动；正负对照脚本通过 |
| `REQ-04` | 承重：核心目标 2 | `G-06`（iOS）、`G-08`（Android 本地编译/JNI）、`G-10`（Android API 35 CI）：双端 `dispatchCanvasPointer` 接入自动刷新，无手动 `tickInstance` 真触控测试通过 |
| `REQ-05` | 承重：核心目标 2 | `G-05`（MoonBit/C11）、`G-07`（iOS）、`G-08`（Android 本地）、`G-10`（Android API 35 CI）：全链路零轮询线程安全 `wake`，跨线程并发合并为 1 次 `flush`，销毁后迟到回调安全忽略 |
| `REQ-06` | 承重：核心目标 2 | `G-04`：三类控制器重复绑定释放旧引用且 `on_cleanup` 按 `physical_equal` 守卫；三后端单测与 200 轮压测 `is_clean()`/`is_strictly_clean()` 通过 |
| `REQ-07` | 承重：核心目标 3 | `G-09`（本地实现与全量 `ci.sh`）、`G-11`（Android API 35 CI）：`AndroidManifest.xml` 补齐 `enableOnBackInvokedCallback`、自适应深浅色无 ActionBar 主题与完整 `configChanges`；`BasisUIActivity.java` 补齐 API 30–33 回退；API 35 真实系统返回测试通过 |
| `REQ-08` | 承重：核心目标 3 | `G-09`（本地）、`G-12`（Android API 35 CI）：`BasisUIActivity.java` 显式调用 `setDecorFitsSystemWindows(false)` 与 `SOFT_INPUT_ADJUST_NOTHING` 消除双算 |
| `REQ-09` | 承重：核心目标 3 | `G-09`（本地）、`G-13`（Android API 35 CI）：Android `BottomSheetNodeView` 增加 `onInterceptTouchEvent` + `touchSlop` + 向下速度判定，轻点空白零虚假事务 |
| `REQ-10` | 承重：核心目标 3 | `G-09`（本地）、`G-14`（Android API 35 CI）：`BasisUIActivity.java` 配置变更重建通过 `reconnectInstanceExt` 保留状态，真退出才 `disposeInstance` |
| `REQ-11` | 承重：核心目标 1/2/3 | `G-15`：Phase 1 零越界、三套黄金轨迹四端 `exact_match=1`、本机 7/7 `ci.sh` 与远端三平台 CI 全绿、PR 合入 `main` 且 `origin/main` 干净克隆终验通过 |

**完成定义**：契约 `K-01`、`K-02`、`K-03` 全部通过；15 项可二元判定门禁 `G-01..G-15` 全部通过（`remaining-gates = 0`）；风险 `R-01..R-05` 全部 `已退休`；里程碑 `M-01..M-03` 全部 `已完成`。

## 3. 决定登记

- **`D-01`（`scripts/test-moon.sh` 串行化方案）**：保持第 8 行顶格 `moon test "$@" --outline > "$results/outline"` 逐字不变，第 9 行改为 `moon test --no-parallelize "$@" -v 2>&1 | tee "$results/run"`。
  - **理由**：`scripts/test-host-failures.sh` 第 965 行固定匹配 `^moon test .*--outline` 注入故障参数；`moon test --help` 证实 `--no-parallelize` 仅串行执行测试二进制而不限制编译并行度，可根治多进程 stdout 行交错且性能损耗最小。
  - **证据**：`evidence/d0/baseline.txt`（`--no-parallelize` 44/44 通过，耗时 `3s`）。
  - **被否方案**：按包循环调用 `--outline`（破坏锁定故障注入）；`-j 1`（同时串行编译，拖慢 CI）。
  - **返工后果**：若故障注入匹配失败，需回改第 8 行并重跑 `test-host-failures.sh`。

- **`D-02`（`WindowGestureTests.m` 稳定性修复边界）**：保持全部 Objective-C 类名与 `test*` 选择器零增删改（固定 4 项：`testChartGestures`、`testArticleEdge`、`testInertialScroll`、`testButton`）。`testArticleEdge` 改为中心 `x = 0.5`、`pressForDuration:0.05` 并用有限重试（最多 3 次）配合 `XCTWaiter` 确认 `picture.exists == NO`；`testInertialScroll` 在 3 次重试循环内将 `waitForExistenceWithTimeout` 改为失败即 `[app terminate]; continue;`，仅在循环外断言 `XCTAssertNotNil(report)` 与全部滚动指标。
  - **理由**：`scripts/test-ios.sh` 对 `WindowGestureTests` 的测试方法集合做精确白名单校验；`x = 0.03` 落入系统左边缘手势抑制区，且 `continueAfterFailure = NO` 导致循环内 `XCTAssertTrue` 中止后续重试。
  - **证据**：`platforms/ios/WindowGestureTests.m` 第 53–168 行、`scripts/test-ios.sh` 第 140–143 行、`evidence/d1/experiments.txt`。
  - **被否方案**：新增辅助测试方法（违反方法符号白名单红线）。
  - **返工后果**：若方法选择器集合变化，Phase 1 `test-ios.sh` 直接失败。

- **`D-03`（`scripts/ensure-deps.sh` 陈旧软链自愈规则）**：在早退检查前，若 `-L "$TARGET_ROOT/.deps/$name"` 且 `readlink` 目标（或解析路径）匹配 `*/_build/*`，或目标不存在/缺 `moon.mod`，跳过早退并重新从工作区/hub 候选路径解析后 `ln -sfn` 重链；真实目录（`! -L`）严格保持不动。
  - **理由**：CI 使用 `actions/checkout` 将上游检出为真实目录，本地 worktree/沙盒可能残留指向 `_build` 临时克隆的软链。
  - **证据**：`evidence/d0/baseline.txt` 复现现行脚本保留 `.../fake/_build/delta` 软链。
  - **被否方案**：无条件覆盖 `.deps/$name`（会破坏 CI 真实检出目录）。
  - **返工后果**：若误删真实目录会导致 CI 上游丢失。

- **`D-04`（`@ui.canvas` 触控自动刷帧接线）**：在 iOS `BasisUIHost.m` 的 `BasisUIHostSink` 方法 `dispatchCanvasPointerForViewId:pointerId:kind:point:`（5 参数实例重载保留给确定性黄金回放）与 Android `BasisUIHost.java` 的 `HostSink` 方法 `dispatchCanvasPointer(int viewId, int pointerId, int kind, double logicalX, double logicalY)` 中，当 `basis_ui_canvas_pointer` 返回值 `flags >= 0` 且开启 `autoFlushInteractiveEvents` 时，调用 `scheduleAutoFlushIfNeeded` 调度主线程合并刷新。
  - **理由**：与 `dispatchPointerKind` / `dispatchPointer` 保持一致的交互刷帧契约；黄金回放关闭 `autoFlushInteractiveEvents`，零回归影响；主线程合并防止高频 `MOVED` 触发同步重入抖动。
  - **证据**：`platforms/ios_ui/BasisUIHost.m` 第 1578–1590 行、`platforms/android_ui/.../BasisUIHost.java` 第 1688–1694 行。
  - **被否方案**：在每次 `ACTION_MOVE` / `touchesMoved` 中同步调用 `tickInstance`（可能在触摸事件重入期触发视图销毁/重建或过度刷帧）。
  - **返工后果**：测试须在派发真实触摸后排空主线程 RunLoop/Looper 而不手动调用 `tickInstance`。

- **`D-05`（零常驻轮询线程安全异步 `wake` 架构，无锁外调与所有权防误注销）**：
  - **`src/ui/`**：在 `UiCore` 新增 `wake_handler : Ref[(() -> Unit)?]`，在 `UiApp::dispose` 置 `None` 并在 `UiApp::is_clean()` 断言 `wake_handler.val is None`（不计入用户视图 `active_callback_slot_count()` 以免破坏既有黄金与统计基线）。公开 `ViewCtx::request_frame(Self) -> Unit`、`UiApp::request_frame(Self) -> Unit`、`UiApp::set_wake_handler(Self, (() -> Unit)?) -> Unit`，同步更新 `scripts/check-ui-facade.py` 白名单。
  - **`src/ui_native/`（无锁外调 + 在途引用计数排空的持久化 C11 wake 注册表）**：因为 `basis_ui_install` 仅在单次同步 UI 线程调用期间安装并立即清零，且 MoonBit Perceus RC 严禁跨线程访问，持久化 wake 注册表放在 `src/ui_native/stub.c` 中用 `pthread_mutex_t` + `pthread_cond_t` 保护（动态扩容槽位表，每槽位含 `instance`、`wake`、`context`、`active`、`in_flight`）。导出 C 函数：
    - `typedef void (*BasisUiWakeFn)(void *context, int32_t instance);`
    - `void basis_ui_register_wake(int32_t instance, BasisUiWakeFn wake, void *context);`（持锁找到或分配槽位；若该 `instance` 已有活跃旧槽位，先标 `active = 0` 并 `pthread_cond_wait` 等待旧槽位 `in_flight == 0` 再写入新 `(wake, context, active = 1)` 后释放锁。）
    - `void basis_ui_unregister_wake(int32_t instance, void *expected_context);`（所有权校验注销：若 `expected_context != NULL && slot->context != expected_context`，直接解锁返回，防止热重连期间旧宿主误注销新宿主；若匹配或 `expected_context == NULL`，设 `active = 0; wake = NULL; context = NULL;`，`while (slot->in_flight > 0) pthread_cond_wait(...)` 等待在途回调全部返回后清零 `instance` 并解锁。）
    - `int32_t basis_ui_request_frame(int32_t instance);`（线程安全、**严禁持锁调用外部回调**：持锁查 `instance && active && wake != NULL`，复制 `(fn, ctx)` 并 `in_flight += 1` 后**立即解锁**；在锁外调用 `fn(ctx, instance)`；返回后再持锁 `in_flight -= 1` 并在归零时 `pthread_cond_broadcast`；有效派发返回 `1`，未注册/无效实例返回 `0`。彻底消除回调重入自死锁与 JNI 锁序死锁，同时保证 `unregister` 返回后绝无 UAF。）
    - `entry.mbt` 通过 `extern "C" fn request_frame_native(instance : Int32) -> Int32 = "basis_ui_request_frame"` 与 `extern "C" fn unregister_wake_all(instance : Int32) -> Unit = "basis_ui_unregister_wake_all"`（在 `stub.c` 包装调用 `basis_ui_unregister_wake(instance, NULL)`，避免 MoonBit 边界传递裸指针）接入：`mount` 成功后 `app.set_wake_handler(Some(() => ignore(request_frame_native(id))))`，`dispose` 时置 `app.set_wake_handler(None)` 并调用 `unregister_wake_all(instance)`。
    - 同步更新 `scripts/check-ui-abi.py` 预期符号集合，并在 `scripts/test-ui-native.sh`、`scripts/build-ui-root.sh` 的 C11 链接命令行显式加入 `-pthread` 确保 macOS 与 Linux glibc 全版本可移植。
  - **C11 宿主**：`basis_ui_host_t` 使用 `_Atomic int32_t wake_count` / `wake_pending` 并通过 `basis_ui_register_wake` / `basis_ui_unregister_wake(inst, host)` 接线；在 `basis_ui_roundtrip.c` 中验证 MoonBit `ctx.request_frame()`、C 多线程 `pthread` 并发调用 `basis_ui_request_frame` 合并、所有权防误注销及 `dispose` 后安全返回 `0`（Release 与 ASan/UBSan 双模式）。
  - **iOS 宿主**：`BasisUIHost` 在绑定/更换 `activeInstance`、热重连、`disposeInstance`、`deinitPool`、`dealloc` 时使用 `basis_ui_register_wake(inst, ios_wake_cb, (__bridge void *)self)` 与 `basis_ui_unregister_wake(inst, (__bridge void *)self)`；`ios_wake_cb` 在无锁环境下用 `_Atomic int32_t _wakeScheduled` 合并并 `dispatch_async(dispatch_get_main_queue(), ...)`（捕获 `__weak` 宿主，执行前原子清零并校验 `activeInstance == instance && !_disposed` 后调用 `tickInstance`），不引入 `CADisplayLink` 或常驻轮询。
  - **Android 宿主**：`bridge_ui.c` 在 `nativeCreateHost` 缓存 `JavaVM *g_jvm` 与 `mid_on_wake`（`void onWake(int)`），新增 `nativeBindWake(hostHandle, instance)`、`nativeUnbindWake(hostHandle, instance)`、`nativeRequestFrame(instance)` 并在 `nativeDestroyHost` 销毁前用 `basis_ui_unregister_wake(h->bound_wake_instance, h)` 安全解绑；`android_wake_cb` 从任意线程通过 `GetEnv`/`AttachCurrentThread` 提升 `jweak owner` 为临时局部引用（直接调用 `NewLocalRef`/`DeleteLocalRef` 且不触碰非原子 UI 线程计数器，或将 `g_live_local_refs` 升级为 `_Atomic int32_t`），调用 `onWake(instance)` 后检查并清理异常、删除局部引用、若由本回调附加则 `DetachCurrentThread`。同步补齐 `platforms/android_ui/check/jni.h`（按 Android NDK 27 精确 C 签名）与 `scripts/check-ui-jni.py`。Java 侧 `BasisUIHost.onWake` 使用 `AtomicBoolean flushScheduled` + `mainHandler.post` 合并同帧多次唤醒为 1 次 `tickInstance`（与 `scheduleAutoFlushIfNeeded` 共用同一合并标志），宿主销毁或实例不匹配时安全忽略。
  - **理由**：遵守「不跨线程共享 MoonBit 对象图」非目标，保证帧间任意后台线程可安全唤醒，无锁外调杜绝 JNI/重入死锁，所有权注销杜绝热重连竞态与 UAF。
  - **证据**：`evidence/d1/experiments.txt`（4 线程并发原型 `R02_WAKE_PROTO wakes=400 after_unreg=0` 及双 iOS SDK 严格编译通过）。
  - **被否方案**：持 `pthread_mutex_t` 锁内调用外部 `wake` 回调（存在重入与 JNI 锁序死锁风险）；把 wake 放进临时 `BasisUiCallbacks`（帧间已被清零无法唤醒）；从后台线程直接调 MoonBit 导出函数（违反单线程 Perceus RC 内存安全）。
  - **返工后果**：若 ABI/JNI 签名变更，需同步更新 `abi.h`、`stub.c`、`check-ui-abi.py`、`bridge_ui.c`、`UiNative.java`、`check-ui-jni.py`。

- **`D-06`（控制器重复绑定与延迟卸载防误擦除）**：
  - `src/ui/canvas.mbt` `CanvasViewBuilder::controller`：绑定新控制器前，若 `c.controller_binding_ref` 已有 `Some(old_ref)` 且 `!physical_equal(old_ref, ctrl.binding)`，仅在 `old_ref.val` 仍指向当前 `c`（`physical_equal(b.record, c)`）时将其置 `None`。
  - `CanvasController`（`src/ui/canvas.mbt`）、`NavController` 与 `BottomSheetController`（`src/ui/navigation.mbt`）三处 `on_cleanup` 均在置 `r.val = None` 前检查 `physical_equal` 确认控制器当前仍绑定到正在销毁的实例，防止 `departing_overlays` 延迟清理误擦除同事务复用后的新实例绑定。
  - **理由**：全量审计 `src/ui/` 确认此三者为全部控制器人口；`physical_equal` 在三后端均已验证可用。
  - **证据**：`evidence/d1/experiments.txt`、`src/ui/canvas.mbt` 第 857–863/1164–1175 行、`src/ui/navigation.mbt` 第 704–710/935–941 行。
  - **被否方案**：仅按 `view_id` 比较（跨 `UiApp` 实例复用同一控制器时可能碰撞 `view_id`）。
  - **返工后果**：局部可控，仅影响 `src/ui/`。

- **`D-07`（Android 系统返回与清单主题/配置变更）**：
  - `AndroidManifest.xml` 添加 `android:enableOnBackInvokedCallback="true"`，设置 `android:theme="@style/Theme.BasisUI"`（配套 `res/values/styles.xml` 继承 `@android:style/Theme.Material.Light.NoActionBar` 与 `res/values-night/styles.xml` 继承 `@android:style/Theme.Material.NoActionBar` 实现纯框架自适应深浅色无 ActionBar 主题），`configChanges` 补齐 `orientation|screenSize|smallestScreenSize|screenLayout|uiMode|fontScale|density|keyboard|keyboardHidden|navigation|locale|layoutDirection`。
  - `BasisUIActivity.java` 保留 API 34+ `OnBackAnimationCallback` 注册逻辑，并覆写 `onBackPressed()` 作为 API 30–33 回退：查 `findInteractiveBackTarget(rootContainer)`，有可交互 `NavStack` 子页或打开的 `BottomSheet` 时派发关闭/出栈并消费事件，否则调用 `super.onBackPressed()` 放行系统默认返回；提取 `handleLegacyBackPressed()` 供测试直接校验回退分支。
  - **理由**：纯框架方案零 AndroidX 依赖；显式声明 `enableOnBackInvokedCallback="true"` 是 Android 14/15 真实系统返回路由到 `OnBackInvokedDispatcher` 的必要前提。
  - **被否方案**：使用 `@android:style/Theme.DeviceDefault.DayNight`（部分系统镜像带默认 ActionBar 侵占视口高度）。
  - **返工后果**：若 Manifest 主题资源路径错误会导致 Gradle 资源编译失败，在 M-02/M-03 CI 立即暴露。

- **`D-08`（Android 全版本 Edge-to-Edge 与防键盘双算）**：在 `BasisUIActivity.onCreate` 显式调用 `getWindow().setDecorFitsSystemWindows(false)` 与 `getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING)`，并调用 `screen.requestApplyInsets()`。
  - **理由**：`minSdk = 30` 全版本原生支持 `setDecorFitsSystemWindows(false)`，避免 Android 11–14 系统自动缩进/压缩窗口与 MoonBit `ctx.safe_area()`/`ctx.keyboard_inset()` 叠加双算。
  - **证据**：`platforms/android_ui/app/build.gradle` 第 16 行（`minSdk 30`）。
  - **被否方案**：仅依赖 Android 15 默认 Edge-to-Edge（API 30–34 仍会双算）。
  - **返工后果**：低。

- **`D-09`（Android `BottomSheetNodeView` 子控件拖拽拦截与零虚假事务）**：在 `BottomSheetNodeView` 引入 `touchSlop`（`ViewConfiguration.get(context).getScaledTouchSlop()`）、`VelocityTracker` 与向下速度阈值，实现 `onInterceptTouchEvent`（`ACTION_DOWN` 仅记起点不拦截、让子按钮可正常点击；`ACTION_MOVE` 在向下位移 `dy > touchSlop && dy > dx` 时开启交互事务并拦截）；修改 `onTouchEvent` 使 `ACTION_DOWN` 不提前调用 `beginInteractiveTransaction()`，仅在超过 `touchSlop` 后才开启事务，且 `ACTION_UP` 按 `progress >= 0.45` 或向下速度达标提交、未开启事务的轻点空白直接消费且不发任何 `NAV_TX_START`/`CANCEL`。
  - **理由**：同时解决弹层内子控件吞噬下拉关闭手势与轻点空白产生虚假事务两个缺陷。
  - **证据**：`platforms/android_ui/.../BasisUIViews.java` 第 2409–2443 行。
  - **被否方案**：在 `ACTION_DOWN` 就拦截或开始事务（导致子按钮无法点击或轻点触发虚假事务）。
  - **返工后果**：低，仅限 `BottomSheetNodeView` 与其仪器测试。

- **`D-10`（Android `BasisUIActivity` 配置变更重建热重连与 wake 所有权交接）**：使用原生 `Activity.onRetainNonConfigurationInstance()` / `getLastNonConfigurationInstance()` 保留 `RetainedSession(instanceId, oldHost, nextHostGen)`。
  - **精确交接时序**：
    1. `oldActivity.onRetainNonConfigurationInstance()`：若 `mounted && uiHost != null && instanceId > 0`，调用 `uiHost.detachForReconnect()`（依次执行：以 `oldHost` 自身所有权调用 `nativeUnbindWake(hostHandle, instanceId)` 解绑旧 wake、移除 `frameCommitListener`、取消待执行主线程刷新、`destroyAllViews()` 销毁旧 View 树、清空可变字段 `rootContainer` 断开对旧 Activity 的强引用），置 `retainedForConfigChange = true` 并返回 `RetainedSession`。
    2. `oldActivity.onDestroy()`：若 `retainedForConfigChange || isChangingConfigurations()` 且会话已保留，**不调用** `disposeInstance` / `destroyHost`，仅注销系统返回回调并清空字段；若非配置变更退出（`!retainedForConfigChange && !isChangingConfigurations()`），调用 `closeHost()` 执行 `disposeInstance` + `destroyHost`。
    3. `newActivity.onCreate()`：读取 `getLastNonConfigurationInstance()` 存为 `pendingRetained`。
    4. `newActivity.mountIfNeeded()`（取得新布局尺寸后）：若有 `pendingRetained`，调用 `oldHost.reconnectInstanceExt(instanceId, nextHostGen, ...)` 排空旧文本池 -> `oldHost.destroyHost()`（零泄漏，且即使重复调用 `unregister_wake` 也受 `expected_context` 所有权保护） -> 创建 `newHost(nextHostGen, ...)` -> `newHost.setActiveInstance(instanceId)`（内部调用 `nativeBindWake` 注册新宿主 wake） -> `newHost.tickInstance(instanceId)`。若 `newActivity` 在 `mountIfNeeded()` 之前真退出，则对 `pendingRetained` 执行 `disposeInstance` + `destroyHost` 确保零泄漏。
  - **理由**：严格遵循每代宿主独立四方文本池协议与 `D-05` wake 所有权交接，保证状态零丢失、旧 Activity 零泄漏、热重连期间零空指针/误注销、文本池与 JNI 引用双归零。
  - **证据**：`platforms/android_ui/.../BasisUIHost.java` 第 463–507 行。
  - **被否方案**：直接复用静态 `BasisUIHost`（会保留旧 `Context`/视图且违反每代宿主独立文本池协议）。
  - **返工后果**：由仪器测试 `jni_leaks == 0`、`reconnect_count >= 1` 与状态保留断言守门。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 已退休 | `moon test` 串行执行参数名称及是否影响 `--outline` 故障注入 | `D-01` | 立项期已用 `moon test --help` 与实测 `moon test --no-parallelize --target native ./src/ui ./src/ui_native`（44/44，`3s`）验证退休（`evidence/d0/baseline.txt`） |
| `R-02` | 已退休 | C11 `<pthread.h>` + `<stdatomic.h>` 无锁外调原型在严格 `-Werror` 与 `-pthread` 下于 macOS 和双 iOS SDK（`iphoneos`/`iphonesimulator`）的可移植性，以及 `check/jni.h` 可修改性 | `D-05` | 立项期已实测 4 线程并发原型（`R02_WAKE_PROTO wakes=400 after_unreg=0`）与双 iOS SDK 严格编译全绿，并确认 `scripts/test-ui-native.sh` 与 `scripts/build-ui-root.sh` 统一加 `-pthread`（`evidence/d1/experiments.txt`）；Linux glibc `-pthread` 由 M-03 `ubuntu-latest` CI 覆盖 |
| `R-03` | 已退休 | `src/ui/` 是否存在除三类控制器外的同类控制器以及 `physical_equal` 可用性 | `D-06` | 立项期全仓检索确认仅三类控制器且 `physical_equal` 已在 `src/app/` 实测使用而退休（`evidence/d1/experiments.txt`） |
| `R-04` | 已退休 | Android NDK 27 `<jni.h>` 跨线程 `AttachCurrentThread` 精确 C 签名及 API 35 模拟器真实系统返回 / `ActivityScenario.recreate()` / `BottomSheet` 触控行为 | `D-05`、`D-07`–`D-10` | PR `#7` 远端 `ubuntu-24.04` API 35 模拟器（Run `50041524860` / Job `154264629913`）首次运行一次性通过 `abis=2 moonbit_init=1 unit_tests=6 android_tests=29 golden_reconciled=3 failed=0 unknown=0` 与 200 轮 `jni_leaks=0 clean=1`，c4 独立核验远端日志并已合入 `origin/main` 退休（`evidence/cycle-4/acceptor_remote_ci_audit.txt`） |
| `R-05` | 已退休 | `scripts/test-moon.sh` 与 `WindowGestureTests.m` 改动对锁定 `scripts/test-host-failures.sh` 和 Phase 1 `scripts/test-ios.sh` 白名单的影响 | `D-01`、`D-02` | c1 干净克隆实测 `bash scripts/ci.sh` 全绿（覆盖 Phase 1 `testArticleEdge`/`testInertialScroll` 与 `scripts/test-host-failures.sh`）且 `WindowGestureTests.m` 4 个选择器精确不变，已退休（`evidence/cycle-1/acceptor_clean_clone.txt`） |

## 5. 验收契约

### 契约 `K-01`（对应核心目标 1：CI 竞态与 `.deps` 自愈，A 类）
- **适用条件**：仓库工作树或干净克隆，已运行 `ensure-deps.sh`。
- **应有结果**：`scripts/test-moon.sh` 串行执行零行交错且通过锁定故障注入；`WindowGestureTests.m` 方法选择器集合零变化且 Phase 1 `article`（`testArticleEdge`）与 `3`（`editor replay`，`testInertialScroll`）iOS 测试通过；`ensure-deps.sh` 自愈指向 `*/_build/*` 的陈旧软链且保持真实目录不变。
- **可执行命令清单与预期输出**：
  1. `grep -nE '^moon test "\$@" --outline > "\$results/outline"$' scripts/test-moon.sh && grep -nE 'moon test --no-parallelize' scripts/test-moon.sh` → 均命中 1 行（退出码 `0`）。
  2. `bash scripts/test-moon.sh --target native ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos ./src/button_native ./src/ui_native`（及 `--target js`、`--target wasm-gc` 同构包） → 输出 `MoonBit discovery passed=<N> failed=0 unknown=0` 且退出码 `0`。
  3. `python3 -c 'import re,pathlib,sys; s=re.findall(r"^- \(void\)(test\w+)", pathlib.Path("platforms/ios/WindowGestureTests.m").read_text(), re.M); assert s==["testChartGestures","testArticleEdge","testInertialScroll","testButton"], s; print("SELECTORS_EXACT", s)'` → 输出 `SELECTORS_EXACT ['testChartGestures', 'testArticleEdge', 'testInertialScroll', 'testButton']`。
  4. `bash scripts/prepare-journeys.sh && bash scripts/build-button-root.sh article && bash scripts/test-ios.sh _build/hosts/article/button_native.c article` 与 `bash scripts/build-button-root.sh editor replay && bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3` → 均退出码 `0`（实测编译并运行 `testArticleEdge` 与 `testInertialScroll`）。
  5. `bash scripts/ci.sh`（干净克隆自包含执行：先由 `scripts/test-native-hosts.sh` 生成 `_build/hosts/{editor,article,canvas,windowed}` 并运行全部 Phase 1/2 宿主测试，再执行 `scripts/test-host-failures.sh` 验证含 `zero MoonBit tests` 在内的全部故障注入） → 输出 `==> All basis CI gates passed.`，退出码 `0`。
  6. `ensure-deps.sh` 正负自愈脚本：在同级含有效上游检出的临时目录构造 `.deps/delta -> .../fake/_build/delta`（符号链接）与真实目录 `.deps/layout`（含 `moon.mod`，非符号链接）并执行 `bash scripts/ensure-deps.sh "$tmp"` → 断言 `.deps/delta` 被重链至有效工作区检出目录（不含 `/_build/`）且真实目录 `.deps/layout` 仍为真实目录未被替换。
- **结束依据**：上述 6 条命令全部退出码 `0` 且输出符合预期。
- **人口的权威来源**：仓库全部 MoonBit 测试包、Phase 1 `WindowGestureTests.m` 编译符号全集、`scripts/test-host-failures.sh` 全部故障注入用例、`scripts/ensure-deps.sh` 全部 3 个上游依赖项。
- **信任基**：MoonBit 工具链、Xcode/iOS Simulator、仓库既有 `test-host-failures.sh` 与 `test-ios.sh` 门禁。
- **未知即失败**：任何测试发现/执行数量不一致、未知方法符号或故障注入逃逸均失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向执行上述 6 条命令；负向由 `test-host-failures.sh` 注入零测试/符号缺失验证拒绝，并对比 `evidence/d0/baseline.txt` 中修复前 `ensure-deps.sh` 保留 `_build` 软链的负例。
- **立项真实切片运行与单位成本**：
  - `moon test --no-parallelize --target native ./src/ui ./src/ui_native`：`passed=44 failed=0 unknown=0`，实测耗时 `3s`（约 `0.07s`/用例，`evidence/d0/baseline.txt`）。
  - `ensure-deps.sh` 负向切片：`<1s`，证实基线保留 `.../fake/_build/delta`（`evidence/d0/baseline.txt`）。
  - `WindowGestureTests.m` 选择器扫描：`<1s`，实测 4 项（`evidence/d1/experiments.txt`）。

### 契约 `K-02`（对应核心目标 2：画布触控自动刷帧、线程安全 `wake` 与控制器零泄漏，A 类）
- **适用条件**：`src/ui/`、`src/ui_native/`、C11 宿主、iOS 宿主、Android 宿主构建完成。
- **应有结果**：无手动 `tickInstance` 的真实画布触控自动重绘；跨线程并发 `wake`/`basis_ui_request_frame` 合并为 1 次 `flush`、无 60Hz 常驻轮询、销毁后迟到回调安全忽略；三类控制器重复绑定与同事务复用延迟清理后 `is_clean()`/`is_strictly_clean()` 与 200 轮压测零泄漏；门面/ABI/JNI 零越界泄漏。
- **可执行命令清单与预期输出**：
  1. `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → 退出码 `0`（无接口漂移）。
  2. `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations` → 输出 `leaked=0 ignore_hits=0 unknown=0` 且全部负向变异被拒。
  3. `moon check --deny-warn --target native ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos ./src/button_native ./src/ui_native` 及 `--target js`、`--target wasm-gc` 同构包 + 对应三后端 `bash scripts/test-moon.sh` → 零警告全绿，含控制器重复绑定/同事务复用与 `request_frame`/`set_wake_handler` 新增用例。
  4. `bash scripts/test-ui-native.sh --c11-only` → 输出 `ui_native ABI passed: moonbit_init=1 ... failed=0 unknown=0`、Release 与 ASan/UBSan 均输出 `endurance_rounds=200 ... clean=1`、含 C11 多线程 `pthread` `wake` 并发合并与销毁后返回 `0` 断言通过、三套黄金 `exact_match=1`。
  5. `bash scripts/test-ui-native.sh`（macOS 本地）→ 追加通过 `UI JNI verified: ... failed=0 unknown=0` 与 `iOS UI host verification passed: sdks=2 moonbit_init=1 tests=<N>=25+ golden_reconciled=3 failed=0 unknown=0`（含无手动 `tickInstance` 真实 `UITouch` 画布触控自动重绘测试与跨线程并发 `wake` 合并/销毁后安全忽略测试）。
  6. 远端 GitHub Actions `ubuntu-24.04` API 35 模拟器作业 `BASIS_ANDROID=required bash scripts/ci.sh` → 输出 `Android UI host verification passed: abis=2 moonbit_init=1 ... golden_reconciled=3 failed=0 unknown=0`（含无手动 `tickInstance` 真实 `MotionEvent` 画布触控自动重绘测试与跨线程并发 `wake` 合并/销毁后安全忽略测试）。
- **结束依据**：上述 6 条命令（本机 1–5 + 远端 CI 6）全部退出码 `0` 且输出符合预期。
- **人口的权威来源**：`src/ui/pkg.generated.mbti` 全部导出符号、`src/ui_native/*.mbt` 全部 ABI 声明、`UiNative.java` 全部 JNI 声明、`BasisUIHostTests` 与 `BasisUIHostInstrumentedTest` 全部编译测试方法。
- **信任基**：MoonBit 三后端编译器、Clang ASan/UBSan、CoreText/UIKit、Android ART/Views/NDK 27、既有黄金对账脚本。
- **未知即失败**：`check-ui-facade.py`、`check-ui-abi.py`、`check-ui-jni.py` 及 iOS/Android 测试发现校验器对任何未登记符号或测试均失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向全量门禁 + 负向对照（`check-ui-facade.py --self-test-mutations`；新增缺陷回归用例在修复前先红后绿）。
- **立项真实切片运行与单位成本**（分项实测）：
  - `check-ui-facade.py`：`<1s`（`ui_methods=366 leaked=0 unknown=0`，`evidence/d0/baseline.txt`）。
  - `test-ui-native.sh --c11-only`：`13s`（ABI + C11 Release/ASan 200 轮 + 3 套黄金，`evidence/d0/baseline.txt`）。
  - `test-ios-ui.sh`：`60s`（双 SDK 编译 + 23 个 Simulator XCTest + 3 套黄金，`evidence/d1/experiments.txt`）。
  - Android JNI C11 严格编译 + `check-ui-jni.py`：`<1s`（`methods=37 callbacks=4 failed=0 unknown=0`，`evidence/d0/baseline.txt`）。

### 契约 `K-03`（对应核心目标 3：Android 宿主生命周期闭环与 PR+CI 合入 `main`，A 类）
- **适用条件**：分支合并最新 `origin/main`，本机 7/7 `bash scripts/ci.sh` 通过并开启/转正 PR 触发 GitHub Actions 三平台作业。
- **应有结果**：Android API 35 模拟器实测通过真实系统返回（出栈/关抽屉不退出 Activity + 栈底放行 + API 30–33 回退校验）、Edge-to-Edge 与 `SOFT_INPUT_ADJUST_NOTHING` 标志校验、`BottomSheet` 子按钮下滑拦截关闭与轻点空白零虚假事务、`ActivityScenario.recreate()` 热重连 `reconnectInstanceExt` 状态零丢失与真退出零 JNI 泄漏；三平台 CI 全绿、PR 合入 `main` 且 `origin/main` 干净克隆复验全绿。
- **可执行命令清单与预期输出**：
  1. 本机 `bash scripts/ci.sh` → 输出 `==> All basis CI gates passed.`，退出码 `0`。
  2. 范围守卫：`git diff --name-only origin/main...HEAD` → 零 Phase 1 锁定文件（除获授权 `scripts/test-moon.sh` 与 `platforms/ios/WindowGestureTests.m` 方法体），`.deps/{delta,layout,locus}` `git status --porcelain` 均为空。
  3. 远端三平台 CI：`until [ "$(gh pr checks mobile-interactive-wake-back-and-ci --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done && gh pr checks mobile-interactive-wake-back-and-ci --watch` → `ubuntu-latest`、`macos-latest`、`ubuntu-24.04`（Android API 35）三项作业全部 `pass`；检查 `ubuntu-24.04` 日志含 `Android UI host verification passed: abis=2 moonbit_init=1 ... golden_reconciled=3 failed=0 unknown=0`。
  4. 合入 `main`：`gh pr merge mobile-interactive-wake-back-and-ci --merge`（不传 `--delete-branch`），并确认 `git fetch origin && git merge-base --is-ancestor mobile-interactive-wake-back-and-ci origin/main` 退出码 `0`。
  5. 验收者干净克隆终验：从 `origin/main` 建干净克隆，执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh && bash scripts/ci.sh` → 退出码 `0` 且 `All basis CI gates passed.`。
- **结束依据**：上述 5 条命令全部退出码 `0` 且预期输出全部成立。
- **人口的权威来源**：`.github/workflows/ci.yml` 全部 3 个矩阵作业、`platforms/android_ui` 全部单测与仪器测试方法、`git diff` 全部改动文件集。
- **信任基**：GitHub Actions 托管运行器、Android API 35 模拟器镜像、本地 macOS iOS Simulator。
- **未知即失败**：任何矩阵作业未注册/跳过/失败、测试执行数少于编译方法数或 Phase 1 锁定文件越界改动均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：本地严格 C11/JNI 编译与 `ci.sh` + 远端三平台真机 CI 实测 + `origin/main` 干净克隆独立复验。
- **立项真实切片运行与单位成本**：
  - 本机 Android C11/JNI 严格编译 + `check-ui-jni.py`：`<1s`（`methods=37 callbacks=4 failed=0 unknown=0`，`evidence/d0/baseline.txt`）。
  - 远端三平台 GitHub Actions CI（含 Android API 35 模拟器启动与 `connectedDebugAndroidTest`）：立项期无法本地直跑（列为风险 `R-04`），采用经验假设单次约 `10–15 min`，将于 M-02/M-03 首次草稿 PR 运行后以实测值校核。

## 6. 圈计划

全局进度量：`remaining-gates(down): 15`（对应下方 15 项二元可判定门禁 `G-01..G-15` 中尚未独立验收通过的条目数；每圈验收由验收者按清单逐项复算，绝无跨口径歧义）：

| 门禁 | 对应要求 | 归属里程碑 | 二元判定条件 |
|---|---|---|---|
| `G-01` | `REQ-01` | `M-01` | `scripts/test-moon.sh` 保留顶格 `--outline` 并用 `--no-parallelize` 且 `scripts/test-host-failures.sh` 全绿 |
| `G-02` | `REQ-02` | `M-01` | `WindowGestureTests.m` 4 个选择器精确不变且 Phase 1 `test-ios.sh`（`article` 与 `3`/`editor replay`）全绿 |
| `G-03` | `REQ-03` | `M-01` | `scripts/ensure-deps.sh` 自愈 `_build` 软链且真实目录不变的正负对照通过 |
| `G-04` | `REQ-06` | `M-01` | 三类控制器重复绑定与 `physical_equal` 延迟清理修复及三后端单测 + 200 轮压测 `is_clean()`/`is_strictly_clean()` 通过 |
| `G-05` | `REQ-05`（MoonBit/C11） | `M-01` | `src/ui/`、`src/ui_native/`、C11 无锁外调 `wake` 注册表与多线程合并/防误注销/销毁忽略 + `check-ui-facade.py`/`check-ui-abi.py` + Release/ASan 通过 |
| `G-06` | `REQ-04`（iOS） | `M-02`（S1） | iOS `BasisUIHost.m` 画布触控自动刷帧 + 无手动 `tickInstance` 真实 `UITouch` XCTest 通过 |
| `G-07` | `REQ-05`（iOS） | `M-02`（S1） | iOS `BasisUIHost.m` 跨线程并发 `wake` 合并单帧与销毁后安全忽略 XCTest 通过 |
| `G-08` | `REQ-04/05`（Android 本地） | `M-02`（S2） | Android `bridge_ui.c`/`UiNative.java`/`BasisUIHost.java` 接线与 `check-ui-jni.py` + 严格 Clang C11 通过 |
| `G-09` | `REQ-07/08/09/10`（Android 本地） | `M-02`（S2） | Android Manifest/主题/Activity/Views 及全部单元与仪器测试代码落盘、本机 7/7 `bash scripts/ci.sh` 全绿并开启草稿 PR 触发远端 CI |
| `G-10` | `REQ-04/05`（Android API 35） | `M-03` | 远端 `ubuntu-24.04` API 35 `connectedDebugAndroidTest` 画布无手动 `tick` 触控重绘 + 多线程并发 `wake` 合并通过 |
| `G-11` | `REQ-07`（Android API 35） | `M-03` | 远端 API 35 真实系统返回出栈/关抽屉不退出 Activity + 栈底放行 + API 30–33 回退测试通过 |
| `G-12` | `REQ-08`（Android API 35） | `M-03` | 远端 API 35 Edge-to-Edge（`setDecorFitsSystemWindows(false)` + `SOFT_INPUT_ADJUST_NOTHING`）测试通过 |
| `G-13` | `REQ-09`（Android API 35） | `M-03` | 远端 API 35 `BottomSheet` 子按钮下拉拦截关闭 + 轻点空白零虚假事务测试通过 |
| `G-14` | `REQ-10`（Android API 35） | `M-03` | 远端 API 35 `ActivityScenario.recreate()` `reconnectInstanceExt` 状态零丢失与真退出零 JNI 泄漏测试通过 |
| `G-15` | `REQ-11` | `M-03` | 远端三平台 CI 全绿、三套黄金四端 `exact_match=1`、Phase 1 零越界、PR 合入 `main` 且 `origin/main` 干净克隆 `bash scripts/ci.sh` 终验通过 |

### `M-01`：CI 竞态、`.deps` 自愈、控制器零泄漏与 MoonBit/C11 线程安全 `wake` 竖切（状态：已完成）
- **可观察结果**：`G-01`–`G-05` 全部真实通过，`REQ-01`、`REQ-02`、`REQ-03`、`REQ-06` 彻底闭合，`REQ-05` MoonBit/C-ABI/C11 竖切闭合并退休 `R-05`。
- **覆盖要求**：`REQ-01`、`REQ-02`、`REQ-03`、`REQ-06`、`REQ-05`（MoonBit/C-ABI/C11 竖切）。
- **前置里程碑**：无（首个竖切里程碑）。
- **验收命令**（逐条对应 `K-01` 全部 6 条与 `K-02` 第 1–4 条）：
  - `K-01` 命令 1–6（含 `scripts/test-moon.sh` 三后端、选择器白名单校验、Phase 1 `test-ios.sh` `article` & `3`/`editor replay`、完整 `bash scripts/ci.sh` 覆盖 `test-native-hosts.sh` + `scripts/test-host-failures.sh`、`ensure-deps.sh` 正负自愈验证）
  - `K-02` 命令 1–4（`update-mbti.sh` 零漂移、`check-ui-facade.py` 正负变异、三后端 `moon check --deny-warn` & `test-moon.sh`、`test-ui-native.sh --c11-only` 含 `-pthread`、ABI、多线程 `wake` 与 ASan/UBSan 200 轮）
- **退休风险**：`R-05`。
- **进度量**：`remaining-gates(down)`，`15 -> 10`（闭合 `G-01`–`G-05`）。
- **估算圈数**：`1` 圈（依据：Moon 切片 `3s`、C11 切片 `13s`、`test-ios-ui.sh` `60s`，完整 `bash scripts/ci.sh` 约 `4–6 min`）。
- **量反映不了的完成条件**：Phase 1 锁定文件（除授权两处）零改动；`WindowGestureTests.m` 方法名集合与基线完全一致。
- **初始步划分**：
  - `M-01-S1`：一次性落地 `REQ-01`、`REQ-02`、`REQ-03`、`REQ-06` 与 `REQ-05`（MoonBit + C-ABI + C11 + `-pthread` 链接脚本更新），通过全部 M-01 验收命令（含完整 `bash scripts/ci.sh` 覆盖 `article`/`3` 与 `test-host-failures.sh`）并提交推送检查点。

### `M-02`：iOS & Android 真机画布自动刷帧、线程安全 `wake` 与 Android 系统宿主生命周期实现及本机全量门禁（状态：已完成）
- **可观察结果**：iOS 完成真实 `UITouch` 自动刷帧与跨线程并发 `wake` 合并实测（`G-06`、`G-07`）；Android 完成画布自动刷帧、JNI/Java 线程安全 `wake`、Manifest/自适应深浅色主题/系统返回兼容、Edge-to-Edge、`BottomSheet` 子控件拦截、Activity 配置变更重建热重连及全套单元/仪器测试（`G-08`、`G-09`），本机 7/7 `bash scripts/ci.sh` 全绿并开启草稿 PR 触发远端三平台 CI。
- **覆盖要求**：`REQ-04`（iOS 闭环 + Android 本地）、`REQ-05`（iOS 闭环 + Android 本地）、`REQ-07`–`REQ-10`（实现与本地校验）。
- **前置里程碑**：`M-01`。
- **验收命令**：
  - `M-02-S1`：`bash scripts/test-ui-native.sh`（覆盖 `K-02` 第 4–5 条，含真 iOS Simulator XCTest 新增画布自动刷帧与跨线程 `wake` 测试）
  - `M-02-S2`：本机完整 7/7 `bash scripts/ci.sh`（覆盖 `K-01` 全量、`K-02` 第 1–5 条、`K-03` 第 1–2 条），并推送分支开启草稿 PR `gh pr create --draft --base main --head mobile-interactive-wake-back-and-ci --fill` 确认远端作业已注册启动
- **退休风险**：推进 `R-04`（启动远端 API 35 模拟器首次验证）。
- **进度量**：`remaining-gates(down)`，`10 -> 8`（`M-02-S1` 闭合 `G-06`、`G-07`）→ `8 -> 6`（`M-02-S2` 闭合 `G-08`、`G-09`）。
- **估算圈数**：`2` 圈（`M-02-S1` 1 圈 + `M-02-S2` 1 圈；依据：`test-ios-ui.sh` 实测 `60s`，完整 `ci.sh` 约 `4–6 min`）。
- **量反映不了的完成条件**：iOS 新增测试全部被 `test-ios-ui.sh` 发现执行；Android 新增仪器测试全部符合 `build-android-ui.sh` `@Test public void <name>()` 正则且 `check-ui-jni.py` 100% 匹配；零 60Hz 常驻轮询定时器。
- **初始步划分**：
  - `M-02-S1`：实现 iOS 画布触控自动刷帧与线程安全 `wake` 合并（`BasisUIHost.{h,m}`、`BasisUIHostTests.m`），通过 `bash scripts/test-ui-native.sh` 并提交推送检查点。
  - `M-02-S2`：实现 Android 画布触控自动刷帧、JNI/Java 线程安全 `wake`、Manifest/主题/返回兼容、Edge-to-Edge、`BottomSheet` 子控件拦截、Activity 配置变更重建热重连与完整单元/仪器测试，通过本机 7/7 `bash scripts/ci.sh`，推送分支并开启草稿 PR 触发远端 CI。

### `M-03`：远端三平台 CI（含 Android API 35 模拟器）全绿收敛与合入 `main`（状态：已完成）
- **可观察结果**：分支合并最新 `origin/main`，本机 7/7 `bash scripts/ci.sh` 全绿，PR 转正并通过 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器全部检查（闭合 `G-10`–`G-14`），经 `gh pr merge mobile-interactive-wake-back-and-ci --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上终验全绿（闭合 `G-15`）。
- **覆盖要求**：`REQ-04`、`REQ-05`、`REQ-07`–`REQ-10`（远端 API 35 模拟器实测终验）、`REQ-11`。
- **前置里程碑**：`M-02`。
- **验收命令**：`K-03` 全部 5 条命令（含 `K-02` 第 6 条远端 `ubuntu-24.04` API 35 日志核验）。
- **退休风险**：`R-04`。
- **进度量**：`remaining-gates(down)`，`6 -> 0`（闭合 `G-10`–`G-15`）。
- **估算圈数**：`1–2` 圈（含 1 圈预留缓冲吸收远端 API 35 模拟器首次运行可能暴露的 NDK 签名或模拟器时序差异）。
- **量反映不了的完成条件**：`git merge-base --is-ancestor mobile-interactive-wake-back-and-ci origin/main` 退出码 `0`；未删除远端/本地分支；Phase 1 锁定文件零改动；`.deps/*` 零污染。
- **初始步划分**：
  - `M-03-S1`：同步 `origin/main`、转正 PR、等待远端三平台 CI 全绿（如有失败在本步收敛修复直至三平台全绿）、执行 `gh pr merge mobile-interactive-wake-back-and-ci --merge` 合入 `main`。

## 7. 估算与硬预算

- **预计总圈数 `C = 5`**（`M-01`: 1 圈；`M-02`: 2 圈；`M-03`: 1 圈 + 1 圈远端 Android API 35 CI 收敛缓冲）。
- **实测单位成本与假设**：
  - 已实测成本（`evidence/d0/baseline.txt`、`evidence/d1/experiments.txt`）：
    - `check-ui-facade.py`：`<1s`
    - MoonBit `src/ui` + `src/ui_native` 串行测试：`3s`（44 用例）
    - `test-ui-native.sh --c11-only`（ABI + Release/ASan 200 轮 + 3 套黄金）：`13s`
    - Android C11/JNI 严格编译 + `check-ui-jni.py`：`<1s`
    - `test-ios-ui.sh`（双 SDK + 23 个 Simulator XCTest + 3 套黄金）：`60s`
  - 经验假设（将在 M-01 与 M-02 验收后以实测墙钟校核）：单步工作者墙钟约 `5–15 min`；完整 7/7 `bash scripts/ci.sh`（含 Phase 1 iOS + `test-host-failures.sh` + Phase 2 `test-ios-ui.sh`）约 `4–6 min`；远端三平台 GitHub Actions CI（含 Android API 35 模拟器）单次约 `10–15 min`。
  - 下一次核对点：`M-01-S1` 验收完成后核对实测墙钟与 `C`。
- **硬预算与不可放宽约束**（来自 Task「价值判断」与「任务特定说明」）：
  - 付费验证上限：`0 美元`（已用量：`0 美元`）。
  - 残余容忍：`0`。
  - Phase 1 业务与协议代码锁定红线（除授权两处）；`.deps/{delta,layout,locus}` 严格只读；队列文档不在本 worktree 改动。
