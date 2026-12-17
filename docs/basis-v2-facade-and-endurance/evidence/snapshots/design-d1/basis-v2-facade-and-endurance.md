```text
status: 立项中
design-round: 1/3
cycle: 0/6
current-milestone: M-01
milestones: 0/4
risks: 2/4
progress: m01_missing_checks(down): 3
reentries: 0
next-step: 再设计（d1）：修复 B-01..B-04 并补足验证后重审
```

# 设计文档：basis v2 公开门面收口、200 轮高压长稳与开发文档

## 1. 背景与基线

- **仓库基线**：主分支 `main`，起始提交 `3d9cc3c7dd5d3e21598b64797905f5914a0a05aa`，工作树干净。
- **工具链与只读上游锁定提交**（与 `.github/workflows/ci.yml` 100% 一致）：
  - `moon 0.1.20261207 (454d7df 2026-12-07)` / `moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`
  - `.deps/delta`: `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`
  - `.deps/layout`: `aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`
  - `.deps/locus`: `116f929ff7db6be05f254072a23500578aa8f9cd`
- **基线实测事实**（证据：`evidence/d0/facade-audit-baseline.txt`、`evidence/d0/unit-costs.txt`、`evidence/d0/exp-e01-e02.txt`）：
  1. `src/pkg.generated.mbti` 仅导出 `version()`；`src/app/pkg.generated.mbti` 保留 8 个既有根函数（`adaptive`、`article`、`canvas`、`counter`、`document`、`editor`、`pairs`、`windowed`）。
  2. `src/ui/pkg.generated.mbti` 当前暴露 `32` 项测试/黄金/内部泄漏符号：`11` 个顶层公开函数（`showcase_card_root`、`list_editor_golden_root`、`list_editor_scale_50k_root`、`nav_canvas_golden_root`、`run_*_golden_trajectory`、`*_golden_expected_json`、`render_canvas_full_reference`）、`14` 个黄金/演示类型（`Golden*`、`NavCanvasGolden*`、`ListEditorItem`、`NavCanvasCardItem`）与 `7` 个黄金/原始测试方法（`Golden*::to_canonical_json`、`NavCanvasGoldenTrajectory::to_canonical_json`、`VirtualMobileHost::capture_view_snapshots`、`UiApp::dispatch_event_bytes`、`UiApp::canvas_pointer_raw`）。
  3. 上述 6 个演示/黄金文件对 `src/ui/` 内部私有成员依赖数为 `0`，可直接无环拆离至独立同构包 `src/ui_demos/`。
  4. `scripts/test-ui-native.sh --c11-only` 基线通过（`9.44s`，`moonbit_init=1`，常规与 ASan/UBSan 及 Q-01/Q-02/Q-03 三份黄金 `exact_match=1`）。
  5. `E-01` 实证 `src/moon.pkg` 仅在 `for "test"` 引入 `"fluxionlab/basis/ui"` 并向 `README.mbt.md` 追加零 `ignore(` `.mount()` doctest 时，`src/pkg.generated.mbti` 零字节变化且三后端（`native`/`js`/`wasm-gc`）`10/10` 通过。
  6. `E-02` 实证 200 轮 50,000 行可变高虚拟编辑列表 + 嵌套卡片 + 导航 + 抽屉 + 画布 + 拒帧恢复 + 回调捕获在三后端全部通过且极速完成（`native` `3.88s`、`js` `2.12s`、`wasm-gc` `1.47s`），每轮严格清理归零。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重 | 确立方式 |
|---|---|---|
| 核心目标 1 / `R-01` | 核心目标 1 | `scripts/check-ui-facade.py` + `scripts/ci.sh`（`check-canvas.py`、`check-jni.py`、`test-host-failures.sh`、`git diff` 核验 Phase 1 锁定路径零修改、`src/` 仅 `version()`、`src/app/` 8 根零变化） |
| 核心目标 1 / `R-02` | 核心目标 1 | `scripts/check-ui-facade.py` 全量扫描 `src/ui/pkg.generated.mbti` 公开符号（带未知即失败）确认 `32 -> 0` 泄漏、17 个顶层构建器与 10 个 Builder 类型均有 `.mount() -> Unit` & `.handle() -> ViewHandle`、`src/ui/` & `src/ui_demos/` & `README.mbt.md` 非注释 `ignore(` 为 `0`；同步更新 Q-01/Q-02/Q-03 黄金对账脚本并 100% 通过 |
| 核心目标 1、3 / `R-03` | 核心目标 1、3 | 保留单一 `foreign_library` 入口 `src/ui_native/` 并提供 `scripts/build-ui-root.sh` + `docs/ui-v2/run.md`，验证可替换为任意业务 `(@ui.ViewCtx) -> Unit` 根（不改 C11/UIKit/JNI/Java），`check-ui-abi.py` 确认 `moonbit_init == 1` 与全量 `#borrow` |
| 核心目标 2 / `R-04` | 核心目标 2 | `src/ui_demos/endurance_demo.mbt` 构建真实复合压测根（嵌套卡片 + 50,000 行可变高虚拟编辑列表 + `navigation_stack` 推入弹出 + `bottom_sheet` + `@locus` `canvas_view` + 拒帧恢复），用户回调故意捕获含组件 `ViewHandle` `Ref`、控制器（持有 `UiCore`）与 50,000 行 `RxList` 的真实 Perceus RC 环诱饵；连续 200 轮交替正常销毁与无下一帧直接退出 |
| 核心目标 2 / `R-05` | 核心目标 2 | 三后端 `scripts/test-moon.sh` + C11 `basis_ui_roundtrip`（常规 Release 预热后多窗口实时 RSS 稳态断言 + ASan/UBSan 双模式）+ iOS Simulator `BasisUIHostTests`（真实 UIKit/CoreText 200 轮）+ Android API 35 `BasisUIHostInstrumentedTest`（真实 View/StaticLayout/JNI 200 轮）全部归零且纳入 `scripts/ci.sh` |
| 核心目标 3 / `R-06` | 核心目标 3 | `README.mbt.md`（保留 `'readme: workspace baseline'` 与 `'readme: press and close three business roots'`，新增 `@ui` 零 `ignore(` `.mount()` doctest）、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 同步更新并经 `moon fmt --check` 与三后端 `test-moon.sh` 验证 |
| 核心目标 3 / `R-07` | 核心目标 3 | 独立干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件业务根（0 `ignore(`），编译单一 `--release` 归档（`moonbit_init == 1`），跑通三后端 README doctest、C11 交互与本机 iOS Simulator 测试 |
| 核心目标 1–3 / `R-08` | 核心目标 1–3 | 本机完整 `bash scripts/ci.sh`（7/7 阶段零警告通过），推送最终代码检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35）三作业全部 `SUCCESS`；`.deps/*` 零污染 |

**完成定义**：全部核心目标验收契约（`K-1`、`K-2`、`K-3`）通过，全部风险（`R-01..R-04`）退休，全部里程碑（`M-01..M-04`）标 `已完成`。

## 3. 决定登记

### D-01：拆分同构测试/演示包 `src/ui_demos/` 以收口 `src/ui/` 公开门面
- **结论**：新建同构子包 `src/ui_demos/`（`fluxionlab/basis/ui_demos`，依赖 `fluxionlab/basis/ui`、`ui_wire`、`delta`、`layout`、`locus`，无任何 native 依赖，在 `native`/`js`/`wasm-gc` 三后端编译测试）。将 `showcase.mbt`、`list_editor_demo.mbt`、`nav_canvas_demo.mbt`、`golden.mbt`、`list_editor_golden.mbt`、`nav_canvas_golden.mbt`、三份黄金回归测试、`render_canvas_full_reference` 及新增 200 轮高压长稳演示与测试 `endurance_demo.mbt` / `endurance_test.mbt` 迁入 `src/ui_demos/`。从 `src/ui/` 移除全部 32 项泄漏符号：11 个顶层演示/黄金函数、14 个黄金/演示结构体、5 个黄金方法（含 `VirtualMobileHost::capture_view_snapshots`，改为 `src/ui_demos/` 自由函数）以及 `UiApp::dispatch_event_bytes` 与 `UiApp::canvas_pointer_raw`。为 `src/ui_native/` 同步画布指针桥接提供类型安全的 `ViewHandle::from_id(Int32) -> ViewHandle`（或 `UiApp::canvas_pointer` 接收 `ViewHandle` + `CanvasPointerKind`，由 `src/ui_native/entry.mbt` 用 `CanvasPointerKind::from_code` 解码后调用）。
- **理由**：`src/ui/` 顶层公开值收敛为纯净的 17 个通用组件构建器（`column`/`row`/`stack`/`box`/`text`/`static_text`/`button`/`static_button`/`image`/`image_reactive`/`scroll_view`/`virtual_list`/`text_field`/`multiline_text_field`/`navigation_stack`/`bottom_sheet`/`canvas_view`），彻底消除测试/黄金/原始编码偏移泄漏；同时 `src/ui_native/` 导入 `src/ui_demos/` 即可继续向 C11/iOS/Android 测试宿主提供内置回归根（`root_kind 0..4`），且三份既有黄金 JSON 逐字节不漂移。
- **证据位置**：`evidence/d0/facade-audit-baseline.txt`（0 私有符号依赖核实、32 项待清符号清单）。
- **被否替代方案**：(a) 在 `src/ui/` 中将黄金函数改名为 `_internal_*`（仍留在 `pkg.generated.mbti`，违反零测试钩子泄漏）；(b) 把演示根直接写死在 `src/ui_native/`（无法在 `js`/`wasm-gc` 同构后端运行黄金与 200 轮三端对账）。
- **返工后果**：若 `src/ui/` 仍遗留测试钩子或造成包循环依赖，需调整 `src/ui`、`src/ui_demos`、`src/ui_native` 依赖边及所有测试导入。

### D-02：结构性门面判定器 `scripts/check-ui-facade.py`（未知即失败 + 负向变异资格化）
- **结论**：新增 `scripts/check-ui-facade.py` 并接入 `scripts/ci.sh`（阶段 2 `.mbti` 校验之后）。该脚本直接解析 `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti` 与 `src/ui/pkg.generated.mbti` 全体公开项：
  1. `src/` 仅允许 `pub fn version() -> String`，任何新增公开值/类型即失败；
  2. `src/app/` 保留精确 8 个既有根函数；
  3. `src/ui/` 顶层公开值必须**精确等于** 17 个正交通用构建器集合，禁止任何未分类的顶层函数或含 `golden`/`showcase`/`list_editor`/`nav_canvas`/`endurance`/`fixture`/`debug_hook`/`_raw`/`dispatch_event_bytes`/`capture_view_snapshots`/`render_canvas_full_reference` 的公开符号（未知顶层值/类型一律判 `unknown > 0` 并失败）；校验全部 10 个 Builder 类型均同时提供 `.mount(Self) -> Unit` 与 `.handle(Self) -> ViewHandle`；
  4. 扫描 `src/ui/`（非测试源码）、`src/ui_demos/`（演示蓝图源码）与 `README.mbt.md` 中的 `@ui` 代码块，强制非注释 `ignore(` 为 `0`；
  5. 提供 `--self-test-mutations` 模式，构造 ≥5 类负向变异（注入未授权顶层符号、注入 `*_golden_*` 泄漏、删去某 Builder `.mount()`、向 `src/ui` 注入 `ignore(`、篡改 `src/` 导出）证明全拒。
- **理由**：以生成的 `.mbti` 作为唯一结构性权威人口，防止任何未来改动静默污染公开门面。
- **证据位置**：`evidence/d0/facade-audit-baseline.txt`。
- **被否替代方案**：仅靠人工阅读审查 `.mbti`（不符合概念 2，无法自动拦截回归）。
- **返工后果**：若判定器误放过未知符号或依赖手写名单不完备，需修补解析器并在 `M-01` 重跑负向变异。

### D-03：200 轮高压长稳蓝图与真实 Perceus RC 强引用环诱饵及 RSS 稳态口径
- **结论**：在 `src/ui_demos/endurance_demo.mbt` 定义 `endurance_composite_root(ctx : @ui.ViewCtx) -> Unit`（`src/ui_native` 注册为 `select_root(4)`，零 `ignore(`）。每轮同时挂载并驱动：
  1. 嵌套圆角阴影卡片 + 响应式标题/按钮；
  2. `50,000` 行可变高 `virtual_list`（每行含头像/标题/可编辑 `text_field`，复用意图构建的不可变 50,000 项只读种子阵列在每轮实例化全新 `@delta.RxList` 与 Fenwick 高度树，保证每轮完整分配并释放 50,000 行索引且单轮耗时维持 `~10–20 ms`）；
  3. `navigation_stack` 推入详情页 + `bottom_sheet` 打开/关闭 + `@locus` `canvas_view` 多元素绘制与同步指针交互 + 宿主拒帧与重同步恢复；
  4. **真实 Perceus RC 闭包自捕获环诱饵**：在卡片按钮 `on_press`、列表行 `text_field` `on_change`、抽屉按钮 `on_press`、画布 `on_pointer` 中同时捕获 `Ref[@ui.ViewHandle]`、`NavController` / `BottomSheetController` / `CanvasController`（内部持有 `UiCore` 强引用）及 `50,000` 行 `RxList` 引用，构成真实的 `UiCore -> callback_slot -> closure -> Ref/Controller/RxList -> UiCore` 强引用环；一旦 `OwnerScope::on_cleanup` 遗漏任何槽位清零，每轮将永久泄漏整棵 `UiCore` 与 50,000 行数据，200 轮在 C11 上立刻造成数百 MB 级线性 RSS 增长；
  5. **双退出路径覆盖**：偶数轮执行完整画布抬手 + 导航弹出 + 正常 `dispose`，奇数轮在活动抽屉 + 活动画布指针捕获状态下**无下一帧直接 `dispose`**；
  6. **C11 RSS 稳态校验口径**：在 `platforms/shared/basis_ui_roundtrip.c` 中用跨平台条件编译读取当前实时常驻内存（macOS 使用 `mach_task_basic_info`，Linux 解析 `/proc/self/statm` resident pages × `sysconf(_SC_PAGESIZE)`），在第 `40, 80, 120, 160, 200` 轮采样。在非 ASan Release 模式下强制断言：
     - 预热后（第 40 轮 → 第 200 轮）净增长 `rss_200 - rss_40 <= max(16 MiB, 0.25 * rss_40)`，且不得出现 `rss_40 < rss_80 < rss_120 < rss_160 < rss_200` 同时每次增幅均超过 `1 MiB` 的持续单调线性泄漏；
     - 在 ASan+UBSan 模式下（因 ASan quarantine 延迟回收不以 RSS 判定），强制断言 0 内存错误/UB 且每轮及终态 `active_views == 0`、`active_callback_slots == 0`、`active_text_pool == 0`、`pool_violations == 0`、`is_clean() && is_strictly_clean()`；
  7. **iOS & Android 200 轮**：`BasisUIHostTests.m` 与 `BasisUIHostInstrumentedTest.java` 均运行真实原生 `UIView`/CoreText 与 Android `View`/`StaticLayout`/JNI 的完整 200 轮挂载/交互/销毁，并在每轮及终态断言原生视图表、字形池、JNI 局部/全局引用及 `basis_ui_dispose` 严格归零（iOS 每轮在 `@autoreleasepool` 中执行以反映真实 runloop 释放，Android 避免循环泄漏局部引用且校验 `BasisUIHost` / `BasisTextPool` 活跃计数归零）。
- **理由**：`E-02` 已实测 200 轮 50,000 行三后端耗时仅 `1.5–3.9s`，完全满足 iOS Simulator 180s 单测超时与 Android API 35 模拟器预算，同时具备极强的真实 Perceus RC 环泄漏判别力。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`。
- **被否替代方案**：(a) 只用小列表（如 100 行）跑 200 轮（违反 Task 明文要求的 50,000 行虚拟编辑列表）；(b) 仅捕获 `Int32` 裸 `ViewHandle` 不捕获 `Controller`/`RxList`（无法构成真正的 Perceus RC 对象环，判别力不足）。
- **返工后果**：若 200 轮耗时超 iOS/Android 模拟器超时或 RSS 口径受平台分配器抖动误报，需在 `M-02` 调整采样窗口或批量 GC/池化策略。

### D-04：单一 `foreign_library` 可替换业务根模板与文档收口（保留既有 README doctest 名称）
- **结论**：
  1. `README.mbt.md` 严格保留 `'readme: workspace baseline'` 与 `'readme: press and close three business roots'` 两个既有 doctest 名称，其后新增 `src/ui/` 零 `ignore(` `.mount()` 多组件响应式 doctest（验证嵌套容器、按钮递增、条件 `mount_dynamic` 分支切换与 `dispose` 严格清理），`src/moon.pkg` 仅在 `for "test"` 追加 `"fluxionlab/basis/ui"`，保持 `src/pkg.generated.mbti` 仅 `version()`。
  2. 新增 `scripts/build-ui-root.sh`（参考 `scripts/build-button-root.sh` 风格，但面向 Phase 2 `src/ui_native/`）：支持传入自定义 MoonBit 根文件/包路径或默认根，将 `src/ui_native/` 在隔离临时副本编译为单一 `--release` 归档 `_build/hosts/ui_custom/ui_native.{a,c}` 并自动调用 `scripts/check-ui-abi.py` 验证恰好 `1` 个 `moonbit_init` 与全量 `#borrow`，同时可选执行 C11 或 iOS Simulator 自定义根验证（不污染工作树默认入口，或配合文档指导新业务项目直接替换 `src/ui_native/entry.mbt` 默认根一行）。
  3. 同步更新 `docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md` 并新建 `docs/ui-v2/run.md`，提供独立干净克隆替换自定义多组件业务根（零 `ignore(` `.mount()` 风格）的完整端到端命令清单。
- **理由**：与 `scripts/test-moon.sh` 及 Phase 1 既有约定零冲突，同时让新业务项目在干净克隆上按文档即可一键替换业务根并构建单 `moonbit_init` 原生库。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`（`E-01` 已验证 `src/moon.pkg` `for "test"` 与新 README doctest 三后端 10/10 通过且 `src/pkg.generated.mbti` 不变）。
- **被否替代方案**：在 `src/` 根包重新导出 `src/ui/` 符号（违反 Task 边界“保持根包 `src/` 仅导出 `version()`”）。
- **返工后果**：若文档步骤在干净克隆上不可复现，需在 `M-03` 修正文档或脚本并重新在干净克隆复验。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | `src/ui/` 演示/黄金文件是否隐式依赖核心私有符号，`src/moon.pkg` `for "test"` 引入 `fluxionlab/basis/ui` 是否改变 `src/pkg.generated.mbti` 或破坏 `test-moon.sh` | `D-01`、`D-04` | 立项期义务：已通过 `d0` 静态依赖核查（0 私有依赖）与 `E-01` 临时克隆实测（`src/pkg.generated.mbti` 0 变化，三后端 10/10 通过）退休 | 已退休（`d0`） |
| `R-02` | 200 轮 × 50,000 行虚拟编辑列表 + 导航 + 抽屉 + 画布 + 拒帧压测在三后端上的耗时是否会拖垮 CI 或超出 iOS 180s 超时 | `D-03` | 立项期义务：已通过 `E-02` 实测（`native` `3.88s`、`js` `2.12s`、`wasm-gc` `1.47s`，每轮均清零）退休 | 已退休（`d0`） |
| `R-03` | C11 进程实时 RSS 采样在 macOS（`mach_task_basic_info`）与 Linux（`/proc/self/statm`）上的跨平台零警告编译、释放稳态与 ASan 兼容性 | `D-03` | 在 `M-02` 实测 macOS Release/ASan 与 `M-04` Linux `ubuntu-latest` CI 实跑验证；若 allocator 碎片引起微小阶梯抖动，保持净增阈值与单调增幅门槛不误报，同时用负向自查（故意注释一处 `on_cleanup` 槽位清零）证明 RSS 门禁能真实捕获泄漏 | 开放（计划 `M-02`/`M-04` 退休） |
| `R-04` | Android API 35 模拟器 200 轮真实 `View`/`StaticLayout`/JNI 挂载/交互/销毁的耗时（受模拟器性能与 ART GC 影响）与 JNI 引用表零泄漏 | `D-03` | 本机无 Android SDK，在 `M-02` 完成本地 Clang JNI 严格校验与 Java 编码，在 `M-04` 推送 `origin main` 经 GitHub Actions `ubuntu-24.04` API 35 模拟器真实跑通；若 200 轮单测接近 Gradle/Instrumentation 超时，则优化测试主线程批处理节奏或拆分辅助清理但不缩减 200 轮与 50,000 行口径 | 开放（计划 `M-04` 退休） |

## 5. 验收契约

本任务准入分类为 **A 类**，残余容忍一律为 `0`（对齐 Task 价值判断）。

### K-1：公开门面收口与既有回归零破坏（对应核心目标 1）
- **适用条件**：本仓 `src/`、`src/app/`、`src/ui/`、`src/ui_demos/`、`src/ui_native/`、`README.mbt.md` 及 Phase 1 锁定路径。
- **人口权威来源**：`moon info` 生成的 `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti` 全体公开符号，以及 `src/ui/`、`src/ui_demos/`、`README.mbt.md` 全部源码。
- **信任基**：MoonBit 1.0 编译器 `--deny-warn`、`moon info` 生成物、既有 `scripts/ci.sh` 全部 Phase 1 校验脚本与三份黄金对账脚本。
- **未知即失败**：`scripts/check-ui-facade.py` 对 `src/`、`src/app/`、`src/ui/` 中任何未在允许门面清单内的公开值/类型/方法一律报告 `unknown > 0` 并退出非零。
- **残余容忍**：`0`（泄漏符号 `0`、非注释 `ignore(` `0`、Phase 1 锁定路径违例 `0`、编译警告 `0`）。
- **资格化方式**：`python3 scripts/check-ui-facade.py --self-test-mutations` 证明 ≥5 类负向变异全拒；既有 `check-ui-nav-canvas-golden.py --self-test-mutations` 8/8 全拒。
- **验收命令与预期**：
  - `python3 scripts/check-ui-facade.py` 与 `--self-test-mutations` 退出 `0`（`leaked=0 ignore_hits=0 unknown=0`）；
  - `bash scripts/update-mbti.sh` 零漂移，`moon fmt --check ./src README.mbt.md` 退出 `0`；
  - `bash scripts/test-moon.sh --target {native,js,wasm-gc}` 全包（含 `src/ui_demos`）全绿，三份黄金（Q-01/Q-02/Q-03）`exact_match=1`。
- **立项切片运行**（`evidence/d0/facade-audit-baseline.txt`、`evidence/d0/unit-costs.txt`）：当前 `src/ui/pkg.generated.mbti` 成员数 `452`（28 顶层值 + 48 类型 + 376 方法），通过 `420`、失败（泄漏）`32`、未知 `0`；5 样本 `moon check` 中位耗时 `0.021s`（冷检查 `0.381s`）。
- **结束依据**：泄漏符号降至 `0`、负向变异全拒、三后端与 C11 黄金零退化、Phase 1 锁定路径零修改。

### K-2：200 轮跨页面 Perceus RC 闭包自捕获与原生资源高压长稳（对应核心目标 2）
- **适用条件**：复合压测蓝图（嵌套卡片 + 50,000 行可变高虚拟编辑列表 + `navigation_stack` + `bottom_sheet` + `@locus` `canvas_view` + 拒帧恢复 + 回调捕获 `Ref`/控制器/`RxList` 诱饵）连续 `200` 轮挂载/交互/销毁。
- **人口权威来源**：四个目标端全集（同构三后端 `native`/`js`/`wasm-gc`、C11 常规+ASan/UBSan、iOS Simulator `BasisUIHostTests`、Android API 35 `BasisUIHostInstrumentedTest`），每端完整 `200` 轮（索引 `0..199`）。
- **信任基**：MoonBit 运行时与 Perceus RC、`@delta`/`@layout`/`@locus` `is_clean()`/`is_strictly_clean()`、ASan/UBSan、OS 进程 RSS 接口（`mach_task_basic_info` / `/proc/self/statm`）、Xcode XCTest 与 Android Instrumentation 测试发现门禁。
- **未知即失败**：任一目标端缺失 200 轮用例、测试发现计数不足或任一轮次状态断言未归零即失败。
- **残余容忍**：`0`（泄漏视图/回调槽位/字形/JNI 句柄/池违规/ASan 错误/非稳态 RSS 线性增长均为 `0`）。
- **资格化方式**：在 `M-02` 工作者自查与验收中以负向对照（临时屏蔽一处 `on_cleanup` 槽位清零或延迟释放）证明同构 `active_callback_slot_count > 0` 与 C11 RSS 稳态校验均明确失败，还原后通过。
- **验收命令与预期**：
  - `bash scripts/test-moon.sh --target {native,js,wasm-gc}` 中 200 轮长稳用例全部 `ok`；
  - `bash scripts/test-ui-native.sh` 中 C11 Release（含 RSS 稳态报告 `endurance_rounds=200 rss_stable=1 clean=1`）、C11 ASan+UBSan、本机 iOS Simulator `BasisUIHostTests`（含 200 轮测试且用例数 `>= 15`）全部通过；
  - 远端 `ubuntu-24.04` API 35 作业 `BasisUIHostInstrumentedTest`（含 200 轮测试且用例数 `>= 15`）全部通过。
- **立项切片运行**（`evidence/d0/exp-e01-e02.txt`）：`E-02` 在三后端运行 200 轮复合压测全部通过（`200/200` 轮通过、`0` 失败、`0` 未知；单轮均值 `native 19.4ms`、`js 10.6ms`、`wasm-gc 7.4ms`；C11 基线 `test-ui-native.sh --c11-only` `9.44s`）。
- **结束依据**：四端全部 200 轮实测通过且纳入 `scripts/ci.sh` 自动执行。

### K-3：文档收口、独立干净克隆替换自定义业务根与三平台 CI 终验（对应核心目标 3）
- **适用条件**：更新后的 `README.mbt.md`、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md`、`scripts/build-ui-root.sh`，以及推送 `origin main` 的最终代码提交。
- **人口权威来源**：全部要求文档与脚本、独立干净临时克隆的端到端替换构建、以及 GitHub Actions 矩阵全部 3 个作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）。
- **信任基**：Git 干净克隆、`nm`/`check-ui-abi.py` 符号检查、`scripts/ci.sh` 与 GitHub Actions 执行结果。
- **未知即失败**：缺失任一既有 README doctest 名称、新增 `@ui` doctest 未被三后端发现、`moonbit_init != 1`、或 GitHub Actions 任一作业非 `SUCCESS` 即失败。
- **残余容忍**：`0`。
- **资格化方式**：正向在干净临时克隆完整跑通自定义多组件业务根替换、三后端 README doctest、单 `moonbit_init` Release 归档、C11 与本机 iOS Simulator；负向核验 `scripts/test-host-failures.sh` 与 `check-ui-abi.py` 拒绝错误归档。
- **验收命令与预期**：
  - 干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件根（0 `ignore(`），编译 `--release` 单归档（`moonbit_init=1`），跑通三后端 `moon test ./src -v`（含 3 个 README doctest）、C11 与本机 iOS Simulator 自定义根测试；
  - 本机完整 `bash scripts/ci.sh`（7/7 阶段）退出 `0`；
  - `git push origin main` 后按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status`，三作业全部 `SUCCESS`。
- **立项切片运行**（`evidence/d0/exp-e01-e02.txt`）：`E-01` 在临时克隆验证三后端 README 3/3 doctest 通过（`native 1.71s`、`js 0.75s`、`wasm-gc 0.73s`）且 `src/pkg.generated.mbti` 0 变更。
- **结束依据**：干净克隆替换核验通过、本地 `ci.sh` 全绿、远端 `origin main` 三平台 CI 全绿。

## 6. 圈计划

### M-01：公开门面收口、`src/ui_demos/` 隔离与 `scripts/check-ui-facade.py` 门禁
- **当前状态**：`开放`
- **可观察结果**：`src/ui/` 公开门面 32 项泄漏符号归零（顶层仅 17 个正交组件构建器），演示根/黄金夹具迁入同构包 `src/ui_demos/`，`scripts/check-ui-facade.py`（正向 + 负向变异全拒）接入 `scripts/ci.sh`，三份黄金对账脚本与三后端/C11 零退化通过。
- **覆盖 Task 要求**：`R-01`、`R-02`
- **前置里程碑**：无
- **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、`python3 scripts/check-ui-facade.py`、`python3 scripts/check-ui-facade.py --self-test-mutations`、`moon check --deny-warn` 三后端、`bash scripts/test-moon.sh --target {native,js,wasm-gc}`、`bash scripts/test-ui-native.sh --c11-only`、`python3 scripts/check-ui-nav-canvas-golden.py --self-test-mutations`。
- **退休风险**：无新增（`R-01` 已于立项期退休）
- **进度量**：`m01_missing_checks(down)`，初值 `3`（1: `src/ui/` 泄漏归零与 `src/ui_demos/` 隔离；2: `check-ui-facade.py` 含负向变异接入 `ci.sh`；3: 三后端、三份黄金脚本与 C11 常规+ASan 全绿）。
- **量反映不了的完成条件**：Phase 1 锁定路径与 `.deps/*` 零修改；`src/ui/`、`src/ui_demos/` 演示代码 `0` 非注释 `ignore(`。
- **估算圈数及依据**：`1–2` 圈（纯 MoonBit 包重构 + Python 门禁，参考前序任务纯编码步均值 `11.3 min` + 定向验收 `5.7 min`）。
- **初始步划分**：
  - `M-01 / Step 1`：一次性完成 `src/ui_demos/` 迁移、`src/ui/` 门面收口（消除 32 项泄漏符号）、`src/ui_native/` 与黄金对账脚本适配、`scripts/check-ui-facade.py` 实现与接入 `scripts/ci.sh`，全量自查通过后标 `M-01` `待审`。

### M-02：200 轮跨页面 Perceus RC 闭包自捕获与原生资源高压长稳（四端落地）
- **当前状态**：`开放`
- **可观察结果**：真实复合压测根（嵌套卡片 + 50,000 行虚拟编辑列表 + 导航 + 抽屉 + `@locus` 画布 + 拒帧恢复 + 回调捕获 `Ref`/控制器/`RxList` 诱饵）在三后端、C11（常规 RSS 稳态 + ASan/UBSan）、本机 iOS Simulator XCTest 与 Android API 35 测试代码中全部实现 200 轮挂载/交互/销毁并严格归零。
- **覆盖 Task 要求**：`R-04`、`R-05`
- **前置里程碑**：`M-01`
- **验收命令**：三后端 `bash scripts/test-moon.sh`（含 200 轮用例）、`bash scripts/test-ui-native.sh`（含 C11 Release RSS 稳态 + ASan/UBSan + 本机 iOS Simulator `BasisUIHostTests` ≥15 用例 + Android JNI Clang 检查）、`python3 scripts/check-ui-facade.py`。
- **退休风险**：`R-03`（macOS Release/ASan 实测；Linux RSS 由 `M-04` 远端补齐最终核验）
- **进度量**：`m02_missing_checks(down)`，初值 `4`（1: `endurance_demo.mbt` + 三后端 200 轮通过；2: `ui_native` `select_root(4)` + C11 200 轮常规 RSS 稳态 & ASan/UBSan 通过；3: iOS Simulator 200 轮测试通过且纳入 `test-ios-ui.sh`；4: Android 200 轮测试代码与 `build-android-ui.sh` 校验同步就绪且本地 JNI Clang 零警告通过）。
- **量反映不了的完成条件**：工作者须完成负向对照（临时移除一处回调槽位清零，确认同构 `active_callback_slot_count > 0` 与 C11 RSS 稳态均精确红灯，还原后绿灯）。
- **估算圈数及依据**：`2` 圈（2 步拆分以降低 C11/iOS/Android 跨层返工代价）。
- **初始步划分**：
  - `M-02 / Step 1`：实现 `src/ui_demos/endurance_demo.mbt`、三后端 200 轮测试、`src/ui_native` `select_root(4)` 与 `platforms/shared/basis_ui_roundtrip.c` 200 轮（含跨平台 RSS 稳态校验与负向对照证据），通过三后端与 `scripts/test-ui-native.sh --c11-only`。
  - `M-02 / Step 2`：实现 iOS Simulator `BasisUIHostTests.m` 200 轮测试（更新 `scripts/test-ios-ui.sh` 校验）与 Android `BasisUIHostInstrumentedTest.java` 200 轮测试（更新 `scripts/build-android-ui.sh` 校验），通过完整 `bash scripts/test-ui-native.sh`，标 `M-02` `待审`。

### M-03：开箱即用文档收口、可替换业务根脚本与独立干净克隆端到端核验
- **当前状态**：`开放`
- **可观察结果**：`README.mbt.md`（保留 2 个既有 doctest + 新增 `src/ui/` 零 `ignore(` `.mount()` doctest）、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 与 `scripts/build-ui-root.sh` 全部落地；在独立干净临时克隆按文档替换自定义多组件业务根（0 `ignore(`），编译单一 `--release` 归档（`moonbit_init == 1`）并跑通三后端 README 示例、C11 与本机 iOS Simulator 测试。
- **覆盖 Task 要求**：`R-03`、`R-06`、`R-07`
- **前置里程碑**：`M-02`
- **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、`python3 scripts/check-ui-facade.py`、三后端 `bash scripts/test-moon.sh`（验证 3 个 README doctest 均执行）、独立干净克隆端到端替换与验证命令（产出单 `moonbit_init` + 三后端 README + C11 + iOS Simulator 日志）。
- **退休风险**：无
- **进度量**：`m03_missing_checks(down)`，初值 `3`（1: `README.mbt.md` + `src/moon.pkg` 三后端 doctest 通过；2: 三份权威文档 + `docs/ui-v2/run.md` + `scripts/build-ui-root.sh` 落地；3: 独立干净克隆自定义根端到端替换通过 C11 与 iOS Simulator 实测）。
- **量反映不了的完成条件**：自定义多组件根代码非注释 `ignore(` 为 `0`；主仓工作树不受临时替换污染；`src/pkg.generated.mbti` 仍仅含 `version()`。
- **估算圈数及依据**：`1` 圈（文档、脚本与干净克隆验证，预计工作者 `~15 min` + 验收 `~8 min`）。
- **初始步划分**：
  - `M-03 / Step 1`：更新全部文档与 `README.mbt.md`、实现 `scripts/build-ui-root.sh` 并在独立干净克隆完成端到端替换核验，标 `M-03` `待审`。

### M-04：本地全量 `scripts/ci.sh` 与推送 `origin main` 三平台远端 CI 终验
- **当前状态**：`开放`
- **可观察结果**：本机完整 `bash scripts/ci.sh`（7/7 阶段）零警告通过；最终代码检查点推送至 `origin main`，GitHub Actions 对应 `HEAD_SHA` 的 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器，含 200 轮真实 View/JNI 测试）三作业 100% 绿色通过。
- **覆盖 Task 要求**：`R-01..R-08`
- **前置里程碑**：`M-03`
- **验收命令**：`bash scripts/ci.sh`、`gh run watch "$RUN_ID" --exit-status`、`gh run view "$RUN_ID" --json jobs,conclusion,headSha`、Phase 1 锁定路径与 `.deps/*` 洁净校验。
- **退休风险**：`R-03`（Linux RSS 最终确认）、`R-04`（Android API 35 模拟器 200 轮实测与三平台 CI 全绿）
- **进度量**：`m04_missing_checks(down)`，初值 `2`（1: 本机完整 `bash scripts/ci.sh` 7/7 通过；2: 推送 `origin main` 且远端三平台 CI 作业全 `SUCCESS`）。
- **量反映不了的完成条件**：`.deps/{delta,layout,locus}` 全程未修改；远端 CI 核验必须匹配最终 `origin/main` 代码提交 `HEAD_SHA`（不得用旧 run 冒充）。
- **估算圈数及依据**：`1–2` 圈（本地 `ci.sh` `~18 min` + 远端三平台 CI `~15–25 min`；若 Android API 35 首次运行需微调则增加 1 圈）。
- **初始步划分**：
  - `M-04 / Step 1`：运行本地完整 `bash scripts/ci.sh`、推送最终代码检查点至 `origin main`、按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认三平台全绿（若远端 Android 作业失败则本步修复并重新推绿），标 `M-04` `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**：`M-01`（1 圈）+ `M-02`（2 圈）+ `M-03`（1 圈）+ `M-04`（1 圈）+ `1` 圈缺陷修正缓冲。
- **估算依据与单位成本**：复用同仓前序任务 `composable-nav-and-canvas` 实测单位成本（`docs/composable-nav-and-canvas/retro.md`）：
  - 独立评审：`~4.0 min/次`，运行期复评频率 `0/10`；
  - 工作者：局部门禁编码步均值 `~11.3 min/步`，远端 CI 联调/全量 `ci.sh` 步 `~20–45 min/步`；
  - 验收者：定向验收均值 `~5.7 min/圈`，全量终验（干净克隆完整 `bash scripts/ci.sh`）`~20 min/圈`；
  - 本次新增实测切片：`E-02` 200 轮 50k 三后端 `1.5–3.9s`，`test-ui-native.sh --c11-only` `9.44s`，`moon check` 5 样本中位 `0.021s`。
- **下一次估算核对点**：`M-02` 关闭时核对前 3 圈实际耗时、缺陷率与 iOS Simulator 200 轮实测耗时。
- **硬预算（独立于估算，不可上调）**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断与队列「各项共同约定」）；已用量：`0 美元`。
  - 其余时间/圈数无硬限额，但受 iOS Simulator 单测默认超时 `180s`（`scripts/test-ios-ui.sh`）与 GitHub Actions 作业超时约束。
