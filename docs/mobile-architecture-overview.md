# FluxionLab 全栈与 basis 移动端接入指南

从 [README](../README.mbt.md) 的可替换业务根开始。[basis 根包](../src/pkg.generated.mbti)只导出 `version()`：Phase 1 业务调用 [app](../src/app/pkg.generated.mbti) 并经 [button_native](../src/button_native/entry.mbt) 与[共享 C11 层](../platforms/shared/basis.c)驱动 [UIKit](../platforms/ios/Counter.m) 或 [Android Views](../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java)；Phase 2 通用业务调用收口后的 [ui 公开门面](../src/ui/pkg.generated.mbti)（任意深度 `ViewCtx` 构建器与 `.mount() -> Unit` / `.handle()`），经 [ui_wire](../src/ui_wire/pkg.generated.mbti)、[ui_native](../src/ui_native/entry.mbt) 与共享 C11 桥接层（`platforms/shared/basis_text_pool.*`、`basis_ui_{wire,canvas,host}.*`）驱动 [UIKit v2](../platforms/ios_ui/BasisUIHost.m) 与 [Android Views v2](../platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIHost.java)。公开 DSL 和二进制格式按契约演进。

[项目画像](agent-project-profile.md)规定包边界与门禁。已实现的路径包括 Phase 2 [通用 `ViewCtx` 业务根替换指南](ui-v2/run.md) 以及 Phase 1 的[按钮和恢复](native-button-app/run.md)、[编辑器](keyed-editor/run.md)、[窗口列表](windowed-list/run.md)、[图文页](adaptive-content/run.md)、[交互导航](interactive-navigation/run.md)、[局部画布](embedded-canvas/run.md)及[可选身份验证](credential-entry/run.md)。以下约束也适用于扩展这些样例。第 7.2 节列出各阶段仍需收集的设备证据，第 8 节汇总 Phase 2 `ViewCtx` 体系、`on_cleanup` 闭包自清零、四方文本池与 200 轮高压长稳验收口径。

当前 Wave 2 正式接入并固定四个只读上游（`.deps/{delta,layout,locus,headless}`，可经 `DELTA_DIR`/`LAYOUT_DIR`/`LOCUS_DIR`/`HEADLESS_DIR` 指定）：`fluxionlab/delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`fluxionlab/layout` `4639a577273d97fd9635fa73a875f631819d268f`、`fluxionlab/locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`fluxionlab/headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`。下文的**历史基线实测**来自早期 basis `97e6fc3`、delta `539019b`、layout `be47f69`、locus `9c7dd47` 和 moonc `1.0.0-rc2`。同构实验在 native、js、wasm-gc 上复现。另有独立的 macOS C11 链接运行和 iOS 交叉链接实验。该历史实验没有运行 UIKit、模拟器 XCTest、Android NDK 宿主或双端真机基准。下文将旧版反例与接入时要求的语义分开，升级依赖后应按实际工作区复核。

## 1. 分层和应用模型

| 层 | 角色 | basis 的接入边界 |
| --- | --- | --- |
| L0 `delta` | 响应式依赖、所有权、作用域回调容器与结构化补丁 | 维护逻辑组件和绑定生命周期；`src/ui/` 视图作用域回调槽位采用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` |
| L1 `axiom` | 领域实体与业务规则 | 业务层可共享状态，移动端框架不依赖该仓 |
| L2 `layout`、`locus` | 几何求解与文本测量、保留模式 2D 场景、命中与 v1 二进制校验 | 常规视图取布局框并通过 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 对接 31 位共享文本池；自定义绘制区域使用场景图，`src/ui_wire/` 委托 `@locus.validate_frame_view` 校验内嵌画布帧 |
| L2 `headless` | 无头虚拟列表数据结构与排列补丁校验 | `src/ui/` 内部依赖 `fluxionlab/headless`（严禁泄漏至 `src/ui/pkg.generated.mbti`），委托 `@headless.FenwickSizes`/`SpanMaxTree` 与 `@headless.validate_reorder_info` |
| L3 Web、Desktop、Mobile | Web 由 `facet` 对接 DOM，桌面针对多窗口与鼠键，移动端由 `basis` 对接触控与系统控件 | 共享声明式编程思路，按端选择物化和输入机制 |

沿用 `facet` 的静态函数和 `..` 级联构建方式。蓝图构建阶段不调用平台 FFI。每个逻辑实例在独立子作用域内执行一次组件函数，属性通过可追踪读取闭包绑定，列表消费结构化补丁。内存宿主用于确定性回放。真实宿主负责 UIKit / Android Views、原生输入、滚动、导航、无障碍、资源持有和重连。

移动端业务代码采用 MoonBit Native AOT，无需额外的 JS 解释器。引用计数的集中释放、[Android ART 的垃圾回收](https://developer.android.com/topic/performance/memory-overview)、文本测量、视图遍历和合成都可能影响帧耗时。地图、相机、视频等混排还需按实际表面和合成路径测量拷贝成本。

## 2. 从上游补丁到原生视图

按 **delta → layout / locus / headless → basis** 集成。先确认 delta 的显式子作用域与 `Scoped*` 生命周期容器能力，再分别验证三套 L2 的所有权、接缝、二进制校验、窗口数据结构与退役语义，最后运行 basis 的跨层回归。核对各工作区成员的 `src/**/pkg.generated.mbti`。下文的新版接口需要相应上游变更，不能假定四个远端分支已同步。

### 2.1 显式拥有延迟创建的行

用 `@delta.Runtime::new()` 建立 UI 线程上的运行时。用 `rt.create_scope()` 建立根作用域，在 `scope.with_scope(...)` 中创建信号、派生值、绑定和订阅。用 `rt.batch(...)` 合并状态写入，向需要按帧调度的订阅传入同一 `@delta.QueueScheduler::new()` 实例。

`RxList::on_change` 收到一批 `ListPatch`。注册订阅的作用域负责订阅本身。**延迟回调创建行时必须再次指定列表父作用域。** 基线中在作用域外两次追加并分别 `flush()`，回调直接调用 `rt.create_scope()`，列表销毁后仍有两个活跃行作用域。父作用域正常活动时，改用 `list_scope.with_scope(() => rt.create_scope())` 后清零。

新版首挂、延迟插入和条件分支统一用 `rt.try_create_child_scope(owner=parent)`，返回 `OwnerScope?`。传入指定父级，成功后进入子作用域挂载。跨运行时、过期、已销毁或正在销毁（DISPOSING）的父级会返回 `None`，不分配子项，也不回退到当前作用域。此时放弃挂载。兄弟清理期间 `is_alive()` 仍可能为真，禁止只凭该值注册节点、绑定或监听器。

| 列表事件 | 协调器处理 |
| --- | --- |
| `Reorder` | 按业务 key 移动存续行，保留组件实例、焦点与选区，重新应用确有变化的几何 |
| `SetAt` | 同 key 更新读取源，换 key 时拆除旧实例并挂载新实例 |
| `Splice`、`Clear` | 为插入项显式建立子作用域，真正删除的项卸载一次 |
| `ReplaceAll` | 按稳定、唯一的 key 明确保留与替换范围，单独测量全量输入的处理成本 |

行号和可复用的 View 都不能充当业务 key。固定窗口和预取范围，只为窗口及明确保留的焦点行物化视图。窗口外需要保留的状态按 key 保存。

新版 layout 的受管节点先于父级 `on_cleanup` 清理。父级回调所需的旧句柄关联应提前保存。兄弟提前摘除后，不能依赖其余兄弟按创建逆序退出。基线中在专用父级下一万轮创建并手动移除节点后，布局诊断已干净，父级仍非空。回归应在父级销毁前检查 `rt.is_scope_empty(parent.id())` 和活跃作用域数，确认清理登记未累积。

### 2.2 根约束、坐标与隐藏

通过 `@layout.LayoutEngine::new(rt)` 创建引擎。用 `create_node` / `create_text_node` 指定样式、`owner` 与 `user_tag`。按需使用 `bind_style`、`bind_text`、`bind_children`，其中子列表元素为布局节点 ID。检查节点有效性和绑定返回值。

- 调用 `engine.compute(root, w, h, measurer, scale_factor=scale)` 会提供可用空间。基线中 320 × 800 内只含一段文本的自动尺寸 Flex 根仅为 48 × 20。**全屏根显式设置尺寸**，采用 `@layout.flex_column().with_size(@layout.px(w), @layout.px(h))`，旋转或键盘变化时更新。安全区和键盘边距约定由一层扣除。需要其他 `AvailableSpace` 约束时用 `compute_incremental`。
- 可将视图的 32 位代数和 32 位槽位编码到 `UInt64` 的 `user_tag`。应用补丁前还要校验宿主实例、代数和节点映射。业务 key、视图句柄、布局节点与场景节点分别管理。
- `ComputeResult.patches` 先给出 `Remove` 再给出 `Upsert`。按节点身份与挂载状态合并到视图事务。先有宿主视图和拓扑，再应用布局框。禁止将裸布局流直接发给还没有对应视图的宿主。

基线中，已提交叶子的 tag 从 11 改为 22，下一轮没有更新，最终移除仍带 11。新版会为仍可见的节点发一条 Upsert，携带最终 tag 和已有框。**只改 tag 也要调度一次计算**，此时几何未变，`engine.is_dirty(id)` 可以返回 `false`。

宿主按带代数的节点 ID 保存上次生效的关联。换绑时主动解除旧映射，布局不会为旧 tag 另发 Remove。若新 tag 提交前节点先隐藏或消失，按最后已提交的 tag 处理 Remove。拒帧时保留宿主实际生效的映射。

| 变化 | 视图处理 | 组件处理 |
| --- | --- | --- |
| `display: none` 产生 `Remove` | 隐藏或脱离可见树，停止命中和读屏暴露，处理失焦。恢复时按新框显示 | 保留逻辑状态。基线中节点仍存活，恢复后 tag 仍为 7 |
| 滑出窗口 | 解绑旧事件与资源，回收视图时更新代数 | 依窗口策略处理行实例，保留需要恢复的业务状态 |
| 逻辑删除或导航提交 | 终止输入、移除视图并等待资源退役 | 确定性销毁对应子作用域，拒绝迟到的回调 |

`LayoutFrame.rect()` 采用未滚动的父内容坐标，`content_size()` 用于滚动范围。宿主不得再从子框减一次滚动偏移。像素对齐按共同边缘处理，核对 `scale_factor` 与设备密度，避免独立截断起点和宽度造成裂缝。

- iOS 更新带变换视图时按 `bounds`、锚点和位置处理，保留 `bounds.origin`，防止重置 `UIScrollView` 的滚动位置。
- Android 可在自定义 `ViewGroup` 中合并排版请求，按已确定的物理边缘对尺寸变化的子控件执行精确测量和布局。验证 `EditText` 内部排版和必要的 `requestLayout()` 仍然有效，记录实际遍历次数。

### 2.3 用分层计数验收增量

基线实测使用 320 × 800 的 Flex 纵列，1000 个不收缩的行，初始行高 20、宽 100，全部挂载，未启用窗口化。下表统计的是上游计算结果，未执行原生视图操作。

| 操作 | 观测 | 验收重点 |
| --- | --- | --- |
| 无变化再次求解 | 0 条布局补丁 | 空闲帧不重复写视图 |
| 一个信号将首行高度改为 21 | 1001 条 Upsert，含根的内容尺寸 | 后继行纵坐标应随之变化 |
| 将末行宽度改为 99 | 1 条 Upsert，999 次布局缓存命中 | 同时看缓存访问和未命中求解，不能仅凭补丁条数推断成本 |
| 首行移到末行 | 1 条列表补丁，0 条 Remove，1000 条 Upsert，节点数不变 | 分别验证身份保留和几何传播 |

扩大数据量时分别记录订阅扇出、求解与缓存、变化框、指令数和字节、宿主测量与排版。单叶纯外观变化应避免布局。全局主题、变高和重排要验证受影响范围，不能由输入条数推出整条链路的复杂度上界。

## 3. 文本测量、退役与宿主资源

### 3.1 同步测量和失效

实现 `@layout.TextMeasurer`，必要时接入 `@layout.TextLayoutQuery`。测量输入是一段字符串、一份 `TextStyle` 和两轴可用空间。只读段落优先复用最终采纳的 `LayoutFrame.shaped_text_id()` 绘制。分别验证多样式区间、语言与字体回退、编辑控件内部排版。测量回调只返回结果，不重入协调器。

基线中只更换测量器并用相同输入重算，得到 0 条补丁和 0 次新测量。新版在**同一资源池**内改变字体或塑形环境时，逐个对受影响文本节点调用 `engine.invalidate_text_measurement(id)` 并重新计算。它返回 `Bool`，对失效或非文本节点返回 `false`。原采纳结果保留到下一次布局或移除。宿主连同资源池一起丢失时按第 6 节恢复，禁止把上一代句柄交给新池。

字体变化可能只改变首行基线。即使文本框固定宽高且裁剪溢出，祖先容器的基线和参与对齐的兄弟位置仍可能改变。宿主消费这一帧的全部补丁，验收时将增量结果与同一输入从头计算的结果逐框比较。

布局的 `ShapedTextId` 使用 `UInt64`，0 表示空。场景图使用 `Int32`，非正值为空。共享池只分配 `1..2147483647`，`src/ui/` 统一经权威接缝 `@layout.ShapedTextId::from_pool_index` / `to_pool_index` 完成双向转换与范围校验，禁止裸 `from_u64`/`to_u64` 截断。调用 `scene.apply_layout_by_user_tag` 时要传目标场景节点的 `scene_node_id.to_u64()` 编码，若布局 tag 指向原生视图则先查映射。核对返回值。省略 `shaped_text` 会保留原值，清空须显式传 `shaped_text=@locus.ShapedTextId::none()`。

### 3.2 区分本地退役和物理释放

**新版按每棵布局树、每张场景图分别记账。** 基线反例中，两个节点共用 42，移除其一就可能通知退役。场景图 A → B → A 后仍会绘制 A，退役队列却也含 A。跨层回归须验证这些情况已修正。

1. 同一 ID 在一棵树中可以同时被测量缓存、探测结果和已采纳的框持有。在一张图中可以被多个存活节点持有，脱离父节点也可能仍持有。只有该树或该图最后一个本地引用消失才登记退役。**排空前重获同一 ID 撤销待通知项**，包括节点间转移。到排空时仍有效的退役每个 ID 只通知一次。
2. layout 在计算末、`compute` 返回前自动调用 `TextMeasurer.release(id)`。基线换文时回调一次，随后再 drain 得到 0。回调只记录该树结束持有，禁止直接销毁宿主对象。销毁后没有下一次计算时，显式调用 `engine.release_retired_shaped_texts(measurer)`，或用 `engine.drain_retired_shaped_texts()` 取出并逐项记账。两者择一。
3. 每张图独立调用 `scene.drain_retired_shaped_texts()`，包括 `scene.dispose()` 后的最后一次排空。绘制指令被交给宿主前，先登记本帧用到的资源。通知按来源和 ID 处理，避免同一份持有被扣两次。
4. 宿主区分各树、各图、已展示视图、待提交帧和在途绘制的持有。新帧生效后才撤销被替换的旧视图引用。拒帧时保留仍展示的旧资源，解除被丢弃帧的临时持有。**提交或卸载生效且所有使用者都已结束，才可释放底层对象或复用 ID。** 验证共享节点分帧删除、同帧换回、画布晚一帧退出、拒帧及无下一帧销毁。

## 4. 局部画布与输入仲裁

用 `@locus.scene_graph(rt)` 与 `@locus.pointer_router(rt)` 管理每个画布。`@locus.render_frame` 直接返回 `DisplayFrame`。走二进制通道时改用 `@locus.render_frame_wire` 生成 `Bytes`，可复用 `@locus.wire_encoder()`，在 `src/ui_wire/` 中经零分配 `@locus.validate_frame_view` 校验内嵌画布帧并在回放中用 `@locus.decode_frame` 验证解码结果。需要像素对齐时使用 `@locus.DisplayListConfig::with_pixel_snap(scale)`。

### 4.1 以损伤区域更新持久背板

在持久纹理或位图上合成，再呈现到交换链。初始化、尺寸或比例变化、背板丢失及丢帧恢复时调用 `scene.mark_full_viewport_dirty()` 并重绘。损伤筛选可能返回跨越脏区边界的完整图元。宿主须将脏区的**并集**设为输出裁剪区域，清除该区域，按原顺序重放指令，最后呈现。重叠脏区不能让同一像素重复混合。

| 基线操作 | 解码结果 | 宿主动作 |
| --- | --- | --- |
| 从 200 × 200 背景上删除 5 × 5 方块 | 5 × 5 脏区，宽 200 的背景填充，0 条裁剪指令 | 主动限制写入范围，保留脏区外像素 |
| 删除最后一个图元 | 1 个脏区，0 条绘制指令，`is_empty()` 为真 | 仍须清除残留像素并呈现 |

新版 `DisplayFrame` 的 `has_damage()` 判断有无脏区，`has_ops()` 判断有无绘制操作。`is_empty()` 只看操作数。仅当 `is_noop()` 为真（两者皆无）才可跳过该画布更新。资源退役和其他视图事务仍需处理。用完整重绘作像素对照，覆盖半透明叠加、删除、缩放和表面重建。

### 4.2 当场回应系统的触摸回调

在原生触摸回调返回前决定是否消费、捕获和允许父级滚动拦截。Android 父容器接管后子视图可能已收到 [ACTION_CANCEL](https://developer.android.com/develop/ui/views/touch-and-input/gestures/viewgroup)。不要等到 VSync 再仲裁。场景内部停止冒泡与阻止原生滚动分别表达，按指针跟踪，最后一个相关指针退出后恢复父级拦截。画布还须定义可访问子元素和焦点顺序。

移动端触摸先派发 Up 或 Cancel，释放残余捕获，再调用 `router.pointer_leave_viewport(scene, pointer_id)` 和 `router.remove_pointer(pointer_id)`。覆盖多指、父容器抢占和卸载。基线中单看 `is_clean()`，可能遗漏活动指针、捕获或尚未排空的文本。新版卸载后检查 `router.diagnostics().is_strictly_clean()`（含指针和捕获）及 `scene.diagnostics().is_strictly_clean()`（含塑形引用和待退役项），另查宿主持有和在途使用。

## 5. MoonBit Native 与 C11 边界

### 5.1 每个应用只链接一份最终 MoonBit 导出库

1. 框架提供同构门面、独立的 native 适配与可移植 ISO C11 函数表桩。平台 SDK 头文件留在平台工程。应用自己的 native 入口包导入业务根组件和适配器，在 `moon.pkg` 中设 `supported_targets = "native"` 与 `pkgtype(kind: "foreign_library")`。
2. 在**最终入口包**用 `#export_name` 包装每个需要暴露的公有函数。导出名必须是唯一的合法 C 符号。边界限于约定的标量和显式管理的句柄，避免泛型、可选参数和闭包。导入包不会继承其 C 导出，详见 [MoonBit 导出范围](https://docs.moonbitlang.com/en/latest/language/ffi.html#backend-specific-exports)。
3. 对最终入口包执行 `moon build --target native --release`，核对产物和符号表。macOS 基线中下游归档只有自身导出和 `moonbit_init`。同时引用两个独立归档的入口导致 `moonbit_init` 重复定义。单应用包装后 C11 调用成功。参考导出和最终应用要分别验证，不能把两份独立运行时链接到一起。
4. 宿主在 UI 线程首次调用导出前执行一次 `moonbit_init()`，随后接入真实函数表。区分运行时初始化和每个窗口的挂载，用实例句柄和代数路由事件。后台任务只传递独立数据，回到 UI 线程再接触 MoonBit 引用。

**交叉编译要匹配目标架构、SDK、部署版本和运行时。** 桌面归档不能直接当作手机库。沿用 `-fwrapv -fno-strict-aliasing -ffp-contract=off` 编译生成 C 和匹配的运行时，核对工具链实际需要的翻译单元与链接选项。Android 还需由 NDK 链接 JNI 层生成目标 ABI 的 `.so`。

iOS 基线使用 arm64、SDK 27.2 和部署目标 16.0。只编入生成 C 与 `runtime.c` 会缺 `moonbit_runtime_init` 等符号，`env.c` 又遇到 `sys/random.h` 缺失。实验为该文件临时提供兼容头，连同 `env.c`、`utf.c`、`backtrace.c` 和 `runtime.c` 才链接出设备与模拟器目标。该结果仅验证链接可行性。正式工程须核对受支持的运行时来源和 SDK 兼容方案，随后分别启动和测试。

### 5.2 字节、字符串和引用所有权

`extern "C"` 的 `Bytes`、`String`、`FixedArray` 等引用参数显式标注 `#borrow` 或 `#owned`，不要依赖编译器默认值。核对生成声明和配套 `moonbit.h`，参见 [MoonBit 引用计数约定](https://docs.moonbitlang.com/en/latest/language/ffi.html#lifetime-management-of-moonbit-object)。

| 方向 | 首版处理 |
| --- | --- |
| 宿主 → MoonBit 事件 | 检查长度和上限，用 `moonbit_make_bytes_raw(len)` 创建真正的 `moonbit_bytes_t` 并复制有效字节。调用标有 `#borrow(buf)` 的导出，校验声明长度与 `buf.length()`。返回后由 C 调用方 `moonbit_decref`，包括失败路径 |
| MoonBit → 宿主帧 | C 函数借用缓冲并在调用内同步消费，不递减借入引用。延迟绘制所用字节和字符串先转为宿主所有，禁止跨调用保存裸指针 |
| 转移所有权 | `#owned` 要求接收方负责释放移交的引用。若导出向 C 返回拥有的 `Bytes`，C 消费结束后配对 `moonbit_decref` |

借用只约束所有权。`Bytes.length()` 要读 MoonBit 对象头。禁止把普通 C 数组、任意裸地址或 JNI DirectBuffer 的数据指针强转为 `Bytes`。基线三字节事件借用返回后长度仍为 3、引用计数仍为 1。帧内字段约定对齐和字节序，解码先检查长度、偏移与溢出，不能假设任意缓冲地址都满足结构体对齐。

Native `String` 按 UTF-16 代码单元和 `Moonbit_array_length` 取长度，覆盖内嵌零和代理对。iOS 用 `CFStringCreateWithCharacters` 等复制所需字符，在绘制和光标查询间统一 CoreText 与左上角坐标的变换。Android 用 JNI `NewString` 传入字符和长度，避免对 UTF-16 缓冲调用 `strlen` 或 `NewStringUTF`。循环中用 `DeleteLocalRef` 或局部引用帧清理临时对象。旧版局部引用上限随版本变化，Android 8.0 起已取消固定上限，详见 [Android JNI 兼容性说明](https://developer.android.com/ndk/guides/jni-tips#unsupported-featuresbackwards-compatibility)。

## 6. 事件、帧提交与恢复

| 时点 | UI 线程上的处理 |
| --- | --- |
| 平台事件回调 | 同步处理必须立即答复的触摸仲裁。普通输入、导航和环境变化带实例、代数和序号有序入队。解码图片等异步结果还要校验请求号，同一视图可能已经换图 |
| 下一次帧更新 | 用 `rt.batch(...)` 应用待处理事件，调用调度器 `flush()` 汇总结构和属性变化。应用根约束和文本失效，执行布局、同步测量、画布编码，收集退役通知 |
| 下行提交 | 每宿主每帧至多一次批量提交。先核对协议版本、长度、宿主代数、帧序号与基准帧、引用和拓扑，再创建与挂接或重排，更新属性、框和画布，最后销毁已卸载视图。提交中产生的回调排队，禁止递归进入协调器 |
| 宿主确认 | 生效后推进宿主基准帧，完成映射迁移，按第 3 节结束旧资源持有。拒帧或中途失败时停止在错误基准上继续应用增量 |

**输入框**记录原生编辑序号、文本、选区和组合范围。回写标明依据的序号，拒绝迟到的值。相同文本跳过文本替换，选区单独核对。iOS 有 marked text 或 Android 有 composing span 时暂存更新。组合结束后以最新原生提交为准，重验暂存更新的版本，过期则丢弃。程序设置引起的回调须去回声。用中文输入中重排验证焦点、候选和选区。

**平台认证**单独验收。使用原生输入框还需配置相应自动填充能力。Passkey 需要平台认证请求和服务端配合，iOS 按 [AuthenticationServices](https://developer.apple.com/documentation/authenticationservices/supporting-passkeys) 配置关联域，Android 接入 [Credential Manager](https://developer.android.com/identity/credential-manager)。

**导航**为交互式返回、抽屉关闭和 Predictive Back 分配事务号。开始和进度不销毁页面，取消保留作用域，最终确认才卸载一次。丢弃已终结事务的重复回调。

**恢复**要考虑布局已提交内部几何、画布损伤已被消费。不能指望下一次同输入计算重发完整内容。拒帧后以最后确认的状态重新同步。若宿主重建，更新宿主代数，保留逻辑状态，重新物化当前视图树和映射。资源池更换时分开结清旧池持有，用新池重新建立文本测量与引用，重建背板并标记全视口重绘。确认新基准后恢复增量。用拒帧、旋转、表面丢失和旧回调验证这一流程。

## 7. 分阶段验证

### 7.1 先建立可复核的工作区

在仓库根执行下列命令（如需显式指定上游路径，可先导出 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR`、`HEADLESS_DIR`）。只读核对四个依赖的实际提交和工作树状态。修改代码后先运行 `bash scripts/update-mbti.sh` 并检查本仓接口差异。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
moon version --all
for dep in delta layout locus headless; do
  git -C ".deps/$dep" rev-parse HEAD
  git -C ".deps/$dep" status --short
done
bash scripts/test-native-host-gate.sh
bash scripts/ci.sh
```

[moon.work](../moon.work) 直接选择工作区源码（`.deps/{delta,layout,locus,headless}`），`moon.mod` 的四个 `0.1.0` 不能锁定这些提交。[CI 工作流](../.github/workflows/ci.yml)在推送到 `main` 和拉取请求时，按完整提交 SHA 检出四个上游（`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`），并安装指定版本的 MoonBit。要单独检查最新上游，在 Actions → CI → Run workflow 中勾选 `upstream_main`。两种模式都在 Linux 和 macOS 上运行统一门禁。macOS 另需 iOS 模拟器，Android 专用作业还要求 SDK、NDK 和模拟器。

更新依赖时，先确认 delta 的修复已进入远端 `main`，再核对 layout、locus 与 headless。用干净检出验证四个远端提交并运行上述门禁，通过后再更新 CI 中的 SHA。当前 Android 的 SDK 和 NDK 版本同时受 CI、Gradle 与构建脚本约束，升级时一起核对。

### 7.2 逐阶段提供运行证据

| 顺序 | 操作 | 进入下一阶段前的证据 |
| --- | --- | --- |
| 1. 应用入口与双端按钮 | 替换业务根组件，构建单一导出库并检查符号。执行 C11 往返，iOS 模拟器和 Android 模拟器或设备各启动样例。点击按钮改变一段实际绘制的文字 | 可追踪事件、测量、提交和最终释放。删 runner、破坏原生编译或缺预期产物时对应门禁失败。Android 实际加载 `.so` 并操作 Views |
| 2. 可编辑列表 | 用同一事件记录驱动内存和双端宿主。组合输入时重排，再做头部插入、行高变化、窗口滚动、返回取消与提交、拒帧和重连 | 焦点、选区和锚点正确，旧回调无效，取消不丢页面，提交只卸载一次。对照分层计数，并在无下一帧的退出路径检查资源 |
| 3. 局部画布与真机 | 在该页拖拽图表，测试多指、滚动抢占、读屏、删除最后一个图元、缩放和背板重建。在双端真机反复挂载、交互和卸载 | 与全量重绘像素一致。输入和平台行为逐项通过，严格诊断与宿主资源回到预期基线。根据设备数据决定支持范围 |

每阶段以同场景的系统原生页面作对照，固定设备、系统、刷新率、构建模式、数据规模和运行次数。记录冷启动、首个可操作帧、输入延迟、各阶段耗时的 p50/p95/p99、帧超时比例、同步测量次数、提交字节数、峰值内存及卸载后资源。120 Hz 的帧间隔约为 8.33 ms，还要与系统和 GPU 共享。只有真机结果能说明指定负载下的表现。

## 8. Phase 2 通用 `ViewCtx` 体系与 200 轮高压长稳

Phase 2 在 100% 保留 Phase 1 既有包与门禁的基础上，提供面向业务开箱即用的任意深度递归可组合移动 UI 体系，包依赖保持单向无环：`ui_wire <- ui <- ui_demos <- ui_native`。

### 8.1 通用 `ViewCtx` 构建器门面与零泄漏守门

- [src/ui/pkg.generated.mbti](../src/ui/pkg.generated.mbti) 精确收敛为 **17 个顶层正交通用构建器**（`column`、`row`、`stack`、`box`、`text`、`static_text`、`button`、`static_button`、`image`、`image_reactive`、`scroll_view`、`virtual_list`、`text_field`、`multiline_text_field`、`navigation_stack`、`bottom_sheet`、`canvas_view`）与 **33 个公开类型**（含 10 个 Builder、控制器、核心状态、`UiApp`、`VirtualMobileHost` 与 `FourPartyTextPool`）。
- 全部 10 个 Builder 均提供 `.mount(Self) -> Unit`（消除业务蓝图中的 `ignore(...)` 编译警告噪音）与 `.handle(Self) -> ViewHandle` 正交终结接口；演示根、黄金快照与测试参考光栅隔离在同构包 `src/ui_demos/` 与 `src/ui/` 包私有实现中，不向业务门面泄漏。
- 结构性门禁 [scripts/check-ui-facade.py](../scripts/check-ui-facade.py)（含 `--self-test-mutations` 10 类负向变异资格化）接入 `scripts/ci.sh` 与 `scripts/test-ui-native.sh`，对 `src/`、`src/app/`、`src/ui/` 全部 `.mbti` 导出执行白名单+未知即失败核验，并强制业务演示/模板蓝图与 `README.mbt.md` `@ui` 代码块非注释 `ignore(` 为 `0`。

### 8.2 Run-Once `OwnerScope` 与 `on_cleanup` 闭包自清零

- 每个持续挂载的组件、条件分支（`ViewCtx::mount_dynamic`）、虚拟列表行与导航/抽屉页面都在独立的 `@delta.OwnerScope`（通过 `rt.try_create_child_scope` 创建）中仅构建一次（Run-Once）。
- 在 MoonBit Native Perceus RC 下，按钮 `on_press`、指针 `on_pointer`、滚动 `on_scroll`、输入框 `on_change`/`on_focus`/`on_state_change`、图片 `on_loaded`/`on_failed`、导航/抽屉事务回调及画布 `on_prepare`/`on_pointer`/`on_a11y_action` 极易捕获 `Ref[ViewHandle]`、控制器（持有 `UiCore` 引用）或业务 `RxList`，形成 `UiCore -> callback_slot -> closure -> Ref/Controller/RxList -> UiCore` 强引用环。
- `src/ui/` 视图作用域回调槽位统一使用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` 托管，并在对应子作用域登记 `on_cleanup`：作用域销毁时**主动将回调槽位置空并移除句柄表项**，打破闭环，且 `UiApp::dispose` 严禁以掩盖性的 `.clear()` 绕过 `on_cleanup` 记账，确保任何遗漏在 `active_callback_slot_count()` 与 C11 RSS 门禁上立即红灯。
- 虚拟列表的变高前缀和、最大宽区间查询与 `ListPatch::Reorder` 合法性校验统一委托 `@headless`（`FenwickSizes` / `SpanMaxTree` / `validate_reorder_info`），`src/ui/` 仅内部依赖 `@headless` 而不向公开 `.mbti` 门面暴露任何 `@headless` 类型；`src/ui_wire/` 统一委托 `@locus.validate_frame_view` 校验内嵌画布帧。

### 8.3 四方共享塑形文本池（`1..2147483647`）

- 同构层 [FourPartyTextPool](../src/ui/pkg.generated.mbti) 与可移植 C11 池 [basis_text_pool.h](../platforms/shared/basis_text_pool.h) 共用完全一致的四方引用计数状态机，区分四类持有者：`layout_held`（布局树）、`view_or_scene_held`（已呈现视图或画布场景节点）、`candidate_held`（待提交候选帧）与 `draw_in_flight`（在途绘制票据）。
- 同一帧的 `A -> B -> A` 换回严格遵守 acquire-before-retire，防止提前物理释放（`premature_release_count == 0`）；跨宿主代重连（`basis_ui_reconnect`）先彻底排空旧池并归零旧宿主视图与 CoreText/StaticLayout 资源，再在新池分配新代句柄。

### 8.4 可替换业务根单归档入口、外部独立多包接入与双端独立应用打包

- [src/ui_native/](../src/ui_native/entry.mbt) 作为 Phase 2 唯一 `foreign_library` 导出入口，公开 `pub fn register_app_root(root : (@ui.ViewCtx) -> Unit) -> Unit`（兼容 `set_root`），并经 [scripts/check-ui-abi.py](../scripts/check-ui-abi.py) 强制校验恰好 `1` 个 `moonbit_init`、全部 10 个导出符号与 `#borrow` 边界。
- **外部独立多包业务仓库接入（推荐）**：真实业务工程位于 `basis` 仓库之外，拥有独立 `moon.mod`（声明依赖 `fluxionlab/basis@0.1.0`、`fluxionlab/delta@0.1.0`、`fluxionlab/layout@0.1.0`、`fluxionlab/locus@0.1.0`）与多个业务子包（如 `src/models/`、`src/pages/`）。因 MoonBit `1.0.0-rc2` C 后端仅发射最终 `foreign_library` 根包自身声明的 `#export_name`（依赖子包中的 `#export_name` 会被 DCE 裁剪），提供两种等价方式：
  1. **只读桥接构建（零模板样板）**：在 `basis` 仓库根或任意调用目录（相对路径按调用方 `$PWD` 解析）执行 `bash scripts/build-ui-root.sh --external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn> [--out <dir>]`，在临时 `_build` 目录自动桥接四上游（`delta`/`layout`/`locus`/`headless`）并生成薄 `foreign_library` 包装模块（`fn init` 调用 `@ui_native.register_app_root(@app_entry_pkg.<fn>)` 并转发全部 9 个 `#export_name("basis_ui_*")` 符号），不向外部业务仓库或 `basis` 源码树写入任何文件，直接产出通过 `check-ui-abi.py` 与 `basis_ui_roundtrip --verify-default-root` 的 `ui_native.{a,c}`；
  2. **外部仓自持薄入口包**：外部仓库亦可自行声明 `pkgtype(kind: "foreign_library")` 入口包，在 `fn init` 调用 `@ui_native.register_app_root(...)` 并转发 9 个 `basis_ui_*` 导出后，将生成的 `.c` 产物直接传给 `--custom-root`。
- **静态资源放置与双端独立应用打包**：外部静态图片等资源统一放置于独立目录（如 `<assets-dir>/icons/badge.png`），在 MoonBit UI 中通过 `"asset://icons/badge.png"` 引用：
  - **iOS 独立 `.app` 与 Simulator 烟测**（[scripts/build-ios-ui.sh](../scripts/build-ios-ui.sh)）：`bash scripts/build-ios-ui.sh --custom-root <out>/ui_native.c --assets-dir <assets-dir> --bundle-id <id> --app-name <name> --expect-asset asset://icons/badge.png --smoke-test`，不挂载依赖内置 Showcase 的 `BasisUIHostTests.xctest`，将资产复制到 `<App>.app/assets/` 并 ad-hoc 重签、校验 `_moonbit_init == 1`，在 Simulator 真实安装启动并校验首屏挂载、`asset://` 解码非零尺寸与零崩溃退出；
  - **Android 双 ABI APK 打包与 API 35 烟测**（[scripts/build-android-ui.sh](../scripts/build-android-ui.sh)）：`build` / `smoke` 模式通过 `--assets-dir <dir>` 经 Gradle `-PbasisAssetsDir=<abs_dir>` 只读合入 `android.sourceSets.main.assets.srcDir`（不污染 `platforms/android_ui/app/src/main/assets/`），校验 `arm64-v8a` / `x86_64` 双 ABI `.so` 均满足 `check-ui-jni.py`（42 个 JNI 方法）与 `moonbit_init == 1`，并在 API 35 模拟器执行安装启动与资产解码烟测；
  - **双端宿主确定性与兼容性加固**：Xcode 工程配置 `-fwrapv -fno-strict-aliasing -ffp-contract=off`；C11 / iOS / Android C 桥接的事件序列号统一在 `INT32_MAX` 饱和递增防溢出；Android `StaticLayout` 普通文本与 Canvas 文本均按 `alignW = max(widthPx, maxLineWidthPx)` 执行水平对齐，iOS CoreText 硬换行统一覆盖独立 `\r`；双端图片解码均前置尺寸与 `64 MiB` 预算预检，Android 具备 OOM 降级、私有/注册表位图所有权分离与 `OP_UNREGISTER_IMAGE` / 同 ID 覆盖解绑回收防护；iOS 与 Android 统一 `alpha == 0` `tint` 语义，C11 宿主支持 UTF-16 代理对转 4 字节 UTF-8、孤立代理项 `IMAGE_FAILED` 上行及 `file:///` `%XX` 解码（拒绝 `%00` 与非法 `%`）；Android `BasisUIActivity` 覆盖 API 30–35 全版本返回键（含 Android 13 `SDK_INT == 33` 的 `OnBackInvokedCallback` 注册与反注册）；`BasisUIHost.requestFrameForInstance(int)` / `UiNative.requestFrameForInstance(int)` 提供按实例 ID 的静态异步唤醒入口。
- **既有单文件快捷模式与 CI 仓外端到端门禁**：`scripts/build-ui-root.sh --custom <mbt-file> <fn-name>` 与 `scripts/test-ios-ui.sh --custom-root` 100% 向后兼容；[scripts/test-external-app.sh](../scripts/test-external-app.sh) 已接入 `scripts/test-ui-native.sh` 与三平台 CI，每次运行都在 `$BASIS_ROOT` 之外的真实临时目录动态生成含 2 个子包与外部 PNG 资产的只读多包业务工程并贯通 C11、iOS Simulator 与 Android API 35 端到端验证。完整操作步骤见 [docs/ui-v2/run.md](ui-v2/run.md)。

### 8.5 200 轮跨页面高压长稳验收口径

- 压测根 `endurance_composite_root`（`src/ui_demos/endurance_demo.mbt`，`select_root(4)`）每轮同时挂载并交互：嵌套圆角卡片、`50,000` 行可变高 `virtual_list`（每轮创建全新 `RxList` 与 Fenwick 树）、`navigation_stack` 详情页推入弹出、`bottom_sheet` 开关、`@locus` `canvas_view` 同步指针拖拽与脏区重绘、宿主拒帧与重同步恢复，并在用户回调中故意构造捕获 `Ref[ViewHandle]`、控制器与 50,000 行 `RxList` 的 Perceus RC 环诱饵；偶数轮走完整正常销毁，奇数轮在活动抽屉与画布指针捕获状态下无下一帧直接退出。
- 四端自动化验收标准：
  1. **同构三后端**（`native`/`js`/`wasm-gc`，`scripts/test-moon.sh`）：200 轮逐轮与终态 `is_clean() && is_strictly_clean()`、视图/回调槽位/画布/导航浮层/文本池全部归零；
  2. **C11 常规 Release + ASan/UBSan**（`scripts/test-ui-native.sh`）：第 `40, 80, 120, 160, 200` 轮采集进程实时 RSS（macOS `mach_task_basic_info` / Linux `/proc/self/statm`），断言 Release 模式预热后净增长有界且无单调线性泄漏（`rss_stable=1 clean=1`），ASan/UBSan 模式 0 内存错误且全部计数归零；
  3. **iOS Simulator**（`platforms/ios_ui/BasisUIHostTests.m`、`scripts/test-ios-ui.sh`）：真实 UIKit `UIView`/CoreText（`deterministicMeasure = NO`）连续 200 轮，断言每轮 `cfReleaseCount == cfAllocCount`、跨 200 轮追踪弱引用 `weak_remaining == 0`、`reShapeDuringDrawCount == 0` 且严格归零；
  4. **Android API 35 模拟器**（`platforms/android_ui/.../BasisUIHostInstrumentedTest.java`、`scripts/build-android-ui.sh`）：真实 Android `View`/`StaticLayout`/JNI 连续 200 轮，断言每轮视图表/字形池/`nativeJniDiagnostics()` JNI 活跃宿主、弱全局引用与回调局部引用严格归零（`jni_leaks=0 clean=1`）。

### 8.6 iOS Simulator 进程内 `.dylib` 热重载、确定性状态重放与原生 Dev HUD

为消除真实 iOS Simulator 迭代中 15～25 秒的冷重装反馈延迟，同时零修改 `src/ui/`、`src/ui_native/` 与任何 Phase 1 锁定目录，`platforms/ios_ui/` 与 `scripts/preview-ios-ui.sh` 提供完全运行在真实 UIKit + CoreText 上的开发态热重载工具链：

- **双模后端函数表（`BasisUIBackend.{h,m}`）**：将 `BasisUIHost` / `BasisUIHostViewController` 对底层运行时与 `basis_ui_*` 的 16 个 C-ABI 调用统一经函数表分发；生产态与 `iphoneos` 真机 SDK 严格走静态符号表（编译期 `#if TARGET_OS_SIMULATOR` 隔离，零 `dl*` 与开发态符号、`_moonbit_init == 1`）；仅在模拟器且显式传入 `BASIS_DEV_MODE=1` 时启用 `dlopen(path, RTLD_NOW | RTLD_LOCAL)` 加载独立 `app_v<N>.dylib`（依托 Darwin 双层命名空间隔离各代堆与回调桩）。
- **亚 2 秒增量构建与零依赖监听（`scripts/preview-ios-ui.sh` + `tools/basis_tool`）**：面向外部业务工程运行零 `python3` / 零 `npm`；通过 `MOON_CC`/`MOON_AR` 零成本垫片、隔离 `--target-dir` 与预编译缓存的 `iphonesimulator` `runtime`/`backtrace`/`utf`/`env`/`stub` 对象文件增量生成并签名 `app_v<N>.dylib`；支持默认内置根、`--custom` 单文件根与只读 `--external-mod`（自动挂载 `<dir>/assets` 或显式 `--assets-dir`，严格拦截非法 `asset://` 路径与越界符号链接）；经模拟器自身数据容器 `Library/Caches/BasisPreview/` 原子信箱触发热重载、资产版本重解码与编译错误横幅恢复（宿主进程 `PID` 不变，热更新阶段零 `xcodebuild` / 零 `simctl install`）。
- **严格排空与有界状态重放（`BasisUIDevReplay.{h,m}`）**：热切前按 `unregister_wake_all -> destroyAllViews -> basis_ui_dispose == 1 -> isPoolClean && deinitPool == 0 -> dlclose == 0` 排空旧代；开发态自动录制上行交互事件并做同类连续事件有界合并（上限 `512`），新代挂载后按序重放（ID 漂移回退 `(a11yLabel, viewKind)`，删改节点安全跳过不崩溃，支持重置回首屏；手动 HUD 重载在无新 `.dylib` 时复用同后端保留重放队列重挂载，避免重复 `dlopen` 同路径）。
- **独立容器隔离的原生 Dev HUD（`BasisUIDevHUD.{h,m}`）**：开发态下以 `businessContainerView` 作为业务树根，`BasisUIDevHUDView` 叠放于兄弟层（零 `activeViewCount`/`root_children` 污染，折叠态仅悬浮胶囊命中、其余 100% 穿透），提供基于真实 UIKit `frame` 与 `BasisUICoreTextParagraph` 单一权威的线框点选检查、对齐 `modalA11yIsolate` 活跃交互层的 `< 44×44pt` 触控热区审计，以及跨热重载与重置持久保持的 Dark Mode / `fontScale` 环境覆盖。
- **自动化门禁接线**：`scripts/test-ios-preview.sh`（默认 `--phase all` 覆盖前置 `python3`/`npm` 毒化检验、10 项负向判别自检、只读外部多包工程、单文件 `--custom` 与默认内置根、10 轮连续热重载洁净度、深层状态重放与删节点容错、Dev HUD 几何/热区/环境覆盖）已在 macOS 下接入 `scripts/test-native-hosts.sh`（随 `bash scripts/ci.sh` 与 GitHub Actions `macos-latest` 自动运行）。
