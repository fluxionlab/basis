```text
status: 已完成
design-round: 1/3
cycle: 10/7
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: m04_missing_checks(down): 4, 3, 3, 2, 0 || 3, 1, 0 || 3, 1, 0 || 4, 2, 0
reentries: 0
next-step: 无（任务已完成）
```

# 设计文档：composable-nav-and-canvas

## 1. 背景与基线

- **任务来源**：队列文档 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v2/basis-v2.md` Q-03 正文及「各项共同约定」；任务文件 [composable-nav-and-canvas-task.md](composable-nav-and-canvas-task.md)。
- **起始 Git 基线**：
  - 隔离 worktree：`/Users/draco/Work/fluxionlab/basis/composable-nav-and-canvas`
  - 分支：`composable-nav-and-canvas`
  - 起始提交：`bc8e154`（`queue(basis-v2): mark Q-03 composable-nav-and-canvas as 修复中`；包含 Q-01 `composable-viewctx-spine` 与 Q-02 `composable-list-and-editor` 合并提交 `cbbe627`）
  - 工作树状态：干净（仅新增本任务文档目录 `docs/composable-nav-and-canvas/`）
  - 上游只读依赖与工具链：`moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`；本地只读 `.deps/delta = fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`、`dirty=0`；`.deps/layout = c36d709db611daa51ce74a2422cce39eb9185dd3`、`dirty=0`；`.deps/locus = bb7d9189293deb9def8e8677265867bb1a46705d`、`dirty=0`（注：`.github/workflows/ci.yml` 锁定 `layout = aa7a0a92`、`locus = 116f929f`，调用上游 API 须同时兼容本地与 CI 锁定版本）。
- **基线测试实测结果**（证据：`evidence/d0/baseline-c11.txt`、`evidence/d0/baseline-ui-native.txt`、`evidence/d0/unit-costs.txt`）：
  - 三后端 `moon check --deny-warn` 全绿（`1s`）。
  - `bash scripts/test-ui-native.sh --c11-only` 全绿（`8s`）：`ui_native ABI passed: moonbit_init=1 exports=8 callbacks=5`，C11 常规与 ASan+UBSan 均通过，Q-01（15 步，`69,407B`）与 Q-02（18 步，`422,892B`）黄金轨迹 `exact_match=1`。
  - `bash scripts/test-ui-native.sh` 完整通过（`21s`）：Android UI JNI 严格检查通过，双 SDK（`iphoneos` + `iphonesimulator`）零警告、`moonbit_init=1`、`BasisUIHostTests` `8/8` 通过，iOS UIView 回读双黄金轨迹 `exact_match=1`。
- **立项期最小验证实验**（证据：`evidence/d0/exp-e01-e02.txt`、`evidence/d1/exp-e03.txt`）：
  - `E-01`（真实 `.deps/delta` + `.deps/locus` 三后端 `native`/`js`/`wasm-gc`）：实证 `@locus.render_frame_wire` + `@locus.decode_frame` 的空闲帧 `is_noop() == true`、末图元移除 `has_damage() && !has_ops() && !is_noop()`、半透明移动单次脏区并集裁剪重放与全量重绘逐像素 100% 相等，以及双活跃指针 + 指针捕获未释放状态下按 `Cancel -> release_pointer_capture -> pointer_leave_viewport -> remove_pointer -> router.dispose() -> scene.dispose() -> drain_retired_shaped_texts()` 清理后双 `is_strictly_clean() == true` 且文本池 `live == 0`。
  - `E-02`（真实 `.deps/delta` + `.deps/layout` + `.deps/locus` 三后端 `native`/`js`/`wasm-gc`）：实证 `font_scale` 变化经 `bind_text` + `engine.invalidate_text_measurement(node)` 触发精确重测量（`h1=22.5 -> h2=33.5`）；详情页 pop `Commit` 后移入 `departing` 摘除布局子列表，在模拟拒帧期间保持未销毁（`disposals == 0`），宿主确认后精确销毁一次（`disposals == 1`），无下一帧直接退出后 `@delta`/`@layout` `is_clean() == true`、`@locus` 双 `is_strictly_clean() == true` 且文本池 `live == 0`。
  - `E-03`（`d1` 再设计真实 `.deps/delta` + `.deps/layout` + `.deps/locus` 三后端 `native`/`js`/`wasm-gc`）：`E-03a` 实证 `SetCanvasFrame` 携带完整有序去重 `active_text_ids` 且严格分离 Party 1（`layout_held`）与 Party 2（`view_or_scene_held`）后，局部脏区帧省略未相交 `DrawTextRun` 仍零提前释放、活画布删除自测文字并经历拒帧后仍存活直至确认帧才物理释放、删除 `@layout` 共享文字时不重复释放 `layout_held` 且最终 `pool.is_clean() == true`；`E-03b` 实证 `reconnect` 仅销毁 `departing` 叠层而 100% 保留活跃详情页与内嵌画布，同步取消旧宿主活跃指针并解绑/排空旧池 `ShapedTextId` 至 `old_pool`（`old_pool.is_clean() == true`），新池重塑零跨池复用，最终直接 `dispose()` 全部 `is_strictly_clean() == true` 且双池归零。

## 2. 目标与完成定义

| 任务要求 | 承重核心目标 | 确立方式 |
|---|---|---|
| 核心目标 1（导航栈/底部抽屉/环境信号/多实例 `@locus` 画布四端一致） | 核心目标 1 | 契约 `K-1`（三后端同构 + C11 + iOS Simulator XCTest + Android API 35 模拟器执行 Q-03 复合蓝图 19 步黄金轨迹、同步触摸仲裁、持久背板增量 vs 全量逐像素对照与虚拟无障碍测试） |
| 核心目标 2（卸载及无下一帧退出严格零泄漏） | 核心目标 2 | 契约 `K-2`（详情页/抽屉/多实例画布确认返回与带活跃多指/捕获的无下一帧直接退出后验证 `@delta`/`@layout` `is_clean()`、`@locus` `SceneGraph`/`PointerRouter` `is_strictly_clean()`、四方文本池与原生视图/CF/JNI/背板归零 + ASan/UBSan） |
| 核心目标 3（既有回归保全与三平台 CI 全绿合入 `main`） | 核心目标 3 | 契约 `K-3`（Phase 1 锁定路径 `0` 改动、Q-01 15 步 & Q-02 18 步黄金零退化、本机 `bash scripts/ci.sh` 7/7 零警告、GitHub Actions 三平台全绿合并 `origin/main` 与 `origin/main` 干净克隆终验） |
| `R-01`（协议与同步仲裁 ABI 扩展） | 1、2 | `src/ui_wire/` 三后端编解码与负向变异测试 + C11 `basis_ui_wire` 严格校验 + `scripts/check-ui-abi.py` + `scripts/check-ui-jni.py` |
| `R-02`（`navigation_stack`/`bottom_sheet`/环境信号） | 1、2 | `src/ui/` 三后端单元测试（事务号取消/提交/去重/拒帧/重连/读屏遮罩/焦点恢复/`keyboard_inset`/`font_scale`/触觉）+ `K-1` + `K-2` |
| `R-03`（多实例 `@locus` `canvas_view`） | 1、2 | `src/ui/` 三后端测试（双实例画布、同步仲裁三比特、多指滚动抢占释放、`is_noop()` 跳过、末图元擦除、背板丢失重绘、虚拟无障碍与双 `is_strictly_clean()`）+ `K-1` + `K-2` |
| `R-04`（复合蓝图、`ui_native`、C11 宿主与黄金轨迹） | 1、2 | `nav_canvas_golden_root` 非注释 `ignore(` 为 `0` + `scripts/check-ui-nav-canvas-golden.py`（含负向变异资格化）+ `scripts/test-ui-native.sh --c11-only`（含 ASan/UBSan） |
| `R-05`（独立 iOS UIKit 宿主与 Simulator XCTest） | 1、2 | `scripts/test-ios-ui.sh`（双 SDK、`_moonbit_init == 1`、`BasisUIHostTests` 全绿 + 三份黄金 JSON 回读对账） |
| `R-06`（独立 Android Views 宿主与 API 35 模拟器测试） | 1、2 | 本机 `scripts/check-ui-jni.py` + Clang 严格编译；远端 `ubuntu-24.04` API 35 `scripts/build-android-ui.sh test`（双 ABI `.so`、单 `moonbit_init`、JVM 单测、真实 View/Bitmap/`AccessibilityNodeProvider` 自动化测试 + 三份黄金 JSON 对账） |
| `R-07`（Phase 1 隔离与代码规范） | 3 | `git diff` 锁定路径检查（`locked_violations == 0`）、`.deps/*` 洁净检查、`moon fmt --check`、`bash scripts/update-mbti.sh` 零漂移、`moon check --deny-warn` 三后端 |
| `R-08`（合入 `main` 与干净克隆终验） | 3 | `git merge --no-edit origin/main` + `bash scripts/ci.sh` + PR 三平台 CI 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆终验 |

**完成定义**：核心目标 1–3 的契约（`K-1`、`K-2`、`K-3`）全部通过，全部风险（`R-01..R-05`）退休，全部里程碑（`M-01..M-04`）状态为 `已完成`。无对编号要求的放宽或取舍。

## 3. 决定登记

### D-01 · 通用线协议向后兼容扩展与同步画布指针仲裁 C-ABI
- **结论**：
  1. `ViewKind` 在既有 `1..10` 后追加 `11 = NavigationStack`、`12 = BottomSheet`、`13 = CanvasView`；`A11yRole` 在 `0..7` 后追加 `8 = Canvas`、`9 = Adjustable`、`10 = Sheet`。
  2. 下行 `DownlinkOp` 在既有 `1..11` 后追加四条 Phase 2 指令（严格维持 8 字节对齐小端与四阶段提交序 `0:Create -> 1:Topology -> 2:Props/Layout/Canvas/Haptic -> 3:Destroy`）：
     - `12 = SetNavOverlayProps`（32B 定长：`view_id`, `active_page_view_id`, `transaction_id`, `flags` [bit0=`MODAL_A11Y_ISOLATE`, bit1=`RESTORE_FOCUS`, bit2=`SHEET_OPEN`, 其余须 0], `progress : f64 ∈ [0,1]`）。
     - `13 = SetCanvasFrame`（变长 8B 对齐：`view_id : i32`, `canvas_flags : i32` [bit0=`FULL_REDRAW`, 其余须 0], `logical_width > 0`, `logical_height > 0`, `scale > 0`, `active_text_count : i32 >= 0`, `wire_len : i32` [`0` 表示仅同步 `active_text_ids` 无需重绘，否则须 `>= 24 && wire_len % 8 == 0`], 紧跟 `active_text_count` 个严格升序去重的 `ShapedTextId` [`1..2147483647`] + `0/4B` 零填充至 8B 边界 + `wire_len` 字节原始 `@locus` wire v1 帧载荷 [头 flags 允许 `0` 或 `WIRE_FLAG_PIXEL_SNAPPED(1)`，且其中每条 `DrawTextRun(shaped_text > 0)` 的 ID 均须属于 `active_text_ids`]；当 `!is_noop() || full_redraw || active_text_ids_changed` 时发射，包含 `has_damage() && !has_ops()` 末图元擦除帧与隐藏/离屏文本退役帧）。
     - **四方文本池阶段 A / B / C 规则（与 `SetShapedText` 对称，严禁混用 Party 1 与 Party 2）**：
       - **Phase A（提交前校验）**：对帧内所有 `SetShapedText.shaped_text_id > 0` 与所有 `SetCanvasFrame.active_text_ids` 逐项 `stage_candidate(id)`（任一失败原子回滚全部 `cancel_candidate` 并拒帧）。
       - **Phase B（确认提交）**：对每条 `SetCanvasFrame`，按「**先 acquire 全部新 `active_text_ids`（Party 2 `view_or_scene_held`），再 retire 全部旧 `canvas_view.held_text_ids`（Party 2 `view_retire`）**」替换 `canvas_view.held_text_ids`（保证局部脏区省略未相交 `DrawTextRun` 或 `A -> B -> A` 时 `view_or_scene_held` 永不归零提前释放，活画布删改文字时精确释放被移除 ID）；`DestroyView(canvas_view)` 或宿主 `destroy_views()` 时逐项 `view_retire` 并清空 `held_text_ids`。
       - **Phase C（提交收尾/拒帧回滚）**：提交成功 `end_candidate`；拒帧 `cancel_candidate` 且 `canvas_view.held_text_ids` 原样保留。
       - **Party 1（`layout_held`）与 Party 2（`view_or_scene_held`）释放边界**：`TextMeasurer::release` / `basis_ui_retire` 仅用于释放 Party 1；`@layout` 节点测量的共享文本由 `@layout` 独占释放 Party 1，画布自身直接调用 `TextMeasurer::measure` 测量的文本记录在 `canvas_layout_held` 集合，仅在 `scene.drain_retired_shaped_texts()`（或 `reconnect`/`dispose`）命中该集合时移除并调用一次 `measurer.release(id)`，绝不重复释放 `@layout` 持有的 Party 1，也绝不用 `basis_ui_retire` 代替宿主 Party 2 `view_retire`。
     - `14 = SetCanvasA11yNodes`（变长 8B 对齐：`view_id`, `node_count >= 0` + `node_count` 条虚拟无障碍子节点记录，每条含 `item_id > 0`, `role`, `actions_mask` [bit0=Activate, bit1=Increment, bit2=Decrement, bit3=Delete], `reserved=0`, `x/y/w/h : f64`, `label_units`, `value_units`, UTF-16LE `label` + `value` + 0-pad）。
     - `15 = TriggerHaptic`（24B 定长：`view_id >= 0`, `haptic_kind ∈ 1..7`, `haptic_seq > 0`, `reserved = 0`；拒帧重发同 `haptic_seq` 时宿主按 `last_haptic_seq` 去重不重复触发）。
  3. 上行 `UplinkKind` 保持 `1..10` 100% 向后兼容：
     - `7 = EnvironmentChanged` 双向支持 88B（既有格式，隐含 `keyboard_inset = 0.0`, `font_scale = 1.0`）与 104B（尾部追加有限 `keyboard_inset >= 0.0` 与有限 `font_scale ∈ (0.0, 8.0]`）；编码时若两者为 `(0.0, 1.0)` 仍编 88B 以保证 Q-01/Q-02 既有测试字节不变，否则编 104B。
     - 追加 `11 = NavTransaction`（48B：`aux = phase ∈ {1=Start, 2=Progress, 3=Cancel, 4=Commit}`, `transaction_id > 0`, `reserved = 0`, `progress ∈ [0.0, 1.0]`）、`12 = CanvasA11yAction`（40B：`aux = action ∈ {1=Activate, 2=Increment, 3=Decrement, 4=Delete}`, `item_id > 0`, `reserved = 0`）、`13 = CanvasBackingLost`（32B：`aux = 0`）。
  4. 新增同步画布指针仲裁 C-ABI：`basis_ui_canvas_pointer(instance, host_gen, view_id, pointer_id, kind, x, y) -> Int32`（`kind ∈ {1=Down, 2=Move, 3=Up, 4=Cancel}`），在原生触摸回调返回前同步返回 `-1`（非法/过期）或三比特位掩码 `CONSUMED(1) | CAPTURED(2) | PREVENT_PARENT(4)`，Android JNI 通过 `nativeCanvasPointer` 直连，绝不延后至 VSync。
- **理由**：在不改动任何 Q-01/Q-02 协议常量与 Golden 字节布局的前提下，直接复用 `@locus` 原生 8B 对齐线格式零拷贝透传，同时满足触摸回调同步仲裁硬约束。
- **证据位置**：`src/ui_wire/codec.mbt`、`platforms/shared/basis_ui_wire.{h,c}`、`src/ui_native/entry.mbt`、`evidence/d0/exp-e01-e02.txt`、`evidence/d1/exp-e03.txt`（`E-03a`）。
- **被否的替代方案**：
  - 将画布指针事件塞入普通 `enqueue_event` 等下一帧 `flush` 再回传仲裁：被否，违反「在原生触摸回调返回前同步仲裁」硬要求，Android 父容器无法在 `onTouchEvent` 当场调用 `requestDisallowInterceptTouchEvent`。
  - 破坏性修改 `EnvironmentChanged` 固定长度为 104B：被否，会破坏 Q-01/Q-02 既有 `wire_test.mbt` 与 `basis_ui_roundtrip.c` 88B 长度断言。
- **返工后果**：若协议字段/对齐/兼容策略错误，需同步返工 `src/ui_wire`、C11、iOS、Android 四层编解码。

### D-02 · `navigation_stack` 与 `bottom_sheet` 事务状态机及 `departing` 确认卸载握手
- **结论**：
  - 提供零 `ignore(...)` 级联构建器 `navigation_stack(ctx, controller~, root~)` 与 `bottom_sheet(ctx, controller~)`，以 `.mount() -> Unit` / `.handle() -> ViewHandle` 终结；所有用户回调存入 `Ref[Option[...]]` 并在 `OwnerScope::on_cleanup` 置 `None`。
  - 每次 `push(key, render)` / `open(render)` 经 `rt.try_create_child_scope(owner=container_scope)` 创建独立子作用域；压栈后为下层页面下发 `NAV_FLAG_MODAL_A11Y_ISOLATE`，阻止下层读屏可达性与误交互。
  - 每个可交互叠层容器独立维护按 `host_gen` 单调递增的 `last_tx`（`reconnect` 时清零 `last_tx` 与未完成手势 `active_tx = 0, progress = 0.0`）：
    - `Start(tx)` 仅在可弹出且 `active_tx == 0 && tx > last_tx` 时接受；
    - `Progress(tx, p)` 仅在 `active_tx == tx` 时更新 `progress` 且仅发 `SetNavOverlayProps`（0 次布局重算与文本重测量）；
    - `Cancel(tx)` 仅在 `active_tx == tx` 时复位 `active_tx = 0, progress = 0.0`，100% 保留页面作用域、未提交输入与内嵌画布状态，后续同 `tx` 重复回调被丢弃；
    - `Commit(tx)` 或程序化 `pop()` / `dismiss()` 立即将目标页面/抽屉移入 `departing_overlays`（从活跃子槽位与布局树摘除、取消其子树内所有画布活跃指针、清除 `MODAL_A11Y_ISOLATE` 并置 `RESTORE_FOCUS`），**延迟至宿主确认下行帧后在 `on_frame_accepted` 精确 `dispose()` 一次**；若该帧被拒绝则随 `FLAG_FULL_SYNC` 重试并在最终确认时销毁一次。
  - **严格区分 `UiApp::reconnect` 与 `UiApp::dispose` 的生命周期语义**：
    - **`UiApp::reconnect`（保留活跃页面与抽屉状态）**：Pre-pass 0 **仅销毁**待确认的 `departing_overlays`（及 `departing` 虚拟列表行），**绝不销毁**当前活跃的 `navigation_stack` 压栈页面与已打开的 `bottom_sheet`；对所有存活叠层重置 `last_tx = 0, active_tx = 0, progress = 0.0`，清空旧宿主未完成手势；对存活画布执行 `D-04` 换池与指针清理流程，随后以 `FLAG_FULL_SYNC` 在新宿主全量重物化存活页面、抽屉与画布。
    - **`UiApp::dispose`（终态彻底卸载，含无下一帧直接退出）**：立即销毁全部 `departing_overlays` 以及 `root_scope`（级联触发所有活跃页面、抽屉、虚拟列表与画布的 `on_cleanup`），并向 `measurer` 排空所有剩余 `canvas_layout_held` 与 `@layout` 退役句柄，确保全层 `disposals == 1`、`is_clean()` 与 `@locus` 双 `is_strictly_clean()`。
- **理由**：与 Q-02 `virtual_list` `departing` 握手及 Phase 1 `Navigation::confirm` 保持统一所有权模型，同时严格保证宿主重连保活活跃页面、终态销毁零残留。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`（`E-02`）、`evidence/d1/exp-e03.txt`（`E-03b`）、`src/app/navigation.mbt`、`src/ui/core.mbt`。
- **被否的替代方案**：在 `Commit` 事件回调内立即 `OwnerScope::dispose()`：被否，宿主拒帧时将丢失待确认页面同步状态，且与 `FourPartyTextPool` 待确认帧生命周期冲突。
- **返工后果**：若生命周期握手缺失，会导致拒帧恢复或无下一帧销毁路径泄漏 `@delta` 作用域、`@locus` 场景图或文本池条目。

### D-03 · 完整响应式环境信号原子批处理与动态字号测量失效
- **结论**：
  - 在 `UiCore` 增加 `keyboard_inset : @delta.Atom[Double]`（默认 `0.0`）、`font_scale : @delta.Atom[Double]`（默认 `1.0`）与 `pending_haptics`（带单调 `haptic_seq`），在 `ViewCtx` 暴露 `keyboard_inset()`、`font_scale()`、`trigger_haptic(HapticKind)`（同步兼容 `UiApp::mount`/`reconnect` 可选参数 `keyboard_inset?`、`font_scale?`）。
  - 单条 `EnvironmentChanged` 在 `rt.batch(...)` 中原子写入全部 7 项环境信号（`viewport_w`、`viewport_h`、`scale_factor`、`dark_mode`、`safe_area`、`keyboard_inset`、`font_scale`）。
  - `text(...)` / `button(...)` 的文本测量闭包使用 `base_font_size * core.font_scale.get()`；当 `font_scale` 变化时，协调器遍历全部文本节点显式调用 `engine.invalidate_text_measurement(node)` 并标脏所有 `text_input` 字号，确保增量求解与从头计算完全一致。
- **理由**：防止旋转、键盘弹出、安全区与动态字号同变时产生中间态撕裂或漏掉文本重测量。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`（`E-02`）、`.deps/layout/src/pkg.generated.mbti`。
- **被否的替代方案**：仅更新 `font_scale` Atom 而不调用 `invalidate_text_measurement`：被否，当某些只读静态文本节点未重新生成字符串时，显式失效可保证同一资源池下必获最新段落度量。
- **返工后果**：动态字号变化后布局框与实际绘制字号不一致，导致截断或错位。

### D-04 · 多实例 `@locus` `canvas_view`、跨端单次脏区并集裁剪重放与像素对账口径
- **结论**：
  - `src/ui/moon.pkg` 引入只读上游 `"fluxionlab/locus"`，仅使用本地与 CI 锁定 SHA `116f929f` 共有的稳定公开 API（见 `src/app/canvas.mbt`、`src/upstream_contract_test.mbt` 验证集合）。
  - 每个 `canvas_view` 持有独立 `@locus.SceneGraph`、`@locus.PointerRouter`、`@locus.WireEncoder`、按指针跟踪的 `prevent_parent_pointers` 集合、画布自测文本 Party 1 追踪表 `canvas_layout_held` 及虚拟无障碍元素表：
    - **活跃帧退役与 `on_cleanup` 边界**：每次编码前从 `scene.drain_retired_shaped_texts()` 取出的 ID 仅当命中 `canvas_layout_held` 时移出并向当前 `measurer.release(id)` 释放 Party 1（共享自 `@layout` 的 ID 绝不由此处释放）；Party 2 由 `SetCanvasFrame.active_text_ids` 与 `DestroyView` 在宿主侧严格配对 `view_acquire`/`view_retire`。`on_cleanup` 先把所有回调槽位置 `None`，再对全部活跃指针依次执行 `Cancel -> release_pointer_capture -> pointer_leave_viewport -> remove_pointer`，随后 `router.dispose()`、`scene.dispose()`、`scene.drain_retired_shaped_texts()`，将剩余 `canvas_layout_held` 记入 `core.pending_canvas_layout_releases`（于本次 `flush` 或 `dispose` 向 `measurer.release` 结清），确保 `router.diagnostics().is_strictly_clean() && scene.diagnostics().is_strictly_clean()`。
    - **存活画布的 `UiApp::reconnect(new_host_gen, ..., old_measurer)` 换池与指针清理流程**：
      1. 取消并清除旧宿主遗留的全部活跃指针（`Cancel -> release_pointer_capture -> pointer_leave_viewport -> remove_pointer`，清空 `active_pointers` 与 `prevent_parent_pointers`），使 `PointerRouter` 以 `0` 指针/`0` 捕获进入新宿主；
      2. 对场景中全部持有 `ShapedTextId` 的节点显式清空（`set_shaped_text(node, ShapedTextId::none())`），排空 `scene.drain_retired_shaped_texts()`，将全部 `canvas_layout_held` ID 向 `old_measurer.release(id)` 结清（确保旧池 `old_pool.is_clean() == true`，零旧句柄跨池）；
      3. 标记画布文本节点在新宿主首次 `flush(new_measurer, ...)` 时用新池重塑，并调用 `scene.mark_full_viewport_dirty()` 与置 `canvas_pending_full_redraw = true`；
      4. 下一次 `flush` 对新宿主发射 `FLAG_FULL_SYNC` + `SetCanvasFrame(FULL_REDRAW, active_text_ids=新池 ID 集合, wire_bytes)`。
  - 在 `platforms/shared/basis_ui_canvas.{h,c}` 实现可移植 C11 `@locus` wire v1 严格解码器（校验 magic/version/flags ∈ `{0, 1}`/alignment/bounds/stack balance 及 `DrawTextRun.shaped_text ∈ active_text_ids`）与持久 RGBA8 软件背板渲染器，供 C11 宿主及 iOS/Android 共享解码；四端（`VirtualMobileHost`、C11、iOS `CGBitmapContext`、Android `Bitmap`+`Canvas`）统一实现单次脏区并集裁剪清屏重放：
    1. 尺寸/比例变化、`CANVAS_FLAG_FULL_REDRAW`、拒帧后重试或 `CanvasBackingLost` 时全量重建/清空持久背板并 `mark_full_viewport_dirty()`；
    2. `is_noop()` 且 `active_text_ids` 未变化时不发射 `SetCanvasFrame`；`has_damage() && !has_ops()` 末图元擦除帧正常发射并清零脏区并集；仅 `active_text_ids` 变化且 `is_noop()` 时发射 `wire_len == 0` 同步帧更新宿主 Party 2 持有集；
    3. 每端均将「增量脏区并集重放背板」与「同状态全视口重绘背板」做**逐像素 bit-exact 0 误差比对**（含半透明叠加）；跨四端黄金轨迹对账在轴对齐像素网格（`DisplayListConfig::with_pixel_snap(scale)`）下比对状态、几何、虚拟无障碍元素、关键探针像素 RGBA8 与清零状态，规避不同 2D 引擎（CoreGraphics vs Skia）对非整数半透明抗锯齿的 1-bit 舍入漂移。
- **理由**：既保证四方文本池在局部脏区/删改/拒帧/换池下零提前释放且零泄漏，又保证单端增量脏区重放（含半透明重叠）100% 严格等价全量重绘与四端黄金确定性对账。
- **证据位置**：`evidence/d0/exp-e01-e02.txt`（`E-01`）、`evidence/d1/exp-e03.txt`（`E-03a`、`E-03b`）、`platforms/shared/canvas.c`、`docs/mobile-architecture-overview.md` 第 4 节。
- **被否的替代方案**：在 iOS 与 Android 各自手写独立的 `@locus` 二进制解码器：被否，多副本漂移高风险；改为共享经过 ASan/UBSan + `-Wall -Wextra -Werror` 验证的 `platforms/shared/basis_ui_canvas.{h,c}` 解码层（iOS 直接调 C，Android 经 JNI 或共享确定性解码校验）。
- **返工后果**：若各端解码或脏区清屏不一致，会导致半透明重叠变暗、末图元残留或跨端黄金对账失败。

### D-05 · Q-03 完整复合多页面蓝图（`nav_canvas_golden_root`）与 19 步黄金轨迹
- **结论**：
  - 在 `src/ui/nav_canvas_demo.mbt`（0 处非注释 `ignore(`）构造 Q-03 要求的复合蓝图：「主列表页（响应式环境栏 + `Search Input` 可编辑搜索框 + `virtual_list` 卡片列表）→ 点击推入详情页（未提交备注 `text_field` + 外层 `scroll_view` 内嵌可拖拽多指 `@locus` 矢量图表主画布 `Chart Canvas` 与独立第二实例 `Mini Sparkline Canvas` + `bottom_sheet` 底部操作抽屉）」。
  - 建立 `reference/nav_canvas_golden_trajectory.json`（19 步覆盖编辑 → 滚动 → 推入详情页 → 备注编辑 → 抽屉打开/拖拽取消/拖拽提交 → 侧滑返回半途取消保活 → 拖拽图表触发多指与父滚动抢占 → 空白区允许父滚动 → 画布虚拟无障碍 `Increment` 动作 → 画布空闲 `is_noop()` 跳过 → 删除图表末个图元清屏 → 旋转/软键盘/动态字号/深色/安全区原子同变 → `CanvasBackingLost` 恢复 → 确认返回遇拒帧重同步卸载详情页 → 重推入并换池重连 → 持多指捕获+打开抽屉无下一帧直接 `dispose()`）与负向变异资格化校验脚本 `scripts/check-ui-nav-canvas-golden.py`。
  - `src/ui_native/entry.mbt` 的 `select_root` 新增 `3 = nav_canvas_golden_root`（既有 `0/1/2` 不变）。
- **理由**：延续 Q-01 与 Q-02 已验证高效的四端单一权威黄金对账体系。
- **证据位置**：`scripts/check-ui-list-editor-golden.py`、`src/ui/list_editor_golden.mbt`、`docs/composable-list-and-editor/retro.md`。
- **被否的替代方案**：四端各自手写不同的演示页面与断言：被否，无法保证 Q-03 验收约束 1 的「同一份交错轨迹四端状态与像素/几何完全一致」。
- **返工后果**：四端测试口径分叉，掩盖跨边界字段丢失或坐标偏移。

### D-06 · 双端独立宿主隔离（`platforms/ios_ui/` 与 `platforms/android_ui/`）
- **结论**：
  - Phase 2 全部新增原生宿主代码严格留在 `platforms/shared/basis_ui_*.{h,c}`、`platforms/ios_ui/`、`platforms/android_ui/` 与 `scripts/*ui*`，零改动任何 Phase 1 锁定目录与门禁脚本。
  - iOS `BasisUINavStackView` / `BasisUIBottomSheetView` 使用 `accessibilityElementsHidden` + `accessibilityViewIsModal` + `UIAccessibilityScreenChangedNotification` 实现读屏隔离与恢复；`BasisUICanvasView` 在 `touchesBegan/Moved/Ended/Cancelled` 同步调用 `basis_ui_canvas_pointer` 并动态同步祖先 `BasisUIScrollView.scrollView.scrollEnabled`，用 `CGBitmapContext` 持久背板单次脏区并集重放，用稳定 `UIAccessibilityElement` 暴露虚拟子元素与自定义动作。
  - Android `NavStackNodeView` / `BottomSheetNodeView` 使用 `IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS` / `IMPORTANT_FOR_ACCESSIBILITY_YES` 与焦点恢复实现 TalkBack 隔离与恢复，支持 Predictive Back `NavTransaction`；`CanvasNodeView` 在 `onTouchEvent` 返回前同步调用 `UiNative.nativeCanvasPointer` 并当场调用 `getParent().requestDisallowInterceptTouchEvent(...)`，用持久 `Bitmap` + `Canvas` 单次脏区并集 `PorterDuff.Mode.CLEAR` 重放，用 `AccessibilityNodeProvider` 暴露画布虚拟无障碍子元素给 TalkBack，`detachFromHost` 立即 `recycle()` 位图；Android 第三份黄金 JSON 沿用 gzip+base64 logcat 分片通道防止长日志截断。
- **理由**：与 `scripts/check-jni.py`、`scripts/AndroidOwners.java`、`scripts/test-ios.sh`、`scripts/check-canvas.py` 100% 零冲突。
- **证据位置**：`scripts/test-ios-ui.sh`、`scripts/build-android-ui.sh`、`scripts/check-ui-jni.py`。
- **被否的替代方案**：修改 `platforms/ios/` 或 `platforms/android/` 既有 Phase 1 工程：被否，违反「各项共同约定」与 `R-07` 硬约束。
- **返工后果**：触发 Phase 1 白名单门禁失败。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与预设分支 | 状态 |
|---|---|---|---|---|
| R-01 | `@locus` `render_frame_wire` 在空闲/末图元擦除/半透明脏区并集重放的像素一致性，及双活跃指针+捕获下强制卸载能否使 `SceneGraph`/`PointerRouter` 双 `is_strictly_clean()` | `D-01`、`D-04` | 立项期义务：在真实 `.deps/delta` + `.deps/locus` 上运行三后端实验 `E-01`（证据：`evidence/d0/exp-e01-e02.txt`，全部通过） | 已退休（`d0`） |
| R-02 | `navigation_stack` 弹出页 `departing` 延迟销毁在拒帧/重连下的单次销毁语义，及 `font_scale` 变化后 `@layout` `invalidate_text_measurement` 触发重测量行为 | `D-02`、`D-03` | 立项期义务：在真实 `.deps/delta` + `.deps/layout` + `.deps/locus` 上运行三后端实验 `E-02`（证据：`evidence/d0/exp-e01-e02.txt`，全部通过） | 已退休（`d0`） |
| R-03 | 本地 `.deps/locus` (`bb7d9189`) 与 CI 锁定 `.deps/locus` (`116f929f`) 之间是否存在新调用 API 签名差异 | `D-04` | 消除里程碑：`M-01` 仅调用 `src/app/canvas.mbt` 与 `src/upstream_contract_test.mbt` 已验证 API；`M-04` 经草稿 PR 在 GitHub Actions `ubuntu-latest` / `macos-latest` / `ubuntu-24.04` 实测锁定 SHA 编译全绿。分支：若 CI 锁定版缺少某辅助方法，立即切换为两版共有的基础 API，不触碰 `.github/workflows/ci.yml` 或 `.deps/locus` | 已退休（`c9`） |
| R-04 | iOS `CGBitmapContext` 持久背板 + 祖先 `UIScrollView` 同步手势抢占 + `UIAccessibilityElement` 虚拟子元素在双 SDK 与 Simulator XCTest 下的确定性回读与 `CF` 零泄漏 | `D-04`、`D-06` | 消除里程碑：`M-03` 在 `scripts/test-ios-ui.sh` 实测双 SDK 构建、增量 vs 全量逐像素比对、多指抢占/恢复与 19 步黄金对账。分支：若 `UIScrollView` 在手势已开始后忽略 `scrollEnabled = NO`，辅以取消其 `panGestureRecognizer.enabled` 瞬时复位确保 100% 不误滚 | 已退休（`c8`） |
| R-05 | Android `CanvasNodeView` `Bitmap` 持久背板、`onTouchEvent` 同步 JNI 仲裁与 `requestDisallowInterceptTouchEvent`、`AccessibilityNodeProvider` 虚拟节点在 GitHub Actions `ubuntu-24.04` API 35 模拟器上的真实行为与 JNI 局部引用零泄漏 | `D-01`、`D-06` | 消除里程碑：`M-04` 在远端 `ubuntu-24.04` API 35 模拟器实跑 `scripts/build-android-ui.sh test` 与 19 步黄金对账。分支：若 API 35 `ScrollView` 在 `ACTION_DOWN` 后缓存拦截状态，在 `InnerScrollView.onInterceptTouchEvent` 中配合 `requestDisallowInterceptTouchEvent` 标志保证严格同步仲裁 | 已退休（`c9`） |

## 5. 验收契约

所有契约均为 **A 类**（外部可执行判定器），残余容忍均为 **`0`**（抄录自 Task「价值判断」）。

### K-1 · 核心目标 1（可组合导航栈、底部抽屉、环境信号与多实例 `@locus` 画布四端一致）
- **适用条件与结束依据**：在 `VirtualMobileHost`（`native`/`js`/`wasm-gc`）、C11（`basis_ui_roundtrip`）、iOS Simulator XCTest（`BasisUIHostTests`）与 Android API 35 模拟器（`BasisUIHostInstrumentedTest`）四端运行同一 19 步复合轨迹，覆盖主列表页编辑/滚动、推入详情页、抽屉拖拽取消与提交、导航侧滑取消保活、多指画布拖拽与父滚动抢占/恢复、画布虚拟无障碍动作、`is_noop()` 跳过、末图元擦除、旋转/键盘/动态字号/深色/安全区同变、`CanvasBackingLost`、拒帧重同步与重连；四端黄金 JSON 逐字节对账一致且每端增量背板 vs 全量重绘逐像素 0 误差即结束。
- **人口权威来源**：
  1. `src/ui_wire/` 与 `src/ui/` 所有测试（经 `scripts/test-moon.sh` `--outline` 全量发现与 1:1 执行核对）；
  2. `src/ui/nav_canvas_demo.mbt` 全量非注释代码（`ignore(` 计数 == `0`）；
  3. 19 步确定性轨迹全量步骤 × 四端宿主回读快照（`reference/nav_canvas_golden_trajectory.json` + `scripts/check-ui-nav-canvas-golden.py`）；
  4. iOS `BasisUIHostTests` 与 Android `BasisUIHostInstrumentedTest` 经二进制符号 / ASM 字节码全量发现的测试集合。
- **信任基**：MoonBit `1.0.0-rc2` 编译器与运行时、Apple Xcode / CoreGraphics / UIKit Simulator、Android SDK API 35 / NDK 27.2 / Skia Canvas、既有仓库门禁 `scripts/test-moon.sh` / `scripts/check-ui-abi.py` / `scripts/check-ui-jni.py`。
- **未知即失败**：任何未识别的 opcode / view kind / a11y role / uplink kind / 测试发现偏差 / 黄金 JSON 字段缺失或多余均立刻判失败（`unknown > 0` 即非零退出）。
- **残余容忍**：`0`。
- **资格化方式**：`scripts/check-ui-nav-canvas-golden.py` 在 `M-01` 交付时执行正向校验 + 负向变异资格化（篡改导航取消后作用域/输入值、篡改画布探针像素、篡改末图元擦除清屏结果、篡改多指仲裁标志、篡改未知字段，验证每项变异均被非零拒绝，还原后通过）。
- **基线真实切片运行与单位成本**（证据：`evidence/d0/unit-costs.txt`、`evidence/d0/baseline-c11.txt`、`evidence/d0/baseline-ui-native.txt`）：
  - 基线切片计数：`moon test ./src/ui_wire` + `./src/ui` 三后端全部通过（`failed=0, unknown=0`）；C11 往返 + Q-01/Q-02 黄金对账通过；iOS Simulator `8/8` 通过（新 Q-03 轨迹与组件待 `M-01..M-04` 交付）。
  - 5 样本实测中位单位成本：`moon_test_ui_wire_native = 0.035s`、`moon_test_ui_native = 0.113s`、`moon_test_ui_js = 0.250s`、`moon_test_ui_wasm_gc = 0.150s`、`check_ui_golden_q01_q02 = 0.064s`、`check_ui_jni = 0.022s`；端到端 `test-ui-native.sh --c11-only = 8s`，完整 `test-ui-native.sh`（含双 SDK iOS Simulator）`= 21s`。

### K-2 · 核心目标 2（卸载与无下一帧直接退出路径的严格零泄漏闭环）
- **适用条件与结束依据**：在详情页确认返回卸载、换池重连以及「活跃多指+指针捕获+打开抽屉」无下一帧直接 `dispose()` 路径上，三后端同构测试、C11（含 ASan+UBSan）、iOS Simulator XCTest 与 Android API 35 模拟器全部断言 `@delta`/`@layout` `is_clean() == true`、`@locus` `SceneGraph` 与 `PointerRouter` `is_strictly_clean() == true`、四方文本池 `active_count == 0 && violation_count == 0 && premature_release_count == 0`、原生视图表/CF 对象/背板/JNI 引用全部回到挂载前基线且 `nav_disposals` 精确等于提交次数。
- **人口权威来源**：全部活跃 `@delta` 作用域/绑定、`@layout` 节点、`@locus` 场景节点/监听/指针/捕获/待退役文本、四方文本池条目、宿主视图/背板/回调槽位全集（由各层诊断结构与计数器直接读取）。
- **信任基**：`@delta` `RetainedDiagnostics::is_clean()`、`@layout` `RetainedDiagnostics::is_clean()`、`@locus` `SceneGraph`/`PointerRouter` `is_strictly_clean()`、Clang ASan + UBSan、iOS `cfAllocCount == cfReleaseCount`、Android JNI `bridge_ui.c` 局部引用释放与宿主对象计数。
- **未知即失败**：任一诊断标志非真、任一存活计数 `!= 0`、任一文本池违例 `> 0`、或 ASan/UBSan 报错即失败。
- **残余容忍**：`0`。
- **资格化方式**：正向运行完整卸载与无下一帧退出测试，并由 `E-01`/`E-02`（`evidence/d0/exp-e01-e02.txt`）及 `M-01..M-04` 负向自查（注释清理步骤时 `is_strictly_clean()` / `active_callback_slot_count()` 必红，还原后必绿）证实判别力。
- **基线真实切片运行与单位成本**：`E-01` + `E-02` 三后端实跑全绿（`strictly_clean=1, pool_live=0`）；C11 ASan+UBSan 实跑通过（含在 `8s` C11 门禁内）。

### K-3 · 核心目标 3（既有回归保全与三平台 CI 全绿合入 `main`）
- **适用条件与结束依据**：Phase 1 锁定路径 `0` 改动、`.deps/{delta,layout,locus}` `0` 污染、Q-01（15 步）与 Q-02（18 步）黄金轨迹逐字节零退化、本机 `bash scripts/ci.sh` 7/7 阶段零警告退出 `0`、PR 在 GitHub Actions `ubuntu-latest` / `macos-latest` / `ubuntu-24.04`（Android API 35 模拟器）三作业全绿后 `--merge` 合入 `origin/main`，并在 `origin/main` 干净克隆上完整复验 `bash scripts/ci.sh` 退出 `0`。
- **人口权威来源**：仓库全部 `src/**/moon.pkg` 包、全部 `scripts/ci.sh` 7 个阶段、Phase 1 锁定路径列表（见 Task `R-07`）、GitHub Actions `.github/workflows/ci.yml` 全部 3 个矩阵作业。
- **信任基**：仓库既有 `scripts/ci.sh`、GitHub Actions 三平台运行器、`git diff` / `git status`。
- **未知即失败**：任一阶段非零退出、任何编译警告（`--deny-warn` / `-Werror`）、任何 `.mbti` 漂移、任何 Phase 1 锁定文件修改或任一 CI 作业非 `SUCCESS` 即失败。
- **残余容忍**：`0`。
- **资格化方式**：`scripts/test-host-failures.sh` 与 `scripts/test-native-host-gate.sh` 已作为仓库内置负向故障传播门禁随 `scripts/ci.sh` 强制执行。
- **基线真实切片运行与单位成本**：基线 `moon check --deny-warn` 三后端 `1s`、`scripts/test-ui-native.sh` `21s`；全量 `bash scripts/ci.sh` 参考 Q-02 实测 `~17m20s`（`1043s`），远端三平台 CI 矩阵参考 Q-02 实测 `~45–65m`。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数与依据 |
|---|---|---|---|---|---|---|
| M-01 | 已完成 | 无 | `R-01`(同构)、`R-02`、`R-03`、`R-04`(蓝图+黄金)、`R-07` | 无（`R-01`/`R-02` 已在 `d0` 退休） | `m01_missing_checks(down): 4`（1: 协议编解码与负向测试；2: 导航/抽屉/环境信号/双画布同构核心与严格清理；3: `nav_canvas_golden_root` 0-`ignore` 与 19 步黄金轨迹；4: `check-ui-nav-canvas-golden.py` 负向变异资格化与三后端全绿） | `3` 圈（Q-02 `M-01` 实测 `4` 圈含 2 次缺陷返修；本任务提前以 `E-01`/`E-02` 消除关键状态机风险并引入状态×事件自查矩阵，估 `3` 圈） |
| M-02 | 已完成 | M-01 | `R-01`(C11+ABI)、`R-04`(C11)、`R-07` | 无 | `m02_missing_checks(down): 3`（1: `ui_native` 同步仲裁 ABI 与单 `moonbit_init`；2: `basis_ui_wire` + `basis_ui_canvas` C11 持久背板脏区并集重放 == 全量重绘；3: `test-ui-native.sh --c11-only` 常规 + ASan/UBSan + 三份黄金全绿） | `1` 圈（Q-02 `M-02` 实测 `1` 圈，~12m 编码 + ~5m 验收） |
| M-03 | 已完成 | M-02 | `R-05`、`R-07` | `R-04` | `m03_missing_checks(down): 3`（1: iOS 导航/抽屉读屏隔离恢复 + 键盘/动态字号/触觉；2: `BasisUICanvasView` 持久 `CGBitmapContext` 背板 + 同步多指滚动抢占仲裁 + `UIAccessibilityElement` 虚拟子元素；3: `test-ios-ui.sh` 双 SDK + `BasisUIHostTests` 全绿 + 三份黄金对账） | `1` 圈（Q-02 `M-03` 实测 `1` 圈，~16m 编码 + ~5m 验收） |
| M-04 | 已完成 | M-03 | `R-06`、`R-07`、`R-08` | `R-03`、`R-05` | `m04_missing_checks(down): 4`（1: Android JNI/Views/CanvasNodeView/AccessibilityNodeProvider 本地校验与提交；2: 草稿 PR 远端 `ubuntu-24.04` API 35 模拟器三平台 CI 全绿；3: 合并 `origin/main` + 本机完整 `bash scripts/ci.sh` 7/7 零警告；4: 转正 PR 三平台全绿合入 `origin/main` 与干净克隆终验） | `2` 圈（Q-02 `M-04` 实测 `2` 圈） |

### 里程碑详述与初始步划分

- **M-01（竖切核心：协议 + 同构导航/抽屉/环境/多实例 `@locus` 画布 + 19 步黄金轨迹）**
  - **可观察结果**：`src/ui_wire/` 与 `src/ui/` 在 `native`/`js`/`wasm-gc` 三后端零警告编译测试全绿；`nav_canvas_golden_root` 0 处非注释 `ignore(`；19 步黄金轨迹与负向变异资格化脚本通过；卸载与无下一帧直接退出后 `@delta`/`@layout` `is_clean()` 与 `@locus` 双 `is_strictly_clean()` 全真。
  - **验收命令**：`moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh`（零漂移）、`moon check --deny-warn` 三后端、`bash scripts/test-moon.sh --target {native,js,wasm-gc}`、`python3 scripts/check-ui-nav-canvas-golden.py`（正向 + 负向变异）、Phase 1 锁定路径与 `.deps/*` 洁净检查。
  - **量反映不了的完成条件**：所有新增 Builder 终结方法均遵循 `.mount() -> Unit` / `.handle() -> ViewHandle`；全部回调槽位在 `on_cleanup` 置 `None`；无 Q-01/Q-02 既有测试退化。
  - **初始步划分**：
    - `M-01 / Step 1`：实现 `src/ui_wire/` 扩展、`src/ui/` `navigation_stack`/`bottom_sheet`/完整响应式环境信号/多实例 `@locus` `canvas_view`（含同步 `canvas_pointer` 仲裁、持久背板单次脏区并集软件渲染器、虚拟无障碍与严格清理）及 `VirtualMobileHost` 扩展与全面状态×事件对抗单元测试，三后端全绿。
    - `M-01 / Step 2`：实现 `nav_canvas_golden_root`（零 `ignore(`）与 19 步黄金轨迹 `reference/nav_canvas_golden_trajectory.json` + 负向变异资格化脚本 `scripts/check-ui-nav-canvas-golden.py`，三后端全量通过并标 `M-01` `待审`。

- **M-02（原生 C-ABI 同步仲裁与 C11 持久背板往返 + ASan/UBSan）**
  - **可观察结果**：`src/ui_native/`、`platforms/shared/basis_ui_{wire,canvas,host,roundtrip}.{h,c}` 零警告编译并通过常规 + ASan/UBSan 往返，三份黄金轨迹（Q-01 + Q-02 + Q-03）100% 逐字节对账一致，C11 增量背板 vs 全量重绘 0 误差，文本池与视图表/背板 0 残留。
  - **验收命令**：`bash scripts/test-ui-native.sh --c11-only`、`bash scripts/test-moon.sh --target native ./src/ui_native`、锁定路径与 `.deps/*` 检查。
  - **初始步划分**：`M-02 / Step 1`（单步完成并标 `M-02` `待审`）。

- **M-03（独立 iOS UIKit 宿主扩展与 Simulator XCTest）**
  - **可观察结果**：`platforms/ios_ui/` 双 SDK（`iphoneos` + `iphonesimulator`）零警告构建、`_moonbit_init == 1`、`BasisUIHostTests` 全部通过（含 Q-03 19 步真实 `UIView`/`CGBitmapContext`/`UIAccessibilityElement` 回读对账、增量 vs 全量像素 bit-exact 比对、多指触摸与 `UIScrollView` 同步抢占仲裁、无下一帧直接退出零 CF/视图/文本池泄漏），Q-01/Q-02 零退化。
  - **验收命令**：`bash scripts/test-ui-native.sh`（含 `scripts/test-ios-ui.sh`）、锁定路径与 `.deps/*` 检查。
  - **初始步划分**：`M-03 / Step 1`（单步完成并标 `M-03` `待审`）。

- **M-04（独立 Android Views 宿主扩展、三平台 CI 全绿与合入 `main`）**
  - **可观察结果**：`platforms/android_ui/` 通过 `check-ui-jni.py` 与 Clang 严格检查，经草稿 PR 在 GitHub Actions `ubuntu-24.04` API 35 模拟器实跑双 ABI `.so`（单 `moonbit_init`）、JVM 单测、真实 `View`/`Bitmap`/`AccessibilityNodeProvider` 自动化测试与三份黄金对账全绿；随后合并最新 `origin/main`、本机完整 `bash scripts/ci.sh` 7/7 零警告通过、转正 PR 三平台全绿后 `--merge` 合入 `origin/main`，验收者在 `origin/main` 干净克隆上完整复验通过。
  - **验收命令**：`bash scripts/ci.sh`、`gh pr checks composable-nav-and-canvas --watch`、`gh pr view composable-nav-and-canvas`、`origin/main` 干净克隆 `bash scripts/ci.sh`。
  - **初始步划分**：
    - `M-04 / Step 1`：实现 `platforms/android_ui/` 扩展与 `scripts/check-ui-jni.py` / `scripts/build-android-ui.sh` 扩展，本机过 `scripts/test-ui-native.sh` 并推送开启草稿 PR 验证远端三平台 CI（含 `ubuntu-24.04` API 35 模拟器）全绿。
    - `M-04 / Step 2`：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`），本机完整运行 `bash scripts/ci.sh` 7/7 阶段通过，推送并转正 PR，确认三平台 CI 全绿后 `gh pr merge composable-nav-and-canvas --merge`（不传 `--delete-branch`），标 `M-04` `待审` 交验收者在 `origin/main` 干净克隆终验。

## 7. 估算与硬预算

- **总圈数估算**：`C = 7`（`M-01: 3` + `M-02: 1` + `M-03: 1` + `M-04: 2`）。
- **估算依据（引自本项目上一个任务 Q-02 `docs/composable-list-and-editor/retro.md` 终态总结实测值）**：
  - 独立评审均值 `~5.0 min/次`，运行期复评频率 `0/8 = 0.00`；
  - 工作者纯编码与局部门禁步均值 `~11.9 min/步`（`M-01`~`M-03`），含远端三平台 CI 等待与本机全量 `ci.sh` 的 `M-04` 步 `~19–77 min/步`；
  - 验收者定向干净克隆复验均值 `~5.0 min/圈`（`c1..c7`），最终 `origin/main` 完整 `ci.sh` 终验 `~19 min`；
  - 假设条件：本机 iOS Simulator 独占稳定、GitHub Actions `ubuntu-24.04` Android API 35 队列排队时间在 `~30–65 min` 量级、无上游锁定 SHA 破坏性不兼容。下一次核对点：`M-01` 完成时（约 `c2`–`c3`）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」与队列「各项共同约定」）；已用量：`0 美元`。
  - 未设墙钟或圈数硬上限（仅受 `design-round: d/3` 首次立项计数终止约束）。
