# FluxionLab 全栈全景与 `basis`（L3 Mobile）架构参考指南

> **文档定位声明**：本文档面向接手开发 `fluxionlab/basis` 的独立 Agent，完整说明 FluxionLab 全栈架构全景、已完成上游模块（`@delta`、`@layout`、`@locus`）的真实接口地图、与同层 Web 框架 `@facet` 的范式对照，以及 iOS / Android 编译到原生的推荐运行时流水线与工程防坑经验。
> **不可违背的目标、非目标与质量红线以 [`docs/agent-project-profile.md`](agent-project-profile.md) 为最高准则**；本文档中的模块划分细节、桥接协议示意与实施建议供立项与设计阶段参考，允许在具体编排任务中根据实测证据灵活演进。

---

## 1. FluxionLab 全栈版图与 `basis` 的生态位

FluxionLab 是一套基于 **100% MoonBit 1.0** 构建的全栈与跨端软件栈，全系围绕同一套核心方法论展开——**将应用状态、实体关系、几何布局、2D 场景图与 UI 视图全部建模为确定性作用域（`OwnerScope`）下的细粒度增量差分计算（`O(|Δ|)` Patch 代数）**，彻底消除异构语言技术栈在跨层时“把结构化增量拍扁成快照、再在下一层花 `O(N)` 重新 Diff”的阻抗失配。

### 1.1 纵向分层统一与横向三组 L3 分化

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│                   应用业务代码：状态与领域逻辑 100% 跨五端共享                   │
├───────────────────────────────────────────────────────────────────────────────┤
│ L1: fluxionlab/axiom    — 声明式实体关系引擎、业务规则、端云同构增量 Patch 同步   │
├───────────────────────────────────────────────────────────────────────────────┤
│ L0: fluxionlab/delta    — Arena 无环响应式信号 + O(|Δ|) 集合 Patch 代数内核 [已完]│
├───────────────────────────────────────────────────────────────────────────────┤
│ L2: 跨端无头与几何/图形共核 (100% 纯 MoonBit，三后端零宿主耦合)                  │
│     ├─ fluxionlab/layout   : 增量 Flexbox/Grid 布局引擎与文本测量缓存      [已完]│
│     ├─ fluxionlab/locus    : 保留模式 2D 矢量场景图、多矩形脏区与命中路由   [已完]│
│     └─ fluxionlab/headless : 无头虚拟滚动、树投影、逆 Patch 撤销栈与表单模型     │
├───────────────────────┬───────────────────────────┬───────────────────────────┤
│   L3-Group 1: Web     │   L3-Group 2: Desktop     │   L3-Group 3: Mobile      │
│   (fluxionlab/facet)  │     (macOS + Windows)     │   (fluxionlab/basis) [本仓]│
│  --target js/wasm-gc  │     --target native       │     --target native       │
├───────────────────────┼───────────────────────────┼───────────────────────────┤
│ • 语义化 DOM 细粒度直绑 │ • 桌面高密度鼠键组件与多窗口 │ • 触控手势与移动导航栈契约  │
│ • 浏览器原生 CSS 引擎   │ • GPU 保留场景图统一渲染控件 │ • 单帧扁平二进制突变缓冲     │
│ • 同构 SSR / Hydration │   (layout + locus 直驱)   │   直驱 UIKit / AndroidView│
│ • 局部嵌入 locus 画布   │ • 原生窗口/菜单/IME/字体外壳 │ • 局部嵌入 <LocusView> 画布│
└───────────────────────┴───────────────────────────┴───────────────────────────┘
```

### 1.2 为什么移动端（`basis`）选择「AOT 原生机器码 + 增量指令直驱原生控件 + 局部 `locus` 画布」？

1. **对比 React Native / NSH (TSX + QuickJS)**：RN 与 NSH 的业务与响应式图运行在 JS 虚拟机（Hermes / QuickJS）中；而 `basis` 通过 MoonBit `--target native`（C / LLVM 后端）直接 AOT 编译为与 Xcode / Android NDK 静态链接的原生机器码，采用非原子 Perceus 精确引用计数——**无虚拟机冷启动开销、无 JIT App Store 合规风险、无 GC Stop-The-World 掉帧停顿**。
2. **对比 Flutter（全屏 GPU 自绘一切）**：iOS 与 Android 是封闭沙盒操作系统，大量系统级核心体验锁死在原生视图的私有特权中——例如原生输入框（`UITextField`/`UITextView`、`EditText`）自带的短信验证码自动填充、Passkey 钥匙串生物识别、系统放大镜选词与翻译菜单、原生 `UIScrollView` 弹簧阻尼与侧滑返回手势中断曲线，以及与原生地图/相机/WebView/支付组件的**零纹理拷贝同层混排**。同时，手机单屏可见控件数通常仅数十至一两百个，完全处于 `UIKit`（`CoreAnimation`）与 `Android RenderNode` 的性能甜点区内。
3. **兼得自绘上限**：当业务需要复杂图表、无限白板或自定义矢量动效时，直接在原生视图树中挂载 `<LocusView>` 叶子节点，由已完成的 `@locus` 保留模式 2D 场景图驱动 `CAMetalLayer` / `CoreGraphics`（iOS）或 `SurfaceView` / `Canvas` / `Vulkan`（Android），既不牺牲常规 UI 的 100% 原生系统特权，又拥有无上限的 2D 图形表现力。

---

## 2. 与同层 Web 框架 `fluxionlab/facet` 的核心范式对齐

`fluxionlab/facet` 已在 Web 端验证了 FluxionLab 的 L3 声明式 UI 范式。`basis` 虽面向移动端原生控件与触控模态（不应照搬 HTML 标签名），但在**组件心智模型**上与 `facet` 保持高度一致，以便人类开发者与 AI Agent 在全栈间零摩擦切换：

1. **静态级联构建器 DSL 与「蓝图 / 物化解耦」**：
   - 使用普通静态构建函数配合 MoonBit 原生 `..` 级联操作符描述视图树（例如 `column()..padding(16.0)..rx_bg(bg_color)..children([...])`），拒绝任何黑盒 AST 宏魔法，所有可配属性与事件签名 100% 体现在 `.mbti` 接口中。
   - **构建与宿主物化解耦**：组装视图节点蓝图（Blueprint）时不直接触发 `extern "C"` 原生视图创建；只有将根视图挂载到某个宿主（真实原生桥宿主或纯内存 `VirtualHost`）时才分配原生节点 ID 与响应式订阅。
2. **纯函数 Run-Once 组件与显式组合**：
   - 组件就是一个在独立子 `@delta.OwnerScope` 中**只运行一次**的普通 MoonBit 函数（绝不在状态更新时重跑组件函数）。
   - 组件定制通过显式的具名可选视图插槽（如 `header? : ViewNode`）与类型安全的构建器修饰闭包（Modifier）完成。
3. **外科手术式 `@delta` 直驱绑定**：
   - 单值响应式属性接受可追踪读取闭包 `() -> T`（及便捷的 `Atom` / `Computed` 辅助包装），同时兼容 `@delta.Atom`、`@delta.Computed` 与内联派生表达式；
   - 动态子视图列表直接订阅 `@delta.RxList` 的 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`Clear`、`ReplaceAll`），每个列表项拥有独立子 `OwnerScope`——`Reorder` 仅发出原生子视图移动指令而不销毁重建项视图，`Splice` 删除时确定性销毁被删项的子作用域。

---

## 3. 已完成上游仓库（`@delta` / `@layout` / `@locus`）真实接口对接地图

在立项设计任何子包前，请直接查阅 `.deps/{delta,layout,locus}/src/**/pkg.generated.mbti`。以下是三个上游库现成可用的关键能力对接点：

### 3.1 `fluxionlab/delta`（`.deps/delta`，L0 响应式与集合代数）
- **运行时与作用域**：`@core.Runtime::new()`、`rt.create_scope() -> OwnerScope`、`scope.with_scope(...)`、`rt.current_scope()`、`rt.on_cleanup(...)`、`rt.batch(...)`、`QueueScheduler::new()`（极适合用作移动端 VSync 帧级合并调度器，使帧内多次状态修改合并到 VSync Tick 统一刷清）以及 `rt.diagnostics().is_clean()`。
- **信号与集合**：`@delta.atom`、`@delta.computed`、`@delta.autorun_with_options(rt, scheduler?, ...)`、`@list.RxList::on_change`（产出 `Array[@patch.ListPatch[T]]`）、`@delta.create_single_selection` / `@selection.Selector`（`O(1)` 列表项高亮切换）、`@delta.rx_time`（线性时间不等式定时器）。

### 3.2 `fluxionlab/layout`（`.deps/layout`，L2 增量布局与文本测量缓存）
- **核心引擎入口**：`@layout.LayoutEngine::new(rt, wire_initial_capacity?)`。
- **节点生命周期与 64 位关联标签**：
  - `engine.create_node(style?, user_tag? : UInt64, owner?) -> LayoutNodeId`
  - `engine.create_text_node(text, text_style?, style?, user_tag? : UInt64, owner?) -> LayoutNodeId`
  - **关键设计点**：`user_tag : UInt64` 可直接无损编码 `basis` 分配的带代数 `NativeViewId`（32 位槽位下标 + 32 位代数），当 `LayoutEngine` 返回增量 `Array[LayoutPatch]` 时，无需查哈希表即可 `O(1)` 定位目标原生视图且天然免疫同帧槽位销毁复用的 ABA 误写！
- **响应式绑定**：`engine.bind_style(node, scheduler?, () -> BoxStyle)`、`engine.bind_text(node, scheduler?, () -> (String, TextStyle))`、`engine.bind_children(parent, rx_child_ids, scheduler?)`。
- **增量求解与像素网格对齐**：
  - `engine.compute_incremental(root, avail_w, avail_h, measurer, scale_factor?) -> ComputeResult`（或直接产出二进制缓冲的 `compute_wire_view`）。
  - 返回的 `Array[LayoutPatch]` 已严格保证**同帧内所有 `Remove` 排在所有 `Upsert` 之前**；`LayoutFrame` 同时携带**未滚动父相视口框 `rect()`**、**滚动内容溢出总尺寸 `content_size()`**、`first_baseline()` 与 **`shaped_text_id()`**，并已按传入的屏幕 `scale_factor`（如 iOS `@2x`/`@3x`、Android `density`）完成无裂缝累积边缘像素对齐。
- **文本测量与塑形句柄回收**：
  - 原生宿主（或测试宿主）实现 `@layout.TextMeasurer` Trait（接收 `String`、`TextStyle` 与宽高约束，返回 `TextMeasureResult` 含 `ShapedTextId`）及可选的 `@layout.TextLayoutQuery`（UTF-16 光标框与点击命中偏移）；
  - 每帧布局完成后调用 `engine.release_retired_shaped_texts(measurer)`（或 `drain_retired_shaped_texts()` 编码进下行销毁指令），确定性释放宿主侧不再使用的 `CTFrame` / `StaticLayout` 缓存对象。

### 3.3 `fluxionlab/locus`（`.deps/locus`，L2 嵌入式 2D 场景图画布）
- **核心入口**：`@locus.scene_graph(rt)`、`@locus.pointer_router(rt)`。
- **帧输出与交互**：当 `<LocusView>` 画布子树 `scene.is_dirty()` 为真时，调用 `@locus.render_frame_wire(scene, viewport?) -> Bytes`（24 字节头、全程 8 字节自然对齐的小端二进制流，内含多矩形 `damage_rects` 与平衡状态栈绘制指令）跨 FFI 交给原生画布视图光栅化；原生触摸坐标换算为 `<LocusView>` 局部逻辑像素后直接喂给 `PointerRouter` 分发命中事件。

---

## 4. 移动端推荐运行时帧流水线（MoonBit ↔ C-ABI ↔ iOS / Android）

为把跨语言桥接开销压到理论最低（与纯 Rust 原生引擎同级），推荐围绕**平台 VSync 帧时钟（iOS `CADisplayLink` / Android `Choreographer`）**组织单线程确定性闭环：

```mermaid
sequenceDiagram
    participant OS as Native Host (UIKit / Android Views)
    participant Bridge as Flat Binary C-ABI / JNI Bridge
    participant Basis as MoonBit basis Coordinator
    participant Layout as @layout.LayoutEngine

    OS->>Bridge: 1. 上行事件批次 (触摸/手势/滚动偏移/输入文本/软键盘与SafeArea变化)
    Bridge->>Basis: dispatch_events(bytes) -> rt.batch(...) 更新 @delta 信号
    OS->>Basis: 2. VSync Tick (on_frame: timestamp_ms, viewport_w, viewport_h, scale_factor)
    Basis->>Basis: queue_scheduler.flush() 收集视图创建/属性更新/子列表 Splice & Reorder
    Basis->>Layout: 3. compute_incremental(root, viewport, host_measurer, scale_factor)
    Layout-->>OS: (仅缓存未命中时) 同步 C 回调测量文本 -> CoreText / StaticLayout 返回尺寸 + ShapedTextId
    Layout-->>Basis: 返回先 Remove 后 Upsert 的增量 Array[LayoutPatch] + 退役 ShapedTextId 列表
    Basis->>Bridge: 4. 单帧单次提交 8 字节对齐 ViewMutationBuffer (含可选 <LocusView> 绘制帧)
    Bridge->>OS: 按序批量执行: ① Create & 拓扑挂载/重排 -> ② SetFrame/改属性 -> ③ Destroy & 释放文本句柄
```

### 4.1 MoonBit Native 交叉编译链路（零审核风险）

MoonBit `--target native` 的 C 后端可将整个 MoonBit 应用与框架（`delta` + `axiom` + `layout` + `locus` + `basis`）编译为纯标准 C 代码 / 静态库（`.a`）：
- **iOS 侧**：直接由 Xcode 的 Apple Clang 编译为 `arm64`（真机）与 `arm64`/`x86_64`（模拟器）静态库或 XCFramework，与薄 Objective-C / Swift 宿主壳静态链接，**完全不含 JIT，100% 符合 App Store 审核规则**。
- **Android 侧**：直接由 Android NDK Clang（CMake）编译为 `arm64-v8a` / `x86_64` 共享库 `libbasis_app.so`，通过薄 C JNI 桥接层（建议用 `ByteBuffer.allocateDirect` 共享直接字节缓冲避免 JNI 数组拷贝）驱动 Kotlin/Java 原生 `View` 执行器。

---

## 5. 双端原生实现五大关键防坑指南

1. **线程隔离与 FFI 指针借用安全**：
   - MoonBit Native 采用非原子 Perceus 引用计数，同一个 `Runtime` 必须严格绑定在单个线程（推荐直接驻留 UI 主线程，这样在 `LayoutEngine::compute_incremental` 期间同步回调主线程字体引擎零跨线程等待；重度后台任务可在独立 Worker 线程运行独立 `Runtime` 并通过纯字节消息通信）。
   - 原生多线程能力（`URLSession`/`OkHttp` 网络、文件/数据库 IO）完成后，**必须先将纯字节结果切回主线程队列（`dispatch_async(dispatch_get_main_queue(), ...)` / `Handler(Looper.getMainLooper())`）再调用 MoonBit 入口函数**。
   - 跨 C-FFI 传递的 `Bytes` / 缓冲区指针仅在当次函数调用栈内有效，C / ObjC / JNI 宿主必须当场解码消费或拷贝，**严禁跨帧缓存裸指针**。
2. **原生滚动容器切勿二次叠加滚动偏移**：
   - `@layout` 产出的 `LayoutFrame.rect()` 始终是**未滚动的父容器内容空间坐标**，同时 `LayoutFrame.content_size()` 给出滚动域总宽高。
   - iOS `UIScrollView`（通过内部修改 `bounds.origin` 实现滚动）与 Android `ScrollView` 的子视图只需直接设置未滚动的 `rect` 并将 `content_size` 写入 `UIScrollView.contentSize`；切勿在子视图坐标上再减去 `scroll_offset`，否则会导致双倍滚动。
3. **iOS `UIView.transform` 与 `UIView.frame` 冲突陷阱**：
   - 在 UIKit 中，一旦某个 `UIView.transform` 不是单位矩阵（`CGAffineTransformIdentity`，例如正在执行缩放/旋转动画），直接读写 `view.frame` 在苹果官方文档中属于**未定义行为**！iOS 宿主执行 `SetFrame(x, y, w, h)` 时，若视图带有非单位变换，必须改为设置 `view.bounds = CGRectMake(0, 0, w, h)` 与 `view.center = CGPointMake(x + w * anchorX, y + h * anchorY)`。
4. **中日韩（CJK）输入法拼音组合态保护（受控输入框核心痛点）**：
   - 当原生 `UITextField`/`UITextView` 或 Android `EditText` 处于拼音/日文假名选词组合态（iOS `markedTextRange != nil`，Android 存在 `BaseInputConnection.getComposingSpanStart`）时，若 MoonBit 侧响应式回写强行重置 `textField.text = newText`，会直接打断用户正在输入的拼音候选串！
   - 原生宿主应用文本属性更新时，必须先检查：① 新字符串是否与宿主当前字符串已完全相等（相等则直接短路跳过）；② 若处于 IME `markedTextRange` / Composing 状态，延迟受控格式化回写或保留组合态区间。
5. **移动端安全区（Safe Area）与软键盘动态避让建模**：
   - 将屏幕尺寸、`safe_area_insets`（刘海/灵动岛/底部 Home Indicator）与 `keyboard_height`（含键盘动画时长/曲线元数据）建模为宿主根上下文暴露的一等公民 `@delta` 响应式信号，使页面布局或底部输入栏可通过 `@layout` 边距绑定实现丝滑跟手避让。

---

## 6. 面向自动化迭代的双层测试验证建议

为让后续编排任务在不启动笨重模拟器的情况下也能极速闭环验证 95% 的逻辑：
1. **L3 纯内存同构验证层（`bash scripts/ci.sh` 毫秒级必跑）**：
   - 构建一个 100% 纯 MoonBit 的 `VirtualHost`（在内存中模拟原生视图注册表、父子树、属性表、确定性等宽 `VirtualTextMeasurer` 与二进制 `ViewMutationBuffer` 解码重放器）。
   - 通过向 `basis` 注入上行模拟触摸/输入/导航/软键盘事件并驱动帧 Tick，直接对虚拟视图树快照、每帧产出的指令条数（断言 `O(|Δ|)`）、指令安全顺序以及卸载后的四层 `RetainedDiagnostics` 归零做严格黑盒断言——这一层可在 `native`、`js`、`wasm-gc` 三后端全量运行。
2. **原生 C 桥与真机/模拟器集成验证层**：
   - 在 `platforms/ios` 与 `platforms/android` 中编写消费同一套二进制协议的薄原生宿主执行器，配合 C 层协议解码单元测试及 macOS 本机 `xcodebuild` / Android NDK 编译检查，确保跨语言二进制布局与生命周期在真实编译器下零偏差。
