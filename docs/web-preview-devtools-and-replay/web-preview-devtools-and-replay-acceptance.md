# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

无（`M-01` 已于 `c=1` 独立验收通过并关闭，风险 `R-03` 已退休，0 项实现缺陷或验证缺口）。

## 根因与范围

无（`c=1` 干净克隆独立复验与真实 Headless Chrome CDP 对抗探针未发现阻塞或非阻塞实现缺陷；评审账本注意事项 `N-03` 供 `M-02` 工作者与验收者参考）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02` / `M-02.S1`（目标将 `M-02` 标为 `待审`，退休风险 `R-04`）。
- **要成立的不变量**：
  1. **5 种机型视口预设与横竖屏翻转**：预览外壳控制栏提供紧凑的环境模拟面板，内置至少 5 种常用逻辑尺寸预设（`iPhone SE 375×667 @2x`、`iPhone 14 390×844 @3x`、`iPhone 16 Pro 393×852 @3x`、`iPhone 16 Pro Max 440×956 @3x`、`Android 360×800 @3x`，附各自合理默认四边安全区）并支持一键横竖屏翻转（交换逻辑宽高并适配旋转后的安全区）；所有变更实时经标准 `UplinkKind::EnvironmentChanged` 驱动 `@ui` 刷新布局。
  2. **Fit-to-Window 缩放与逻辑坐标解耦**：Fit-to-Window 缩放仅对预览舞台外层施加视觉缩放变换，绝不改变传给 `@ui` 的逻辑 `width`、`height` 与 `scale`；缩放态（`fitScale < 1.0`）下，指针事件坐标拾取及 `NavigationStack`/`BottomSheet` 拖拽增量与速度计算均精确还原为 `@layout` 逻辑坐标，且外层窗口 `resize` 仅重算视觉缩放比例而绝不覆盖已选机型预设/主题/模拟环境（参见评审账本 `N-03`）。
  3. **主题、安全区标尺、软键盘与动态字号全字段联动**：
     - Light/Dark 一键切换按钮 + 快捷键（如 `Alt+D`），当焦点位于 `INPUT` / `TEXTAREA` / `isContentEditable` 元素内时快捷键必须严格忽略、不误切主题；
     - 安全区半透明标尺叠层开关（顶部状态栏刘海与底部 Home Indicator 可视化）与四边 `safe_area`（`top`/`left`/`bottom`/`right`）数值输入（非法负值必被钳位/拒绝，不产生非法线缆帧）；
     - `keyboard_inset` 实时滑块（`0..360pt`）+ 一键 `300pt` 弹出/收起快捷按钮 + 同步在视口底部升起高度匹配的模拟软键盘遮罩（`pointer-events: none` 不吞下方交互）；
     - `font_scale` 动态字号滑块（`0.85x..2.0x`）+ `1.0x` / `1.35x` 快捷档位（超界值必被钳位/拒绝）；
     - 全部环境变更经标准 `EnvironmentChanged`（88B/104B 载荷）实时驱动 `@ui`，并与 `M-01` 录制/HMR 重放无缝联动（组合场景「暗色 + `1.35x` 大字号 + 打开深层 `BottomSheet` + 输入文本 -> 修改源码触发 `--watch` 重编 SSE `reload` -> HMR 自动重放后暗色、`1.35x` 字号、`BottomSheet`、输入文本与新样式全部生效」）。
  4. **工程红线零违背与回归零退化**：Q-01 既有 13/13 与 M-01 既有 5/5 全部通过；Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、受限无 `python3`/`npm` `PATH` 正常运行、4 个 `.deps/*` 零污染、入库文件零私有绝对路径、`dispose()` 严格洁净。
- **输入范围**：`platforms/web_ui/{toolbar.js,host.js,main.js,index.html,styles.css}` 与 `scripts/test-web-ui.sh`（覆盖全部 5 种机型预设、横竖屏、Fit-to-Window 缩放下点击与抽屉拖拽、Light/Dark + 快捷键聚焦防护、4 边安全区、软键盘 `0..360pt`/`300pt` 与遮罩、`font_scale` `0.85..2.0`/`1.0x`/`1.35x`、非法越界输入钳位/拒检、及组合 `--watch` HMR 热重放）。
- **判定标准与完成条件**：
  - `bash scripts/test-web-ui.sh` 通过 Q-01 13/13 + M-01 5/5 + M-02 新增 4/4（共 22/22，`failed=0, unknown=0`，`m02_env_checks_remaining=0`），含正负向对照（Fit-to-Window 不篡改发往 `@ui` 的逻辑尺寸/`scale`；输入框聚焦按快捷键不切主题；非法负值 `safe_area` 或超界 `keyboard_inset`/`font_scale` 必被钳位/拒绝）。
  - `python3 scripts/check-ui-facade.py`（正向）、受限无 `python3`/`npm` `PATH` 预览构建检查与全部 R8 红线检查通过。
  - 工作者留下检查点提交（推送至 `origin/web-preview-devtools-and-replay`）、`evidence/cycle-2/` 验证证据与本文件末尾「工作者提案」，全部门禁通过后将 `M-02` 标为 `待审`。
- **下一圈（`c=2`）预期与预计投入**：
  1. 工作者完成 `M-02.S1`、留有检查点提交与「工作者提案」并将 `M-02` 标为 `待审`；验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh` 实测 22/22 全部通过（Q-01 13/13 + M-01 5/5 + M-02 4/4，`m02_env_checks_remaining=0`, `failed=0`, `unknown=0`）。
  2. 验收者在干净克隆上核验 `check-ui-facade.py`、受限 `PATH`、全部 R8 红线及真实 Headless Chrome CDP（带硬超时）在 `< 1.0` Fit-to-Window 缩放比下的点击/抽屉拖拽坐标精度、快捷键聚焦隔离、软键盘/安全区叠层联动及暗色+`1.35x` 组合 HMR 重放均无阻塞缺陷，满足将 `M-02` 标为 `已完成` 并退休风险 `R-04` 的条件。
  3. 预计投入：1 次工作者会话（`Gemini Helium (High)`，约 `10–18` 分钟活动墙钟）+ 1 次验收者会话（`Gemini Neon (High)`，约 `6–10` 分钟活动墙钟）。

## 门禁

- **当前应红（实现前）**：`scripts/test-web-ui.sh` 尚未包含 M-02 新增 4 项判定（`m02_env_checks_remaining=4`），`platforms/web_ui/` 尚未实现 `toolbar.js` 与 `host.js` `visualScale` 坐标换算。
- **完成应绿（`M-02` 提审时）**：
  - `bash scripts/test-web-ui.sh`（Q-01 13/13 + M-01 5/5 + M-02 4/4，`failed=0, unknown=0`）
  - `python3 scripts/check-ui-facade.py`
  - 受限无 `python3`/`npm` `PATH` `bash scripts/preview-web-ui.sh --build-only`
  - 真实 Headless Chrome CDP（带硬超时）缩放/环境/组合 HMR 核验（验收者执行）
- **不得退化**：
  - Q-01 既有 13/13 与 M-01 既有 5/5 `scripts/test-web-ui.sh` 断言
  - `tools/basis_tool` `moon check --target native --deny-warn && moon test --target native`
  - Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、4 个 `.deps/*` 零污染、零私有绝对路径

---

## 工作者提案

- **本步做了什么（检查点提交 `68f8eb6`）**：
  1. 新增 [toolbar.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/toolbar.js)：实现 `DEVICE_PRESETS`（5 机型：`iPhone SE 375×667 @2x`、`iPhone 14 390×844 @3x`、`iPhone 16 Pro 393×852 @3x`、`iPhone 16 Pro Max 440×956 @3x`、`Android 360×800 @3x` 及对应安全区）、无损横竖屏翻转（双翻精确还原）、Fit-to-Window 视觉缩放计算与 `#basis-viewport-scaler`/`#basis-viewport-frame` 驱动、Light/Dark + `Alt+D` 快捷键（严格忽略 `INPUT`/`TEXTAREA`/`SELECT`/`contenteditable` 与 `doc.activeElement`）、安全区半透明刘海/Home Indicator 叠层与四边数值钳位/拒检（`0..200`，`NaN`/非数字拒发帧）、`keyboard_inset` 滑块（`0..360pt`）+ `300pt` 快捷切换 + 底部模拟软键盘遮罩（`pointer-events: none`）、`font_scale` 滑块（`0.85x..2.0x`）+ `1.0x`/`1.35x` 快捷档位与钳位/拒检，以及 `dispose()` 全量监听清理。
  2. 修改 [host.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/host.js)：新增 `getVisualScale` 选项（默认 `1`），同步覆盖 `computeLocalPoint`（结合 `rect.width / view.width` 校准浏览器亚像素误差，保持 `offsetX`/`offsetY` 不二次缩放）与 `NavigationStack`/`BottomSheet` 拖拽使用的 `readEventClientPoint` 及速度/进度计算；`normalizeEnvPayload` 补齐 `<= MAX_FONT_SCALE` 校验；`sendEvent(EnvironmentChanged, 0, ...)` 成功后同步更新 `container.style.width/height`。
  3. 修改 [index.html](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/index.html)、[styles.css](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/styles.css)、[main.js](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/platforms/web_ui/main.js)：接入紧凑环境控制栏与 `#basis-viewport-scaler` -> `#basis-viewport-frame` -> `#basis-viewport` + 兄弟叠层结构；完整工具栏模式下 `window.resize` 仅调用 `toolbar.updateFitScale()`（绝不发射 `EnvironmentChanged` 或覆盖预设/主题/字号，落实 `N-03`），并在极简无工具栏 DOM 桩下保持 Q-01 `DEF-02` 回归兼容；HMR 热重放/导入/重置后同步刷新工具栏状态与叠层。
  4. 扩展 [test-web-ui.sh](file:///Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay/scripts/test-web-ui.sh)：新增 `M-02 1/4..4/4` 全量端到端与正负向断言（5 预设 + 88B/104B 线缆 + 双翻无损；Fit-to-Window 解耦 + `resize` 隔离 + `0.5x` 缩放下指针/亚像素/防二次缩放/`NavigationStack` 边缘划返/`BottomSheet` 拖拽；`Alt+D` 聚焦防护 + 安全区/软键盘/字号叠层与钳位拒检；真实外部多包 `--watch` HMR 组合 `iPhone 16 Pro + Dark + 1.35x + KB 300pt + BottomSheet + 输入 + V2 样式` 重放）。
- **实际投入**：1 次工作者会话（`Gemini Helium (High)`），活动墙钟约 `7` 分钟（低于 `10–18` 分钟预期）。
- **对照预期的完成情况**：全部达成，已将 `M-02` 在设计文档 `§6` 标为 **`待审`**：
  - `bash scripts/test-web-ui.sh`（证据：`evidence/cycle-2/test-web-ui.txt`）：`passed=22 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0 m02_capabilities_passed=4/4 m02_capabilities_remaining=0 m03_gates_passed=2/2 m03_web_gates_remaining=0 m01_replay_checks_passed=5/5 m01_replay_checks_remaining=0 m02_env_checks_passed=4/4 m02_env_checks_remaining=0`（25s）。
  - `python3 scripts/check-ui-facade.py` 与 `tools/basis_tool` `--deny-warn`（证据：`evidence/cycle-2/gates.txt`）：全绿零警告；`platforms/web_ui/` 零 `.c`/`.h`、Phase 1 锁定文件与 3 `.mbti` 零改动、4 `.deps/*` 零污染、产品文件零私有绝对路径；6 个 JS 文件 `node --check` 全通过。
  - 受限无 `python3`/`npm` `PATH` 构建（证据：`evidence/cycle-2/restricted-path.txt`）：成功产出 IIFE 封装 `bundle.js`（2,917,489 bytes）。
- **进度量的本步值及来源**：`m02_env_checks_remaining = 0`（来源：`docs/web-preview-devtools-and-replay/evidence/cycle-2/test-web-ui.txt` 末行汇总）。
- **下一步提案及理由**：交由 `c=2` 独立验收者在干净克隆上复跑 `bash scripts/test-web-ui.sh`（22/22）、`check-ui-facade.py`、受限 `PATH`、R8 红线及带硬超时真实 Headless Chrome CDP（`< 1.0` Fit-to-Window 缩放下点击/拖拽、`Alt+D` 聚焦防护、安全区/软键盘叠层及暗色+`1.35x` 组合 HMR 重放）验收 `M-02` 并退休风险 `R-04`；通过后进入 `M-03.S1`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
- **缺陷修复说明**：无产品实现缺陷修复（测试编写期间修正了 3 处新测试桩自身笔误：上行头偏移 `24/32` 替代 `12/24`、合成帧使用 `hostB.adapter.submit` 与正确记录偏移、外部测试根 `@ui.bottom_sheet(sctx, controller=sheet)` 与 `@layout.DimensionEdges::new`；随后全量 22/22 一次通过）。
