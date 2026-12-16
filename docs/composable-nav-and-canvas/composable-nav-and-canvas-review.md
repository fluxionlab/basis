# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-01 | SetCanvasFrame 仅传原始 @locus wire v1 字节而未传画布活跃/退役 ShapedTextId 集合，且 D-04 未区分 Party 1 (layout_held) 与 Party 2 (view_or_scene_held) 释放边界。局部脏区帧会省略未相交的 DrawTextRun，而活画布删改文字时 wire v1 不含退役 ID：宿主按帧替换持有集将在局部脏区帧触发提前释放 (PREMATURE_RELEASE)，仅累加不退役则持续泄漏 view_or_scene_held；若经 basis_ui_retire 释放 scene 退役 ID 会双重释放 layout_held (VIOLATION)。后果：违反核心目标 2、R-03 与 Task 价值判断（0 提前释放/0 泄漏），且若在 M-01 落地后返工需修改跨里程碑协议与四端宿主（同类范围：D-01 SetCanvasFrame 载荷与四方池阶段 A/B/C 规则、D-04 canvas_view 文本退役队列与释放边界）。 | closed | d1: 修：修订 D-01 与 D-04，SetCanvasFrame 增携严格升序去重 active_text_ids（含 0/4B 8B 对齐填充、允许仅同步文本集的 wire_len==0 及校验 DrawTextRun 归属），宿主按 Phase A/B/C 先 acquire 新集再 retire 旧集管理 Party 2（view_or_scene_held），MoonBit 严格区分 @layout 共享 Party 1 与画布自测 canvas_layout_held Party 1 释放边界；经三后端实验 E-03a（evidence/d1/exp-e03.txt）实证局部脏区无提前释放、活删+拒帧保活、共享文本无重复释放且 pool.is_clean()==true。 |
| B-02 | d0 | blocking | D-02 | D-02 将 reconnect 与 UiApp::dispose 合并为「先执行 Pre-pass 0 立即销毁全部 departing_overlays 与活跃叠层作用域」，导致宿主重连时误销毁当前已推入的活跃页面/抽屉；同类地，D-04 仅写明 reconnect 时 mark_full_viewport_dirty()，未写明存活 canvas_view 在 reconnect 换池时必须取消旧宿主活跃指针（Cancel -> release_pointer_capture -> pointer_leave_viewport -> remove_pointer）并解绑/排空旧池 ShapedTextId 到 old_measurer 后在新池重塑。后果：直接冲突 R-02（重连保持状态）、D-05 步骤 18–19（重推入后换池重连再验证）与核心目标 2（旧池归零及 PointerRouter is_strictly_clean()），若按原文落地将导致跨里程碑生命周期返工（同类范围：D-02 reconnect vs dispose 语义分离、D-04 canvas_view reconnect 换池与指针清理）。 | closed | d1: 修：修订 D-02 与 D-04，严格分离 UiApp::reconnect（Pre-pass 0 仅销毁 departing_overlays，100% 保留活跃页面/抽屉并重置 tx/progress；存活画布取消旧宿主活跃指针并清空/向 old_measurer 排空旧池 ShapedTextId 后在新池重塑并 mark_full_viewport_dirty）与 UiApp::dispose（终态彻底级联销毁 root_scope 与全部叠层）；经三后端实验 E-03b（evidence/d1/exp-e03.txt）实证 departing_only=1、active_survived=1、old_pool_clean=1、new_pool_clean=1、strictly_clean=1。 |
| N-01 | d0 | note | D-06 | BottomSheet 在 Android 上的 TalkBack 读屏隔离：若 bottom_sheet 作为兄弟节点挂载于 Stack 而非包裹底层内容，BottomSheetNodeView 修改父容器兄弟节点的 importantForAccessibility 须保存/恢复原值，避免破坏外层 NavStackNodeView 的读屏隔离；若改为容器形态则与 NavStackNodeView 模型一致，建议实现时明确。 | note | |
| N-02 | d0 | note | D-04 | D-04 采用 DisplayListConfig::with_pixel_snap(scale) 会在 @locus wire v1 头 [20..24] 置 WIRE_FLAG_PIXEL_SNAPPED (1)，与 Phase 1 canvas.c 仅允许 flags==0 不同，basis_ui_canvas.{h,c} 解码器须允许 flags ∈ {0, 1} 并拒绝其余位；另因 src/ 当前未调用 with_pixel_snap，建议 M-01 推送后即开草稿 PR 尽早验证 R-03（CI 锁定 locus 116f929f），不必等到 M-04。 | note | |
| N-03 | d0 | note | D-01 | SetNavOverlayProps 的 RESTORE_FOCUS 应作为确认后清除的一次性边沿标志（拒帧保留重试，确认后清零以防后续无关帧重复抢焦点）；SetCanvasA11yNodes 每条变长子节点记录尾部应各自 0-pad 至 8 字节对齐，确保后续条目的 f64 坐标保持 8B 自然对齐。 | note | |

## 立项评审 d0 结论

- **评审结论**：`需要修订`（`design-round` 由 `0/3` 推进至 `1/3`）。
- **四项评审条件核验**：
  1. **无未反驳的阻塞问题**：**未满足**。新增 2 项阻塞问题（`B-01` 攻击 `D-01` 及同类 `D-04`；`B-02` 攻击 `D-02` 及同类 `D-04`），均触及跨里程碑线协议或 `reconnect` 四方资源池/作用域生命周期语义。另记 3 项非阻塞注意事项（`N-01..N-03`）。
  2. **核心目标契约与编号要求确立方式**：**已满足**。核心目标 1–3 均具备字段齐全的 A 类契约（`K-1..K-3`），残余容忍与 Task「价值判断」一致均为 `0`；`R-01..R-08` 均有可执行确立方式且无擅自放宽。
  3. **契约真实切片运行、单位成本、估算与硬预算**：**已满足**。独立核验 `evidence/d0/`（5 样本单位成本、`baseline-c11.txt`、`baseline-ui-native.txt`、`exp-e01-e02.txt`）并在本 worktree 实跑 `moon test --target native ./src/ui_wire ./src/ui`（`45/45` 通过）及 `git diff bc8e154`（0 改动）；估算 `C = 7` 引用 Q-02 实测单位成本并标明假设，硬预算 `$0` 单独列明。
  4. **风险清单、立项期义务与首里程碑竖切**：**已满足**。`R-01`、`R-02` 已由三后端真实上游实验 `E-01`/`E-02` 退休，`R-03..R-05` 均有消除里程碑与预设分支；`M-01` 为同构竖切片（覆盖协议、核心组件与 19 步黄金轨迹及负向资格化）。
- **下一步要求**：主 agent 进入「再设计（`d1`）」，存快照 `design-d1` 后就 `B-01` 与 `B-02` 逐项修或驳，并同步更新关联 `D-01`/`D-02`/`D-04`（新协议/换池语义如引入关键技术主张须用最小验证实验证实），完成后重新提交立项评审。

## 立项评审 d1 结论

- **评审结论**：`通过`（`status` 由 `立项中` 推进为 `实现中`，`next-step` 设为 `M-01 / Step 1`）。
- **上轮开放项核验（`diff design-d1` + 源码/上游 `.mbti` 独立核对）**：
  - `B-01`（`closed`，**核验成立**）：`D-01` 已为 `SetCanvasFrame` 补齐 8 字节对齐的严格升序去重 `active_text_ids`（支持仅同步文本集的 `wire_len == 0`、允许 `@locus` `WIRE_FLAG_PIXEL_SNAPPED(1)` 并校验 `DrawTextRun` 归属），四方文本池 Phase A/B/C（先 `view_acquire` 新集再 `view_retire` 旧集）与 `platforms/shared/basis_text_pool.c` 引用计数语义完全吻合；`D-04` 明确分离 `@layout` 共享 Party 1 与画布自测 `canvas_layout_held` Party 1 释放边界，且经三后端真实上游实验 `E-03a`（`evidence/d1/exp-e03.txt`）实证通过。
  - `B-02`（`closed`，**核验成立**）：`D-02` 严格分离 `UiApp::reconnect`（Pre-pass 0 仅销毁 `departing_overlays` 与 `departing` 虚拟列表行，100% 保留活跃叠层并重置 `last_tx/active_tx/progress`）与 `UiApp::dispose`（终态级联销毁 `root_scope` 与全部叠层），`D-04` 补齐存活画布 `reconnect` 四步换池与旧宿主指针清理流程，与现有 `src/ui/core.mbt`（`UiApp::reconnect` L1910–L1966）、`platforms/shared/basis_ui_roundtrip.c`（L1230–L1253）及 `.deps/locus/src/*/pkg.generated.mbti`（`SceneGraph::set_shaped_text`、`drain_retired_shaped_texts`、`ShapedTextId::none`、`DisplayListConfig::with_pixel_snap`）完全一致，并经三后端实验 `E-03b`（`evidence/d1/exp-e03.txt`）实证通过。
- **四项评审条件核验**：
  1. **无未反驳的阻塞问题**：**已满足**（`B-01`、`B-02` 均已闭合且核验成立，无新增阻塞问题；`N-01..N-03` 为非阻塞注意事项）。
  2. **核心目标契约与编号要求确立方式**：**已满足**（`K-1..K-3` 字段齐全、残余容忍均为 `0`，`R-01..R-08` 确立方式完整无放宽）。
  3. **契约真实切片运行、单位成本、估算与硬预算**：**已满足**（基线 5 样本单位成本、三后端实验 `E-01`–`E-03`、引用 Q-02 实测单位成本的 `C = 7` 估算与独立硬预算 `$0` 均已核实）。
  4. **风险清单、立项期义务与首里程碑竖切**：**已满足**（`R-01`/`R-02` 已退休，`R-03..R-05` 消除里程碑与预设分支清晰，`M-01` 为同构竖切片）。
- **准入下一步**：进入实现阶段，派发工作者执行 `M-01 / Step 1`（预期与完成条件写入 [composable-nav-and-canvas-acceptance.md](composable-nav-and-canvas-acceptance.md)）。
