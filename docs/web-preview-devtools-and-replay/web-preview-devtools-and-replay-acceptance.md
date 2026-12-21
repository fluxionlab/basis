# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

### `DEF-M02-01`（阻塞，开放）：macOS 物理 `Option+D`（`Alt+D`）无法切换 Light/Dark 主题
- **现象**：在 macOS 浏览器中按下物理 `Option+D`（对应按钮提示 `Toggle Light / Dark theme (Alt+D)`）时，浏览器派发 `keydown` 事件为 `altKey=true, code="KeyD", key="∂"`；`platforms/web_ui/toolbar.js:711-718` 仅匹配 `ev.key === "d" || ev.key === "D"`，导致快捷键被静默忽略、主题不切换。
- **当前失败证据**（`evidence/cycle-2/accept-c2.txt`）：
  - 真实 Headless Chrome CDP（`68f8eb6` 干净克隆）：`Input.dispatchKeyEvent({ type: "keyDown", modifiers: 1, key: "∂", code: "KeyD" })` 后 `darkMode` 保持 `false`（未切换）。
  - 节点复现：`DEF-M02-01 repro: {"beforeDark":false,"afterMacDark":false,"defaultPrevented":false}`。
- **阻塞判断**：**阻塞（范围内）**。直接违反 Task `R4` 与设计 `D-03` 要求的 `Alt+D` Light/Dark 快捷键能力，位于本里程碑新建产品文件 `platforms/web_ui/toolbar.js`，残余容忍为 `0`。

### `DEF-M02-02`（阻塞，开放）：单步回放（`Step`）与工具栏 `Reset` 未同步 `toolbar` 导致视口外框尺寸撕裂与假软键盘叠层残留
- **现象**：在录制包含 `EnvironmentChanged` 的会话后点击工具栏 `Step`（`#basis-replay-step`），`activeHost` 重挂并回放到较早步骤环境（如 `375px`、Light、`keyboardInset=0`），但 `platforms/web_ui/main.js:350-359` 未调用 `toolbar.syncFromEnv(activeHost.getEnvironment())`，导致 `#basis-viewport` 宽度变为 `375px` 而外层 `#basis-viewport-frame` 仍停留 `393px`、`#basis-keyboard-overlay` 仍保留 `300px` 可见遮罩、`#basis-env-preset` 仍显示 `iphone-16-pro`、`#basis-env-dark` 仍显示 `Dark`。同样，`#basis-replay-reset`（`main.js:360-368`）重复实现了 `resetToInitial`（`main.js:513-520`）却遗漏了 `toolbar.syncFromEnv(...)` 与 `toolbar.getEnv()` 统一读取。
- **当前失败证据**（`evidence/cycle-2/accept-c2.txt`）：
  - 节点复现（`68f8eb6`）：`DEF-M02-02 repro after Step click: {"hostEnv":{"w":375,"dark":false,"kb":0},"toolbarEnv":{"w":393,"dark":true,"kb":300},"kbOverlayHidden":false,"kbOverlayHeight":"300px","darkBtnText":"Dark","presetSelectVal":"iphone-16-pro","viewportW":"375px","frameW":"393px"}`。
- **阻塞判断**：**阻塞（范围内）**。直接违反 Task `R1`/`R4` 及本里程碑不变量 #3（模拟环境控制栏、模拟软键盘遮罩与重放控制无缝联动），导致视觉外框与逻辑视口撕裂及假软键盘遮罩残留，位于本里程碑修改的 `platforms/web_ui/main.js`，残余容忍为 `0`。

## 根因与范围

### `DEF-M02-01`
- **根因机制·模块**：`上游契约不符·platforms/web_ui`（假设跨平台 `Alt+D` 总是产生 `ev.key === "d" | "D"`，忽略 macOS 下 `Option+D` 改写 `ev.key === "∂"` 而仅 `ev.code === "KeyD"` 保持物理键位的浏览器事件契约）。
- **能否在任务基线上复现**：否（`toolbar.js` 为 `M-02` 新建）。
- **逃逸证明**：在修复前提交 `68f8eb6` 上运行 `bash scripts/test-web-ui.sh` 全部 22/22 通过；`M-02 3/4`（`scripts/test-web-ui.sh:7206-7225`）仅测试了 `{ key: "d", altKey: true }` 与 `{ key: "D", altKey: true }`，未覆盖 `{ altKey: true, key: "∂", code: "KeyD" }` 跨平台键位维度。
- **逃逸类别**：**B 用例不足**。
- **同类普查与复发判断**：首次出现（非复发）。普查 `platforms/web_ui/` 全部键盘监听（`toolbar.js:onKeyDown` 与 `host.js` 既有 `Escape`/`Enter` 监听）：`Escape`/`Enter` 不组合 `Alt`，不受 macOS `Option` 字符改写影响；仅 `toolbar.js` `Alt+D` 受影响，同时一并覆盖 `ev.isComposing === true` 组合态防护与聚焦于可编辑元素内按 `{ altKey: true, key: "∂", code: "KeyD" }` 的负向拦截。
- **补救**：扩展 `Alt+D` 快捷键匹配规则以兼容标准 `key` 与 macOS `code="KeyD"`（含 `isComposing` 守卫与可编辑焦点拦截），并在 `scripts/test-web-ui.sh` M-02 3/4 补齐正负向先红后绿回归用例。

### `DEF-M02-02`
- **根因机制·模块**：`多副本漂移·platforms/web_ui`（`platforms/web_ui/main.js` 中 6 处可改变 `activeHost` 环境的入口分散维护 `toolbar.syncFromEnv(...)`，其中 4 处补齐、2 处遗漏，且 `resetEl` 与 `resetToInitial` 存在重复实现副本）。
- **能否在任务基线上复现**：否（`toolbar` 接线为 `M-02` 新增）。
- **逃逸证明**：在修复前提交 `68f8eb6` 上运行 `bash scripts/test-web-ui.sh` 全部 22/22 通过；`M-02 4/4` 仅断言了 `hotReload` 路径的 `toolbar` DOM 同步，未覆盖 `Step` 与 `Reset` 入口在 `EnvironmentChanged` 重放后的同步断言。
- **逃逸类别**：**B 用例不足**（兼多副本同步结构缺口）。
- **同类普查与复发判断**：首次出现（非复发）。普查 `platforms/web_ui/main.js` 全部 6 处可能变更 `activeHost` 环境的回放/重挂入口：`performHotReload`、`fileInput` `change`、`importTraceAndReplay`、`resetToInitial`、`stepEl` `click`、`resetEl` `click`。前 4 处已同步，后 2 处漏同步且 `resetEl` 为 `resetToInitial` 的漂移副本。
- **结构性修改要求**：将 `main.js` 中所有重挂/回放/单步/重置/导入后向 `toolbar` 同步环境的逻辑及重置入口收口为单一权威路径，消除多副本遗漏风险；并在 `scripts/test-web-ui.sh` 补齐 `Step` 与 `Reset` 路径的先红后绿回归断言。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02` / `M-02.S1`（续修未闭合阻塞缺陷 `DEF-M02-01`、`DEF-M02-02`，重新提审 `M-02` 并退休 `R-04`；说明：`c=2` 已在真实 Chrome CDP 下验证通过全部 `visualScale=0.4384` 点击/拖拽/边滑/resize 隔离/组合 HMR 能力，仅需闭合上述 2 项缺陷并保持既有 22/22 零退化）。
- **要成立的不变量**：
  1. **跨平台 `Alt+D` 快捷键与焦点/组合态隔离（闭合 `DEF-M02-01`）**：
     - 非可编辑元素聚焦且非 IME 组合态（`!ev.isComposing`）下，按下 `Alt+D`（无论标准 `{ altKey: true, key: "d"|"D" }` 还是 macOS 物理 `Option+D` `{ altKey: true, key: "∂", code: "KeyD" }`，且无 Ctrl/Meta/Shift）均必须切换 Light/Dark 并调用 `preventDefault()`；
     - 当事件目标或 `doc.activeElement` 为 `INPUT`/`TEXTAREA`/`SELECT`/`contenteditable` 时，或 `ev.isComposing === true` 时，上述所有变体（含 macOS `code="KeyD", key="∂"`）均必须严格忽略、不调用 `preventDefault()`、发射 0 条 `EnvironmentChanged` 帧。
  2. **单一权威 `toolbar` 环境同步（闭合 `DEF-M02-02`）**：
     - `platforms/web_ui/main.js` 中所有会重挂或改变 `activeHost` 环境的 6 类入口（`performHotReload`、`fileInput` 导入、`importTraceAndReplay`、`resetToInitial`、`#basis-replay-step` 点击、`#basis-replay-reset` 点击）均通过单一权威同步路径将 `activeHost.getEnvironment()` 同步回 `toolbar`，且 `#basis-replay-reset` 与 `resetToInitial` 不存在重复漂移实现；
     - 录制含多段不同 `EnvironmentChanged` 的轨迹后点击 `Step` 或 `Reset`，`host.getEnvironment()`、`toolbar.getEnv()`、`#basis-viewport` 宽高、`#basis-viewport-frame` 宽高、`#basis-env-preset`、`#basis-env-dark`、`#basis-keyboard-overlay`（显隐与高度）与 `#basis-safe-area-overlay` 必须始终 100% 一致，零外框撕裂、零假遮罩残留。
  3. **先红后绿回归与全门禁零退化**：
     - 在 `scripts/test-web-ui.sh`（M-02 3/4 与 4/4 或配套用例）新增覆盖 `DEF-M02-01`（macOS `Option+D` 正负例 + `isComposing`）与 `DEF-M02-02`（`Step` 与 `Reset` 同步 `host`/`toolbar`/frame/overlays 断言）的自动化回归测试，并提供修复前失败、修复后通过的先红后绿证据；
     - 保持 Q-01 13/13 + M-01 5/5 + M-02 4/4（共 22/22，`failed=0, unknown=0`）、`check-ui-facade.py`、受限无 `python3`/`npm` `PATH`、全部 R8 红线及 `dispose()` 严格洁净零退化。
- **输入范围**：`platforms/web_ui/{toolbar.js,main.js}` 与 `scripts/test-web-ui.sh`（及其它因结构性收口直接受影响的 `platforms/web_ui/` 代码）。
- **判定标准与完成条件**：
  - `DEF-M02-01` 与 `DEF-M02-02` 在修复前复现失败、修复后全通（先红后绿证据写入 `evidence/cycle-3/`）。
  - `bash scripts/test-web-ui.sh` 22/22 全通（`failed=0, unknown=0, m02_env_checks_remaining=0`），`python3 scripts/check-ui-facade.py` 与 R8 红线通过。
  - 工作者留下检查点提交（推送至 `origin/web-preview-devtools-and-replay`）、`evidence/cycle-3/` 证据与本文件末尾「工作者提案」，并将 `M-02` 重新标为 `待审`。
- **下一圈（`c=3`）预期与预计投入**：
  1. 续用工作者闭合 `DEF-M02-01` 与 `DEF-M02-02`（含 `main.js` 单一同步收口与先红后绿回归测试），留有检查点提交与「工作者提案」并将 `M-02` 标为 `待审`；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 22/22 全通且 2 项缺陷归零（`m02_blocking_defects_remaining=0`）。
  2. 验收者在干净克隆上复验 `check-ui-facade.py`、R8 红线及真实 Headless Chrome CDP（覆盖 macOS `Option+D` `key="∂", code="KeyD"`、`Step`/`Reset` 同步与缩放交互）全部通过，将 `M-02` 标为 `已完成` 并退休风险 `R-04`。
  3. 预计投入：1 次续用工作者会话（`Gemini Helium (High)`，约 `4–8` 分钟活动墙钟）+ 1 次验收者会话（`Gemini Neon (High)`，约 `5–8` 分钟活动墙钟）。

## 门禁

- **当前应红（修复前，提交 `68f8eb6`）**：
  - `DEF-M02-01` 复现：向 `toolbar` 派发 `{ altKey: true, key: "∂", code: "KeyD" }` 时 `darkMode` 未切换（`false -> false`）。
  - `DEF-M02-02` 复现：录制多环境轨迹后点击 `#basis-replay-step`，`hostEnv`（`375px/Light/kb=0`）与 `toolbarEnv`/`#basis-viewport-frame`/`#basis-keyboard-overlay`（`393px/Dark/kb=300`）撕裂失步。
- **完成应绿（`M-02` 再次提审时）**：
  - 上述 2 项新增回归测试先红后绿全部通过；
  - `bash scripts/test-web-ui.sh`（22/22，`failed=0, unknown=0`）；
  - `python3 scripts/check-ui-facade.py`；
  - 验收者干净克隆 + 真实 Headless Chrome CDP 复验通过。
- **不得退化**：
  - Q-01 既有 13/13、M-01 既有 5/5 与 M-02 既有 4/4（含 `visualScale` 坐标换算、5 预设、双翻无损、`resize` 隔离、组合 HMR）；
  - `tools/basis_tool` `moon check --target native --deny-warn && moon test --target native`；
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、4 个 `.deps/*` 零污染、零私有绝对路径。

---

## 工作者提案

- **本步做了什么（续用第 1 次，代码修复提交 `b407419`）**：
  1. 修复 **`DEF-M02-01`**（[toolbar.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/toolbar.js)）：新增 `isDarkModeShortcut(ev)`，在非可编辑元素聚焦且 `!ev.isComposing`、`altKey === true && !ctrlKey && !metaKey && !shiftKey` 下同时兼容标准 `{ key: "d"|"D" }` 与 macOS 物理 `Option+D` `{ key: "∂", code: "KeyD" }`（以及无 `key` 的 `code: "KeyD"`），并确保所有变体在 `INPUT`/`TEXTAREA`/`SELECT`/`contenteditable`/`doc.activeElement` 或 `ev.isComposing === true` 时全部严格忽略、不调用 `preventDefault()`、发射 0 条 `EnvironmentChanged`。
  2. 修复 **`DEF-M02-02`**（[main.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/main.js)）：抽离单一权威辅助函数 `currentEnvForAction()`、`syncToolbarFromHost(host)`、`resetPreviewToInitial()`、`importTraceJsonAndReplay(jsonStr)`，将全部 6 处入口（`performHotReload`、`fileInput` 导入、`importTraceAndReplay`、`resetToInitial`、`#basis-replay-step` 点击、`#basis-replay-reset` 点击）统一收口，彻底消除 `#basis-replay-reset` 与 `resetToInitial` 的重复漂移实现，保证 `Step`/`Reset`/导入/HMR 后 `host`/`toolbar`/`#basis-viewport`/`#basis-viewport-frame`/`#basis-env-preset`/`#basis-env-dark`/`#basis-safe-top/bottom`/`#basis-keyboard-overlay`/`#basis-safe-area-overlay` 100% 一致。
  3. 扩展 [test-web-ui.sh](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/scripts/test-web-ui.sh)：
     - `M-02 3/4` 补齐 macOS `Option+D`（`{ key: "∂", code: "KeyD", altKey: true }`）来回切换正例，以及全部 3 种快捷键变体在 5 类可编辑焦点、`doc.activeElement` 与 `isComposing: true` 下的负向拦截断言（0 帧发射）；
     - `M-02 4/4` 补齐多环境轨迹（`iPhone SE Light kb=0` -> `Press` -> `iPhone 16 Pro Dark kb=300 fontScale=1.35`）下 `importTraceAndReplay` -> `Step` 回到 `SE` -> `Step` 经 `Press` 回到 `16 Pro` -> `Reset` 的全字段与 DOM/叠层一致性断言。
- **先红后绿证据与同类范围**：
  - **同类范围**：普查 `platforms/web_ui/` 全部键盘监听（仅 `toolbar.js:onKeyDown` 涉及 `Alt` 组合键）与 `main.js` 全部 6 处可能变更 `activeHost` 环境的重挂/回放入口，已全部覆盖。
  - **修复前（红）**：[red-before-fix.txt](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/docs/web-preview-devtools-and-replay/evidence/cycle-3/red-before-fix.txt) ——
    - `DEF-M02-01 RED: {"beforeDark":false,"afterDark":false,"defaultPrevented":false,"expectedDark":true}`
    - `DEF-M02-02 RED (Step): {"hostEnv":{"w":375,"dark":false,"kb":0},"toolbarEnv":{"w":393,"dark":true,"kb":300},"viewportW":"375px","frameW":"393px","kbOverlayHidden":false,"kbOverlayHeight":"300px","presetVal":"iphone-16-pro","darkText":"Dark"}`
    - `DEF-M02-02 RED (Reset): {"hostEnv":{"w":375,"dark":false,"kb":0},"toolbarEnv":{"w":393,"dark":true,"kb":300},"viewportW":"375px","frameW":"393px","kbOverlayHidden":false,"kbOverlayHeight":"300px"}`
  - **修复后（绿）**：[green-and-gates.txt](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/docs/web-preview-devtools-and-replay/evidence/cycle-3/green-and-gates.txt) ——
    - `DEF-M02-01 GREEN: {"beforeDark":false,"afterDark":true,"defaultPrevented":true}`
    - `DEF-M02-02 GREEN (Step): {"hostEnv":{"w":375,"dark":false,"kb":0},"toolbarEnv":{"w":375,"dark":false,"kb":0},"viewportW":"375px","frameW":"375px","kbOverlayHidden":true,"presetVal":"iphone-se","darkText":"Light"}`
    - `DEF-M02-02 GREEN (Reset): {"hostEnv":{"w":375,"dark":false,"kb":0},"toolbarEnv":{"w":375,"dark":false,"kb":0},"viewportW":"375px","frameW":"375px","kbOverlayHidden":true}`
- **门禁验证**：
  - `bash scripts/test-web-ui.sh`（[test-web-ui.txt](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/docs/web-preview-devtools-and-replay/evidence/cycle-3/test-web-ui.txt)）：**22/22 通过**（`passed=22 failed=0 unknown=0 m01_checks_passed=7/7 m02_capabilities_passed=4/4 m03_gates_passed=2/2 m01_replay_checks_passed=5/5 m02_env_checks_passed=4/4 m02_env_checks_remaining=0`，28s）。
  - `python3 scripts/check-ui-facade.py`、`node --check`（6/6 JS 模块）、全部 R8 红线（0 `.c`/`.h`、4 `.deps/*` 洁净、0 私有绝对路径、0 锁定/mbti 改动）：全通过（[green-and-gates.txt](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/docs/web-preview-devtools-and-replay/evidence/cycle-3/green-and-gates.txt)）。
- **实际投入**：约 `3.5` 分钟（第 1 次续用，`Gemini Helium (High)`）。
- **进度量的本步值及来源**：`m02_blocking_defects_remaining = 0`（两项阻塞缺陷均已先红后绿修复；`evidence/cycle-3/{red-before-fix,green-and-gates,test-web-ui}.txt`）。
- **下一步提案及理由**：交 `c=3` 独立验收者在干净克隆复验 22/22、`check-ui-facade.py`、R8 红线与真实 Headless Chrome CDP（覆盖 macOS `Option+D` 与 `Step`/`Reset` 同步），通过后关闭 `M-02`、退休 `R-04` 并进入 `M-03.S1`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
