# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

无。`c=7` 独立终验已在已合入 PR #15（`https://github.com/fluxionlab/basis/pull/15`，状态 `MERGED`）的 `origin/main`（`89e1fd65f4871705c04a237aabc9d9adad30acd1`）干净克隆上完成全量核验，0 项未闭合缺陷：
- Git/PR 核验：`50edb68` 与 `55c9d3e` 均为 `origin/main` 祖先；`origin/main..HEAD` 仅含任务文档更新（零未合入产品代码）；远端分支 `origin/web-preview-devtools-and-replay` 完整保留；GitHub Actions PR #15 三平台检查 3/3 全绿（`check (ubuntu-latest)` `16m24s`、`check (ubuntu-24.04, true)` Android API 35 `34m47s`、`check (macos-latest)` iOS Simulator `1h9m17s`）。
- `origin/main` 干净克隆全量门禁：`bash scripts/test-web-ui.sh` 25/25（Q-01 13/13 + M-01 5/5 + M-02 4/4 + M-03 3/3，`failed=0, unknown=0`）、`python3 scripts/check-ui-facade.py --self-test-mutations`（17/17 负向拒检，`leaked=0, ignore_hits=0, unknown=0`）、`tools/basis_tool` `--deny-warn` & `moon test`、受限无 `python3`/`npm` `PATH` 构建、`node --check` 7/7、全部 R8 红线及 4 个 `.deps/*` 洁净度、真实 Headless Chrome CDP 10/10 端到端探针（外部多包 `--watch` 热重放、`0.5948x` 缩放点击、macOS `Option+D`、Inspect 屏蔽穿透与双格式色值、UX Audit 活跃层 `a11y_isolated` 实时联动、0 运行期异常），以及完整串行 7/7 `bash scripts/ci.sh`（`1139s` / `18m59s`）全部零警告通过。
- 全部里程碑（`M-01..M-04`，`4/4`）均已标为 `已完成`，全部风险（`R-01..R-05`，`5/5`）均已退休，全部核心目标契约（`C-01..C-03`）与编号要求（`R1..R9`）全部满足，状态头已置为 **`已完成`**。

### 已关闭历史里程碑缺陷摘要（供跨里程碑检索）
- **`DEF-M02-01`（已关闭，`b407419`）**：`toolbar.js` 兼容 macOS `Option+D`（`key="∂", code="KeyD"`）并守卫 `isComposing` 与可编辑焦点。
- **`DEF-M02-02`（已关闭，`b407419`）**：`main.js` 全部重挂/回放/单步/重置入口收口至单一权威 `toolbar` 环境同步路径。
- **`DEF-M03-01`（已关闭，`73f6013`）**：`host.js` 单一权威 `onFrameCommitted`/`onScrollChanged` 通知驱动 Inspector/Audit 实时刷新与 `ScrollView` `visibleRect` 裁剪，关闭态零开销。
- **`DEF-M03-02`（已关闭，`73f6013`）**：`inspector.js` `compositeLayerChain` 预乘 alpha 祖先离屏组合成，消除嵌套 `opacity < 1` WCAG 假阴性与假阳性。
- **`DEF-M03-03`（已关闭，`73f6013`）**：Audit 列表项点击统一走 `focusViewInInspector(viewId)` 切回 `inspect` 详情面板。
- **`DEF-M03-04`（已关闭，`50edb68`）**：`host.js` 全部 4 处 `bridge.flush()` 出口收口至 `invokeBridgeFlush(targetInst)`，对 `ops.is_empty()` 无下行 op 帧补发单次 `onFrameCommitted({ opCount: 0, ... })`，消除未订阅环境静态根 Light<->Dark 切换滞留。

## 根因与范围

- **当前未闭合缺陷数**：`0`。
- **`c=7` 最终核验覆盖范围**（`origin/main` `89e1fd65f4871705c04a237aabc9d9adad30acd1` 干净克隆）：
  - **PR 与合入红线**：独立执行 `git fetch origin`、`git merge-base --is-ancestor`、`git ls-remote`、`git diff d91933e..origin/main`、`git diff origin/main..HEAD`、`gh pr view 15` 与 `gh pr checks 15`，证实三平台 CI 3/3 通过、PR #15 已 `--merge` 合入 `origin/main` 且保留远端分支，全部改动严守范围与 R8 红线。
  - **R8 红线与静态门禁**：`LOCKED_HITS=NONE`、`WEB_CH=NONE`、`PRIV_HITS=NONE`、4 个 `.deps/*` 检前检后均 `0` 脏、`node --check` 7/7 通过、`check-ui-facade.py --self-test-mutations` 17/17 通过、`tools/basis_tool` `--deny-warn` 通过、无 `python3`/`npm` 受限 `PATH` 成功生成并编译 JS bundle。
  - **功能与浏览器端到端核验**：干净克隆 `bash scripts/test-web-ui.sh` 实测 25/25（`32s`，`failed=0, unknown=0`）；独立编写并在真实 Headless Chrome 159 CDP 下运行 10 项对抗端到端测试（`CHECK1..CHECK10` 全通，含外部多包 `--watch` 热重放、`0.5948x` 缩放点击、macOS `Option+D`、Inspect 屏蔽穿透与双格式色值、UX Audit `a11y_isolated` 实时自动切换与 0 运行期异常）。
  - **全仓 7/7 回归门禁**：干净克隆完整串行执行 `bash scripts/ci.sh`（`1139s` / `18m59s`），`[0/7]..[7/7]` 零警告全绿（`native 214/214`、`js 211/211`、`wasm-gc 211/211`、`ui_native` + ASan/UBSan + Android JNI + iOS Simulator `BasisUIHostTests` + 外部多包独立 `.app` 冒烟），详细输出见 `docs/web-preview-devtools-and-replay/evidence/cycle-7/accept-c7.txt`。

## 下一步要达成的结果

无。全部里程碑（`M-01..M-04`）、全部风险（`R-01..R-05`）、全部验收契约（`C-01..C-03`）与全部编号要求（`R1..R9`）已在 `origin/main` 干净克隆上终验通过，任务状态已置为 `已完成`。交回主 agent 写入终态总结、按任务特定说明完成终态文档同步与队列接力。

## 门禁

- **当前应红**：无。
- **已全部绿灯通过（`origin/main` `89e1fd65` 干净克隆实测）**：
  - GitHub Actions PR #15 三平台 CI：`check (ubuntu-latest)`（`16m24s`）、`check (ubuntu-24.04, true)`（`34m47s`）、`check (macos-latest)`（`1h9m17s`）全绿，状态 `MERGED`，远端分支 `origin/web-preview-devtools-and-replay` 保留；
  - `bash scripts/test-web-ui.sh`：25/25 通过（Q-01 13/13 + M-01 5/5 + M-02 4/4 + M-03 3/3，`failed=0, unknown=0`）；
  - 真实 Headless Chrome CDP 端到端对抗探针：`CHECK1..CHECK10` 10/10 通过（0 运行期错误）；
  - `python3 scripts/check-ui-facade.py --self-test-mutations`（17/17 负向拒检）与 `tools/basis_tool` `--deny-warn` & `moon test`；
  - 受限无 `python3`/`npm` `PATH` 封装构建、全部 R8 红线（Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、零私有绝对路径、4 个 `.deps/*` 零污染）；
  - 完整串行 7/7 `bash scripts/ci.sh`（`18m59s`，`==> All basis CI gates passed.`）。
- **不得退化**：上述全部门禁已全部锁绿于 `origin/main`。

---

## 工作者提案

（任务已终验完成，无后续工作者步骤。）
