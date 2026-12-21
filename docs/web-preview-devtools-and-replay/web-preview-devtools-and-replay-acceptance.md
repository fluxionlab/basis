# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

`c=5` 独立验收已在最后代码提交 `73f6013` 的干净克隆与真实 Headless Chrome CDP 中确认 **`DEF-M03-01`（滚动裁剪/开合 Sheet/Modal 自动刷新与关闭零开销）、`DEF-M03-02`（嵌套 `opacity` 组合成）与 `DEF-M03-03`（Audit 点击切回 Inspect 详情页）均已闭合**，但对抗探针检出 **1 项剩余阻塞实现缺陷 `DEF-M03-04`**（与 `DEF-M03-01` 同属实时同步边界未覆盖完备；完整证据见 `docs/web-preview-devtools-and-replay/evidence/cycle-5/accept-c5.txt`），`M-03` 恢复为 `开放`：

### DEF-M03-04（阻塞，开放，同 `DEF-M03-01` 同步边界未闭合）
- **现象**：当预览的应用未订阅 `env.dark_mode`（或某次 `EnvironmentChanged` / 非受控 `TextField` 输入在 MoonBit 端未产生下行视图操作，即 `src/ui/core.mbt:2641` `ops.is_empty() && !c.needs_full_sync` 直接返回 `true` 而不调用 `host.submit()`）时，在开启 `Inspect` 或 `UX Audit` 后点击工具栏 Light/Dark 切换（`#basis-env-dark` 或 `Alt+D`）、切换机型预设/旋转或输入文本，**`host.js` 不会触发 `onFrameCommitted`，导致 Inspector 与 UX Audit 永久滞留在旧环境快照（旧 `viewportBgRgba` / 旧视口尺寸）上**，在 Light -> Dark 方向静默**漏检（假阴性）**深色底不可读文本，在 Dark -> Light 方向产生**误报（假阳性）**。
- **证据**（真实 Chrome CDP，干净克隆 `73f6013`，`TEST4D_LIGHT_TO_DARK_NOOP_FLUSH`）：
  - **Light -> Dark 漏检（假阴性）**：应用含未订阅 `env.dark_mode` 的透明底深色文本 `Static Viewport Text`（`#111827`）。开启 Audit 后点击 `#basis-env-dark`（`beforeDark=false -> afterDark=true`，等待 300ms，不手工调用 `runAudit()`）：`framesBefore=3, framesAfter=3`（`ops.is_empty()` 跳过 `submit()`）；`liveVpBg="0xf8fafcff"`（仍滞留浅色视口底！），`liveHasStaticDefect=false`（完全漏检暗色底 `#0F172A` 上 `1.01:1` 不可读文本！）；手工 `st.inspector.runAudit()` 立即得到 `manualVpBg="0xf172aff"`, `manualHasStaticDefect=true`。
  - **Dark -> Light 误报（假阳性）**：`diag_root.mbt` 中 `Static Dark Text`（`#111827`）在暗色下报对比度缺陷，点击 `#basis-env-dark` 切回浅色并等待 300ms（`framesBefore=1 -> framesAfter=1`）：`vpLive="0xf172aff"` 滞留、`issuesLive=["Tiny Btn:touch_target","Static Dark Text:contrast"]` 持续误报；手工 `runAudit()` 立即恢复 `vpManual="0xf8fafcff"`, `issuesManual=["Tiny Btn:touch_target"]`。
  - **代码证据**：`platforms/web_ui/host.js#L1737`（`requestFrame` `run()`）、`#L3275`（`mount()`）、`#L3282`（`flush()`）、`#L3337`（`reconnect()`）调用 `bridge.flush(...)` 后，若 `bridge.flush()` 因 `ops.is_empty()` 未调用 `submit()`，则从未通知 `onFrameCommitted` / flush 完成回调。
- **根因机制与模块**：`上游契约不符·platforms/web_ui`（兼涉 `状态模型缺维度`——把「帧提交 `submit()`」等同于「全部状态变更后的 flush 完成边界」，忽略了上游 `src/ui/core.mbt#L2641-L2662` 空 op 快速返回不调 `submit()` 的契约）。
- **能否在任务基线上复现**：否（`inspector.js` 与 `onFrameCommitted` 为 `M-03` 新增）。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反核心目标 2/3、R4/R6（用暗色切换 + UX Audit 体检未适配暗色模式页面的对比度缺陷，残余容忍为 `0`）及 `c=4` 验收不变量 1（工具栏 `EnvironmentChanged` 经 `rAF` 异步 flush 后须自动同步更新 Inspector/Audit）；由 `73f6013` 的同步边界设计遗漏引入。

### 本里程碑已关闭卡片摘要（供检索）
- **`DEF-M03-01`（已关闭，`73f6013`）**：`ScrollView` 滚动实时位移与 `visibleRect` 裁剪、打开/关闭 `BottomSheet`/`ModalDialog` 无手工 `runAudit()` 自动刷新、面板全关 `refreshCount` 零增量均在干净克隆与真实 Chrome CDP 验证通过（`TEST0_IDLE`、`TEST4AB`）。
- **`DEF-M03-02`（已关闭，`73f6013`）**：`compositeLayerChain` 离屏组预乘 alpha 合成在真实 Chrome CDP 检出 `Nested Opacity Defect`（`3.98:1`）且对 `Nested Opacity Compliant` 零误报（`TEST3`）。
- **`DEF-M03-03`（已关闭，`73f6013`）**：`inspectEnabled=true && activeTab="audit"` 下点击 Audit 列表项立即切换 `activeTab="inspect"` 且 `#basis-inspector-pane-inspect` 可见（`TEST2`）。

## 根因与范围

- **逃逸证明**：在提交 `73f6013` 的干净克隆上运行 `bash scripts/test-web-ui.sh`（25/25 全通），未暴露 `DEF-M03-04`：
  - 逃逸类别：**B 用例不足**。`M-03 3/3`（`scripts/test-web-ui.sh`）构造的测试根订阅了 `env.dark_mode`（切暗色时 MoonBit 发出 `SetBoxStyle` 下行 op 并调用了 `submit()`），从未覆盖「未订阅 `env.dark_mode`/环境的静态根在 `EnvironmentChanged`（或无下行 op 的 `TextInput`）经 `rAF` flush 返回 `ops.is_empty()`」路径。
- **同类普查与复发分析**：
  - 本缺陷与 `DEF-M03-01` 同属 `Inspector/Audit` 实时刷新类别（连续两圈 `c=4`、`c=5` 在同一类别上退回，供主 agent 按模型放置表判断是否升级工作者模型）。
  - **上次普查为何漏掉**：`c=4` 将 `host.submit()` 与 `ScrollView` `scroll` 识别为权威边界，忽略了 `src/ui/core.mbt#L2641-L2662` 在 `ops.is_empty() && !c.needs_full_sync` 时 `bridge.flush()` 静默返回 `true` 而不调用 `submit()` 的上游契约。
  - **同类全量普查**（`platforms/web_ui/host.js` 全部 `bridge.flush` 出口）：
    1. `requestFrame()` 内 `rAF`/定时器 `run()`（`host.js:1737`）——承载工具栏 `EnvironmentChanged`（暗色切换、机型预设、横竖屏、安全区、软键盘、大字号）、非受控 `TextField` 输入等全部异步 flush；
    2. `flush()` 同步入口（`host.js:3282`）——承载测试/重放同步 flush；
    3. `mount()`（`host.js:3275`）与 `reconnect()`（`host.js:3337`）——通常伴随全量同步 `submit()`，统一经同一 flush 包装即可保证零遗漏且不重复触发。
  - **结构性收口要求**：`host.js` 所有 `bridge.flush(...)` 出口收口至单一内部包装，当某次 flush 周期完成时——无论期间是否调用了 `submit()`——至多触发一次权威通知（若期间 `submit()` 已触发，不重复触发；若期间 `ops.is_empty()` 未触发 `submit()`，在 `bridge.flush()` 返回后补发一次通知，携带 `opCount: 0`）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03` / `M-03.S1`（同一步续修，闭合 `DEF-M03-04`，补齐先红后绿回归，重新提审 `M-03`）。
- **要成立的不变量**：
  1. **无下行 op（`ops.is_empty()`）flush 路径权威同步（闭合 `DEF-M03-04`）**：
     - 当 `Inspect` 或 `Audit` 任一开启时，在**未订阅 `env.dark_mode`（或固定尺寸/未订阅环境）的应用**中切换工具栏 Light/Dark（Light -> Dark 与 Dark -> Light 双向）、切换机型预设/横竖屏、或向非受控 `TextField` 输入文本导致 `bridge.flush()` 以 `ops.is_empty()`（0 个下行 op、`acceptedFrames` 不变）完成时，Inspector 快照与 UX Audit 叠层/列表/计数徽标仍须在 `rAF` flush 完成后**自动同步更新**，无需手工调用 `runAudit()`；
     - 在 Light -> Dark 切换后必须立即检出透明底深色文本的新对比度缺陷（`viewportBgRgba === 0x0f172aff`，0 漏检）；在 Dark -> Light 切换后必须立即消除过期的暗色对比度告警（`viewportBgRgba === 0xf8fafcff`，0 误报）；
     - 当同一次 `bridge.flush()` 期间 `submit()` 已触发通知时，不得重复触发二次 `inspector.refresh()`；当 `Inspect` 与 `Audit` 均关闭时，仍保持 `refreshCount` 零增量（0 无谓重建）；重放批量期间仍合并至末尾单次刷新。
  2. **先红后绿回归与全门禁零退化**：
     - 在 `scripts/test-web-ui.sh` 的 `M-03` 测试中补充针对 `DEF-M03-04` 的先红后绿回归（未订阅 `env.dark_mode` 的静态根在 `Audit` 开启时经历 Light -> Dark 与 Dark -> Light 异步 `rAF` flush 且断言 `acceptedFrames` 未增长、不手工调用 `runAudit()` 即可自动检出/清除对比度缺陷，同时断言有 op 提交的 flush 不产生双倍 `refreshCount`）；
     - 保持 `DEF-M03-01/02/03` 与全部 Q-01/M-01/M-02/M-03 25/25 断言、`check-ui-facade.py --self-test-mutations` 17/17、`tools/basis_tool` `--deny-warn`、全部 R8 红线与 `dispose()` 全计数归零零退化。
- **输入范围**：`platforms/web_ui/host.js`（以及必要的 `platforms/web_ui/main.js`）、`scripts/test-web-ui.sh`（严格不触碰任何 Phase 1 锁定文件、`.mbti`、`src/` 生产包与 `.deps/*`）。
- **判定标准与完成条件**：
  - 提交前留存针对 `DEF-M03-04` 的先红后绿复现证据于 `evidence/cycle-6/`。
  - `bash scripts/test-web-ui.sh` 25/25 全通（`failed=0, unknown=0, m03_inspector_gates_remaining=0`）。
  - `python3 scripts/check-ui-facade.py --self-test-mutations`、`tools/basis_tool` `--deny-warn` 与全部 R8 红线通过。
  - 留有检查点提交（推送 `origin/web-preview-devtools-and-replay`）与「工作者提案」，将 `M-03` 重新标为 `待审`（唯一一次完整 7/7 `bash scripts/ci.sh` 在 `c=6` 验收者干净克隆中执行）。
- **下一圈（`c=6`）预期与预计投入**：
  1. 工作者闭合 `DEF-M03-04`（含先红后绿回归、检查点提交与「工作者提案」并将 `M-03` 标为 `待审`）；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 25/25 全通且 `m03_blocking_defects_remaining=0`。
  2. 验收者在干净克隆上复验 `python3 scripts/check-ui-facade.py --self-test-mutations`、全部 R8 红线、真实 Headless Chrome CDP（含 `TEST0..TEST5` 全通，特别覆盖 `TEST4D` Light<->Dark `ops.is_empty()` 双向实时同步）以及全量 7/7 `bash scripts/ci.sh` 全部通过，将 `M-03` 标为 `已完成` 并退休 `R-05`。
  3. 预计投入：1 次工作者会话（约 `4–8` 分钟活动墙钟）+ 1 次验收者会话（`Gemini Neon (High)`，约 `24–30` 分钟活动墙钟［含干净克隆全量 7/7 `ci.sh` ~19.5 分钟］）。

## 门禁

- **当前应红（修复 `DEF-M03-04` 前）**：
  - Audit 开启时在未订阅 `env.dark_mode` 的静态根上点击 Light/Dark 切换（`acceptedFrames` 未增、不手工调用 `runAudit()`）导致 `viewportBgRgba` 滞留旧值、Light->Dark 漏检对比度缺陷、Dark->Light 误报对比度缺陷（`DEF-M03-04`）。
- **完成应绿（`M-03` 重新提审时）**：
  - `bash scripts/test-web-ui.sh`（25/25，含 `DEF-M03-01/02/03/04` 回归，`m03_inspector_gates_passed=3/3, m03_inspector_gates_remaining=0, failed=0, unknown=0`）；
  - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向拒检）；
  - 验收者干净克隆真实 Headless Chrome CDP 对抗探针（`TEST0..TEST5` 含 `TEST4D` 全通）+ 全量 7/7 `bash scripts/ci.sh` 零警告通过。
- **不得退化**：
  - Q-01 既有 13/13、M-01 既有 5/5、M-02 既有 4/4（含 `DEF-M02-01`、`DEF-M02-02`）、M-03 `DEF-M03-01/02/03`；
  - `tools/basis_tool` `moon check --target native --deny-warn && moon test --target native`；
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、预览链路零 `python3`/零 `npm`、4 个 `.deps/*` 零污染、零私有绝对路径、`dispose()` 严格洁净。

---

## 工作者提案

- **检查点提交**：代码提交 `50edb68`（`fix(web_ui): unify bridge.flush boundary to notify ops.is_empty() frames (DEF-M03-04)`），`M-03` 已重新标为 `待审`。
- **本步做了什么**：
  1. **结构性收口 `host.js` 全部 `bridge.flush()` 出口（闭合 `DEF-M03-04`）**：在 `platforms/web_ui/host.js` 新增单一内部包装 `invokeBridgeFlush(targetInst)`，将全部 4 处 `bridge.flush(...)` 出口（`requestFrame()` 内 `rAF`/定时器 `run()`、`mount()`、`flush()`、`reconnect()`）统一收口。每次调用前记录 `framesBefore = acceptedFrames`，调用 `bridge.flush(targetInst)` 后仅当 `!disposed && (res === 1 || res === true) && acceptedFrames === framesBefore`（即上游 `src/ui/core.mbt#L2641` `ops.is_empty() && !c.needs_full_sync` 快速返回未调用 `submit()`）时补发一次 `onFrameCommitted({ instanceId: targetInst, hostGen, frameSeq: lastSeq, opCount: 0, isReplaying: isReplayingEvent })`；当期间 `submit()` 已成功提交（`acceptedFrames > framesBefore`）时不重复通知；当 flush 失败或拒帧（`res === 0`）时不误发通知；当 `Inspect` 与 `Audit` 均关闭时 `inspector.refresh()` 仍提前返回保持 `refreshCount` 零增量；批量重放与热重载期间仍受 `inspectorBatchDepth`/`isReplaying` 合并至末尾单次刷新。
  2. **同类普查与排除依据**：全量检索 `platforms/web_ui/*.js` 确认所有 `bridge.flush` 调用点共 4 处（均在 `host.js`，已 100% 收口至 `invokeBridgeFlush`）；核对 `toolbar.js` 与 `main.js` 确认全部 `@ui` 环境变更（机型预设、横竖屏、Light/Dark、四边安全区、`keyboard_inset`、`font_scale`）与原生事件（按钮、指针、非受控 `TextField` 输入、导航手势）均走 `sendEvent` + `requestFrame` -> `invokeBridgeFlush`（而 `Fit-to-Window` 仅变视觉缩放、`Safe Area Overlay` 仅变视觉叠层，不改 `@ui` 环境或审计结果，已排除）。
  3. **先红后绿回归与全套自查**：
     - **先红后绿证据**：同一复现脚本在未修复 `73f6013` 上 4/4 目标断言失败（Light->Dark `ops.is_empty()`、非受控 `TextField` 输入 `ops.is_empty()`、Dark->Light `ops.is_empty()`、固定尺寸横竖屏旋转 `ops.is_empty()` 均未触发 `refresh`，`docs/web-preview-devtools-and-replay/evidence/cycle-6/red-before-fix.txt`）；应用 `50edb68` 修复后同一脚本 5/5 全通（含关闭态 0 开销，`docs/web-preview-devtools-and-replay/evidence/cycle-6/green-after-fix.txt`）。
     - **回归入库 `scripts/test-web-ui.sh`**：在 `M-03 2/3` 新增 `static_noop_env_root` 及 Phase D 回归，端到端断言未订阅 `env.dark_mode` 静态根在 Light->Dark、非受控透明底 `TextField` 输入、Dark->Light、固定尺寸 Rotate 与同步 `host.flush()` 全部 `ops.is_empty()` 路径上 `acceptedFrames` 不增且 `refreshCount` 精确 `+1`、无需手工 `runAudit()` 即自动检出/清除对比度缺陷与更新视口尺寸，且关闭态 `refreshCount` 为 `0`；在 `M-03 3/3` 收紧断言，验证有下行 op 提交的 `EnvironmentChanged` flush `acceptedFrames` 增长且 `refreshCount` 精确 `+1`（零双倍刷新）。
     - **实测门禁**：
       - `bash scripts/test-web-ui.sh`：25/25 全通（`passed=25 failed=0 unknown=0 m03_inspector_gates_passed=3/3 m03_inspector_gates_remaining=0`，`29s`，`docs/web-preview-devtools-and-replay/evidence/cycle-6/test-web-ui.txt`）；
       - 真实 Headless Chrome CDP 自查：`TEST0_IDLE`（`refreshCount` `0->0`）、`TEST4D_BIDIRECTIONAL_NOOP_FLUSH`（Light->Dark `frames 1->1` `refDelta=1` 检出 `Static Viewport Text:contrast` -> 非受控 `TextField` 输入 `frames 1->1` `refDelta=1` 检出 `Static Uncontrolled Input:contrast` -> Dark->Light `frames 1->1` `refDelta=1` 归零 0 误报）、`TEST_OP_EMITTING_SINGLE_REFRESH`（开 Sheet `framesDelta=1, refDelta=1` 零双刷）、`TEST5_DISPOSE`（`inspListeners=0, hostOk=true, clean=1, liveTexts=0, exceptions=0`），证据见 `docs/web-preview-devtools-and-replay/evidence/cycle-6/cdp-self-check.txt`；
       - `python3 scripts/check-ui-facade.py`（正向 + `--self-test-mutations` 17/17 负向拒检）、`node --check platforms/web_ui/*.js` 7/7、`tools/basis_tool` `--deny-warn` 与全部 R8 红线（`.c/.h=0`、锁定文件/`.mbti` diff=`0`、私有 `/Users/`=`0`、4 `.deps/*` 脏文件=`0`）全部通过（`docs/web-preview-devtools-and-replay/evidence/cycle-6/r8-and-static.txt`）。
- **实际投入**：约 `7` 分钟活动墙钟（符合预期 `4–8` 分钟区间）。
- **对照预期的完成情况**：验收记录「下一步要达成的结果」全部不变量与完成条件（`DEF-M03-04` 单一权威收口、先红后绿证据、`test-web-ui.sh` 25/25 回归、真实 Chrome CDP 双向验证、`check-ui-facade.py --self-test-mutations`、R8 红线、检查点提交与重标 `待审`）均已达成；按本圈验收记录说明，唯一一次全量 7/7 `bash scripts/ci.sh` 留由 `c=6` 验收者在干净克隆中执行。
- **进度量本步值及来源**：`m03_blocking_defects_remaining = 0`（待 `c=6` 独立验收者复验确认；`test-web-ui.sh` 25/25 `m03_inspector_gates_remaining=0`、`green-after-fix.txt` 5/5、`cdp-self-check.txt` 全通）。
- **下一步提案及理由**：请 `c=6` 独立验收者在 `50edb68` 干净克隆上复验 `bash scripts/test-web-ui.sh`（25/25）、`check-ui-facade.py --self-test-mutations`、R8 红线、真实 Headless Chrome CDP（含 `TEST4D` 双向 `ops.is_empty()` 与单刷校验）及全量 7/7 `bash scripts/ci.sh`，通过后将 `M-03` 标为 `已完成`、退休 `R-05` 并推进至 `M-04.S1`（同步 `origin/main` 与三平台 CI PR 合入）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
