# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-01/D-02/R-01/K-1/M-01（src/ui 公开门面收口、SoftwareCanvasBacking 与拆包私有依赖） | 1) 违反 Task R-02（承重核心目标 1）：设计文档仅盘点并移除 32 项符号，遗漏了 R-02 明文要求移出的 SoftwareCanvasBacking 结构体及其 14 个公开方法（src/ui/pkg.generated.mbti L596-612，实际应移出 11 顶层值 + 15 类型 + 21 方法 = 47 项），且 src/ui/virtual_host.mbt L384（VirtualView.canvas_backing : SoftwareCanvasBacking?）与 L1114-1125 直接依赖 SoftwareCanvasBacking，不能简单移包或私有化否则编译失败；2) R-01 宣称 6 个演示/黄金文件对 src/ui/ 私有成员 0 依赖并已退休，但实查源码发现 src/ui/nav_canvas_golden.mbt:495 直接访问私有字段 app.core.canvases.get(v.view_id)，L485 依赖 v.canvas_backing，L716/L800 依赖拟删除的 UiApp::dispatch_event_bytes 立即返回值。后果：违反 R-02 且关键拆包主张已被源码证伪，将在 M-01 触发编译失败与跨包接口返工。需明确 SoftwareCanvasBacking/VirtualView.canvas_backing 归属、nav_canvas_golden 获取 SceneGraph 与替代 dispatch_event_bytes 的方案，并补真实编译/拆包验证后才可退休 R-01。 | closed | d1: 已修订 D-01/D-02/R-01/K-1/M-01：将 SoftwareCanvasBacking 与 render_canvas_full_reference 私有化并将 VirtualView.canvas_backing 设为 priv mut，测试辅助移入 canvas_raster_wbtest.mbt，新增 4 个正交公开读出/桥接方法（canvas_pixel_size/sample_canvas_rgba/canvas_diff_against_full_redraw/ViewHandle::from_id），删除 dispatch_event_bytes 与私有化 canvas_pointer_raw，nav_canvas_golden 改用 enqueue_event_bytes+tick 校验重复事务；经真实临时克隆三后端+ui_native --deny-warn 拆包编译实验 E-03 实证 47/47 泄漏符号归零（evidence/d1/exp-e03.txt）。 |
| B-02 | d0 | blocking | D-02 第 4 条/K-1/M-01（check-ui-facade.py 的 ignore( 扫描范围） | D-02 第 4 条与 M-01 要求扫描 src/ui/（非测试源码）强制非注释 ignore( 为 0，但实查 src/ui/ 核心库非测试源码含 70+ 处合法库内部 ignore(（builders.mbt 17、canvas.mbt 15、core.mbt 19、virtual_host.mbt 11、navigation.mbt 8、virtual_list.mbt 7、scroll.mbt 5、text_input.mbt 5，含全部 10 个 Builder 的 mount(self) -> Unit { ignore(self) }），而 3 个演示文件非注释 ignore( 为 0。Task 核心目标 1 要求的是业务示例及 README.mbt.md UI 代码 0 非注释 ignore(。后果：契约定义未经源码实证且与代码事实矛盾，按现设计在 M-01 必然失败或迫使破坏性改写库内部实现。需将 0 ignore( 范围精确收口到业务演示/压测蓝图、README.mbt.md @ui 代码块与自定义业务根模板，并在切片上给出实测计数。 | closed | d1: 已修订 D-02 第 4 条/K-1/M-01：将 0 非注释 ignore( 扫描精准收口至业务蓝图层（src/ui_demos/ 业务蓝图、README.mbt.md @ui 代码块与自定义业务根模板），不误扫 src/ui/ 库内部合法 mount(self) { ignore(self) }；E-03 Part 1 实测 3 个业务演示蓝图均为 0（库内部 84，evidence/d1/exp-e03.txt）。 |
| B-03 | d0 | blocking | D-04/K-3/M-03（R-03 与 R-07 自定义业务根替换后的 C11 与 iOS Simulator 交互验证机制） | Task 核心目标 3、R-03、R-07 要求在干净临时克隆替换默认根为自定义多组件业务根（不改 C11/UIKit/JNI/Java 宿主代码），并跑通 C11 与本机 iOS 模拟器交互验证。但实查源码发现：1) platforms/shared/basis_ui_roundtrip.c 仅调用 basis_ui_select_root(0..3) 跑内置根，不挂载测试被替换后的默认 active_root；2) platforms/ios_ui/BasisUIHostTests.m:529-597 的 testLiveAppWindowMountAndInteractiveUIKit 硬编码断言默认根包含 Showcase Root/Profile Card/Counter Title/Toggle Color/Increment，且 scripts/test-ios-ui.sh 硬编码要求执行全部用例并提取三份黄金 JSON，替换默认根后运行必然失败。后果：按现设计在 M-03 无法完成自定义业务根的 C11/iOS 真实交互验收，将引发跨层方案返工。需在 D-04/K-3/M-03 明确不改宿主业务代码即可挂载并交互验证任意自定义默认根的 C11 与 iOS Simulator 通用验证模式/入口。 | closed | d1: 已修订 D-04/K-3/M-03：设计零修改宿主业务代码的通用自定义默认根验证入口——C11 basis_ui_roundtrip 新增 --verify-default-root（动态遍历视图树并支持 --expect-* 断言）、iOS BasisUIHostTests.m 新增独立测试类 BasisUICustomRootTests（动态发现并交互真实 UIView/CoreText，CI 默认模式亦全量通过）及 scripts/test-ios-ui.sh --custom-root 模式，配合 scripts/build-ui-root.sh 闭环验证任意自定义多组件根。 |
| B-04 | d0 | blocking | R-02/K-2（过早以内存宿主 E-02 退休 iOS Simulator 200 轮 180s 超时风险） | R-02 将是否超出 iOS 180s 单测超时（scripts/test-ios-ui.sh:105 硬设 -default-test-execution-time-allowance 180）列为不确定量，但仅凭同构内存宿主 E-02（native 3.88s，不创建 UIView/CALayer/CoreText/CGContext）即将 R-02 整体标为已退休，导致风险清单缺失真实 iOS Simulator 200 轮耗时与 180s 超时风险。后果：违反评审条件 3/4（未验证部分须列为风险，验证不真实）；若真实 UIKit/CoreText 200 轮在本机或 macos-latest 逼近 180s 将无预设分支而在 M-02/M-04 返工。需将 iOS Simulator 真实 UIKit/CoreText 200 轮耗时与 180s 超时拆分为开放风险，写明预决分支并在 M-02/M-04 实测退休。 | closed | d1: 已修订 R-02/R-05/K-2/M-02/M-04：将 R-02 收口为同构内存宿主三后端耗时（已由 E-02 退休），拆出独立开放风险 R-05 覆盖 iOS Simulator 真实 UIKit/CoreText 200 轮耗时与 180s 单测超时并写明预决分支（M-02 本机实测、M-04 macos-latest 最终退休）。 |
| N-01 | d0 | note | D-03/R-03（basis_ui_roundtrip.c 跨平台 RSS 头文件与严格 -std=c11） | scripts/test-ui-native.sh 以严格 -std=c11 -Wall -Wextra -Werror -Wswitch-enum 编译 platforms/shared/basis_ui_roundtrip.c（未定义 _POSIX_C_SOURCE/_DARWIN_C_SOURCE）。M-02 引入 macOS mach_task_basic_info 与 Linux /proc/self/statm + sysconf + getrusage 时需注意条件编译特征宏与零警告兼容。 | note | |
| N-02 | d0 | note | D-03/R-05（scripts/check-ui-jni.py 白名单与 iOS/Android 用例下限同步） | scripts/check-ui-jni.py:84-120 硬编码了 expected_native 白名单；若 M-02 为 Android JNI 引用归零断言新增 native 查询方法，须同步更新 check-ui-jni.py，并把 test-ios-ui.sh:143 与 build-android-ui.sh:189 的测试发现下限从 14 同步提升至 15。 | note | |
| N-03 | d1 | note | D-04/M-03（build-ui-root.sh 与 check-ui-abi.py / test-ios-ui.sh 下限衔接） | scripts/check-ui-abi.py:50-53 读取 out/{ui_native.a,generated.o,basis_ui_host.o,basis_ui_roundtrip.o}，M-03 实现 scripts/build-ui-root.sh 时须在该输出目录一并编译上述 .o 与 basis_ui_roundtrip 可执行文件；另 M-03 新增 BasisUICustomRootTests 后 iOS 全量用例数将由 15 增至 16（满足 >=15，也可在 M-03 将 test-ios-ui.sh 下限同步提升至 16）。 | note | |


## 评审结论（d0 · 首次立项的评审）

- **结论**：`需要修订`（`design-round` 推进至 `1/3`，`status` 保持 `立项中`）。
- **四条件逐条核验**：
  1. **无未反驳阻塞问题**：未通过（存在 `B-01`、`B-02`、`B-03`、`B-04` 四项 `open` 阻塞问题）。
  2. **核心目标契约与全称编号要求确立方式**：未通过（`B-01` 遗漏 `R-02` 明文要求移出的 `SoftwareCanvasBacking` 及 14 个方法、`B-02` 将 `0 ignore(` 范围错扩至 `src/ui/` 核心库非测试源码、`B-03` 缺少自定义默认根在 C11 与 iOS Simulator 交互验证的可行入口）。
  3. **真实切片运行、单位成本与未验证部分列为风险**：未通过（`B-01` 拆包“0 私有依赖”未经真实编译验证且被 `nav_canvas_golden.mbt:495` 等源码证伪；`B-04` 仅凭内存宿主 `E-02` 提前退休了 iOS Simulator 200 轮 180s 超时风险）。
  4. **风险消除方式、立项期义务退休与首里程碑竖切**：未通过（`R-01` 不应退休、`R-02` 遗漏 iOS 真实 UIKit/CoreText 200 轮开放风险；首里程碑 `M-01` 本身满足竖切要求）。
- **注意事项（不阻塞）**：`N-01`（`basis_ui_roundtrip.c` 严格 `-std=c11` 下的跨平台 RSS 头文件特征宏）、`N-02`（`check-ui-jni.py` `expected_native` 白名单与 iOS/Android 用例数下限 `14 -> 15` 同步）。
- **下一步**：主 agent 存快照 `design-d0` 后进入再设计（`d1`），逐项修/驳/转换 `B-01..B-04`，补足拆包编译最小验证与 `K-1` 真实切片计数后重提首次立项的评审。


## 评审结论（d1 · 首次立项的评审）

- **结论**：`通过`（`status` 推进至 `实现中`，`next-step` 设为 `M-01 / Step 1`，`design-round: 1/3`）。
- **上轮阻塞项复核（`diff design-d1` + 源码与实验核验）**：
  - `B-01`（`closed` 确认成立）：实测基线 `src/ui/pkg.generated.mbti` 共 `28` 顶层值、`48` 类型、`376` 方法（合计 `452` 成员），全部 `47` 项泄漏符号（11 顶层值 + 15 类型含 `SoftwareCanvasBacking` + 21 方法含 `SoftwareCanvasBacking::*` 14 项与 `dispatch_event_bytes`/`canvas_pointer_raw`/`capture_view_snapshots`/`to_canonical_json` 4 项）均已被 `D-01` 精准覆盖；`E-03` 在临时干净克隆实证 `SoftwareCanvasBacking` 私有化 + 4 个正交公开方法 + `src/ui_demos/` 拆包后，三后端与 `src/ui_native/` `--deny-warn` 全绿，公开门面精确收敛为 `17` 顶层值、`33` 类型、`359` 方法、`0` 泄漏；核实 `scripts/ci.sh` 与 `scripts/update-mbti.sh` 自动发现 `src/ui_demos/` 归入同构包。
  - `B-02`（`closed` 确认成立）：`D-02 第 4 条`/`K-1`/`M-01` 已将 `0` 非注释 `ignore(` 扫描范围精准收口为业务蓝图层（`src/ui_demos/` 业务蓝图、`README.mbt.md` `@ui` 代码块与自定义业务根模板），与 `src/ui/` 库内部合法 `Builder::mount(self) { ignore(self) }` 无冲突。
  - `B-03`（`closed` 确认成立）：`D-04`/`K-3`/`M-03` 明确了零修改宿主源码的通用默认根验证机制（`scripts/build-ui-root.sh` + C11 `basis_ui_roundtrip --verify-default-root` + iOS `BasisUICustomRootTests` 与 `scripts/test-ios-ui.sh --custom-root`），完整支撑 `R-03`/`R-07` 端到端验收。
  - `B-04`（`closed` 确认成立）：`R-02` 收口为同构内存宿主三后端耗时（已由 `E-02` 退休），独立拆出开放风险 `R-05` 覆盖 iOS Simulator 真实 UIKit/CoreText 200 轮耗时与 `180s` 超时及预决分支（`risks: 2/5`）。
- **四条件逐条核验**：
  1. **无未反驳阻塞问题**：通过（`B-01..B-04` 全部有证据闭合，无新阻塞项；记 `N-03` 不阻塞）。
  2. **核心目标契约与全称编号要求确立方式**：通过（`K-1`/`K-2`/`K-3` 字段齐全、残余容忍与 Task 一致均为 `0`，`R-01..R-08` 全量覆盖无遗漏）。
  3. **真实切片运行、单位成本与未验证部分列为风险**：通过（`K-1` 有 `facade-audit-baseline.txt`/`exp-e03.txt`/`unit-costs.txt`，`K-2` 有 `exp-e01-e02.txt` 200 轮切片与 C11 基线，`K-3` 有 `E-01` 临时克隆三后端 README doctest 切片；未验证的跨平台 RSS、Android 200 轮、iOS 真实 UIKit/CoreText 200 轮均已列为 `R-03`/`R-04`/`R-05`；估算 `C = 6` 引用前序实测单位成本与本任务切片耗时，硬预算独立单列）。
  4. **风险消除方式、立项期义务退休与首里程碑竖切**：通过（`R-01..R-05` 均有消除方式与预决分支，立项期义务 `R-01`/`R-02` 已实证退休，`M-01` 为可运行、可验收的端到端竖切片）。
- **注意事项（不阻塞）**：新增 `N-03`（`M-03` 实现 `scripts/build-ui-root.sh` 与 `scripts/check-ui-abi.py` 产物依赖及 iOS 用例数 `16 >= 15` 衔接）。
- **下一步**：`M-01 / Step 1`（预期与预计投入已写入验收记录 `basis-v2-facade-and-endurance-acceptance.md`）。
