```text
status: 实现中
design-round: 0/3
cycle: 6/6
current-milestone: M-04
milestones: 3/4
risks: 5/5
progress: m04_ci_platforms_remaining(down): 5, 0 || 4, 0 || 2, 0 || 3, 0 || 3, 1, 0 || 4
reentries: 0
next-step: M-04.S1（合并最新 origin/main、本机终检、推送分支并创建正式 PR，守候 GitHub Actions ubuntu-latest / macos-latest / ubuntu-24.04 三平台全绿后 --merge 合入 main，保留远端分支）
```

# Phase 2 Web 预览调试工具链与确定性 HMR 事件重放 — 设计文档

## 1. 背景与基线

- **任务来源**：队列 `basis-web-preview.md` 中 `Q-02`（`web-preview-devtools-and-replay`），依赖已合入 `main` 的 `Q-01`（`web-preview-vertical-spine`）。
- **基线提交与环境**（实测证据见 `evidence/d0/baseline.txt`）：
  - Git revision：`d91933e9cf3933e18a303a2b6861616d47db51d6`（分支 `web-preview-devtools-and-replay`，从 `main` 切出，工作树除本任务文档目录外干净）。
  - 四只读上游固定提交：`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`。
  - 工具链：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Google Chrome 159.0.8154.108`。
- **基线门禁状态**：
  - `bash scripts/test-web-ui.sh`：13/13 通过，耗时 `24.6s`（`m01_checks_remaining=0`, `m02_capabilities_remaining=0`, `m03_web_gates_remaining=0`）。
  - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向变异拒检）：通过（`ui_values=18 ui_types=39 ui_methods=436 builders=11 blueprints=7 leaked=0 ignore_hits=0 unknown=0`）。
  - `cd tools/basis_tool && moon check --target native --deny-warn && moon test --target native`：零警告通过。
- **立项前查明的两个关键现状**：
  1. MoonBit `--target js` 原始产出的 `bundle.js` 含顶层 `$PanicError` 声明，在同一 JS 作用域二次加载直接抛出 `SyntaxError: Identifier '$PanicError' has already been declared`；经 IIFE `(() => {\n...\n})();\n` 封装后，同一作用域连续 5 次热替换并重放 `modal_sheet_interactive_root` 全部通过，中位耗时 `27.57ms`，`dispose()` 严格洁净（`evidence/d0/exp_iife_hotswap_and_replay.txt`）。
  2. `platforms/web_ui/host.js` 当前 `computeLocalPoint` 直接用 `ev.clientX - rect.left`，在 `transform: scale(fitScale)` 缩放舞台下会得到缩放后 CSS 像素而非 `@layout` 逻辑坐标，须在 `M-02` 统一接入 `visualScale` 换算。

## 2. 目标与完成定义

| Task 目标 / 要求 | 承重核心目标 | 确立方式 | 取舍 |
|---|---|---|---|
| 核心目标 1（确定性录制与 HMR 自动重放） | 核心目标 1 | 契约 `C-01`（`scripts/test-web-ui.sh` M-01 5 项 + 真实 Chrome CDP 核验） | 无 |
| 核心目标 2（移动端环境实时模拟控制栏） | 核心目标 2 | 契约 `C-02`（`scripts/test-web-ui.sh` M-02 4 项 + 真实 Chrome CDP 核验） | 无 |
| 核心目标 3（可视化检查器、UX 体检器与全门禁合入） | 核心目标 3 | 契约 `C-03`（`scripts/test-web-ui.sh` M-03 3 项 + 7/7 `scripts/ci.sh` + 三平台 CI 合入） | 无 |
| `R1` 事件录制、安全折叠压缩、轨迹 JSON 与重置 | 核心目标 1 | `C-01`（折叠有界性、单步/清空重置、JSON 导出/导入正负例） | 无 |
| `R2` IIFE 免刷新热替换、HMR 自动重放与重构降级 | 核心目标 1 | `C-01`（真实 `--watch` 外部多包修改样式热重放 + 结构变更截断降级 + `dispose=1`） | 无 |
| `R3` 5 机型预设、横竖屏翻转、Fit-to-Window 缩放 | 核心目标 2 | `C-02`（预设/翻转/视觉缩放解耦与缩放下指针/拖拽坐标精度） | 无 |
| `R4` 暗色+快捷键、安全区叠层、软键盘与大字号滑块 | 核心目标 2 | `C-02`（全字段 `EnvironmentChanged` 载荷 + 软键盘遮罩/安全区标尺 + 组合 HMR 保持） | 无 |
| `R5` Inspect 盒模型/间距标尺、双格式色值与视图树检索 | 核心目标 3 | `C-03`（悬停/点选/屏蔽穿透、`WireRect` 与父/兄弟标尺、`#RRGGBB` + `Color::rgb(...)`、树检索） | 无 |
| `R6` 一键 UX Audit（`<44pt` 热区、WCAG 对比度、文本截断） | 核心目标 3 | `C-03`（注入 3 类缺陷 100% 检出、合规节点与 `a11y_isolated` 隔离层 0 误报、点击定位） | 无 |
| `R7` 扩展 `scripts/test-web-ui.sh` 全量回归 | 核心目标 1–3 | `C-01`、`C-02`、`C-03` 叠加保留 Q-01 全部 13/13 断言 | 无 |
| `R8` Phase 1/门面/零 Python/npm/零上游污染红线 | 核心目标 3 | `check-ui-facade.py`（正负向）、受限 PATH 验证、`git diff` 锁定清单、7/7 `ci.sh` | 无 |
| `R9` 三平台 CI 全绿 `--merge` 合入 `main` 与干净克隆终验 | 核心目标 3 | `M-04` PR checks（`ubuntu-latest`/`macos-latest`/`ubuntu-24.04`）+ `origin/main` 干净克隆 | 无 |

**完成定义**：全部核心目标契约（`C-01`、`C-02`、`C-03`）通过，全部风险（`R-01..R-05`）已退休，全部里程碑（`M-01..M-04`）标记为 `已完成`。

## 3. 决定登记

### D-01：IIFE 封装 `bundle.js` 与分类 SSE `reload` 载荷实现同页免刷新 HMR
- **结论**：在 `tools/basis_tool/src/web_preview.mbt` 读取构建产物处统一以 `(() => {\n<bundle>\n})();\n` 包裹产出 `bundle.js`；在 `web_preview.mbt` 拆离 `assets_dir` 与 `web_ui_dir` 文件指纹，并通过 `web_server_stub.c` 在 SSE `reload` JSON 中附带 `kind` 字段（`"bundle"` / `"assets"` / `"shell"`，保留既有 `gen` 字段：`{"gen":N,"kind":"bundle"}`）。前端收到 `kind === "bundle"`（或省略 `kind`）且保持状态开关开启时，先 `dispose()` 旧实例并校验洁净，移除旧 `<script>`，加载 `/__bundle.js?gen=<N>`，按当前模拟环境重新 `mount` 并同步重放事件队列；收到 `kind === "assets"` 时原地缓存破坏刷新 `/__assets/` 图像且保留状态；收到 `kind === "shell"` 时整页刷新。
- **理由**：免去整页刷新方可把录制队列、环境工具栏与 Inspector 状态无损保留在内存；IIFE 封装彻底消除 MoonBit JS 顶层 `$PanicError` 重声明 `SyntaxError`，无需 `eval()`/`new Function()`，兼容严格浏览器环境与既有 `vm.runInNewContext` 测试。
- **证据**：`evidence/d0/exp_iife_hotswap_and_replay.txt`（原始二次求值报 `SyntaxError`；IIFE 5 次同作用域热替换 + 重放 5/5 通过，中位 `27.57ms`）。
- **被否方案**：① `sessionStorage` + 整页 `location.reload()`（会打断页面状态、闪烁白屏、丢失正在调节的工具栏/Inspector 上下文）；② `fetch()` + `new Function()`（依赖动态代码求值且不解决直接 `<script>` 复载）。
- **错了的返工后果**：须修改 `tools/basis_tool/src/web_preview.mbt` 与 `platforms/web_ui/main.js` 的热加载入口（限于 `M-01` 内）。

### D-02：独立 `platforms/web_ui/replay.js` 模块负责录制、安全折叠、重放与降级截断
- **结论**：在 `platforms/web_ui/host.js` 仅暴露最小可观测接口（`onEventSent` 回调、`getEnvironment`、`applyReplayEvent`、`refreshAssets`），将确定性录制、折叠压缩、版本化 JSON（`basis-web-trace/v1`）序列化校验、同步重放、单步/重置与降级截断全部内聚在 `platforms/web_ui/replay.js`。
  - **录制范围**：记录用户与环境驱动的有效 `UplinkEvent`（`EnvironmentChanged`、`Press`、`PointerDown`/`PointerUp`/`PointerCancel`、`ScrollChanged`、`TextInputSnapshot`、`TextInputFocus`、`TextInputSubmit`、`NavTransaction`、`CanvasA11yAction`），并附带目标视图元信息 `{ viewKind, a11yLabel }`（仅用于重放兼容校验，不进入二进制线缆）；**不录制**异步派生的 `ImageLoaded`/`ImageFailed`（新挂载的 `SetImage` 会自然重新触发）。
  - **安全折叠规则**：① 同 `viewId` 连续 `ScrollChanged` 折叠为末条；② 同 `viewId` 连续非提交态 `TextInputSnapshot`（无跨视图事件、无 `TextInputSubmit`/`TextInputFocus`/`Press` 间隔）折叠为末条；③ 连续 `EnvironmentChanged` 折叠为末条；④ 同 `(viewId, transactionId)` 连续 `NavTransaction(Progress)` 折叠为末条。
  - **状态同步回放与降级保护**：重放 `TextInputSnapshot` 时同步写入 DOM `value`/选区并递增宿主 `textVersion` 对齐版本栅栏；重放 `ScrollChanged` 时在防回声抑制栅栏内写入 `scrollLeft`/`scrollTop` 并入队事件；每步重放前校验目标 `viewId` 存在且 `view.kind` 匹配（`viewId > 0`），入队与 `flush()` 须返回成功且无异常——任一步失配或抛错时立即**截断失效尾部 `[i..end)`、保留已成功前缀 `[0..i)`** 并在顶部状态条显示非阻塞降级提示。
- **理由**：避免把重放与 UI 逻辑耦合进 `host.js`（已 3,270 行），确保 `host.js` 保持纯粹的协议与 DOM 宿主职责，并使录制/折叠/降级可被独立单测与端到端复用。
- **证据**：`platforms/web_ui/host.js`、`evidence/d0/exp_iife_hotswap_and_replay.txt`。
- **被否方案**：直接录制原始二进制 `Uint8Array`（无法在重放时动态重写递增 `eventSeq`/`hostGen`/`textVersion` 或做结构性 `viewKind` 兼容校验与人类可读 JSON 导出）。
- **错了的返工后果**：涉及 `replay.js` 与 `host.js` 的录制/重放接口调整（影响 `M-01` 及 `M-02` 环境联动测试）。

### D-03：独立 `platforms/web_ui/toolbar.js` 与视觉缩放坐标解耦
- **结论**：新增 `platforms/web_ui/toolbar.js` 实现移动端环境模拟控制栏与视口舞台包装：
  - 内置 5 种机型预设：`iPhone SE (375×667, @2x, safe 20/0/0/0)`、`iPhone 14 (390×844, @3x, safe 47/0/34/0)`、`iPhone 16 Pro (393×852, @3x, safe 59/0/34/0)`、`iPhone 16 Pro Max (440×956, @3x, safe 62/0/34/0)`、`Android (360×800, @3x, safe 24/0/16/0)`；支持横竖屏翻转（交换宽高并旋转安全区）；
  - Fit-to-Window 缩放仅对舞台外层施加 CSS `transform: scale(fitScale)`，**严禁改变**传给 `@ui` 的逻辑 `width`/`height`/`scale`；向 `createBasisWebHost` 传入 `getVisualScale`（默认 `() => 1`），`host.js` 的 `computeLocalPoint` 与 `NavigationStack`/`BottomSheet` 拖拽增量按 `visualScale` 还原逻辑坐标；
  - Light/Dark 切换按钮 + 快捷键（`Alt+D`，焦点在 `INPUT`/`TEXTAREA`/`isContentEditable` 时严格忽略）；安全区半透明刘海/Home Indicator 标尺叠层开关 + 四边 `safe_area` 自定义输入；`keyboard_inset` 滑块（`0..360pt`）+ 一键 `300pt` 切换按钮 + 底部同步模拟软键盘视觉遮罩（`pointer-events: none` 不阻断下方/焦点验证）；`font_scale` 滑块（`0.85..2.0`）+ `1.0x`/`1.35x` 快捷按钮；全部变更通过标准 `UplinkKind::EnvironmentChanged` 发送。
- **理由**：实测发现 `host.js:computeLocalPoint` 直接做 `clientX - rect.left`，若不解耦 `visualScale`，Fit-to-Window 缩放下点击与抽屉手势均会错位；全部状态经标准 `EnvironmentChanged` 发送则天然纳入 `replay.js` 录制与 HMR 重放。
- **证据**：`platforms/web_ui/host.js#L1716-L1733`、`evidence/d0/exp_env_and_audit_slice.txt`（5 种预设 `EnvironmentChanged` 中位 `2.09ms`）。
- **被否方案**：通过 CSS `zoom` 缩放（非标准属性，跨浏览器 `getBoundingClientRect` 行为不一致）。
- **错了的返工后果**：影响 `toolbar.js` 与 `host.js` 坐标换算（限于 `M-02` 与 `M-03` Inspect 拾取）。

### D-04：独立 `platforms/web_ui/inspector.js` 实现盒模型标尺、双格式色值与活跃层 UX 体检
- **结论**：新增 `platforms/web_ui/inspector.js`，严格只读 `host.getViews()` / `host.getRootChildren()` / `host.measurer.get(shapedTextId)` 与当前环境：
  - **视口空间几何**：从根遍历累积 `(x, y)` 并扣减祖先 `ScrollView` 的 `(scrollLeft, scrollTop)`，得到每个活跃节点的视口逻辑 `WireRect`；Inspect 开启时在视口叠层捕获 `pointermove`/`pointerdown`/`click`（`stopPropagation` + `preventDefault` 彻底屏蔽穿透业务触发），关闭时立即解除并清理叠层；
  - **标尺与详情卡**：绘制选中/悬停节点精确 `WireRect` 框、与父容器四边内壁间距及最近可见兄弟间距标尺；可折叠侧边视图树支持按 `view_id` / `ViewKind` / `a11y_label` 过滤定位；详情卡同时显示 `#RRGGBB` 与 `Color::rgb(0xRR, 0xGG, 0xBB)`（含 alpha < 255 时的 `#RRGGBBAA` / `Color::rgba(0xRR, 0xGG, 0xBB, 0xAA)`）双格式一键复制色值，以及圆角、边框、透明度、字号、字重、`max_lines`/`ellipsis` 与 `a11y` 属性；
  - **UX Audit 活跃层与算法**：跳过 `detached`、关闭态 `BottomSheet`/`ModalDialog`、非激活页、`hidden`、`effectiveOpacity <= 0` 及任何 `a11yIsolated === true`（或其祖先隔离）的节点；
    1. 点击热区预警：对活跃 `Button`、`TextField`、`MultilineTextField` 或显式 `pointerEvents === true` 的可交互节点（排除纯容器且未启用 `pointerEvents` 的节点），宽或高 `< 44.0pt` 即报警；
    2. 文本对比度与截断预警：沿祖先链自底向上以标准 Porter-Duff `source-over`（含每层 `opacity`）合成有效背景色至视口底色，再按 WCAG 2.1 相对亮度计算对比度（正文 `< 4.5:1`，大字号 `fontSize >= 18pt` 或 `fontWeight >= 700 && fontSize >= 14pt` `< 3.0:1` 即报警）；同时检查 `shaped.truncated === true` 或测量宽/高超出布局框（容差 `0.5pt`）即报截断/溢出预警。
- **理由**：直接消费宿主结构化几何/颜色/塑形边表，比从浏览器 `getComputedStyle` 反推更精确且 100% 匹配 `@layout` / `@ui_wire` 权威值，且在无头 Node 桩与真实 Chrome 下行为完全一致。
- **证据**：`evidence/d0/exp_env_and_audit_slice.txt`（30 视图树扫描中位 `0.005ms`）。
- **被否方案**：依赖浏览器 `getComputedStyle`（在 Node 确定性 DOM 桩中不可用，且难以还原多层半透明与 `ShapedTextId` 精确截断态）。
- **错了的返工后果**：仅限 `inspector.js` 与 `M-03` 测试断言。

### D-05：严格守住红线、零 Python/npm 预览依赖与单次 PR 三平台 CI 策略
- **结论**：① 预览运行路径（`scripts/preview-web-ui.sh`、`tools/basis_tool/`、`platforms/web_ui/`）严格零 `python3` / 零 `npm` 依赖，全部前端模块使用浏览器原生 ES Module，且 `platforms/web_ui/` 不得出现 `.c`/`.h` 文件；② 严禁触碰任何 Phase 1 锁定文件、`src/*.mbti`、`src/app/*.mbti`、`src/ui/*.mbti` 或 `.deps/*`；③ 常规功能里程碑（`M-01`/`M-02`）仅推送分支检查点并在本机跑 `scripts/test-web-ui.sh` + `tools/basis_tool` 检查，待 `M-03` 完成全部功能后再串行运行本机全量 7/7 `bash scripts/ci.sh`，并在 `M-04` 一次性开启正式 PR 跑三平台 GitHub Actions CI 后 `--merge` 合入 `main`。
- **理由**：遵循队列「各项共同约定」与组织级 `macos-latest` 并发槽位约束（Q-01 实测单次 `macos-latest` 约 `89m`、本机全量 `ci.sh` 约 `19.5m`）。
- **证据**：`docs/web-preview-vertical-spine/retro.md`（Q-01 终态统计）、`evidence/d0/baseline.txt`。
- **被否方案**：每个里程碑开启 PR 跑全量三平台 CI（浪费约 `3 × 89m` `macos-latest` 队列时间）。
- **错了的返工后果**：若 `M-03` 前引入意外门面或跨平台破坏，会在 `M-03` 本机 7/7 `ci.sh` 暴露，故 `M-01`/`M-02` 验收均附跑轻量 `python3 scripts/check-ui-facade.py` 与 `tools/basis_tool` `moon check --deny-warn` 防提前漂移。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | MoonBit `--target js` 产出的 `bundle.js` 能否通过 IIFE 封装在同一 JS 作用域无冲突重复求值并保持 `dispose()` 严格洁净 | `D-01`、`D-02` | 立项期最小实验（`evidence/d0/exp_iife_hotswap_and_replay.txt`）：实测原始二次求值报 `SyntaxError`，IIFE 封装后 5/5 次热替换 + 重放通过（中位 `27.57ms`），`liveTexts=0`、`retireViolations=0`。 | **已退休**（立项期） |
| `R-02` | 全部 5 种机型/大字号/软键盘预设经标准 `EnvironmentChanged` 与实时视图树几何/WCAG 扫描的性能与协议兼容性 | `D-03`、`D-04` | 立项期最小实验（`evidence/d0/exp_env_and_audit_slice.txt`）：5/5 预设通过（中位 `2.09ms`），30 视图树扫描中位 `0.005ms`。 | **已退休**（立项期） |
| `R-03` | 真实 `--watch` 外部多包源码修改触发 SSE `reload` 后，重放 `TextInputSnapshot`（版本栅栏）与 `ScrollChanged`（防回声栅栏）及结构重构失效尾部截断在真实浏览器与 Node 下是否完全无竞态、无回声、零泄漏 | `D-01`、`D-02` | 在 `M-01` 通过 `scripts/test-web-ui.sh`（真实 HTTP/SSE `--watch` 外部多包修改源码 + 重构移除视图）与验收者真实 Chrome CDP 探针消除（`evidence/cycle-1/accept-c1.txt`：V1->V2 热重放后输入版本栅栏与防回声全通、V2->V3 重构降级截断安全、`dispose()` 全项归零）。 | **已退休**（`c=1`，`M-01` 验收） |
| `R-04` | Fit-to-Window CSS `transform: scale(fitScale)` 下，真实浏览器中指针点击、`NavigationStack`/`BottomSheet` 拖拽手势及后续 Inspect 坐标拾取是否存在亚像素/滚动偏移偏差 | `D-03`、`D-04` | 在 `M-02` 通过 `scripts/test-web-ui.sh` 缩放断言与验收者真实 Chrome CDP 在 `< 1.0` 缩放比（`0.4384` / `0.4147`）下实测点击、边滑、抽屉拖拽与 `resize` 隔离消除（`evidence/cycle-2/accept-c2.txt`、`evidence/cycle-3/accept-c3.txt`）。 | **已退休**（`c=3`，`M-02` 验收） |
| `R-05` | 复杂嵌套滚动 + 多层半透明背景 + 打开 `BottomSheet`/`ModalDialog`（`a11y_isolated`）场景下，UX Audit 活跃层过滤与 WCAG 对比度/截断判定是否会出现漏检或误报 | `D-04` | 在 `M-03` 通过专门构造的含注入 3 类缺陷 + 合规对照 + 被隔离底层缺陷节点 + 未订阅环境静态根的综合测试（`test-web-ui.sh` 25/25），叠加干净克隆真实 Chrome CDP（`TEST0..TEST5` 含 `TEST4D` 双向 `ops.is_empty()` 与嵌套 `opacity` 离屏组合成）及全量 7/7 `scripts/ci.sh`（18m56s）核验消除（`evidence/cycle-6/accept-c6.txt`）。 | **已退休**（`c=6`，`M-03` 验收） |

## 5. 验收契约（A 类）

全部三条核心目标均属 **A 类（已有外部可执行判定器）**，残余容忍一律抄录自 Task 价值判断：**`0`**。

### C-01：确定性交互事件录制与 HMR 热重载状态自动重放（核心目标 1）
- **适用条件与结束依据**：覆盖 `platforms/web_ui/{replay.js,host.js,main.js,index.html,styles.css}` 与 `tools/basis_tool/src/{web_preview.mbt,web_server_stub.c}`；所有 5 项 M-01 断言、Q-01 既有 13 项及受限 PATH 检查全部通过且无未决阻塞项时结束。
- **人口权威来源**：`scripts/test-web-ui.sh` 中 Q-01 既有 13 项 + M-01 新增 5 项全量用例（含内置根、仓外独立多包 `--watch` 真实文件修改/重构热重编、结构性枚举全部 10 类录制 `UplinkKind`）；`tools/basis_tool` `moon check --target native --deny-warn`。
- **信任基**：MoonBit `0.1.20261207` 编译器、Node `22+` 运行时、本机 Chrome CDP、`scripts/check-ui-facade.py`。
- **未知即失败**：`scripts/test-web-ui.sh` 对 `UplinkKind` 录制分类表含未知分支检测（任何未显式归类为「录制」或「排除」的 `UplinkKind` 判 `unknown > 0` 并失败）；坏轨迹 JSON 未被拒绝即失败。
- **残余容忍**：`0`。
- **资格化方式**：正向（外部多包打开 `BottomSheet` + 输入文本 + 改样式触发 `--watch` 重放保留状态且新样式生效；折叠有界；JSON 往返；单步/重置）+ 负向对照（故意重构删除/替换按钮触发降级截断与提示而不抛未捕获异常；注入坏 JSON/非法版本/未知 kind 必被拒绝；原始未封装 bundle 二次求值必报 `SyntaxError` 而 IIFE 封装通过）。
- **立项真实切片运行**：`evidence/d0/exp_iife_hotswap_and_replay.txt` —— 5 次同作用域 IIFE 热替换 + 重放 `modal_sheet_interactive_root`：`passed=5, failed=0, unknown=0`，中位单位成本 `27.57ms`/次；基线 `scripts/test-web-ui.sh` `13/13` 通过（`24.6s`）。

### C-02：移动端环境实时模拟控制栏（核心目标 2）
- **适用条件与结束依据**：覆盖 `platforms/web_ui/{toolbar.js,host.js,main.js,index.html,styles.css}`；全部 4 项 M-02 断言通过、无缩放坐标偏差且组合 HMR 重放保留暗色与 `1.35x` 大字号时结束。
- **人口权威来源**：`scripts/test-web-ui.sh` 中 M-02 新增 4 项全量用例（覆盖全部 5 种机型预设、横竖屏、Fit-to-Window 缩放、Light/Dark + 快捷键、4 边 `safe_area`、软键盘 `0..360pt`/`300pt`、大字号 `0.85x..2.0x`/`1.0x`/`1.35x` 及标准 `EnvironmentChanged` 88B/104B 载荷）。
- **信任基**：`platforms/web_ui/wire.js`（已与 `src/ui_wire` 黄金逐字节对齐）、MoonBit `UiApp` 响应式引擎、Node `22+`、本机 Chrome CDP。
- **未知即失败**：任何环境预设字段非法、Fit-to-Window 改变发往 `@ui` 的逻辑尺寸/`scale`、或在输入框聚焦时快捷键误切主题均直接失败。
- **残余容忍**：`0`。
- **资格化方式**：正向（5 预设 + 横竖屏 + 缩放下点击/拖拽 + 暗色/安全区/软键盘/大字号全联动 + 组合 `--watch` HMR 重放）+ 负向对照（输入框聚焦按快捷键不得切暗色；非法负值 `safe_area` 或超界 `font_scale`/`keyboard_inset` 必被钳位/拒绝而不产生非法线缆帧）。
- **立项真实切片运行**：`evidence/d0/exp_env_and_audit_slice.txt` —— 5 种预设驱动真实 `media_forms_root` `EnvironmentChanged`：`passed=5, failed=0, unknown=0`，中位单位成本 `2.09ms`/次。

### C-03：可视化样式检查器、UX 体检器、全仓红线与三平台 CI 合入（核心目标 3）
- **适用条件与结束依据**：覆盖 `platforms/web_ui/{inspector.js,main.js,index.html,styles.css}`、全仓红线与 `M-04` 三平台 CI 合入；全部 M-03 断言、本机 7/7 `bash scripts/ci.sh`、三平台 GitHub Actions CI 及 `origin/main` 干净克隆复验全绿时结束。
- **人口权威来源**：① `scripts/test-web-ui.sh`（全部 Q-01 + M-01 + M-02 + M-03 断言）；② `python3 scripts/check-ui-facade.py`（含 `--self-test-mutations` 17 项变异）；③ 本机全量 7/7 `bash scripts/ci.sh`；④ GitHub Actions 三平台作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35）；⑤ Phase 1 锁定文件列表与 `.deps/{delta,layout,locus,headless}` 洁净度检查。
- **信任基**：仓库既有 `scripts/ci.sh`（7/7）、`scripts/check-ui-facade.py`、`scripts/test-native-hosts.sh`、GitHub Actions 三平台 runner。
- **未知即失败**：UX Audit 对注入的 3 类缺陷任一漏检、对合规节点或被 `a11y_isolated` 隔离层任一误报、门面检查 `unknown > 0` 或 `leaked > 0`、任一 CI 作业失败均直接失败。
- **残余容忍**：`0`。
- **资格化方式**：正向（盒模型/父壁与兄弟间距/双格式色值/树检索/Inspect 屏蔽穿透；故意注入 `< 44pt` 按钮、低对比度文本、截断文本 100% 检出并点击定位）+ 负向对照（合规 `>= 44pt` 按钮、高对比度非截断文本、被打开 `BottomSheet`/`ModalDialog` 隔离的底层缺陷节点均 0 误报；Inspect 关闭后恢复业务点击且 0 残留监听；`check-ui-facade.py --self-test-mutations` 17/17 负向拒检）。
- **立项真实切片运行**：`evidence/d0/exp_env_and_audit_slice.txt`（5 次实时视图树几何/WCAG 扫描：`passed=5, failed=0, unknown=0`，`views=30`，中位 `0.005ms`）+ `evidence/d0/baseline.txt`（`check-ui-facade.py` 正向 + 17/17 负向通过）。

## 6. 圈计划

| 里程碑 | 覆盖要求 | 前置 | 可观察结果 | 验收命令 | 退休风险 | 进度量（初值 -> 目标） | 估算圈数 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|
| **M-01**（竖切，**已完成**） | `R1`、`R2`、`R7`(a-c)、`R8` | 无 | `bundle.js` IIFE 可重复热载；`replay.js` 实现事件录制、折叠压缩、同页 HMR 自动重放、结构重构安全降级提示、单步/重置与轨迹 JSON 导出/导入；外部多包 `--watch` 改样式后 `BottomSheet`+输入原地保持且新样式生效 | `bash scripts/test-web-ui.sh`；`cd tools/basis_tool && moon check --target native --deny-warn && moon test --target native`；`python3 scripts/check-ui-facade.py`；受限 PATH 检查；验收者真实 Chrome CDP 探针 | `R-03`（已退休） | `m01_replay_checks_remaining(down)`: `5 -> 0` | `1–2` 圈（实测 `1` 圈） | **`M-01.S1`**：实现 `web_preview.mbt`/`web_server_stub.c` IIFE 与分类 SSE、`host.js` 重放钩子、`replay.js`、`main.js`/`index.html`/`styles.css` HMR 状态栏与 `test-web-ui.sh` M-01 5 项断言 |
| **M-02**（**已完成**） | `R3`、`R4`、`R7`(d)、`R8` | `M-01` | 紧凑环境模拟控制栏上线：5 机型预设、横竖屏、Fit-to-Window 缩放（解耦 `@ui` 逻辑尺寸且精确换算指针/拖拽坐标）、Light/Dark + 快捷键（含 macOS `Option+D`）、安全区标尺与四边自定义、`keyboard_inset` 滑块/`300pt`/模拟软键盘遮罩、`font_scale` `0.85x..2.0x`/`1.0x`/`1.35x`；组合场景「暗色 + `1.35x` + `BottomSheet` + 输入 -> `--watch` 热重放」与 `Step`/`Reset` 工具栏单一权威同步全通过 | `bash scripts/test-web-ui.sh`；`python3 scripts/check-ui-facade.py`；验收者真实 Chrome CDP 缩放/环境探针 | `R-04`（已退休） | `m02_env_checks_remaining(down)`: `4 -> 0`；`m02_blocking_defects_remaining(down)`: `2 -> 0` | `1–2` 圈（实测 `2` 圈） | **`M-02.S1`**：实现 `toolbar.js`、`host.js` `visualScale` 坐标换算、外壳 UI 与快捷键集成及 `test-web-ui.sh` M-02 4 项断言（含组合 HMR 场景与 `DEF-M02-01/02` 回归） |
| **M-03**（**已完成**） | `R5`、`R6`、`R7`(e)、`R8` | `M-02` | Inspect 盒模型/父壁与兄弟间距标尺、`#RRGGBB` + `Color::rgb(...)` 双格式可复制色值、可折叠视图树检索与一键 UX Audit（`<44pt` 热区、WCAG 对比度、文本截断，尊重 `a11y_isolated` 活跃层零误报，含 `ops.is_empty()` 静态根双向同步）；本机全量 7/7 `bash scripts/ci.sh` 零警告通过 | `bash scripts/test-web-ui.sh`；`python3 scripts/check-ui-facade.py --self-test-mutations`；串行全量 7/7 `bash scripts/ci.sh`；红线/上游/私有路径检查；验收者真实 Chrome CDP Inspector/Audit 探针 | `R-05`（已退休） | `m03_inspector_gates_remaining(down)`: `3 -> 0`；`m03_blocking_defects_remaining(down)`: `3 -> 1 -> 0` | `1–2` 圈（实测 `3` 圈） | **`M-03.S1`**：实现 `inspector.js`、外壳 Inspector/视图树/Audit 面板、`test-web-ui.sh` M-03 3 项断言，并串行跑通本机全量 7/7 `bash scripts/ci.sh` |
| **M-04**（**待审**） | `R9`、`R8` | `M-03` | 同步最新 `origin/main`、创建正式 PR、GitHub Actions `ubuntu-latest`/`macos-latest`/`ubuntu-24.04` 三平台 CI 全绿并 `--merge` 合入 `origin/main`（保留远端分支），验收者在 `origin/main` 干净克隆终验通过 | `gh pr checks web-preview-devtools-and-replay --watch`；`git merge-base --is-ancestor`；`origin/main` 干净克隆运行 `bash scripts/test-web-ui.sh` + 7/7 `bash scripts/ci.sh` | 无（全部风险已在 `M-03` 前退休） | `m04_ci_platforms_remaining(down)`: `4 -> 0` | `1` 圈 | **`M-04.S1`**：合并 `origin/main`、本机终检、推送建 PR、守三平台 CI 全绿并 `--merge` 合入 `main` |

**量反映不了的各里程碑附加完成条件**：
- `M-01..M-03` 均须满足：Q-01 既有 13/13 断言零退化、`platforms/web_ui/` 零 `.c`/`.h` 文件、预览链路零 `python3`/零 `npm` 依赖、Phase 1 锁定文件与 3 份 `.mbti` 零改动、4 个 `.deps/*` 零污染、入库产品文件零私有绝对路径、`dispose()` 后 `is_strictly_clean == 1` 且 `liveTexts == 0`/`pendingTimers == 0`/`globalListeners == 0`。
- `M-04` 须额外满足：PR 合入提交已落于 `origin/main` 且未删除远端分支 `web-preview-devtools-and-replay`。

## 7. 估算与硬预算

- **预计总圈数**：`C = 6`（历史依据：直接引用上一个同仓同类任务 `Q-01` `docs/web-preview-vertical-spine/retro.md` 的实测单位成本——纯功能工作者步中位 `7.0m`/均值 `9.2m`，常规功能验收圈中位 `6.5m`/均值 `6.3m`，含本机全量 7/7 `ci.sh` 步约 `42m`［其中 `ci.sh` `19.5m`］、含干净克隆全量 `ci.sh` 验收圈 `22–28m`，含三平台 CI 合入步约 `111m`［`macos-latest` `89m`］，复评率 `0/8`）。
  - 4 个里程碑各基准 `1` 圈 = `4` 圈，预留 `2` 圈用于浏览器 DOM/缩放/Audit 边角迭代缓冲，合计 `C = 6`。
  - **下一次估算核对点**：`M-01` 验收完成时（核对 `M-01` 实际圈数与单步耗时是否落在预期区间）。
- **硬预算（来自 Task 价值判断，不随估算上调）**：
  - 外部付费验证上限：**`0 美元`**（已用量：`$0`）。
  - 圈数与墙钟无用户设定的硬上限（按共享规范超过 `C` 不自动停止）。
