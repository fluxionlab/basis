# basis 项目画像

## 1. 项目定位

`fluxionlab/basis` 是 FluxionLab 的 L3 Mobile 项目，目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以增量指令驱动 iOS UIKit 和 Android Views，在需要自定义图形的区域嵌入 2D 画布。

[根包](../src/pkg.generated.mbti)保留 `version()`。[应用包](../src/app/pkg.generated.mbti)已完成首期各核心场景竖切验证，Phase 2 在保持既有回归全绿的基础上构建**任意深度递归可组合的通用 `ViewCtx` 组件构建器体系**（如 `src/ui/` 与通用视图树突变协议，消除固定槽位样板限制与 `ignore(...)` 噪音，提供 `.mount() -> Unit` 与 `.handle()` 正交终结接口）。[首次运行示例](../README.mbt.md)在三个后端验证调用方自定义根与两种计数规则。UIKit 与 Android Views 共用可移植 C11 桥接层（含四方引用计数的 `1..2147483647` 共享塑形文本池），支持嵌套弹性/层叠卡片、按钮、原生编辑、窗口列表、图文与交互导航、局部画布。验证码及 Passkey 需要[单独配置](credential-entry/run.md)。支持范围限于已实现的样例和公开接口。设备实测和线上服务接入另行验收。

[跨仓回归](../src/upstream_contract_test.mbt)用布局补丁驱动场景图，检查共享文本退役、代数换绑、隐藏恢复、延迟列表插入和销毁期注册。

本文约束项目目标、包边界和验收条件。[架构指南](mobile-architecture-overview.md)记录上游行为、接入决策和分阶段验证步骤。[统一门禁](../scripts/ci.sh)检查当前已落地的部分。

## 2. 功能目标

1. 用 MoonBit 静态函数、`ViewCtx` 上下文穿线和 `..` 级联构建器（以 `.mount() -> Unit` 零警告终结、按需以 `.handle()` 取句柄）描述任意深度递归嵌套的通用视图蓝图（不再局限于固定槽位 `Column`）。每个持续挂载的逻辑组件实例在独立的 `@delta.OwnerScope`（`rt.try_create_child_scope`）中构建一次（Run-Once），用户回调槽位在 `on_cleanup` 中自动置空以根绝 Perceus RC 闭包强引用环。属性跟踪响应式读取，列表直接消费 `RxList` 的 `ListPatch`。同一蓝图可在内存测试宿主和真实宿主上回放。
2. 提供弹性与层叠容器、文本、按压与手势、原生输入、惯性滚动与窗口化列表、异步图像固有尺寸回填。覆盖安全区、键盘避让、动态字号、深色模式、生命周期、触觉、VoiceOver 与 TalkBack。导航栈和底部抽屉应支持手势中途取消。
3. 用 `@layout.LayoutEngine` 求解几何。首期让 CoreText 和 StaticLayout 的只读段落测量结果可供绘制复用。富文本区间、字体回退和编辑态各自验证。系统输入框负责选区、组合输入和候选词，验证码填充与 Passkey 认证分别按平台配置和验收。
4. 在局部画布中复用 `@locus.SceneGraph`、`@locus.PointerRouter` 和脏区绘制流，支持图表和白板。宿主负责持久背板、手势仲裁及读屏语义。
5. 提供可移植的 C11 桥接、双端宿主工程与应用入口样例，验证事件上行、同步测量、帧提交、拒帧恢复和资源回收。

### 首期非目标

- 不为移动端业务引入额外的 JavaScript 解释器、字节码虚拟机或虚拟 DOM。
- 不用全屏自绘模拟系统输入框或接管常规页面的原生滚动。
- 不重复实现 `@layout` 的盒模型、Flexbox、Grid 或 `@locus` 的场景图、脏区和命中引擎。
- 不跨操作系统线程共享 MoonBit 对象图或同一 `@delta.Runtime`。异步结果回到所属 UI 线程后再进入协调器。

## 3. 技术目标与验收口径

### 增量更新

以实际受影响的绑定、几何和可见窗口衡量工作量。一个主题变化可能通知所有订阅者，一行变高也可能移动所有后继行。每类绑定都要有独立的计数断言，禁止用整页重建掩盖局部更新错误。

| 场景 | 必须验证 |
| --- | --- |
| 输入未变，或只改一个叶子的颜色 | 空闲求解无布局补丁。局部外观变化仅更新目标属性，不重建节点、不触发布局 |
| 同 key 重排或行高变化 | 保留存续实例、句柄和焦点。验证受影响的坐标及内容尺寸，检查无关分支的额外工作 |
| 固定窗口和预取范围，扩大总行数 | 布局节点与原生行数受窗口及显式保留项约束。覆盖头部插入、行高变化、反向滚动、焦点行离屏和锚点恢复 |

分别统计输入补丁、订阅执行、布局缓存命中与未命中、变化的框、宿主指令数和字节数、原生测量与排版次数。MoonBit Native 使用引用计数，Android 宿主仍有 [ART 垃圾回收](https://developer.android.com/topic/performance/memory-overview)。高刷新率是指定设备与负载下的优化目标。用真机测量各阶段耗时、长帧比例、释放峰值及内存，公开结果时附运行条件。

### 提交和生命周期

- 每个宿主每帧至多一次下行视图突变批量提交。同步测量和必须当场回答的输入仲裁单独计数。连续缓冲规定字段对齐，不包含堆指针。先创建和挂接或重排，再应用属性、未滚动布局框及画布更新，最后销毁已卸载的视图。遵守 `#borrow` / `#owned`，不得跨帧持有借用指针。
- 逻辑组件、布局可见性和原生视图复用独立管理。树或图的塑形 ID 退役通知只结束该层的持有。宿主提交生效且全部使用者（含在途绘制）结束后才物理释放。
- 禁止双向强引用环。局部卸载并排空后，相关活跃资源回到挂载前基线。根宿主销毁后要求各层 `is_clean()` 通过，新版场景图与指针路由还须通过 `is_strictly_clean()`。逐项核对作用域、监听、指针、捕获、调度与退役队列、视图、文本池、平台引用和在途任务归零。累计计数和有界缓存单列。反复挂载和卸载还要检查原生堆与平台引用是否持续增长。

## 4. 代码职责

`moon.mod` 设置 `source = "src"`。保持包依赖单向无环，按以下边界演进。

| 位置 | 职责与约束 |
| --- | --- |
| `src/` 根包 | 轻量门面。与 `README.mbt.md` 一起在 native、js、wasm-gc 上编译。严禁引入 native 专用包 |
| 同构子包 | 蓝图、作用域协调、布局与画布适配、导航和环境状态、协议编解码、内存测试宿主。不得引入平台 FFI |
| `src/ffi/` 或 `src/*_native/` | Native C-ABI 导出包使用 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，只绑定可移植 ISO C11 函数表桩。最终应用由一个入口包导出所需符号 |
| `platforms/` | 共享 C 协议层及 `ios/`、`android/` 宿主。平台 SDK、UIKit、JNI、Views 和平台绘制代码留在此层 |

## 5. 编码与修改原则

1. 从增量指令、状态机、坐标或所有权定位错位、闪烁、手势取消、输入中断与卸载残留。只在宿主丢失等明确的恢复流程中重新物化视图树。
2. 顶层项以 `///|` 分隔。公开函数写明完整类型。索引和计数用 `Int32`，逻辑几何用 `Double`，原点在左上角。文本和光标偏移用 UTF-16 代码单元数（`Int32`）。共享塑形句柄限定在 `1..2147483647`。带 `Eq` 的结构禁存 `NaN`。
3. 运行 `bash scripts/update-mbti.sh` 生成并核对本仓的 `pkg.generated.mbti`，纳入 Git。禁止手改或无包路径运行 `moon info`。
4. `.deps/delta`、`.deps/layout`、`.deps/locus` 严格只读。严禁修改仓库外文件。

## 6. 调研入口

先读 [AGENTS.md](../AGENTS.md) 和 [架构指南](mobile-architecture-overview.md)。通过 `bash scripts/ensure-deps.sh` 准备工作区后，核对三个上游各自的 `src/**/pkg.generated.mbti`，布局契约另见 layout 仓的 `docs/l2-architecture-and-seam-contract.md`。核对时记录实际提交和工具链版本。

## 7. 测试与分级验收门禁

每个里程碑前运行 `bash scripts/ci.sh`，所有适用门禁须零警告通过。

1. 检查格式、生成接口漂移与未跟踪文件。所有包执行 native 检查与测试，同构包和 README 还执行 js、wasm-gc 检查与测试。类型检查使用 `--deny-warn`。末尾检查三个上游工作树无污染。
2. [原生门禁](../scripts/check-native-hosts.sh)在发现 native 专用包、`src/ffi`、`src/*_native`、`platforms/ios`、`platforms/android` 或 `src/`、`platforms/` 内的 `.c`、`.h` 文件时，要求存在非空的 `scripts/test-native-hosts.sh`。只要有非空 runner 就执行一次，失败码向上传递。没有原生产物时允许暂缺 runner。可单独运行 `bash scripts/test-native-host-gate.sh` 验证分派和错误传播。
3. 导出包由 `moon build --target native` 生成归档。桥接落地时，runner 必须以 C11 和 `-Wall -Wextra -Werror` 编译、链接并运行真实的事件、提交、同步测量和释放往返测试，覆盖 macOS 和 Linux。
4. 宿主落地时，iOS 在本机 macOS 和 `macos-latest` 用 `xcodebuild` 运行无头模拟器 XCTest。Android 在配有 SDK、NDK 和 JDK 的 CI 作业用 CMake、Gradle 构建 `.so` 并跑宿主单测，另在模拟器或设备加载库并操作 Views。缺 Android SDK 的开发机至少跑 C/JNI 层可移植 Clang 语法及 ABI 编译检查，列明未运行项。指定平台 CI 缺工具、缺预期产物或未执行测试均须失败。

[原生 runner](../scripts/test-native-hosts.sh)已接入统一门禁。[样例指南](native-button-app/run.md)列出归档、安装和回放的区别及环境要求。分派自测只验证何时必须运行 runner，内存回放和脚本自测均不能代替真实宿主验收。
