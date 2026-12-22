# 验收记录：ios-sim-hot-reload

## 未闭合缺陷

无（全部里程碑 `M-01`–`M-05` 均为 `已完成`，全部风险 `R-01`–`R-06` 均为 `已退休`，历史唯一阻塞缺陷 `D-C5-01` 已于提交 `796d4e4` 闭合；第 7 圈独立最终核验在 `origin/main` 合并提交 `bb2c229efc8ffff47ea854516905efb4ee42c025` 的干净克隆上全部通过，任务状态已置为 `已完成`）。

## 根因与范围

- **第 7 圈独立最终核验结论（PR #17 远端状态 + `origin/main` `bb2c229efc8ffff47ea854516905efb4ee42c025` 干净克隆 `/tmp/basis-verify-c7.iHlDtc` 实测）**：
  - **PR #17、三平台 GitHub Actions CI 与远端分支独立核验**：
    - `gh pr view ios-sim-hot-reload`：`number=17`、`state="MERGED"`、`baseRefName="main"`、`headRefName="ios-sim-hot-reload"`、`mergeCommit="bb2c229efc8ffff47ea854516905efb4ee42c025"`、`mergedAt="2026-12-22T08:29:13Z"`；
    - `git rev-list --parents -n 1 origin/main` 核实双亲为 `e4dcc5ba57699809ed7b5cef5d067562250e164d` 与 `796d4e436759d99c9ff2d0690ca9b28ecc0f7d73`（`HEAD_IN_ORIGIN_MAIN=1`）；
    - `git ls-remote --heads origin ios-sim-hot-reload` 确认工作分支未删除，保留指向 `796d4e436759d99c9ff2d0690ca9b28ecc0f7d73`；
    - `gh pr checks ios-sim-hot-reload` 与 `gh run view 50998266055`（`headSha=796d4e436759d99c9ff2d0690ca9b28ecc0f7d73`）独立核验三平台 3/3 全绿（0 failing / 0 cancelled / 0 skipped）：
      - `check (ubuntu-latest)`（`18m56s`，`Run CI gates` success）；
      - `check (ubuntu-24.04, true)`（`24m53s`，`Run Android gates on API 35` success）；
      - `check (macos-latest)`（`1h13m14s`，`Run CI gates` success，独立抽检远端日志确认 `UI facade qualification passed`、`iOS UI host verification passed: sdks=2 moonbit_init=1 tests=42 golden_reconciled=3`、`NEGATIVE_SELF_CHECK_OK rejected=12`、`EXTERNAL_TMP_ROOT_OK`、`CUSTOM_MODE_OK caller_untouched=1`、`DEFAULT_MODE_OK`、`M01_PASS`/`M02_PASS`/`M03_PASS`、`REPO_BUILD_UNPOLLUTED_OK`、`WORKTREE_UNPOLLUTED_OK`、`All basis CI gates passed` 全部真实执行并绿灯通过）；
    - 注：合并触发的 `main` push CI run `51011026585`（`bb2c229`）中 `check (ubuntu-latest)` 已完成且 `success`，其余两平台正在运行中。
  - **红线、隐私路径、工具链与 `iphoneos` 符号隔离核验（基于 `origin/main` `bb2c229`）**：
    - `git diff --name-only e4dcc5b..origin/main` 零触碰 Phase 1 锁定路径与 `src/`（`locked_hits_count=0`），零泄漏任务流程文档或证据（`process_doc_hits=0`）；
    - 同步文档与预览/门禁脚本 `grep '/Users/'` 为 `0`（`priv_hits_count=0`）；
    - `tools/basis_tool` `moon check --target native --deny-warn` 与 `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 语法校验零警告通过（`BASIS_TOOL_OK=1`）；
    - `iphoneos` SDK 严格 `-Wall -Wextra -Werror -Wswitch-enum` 编译 5 个 ObjC 源文件（`BasisUIBackend.m`、`BasisUIDevReplay.m`、`BasisUIDevHUD.m`、`BasisUIHost.m`、`BasisUIViews.m`）均 `dl_syms=0 dev_syms=0`（`IPHONEOS_ISOLATION_OK=1`）。
  - **`origin/main` 干净克隆全量统一门禁实测**：
    - `BASIS_IOS=required bash scripts/ci.sh` 在 `origin/main`（`bb2c229`）干净克隆上全量 7/7 阶段以退出码 `0` 通过（耗时 `1269s`），运行前后工作树零变化：`GIT_STATUS_BEFORE=<clean>`、`GIT_STATUS_AFTER=<clean>`、`FOUND_STRAY_DASH_C=0`、`CI_WORKTREE_CLEAN_OK=1`；
    - 关键门禁计数：`UI facade qualification passed: mutations_rejected=17 ui_values=18 ui_types=39 ui_methods=436 builders=11 blueprints=7 leaked=0 ignore_hits=0 unknown=0`、`iOS UI host verification passed: sdks=2 moonbit_init=1 tests=42 golden_reconciled=3 failed=0 unknown=0`、`NEGATIVE_SELF_CHECK_OK rejected=12`、`EXTERNAL_TMP_ROOT_OK`、`CUSTOM_MODE_OK caller_untouched=1`、`DEFAULT_MODE_OK pid=96052 views=15 hud_reload_preserve=1`、`M01_PASS pid=88987 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=1644 max_ms=1658`、`M02_PASS pid=97154 replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS pid=99792 views=10 font_size=20->30`、`REPO_BUILD_UNPOLLUTED_OK`、`WORKTREE_UNPOLLUTED_OK`、`host_failures_rejected=311`、`==> All basis CI gates passed.`；
    - 四个只读上游 `.deps/{delta,layout,locus,headless}` 均固定在 Wave 1 权威提交且 `dirty=0`（`FINAL_CLEAN_CLONE_VERIFICATION_OK=1`）。
- **进度量实测**：`m05_ci_platforms_green = 4/4`（1. `ubuntu-latest` 全绿、2. `macos-latest` 全绿、3. `ubuntu-24.04` Android API 35 全绿、4. PR #17 正式合入 `main` 且分支保留 + `origin/main` 干净克隆最终核验通过）；全部里程碑 `5/5` 已完成，全部风险 `6/6` 已退休。
- **证据位置**：`docs/ios-sim-hot-reload/evidence/cycle-7/verifier-clean-clone.txt`。

## 下一步要达成的结果

- **终态交接**：全部核心目标（1–3）、验收契约（`C-01`–`C-03`）、编号要求（1–7）、风险（`R-01`–`R-06`）与里程碑（`M-01`–`M-05`）均已完成并通过 `origin/main`（`bb2c229efc8ffff47ea854516905efb4ee42c025`）干净克隆最终核验，状态头已置为 `status: 已完成`。
- **主 agent 收尾动作**（按任务特定说明与「运行记录」规则）：
  1. 在 `docs/ios-sim-hot-reload/retro.md` 补充终止总结（核对全部终态事实、成本统计与协议建议）；
  2. 将 `docs/ios-sim-hot-reload/` 终态记录提交并同步至 `origin/main`（`git add -A docs/ios-sim-hot-reload && (git diff --cached --quiet || git commit -m "docs(ios-sim-hot-reload): record terminal status") && git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`）；
  3. 在主仓库根 `/Users/draco/Work/fluxionlab/basis/main` 执行一次 `git pull --ff-only origin main`，并向用户报告最终交付成果。

## 门禁

- **当前应红**：无（全部验收与门禁已绿灯收口）。
- **完成应绿（全部已验证通过）**：
  - `gh pr checks ios-sim-hot-reload`（PR #17，run `50998266055`：`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台全绿）
  - `gh pr view ios-sim-hot-reload --json state,mergeCommit`（`state == "MERGED"`，`mergeCommit == bb2c229efc8ffff47ea854516905efb4ee42c025`，`origin/ios-sim-hot-reload` 分支保留）
  - `origin/main`（`bb2c229`）干净克隆 `BASIS_IOS=required bash scripts/ci.sh`（7/7 阶段零警告通过，`1269s`，运行前后 `git status --porcelain -uall` 均为空）
- **不得退化（全部在 `origin/main` 干净克隆上确认通过）**：
  - `scripts/test-ios-preview.sh`（12 项负向判别自检、仓外 `tmp_root`、默认/自定义/仓外只读三模式、M-01 10 轮中位 `1644ms`/M-02/M-03 全绿、工作树与 `_build/native/` 零污染）
  - `scripts/test-ios-ui.sh`（双 SDK、`_moonbit_init == 1`、`iphoneos` 零 `dl*`/开发态符号、42/42 XCTest、3 套黄金 `exact_match=1`、200 轮长稳）
  - `scripts/test-external-app.sh`、`scripts/test-ui-native.sh --c11-only`、`scripts/test-host-failures.sh`（`311` 项负向全拒）
  - `python3 scripts/check-ui-facade.py`（正向 + 17 项负向变异全拒）
  - Phase 1 锁定路径与 `src/` 零触碰、文档与脚本零 `/Users/` 路径、`.deps/*` 零污染

## 工作者提案

（任务已达终态 `已完成`，无后续工作者步。）
