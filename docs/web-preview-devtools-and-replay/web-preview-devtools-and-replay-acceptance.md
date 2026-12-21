# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

无（`M-02` 的 2 项阻塞缺陷 `DEF-M02-01`、`DEF-M02-02` 均已先红后绿修复并在 `c=3` 干净克隆与真实 Headless Chrome CDP 上独立复验闭合；`M-02` 已标为 `已完成`，风险 `R-04` 已退休，当前进入 `M-03`）。

## 根因与范围

- 当前里程碑 `M-03` 尚无缺陷卡片。
- `M-02` 已关闭缺陷归档索引（检索行已写入 `retro.md`，完整实测证据见 `evidence/cycle-3/accept-c3.txt`）：
  - `DEF-M02-01`（已关闭，提交 `b407419`）：`上游契约不符·platforms/web_ui`，补齐 macOS 物理 `Option+D`（`key="∂", code="KeyD"`）与 `isComposing`/可编辑焦点负向拦截。
  - `DEF-M02-02`（已关闭，提交 `b407419`）：`多副本漂移·platforms/web_ui`，`main.js` 6 处重挂/回放/单步/重置/导入入口统一收口至单一权威同步路径，消除多副本失步。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03` / `M-03.S1`（实现可视化 Inspect 盒模型/间距标尺/双格式色值/可折叠视图树检索与一键 UX 几何/无障碍体检叠层，补齐 `scripts/test-web-ui.sh` M-03 3 项回归，退休风险 `R-05`，并串行跑通本机全量 7/7 `bash scripts/ci.sh`）。
- **要成立的不变量**：
  1. **可视化 Inspect 盒模型、间距标尺、双格式色值与可折叠视图树（`R5`、`D-04`）**：
     - 开启 Inspect 模式后，在预览叠层对悬停或点选的任意活跃视图（包括 Fit-to-Window `visualScale < 1.0` 缩放态与嵌套 `ScrollView` 滚动偏移态）精确绘制视口空间 `WireRect(x, y, width, height)` 尺寸框、与父容器四边内壁间距标尺及与最近可见兄弟节点间距标尺线；
     - 侧边可折叠视图树面板完整展示当前视图层级，并支持按 `view_id`、`ViewKind` 或 `a11y_label` 实时过滤检索，点击树项可高亮并选中对应节点；
     - 详情卡完整展示所选节点的双格式可复制色值——不透明色同时显示 `#RRGGBB` 与 `Color::rgb(0xRR, 0xGG, 0xBB)`，非不透明色（`alpha < 255`）同时显示 `#RRGGBBAA` 与 `Color::rgba(0xRR, 0xGG, 0xBB, 0xAA)`——以及圆角、边框、透明度、字号、字重、`max_lines`/`ellipsis` 与 `a11y` 属性；
     - Inspect 开启期间必须屏蔽点击/指针穿透到被检视图（不触发业务 `Press`/输入/导航，不向录制队列写入业务事件）；关闭 Inspect 后业务交互立即完全恢复，且 `dispose()` 或关闭时零残留监听器与定时器泄漏；HMR 热重放或环境变更后 Inspector/视图树与新 `activeHost` 保持同步不报错。
  2. **一键 UX 几何与无障碍体检叠层（`R6`、`D-04`、`R-05`）**：
     - 严格尊重 `a11y_isolated` 仅扫描当前活跃可见层：跳过 `detached`、关闭态 `BottomSheet`/`ModalDialog`、非激活页、`hidden`、`effectiveOpacity <= 0` 及任何 `a11yIsolated === true`（或其祖先被隔离）的底层节点；
     - **点击热区不足预警**：对活跃可交互控件（`Button`、`TextField`、`MultilineTextField` 或显式 `pointerEvents === true` 的节点，排除未启用 `pointerEvents` 的纯布局容器），宽或高 `< 44.0pt` 必报热区预警；`>= 44.0pt` 合规控件 0 误报；
     - **文本对比度与截断预警**：沿祖先链自底向上按标准 Porter-Duff `source-over`（含每层 `opacity`）合成有效背景色至不透明祖先或视口底色，计算 WCAG 2.x 相对亮度对比度——正文 `< 4.5:1`、大字号（`fontSize >= 18pt` 或 `fontWeight >= 700 && fontSize >= 14pt`）`< 3.0:1` 必报对比度预警；文本测量发生截断（`truncated === true`）或测量宽/高超出分配布局框（容差 `0.5pt`）必报截断/溢出预警；高对比度非截断合规文本 0 误报；
     - 体检结果在画面叠层实时高亮并在侧栏分组汇总，点击任一问题列表项可立即定位并选中对应节点展示其详情与标尺。
  3. **端到端回归覆盖与全仓 7/7 门禁零退化（`R7`(e)、`R8`）**：
     - 扩展 `scripts/test-web-ui.sh` 新增 `M-03` 3 项自动化检查（并在汇总行输出 `m03_inspector_gates_passed=3/3 m03_inspector_gates_remaining=0`）：① Inspect 盒模型/父壁与兄弟间距/`ScrollView` 偏移/缩放态坐标拾取、双格式色值（`rgb` + `rgba`）、可折叠视图树检索、屏蔽点击穿透与关闭零泄漏；② 专门构造的综合测试根（故意注入 `< 44pt` 按钮、低对比度文本［含多层半透明合成］、截断/溢出文本，以及合规对照节点和被打开 `BottomSheet`/`ModalDialog` `a11y_isolated` 隔离的底层缺陷节点）实现 3 类缺陷 100% 检出、合规与被隔离层 0 误报及点击定位；③ 与 HMR 热重放/环境切换（暗色+大字号+缩放）联动无漂移、无泄漏；
     - 保持 Q-01 13/13 + M-01 5/5 + M-02 4/4 + M-03 3/3（共 25/25，`failed=0, unknown=0`）全通；
     - 串行运行本机全量 7/7 `bash scripts/ci.sh`（含 iOS 无头模拟器 XCTest，严禁并发运行两份 `ci.sh`）零警告通过，`python3 scripts/check-ui-facade.py --self-test-mutations`（17/17 负向拒检）通过，全部 R8 红线（Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、预览链路零 `python3`/`npm`、4 `.deps/*` 零污染、零私有绝对路径、`dispose()` 严格洁净）全通。
- **输入范围**：`platforms/web_ui/{inspector.js,main.js,host.js,index.html,styles.css}` 与 `scripts/test-web-ui.sh`（严格不触碰任何 Phase 1 锁定文件、`src/` 生产包与 `.deps/*`）。
- **判定标准与完成条件**：
  - `bash scripts/test-web-ui.sh` 25/25 全通（`failed=0, unknown=0, m03_inspector_gates_remaining=0`）。
  - `python3 scripts/check-ui-facade.py --self-test-mutations` 通过。
  - 本机全量 7/7 `bash scripts/ci.sh` 零警告通过（输出存入 `evidence/cycle-4/`）。
  - 全部 R8 红线通过；工作者留下检查点提交（推送至 `origin/web-preview-devtools-and-replay`）、`evidence/cycle-4/` 证据与本文件末尾「工作者提案」，并将 `M-03` 标为 `待审`。
- **下一圈（`c=4`）预期与预计投入**：
  1. 工作者完成 `M-03.S1`、留有检查点提交与「工作者提案」并将 `M-03` 标为 `待审`；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 实测 25/25 全通（`m03_inspector_gates_remaining=0, failed=0, unknown=0`）。
  2. 验收者在干净克隆上复验 `python3 scripts/check-ui-facade.py --self-test-mutations`、全部 R8 红线、真实 Headless Chrome CDP（覆盖缩放态 Inspect 拾取/标尺/双格式色值/树检索/屏蔽穿透及活跃层 UX Audit 正负向零误报）与全量 7/7 `bash scripts/ci.sh` 均通过，将 `M-03` 标为 `已完成` 并退休最后一项风险 `R-05`。
  3. 预计投入：1 次工作者会话（`Gemini Helium (High)`，约 `30–45` 分钟活动墙钟［含串行全量 `ci.sh` ~19.5 分钟］）+ 1 次验收者会话（`Gemini Neon (High)`，约 `25–30` 分钟活动墙钟［含干净克隆全量 `ci.sh` ~19.5 分钟］）。

## 门禁

- **当前应红（`M-03` 实现前）**：
  - `platforms/web_ui/inspector.js` 尚未存在；Inspect 盒模型/间距标尺/双格式色值/可折叠视图树检索与一键 UX Audit（`< 44pt` 热区、WCAG 对比度、文本截断、`a11y_isolated` 活跃层过滤）及 `M-03` 3 项自动化检查尚未落地。
- **完成应绿（`M-03` 提审时）**：
  - `bash scripts/test-web-ui.sh`（25/25，`m03_inspector_gates_passed=3/3, m03_inspector_gates_remaining=0, failed=0, unknown=0`）；
  - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向拒检）；
  - 本机串行全量 7/7 `bash scripts/ci.sh`（零警告通过）；
  - 验收者干净克隆 + 真实 Headless Chrome CDP Inspect/Audit 探针 + 全量 `ci.sh` 复验通过。
- **不得退化**：
  - Q-01 既有 13/13、M-01 既有 5/5、M-02 既有 4/4（含 `DEF-M02-01` macOS `Option+D` 与 `DEF-M02-02` `Step`/`Reset` 工具栏单一权威同步）；
  - `tools/basis_tool` `moon check --target native --deny-warn && moon test --target native`；
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、预览运行链路零 `python3`/零 `npm`、4 个 `.deps/*` 零污染、零私有绝对路径、`dispose()` 严格洁净。

---

## 工作者提案

- **本步（`M-03.S1`、`c=4`）完成内容**（检查点提交：`d8d518a`）：
  1. 新增 `platforms/web_ui/inspector.js`（纯原生 ES Module，零外部依赖，严格只读 `host.getRootChildren()` / `host.getView()` / `host.measurer.get(shapedTextId)` 与当前环境，零侵入 `host.js`/`toolbar.js`/`replay.js`/`wire.js`）：
     - **Inspect 盒模型、间距标尺与拾取**：累积父节点位移并扣减祖先 `ScrollView` `(scrollLeft, scrollTop)` 与过渡 `progress` 变换，精确计算视口空间 `WireRect(x, y, width, height)` 与 `visibleRect` 裁剪；绘制悬停/选中框、尺寸角标、父容器四边内壁间距标尺与最近可见正交兄弟间距标尺线；开启时 `#basis-inspector-overlay`（`z-index: 4500`, `pointer-events: auto`）注册交互监听器并 `preventDefault()`/`stopPropagation()` 彻底屏蔽点击穿透到被检视图（不触发业务 `Press`、不写入录制队列），关闭即刻卸载全部 overlay 监听器（`overlayListenerCount === 0`），`dispose()` 全监听与定时器归零；
     - **可折叠视图树与详情卡**：完整渲染视图层级，支持节点折叠/展开、全展/全折、按 `view_id`（含 `#id`）、`ViewKind`、`a11y_label` 实时过滤并自动保留祖先路径；详情卡展示 `WireRect`、相对坐标、父内壁与兄弟间距摘要、双格式一键复制色值（不透明 `#RRGGBB` + `Color::rgb(0xRR, 0xGG, 0xBB)`，非不透明/透明 `#RRGGBBAA` + `Color::rgba(0xRR, 0xGG, 0xBB, 0xAA)`）、圆角、边框、透明度（含有效透明度）、字号、字重、`max_lines`/`ellipsis`/`truncated`、测量尺寸及 `a11yRole`/`a11yLabel`/`a11yIsolated`/`pointerEvents`/`clipsToBounds`；
     - **一键 UX Audit 活跃层叠层**：严格跳过 `detached`、关闭态 `BottomSheet`/`ModalDialog`、非激活页、`hidden`、`effectiveOpacity <= 0` 及任何 `a11yIsolated === true`（或其祖先隔离）底层节点；检出 ① `< 44.0pt` 可交互热区（`Button`/`TextField`/`MultilineTextField`/`pointerEvents === true`）；② 基于标准 Porter-Duff `source-over`（含每层 `opacity`）多层半透明合成与 WCAG 2.1 相对亮度对比度（正文 `< 4.5:1`，大字号 `fontSize >= 18pt` 或 `fontWeight >= 700 && fontSize >= 14pt` `< 3.0:1`）；③ `truncated === true` 或测量宽/高超出分配布局框（容差 `0.5pt`）。支持点击问题列表项自动定位选中节点并绘制标尺。
  2. 更新 `platforms/web_ui/index.html`、`platforms/web_ui/styles.css`（新增 `.basis-workspace` 并排布局、DevTools 工具栏开关 `Inspect`/`Audit` + 计数徽标、右侧可折叠面板 `#basis-inspector-panel` 及 `#basis-audit-overlay`/`#basis-inspector-overlay` 叠层；开启/收起侧栏自动触发 `toolbar.updateFitScale()`）。
  3. 更新 `platforms/web_ui/main.js`：接入 `createInspectorController`，在全部重挂/环境变更/HMR 热重放/`Step`/`Reset`/`importTraceJsonAndReplay`/非工具栏 `resize`/`color-scheme` 变更处同步调用 `inspector.refresh()`，在 `beforeunload` 调用 `inspector.dispose()`，并在 `window.__BASIS_WEB_PREVIEW__.inspector` 暴露实例。
  4. 扩展 `scripts/test-web-ui.sh` 新增 `M-03` 3 项回归（`m03_inspector_gates_passed=3/3 m03_inspector_gates_remaining=0`）：
     - `M-03 1/3`：Inspect 盒模型、父壁与兄弟间距、`ScrollView` 偏移、`visualScale=0.5` 拾取、双格式色值（`rgb`/`rgba`/透明）及复制、字号/字重/`max_lines`/`ellipsis`/`a11y`、树折叠/搜索、屏蔽点击穿透、关闭 `overlayListenerCount=0` 与 `dispose()` 0 泄漏；
     - `M-03 2/3`：真实仓外独立多包综合测试根（含 `ScrollView` + 多层半透明叠加 + `BottomSheet` + `ModalDialog` 两级隔离）验证 3 类缺陷（`< 44pt`、低对比度、Porter-Duff 半透明合成低对比度、截断/溢出）100% 检出、合规控件与被隔离层 0 误报及点击列表定位，含 `0.5pt` 容差边界；
     - `M-03 3/3`：真实 `--watch` HMR + 暗色 + `1.35x` 大字号联动，验证源码改色与修复小按钮热重编后 Inspector 双格式色值实时同步更新（`#2563EB -> #10B981`）且 Audit 实时清零已修复项。
- **实际投入**：约 `26` 分钟活动墙钟（含串行全量 7/7 `bash scripts/ci.sh` `19m1s`）。
- **对照预期完成情况**：
  - `bash scripts/test-web-ui.sh`：`25/25` 通过（`passed=25 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m03_gates_passed=2/2 m01_replay_checks_passed=5/5 m02_env_checks_passed=4/4 m03_inspector_gates_passed=3/3 m03_inspector_gates_remaining=0`），证据：`docs/web-preview-devtools-and-replay/evidence/cycle-4/test-web-ui.txt`。
  - `python3 scripts/check-ui-facade.py --self-test-mutations`：正向 + 17/17 负向变异拒检通过，证据：`docs/web-preview-devtools-and-replay/evidence/cycle-4/check-ui-facade.txt`。
  - R8 红线与真实 Headless Chrome CDP 探针：`platforms/web_ui/` 零 `.c`/`.h`、锁定文件与 3 份 `.mbti` 零改动、入库文件零 `/Users/`、预览链路零 `python3`/`npm`、4 `.deps/*` 零污染；真实 Headless Chrome CDP 在 `visualScale=0.5711` 下验证缩放鼠标拾取 `Tiny Btn`、屏蔽点击穿透（`Clicks: 0`、0 业务事件录入）、双格式色值 `#1D4ED8` / `Color::rgb(0x1D, 0x4E, 0xD8)`、6 条标尺、关闭后点击恢复（`Clicks: 1`、`overlayListeners=0`）与 Audit 活跃层 `2 -> 0 (isolated=6)` 零误报；证据：`docs/web-preview-devtools-and-replay/evidence/cycle-4/r8-and-cdp.txt`。
  - 本机串行全量 7/7 `bash scripts/ci.sh`：`19m1s` 零警告通过（`==> All basis CI gates passed.`），含 iOS Simulator XCTest、外部多包端到端与独立 iOS `.app` 冒烟；证据：`docs/web-preview-devtools-and-replay/evidence/cycle-4/ci-summary.txt`。
- **进度量的本步值及来源**：`m03_inspector_gates_remaining = 0`（来自 `scripts/test-web-ui.sh` 汇总行）；`M-03` 标记为 **`待审`**。
- **下一步提案及理由**：提请 `c=4` 独立验收者在干净克隆上复验 `M-03.S1`（`test-web-ui.sh` 25/25、`check-ui-facade.py --self-test-mutations`、R8 红线、真实 Headless Chrome CDP 与全量 7/7 `ci.sh`），通过后将 `M-03` 标为 `已完成`、退休 `R-05` 并进入最终里程碑 `M-04`（合并 `origin/main`、创建正式 PR、等待三平台 GitHub Actions CI 全绿并 `--merge` 合入 `main`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
