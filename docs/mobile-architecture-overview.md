# FluxionLab 全栈全景与 `basis`（L3 Mobile）架构参考指南

> **文档定位声明**：本文档面向接手开发 `fluxionlab/basis` 的独立 Agent，完整说明 FluxionLab 全栈架构全景、已完成上游模块（`@delta`、`@layout`、`@locus`）的真实接口地图、MoonBit 1.0 Native C-FFI 底层契约，以及 iOS / Android 编译到原生的推荐运行时流水线与工程防坑经验。
> **不可违背的目标、非目标与验收红线以 [`docs/agent-project-profile.md`](agent-project-profile.md) 为最高准则**；本文档中的模块划分细节、桥接协议示意与实施建议供立项与设计阶段参考，允许在具体编排任务中根据实测证据灵活演进。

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

1. **对比 React Native / NSH (TSX + QuickJS)**：RN 与 NSH 的业务与响应式图运行在 JS 虚拟机（Hermes / QuickJS）中；而 `basis` 通过 MoonBit `--target native` 直接 AOT 编译为与 Xcode / Android NDK 链接的原生机器码，采用非原子 Perceus 精确引用计数——**无虚拟机冷启动开销、无 JIT App Store 合规风险、无 GC Stop-The-World 掉帧停顿**。
2. **对比 Flutter（全屏 GPU 自绘一切）**：iOS 与 Android 是封闭沙盒系统，大量核心体验锁死在原生视图的私有特权中——例如原生输入框（`UITextField`/`UITextView`、`EditText`）自带的短信验证码自动填充、Passkey 钥匙串生物识别、系统放大镜选词与翻译菜单、原生 `UIScrollView` 弹簧阻尼与侧滑返回手势中断曲线，以及与原生地图/相机/WebView/支付组件的**零纹理拷贝同层混排**。手机单屏可见控件数通常仅数十至一两百个，完全处于 `UIKit`（`CoreAnimation`）与 `Android RenderNode` 的性能甜点区内。
3. **兼得自绘上限**：当业务需要复杂图表、无限白板或自定义矢量动效时，直接在原生视图树中挂载 `<LocusView>` 叶子节点，由已完成的 `@locus` 保留模式 2D 场景图驱动原生画布表面，既不牺牲常规 UI 的 100% 原生系统特权，又拥有无上限的 2D 图形表现力。

---

## 2. 与同层 Web 框架 `fluxionlab/facet` 的核心范式对齐

`fluxionlab/facet` 已在 Web 端验证了 FluxionLab 的 L3 声明式 UI 范式。`basis` 面向移动端原生控件与触控模态（不应照搬 HTML 标签名），但在**组件心智模型**上与 `facet` 保持同构，以便开发者与 AI Agent 在全栈间零摩擦切换：

1. **静态级联构建器 DSL 与「蓝图 / 物化解耦」**：
   - 使用普通静态构建函数配合 MoonBit 原生 `..` 级联操作符描述视图树（拒绝任何黑盒 AST 宏魔法，所有属性与事件签名 100% 体现在 `.mbti` 接口中）。
   - **构建与宿主物化解耦**：组装视图蓝图时不直接调用 `extern "C"`，使同一套组件代码既能挂载至真实 iOS/Android 宿主，也能挂载至三后端通用的纯内存 `VirtualHost` 进行确定性测试。
2. **纯函数 Run-Once 组件与显式组合**：
   - 组件是在独立子 `@delta.OwnerScope` 中**只执行一次**的普通 MoonBit 函数（状态更新绝不重跑组件函数），通过具名可选视图插槽与类型安全构建器修饰闭包（Modifier）组合。
3. **外科手术式 `@delta` 直驱绑定**：
   - 单值响应式属性接收可追踪读取闭包 `() -> T`（及便捷 `Atom`/`Computed` 包装），同时兼容 `@delta.Atom`、`@delta.Computed` 与派生表达式；
   - 动态子视图列表直接订阅 `@delta.RxList` 的 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`Clear`、`ReplaceAll`）：`Reorder` 仅发出原生子视图重排指令而不销毁重建项视图，`Splice` 删除时确定性销毁被删项的子作用域；超长列表结合窗口化复用投影（仅对可见窗口附近的项建立 `@layout` 与原生节点，避免一次性实例化万级原生 View）。

---

## 3. 已完成上游仓库（`@delta` / `@layout` / `@locus`）真实接口地图

立项前请直接核对 `.deps/{delta,layout,locus}/src/**/pkg.generated.mbti`（真实签名以 `.mbti` 为准）：

### 3.1 `fluxionlab/delta`（`.deps/delta`）
- 导入根包 `"fluxionlab/delta"`（`@delta`）即可访问统一重导出的核心原语：`@delta.Runtime::new()`、`rt.create_scope() -> OwnerScope`、`scope.with_scope(...)`、`rt.current_scope()`、`rt.on_cleanup(...)`、`rt.batch(...)`、`@delta.QueueScheduler::new()`（推荐用作移动端 VSync 帧级合并调度器）、`@delta.atom`、`@delta.computed`、`@delta.autorun_with_options(rt, scheduler?, ...)`、`@delta.RxList::on_change`（产出 `Array[@delta.ListPatch[T]]`）、`@delta.create_single_selection` / `@delta.Selector`、`@delta.rx_time` 及 `rt.diagnostics().is_clean()`。

### 3.2 `fluxionlab/layout`（`.deps/layout`）
- **核心入口**：`@layout.LayoutEngine::new(rt, wire_initial_capacity?)`。
- **节点与 64 位关联标签**：
  - `engine.create_node(style?, user_tag? : UInt64, owner?) -> LayoutNodeId`
  - `engine.create_text_node(text, text_style?, style?, user_tag? : UInt64, owner?) -> LayoutNodeId`
  - `user_tag : UInt64` 可直接无损编码 `basis` 分配的带代数 `NativeViewId`（32 位槽位下标 + 32 位代数），消费增量 `LayoutPatch` 时 `O(1)` 直达目标视图并免疫同帧槽位复用的 ABA 误写。
- **响应式绑定**：`engine.bind_style(node, scheduler?, () -> BoxStyle)`、`engine.bind_text(node, scheduler?, () -> (String, TextStyle))`、`engine.bind_children(parent, rx_child_ids, scheduler?)`。
- **增量几何求解**：
  - 视口定宽高场景直接调用 `engine.compute(root, viewport_w, viewport_h, measurer, scale_factor?) -> ComputeResult`（该方法内部即为增量求解；若需自定义 `AvailableSpace` 约束则调 `engine.compute_incremental(root, avail_w, avail_h, measurer, scale_factor?)`）。
  - **指令合并注意**：`ComputeResult` 中的 `Array[LayoutPatch]` 已保证先 `Remove` 后 `Upsert` 且按 `scale_factor` 完成无裂缝累积边缘像素对齐（`LayoutFrame` 含未滚动父相 `rect()`、溢出总尺寸 `content_size()`、`first_baseline()` 与 `shaped_text_id()`）。由于新创建的原生视图必须先在宿主完成 `CreateView` 与父子挂载后才能应用 `SetFrame`，`basis` 应将 `ComputeResult` 的 `Upsert` 帧合并编码进自身 `ViewMutationBuffer` 的第 ② 阶段（属性与布局框阶段），而非在视图尚未创建前单独直发 `@layout` 裸二进制流。
- **文本测量与塑形句柄位宽对齐（重要！）**：
  - 宿主通过 `@layout.TextMeasurer`（及可选 `@layout.TextLayoutQuery`）提供同步文本测量；每帧布局后调用 `engine.drain_retired_shaped_texts()`（或 `release_retired_shaped_texts`）通知宿主释放退役 `CTFrame` / `StaticLayout`。
  - **跨库 ID 域对齐**：`@layout.ShapedTextId` 底层包装 `UInt64`（`0UL` 为空），而 `@locus.ShapedTextId` 底层包装正 31 位 `Int32`（`<= 0` 归一为空，有效域 `1..2147483647`）。因此原生宿主的塑形文本缓存池应统一分配 **`1..2147483647` 的正 32 位整型句柄**，即可在 `@layout` 与 `@locus` 间无损互通。

### 3.3 `fluxionlab/locus`（`.deps/locus`）
- **核心入口**：`@locus.scene_graph(rt)`、`@locus.pointer_router(rt)`、`@locus.wire_encoder()`。
- **局部脏区绘制与持久画布注意**：`@locus.render_frame_wire(scene, viewport?, config?, encoder?)`（配合 `@locus.DisplayListConfig::with_pixel_snap(scale_factor)` 与可复用 `WireEncoder`）输出的是**仅覆盖当帧 `damage_rects` 的局部裁剪绘制指令流**！在移动端双缓冲/三缓冲交换链（如 `CAMetalLayer.nextDrawable()` 或 Android `SurfaceView`）中，原生 `<LocusView>` 必须将局部脏区指令增量合成到**持久离屏纹理/位图（Persistent Backing Texture/Bitmap）**再上屏（并在表面初始化、尺寸变化或纹理丢失时调用 `scene.mark_full_viewport_dirty()`），同时一并排空 `scene.drain_retired_shaped_texts()`。
- **移动端触摸退场与手势冲突**：`@locus.PointerRouter` 默认面向桌面持久光标设计，在 `Up` 后仍保留指针悬停状态（`RouterDiagnostics.active_pointers > 0`）。移动端触摸在收到 `Up` 或 `Cancel` 时，**必须紧接调用 `router.pointer_leave_viewport(scene, pointer_id)` 与 `router.remove_pointer(pointer_id)`** 以释放触摸状态并保证 `router.diagnostics().is_clean()`；当画布内节点捕获指针（`router.captured_node(pid) != None`）或拦截冒泡时，通知父级原生 `UIScrollView` / `ScrollView` 禁止中途抢占滚动手势（如 Android `requestDisallowInterceptTouchEvent(true)`）。

---

## 4. MoonBit 1.0 Native C-FFI 铁律与双端宿主流水线

### 4.1 MoonBit 1.0 (`--target native`) C-FFI 四大底层契约

根据 MoonBit 1.0 运行时（`moonbit.h` / `runtime.c`）与 `--deny-warn` 编译器规则，桥接层 `src/ffi` 必须遵守以下契约：

1. **`pkgtype(kind: "foreign_library")` 与 `moonbit_init()`**：
   - 原生导出包在 `moon.pkg` 中配置 `supported_targets = "native"` 与 `pkgtype(kind: "foreign_library")`。iOS / Android 宿主在主线程首次调用任何 `#export_name` 导出函数前，**必须先调用一次 `moonbit_init()`** 初始化 MoonBit 模块全局状态。
   - `#export_name` 函数签名仅允许 C 兼容基础标量或字节/字符串句柄，**禁止包含闭包 `FuncRef`、泛型或可选参数**。
2. **`#borrow` vs `#owned` 引用计数所有权（防编译报错与 120fps 内存泄漏）**：
   - 在 `--deny-warn` 下，`extern "C"` 函数的指针类参数（`Bytes`、`String`、`FixedArray[_]`）**必须显式标注 `#borrow(...)` 或 `#owned(...)`**（未标注既会触发警告导致 CI 失败，又默认按 `#owned` 移交 +1 Perceus 引用计数）。
   - **推荐零泄漏模式**：由 MoonBit 侧通过 `#borrow(buf) extern "C" fn basis_host_commit_frame(buf : Bytes, byte_len : Int) -> Unit` 将帧突变缓冲借用推给 C 宿主当场同步消费（若从 `#export_name` 函数直接返回 `Bytes` 给 C，MoonBit 会移交 +1 所有权，C 侧消费完必须显式调用 `moonbit_decref(buf)`，否则每帧必漏！）。
3. **纯 ISO C11 函数表桩（保证跨 macOS / Linux 无依赖编译测试）**：
   - `src/ffi` 的 `native_stub` C 文件应只包含**纯标准 ISO C11 函数指针表（Host VTable）与默认空桩**（绝不直接 `#include <UIKit/UIKit.h>` 或 `<jni.h>`），对外提供 C 函数 `basis_register_host_vtable(...)` 供 iOS / Android 宿主在 `moonbit_init()` 后挂载真实平台实现。这样 `moon test --target native`、`moon build --target native` 与 C11 ABI 往返测试在 macOS 与 Linux CI 上无需模拟器即可 100% 独立编译运行。
4. **交叉编译必带 C 编译选项**：
   - 将 MoonBit C 后端生成的源码与 `runtime.c` 交给 Xcode Clang（`iphoneos`/`iphonesimulator`）或 Android NDK Clang 编译时，**必须开启 `-fwrapv -fno-strict-aliasing -ffp-contract=off`**（缺少 `-fwrapv` 或 `-fno-strict-aliasing` 会在 Clang `-O2` 下因有符号溢出优化及 `Moonbit_object_header(obj)` 头部负偏移指针转换触发未定义行为）。

### 4.2 VSync 单线程帧流水线

```mermaid
sequenceDiagram
    participant OS as Native Host (UIKit / Android Views)
    participant VTable as ISO C11 VTable / JNI DirectBuffer
    participant Basis as MoonBit basis Coordinator
    participant Layout as @layout.LayoutEngine

    OS->>VTable: 1. 上行事件批次 (触摸/手势/导航提交或取消/输入文本/图像固有尺寸/软键盘与环境信号)
    VTable->>Basis: basis_dispatch_events(#borrow) -> rt.batch(...) 更新 @delta 信号
    OS->>Basis: 2. VSync Tick (basis_on_frame: timestamp_ms, viewport_w, viewport_h, scale_factor)
    Basis->>Basis: queue_scheduler.flush() 收集视图创建/属性更新/子列表 Splice & Reorder
    Basis->>Layout: 3. engine.compute(root, viewport_w, viewport_h, host_measurer, scale_factor~)
    Layout-->>OS: (仅 MeasureCache 未命中时) 同步借用 UTF-16 String 回调 CoreText / StaticLayout
    Layout-->>Basis: 返回增量 LayoutPatch + drain_retired_shaped_texts
    Basis->>VTable: 4. #borrow 单次提交 8 字节对齐 ViewMutationBuffer (含活跃 <LocusView> 脏区帧)
    VTable->>OS: 严格按序执行: ① Create & 拓扑挂载/重排 -> ② SetFrame/改属性 -> ③ Destroy & 释放文本句柄
```

---

## 5. iOS / Android 双端原生宿主关键防坑备忘

1. **零拷贝 UTF-16 字符串测量、CoreText `+Y` 翻转与 JNI LocalRef 上限**：
   - MoonBit `String`（`moonbit_string_t`）在 Native 内存中本身就是紧凑的 `uint16_t*` UTF-16 数组（长度由 `Moonbit_array_length(str)` 给出，严禁用 `strlen` 或会损坏 4 字节 Emoji 的 JNI `NewStringUTF`！）：iOS 直接用 `CFStringCreateWithCharacters`（缓存 `CTFrame` 时须拷贝字符，勿用 `NoCopy` 悬垂引用借用指针），Android 直接用 `(*env)->NewString(env, (const jchar*)str, len)`。
   - **CoreText 坐标系翻转**：`CoreText` 采用左下角原点 `+Y` 向上，绘制 `CTFrameDraw` 时必须翻转 `CGContext` CTM（`translate(0, h); scale(1, -1)`），且光标/选区查询须将行基线 Y 换算回左上角 `+Y` 向下。
   - **Android JNI 局部引用表溢出保护**：单帧首次测量若超过 512 个文本节点，未及时释放临时 `jstring`/`jobject` 会撑爆 ART 512 槽位的 JNI Local Reference Table 导致崩溃——C 测量回调内每次调用完必须立即 `(*env)->DeleteLocalRef`，且测量回调期间严禁重入修改 MoonBit 状态。
2. **iOS `UIScrollView` 坐标、`bounds.origin` 保护与非单位 `transform`**：
   - `@layout` 输出的 `rect()` 为**未滚动的父容器内容空间坐标**，`content_size()` 为滚动总尺寸，直接赋给子视图与 `UIScrollView.contentSize`，切勿在子视图坐标上二次减去 `scroll_offset`。
   - iOS `UIView` 含非单位 `transform`（或 3D `layer.transform`）时读写 `view.frame` 属未定义行为，统一改写 `bounds` 与 `center` 时**必须保留原有的 `view.bounds.origin`**（`CGRectMake(view.bounds.origin.x, view.bounds.origin.y, w, h)`，`center` 按 `layer.anchorPoint` 计算），否则会把 `UIScrollView` 的 `contentOffset` 强制清零造成滚动跳变！
3. **Android 自定义 `BasisViewGroup` 抑制 `requestLayout()` 瀑布与像素取整**：
   - 若直接修改标准 Android `LayoutParams` 触发 `requestLayout()`，会升级为全树 `O(N)` `ViewRootImpl.performTraversals()`。Android 宿主应使用自定义 `ViewGroup`，在批量应用 `@layout` 算好的帧时抑制向上冒泡，直接对尺寸变更视图调用 `MeasureSpec.EXACTLY` 测量（确保 `EditText` 等内部子结构正确初始化尺寸）及 `child.layout(l, t, r, b)`；`dp` 转物理整型像素务必使用四舍五入 `Math.round(dp * density)`（切勿 `(int)` 截断重开 `1px` 裂缝，`StaticLayout` 最大宽度取 `ceil` 防止末字误折行）。
4. **中日韩（CJK）输入法组合态保护与交互式侧滑返回取消同步**：
   - 受控输入框回写文本前：若新旧文本一致则短路跳过；若宿主正处于拼音/假名选词组合态（iOS `markedTextRange != nil` / Android `ComposingSpan`），不得强行覆盖打断候选词。
   - iOS 边缘侧滑返回（`interactivePopGestureRecognizer`）、Sheet 下拉关闭及 Android Predictive Back 均可能**中途取消**！绝不可在手势开始时提前销毁页面 `OwnerScope`，必须等原生转场真正提交完成（`!isCancelled`）后再发出路由出栈事件销毁对应页面作用域。
5. **多线程异步能力回跳与本机开发环境提示**：
   - 网络、图片异步解码（解码出固有宽高后作为上行事件回填给自适应 `<Image>` 布局节点）、数据库 IO 完成后，必须先派发回 UI 主线程再进入 MoonBit `rt.batch(...)`。
   - 工具链环境提示：当前 macOS 开发机已配备完整 Xcode、iOS Simulator SDK、Apple Clang 与 CMake（可直接本地编译运行 C11 ABI 门禁与无头 `iphonesimulator` XCTest）；Android 全量 NDK/Gradle 构建在具备 `ANDROID_HOME` 与 JDK 的环境（及 GitHub Actions `ubuntu-latest` Job）上自动执行。
