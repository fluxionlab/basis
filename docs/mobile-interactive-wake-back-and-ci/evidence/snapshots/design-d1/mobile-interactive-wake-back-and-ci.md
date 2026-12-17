```text
status: 立项中
design-round: 1/3
cycle: 0/5
current-milestone: M-01
milestones: 0/3
risks: 3/5
progress: remaining-reqs(down): 11
reentries: 0
next-step: 待评审
```

# 设计文档：移动端实时交互刷帧、异步唤醒、Android 宿主生命周期与 CI 竞态修复

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md` 的 `Q-01`（`mobile-interactive-wake-back-and-ci`）。
- **起始 Git 基线**：分支 `mobile-interactive-wake-back-and-ci`，提交 `0673b88`，工作树干净（仅新增本任务文档目录）。
- **只读上游基线**：`.deps/delta` @ `7a803b7`，`.deps/layout` @ `7467dbd`，`.deps/locus` @ `86bb2d8`（均指向本地只读检出目录）。
- **执行环境与工具链**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`，`node v26.13.0`，`gh` 已认证可用，macOS 本机已启动 iOS Simulator `iPhone 18 Pro`（UDID `72082763-F9D0-4597-9569-6E702C6D3097`）。
  - 本机未安装 Android SDK / NDK / JDK（`ANDROID_HOME=unset`，`NO_JAVAC`）；Android 真机编译与 API 35 模拟器仪器测试由 GitHub Actions `ubuntu-24.04` 作业（`BASIS_ANDROID=required bash scripts/ci.sh`）执行。
- **立项基线实测结果**（证据见 `docs/mobile-interactive-wake-back-and-ci/evidence/d0/baseline.txt`）：
  - `python3 scripts/check-ui-facade.py`：`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`。
  - `moon test --no-parallelize --target native ./src/ui ./src/ui_native`：44/44 通过，耗时 `3s`。
  - `bash scripts/test-ui-native.sh --c11-only`：Release + ASan/UBSan + 三套黄金轨迹（`exact_match=1`）+ 200 轮 RSS 稳态压测全部通过，耗时 `13s`；ABI 统计 `moonbit_init=1 exports=10 callbacks=5`。
  - Android C11/JNI 严格编译与 `scripts/check-ui-jni.py`：`methods=37 callbacks=4 failed=0 unknown=0`。
  - `scripts/ensure-deps.sh` 负向基线实测：当 `.deps/delta` 为指向 `*/_build/delta` 的有效符号链接时，现行脚本直接早退并保留陈旧软链。

## 2. 目标与完成定义

| 核心目标 / 要求 | 承重关系 | 确立方式 |
|---|---|---|
| 核心目标 1（CI 竞态与 `.deps` 自愈） | — | 契约 `K-01`（`test-moon.sh`、`test-host-failures.sh`、Phase 1 `test-ios.sh`、`ensure-deps.sh` 自愈对照、全量 `ci.sh`） |
| 核心目标 2（画布触控自动刷帧、线程安全 `wake`、控制器零泄漏） | — | 契约 `K-02`（三后端测试、`check-ui-facade.py` 正负变异、`check-ui-abi.py`、`check-ui-jni.py`、C11 往返+ASan/UBSan、iOS XCTest、Android API 35 测试） |
| 核心目标 3（Android 返回/Edge-to-Edge/`BottomSheet`/热重连与合入 `main`） | — | 契约 `K-03`（本地 C11/JNI 门禁 + 远端三平台 GitHub Actions CI + PR 合入 `main` + `origin/main` 干净克隆复验） |
| `REQ-01` | 承重：核心目标 1 | `scripts/test-moon.sh` 保留顶格 `--outline` 并改为 `--no-parallelize`；`scripts/test-host-failures.sh` 全绿 |
| `REQ-02` | 承重：核心目标 1 | `platforms/ios/WindowGestureTests.m` 仅改方法体、方法选择器集合零变化；`test-ios.sh` 全绿 |
| `REQ-03` | 承重：核心目标 1 | `scripts/ensure-deps.sh` 检测 `-L` 且目标含 `/_build/` 自动重链，真实目录不动；正负脚本对照通过 |
| `REQ-04` | 承重：核心目标 2 | iOS `BasisUIHost.m` 与 Android `BasisUIHost.java` `dispatchCanvasPointer` 接入自动刷新；双端无手动 `tickInstance` 真触控测试通过 |
| `REQ-05` | 承重：核心目标 2 | `src/ui/`、`src/ui_native/`、C11、iOS、Android 全链路零轮询线程安全 `wake`（跨线程并发合并为 1 次 `flush`，销毁后迟到回调安全忽略） |
| `REQ-06` | 承重：核心目标 2 | `CanvasController`、`NavController`、`BottomSheetController` 重复绑定释放旧引用且 `on_cleanup` 按 `physical_equal` 守卫；单测+200 轮 `is_clean()`/`is_strictly_clean()` 通过 |
| `REQ-07` | 承重：核心目标 3 | `AndroidManifest.xml` 补齐 `enableOnBackInvokedCallback`、自适应深浅色无 ActionBar 主题与完整 `configChanges`；`BasisUIActivity.java` 补齐 API 30–33 回退；API 35 真实系统返回测试通过 |
| `REQ-08` | 承重：核心目标 3 | `BasisUIActivity.java` 显式调用 `setDecorFitsSystemWindows(false)` 与 `SOFT_INPUT_ADJUST_NOTHING` 消除双算；Android 仪器测试验证 |
| `REQ-09` | 承重：核心目标 3 | Android `BottomSheetNodeView` 增加 `onInterceptTouchEvent` + `touchSlop` + 向下速度判定，轻点空白零虚假事务；Android 仪器测试验证 |
| `REQ-10` | 承重：核心目标 3 | `BasisUIActivity.java` 通过 `onRetainNonConfigurationInstance` + `isChangingConfigurations()` 保活并在重建时 `reconnectInstanceExt` 保留状态，真退出才 `disposeInstance`；Android 仪器测试验证 |
| `REQ-11` | 承重：核心目标 1/2/3 | Phase 1 零越界、三套黄金轨迹四端 `exact_match=1`、本机 7/7 `ci.sh` 与远端三平台 CI 全绿、PR 合入 `main` 且 `origin/main` 干净克隆终验通过 |

**完成定义**：契约 `K-01`、`K-02`、`K-03` 全部通过；风险 `R-01..R-05` 全部 `已退休`；里程碑 `M-01..M-03` 全部 `已完成`。

## 3. 决定登记

- **`D-01`（`scripts/test-moon.sh` 串行化方案）**：保持第 8 行顶格 `moon test "$@" --outline > "$results/outline"` 逐字不变，第 9 行改为 `moon test --no-parallelize "$@" -v 2>&1 | tee "$results/run"`。
  - **理由**：`scripts/test-host-failures.sh` 第 965 行固定匹配 `^moon test .*--outline` 注入故障参数；`moon test --help` 证实 `--no-parallelize` 仅串行执行测试二进制而不限制编译并行度，可根治多进程 stdout 行交错且性能损耗最小。
  - **证据**：`docs/mobile-interactive-wake-back-and-ci/evidence/d0/baseline.txt`（`--no-parallelize` 44/44 通过，耗时 `3s`）。
  - **被否方案**：按包循环调用 `--outline`（破坏锁定故障注入）；`-j 1`（同时串行编译，拖慢 CI）。
  - **返工后果**：若故障注入匹配失败，需回改第 8 行并重跑 `test-host-failures.sh`。

- **`D-02`（`WindowGestureTests.m` 稳定性修复边界）**：保持全部 Objective-C 类名与 `test*` 选择器零增删改。`testArticleEdge` 改为中心 `x = 0.5`、`pressForDuration:0.05` 并用有限重试（最多 3 次）配合 `XCTWaiter` 确认 `picture.exists == NO`；`testInertialScroll` 在 3 次重试循环内将 `waitForExistenceWithTimeout` 改为失败即 `[app terminate]; continue;`，仅在循环外断言 `XCTAssertNotNil(report)` 与全部滚动指标。
  - **理由**：`scripts/test-ios.sh` 对 `WindowGestureTests` 的测试方法集合做精确白名单校验；`x = 0.03` 落入系统左边缘手势抑制区，且 `continueAfterFailure = NO` 导致循环内 `XCTAssertTrue` 中止后续重试。
  - **证据**：`platforms/ios/WindowGestureTests.m` 第 53–168 行与 `scripts/test-ios.sh` 第 140–143 行。
  - **被否方案**：新增辅助测试方法（违反方法符号白名单红线）。
  - **返工后果**：若方法选择器集合变化，Phase 1 `test-ios.sh` 直接失败。

- **`D-03`（`scripts/ensure-deps.sh` 陈旧软链自愈规则）**：在早退检查前，若 `-L "$TARGET_ROOT/.deps/$name"` 且 `readlink` 结果（或其规范路径）匹配 `*/_build/*`，或目标不存在/缺 `moon.mod`，跳过早退并重新从工作区/hub 候选路径解析后 `ln -sfn` 重链；真实目录（`! -L`）严格保持不动。
  - **理由**：CI 使用 `actions/checkout` 将上游检出为真实目录，本地 worktree/沙盒可能残留指向 `_build` 临时克隆的软链。
  - **证据**：`evidence/d0/baseline.txt` 复现现行脚本保留 `.../fake/_build/delta` 软链。
  - **被否方案**：无条件覆盖 `.deps/$name`（会破坏 CI 真实检出目录）。
  - **返工后果**：若误删真实目录会导致 CI 上游丢失。

- **`D-04`（`@ui.canvas` 触控自动刷帧接线）**：在 iOS `BasisUIHost.m` 的 `BasisUIHostSink` 方法 `dispatchCanvasPointerForViewId:pointerId:kind:point:`（5 参数实例重载保留给确定性黄金回放）与 Android `BasisUIHost.java` 的 `HostSink` 方法 `dispatchCanvasPointer(int viewId, int pointerId, int kind, double logicalX, double logicalY)` 中，当 `basis_ui_canvas_pointer` 返回值 `flags >= 0` 且开启 `autoFlushInteractiveEvents` 时，调用 `scheduleAutoFlushIfNeeded` 调度主线程合并刷新。
  - **理由**：与 `dispatchPointerKind` / `dispatchPointer` 保持一致的交互刷帧契约；黄金回放关闭 `autoFlushInteractiveEvents`，零回归影响；主线程合并防止高频 `MOVED` 触发同步重入抖动。
  - **证据**：`platforms/ios_ui/BasisUIHost.m` 第 1578–1590 行、`platforms/android_ui/.../BasisUIHost.java` 第 1688–1694 行。
  - **被否方案**：在每次 `ACTION_MOVE` / `touchesMoved` 中同步调用 `tickInstance`（可能在触摸事件重入期触发视图销毁/重建或过度刷帧）。
  - **返工后果**：若测试未等主线程队列排空，可能导致误判；测试中须在派发真实触摸后排空主线程 RunLoop/Looper 而不手动调用 `tickInstance`。

- **`D-05`（零常驻轮询线程安全异步 `wake` 架构）**：
  - **`src/ui/`**：在 `UiCore` 新增 `wake_handler : Ref[(() -> Unit)?]`，在 `UiApp::dispose` 置 `None` 并在 `UiApp::is_clean()` 断言 `wake_handler.val is None`（不计入用户视图 `active_callback_slot_count()` 以免破坏既有黄金与统计基线）。公开 `ViewCtx::request_frame(Self) -> Unit`、`UiApp::request_frame(Self) -> Unit`、`UiApp::set_wake_handler(Self, (() -> Unit)?) -> Unit`，同步更新 `scripts/check-ui-facade.py` 白名单。
  - **`src/ui_native/`（持久化线程安全 C11 wake 注册表）**：因为 `basis_ui_install` 仅在单次同步 UI 线程调用期间安装并立即清零，且 MoonBit Perceus RC 严禁跨线程访问，持久化 wake 注册表放在 `src/ui_native/stub.c` 中用 `pthread_mutex_t` 保护（支持多实例槽位、动态扩容或安全上限）。导出 C 函数：
    - `typedef void (*BasisUiWakeFn)(void *context, int32_t instance);`
    - `void basis_ui_register_wake(int32_t instance, BasisUiWakeFn wake, void *context);`
    - `void basis_ui_unregister_wake(int32_t instance);`
    - `int32_t basis_ui_request_frame(int32_t instance);`（线程安全：持锁查找已注册的 `(wake, context)` 并在锁内调用非阻塞 `wake(context, instance)`，返回 `1` 表示已派发、`0` 表示未注册/无效实例；因 `unregister` 同步等待在途 `wake` 返回，彻底杜绝销毁竞态 UAF）。
    - `entry.mbt` 通过 `extern "C" fn request_frame_native(instance : Int32) -> Int32 = "basis_ui_request_frame"` 与 `extern "C" fn unregister_wake_native(instance : Int32) -> Unit = "basis_ui_unregister_wake"` 接入：`mount` 成功后 `app.set_wake_handler(Some(() => ignore(request_frame_native(id))))`，`dispose` 时置 `app.set_wake_handler(None)` 并调用 `unregister_wake_native(instance)`。
    - 同步更新 `scripts/check-ui-abi.py` 预期符号集合（`basis_ui_register_wake`、`basis_ui_unregister_wake`、`basis_ui_request_frame` 等）。
  - **C11 宿主**：`basis_ui_host_t` 记录原子 `wake_count`/`wake_pending` 并在 `roundtrip` 中验证 MoonBit `ctx.request_frame()` 与 C 多线程 `pthread` 并发调用 `basis_ui_request_frame` 合并及 `dispose` 后安全返回 `0`。
  - **iOS 宿主**：`BasisUIHost` 在绑定/卸载实例及 `deinitPool`/`dealloc` 时调用 `basis_ui_register_wake`/`basis_ui_unregister_wake`；`ios_wake_cb` 通过 `_Atomic int32_t _wakeScheduled` 做无锁合并并 `dispatch_async(dispatch_get_main_queue(), ...)`（捕获 `__weak` 宿主，执行前清零标志并校验 `activeInstance == instance && !_disposed` 后调用 `tickInstance`），不引入 `CADisplayLink` 或常驻轮询。
  - **Android 宿主**：`bridge_ui.c` 在 `nativeCreateHost` 缓存 `JavaVM *g_jvm` 与 `mid_on_wake`（`void onWake(int)`），新增 `nativeRegisterWake`/`nativeUnregisterWake`（或由 `nativeCreateHost`/`nativeBindWake`/`nativeDestroyHost` 维护）及 `nativeRequestFrame(int instance)`；`android_wake_cb` 从任意线程通过 `GetEnv`/`AttachCurrentThread` 提升 `jweak owner` 为临时局部引用调用 `onWake(instance)` 并清理局部引用/分离线程；同步补齐 `platforms/android_ui/check/jni.h` 与 `scripts/check-ui-jni.py`。Java 侧 `BasisUIHost.onWake` 通过 `AtomicBoolean` + `mainHandler.post` 合并同帧多次唤醒为 1 次 `tickInstance`，并在宿主销毁或实例不匹配时安全忽略；`scheduleAutoFlushIfNeeded` 复用同一主线程合并机制避免重复刷新。
  - **理由**：完全遵守「不跨线程共享 MoonBit 对象图」非目标，保证帧间任意后台线程可安全唤醒，且无 60Hz 空转与 UAF。
  - **被否方案**：把 wake 放进临时 `BasisUiCallbacks`（帧间已被清零无法唤醒）；从后台线程直接调 MoonBit 导出函数（违反单线程 Perceus RC 内存安全）。
  - **返工后果**：若 ABI/JNI 签名变更，需同步更新 `abi.h`、`stub.c`、`check-ui-abi.py`、`bridge_ui.c`、`UiNative.java`、`check-ui-jni.py`。

- **`D-06`（控制器重复绑定与延迟卸载防误擦除）**：
  - `src/ui/canvas.mbt` `CanvasViewBuilder::controller`：绑定新控制器前，若 `c.controller_binding_ref` 已有 `Some(old_ref)` 且 `!physical_equal(old_ref, ctrl.binding)`，仅在 `old_ref.val` 仍指向当前 `c`（`physical_equal(b.record, c)`）时将其置 `None`。
  - `CanvasController`（`src/ui/canvas.mbt`）、`NavController` 与 `BottomSheetController`（`src/ui/navigation.mbt`）三处 `on_cleanup` 均在置 `r.val = None` 前检查 `physical_equal` 确认控制器当前仍绑定到正在销毁的实例，防止 `departing_overlays` 延迟清理误擦除同事务复用后的新实例绑定。
  - **理由**：全量审计 `src/ui/` 确认此三者为全部控制器人口；`physical_equal` 在三后端均已验证可用。
  - **证据**：`src/ui/canvas.mbt` 第 857–863、1164–1175 行；`src/ui/navigation.mbt` 第 704–710、935–941 行。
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

- **`D-10`（Android `BasisUIActivity` 配置变更重建热重连）**：使用原生 `Activity.onRetainNonConfigurationInstance()` / `getLastNonConfigurationInstance()` 保留 `RetainedSession(instanceId, oldHost, nextHostGen)`。在 `onRetainNonConfigurationInstance()` 发生时，立即解除旧视图与监听器（`oldHost.detachForReconnect()` 销毁旧 View 树并清空 `rootContainer` 引用，避免泄漏旧 Activity），`onDestroy()` 见 `isChangingConfigurations() == true` 且已保留时不调用 `disposeInstance`；新 Activity 在 `mountIfNeeded()` 取得布局尺寸后，调用 `oldHost.reconnectInstanceExt(instanceId, nextHostGen, ...)` 排空旧文本池、再调用 `oldHost.destroyHost()` 释放旧 C 宿主与 JNI 弱引用，随后创建新 `BasisUIHost(nextHostGen, ...)` 并 `tickInstance(instanceId)`；真退出（`!isChangingConfigurations()`）或重建尚未完成即销毁时正常 `disposeInstance` + `destroyHost`。
  - **理由**：严格遵循 `BasisUIHost.reconnectInstanceExt` 要求「先用旧宿主排空旧文本池并销毁旧宿主，再用新宿主 `tickInstance` 全量同步」的四方文本池协议，做到状态零丢失、旧 Activity 零泄漏、文本池与 JNI 引用双归零。
  - **证据**：`platforms/android_ui/.../BasisUIHost.java` 第 463–507 行。
  - **被否方案**：直接复用静态 `BasisUIHost`（会保留旧 `Context`/视图且违反每代宿主独立文本池协议）。
  - **返工后果**：若未在 `newHost` 挂载前销毁 `oldHost` 会导致文本池句柄或 JNI 弱引用泄漏，由仪器测试的 `jni_leaks == 0` 直接守门。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 已退休 | `moon test` 串行执行参数名称及是否影响 `--outline` 故障注入 | `D-01` | 立项期已用 `moon test --help` 与实测 `moon test --no-parallelize --target native ./src/ui ./src/ui_native`（44/44，`3s`）验证退休 |
| `R-02` | 已退休 | C11 `<pthread.h>` + `<stdatomic.h>` 在严格编译标志下可移植性及 `check/jni.h` 可修改性 | `D-05` | 立项期已实测编译运行通过并确认 `platforms/android_ui/check/jni.h` 属 Phase 2 范围而退休 |
| `R-03` | 已退休 | `src/ui/` 是否存在除三类控制器外的同类控制器以及 `physical_equal` 可用性 | `D-06` | 立项期全仓检索确认仅三类控制器且 `physical_equal` 已在 `src/app/` 实测使用而退休 |
| `R-04` | 开放 | Android NDK 27 `<jni.h>` 跨线程 `AttachCurrentThread` 精确 C 签名及 API 35 模拟器真实系统返回 / `ActivityScenario.recreate()` / `BottomSheet` 触控行为 | `D-05`、`D-07`–`D-10` | 在 M-02 完成后推送草稿 PR 触发 `ubuntu-24.04` API 35 模拟器 CI，M-03 收敛至全绿；若 NDK 签名或系统返回注入方式有差异则在分支内调整并复跑 CI |
| `R-05` | 开放 | `scripts/test-moon.sh` 与 `WindowGestureTests.m` 改动对锁定 `scripts/test-host-failures.sh` 和 Phase 1 `scripts/test-ios.sh` 白名单的影响 | `D-01`、`D-02` | 在 M-01 与 M-02 本地运行完整 7/7 `bash scripts/ci.sh`（含 `test-host-failures.sh` 与全量 iOS Phase 1/2 测试）验证退休 |

## 5. 验收契约

### 契约 `K-01`（对应核心目标 1：CI 竞态与 `.deps` 自愈）
- **适用条件**：仓库工作树或干净克隆，已运行 `ensure-deps.sh`。
- **应有结果**：`scripts/test-moon.sh` 串行输出零交错且通过 `test-host-failures.sh`；`WindowGestureTests.m` 方法选择器零变化且 Phase 1 iOS 测试全绿；`ensure-deps.sh` 自愈 `_build` 软链且不动真实目录。
- **结束依据**：以下全部命令退出码 `0` 且无未知/跳过项。
- **人口的权威来源**：仓库全部 MoonBit 测试包、Phase 1 iOS `WindowGestureTests` 编译符号集、`test-host-failures.sh` 全部故障注入用例、`ensure-deps.sh` 三上游依赖项（`delta`/`layout`/`locus`）。
- **信任基**：MoonBit 工具链、Xcode/iOS Simulator、仓库既有 `test-host-failures.sh` 与 `test-ios.sh` 门禁。
- **未知即失败**：任何测试发现/执行数量不一致、未知方法符号或未预期故障退出均失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行 `bash scripts/ci.sh` + 临时目录自愈校验；负向由 `scripts/test-host-failures.sh`（含 `zero MoonBit tests` 注入）验证门禁能拒绝零测试/缺失符号，并用指向 `_build` 的假软链验证修复前保留、修复后自愈。
- **立项真实切片运行**：`moon test --no-parallelize --target native ./src/ui ./src/ui_native` → `passed=44 failed=0 unknown=0`（单位成本：`3s` / 44 用例 ≈ `0.07s`/用例）；`ensure-deps.sh` 负向切片确认修复前保留 `.../fake/_build/delta`（证据：`evidence/d0/baseline.txt`）。

### 契约 `K-02`（对应核心目标 2：画布触控自动刷帧、线程安全 `wake` 与控制器零泄漏）
- **适用条件**：`src/ui/`、`src/ui_native/`、C11 宿主、iOS 宿主、Android 宿主构建完成。
- **应有结果**：无手动 `tickInstance` 的真实画布触控自动重绘；跨线程并发 `wake`/`basis_ui_request_frame` 合并为单帧 `flush`、无常驻轮询、销毁后安全忽略；三类控制器重复绑定与同事务复用延迟清理后 `is_clean()`/`is_strictly_clean()` 与 200 轮压测零泄漏；门面/ABI/JNI 零越界泄漏。
- **结束依据**：三后端 `moon check --deny-warn` & `test-moon.sh`、`check-ui-facade.py`（正负变异）、`check-ui-abi.py`、`check-ui-jni.py`、`test-ui-native.sh`（Release + ASan/UBSan + iOS Simulator XCTest）及远端 `ubuntu-24.04` API 35 `build-android-ui.sh test` 全部通过且三套黄金轨迹四端 `exact_match=1`。
- **人口的权威来源**：`src/ui/pkg.generated.mbti` 导出符号全集、`src/ui_native/*.mbt` ABI 声明全集、`UiNative.java` JNI 声明全集、iOS `BasisUIHostTests` 与 Android `BasisUIHostInstrumentedTest` 全部编译测试方法。
- **信任基**：MoonBit 三后端编译器、Clang ASan/UBSan、CoreText/UIKit、Android ART/Views/NDK 27、既有黄金对账脚本。
- **未知即失败**：`check-ui-facade.py`、`check-ui-abi.py`、`check-ui-jni.py`、iOS/Android 测试发现脚本对任何未登记符号或测试均立即失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向全量门禁 + 负向对照（`check-ui-facade.py --self-test-mutations`；新增测试在修复前复现失败、修复后通过）。
- **立项真实切片运行**：`check-ui-facade.py`（`ui_methods=366 leaked=0 unknown=0`）+ `test-ui-native.sh --c11-only`（`exports=10 callbacks=5`、3 套黄金 `exact_match=1`、200 轮 Release+ASan `clean=1`，耗时 `13s`）+ `check-ui-jni.py`（`methods=37 callbacks=4 failed=0 unknown=0`）（证据：`evidence/d0/baseline.txt`）。

### 契约 `K-03`（对应核心目标 3：Android 宿主生命周期闭环与 PR+CI 合入 `main`）
- **适用条件**：分支合并最新 `origin/main` 后开启/转正 PR 并在 GitHub Actions 三平台运行。
- **应有结果**：Android API 35 模拟器实测通过真实系统返回（出栈/关抽屉不退出 Activity + 栈底放行 + API 30–33 回退逻辑校验）、Edge-to-Edge 防双算标志校验、`BottomSheet` 子控件下滑拦截关闭与轻点空白零虚假事务、`ActivityScenario.recreate()` 热重连 `reconnectInstanceExt` 状态零丢失与真退出零 JNI 泄漏；远端 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三作业全绿；PR 合入 `main` 且验收者在 `origin/main` 干净克隆上复验通过。
- **结束依据**：`gh pr checks --watch` 全部作业 `pass`、`gh pr merge --merge` 成功、验收者在 `origin/main` 干净克隆上运行 `bash scripts/ci.sh` 全绿并核验 Phase 1 零越界与远端 CI 记录。
- **人口的权威来源**：GitHub Actions `.github/workflows/ci.yml` 全部 3 个矩阵作业、`platforms/android_ui` 全部单测与仪器测试方法、`git diff origin/main` 全部改动文件集合。
- **信任基**：GitHub Actions 托管运行器、Android API 35 模拟器镜像、本地 macOS iOS Simulator。
- **未知即失败**：任何矩阵作业未注册/跳过/失败、测试数量少于编译方法数或 Phase 1 锁定文件被修改均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：本地严格 C11/JNI 编译校验 + 远端三平台真机 CI 实测 + 干净克隆独立终验。
- **立项真实切片运行**：本机 Android JNI C11 严格编译与 `check-ui-jni.py` 符号校验通过（`methods=37 callbacks=4 failed=0 unknown=0`，耗时 `<1s`；证据：`evidence/d0/baseline.txt`）。

## 6. 圈计划

全局进度量：`remaining-reqs(down): 11`（对应 `REQ-01..REQ-11` 未通过独立验收的条目数；每圈验收后按实测通过条数递减至 `0`）。

### `M-01`：CI 竞态、`.deps` 自愈、控制器零泄漏与 MoonBit/C11 线程安全 `wake` 竖切
- **可观察结果**：`test-moon.sh` 串行化保留 `--outline`；`WindowGestureTests.m` 方法体加固；`ensure-deps.sh` 自愈 `_build` 软链；三类控制器重复绑定与同事务延迟清理零泄漏；`src/ui/` + `src/ui_native/` + C11 线程安全 `wake` 端到端跑通（含多线程 `pthread` 并发合并与销毁后安全忽略）。
- **覆盖要求**：`REQ-01`、`REQ-02`、`REQ-03`、`REQ-05`（MoonBit/C-ABI/C11 竖切）、`REQ-06`。
- **前置里程碑**：无（首个竖切里程碑）。
- **验收命令**：
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`
  - `moon check --deny-warn --target native ./src ./src/app ./src/ui_wire ./src/ui ./src/ui_demos ./src/button_native ./src/ui_native` 及 js/wasm-gc 同构检查
  - `bash scripts/test-moon.sh --target native ...`（及 js/wasm-gc）
  - `bash scripts/test-ui-native.sh --c11-only`（含 `check-ui-abi.py`、3 套黄金 `exact_match=1`、200 轮 Release+ASan/UBSan、多线程 wake 实测）
  - `ensure-deps.sh` `_build` 软链自愈正负对照脚本
- **退休风险**：部分推进 `R-05`（`test-moon.sh` 与 `WindowGestureTests.m` 在 M-02 全量 `ci.sh` 完全退休）。
- **进度量**：`remaining-reqs(down)`，预期 `11 -> 7`（`REQ-01/02/03/06` 闭合，`REQ-05` 待双端宿主闭合）。
- **估算圈数**：`1` 圈（依据：立项切片 Moon 3s + C11 13s，改动面清晰且无外部模拟器阻塞）。
- **量反映不了的完成条件**：Phase 1 锁定文件（除授权两处）零改动；`WindowGestureTests.m` 方法名集合与基线完全一致。
- **初始步划分**：
  - `M-01-S1`：一次性落地 `REQ-01`、`REQ-02`、`REQ-03`、`REQ-06` 及 `REQ-05`（MoonBit + C-ABI + C11），通过全部 M-01 验收命令并提交推送检查点。

### `M-02`：iOS & Android 真机画布自动刷帧、线程安全 `wake` 与 Android 系统宿主生命周期闭环
- **可观察结果**：iOS 与 Android 均实现无手动 `tickInstance` 的真实画布触控自动刷帧与跨线程合并 `wake`；Android 完成系统返回（API 34+ 预测返回 + API 30–33 回退 + Manifest 主题/配置）、Edge-to-Edge 防双算、`BottomSheet` 子控件下拉拦截与零虚假事务、配置变更重建 `reconnectInstanceExt` 状态零丢失；本机 7/7 `bash scripts/ci.sh` 全绿并开启草稿 PR 启动远端 API 35 模拟器 CI。
- **覆盖要求**：`REQ-04`、`REQ-05`（全端闭合）、`REQ-07`、`REQ-08`、`REQ-09`、`REQ-10`。
- **前置里程碑**：`M-01`。
- **验收命令**：
  - `bash scripts/ci.sh`（本机完整 7/7，含 `test-ios.sh`、`test-ios-ui.sh`、`test-host-failures.sh`、`check-ui-jni.py` 严格 C11/JNI 编译）
  - 开启草稿 PR 并检查 GitHub Actions 已触发
- **退休风险**：`R-05`（本机全量 `ci.sh` 含 `test-host-failures.sh` 与 Phase 1 `test-ios.sh` 通过）。
- **进度量**：`remaining-reqs(down)`，预期 `7 -> 1`（`REQ-04/05` 完全闭合，Android `REQ-07..10` 待 M-03 远端 API 35 模拟器真机实测最终确认，或 `M-02-S1` 闭合 `REQ-04(iOS)/REQ-05(iOS)`、`M-02-S2` 完成 Android 代码+本地 7/7 `ci.sh`）。
- **估算圈数**：`2` 圈（`M-02-S1` iOS 1 圈 + `M-02-S2` Android + 全量 `ci.sh` 1 圈）。
- **量反映不了的完成条件**：iOS 新增真实 `UITouch` 无手动 `tick` 测试与跨线程 `wake` 合并测试被 `test-ios-ui.sh` 发现并全部通过；Android 新增仪器测试符合 `build-android-ui.sh` `@Test public void <name>()` 发现正则且 `check-ui-jni.py` 100% 符号匹配；无 60Hz 常驻轮询定时器。
- **初始步划分**：
  - `M-02-S1`：实现 iOS 画布触控自动刷帧与线程安全 `wake` 合并（`BasisUIHost.{h,m}`、`BasisUIHostTests.m`），通过 `bash scripts/test-ui-native.sh`（含真 iOS Simulator XCTest）并提交检查点。
  - `M-02-S2`：实现 Android 画布触控自动刷帧、JNI/Java 线程安全 `wake` 合并、Manifest/主题/返回兼容、Edge-to-Edge、`BottomSheet` 子控件拦截、Activity 配置变更重建热重连与完整单元/仪器测试，跑通本机 7/7 `bash scripts/ci.sh`，推送分支并开启草稿 PR 触发远端 CI。

### `M-03`：远端三平台 CI（含 Android API 35 模拟器）全绿收敛与合入 `main`
- **可观察结果**：分支合并最新 `origin/main`，本机 7/7 `bash scripts/ci.sh` 全绿，PR 转正并通过 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器全部检查（含全部新增 Android 仪器测试与三套黄金轨迹四端 `exact_match=1`），经 `gh pr merge mobile-interactive-wake-back-and-ci --merge` 合入 `main`，且验收者在 `origin/main` 干净克隆上完成最终核验。
- **覆盖要求**：`REQ-07`–`REQ-10`（远端真机行为终验）、`REQ-11`。
- **前置里程碑**：`M-02`。
- **验收命令**：
  - `git fetch origin && git merge --no-edit origin/main`
  - `bash scripts/ci.sh`
  - `gh pr checks mobile-interactive-wake-back-and-ci --watch`（三平台全绿）
  - `gh pr merge mobile-interactive-wake-back-and-ci --merge`（不传 `--delete-branch`）
  - 验收者在 `origin/main` 干净克隆上执行 `DELTA_DIR=... LAYOUT_DIR=... LOCUS_DIR=... bash scripts/ensure-deps.sh && bash scripts/ci.sh` + 核对三平台远端 CI 日志与 `git diff` 范围边界
- **退休风险**：`R-04`（Android NDK 27 + API 35 模拟器真机实测全绿退休）。
- **进度量**：`remaining-reqs(down)`，预期 `1 -> 0`（或 `5 -> 0`，取决于 `REQ-07..10` 在远端 API 35 模拟器实测后正式闭合）。
- **估算圈数**：`1–2` 圈（含 1 圈预留缓冲用于吸收远端 API 35 模拟器首次运行可能暴露的细微差异）。
- **量反映不了的完成条件**：`git merge-base --is-ancestor mobile-interactive-wake-back-and-ci origin/main`（合入后代码提交已在 `origin/main`）；未删除分支；Phase 1 锁定文件零改动；`.deps/*` 零污染。
- **初始步划分**：
  - `M-03-S1`：同步 `origin/main`、转正 PR、等待远端三平台 CI 全绿（如有失败在本步收敛修复）、合并 PR 到 `main`。

## 7. 估算与硬预算

- **预计总圈数 `C = 5`**（M-01: 1 圈，M-02: 2 圈，M-03: 1 圈 + 1 圈远端 Android CI 收敛缓冲）。
- **单位成本依据**：
  - 立项实测：MoonBit `src/ui` + `src/ui_native` 切片 `3s`；C11 往返 + ABI + 3 套黄金 + 200 轮 Release/ASan 切片 `13s`；Android JNI C11 严格校验 `<1s`。
  - 经验假设（首次运行后在验收中校核）：单步工作者墙钟约 `5–15 min`（含编译、编码与本地门禁），单圈验收（干净克隆 + 受影响门禁 / 全量 `ci.sh`）约 `4–8 min`，远端三平台 GitHub Actions CI 单次等待约 `10–15 min`。
  - 下一次核对点：`M-01-S1` 验收完成后核对实测墙钟与 `C`。
- **硬预算与不可放宽约束**（来自 Task「价值判断」与「任务特定说明」）：
  - 付费验证上限：`0 美元`（已用量：`0 美元`）。
  - 残余容忍：`0`。
  - Phase 1 业务与协议代码锁定红线（除授权两处）；`.deps/{delta,layout,locus}` 严格只读；队列文档不在本 worktree 改动。
