# basis 项目画像

## 1. 项目定位

`fluxionlab/basis` 是 FluxionLab 全栈跨端软件栈的 **L3 Mobile（`iOS + Android`）编译到原生应用框架**，直接构建在已完成的 L0 增量响应式内核 `fluxionlab/delta`（`@delta`）、L2 增量布局引擎 `fluxionlab/layout`（`@layout`）与 L2 保留模式 2D 场景图引擎 `fluxionlab/locus`（`@locus`）之上。

核心架构方向：**100% MoonBit AOT 编译到原生机器码（零 JS 解释器、零虚拟 DOM、零 GC STW 停顿）、组件函数只执行一次（Run-Once）、与 Web 端 `fluxionlab/facet` 同范式的静态级联构建器 DSL；通过单帧批量扁平指令流直驱平台原生视图树（iOS `UIKit` / Android `Views`）以保留 100% 系统原生交互特权，并在局部图形区域按需挂载 `@locus` 高帧率 2D 画布。**

本仓库的权威工程规则为 `docs/agent-project-profile.md`（本文件）与统一门禁脚本 `scripts/ci.sh`；全栈背景、上游接口地图、MoonBit 1.0 C-FFI 规则与双端原生宿主设计参考见 [`docs/mobile-architecture-overview.md`](mobile-architecture-overview.md)。

## 2. 功能目标

### 长期产品目标与核心概念

1. **宿主解耦的声明式视图蓝图与 Run-Once 组件模型**：采用纯静态函数与 `..` 级联构建器组装视图蓝图，组件在独立子 `@delta.OwnerScope` 内仅运行一次，属性与子视图集合直接订阅 `@delta` 响应式读取源与 `RxList` 结构化 `ListPatch`；蓝图构造与平台宿主物化解耦，使同一棵组件树既能挂载至 iOS/Android 真机宿主，也能挂载至纯内存虚拟测试宿主完成确定性断言。
2. **一等公民移动端原生控件与系统环境集成**：提供移动端核心视图与交互契约——弹性/层叠容器、富文本段落、按压与手势反馈、保留完整系统特权（软键盘预测、验证码/Passkey 填充、选词菜单及输入法组合态保护）的原生文本输入框、原生惯性滚动与窗口化列表复用容器、支持异步解码固有尺寸回填的图像、安全区（Safe Area）/软键盘避让/深色模式/动态字号等响应式环境信号、支持手势中途取消与提交事务同步的页面导航栈（Navigation Stack）与底部抽屉（Sheet）、无障碍语义（VoiceOver / TalkBack）以及生命周期与触觉接口。
3. **`@layout` 增量几何驱动与原生文本一次塑形复用**：直接委托 `@layout.LayoutEngine` 维护布局树与求解几何帧；由双端原生宿主通过同步测量通道对接 `CoreText`（iOS）与 `StaticLayout`（Android），将采纳的塑形段落标识直接透传至原生文本视图绘制并在退役时确定性释放，避免二次文本塑形。
4. **`<LocusView>` 嵌入式 2D 场景图画布**：将 `@locus.SceneGraph` 与 `@locus.PointerRouter` 封装为原生视图树中的画布叶子节点，利用 `@locus` 的脏区裁剪绘制流与几何命中路由承载自定义图表、白板与复杂矢量图形，并妥善协同父级原生滚动手势拦截与持久画布缓冲。
5. **iOS / Android 薄原生宿主运行时与工程脚手架**：提供基于可移植 C11 ABI 桥接的双端帧级指令执行器（iOS `UIKit`/`CoreText`/Metal-CG 与 Android NDK/JNI/`Views`/`StaticLayout`）、上行事件批次通道、主线程安全的异步系统能力回跳机制及可真实编译验证的宿主工程。

### 明确的非目标（首期边界）

- 不引入任何 JavaScript 或字节码虚拟机（无 QuickJS / Hermes / JavaScriptCore 动态解释层）；
- 不用全屏自绘 GPU 画布去模拟系统文本输入框或强行接管常规页面的系统原生滚动容器；
- 不在本仓重复实现盒模型/Flexbox/Grid 布局算法或 2D 矢量场景图脏区/命中引擎（必须直接复用 `@layout` 与 `@locus`）；
- 不跨操作系统线程共享同一个 MoonBit `Runtime`（遵循 MoonBit Native 非原子 Perceus 引用计数边界）。

## 3. 技术目标

1. **全链路 Perceus 与原生句柄零泄漏保证**：严禁双向对象强引用环；局部子树或页面卸载后，本仓与上游 `@delta`、`@layout`、`@locus`（含 `SceneGraph` 与 `PointerRouter` 诊断）及宿主塑形文本池的存活计数须精确回到挂载前基线（`Δ == 0`），根宿主销毁后全部诊断计数严格归零（`is_clean() == true`）。
2. **严格的 `O(|Δ|)` 增量突变复杂度**：单信号变更或 `RxList` 单项增删重排所触发的原生突变指令条数、布局重算范围及宿主视图树排版范围必须严格与变更规模 `O(|Δ|)` 成正比，严禁整页重建或触发全树重排瀑布；每类核心绑定须有显式的突变指令计数断言测试。
3. **帧级单次批量提交与安全指令序**：每帧 VSync 下行视图突变至多单次跨 C-FFI / JNI 批量提交（布局期缓存未命中的同步文本测量回调除外），连续缓冲须自然字节对齐且零堆指针，严格保证“创建与父子拓扑调整 → 属性与未滚动布局框更新 → 销毁与句柄回收”的确定性执行序；严禁违反 `#borrow`/`#owned` 引用计数所有权或跨帧持有裸指针。
4. **杜绝纯 Mock 空心验收的分级真机/宿主门禁**：同构核心必须在 `native` / `js` / `wasm-gc` 三后端编译零警告且测试 100% 通过；同时 C-FFI 静态库、`platforms/ios` 与 `platforms/android` 必须通过真实编译器与宿主集成验证，严禁仅靠纯内存虚拟宿主通过而留存无法编译运行的原生空壳。

## 4. 代码职责

仓库分为**纯 MoonBit 核心与桥接包（`src/`）**及**双端原生宿主层（`platforms/`）**，`src/` 下按单向无环子包分层组织（严禁反向跨层依赖）：

- 同构核心层（三后端通用，零平台 FFI）：视图蓝图与级联构建器 DSL、Run-Once 组件与作用域协调器、`@layout` 布局与文本测量桥接、`@locus` 画布桥接、移动导航/环境/无障碍状态抽象、扁平二进制突变与事件流编解码协议、纯内存虚拟原生宿主（`VirtualHost`）；
- `src/`（根包 `fluxionlab/basis`）：保持三后端同构的轻量统一对外门面（**不得直接导入 `src/ffi` / `src/*_native`**）；
- `src/ffi/`（或 `src/*_native/`，`supported_targets = "native"`，`pkgtype(kind: "foreign_library")`）：基于纯 ISO C11 函数表桩的 MoonBit Native C-ABI 导出层；
- `platforms/ios/` 与 `platforms/android/`（及共享可移植 C 协议层）：真实可编译测试的 iOS（Xcode / UIKit / CoreText）与 Android（NDK CMake / JNI / Views / StaticLayout）原生宿主运行时。

## 5. 编码与修改原则

1. **根因修复原则**：遇到布局错位、列表重排闪烁、手势取消状态撕裂、输入法打断或卸载残留时，必须在增量指令状态机、坐标契约或所有权层面定位根因，不得通过“强制销毁重建父容器”绕过。
2. **生成文件纪律**：所有 `pkg.generated.mbti` 由 `bash scripts/update-mbti.sh` 自动生成并纳入 Git 跟踪，严禁手工编辑，亦严禁不带路径裸跑 `moon info` 触碰 `.deps/*`。
3. **MoonBit 类型与跨界铁律**：公开函数写明完整类型签名；索引/计数采用 `Int32`，逻辑几何采用 `Double` 左上角原点，文本与光标偏移采用 UTF-16 代码单元 `Int32`，共享塑形文本句柄采用正 31 位整型域（兼容 `@layout` 与 `@locus`），带 `Eq` 结构禁存 `NaN`。
4. **外部仓库只读纪律**：`.deps/delta`、`.deps/layout`、`.deps/locus` 对本仓库严格只读，严禁修改本仓库之外的任何文件。

## 6. 调研入口

- **本仓规范与全局架构全景**：`docs/agent-project-profile.md`、[`docs/mobile-architecture-overview.md`](mobile-architecture-overview.md)、`AGENTS.md`、`scripts/ci.sh`。
- **已完成上游公开接口契约（运行 `bash scripts/ensure-deps.sh` 后就绪，严格只读）**：
  - `@delta`：`.deps/delta/src/**/pkg.generated.mbti`；
  - `@layout`：`.deps/layout/src/**/pkg.generated.mbti`（及 `.deps/layout/docs/l2-architecture-and-seam-contract.md`）；
  - `@locus`：`.deps/locus/src/**/pkg.generated.mbti`。

## 7. 测试与分级验收门禁

标准门禁入口 `bash scripts/ci.sh`（作为 A 类可执行验收契约）按模块演进强制执行以下分级检查：
1. **MoonBit 全包门禁**：格式检查、`.mbti` 零漂移与零未跟踪残留、同构包在 `native` / `js` / `wasm-gc` 三后端的 `moon check --deny-warn` 与 `moon test` 全绿，以及 `.deps/*` 零污染断言；
2. **MoonBit Native 归档与可移植 C11 ABI 门禁**（当 `src/ffi` 或原生 C 协议层存在时自动激活）：执行 `moon build --target native` 生成静态库，并用 C11 编译器（`-Wall -Wextra -Werror`）编译链接 C↔MoonBit 帧提交与同步测量回调往返测试二进制并运行通过；
3. **双端原生宿主真编译与自动化测试门禁**（当 `platforms/ios` / `platforms/android` 落地时激活）：在本机 macOS 及 `macos-latest` CI 上通过 `xcodebuild` 编译并运行无头 `iphonesimulator` XCTest；在具备 Android SDK/NDK + JDK 的环境（如 `ubuntu-latest` CI）上通过 NDK CMake 与 Gradle 完成 `.so` 构建及宿主单元测试（无本地 Android SDK 的开发机至少通过 Android C/JNI 层可移植 Clang 语法与 ABI 编译检查）。
