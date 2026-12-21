# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

以下 3 项均为当前里程碑 `M-03` 范围内的**阻塞实现缺陷**（均在代码提交 `d8d518a` 的干净克隆与真实 Headless Chrome CDP 对抗探针中实测复现；完整输出见 `docs/web-preview-devtools-and-replay/evidence/cycle-4/accept-c4.txt`）；`M-03` 已恢复为 `开放`：

### DEF-M03-01（阻塞，开放，复发同类机制）
- **现象**：开启 UX Audit（或面板展开）后，用户在应用内执行常规交互——点击按钮打开 `BottomSheet`/`ModalDialog`、滚动 `ScrollView`、输入文本、导航手势，或通过工具栏切换暗色/大字号/机型（`pushEnvironmentToHost` 在异步 `requestFrame()` flush 完成之前即同步调用 `refreshInspector()`）——均**不会**在帧提交或滚动后实时刷新 Inspector 与 Audit 叠层/侧栏。
- **证据**（真实 Chrome CDP，干净克隆 `d8d518a`）：
  - `TEST4A_AUDIT_LIVE_SCROLL_SYNC`：Audit 开启时将 `Adv Base Scroll` 滚动 `scrollTop=120` 并等待 200ms，`#basis-audit-overlay` 中 `Tiny Btn` 高亮框仍停留在 `top=46`（`delta=0`，未随滚动移至 `-74`）。
  - `TEST4B_AUDIT_LIVE_INTERACTION_SYNC`：Audit 开启时点击 `Open Sheet`（`sheetOpen=true, baseScrollIsolated=true`）并等待 300ms（不手动调用 `runAudit()`），`#basis-audit-count` 仍滞留 `"3"`、`#basis-audit-overlay` 仍将 3 个已 `a11y_isolated` 的底层问题框画在打开的 `BottomSheet` 之上、`#basis-audit-list` 仍列 `Tiny Btn` 且完全漏报活跃层 `Sheet Tiny Btn`；仅在手动调用 `runAudit()` 后才变为 `"1"`（`["Sheet Tiny Btn"]`）。
  - 代码证据：`platforms/web_ui/main.js#L234-L242`、`#L520-L522`、`#L536-L538` 在 `requestFrame()` 异步 flush 前同步调用 `refreshInspector()`，且 `createBasisWebHost` 未向 `main.js`/`inspector.js` 暴露帧提交与滚动通知。
- **根因机制与模块**：`多副本漂移·platforms/web_ui`（兼涉 `异步竞态`）。
- **能否在任务基线上复现**：否（`inspector.js` 与 Audit 叠层为 `M-03` 新增）。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反核心目标 3、R6（「开启后自动扫描当前可见视图树……在画面叠层实时高亮并在侧栏汇总」）及本步不变量 2；由本步提交 `d8d518a` 引入。

### DEF-M03-02（阻塞，开放）
- **现象**：`platforms/web_ui/inspector.js` 在计算有效背景色时（`#L362`）使用 `bgLayerAlpha = rawBg.a * selfOpacity`，丢失了祖先容器的 `opacity < 1` 传播及离屏组合成语义，导致同一公式同时产生**漏检（假阴性）**与**误报（假阳性）**。
- **证据**（真实 Chrome CDP，干净克隆 `d8d518a`，`TEST3_NESTED_OPACITY_AUDIT`）：
  - **漏检（假阴性）**：白底 `#FFFFFF` -> `Box(opacity=0.5, transparent)` -> `Box(opacity=1.0, bg=#000000)` -> `Text(14pt, #FFFFFF)`（`Nested Opacity Defect`）。屏幕真实渲染为 `#FFFFFF` 字于 `#808080` 底，实际 WCAG 对比度 `3.95:1 < 4.5:1` 必须报警；`runUxAudit` 实测 `hasNestedDefect: false`（因将子卡片误判为不透明 `#000000` 并算出 `5.32:1` 静默放过）。
  - **误报（假阳性）**：黑底 `#000000` -> `Box(opacity=0.5, transparent)` -> `Box(opacity=1.0, bg=#FFFFFF)` -> `Text(14pt, #000000)`（`Nested Opacity Compliant`）。屏幕真实渲染为 `#000000` 字于 `#808080` 底，实际 WCAG 对比度 `5.32:1 >= 4.5:1` 完全合规；`runUxAudit` 实测 `hasNestedCompliantFalsePos: true`（误报 `Contrast 3.98:1 < 4.5:1, fg=#000000, bg=#FFFFFF`）。
- **根因机制与模块**：`状态模型缺维度·platforms/web_ui`。
- **能否在任务基线上复现**：否（`M-03` 新增）。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反核心目标 3、R6、D-04（「沿祖先链自底向上以标准 Porter-Duff `source-over`（含每层 `opacity`）合成有效背景色……对合规控件零误报」）及残余容忍 `0`（UX 体检漏检容忍度为 `0`）。

### DEF-M03-03（阻塞，开放）
- **现象**：当 `Inspect` 已处于开启状态（`inspectEnabled === true`）且用户切至 `Audit` 标签页时，点击 `#basis-audit-list` 中的任一问题项仅选中视图与绘制标尺，未将 `activeTab` 切回 `"inspect"`，导致 `#basis-inspector-pane-inspect` 仍保持 `hidden: true`，用户看不到所选节点的详情卡。
- **证据**（真实 Chrome CDP，干净克隆 `d8d518a`，`TEST2_AUDIT_CLICK_WHEN_INSPECT_ON`）：
  - `inspectEnabled: true, beforeTab: "audit", beforeInspectHidden: true -> click first audit item -> afterTab: "audit", afterInspectHidden: true, afterAuditHidden: false, selectedViewId: 5`。
  - 代码证据：`platforms/web_ui/inspector.js#L1492-L1497` 仅在 `if (!inspectEnabled)` 分支调用 `setInspectEnabled(true)`（副作用切 tab），未在已开启 `inspectEnabled` 时调用 `setActiveTab("inspect")`。
- **根因机制与模块**：`状态模型缺维度·platforms/web_ui`。
- **能否在任务基线上复现**：否（`M-03` 新增）。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反本步不变量 2（「点击任一问题列表项可立即定位并选中对应节点展示其详情与标尺」）与 R6；由 `d8d518a` 引入。

## 根因与范围

- **逃逸证明**：在未修复提交 `d8d518a` 的干净克隆上运行工作者声称通过的 `bash scripts/test-web-ui.sh`（25/25 全部通过，`passed=25 failed=0 unknown=0`），均未暴露上述 3 项缺陷：
  1. `DEF-M03-01`（逃逸类别：**A 验证体系缺陷 + B 用例不足**）：`M-03 2/3` 在点击 `Compliant Open Sheet` 与 `Compliant Open Modal` 后均显式手工调用 `state.inspector.runAudit()`（`scripts/test-web-ui.sh#L8356`、`#L8369`），掩盖了真实交互后 Audit 叠层/列表不自动刷新的问题；`M-03 3/3` 在 `toolbar.setDarkMode/setFontScale` 之后才打开 Inspect/Audit，掩盖了先开 Inspect/Audit 再改环境在 `rAF` 异步 flush 后的同步缺口；且未覆盖 `ScrollView` 滚动后 Audit 叠层实时跟随位移与裁剪。
  2. `DEF-M03-02`（逃逸类别：**B 用例不足**）：`M-03 2/3` 仅构造了单层半透明 `rgba(0,0,0,0.2)` 背景（`opacity=1.0`），未覆盖祖先容器 `opacity < 1.0` 包裹不透明/半透明子卡片+文本的正负双向（假阴性 + 假阳性）对比度用例。
  3. `DEF-M03-03`（逃逸类别：**B 用例不足**）：`M-03 2/3` 仅在 `inspectEnabled === false` 时点击 Audit 列表项，未测试 `inspectEnabled === true && activeTab === "audit"` 状态下点击列表项的面板切换。
- **同类普查与复发分析**：
  - **`DEF-M03-01` 确认为跨里程碑同类机制复发（`多副本漂移·platforms/web_ui`，同 `M-02` `DEF-M02-02`）**：`M-02` 中 `main.js` 通过在多处入口手动散落调用 `toolbar.syncFromEnv` 导致 `Step`/`Reset` 漏同步；`M-03` 沿用同样模式，在 `main.js` 6 处入口手工调用 `refreshInspector()`（甚至在 `requestFrame()` 异步 flush 前），从而漏掉 `host.js` 内生触发的全部帧提交（`Press`、`TextInput`、`NavTransaction`、异步 `ImageLoaded`、延迟 `EnvironmentChanged` flush）与 `ScrollView` 滚动。
  - **结构性修改要求（列入本步完成条件）**：废除 `main.js` 在异步 `requestFrame()` 前零散盲刷 `refreshInspector()` 的模式，改为在宿主唯一权威提交与滚动边界（`host.js` 帧提交完成与 `ScrollView` 滚动更新）发出单一权威通知驱动 `inspector` 刷新（重放批量事件期间合并至重放末尾单次刷新，且在 `inspectEnabled === false && auditEnabled === false` 时保持零 DOM 重建开销）；同时在绘制 Audit 叠层框时尊重 `entry.visibleRect` 裁剪，避免被 `ScrollView` 滚出可视区的问题框溢绘到其它区域之上。
  - **`DEF-M03-02` 同类普查**：凡涉及透明/半透明背景或任意层级 `opacity < 1`（含祖先容器、嵌套卡片、文本/按钮自身 `opacity`、暗色/浅色视口底色）的前景与背景像素合成，必须按统一的离屏组 Porter-Duff `source-over` 语义同时求得实际渲染前景色与背景色，再计算 WCAG 2.x 相对亮度对比度。
  - **`DEF-M03-03` 同类普查**：核对全部从面板/列表触发节点定位的入口（视图树点击、Audit 列表点击、关闭/切换 tab），确保定位后视口标尺与 Inspector 详情面板均处于可见展开态。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03` / `M-03.S1`（同一步续修，闭合 `DEF-M03-01`、`DEF-M03-02`、`DEF-M03-03`，补齐先红后绿回归，重新提审 `M-03`）。
- **要成立的不变量**：
  1. **单一权威实时刷新与可见裁剪（闭合 `DEF-M03-01`，结构性修复）**：
     - 当 `Inspect` 或 `Audit` 任一开启时，凡宿主提交新帧（用户 `Press` 打开/关闭 `BottomSheet`/`ModalDialog`、推入/弹出 `NavigationStack`、`TextInput` 输入、工具栏 `EnvironmentChanged` 经 `rAF` 异步 flush 后、`ImageLoaded` 回填、HMR 重放、`Step`/`Reset`/`Import`）或 `ScrollView` 发生滚动，Inspector 快照/树/详情与 Audit 叠层/列表/计数徽标均须**自动同步更新**，无需手工再次点击或调用 `runAudit()`；
     - 同步发生时机必须在帧实际提交（新布局/样式/隔离态已落入 `views`）之后，而非异步 `requestFrame()` 之前；
     - 当 `Inspect` 与 `Audit` 均关闭时，常规交互与滚动不得执行无谓的树/叠层 DOM 重建；重放批量事件期间不产生重复抖动刷新；
     - `#basis-audit-overlay` 仅在视口内绘制 `visibleRect` 非空的问题框（按 `visibleRect` 裁剪，被 `ScrollView`/`clipsToBounds` 容器完全滚出可视区的节点不在叠层溢绘，但仍保留在 `#basis-audit-list` 汇总列表中且点击可定位）。
  2. **任意层级 `opacity` + Porter-Duff `source-over` 精确对比度合成（闭合 `DEF-M03-02`）**：
     - 对任意深度嵌套的祖先/自身 `bgRgba` 与 `opacity`（包括祖先 `opacity < 1` 包裹不透明子卡片与文本、多层半透明叠加、文本/按钮自身 `opacity < 1`、Light/Dark 视口底色），按与 CSS/UIKit/Android 一致的离屏组 Porter-Duff `source-over` 语义同时合成最终渲染前景像素与背景像素，再计算 WCAG 2.x 相对亮度对比度；
     - 对真实屏幕对比度 `< 4.5:1`（大字号 `< 3.0:1`）的嵌套 `opacity` 组合（如白底 -> `opacity=0.5` -> 黑卡 -> 白字 `3.95:1`）100% 检出；对真实屏幕对比度达标的嵌套 `opacity` 组合（如黑底 -> `opacity=0.5` -> 白卡 -> 黑字 `5.32:1`）0 误报；既有单层半透明遮罩与全部合规/隔离对照保持 100% 准确。
  3. **Audit 列表点击始终呈现详情与标尺（闭合 `DEF-M03-03`）**：
     - 无论点击 `#basis-audit-list` 项前 `inspectEnabled` 是 `false` 还是 `true`、当前处于 `audit` 还是 `inspect` 标签页，点击后均立即开启 `Inspect`、选中该 `viewId`、绘制盒模型与间距标尺、且切至 `inspect` 标签页使 `#basis-inspector-pane-inspect` 可见并展示完整详情卡。
  4. **先红后绿回归与全仓 7/7 门禁零退化**：
     - 在 `scripts/test-web-ui.sh` 的 `M-03` 测试中补充 3 项先红后绿回归（不手工调用 `runAudit()` 直接验证点击开 `BottomSheet`/`ModalDialog`、滚动 `ScrollView` 与工具栏异步 `EnvironmentChanged` 后的自动刷新；嵌套 `opacity < 1` 假阴性+假阳性双向对比度验证；`inspectEnabled=true && activeTab="audit"` 下点击 Audit 列表项切回详情页）；
     - 保持 `scripts/test-web-ui.sh` 25/25 全通、`python3 scripts/check-ui-facade.py --self-test-mutations` 17/17 通过、全部 R8 红线通过、串行全量 7/7 `bash scripts/ci.sh` 零警告通过（若改动仅限于 `platforms/web_ui/` 与 `scripts/test-web-ui.sh` 且 `host.js` 有变动，须确认 Q-01/M-01/M-02/M-03 全量 25/25 零退化与 `dispose()` 全计数器归零）。
- **输入范围**：`platforms/web_ui/{host.js,inspector.js,main.js}`、`scripts/test-web-ui.sh`（严格不触碰任何 Phase 1 锁定文件、`.mbti`、`src/` 生产包与 `.deps/*`）。
- **判定标准与完成条件**：
  - 提交前留存针对 `DEF-M03-01`、`DEF-M03-02`、`DEF-M03-03` 的先红后绿复现证据于 `evidence/cycle-5/`。
  - `bash scripts/test-web-ui.sh` 25/25 全通（`failed=0, unknown=0, m03_inspector_gates_remaining=0`）。
  - `python3 scripts/check-ui-facade.py --self-test-mutations` 与全部 R8 红线通过。
  - 本机串行全量 7/7 `bash scripts/ci.sh`（若改动不涉 `src/` / `platforms/{ios*,android*,shared}/` 可在 `c=5` 验收者干净克隆中做唯一一次全量 `ci.sh`，工作者仍须保证 `tools/basis_tool` `--deny-warn` 与 `test-web-ui.sh` 全绿并给出 `evidence/cycle-5/` 证据；若改动仅限 JS，工作者至少复跑 `scripts/test-web-ui.sh`、`check-ui-facade.py --self-test-mutations` 及 `moon check --deny-warn`）。
  - 留有检查点提交（推送 `origin/web-preview-devtools-and-replay`）与「工作者提案」，并将 `M-03` 重新标为 `待审`。
- **下一圈（`c=5`）预期与预计投入**：
  1. 续用工作者闭合 `DEF-M03-01`、`DEF-M03-02`、`DEF-M03-03`（含先红后绿证据、回归测试、检查点提交与「工作者提案」并将 `M-03` 标为 `待审`）；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 实测 25/25 全通且 3 项缺陷归零（`m03_blocking_defects_remaining=0`）。
  2. 验收者在干净克隆上复验 `python3 scripts/check-ui-facade.py --self-test-mutations`、全部 R8 红线、真实 Headless Chrome CDP（覆盖 `TEST1..TEST5` 全通：无手工 `runAudit()` 下的实时滚动与开 Sheet/Modal 同步、工具栏异步环境刷新、嵌套 `opacity` 正负双向零误报零漏检、Audit 列表点击切回详情页、`dispose()` 全计数归零）以及全量 7/7 `bash scripts/ci.sh` 全部通过，将 `M-03` 标为 `已完成` 并退休 `R-05`。
  3. 预计投入：1 次续用工作者会话（`Gemini Helium (High)`，约 `6–12` 分钟活动墙钟）+ 1 次验收者会话（`Gemini Neon (High)`，约 `24–30` 分钟活动墙钟［含干净克隆全量 7/7 `ci.sh` ~19.5 分钟］）。

## 门禁

- **当前应红（修复 `DEF-M03-01/02/03` 前）**：
  - Audit 开启时滚动 `ScrollView` / 点击打开 `BottomSheet`（不手工调用 `runAudit()`）导致 Audit 叠层与列表滞留旧坐标与已隔离底层节点（`DEF-M03-01`）；
  - 祖先 `opacity < 1` 包裹不透明卡片+文本的 WCAG 对比度同时产生假阴性与假阳性（`DEF-M03-02`）；
  - `inspectEnabled === true && activeTab === "audit"` 时点击 Audit 列表项不切回 `inspect` 详情面板（`DEF-M03-03`）。
- **完成应绿（`M-03` 重新提审时）**：
  - `bash scripts/test-web-ui.sh`（25/25，含 `DEF-M03-01/02/03` 回归，`m03_inspector_gates_passed=3/3, m03_inspector_gates_remaining=0, failed=0, unknown=0`）；
  - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向拒检）；
  - 验收者干净克隆真实 Headless Chrome CDP 对抗探针（`TEST1..TEST5` 全通）+ 全量 7/7 `bash scripts/ci.sh` 零警告通过。
- **不得退化**：
  - Q-01 既有 13/13、M-01 既有 5/5、M-02 既有 4/4（含 `DEF-M02-01`、`DEF-M02-02`）；
  - `tools/basis_tool` `moon check --target native --deny-warn && moon test --target native`；
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、预览链路零 `python3`/零 `npm`、4 个 `.deps/*` 零污染、零私有绝对路径、`dispose()` 严格洁净。

---

## 工作者提案

- **本步（`M-03.S1` 第 1 次续用、`c=5`）修复内容**（代码检查点提交：`73f6013`）：
  1. **`DEF-M03-01`（结构性修复：单一权威实时刷新 + `visibleRect` 裁剪 + 关闭零开销）**：
     - 在 `platforms/web_ui/host.js` 新增可选权威回调 `onFrameCommitted`（`submit()` 完成全部视图/隔离态提交并更新 `acceptedFrames` 后触发，携带 `isReplaying`）与 `onScrollChanged`（`ScrollView` 非回声 `scroll` 回调立即触发，携带 `isReplaying`）；
     - 在 `platforms/web_ui/main.js` 废除 `pushEnvironmentToHost`、`handleResize`、`handleColorSchemeChange` 在异步 `requestFrame()` 前的零散盲刷，统一由 `host.js` 权威回调驱动 `inspector.refresh()`，并在 `remountFresh`、`importTraceJsonAndReplay`、`performHotReload`、`Step` 批量期间通过 `beginInspectorBatch`/`endInspectorBatch` 合并为末尾单次刷新；
     - 在 `platforms/web_ui/inspector.js` 的 `renderAuditOverlay()` 中按 `entry.visibleRect` 裁剪问题框（部分滚出加 `data-audit-clipped="true"` 并按裁剪尺寸绘制，完全滚出时不画入叠层但保留于 `#basis-audit-list` 供点击定位）；在 `refresh()` 开头当 `!inspectEnabled && !auditEnabled` 时直接返回 `null`（新增 `refreshCount` 观测，关闭态 0 无谓重建，切换关闭分支显式隐藏/清空叠层）。
  2. **`DEF-M03-02`（完整预乘 alpha 离屏组合成对比度）**：
     - 在 `platforms/web_ui/inspector.js` 新增 `toPremul`/`overPremul`/`scalePremul`/`fromPremul`/`compositeLayerChain`，按与 CSS/CoreAnimation/`RenderNode` 一致的离屏组 Porter-Duff `source-over` 语义沿完整祖先链自叶到根同时合成最终渲染前景像素与背景像素（`entry.compositeChain`），再计算 WCAG 2.x 相对亮度对比度。
     - 修复假阴性（白底 -> `opacity=0.5` -> 黑卡 -> 白字实测检出 `3.98:1 < 4.5:1`）与假阳性（黑底 -> `opacity=0.5` -> 白卡 -> 黑字实测 `0` 误报）。
  3. **`DEF-M03-03`（统一 `focusViewInInspector` 切回详情页）**：
     - 在 `platforms/web_ui/inspector.js` 将视图树点击与 Audit 列表点击统一收口至 `focusViewInInspector(viewId)`：无论此前 `inspectEnabled` 为 `false` 还是 `true`，均开启 Inspect、切回 `activeTab = "inspect"` 并选中目标节点绘制标尺与展示 `#basis-inspector-pane-inspect` 详情卡。
  4. **扩展 `scripts/test-web-ui.sh` 回归断言**：
     - `M-03 2/3` 新增嵌套 `opacity(0.5)` 正负双向用例、无手工 `runAudit()` 下的 `ScrollView` 实时滚出裁剪与回滚恢复、`BottomSheet`/`ModalDialog` 打开后的自动实时刷新、面板全关 `refreshCount === 0` 及 `inspectEnabled=true && activeTab="audit"` 点击列表项切回详情页断言；
     - `M-03 3/3` 改为**先开 Inspect+Audit 再改暗色/`1.35x`**，断言异步 `requestFrame()` 之前不盲刷、`drainRaf()` 提交后自动同步暗色视口底色 `0x0f172aff`。
- **先红后绿证据与验证结果**（`docs/web-preview-devtools-and-replay/evidence/cycle-5/`）：
  - **修复前 RED**：`red-before-fix.txt`（`RED_COUNT=5`，完整复现 `DEF-M03-02` FN+FP、`DEF-M03-03` `TAB_STUCK`、`DEF-M03-01` `UNCLIPPED_OVERLAY` + `NO_HOST_HOOKS`）。
  - **修复后 GREEN**：`green-after-fix.txt`（`GREEN_COUNT=5 RED_COUNT=0`，`fn_detected=1 (3.98:1) fp_count=0`、`activeTab=inspect inspectPaneHidden=false`、`closed refreshCount=0`、`overlay clipped 0 boxes / partial 0px+18px`）。
  - **`bash scripts/test-web-ui.sh`**：`25/25` 通过（`failed=0 unknown=0 m03_inspector_gates_passed=3/3 m03_inspector_gates_remaining=0`）— `test-web-ui.txt`。
  - **`python3 scripts/check-ui-facade.py --self-test-mutations`**：正向 + 17/17 负向拒检通过 — `check-ui-facade.txt`。
  - **`tools/basis_tool` `moon check --target native --deny-warn`**：零警告通过 — `basis-tool-check.txt`。
  - **真实 Headless Chrome CDP + R8 红线**：`CHROME_CDP_C5_PASS`（`idleRefreshes=0`、嵌套 `opacity` 检出 `Nested Opacity Defect` 且 0 误报 `Nested Opacity Compliant`、`inspectEnabled=true && activeTab="audit"` 点击后 `tab="inspect", inspectHidden=false`、部分滚动裁剪 `0px/18px clipped=true`、全滚出 `inOverlay=false, inList=true`、零手工 `runAudit()` 打开 `BottomSheet` 自动变为 `count="1", overlayCount=1, labels=["Sheet Tiny Btn"]`、暗色异步 `rAF` 同步 `vpBgAfter=0x0f172aff`、`dispose()` 全零泄漏）；全部 R8 红线全绿 — `cdp-and-r8.txt`。
- **实际投入**：约 `7` 分钟活动墙钟。
- **进度量的本步值及来源**：`m03_inspector_gates_remaining = 0`（来自 `scripts/test-web-ui.sh`），3 项缺陷均已在本地与真实 Chrome CDP 闭合；`M-03` 重新标为 **`待审`**。
- **下一步提案及理由**：仅修改 `platforms/web_ui/{host.js,inspector.js,main.js}` 与 `scripts/test-web-ui.sh`（零 `src/` 与原生宿主改动），提请 `c=5` 验收者在干净克隆上复验 `test-web-ui.sh`（25/25）、`check-ui-facade.py --self-test-mutations`、R8 红线、真实 Chrome CDP 对抗探针（`TEST1..TEST5`）与唯一一次本机全量 7/7 `bash scripts/ci.sh`，通过后将 `M-03` 标为 `已完成`、退休 `R-05` 并进入最终里程碑 `M-04`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
