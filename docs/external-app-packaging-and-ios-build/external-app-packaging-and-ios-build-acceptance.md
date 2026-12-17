# 验收记录：external-app-packaging-and-ios-build

## 未闭合缺陷

无未闭合阻塞缺陷。

### 范围外既有主干基线缺陷登记（概念 8，不阻塞）

- **主干既有缺陷（Phase 1 锁定用例 `BasisUITests/WindowGestureTests/testInertialScroll` 本机 iOS 27.2 Simulator 3 分钟超时）**：
  - **现象与复现**：在本机 macOS 27.2.1 + iOS 27.2 Simulator（`iPhone 18 Pro`，UDID `72082763-F9D0-4597-9569-6E702C6D3097`）运行 `scripts/test-ios.sh ... 3` 时，`BasisUITests` 30/31 通过，唯独 Phase 1 锁定用例 `WindowGestureTests/testInertialScroll` 超出 3 分钟执行限额（`rc=65`）。
  - **基线独立复证**：`c7` 验收者在未含本任务任何改动的基线提交 `2cff934719d7f2fb2ecef75ef7a720366012f89e`（`/tmp/basis-verify-c7-baseline`）同机同 Simulator 运行同一命令，复现完全一致的失败（30/31 通过、`WindowGestureTests/testInertialScroll` `Test exceeded execution time allowance of 3 minutes`、`VERIFIER_BASELINE_IOS_EDITOR_RC=65`，证据 `evidence/cycle-7/verifier-c7-part3-ui-native-and-baseline.txt`）。
  - **不阻塞依据**：满足概念 8（「在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记」）与 Task 第 356 行范围判定（「范围外既有缺陷（例如主干锁定的 Phase 1 测试在特定本机 Simulator 上经基线复现确认的既有问题）按固定约束与概念 8 核实并登记，不修改 Phase 1 锁定文件」）；本任务 27 个改动文件与 Phase 1 锁定文件零交集；远端 `macos-latest` CI（`run 50154725412` `job 154682662657`）已全量通过 `bash scripts/ci.sh`（含 Phase 1 全部 XCTest 与 `test-host-failures.sh`）。
  - **后续跟踪**：owner = `fluxionlab/basis` Phase 1 iOS XCUITest 维护者；期限 = 下一次 Phase 1 Xcode 27.2+ 适配维护窗口；建议后续专项 issue 排查 `WindowGestureTests/testInertialScroll` 在 Xcode 27.2 Simulator 下的 Tear Down 录屏挂起问题（本任务严禁修改 Phase 1 锁定文件）。

### 全任务已关闭实现缺陷汇总

- **DEF-01（`M-02` `c2` 检出、`c3` 关闭，修复提交 `16e572179acffd1f7abcd662878b3a3b87b30c5f`）**：`scripts/build-ios-ui.sh --smoke-test` 在 `--out`/仓根位于 `/tmp` 命名空间时改用宿主机 `--console` 重定向采集。
- **DEF-02（`M-03` `c4` 检出、`c5` 关闭，修复提交 `b2587bd1de7326130387567763180c741ee5d8b5`）**：`scripts/test-external-app.sh` 仓库根位于 `/tmp/...` 下仓外候选基目录两遍选择与严格双向 `relative_to` 硬断言。
- **DEF-03（`M-03` `c5` 检出、`c6` 关闭，修复提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`）**：`scripts/test-external-app.sh` 创建仓外 `$ext_root` 后立即创建并切换 `TMPDIR="$ext_root/tmp"`，消除无预建 `_build/` 全新克隆上 `clang` 临时目录失败。

## 根因与范围

- **`c7` 终验独立核验总结（`origin/main` 合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1`，PR `#9` 分支提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`）**：
  1. **Git 合并、树等价性与分支保留独立核验**（`evidence/cycle-7/verifier-c7-part1-clone-and-contracts.txt`）：
     - `origin/main = 88c846eee4e3451ff4bafb5f2007de24d8e694e1`，双亲为 `2cff934719d7f2fb2ecef75ef7a720366012f89e` 与 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`；`git diff --stat 84b4e62..origin/main` 为空（`IDENTICAL_TREE_CONFIRMED=1`，证明 `origin/main` 合并后文件树与三平台全绿 PR head 字节级一致）。
     - PR `#9`（`https://github.com/fluxionlab/basis/pull/9`）状态 `MERGED`、`isDraft=false`；本地与远端分支 `external-app-packaging-and-ios-build` 均保留在 `84b4e62` 未被删除，`LOCAL_IS_ANCESTOR=0`、`REMOTE_IS_ANCESTOR=0`。
     - 严格脚本校验 27 个改动文件：`CHANGED_FILES_COUNT=27`、`OUT_OF_BOUNDARY=0`、`PHASE1_OR_OUTOFSCOPE_LOCK_HITS=0`；`.deps/{delta,layout,locus}`（`7a803b7`/`4639a57`/`51ecabf`）`dirty=0`；`platforms/android_ui/app/src/main/assets/` 仅存 `Article.png`；`src/README.mbt.md -ef README.mbt.md`。
  2. **远端三平台 GitHub Actions 直接日志复核**（`evidence/cycle-7/verifier-c7-remote-ci.txt`、`verifier-c7-part1-clone-and-contracts.txt`）：
     - 直接以 `gh run view 50154725412`（`headSha=84b4e62`）核对三个作业全部 `conclusion=success`：
       - `check (ubuntu-latest)`（`job 154682664312`，`15m51s`）：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、3 套黄金 `exact_match=1`、`UI JNI verified: methods=42 callbacks=5`、`External multi-package app E2E passed: ext_root=/home/runner/work/_temp/basis-ext-e2e.d3eV4m pkgs=2 readonly=1 c11=1 ios=0 android=0 failed=0 unknown=0`、`==> All basis CI gates passed.`。
       - `check (ubuntu-24.04, true)`（`job 154682666333`，`24m46s`）：`UI JNI verified: methods=42 callbacks=5`（宿主机与双 ABI）、`unit_tests=8`（含 `BasisUIGeometryUnitTest/androidBackDispatchAndRegistrationCoversApi30Through35`）、`android_tests=33`（含 `BasisUIHostInstrumentedTest/staticRequestFrameForInstanceWakesAndRejectsInvalid`、200 轮长稳、3 黄金 `exact_match=1`）、`Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=8 android_tests=33 golden_reconciled=3 failed=0 unknown=0`、`Android UI APK verified: ... (pkg=lab.fluxion.external.fieldnotes, x86_64 + arm64-v8a, moonbit_init=1, external_assets=1)`、`BASIS_UI_ANDROID_SMOKE_OK pkg=lab.fluxion.external.fieldnotes pid=6910 views=17 instance=1 accepted_frames=1 assets=asset://icons/badge.png(24x24) alive=1`、`External multi-package app E2E passed: ... pkgs=2 readonly=1 c11=1 ios=0 android=1 failed=0 unknown=0`、`==> All basis CI gates passed.`。
       - `check (macos-latest)`（`job 154682662657`，`1h32m17s`）：全量 `bash scripts/ci.sh`（含 Phase 1 全量 XCTest 与 `test-host-failures.sh`）、`ui_native ABI passed`、3 套 C11 黄金 `exact_match=1`、`UI JNI verified: methods=42 callbacks=5`、30/30 iOS XCTest（含 `testEventSeqSaturationAtInt32Max`、`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 clean=1`、3 套 iOS 黄金 `exact_match=1`、`iOS UI host verification passed: sdks=2 moonbit_init=1 tests=30 golden_reconciled=3`）、`BASIS_UI_IOS_SMOKE_OK views=17 accepted_frames=1 instance=1 assets=asset://icons/badge.png(24x24) alive=1`、`External multi-package app E2E passed: ext_root=/Users/runner/work/_temp/basis-ext-e2e.wK2Slj pkgs=2 readonly=1 c11=1 ios=1 android=0 failed=0 unknown=0`、`==> All basis CI gates passed.`。
  3. **`origin/main` 干净克隆（`/tmp/basis-verify-c7`）全量契约 `K-1` / `K-2` / `K-3` 与 CI 独立复验**（`evidence/cycle-7/verifier-c7-part{1,2,3}-*.txt`）：
     - **无 `_build/` 仓外多包端到端与负向拒止（`K-3`）**：`BEFORE_NO_BUILD_DIR=1` -> `TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh` 退出 `0`（`ext_root=/private/var/tmp/basis-ext-e2e.kUoFJn`，`C11 external feature probe passed: bold=1 secure_submit=1 asset_png=24x24 canvas_pointer=1 nav_stack=1 bottom_sheet=1 wakes=4 clean=1`，`BASIS_UI_IOS_SMOKE_OK views=17 accepted_frames=1 instance=1 assets=asset://icons/badge.png(24x24) alive=1`）-> `AFTER_NO_BUILD_DIR=1`；负向 `BASIS_EXTERNAL_TMPDIR="$PWD/_build/in_repo"` 返回 `NEG_IN_REPO_RC=1` 且 `AFTER_NEG_NO_BUILD_DIR=1`。
     - **`K-1` 契约复验**：`moon test --target native ./src/ui_native -v` 3/3 通过；`scripts/build-ui-root.sh --custom` + C11 (`reconnect=1 label_matched=1 clean=1`) + `scripts/test-ios-ui.sh --custom-root` (`sdks=2 moonbit_init=1 tests=1 failed=0 unknown=0`，`BASIS_UI_IOS_CUSTOM_ROOT ... reconnect=1 label_matched=1 clean=1`) 全部通过。
     - **`K-2` 契约复验**：`xcodebuild -showBuildSettings` 证实 `OTHER_CFLAGS = -fwrapv -fno-strict-aliasing -ffp-contract=off`；`scripts/build-ios-ui.sh --custom-root ... --assets-dir ... --bundle-id lab.fluxion.c7.verify --app-name "C7 Verify App" --smoke-test` 产出 `C7_Verify_App.app`（`NO_TEST_BUNDLE=1`、`moonbit_init=1 assets=1 smoke=1`、`BASIS_UI_IOS_SMOKE_OK views=13 accepted_frames=1 instance=1 alive=1`）；完整 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 在 `/tmp/basis-verify-c7` 全绿（C11 Release 200 轮 `rss_stable=1 clean=1` + ASan/UBSan `clean=1` + 3 黄金 `exact_match=1` + 42 JNI 方法 + iOS 30/30 XCTest + 3 黄金 `exact_match=1` + 200 轮 `weak_remaining=0 clean=1` + `test-external-app.sh`）。
     - **`bash scripts/ci.sh` 与概念 8 基线独立复验**：`[0/7]..[6/7]`（`moon fmt`、`.mbti` 零漂移、`check-ui-facade.py` + 17 项负向变异全拒、三后端 `moon check --deny-warn`、`check-editor-writer.py`、三后端全量单测含全部 3 个 README doctest）与 `[7/7]` `test-native-host-gate.sh` + Phase 1 C11 全通；本机 iOS 27.2 Simulator 命中 Phase 1 锁定用例 `WindowGestureTests/testInertialScroll` 3 分钟超时，已在未改动基线 `2cff934` 独立复现（`VERIFIER_BASELINE_IOS_EDITOR_RC=65`）并按概念 8 判定为范围外非阻塞既有缺陷。
     - **文档核验（`REQ-08`）**：人工核对 `README.mbt.md`、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 均已完整准确记录外部 `moon.mod`、`@ui_native.register_app_root`、静态资产放置与 iOS/Android 独立打包命令。
     - **清尾与干净性**：`/tmp/basis-verify-c7` 与 `/tmp/basis-verify-c7-baseline` 已删除，`NO_SIMCTL_LAUNCH_PROCS=1`，`.deps/{delta,layout,locus}` `dirty=0`。
  4. **里程碑、风险与进度终态结算**：
     - 闭合 `G-11`、`G-12`、`G-13`、`G-14`，`remaining-gates(down)` 降至 `0`（序列：`14, 9, 7, 6, 5, 5, 4, 0`）。
     - 退休 `R-03` 与 `R-06`（`risks: 6/6`）；`M-04` 标为 `已完成`（`milestones: 4/4`）；`cycle: 7/6`；任务状态头置为 `status: 已完成`。

## 下一步要达成的结果

无（全部 4 个里程碑 `M-01..M-04` 已完成、全部 6 条风险 `R-01..R-06` 已退休、全部核心目标契约 `K-1..K-3` 与编号要求 `REQ-01..REQ-10` 均已在 `origin/main` 干净克隆与远端三平台 CI 独立终验通过，任务状态已置为 `已完成`）。交由主 agent 按任务协议撰写终态总结、向用户报告并执行队列文档终态同步与接力。

## 门禁

- **当前应红 / 未闭合**：无（`G-01..G-14` 全部闭合，`remaining-gates(down) = 0`）。
- **已终验通过（`origin/main` `88c846eee4e3451ff4bafb5f2007de24d8e694e1`）**：
  - `K-1`：`moon test --target native ./src/ui_native -v`、`scripts/build-ui-root.sh --custom` + C11 + `scripts/test-ios-ui.sh --custom-root`、`scripts/build-ui-root.sh --external-mod` + `check-ui-abi.py` + C11 验证
  - `K-2`：`scripts/build-ios-ui.sh --custom-root ... --assets-dir ... --smoke-test`、`scripts/build-android-ui.sh`（远端 API 35 `build`/`test`/`smoke` + `--assets-dir`）、`check-ui-jni.py`（42 方法）、`Xcode OTHER_CFLAGS` 与三端 `event_seq` 饱和、Android API 33 返回单测与 `requestFrameForInstance(int)` 仪器测试
  - `K-3`：`scripts/test-external-app.sh`（仓外多包 C11 + iOS + Android API 35）、三后端 `./src` doctest、`check-ui-facade.py`（+ 17 项负向变异）、`scripts/test-ui-native.sh`、远端 `run 50154725412` 三平台（`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest`）全量 `bash scripts/ci.sh`
  - 边界与保留：27 文件 `OUT_OF_BOUNDARY=0`、Phase 1 锁定文件 `0` 改动、`.deps/{delta,layout,locus}` `dirty=0`、三套既有黄金轨迹四端 `exact_match=1`、200 轮长稳 `clean=1`、PR `#9` `--merge` 合入 `origin/main` 且保留本地与远端分支

## 工作者提案

（任务已终验完成，无后续工作者提案。）
