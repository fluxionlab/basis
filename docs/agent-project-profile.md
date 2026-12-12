# basis 项目画像

## 1. 项目定位

`fluxionlab/basis` 是 FluxionLab 全栈跨端软件栈的 **L3 Mobile（`iOS + Android`）编译到原生应用框架**，直接构建在已完成的 L0 增量响应式内核 `fluxionlab/delta`（`@delta`）、L2 增量布局引擎 `fluxionlab/layout`（`@layout`）与 L2 保留模式 2D 场景图引擎 `fluxionlab/locus`（`@locus`）之上。

核心架构方向：**100% MoonBit AOT 编译到原生机器码（零 JS 解释器、零虚拟 DOM、零 GC STW 停顿）、组件函数只执行一次（Run-Once）、与 Web 端 `fluxionlab/facet` 同范式的静态级联构建器 DSL；通过单帧批量扁平指令流直驱平台原生视图树（iOS `UIKit` / Android `Views`）以保留 100% 系统原生交互特权，并在局部图形区域按需挂载 `@locus` 高帧率 2D 画布。**

本仓库的权威工程规则为 `docs/agent-project-profile.md`（本文件）与统一门禁脚本 `scripts/ci.sh`；全栈背景、上游接口地图与双端原生宿主设计参考见 [`docs/mobile-architecture-overview.md`](mobile-architecture-overview.md)。

## 2. 功能目标

### 长期产品目标与核心概念

1. **宿主解耦的声明式视图蓝图与 Run-Once 组件模型**：采用纯静态函数与 `..` 级联构建器组装视图蓝图，组件在独立子 `@delta.OwnerScope` 内仅运行一次，属性与子视图集合直接订阅 `@delta` 响应式读取源与 `RxList` 结构化 `ListPatch`；蓝图构造与平台宿主物化解耦，使同一棵组件树既能挂载至 iOS/Android 真机宿主，也能挂载至纯内存虚拟测试宿主完成确定性端到端断言。
2. **一等公民移动端原生控件与系统特权集成**：提供移动端核心视图与交互契约——弹性/层叠容器、富文本段落、按压与手势反馈、保留完整系统特权（软键盘预测、验证码/Passkey 填充、系统选词菜单及输入法组合态保护）的原生文本输入框、原生惯性滚动与列表复用容器、图像、安全区（Safe Area）与软键盘动态避让、手势跟手页面导航栈（Navigation Stack）与底部抽屉（Sheet）以及生命周期与触觉信号。
3. **`@layout` 增量几何驱动与原生文本一次塑形复用**：直接委托 `@layout.LayoutEngine` 维护布局树与求解几何帧；由双端原生宿主通过同步测量通道对接 `CoreText`（iOS）与 `StaticLayout`（Android），将采纳的塑形段落标识直接透传至原生文本视图绘制并在退役时确定性释放，彻底避免二次文本塑形。
4. **`<LocusView>` 嵌入式 2D 场景图画布**：将 `@locus.SceneGraph` 无缝封装为原生视图树中的画布叶子节点，利用 `@locus` 的多矩形脏区追踪、扁平绘制指令流与几何指针命中路由承载自定义图表、白板与复杂矢量图形。
5. **iOS / Android 薄原生宿主运行时与工程脚手架**：提供基于 C-ABI（iOS C/ObjC/Swift）与 Android NDK/JNI（C/Kotlin）的双端帧级指令执行器、上行事件批次通道、主线程安全的异步系统能力回跳机制及可构建运行的原生宿主工程模板。

### 明确的非目标（首期边界）

- 不引入任何 JavaScript 或字节码虚拟机（无 QuickJS / Hermes / JavaScriptCore 动态解释层）；
- 不用全屏自绘 GPU 画布去模拟系统文本输入框或强行接管常规页面的系统原生滚动容器；
- 不在本仓重复实现盒模型/Flexbox/Grid 布局算法或 2D 矢量场景图脏区/命中引擎（必须直接复用 `@layout` 与 `@locus`）；
- 不跨操作系统线程共享同一个 MoonBit `Runtime`（遵循 MoonBit Native 非原子 Perceus 引用计数边界）。

## 3. 技术目标

1. **四层 Perceus 零泄漏保证**：严禁在组件宿主、节点映射表或事件回调间建立双向对象强引用环；任意动态视图子树或页面栈卸载后，本仓与上游 `@layout`、`@locus`、`@delta` 的 `RetainedDiagnostics` 必须全部严格归零。
2. **严格的 `O(|Δ|)` 增量突变复杂度**：单信号变更或 `RxList` 单项增删重排所触发的原生突变指令条数与布局重算范围必须严格与变更规模 `O(|Δ|)` 成正比，严禁整页视图重建或全树比对；每类核心绑定须包含显式的突变指令计数断言测试。
3. **帧级单次批量跨界与安全指令序**：每帧 VSync 至多单次跨 C-FFI / JNI 批量提交自然字节对齐、零堆指针的连续突变缓冲，并严格保证“创建与父子拓扑调整 → 属性与未滚动布局框更新 → 销毁回收”的确定性指令序；原生侧必须在当次调用内同步消费缓冲，严禁跨帧持有裸指针。
4. **同构核心三后端全绿与原生构建门禁**：核心协调与协议包必须在 `--target native`、`--target js`、`--target wasm-gc` 三后端下编译零警告且测试 100% 通过；原生 C 桥与宿主工程须具备自动化编译与验证闭环。

## 4. 代码职责

仓库分为**纯 MoonBit 核心包（`src/`）**与**双端原生宿主层（`platforms/`）**，其中 `src/` 下按单向无环子包分层组织以支持并行演进（严禁反向跨层依赖）：

- 视图蓝图、样式属性描述与静态级联构建器 DSL 层；
- Run-Once 组件协调器、作用域托管与 `@delta` 信号/`RxList` 增量绑定层；
- `@layout` 布局树联动、安全区/软键盘视口约束与文本测量桥接层；
- `@locus` 嵌入式画布节点生命周期、帧绘制流与指针事件转发桥接层；
- 移动端页面导航栈、模态抽屉与原生输入/手势状态抽象层；
- 自然字节对齐的扁平视图突变指令流与上行原生事件流编解码协议层；
- 纯内存确定性虚拟原生宿主（供无模拟器快速验证完整视图树状态、指令序与零泄漏不变量）及 `--target native` C-FFI 导出入口层；
- `src/`（根包 `fluxionlab/basis`）：轻量统一对外门面（Facade）；
- `platforms/ios/` 与 `platforms/android/`：对接 MoonBit Native 产物的 iOS（UIKit / CoreText / Metal-CG）与 Android（NDK / JNI / Views / StaticLayout）原生宿主壳。

## 5. 编码与修改原则

1. **根因修复原则**：遇到布局错位、列表重排闪烁、输入法打断或卸载残留时，必须在增量指令状态机、坐标空间契约或作用域所有权层面定位根因，不得通过“强制销毁重建父容器”绕过。
2. **生成文件纪律**：所有 `pkg.generated.mbti` 由 `bash scripts/update-mbti.sh` 自动生成并纳入 Git 跟踪，严禁手工编辑，亦严禁不带路径裸跑 `moon info` 触碰 `.deps/*`。
3. **MoonBit 类型与跨界铁律**：公开函数写明完整类型签名；标量精度严格对齐上游契约（索引/计数采用 `Int32`，逻辑几何坐标采用 `Double` 左上角原点，文本与选区光标偏移统一采用 UTF-16 代码单元 `Int32`，带 `Eq` 结构禁存 `NaN`）。
4. **外部仓库只读纪律**：工作区软链 `.deps/delta`、`.deps/layout`、`.deps/locus` 对本仓库严格只读，严禁修改本仓库之外的任何文件。

## 6. 调研入口

- **本仓权威规范与全局架构全景**：`docs/agent-project-profile.md`、[`docs/mobile-architecture-overview.md`](mobile-architecture-overview.md)、`AGENTS.md`、`scripts/ci.sh`。
- **已完成上游公开接口契约（运行 `bash scripts/ensure-deps.sh` 后就绪，严格只读）**：
  - `@delta`：`.deps/delta/src/pkg.generated.mbti` 及 `.deps/delta/src/{core,patch,list,selection,time}/pkg.generated.mbti`；
  - `@layout`：`.deps/layout/src/pkg.generated.mbti` 及 `.deps/layout/src/{geom,style,text,tree,wire}/pkg.generated.mbti`（跨仓接缝规范见 `.deps/layout/docs/l2-architecture-and-seam-contract.md`）；
  - `@locus`：`.deps/locus/src/pkg.generated.mbti` 及 `.deps/locus/src/{math,primitive,scene,input,display_list}/pkg.generated.mbti`。

## 7. 测试与运行环境

- **标准门禁命令（A 类可执行验收契约）**：
  ```bash
  bash scripts/ci.sh
  ```
  依次强制检查：`.deps/{delta,layout,locus}` 工作区链接、`moon fmt --check`、全包 `.mbti` 接口零漂移且无未跟踪残留、同构包在 `native` / `js` / `wasm-gc` 三后端的 `moon check --deny-warn` 与 `moon test` 全量通过（以及原生 C 桥包在 `native` 后端的检查与测试），并断言所有 `.deps/*` 上游工作区零改动。
