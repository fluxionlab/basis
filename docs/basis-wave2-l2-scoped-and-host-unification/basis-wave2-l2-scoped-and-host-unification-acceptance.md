# 验收记录：`basis-wave2-l2-scoped-and-host-unification`

## 未闭合缺陷

无（全部 4 个里程碑 `M-01..M-04` 已通过干净克隆独立复验并标为 `已完成`，全部 6 项风险 `R-01..R-06` 已标为 `已退休`，`origin/main` 合并提交 `f05fc88304d773c7cda96352c27c0b0ba3ef20c8` 终验零阻塞缺陷，0 条未闭合实现缺陷与验证缺口）。

## 根因与范围

无（本圈无实现缺陷与验证缺口；工作者在 `M-04-S1` 真实 GitHub Actions 环境发现并先红后绿修复的 `scripts/ensure-deps.sh` 真实目录 `ln -sfn` 嵌套污染问题 `ed1210ab55bb43f68dc72fdfc5b6107e4ce3de86` 已通过 5 组独立对抗探针与三平台远端 CI + `origin/main` 干净克隆全量复验确认彻底闭合）。

## 下一步要达成的结果

- **所属里程碑与步**：无（全部里程碑 `M-01..M-04` 已完成，全部风险 `R-01..R-06` 已退休，状态头已置为 `status: 已完成`）。
- **终验闭环摘要（`c4`）**：
  1. **核心目标 1（契约 `K-01`）与红线 `R-12`**：在 `origin/main`（`f05fc88304d773c7cda96352c27c0b0ba3ef20c8`）干净克隆上独立执行 `bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全量 7/7 门禁零警告通过（`VERIFIER_CI_RC=0`，耗时 `1174s` / 19m34s，native `204/204`、js `201/201`、wasm-gc `201/201`、`check-ui-facade.py` `mutations_rejected=17 leaked=0 unknown=0`、三套黄金 `spine_v1` `69407B` / `list_editor_v1` `422892B` / `nav_canvas_v1` `540703B` 均 `exact_match=1`、200 轮 Release `net_delta=655360 rss_stable=1 clean=1` 与 ASan+UBSan `rss_stable=1 asan=1 clean=1`、iOS XCTest `31/31`、外部多包 `BASIS_UI_IOS_SMOKE_OK`、零改动 `test-host-failures.sh` 通过）；`0183e5d27b51383d92f5aa0834bdc21bef40591c..origin/main` 共 38 个变更文件，`LOCKED_PATH_HITS=0`、`TASK_DOC_HITS=0`、四只读上游 `.deps/{delta,layout,locus,headless}` 精确命中目标 SHA 且 `dirty=0`（证据：`evidence/cycle-4/verifier-ci.txt`、`evidence/cycle-4/verifier-adversarial.txt`）。
  2. **核心目标 2（契约 `K-02`）与风险 `R-05` 退休**：7 项已审计问题（`[Q02-P1-1..3]`、`[Q02-P2-1..2]`、`[Q03-P2-A..B]`）全部具备自动化与真实宿主实测证据；独立核对 GitHub Actions run `50216284792` Android API 35 作业 `154901953252` 日志确认 `BasisUIGeometryUnitTest`（9/9，含 `imageDecodeDimensionAndByteBudgetBounds`）、`BasisUIHostInstrumentedTest`（35/35，含 `adaptiveWidthTextAndCanvasTextAlignmentPixelReadback` 与 `imageDecodePrecheckOwnedRecycleAndRegistryUnregisterRaceSafety`）、200 轮 `jni_leaks=0 clean=1`、三套黄金 `exact_match=1` 及外部多包 Android APK `external_assets=1`（跳过 `.gitkeep`/`.DS_Store`）`BASIS_UI_ANDROID_SMOKE_OK` 全部通过；全量产品文件（259 文件）私有绝对路径扫描 `PRIVATE_PATH_HITS=0`（证据：`evidence/cycle-4/verifier-github-ci-logs.txt`、`evidence/cycle-4/verifier-github-ci-details.txt`、`evidence/cycle-4/verifier-adversarial.txt`）。
  3. **核心目标 3（契约 `K-03`）**：独立查询 `gh pr view 10` 与 `gh run view 50216284792` 确认 PR #10 在提交 `ed1210ab55bb43f68dc72fdfc5b6107e4ce3de86` 上取得 `check (ubuntu-latest)`（`154901955367`）、`check (macos-latest)`（`154901956150`）与 `check (ubuntu-24.04, true)`（`154901953252`）三平台全绿（且 `.github/workflows/ci.yml` `concurrency` 成功取消旧运行 `50211543104`），以双父 `--merge` 合并提交 `f05fc88304d773c7cda96352c27c0b0ba3ef20c8` 合入 `origin/main`（`mergedAt: 2026-12-18T04:57:32Z`），`origin/main` 干净克隆终验全绿（证据：`evidence/cycle-4/verifier-github-ci.txt`、`evidence/cycle-4/verifier-ci.txt`）。
- **下一圈预期与预计投入**：无（任务已达 `已完成` 终态，交由主 agent 按「运行记录」补充终态总结并执行队列终态落盘与接力条款）。

## 门禁

- **当前应红**：无。
- **已完成全绿门禁**：
  - `gh pr view 10` / `gh run view 50216284792`：三平台作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）100% `success`，PR #10 状态 `MERGED`（`mergeCommit=f05fc88304d773c7cda96352c27c0b0ba3ef20c8`）
  - `origin/main`（`f05fc88304d773c7cda96352c27c0b0ba3ef20c8`）干净克隆 `bash scripts/ensure-deps.sh && bash scripts/ci.sh`：7/7 门禁零警告通过（`VERIFIER_CI_RC=0`，`POST_CI_CLONE_STATUS=0`）
  - `git diff --name-only 0183e5d27b51383d92f5aa0834bdc21bef40591c..origin/main`：38 文件，`LOCKED_PATH_HITS=0`、`TASK_DOC_HITS=0`
  - 产品文件私有绝对路径扫描（259 文本文件）：`PRIVATE_PATH_HITS=0`
  - 四上游 `.deps/{delta,layout,locus,headless}`：SHA 全匹配且 `dirty=0`
  - `scripts/ensure-deps.sh` 对抗探针（Probe A–E 覆盖真实目录重入/冲突/空目录/毒化 `_build` 软链/锁定 `test-host-failures.sh` 嵌套无 `HEADLESS_DIR`）：5/5 通过
- **不得退化（已全量确认）**：
  - `python3 scripts/check-ui-facade.py` 与 `--self-test-mutations`（`ui_values=17 ui_types=37 ui_methods=405 builders=10 mutations_rejected=17 leaked=0 unknown=0`）
  - 三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）四端 `exact_match=1`
  - 200 轮跨页 Perceus RC 长稳（C11 Release RSS & ASan+UBSan、iOS `weak_remaining=0 clean=1`、Android `jni_leaks=0 clean=1`）
  - iOS Simulator XCTest（`31/31`）与 Android API 35 单元（`9/9`）+ Instrumented（`35/35`）
  - `scripts/test-external-app.sh`（双端独立冒烟 + 隐藏资产跳过 + 相对路径）与零改动 `scripts/test-host-failures.sh`

## 工作者提案

（任务已终验完成，无后续提案。）
