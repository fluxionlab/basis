# 运行记录 — `web-preview-locus-canvas-and-ci`

- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-22

> 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/web-preview-locus-canvas-and-ci/` 的终态记录提交落盘（执行 `git add -A docs/web-preview-locus-canvas-and-ci && (git diff --cached --quiet || git commit -m "docs(web-preview-locus-canvas-and-ci): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin web-preview-locus-canvas-and-ci` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

### d=0（生成任务文件与首次立项） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：已生成 `docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-task.md` 并通过全部自检（`0` 残留占位符、完整逐字嵌入 `docs/agent-project-profile.md`、`prompt/skill/cycle.mjs` 哈希一致、`template-sha256: e585c1c01309`）；完成基线核验、两项立项期最小验证实验（退休 `R-01` 与 `R-02`）与七部分设计文档编写，初始化状态头为 `status: 立项中`、`design-round: 0/3`、`cycle: 0/5`、`current-milestone: M-01`、`milestones: 0/3`、`risks: 2/6`、`progress: m01_canvas_checks_remaining(down): 5`、`reentries: 0`、`next-step: 待评审`。
- **对上一轮预期的逐条核对**：无（首次立项）。
- **本轮写下的预期与预计投入**：
  1. 独立评审核验 `D-01..D-06`、`R-01..R-06`、`C-01..C-03` 真实切片证据与 `M-01..M-03` 步划分，给出明确评审结论（预期满足四条件无阻塞问题、首次通过并将状态置为 `实现中`、`next-step: M-01.S1`）。
  2. 预计投入：1 次独立评审子 agent（`Gemini Neon (High)`，约 `5–8` 分钟活动墙钟）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（Antigravity 内通过 `invoke_subagent` `TypeName: "self"` 隔离派发各子角色并显式传递模型放置表规定的模型，brief 仅含任务文件路径、角色名、进入方式/步圈编号、执行目录与「按本文件『<角色>』段执行」）。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-task.md`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci.md`、`docs/web-preview-locus-canvas-and-ci/evidence/d0/baseline.txt`、`docs/web-preview-locus-canvas-and-ci/evidence/d0/exp_r01_locus_canvas_slice.txt`、`docs/web-preview-locus-canvas-and-ci/evidence/d0/exp_r02_ci_integration_slice.txt`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 9 分钟（`05:29`–`05:38`）
- **下一步**：通过 runner 核验状态头并派发独立评审子 agent 执行「首次立项的评审」。

### d=0（首次立项的评审） | 独立评审
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：**`通过`**（`0` 项阻塞问题，登记 `4` 项非阻塞注意事项 `N-01..N-04`）；已通过 runner 将状态头推进为 `status: 实现中`、`next-step: M-01.S1`，并初始化验收记录 `web-preview-locus-canvas-and-ci-acceptance.md`（含 `M-01.S1` 的不变量、判定标准、3 条可二元判定预期与预计投入）。
- **对上一轮预期的逐条核对**：
  1. 「独立评审核验 `D-01..D-06`、`R-01..R-06`、`C-01..C-03` 真实切片证据与 `M-01..M-03` 步划分，给出明确评审结论（预期满足四条件无阻塞问题、首次通过并将状态置为 `实现中`、`next-step: M-01.S1`）」：**命中**（证据：`web-preview-locus-canvas-and-ci-review.md`、`web-preview-locus-canvas-and-ci.md` 状态头）。
  2. 「预计投入：1 次独立评审子 agent（`Gemini Neon (High)`，约 `5–8` 分钟活动墙钟）」：**命中**（实际约 `4` 分钟完成全部源码与门禁独立核验）。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「下一步要达成的结果」（3 条可二元判定预期：Node `scripts/test-web-ui.sh` `30/30` 与 `m01_canvas_checks_remaining=0`、macOS 真实 Headless Chrome CDP 像素/仲裁/无障碍/卸载对抗验收通过并退休 `R-03`/`R-04`、`R8` 红线全绿；预计工作者 `M-01.S1` `12–18m`、`c=1` 验收者 `5–8m`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-review.md`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci.md`（状态头）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 4 分钟
- **下一步**：`M-01.S1`（主 agent 按模型放置派发 `Gemini Helium (High)` 工作者执行 `M-01.S1`）。

### c=1（处理 d=0 评审结论与派发 M-01.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `d=0` 独立评审结论 `通过`（0 项阻塞，4 项非阻塞注意事项 `N-01..N-04`）；核对状态头（`status: 实现中`、`next-step: M-01.S1`、`cycle: 0/5`、`milestones: 0/3`、`risks: 2/6`、`progress: m01_canvas_checks_remaining(down): 5`）与验收记录「下一步要达成的结果」完全一致。按模型放置表新起工作者（`Gemini Helium (High)`）执行 `M-01.S1`。
- **对上一轮预期的逐条核对**：无（已由 `d=0` 独立评审完成核对，2/2 命中）。
- **本轮写下的预期与预计投入**：沿用 `d=0` 独立评审写下的 `c=1` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-review.md`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`05:43`）
- **下一步**：等待 `M-01.S1` 工作者完成检查点提交、自查证据与「工作者提案」。

### c=1（M-01.S1 实现与自查） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `M-01.S1` 全部产品代码与自动化测试，提交检查点 `8a2d8ef` 并把 `M-01` 标为 `待审`；`scripts/test-web-ui.sh` `30/30`（`failed=0 unknown=0 m01_canvas_checks_remaining=0`）、真实 Headless Chrome CDP 像素与交互对抗验证（`CHROME_CDP_PASS`）及全部 `R8` 红线门禁全绿。
- **对上一轮预期的逐条核对**：
  1. `bash scripts/test-web-ui.sh` `m01_canvas_checks_remaining=0 failed=0 unknown=0`：**自查命中**（待验收者独立复验；证据：`evidence/cycle-1/test_web_ui.txt`）。
  2. 真实 Headless Chrome CDP 像素/交互对抗验证：**自查命中**（待验收者独立复验；证据：`evidence/cycle-1/chrome_cdp.txt`）。
  3. 全部 `R8` 红线检查全绿：**自查命中**（证据：`evidence/cycle-1/gates_m01.txt`）。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「工作者提案」（提请 `c=1` 独立验收者复验 `M-01` 全部契约）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：检查点提交 `8a2d8ef`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-1/{test_web_ui.txt,gates_m01.txt,chrome_cdp.txt}`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`（「工作者提案」）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 9 分钟
- **下一步**：提交文档记录并交由 `c=1` 独立验收者验收 `M-01`。

### c=1（核对 M-01.S1 工作者产物与派发 c=1 验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-01.S1` 工作者（`Gemini Helium (High)`，约 `11` 分钟）已留下干净代码检查点提交 `8a2d8ef`（已推送 `origin/web-preview-locus-canvas-and-ci`）、证据文件（`evidence/cycle-1/{test_web_ui,chrome_cdp,gates_m01}.txt`）与完整「工作者提案」（提审 `M-01` 为 `待审`）。按模型放置表新起独立验收者（`Gemini Neon (High)`）在最后代码提交 `8a2d8ef` 的干净克隆上执行 `c=1` 独立复验。
- **对上一轮预期的逐条核对**：无（交 `c=1` 验收者独立核验）。
- **本轮写下的预期与预计投入**：沿用 `d=0` 评审写下的 `c=1` 验收预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、提交 `8a2d8ef`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`05:55`）
- **下一步**：等待 `c=1` 独立验收者完成干净克隆复验与真实 Headless Chrome CDP 对抗审查并给出结论。

### c=1（M-01.S1 独立验收） | 验收者
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：**`不接受`**（在提交 `8a2d8ef` 干净克隆上静态/红线门禁与 `scripts/test-web-ui.sh` `30/30` 均通过，但真实 macOS Headless Chrome CDP 对抗验证暴露并复现 **5 项阻塞实现缺陷 `DEF-01..DEF-05`**；`M-01` 已由 `待审` 恢复为 `开放`，`R-03`/`R-04` 保持 `开放`，`next-step` 保持 `M-01.S1`）。
- **对上一轮预期的逐条核对**（核对 `d=0` 独立评审写下的 `c=1` 预期）：
  1. 「`bash scripts/test-web-ui.sh` 输出 `m01_canvas_checks_remaining=0`、`failed=0`、`unknown=0`」：**命中**（干净克隆实测 `passed=30 failed=0 unknown=0 m01_canvas_checks_remaining=0`，耗时 `30s`；证据：`evidence/cycle-1/verifier_c1_chrome_cdp.txt`）。
  2. 「独立验收者在干净克隆上通过 macOS 真实 Headless Chrome CDP 执行像素与交互对抗验证，无阻塞像素/仲裁/无障碍/卸载缺陷，`R-03` 与 `R-04` 满足退休条件」：**未命中**（真实 Chrome CDP 复现 `DEF-01..DEF-05` 共 5 项阻塞实现缺陷，`R-03`、`R-04` 暂不退休；证据：`evidence/cycle-1/verifier_c1_chrome_cdp.txt`）。
  3. 「全部 `R8` 红线检查全绿」：**命中**（`node --check`、`basis_tool moon check --deny-warn`、`check-ui-facade.py` 正向+17/17 负向、无 `python3`/`npm` 预览构建、0 C/H、0 锁定文件/`.mbti` 改动、0 `.deps/*` 脏、0 私有路径；证据：`evidence/cycle-1/verifier_c1_chrome_cdp.txt`）。
  4. 「预计投入：工作者 `12–18m`、验收者 `5–8m`」：**未命中（主要预期 2 未命中，投入虽低不算准确）**（工作者用时约 `9–11m`，验收者用时约 `7m`）。
- **进度量换量理由**：`m01_canvas_checks_remaining` 已从 `5` 降至终点 `0`（原 5 项自动化检查全绿），但真实 Chrome CDP 暴露了 5 项逃逸的阻塞实现缺陷；按「进度量」规范（量已到终点仍有主要工作时换量），先追加 `0` 记录本圈实测值，再 `progress redefine` 换量为 `m01_blocking_defects_remaining(down): 5`（保留旧序列在 `||` 之前）。
- **缺陷检索行**：
  - `缺陷 | R3/核心目标1 | 生命周期未闭合·platforms/web_ui | 未捕获指针在画布外释放后同 pointerId 重入及 mask<0 未清理 | DEF-01（阻塞·开放） | evidence/cycle-1/verifier_c1_chrome_cdp.txt`
  - `缺陷 | R1/核心目标1 | 状态模型缺维度·platforms/web_ui | 增量帧物理损伤并集为空(physDamage=0)且命令非空时无裁剪全量重放及畸形帧校验前清空背板 | DEF-02（阻塞·开放） | evidence/cycle-1/verifier_c1_chrome_cdp.txt`
  - `缺陷 | R1+R2/核心目标1 | 状态模型缺维度·platforms/web_ui | 异步 PNG 解码完成回调强制 fullRedraw=true 重绘增量帧抹除非损伤区像素 | DEF-03（阻塞·开放） | evidence/cycle-1/verifier_c1_chrome_cdp.txt`
  - `缺陷 | R2/核心目标1 | 跨边界丢字段·platforms/web_ui | PushOpacityLayer 忽略 bounds 字段导致 DstIn/SrcIn 擦除 bounds 外父层像素 | DEF-04（阻塞·开放） | evidence/cycle-1/verifier_c1_chrome_cdp.txt`
  - `缺陷 | R2/核心目标1 | 跨边界丢字段·platforms/web_ui | DrawBoxShadow 未按 CTM/DPR 缩放 shadowBlur 且 blur>0 半透明阴影双混 | DEF-05（阻塞·开放） | evidence/cycle-1/verifier_c1_chrome_cdp.txt`
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「下一步要达成的结果」（3 条可二元判定预期：`test-web-ui.sh` 补齐 `DEF-01..DEF-05` 回归全绿、真实 Chrome CDP 5 项复现探针全绿使 `m01_blocking_defects_remaining` 归零并退休 `R-03`/`R-04`、`R8` 红线全绿；预计工作者修复 `8–12m`、`c=2` 验收 `5–7m`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-1/verifier_c1_chrome_cdp.txt`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 7 分钟
- **下一步**：`M-01.S1`（主 agent 续用同一步工作者修复 `DEF-01..DEF-05` 并补齐回归测试后进入 `c=2` 验收）。

### c=2（处理 c=1 验收结论与续用 M-01.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=1` 独立验收者结论 `不接受`（`bash scripts/test-web-ui.sh` 30/30 与全部 `R8` 红线通过，但在真实 macOS Headless Chrome CDP 对抗验证中检出 5 项阻塞实现缺陷：`DEF-01` 未捕获指针画布外释放死锁同 ID 后续输入及 `mask < 0` 泄漏、`DEF-02` 空物理损伤非空命令无裁剪双混及畸形帧校验前清屏、`DEF-03` 异步 `PNG` 重绘强制 `fullRedraw=true` 抹除非损伤区、`DEF-04` `PushOpacityLayer` 丢弃 `bounds` 导致 `DstIn`/`SrcIn` 擦除 `bounds` 外父层像素、`DEF-05` `DrawBoxShadow` 未按 CTM/DPR 缩放 `shadowBlur` 及半透明阴影双混；`M-01` 恢复为 `开放`，`cycle: 1/5`，`progress: m01_blocking_defects_remaining(down): 5, 0 || 5`）。按「派发一步」第 5 条续用同一 `M-01.S1` 工作者（`Gemini Helium (High)`，第 1 次续用），转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **对上一轮预期的逐条核对**：无（已由 `c=1` 验收者完成核对）。
- **本轮写下的预期与预计投入**：沿用 `c=1` 验收者写下的 `c=2` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-1/verifier_c1_chrome_cdp.txt`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`06:03`）
- **下一步**：等待续用 `M-01.S1` 工作者闭合 `DEF-01..DEF-05`、补充先红后绿回归证据、留下检查点提交与「工作者提案」后派发 `c=2` 独立验收者。

### c=2（M-01.S1 续用修复 DEF-01..DEF-05） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：闭合全部 5 项阻塞缺陷 `DEF-01..DEF-05`，提交检查点 `47ae483` 并将 `M-01` 重新标为 `待审`；先红后绿回归（`red_before_fix.txt` 5/5 FAIL -> `green_test_web_ui.txt` 30/30 + 5/5 PASS）、真实 macOS Headless Chrome CDP 全量复验（`C2_CHROME_CDP_ALL_PASS`）及全部 `R8` 红线门禁全绿。
- **对上一轮预期的逐条核对**：
  1. `bash scripts/test-web-ui.sh` 补齐 `DEF-01..DEF-05` 回归全绿（先红后绿）：**自查命中**（证据：`evidence/cycle-2/{red_before_fix,green_test_web_ui}.txt`）。
  2. 真实 Chrome CDP 5 项复现探针全绿、`0` 异常：**自查命中**（待 `c=2` 验收者独立复验确认；证据：`evidence/cycle-2/green_chrome_cdp.txt`）。
  3. 全部 `R8` 红线全绿：**自查命中**（证据：`evidence/cycle-2/gates_m01_c2.txt`）。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「工作者提案」（提请 `c=2` 独立验收者复验 `47ae483`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：检查点提交 `47ae483`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-2/{red_before_fix.txt,green_test_web_ui.txt,green_chrome_cdp.txt,gates_m01_c2.txt}`。
- **本轮用量**：无
- **活动墙钟**：约 6 分钟
- **下一步**：交由 `c=2` 独立验收者复验 `M-01`。

### c=2（核对 M-01.S1 续修产物与派发 c=2 验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-01.S1` 续用工作者（`Gemini Helium (High)`，约 `3.5` 分钟）已留下干净代码检查点提交 `47ae483`（已推送 `origin/web-preview-locus-canvas-and-ci`）、5/5 先红后绿证据（`evidence/cycle-2/{red_before_fix,green_test_web_ui,green_chrome_cdp,gates_m01_c2}.txt`）与完整「工作者提案」（重新提审 `M-01` 为 `待审`）。按模型放置表新起独立验收者（`Gemini Neon (High)`）在最后代码提交 `47ae483` 的干净克隆上执行 `c=2` 独立复验。
- **对上一轮预期的逐条核对**：无（交 `c=2` 验收者独立核验）。
- **本轮写下的预期与预计投入**：沿用 `c=1` 验收者写下的 `c=2` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、提交 `47ae483`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`06:07`）
- **下一步**：等待 `c=2` 独立验收者完成干净克隆复验与真实 Headless Chrome CDP 对抗复测并给出结论。

### c=2（M-01.S1 续修独立验收） | 验收者
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：**`接受`**（在提交 `47ae483` 的干净克隆上全部静态/`R8` 红线门禁、`scripts/test-web-ui.sh` `30/30` + `DEF-01..DEF-05` 5/5 回归与独立真实 macOS Headless Chrome CDP 对抗套件 `probe1..probe6` 全绿、`0` 控制台/页面异常；`DEF-01..DEF-05` 全部闭合，`R-03`/`R-04` 退休，`M-01` 升为 `已完成`，`milestones: 1/3`，`risks: 4/6`，`current-milestone: M-02`，`next-step: M-02.S1`）。
- **对上一轮预期的逐条核对**（核对 `c=1` 验收者写下的 `c=2` 预期）：
  1. 「`bash scripts/test-web-ui.sh` 在干净克隆上全绿（`failed=0 unknown=0`），并显式包含 `DEF-01..DEF-05` 全部回归断言（修复前红、修复后绿）」：**命中**（干净克隆 `47ae483` 实测 `passed=30 failed=0 unknown=0 m01_canvas_checks_passed=5/5 m01_canvas_checks_remaining=0` 且 `DEF-01..DEF-05` 5/5 `[PASS]`；修复前 `8a2d8ef` 证据 `evidence/cycle-2/red_before_fix.txt` 5/5 `[FAIL]`；证据：`evidence/cycle-2/verifier_c2_clean_clone.txt`）。
  2. 「独立验收者在干净克隆上通过真实 macOS Headless Chrome CDP 复跑全部 5 项缺陷复现探针与内置三根，`m01_blocking_defects_remaining` 从 `5` 归零至 `0`，`R-03` 与 `R-04` 退休、`M-01` 升为 `已完成`」：**命中**（独立 Chrome CDP `probe1..probe6` 全绿、`0` 异常，涵盖空/越界/重叠/空指令脏区、跨尺寸畸形帧保活、全 10 种 `BlendMode` + 组透明度 + 嵌套变换/外裁剪 + 空 `bounds`、HiDPI `1x/2x/3x` 与单遍外/内/`blur=0`/变换阴影、双异步 PNG 增量重绘 + `source_rect` 裁剪、`mask<0`/`buttons=0` 取消与内置三根渲染/外释放/中途 `BackingLost`/Delete 清零/`dispose clean=1`；证据：`evidence/cycle-2/verifier_c2_clean_clone.txt`）。
  3. 「全部 `R8` 红线检查全绿零退化」：**命中**（`node --check`、`basis_tool moon check --deny-warn`、`check-ui-facade.py` 正向+17/17 负向、无 `python3`/`npm` 受限 `PATH` 预览构建、0 C/H、0 锁定文件/`.mbti` 变动、0 `.deps/*` 脏、0 私有路径；证据：`evidence/cycle-2/verifier_c2_clean_clone.txt`）。
  4. 「预计投入：续用工作者 `8–12m`、`c=2` 验收 `5–7m`」：**命中**（续用工作者约 `3.5–6m`，`c=2` 独立验收约 `5m`，全部主要预期均命中）。
- **进度量换量理由**：`m01_blocking_defects_remaining` 已归零（`progress append 0`）且 `M-01` 升为 `已完成`，切换 `current-milestone` 至 `M-02`，按设计以实测初值 `3`（`scripts/test-ui-native.sh` 尚未接入 `test-web-ui.sh`、仓外全特性 Web 项未建、4 份目标文档未改）执行 `progress redefine "m02_ci_docs_checks_remaining(down)" 3`。
- **估算核对（`M-01` 结束核对点）**：`M-01` 实测 `2` 圈（落入预计 `1–2` 圈），剩余 `M-02`（`1–2` 圈）+ `M-03`（`1` 圈），总计仍在保守 `C = 5` 估算内，无需复评。
- **缺陷检索行（本圈关闭）**：
  - `缺陷 | R3/核心目标1 | 生命周期未闭合·platforms/web_ui | 未捕获指针在画布外释放后同 pointerId 重入及 mask<0 未清理 | DEF-01（阻塞·已关闭） | 47ae483; evidence/cycle-2/verifier_c2_clean_clone.txt`
  - `缺陷 | R1/核心目标1 | 状态模型缺维度·platforms/web_ui | 增量帧物理损伤并集为空(physDamage=0)且命令非空时无裁剪全量重放及畸形帧校验前清空背板 | DEF-02（阻塞·已关闭） | 47ae483; evidence/cycle-2/verifier_c2_clean_clone.txt`
  - `缺陷 | R1+R2/核心目标1 | 状态模型缺维度·platforms/web_ui | 异步 PNG 解码完成回调强制 fullRedraw=true 重绘增量帧抹除非损伤区像素 | DEF-03（阻塞·已关闭） | 47ae483; evidence/cycle-2/verifier_c2_clean_clone.txt`
  - `缺陷 | R2/核心目标1 | 跨边界丢字段·platforms/web_ui | PushOpacityLayer 忽略 bounds 字段导致 DstIn/SrcIn 擦除 bounds 外父层像素 | DEF-04（阻塞·已关闭） | 47ae483; evidence/cycle-2/verifier_c2_clean_clone.txt`
  - `缺陷 | R2/核心目标1 | 跨边界丢字段·platforms/web_ui | DrawBoxShadow 未按 CTM/DPR 缩放 shadowBlur 且 blur>0 半透明阴影双混 | DEF-05（阻塞·已关闭） | 47ae483; evidence/cycle-2/verifier_c2_clean_clone.txt`
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「下一步要达成的结果」（3 条可二元判定预期：`M-02` `test-web-ui.sh` 含 `chmod -R a-w` 仓外全特性工程与 `--c11-only` 全绿、干净克隆串行全量 7/7 `ci.sh` 全绿并退休 `R-05`/完成 `M-02`、4 份文档同步 + 3 后端 doctest + `R8` 红线与 0 私有路径全绿；预计工作者 `28–38m`、`c=3` 验收 `25–30m`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-2/verifier_c2_clean_clone.txt`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 5 分钟
- **下一步**：`M-02.S1`（主 agent 新起工作者执行 `M-02.S1`）。

### c=3（处理 c=2 验收结论与派发 M-02.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=2` 独立验收者结论 `接受`（在 `47ae483` 干净克隆上 `bash scripts/test-web-ui.sh` 30/30、真实 Headless Chrome CDP 对抗探针 `VERIFIER_C2_CHROME_CDP=PASS` 与全部 `R8` 红线全绿，`DEF-01..DEF-05` 全部关闭，`R-03`/`R-04` 退休，`M-01` 标为 `已完成`，`milestones: 1/3`，`risks: 4/6`，`cycle: 2/5`，`current-milestone: M-02`，`progress: m02_ci_docs_checks_remaining(down): 5, 0 || 5, 0 || 3`）。核对状态头与验收记录「下一步要达成的结果」均指向 `M-02.S1`，完全一致。按模型放置表新起工作者（`Gemini Helium (High)`）执行 `M-02.S1`。
- **对上一轮预期的逐条核对**：无（已由 `c=2` 验收者完成核对）。
- **本轮写下的预期与预计投入**：沿用 `c=2` 验收者写下的 `c=3` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-2/verifier_c2_clean_clone.txt`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`06:18`）
- **下一步**：等待 `M-02.S1` 工作者完成统一 CI 门禁集成、仓外全特性验证、四份文档同步、全量 7/7 `bash scripts/ci.sh` 检查点提交与「工作者提案」。

### c=3（M-02.S1 实现、文档同步与全量 CI 验证） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `M-02.S1` 全部接线、仓外只读多包全特性 Web E2E + `--watch` HMR 重放测试与四份产品文档同步，提交并推送检查点 `1355103`，将 `M-02` 标为 `待审`；`scripts/test-web-ui.sh` `33/33`（`failed=0 unknown=0 m02_ci_docs_checks_remaining=0`）、`scripts/test-ui-native.sh --c11-only`（未触发 `test-web-ui.sh`）、全部 `R8` 红线与本机串行全量 7/7 `bash scripts/ci.sh`（`19m19s`，`==> All basis CI gates passed.`）均零警告通过。
- **对上一轮预期的逐条核对**：
  1. `bash scripts/test-web-ui.sh` 全绿（`failed=0 unknown=0 m02_ci_docs_checks_remaining=0`）且 `bash scripts/test-ui-native.sh --c11-only` 不触发 `test-web-ui.sh` 并零警告通过：**自查命中**（待 `c=3` 验收者干净克隆复验；证据：`evidence/cycle-3/{test_web_ui,test_ui_native_c11_only}.txt`）。
  2. 串行全量 7/7 `bash scripts/ci.sh` 退出码 `0`（含 `scripts/test-web-ui.sh`、`scripts/test-external-app.sh` 与 `scripts/test-host-failures.sh`）：**自查命中**（证据：`evidence/cycle-3/{ci_full,ci_full_summary}.txt`）。
  3. 四份产品文档章节完备、三后端 README doctest 3/3 全绿、`src/README.mbt.md` 相对软链完好、全部 `R8` 红线与私有路径扫描 0 命中：**自查命中**（证据：`evidence/cycle-3/{static_and_readme_doctests,redlines_r8}.txt`）。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「工作者提案」（提请 `c=3` 独立验收者复验 `1355103` 并退休 `R-05`、推进至 `M-03.S1`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（仓外全特性工程按评审账本 `N-04` 将 `chmod -R a-w` 只读构建/服务与可写副本 `--watch` HMR 重放解耦）。
- **证据位置**：检查点提交 `1355103`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-3/{static_and_readme_doctests.txt,test_web_ui.txt,test_ui_native_c11_only.txt,redlines_r8.txt,ci_full.txt,ci_full_summary.txt}`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 28 分钟（`22:17`–`22:45` UTC，含全量 7/7 `ci.sh` `19m19s`）
- **下一步**：交由 `c=3` 独立验收者在 `1355103` 干净克隆上复验 `M-02`。

### c=3（核对 M-02.S1 工作者产物与派发 c=3 验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-02.S1` 工作者（`Gemini Helium (High)`，约 `27` 分钟，含全量 7/7 `bash scripts/ci.sh` `19m19s`）已留下干净代码检查点提交 `1355103`（已推送 `origin/web-preview-locus-canvas-and-ci`）、完整证据文件（`evidence/cycle-3/{static_and_readme_doctests,test_web_ui,test_ui_native_c11_only,redlines_r8,ci_full_summary}.txt`）与完整「工作者提案」（提审 `M-02` 为 `待审`）。按模型放置表新起独立验收者（`Gemini Neon (High)`）在最后代码提交 `1355103` 的干净克隆上执行 `c=3` 独立复验（含干净克隆串行全量 7/7 `bash scripts/ci.sh`）。
- **对上一轮预期的逐条核对**：无（交 `c=3` 验收者独立核验）。
- **本轮写下的预期与预计投入**：沿用 `c=2` 验收者写下的 `c=3` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、提交 `1355103`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`06:46`）
- **下一步**：等待 `c=3` 独立验收者完成干净克隆全量复验并给出结论。

### c=3（M-02.S1 独立验收） | 验收者
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：**`接受`**（在提交 `1355103` 的干净克隆上全部 `R8` 红线、三后端 README doctest `33/33`、`check-ui-facade.py` 正向+17/17 负向、受限无 `python3`/`npm` 预览构建（含内置与文档 `--custom` 模板命令）、`scripts/test-ui-native.sh --c11-only`（未触发 `test-web-ui.sh`）、`scripts/test-web-ui.sh` `33/33`（`m02_ci_docs_checks_remaining=0`）与串行全量 7/7 `bash scripts/ci.sh`（`19m18s`，含 `test-web-ui.sh`、`test-external-app.sh` 与 `test-host-failures.sh` 全绿）全部通过，291 份产品源码/脚本/文档 `0` 私有绝对路径，四只读上游 `0` 脏；`R-05` 退休，`M-02` 升为 `已完成`，`milestones: 2/3`，`risks: 5/6`，`current-milestone: M-03`，`next-step: M-03.S1`）。
- **对上一轮预期的逐条核对**（核对 `c=2` 验收者写下的 `c=3` 预期）：
  1. 「`bash scripts/test-web-ui.sh` 在干净克隆上全绿（`failed=0 unknown=0 m02_ci_docs_checks_remaining=0`，含 `chmod -R a-w` 仓外全特性工程端到端像素+交互+`--watch` HMR 验证）且 `bash scripts/test-ui-native.sh --c11-only` 不触发 `test-web-ui.sh` 并零警告通过」：**命中**（干净克隆 `1355103` 实测 `passed=33 failed=0 unknown=0 m02_ci_docs_checks_passed=3/3 m02_ci_docs_checks_remaining=0`；`--c11-only` 退出码 `0` 且无 `web_ui.txt` / 无 `Running Web live-preview`；证据：`evidence/cycle-3/{verifier_c3_fast,verifier_c3_c11_only,verifier_c3_test_web_ui}.txt`）。
  2. 「独立验收者在干净克隆上串行运行全量 7/7 `bash scripts/ci.sh` 退出码 `0`（日志实证运行 `scripts/test-web-ui.sh`、`scripts/test-external-app.sh` 与 `scripts/test-host-failures.sh` 且以 `==> All basis CI gates passed.` 结束），退休 `R-05` 并将 `M-02` 升为 `已完成`」：**命中**（干净克隆串行全量 7/7 `ci.sh` 实测 `1158s` / `19m18s` 退出码 `0`，日志实证三项子门禁全部执行并落盘 `9963B` `web_ui.txt`；证据：`evidence/cycle-3/{verifier_c3_ci_full,verifier_c3_ci_markers}.txt`）。
  3. 「四份产品文档（`README.mbt.md`、`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md`、`docs/agent-project-profile.md`）章节完备、三后端 README doctest 3/3 全绿、`src/README.mbt.md` 相对软链完好、全部 `R8` 红线与私有路径扫描 0 命中」：**命中**（四份文档命令/预设/快捷键/链接逐项复核一致、`src/README.mbt.md -> ../README.mbt.md` 完好、三后端 `11/11` 全绿、`check-ui-facade.py` 正向+17/17 负向全绿、291 份产品文件 `0` 私有绝对路径、锁定文件/`.mbti`/C-H/`.deps/*` 全部 `0` 违背；证据：`evidence/cycle-3/verifier_c3_fast.txt`）。
  4. 「预计投入：工作者 `28–38m`、`c=3` 验收 `25–30m`」：**命中**（工作者实测约 `28m`，`c=3` 独立验收实测约 `23m`，全部主要预期 3/3 均命中）。
- **进度量换量理由**：`m02_ci_docs_checks_remaining` 已归零（`progress append 0`）且 `M-02` 升为 `已完成`，切换 `current-milestone` 至 `M-03`，按设计以实测初值 `4`（尚未创建正式 PR：`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35、`origin/main` 合入与干净克隆终验均未完成）执行 `progress redefine "m03_ci_platforms_remaining(down)" 4`。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「下一步要达成的结果」（3 条可二元判定预期：正式 PR 三平台 CI `3/3` 全绿 `--merge` 合入 `origin/main` 并保留远端分支、`origin/main` 干净克隆复跑 `test-web-ui.sh` + Chrome CDP 抽检 + `R8` 红线 + 全量 7/7 `ci.sh` 全绿、`m03_ci_platforms_remaining` 归零并退休 `R-06`/置态 `已完成`；预计工作者 `M-03.S1` `75–100m`、`c=4` 验收 `25–30m`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（核验工作者按评审账本 `N-04` 将只读构建/服务与可写副本 `--watch` HMR 解耦，前后快照严格零写入，完全满足 `R6` 与 `D-05` 目的）。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-3/{verifier_c3_fast.txt,verifier_c3_c11_only.txt,verifier_c3_test_web_ui.txt,verifier_c3_ci_full.txt,verifier_c3_ci_markers.txt}`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 23 分钟（`22:45`–`23:08` UTC，含干净克隆全量 7/7 `ci.sh` `19m18s`）
- **下一步**：`M-03.S1`（主 agent 新起工作者同步 `origin/main`、一次性开启正式 PR 跑三平台 CI 并 `--merge` 合入 `origin/main`）。

### c=4（处理 c=3 验收结论与派发 M-03.S1 工作者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：收到 `c=3` 独立验收者结论 `接受`（在 `1355103` 干净克隆上 `bash scripts/test-ui-native.sh --c11-only`、`bash scripts/test-web-ui.sh` `33/33`、三后端 README doctest `3/3`、四份产品文档/零私有路径/全部 `R8` 红线及串行全量 7/7 `bash scripts/ci.sh`［`19m18s`］一次全绿，0 缺陷；`R-05` 退休，`M-02` 标为 `已完成`，`milestones: 2/3`，`risks: 5/6`，`cycle: 3/5`，`current-milestone: M-03`，`progress: m03_ci_platforms_remaining(down): 5, 0 || 5, 0 || 3, 0 || 4`）。核对状态头与验收记录「下一步要达成的结果」均指向 `M-03.S1`，完全一致。按模型放置表新起工作者（`Gemini Helium (High)`）执行 `M-03.S1`（同步 `origin/main`、创建正式 PR、等待三平台 GitHub Actions CI 全绿并 `--merge` 合入 `origin/main` 且保留远端分支）。
- **对上一轮预期的逐条核对**：无（已由 `c=3` 验收者完成核对，4/4 命中）。
- **本轮写下的预期与预计投入**：沿用 `c=3` 验收者写下的 `c=4` 预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-3/verifier_c3_ci_markers.txt`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`07:10`）
- **下一步**：等待 `M-03.S1` 工作者完成三平台 CI 守候、`--merge` 合入 `origin/main` 与「工作者提案」。

### c=4（M-03.S1 PR #16 三平台 CI 全绿与 --merge 合入 main） | 工作者
- **使用的模型与强度**：Gemini Helium (High) / High
- **结论**：完成 `M-03.S1`——确认 `origin/main`（`e0a7660`）为 `HEAD`（`1355103`）祖先无需重合并，一次性开启正式 PR #16（`https://github.com/fluxionlab/basis/pull/16`），GitHub Actions run `50922068899` 三平台 CI `3/3` 全绿（`ubuntu-latest` `19m24s`、`ubuntu-24.04` API 35 `29m22s`、`macos-latest` `1h26m25s`，三端均含 `passed=33 failed=0 unknown=0` 与 `==> All basis CI gates passed.`），以 `--merge`（未传 `--delete-branch`）合入 `origin/main`（合并提交 `73563437b7272158080bad2a2efe76e458c5f2b7`），远端分支 `web-preview-locus-canvas-and-ci` 保留，`is_ancestor=0` 且 `R8` 红线全绿，已将 `M-03` 标为 `待审`。
- **对上一轮预期的逐条核对**：
  1. 正式 PR 通过 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` API 35 三平台 CI `3/3` 全绿并 `--merge` 合入 `origin/main` 且保留远端分支：**自查命中**（待 `c=4` 验收者独立复验；证据：`evidence/cycle-4/{ci_run_summary.json,pr_merged.json,post_merge_checks.txt,ci_log_markers.txt}`）。
  2. `origin/main` 干净克隆终验（`test-web-ui.sh`、Chrome CDP、`R8` 红线、全量 7/7 `ci.sh`）：交 `c=4` 独立验收者执行（`post_merge` 静态 `R8` 已自查 0 命中）。
  3. 预计投入（`M-03.S1` `75–100m`）：**命中**（实测约 `89m`，主要受 `macos-latest` `1h26m25s` 制约）。
- **本轮写下的预期与预计投入**：见 `web-preview-locus-canvas-and-ci-acceptance.md`「工作者提案」（提请 `c=4` 独立验收者在 `origin/main` `7356343` 干净克隆上完成终验并置态 `已完成`，预计 `25–30m`）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（监听期间发生一次 `gh pr checks --watch` 网络连接重置后立即切换为带重试的 `gh pr checks --json` 轮询脚本，继续在同一轮等待至三平台全部完成，完全遵守「资源等待不结束轮次」）。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-4/{pr_checks_watch.txt,pr_checks_final.txt,pr_pre_merge.json,ci_run_summary.json,pr_merged.json,post_merge_checks.txt,ci_log_markers.txt,redlines_r8_post_merge.txt}`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`（「工作者提案」）。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 89 分钟（`2026-12-21T23:09:26Z`–`2026-12-22T00:38:30Z`）
- **下一步**：交由 `c=4` 独立验收者在 `origin/main`（`7356343`）干净克隆上完成 `M-03` 终验。

### c=4（核对 M-03.S1 工作者产物与派发 c=4 终验验收者前） | 主 agent
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：核对 `M-03.S1` 工作者（`Gemini Helium (High)`，约 `89` 分钟，其中守候三平台 CI 约 `87m`）已完成 PR #16（`https://github.com/fluxionlab/basis/pull/16`，Actions run `50922068899`）三平台 CI 全绿（`ubuntu-latest` `19m24s`、`ubuntu-24.04` API 35 `29m22s`、`macos-latest` `1h26m25s`）并 `--merge` 合入 `origin/main`（`73563437b7272158080bad2a2efe76e458c5f2b7`），核实 `git merge-base --is-ancestor 1355103 origin/main` 成立且远端分支 `origin/web-preview-locus-canvas-and-ci` 完整保留，已留下完整证据（`evidence/cycle-4/*`）与「工作者提案」（提审 `M-03` 为 `待审`）。按模型放置表新起独立验收者（`Gemini Neon (High)`）在 `origin/main`（`7356343`）干净克隆上执行 `c=4` 终验。
- **对上一轮预期的逐条核对**：无（交 `c=4` 验收者独立核验）。
- **本轮写下的预期与预计投入**：沿用 `c=3` 验收者写下的 `c=4` 终验预期。
- **偏离某项做法时目的怎样仍被满足**：无偏离。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`、`docs/web-preview-locus-canvas-and-ci/evidence/cycle-4/{pr_checks_final.txt,pr_merged.json,post_merge_checks.txt}`。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟（`08:39`）
- **下一步**：等待 `c=4` 独立验收者在 `origin/main` 干净克隆上完成终验并给出最终结论。

### c=4（M-03.S1 与 origin/main 干净克隆终验） | 验收者
- **使用的模型与强度**：Gemini Neon (High) / High
- **结论**：**`已完成`**（独立核实 PR #16 已于 `2026-12-22T00:37:21Z` 以 `--merge` 合入 `origin/main`［`73563437b7272158080bad2a2efe76e458c5f2b7`］、Actions run `50922068899` 三平台 CI `3/3` 全绿且三端日志均含 `passed=33 failed=0 unknown=0` 与 `==> All basis CI gates passed.`、`1355103` 为 `origin/main` 祖先、远端分支 `web-preview-locus-canvas-and-ci` 保留；并在 `origin/main`［`7356343`］干净克隆上独立通过全部 `R8`/`C-03` 红线［292 份产品文件 `0` 私有路径、三后端 README doctest `33/33`、`check-ui-facade.py` 正向+17/17 负向、受限无 `python3`/`npm` 构建］、`bash scripts/test-ui-native.sh --c11-only`［未触发 `test-web-ui.sh`］、`bash scripts/test-web-ui.sh`［`33/33`］、真实 Headless Chrome CDP 抽检［`VERIFIER_C4_CHROME_CDP=PASS`，`0` 异常］及串行全量 7/7 `bash scripts/ci.sh`［`1154s` / `19m14s`，含 `test-external-app.sh`、`test-web-ui.sh` 与 `test-host-failures.sh` 全绿，四只读上游 `0` 脏］；`R-06` 退休，`M-03` 升为 `已完成`，`milestones: 3/3`，`risks: 6/6`，`progress` 追加 `0`，状态头置为 `已完成`）。
- **对上一轮预期的逐条核对**（核对 `c=3` 验收者写下的 `c=4` 预期）：
  1. 「正式 PR 通过 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35）三平台 GitHub Actions CI `3/3` 全绿并以 `--merge` 合入 `origin/main`，且远端分支 `web-preview-locus-canvas-and-ci` 仍保留」：**命中**（PR #16 `MERGED` `73563437b7272158080bad2a2efe76e458c5f2b7`，Actions run `50922068899` 3/3 `success`，`is-ancestor=0`，远端分支保留；证据：`evidence/cycle-4/verifier_c4_pr_remote.txt`）。
  2. 「独立验收者在最新 `origin/main` 干净克隆上复跑 `bash scripts/test-web-ui.sh`（`33/33`）、真实 Headless Chrome CDP 抽检、全部 `R8` 红线（含三后端 README doctest、`check-ui-facade.py`、受限无 `python3`/`npm` 构建与零私有路径）以及串行全量 7/7 `bash scripts/ci.sh` 全部退出码 `0`」：**命中**（全部在 `7356343` 干净克隆上退出码 `0`，`ci.sh` 耗时 `19m14s`，Chrome CDP `VERIFIER_C4_CHROME_CDP=PASS`；证据：`evidence/cycle-4/{verifier_c4_fast_redlines,verifier_c4_fast_redlines_part2,verifier_c4_c11_only,verifier_c4_test_web_ui,verifier_c4_chrome_cdp,verifier_c4_ci_full,verifier_c4_ci_markers}.txt`）。
  3. 「`m03_ci_platforms_remaining` 从 `4` 归零至 `0`，退休 `R-06`、`M-03` 升为 `已完成`、状态头置为 `已完成`（`milestones: 3/3`、`risks: 6/6`、`0` 阻塞缺陷）」：**命中**（`milestones: 3/3`、`risks: 6/6`、`status: 已完成`、`0` 阻塞缺陷）。
  4. 「预计投入：工作者 `M-03.S1` `75–100m`、`c=4` 验收 `25–30m`」：**命中**（工作者实测约 `89m`，`c=4` 独立验收实测约 `27m`，主要预期 3/3 全部命中）。
- **本轮写下的预期与预计投入**：无（任务已达终态 `已完成`，交主 agent 补充终态总结、向用户报告、提交并同步 `docs/web-preview-locus-canvas-and-ci/` 至 `origin/main` 并触发队列接力）。
- **偏离某项做法时目的怎样仍被满足**：无偏离（核验工作者在 `gh pr checks --watch` 网络重置后切换重试轮询脚本继续在同一轮等待至三平台全绿，符合「资源等待不结束轮次」目的）。
- **证据位置**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-4/{verifier_c4_pr_remote.txt,verifier_c4_fast_redlines.txt,verifier_c4_fast_redlines_part2.txt,verifier_c4_c11_only.txt,verifier_c4_test_web_ui.txt,verifier_c4_chrome_cdp.txt,verifier_c4_ci_full.txt,verifier_c4_ci_markers.txt}`、`docs/web-preview-locus-canvas-and-ci/web-preview-locus-canvas-and-ci-acceptance.md`。
- **本轮用量**：无（执行环境不向会话内暴露实时 token/费用计数）
- **活动墙钟**：约 27 分钟（`00:39`–`01:07` UTC，含 `origin/main` 干净克隆全量 7/7 `ci.sh` `19m14s`）
- **下一步**：交主 agent 执行终态总结、终态文档入库同步与队列接力。

---

## 终态总结（主 agent）

- **终止状态与原因**：**`已完成`**。全部 3 条核心目标与验收契约（`C-01..C-03`）通过，全部 3 个里程碑（`M-01..M-03`）`已完成`，全部 6 项风险（`R-01..R-06`）`已退休`，`0` 项未闭合缺陷。PR #16（`https://github.com/fluxionlab/basis/pull/16`，Actions run `50922068899`）经 GitHub Actions 三平台 CI `3/3` 全绿（`ubuntu-latest` `19m24s`、`ubuntu-24.04` API 35 `29m22s`、`macos-latest` `1h26m25s`）并 `--merge` 合入 `origin/main`（`73563437b7272158080bad2a2efe76e458c5f2b7`，保留远端分支 `origin/web-preview-locus-canvas-and-ci`）；`c=4` 独立验收者在 `origin/main` 干净克隆上复验 `bash scripts/test-web-ui.sh`（`33/33`）、`bash scripts/test-ui-native.sh --c11-only`、真实 macOS Headless Chrome CDP（`VERIFIER_C4_CHROME_CDP=PASS`）、全部 `R8`/`C-03` 红线与全量 7/7 `bash scripts/ci.sh`（`19m14s`）零警告通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（首次立项一次通过，0 次修订）。
  - 执行圈数：`cycle: 4/5`（初估 `C=5`，实际 `4` 圈收敛完成）。
  - 各里程碑最终状态：`M-01` `已完成`（`c=2`）、`M-02` `已完成`（`c=3`）、`M-03` `已完成`（`c=4`）。
- **预期核对命中情况**：共 `18` 条独立核对预期，**`16/18` 命中**（`d=0` `2/2`、`c=1` `2/4`、`c=2` `4/4`、`c=3` `4/4`、`c=4` `4/4`；仅 `c=1` 2 条未命中，系真实 Headless Chrome CDP 对抗验收提前拦截 `DEF-01..DEF-05` 所致，此后 `c=2..c=4` 全部 12/12 命中）。
- **评审账本统计**：阻塞问题 `0`、注意事项 `4`（`N-01..N-04`，全部在实现期采纳落地）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`reentries: 0`（无运行期复评或再设计）。
- **实现缺陷、验证缺口、逃逸分布与结构性修改**：
  - 实现缺陷总计 **`5`** 项（均在 `c=1` 检出并于 `c=2` `47ae483` 全部先红后绿闭合且在干净克隆与真实 Chrome CDP 复验关闭，残余 `0`），独立验证缺口 `0` 项。
  - 逃逸类别分布：**B 用例不足** `5` 项（`DEF-01`..`DEF-05`）；**A 验证体系缺陷** `0` 项；**C 其他** `0` 项。
  - 各「机制·模块」与结构性修改（提交 `47ae483`）：
    1. `生命周期未闭合·platforms/web_ui`（1 项：`DEF-01`）：`host.js` 提取幂等 `handleCanvasPointer`，在全局捕获阶段 `pointerup`/`pointercancel`、无按键 `pointermove`、`mask<0`、`Down` 重入与 `triggerCanvasBackingLost` 统一收尾 `activeCanvasPointers` 与祖先 `ScrollView` 锁。
    2. `状态模型缺维度·platforms/web_ui`（2 项：`DEF-02`、`DEF-03`）：`locus_canvas.js` 先全帧校验再触碰背板尺寸/像素，增量帧 `damageRects===0 || physDamage===0` 无论命令数均严格跳过；`host.js`/`locus_canvas.js` 以 `pendingFrame`/`frameGen` 保留帧原始 `fullRedraw` 标志并校验 `activeTextIds` 后局部重绘异步 `PNG`，同时裁剪越界 `source_rect`。
    3. `跨边界丢字段·platforms/web_ui`（2 项：`DEF-04`、`DEF-05`）：`locus_canvas.js` 为 `PushOpacityLayer` 全部 10 种 `BlendMode` 在当前变换空间加双侧 `bounds` 裁剪（空 `bounds` 安全跳过）；为 `DrawBoxShadow` 外/内阴影按 CTM/DPR 缩放 `shadowBlur` 并采用屏外投射体单遍阴影渲染消除半透明双混。
- **进度量完整序列**：`m01_canvas_checks_remaining(down): 5, 0 || m01_blocking_defects_remaining(down): 5, 0 || m02_ci_docs_checks_remaining(down): 3, 0 || m03_ci_platforms_remaining(down): 4, 0`（状态头紧凑形式：`5, 0 || 5, 0 || 3, 0 || 4, 0`）。
- **主干既有缺陷及登记**：`0` 项阻塞；记录 1 项范围外主干既有观察（`docs/mobile-architecture-overview.md` 未修改旧行含历史链接 `../scripts/check-ui-abi.py`，不属本任务引入）。
- **对编号要求的全部取舍、理由与证据位置**：无（`R1..R9` 零取舍、零降级，全部 100% 达成）。
- **各角色用量合计与实测单位成本**：
  - Token / 费用用量：执行环境不向会话内暴露实时 token/费用计数（记「无」）；外部付费验证实际支出 `$0`（硬预算上限 `$0`）。
  - **主 agent**：立项 `9m` + 8 次派发/核对登记 `~5m` + 终态收口 `~2m`，合计约 `16m`。
  - **独立评审**：`1` 次首次立项评审 `4m`；运行期复评 `0` 次（**复评次数与圈数之比：`0/4 = 0`**）。
  - **工作者**（共 `4` 步次，全部使用 `Gemini Helium (High)` 未触发升级：`c=1` `9m`、`c=2` `6m`、`c=3` `28m`、`c=4` `89m`）：
    - 纯功能/修复步（不含全量 `ci.sh` 与远端 CI，`c=1,2`）：均值 **`7.5m`/步**；
    - 含本机全量 7/7 `scripts/ci.sh` 步（`c=3`）：**`28m`**（单次 `ci.sh` `19m19s`）；
    - 含正式 PR + 三平台 CI 合入步（`c=4`）：**`89m`**（`ubuntu-latest` `19m24s`、`ubuntu-24.04` API 35 `29m22s`、`macos-latest` `1h26m25s`）。
  - **验收者**（共 `4` 圈，全部使用 `Gemini Neon (High)`：`c=1` `7m`、`c=2` `5m`、`c=3` `23m`、`c=4` `27m`）：
    - 常规功能+真实 Chrome CDP 验收圈（`c=1..c=2`）：均值 **`6.0m`/圈**；
    - 含干净克隆全量 7/7 `scripts/ci.sh` 验收圈（`c=3..c=4`）：均值 **`25.0m`/圈**（单次干净克隆 `ci.sh` `19m14s–19m18s`）。
- **人工介入次数**：`0` 次（全程无人值守一次收敛至终态）。
- **对协议的改进建议（3 项）**：
  1. **Canvas 2D / 图形渲染类任务应将「真实浏览器 GPU/Skia 像素对抗探针」列为工作者自查与验收者的必检项**（证据：`c=1` 软件 Canvas 2D 桩 30/30 全绿，但真实 Headless Chrome CDP 一次拦截了 `DEF-01..DEF-05` 5 项涉及 CTM `shadowBlur`、Porter-Duff `DstIn` 与真实外释放指针生命周期的严重缺陷，随后 `c=2` 全部闭合）。
  2. **远程 CI 守候步在遇到瞬时网络重置时应默认使用可重试 `gh pr checks --json` 轮询兜底**（证据：`c=4` `M-03.S1` 中 `gh pr checks --watch` 遇连接重置后切换重试轮询成功无缝守候 `1h26m25s` 至三平台全绿，零浪费 CI 槽位）。
  3. **长日志证据（如 `>2MB` 的原始 `ci_full.txt`）建议默认仅入库结构化摘要 `ci_markers.txt` / `ci_full_summary.txt` 以控仓体积**（证据：`evidence/cycle-3/` 与 `evidence/cycle-4/` 中完整关键门禁标记均已被 `~5–11KB` 摘要覆盖，而原始 `ci_full.txt` 单份约 `2.1MB`）。
