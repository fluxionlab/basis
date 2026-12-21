# 验收记录 — `web-preview-devtools-and-replay`

## 未闭合缺陷

无。`c=6` 独立验收已在最后代码提交 `50edb68` 的干净克隆与真实 Headless Chrome CDP 中确认 **`DEF-M03-04` 已闭合**，且 `M-03` 全部自动化门禁（`scripts/test-web-ui.sh` 25/25、`check-ui-facade.py --self-test-mutations` 17/17、`tools/basis_tool` `--deny-warn`、全部 R8 红线、真实 Chrome CDP `TEST0..TEST5` 含 `TEST4D` 以及完整串行 7/7 `bash scripts/ci.sh`［`18m56s`］）均零警告通过；`M-03` 已标为 `已完成`（`milestones: 3/4`），风险 `R-05` 已退休（`risks: 5/5`），现进入最终里程碑 `M-04`（同步最新 `origin/main`、创建正式 PR、守候三平台 CI 全绿并 `--merge` 合入 `main`）。

### 已关闭历史里程碑缺陷摘要（供跨里程碑检索）
- **`DEF-M03-04`（已关闭，`50edb68`）**：`host.js` 将全部 4 处 `bridge.flush()` 出口收口至单一内部包装 `invokeBridgeFlush(targetInst)`，当 `bridge.flush` 以 `ops.is_empty()`（`acceptedFrames === framesBefore`）成功返回时补发一次 `onFrameCommitted({ opCount: 0, ... })`；干净克隆 `test-web-ui.sh` 25/25 与真实 Chrome CDP `TEST4D_NOOP_FLUSH`、`TEST4AB_SCROLL_ISOLATION`、`TEST0_IDLE` 确认 Light<->Dark 双向、非受控 `TextField` 输入、固定尺寸 Rotate 均精确 `refDelta=1`，有下行 op 帧提交精确 `refDelta=1` 零双刷，关闭态 `refreshCount` 零增量（`docs/web-preview-devtools-and-replay/evidence/cycle-6/accept-c6.txt`）。
- **`DEF-M03-01` / `DEF-M03-02` / `DEF-M03-03`（已关闭，`73f6013`）**：`ScrollView` 实时裁剪、Sheet/Modal 两级隔离自动刷新与关闭零开销；`compositeLayerChain` 嵌套 `opacity` 离屏组合成（检出 `3.98:1` 且零误报）；Audit 列表点击切回 Inspect 详情面板。

## 根因与范围

- **当前未闭合缺陷数**：`0`。
- **`DEF-M03-04` 闭环复验范围**（`50edb68` 干净克隆）：
  - 代码审查确认 `platforms/web_ui/*.js` 全部 4 处 `bridge.flush(...)` 出口均已 100% 收口至 `host.js:invokeBridgeFlush`；
  - 核对工作者 `evidence/cycle-6/{red-before-fix,green-after-fix}.txt` 确认修复前 4/4 目标断言失败（`1 !== 2`）、修复后 5/5 全通；
  - 干净克隆 `bash scripts/test-web-ui.sh` 实测 `25/25` 通过（`32s`，`m03_inspector_gates_remaining=0, failed=0, unknown=0`）；
  - 真实 Headless Chrome CDP 实测 `TEST0_IDLE`、`TEST1_INSPECT`、`TEST23_AUDIT_OPACITY_TAB`、`TEST4AB_SCROLL_ISOLATION`、`TEST5_HMR_DISPOSE`、`TEST4D_NOOP_FLUSH` 全通，0 运行期异常，0 泄漏；
  - 干净克隆全量 7/7 `bash scripts/ci.sh` 零警告通过（`1136s` / `18m56s`，`native 214/214`, `js 211/211`, `wasm-gc 211/211`, `ui_native` + ASan/UBSan + Android JNI + iOS Simulator `BasisUIHostTests` + 外部多包独立 `.app` 冒烟 + 失败传播全部通过）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-04` / `M-04.S1`（同步最新 `origin/main`、创建正式 PR、守候 GitHub Actions 三平台 CI 全绿并 `--merge` 合入 `origin/main`）。
- **要成立的不变量**：
  1. **分支同步与零冲突终检**：在 `/Users/draco/Work/fluxionlab/basis/web-preview-devtools-and-replay`（分支 `web-preview-devtools-and-replay`）先执行 `git fetch origin && git merge --no-edit origin/main`（**严禁 rebase**），确认无冲突且保持全部 R8 红线（Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、零私有 `/Users/` 路径、4 个 `.deps/*` 零污染）；若合入 `origin/main` 引入了任何新提交，先在本机确认 `bash scripts/test-web-ui.sh`（25/25）与 `python3 scripts/check-ui-facade.py --self-test-mutations` 及必要终检通过（若 `origin/main` 与当前分支已包含全部提交且无代码冲突，无需重复耗时 19.5 分钟重跑本机 iOS `ci.sh`，直接交三平台 CI 验证；若有新增合并提交触及代码则须按任务条款跑通本机 `bash scripts/ci.sh`）。
  2. **推送、正式 PR 与三平台 GitHub Actions CI 全绿**：
     - 将含本步变更与 `docs/web-preview-devtools-and-replay/` 验收记录在内的分支提交并 `git push -u origin web-preview-devtools-and-replay`；
     - 创建正式 PR（`gh pr create --base main --head web-preview-devtools-and-replay --fill`；若已存在 draft PR 则 `gh pr ready web-preview-devtools-and-replay`）；
     - 严格按任务条款先轮询确认检查已注册：`until [ "$(gh pr checks web-preview-devtools-and-replay --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`（严禁直接 `until gh pr checks`）；
     - 执行 `gh pr checks web-preview-devtools-and-replay --watch`，在当前会话内耐心等待全部三平台作业（`ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器）全部绿灯通过（遵循「资源等待不结束轮次」纪律，不得因 CI 排队/运行时间长而提前结束；若任一平台失败，分析真实日志并按规则修复或上报阻塞）。
  3. **合并入 `main` 且保留远端分支**：
     - 三平台 CI 全绿后执行 `gh pr merge web-preview-devtools-and-replay --merge`（**严禁传 `--delete-branch`**）；
     - 核验 `git fetch origin && git merge-base --is-ancestor HEAD origin/main`（或合入提交已落于 `origin/main`）且 `origin/web-preview-devtools-and-replay` 远端分支仍存在。
- **输入范围**：分支同步、PR 创建与三平台 CI 守候合并（除非三平台 CI 暴露真实跨平台缺陷需要修复，否则不改产品代码）；任务文档/证据放 `docs/web-preview-devtools-and-replay/evidence/cycle-7/`。
- **判定标准与完成条件**：
  - `origin/main` 已包含本任务全部功能与修复提交（PR `MERGED` 状态，留存 PR URL、`gh pr checks` 全绿输出与合并提交 SHA 于 `evidence/cycle-7/`）。
  - 远端分支 `origin/web-preview-devtools-and-replay` 未被删除。
  - 留有检查点提交与「工作者提案」，将 `M-04` 标为 `待审`（交 `c=7` 验收者在 `origin/main` 干净克隆上完成终验）。
- **下一圈（`c=7`）预期与预计投入**：
  1. 工作者完成 `M-04.S1`：同步 `origin/main`、创建正式 PR、等待 GitHub Actions `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台 CI 全绿并 `--merge` 合入 `origin/main`（保留远端分支），留存证据并将 `M-04` 标为 `待审`。
  2. `c=7` 验收者在 `origin/main` 的干净克隆上核验 `git merge-base`、三平台 CI 状态、R8 红线、`bash scripts/test-web-ui.sh`（25/25）、真实 Headless Chrome CDP 抽检及全量 7/7 `bash scripts/ci.sh` 全通，将 `M-04` 标为 `已完成`、状态头置为 `已完成`。
  3. 预计投入：1 次工作者会话（含三平台 CI 守候，预计 `60–115` 分钟活动墙钟［主要受 `macos-latest` 约 `89` 分钟制约］）+ 1 次验收者会话（`Gemini Neon (High)`，约 `22–28` 分钟活动墙钟［含 `origin/main` 干净克隆全量 `ci.sh` ~19 分钟］）。

## 门禁

- **当前应红**：无产品缺陷应红；`M-04` 待满足条件为 `origin/main` 尚未包含本分支 PR 合入提交且三平台 GitHub Actions CI 尚未运行（`m04_ci_platforms_remaining=4`）。
- **完成应绿（`M-04` 提审及终验时）**：
  - GitHub Actions PR checks：`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`（Android API 35 模拟器）全绿；
  - PR 状态为 `MERGED`、`origin/main` 包含本任务提交且远端分支 `web-preview-devtools-and-replay` 保留；
  - `origin/main` 干净克隆上 `bash scripts/test-web-ui.sh`（25/25）与全量 7/7 `bash scripts/ci.sh` 零警告通过。
- **不得退化**：
  - Q-01 13/13 + M-01 5/5 + M-02 4/4 + M-03 3/3 全部 25/25 断言；
  - `python3 scripts/check-ui-facade.py --self-test-mutations`（17/17）；
  - `tools/basis_tool` `--deny-warn`、Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、预览链路零 `python3`/零 `npm`、4 个 `.deps/*` 零污染、零私有绝对路径、`dispose()` 严格洁净。

---

## 工作者提案

- **本步做了什么**：
  1. **分支同步与零冲突/红线终检**：执行 `git fetch origin && git merge --no-edit origin/main`（返回 `Already up to date.`，`origin/main` 领先提交数为 `0`，零冲突、无产品代码修改）；复核 R8 全部红线（Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、产品文件零 `/Users/` 私有路径、4 个 `.deps/*` 零污染）、`python3 scripts/check-ui-facade.py --self-test-mutations`（17/17 负向拒检通过）、`tools/basis_tool` `--deny-warn` 与 `bash scripts/test-web-ui.sh`（25/25 通过，`28s`），证据留存于 `docs/web-preview-devtools-and-replay/evidence/cycle-7/{pre-pr-checks,test-web-ui}.txt`。
  2. **推送并创建正式 PR**：提交 `c=6` 验收记录与 `M-04.S1` 预检证据（检查点提交 `55c9d3e38e3b31186043ae789f4c025a31c7b9b3`），推送 `origin/web-preview-devtools-and-replay`，通过 `gh pr create --base main --head web-preview-devtools-and-replay --fill` 创建正式 PR #15（`https://github.com/fluxionlab/basis/pull/15`）。
  3. **守候三平台 GitHub Actions CI 全绿**：按规范先轮询确认检查已注册，再运行 `gh pr checks web-preview-devtools-and-replay --watch --interval 30` 全程守候三平台 CI 全部绿灯通过（总耗时 `1h14m46s`，证据见 `docs/web-preview-devtools-and-replay/evidence/cycle-7/pr-checks.txt`）：
     - `check (ubuntu-latest)`：`pass`（`16m24s`，`https://github.com/fluxionlab/basis/actions/runs/50883255510/job/157060115674`）
     - `check (ubuntu-24.04, true)`（Android API 35 模拟器）：`pass`（`34m47s`，`https://github.com/fluxionlab/basis/actions/runs/50883255510/job/157060115567`）
     - `check (macos-latest)`（iOS 模拟器）：`pass`（`1h9m17s`，`https://github.com/fluxionlab/basis/actions/runs/50883255510/job/157060115119`）
  4. **`--merge` 合入 `origin/main` 且保留远端分支**：执行 `gh pr merge web-preview-devtools-and-replay --merge`（未传 `--delete-branch`），于 `2026-12-21T20:57:10Z` 合入 `origin/main`（合并提交 SHA：`89e1fd65f4871705c04a237aabc9d9adad30acd1`，PR #15 状态 `MERGED`）；`git fetch origin && git merge-base --is-ancestor 55c9d3e38e3b31186043ae789f4c025a31c7b9b3 origin/main` 返回 `0`（`IS_ANCESTOR=YES`），且 `git ls-remote --heads origin web-preview-devtools-and-replay` 确认远端分支仍存在（证据见 `docs/web-preview-devtools-and-replay/evidence/cycle-7/pr-merge.txt`）。
  5. 已在设计文档中将 `M-04` 标为 `待审`。
- **实际投入**：1 次工作者会话（`Gemini Neon (High)`），活动墙钟约 `77` 分钟（其中等待 GitHub Actions 三平台 CI `74m46s`，本地同步/检查/建 PR/合并约 `2.5m`）。
- **对照预期的完成情况**：全部 3 条不变量（分支同步与 R8 红线终检、推送建 PR 与三平台 GitHub Actions CI 全绿、`--merge` 合入 `origin/main` 且保留远端分支）及本步全部完成条件均已达成并留存原始命令输出证据。
- **进度量的本步值及来源**：`m04_ci_platforms_remaining` = `1`（由工作者侧完成的 3/3 平台 CI 作业 `ubuntu-latest`、`ubuntu-24.04`、`macos-latest` 与 PR #15 `--merge` 合入均已通过，仅余 `c=7` 验收者在 `origin/main` 干净克隆终验后归零；证据来源：`evidence/cycle-7/{pr-checks,pr-merge}.txt`）。
- **下一步提案及理由**：交 `c=7` 独立验收者在 `origin/main`（`89e1fd65f4871705c04a237aabc9d9adad30acd1`）的干净克隆上独立核验 `git merge-base`、三平台 CI 状态、远端分支保留、R8 红线、`bash scripts/test-web-ui.sh`（25/25）、真实 Chrome CDP 抽检及全量 7/7 `bash scripts/ci.sh`，通过后将 `M-04` 标为 `已完成`、状态头置为 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
