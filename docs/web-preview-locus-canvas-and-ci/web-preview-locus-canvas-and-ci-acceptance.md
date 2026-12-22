# 验收记录 — `web-preview-locus-canvas-and-ci`

## 未闭合缺陷

无（`0` 项未闭合阻塞缺陷）。

本圈（`c=4`）独立验收者直接核实远端 PR/CI/分支状态，并在最新 `origin/main`（合并提交 `73563437b7272158080bad2a2efe76e458c5f2b7`）的干净克隆上独立复跑全部 `M-03` 与终验契约（`C-01`/`C-02`/`C-03`、核心目标 1–3 及编号要求 `R1–R9`）：
- **PR #16、三平台 CI 与分支保留（`R9`）**：`gh pr view 16` 确认为 `MERGED`（`mergeCommit: 73563437b7272158080bad2a2efe76e458c5f2b7`，`mergedAt: 2026-12-22T00:37:21Z`，`headRefOid: 13551035f9415b16e133f2a87126a5d74472dfb4`）；Actions run `50922068899` 三平台作业 `3/3` `success`（`check (ubuntu-latest)` `19m24s`、`check (ubuntu-24.04, true)` API 35 `29m22s`、`check (macos-latest)` `1h26m25s`），直接核查三端作业日志均实证运行 `scripts/test-web-ui.sh`（`passed=33 failed=0 unknown=0 m01_canvas_checks_remaining=0 m02_ci_docs_checks_remaining=0`）并以 `==> All basis CI gates passed.` 结束；`git merge-base --is-ancestor 13551035f9415b16e133f2a87126a5d74472dfb4 origin/main` 退出码 `0`；`git ls-remote --heads origin web-preview-locus-canvas-and-ci` 确认远端分支完整保留。
- **静态与全量 `R8`/`C-03` 红线（`origin/main` `7356343` 干净克隆）**：`e0a7660..HEAD` 仅改动 14 个允许文件，`0` Phase 1 锁定文件/`scripts/test-host-failures.sh`/`src/{,app/,ui/}pkg.generated.mbti` 变动、`0` `platforms/web_ui/` `.c/.h` 文件、`src/README.mbt.md -> ../README.mbt.md` 相对软链完好、`moon fmt --check ./src README.mbt.md` 通过、三后端 `native`/`js`/`wasm-gc` `moon test ./src -v` 均 `11/11`（含 3/3 README doctest）全绿、`python3 scripts/check-ui-facade.py` 正向 + `--self-test-mutations` 17/17 负向拒检全通过、`(cd tools/basis_tool && moon check --deny-warn --target native)` 与 `node --check platforms/web_ui/*.js` 通过、受限无 `python3`/`npm` `PATH` 运行 `preview-web-ui.sh --build-only`（内置与 `--custom docs/ui-v2/custom_root_template.mbt custom_orders_root`）全通过、292 份产品源码/脚本/文档 `0` 私有绝对路径、4 份目标文档章节覆盖完好、四个只读上游 `.deps/*` `0` 脏。
- **`bash scripts/test-ui-native.sh --c11-only`（`origin/main` 干净克隆）**：退出码 `0`，实证未触发 `test-web-ui.sh`，三套黄金轨迹逐字节 `exact_match=1` 与 200 轮 Release + ASan/UBSan 全绿。
- **`bash scripts/test-web-ui.sh`（`origin/main` 干净克隆）**：退出码 `0`（`passed=33 failed=0 unknown=0 m01_canvas_checks_passed=5/5 m01_canvas_checks_remaining=0 m02_ci_docs_checks_passed=3/3 m02_ci_docs_checks_remaining=0`）。
- **真实 macOS Headless Chrome CDP 抽检（`origin/main` 干净克隆）**：实测运行 `preview-web-ui.sh --port 0` 与真 Chrome 渲染 `nav_canvas_golden_root`（双画布非零像素、真实 `PointerEvent` 拖拽像素变化且父 `ScrollView` 拖拽期 `locked=1`/释放后 `locked=0`、`#basis-canvas-backing-lost` 一键完全等哈希像素恢复、`Delete` action=4 清空末图元至 `0` 像素）、`endurance_composite_root`（`70079` 像素）、`media_forms_root`（真实 PNG `DrawImageCanvas` `42778` 像素）、`dispose() clean=1`（全部资源计数归零），`0` 控制台/页面异常（`VERIFIER_C4_CHROME_CDP=PASS`）。
- **串行全量 7/7 `bash scripts/ci.sh`（`origin/main` 干净克隆）**：退出码 `0`（`1154s` / `19m14s`），日志实证运行 `scripts/test-external-app.sh`、`scripts/test-web-ui.sh`（`33/33`）与 `scripts/test-host-failures.sh` 全部嵌套故障注入，以 `==> All basis CI gates passed.` 结束，结束时清洁克隆与四个 `.deps/*` 均 `0` 脏（`VERIFIER_C4_CI_FULL=PASS`）。
- **证据**：`docs/web-preview-locus-canvas-and-ci/evidence/cycle-4/{verifier_c4_pr_remote.txt,verifier_c4_fast_redlines.txt,verifier_c4_fast_redlines_part2.txt,verifier_c4_c11_only.txt,verifier_c4_test_web_ui.txt,verifier_c4_chrome_cdp.txt,verifier_c4_ci_full.txt,verifier_c4_ci_markers.txt}`。

- **`R-06` 已退休（`risks: 6/6`）**，**`M-03` 升为 `已完成`（`milestones: 3/3`）**，最终核验全部通过，状态头置为 **`已完成`**，本圈结论 **`已完成`**。

## 根因与范围

- **终验复查结论**：全部 3 条核心目标、9 条编号要求（`R1–R9`）、3 份验收契约（`C-01`、`C-02`、`C-03`）、6 项风险（`R-01..R-06`）与 3 个里程碑（`M-01..M-03`）均在 `origin/main`（`73563437b7272158080bad2a2efe76e458c5f2b7`）干净克隆上 100% 独立复验通过，无未闭合实现缺陷或验证缺口。
- **全任务缺陷汇总**：仅在 `M-01` `c=1` 真实 Headless Chrome CDP 验收中检出 `DEF-01..DEF-05`（5 项阻塞缺陷），已于 `c=2`（`47ae483`）全部先红后绿关闭并纳入 `scripts/test-web-ui.sh` 永久回归；`M-02`（`c=3`）与 `M-03`（`c=4`）均一次通过、`0` 新缺陷。
- **全任务估算核对**：总计实际用时 `4` 圈（`M-01`: `2` 圈、`M-02`: `1` 圈、`M-03`: `1` 圈），落在立项保守估算 `C = 5` 内，`0` 次再入，`0` 次复评，付费验证花费 `$0`（硬预算 `$0`）。

## 下一步要达成的结果

- **无后续实现步**：全部里程碑（`3/3`）已 `已完成`，全部风险（`6/6`）已 `已退休`，状态头已置为 `已完成`。
- **交回主 agent**：按「运行记录」补充终态总结并向用户报告；随后按队列终态接力条款提交 `docs/web-preview-locus-canvas-and-ci/` 终态文档、将其合入并推送 `origin/main`（`git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`），最后启动队列接力会话。

## 门禁

- **当前应红**：无（全部门禁已绿）。
- **完成应绿（已全部在 `origin/main` `7356343` 干净克隆独立复验通过）**：
  - `gh pr view 16 --json state,mergeCommit`（`MERGED`, `73563437b7272158080bad2a2efe76e458c5f2b7`）
  - `gh pr checks web-preview-locus-canvas-and-ci` / Actions run `50922068899`（`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest` `3/3` 全绿）
  - `git merge-base --is-ancestor 13551035f9415b16e133f2a87126a5d74472dfb4 origin/main`（退出码 `0`）
  - `git ls-remote --heads origin web-preview-locus-canvas-and-ci`（远端分支保留）
  - `origin/main` 干净克隆：`bash scripts/test-ui-native.sh --c11-only`、`bash scripts/test-web-ui.sh`（`33/33`）、真实 Headless Chrome CDP 抽检（`VERIFIER_C4_CHROME_CDP=PASS`）、全部 `R8`/`C-03` 红线与串行全量 7/7 `bash scripts/ci.sh`（`19m14s`，`==> All basis CI gates passed.`）
- **不得退化（已复核零违背）**：Phase 1 锁定文件（含 `scripts/test-host-failures.sh`）零改动、`src/{,app/,ui/}pkg.generated.mbti` 零漂移、`platforms/web_ui/` 零 `.c/.h`、三后端 README doctest 3/3 全绿、受限无 `python3`/`npm` 预览构建通过、四个 `.deps/*` 零污染、292 份产品文件零私有绝对路径。

## 工作者提案

（任务已终态 `已完成`，无待处理提案。）
