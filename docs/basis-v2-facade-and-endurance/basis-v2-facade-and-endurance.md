```text
status: 已完成
design-round: 1/3
cycle: 5/6
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: m04_missing_checks(down): 3, 0 || 4, 2, 0 || 3, 0 || 2, 0
reentries: 0
next-step: 无（全部里程碑与风险已完成）
```

# 设计文档：basis v2 公开门面收口、200 轮高压长稳与开发文档

## 1. 背景与基线

- **仓库基线**：主分支 `main`，起始提交 `3d9cc3c7dd5d3e21598b64797905f5914a0a05aa`，工作树干净。
- **工具链与只读上游锁定提交**（与 `.github/workflows/ci.yml` 100% 一致）：
  - `moon 0.1.20261207 (454d7df 2026-12-07)` / `moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`
  - `.deps/delta`: `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`
  - `.deps/layout`: `aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`
  - `.deps/locus`: `116f929ff7db6be05f254072a23500578aa8f9cd`
- **基线实测事实**（证据：`evidence/d0/facade-audit-baseline.txt`、`evidence/d0/unit-costs.txt`、`evidence/d0/exp-e01-e02.txt`、`evidence/d1/exp-e03.txt`）：
  1. `src/pkg.generated.mbti` 仅导出 `version()`；`src/app/pkg.generated.mbti` 保留 8 个既有根函数（`adaptive`、`article`、`canvas`、`counter`、`document`、`editor`、`pairs`、`windowed`）。
  2. `src/ui/pkg.generated.mbti` 当前暴露 **`47` 项**测试/黄金/内部光栅泄漏符号：`11` 个顶层公开函数（`showcase_card_root`、`list_editor_golden_root`、`list_editor_scale_50k_root`、`nav_canvas_golden_root`、`run_*_golden_trajectory`、`*_golden_expected_json`、`render_canvas_full_reference`）、`15` 个黄金/演示/软件光栅类型（`Golden*`、`NavCanvasGolden*`、`ListEditorItem`、`NavCanvasCardItem`、`SoftwareCanvasBacking`）与 `21` 个黄金/光栅/原始测试方法（`SoftwareCanvasBacking::*` 14 项、`Golden*::to_canonical_json` 3 项、`NavCanvasGoldenTrajectory::to_canonical_json`、`VirtualMobileHost::capture_view_snapshots`、`UiApp::dispatch_event_bytes`、`UiApp::canvas_pointer_raw`）。
  3. 业务演示蓝图文件 `src/ui/showcase.mbt`、`src/ui/list_editor_demo.mbt`、`src/ui/nav_canvas_demo.mbt` 实测非注释 `ignore(` 计数均为 **`0`**；`src/ui/` 框架库内部实现共含 `84` 处合法内部 `ignore(`（含全部 10 个 Builder 的 `mount(self) -> Unit { ignore(self) }`）。
  4. `scripts/test-ui-native.sh --c11-only` 基线通过（`9.44s`，`moonbit_init=1`，常规与 ASan/UBSan 及 Q-01/Q-02/Q-03 三份黄金 `exact_match=1`）。
  5. `E-01` 实证 `src/moon.pkg` 仅在 `for "test"` 引入 `"fluxionlab/basis/ui"` 并向 `README.mbt.md` 追加零 `ignore(` `.mount()` doctest 时，`src/pkg.generated.mbti` 零字节变化且三后端（`native`/`js`/`wasm-gc`）`10/10` 通过。
  6. `E-02` 实证 200 轮 50,000 行可变高虚拟编辑列表 + 嵌套卡片 + 导航 + 抽屉 + 画布 + 拒帧恢复 + 回调捕获在同构内存宿主三后端极速全绿（`native 3.88s`、`js 2.12s`、`wasm-gc 1.47s`）。
  7. `E-03` 在临时干净克隆真实编译验证将 `SoftwareCanvasBacking` / `render_canvas_full_reference` 私有化并把 `VirtualView.canvas_backing` 改为 `priv mut`、新增 4 个正交公开读出/桥接方法（`VirtualView::canvas_pixel_size`、`VirtualView::sample_canvas_rgba`、`VirtualMobileHost::canvas_diff_against_full_redraw`、`ViewHandle::from_id`）、删除 `UiApp::dispatch_event_bytes` 与私有化 `UiApp::canvas_pointer_raw`、并将演示与黄金拆至 `src/ui_demos/` 后，`src/ui/`、`src/ui_demos/` 三后端与 `src/ui_native/` 全部 `moon check --deny-warn` 与 `moon test` 零警告通过，且 `src/ui/pkg.generated.mbti` 47 项泄漏符号精确降为 **`0`**（顶层公开值精确为 17 个组件构建器）。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重 | 确立方式 |
|---|---|---|
| 核心目标 1 / `R-01` | 核心目标 1 | `scripts/check-ui-facade.py` + `scripts/ci.sh`（`check-canvas.py`、`check-jni.py`、`test-host-failures.sh`、`git diff` 核验 Phase 1 锁定路径零修改、`src/` 仅 `version()`、`src/app/` 8 根零变化） |
| 核心目标 1 / `R-02` | 核心目标 1 | `scripts/check-ui-facade.py` 全量扫描 `src/ui/pkg.generated.mbti` 公开符号（带未知即失败）确认 `47 -> 0` 泄漏、17 个顶层构建器与 10 个 Builder 类型均有 `.mount() -> Unit` & `.handle() -> ViewHandle`、业务演示/压测蓝图与 `README.mbt.md` `@ui` 代码块非注释 `ignore(` 为 `0`；同步更新 Q-01/Q-02/Q-03 黄金对账脚本并 100% 通过 |
| 核心目标 1、3 / `R-03` | 核心目标 1、3 | 单一 `foreign_library` 入口 `src/ui_native/` + `scripts/build-ui-root.sh` + `basis_ui_roundtrip --verify-default-root` + `scripts/test-ios-ui.sh --custom-root`（`BasisUICustomRootTests`）+ `docs/ui-v2/run.md`，零修改宿主业务代码即可替换任意 `(@ui.ViewCtx) -> Unit` 根并核验 `moonbit_init == 1` 与全量 `#borrow` |
| 核心目标 2 / `R-04` | 核心目标 2 | `src/ui_demos/endurance_demo.mbt` 构建真实复合压测根（嵌套卡片 + 50,000 行可变高虚拟编辑列表 + `navigation_stack` 推入弹出 + `bottom_sheet` + `@locus` `canvas_view` + 拒帧恢复），用户回调故意捕获含组件 `ViewHandle` `Ref`、控制器（持有 `UiCore`）与 50,000 行 `RxList` 的真实 Perceus RC 环诱饵；连续 200 轮交替正常销毁与无下一帧直接退出 |
| 核心目标 2 / `R-05` | 核心目标 2 | 三后端 `scripts/test-moon.sh` + C11 `basis_ui_roundtrip`（常规 Release 预热后多窗口实时 RSS 稳态断言 + ASan/UBSan 双模式）+ iOS Simulator `BasisUIHostTests`（真实 UIKit/CoreText 200 轮）+ Android API 35 `BasisUIHostInstrumentedTest`（真实 View/StaticLayout/JNI 200 轮）全部归零且纳入 `scripts/ci.sh` |
| 核心目标 3 / `R-06` | 核心目标 3 | `README.mbt.md`（保留 `'readme: workspace baseline'` 与 `'readme: press and close three business roots'`，新增 `@ui` 零 `ignore(` `.mount()` doctest）、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 同步更新并经 `moon fmt --check` 与三后端 `test-moon.sh` 验证 |
| 核心目标 3 / `R-07` | 核心目标 3 | 独立干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件业务根（0 `ignore(`），编译单一 `--release` 归档（`moonbit_init == 1`），通过 `basis_ui_roundtrip --verify-default-root`、`scripts/test-ios-ui.sh --custom-root` 与三后端 `README.mbt.md` 测试跑通端到端交互 |
| 核心目标 1–3 / `R-08` | 核心目标 1–3 | 本机完整 `bash scripts/ci.sh`（7/7 阶段零警告通过），推送最终代码检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35）三作业全部 `SUCCESS`；`.deps/*` 零污染 |

**完成定义**：全部核心目标验收契约（`K-1`、`K-2`、`K-3`）通过，全部风险（`R-01..R-05`）退休，全部里程碑（`M-01..M-04`）标 `已完成`。

## 3. 决定登记

### D-01：拆分同构测试/演示包 `src/ui_demos/` 并彻底收口 `src/ui/` 公开门面（含 `SoftwareCanvasBacking` 私有化）
- **结论**：
  1. 新建同构子包 `src/ui_demos/`（`fluxionlab/basis/ui_demos`，依赖 `fluxionlab/basis/ui`、`ui_wire`、`delta`、`layout`、`locus`，无任何 native 依赖，在 `native`/`js`/`wasm-gc` 三后端编译测试）。将 6 个演示/黄金文件（`showcase.mbt`、`list_editor_demo.mbt`、`nav_canvas_demo.mbt`、`golden.mbt`、`list_editor_golden.mbt`、`nav_canvas_golden.mbt`）、三份黄金回归测试及新增 200 轮高压长稳演示与测试 `endurance_demo.mbt` / `endurance_test.mbt` 迁入 `src/ui_demos/`。
  2. 将 `src/ui/canvas_raster.mbt` 中的 `SoftwareCanvasBacking`（移除字段冗余 `priv` 修饰符以零警告通过 `--deny-warn`）及其全部方法和 `render_canvas_full_reference` 转为 `src/ui/` **包私有**；仅被白盒测试使用的辅助方法（`byte_length`、`bytes_equal`、`hash_fnv1a`）随既有软件光栅单测一起移入 `src/ui/canvas_raster_wbtest.mbt`；将 `VirtualView` 的 `canvas_backing` 改为 `priv mut canvas_backing : SoftwareCanvasBacking?`（不在 `pkg.generated.mbti` 暴露）。
  3. 为内存宿主提供 3 个与内部光栅实现完全解耦的正交公开读出方法，供外部测试与 `src/ui_demos/` 零私有访问地检验画布像素与脏区一致性：
     - `VirtualView::canvas_pixel_size(Self) -> (Int32, Int32)`
     - `VirtualView::sample_canvas_rgba(Self, Double, Double) -> UInt32`
     - `VirtualMobileHost::canvas_diff_against_full_redraw(Self, UiApp, Int32) -> Int32`（内部访问 `app.core.canvases` 与包私有 `render_canvas_full_reference`，消除原 `nav_canvas_golden.mbt:495` 对 `app.core.canvases` 的私有访问）
  4. 从 `src/ui/` 删除 `UiApp::dispatch_event_bytes`、`VirtualMobileHost::capture_view_snapshots`（改为 `src/ui_demos/` 自由函数）并私有化 `UiApp::canvas_pointer_raw`；新增 `ViewHandle::from_id(Int32) -> ViewHandle`，使 `src/ui_native/entry.mbt` 经 `CanvasPointerKind::from_code` 类型安全地调用 `app.canvas_pointer(...)`。原 `nav_canvas_golden.mbt` Step 7 / Step 9 验证重复已终结事务被忽略的逻辑改为在标准 `enqueue_event_bytes` + `tick` 路径下核验 `last_frame_ops == 0` 且 `nav_overlay_stats` 计数不变（不改变 540,703B 黄金 JSON 的任意字节）。
  5. 全部 **47 项**泄漏符号（11 顶层函数 + 15 类型 + 21 方法）从 `src/ui/pkg.generated.mbti` 彻底移除；`src/ui/` 顶层公开值精确收敛为 17 个通用组件构建器，公开类型收敛为 33 个面向业务与内存宿主的正交类型。
- **理由**：完整满足 Task `R-02`（含 `SoftwareCanvasBacking`、`render_canvas_full_reference` 与零测试钩子），保持包依赖单向无环（`ui_wire <- ui <- ui_demos <- ui_native`），同时不损失任何一行软件光栅或三份黄金回归测试。
- **证据位置**：`evidence/d1/exp-e03.txt`（真实三后端 + `ui_native` `--deny-warn` 拆包编译与 `47 -> 0` 泄漏实测）。
- **被否替代方案**：(a) 保留 `SoftwareCanvasBacking` 在 `src/ui/` 公开接口（违反 `R-02`）；(b) 将 `SoftwareCanvasBacking` 整体移至 `src/ui_demos/`（`src/ui/virtual_host.mbt` 依赖它维护内存画布背板，反向依赖会造成循环依赖）。
- **返工后果**：若 `nav_canvas_golden.mbt` 在 Step 7/Step 9 改用 `enqueue_event_bytes` 导致黄金步统计变化，需调整记录快照与重复事件断言的顺序以保持 540,703B 黄金 JSON 字节级一致。

### D-02：结构性门面判定器 `scripts/check-ui-facade.py`（未知即失败 + 精准 `0 ignore(` 范围 + 负向变异资格化）
- **结论**：新增 `scripts/check-ui-facade.py` 并接入 `scripts/ci.sh`（阶段 2 `.mbti` 校验之后）。该脚本以生成接口和源码为权威人口执行四类结构性检查：
  1. `src/pkg.generated.mbti` 仅允许 `pub fn version() -> String`，任何新增公开值/类型即失败；
  2. `src/app/pkg.generated.mbti` 保留精确 8 个既有根函数；
  3. `src/ui/pkg.generated.mbti` 全体公开符号白名单归类（未知即失败 `unknown > 0`）：
     - 顶层公开值必须**精确等于** 17 个正交通用构建器集合；
     - 公开类型必须**精确属于** 33 个允许门面类型集合（显式拒绝 `SoftwareCanvasBacking`、`Golden*`、`NavCanvasGolden*`、`ListEditorItem`、`NavCanvasCardItem` 及任何未知类型）；
     - 全部公开方法不得包含 `dispatch_event_bytes`、`canvas_pointer_raw`、`capture_view_snapshots`、`render_canvas_full_reference` 或任何带 `golden`/`fixture`/`debug_hook`/`_raw` 的测试钩子；
     - 全部 10 个 Builder 类型均同时提供 `.mount(Self) -> Unit` 与 `.handle(Self) -> ViewHandle`。
  4. **精准 `0 ignore(` 扫描范围**（对应业务代码零 `ignore(` 噪音目标）：扫描 `src/ui_demos/` 中的全部业务蓝图源码（`showcase.mbt`、`list_editor_demo.mbt`、`nav_canvas_demo.mbt`、`endurance_demo.mbt`）、`README.mbt.md` 中全部 `@ui` 代码块以及自定义业务根模板源码，强制非注释 `ignore(` 为 **`0`**（不扫描 `src/ui/` 框架库内部实现，如各 `Builder::mount(self) -> Unit { ignore(self) }`）。
  5. 提供 `--self-test-mutations` 模式，构造 ≥6 类负向变异（注入未授权顶层符号、注入 `SoftwareCanvasBacking` / `*_golden_*` 泄漏、删去某 Builder `.mount()`、向业务演示蓝图注入 `ignore(`、篡改 `src/` 导出、注入 `canvas_pointer_raw`）证明全拒。
- **理由**：以 `.mbti` 和业务蓝图源码为结构性权威人口，既彻底封堵未来门面泄漏，又不与 `src/ui/` 库内部 `mount(self) { ignore(self) }` 冲突。
- **证据位置**：`evidence/d1/exp-e03.txt`（Part 1 实测 3 个业务演示蓝图 `ignore_count = 0`，`src/ui/` 库内部 `84`；Part 2 实测 `17` 顶层值、`33` 类型、`0` 泄漏）。
- **被否替代方案**：(a) 对 `src/ui/` 库内部实现强制 `0 ignore(`（与 `Builder::mount(self) { ignore(self) }` 自身语义矛盾）；(b) 仅做黑名单正则扫描不做白名单归类（无法拦截未知新增泄漏符号）。
- **返工后果**：若未来 `M-02`/`M-03` 合法新增 `src/ui/` 公开诊断方法，须同步在 `check-ui-facade.py` 白名单登记并记录理由，不可绕过门禁。

### D-03：200 轮高压长稳蓝图、真实 Perceus RC 强引用环诱饵与四端归零口径
- **结论**：在 `src/ui_demos/endurance_demo.mbt` 定义 `endurance_composite_root(ctx : @ui.ViewCtx) -> Unit`（`src/ui_native` 注册为 `select_root(4)`，业务蓝图非注释 `ignore(` 为 `0`）。每轮同时挂载并驱动：
  1. 嵌套圆角阴影卡片 + 响应式标题/按钮；
  2. `50,000` 行可变高 `virtual_list`（每行含标题与可编辑 `text_field`，复用意图构建的不可变 50,000 项只读种子阵列在每轮实例化全新 `@delta.RxList` 与 Fenwick 高度树，保证每轮完整分配并释放 50,000 行索引）；
  3. `navigation_stack` 推入详情页 + `bottom_sheet` 打开/关闭 + `@locus` `canvas_view` 多元素绘制与同步指针交互 + 宿主拒帧与重同步恢复；
  4. **真实 Perceus RC 闭包自捕获环诱饵**：在卡片按钮 `on_press`、列表行 `text_field` `on_change`、抽屉按钮 `on_press`、画布 `on_pointer` 中同时捕获 `Ref[@ui.ViewHandle]`、`NavController` / `BottomSheetController` / `CanvasController`（内部持有 `UiCore` 强引用）及 `50,000` 行 `RxList` 引用，构成真实的 `UiCore -> callback_slot -> closure -> Ref/Controller/RxList -> UiCore` 强引用环；一旦 `OwnerScope::on_cleanup` 遗漏任何槽位清零，每轮将泄漏整棵 `UiCore` 与 50,000 行索引，200 轮在 C11 上造成数百 MB 级线性 RSS 暴涨；
  5. **双退出路径覆盖**：偶数轮执行完整画布抬手 + 导航弹出 + 正常 `dispose`，奇数轮在活动抽屉 + 活动画布指针捕获状态下**无下一帧直接 `dispose`**；
  6. **C11 RSS 稳态校验口径**：在 `platforms/shared/basis_ui_roundtrip.c` 中以严格 `-std=c11 -Wall -Wextra -Werror` 兼容的条件编译（macOS 启用 `_DARWIN_C_SOURCE` + `<mach/mach.h>` `mach_task_basic_info`，Linux 启用 `_POSIX_C_SOURCE 200809L` 解析 `/proc/self/statm` resident pages × `sysconf(_SC_PAGESIZE)`）在第 `40, 80, 120, 160, 200` 轮采样实时常驻内存 RSS。在非 ASan Release 模式下强制断言：
     - 预热后净增长 `rss_200 - rss_40 <= max(16 MiB, 0.25 * rss_40)`，且不得出现 `rss_40 < rss_80 < rss_120 < rss_160 < rss_200` 同时每次增幅均超过 `1 MiB` 的单调线性泄漏；
     - 在 ASan+UBSan 模式下（因 ASan quarantine 延迟回收不以 RSS 判定），强制断言 0 内存错误/UB 且每轮及终态 `active_views == 0`、`active_callback_slots == 0`、`active_text_pool == 0`、`pool_violations == 0`、`is_clean() && is_strictly_clean()`；
  7. **iOS & Android 200 轮**：`BasisUIHostTests.m` 与 `BasisUIHostInstrumentedTest.java` 均运行真实原生 `UIView`/CoreText 与 Android `View`/`StaticLayout`/JNI 的完整 200 轮挂载/交互/销毁（iOS 每轮包裹 `@autoreleasepool`，Android 同步检查 `BasisUIHost` / `BasisTextPool` / JNI 引用计数归零），并同步更新 `scripts/check-ui-jni.py`（若新增 JNI 诊断查询）、`scripts/test-ios-ui.sh` 与 `scripts/build-android-ui.sh` 的用例发现下限与结果校验。
- **理由**：`E-02` 已实测同构 200 轮 50,000 行三后端耗时仅 `1.47–3.88s`，同时以 `Controller` + `50,000 行 RxList` + `Ref[ViewHandle]` 构成真实可被 RSS 与 `active_callback_slot_count` 负向证伪的强引用环。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`。
- **被否替代方案**：(a) 缩减列表行数或轮数（违反 Task `R-04`/`R-05`）；(b) 仅捕获 `Int32` 裸值不捕获对象图（无真实 RC 环判别力）。
- **返工后果**：若真实 iOS/Android 模拟器 200 轮逼近超时，按 `R-05`/`R-04` 预设分支优化测试外围冗余等待或调高单测超时上限，绝不缩减 200 轮或 50,000 行口径。

### D-04：单一 `foreign_library` 可替换业务根通用验证入口与文档收口
- **结论**：
  1. **`README.mbt.md` 与 `src/moon.pkg`**：`src/moon.pkg` 仅在 `for "test"` 追加 `"fluxionlab/basis/ui"`（`src/pkg.generated.mbti` 仍严格仅 `version()`）；`README.mbt.md` 保留 `'readme: workspace baseline'` 与 `'readme: press and close three business roots'` 两个既有 doctest 名称，在其后新增 `src/ui/` 零 `ignore(` `.mount()` 多组件响应式 doctest。
  2. **零宿主代码修改的通用自定义默认根验证入口**（解决既有 `basis_ui_roundtrip` 与 `BasisUIHostTests` 硬编码内置根标签的问题）：
     - **业务根替换方式**：开发者仅替换 `src/ui_native/entry.mbt` 的默认 `active_root`（或通过新建 `scripts/build-ui-root.sh --custom <mbt-file> <fn-name>` 在仓内临时构建副本注入自定义业务包与默认根），**0 行 C11 / Objective-C / JNI / Java 修改**；`scripts/build-ui-root.sh` 自动编译单一 `--release` 归档 `_build/hosts/ui_custom/ui_native.{a,c}` 并调用 `scripts/check-ui-abi.py` 核验恰好 `1` 个 `moonbit_init` 与全量 `#borrow`。
     - **C11 通用默认根验证模式**：`platforms/shared/basis_ui_roundtrip.c` 新增 `--verify-default-root [--expect-label <a11y> --expect-before <t0> --expect-after <t1>]` 模式——不调用 `basis_ui_select_root`，直接挂载当前默认 `active_root`，动态遍历物化后的 `basis_ui_host` 视图树，断言层级深度 `>= 2`、存在至少 1 个 `Text` 与 1 个 `Button`、空闲帧 `0 ops / 0 layout_solves`、向发现的按钮（或 `--expect-button <a11y>`）发送真实 `Press` 事件并验证帧提交及预期文字变化（若指定 `--expect-*`），最后 `basis_ui_dispose` 断言 `is_clean() && is_strictly_clean()` 与视图/字形池严格归零。
     - **iOS Simulator 通用默认根验证模式**：在 `platforms/ios_ui/BasisUIHostTests.m` 新增独立测试类 `BasisUICustomRootTests`（含用例 `testDefaultCustomRootMountAndInteractiveUIKit`）——**不硬编码任何内置根标签**，通过 `BasisUIHost` 动态遍历已挂载的真实 `UIView` 树，验证多层真实 `UIView` 挂载、CoreText 实际绘制且 `reShapeDuringDrawCount == 0`、触发发现的真实 `BasisUIButtonView`（支持可选环境变量 `BASIS_CUSTOM_EXPECT_BUTTON` / `BASIS_CUSTOM_EXPECT_LABEL` / `BASIS_CUSTOM_EXPECT_BEFORE` / `BASIS_CUSTOM_EXPECT_AFTER` 精确断言业务文字变化）、验证重连与销毁后 `is_clean() && is_strictly_clean()` 且视图/字形池归零；该用例在 CI 默认模式（`active_root = showcase_card_root`）下作为 `BasisUIHostTests` 全量发现集的一员同样 100% 通过。同步为 `scripts/test-ios-ui.sh` 增加 `--custom-root <path/to/ui_native.c>` 模式，链接自定义根归档（核验双 SDK `moonbit_init == 1`）并仅执行 `-only-testing:BasisUIHostTests/BasisUICustomRootTests`（不要求三份内置黄金 JSON）。
  3. **权威文档同步**：更新 `docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`，新建 `docs/ui-v2/run.md` 完整记录干净克隆替换自定义多组件业务根（0 `ignore(` `.mount()` 风格）、编译单 `moonbit_init` 归档及运行三后端/C11/iOS/Android 的端到端步骤。
- **理由**：在不破坏 Phase 1 与 Phase 2 任何既有回归门禁的前提下，打通「替换自定义默认业务根 → 编译单 `moonbit_init` 归档 → 0 改宿主代码直接验证 C11 与本机 iOS Simulator 交互」完整闭环。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`（`E-01` 已验证 `README.mbt.md` 与 `src/moon.pkg`）；`platforms/shared/basis_ui_roundtrip.c`、`platforms/ios_ui/BasisUIHostTests.m`、`scripts/test-ios-ui.sh` 源码核实。
- **被否替代方案**：(a) 在替换自定义根时修改 `BasisUIHostTests.m` 或 `basis_ui_roundtrip.c` 里的断言（违反 `R-03`/`R-07` 不改宿主代码原则）；(b) 替换自定义根后只检查编译符号不运行真实 C11/iOS 交互（违反 Task 核心目标 3 与 `R-07`）。
- **返工后果**：若 `--custom-root` 模式下 `xcodebuild` 环境变量传递至 Simulator 测试进程被过滤（需 `TEST_RUNNER_` 前缀），需使用 `TEST_RUNNER_BASIS_CUSTOM_*` 标准机制在 `M-03` 一次对齐。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | `src/ui/` 拆离演示/黄金包及私有化 `SoftwareCanvasBacking` 是否无循环依赖且三后端/`ui_native` `--deny-warn` 编译通过；`src/moon.pkg` `for "test"` 引入 `ui` 是否改变 `src/pkg.generated.mbti` | `D-01`、`D-04` | 立项期义务：已由 `E-01`（`src/pkg.generated.mbti` 0 变更、三后端 10/10 通过）与 `E-03`（真实拆包编译、`SoftwareCanvasBacking` 私有化、`47 -> 0` 泄漏、三后端与 `ui_native` `--deny-warn` 全绿）退休 | 已退休（`d1`） |
| `R-02` | 同构内存宿主 200 轮 × 50,000 行虚拟编辑列表 + 导航 + 抽屉 + 画布 + 拒帧压测在 `native`/`js`/`wasm-gc` 三后端上的耗时是否可控 | `D-03` | 立项期义务：已由 `E-02` 实测（`native 3.88s`、`js 2.12s`、`wasm-gc 1.47s`，每轮清零）退休 | 已退休（`d0`） |
| `R-03` | C11 进程实时 RSS 采样在 macOS（`mach_task_basic_info`）与 Linux（`/proc/self/statm`）严格 `-std=c11 -Wall -Wextra -Werror` 下的零警告编译、释放稳态与 ASan 兼容性 | `D-03` | macOS 本机与 `macos-latest` CI（`net_delta=32,768 B`、`rss_stable=1`）及 Linux `ubuntu-latest` CI（`/proc/self/statm` `net_delta=45,056 B`、`rss_stable=1`、`ubuntu-24.04` `net_delta=61,440 B`、`rss_stable=1`）+ ASan/UBSan 双模式全量实测通过（`RUN_ID=49925745079`、`evidence/cycle-5/verifier-c5.txt`） | 已退休（`c5`） |
| `R-04` | Android API 35 模拟器 200 轮真实 `View`/`StaticLayout`/JNI 挂载/交互/销毁的耗时（受模拟器性能与 ART GC 影响）与 JNI 引用表零泄漏 | `D-03` | `origin main` 提交 `e2b6cab1` 在 GitHub Actions `ubuntu-24.04` Android API 35 模拟器（Job `153910190258`）一次实跑通过：`BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17012 clean=1`、`abis=2 moonbit_init=1 unit_tests=6 android_tests=15 golden_reconciled=3 failed=0 unknown=0`（`evidence/cycle-5/verifier-c5.txt`） | 已退休（`c5`） |
| `R-05` | iOS Simulator 真实 UIKit `UIView`/CoreText 200 轮挂载/交互/销毁的真实耗时与 `scripts/test-ios-ui.sh` `180s` 单测超时限制（本机与 `macos-latest` CI） | `D-03` | 本机干净克隆实测 `27.65s`（`weak_remaining=0 clean=1`）且 `macos-latest` CI（Job `153910188353`）实测 `72.00s`（`elapsed_ms=71996.5 weak_remaining=0 clean=1`，远低于 `180s` 限额，`sdks=2 moonbit_init=1 tests=16 golden_reconciled=3 failed=0 unknown=0`；`evidence/cycle-5/verifier-c5.txt`） | 已退休（`c5`） |

## 5. 验收契约

本任务准入分类为 **A 类**，残余容忍一律为 `0`（对齐 Task 价值判断）。

### K-1：公开门面收口与既有回归零破坏（对应核心目标 1）
- **适用条件**：本仓 `src/`、`src/app/`、`src/ui/`、`src/ui_demos/`、`src/ui_native/`、`README.mbt.md` 及 Phase 1 锁定路径。
- **人口权威来源**：`moon info` 生成的 `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti` 全体公开符号，以及 `src/ui_demos/` 业务蓝图与 `README.mbt.md` `@ui` 代码块。
- **信任基**：MoonBit 1.0 编译器 `--deny-warn`、`moon info` 生成物、既有 `scripts/ci.sh` 全部 Phase 1 校验脚本与三份黄金对账脚本。
- **未知即失败**：`scripts/check-ui-facade.py` 对 `src/`、`src/app/`、`src/ui/` 中任何未在允许门面清单内的公开值/类型/方法一律报告 `unknown > 0` 并退出非零。
- **残余容忍**：`0`（泄漏符号 `0`、业务蓝图与 README `@ui` 非注释 `ignore(` `0`、Phase 1 锁定路径违例 `0`、编译警告 `0`）。
- **资格化方式**：`python3 scripts/check-ui-facade.py --self-test-mutations` 证明 ≥6 类负向变异全拒；既有 `check-ui-nav-canvas-golden.py --self-test-mutations` 8/8 全拒。
- **验收命令与预期**：
  - `python3 scripts/check-ui-facade.py` 与 `--self-test-mutations` 退出 `0`（`leaked=0 ignore_hits=0 unknown=0`）；
  - `bash scripts/update-mbti.sh` 零漂移，`moon fmt --check ./src README.mbt.md` 退出 `0`；
  - `bash scripts/test-moon.sh --target {native,js,wasm-gc}` 全包（含 `src/ui_demos`）全绿，三份黄金（Q-01/Q-02/Q-03）`exact_match=1`。
- **立项切片运行**（`evidence/d0/facade-audit-baseline.txt`、`evidence/d0/unit-costs.txt`、`evidence/d1/exp-e03.txt`）：
  - 基线 `src/ui/pkg.generated.mbti` 成员数 `452`（28 顶层值 + 48 类型 + 376 方法），通过 `405`、失败（泄漏）`47`、未知 `0`；
  - 基线 3 个业务演示蓝图 `ignore(` 计数：`0/3` 违例（`showcase.mbt=0`, `list_editor_demo.mbt=0`, `nav_canvas_demo.mbt=0`）；
  - `E-03` 拆包切片：`src/ui/pkg.generated.mbti` 泄漏 `47 -> 0`（17 顶层值 + 33 类型 + 359 方法，未知 `0`）；5 样本 `moon check` 中位耗时 `0.021s`（冷检查 `0.381s`）。
- **结束依据**：47 项泄漏符号归零、负向变异全拒、三后端与 C11 黄金零退化、Phase 1 锁定路径零修改。

### K-2：200 轮跨页面 Perceus RC 闭包自捕获与原生资源高压长稳（对应核心目标 2）
- **适用条件**：复合压测蓝图（嵌套卡片 + 50,000 行可变高虚拟编辑列表 + `navigation_stack` + `bottom_sheet` + `@locus` `canvas_view` + 拒帧恢复 + 回调捕获 `Ref`/控制器/`RxList` 诱饵）连续 `200` 轮挂载/交互/销毁。
- **人口权威来源**：四个目标端全集（同构三后端 `native`/`js`/`wasm-gc`、C11 常规+ASan/UBSan、iOS Simulator `BasisUIHostTests`、Android API 35 `BasisUIHostInstrumentedTest`），每端完整 `200` 轮（索引 `0..199`）。
- **信任基**：MoonBit 运行时与 Perceus RC、`@delta`/`@layout`/`@locus` `is_clean()`/`is_strictly_clean()`、ASan/UBSan、OS 进程 RSS 接口（`mach_task_basic_info` / `/proc/self/statm`）、Xcode XCTest 与 Android Instrumentation 测试发现门禁。
- **未知即失败**：任一目标端缺失 200 轮用例、测试发现计数不足或任一轮次状态断言未归零即失败。
- **残余容忍**：`0`（泄漏视图/回调槽位/字形/JNI 句柄/池违规/ASan 错误/非稳态 RSS 线性增长均为 `0`）。
- **资格化方式**：在 `M-02` 工作者自查与验收中以负向对照（临时屏蔽一处 `on_cleanup` 槽位清零）证明同构 `active_callback_slot_count > 0` 与 C11 Release RSS 稳态校验均明确失败，还原后通过。
- **验收命令与预期**：
  - `bash scripts/test-moon.sh --target {native,js,wasm-gc}` 中 200 轮长稳用例全部 `ok`；
  - `bash scripts/test-ui-native.sh` 中 C11 Release（含 RSS 稳态报告 `endurance_rounds=200 rss_stable=1 clean=1`）、C11 ASan+UBSan、本机 iOS Simulator `BasisUIHostTests`（含 200 轮测试且用例数 `>= 15`）全部通过；
  - 远端 `ubuntu-24.04` API 35 作业 `BasisUIHostInstrumentedTest`（含 200 轮测试且用例数 `>= 15`）全部通过。
- **立项切片运行**（`evidence/d0/exp-e01-e02.txt`）：`E-02` 在同构内存宿主三后端运行 200 轮复合压测全部通过（`200/200` 轮通过、`0` 失败、`0` 未知；单轮均值 `native 19.4ms`、`js 10.6ms`、`wasm-gc 7.4ms`；C11 基线 `test-ui-native.sh --c11-only` `9.44s`；真实 iOS/Android 模拟器 200 轮耗时作为开放风险 `R-05`/`R-04` 在 `M-02`/`M-04` 实测）。
- **结束依据**：四端全部 200 轮实测通过且纳入 `scripts/ci.sh` 自动执行。

### K-3：文档收口、独立干净克隆替换自定义业务根与三平台 CI 终验（对应核心目标 3）
- **适用条件**：更新后的 `README.mbt.md`、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md`、`scripts/build-ui-root.sh`，C11 `--verify-default-root` 与 iOS `scripts/test-ios-ui.sh --custom-root`，以及推送 `origin main` 的最终代码提交。
- **人口权威来源**：全部要求文档与脚本、独立干净临时克隆的端到端替换构建与 C11/iOS 交互运行、以及 GitHub Actions 矩阵全部 3 个作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）。
- **信任基**：Git 干净克隆、`nm`/`check-ui-abi.py` 符号检查、`scripts/ci.sh` 与 GitHub Actions 执行结果。
- **未知即失败**：缺失任一既有 README doctest 名称、新增 `@ui` doctest 未被三后端发现、`moonbit_init != 1`、自定义根在 C11 或 iOS Simulator 未观测到预期 UI 变化或卸载未归零、或 GitHub Actions 任一作业非 `SUCCESS` 即失败。
- **残余容忍**：`0`。
- **资格化方式**：正向在干净临时克隆完整跑通自定义多组件业务根替换、三后端 README doctest、单 `moonbit_init` Release 归档、C11 `--verify-default-root` 与本机 iOS Simulator `--custom-root`；负向核验 `scripts/test-host-failures.sh` 与 `check-ui-abi.py` 拒绝错误归档。
- **验收命令与预期**：
  - 干净临时克隆按 `docs/ui-v2/run.md` 替换自定义多组件根（0 `ignore(`，0 修改宿主代码），经 `scripts/build-ui-root.sh` 编译 `--release` 单归档（`moonbit_init=1`），跑通三后端 `moon test ./src -v`（含 3 个 README doctest）、C11 `--verify-default-root` 交互断言与 `scripts/test-ios-ui.sh --custom-root`（`BasisUICustomRootTests`）；
  - 本机完整 `bash scripts/ci.sh`（7/7 阶段）退出 `0`；
  - `git push origin main` 后按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status`，三作业全部 `SUCCESS`。
- **立项切片运行**（`evidence/d0/exp-e01-e02.txt`）：`E-01` 在临时克隆验证三后端 README 3/3 doctest 通过（`native 1.71s`、`js 0.75s`、`wasm-gc 0.73s`）且 `src/pkg.generated.mbti` 0 变更。
- **结束依据**：干净克隆替换核验通过、本地 `ci.sh` 全绿、远端 `origin main` 三平台 CI 全绿。

## 6. 圈计划

### M-01：公开门面收口、`src/ui_demos/` 隔离与 `scripts/check-ui-facade.py` 门禁
- **当前状态**：`已完成`
- **可观察结果**：`src/ui/` 公开门面 47 项泄漏符号（含 `SoftwareCanvasBacking` 与 14 方法、`render_canvas_full_reference`、演示根、黄金类型与原始测试钩子）归零，顶层仅 17 个正交组件构建器、类型仅 33 个；演示根/黄金夹具迁入同构包 `src/ui_demos/`；`scripts/check-ui-facade.py`（正向 + ≥6 类负向变异全拒）接入 `scripts/ci.sh`；三份黄金对账脚本与三后端/C11 零退化通过。
- **覆盖 Task 要求**：`R-01`、`R-02`
- **前置里程碑**：无
- **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、`python3 scripts/check-ui-facade.py`、`python3 scripts/check-ui-facade.py --self-test-mutations`、`moon check --deny-warn` 三后端、`bash scripts/test-moon.sh --target {native,js,wasm-gc}`、`bash scripts/test-ui-native.sh --c11-only`、`python3 scripts/check-ui-nav-canvas-golden.py --self-test-mutations`。
- **退休风险**：无新增（`R-01` 已于 `d1` 经 `E-03` 退休）
- **进度量**：`m01_missing_checks(down)`，初值 `3`（1: `src/ui/` 47 项泄漏归零与 `src/ui_demos/` 隔离；2: `check-ui-facade.py` 含负向变异接入 `ci.sh`；3: 三后端、三份黄金脚本与 C11 常规+ASan 全绿）。
- **量反映不了的完成条件**：Phase 1 锁定路径与 `.deps/*` 零修改；`src/ui_demos/` 业务蓝图源码非注释 `ignore(` 为 `0`；既有软件光栅测试以 `src/ui/canvas_raster_wbtest.mbt` 完整保留并三后端通过。
- **估算圈数及依据**：`1–2` 圈（参考前序任务纯编码步均值 `11.3 min` + 定向验收 `5.7 min`）。
- **初始步划分**：
  - `M-01 / Step 1`：一次性完成 `src/ui_demos/` 迁移、`src/ui/` 门面收口（消除全部 47 项泄漏符号并新增 4 个正交公开方法）、`canvas_raster_wbtest.mbt` 保留、`src/ui_native/` 与黄金对账脚本适配、`scripts/check-ui-facade.py` 实现与接入 `scripts/ci.sh`，全量自查通过后标 `M-01` `待审`。

### M-02：200 轮跨页面 Perceus RC 闭包自捕获与原生资源高压长稳（四端落地）
- **当前状态**：`已完成`
- **可观察结果**：真实复合压测根（嵌套卡片 + 50,000 行虚拟编辑列表 + 导航 + 抽屉 + `@locus` 画布 + 拒帧恢复 + 回调捕获 `Ref`/控制器/`RxList` 诱饵）在三后端、C11（常规 RSS 稳态 + ASan/UBSan）、本机 iOS Simulator XCTest 与 Android API 35 测试代码中全部实现 200 轮挂载/交互/销毁并严格归零。
- **覆盖 Task 要求**：`R-04`、`R-05`
- **前置里程碑**：`M-01`
- **验收命令**：三后端 `bash scripts/test-moon.sh`（含 200 轮用例）、`bash scripts/test-ui-native.sh`（含 C11 Release RSS 稳态 + ASan/UBSan + 本机 iOS Simulator `BasisUIHostTests` ≥15 用例 + Android JNI Clang 检查）、`python3 scripts/check-ui-facade.py`。
- **退休风险**：`R-03`（macOS 端实测；Linux 端由 `M-04` 补齐）、`R-05`（本机 iOS Simulator 200 轮实测；`macos-latest` 由 `M-04` 补齐）
- **进度量**：`m02_missing_checks(down)`，初值 `4`（1: `endurance_demo.mbt` + 三后端 200 轮通过；2: `ui_native` `select_root(4)` + C11 200 轮常规 RSS 稳态 & ASan/UBSan 通过；3: iOS Simulator 200 轮测试通过且纳入 `test-ios-ui.sh`；4: Android 200 轮测试代码与 `build-android-ui.sh` / `check-ui-jni.py` 校验同步就绪且本地 JNI Clang 零警告通过）。
- **量反映不了的完成条件**：工作者须完成负向对照（临时屏蔽一处 `on_cleanup` 回调槽位清零，确认同构 `active_callback_slot_count > 0` 与 C11 Release RSS 稳态校验均精确红灯，还原后绿灯）。
- **估算圈数及依据**：`2` 圈（2 步拆分降低 C11/iOS/Android 跨层返工代价）。
- **初始步划分**：
  - `M-02 / Step 1`：实现 `src/ui_demos/endurance_demo.mbt`、三后端 200 轮测试、`src/ui_native` `select_root(4)` 与 `platforms/shared/basis_ui_roundtrip.c` 200 轮（含严格 `-std=c11` 跨平台 RSS 稳态校验与负向对照证据），通过三后端与 `scripts/test-ui-native.sh --c11-only`。
  - `M-02 / Step 2`：实现 iOS Simulator `BasisUIHostTests.m` 200 轮测试（同步更新 `scripts/test-ios-ui.sh` 用例下限 `14 -> 15` 与结果校验）与 Android `BasisUIHostInstrumentedTest.java` 200 轮测试（同步更新 `scripts/build-android-ui.sh` 用例下限 `14 -> 15` 及 `scripts/check-ui-jni.py` 白名单），通过完整 `bash scripts/test-ui-native.sh`，标 `M-02` `待审`。

### M-03：开箱即用文档收口、可替换业务根通用验证入口与独立干净克隆端到端核验
- **当前状态**：`已完成`
- **可观察结果**：`README.mbt.md`（保留 2 个既有 doctest + 新增 `src/ui/` 零 `ignore(` `.mount()` doctest）、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md`、`scripts/build-ui-root.sh`、C11 `--verify-default-root` 与 iOS `BasisUICustomRootTests` / `scripts/test-ios-ui.sh --custom-root` 全部落地；在独立干净临时克隆按文档替换自定义多组件业务根（0 `ignore(`，0 改宿主代码），编译单一 `--release` 归档（`moonbit_init == 1`）并跑通三后端 README 示例、C11 与本机 iOS Simulator 交互验证。
- **覆盖 Task 要求**：`R-03`、`R-06`、`R-07`
- **前置里程碑**：`M-02`
- **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、`python3 scripts/check-ui-facade.py`、三后端 `bash scripts/test-moon.sh`（验证 3 个 README doctest 均执行）、`bash scripts/test-ui-native.sh`（确认含 `BasisUICustomRootTests` 全量回归仍全绿）、以及独立干净克隆按 `docs/ui-v2/run.md` 替换自定义根并执行三后端 README + `--release` 单 `moonbit_init` + C11 `--verify-default-root` + `scripts/test-ios-ui.sh --custom-root`。
- **退休风险**：无
- **进度量**：`m03_missing_checks(down)`，初值 `3`（1: `README.mbt.md` + `src/moon.pkg` 三后端 doctest 通过；2: 三份权威文档 + `docs/ui-v2/run.md` + `scripts/build-ui-root.sh` + C11/iOS 通用默认根验证入口落地；3: 独立干净克隆自定义根端到端替换通过三后端/C11/iOS Simulator 实测）。
- **量反映不了的完成条件**：自定义多组件根与 README `@ui` 代码非注释 `ignore(` 为 `0`；替换自定义根过程零修改 C11/iOS/Android 宿主源码；主仓工作树不受临时替换污染；`src/pkg.generated.mbti` 仍仅含 `version()`。
- **估算圈数及依据**：`1` 圈（文档、通用默认根入口与干净克隆验证，预计工作者 `~18 min` + 验收 `~8 min`）。
- **初始步划分**：
  - `M-03 / Step 1`：更新全部文档与 `README.mbt.md`、实现 C11 `--verify-default-root` / iOS `BasisUICustomRootTests` / `scripts/test-ios-ui.sh --custom-root` / `scripts/build-ui-root.sh`，在独立干净克隆完成端到端替换核验并归档证据，标 `M-03` `待审`。

### M-04：本地全量 `scripts/ci.sh` 与推送 `origin main` 三平台远端 CI 终验
- **当前状态**：`已完成`
- **可观察结果**：本机完整 `bash scripts/ci.sh`（7/7 阶段）零警告通过；最终代码检查点推送至 `origin main`，GitHub Actions 对应 `HEAD_SHA` 的 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器，含 200 轮真实 View/JNI 测试）三作业 100% 绿色通过。
- **覆盖 Task 要求**：`R-01..R-08`
- **前置里程碑**：`M-03`
- **验收命令**：`bash scripts/ci.sh`、`gh run watch "$RUN_ID" --exit-status`、`gh run view "$RUN_ID" --json jobs,conclusion,headSha`、Phase 1 锁定路径与 `.deps/*` 洁净校验。
- **退休风险**：`R-03`（Linux RSS 最终确认）、`R-04`（Android API 35 模拟器 200 轮实测与三平台 CI 全绿）、`R-05`（`macos-latest` iOS 200 轮最终确认）
- **进度量**：`m04_missing_checks(down)`，初值 `2`（1: 本机完整 `bash scripts/ci.sh` 7/7 通过；2: 推送 `origin main` 且远端三平台 CI 作业全 `SUCCESS`）。
- **量反映不了的完成条件**：`.deps/{delta,layout,locus}` 全程未修改；远端 CI 核验必须匹配最终 `origin/main` 代码提交 `HEAD_SHA`（不得用旧 run 冒充）。
- **估算圈数及依据**：`1–2` 圈（本地 `ci.sh` `~18 min` + 远端三平台 CI `~15–25 min`；若 Android API 35 首次运行需微调则增加 1 圈）。
- **初始步划分**：
  - `M-04 / Step 1`：运行本地完整 `bash scripts/ci.sh`、推送最终代码检查点至 `origin main`、按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认三平台全绿（若远端 Android/macOS/Linux 作业失败则本步修复并重新推绿），标 `M-04` `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**：`M-01`（1 圈）+ `M-02`（2 圈）+ `M-03`（1 圈）+ `M-04`（1 圈）+ `1` 圈缺陷修正缓冲。
- **估算依据与单位成本**：复用同仓前序任务 `composable-nav-and-canvas` 实测单位成本（`docs/composable-nav-and-canvas/retro.md`）：
  - 独立评审：`~4.0 min/次`，运行期复评频率 `0/10`；
  - 工作者：局部门禁编码步均值 `~11.3 min/步`，远端 CI 联调/全量 `ci.sh` 步 `~20–45 min/步`；
  - 验收者：定向验收均值 `~5.7 min/圈`，全量终验（干净克隆完整 `bash scripts/ci.sh`）`~20 min/圈`；
  - 本次新增实测切片：`E-02` 200 轮 50k 同构三后端 `1.47–3.88s`，`E-03` 拆包编译零泄漏验证通过，`test-ui-native.sh --c11-only` `9.44s`，`moon check` 5 样本中位 `0.021s`。
- **下一次估算核对点**：`M-02` 关闭时核对前 3 圈实际耗时、缺陷率与本机 iOS Simulator 200 轮实测耗时。
- **硬预算（独立于估算，不可上调）**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断与队列「各项共同约定」）；已用量：`0 美元`。
  - 其余时间/圈数无硬限额，受 iOS Simulator 单测超时（`scripts/test-ios-ui.sh` 默认 `180s`，见 `R-05` 预设分支）与 GitHub Actions 作业超时约束。
