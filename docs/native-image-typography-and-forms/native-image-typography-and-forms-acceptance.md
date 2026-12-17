# 验收记录：`native-image-typography-and-forms`

## 未闭合缺陷

### 1. `DEF-M04-01`（分配至 `M-04`，不阻塞 `M-03` 结项）

- **现象**：PR #8 首轮远端 GitHub Actions `check (ubuntu-24.04, true)`（Android API 35 模拟器，`run 50085718635` / `job 154418093769`）编译零错误、7/7 单元测试全绿、31/32 仪器测试全绿（含 `staticLayoutTypographyWeightAlignMaxLinesAndEllipsis`、`mediaFormsFileUriTraversalUnregisterAnd200RoundBitmapFactoryZeroJniLeaks` 200 轮零 JNI 泄漏与全部三套黄金），唯独 `BasisUIHostInstrumentedTest.mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 在第 6472 行（第 4 节 `ClippedCard` 像素裁剪检查，第 1–3 节已通过）抛出 `java.lang.OutOfMemoryError`（`android.graphics.Bitmap.nativeCreate` <- `BasisUIHostInstrumentedTest.renderViewToBitmap:6161` <- `BasisUIHostInstrumentedTest.java:6472`）。
- **证据**：`docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-pr8-android-ci.txt`（原始 CI 失败日志，`Tests 32/32 completed, 1 failed`）。
- **根因机制与模块**：`性能放大` · `platforms/android_ui`（测试对整棵可滚动 `ColumnView` `cardParent` 分配全尺寸 `ARGB_8888` 离屏 `Bitmap`，在 API 35 模拟器内存预算下或布局尺寸异常时触发 `Bitmap.nativeCreate` OOM；须先诊断 `cardParent.getWidth()`/`cardParent.getHeight()` 是否符合预期有限尺寸，排除任何布局/测量尺寸爆炸后再仅对 `ClippedCard` 局部窗口做离屏裁剪像素回读）。
- **能否在任务基线复现**：否（`mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 为本任务 `M-03-S1` 新增测试）。
- **阻塞判断与分配依据（概念 8）**：属于范围内缺陷（阻塞 `M-04` 与 `G-16`/`G-18`/`R-04` 完成），但按 `d0` 经独立评审通过的 `R-04` / `M-03` / `M-04` 里程碑分工，Android API 35 远端真机执行与首轮暴露问题的收敛明确归属 `M-04`（`M-03` 负责落地实现、本地全量门禁与开启草稿 PR 触发 API 35 作业），故按概念 8 分配为 `M-04-S1` 的首要阻塞完成条件。

### 2. 非阻塞主干既有基线登记（概念 8，不阻塞当前及后续里程碑）

- **现象**：在干净克隆 `364b52c` 上运行 `bash scripts/ci.sh` 时，真实仓 1/7..7/7 全部门禁通过（含 Phase 1 `WindowGestureTests/testInertialScroll` 首次运行 `Passed`、Phase 2 `test-ui-native.sh` 29/29 iOS XCTest 与 3 套黄金 `exact_match=1`、`check-article.py`、`check-canvas.py report`），仅末尾 Phase 1 锁定脚本 `scripts/test-host-failures.sh` 的 `broken C11 link` 负向夹具在嵌套执行 Phase 1 `editor` iOS XCUITest 时于 `WindowGestureTests/testInertialScroll` 命中 3 分钟超时（exit 65）。
- **基线实证（概念 8）**：在不含任何本任务改动的基线检出 `283ee357f113cc51e112f8f57b8be5c56eb46dc7` 上，以同一机器与 Simulator（`iPhone 18 Pro` / iOS 27.2 / Xcode 27.2）直接运行 `bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3`，**一次即复现完全相同的 `WindowGestureTests/testInertialScroll` 3 分钟超时（`BASELINE_IOS_EDITOR_RC=65`）**；且 `git diff 283ee35...364b52c` 对 Phase 1 锁定文件（`src/app/`、`platforms/ios/`、`scripts/test-host-failures.sh` 等）改动数为 `0`。
- **判定与登记**：按概念 8 判**不阻塞（范围外主干既有缺陷）**；核对要求：`REQ-10` 严禁修改 Phase 1 锁定文件（含 `platforms/ios/WindowGestureTests.m` 与 `scripts/test-host-failures.sh`）；后续归属：Phase 1 iOS Simulator XCUITest 稳定性专项（本任务范围外），留存证据 `docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-ci.txt`。

## 根因与范围

- **`DEF-M04-01` 逃逸证明**：本机缺少 Android SDK/NDK 与 API 35 模拟器，工作者本地仅能运行 `check-ui-jni.py` 与 Clang strict C11 编译检查，未在本机执行 Android JVM/ART 离屏 `Bitmap` 分配；开启草稿 PR #8 后由远端 `ubuntu-24.04` API 35 模拟器作业首次执行并捕获该失败（未执行 -> 远端必跑门禁捕获）。
- **逃逸类别与补救**：**B 类（用例/测试夹具在真实受限设备内存或尺寸边界上缺验证）**（若诊断发现 `cardParent` 自身布局宽/高异常放大则升级为产品实现缺陷一并根治）。
- **同类普查**：已普查 `platforms/android_ui/` 全部 `Bitmap.createBitmap` / `renderViewToBitmap` 调用点（`BasisUIHostInstrumentedTest.java:6161` 及第 6357、6371、6443、6445、6472 行，`BasisUIHost.java:424, 1949`）：第 6357/6371/6443/6445 行仅渲染单个小尺寸叶视图，唯独第 6472 行直接按 `cardParent.getWidth() x cardParent.getHeight()` 渲染整棵滚动内容列；须同时断言 `cardParent` 自身尺寸有限且合理，并确保测试中所有离屏位图分配尺寸有界、用后 `recycle()`。
- **复现判断**：首次出现，非复发。
- **Phase 1 `WindowGestureTests/testInertialScroll` 超时**：已在未改动基线 `283ee35` 上同机复现（`BASELINE_IOS_EDITOR_RC=65`），非本任务引入，按概念 8 登记为范围外非阻塞基线缺陷。

## 下一步要达成的结果

**当前里程碑与步**：`M-04` / `M-04-S1`（修复 Android API 35 仪器测试 OOM、收敛远端三平台 CI、合并 `origin/main`、转正并合入 `main`）

### 须成立的不变量与覆盖范围

1. **彻底根治 `DEF-M04-01` 并实证 Android API 35 32/32 仪器测试与 7/7 单元测试全绿（`REQ-01`–`REQ-08`、`G-13..G-16`、`R-04`）**：
   - 在 `BasisUIHostInstrumentedTest.mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 中先明确断言 `cardParent` 实际布局宽高有限且处于合理范围（排除测量/布局尺寸爆炸），并确保 `ClippedCard` 内部可见像素、右侧溢出裁剪像素与圆角外 arc 裁剪像素三项软件+硬件裁剪验证在 Android API 35 模拟器零 `OutOfMemoryError` 通过（同时确认第 5–7 节表单属性/`on_submit`/普通 `scroll_view` 键盘避让/动态卸载 RC 归零与 JNI 诊断归零全部执行通过）。
   - 远端 `check (ubuntu-24.04, true)` 作业全绿退出 `0`（32/32 仪器测试、7/7 单元测试、三套黄金 `exact_match=1`、200 轮 `jni_leaks=0`、`check-ui-jni.py` 全部通过）。
2. **合并最新 `origin/main`、本地验证与远端三平台 CI 全绿（`REQ-09`、`REQ-10`、`REQ-11`、`G-18`）**：
   - 执行 `git fetch origin && git merge --no-edit origin/main`（不用 rebase）合并最新 `origin/main`，无冲突且保持零 Phase 1 锁定文件与队列文档改动、`.deps/{delta,layout,locus}` 全干净。
   - 本机执行 `bash scripts/ci.sh`（或受改动影响的完整门禁：更新改动后验证 `check-ui-facade.py --self-test-mutations`、`check-ui-abi.py`、`check-ui-jni.py`、Clang strict `bridge_ui.c`、三后端 MoonBit 与 `bash scripts/test-ui-native.sh`，并按要求在推送前运行完整 `bash scripts/ci.sh`；若本机仅在 Phase 1 锁定 `test-host-failures.sh` 复现已登记的 `WindowGestureTests/testInertialScroll` 超时，须如实记录实际日志，远端 `macos-latest` CI 须 100% 全绿无超时）。
   - 推送至 `origin native-image-typography-and-forms`，将 PR #8 转正（`gh pr ready native-image-typography-and-forms`），等待并核实 GitHub Actions 全部三项作业（`check (ubuntu-latest)`、`check (macos-latest)`、`check (ubuntu-24.04, true)` Android API 35 模拟器）**100% `pass`**。
3. **合入 `main` 且保留分支，交付 `c4` 验收者在 `origin/main` 干净克隆终验（`REQ-11`、`G-18`）**：
   - 三平台 CI 全绿后执行 `gh pr merge native-image-typography-and-forms --merge`（严禁传 `--delete-branch`）。
   - 确认 `git fetch origin && git merge-base --is-ancestor native-image-typography-and-forms origin/main` 返回 `0` 且分支 `native-image-typography-and-forms` 仍保留。
   - 将 `M-04` 标为 `待审`，留存检查点、远端三平台全绿链接/输出及「工作者提案」。

### 完成条件与下一圈预期（供 `c4` 验收者二元核对）

- **预期 1（`DEF-M04-01` 根治与 Android API 35 32/32 全绿）**：PR #8 远端 `check (ubuntu-24.04, true)` 作业全绿通过（7/7 单元测试 + 32/32 仪器测试 0 失败，含 `mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 全部 7 节实测、三套黄金 `exact_match=1` 与 200 轮 `jni_leaks=0`），闭合 `G-13..G-16` 并退休 `R-04`。
- **预期 2（远端三平台全绿与 `main` 合入）**：`check (ubuntu-latest)`、`check (macos-latest)`、`check (ubuntu-24.04, true)` 三项检查全部 `pass`；PR #8 已转正并通过 `--merge` 合入 `main`（分支未删除，`git merge-base --is-ancestor` 成立）；零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 全干净。
- **预期 3（`origin/main` 干净克隆终验与任务完工）**：`c4` 验收者在 `origin/main` 干净克隆上完成最终核验，`remaining-gates(down)` 归零（`5 -> 0`，闭合 `G-13..G-16`, `G-18`），`M-04` 标 `已完成`（`milestones: 4/4`、`risks: 5/5`），状态头置 `已完成`。
- **预计投入**：工作者单步约 `45–80 min`（含等待远端 `ubuntu-24.04` ~30 min 与 `macos-latest` ~65–75 min CI）；验收者 `origin/main` 干净克隆终验约 `20–25 min`。

## 门禁

- **当前应红（尚未闭合）**：
  - `DEF-M04-01`（`ubuntu-24.04` API 35 `mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` OOM）
  - 远端三平台 CI 全绿（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`）与 PR #8 转正合入 `main`（`G-13..G-16`, `G-18`, `R-04`）
- **本步完成应绿**：
  - `gh pr checks native-image-typography-and-forms --watch`（三作业 100% `pass`）
  - `gh pr merge native-image-typography-and-forms --merge`（合并提交进入 `origin/main` 且分支保留）
  - `origin/main` 干净克隆执行 `ensure-deps.sh && bash scripts/ci.sh`（全部真实仓门禁与全部 Phase 2/3 契约 `K-01..K-03` 全绿）
  - `git diff --name-only 283ee35...origin/main` 零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 均干净
- **不得退化**：`M-01..M-03` 全部已闭合门禁（`G-01..G-12`, `G-17`）、Phase 1 锁定文件零改动、三套既有黄金四端 `exact_match=1`、`src/ui/` 门面零泄漏与 0 `ignore(`、C11 Release+ASan/UBSan 200 轮 `rss_stable=1 clean=1`、iOS 29/29 XCTest `weak_remaining=0 clean=1`、Android 32/32 仪器测试 `jni_leaks=0`。

## 工作者提案

### 本步完成内容（`M-04-S1`）

1. **根治 `DEF-M04-01`（产品布局尺寸爆炸缺陷）**：
   - **根因诊断与先红证据（`evidence/cycle-4/def-m04-01-red.txt`）**：在 C11 复现测量 `media_forms_root` 实际布局帧，定位到 `src/ui_demos/media_forms_demo.mbt:52, 60` 对 `@layout.percent(...)` 误传了 `100.0`（`@layout.Dimension::percent` 取值范围为 `0.0..1.0` 比例，`100.0` 即 `10,000%`），导致 `MediaFormsScroll` 宽度放大 100 倍（`39,000.00`）、内层 `Column`（`cardParent`）再放大 100 倍至 **`3,900,000.00` 逻辑像素（scale 2.0 下 `7,800,000 × 2,307 × 4 ≈ 72 GB`）**。iOS 64 位虚拟内存惰性提交掩盖了该 18 GB 分配，而 Android API 35 模拟器 `Bitmap.nativeCreate` 直接抛出 `java.lang.OutOfMemoryError`。
   - **同类普查与排除依据**：全仓检索 `grep -rn "percent(" src/` 核实，其余全部 30 余处均规范使用 `@layout.percent(1.0)` 或 `0.x`，仅 `src/ui_demos/media_forms_demo.mbt:52, 60` 两处超界（`NO_OTHER_PERCENT_GT_1`）。
   - **修复与加固（检查点提交 `105f527`）**：
     - 将 `src/ui_demos/media_forms_demo.mbt` 两处 `@layout.percent(100.0)` 修正为 `@layout.percent(1.0)`；因容器恢复 `390.0` 逻辑宽（内宽 `366.0`），原 `img_row` 内 6 图总宽 `402.0 > 366.0` 会触发 Flexbox 默认压缩 `AssetImage`，同步将 `AssetImage`（固有尺寸 `288×96`）移至 `sc` 独立行以完整保留非压缩固有尺寸回填语义。
     - 在 `platforms/shared/basis_ui_roundtrip.c`、`platforms/ios_ui/BasisUIHostTests.m` 与 `platforms/android_ui/app/src/androidTest/java/lab/fluxion/basis/ui/BasisUIHostInstrumentedTest.java` 三端同步增加对 `MediaFormsScroll` 与 `cardParent` 有界宽高的显式断言（`390.0` 逻辑宽 / `780` 物理宽，高 `<= 4000`），防止尺寸爆炸再次逃逸；Android 端同时改为仅分配 `ClippedCard` 局部窗口（`<= 260×180` px，`~187 KB`）经 `localCanvas.translate(-cx, -cy); cardParent.draw(localCanvas)` 实测内部绿色、右侧溢出裁剪与圆角裁剪，并在 `finally` 释放位图。
   - **后绿实证（`evidence/cycle-4/def-m04-01-green.txt`、`evidence/cycle-4/test-ui-native.txt`、`evidence/cycle-4/pr8-android-api35-pass.txt`）**：`cardParent` 恢复精确 `w=390.00 h=1161.50`、`MediaFormsScroll` `w=390.00 cw=390.00`；C11 Release + ASan/UBSan 200 轮 `rss_stable=1 clean=1`、iOS 29/29 XCTest 全绿、Android API 35 模拟器 7/7 单元测试 + 32/32 仪器测试全绿（含 `mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 全部 7 节、三套黄金 `exact_match=1` 与 200 轮 `jni_leaks=0`）。
2. **合并最新 `origin/main`、本地验证与远端三平台 CI 100% 全绿**：
   - 执行 `git fetch origin && git merge --no-edit origin/main` 合并最新主干提交 `0bfe0fa`（合并提交 `d1b0115`，零冲突）。
   - 本地通过：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh` 零漂移、`check-ui-facade.py`（正向 + 17 项负向变异全拒）、三后端 `moon check --deny-warn` 与 `scripts/test-moon.sh`（`native`/`js`/`wasm-gc` 全部 0 失败 0 未知）、`bash scripts/test-ui-native.sh`（`ui_native ABI`、`check-ui-jni.py`、Clang strict `bridge_ui.c`、C11 Release + ASan/UBSan 200 轮 `rss_stable=1 clean=1`、三套黄金 C11/iOS `exact_match=1`、iOS 29/29 XCTest `weak_remaining=0 clean=1`）。运行完整 `bash scripts/ci.sh` 在 `[0/7]..[4/7]` 全绿及 `[5/7]` Phase 1 C11 全绿后，于 Phase 1 锁定 `BasisUITests/WindowGestureTests/testInertialScroll` 复现已按概念 8 登记的主干既有 iOS 27.2 Simulator 3 分钟超时（exit 65，已如实留存 `evidence/cycle-4/local-ci.txt`）。
   - 推送 `d1b0115` 至 `origin native-image-typography-and-forms` 并转正 PR #8（`gh pr ready`）；远端 GitHub Actions `run 50099493921` 中 `check (ubuntu-latest)`（`16m47s`）与 `check (ubuntu-24.04, true)` API 35（`26m13s`，7/7 单元 + 32/32 仪器测试 + 3 套黄金 `exact_match=1` + `==> All basis CI gates passed.`）一次全绿；`check (macos-latest)` 首跑命中 Phase 1 锁定 `WindowGestureTests/testInertialScroll` 既有抖动，执行 `gh run rerun 50099493921 --failed` 后 `job 154487713400` 跑满 `1h26m29s` 全绿（iOS 29/29 XCTest、`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`、3 套黄金 `exact_match=1`、`==> All basis CI gates passed.`），三平台检查 **100% `pass`**（证据：`evidence/cycle-4/pr8-checks-final.txt`、`evidence/cycle-4/pr8-android-api35-pass.txt`、`evidence/cycle-4/pr8-macos-pass.txt`）。
3. **PR #8 合入 `main` 且保留分支、边界零越界**：
   - 执行 `gh pr merge native-image-typography-and-forms --merge`（未传 `--delete-branch`），合并提交 `e5ba4cabc9b3a7364a61685f67e7d6f3c47571fc` 已入 `origin/main`。
   - 核实 `git merge-base --is-ancestor d1b0115 origin/main` 返回 `0`，远端分支 `origin/native-image-typography-and-forms` 仍完整保留于 `d1b0115`；`git diff --name-only 0bfe0fa...origin/main` 核实 `total_changed=72 phase1_or_queue_violations=0`，`.deps/{delta,layout,locus}` 均 `dirty_bytes=0`（证据：`evidence/cycle-4/merge-and-boundary-check.txt`）。
   - 已将 `M-04` 标为 `待审`。

### 实际投入与对照预期

- **实际投入**：总墙钟约 `2h18m`（含本地诊断/修复/验证 `~18 min`、远端 `run 50099493921` 首轮 `26m30s` + `macos-latest` 重跑 `1h26m29s` 与合并收口；主动编码/验证时间约 `20 min`）。
- **对照 `c3` 验收预期**：
  1. `DEF-M04-01` 根治与 Android API 35 32/32 + 7/7 全绿：已达成（`run 50099493921 / job 154467006687` 全绿）。
  2. 合并最新 `origin/main`、PR #8 转正、远端三平台 CI 100% `pass` 并 `--merge` 合入 `main`（保留分支）、零 Phase 1 与队列文档越界、`.deps/*` 全干净：已达成（合并提交 `e5ba4ca`）。
  3. 交付 `c4` 验收者在 `origin/main` 干净克隆执行终验：已就绪，`M-04` 已标 `待审`。

### 进度量本步值、下一步提案与复评/换量提案

- **进度量本步建议值**：`remaining-gates(down) = 0`（自 `5 -> 0`，闭合 `G-13`, `G-14`, `G-15`, `G-16`, `G-18` 并退休 `R-04`，由 `c4` 验收者在 `origin/main` 干净克隆独立复验确认）。
- **下一步提案**：由 `c4` 独立验收者在 `origin/main`（`e5ba4ca`）的干净克隆上执行最终核验（`ensure-deps.sh`、`bash scripts/ci.sh`、核验 PR #8 三平台远端全绿与边界锁），通过后将 `M-04` 标为 `已完成`、`R-04` 标 `已退休`、`remaining-gates(down)` 记为 `0` 并将任务状态置为 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
