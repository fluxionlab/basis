```text
status: 已完成
design-round: 0/3
cycle: 4/6
current-milestone: M-04
milestones: 4/4
risks: 6/6
progress: open-deliverables(down): 12, 9, 6, 3, 0
reentries: 0
next-step: 无（全部里程碑与风险已闭环，任务已完成）
```

# 设计文档：`basis-wave2-l2-scoped-and-host-unification`

## 1. 背景与基线

- **任务基线 Git revision**：`0183e5d27b51383d92f5aa0834bdc21bef40591c`（分支 `basis-wave2-l2-scoped-and-host-unification`，工作树初始干净；证据见 `evidence/d0/env.txt`）。
- **工具链与环境基线**：`moon 0.1.20261207 (454d7df)`、`moonc v1.0.0-rc2+ca74ebe6d`、`node v26.13.0`、`Python 3.15.2`、`Apple clang 21.0.0`、`Xcode 27.2`、`gh` 已认证；本机无 `ANDROID_HOME` 与 `javac`（Android 编译、单测与 API 35 模拟器实测在 GitHub Actions `ubuntu-24.04` 作业执行；本机执行 C/JNI `scripts/check-ui-jni.py`、C11 往返与黄金对账、iOS Simulator XCTest、外部多包 iOS standalone smoke 与 `scripts/test-host-failures.sh`）。
- **四只读上游基线**（均已检出至目标 Wave 1 权威提交，工作树 `dirty=0`）：
  - `fluxionlab/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（已提供 `ScopedAction` / `ScopedCallback` / `ScopedCell`）
  - `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`（已提供 `ShapedTextId::{from_pool_index, to_pool_index, is_locus_compatible}`）
  - `fluxionlab/locus`：`51ecabf64e1aa16a222e028e22092f531191ebab`（已提供零分配 `validate_frame_view(BytesView) -> Result[Int32, WireError]`）
  - `fluxionlab/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`（已提供 `FenwickHeights` / `FenwickSizes`、`SpanMaxTree`、`validate_reorder_info`）
- **基线切片实测**（`evidence/d0/facade.txt`、`evidence/d0/moon-slice.txt`）：
  - `python3 scripts/check-ui-facade.py` + `--self-test-mutations`：0.09s，通过（`ui_values=17 ui_types=37 ui_methods=405 builders=10 blueprints=6 leaked=0 ignore_hits=0 unknown=0 mutations_rejected=17`）。
  - `moon test --target native ./src ./src/ui_wire ./src/ui`：3.14s，76/76 通过。

## 2. 目标与完成定义

| 要求 | 承重核心目标 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| R-01 四上游固定与 CI `concurrency` | 目标 1、3 | `moon.mod`/`moon.work`/`.github/workflows/ci.yml` 检查 + `scripts/ci.sh` + GitHub Actions 三平台绿 | M-01, M-04 |
| R-02 锁定 `test-host-failures.sh` 嵌套兼容 | 目标 1 | `git diff -- scripts/test-host-failures.sh` 为空 + `bash scripts/ci.sh` 第 7 步嵌套故障注入全绿 | M-01 |
| R-03 外部多包四上游桥接与 `[Q03-P2-A]`/`[Q03-P2-B]` | 目标 1、2 | `scripts/test-external-app.sh`（含 `.gitkeep`/`.DS_Store` 与相对路径 `build-ui-root.sh` 验证）+ Android APK 资产过滤验证 | M-01, M-04 |
| R-04 `src/ui/virtual_list.mbt` 去重至 `@headless` | 目标 1 | 移除手写 `FenwickIndex`/`MaxWidthTree`；`moon test` 三后端 + 非法 `Reorder` 拒绝单测 + `check-ui-facade.py` 0 泄漏 + 三套黄金四端 `exact_match=1` | M-02 |
| R-05 `src/ui_wire/codec.mbt` 收敛至 `@locus.validate_frame_view` | 目标 1 | 移除 ~550 行重复 `@locus` 解析；`src/ui_wire/wire_test.mbt` 全量正负向测试通过 | M-02 |
| R-06 `@layout.ShapedTextId` 接缝 + `@delta.Scoped*` + 四上游契约单测 | 目标 1 | `src/ui/` 源码核对 + `src/upstream_contract_test.mbt` 三后端通过 + `UiApp::is_clean()` 与 200 轮 RSS/ASan/UBSan 零泄漏 | M-02 |
| R-07 `[Q02-P1-1]` Android `StaticLayout` 对齐与 Canvas 文本对齐 | 目标 2 | `BasisUIHost.java` 修正 + `BasisUIHostInstrumentedTest.java` 新增自适应宽度对齐与 Canvas 文本像素回读测试（GitHub Actions API 35 全绿） | M-03, M-04 |
| R-08 `[Q02-P1-2]` iOS CoreText 独立 `\r` 硬换行 | 目标 2 | `BasisUITextParagraph.m` 修正 + `BasisUIHostTests.m` `@"A\rB\r"`/`@"\r"` 双模式 XCTest 先红后绿 | M-03 |
| R-09 `[Q02-P1-3]` 双端图片尺寸预检与 Android OOM/回收/竞态防护 | 目标 2 | iOS `BasisUIHost.m` 预检 + XCTest；Android `BasisUIHost.java` & `BasisUIViews.java` 预检/OOM/`recycle()`/竞态防护 + 单元/Instrumented 测试（API 35 全绿） | M-03, M-04 |
| R-10 `[Q02-P2-1]` `alpha==0` tint 与 `[Q02-P2-2]` C11 UTF-16/`file:///` | 目标 2 | iOS `BasisUIViews.m` + XCTest；C11 `basis_ui_host.c` + `basis_ui_roundtrip.c` 代理对与 `%XX`/`%00` 往返单测 | M-03 |
| R-11 开发者文档同步（零私有路径） | 目标 2 | `README.mbt.md`、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md` 更新 + 私有绝对路径正则扫描 0 命中 + README 三后端 doctest 通过 | M-03 |
| R-12 Phase 1 锁定路径、门面与上游零污染红线 | 目标 1、3 | `git diff --name-only origin/main...HEAD` 锁定路径 0 改动 + `check-ui-facade.py --self-test-mutations` 0 泄漏 + 四上游 `git status --porcelain` 为空 | M-01..M-04 |

- **完成定义**：核心目标 1、2、3 全部验收契约通过，风险 `R-01..R-06` 全部退休，里程碑 `M-01..M-04` 全部 `已完成`，PR 经 GitHub Actions 三平台全绿后 `--merge` 合入 `main`，且验收者在 `origin/main` 干净克隆上复验通过。

## 3. 决定登记

- **D-01 四上游依赖探测与 `test-host-failures.sh` 零改动兼容**：
  - 结论：`scripts/ensure-deps.sh` 在 `link_dep` 候选列表最前端按以下顺序查找（当 `env_override` 为空且 `.deps/$name` 尚未有效链接时）：若 `DELTA_DIR` 非空则先查 `"$(dirname "$DELTA_DIR")/$name"` 与 `"$(dirname "$DELTA_DIR")/$name/main"`，接着查 `"$TARGET_ROOT/../.deps/$name"`、`"$(cd "$TARGET_ROOT/../.." && pwd)/.deps/$name"`（即 `"$TARGET_ROOT/../../.deps/$name"`），再保留原有同级/hub 候选；所有候选仍严格要求 `physical != */_build/*`。`scripts/ci.sh` 在 `ensure-deps.sh` 后立即 `export HEADLESS_DIR="$(cd "$ROOT_DIR/.deps/headless" && pwd -P)"`，并将 `[0/7]` 提示与末尾上游零污染检查扩展为 `for dep in delta layout locus headless`。
  - 理由：锁定的 `scripts/test-host-failures.sh` 在 `$PWD/_build/negative.XXXXXX` 中仅导出 `DELTA_DIR="$PWD/.deps/delta"`（不导出 `HEADLESS_DIR`），且在 GitHub Actions 上 `.deps/headless` 位于仓库根 `.deps/` 而非仓库外兄弟目录。把 `dirname "$DELTA_DIR"` 与 `../../.deps/$name` 放在候选前端可在本地 hub 与 GitHub Actions 下 100% 命中真实物理路径。
  - 证据：`scripts/test-host-failures.sh:6-22`、`scripts/ensure-deps.sh:41-64`、`scripts/ci.sh:32-98`。
  - 被否替代方案：修改 `scripts/test-host-failures.sh` 导出 `HEADLESS_DIR`（违反 R-12 Phase 1 锁定红线）。
  - 返工后果：若嵌套 fixture 找不到 `.deps/headless`，`bash scripts/ci.sh` 第 7 步直接失败，需返工 `ensure-deps.sh`。

- **D-02 打包脚本相对路径与隐藏/元数据资产过滤规则**：
  - 结论：① `scripts/build-ui-root.sh` 在 `cd "$(dirname "$0")/.."` 前保存 `caller_pwd="$PWD"` 并定义 `resolve_path()`，将 `--custom`、`--external-mod` 与显式 `--out` 按 `caller_pwd` 解析（未显式指定 `--out` 时仍默认 `basis/_build/hosts/ui_custom`）；同时 `--external-mod` 桥接依赖列表扩展为 `("delta", "layout", "locus", "headless")`，`--custom` 自动导入表增加 `("@headless.", '"fluxionlab/headless"')`。② `scripts/build-android-ui.sh`（APK `zipfile` 遍历核验）与 `scripts/build-ios-ui.sh`（`--assets-dir` 复制）采用统一过滤谓词 `is_ignored_asset(rel: Path)`: 任一路径段以 `.` 开头（如 `.DS_Store`、`.gitkeep`）、任一非末段目录以 `_` 开头、末段文件名小写为 `thumbs.db` 或 `picasa.ini`、或以 `~` 结尾则跳过；显式 `--expect-asset` 仍强制校验存在且非空。
  - 理由：与 Android AAPT2 默认 `ignoreAssetsPattern` 对齐，消除 macOS Finder `.DS_Store` 或仓库 `.gitkeep` 导致的双端打包误报，同时确保用户从任意目录传相对路径调用 `build-ui-root.sh` 行为一致。
  - 证据：`scripts/build-ui-root.sh:8-80,266-280,400`、`scripts/build-android-ui.sh:290-301`、`scripts/build-ios-ui.sh:275-286`。
  - 被否替代方案：仅跳过 `.DS_Store` 单个文件名（无法对齐 AAPT2 默认规则，`.gitkeep` 或 `thumbs.db` 仍会在 Android APK 核验中失败）。
  - 返工后果：需同步调整双端打包脚本与外部测试脚本。

- **D-03 `src/ui/virtual_list.mbt` 委托 `@headless.FenwickSizes` / `SpanMaxTree` 与非法 `Reorder` 拦截**：
  - 结论：在 `src/ui/moon.pkg` 引入 `"fluxionlab/headless" @headless`（不导出任何 `@headless` 类型）；删除手写 `FenwickIndex` 与 `MaxWidthTree`；在 `VirtualListState` 中直接持有 `mut fenwick : @headless.FenwickSizes`、`mut max_width_tree : @headless.SpanMaxTree` 及 `mut fenwick_update_ops : Int32`、`mut max_width_queries : Int32`。经源码验证：`@headless.FenwickHeights::index_at_offset(off)` 在 `n >= 1` 时精确等价于原 `lower_bound(off).min(n - 1)`，`(index_at_offset(off + vh) + 1).min(n)` 精确等价于原 `(lower_bound(off + vh) + 1).min(n)`；`set_size` 返回 `Bool` 用于精确递增 `fenwick_update_ops`；封装 `query_max_width(left, right)` 在有效非空区间递增 `max_width_queries` 并委托 `self.max_width_tree.query_max(left, right)`。消费 `ListPatch::Reorder(info)`（快路径 2 与通用路径）前调用 `@headless.validate_reorder_info(info, cur_len)`，返回 `Err(_)` 时拒绝整批、递增 `refused_batches` 并置 `cursor_in_sync = false`。
  - 理由：消除 190 行重复数据结构代码，保持三套黄金轨迹 100% 逐字节零漂移与统计指标完全兼容，并补齐越界/重叠 `Reorder` 防护。
  - 证据：`headless/src/fenwick/fenwick.mbt:187-213,557-580`、`headless/src/fenwick/span_max_tree.mbt:145-180`、`src/ui/virtual_list.mbt:1-192,417-653`。
  - 被否替代方案：调用 `@headless.FenwickHeights::visible_range` 替换窗口计算（`visible_range` 使用 `lower_bound_lt(bottom)`，在边界精确对齐时与原 `lower_bound(bottom) + 1` 可能差 1 行，破坏黄金轨迹字节级一致）。
  - 返工后果：黄金轨迹对账不匹配，需恢复窗口边界语义。

- **D-04 `src/ui_wire/codec.mbt` 委托 `@locus.validate_frame_view` 及精确错误映射**：
  - 结论：在 `src/ui_wire/moon.pkg` 引入 `"fluxionlab/locus" @locus`；删除 `check_locus_finite_rect`、`parse_locus_*` 及 `validate_locus_wire_v1` 内 17 个 opcode 手工解析分支（约 550 行），改为薄封装：
    1. `if wire_len == 0 { return }`；
    2. `if wire_len < 24 || (wire_len & 7) != 0 { raise WireError::BadAlignment(wire_len) }`；
    3. `if start < 0 || wire_len > bytes.length() - start { raise WireError::RecordTruncated(start) }`；
    4. 调用 `@locus.validate_frame_view(bytes[start:start + wire_len])`：
       - `Err(@locus.WireError::LengthMismatch(expected~, actual~))` -> `raise WireError::LengthMismatch(expected=actual, actual=expected)`（经核实 `locus/src/display_list/wire_decode.mbt:1183` 中 `expected` 为 header `byte_length`、`actual` 为切片 `wire_len`，而原 `codec.mbt:513` 为 `expected=wire_len, actual=byte_length`）；
       - `Err(@locus.WireError::RecordLengthMismatch(expected~, actual~, ..))` -> `raise WireError::LengthMismatch(expected~, actual~)`；
       - `Err(@locus.WireError::UnalignedLength(n))` -> `raise WireError::BadAlignment(n)`；
       - `Err(@locus.WireError::TruncatedHeader)` -> `raise WireError::RecordTruncated(start)`；
       - `Err(@locus.WireError::TruncatedPayload(offset~))` -> `raise WireError::RecordTruncated(start + offset)`；
       - 其余 `@locus.WireError` -> `raise WireError::InvalidPayload(...)`。
    5. `Ok(_)` 后用零分配记录头步进扫描 `command_count = read_i32_le(bytes, start + 12)` 条记录（`cursor = start + 24 + read_i32_le(bytes, start + 8) * 32`，每步 `cursor += read_i32_le(bytes, cursor + 4)`），对 `op == 16` 读取 `shaped_text = read_i32_le(bytes, cursor + 8)`，若 `shaped_text > 0 && !binary_search_i32(active_text_ids, shaped_text)` 则抛 `WireError::InvalidPayload("DrawTextRun shaped_text_id absent from active_text_ids")`。
  - 理由：经源码核实 `locus` `WireError::LengthMismatch` 字段名为 `expected~`/`actual~`（与队列正文备注的 `header_bytes~`/`actual_bytes~` 名称不同，但语义一致），准确映射确保所有 `src/ui_wire/wire_test.mbt` 既有断言与负向变异 100% 兼容。
  - 证据：`locus/src/display_list/pkg.generated.mbti:141-159`、`locus/src/display_list/wire_decode.mbt:1181-1185`、`src/ui_wire/codec.mbt:482-778`。
  - 被否替代方案：直接按未核实字段名匹配或放宽错误变体（编译失败或破坏 `wire_test.mbt` 契约）。
  - 返工后果：`src/ui_wire` 编译或测试失败。

- **D-05 `@layout.ShapedTextId` 权威接缝与 `@delta.Scoped*` 生命周期容器设计**：
  - 结论：① 在 `src/ui/virtual_host.mbt`、`src/ui/canvas.mbt`、`src/ui/core.mbt` 等 `@layout.ShapedTextId` 与正 31 位共享文本池句柄交接点统一使用 `@layout.ShapedTextId::from_pool_index(id)` 与 `id.to_pool_index()`，替换裸 `from_u64`/`to_u64`。② 经源码验证 `@delta.ScopedAction::is_alive()` 仅反映绑定 `OwnerScope` 存活而非是否存有闭包，因此视图作用域回调槽位（`press_slot`/`image_failed_slot`/`on_submit_slot` 使用 `@delta.ScopedAction`，`pointer_slot`/`image_loaded_slot`/`on_scroll_slot`/`on_change_slot`/`on_state_change_slot`/`on_focus_slot` 使用 `@delta.ScopedCallback`，`text_fn` 使用 `@delta.ScopedCell[() -> String]`）采用按需创建或 `ScopedAction?` 模式：仅在业务注册回调时向 `UiCore` 对应 handler map 插入活跃 `Scoped*`，`active_callback_slot_count()` 仅统计 map 中 `is_alive()` 为真的槽位（且 `register_view_cleanup` 与 `OwnerScope::dispose` 自动清理），确保未注册回调的视图零额外 cleanup 开销且卸载/销毁后计数严格归零。③ 在 `src/upstream_contract_test.mbt` 新增覆盖四上游（`@delta.Scoped*`、`@layout.ShapedTextId::to_pool_index`、`@locus.validate_frame_view`、`@headless.FenwickSizes`/`SpanMaxTree`）的跨仓契约单测。
  - 理由：彻底复用 L0 作用域清理能力防止 Perceus RC 闭包自捕获泄漏，同时保持 `src/ui/pkg.generated.mbti` 与 `active_callback_slot_count()` 语义 100% 不变。
  - 证据：`delta/src/core/scoped.mbt:80-248`、`layout/src/geom/pkg.generated.mbti:130-139`、`src/ui/core.mbt:267-359,652-712,2912-2960`。
  - 被否替代方案：为每个 `ViewRecord` 预先无条件分配 9 个 `Scoped*::empty` 并全部计入 `active_callback_slot_count()`（会导致未绑回调的视图计数错误且增加无谓作用域清理开销）。
  - 返工后果：`list_editor_test.mbt` / `nav_canvas_test.mbt` 中 `active_callback_slot_count()` 断言失败。

- **D-06 双端原生宿主与 C11 5 项缺陷闭环方案**：
  - 结论：严格按 R-07..R-10 闭环：① Android `ShapedTextEntry` 保存 `maxLineWidthPx`，`drawShapedText` 非按钮分支与 `drawCanvasShapedText` 统一按 `alignW = Math.max(widthPx, maxLineWidthPx)` 与 `deltaW = alignW - layout.getWidth()` 计算 `TEXT_ALIGN_CENTER`/`TEXT_ALIGN_END` 水平偏移；② iOS `BasisUITextParagraph.m` `splitHardNewlineSegments` 单码元判断补充 `ch == '\r'`；③ 双端图片解码前置尺寸与 `64 MiB` 预算检查（Android `inJustDecodeBounds` + `OutOfMemoryError` 捕获 + `loadedBitmapOwned` / `recycle()` + `OP_UNREGISTER_IMAGE`/覆盖/`clearRegisteredImages` 解绑重绘与 `mainHandler.post` 竞态校验；iOS `CGImageSourceCopyPropertiesAtIndex` 预检）；④ iOS `BasisUIViews.m` `imageTintRGBA` 改为 `(self.imageTintRGBA & 0xffU) != 0U`；⑤ C11 `basis_ui_host.c` `utf16_to_ascii_or_utf8_alloc` 支持合法 UTF-16 代理对转 4 字节 UTF-8、拒绝孤立代理项，并对 `file:///` 执行 `%XX` 解码与 `%00` 拒绝。Android 新增测试方法严格遵守 `scripts/build-android-ui.sh` 扫描规则（每个 `@Test` 紧接 `public void <name>()`，不带参数/其它注释夹杂）。
  - 理由：一次闭环 `basis-v3` 独立审计捕获的全部原生宿主缺陷，并通过 C11 往返、iOS XCTest、Android Instrumented/Unit 测试逐项验证。
  - 证据：`BasisUIHost.java:51-55,444-515,1265-1315,1835-1865,1979-2075`、`BasisUIViews.java:749-805`、`BasisUITextParagraph.m:42-60`、`BasisUIHost.m:269-325`、`BasisUIViews.m:446`、`basis_ui_host.c:2268-2378`、`scripts/build-android-ui.sh:448,491`。
  - 被否替代方案：跳过 Android 侧或仅修复其中部分宿主（违反核心目标 2 与价值判断 0 残余容忍）。
  - 返工后果：GitHub Actions `ubuntu-24.04` API 35 模拟器作业失败，需返工 Java 代码并重跑三平台 CI。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖决定 | 消除方式与分支 |
|---|---|---|---|---|
| R-01 | 已退休 | 锁定的 `scripts/test-host-failures.sh` 在 `_build/negative.XXXXXX` 下未导出 `HEADLESS_DIR` 且 `headless` 位于父仓 `.deps/headless` 时，`ensure-deps.sh` 是否在本地与 CI 布局均能零改动命中 | D-01 | M-01 实跑 `bash scripts/ci.sh`（含 `scripts/test-host-failures.sh`），并额外模拟无 hub 兄弟目录仅父仓 `.deps/headless` 场景验证；失败则调整 `ensure-deps.sh` 候选顺序（c1 干净克隆已退休，见 `evidence/cycle-1/verifier-adversarial.txt`、`evidence/cycle-1/verifier-ci.txt`） |
| R-02 | 已退休 | 仓外多包 `acme/field_notes`（未在自身 `moon.mod` 声明 `fluxionlab/headless`）在 `src/ui/` 引入 `@headless` 后能否经 `build-ui-root.sh --external-mod` 无缝构建 | D-02 | M-01 + M-02 实跑 `bash scripts/test-external-app.sh`；若 MoonBit 要求外部模块声明传递依赖，则在 `build-ui-root.sh` 的桥接工作区 `moon.mod`/`moon.work` 补齐依赖解析（c2 干净克隆实跑 `test-external-app.sh` 在 `src/ui/` 引入 `@headless` 后一次通过，见 `evidence/cycle-2/verifier-ci.txt`） |
| R-03 | 已退休 | `@locus.validate_frame_view` 对所有 17 opcode 及负向变异的错误分类是否 100% 满足 `src/ui_wire/wire_test.mbt` 既有断言 | D-04 | M-02 实跑 `moon test` 三后端全量 `src/ui_wire`；若存在边角错误变体差异，按实测在薄封装映射表中对齐并补测（c2 干净克隆三后端 18/18 通过 + 对抗变异与 `LengthMismatch` 反转映射验证通过，见 `evidence/cycle-2/verifier-adversarial.txt`） |
| R-04 | 已退休 | `VirtualList` 迁至 `@headless` 与回调槽位迁至 `@delta.Scoped*` 后，三套黄金轨迹四端是否 100% `exact_match=1` 且 200 轮 RSS/ASan/UBSan 零泄漏 | D-03, D-05 | M-02 实跑 `bash scripts/ci.sh`（含 `test-ui-native.sh` 与 `test-ios-ui.sh`）；若黄金有 1 字节差异则排查 `index_at_offset` 或 `Scoped*` 顺序（c2 干净克隆三套黄金四端 `exact_match=1` 且 200 轮 RSS/ASan/UBSan `clean=1`，见 `evidence/cycle-2/verifier-ci.txt`） |
| R-05 | 已退休 | 本机无 Android SDK/JDK，Android Java 改动（R-07、R-09 及新增 Instrumented 测试）是否存在编译错误、类型签名错误、测试扫描正则不匹配或模拟器像素/OOM 断言偏差 | D-06 | M-03 严格对照既有 Java API 与 `scripts/build-android-ui.sh` 正则静态复核，M-04 在 GitHub Actions `ubuntu-24.04` API 35 模拟器作业实测全绿退休；若 CI 报编译或测试失败则修复后复推（`concurrency` 自动取消旧运行）（c4 独立复验 run `50216284792` Android API 35 作业 `154901953252` 全绿，含 `BasisUIGeometryUnitTest` 9/9、`BasisUIHostInstrumentedTest` 35/35、200 轮 `jni_leaks=0 clean=1`、三套黄金 `exact_match=1` 与外部多包 APK `external_assets=1` 冒烟，见 `evidence/cycle-4/verifier-github-ci-logs.txt`、`evidence/cycle-4/verifier-github-ci-details.txt`） |
| R-06 | 已退休 | 立项期核对四上游 API 签名是否存在文档与实现漂移（`@locus.WireError::LengthMismatch` 字段名、`@delta.Scoped*::is_alive` 语义、`@headless.FenwickHeights::index_at_offset` 边界） | D-03, D-04, D-05 | 立项期已直接阅读四上游 `.mbti` 与源码完成核验（已退休，见 D-03/D-04/D-05） |

## 5. 验收契约

本任务属 **A 类（已有外部判定器）**，三项核心目标对应三份 A 类契约：

### 契约 K-01（对应核心目标 1：四上游接入、L2/L0 去重统一与门面/黄金红线）
- **适用条件与结束依据**：涵盖本仓所有 MoonBit 包、构建脚本、C11 共享层、iOS Simulator XCTest 与外部多包测试；全部门禁零警告通过且四上游零污染、锁定路径零改动即结束。
- **人口权威来源**：仓库全部 `src/**/moon.pkg` 包、`src/**/pkg.generated.mbti`、`scripts/check-ui-facade.py` 人口、三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）、四只读上游工作树及 Phase 1 锁定路径集合。
- **信任基**：MoonBit 1.0 工具链、Apple Clang / Xcode Simulator、仓库既有门禁 `scripts/ci.sh` 及其子检查器。
- **未知即失败**：`check-ui-facade.py`（`unknown=0`）、`check-ui-abi.py`、`check-ui-jni.py`、`check-ui-golden*.py`（`exact_match=1`）、`test-host-failures.sh` 均执行未知即失败。
- **残余容忍**：0（摘自 Task「价值判断」）。
- **资格化方式**：`scripts/check-ui-facade.py --self-test-mutations`（17 项负向变异全拒）+ `scripts/test-host-failures.sh`（负向故障注入全拒）。
- **权威命令集**：
  1. `bash scripts/ci.sh`（7/7 全绿）
  2. `git diff --name-only origin/main...HEAD` 核对 Phase 1 锁定路径改动数 == 0
  3. 四上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain` 均为空
- **立项切片运行**（`evidence/d0/facade.txt`、`evidence/d0/moon-slice.txt`）：
  - `python3 scripts/check-ui-facade.py` + `--self-test-mutations`：通过（`mutations_rejected=17`, `leaked=0`, `unknown=0`，耗时 0.09s）。
  - `moon test --target native ./src ./src/ui_wire ./src/ui`：通过 76、失败 0、未知 0，耗时 3.14s（单包平均 ~1.05s；完整 `bash scripts/ci.sh` 含 iOS Simulator XCTest 预计 5–10 分钟）。

### 契约 K-02（对应核心目标 2：7 项已审计缺陷闭环与文档同步）
- **适用条件与结束依据**：涵盖 `[Q02-P1-1..3]`、`[Q02-P2-1..2]`、`[Q03-P2-A..B]` 及 3 份开发者文档；每项均具备自动化单测或真实宿主测试先红后绿证据，且入库产品文件零私有绝对路径即结束。
- **人口权威来源**：7 项编号审计清单项 + `README.mbt.md`、`docs/agent-project-profile.md`、`docs/mobile-architecture-overview.md` + 全部变更的产品文件。
- **信任基**：C11 往返测试二进制、iOS Simulator XCTest、Android Gradle/API 35 Instrumented & Unit 测试、`scripts/test-external-app.sh` 与正则扫描。
- **未知即失败**：未通过或未运行（除本机缺 Android SDK 时推迟到 M-04 GitHub Actions 的 Android 项外）均判失败；最终验收前不允许任何未运行项。
- **残余容忍**：0（摘自 Task「价值判断」）。
- **资格化方式**：每项修复用先红后绿回归用例验证（修复前失败、修复后通过）；私有路径扫描用正向与负向样本确认命中。
- **权威命令集**：
  1. `bash scripts/test-ui-native.sh`（含 C11 UTF-16 代理对与 `file:///` `%XX`/`%00` 新增单测）
  2. `bash scripts/test-ios-ui.sh`（含独立 `\r`、超限 PNG 预检、`alpha==0` tint 新增 XCTest）
  3. `bash scripts/test-external-app.sh`（含 `.gitkeep`/`.DS_Store` 与相对路径 `build-ui-root.sh` 验证）
  4. GitHub Actions `ubuntu-24.04` `BASIS_ANDROID=required bash scripts/ci.sh`（含 Android 对齐/Canvas 像素回读、图片预检/OOM/回收/竞态新增测试与 APK 资产过滤）
  5. 私有路径扫描：`git grep -n '/Users/' -- README.mbt.md docs/agent-project-profile.md docs/mobile-architecture-overview.md scripts/ src/ platforms/` 必须 0 命中。
- **立项切片运行**：与 K-01 共享基线工具链确认（本机 macOS 可直接执行命令 1、2、3、5，命令 4 由 M-04 GitHub Actions 执行）。

### 契约 K-03（对应核心目标 3：三平台 CI 全绿、合入 `main` 与干净克隆终验）
- **适用条件与结束依据**：涵盖 PR 合并前后的全部 CI 作业与 `origin/main` 干净克隆；三平台作业全绿、`gh pr merge --merge` 成功且干净克隆 `bash scripts/ci.sh` 通过即结束。
- **人口权威来源**：GitHub Actions `.github/workflows/ci.yml` 全部 3 个矩阵作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）及 `origin/main` 干净克隆。
- **信任基**：GitHub Actions 运行器与本机干净克隆环境。
- **未知即失败**：任一作业失败、取消、跳过或未注册均判失败。
- **残余容忍**：0（摘自 Task「价值判断」）。
- **资格化方式**：轮询确认检查已注册（`length > 0`）后 `gh pr checks --watch` 全绿退出 0。
- **权威命令集**：
  1. `gh pr checks basis-wave2-l2-scoped-and-host-unification --watch`
  2. `gh pr merge basis-wave2-l2-scoped-and-host-unification --merge`（不传 `--delete-branch`）
  3. 干净克隆 `origin/main` 后导出 `DELTA_DIR`/`LAYOUT_DIR`/`LOCUS_DIR`/`HEADLESS_DIR` 运行 `bash scripts/ensure-deps.sh && bash scripts/ci.sh`。
- **立项切片运行**：`gh auth status` 已验证登录有效（`evidence/d0/env.txt`）；为节约 `macos-latest` 85 分钟槽位，实际 PR 触发安排在 M-04 一次性执行。

## 6. 圈计划

| 里程碑 | 状态 | 可观察结果 | 覆盖要求 | 前置 | 退休风险 | 验收命令 | 进度量变化 | 估算圈数 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|---|
| M-01 | 已完成 | 四上游接入生效、CI `concurrency` 与四仓 SHA 就位、嵌套 `test-host-failures.sh` 零改动通过、外部多包四上游桥接及 `[Q03-P2-A]`/`[Q03-P2-B]` 验证通过 | R-01, R-02, R-03, R-12 | 无 | R-01, R-02 | `bash scripts/ci.sh` + 锁定路径检查 + 外部相对路径/隐藏资产负向与正向核对 | 12 -> 9 | 1 | `M-01-S1`：接入四上游与 CI 配置 + 修复 `ensure-deps.sh`/`ci.sh`/`build-ui-root.sh`/`build-android-ui.sh`/`build-ios-ui.sh`/`test-external-app.sh` 并全绿 |
| M-02 | 已完成 | `src/ui/virtual_list.mbt` 物理去重至 `@headless` 且拦截非法 `Reorder`、`src/ui_wire/codec.mbt` 550 行物理去重至 `@locus.validate_frame_view`、`src/ui/` 落地 `ShapedTextId::to_pool_index` 与 `@delta.Scoped*`、`src/upstream_contract_test.mbt` 覆盖四上游、黄金四端 `exact_match=1` 且门面 0 泄漏 | R-04, R-05, R-06, R-12 | M-01 | R-02, R-03, R-04 | `bash scripts/ci.sh` + `bash scripts/update-mbti.sh` 零漂移 + 四上游契约单测 + 黄金对账 + 200 轮长稳 | 9 -> 6 | 1–2 | `M-02-S1`：完成 `ui_wire`、`ui` 去重/接缝/`Scoped*` 与跨仓契约单测，`bash scripts/ci.sh` 全绿 |
| M-03 | 已完成 | 全部 5 项双端原生宿主与 C11 缺陷（`[Q02-P1-1..3]`、`[Q02-P2-1..2]`）修复并配齐回归测试，3 份开发者文档同步且零私有路径，本机 `bash scripts/ci.sh` 全绿 | R-07, R-08, R-09, R-10, R-11, R-12 | M-02 | — | `bash scripts/ci.sh`（含 C11 往返新单测与 iOS XCTest 新单测）+ Android Java 静态与测试正则核对 + 私有路径扫描 0 命中 | 6 -> 3（Android API 35 实测与合入留待 M-04） | 1–2 | `M-03-S1`：完成 C11 / iOS / Android 5 项修复与单测 + 3 份文档同步 + 本机 `bash scripts/ci.sh` 全绿 |
| M-04 | 已完成 | 合并最新 `origin/main`、推送分支、开启正式 PR、GitHub Actions `ubuntu-latest`/`macos-latest`/`ubuntu-24.04`（Android API 35 模拟器）三平台全绿、`gh pr merge --merge` 合入 `main`，且验收者在 `origin/main` 干净克隆上复验通过 | 核心目标 3, R-01, R-07, R-09, R-12 | M-03 | R-05 | `gh pr checks --watch` + `gh pr merge --merge` + `origin/main` 干净克隆 `bash scripts/ci.sh` | 3 -> 0 | 1 | `M-04-S1`：同步 `origin/main`、推送并创建 PR、跟踪三平台 CI 全绿并合入 `main` |

- **量反映不了的完成条件**（每圈验收逐条核对）：
  1. Phase 1 锁定路径 `git diff` 严格为空；
  2. `.deps/{delta,layout,locus,headless}` `git status --porcelain` 严格为空；
  3. `src/ui/pkg.generated.mbti` 零 `@headless` 或内部符号泄漏，`check-ui-facade.py --self-test-mutations` 全拒；
  4. 入库产品文档/脚本/源码中私有绝对路径（`/Users/` 等）0 命中。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（4 个里程碑各 1 步 = 4 圈，预留 2 圈应对 M-02 细节对齐或 M-04 Android API 35 远程 CI 首次编译/像素回读调优）。
- **单位成本假设**（本任务为 `basis-v4` 首项，尚未有同序列前序终止总结，以下为基于立项切片与项目结构的假设，待首圈实测校准）：
  - 本机单步工作者墙钟：约 8–15 分钟（含编辑、局部测试与 `bash scripts/ci.sh` 约 5–8 分钟）；
  - 本机单圈验收者墙钟：约 6–10 分钟（干净克隆 + 完整 `bash scripts/ci.sh`）；
  - M-04 远程 GitHub Actions 三平台 CI 等待：约 20–85 分钟（受 `macos-latest` 并发槽位与 Android API 35 模拟器启动时间影响，属资源等待不结束轮次）。
- **硬预算**：任务未规定费用、token 或圈数硬上限；遵循「任务特定说明」第 2 条的 `macos-latest` 并发槽位节约约束（功能里程碑不提早开 PR 触发远程 `macos-latest`，仅在 M-04 一次性开正式 PR）。
