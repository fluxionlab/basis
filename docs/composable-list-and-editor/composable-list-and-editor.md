```text
status: 已完成
design-round: 1/3
cycle: 8/8
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: m04_missing_checks(down): 4, 3, 1, 1, 0 || 3, 0 || 3, 0 || 4, 2, 0
reentries: 0
next-step: 已完成：全部里程碑 M-01..M-04 已完成、全部风险 R-01..R-05 已退休，origin/main (cbbe627) 干净克隆终验全绿通过
```

# 设计文档：composable-list-and-editor

## 1. 背景与基线

- **任务定位**：在 Q-01（`composable-viewctx-spine`，合入提交 `507b247`）已建成的通用递归可组合 `ViewCtx` 组件树框架（`src/ui_wire/`、`src/ui/`、`src/ui_native/`、`platforms/shared/basis_{text_pool,ui_wire,ui_host}.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/`）上，集成任意位置可嵌套的原生滚动容器（`scroll_view`）、50,000 行级可变行高键控虚拟列表（`virtual_list`）及防回声/防断词的可组合原生输入框（`text_field` / `multiline_text_field`）。
- **任务开始基线**：
  - Git revision：`b9c1e087b24064a99be0eda0008255eb8a967d83`（分支 `composable-list-and-editor`，隔离 worktree `/Users/draco/Work/fluxionlab/basis/composable-list-and-editor`，工作树干净）。
  - 工具链：`moon 0.1.20261207 (454d7df)`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`。
  - 只读上游依赖：`.deps/delta = fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`、`.deps/layout = c36d709db611daa51ce74a2422cce39eb9185dd3`、`.deps/locus = bb7d9189293deb9def8e8677265867bb1a46705d`（工作树均干净；CI 锁定 SHA 见 `.github/workflows/ci.yml`）。
  - 基线测试结果（证据：`docs/composable-list-and-editor/evidence/d0/baseline-gates.txt`、`unit-costs.txt`）：
    - `moon fmt --check ./src README.mbt.md`：通过。
    - `scripts/test-moon.sh` 三后端（`native` / `js` / `wasm-gc`）：`147/147` 全部通过（`failed=0, unknown=0`）。
    - `scripts/test-ui-native.sh`（C11 往返 + ABI `moonbit_init=1` + Q-01 15 步 69,407B 黄金轨迹 + Android JNI 25/3 严格 C11 校验 + 双 SDK iOS Simulator `BasisUIHostTests` `5/5` 与 69,407B 黄金对账）：耗时 `18.6s` 全绿通过。
    - 立项最小实验 `E-01`、`E-02`（`d0`，`docs/composable-list-and-editor/evidence/d0/exp-e01-e02.txt`）与 `E-03`（`d1`，`docs/composable-list-and-editor/evidence/d1/exp-e03.txt`）：在真实 `.deps/delta` + `.deps/layout` 上三后端（`native` / `js` / `wasm-gc`）全绿通过。
- **跨任务复发检索（参考 Q-01 `docs/composable-viewctx-spine/retro.md`）**：
  - `DEF-01`（`跨边界丢字段 · src/ui_wire`）：32 位有符号加法溢出绕过截断检查 → 本任务所有新增解码器严格采用剩余长度减法与 `checked_align8`。
  - `DEF-02`（`状态模型缺维度 · src/ui`）：`needs_full_sync` 空树被 `ops.is_empty()` 短路 → 本任务保持 `ops.is_empty() && !needs_full_sync`，且 `DestroyView` 改按 `preorder` 活集差集生成以支持 `departing` 待确认卸载。
  - `DEF-03`（`状态模型缺维度 · src/ui`）：句柄有效性未校验别名命中根槽位 → 本任务所有滚动/输入框/虚拟列表 API 严格校验 `view_id > 0` 与精确 `ViewKind`。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重 | 确立方式与证据位置 |
|---|---|---|
| 核心目标 1（可组合 `scroll_view` / 50,000 行 `virtual_list` / `text_field` & 常数视图上界 & `bounds.origin` / `requestLayout`） | 核心目标 1 | 契约 `K-1`（三后端同构测试 + C11 + iOS Simulator XCTest + Android API 35 模拟器实测窗口上界与原生计数） |
| 核心目标 2（中文拼音组合输入防断词/防回声/版本围栏/跨四端确定性对账与零泄漏） | 核心目标 2 | 契约 `K-2`（四端共享 Q-02 黄金轨迹逐字节对账 + 组合输入中重排/变高/滚出再滚回/拒帧/换池重连/无下一帧销毁归零校验） |
| 核心目标 3（Phase 1 & Q-01 零退化 + 三平台 CI 全绿合入 `main`） | 核心目标 3 | 契约 `K-3`（Phase 1 锁定路径零改动 + Q-01 69,407B 轨迹全绿 + 本机 `bash scripts/ci.sh` + PR 三平台 CI + `origin/main` 干净克隆终验） |
| `R-01`（`ui_wire` 协议扩展与严格校验） | 核心目标 1、2 | `M-01` 三后端编解码与负向边界测试 + `M-02` C11 严格编译与负向编解码往返 |
| `R-02`（`scroll_view` + 50,000 行 `virtual_list` 引擎） | 核心目标 1 | `M-01` 三后端 1,000/50,000 行 Fenwick/MaxWidth/像素对齐/`departing`/`pinned`/同批保活测试 + `M-02..M-04` 原生窗口上界实测 |
| `R-03`（`text_field` / `multiline_text_field` 与版本围栏输入机） | 核心目标 1、2 | `M-01` 零 `ignore(...)`/回调 `on_cleanup` 置 `None`/版本围栏/组合暂存/OTP/重连销毁测试 + `M-03`/`M-04` 真控件验证 |
| `R-04`（`ui_native` + C11 宿主 + 跨四端黄金轨迹） | 核心目标 1、2 | `M-01` 黄金参考与校验脚本（含负向资格化）+ `M-02` `scripts/check-ui-abi.py`（`moonbit_init=1`）+ `scripts/test-ui-native.sh --c11-only` |
| `R-05`（独立 iOS UIKit 宿主扩展与 Simulator XCTest） | 核心目标 1、2 | `M-03` `scripts/test-ios-ui.sh` 双 SDK 构建、`_moonbit_init == 1`、`BasisUIHostTests` 与 Q-01/Q-02 双黄金对账 |
| `R-06`（独立 Android Views 宿主扩展与 API 35 模拟器测试） | 核心目标 1、2 | `M-04` 本地 `scripts/check-ui-jni.py` + Clang 严格编译，远端 `ubuntu-24.04` API 35 模拟器双 ABI `.so`、JVM 单测与真库 View 测试 |
| `R-07`（Phase 1 & Q-01 隔离边界与代码规范） | 核心目标 3 | `M-01..M-04` 锁定路径 diff 校验、`update-mbti.sh` 零漂移、`moon fmt --check`、`--deny-warn`、`.deps/*` 干净检查 |
| `R-08`（合入 `origin/main` 与干净克隆终验） | 核心目标 3 | `M-04 / Step 2` 合并 `origin/main`、本机 `scripts/ci.sh`、PR 三平台 CI 全绿后 `--merge`（不删分支）、`origin/main` 干净克隆终验 |

**完成定义**：核心目标契约 `K-1`、`K-2`、`K-3` 全部通过（`failed=0, unknown=0`），风险 `R-01..R-05` 全部 `已退休`，里程碑 `M-01..M-04` 全部 `已完成`，且验收者在 `origin/main` 干净克隆上完成最终核验。

## 3. 决定登记

### D-01 · 向后兼容的 8 字节对齐二进制协议扩展
- **结论**：保持 `PROTOCOL_VERSION = 1` 及 Q-01 全部既有视图种类（`1..7`）、下行指令（`1..9`）与上行事件（`1..7`）编码不变；在 `src/ui_wire/` 与 `platforms/shared/basis_ui_wire.{h,c}` 追加：
  - `ViewKind`：`ScrollView = 8`、`TextField = 9`、`MultilineTextField = 10`；`A11yRole`：`TextField = 6`、`ScrollArea = 7`。
  - Phase-2 下行指令：`SetScrollProps = 10`（48 字节定长：`view_id(i32)`、`scroll_flags(i32: bit0=apply_offset_correction, bit1=horizontal_enabled, bit2=vertical_enabled)`、`content_width(f64)`、`content_height(f64)`、`offset_x(f64)`、`offset_y(f64)`）与 `SetTextInputProps = 11`（`view_id(i32)`、`basis_version(i32)`、`sel_start(i32)`、`sel_end(i32)`、`marked_start(i32)`、`marked_end(i32)`、`input_flags(i32: bit0=focused, bit1=multiline, bit2=apply_text_selection, bit3=editable)`、`autofill_kind(i32: 0=None, 1=OneTimeCode)`、`text_rgba(u32)`、`reserved0(u32=0)`、`font_size(f64)`、`text_units(i32)`、`placeholder_units(i32)` + UTF-16LE `text` + UTF-16LE `placeholder` + 0 填充至 8 字节边界）。
  - 上行事件：`ScrollChanged = 8`（`offset_x/y`, `viewport_w/h`, `scroll_flags: bit0=dragging, bit1=decelerating`）、`TextInputSnapshot = 9`（变长 8 字节对齐：`version > 0`, `sel_start/end`, `marked_start/end`, `input_flags: bit0=focused`, `text_units`, `reserved=0` + UTF-16LE `text` + 0 填充）、`TextInputFocus = 10`（`focused: 0|1`, `reserved=0`）。
  - 严格校验：所有未定义标志位与保留字段必须为 `0`；`SetScrollProps` 的 `content_width`/`content_height`/`offset_x`/`offset_y` 与 `ScrollChanged` 的 `offset_x`/`offset_y`/`viewport_w`/`viewport_h` 均为有限非负数（允许 `>= 0.0` 以合法表达空列表/空容器及零偏移，与 `WireSize::try_new` 口径一致）；`SetTextInputProps.font_size` 严格有限且 `> 0.0`；UTF-16 校验孤立代理项；选区满足 `0 <= sel_start <= sel_end <= text_units`；组合区间满足 `(-1, -1)` 或 `0 <= marked_start <= marked_end <= text_units`；C11 与 MoonBit 解码器均采用剩余长度减法与 `checked_align8` 杜绝 32 位加法溢出；C11 `basis_ui_wire_encode_event` 支持变长事件缓冲。
  - 重连版本基准同步（配合 `D-03`）：`FLAG_FULL_SYNC` 下发 `SetTextInputProps` 时携带 `basis_version = 0` 与 `apply_text_selection = true`；新宿主新建原生输入控件以 `local_version = 0` 初始化并安装当前保留状态，重连后首次原生编辑递增至 `version = 1` 上报。
- **理由**：与 Q-01 帧头及四阶段拓扑序完全正交，不破坏既有 69,407B 黄金轨迹，且一条下行帧可原子提交滚动内容尺寸、行增删重排、布局框与输入框版本围栏快照。
- **证据位置**：`src/ui_wire/types.mbt`、`platforms/shared/basis_ui_wire.h`。
- **被否的替代方案**：升级 `PROTOCOL_VERSION = 2` 或复用 Phase 1 `editor.h` 固定 64 槽位批格式（前者无谓破坏 Q-01 既有编码，后者违反任意深度递归可组合目标与 Phase 1 隔离约束）。
- **错后的返工后果**：影响 `src/ui_wire/`、`src/ui/`、C11、iOS、Android 五层编解码（跨里程碑接口返工）。

### D-02 · `scroll_view` 与 50,000 行 `virtual_list` 引擎（Fenwick + MaxWidthTree + `departing` + `pinned`）
- **结论**：
  - `scroll_view(ctx)` 挂载 `ViewKind::ScrollView` 与带 `Overflow::Scroll` 的 `@layout` 节点，可置于任意 `ViewCtx` 容器内，提供零 `ignore(...)` 的 `.mount() -> Unit` 与 `.handle() -> ViewHandle`，`.on_scroll` 回调在 `OwnerScope::on_cleanup` 置 `None`。
  - `virtual_list(ctx, items, key_of~, estimate_size~, render_row~)` 挂载任意位置可嵌套的 `ViewKind::ScrollView` 容器，消费 `@delta.RxList[T]` 的 `ListPatch` 增量补丁，接受任意自定义行模板 `render_row : (ViewCtx, RowItemCtx[T, K]) -> Unit`（其中 `RowItemCtx[T, K]` 暴露 `key() -> K`、响应式 `item() -> T` 与 `index() -> Int32`，由每行独立 `Atom` 支撑 Run-Once 局部更新）。
  - 内部几何索引：`FenwickIndex`（`O(log N)` 点更新、`O(log N)` 前缀和与 `lower_bound` 二分提升；`Splice`/`Reorder`/`ReplaceAll` 线性 `O(N)` 重建）+ `MaxWidthTree`（二进制区间最大宽度树，`O(log N)` 任意省略区间最大宽度查询）+ 累积边缘物理像素对齐（`@layout.round_rect_to_pixel_grid`）。
  - 同批对账与保活：订阅 `items.on_change(scheduler=core.scheduler, ...)` 仅写入 inbox，在每帧 `flush()` 一次性消费整批补丁，支持同批先删后插与 `Reorder` 100% 保活既有 `OwnerScope`、视图子树与原生控件；重复 key 拒绝本次投影并保留上次合法投影直到后续批修复。
  - `pinned` 保活：行子树内任一 `text_field`/`multiline_text_field` 处于 `focused` 或 `composing (marked_start >= 0)` 时自动计入 `pinned`，滚出视口后继续保持挂载于未滚动内容坐标，滚回零重建、焦点与拼音组合串零丢失。
  - `departing` 握手与 `reconnect` 清理：滑出 `window + overscan` 且未 `pinned` 的行在 `flush()` 布局前仅从可见子槽与布局子列表摘除并置入 `departing`（其 `OwnerScope` 保持存活）；`flush()` 基于 `preorder` 活集而非 `c.views` 全表计算 Phase 3 `DestroyView`；帧被宿主 **接受** 时立即触发 `on_frame_accepted` 销毁全部已确认移出的 `departing` 行 `OwnerScope` 并调用 `engine.release_retired_shaped_texts(measurer)`；帧被 **拒绝** 时 `departing` 保持存活以支持重试或滚回零损失恢复。在 `UiApp::reconnect` 进入 Pass 1 销毁 `text_layout_scope` **之前（Pre-pass 0）**，先立即销毁所有 `virtual_list` 中滞留的 `departing` 行 `OwnerScope` 并清空 `departing` 表（因旧宿主已断开、不再存在待确认拆除的宿主视图），从而确保 Pass 1 与 Pass 3 `reconnect_rebuild_subtree(0)` 严格作用于同一可见活树，杜绝失效 `LayoutNodeId` 与旧池句柄残留（经 `E-03a` 三后端实证）。
  - 布局上界与嵌套视口/可变行高 3-Pass 有界收敛：`ScrollView` 布局节点仅包含 `<= 2 + pinned` 个 `gap` 占位布局节点与 `window + overscan + pinned` 个行包装容器节点（总计常数上界）。针对任意嵌套（如动态高度 header 下方 `flex_grow=1`）的首帧/resize 与动态行高回填，`flush()` 采用有界 **最多 3-Pass 布局收敛循环**：
    - Pass 1：求解外层布局获得嵌套 `virtual_list` 真实视口 `(vw, vh)`；若视口变化或待消费补丁改变了可见窗口，则挂载/摘除行并更新 `gap` 节点；
    - Pass 2：若 Pass 1 挂载了新行或更新了 `gap`，重新求解以测出全部已挂载行包装器的实际 `rect.height()`，以 `O(log N)` 回填 `FenwickIndex`、计算位于锚点行上方的累积像素对齐偏移校正（`SetScrollProps(apply_offset_correction=true)`），并按真实高度裁减多余行（首次未确认的多余新行直接销毁作用域、无需进入 `departing`）与更新 `bottom_gap`；
    - Pass 3：仅当 Pass 2 修改了 `FenwickIndex` 或窗口/偏移时执行最终一次求解，使同帧输出的 `SetLayoutFrame` 与 `SetScrollProps(content_width, content_height, offset_x, offset_y)` 100% 自洽（稳态滚动/编辑仅需 1–2 Pass，空闲帧 0 Pass；经 `E-03b` 在动态多行 header + `flex_grow=1` 嵌套列表上三后端实证 `total_h == content_h == 5368`）。
- **理由**：`E-01` 实证 50,000 行 Fenwick 单点更新 `<= 16` 步、前缀定位 `<= 35` 步、1x/2x/3x 像素边缘严格单调无裂缝；`E-02` 实证 `@layout` `Overflow::Scroll` 准确区分视口 `rect` 与 `content_size` 且四方池 `view_held` 兜底防早释；`E-03` 实证 `departing -> reject -> reconnect` Pre-pass 0 清零旧池且零误释，以及嵌套 `virtual_list` 3-Pass 单帧精确收敛。
- **证据位置**：`docs/composable-list-and-editor/evidence/d0/exp-e01-e02.txt`、`docs/composable-list-and-editor/evidence/d1/exp-e03.txt`、`src/app/editor_window.mbt`。
- **被否的替代方案**：① 全量挂载 50,000 个布局节点（违反常数窗口上界与内存约束）；② 滑出窗口立即在 `submit` 前 `owner.dispose()`（拒帧时永久丢失离屏行编辑态与确认映射）。
- **错后的返工后果**：影响整个 `src/ui/` 虚拟列表引擎与四端对账（高返工）。

### D-03 · 可组合 `text_field` / `multiline_text_field` 版本围栏与防断词/防回声状态机
- **结论**：
  - 提供 `text_field(ctx)` 与 `multiline_text_field(ctx)` 级联构建器（`.value`/`.bind_value`/`.placeholder`/`.autofill(AutofillKind)`/样式/颜色/`.on_change`/`.on_focus`/`.mount() -> Unit`/`.handle() -> ViewHandle`），所有回调槽位在 `OwnerScope::on_cleanup` 置 `None` 并纳入 `UiApp::active_callback_slot_count()` 统计。
  - 双向版本围栏协议：宿主每次原生文本/选区/组合区间/焦点变化递增本控件 `version` 上报 `TextInputSnapshot`；MoonBit 侧跟踪 `native_version`、`live_state` 与待应用外部写入 `pending_write : (String, Int32)?`（携带其基于的 `basis_version`）。
  - 防断词与防回声：当 `live_state.marked_start >= 0`（组合输入进行中），外部响应式值变更只写入 `pending_write`、不向宿主发破坏性文本覆盖；组合提交（`marked_start == -1`）后检查 `pending_write.basis_version == native_version`，一致时下发，**过期版本直接丢弃**；宿主仅在 `basis_version >= local_version`（或 `FLAG_FULL_SYNC` 重建）且本端无活动 `markedTextRange`/`ComposingSpan` 时应用，相同文本跳过文本替换仅核对选区，并置 `installing = true` 屏蔽程序写入回声。
  - 换池重连（`reconnect`）与拒帧重同步：`UiApp::reconnect` 保留每个存活输入框的最新已确认 `live_state`（含 `text`/`sel`/`marked`/`focused`），同时将 MoonBit 侧 `native_version` **重置为 `0`** 并清空旧宿主的 `pending_write`（因旧宿主与旧输入连接已销毁，`live_state` 已是权威状态）；随后在 `FLAG_FULL_SYNC` 首帧下发 `SetTextInputProps(basis_version=0, apply_text_selection=true, ...)`，新宿主新建原生控件以 `local_version = 0` 安装并恢复全部文本/选区/组合/焦点状态，重连后首次用户输入递增为 `version = 1` 上报并通过 `1 > 0` 校验（跨四端零误拒、零分叉）。拒帧（同宿主代数）不重置 `native_version`，仅按 `FLAG_FULL_SYNC` 以当前 `native_version` 重新同步。
- **理由**：与 Phase 1 经 iOS `UITextField` 和 Android `EditText` 真模拟器验证的防断词/去回声模型同构，且无缝融入任意嵌套的 `ViewCtx` 行卡片子树。
- **证据位置**：`docs/mobile-architecture-overview.md#L160`、`platforms/ios/Editor.m#L148-L195`、`platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java#L73-L250`。
- **被否的替代方案**：无版本号直接全量下发最新 `Atom[String]`（高并发输入或中文拼音组合期间必然引发断词、光标跳回末尾与回声死循环）。
- **错后的返工后果**：导致跨 iOS/Android IME 测试失败并需重改协议字段（高返工）。

### D-04 · `src/ui_native/` 单一 `foreign_library` 确定性根选择与双黄金轨迹对账
- **结论**：
  - 保留 `src/ui_native/` 为单一 `foreign_library`（`moonbit_init == 1`）与默认根 `showcase_card_root`（确保 Q-01 15 步 69,407B 黄金轨迹与全部既有测试零改动通过）。
  - 新增导出 `basis_ui_select_root(root_kind : Int32) -> Int32`（`0 = showcase_card_root`、`1 = list_editor_golden_root` [1,000 行混合卡片列表，含头像/多行文本/按钮/`text_field`/OTP 行]、`2 = list_editor_scale_50k_root` [50,000 行可变行高混合卡片列表]），并同步纳入 `scripts/check-ui-abi.py` 与 `scripts/check-ui-jni.py` 校验。
  - 在 `src/ui/` 导出确定性 Q-02 黄金轨迹生成与标准 JSON 序列化（`run_list_editor_golden_trajectory()`），固化参考文件 `docs/composable-list-and-editor/reference/list_editor_golden_trajectory.json` 与校验脚本 `scripts/check-ui-list-editor-golden.py`，供 `VirtualMobileHost`、C11、iOS Simulator 与 Android API 35 四端逐字节对账（校验滚动、头插、拼音组合输入中同 key `Reorder`、上方行变高、焦点行滚出再滚回、外部过期写入丢弃、组合提交去回声、OTP、拒帧重同步、换池重连及无下一帧销毁归零）。
- **理由**：延续 Q-01 复盘验证成功的四端字节级黄金轨迹对账模式，同时严格守住单应用单 `moonbit_init` 架构铁律。
- **证据位置**：`src/ui_native/entry.mbt`、`scripts/check-ui-abi.py`、`docs/composable-viewctx-spine/retro.md#L454`。
- **被否的替代方案**：为 Q-02 新建第二个 `foreign_library` 包（违反「每个应用只链接一份导出库、恰好 1 个 `moonbit_init`」铁律）。
- **错后的返工后果**：导致双端链接冲突与 ABI 门禁失败。

### D-05 · iOS UIKit 独立宿主 `platforms/ios_ui/` 滚动保护与输入焦点保活
- **结论**：
  - 扩展 `platforms/ios_ui/BasisUIViews.{h,m}` 与 `BasisUIHost.{h,m}`：在 `BasisUINodeView` 定义统一 `contentContainerView` 虚属性（常规容器返回 `self`，`BasisUIScrollView` 返回内部 `UIScrollView` 的精确内容容器子视图），使所有 `InsertChild`、`RemoveChild`、`ReorderChildren` 与黄金快照子视图/坐标回读均统一作用于 `contentContainerView`，支持 `ScrollView` 在任意容器深度嵌套。
  - 新增 `BasisUIScrollView`（继承 `BasisUINodeView`，内部组合真实 `UIScrollView`，`contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever`、`bounces = NO`），帧更新仅调整外层 `frame` 与内部 `UIScrollView` 的 `bounds.size`/`center`/`contentSize` 而**绝不破坏 `bounds.origin`**；仅当 `SetScrollProps` 携带 `apply_offset_correction` 且偏移变化时校正 `contentOffset`；非 `installing` 滚动将负零/微小负值钳位至 `>= 0.0` 后上报 `ScrollChanged`。
  - 新增 `BasisUITextFieldView`（真实 `UITextField`）与 `BasisUIMultilineTextFieldView`（真实 `UITextView`）：支持 `markedTextRange` 与 `selectedTextRange` UTF-16 偏移采样、`UITextContentTypeOneTimeCode`、去回声 `installing` 保护与版本围栏忽略过期回写；`ReorderChildren` 在 `contentContainerView` 上采用原地 `exchangeSubviewAtIndex` 且避免移除正在编辑的第一响应者子树，确保拼音组合输入期间重排零失焦、零断词。
  - `scripts/test-ios-ui.sh` 扩展提取并校验 Q-01 与 Q-02 两份黄金 JSON，保持独立发现前缀 `BasisUI XCTest discovered ` 与双 SDK `_moonbit_init == 1` 校验。
- **理由**：直接满足 `R-05` 与 `docs/mobile-architecture-overview.md#L66` 对 `UIScrollView` `bounds.origin` 与 `UITextInput` 的硬性要求，且与 Phase 1 `platforms/ios/` 零冲突。
- **证据位置**：`platforms/ios/Editor.m#L328-L361`、`platforms/ios_ui/BasisUIViews.h`、`scripts/test-ios-ui.sh`。
- **被否的替代方案**：重排时 `removeFromSuperview` + `addSubview`（UIKit 会立即触发 `resignFirstResponder` 强制提交并打断中文拼音 `markedTextRange`）。
- **错后的返工后果**：iOS Simulator 组合输入中重排测试必然失败。

### D-06 · Android Views 独立宿主 `platforms/android_ui/` 精确测量、最小化 `requestLayout` 与 `ComposingSpan` 保活
- **结论**：
  - 在 `platforms/android_ui/` `BasisUIViews.NodeView` 定义统一 `ViewGroup getChildContainer()`（常规 `NodeView` 返回 `this`，`ScrollNodeView` 返回内部精确布局 `contentContainer`），使 `viewsById`（`SparseArray<NodeView>`）、`InsertChild`/`RemoveChild`/`ReorderChildren`、`onMeasure`/`onLayout` 以及黄金快照回读均统一兼容任意深度嵌套。
  - 新增 `ScrollNodeView extends BasisUIViews.NodeView`：内部组合自定义 `InnerScrollView extends ScrollView`（重写 `measureChildWithMargins` 强制 `MeasureSpec.EXACTLY`、`computeScrollDeltaToGetChildRectOnScreen` 返回 `0` 防止离屏 `pinned` 输入框抢滚视口、在 `onLayout` 应用延迟滚动校正）与精确布局 `ContentViewGroup extends ViewGroup`，彻底解决 Java 单继承与 `NodeView` 体系的兼容问题。
  - 新增 `EditTextNodeView extends BasisUIViews.NodeView`（内部持有真实单/多行 `BasisUIEditText extends EditText`）：通过 `BaseInputConnection.getComposingSpanStart/End` + `SpanWatcher` 实时捕获 `ComposingSpan` 变化、强制 `MeasureSpec.EXACTLY` 断言精确测量、`setAutofillHints("smsOTPCode")`、`installing` 去回声、版本围栏与精准 `requestLayout`/`onMeasure`/`onLayout` 计数统计。
  - **最小化 `requestLayout` 与增量布局遍历**：修改 `BasisUIViews.NodeView.applyLayoutFrame`，仅当像素化矩形 `(pixelLeft, pixelTop, pixelRight, pixelBottom)` 实际发生变化时才更新字段并置脏/`requestLayout()`；修改 `BasisUIHost.onApplyFrame`，跟踪 `boolean geometryChanged`（仅在拓扑变更、`SetScrollProps` 内容尺寸/偏移校正或 `SetLayoutFrame` 像素实际变化时置 `true`），仅当 `geometryChanged == true` 时触发单次 `layoutTree()`；并在 `NodeView` / `EditTextNodeView` 的 `onMeasure`/`onLayout` 中缓存上次精确测量与布局矩形，对未变更像素矩形且未 `isLayoutRequested()` 的 `BasisUIEditText` 跳过冗余重测与重排。
  - `ReorderChildren` 在存在带焦点子树时固定焦点子树原地不拆离、仅移动其余非聚焦兄弟视图，杜绝 Android `ViewGroup.removeView` 清除焦点并切断 `InputConnection`/`ComposingSpan`。
  - 扩展 `platforms/android_ui/bridge_ui.c`、`UiNative.java`、`scripts/check-ui-jni.py` 与 `scripts/build-android-ui.sh`（双黄金 JSON 提取校验 + 双 ABI `.so` 单 `moonbit_init`），绝不修改 `platforms/android/`。
- **理由**：直接满足 `R-06` 与 Android View 框架焦点/IME 机制，并保持与 Phase 1 `check-jni.py`/`AndroidOwners.java` 100% 物理隔离。
- **证据位置**：`platforms/android/app/src/main/java/lab/fluxion/basis/EditorColumn.java`、`EditorViewport.java`、`scripts/check-ui-jni.py`。
- **被否的替代方案**：在 `platforms/android/` 内修改 `Native.java`/`bridge.c`（立即违反 Phase 1 白名单门禁 `check-jni.py` 与 `AndroidOwners.java`）。
- **错后的返工后果**：破坏 Phase 1 CI 或导致 Android API 35 组合输入断词。

### D-07 · Phase 1 锁定路径隔离清单与分步 PR 验证策略
- **结论**：
  - Phase 1 锁定路径（禁止任何改动）：`platforms/shared/{basis,canvas,editor}.{h,c}`、`platforms/shared/{roundtrip,editor_roundtrip,canvas_roundtrip,article_roundtrip,windowed_roundtrip}.c`、`platforms/ios/`、`platforms/android/`、`src/app/`、`src/button_native/`、`scripts/check-{jni,canvas,article,adaptive,navigation,editor-*,code-entry,frame-coverage,platform-replay,button-*}.py`、`scripts/AndroidOwners.java`、`scripts/test-ios.sh`、`scripts/test-host-failures.sh`、`scripts/test-native-hosts.sh`（Q-01 已在末尾挂载 `test-ui-native.sh`，本任务无需修改 `test-native-hosts.sh`！）。
  - `M-04 / Step 1` 推送草稿 PR 尽早通过 GitHub Actions `ubuntu-24.04` API 35 模拟器验证；`M-04 / Step 2` 合并 `origin/main`（非 rebase）并运行本机完整 `bash scripts/ci.sh` 后转正 PR 并三平台全绿合入 `main`。
- **理由**：避免在前期里程碑重复支付 ~1020s 本机全量 `ci.sh` 固定成本，同时确保合入前完成三平台真实模拟器与本机全量负向回归核验。
- **证据位置**：`scripts/test-native-hosts.sh`、`docs/composable-viewctx-spine/retro.md#L452`。
- **被否的替代方案**：无（队列共同约定与第 6 条明文要求）。
- **错后的返工后果**：破坏 Phase 1 门禁或延迟暴露 Android API 35 问题。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | **已退休（d0）** | 50,000 行 Fenwick 动态高度前缀索引在三后端的操作步数、浮点单调性、1x/2x/3x 像素边缘对齐与 `RxList` 同批补丁合并行为 | `D-02` | 已在 `d0` 通过真实 `.deps/delta` + `.deps/layout` 最小实验 `E-01` 三后端实证退休（`add_ops <= 16`、`query_ops <= 35`、三倍率严格单调、`rt.is_clean()`；证据：`evidence/d0/exp-e01-e02.txt`）。 |
| `R-02` | **已退休（d0）** | `@layout` `Overflow::Scroll` `content_size()` 语义与 `departing` 摘除行布局节点在拒帧重挂与确认销毁时的 `ShapedTextId` 生命周期 | `D-02` | 已在 `d0` 通过真实 `.deps/delta` + `.deps/layout` 最小实验 `E-02` 三后端实证退休（摘除立即释放 `layout_held`、由四方池 `view_held` 防早释，重挂得新句柄、销毁后 `rt`/`engine` 全 `is_clean()`；证据：`evidence/d0/exp-e01-e02.txt`）。 |
| `R-03` | **已退休（c5）** | 50,000 行混合卡片列表（含动态高度回填、同批先删后插、拼音组合中 `Reorder` 与上方行变高）在 `VirtualMobileHost` 与 C11 四方池+ASan/UBSan 下的锚点收敛与零泄漏 | `D-01`、`D-02`、`D-03`、`D-04` | 已在 `M-01`/`M-02`（`c4`/`c5` 干净克隆）通过三后端 1,000/50,000 行全量对抗测试、Q-02 18 步 `422,892B` 逐字节双端对账、C11 50,000 行窗口上界与 `departing -> immediate reconnect` 零泄漏及 ASan+UBSan 全绿实证退休（证据：`evidence/cycle-5/verifier-c5.txt`、`verifier-c5-adversarial.txt`）。 |
| `R-04` | **已退休（c6）** | 真实 iOS Simulator 下 `UIScrollView` `bounds.origin` 在内容尺寸变化/重排时是否被 UIKit 重置，以及 `UITextField`/`UITextView` 在 `ReorderChildren` 期间是否保活第一响应者与 `markedTextRange` | `D-05` | 已在 `M-03`（`c6` 干净克隆 `98f5580`）通过双 SDK `-Wall -Wextra -Werror -Wswitch-enum` 零警告构建（`_moonbit_init == 1`）、`BasisUIHostTests` `8/8` + 独立对抗探针（含单/多行 `UITextField`/`UITextView` 拼音组合+UTF-16 代理对中重排/变高/离屏/拒帧重同步/换池重连、`UIScrollView.bounds.origin` 缩容/视口缩放/离屏编辑零重置、50,000 行视图上界与 ARC/CoreText 归零）实证退休（证据：`evidence/cycle-6/verifier-c6.txt`、`verifier-c6-adversarial.txt`）。 |
| `R-05` | **已退休（c7）** | 真实 Android API 35 模拟器下 `EditText` 在 `ViewGroup` 重排、离屏 `pinned` 与 `requestLayout` 最小化约束下的 `ComposingSpan`/`InputConnection` 保活与远端 CI 真库构建 | `D-06`、`D-07` | 已在 `M-04 / Step 1`（`c7`，检查点 `9d6cdf9`，草稿 PR `#4` run `49802637463`）通过远端 GitHub Actions `ubuntu-24.04` API 35 模拟器（`x86_64` + `arm64-v8a` 双 ABI `.so` 均 `moonbit_init=1`、`UI JNI verified: methods=29 callbacks=3`、`unit_tests=5`、`android_tests=8`、`bringChildToFront` 原地重排保活焦点与 `ComposingSpan`、Q-01 `69,407B` + Q-02 `422,892B` 双黄金 `exact_match=1`、50,000 行视图常数上界与 `K-1` 全部 4 条 `EXACTLY`/`requestLayout` 遍历门槛通过）及 `ubuntu-latest`/`macos-latest` 三作业全绿实证退休（证据：`evidence/cycle-7/verifier-c7.txt`、`verifier-c7-adversarial.txt`、`ci-android-api35.log`）。 |

## 5. 验收契约

所有契约均为 **A 类**，残余容忍与 Task「价值判断」一致均为 **`0`**（未知即失败；付费验证上限 `0 美元`）。

### 契约 K-1 · 对应核心目标 1（可组合 `scroll_view` / 50,000 行 `virtual_list` / `text_field` 与窗口/原生约束）
- **适用条件与结束依据**：每次提交涵盖 `src/ui_wire/`、`src/ui/`、`src/ui_native/`、`platforms/{shared,ios_ui,android_ui}/` 变更；在覆盖 1,000 行与 50,000 行混合卡片列表（含头像/多行文本/按钮/`text_field`）的滚动、头插、行高变化与同 key 重排后，全部命令 `exit 0`、`failed=0`、`unknown=0`，且存活 `OwnerScope`/布局节点/原生视图严格受 `window + overscan + pinned + departing` 常数上界约束，iOS `bounds.origin` 零误重置、Android `EditText` `EXACTLY` 测量与最小化 `requestLayout` 达标时结束。
- **人口权威来源**：仓库内 `src/ui_wire/`、`src/ui/`、`src/ui_native/` 全部测试声明（由 `scripts/test-moon.sh` 动态发现）、C11 `basis_ui_roundtrip` 测试用例、`platforms/ios_ui/BasisUIHostTests` 编译符号全集（`nm -j` 动态比对）、`platforms/android_ui` 编译 `@Test` 全集（`AndroidTests.java` 字节码比对）。
- **信任基**：MoonBit 1.0 编译器与三后端运行时、系统 Clang、Xcode `xcodebuild` + iOS Simulator、GitHub Actions `ubuntu-24.04` Android API 35 模拟器与现有门禁脚本。
- **未知即失败**：任何测试发现器报告 `unknown > 0`、编译用例集与执行用例集不一致、或协议出现未归类 opcode/标志位一律失败。
- **残余容忍**：`0`。
- **A 类命令清单与预期结果**：
  1. `moon check --deny-warn --target native ./src/ui_wire ./src/ui ./src/ui_native` + `moon check --deny-warn --target js ./src/ui_wire ./src/ui` + `moon check --deny-warn --target wasm-gc ./src/ui_wire ./src/ui` → 零警告退出 `0`。
  2. `bash scripts/test-moon.sh --target {native,js,wasm-gc} ./src/ui_wire ./src/ui` → `failed=0, unknown=0`，覆盖 1,000/50,000 行窗口上界、Fenwick/MaxWidth/像素对齐、零 `ignore(...)` 与回调清零。
  3. `bash scripts/test-ui-native.sh --c11-only` → C11 严格编译通过、`moonbit_init=1`、C11 50,000 行窗口上界与四方池归零通过。
  4. `bash scripts/test-ios-ui.sh`（macOS / `macos-latest`）→ 双 SDK 构建、`BasisUIHostTests` 全绿、断言真实 `UIView` 常数上界与 `UIScrollView.bounds.origin` 零误重置。
  5. `BASIS_ANDROID=required bash scripts/build-android-ui.sh test`（GitHub Actions `ubuntu-24.04` API 35）→ 双 ABI `.so` 单 `moonbit_init`、JVM + API 35 测试全绿、断言真实 Android `View` 常数上界、以及以下可二元判定的 Android 测量与 `requestLayout` 遍历计数门槛：
     - 每次 `BasisUIEditText.onMeasure` 严格断言 `MeasureSpec.getMode(w) == EXACTLY && MeasureSpec.getMode(h) == EXACTLY`；
     - 空闲帧与纯外观（`SetBoxStyle`）帧：`layoutTree` 增量 `== 0`、`EditText.requestLayout` 增量 `== 0`、`EditText.onMeasure` 增量 `== 0`；
     - 不改变布局框尺寸的文本输入/组合更新帧：`layoutTree` 增量 `== 0`、`EditText.onMeasure` 增量 `== 0`；
     - `1,000` / `50,000` 行列表单步滚动或单行变高帧：`layoutTree` 增量 `<= 1`，且所有 `EditText` 的 `requestLayout`/`onMeasure` 增量合计 `<= active_mounted_editors`（严格受常数窗口上界约束，与总行数 `N = 50,000` 无关）。
- **资格化方式**：正向运行上述全量命令；对 Q-02 校验脚本执行负向变异（篡改视图计数/行坐标/编码边界）确认脚本必拒收（非零退出）。
- **d0 真实基线切片运行（证据：`evidence/d0/unit-costs.txt`、`baseline-gates.txt`）**：
  - `moon test --target native --deny-warn ./src/ui_wire ./src/ui`：5 样本，全部通过（26/26，`failed=0, unknown=0`），中位单位成本 **`45.8 ms`**（范围 `45.1–1588.7 ms`）。
  - `moon test --target js --deny-warn ./src/ui_wire ./src/ui`：5 样本，全部通过（26/26，`failed=0, unknown=0`），中位单位成本 **`114.2 ms`**（范围 `106.0–550.6 ms`）。
  - `moon test --target wasm-gc --deny-warn ./src/ui_wire ./src/ui`：5 样本，全部通过（26/26，`failed=0, unknown=0`），中位单位成本 **`60.0 ms`**（范围 `58.5–534.7 ms`）。
  - 本机 `scripts/test-ui-native.sh`（含双 SDK iOS Simulator `BasisUIHostTests` 5/5）：基线实测 **`18.6 s`**（`passed=5, failed=0, unknown=0`）。

### 契约 K-2 · 对应核心目标 2（中文拼音组合输入防断词/防回声/版本围栏与四端黄金对账）
- **适用条件与结束依据**：以同一份 Q-02 确定性多步轨迹驱动 `VirtualMobileHost`（三后端）、C11、iOS Simulator 与 Android API 35 模拟器，涵盖拼音组合输入进行中触发同 key `Reorder`、上方行变高、焦点行滚出视口再滚回、过期版本外部回写丢弃、去回声、OTP 自动填充、拒帧重同步、换池重连与无下一帧直接销毁；四端状态/几何/文本与参考 JSON `100%` 逐字节一致且卸载后 `@delta`/`@layout` `is_clean()`、四方池与原生视图表 `0` 残留时结束。
- **人口权威来源**：`docs/composable-list-and-editor/reference/list_editor_golden_trajectory.json` 全部步骤及每步全量存活视图快照 + `src/ui/ui_test.mbt` / `basis_ui_roundtrip.c` / `BasisUIHostTests.m` / `BasisUIHostInstrumentedTest.java` 中的 IME/焦点/生命周期断言。
- **信任基**：同 `K-1`。
- **未知即失败**：任何步骤缺失、字节不一致、非预期焦点/组合串变化或非零残留计为失败。
- **残余容忍**：`0`。
- **A 类命令清单与预期结果**：
  1. `moon test --target {native,js,wasm-gc} --deny-warn ./src/ui` → 三后端生成 Q-02 黄金 JSON 与 `reference/list_editor_golden_trajectory.json` 逐字节相等，`final_app_clean=true`。
  2. `bash scripts/test-ui-native.sh --c11-only` → 输出 C11 Q-02 黄金 JSON 并经 `python3 scripts/check-ui-list-editor-golden.py` 返回 `exact_match=1 failed=0 unknown=0`，四方池与视图表归零。
  3. `bash scripts/test-ios-ui.sh` → 从 xcresult 提取真实 `UIView`/`UITextField`/`UITextView`/`UIScrollView` 回读的 Q-02 黄金 JSON 并通过 `check-ui-list-editor-golden.py`（`exact_match=1 failed=0 unknown=0`）。
  4. `BASIS_ANDROID=required bash scripts/build-android-ui.sh test`（GitHub Actions `ubuntu-24.04`）→ 从 API 35 logcat 提取真实 `View`/`EditText`/`ScrollView` 回读的 Q-02 黄金 JSON 并通过 `check-ui-list-editor-golden.py`（`exact_match=1 failed=0 unknown=0`）。
- **资格化方式**：`scripts/check-ui-list-editor-golden.py` 在 `M-01 / Step 2` 做负向变异实验（篡改单步组合串、UTF-16 选区、焦点或视图坐标）证明必以非零码拒收。
- **d0 真实基线切片运行（证据：`evidence/d0/unit-costs.txt`）**：
  - 当前 Q-01 同构链路 `bash scripts/test-ui-native.sh --c11-only`（含 C11 黄金轨迹对账 `check-ui-golden.py` 15 步 69,407B）：5 样本，全部通过（`failed=0, unknown=0`），中位单位成本 **`1144.4 ms`**（范围 `1118.2–4896.3 ms`）。

### 契约 K-3 · 对应核心目标 3（既有 Phase 1 & Q-01 保全与三平台 CI 合入 `main`）
- **适用条件与结束依据**：在 `composable-list-and-editor` 分支合入最新 `origin/main` 后，Phase 1 锁定路径 `0` 改动、Q-01 15 步 69,407B 轨迹四端持续逐字节一致、本机完整 `bash scripts/ci.sh` 7/7 阶段零警告通过、GitHub Actions `ubuntu-latest` / `macos-latest` / `ubuntu-24.04`（Android API 35）三作业针对最终 PR 提交全绿并完成 `gh pr merge --merge`，且验收者在 `origin/main` 干净克隆上复验通过时结束。
- **人口权威来源**：`scripts/ci.sh` 全部 7 个阶段门禁、`D-07` Phase 1 锁定路径全集、`.github/workflows/ci.yml` 全部 3 个 CI 矩阵作业。
- **信任基**：Git、GitHub Actions CI 矩阵、本机与干净克隆 `scripts/ci.sh`。
- **未知即失败**：任一门禁跳过、`.mbti` 漂移、未跟踪 `.mbti`、`.deps/*` 污染或任一 CI 作业非 `SUCCESS` 即失败。
- **残余容忍**：`0`。
- **A 类命令清单与预期结果**：
  1. Phase 1 锁定路径 diff 校验 → 变更文件数为 `0`。
  2. `bash scripts/update-mbti.sh` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` + `moon fmt --check ./src README.mbt.md` → 零漂移零差异。
  3. `python3 scripts/check-ui-jni.py` + 严格 Clang 编译 `platforms/android_ui/bridge_ui.c` + `python3 scripts/check-ui-jni.py nm` → `failed=0, unknown=0`。
  4. `bash scripts/ci.sh`（本机完整 7/7 阶段，含 `test-host-failures.sh` 与 Q-01/Q-02 全部测试）→ 零警告退出 `0`。
  5. `gh pr checks composable-list-and-editor --watch` → `ubuntu-latest`、`macos-latest`、`ubuntu-24.04`（Android API 35）三作业全绿，随后 `gh pr merge composable-list-and-editor --merge`（不删分支），验收者在 `origin/main` 干净克隆上重跑 `bash scripts/ci.sh` 全绿。
- **资格化方式**：`scripts/test-host-failures.sh`（已内嵌于 `ci.sh`）负责验证原生门禁负向失败传播；`check-ui-jni.py` 与 `check-ui-abi.py` 在 `M-02`/`M-04` 验证篡改导出符号必拒收。
- **d0 真实基线切片运行（证据：`evidence/d0/unit-costs.txt`、`baseline-gates.txt`、Q-01 `retro.md`）**：
  - `K-3_jni_clang_check`：5 样本，全部通过（`methods=25 callbacks=3 failed=0 unknown=0`），中位单位成本 **`123.0 ms`**（范围 `120.1–129.5 ms`）。
  - 全仓 `scripts/test-moon.sh` 三后端基线：`147/147` 全部通过；全量 `bash scripts/ci.sh` 实测参照 Q-01 最终干净克隆同机实测 **`1035 s` (~17.3 min)**（7/7 阶段零警告通过）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量（初值） | 预计圈数（依据） |
|---|---|---|---|---|---|---|
| `M-01` | 已完成 | 无 | `R-01`、`R-02`、`R-03`、`R-04`（参考）、`R-07` | 推进 `R-03` | `m01_missing_checks(down): 4` | 2 圈（2 步，参考 Q-01 `M-01` 2 步基础） |
| `M-02` | 已完成 | `M-01` | `R-01`（C11）、`R-04`、`R-07` | `R-03` | `m02_missing_checks(down): 3` | 1 圈（1 步，参考 Q-01 `M-02` 实测 1 圈） |
| `M-03` | 已完成 | `M-02` | `R-05`、`R-07` | `R-04` | `m03_missing_checks(down): 3` | 1 圈（1 步，参考 Q-01 `M-03` 实测 1 圈） |
| `M-04` | 已完成 | `M-03` | `R-06`、`R-07`、`R-08` | `R-05` | `m04_missing_checks(down): 4` | 2 圈（2 步，参考 Q-01 `M-04` 实测 2 圈） |

### M-01 · 竖切片：协议扩展 + 同构 `scroll_view`/`virtual_list`/`text_field` 核心 + Q-02 黄金轨迹参考
- **可观察结果**：`src/ui_wire/` 支持全部 Q-02 视图/下行/上行编解码与边界校验；`src/ui/` 提供零 `ignore(...)` 的 `scroll_view`、`virtual_list`（50,000 行 Fenwick + MaxWidthTree + 累积像素对齐 + 同批先删后插保活 + `departing` 握手 + `pinned` 保活）与 `text_field`/`multiline_text_field`（版本围栏 + 组合保护 + 去回声 + OTP + `on_cleanup` 回调清零）；`VirtualMobileHost` 跑通 1,000 行与 50,000 行混合卡片列表并固化四端共享 Q-02 黄金轨迹参考与负向资格化校验脚本。
- **进度量 `m01_missing_checks(down)` 4 项清单**：
  1. `src/ui_wire/` 3 视图 + 2 下行 + 3 上行编解码与三后端负向边界测试通过；
  2. `src/ui/` `scroll_view` + `virtual_list`（50,000 行 Fenwick/MaxWidth/像素对齐/`departing`/`pinned`/同批保活）及常数窗口上界三后端测试通过；
  3. `src/ui/` `text_field` / `multiline_text_field`（零 `ignore(...)`、回调 `on_cleanup` 清零、版本围栏、拼音组合暂存/重排/变高/滚出滚回、OTP、拒帧与换池重连）三后端测试通过；
  4. 跨四端共享 Q-02 黄金轨迹参考 `docs/composable-list-and-editor/reference/list_editor_golden_trajectory.json` 与 `scripts/check-ui-list-editor-golden.py` 落地且通过负向变异资格化。
- **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、三后端 `moon check --deny-warn` 与 `bash scripts/test-moon.sh`（含 Q-01 全部 147 测试）、`python3 scripts/check-editor-writer.py`、`python3 scripts/check-ui-list-editor-golden.py`、Phase 1 锁定路径与 `.deps/*` 零改动检查。
- **量反映不了的完成条件**：业务演示根 `list_editor_golden_root` 源码非注释 `ignore(` 为 `0`；所有新增公开函数带完整返回类型；带 `Eq` 结构禁存裸 `Double` `NaN`。
- **初始步划分**：
  - `M-01 / Step 1`：实现 `src/ui_wire/` 协议扩展、`src/ui/` `scroll_view`/`virtual_list`/`text_field`/`multiline_text_field`/`VirtualMobileHost` 扩展与 `list_editor_golden_root` / `list_editor_scale_50k_root` 核心测试（使 `m01_missing_checks` 降至 `<= 1`）。
  - `M-01 / Step 2`：补齐 `src/ui_wire/` 全量负向边界测试与 `src/ui/` 50,000 行/拼音组合/重排/变高/离屏滚回/拒帧/换池重连对抗测试，固化 `reference/list_editor_golden_trajectory.json` 与 `scripts/check-ui-list-editor-golden.py`（含负向资格化），跑完 `M-01` 全部验收命令并标 `待审`。

### M-02 · `src/ui_native/` 根选择扩展 + C11 协议/宿主/往返与双黄金对账
- **可观察结果**：`src/ui_native/` 保持单一 `foreign_library` 与 `moonbit_init == 1` 并支持 `basis_ui_select_root`；`platforms/shared/basis_ui_{wire,host}.{h,c}` 与 `basis_ui_roundtrip.c` 以严格 C11（`-std=c11 -Wall -Wextra -Werror -Wswitch-enum`）编译运行，逐字节对账 Q-01（69,407B）与 Q-02 双黄金轨迹，实测 50,000 行 C11 窗口视图上界与四方池归零，退休 `R-03`。
- **进度量 `m02_missing_checks(down)` 3 项清单**：
  1. `src/ui_native/` `basis_ui_select_root` 与 `scripts/check-ui-abi.py`（`moonbit_init=1`、全量 `#borrow`）通过；
  2. `platforms/shared/basis_ui_{wire,host}.{h,c}` 严格 C11 支持 Q-02 新视图/指令/变长上行事件与全量负向解码校验通过；
  3. `scripts/test-ui-native.sh --c11-only` 双黄金轨迹（Q-01 + Q-02）逐字节对账、50,000 行窗口上界与四方池归零全部通过。
- **验收命令**：`bash scripts/test-ui-native.sh --c11-only`、三后端 `bash scripts/test-moon.sh`、`update-mbti.sh` 零漂移、`moon fmt --check`、Phase 1 锁定路径与 `.deps/*` 零改动检查。
- **初始步划分**：`M-02 / Step 1`（单步交付并标 `待审`）。

### M-03 · 独立 iOS UIKit 宿主 `platforms/ios_ui/` 扩展与双 SDK Simulator XCTest
- **可观察结果**：`platforms/ios_ui/` 实现真实 `UIScrollView`（保护 `bounds.origin`）、`UITextField`/`UITextView`（`markedTextRange`、`UITextContentTypeOneTimeCode`、去回声、版本围栏、重排原地保活焦点与组合串）及混合卡片虚拟列表；双 SDK（`iphoneos`+`iphonesimulator`）零警告构建、`_moonbit_init == 1`；Simulator XCTest 跑通 Q-01 + Q-02 双黄金轨迹真实 `UIView` 回读对账、1,000/50,000 行视图常数上界、拼音组合中重排/变高/滚出再滚回零丢失与 ARC/CoreText 零泄漏，退休 `R-04`。
- **进度量 `m03_missing_checks(down)` 3 项清单**：
  1. `platforms/ios_ui/` `UIScrollView` + `UITextField`/`UITextView` 宿主扩展在 `iphoneos` + `iphonesimulator` 双 SDK 零警告构建且 `_moonbit_init == 1`；
  2. `BasisUIHostTests` + `scripts/test-ios-ui.sh` 完成 Q-01 与 Q-02 双黄金轨迹真实 `UIView` 回读逐字节对账（独立前缀无 Phase 1 冲突）；
  3. `BasisUIHostTests` 实证 1,000/50,000 行真实 `UIView` 常数上界、`bounds.origin` 零误重置、拼音组合输入中重排/变高/滚出再滚回零丢失与四方池/视图表归零。
- **验收命令**：`bash scripts/test-ios-ui.sh`、`bash scripts/test-ui-native.sh`、三后端 `bash scripts/test-moon.sh`、`moon fmt --check`、Phase 1 锁定路径与 `.deps/*` 零改动检查。
- **初始步划分**：`M-03 / Step 1`（单步交付并标 `待审`）。

### M-04 · 独立 Android Views 宿主 `platforms/android_ui/` 扩展、草稿 PR API 35 核验与合入 `main`
- **可观察结果**：`platforms/android_ui/` 实现真实原生滚动容器与单/多行 `EditText`（`ComposingSpan` + `SpanWatcher`、`MeasureSpec.EXACTLY`、最小化 `requestLayout` 遍历计数、`smsOTPCode`、焦点保活重排），本地 JNI/Clang 全绿且远端 GitHub Actions `ubuntu-24.04` API 35 模拟器实跑双 ABI `.so`、JVM 单测与真实 View 自动化测试（含 Q-01 + Q-02 双黄金轨迹对账与 50,000 行上界），退休 `R-05`；合并最新 `origin/main`（非 rebase）、本机完整 `bash scripts/ci.sh` 全绿、三平台 CI 全绿后 `gh pr merge --merge`（不删分支）合入 `origin/main`。
- **进度量 `m04_missing_checks(down)` 4 项清单**：
  1. `platforms/android_ui/` + `scripts/check-ui-jni.py` + `scripts/build-android-ui.sh` 扩展落地，本地 `check-ui-jni.py`、严格 Clang 编译 `bridge_ui.c` 与 `scripts/test-ui-native.sh` 全绿；
  2. 草稿 PR 远端 GitHub Actions `ubuntu-24.04` API 35 模拟器作业（及 `ubuntu-latest`/`macos-latest`）全绿，双 ABI `.so` 单 `moonbit_init`、JVM+API 35 测试全过、Q-01/Q-02 双黄金轨迹精确对账与 `requestLayout`/窗口上界/组合输入达标（退休 `R-05`）；
  3. 合并最新 `origin/main`（非 rebase），本机完整 `bash scripts/ci.sh`（7/7 阶段含 `test-host-failures.sh`）零警告全绿；
  4. PR 转正并确认针对最终提交的三平台 CI 全绿后 `gh pr merge composable-list-and-editor --merge`（不删分支），验收者在 `origin/main` 干净克隆上完成终验。
- **验收命令**：`python3 scripts/check-ui-jni.py`、`bash scripts/test-ui-native.sh`、`bash scripts/ci.sh`（本机与 `origin/main` 干净克隆）、`gh pr checks composable-list-and-editor --watch`、`gh pr view composable-list-and-editor`。
- **初始步划分**：
  - `M-04 / Step 1`：实现 `platforms/android_ui/` 扩展与脚本更新，本地全绿后推送并开启草稿 PR，等待远端三作业（重点 `ubuntu-24.04` API 35 模拟器）全绿（`m04_missing_checks` 降至 `<= 2`，退休 `R-05`）。
  - `M-04 / Step 2`：合并最新 `origin/main`（非 rebase）、本机完整实跑 `bash scripts/ci.sh` 全绿、推送并转正 PR、确认三平台 CI 全绿后 `gh pr merge composable-list-and-editor --merge`（不删分支），标 `M-04` `待审` 交 `origin/main` 干净克隆终验。

## 7. 估算与硬预算

- **单位成本依据（来自 `d0` 实测与上一个任务 `composable-viewctx-spine` 终态实测）**：
  - 本地门禁实测中位数（`evidence/d0/unit-costs.txt`、`baseline-gates.txt`）：`ui_wire`+`ui` 三后端测试合计 `~220 ms`（native `45.8 ms` / js `114.2 ms` / wasm-gc `60.0 ms`）、C11 往返+黄金对账 `1144.4 ms`、JNI+Clang 检查 `123.0 ms`、`scripts/test-ui-native.sh`（含双 SDK iOS Simulator XCTest）`18.6 s`、全量 `bash scripts/ci.sh`（Q-01 同机干净克隆实测）`1035 s` (~17.3 min)。
  - 角色单步/单圈实测墙钟（引用 `docs/composable-viewctx-spine/retro.md#L446-L449`）：
    - 独立评审：`~5.5 min/次`（Q-01 运行期复评率 `0/7`）；
    - 工作者：非全量 CI 编码步均值 `~12 min/步`（Q-02 涉及 Fenwick/IME/双端滚动控件，保守估 `15–25 min/步`），`M-04` 含远端 Android API 35 CI 等待与本机全量 `ci.sh`（约 `30–60 min/步`）；
    - 验收者：定向干净克隆复验均值 `~6.3 min/圈`，含 `origin/main` 全量 `ci.sh` 终验约 `20–25 min`。
- **总圈数估算 `C = 8`**：
  - 基础规划：`M-01`（2 圈）+ `M-02`（1 圈）+ `M-03`（1 圈）+ `M-04`（2 圈）= `6` 圈。
  - 修复缓冲：`+2` 圈（覆盖 `M-01` 复杂状态机或 `M-03`/`M-04` 原生 IME 边界可能的 1–2 次退回补修）。
  - 下一次估算核对点：`M-01` 完成时（对照实际圈数与单步墙钟决定是否保持 `C = 8`）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量 `0 美元`）。
  - 本机 iOS Simulator 并发上限：`1`（来源：队列文档，同一时刻仅运行一个 Simulator 测试进程）。
  - 无额外时间或圈数硬限额（`C = 8` 为估算参照，非终止门槛）。
