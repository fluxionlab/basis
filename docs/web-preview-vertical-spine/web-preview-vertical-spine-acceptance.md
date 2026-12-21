# 验收记录：`web-preview-vertical-spine`

## 未闭合缺陷

无未闭合缺陷。

- 全部 4 个里程碑（`M-01`、`M-02`、`M-03`、`M-04`）均已通过独立干净克隆验收标为 `已完成`（`milestones: 4/4`），全部 5 项风险（`R-01..R-05`）均已标为 `已退休`（`risks: 5/5`）。
- 最终 `c=8` 验收者在 `origin/main`（合入提交 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff`，来自 PR #14 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`）独立干净克隆上复验全部核心目标（核心目标 1、2、3）、契约（`C-01`、`C-02`、`C-03`）、编号要求（`R1..R11`，零取舍）及三平台 GitHub Actions CI 全绿通过，状态头已置为 `status: 已完成`。

## 根因与范围

- **`c=8` 对 `M-04` 及全任务的独立终验摘要（`origin/main = 45f90a2935af0f9fd4b303dec4b89f731e5ecaff`）**：
  - **PR #14、三平台 GitHub Actions CI 与远端分支保留核验**（`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_pr_and_redlines.txt`）：
    - 独立运行 `gh pr view 14`、`gh pr checks 14` 与 `gh run view 50833145383` 核实 PR #14（`https://github.com/fluxionlab/basis/pull/14`）为正式 PR（`isDraft=false`），`headRefOid=7a2a7534d2fc4f92bed5107faefbaa12a2649767` 经三平台全绿后于 `2026-12-21T16:52:32Z` 以 `--merge` 合入 `main`（`mergeCommit=45f90a2935af0f9fd4b303dec4b89f731e5ecaff`，双父提交为 `98172d0474629ccf89f4ff294a15667b1d06e440` 与 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`，`git diff --stat 7a2a753..origin/main` 为空）：
      - `check (ubuntu-latest)`：`SUCCESS`（`18m2s`，`Run CI gates` `success`）
      - `check (ubuntu-24.04, true)`（Android API 35 模拟器）：`SUCCESS`（`34m49s`，`Run Android gates on API 35` `success`）
      - `check (macos-latest)`：`SUCCESS`（`1h28m59s`，`Run CI gates` `success`）
    - 独立验证 `git fetch origin && git merge-base --is-ancestor web-preview-vertical-spine origin/main` 退出 `0`；`git ls-remote --heads origin web-preview-vertical-spine` 仍返回 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`（远端分支未删除，保留供队列调度者收尾）。
    - 独立核验 `R11` 红线（`98172d0..origin/main` 仅 13 个预期产品文件）：Phase 1 锁定路径 `LOCKED_HITS_COUNT=0`、3 份公开 `.mbti` `MBTI_HITS_COUNT=0`、`docs/web-preview-vertical-spine/` 未被跟踪 `TRACKED_DOCS_COUNT=0`、`platforms/web_ui/` 零 `.c`/`.h` `WEB_CH_COUNT=0`、全部 PR 文件零本机私有绝对路径 `PRIV_HITS_COUNT=0`。
  - **`origin/main`（`45f90a2`）独立干净克隆全量快速门禁与 `C-01`/`C-02` 复验**（`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_origin_main_fast_gates.txt`）：
    - 在独立临时干净克隆（`/tmp/basis-c8-verify.t9mqwF`，核验完毕已清理）检出 `45f90a2935af0f9fd4b303dec4b89f731e5ecaff` 并接入四个只读上游：
      - `bash scripts/test-web-ui.sh` 退出 `0`：`passed=13 failed=0 unknown=0 m01_checks_passed=7/7 m01_checks_remaining=0 m02_capabilities_passed=4/4 m02_capabilities_remaining=0 m03_gates_passed=2/2 m03_web_gates_remaining=0`（覆盖内置 7 根、`--custom`、`chmod -R a-w` 仓外多包工程、`serve-web --port 0 --watch` HTTP/SSE 热重载与错误恢复、`/__assets/` 403/404 拦截、受限无 `python3`/`npm` `PATH`、14/14 `ViewKind` 结构性人口零未知核对、复杂排版、异步图片与 `SRC_IN`、50k 虚拟列表零回声、输入框版本/IME/失焦、三大导航弹层两级隔离及 `dispose()` 严格归零）。
      - `python3 scripts/check-ui-facade.py` 与 `--self-test-mutations` 退出 `0`（`mutations_rejected=17 ... leaked=0 ignore_hits=0 unknown=0`）。
      - `tools/basis_tool` `moon fmt --check && moon check --deny-warn --target native` 退出 `0`；`clang -std=c11 -Wall -Wextra -Werror -fsyntax-only tools/basis_tool/src/web_server_stub.c` 退出 `0`。
      - 独立受限无 `python3`/无 `npm` `PATH` 运行 `bash scripts/preview-web-ui.sh --build-only` 退出 `0`。
  - **`origin/main`（`45f90a2`）独立干净克隆串行全量 7/7 `bash scripts/ci.sh` 复验（`C-03`）**（`docs/web-preview-vertical-spine/evidence/cycle-8/c8_acceptor_origin_main_ci_7_of_7_summary.txt`）：
    - 在同一干净克隆（清空 `_build` 后）串行运行全量 7/7 `bash scripts/ci.sh`：耗时 `1154s`（`19m14s`），`ci_rc=0`，`==> All basis CI gates passed.`，含 `moon fmt --check`、`.mbti` 零漂移与 17/17 门面负向变异、`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 与单测、C11 & iOS Simulator XCTest 三套黄金轨迹 `exact_match=1` + ASan/UBSan + 200 轮长稳、仓外多包应用 C11 + standalone iOS `.app`、锁定 `scripts/test-host-failures.sh` 嵌套 `_build/negative.*` 全量故障注入，以及末尾四个只读上游 `.deps/{delta,layout,locus,headless}` 全部 `dirty=0`。

## 下一步要达成的结果

- **任务已达成终态（`status: 已完成`）**：无后续实现步。
- 交由主 agent 按任务文件「运行记录」与「队列接力条款」完成终态总结、向用户报告、将 `docs/web-preview-vertical-spine/` 终态记录提交落盘并按规程同步至 `main` 后执行队列接力。

## 门禁

- **已完成并全绿（`origin/main = 45f90a2935af0f9fd4b303dec4b89f731e5ecaff`）**：
  - `gh pr checks 14`（`check (ubuntu-latest)`、`check (ubuntu-24.04, true)` Android API 35、`check (macos-latest)` 3/3 `SUCCESS`）
  - `git fetch origin && git merge-base --is-ancestor web-preview-vertical-spine origin/main`（退出 `0`）
  - `git ls-remote --heads origin web-preview-vertical-spine`（保留 `7a2a7534d2fc4f92bed5107faefbaa12a2649767`）
  - 干净克隆 `bash scripts/test-web-ui.sh`（`passed=13 failed=0 unknown=0`，覆盖 `C-01` & `C-02`）
  - 干净克隆串行全量 7/7 `bash scripts/ci.sh`（`ci_rc=0`，`1154s`，`==> All basis CI gates passed.`，覆盖 `C-03`）
  - `R11` 全部红线（Phase 1 锁定文件与 3 份 `.mbti` 零改动、`platforms/web_ui/` 零 `.c`/`.h`、零私有绝对路径、4 个 `.deps/*` 零污染）

## 工作者提案

（任务已终验通过并置为 `已完成`，无待处理工作者提案。）
