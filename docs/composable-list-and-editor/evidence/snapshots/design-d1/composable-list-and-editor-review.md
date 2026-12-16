# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-01/D-03 | SetScrollProps 浮点校验规则与空列表冲突，且 reconnect 换池重连后输入框版本围栏基准未定。证据：(1) D-01 要求内容尺寸严格 > 0，但空 virtual_list/scroll_view（0 行或清空 RxList）合法 content_width/content_height 为 0.0（与 src/ui_wire/types.mbt WireSize::try_new 允许 >= 0.0 矛盾），按此实现将使空列表编解码失败；(2) D-03 规定 reconnect 保留 live_state（含 native_version）并随 FLAG_FULL_SYNC 下发，但未明确新宿主新建控件 local_version 是否继承 basis_version 或 reconnect 时将双端版本基准归零（并清旧 pending_write）；若新宿主默认从 0 起步而 MoonBit 保留旧 native_version > 0，重连后首次用户输入 version=1 会被误判过期丢弃。后果：引发 src/ui_wire/src/ui/C11/iOS/Android 五层跨里程碑接口返工及 K-2 四端黄金轨迹对账失败。 | open | |
| B-02 | d0 | blocking | D-02 | departing 生命周期与现行 UiApp::reconnect 代码直接冲突，且嵌套 virtual_list 首帧/resize 视口求解与行高回填收敛上限未闭合。证据：(1) src/ui/core.mbt#L1359-L1376 中 UiApp::reconnect Pass 1 遍历 c.views 全表销毁 text_layout_scope 并将 Text 视图 layout_node 置为 invalid()，但 Pass 3 reconnect_rebuild_subtree(0) 仅遍历可见 preorder 树，跳过仍在 c.views 中的 departing 行；发生「滑出进 departing → 拒帧 → reconnect」时 departing 行既未销毁也未重建 layout_node，造成失效节点或资源残留；(2) 核心目标 1 要求 virtual_list 任意位置可嵌套（如 flex_grow=1 位于动态高度 header 下），首帧/resize 第 1 次 compute 才得出真实视口高度并挂载可见行，第 2 次 compute 才首次测出新挂载行真实高度；按 D-02「单帧最多第 2 次布局求解」上限，新行实际高度回填 FenwickIndex 与 bottom_gap/content_height 无法在当前帧收敛。后果：触发 M-01 核心协调器与 K-2 黄金参考跨里程碑返工；需明确 reconnect 前销毁 departing 与嵌套视口首帧/resize 收敛模型，并在真实 .deps/delta+.deps/layout 上用最小实验验证。 | open | |
| B-03 | d0 | blocking | D-06/D-05/K-1 | Android BasisUIScrollView 继承模型与现行 NodeView 体系冲突，全树 layoutTree() 与核心目标 1 最小化 requestLayout 冲突，且 K-1 缺量化判定门槛。证据：(1) platforms/android_ui/.../BasisUIHost.java#L137,#L493-L514 与 BasisUIViews.java#L81,#L232-L257 强绑定 viewsById 与布局遍历为 BasisUIViews.NodeView（extends ViewGroup），D-06 写 BasisUIScrollView 继承 ScrollView 在 Java 单继承下无法作为 NodeView 嵌套进任意容器（违反核心目标 1 任意位置可嵌套），需改为 extends NodeView 组合内部自定义 ScrollView + 精确布局 contentContainer，且 D-05/D-06 均须明确 InsertChild/RemoveChild/ReorderChildren 与快照回读作用于滚动内容子容器而非外层 wrapper；(2) BasisUIHost.java#L664 每次 onApplyFrame 无条件全树 layoutTree()，BasisUIViews.java#L189 applyLayoutFrame 无条件 requestLayout()，直接违反核心目标 1/R-06 Android EditText 最小化 requestLayout 遍历计数要求，且 K-1 未定义可二元判定的遍历计数门槛。后果：导致核心目标 1 不可达并在 M-04 远端 API 35 CI 阶段返工。 | open | |
| N-01 | d0 | note | D-04/K-1 | src/ui_native/entry.mbt 的 basis_ui_stat(instance, field) 当前仅导出字段 0..16（不含 @delta active_scopes、@layout live_nodes 及虚拟列表窗口/pinned/departing 计数）。建议在 M-01/M-02 复用 basis_ui_stat 追加只读统计字段（不增新 C 导出函数），以便 C11/iOS/Android 直接断言核心目标 1 要求的 OwnerScope 与布局节点常数上界。 | note | |
| N-02 | d0 | note | D-04/K-2 | C11/iOS/Android 仅能经标准 basis_ui_enqueue_event 驱动 list_editor_golden_root。建议在演示根工具栏/行内提供带确定性 a11y_label 的触发按钮（头插、同 key 重排、上方行变高、外部回写）并确保触发不抢走 UITextField/EditText 焦点，使四端零旁路复用同一套上行事件协议。 | note | |
| N-03 | d0 | note | D-01/D-05 | 若 D-01 要求 ScrollChanged 偏移非负，iOS BasisUIScrollView 应配置 bounces=NO 并在上报前钳位负零/微小负值，避免橡皮筋回弹触发编码失败。 | note | |
| N-04 | d0 | note | D-05/D-06 | scripts/test-ios-ui.sh 与 scripts/build-android-ui.sh 提取 Q-02 黄金 JSON 时应使用与 Q-01（BASIS_UI_GOLDEN_* / BASIS_UI_ANDROID_GOLDEN_*）完全隔离的标记前缀，防止双黄金扫描互扰。 | note | |

## 评审结论 · 立项 d0（首次立项的评审）

- **结论**：`需要修订`（`design-round` 推进至 `1/3`）
- **评审四条件核验**：
  1. **设计中没有未反驳的阻塞问题**：**未满足** — 账本新增 `3` 项阻塞问题（`B-01`、`B-02`、`B-03`，均处于 `open`），另有 `4` 项非阻塞注意事项（`N-01..N-04`）。
  2. **每条核心目标有验收契约、字段齐全、残余容忍与 Task 一致；编号要求写明确立方式**：基本齐备（`K-1`/`K-2`/`K-3` 残余容忍均为 `0`，覆盖 `R-01..R-08`），但 `K-1` 尚缺 Android `EditText` `requestLayout`/布局遍历计数的可二元判定门槛（已归入 `B-03`）。
  3. **每份契约在真实切片上运行过一次，有计数与测得单位成本；估算与硬预算分开**：**已满足** — 独立复跑核验 `moon test --target native --deny-warn ./src/ui_wire ./src/ui`（`26/26`）、`bash scripts/test-ui-native.sh --c11-only`（Q-01 15 步 69,407B 逐字节匹配、`moonbit_init=1`）、`python3 scripts/check-ui-jni.py` 均通过；确认 `.github/workflows/ci.yml` 锁定 `layout` `aa7a0a92` 合并自本机 `c36d709d`；`unit-costs.txt` 5 样本中位数与 `C = 8` 估算及硬预算分离无误。
  4. **风险清单有消除方式、立项期义务已退休、M-01 为竖切片**：基本满足（`R-01`/`R-02` 已由 `E-01`/`E-02` 退休，`M-01` 为同构全栈竖切片），但 `B-02` 暴露的 `departing` + `UiApp::reconnect` 清理与嵌套 `virtual_list` 视口/行高收敛路径需在 `d1` 修订 `D-02` 后补充真实 `.deps/delta` + `.deps/layout` 最小实验验证。
- **要求 d1 修订闭环的阻塞项**：
  - `B-01`：修正 `D-01` 内容尺寸校验口径（允许空列表/空容器 `content_width >= 0.0 && content_height >= 0.0`），并在 `D-01`/`D-03` 明确 `reconnect` 换池重连后新宿主 `local_version` 与 MoonBit `native_version`/`pending_write` 的版本同步契约。
  - `B-02`：修正 `D-02` 在 `UiApp::reconnect` 时的 `departing` 清理语义（避免现行 `src/ui/core.mbt#L1359-L1376` Pass 1 销毁 `text_layout_scope` 而 Pass 3 跳过 `departing` 的失效节点漏洞），并明确嵌套 `virtual_list` 在首帧/视口变更时的窗口求解与实际行高回填收敛上限，附真实 `.deps/delta` + `.deps/layout` 最小实验验证。
  - `B-03`：修正 `D-06` Android `BasisUIScrollView` 继承结构（改为 `extends NodeView` 组合内部自定义 `ScrollView` + 精确布局 `contentContainer`，兼容 `BasisUIHost.java` `NodeView` 体系并满足任意嵌套），明确 `D-05`/`D-06` `ScrollView` 子视图挂载与快照回读作用于滚动内容容器，修正 `BasisUIHost.java` 全树 `layoutTree()` / `applyLayoutFrame` 冗余 `requestLayout()` 策略，并在 `K-1` 补充 Android `requestLayout` 遍历计数的可二元判定门槛。
