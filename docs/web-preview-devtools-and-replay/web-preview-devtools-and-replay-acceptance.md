# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

无（首次立项评审刚通过，尚未进入实现圈）。

## 根因与范围

无（尚无实现缺陷或逃逸记录；评审账本非阻塞注意事项 `N-01..N-04` 供对应里程碑工作者与验收者参考）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01` / `M-01.S1`（目标将 `M-01` 标为 `待审`，退休风险 `R-03`）。
- **要成立的不变量**：
  1. **IIFE 同域可重复热加载**：`tools/basis_tool` 产出的 `bundle.js`（含 `--build-only` 与实时 `/__bundle.js`）在同一 JS 作用域重复加载执行不抛出 `$PanicError` 重声明等 `SyntaxError`，且每次重装后 `globalThis.__BASIS_UI_BRIDGE__` 正常可用；`--watch` 对源码变更、资源变更与外壳变更分别推送可区分的 SSE `reload` 载荷，并保持 Q-01 既有 13/13 回归零退化。
  2. **确定性录制与有界折叠**：覆盖 `wire.js` 权威 `UplinkKind` 全部 14 项显式分类（零未知分支），录制有效用户与环境上行事件并排除宿主异步派生事件；同 `viewId` 连续 `ScrollChanged`、连续非提交态 `TextInputSnapshot`、连续 `EnvironmentChanged` 及同 `(viewId, transactionId)` 连续 `NavTransaction(Progress)` 安全折叠为末条，长会话重放耗时有界。
  3. **免刷新 HMR 状态重放与重构降级**：在保持状态热刷开关开启（默认开）时，外部独立多包工程打开深层 `BottomSheet` 并输入文本后修改组件样式触发 `--watch` 重编与 SSE `reload`，预览宿主在不刷新整页的前提下严格 `dispose()` 旧实例（`is_strictly_clean == 1`、`liveTexts == 0`、`pendingTimers == 0`、`globalListeners == 0`、`retireViolations == 0`）、加载新 `/__bundle.js?gen=<N>`、按当前环境重挂载并同步重放队列，原地保持打开的 `BottomSheet`、文本内容且新样式生效；当代码结构重构导致某步 `viewId`/种类失配或入队/`flush` 失败抛错时，截断失效尾部、保留已成功前缀、同步当前环境并显示非阻塞状态提示，绝不白屏死锁。
  4. **工具栏控制与轨迹 JSON 往返**：工具栏提供保持状态热刷开关（默认开）、单步重放/清空历史重置回初始页、以及轨迹 JSON 导出/导入（合法轨迹完整往返复现状态；损坏 JSON、非法版本或未知事件类型必被拒绝并给出提示）。
  5. **工程红线零违背**：Phase 1 锁定文件与 `src/*.mbti`、`src/app/*.mbti`、`src/ui/*.mbti` 零改动，`platforms/web_ui/` 零 `.c`/`.h` 文件，预览运行路径在无 `python3`/无 `npm` 的受限 `PATH` 下正常运行，四只读上游 `.deps/{delta,layout,locus,headless}` 零污染，入库文件零私有绝对路径。
- **输入范围**：`tools/basis_tool/src/{web_preview.mbt,web_server_stub.c}`、`platforms/web_ui/{replay.js,host.js,main.js,index.html,styles.css}` 与 `scripts/test-web-ui.sh`（覆盖内置根、仓外独立多包 `--watch` 真实样式修改与结构重构、全部 14 类 `UplinkKind` 分类、合法与恶意轨迹 JSON）。
- **判定标准与完成条件**：
  - `bash scripts/test-web-ui.sh` 通过 Q-01 既有 13/13 断言与 M-01 新增 5/5 断言（`failed=0, unknown=0`，`m01_replay_checks_remaining=0`），含正负向对照（原始未封装 bundle 二次求值失败对照、结构重构降级截断对照、坏轨迹 JSON 拒绝对照、未知 `UplinkKind` 失败对照）。
  - `cd tools/basis_tool && moon check --target native --deny-warn && moon test --target native` 零警告通过。
  - `python3 scripts/check-ui-facade.py`（正向）及受限无 `python3`/`npm` `PATH` 预览构建检查、红线/上游洁净度检查全部通过。
  - 工作者留下检查点提交（推送至 `origin/web-preview-devtools-and-replay`）、`evidence/cycle-1/` 自查与先红后绿/负向对照证据，以及本文件末尾「工作者提案」，在全部门禁通过后将 `M-01` 标为 `待审`。
- **下一圈（`c=1`）预期与预计投入**：
  1. 工作者完成 `M-01.S1`、留有检查点提交与「工作者提案」并将 `M-01` 标为 `待审`；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 实测 Q-01 13/13 + M-01 5/5 全部通过（`m01_replay_checks_remaining=0`, `failed=0`, `unknown=0`）。
  2. 验收者在干净克隆上核验 `tools/basis_tool` `--deny-warn`、`check-ui-facade.py`、受限 `PATH`、全部红线及真实 Headless Chrome CDP（带硬超时）HMR 热重放与 `dispose()` 严格归零均无阻塞缺陷，满足将 `M-01` 标为 `已完成` 并退休风险 `R-03` 的条件。
  3. 预计投入：1 次工作者会话（`Gemini Helium (High)`，约 `10–20` 分钟活动墙钟）+ 1 次验收者会话（`Gemini Neon (High)`，约 `6–10` 分钟活动墙钟）。

## 门禁

- **当前应红（实现前）**：`scripts/test-web-ui.sh` 尚未包含 M-01 新增 5 项判定（`m01_replay_checks_remaining=5`），当前 `bundle.js` 未做 IIFE 封装在同域二次求值会报 `SyntaxError: Identifier '$PanicError' has already been declared`。
- **完成应绿（`M-01` 提审时）**：
  - `bash scripts/test-web-ui.sh`（Q-01 13/13 + M-01 5/5，`failed=0, unknown=0`）
  - `cd tools/basis_tool && moon check --target native --deny-warn && moon test --target native`
  - `python3 scripts/check-ui-facade.py`
  - 受限无 `python3`/`npm` `PATH` `bash scripts/preview-web-ui.sh --build-only`
  - 真实 Headless Chrome CDP（带硬超时）核验（验收者执行）
- **不得退化**：
  - Q-01 既有 13/13 `scripts/test-web-ui.sh` 断言
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、4 个 `.deps/*` 零污染、零私有绝对路径

---

## 工作者提案

- **状态提案**：**`M-01` 标为 `待审`**（`M-01.S1` 全部实现、自查与验收门禁通过，提交 `18d0250`，请验收者独立复验并核验真实 Headless Chrome CDP HMR 探针及退休风险 `R-03`）。
- **本步做了什么**：
  1. **IIFE `bundle.js` 封装与分类 SSE `reload`**（[web_preview.mbt](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/tools/basis_tool/src/web_preview.mbt)、[web_server_stub.c](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/tools/basis_tool/src/web_server_stub.c)）：新增 `wrap_bundle_iife` 在读取编译产物时统一以 `(() => {\n...\n})();\n` 包裹（避免双重包裹），消除同域二次求值 `$PanicError` 重声明 `SyntaxError`；拆离 `assets_dir` 与 `web_ui_dir` 指纹，在 `web_server_stub.c` 统一经 `broadcast_reload_kind` 发送 `{"gen":N,"kind":"bundle"|"assets"|"shell"}`（源码热重编为 `"bundle"`、静态资源为 `"assets"`、外壳为 `"shell"`）。
  2. **确定性录制、折叠、轨迹 JSON 与降级模块**（[replay.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/replay.js)）：完整显式归类 `wire.js` 权威 `UplinkKind` 全部 14 项（11 类录制、3 类排除：`ImageLoaded`/`ImageFailed`/`CanvasBackingLost`、0 未知，`auditUplinkClassification` 未知即失败）；实现连续同 `viewId` `ScrollChanged`、非提交态 `TextInputSnapshot`、连续 `EnvironmentChanged` 与同 `(viewId, transactionId)` `NavTransaction(Progress)` 安全折叠；实现 `basis-web-trace/v1` JSON 导出与严格校验导入；实现重放失配/异常截断失效尾部、保留已成功前缀并同步回落环境。
  3. **宿主最小钩子与 HMR 免刷新热替换外壳**（[host.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/host.js)、[main.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/main.js)、[index.html](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/index.html)、[styles.css](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/styles.css)）：`host.js` 新增 `onEventSent` 回调、`currentEnv` 追踪与 `getEnvironment()`、`refreshAssets(nextGen)`（为 `asset://` 附加 `?v=<N>` 缓存破坏重载而不清除 `data-image-source`）、`applyReplayEvent(entry)`（含 `viewId`/`viewKind`/`detached`/`isolated` 校验、滚动防回声栅栏、`TextInputSnapshot` 单调 `localVersion` 递增与 `installingInput` 保护、`NavTransaction` `txId` 观察与 `flush()` 异常保护）以及 `attachGlobalListeners()` 防重复绑定；`main.js` 按 `N-01` 对空载荷 `{}` 保持 `location.reload()` 兼容 Q-01，对 `kind === "bundle"`（或省略 `kind`）执行 `dispose()` 旧实例 -> 清除旧 `script[data-basis-bundle="true"]` 与旧 `__BASIS_UI_BRIDGE__` -> 加载 `/__bundle.js?gen=<N>` -> 新建隔离 `createBasisWebHost` 重挂载并同步重放队列，对 `kind === "assets"` 原地刷新图像；`index.html`/`styles.css` 新增紧凑顶部 HMR 状态栏与 `Preserve State`（默认开）、`Step`（带计数）、`Reset`、`Export`、`Import` 控件。
  4. **M-01 5/5 自动化回归与正负向对照**（[test-web-ui.sh](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/scripts/test-web-ui.sh)）：保留 Q-01 全部 13/13 断言并新增 `M-01 1/5..5/5`（IIFE 正负向与 3x 同域热替换 + 分类 SSE `"bundle"`/`"assets"`/`"shell"` + `refreshAssets`、14/14 `UplinkKind` 分类未知负例与 `507->11` 折叠 `1.12ms`、15 例坏轨迹 JSON 拒检 + 合法往返 + `Step`/`Reset`/`Preserve` 切换、真实仓外独立多包 `--watch` 样式修改免刷新 HMR 重放保留 `BottomSheet`/输入/滚动/暗色且新样式 `#10b981`/`20px` 生效与零滚动回声、结构重构移除 `TextField` 截断降级/环境同步/异常保护与 `dispose()` 严格洁净）。
- **实际投入**：活动墙钟约 `9` 分钟（代码提交 `18d0250`）。
- **对照预期的完成情况**：
  - `bash scripts/test-web-ui.sh`：通过，`passed=18 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0 m02_capabilities_passed=4/4 m02_capabilities_remaining=0 m03_gates_passed=2/2 m03_web_gates_remaining=0 m01_replay_checks_passed=5/5 m01_replay_checks_remaining=0`（24s，日志见 `evidence/cycle-1/test-web-ui.log`）。
  - `cd tools/basis_tool && moon fmt && moon check --target native --deny-warn && moon test --target native`：零警告通过（日志见 `evidence/cycle-1/gates.log`）。
  - `python3 scripts/check-ui-facade.py`：通过（`leaked=0 ignore_hits=0 unknown=0`，日志见 `evidence/cycle-1/gates.log`）。
  - 受限无 `python3`/无 `npm` `PATH` `bash scripts/preview-web-ui.sh --build-only`：通过，产出 `bundle.js`（`2917489` bytes，首行 `(() => {`、末行 `})();`，日志见 `evidence/cycle-1/restricted-path.log`）。
  - 红线检查：Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` `.c`/`.h` 数量 `0`、4 个 `.deps/*` 全部 `CLEAN`、私有绝对路径命中为空（日志见 `evidence/cycle-1/gates.log`）。
- **进度量的本步值及来源**：`m01_replay_checks_remaining = 0`（来源：`evidence/cycle-1/test-web-ui.log` 末行汇总 `m01_replay_checks_passed=5/5 m01_replay_checks_remaining=0`）。
- **先红后绿 / 负向对照证据**：
  - 原始未封装 `bundle.js` 同域二次 `vm.runInContext` 抛出 `SyntaxError`（含 `already been declared`），IIFE 封装后连续 3 次同域热替换 + 严格洁净 `dispose()` 全通（`evidence/cycle-1/test-web-ui.log` `M-01 1/5`）。
  - 合成未知 `UplinkKind(999)` 触发 `auditUplinkClassification` 失败且 `record()` 拒绝；15 例非法轨迹 JSON 全部被 `parseAndValidateTraceJson` 拒绝；重构删除 `TextField` 触发安全降级截断与 `degraded` 提示而不抛未捕获异常、不调用 `location.reload()`。
- **同类范围与排除依据**：
  - 对照 `N-01`（旧桥接短路与空载荷 `reload({})` 兼容）与 `N-02`（14/14 `UplinkKind` 显式归类与重构截断后同步环境）全部一次处理到位。
  - 按 `D-01`/`D-02` 范围，未引入 `toolbar.js`（`M-02`）与 `inspector.js`（`M-03`），未触碰 Phase 1 或 `.mbti`/`.deps/*`。
- **下一步提案及理由**：请验收者在干净克隆上复验 `M-01` 全部门禁与真实 Headless Chrome CDP（带硬超时）HMR 热重放探针；若验收通过并退休 `R-03`，下一步进入 `M-02.S1`（`toolbar.js` 5 机型预设/横竖屏/Fit-to-Window 缩放、`host.js` `visualScale` 坐标换算、暗色+快捷键/安全区/软键盘/大字号滑块与 `M-02` 4 项回归）。
- **复评或换量提案**：无（`M-01` 已按设计 `D-01`/`D-02` 顺利推进，建议验收 `M-01` 通过后按计划切换进度量至 `m02_env_checks_remaining(down)`）。
- **向主 agent 提过的问题及得到的回答**：无。
