<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-21 -->
# basis 项目画像

## 1. 项目定位

`fluxionlab/basis` 是 FluxionLab 的 L3 Mobile 项目，目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以增量指令驱动 iOS UIKit 和 Android Views，在需要自定义图形的区域嵌入 2D 画布。

[根包](../src/pkg.generated.mbti)保留 `version()`（其 `for "test"` 仅用于执行 [README.mbt.md](../README.mbt.md) 中的 Phase 1 `@app` 与 Phase 2 `@ui` doctest，严禁向外泄漏业务或 native 符号）。[应用包](../src/app/pkg.generated.mbti)完整保留首期 8 个固定槽位业务根及全部回归门禁；Phase 2 已建成公开收口的**任意深度递归可组合通用 `ViewCtx` 组件构建器体系**（[src/ui/](../src/ui/pkg.generated.mbti) 精确导出 17 个正交通用构建器与 33 个面向业务/内存宿主的公开类型，全部 10 个 Builder 提供 `.mount() -> Unit` 与 `.handle() -> ViewHandle` 正交终结接口，零测试/黄金/内部光栅符号泄漏，由 [check-ui-facade.py](../scripts/check-ui-facade.py) 强制守门）。[首次运行示例](../README.mbt.md)在三个后端同时验证调用方自定义 `@app` 根与零 `ignore(` `.mount()` `@ui` 多组件响应式卡片。UIKit 与 Android Views 共用可移植 C11 桥接层（含四方引用计数的 `1..2147483647` 共享塑形文本池），支持嵌套弹性/层叠卡片、按钮、原生编辑、50,000 行可变高窗口列表、异步图像、交互式导航栈与底部抽屉、局部 `@locus` 画布，以及 200 轮跨页面 Perceus RC 闭包自捕获高压长稳门禁。自定义 Phase 2 业务根替换与运行详见 [UI v2 指南](ui-v2/run.md)，验证码及 Passkey 需要[单独配置](credential-entry/run.md)。支持范围限于已实现的样例和公开接口。设备实测和线上服务接入另行验收。

[跨仓回归](../src/upstream_contract_test.mbt)覆盖四个只读上游（`@delta.Scoped*`、`@layout.ShapedTextId::to_pool_index`、`@locus.validate_frame_view`、`@headless.FenwickSizes`/`SpanMaxTree`），并用布局补丁驱动场景图，检查共享文本退役、代数换绑、隐藏恢复、延迟列表插入和销毁期注册。

本文约束项目目标、包边界和验收条件。[架构指南](mobile-architecture-overview.md)记录上游行为、接入决策和分阶段验证步骤。[统一门禁](../scripts/ci.sh)检查当前已落地的部分。

## 2. 功能目标

1. 用 MoonBit 静态函数、`ViewCtx` 上下文穿线和 `..` 级联构建器（以 `.mount() -> Unit` 零警告终结、按需以 `.handle()` 取句柄）描述任意深度递归嵌套的通用视图蓝图（不再局限于固定槽位 `Column`）。每个持续挂载的逻辑组件实例在独立的 `@delta.OwnerScope`（`rt.try_create_child_scope`）中构建一次（Run-Once），视图作用域回调槽位采用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` 并在 `on_cleanup` 中自动置空以根绝 Perceus RC 闭包强引用环。属性跟踪响应式读取，列表直接消费 `RxList` 的 `ListPatch` 并委托 `@headless` 维护变高 Fenwick 树、最大宽线段树与重排合法性校验。同一蓝图可在内存测试宿主和真实宿主上回放。
2. 提供弹性与层叠容器、文本、按压与手势、原生输入、惯性滚动与窗口化列表、异步图像固有尺寸回填。覆盖安全区、键盘避让、动态字号、深色模式、生命周期、触觉、VoiceOver 与 TalkBack。导航栈和底部抽屉应支持手势中途取消。
3. 用 `@layout.LayoutEngine` 求解几何。首期让 CoreText 和 StaticLayout 的只读段落测量结果可供绘制复用。富文本区间、字体回退和编辑态各自验证。系统输入框负责选区、组合输入和候选词，验证码填充与 Passkey 认证分别按平台配置和验收。
4. 在局部画布中复用 `@locus.SceneGraph`、`@locus.PointerRouter` 和脏区绘制流，支持图表和白板。宿主负责持久背板、手势仲裁及读屏语义。
5. 提供可移植的 C11 桥接、双端宿主工程与应用入口样例，验证事件上行、同步测量、帧提交、拒帧恢复和资源回收。

### 首期非目标

- 不为移动端业务引入额外的 JavaScript 解释器、字节码虚拟机或虚拟 DOM。
- 不用全屏自绘模拟系统输入框或接管常规页面的原生滚动。
- 不重复实现 `@layout` 的盒模型、Flexbox、Grid、`@headless` 的虚拟列表 Fenwick/线段树算法，或 `@locus` 的场景图、脏区、命中引擎与 v1 二进制校验。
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
| `src/` 根包 | 轻量门面（仅导出 `version()`）。与 `README.mbt.md` 一起在 native、js、wasm-gc 上编译测试。严禁引入 native 专用包 |
| `src/app/` | Phase 1 固定槽位业务根（8 个既有根函数）与内存宿主，保持零符号漂移与全量回归通过 |
| `src/ui/` | Phase 2 公开门面：17 个通用 `ViewCtx` 构建器、10 个 `.mount()`/`.handle()` Builder、控制器、核心状态类型、运行时与内存测试宿主（`VirtualMobileHost`、`FourPartyTextPool`）。内部委托 `@headless`（`FenwickSizes`/`SpanMaxTree`/`validate_reorder_info`）、通过 `@layout.ShapedTextId::{from_pool_index, to_pool_index}` 对接 31 位共享文本池，并以 `@delta.ScopedAction`/`ScopedCallback`/`ScopedCell` 托管视图作用域回调槽位。禁止引入平台 FFI，禁止泄漏 `@headless`、演示根、黄金类型、内部光栅或原始测试钩子（由 `scripts/check-ui-facade.py` 白名单+未知即失败校验） |
| `src/ui_wire/` | Phase 2 通用下行视图突变与上行事件二进制协议编解码（同构三后端，零 FFI）；内嵌 `@locus` v1 画布帧校验委托零分配 `@locus.validate_frame_view` |
| `src/ui_demos/` | 隔离的 Phase 2 同构演示蓝图、Q-01/Q-02/Q-03 黄金轨迹夹具及 200 轮跨页面 Perceus RC 闭包自捕获高压长稳压测（业务蓝图强制 0 非注释 `ignore(`） |
| `src/button_native/`、`src/ui_native/` | Native C-ABI 导出包，使用 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，只绑定可移植 ISO C11 函数表桩。`src/ui_native/` 为 Phase 2 单一 `foreign_library` 入口（`moonbit_init == 1`、全量 `#borrow` 边界、可替换默认业务根 `active_root`） |
| `platforms/` | 共享 C11 协议与宿主验证层（`platforms/shared/` 含 Phase 1 桥接与 Phase 2 `basis_text_pool`、`basis_ui_{wire,canvas,host,roundtrip}`）、Phase 1 宿主（`platforms/{ios,android}/`）与 Phase 2 双端宿主工程（`platforms/{ios_ui,android_ui}/`，含真实 UIKit/CoreText 与 Android View/StaticLayout/JNI 200 轮长稳及通用自定义根验证） |

## 5. 编码与修改原则

1. 从增量指令、状态机、坐标或所有权定位错位、闪烁、手势取消、输入中断与卸载残留。只在宿主丢失等明确的恢复流程中重新物化视图树。
2. 顶层项以 `///|` 分隔。公开函数写明完整类型。索引和计数用 `Int32`，逻辑几何用 `Double`，原点在左上角。文本和光标偏移用 UTF-16 代码单元数（`Int32`）。共享塑形句柄限定在 `1..2147483647`。带 `Eq` 的结构禁存 `NaN`。
3. 运行 `bash scripts/update-mbti.sh` 生成并核对本仓的 `pkg.generated.mbti`，纳入 Git。禁止手改或无包路径运行 `moon info`。
4. `.deps/delta`、`.deps/layout`、`.deps/locus`、`.deps/headless` 严格只读（对应环境变量 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR`、`HEADLESS_DIR`）。严禁修改仓库外文件。

## 6. 调研入口

先读 [AGENTS.md](../AGENTS.md) 和 [架构指南](mobile-architecture-overview.md)。通过 `bash scripts/ensure-deps.sh` 准备工作区后，核对四个只读上游各自的 `src/**/pkg.generated.mbti`（当前固定 Wave 1 权威提交：`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`），布局契约另见 layout 仓的 `docs/l2-architecture-and-seam-contract.md`。核对时记录实际提交和工具链版本。

## 7. 测试与分级验收门禁

每个里程碑前运行 `bash scripts/ci.sh`，所有适用门禁须零警告通过。

1. 检查格式、生成接口漂移、未跟踪 `.mbti` 及 [UI 门面结构门禁](../scripts/check-ui-facade.py)（正向白名单校验 + `--self-test-mutations` 负向变异全拒，确保 `src/` 仅 `version()`、`src/app/` 8 根零漂移、`src/ui/` 0 泄漏、业务蓝图与 `README.mbt.md` `@ui` 代码块 0 非注释 `ignore(`）。所有包执行 native 检查与测试，同构包和 README（含全部 3 个 doctest）还执行 js、wasm-gc 检查与测试。类型检查使用 `--deny-warn`。末尾检查四个只读上游（`delta`/`layout`/`locus`/`headless`）工作树无污染。
2. [原生门禁](../scripts/check-native-hosts.sh)在发现 native 专用包、`src/ffi`、`src/*_native`、`platforms/ios`、`platforms/android` 或 `src/`、`platforms/` 内的 `.c`、`.h` 文件时，要求存在非空的 `scripts/test-native-hosts.sh`。只要有非空 runner 就执行一次，失败码向上传递。没有原生产物时允许暂缺 runner。可单独运行 `bash scripts/test-native-host-gate.sh` 验证分派和错误传播。
3. 导出包由 `moon build --target native --release --deny-warn` 生成单一归档（校验 `moonbit_init == 1` 与 `#borrow` 边界）。Phase 2 原生 runner [scripts/test-ui-native.sh](../scripts/test-ui-native.sh) 以 `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 编译、链接并运行事件、提交、同步测量、Q-01/Q-02/Q-03 黄金逐字节对账与 200 轮跨页面 Perceus RC 高压长稳（常规 Release 5 窗口实时 RSS 稳态校验 + ASan/UBSan 双模式），覆盖 macOS 和 Linux；自定义业务根通过 [scripts/build-ui-root.sh](../scripts/build-ui-root.sh) 与 `basis_ui_roundtrip --verify-default-root` 验证。
4. 宿主落地时，iOS 在本机 macOS 和 `macos-latest` 用 `xcodebuild` 运行无头模拟器 XCTest（Phase 1 `platforms/ios/` + Phase 2 `platforms/ios_ui/`，含 200 轮真实 UIKit/CoreText 长稳与通用默认根测试类 `BasisUICustomRootTests` / `scripts/test-ios-ui.sh --custom-root`）。Android 在配有 SDK、NDK 和 JDK 的 CI 作业（`ubuntu-24.04` API 35 模拟器）用 CMake、Gradle 构建双 ABI `.so` 并跑宿主单测及模拟器 Views 自动化测试（含 Phase 2 `BasisUIHostInstrumentedTest` 200 轮真实 View/StaticLayout/JNI 引用追踪归零）。缺 Android SDK 的开发机至少跑 C/JNI 层可移植 Clang 语法及 ABI/符号检查（`scripts/check-jni.py` 与 `scripts/check-ui-jni.py`），列明未运行项。指定平台 CI 缺工具、缺预期产物或未执行测试均须失败。

[原生 runner](../scripts/test-native-hosts.sh)与 [Phase 2 UI 原生 runner](../scripts/test-ui-native.sh)均已接入统一门禁。[Phase 1 样例指南](native-button-app/run.md)与 [Phase 2 UI v2 指南](ui-v2/run.md)分别列出归档、替换自定义业务根、安装和回放的区别及环境要求。分派自测只验证何时必须运行 runner，内存回放和脚本自测均不能代替真实宿主验收。

## 共享规范

### 这个任务怎样执行

本任务由一个常驻的**主 agent** 和按需启动的**子 agent** 完成。主 agent 负责立项、派发、回答工作者的问题、执行独立评审与验收者的结论；它不写产品代码，不判定任何成果是否完成，也不审查自己的设计。子 agent 有三种角色，每个子 agent 的上下文与主 agent 和其它子 agent 隔离：

| 角色 | 寿命 | 读什么 | 写什么 | 结论约束谁 |
|---|---|---|---|---|
| 工作者 | 一步（一次工作会话能完成的量），同一步内可被续用 | 本文件、设计文档、验收记录、`next-step` | 代码、检查点提交、`evidence/cycle-<c>/`、验收记录末尾的「工作者提案」 | 无；由验收者判定 |
| 验收者 | 一圈，每圈新起 | 本文件、设计文档、验收记录、最后提交的干净克隆 | 验收记录四个常设段落、进度量、里程碑状态 | 主 agent 与工作者 |
| 独立评审 | 一次调用，每次新起 | 本文件、设计文档、账本、验收记录、运行记录 | 评审账本、设计中受修正的段落、状态头 | 主 agent |

子 agent 之间只通过本文件与下列流程文件交接；主 agent 派发时只传本文件路径、角色名与步或圈的编号，不传自己的预期或结论。子 agent 执行自己的角色段；其它角色段说明别的角色会怎样处理它的产出，可以参考。任务无人值守：用户的决定在生成时写入 Task，终止时交回用户。

本文件分四类内容：**固定约束**任何角色都不放宽；**交接与账目**是角色之间的接口，连同「设计文档要求」「评审条件」与各角色段的步骤，按原文执行；**概念**是判断用的定义，按原文适用；**方法与经验**写目的与做法，另一种做法更能达到同一目的时可以改用，偏离者在运行记录写明目的怎样仍被满足，由下一个独立角色按目的核对。

### 固定约束

1. **核心目标与质量不变。** 核心目标的结果与质量标准（错误定义、应覆盖对象、残余容忍）、标「承重：核心目标 n」的编号要求、用户明确的范围、权限、资源约束与硬预算、项目权威规则，任何角色都不放宽。证明方法、附加完成条件、决定、风险、进度量、估算与圈计划可依据证据修正（独立评审修正方案、证明方法、计划与估算；验收者在本圈换量、确认契约定义缺陷、按概念 4 取舍编号要求的证明方法）。修正不得靠删去应覆盖的对象、放宽残余、扩大信任基或隐藏失败取得通过。
2. **判断不由被判断的角色做。** 评判自己的成果或自己提出的方法时会偏向方便的结论，与能力无关。因此：工作者不判定自己的成果完成；验收者不信任工作者的结论，自己取得进度数字；主 agent 不审查自己的设计、不对自己的计划判停止或再设计，这些判断交独立评审；验收者与独立评审写要达成什么，不替工作者设计实现；提出证明方法的角色先用实验证明它；作出继续判断的角色写下下一圈可二元判定的预期与预计投入，下一个独立角色先核对。
3. **验收与评审的结论对主 agent 有约束力。** 验收者判「不接受」时主 agent 不得放行；独立评审判「停止尝试」「不可实现」「再设计」时主 agent 照办。主 agent 对结论有异议时，只能带新证据再起一次独立评审，不能自行改判。理由：主 agent 是设计与计划的作者，它能绕过判定者时独立判断只剩形式。
4. **未知不冒充通过，失败不被隐藏。** 判定器识别不了的成员判未知并失败；原因未查明的失败在取得基线证据前按阻塞处理（独立评审按「复评与停止」结束调查的历史失败除外）；无法判断是否阻塞时按阻塞处理；受验证错误影响的通过结论须重新验证。
5. **用户的决定不由循环代做。** 价值判断（残余容忍、抽样策略、付费上限、范围判定、降级分支）只来自 Task。未规定的事项依据任务目标、项目原则与证据决定并记录理由。不扩大授权、不提高硬预算，执行会突破硬预算的工作前停止尝试并记录已用量。继续确实需要改变用户目标、质量、授权或硬约束时停止尝试，写明约束、证据与建议交负责人。
6. **主 agent 的权限边界。** 主 agent 可以：写设计与计划、派发与续用子 agent、回答工作者的问题、按独立评审的结论修订设计、记录与报告。主 agent 不可以：写产品代码或测试、代替验收者运行验收并宣布通过、改变验收者或独立评审的结论、在没有独立评审的情况下改变冻结项（决定 `D-n`、验收契约、里程碑划分、`C`、停止）。回答工作者问题时产生的新决定，按「对话边界」登记。
7. **子 agent 的寿命与隔离。** 工作者按步起，一步结束必须有检查点提交；验收者每圈新起；独立评审每次调用新起。同一工作者只在同一步内、因验收不接受而续用。验收者与独立评审不读工作者的对话记录，不读主 agent 的推理，只读文件。同一时刻一个任务目录只有一个子 agent 在写。
8. **派发前状态落盘。** 主 agent 每次派发前用 runner 写好状态头；每个子 agent 把结论写进自己负责的文件，不只放在返回值里。主会话中断后，新的主 agent 读本文件「主 agent」段、状态头与运行记录最后一条即可继续，不依赖旧会话的上下文。
9. **产品结果优先。** 流程文件服务于交付。记录写结论、证据位置与下一步；不为证明没有改动什么而计算哈希、封存清单或复述未变化的状态与计数。
10. **各角色使用本文件**，不自行同步其它版本；用户明确要求迁移时，保存旧任务、状态与证据，记录修订范围，从指定恢复点继续。

### 交接与账目

#### 文件

- 设计文档：`docs/web-preview-vertical-spine/web-preview-vertical-spine.md`，开头是状态头。
- 评审账本：`docs/web-preview-vertical-spine/web-preview-vertical-spine-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/web-preview-vertical-spine/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/web-preview-vertical-spine/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，工作者修订决定 `work-c<c>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈的运行输出放 `evidence/cycle-<c>/`。
- 可执行参考：`docs/web-preview-vertical-spine/reference/`。

#### 状态头与 runner

设计文档开头维护状态头，字段与取值固定，各角色与项目工具按原样读取：

```text
status: 立项中 | 实现中 | 已完成 | 停止尝试 | 不可实现 | 协议失败
design-round: d/3
cycle: c/C
current-milestone: M-xx
milestones: <已完成数>/<总数>
risks: <已退休数>/<总数>
progress: <进度量名>(<down|up>): v0, v1, ...
reentries: n
next-step: <验收者或独立评审接受的下一步；立项通过时由独立评审写 M-01 的第一步>
```

账目由 `prompt/skill/cycle.mjs` 维护，不手改数字；runner 只记录事实，不判断进展，不触发任何动作：

```bash
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/web-preview-vertical-spine cycle advance                # c 加一
```

脚本不可用时，手工完成同样的更新并在 `retro.md` 记一行原因。

- `d` 由独立评审在结论为「需要修订」时增加。首次立项第三次修订仍未通过时以 `协议失败` 交回用户，这是本文件唯一的计数终止。
- `c` 由验收者在一圈结束时增加；运行期复评作出结论也计一圈，再设计不另加。
- `C` 是预计总圈数，由立项给出、独立评审依据实测修正并保留旧值；到达它不触发动作。
- `progress` 记录进度量的实测序列；换量用 `progress redefine`，旧序列保留，不跨口径比较。
- `next-step` 是下一步工作的唯一权威；验收记录的「下一步要达成的结果」是它的展开。

里程碑状态只有：`开放`、`待审`（工作者已取得通过证据，等待验收）、`已完成`（验收者独立复验通过）。

#### 派发与 brief

主 agent 派发子 agent 时，brief 只含四项：本文件的仓库相对路径；角色名（工作者、验收者、独立评审）；步编号或圈编号（独立评审写进入方式：首次立项的评审、运行期复评）；一句「按本文件『<角色>』段执行」。brief 里不写主 agent 对结果的预期、对缺陷的猜测、对验收结论的期望。验收者核对的预期从验收记录读，工作者的任务从 `next-step` 与验收记录读。理由：子 agent 拿到派发者的假设时倾向于把它确认回来。

主 agent 在派发时按「模型放置」为该角色指定模型与强度，记入运行记录。

#### 对话边界

- 工作者可以向主 agent 提问并等待回答；主 agent 依据 Task、设计与项目规则回答。回答只是澄清时，记入运行记录；回答构成新决定时，主 agent 在设计「决定登记」追加 `D-n` 并记录依据；回答会改变冻结项（已有决定、验收契约、里程碑划分、核心目标的确立方式）时，主 agent 不直接回答，先起独立评审，按其结论回答。
- 同一步内工作者的多个问题都触及冻结项时，后续问题可以交给同一次在途的独立评审续答；这属于同一次调用，不另起评审，也不另计圈。理由：该评审已经读过本步的证据，续答的成本远低于新起一次评审。
- 主 agent 可以向同一步内运行中或已结束的工作者追加要求，内容限于验收记录「下一步要达成的结果」与「未闭合缺陷」的转述。
- 验收者与独立评审在运行中不与主 agent 对话，只在执行资源不可用而需要主 agent 处理环境时报告资源阻塞。
- 执行环境不支持提问并等待回答时的降级方式：工作者把问题写进运行记录并结束本步，主 agent 把回答写进 `next-step` 后重新起工作者。

#### 资源等待不结束轮次

本轮必需验证（工作者或验收者按本文件规定要运行的验收命令与契约运行）因测试或运行资源暂不可用而未运行或中断时，子 agent 在当前会话内等待，资源可用后继续；不得因等待结束会话、增加 `d` 或 `c`，或判定任务失败。优先使用项目已有的排队机制。等待工具单次返回或排队命令超时不代表等待结束：检查原进程，仍在排队或运行则继续等待，已退出则重新排队。本任务自己的运行环境停止时，恢复它是本轮工作。上游依赖未发布、权限未批不是资源等待，是风险清单的条目。用户明确停止或宿主强制中断时，在 `retro.md` 保存当前轮、已完成工作、等待资源、进程与待执行命令；恢复后核对状态并继续同一轮。等待受用户硬预算约束，耗尽时按概念 7 停止尝试。

#### 运行记录

每轮在 `retro.md` 追加一条，只写：轮次与角色；使用的模型与强度；结论；对上一轮预期的逐条核对（命中、未命中或无法判断，及证据位置）；本轮写下的预期与预计投入；偏离某项做法时目的怎样仍被满足；证据位置；本轮用量（执行环境报告的 token 或费用；没有时写「无」）；活动墙钟；下一步。主 agent 回答工作者的问题也记一条（问题、回答、是否构成决定）。不复述未改变的状态、计数与历史。

验收者在本轮记录里为新增、复发或关闭的同类缺陷各留一行，供跨里程碑、跨任务检索。用 `缺陷 | 规则出处 | 机制·模块 | 漏掉的条件 | 卡号及结论 | 证据或修复提交`。同组可合并，已有项目台账时只留检索键和链接。

任务终止时主 agent 补充总结，只记可核对事实：终止状态与原因；立项轮数、圈数与各里程碑最终状态；预期核对的命中情况；账本中阻塞问题、注意事项、驳回与转换为风险的数量；再入次数与原因；实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改；进度量完整序列；主干既有缺陷及登记；对编号要求的全部取舍、理由与证据位置；各角色的用量合计与实测单位成本（每步工作者墙钟、每圈验收墙钟、复评次数与圈数之比，供下一个任务估算引用）；人工介入次数；对协议的改进建议（最多三项，附证据）。

#### 缺陷卡片

每个实现缺陷在验收记录中写一张卡片：现象、证据、根因机制（取词表）与模块（项目的规范模块根，副本跨模块时写「跨模块」）、能否在任务基线上复现、逃逸证明、逃逸类别、同类普查、补救、阻塞判断与依据；保留当前里程碑的全部卡片。项目画像有「缺陷复盘协议」时用画像的词表与工具。逃逸证明：在修复前的代码上运行工作者声称通过的验收命令与最近的既有测试，记录是未执行、看不到失败、失败被忽略，还是没有相关测试。逃逸类别与补救：

- **A 验证体系缺陷**（验证未执行、被跳过、看不到失败，替身或夹具与真实实现不一致，判定器定义缺部分）：修复验证机制本身，不只增加一个用例。
- **B 用例不足**（机制正常，缺维度或实例）：以判定器列出全部同类实例，扩展模型、参考函数或输入生成器。
- **C 其他**（设计未定义该行为、缺陷在第三方或框架）：写明需要的再入或上游修复。

默认机制词表：

| 机制 | 含义 |
|---|---|
| 多副本漂移 | 同一事实或规则在两处以上实现或读取，副本之间出现差异 |
| 手工注册表遗漏 | 手工维护的列表、映射、分支或白名单漏项 |
| 跨边界丢字段 | 值在跨越边界（接口、序列化、进程、存储映射、工具输入输出）时丢失或被错误转换 |
| 状态模型缺维度 | 状态模型缺少状态或维度，或把两个状态混为一个 |
| 异步竞态 | 顺序或交错问题：竞态、更新丢失、过期闭包、乱序事件 |
| 生命周期未闭合 | 资源、订阅、租约、计时器或操作没有释放，或没有到达终态 |
| 失败通道丢失 | 错误被吞掉、没有传播、没有呈现，或被错误分类 |
| 性能放大 | 工作量被放大：每次变更全量重建、平方级循环、无界增长 |
| 上游契约不符 | 对外部服务或依赖契约的假设与实际不符 |
| 配置接线 | 配置、环境、构建常量、依赖或进程入口接线错误 |
| 第三方缺陷 | 缺陷位于第三方或框架包内 |
| 其它 | 以上都不是；必须写明理由，下一验收可以重新归类 |

### 概念

1. **主张的三种性质。** **决定**（方案、事实归属、顺序、接口、取舍）靠论证加同一轮的最小验证实验确立，实验运行真实代码路径，手工转写源码逻辑的模型不算；**全称性质**（全部、每个、任一）靠契约中的判定器在真实人口上运行确立；**语义性质**（只能靠判断的类别）靠 Task 声明的固定人口、抽样策略与通过标准确立。每种用足够的最便宜证据。
2. **判定器。** 三部分：**人口**从结构性权威派生（类型、符号引用、注册表、生成物、文件全集、语法树节点种类全集），在契约中命名，不以本任务改动的文件为人口；**归类带未知分支**，不能识别或需要判断而未判断的成员判未知并失败；**信任基**写明接受而不证明的前提，只允许平台有文档的语义和仓库中已在运行的门禁。手写清单、选定模式检索、选定探针与阅读审阅都不是判定器。缺三部分之一是契约定义缺陷，修正是补全定义并重跑人口，不是补列成员或写法。固定的是应覆盖对象的定义与权威来源，不是某次枚举的行号。
3. **返工检验。** 主张在实现期被证伪会导致重做已完成里程碑、改变方案或跨里程碑接口、执行或撤销不可逆操作、或突破用户明确的硬约束时，才必须在立项期关闭；其余由所在里程碑的验收发现。立项期答不了的量写成风险：该量、依赖它的决定、每种结果预先决定的分支，排进最早的里程碑。
4. **核心目标与编号要求。** 核心目标是任务存在的理由，任一条不成立即任务失败。编号要求描述范围与验收约束；其中的结果、质量与明确约束按固定约束 1 处理，证明方法与附加要求可依据证据取舍：验收者可在本圈取舍并写入验收记录，影响整体方案、验收方法或工作组织的交独立评审，由独立评审把取舍后的口径、理由与证据位置写入设计中该要求下；非核心要求不可达时按 Task 的降级分支。
5. **实现缺陷与验证缺口。** 实现缺陷：要求交付的产品能力或对象不符合设计中有效的要求或 Task。验证缺口：验收方法、辅助检查器、可执行参考或证据不足以支持结论；它们本身是 Task 要求交付的对象时，其错误是实现缺陷。两者补救不同。
6. **阻塞问题**（独立评审审设计时用）。须同时写明攻击的对象（某条 `D-n`、某份契约的字段、某条 `R-n`、某条编号要求的确立方式、某个里程碑的划分或顺序）和后果（返工检验的四种返工之一；某条核心目标不可达；与 Task 明文约束或项目权威规则冲突；或关键技术主张没有验证或验证不真实）。缺一项的是注意事项，记入账本（`note`），不阻塞，不写入设计。已写明理由的取舍与范围判定只凭新证据重开。
7. **继续、停止尝试、不可实现与协议失败。** 继续：存在有依据、值得执行的下一步。停止尝试：找不到这样的下一步，或硬预算已耗尽；不等于不可实现。不可实现：有目标层面的证据证明某条核心目标在明确约束下不可达；实现失败、估算被超过、进度量不动、再入多次都不够。协议失败：首次立项修订三次仍未通过，交回用户澄清任务定义。
8. **阻塞的缺陷。** 验收者对每个缺陷与失败判断是否阻塞当前里程碑，在卡片写明依据。**阻塞（范围内）**，满足任一项：使核心目标、Task 编号要求（按经取舍的口径）或当前里程碑某条结果不成立，或所在内容正是它们要求创建、修改或修复的对象；由本任务的改动造成；位于本任务为当前里程碑新建或修改的产品内容中。**不阻塞（范围外）**：写出核对过的要求句子与不符的理由，按项目画像的缺陷复盘协议登记（缺陷条目、仍失败检查的 owner 与期限、后续 issue），不成为完成条件。**分配**：阻塞的缺陷默认是当前里程碑的完成条件，结果依赖它或独立评审确认时可分配给后续里程碑或独立 issue；已完成的里程碑不重新打开。**原因未定位的失败**：在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记；达到分支上的次数仍不出现或尚无基线结果时按阻塞处理。代码阅读、`git blame` 与单独重跑通过都不是基线运行或环境证据；只在负载或特定交错下出现的竞态是代码缺陷。

### 方法与经验

每条写目的与做法；另一种做法更能达到同一目的时可以改用，在运行记录写明目的怎样仍被满足。

**最小验证实验。** 目的：判断要能被下一个角色复核，关键技术主张错了会在实现期返工。做法：判断优先用源码、现有测试、实际命令或实验；属于立项期义务的主张由写入它的角色同一轮用实验证明并引用输出，无法执行时不写入设计。

**引入或改写证明方法时，先证明它能拒绝要拒绝的失败。** 目的：判定器能拒绝失败，它的通过才有意义；提出方法的角色最难看出自己方法的漏洞。做法：写进设计前在真实代码路径上运行，负例优先用历史缺陷卡片，在每一条通过路径上各试一次；核心目标本身陈述判别力时做全量资格化，变异算子集从权威来源派生；其它契约做一次正向与一次负向对照。

**全称主张的确立时机。** 目的：立项不必建完判定器，但要证明它能在真实人口上运行并知道成本。做法：立项期只要求定义与一次真实切片上的计数和单位成本，归零是实现期的工作；违反会阻塞的全称编号要求同样写明确立方式。

**竖切。** 目的：尽早在真实路径上取得计数，暴露不能渐进完成的主张。做法：每个里程碑是可运行、可验收的系统状态；第一个里程碑消除最高的风险，在一个真实切片上端到端跑通；先竖切再扩人口，不接受先横向建完一层的计划。

**立项经验 · 业务规则。** 对 PRD、用户需求或项目自行定义的业务规则，考虑遗漏、冲突及规则组合未定义会造成多大返工。风险重大时，优先安排独立里程碑，用真实业务路径验证规则的一致性、完备性与可实现性。按「探索边界」限定范围，检查各项必达行为能否从现有规则确定预期、能否同时满足。已有权威规范充分定义的行为无需重复分析。具体方法由 agent 自选。

**步的大小。** 目的：工作者的上下文和一次会话的可靠长度有限，一步太大会在中途丢失工作或退化。做法：每步以一次工作会话能完成为限（项目画像另有说明时按画像），写明可二元判定的完成条件；每步结束有检查点提交；一个里程碑由若干步组成，步在验收记录「下一步要达成的结果」中列出。一步的预期返工成本低于一次验收的固定成本（建干净环境与运行测试道的时间）时，与相邻的步合并，不单独验收；拆步的理由是一步失败时的返工代价，不是便于逐项核对。

**同类一次处理。** 为避免逐个补例，首次发现缺陷就回到被违反的规则。按规则和机制检索可用的本项目各任务 `retro.md`、缺陷卡片或已有台账，复用相关证据。相同标签只是线索。由权威规格确定预期，由契约和实际系统找出适用入口、角色、状态、数据副本及事件顺序。用判定器列全范围内同类，检查哪些条件会改变结果或副作用。说明排除不可达组合、合并等价条件的依据。还要检查规范要求拒绝的输入。历史检索不能代替普查。

**探索边界。** 先在现有契约或「下一步要达成的结果」中明确规则依据、适用范围、可观察结果和停止条件。按需用决策表、状态转移或有界交错找反例。覆盖约定对象和必要边界、通过独立对照且无未决阻塞项后，结束该项探索。有界测试的结论仅限其覆盖范围，不能替代全称契约或降低既定门槛。

可以自由提出假设。把新场景列为缺陷时，给出现行要求出处、可达路径或规范要求支持的行为、预期与实际差异及证据，按概念 5、8 判定。缺失的必需入口、未归类的范围内成员、明确矛盾的要求和能推翻已有结论的新证据都要处理。即使基线同样失败，已经证实违反本任务必达要求的结果仍不能放行。单凭想象的新业务前提、未来功能、无判别力的等价变体不增加完成条件，也不单独触发复评或新一圈。区分待裁定的需求与已证实的缺陷，确实影响必达结果的歧义按固定约束 5 处理。

**单一陈述与可执行参考。** 目的：一个事实写在两处就会分歧；文字写的精确规则会成为下一轮的攻击对象。做法：设计只陈述当前结论，每个决定、事实或规则只在一处；过程写入 `retro.md`，实验输出放 `evidence/`；精确行为（分类、取值表、逐条规则）交给 `reference/` 下的可执行参考作为唯一权威。

**设计范围与转换为风险。** 目的：立项既不因范围扩大而无法通过，也不搁置解决不了的问题。做法：范围以 Task 的编号要求和明文约束为界；新对象只在缺少它会使某条要求的验收条件不能达成时纳入；范围外发现记入账本（`out-of-scope`）并按概念 8 登记；分析解决不了的阻塞问题转为写明里程碑、分支与触发条件的风险后闭合，属于立项期义务的不得转换。

**进度量。** 目的：让当前里程碑剩余的工作可见；它不是目标，涨落不触发动作。做法：选随剩余工作变化的量，判定器建成后以首次计数换量；量反映不了的完成条件在里程碑下逐条列出、验收逐圈核对；它们占剩余工作的主要部分，或量已到终点仍有工作时，换量。不以重算口径制造进度。

**估算。** 目的：给判断进展一个参照。做法：以一圈实际处理的成员数与测得的单位成本估算，写明假设与下一次核对点；单位成本优先取项目画像或本项目上一个任务终止总结中的实测值（每步工作者墙钟、每圈验收墙钟、复评频率），没有实测值时写明是假设；估算被实测推翻时由独立评审修正方法或计划，不以旧估算为理由删减要求。复评时读设计中历次的 `C` 与里程碑预计结束圈、验收记录中缺陷卡片的「机制·模块」、进度量换量的次数：预计结束圈反复后移而剩余圈数不减少、同一机制累计多张缺陷卡片、同一里程碑内多次换量，都说明完成条件与推进方式需要重新审视。这些是供判断的信息，不是触发动作的条件。

**可核对的预期。** 目的：检验上一次判断是否可靠。做法：作出继续判断的角色写一到三条可二元判定的预期与预计投入，下一个独立角色先逐条判命中、未命中或无法判断；读历次核对时，把推进剩余工作的预期与门禁类预期分开看；用时低于预计而主要预期未命中，不算投入预计准确。

**交给验收前先自查。** 为尽早发现漏检，每次交验前用权威来源派生的独立输入或历史反例检验本步。预期取自规则、独立参考或应保持的关系。两个路径给出相同结果也可能同错。对修复用同一回归用例证明修复前在目标断言失败、修复后通过，沿用有效证据。验证判定器时让已知错误产生预期失败，还原后通过。编译或夹具错误不算命中。发现的范围内缺陷本步处理。

**每一步交出一个能被判断的成果。** 目的：验收和复评只能判断已经做出来的东西。做法：完成「下一步要达成的结果」再结束；提前结束时写明具体阻塞及其证据；用时低于预计、写给验收者的复评条件都不是结束的理由。卡住时先向主 agent 提问，不自行猜测或停下。

**验收的范围。** 目的：完整核验是每圈最大的固定成本，重复运行不增加信息。做法：验收者复验受本圈改动影响的验收命令与判定器，以及可能受影响的已完成里程碑，其余按风险抽查；本步没有改动可执行代码（只改文档、登记、清单）时，不建干净环境、不运行测试道，只核对受影响的契约与记录；工作者标 `待审` 时执行该里程碑的全部验收命令与契约；同一圈完整核验只运行一次，失败后修复再跑的是下一圈的工作。工作者在检查点也只运行受影响的道，完整命令集只在准备标 `待审` 时运行一次。

**复现与结构性修改。** 为避免在不同位置重复修补，首次发现就检查有无多处独立推导、写者冲突、缺失的状态或权威来源。验收者核对当前里程碑「机制·模块」相同的全部卡片及跨模块、跨里程碑、跨任务的相关证据，按被违反的规则和实际因果关系确认复发。复发时说明上次普查为何漏掉、这次如何修正覆盖或判定方法。无需重开历史里程碑。

原因在结构上时，把消除该机制列入当前里程碑完成条件。对重复推导要求单一权威、写者与推导位置。用判定器机检相应结构性质，不能只识别已见写法。验收者从权威来源独立派生工作者未列的变体，确认恢复错误路径会失败。按「探索边界」收口，未掩盖当前成员的假想写法按验收者第 2 步处理。

#### 复评与停止

目的：进展停滞时由独立角色回到用户目标，判断推进方式出了什么问题、怎样继续最有价值。

**何时复评。** 进展明显低于预期、上一圈预期未兑现且原因不在下一步可修复的局部、反复返工、方案被证伪、进度量失真或已到终点仍有范围内义务、同类失败反复出现、估算不再可信、主 agent 想改变冻结项或判停止时，起独立评审。仍有未完成项、局部计数改善或没有新缺陷本身不足以支持继续。

**怎样复评。** 依据整个任务的实际执行、成果、失败和投入回答两个问题：**当前的完成条件是否仍能以有界的工作达成？按它继续推进，是否仍是达成任务目标的合理投入？** 两个问题都成立时才写下一步。理由：对开放人口上的判定器，更窄的下一步永远存在，它的存在不是继续的依据；要看的是同一机制累计的缺陷卡片与圈数、完成条件被改写的次数、当前树中是否仍有成员被判定器的缺口掩盖。先读历次预期的核对结果。重新考虑方案、工作组织、验收方法、附加要求、进度量和估算；历史方案、结论与继承义务都是证据，不预设仍然正确，判断不限于本次差异或当前里程碑。上一次复评写下的处置方式与预先登记只约束主 agent 的派发，不限定本次复评的提问范围：本次从任务目标重新提问。分清已实际执行与仅被派发的动作：关键动作未执行时先诊断执行障碍。多次再入既不是自动停止也不是自动续跑的理由。

**复评经验 · 业务规则。** 持续发现规则遗漏、冲突或组合问题时，回看立项时的验证是否足以支撑当前方案。若证据表明规则存在影响整体方案或后续交付的系统性缺口，独立评审应考虑判「再设计」，优先补足受影响范围的验证。预期已明确的局部实现缺陷按原流程处理。

**继续时。** 说明当前方法为何仍有效或应修正什么，写明具体下一步、依据、可二元判定的预期（一到三条）与预计投入。完成条件不能以有界的工作达成时，在固定约束 1 允许的范围内改写它：替换证明方法，或把尚未构造的写法这类开放残余按概念 8 登记为独立事项交项目跟踪；只收紧判定器规则而保留无界条件的下一步，不算修正。上一次的预期没有兑现时，先说明原因及这次依据有何不同。独立评审可直接修正计量、估算和计划，实质技术再设计交主 agent（再设计），只修改受新证据影响的部分。

**替换证明方法与附加要求。** 独立评审可撤销不必要的附加要求、替换失效的证明方式、调整里程碑归属，按它保障的结果与质量判断必要性。替换后仍须覆盖原对象、满足原残余容忍，新方法先证明能拒绝要拒绝的失败；取舍写入设计并保留旧结果及理由。原因未明、当前未再现的历史失败，可依据已有调查结束调查、不再阻塞，保留失败事实与未知原因，不写成已修复。

**停止与记录。** 找不到有依据且值得执行的下一步时停止尝试，保存成果、失败方法、剩余工作和恢复所需条件；只有目标层面的证据才判不可实现（概念 7）；超过 `C` 不是停止的理由。

### 设计文档要求

设计文档是立项的产物，也是独立评审与各角色的共同依据；七部分各只陈述当前结论，保持一次能读完的篇幅。

1. **背景与基线**：与任务有关的事实及其证据；任务开始时的 Git revision、工作树状态与相关的已有测试结果。
2. **目标与完成定义**：逐项对应 Task 的核心目标与编号要求并写明怎样确立；经取舍的要求写取舍后的口径、理由与证据位置。完成定义：全部核心目标的契约通过，全部风险退休，全部里程碑 `已完成`。
3. **决定登记**：只保留一个方案，编号 `D-01..D-n`，每条写结论、理由、证据位置、被否的替代方案和若它错了的返工后果；主 agent 回答工作者问题产生的决定同样登记。被驳回过的异议记一行结论，再次提出须有新证据。
4. **风险清单**：编号 `R-01..R-n`，每条写不确定的量、依赖它的决定和消除方式；属于立项期义务的须在立项期退休。
5. **验收契约**：每条核心目标一份。按「探索边界」写清适用条件、应有结果与结束依据。字段：人口的权威来源；信任基；未知即失败；残余容忍（从 Task 抄录）；资格化方式；一次真实切片上的运行：通过、失败、未知的计数及清单位置，单位成本，实际处理的成员数。单位成本由实际处理的样本测得（不少于 5 个取中位，人口不足时全查）。A 类契约是既有测试、旅程与门禁的命令清单及预期结果。C 类契约写固定人口、抽样策略、吞吐估算与裁定记录位置。
6. **圈计划**：里程碑 `M-01..M-N` 按依赖顺序编号，每个写可观察的结果、覆盖的 Task 要求、前置里程碑、验收命令、退休的风险、进度量、估算圈数及依据、量反映不了的完成条件，以及初始的步划分（按「步的大小」）；第一个里程碑是竖切片并退休最高风险。
7. **估算与硬预算**：`C` 按「估算」给出；用户明确给定的费用、时间或圈数限额单独列明来源和已用量，不随估算上调。

### 评审条件

目的：用设计产物的状态定义「可以开始实现」，不用评审是否还有意见定义。独立评审只审决定、风险、契约、编号要求的确立方式与圈计划，不审实现细节。**通过**的四个条件，全部满足即通过：

1. 设计中没有未反驳的阻塞问题（概念 6）。
2. 每条核心目标有验收契约，字段齐全，残余容忍与 Task「价值判断」一致；涉及全体对象且违反会阻塞的编号要求写明确立方式。
3. 每份契约在真实切片上运行过一次，有计数与测得的单位成本；未验证的部分列为风险。圈数估算使用这些数字并标明假设，硬预算与估算分开。
4. 风险清单中每条风险有消除方式，按返工检验属于立项期义务的已退休；第一个里程碑是竖切片。

---

## 任务：Web 实时预览宿主核心竖切主干（Vertical Spine）

### 背景

`fluxionlab/basis` Phase 2 `@ui` 已建成任意深度递归可组合的通用 `ViewCtx` 组件体系，并通过可移植 C11 桥接层驱动 iOS UIKit（`platforms/ios_ui/`）与 Android Views（`platforms/android_ui/`），支持仓外独立多包 `moon.mod` 业务仓库只读编译打包（`scripts/build-ui-root.sh --external-mod` 与 `scripts/test-external-app.sh`）。然而日常开发或设计师调样式（包括包含多子包、`asset://` 静态图片资源、中日英双语排版、`VirtualList`、`NavigationStack`、多级 `BottomSheet`、`ModalDialog` 及内置确定性仿真状态的移动端应用）目前仍依赖每次重编译并安装 iOS Simulator 或 Android 模拟器，迭代反馈周期在十秒至分钟级。

由于 `@delta`、`@layout`、`@locus`、`@headless`、`src/ui/`、`src/ui_wire/` 与 `src/ui_demos/` 均为零平台 FFI 的同构 MoonBit 代码（已在 `native`、`js`、`wasm-gc` 三后端通过 `moon check --deny-warn` 与 `moon test`），可在不触碰任何 Phase 1 锁定文件、不改变任何 Phase 2 公开 `.mbti` 门面、不引入 `python3` 或 `npm` 前端打包依赖的前提下，复用 MoonBit `--target js` 后端在浏览器内直接运行同一套 `@ui` 协调器与 `@layout` 几何求解器，并由 POSIX C11 本地 HTTP + 文件指纹监听 + SSE 服务实现毫秒级热重载预览。本任务（队列 `Q-01`）负责打通该 Web 实时预览宿主的最小端到端核心竖切主干（Vertical Spine），一次性消除最高架构风险。

基线仓库事实（待立项最小实验进一步核验 JS 后端构建与导出接缝）：
- 当前工作树分支 `web-preview-vertical-spine` 基线提交为 `6f549e857ae5c0d97c64eb28f2d52880798d3391`；四个只读上游固定在 Wave 2 提交（`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`）。
- `tools/basis_tool` 为原生 MoonBit 可执行工具（`tools/basis_tool/src/fs_stub.c` 提供 POSIX 文件系统桩），已实现 `gen-external-wrapper` 等子命令；`scripts/basis-tool.sh` 目前仅查找 `$BASIS_ROOT/tools/basis_tool`，尚未支持 `scripts/test-host-failures.sh` 在 `_build/negative.XXXXXX` 两层临时目录（不复制 `tools/`）中向上回退查找 `"$BASIS_ROOT/../../tools/basis_tool"`。
- `scripts/check-native-hosts.sh` 会扫描 `platforms/` 下的 `*.c` 与 `*.h`，因此 `platforms/web_ui/` 必须保持纯前端静态资产（HTML/CSS/ES Module JS），任何 POSIX C11 socket/stat 桩统一放在 `tools/basis_tool/src/`。

### 核心目标

1. **只读 `--target js` 桥接包装与零 Python / 零 `npm` 本地 HTTP+SSE 热重载服务**：在不修改任何 Phase 1 锁定文件且保持 Phase 2 公开门面（`src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti`）100% 零漂移、对外部业务仓库及资产目录零写入的前提下，通过 `tools/basis_tool`（`gen-web-wrapper`、`serve-web`）与 `scripts/preview-web-ui.sh`（预览运行链路零 `python3` / 零 `npm` 依赖）支持内置演示根（`select_root(0..6)`）、`--custom` 单文件根与 `--external-mod` 仓外独立多包工程的 `--target js --deny-warn` 构建、前端外壳与 `/__assets/<rel_path>` 安全静态服务、`--port 0` 动态端口分配，以及 `--watch` 增量重编 SSE `reload` / `build_error` 推送与错误修复自动恢复。**验收判定**：`bash scripts/test-web-ui.sh` 在 `$BASIS_ROOT` 之外的 `chmod -R a-w` 只读多包工程上实测 `--build-only` 与 `serve-web --port 0` 静态服务、资产路径穿越与隐藏元数据拦截（HTTP `403`/`404`）全部通过且外部只读树零写入；在可写热改副本上实测源码修改触发增量重编并经 `/__events` 推送 `reload`、注入语法错误推送含文件与行号的 `build_error` 且服务进程不退出、修复后自动恢复 `reload`；在屏蔽 `python3` 与 `npm` 的受限 `PATH` 下运行 `scripts/preview-web-ui.sh` 成功退出 `0`。
2. **浏览器 Canvas 2D 字体测量、`ShapedTextId` 边表与 13 类核心 `ViewKind` 精确 DOM 物化及双向事件闭环**：在 `platforms/web_ui/` 中使用离屏 Canvas 2D `measureText`（处理 `
`/`
`/``/`U+2028`/`U+2029` 硬换行含末尾空行、`Intl.Segmenter` 中日英混排折行及回退、`max_lines` 截断与 `ellipsis`）及 `ShapedTextId` 样式边表对接生成包装包的 `&@layout.TextMeasurer`、`requestAnimationFrame` 单帧合并唤醒与 `Uint8Array <-> Bytes` 无损二进制通道；严格按 `SetLayoutFrame` 绝对定位框（零 CSS Flexbox 重排、内描边边框、按 `clips_to_bounds` 裁剪）物化 13 类核心 `ViewKind`（`Column`、`Row`、`Stack`、`Box`、`Text`、`Button`、`Image`、`ScrollView`、`TextField`、`MultilineTextField`、`NavigationStack`、`BottomSheet`、`ModalDialog`）并保底 `CanvasView` 占位容器不报错，完整闭环命中穿透、按压/指针局部坐标、图片 `asset://` 与 `memory://`（`Png`/`Rgba8`）异步解码上行 `ImageLoaded`/`ImageFailed` 与 `tint_rgba` 着色、`ScrollView`/`VirtualList` 50,000 行滚动与 `apply_offset_correction` 回声抑制、输入框版本栅栏/IME 组合保护/回车提交/失焦收起，以及三大导航弹层事务与 `ModalDialog > BottomSheet > 普通兄弟` 两级交互及 `inert`/`aria-hidden` 隔离。**验收判定**：`bash scripts/test-web-ui.sh` 覆盖内置演示根（`showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root`）与仓外多包工程，逐项断言 13 类核心 `ViewKind`（及 `CanvasView` 保底占位）的 DOM 几何框与样式、非交互容器命中穿透、按钮与指针局部坐标、图片加载/失败与 `UnregisterImage` URL 释放、50k 虚拟列表程序化偏移修正 0 回声死循环、输入框 `basis_version` 与 IME 组合期防覆盖/`TextInputSubmit`/失焦 `blur()`、导航与弹层手势事务及两级隔离、同帧多次 `request_frame` 合并为 `1` 次 `flush`、`reconnect` 重物化，以及 `dispose()` 返回 `1`（`is_clean() && is_strictly_clean()`）且宿主 `ShapedTextId` 边表与图像 URL 表全部归零。
3. **全仓既有门禁零回归与三平台 CI 全绿合入 `main`**：补齐 `scripts/basis-tool.sh` 两层嵌套 `_build/negative.*` 目录回退定位后，全仓 7/7 `bash scripts/ci.sh`（含 `check-ui-facade.py` 正负向门禁、三后端编译测试、三套黄金轨迹四端 `exact_match=1`、锁定的 `scripts/test-host-failures.sh` 嵌套故障注入及四个只读上游 `.deps/*` 零污染）与 `bash scripts/test-web-ui.sh` 零警告通过，并通过正式 PR 在 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35 模拟器）三平台 CI 全绿后合入 `main`。**验收判定**：本机 `bash scripts/test-web-ui.sh` 与 `bash scripts/ci.sh` 均以退出码 `0` 零警告通过；`git status --porcelain` 与四个 `.deps/{delta,layout,locus,headless}` 均为空；PR 三平台 checks 全绿并 merge 入 `origin/main`，验收者在 `origin/main` 干净克隆上复验通过。

### 编号要求

- **R1（承重：核心目标 1）**：在 `tools/basis_tool` 新增 `gen-web-wrapper` 子命令，支持三种只读输入模式：① 默认内置演示根（支持 `selectRoot(0..6)` 切换 `src/ui_demos/` 全部 7 个内置根）；② `--custom <mbt-file> <fn-name>` 单文件自定义根（复用 `0` 非注释 `ignore(` 与入口函数校验）；③ `--external-mod <ext-dir> --entry-pkg <pkg> --entry-fn <fn>` 仓外独立多包 `moon.mod` 工程（自动解析外部 `moon.work` 与四只读上游 `delta`/`layout`/`locus`/`headless`，对外部工程目录与 `basis/src/` 严格零写入）。由 `scripts/test-web-ui.sh` 在三种模式及 `chmod -R a-w` 外部工程上实测确立。
- **R2（承重：核心目标 1、2）**：`gen-web-wrapper` 生成的临时 JS 入口包仅通过 `src/ui/` 与 `src/ui_wire/` 已公开的同构接口实现桥接浏览器宿主测量的 `&@layout.TextMeasurer`，并向浏览器 `globalThis` 暴露 `selectRoot`（内置模式）、`mount`、`flush`、`enqueueEvent`（精确完成 JS `Uint8Array` 与 MoonBit `Bytes` 双向无损转换）、`canvasPointer`（同步画布指针仲裁入口）、`reconnect`（含 `keyboard_inset` 与 `font_scale` 扩展环境参数）、`dispose`（强制核验 `app.dispose(measurer) && app.is_clean() && app.is_strictly_clean()` 及全部活跃计数归零）与 `stat`，同时将 `UiApp::set_wake_handler` 对接至浏览器 `requestAnimationFrame` 单帧合并调度（同一帧内多次 `request_frame` 合并为 `1` 次 `flush`）。
- **R3（承重：核心目标 1）**：在 `tools/basis_tool`（MoonBit + `tools/basis_tool/src/` POSIX C11 socket/stat/process 桩，兼容 macOS 与 Linux）实现 `serve-web` 子命令，并封装 CLI 入口 `scripts/preview-web-ui.sh`（支持 `--external-mod`、`--entry-pkg`、`--entry-fn`、`--custom`、`--assets-dir <dir>`、`--port <port>`［支持 `--port 0` 自动分配空闲端口并输出实际监听 URL］、`--watch`、`--open`、`--build-only`）。面向开发者/设计师运行预览时严禁依赖 `python3`、`npm` 或任何第三方 `node_modules` 打包器。
- **R4（承重：核心目标 1）**：`serve-web` 安全静态服务与增量热重载：① 静态托管 `platforms/web_ui/` 前端外壳、编译产出的 JS bundle，并将 `--assets-dir`（缺省回退 `platforms/shared/assets`）挂载至 `/__assets/<rel_path>`，严格拦截 `..`、`.`、空段、前导 `/`、`\`、空字节（`%00`）以及对齐 `scripts/build-ios-ui.sh` 的隐藏/元数据路径（`.` 开头段、`_` 开头目录段、`Thumbs.db`、`picasa.ini`、`*~` 备份文件）；② `--watch` 模式下轮询目标源码目录与 `--assets-dir` 文件指纹变化（含编辑器保存防抖），触发增量 `moon build --target js --deny-warn`：构建成功时更新 JS bundle 并经 `/__events`（`text/event-stream`）推送 `reload` 事件；构建失败时不退出监听进程，经 SSE 推送 `build_error` 事件并在浏览器顶部覆盖层清晰展示错误文件与行号，修复保存后自动恢复 `reload`。
- **R5（承重：核心目标 2）**：`platforms/web_ui/` 离屏 Canvas 2D 真实字体测量与 `ShapedTextId` 边表：字体栈覆盖 `-apple-system, "SF Pro Text", "Hiragino Sans", "PingFang SC", Roboto, sans-serif`；完整处理硬换行分段（`
`、`
`、`\r`、`U+2028`、`U+2029`，保留末尾空行如 `"A\nB\n"` 为 3 行）、`Intl.Segmenter`（带回退）中日英混排与窄宽 Emoji 折行、`max_lines` 行数高度截断与 `ellipsis`（`…`）省略；在 JS 宿主维护 `ShapedTextId` 样式与测量结果边表（含 `font_weight`、`text_align`、`max_lines`、`ellipsis`、行文本/尺寸），严格遵守 acquire-before-retire 四方/双层持有纪元并在物理退役、跨代 `reconnect` 或 `dispose` 时精确清理零泄漏。
- **R6（承重：核心目标 2）**：严格同源几何与命中穿透：所有视图节点按 `SetLayoutFrame` 的 `WireRect(x, y, width, height)` 以 `position: absolute; box-sizing: border-box;` 定位，**严禁用浏览器 CSS Flexbox 重新计算业务子树布局**；边框采用不撑大外框且不挤压子视图坐标原点的内描边语义（如 `inset` 描边层或等价内描边实现，对齐 `CALayer.borderWidth`）；容器仅当 `clips_to_bounds == true` 时开启 `overflow: hidden`；未启用 `pointer_events` 的非交互容器不拦截底层兄弟点击（`pointer-events: none` 而可交互控件/子视图显式恢复命中），`Button` 与开启 `pointer_events` 的视图完整支持 `Press` 及 `PointerDown`/`PointerUp`/`PointerCancel` 局部逻辑坐标转换；`CanvasView` 在 Q-01 物化为精确几何框的占位容器并正确维护 `active_text_ids` 引用计数保底不报错（完整 `"LCDS"` 光栅与同步指针仲裁归属 Q-03）。
- **R7（承重：核心目标 2）**：本地图片异步回填与着色：将 `asset://<rel>`（校验安全相对路径后）映射至 `/__assets/<rel>`，将 `RegisterImage`（支持 `Png` 与 `Rgba8`）对应 `memory://<id>` 映射至内存 `Blob`/Canvas URL 并在 `UnregisterImage`、同 ID 覆盖或宿主销毁时及时 `revokeObjectURL` 释放；图片加载解码完成后校验 `host_gen` 与当前 `request_id`/`source` 仍匹配，真实上发 `UplinkKind::ImageLoaded(request_id, width, height)` 驱动自适应尺寸重排；缺失资产、非法路径或 `http://`/`https://` 等外部源不发外网请求并真实上发 `UplinkKind::ImageFailed(request_id)`；当 `tint_rgba` 的 `alpha != 0` 时按 `SRC_IN` 着色语义渲染已加载图像（未加载时不绘制纯色块）。
- **R8（承重：核心目标 2）**：滚动、`VirtualList` 50,000 行窗口化与输入框双向栅栏：① `ScrollView` 物化为裁剪视口 + `(content_width, content_height)` 撑高内容层（按 `horizontal_enabled`/`vertical_enabled` 控制各轴滚动），用户滚动时上发 `UplinkKind::ScrollChanged`，收到 `SetScrollProps` 的 `apply_offset_correction == true` 程序化修正 `scrollLeft`/`scrollTop` 时严格抑制回声 `scroll` 事件，杜绝滚动死循环；② `TextField` / `MultilineTextField` 支持 `secure`、`editable`、`autocorrect`、`placeholder`、`keyboard_type`、`return_key_type`、`autofill_kind`、`text_rgba` 与 `font_size`，维护宿主递增 `localVersion` 与 `compositionstart`/`compositionend` IME 组合态栅栏（组合输入期间或非全量帧 `basis_version < localVersion` 时拒绝下行旧文本覆盖光标与选区），单行回车触发 `UplinkKind::TextInputSubmit`，并在点击非输入/非按钮区域、拖拽滚动或收到下行 `focused == false` / 弹层隔离时主动 `blur()` 收起焦点（对齐 `#12` `6b8d20c`）。
- **R9（承重：核心目标 2）**：三大导航与弹层两级隔离：完整实现 `NavigationStack`（按 `active_page_view_id` 隔离非栈顶页、支持左缘拖拽返回手势与 `nav_progress` 位移反馈）、`BottomSheet`（单控制器多子页仅展示 `active_page_view_id` 并保留下层页面作用域、支持背景遮罩点击与向下拖拽手势发送 `NavTransaction` `Start -> Progress -> Commit/Cancel`）与 `ModalDialog`（居中模态呈现、尊重业务层 `Box` 遮罩 `dismissible` 点击行为与 Escape 键事务，并在同一父容器下强制实施 `ModalDialog > BottomSheet > 普通兄弟` 两级交互阻断与 `inert`/`aria-hidden` 隔离及关闭后焦点恢复）。
- **R10（承重：核心目标 1、2、3）**：端到端自动化验证脚本 `scripts/test-web-ui.sh`：在开发机与 Linux/macOS CI 无图形环境下（使用 Node 22+ 确定性 DOM/Canvas 2D 宿主仿真桩或可用无头浏览器，无人工点击依赖）自动化验证内置演示根（`showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root`）与 `$BASIS_ROOT` 外 `chmod -R a-w` 只读多包 + `asset://` PNG 工程的全链路 `--build-only`、`serve-web --port 0 --watch` HTTP/SSE 热重载与错误恢复、资产安全拦截、13 类核心视图物化与双向交互，以及 `dispose()` 严格归零。
- **R11（承重：核心目标 3）**：锁定红线、嵌套门禁兼容与零私有路径：① 严禁修改任何 Phase 1 业务、协议或锁定脚本（`src/app/`、`src/button_native/`、`platforms/shared/{basis,canvas,editor,roundtrip,article_roundtrip,canvas_roundtrip,editor_roundtrip,windowed_roundtrip}.{h,c}`、`platforms/android/`、`platforms/ios/`、`scripts/check-jni.py`、`scripts/AndroidOwners.java`、`scripts/check-canvas.py`、`scripts/protocol_types.py`、`scripts/test-host-failures.sh`）；② `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/ui/pkg.generated.mbti` 保持 100% 不变（`python3 scripts/check-ui-facade.py` 与 `--self-test-mutations` 通过），三套黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）四端保持 `exact_match=1`；③ `scripts/basis-tool.sh` 支持 `$BASIS_ROOT/tools/basis_tool` 不存在时自动向上回退检查 `"$BASIS_ROOT/../../tools/basis_tool"`，且 `platforms/web_ui/` 下零 `.c`/`.h` 文件，确保 `scripts/test-host-failures.sh` 100% 通过；④ 入库源码、脚本、测试与产品文档零本机私有绝对路径，四个 `.deps/{delta,layout,locus,headless}` 严格只读零污染；⑤ 最后里程碑完成分支与 `origin/main` 合并、本机门禁与 PR 三平台（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`）CI 全绿并合入 `main`。

### 准入分类

全部核心目标与阻塞性全称编号要求均为 **A 类（已有外部判定器）**：

- **核心目标 1**：由新建并随本任务交付的可执行端到端测试脚本 `bash scripts/test-web-ui.sh`（对内置根、`--custom` 与仓外 `chmod -R a-w` 多包工程执行 `--build-only`、`serve-web --port 0 --watch` HTTP 探针、资产穿越/元数据拦截探针、SSE `reload` / `build_error` 状态机实测及受限 `PATH` 零 `python3`/零 `npm` 断言）直接二元判定。
- **核心目标 2**：由 `bash scripts/test-web-ui.sh` 在真实编译出的 MoonBit `--target js` bundle 与 `platforms/web_ui/` 宿主模块上运行内置 4 套代表性根及仓外多包根，逐项校验 13 类核心 `ViewKind`（及 `CanvasView` 保底占位）的几何、命中、文本测量与池回收、图片解码与着色、50k 虚拟列表零回声滚动、输入框版本/IME 栅栏与失焦收起、三大导航弹层事务与两级隔离、`requestAnimationFrame` 唤醒合并及 `dispose()` 严格洁净度直接二元判定。
- **核心目标 3**：由仓库既有的全量可执行门禁 `bash scripts/ci.sh`（7/7 阶段，含 `python3 scripts/check-ui-facade.py --self-test-mutations`、`scripts/test-ui-native.sh`、`scripts/test-host-failures.sh` 及 `.deps/*` 污染检查）与 GitHub Actions `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台 CI 工作流直接二元判定。
- **全称约束（R11 锁定文件零改动、门面零漂移、入库文件零本机私有路径、`.deps/*` 零污染）**：均由 `git diff` 路径集检查、`python3 scripts/check-ui-facade.py`、`rg` 私有路径扫描与 `scripts/ci.sh` 末尾上游洁净度门禁在完整结构性人口上 100% 机检确立。

### 价值判断

- **残余容忍**：`0`（外部多包业务仓无法只读编译预览、布局偏离 `@layout` 求解框、非交互叠层吞点击、滚动回声死循环、输入法组合态吞字、编译警告、公开 `.mbti` 门面漂移、锁定文件被改、私有路径泄漏或 CI 失败容忍度均为 `0`）。
- **抽样策略**：A 类确定性全量验证——内置代表性演示根（`showcase_card_root`、`list_editor_scale_50k_root`、`media_forms_root`、`modal_sheet_interactive_root`）、`--custom` 单文件模板根与仓外独立多包只读工程 100% 全量自动化执行，不采用抽样。
- **付费验证上限**：`0 美元`（全部构建、无头宿主验证与 CI 检查均使用本地开源工具链与仓库既有 GitHub Actions 环境完成，不调用任何外部付费 API）。
- **范围判定**：
  - **范围内**：`tools/basis_tool/`（新增 `gen-web-wrapper` 与 `serve-web` 及 POSIX C11 socket/stat 桩）、`scripts/basis-tool.sh`（两层 `_build/negative.*` 回退定位）、`platforms/web_ui/`（纯 HTML/CSS/ES Module JS 前端外壳、协议编解码、Canvas 2D 测量与 13 类核心 `ViewKind` 物化 + `CanvasView` 保底占位）、`scripts/preview-web-ui.sh`、`scripts/test-web-ui.sh` 及 `docs/web-preview-vertical-spine/`。
  - **范围外**：HMR 确定性交互事件录制与重放、移动端环境模拟滑块栏、可视化盒模型/44pt 热区/对比度检查器归属下游队列项 `Q-02`（`web-preview-devtools-and-replay`）；`CanvasView` `"LCDS"` v1 持久背板完整绘制、同步 `canvasPointer` DOM 事件拦截、虚拟无障碍节点、将 `test-web-ui.sh` 接入 `test-ui-native.sh` 统一门禁以及更新 `README.mbt.md` / `docs/ui-v2/run.md` / `docs/mobile-architecture-overview.md` / `docs/agent-project-profile.md` 归属下游队列项 `Q-03`（`web-preview-locus-canvas-and-ci`）；范围外发现的既有主干问题记入评审账本 `out-of-scope` 并在 `retro.md` 登记，不在本任务越界修改锁定文件。
- **降级分支**：无头自动化测试在无图形界面的 Linux/macOS 环境上通过 Node 22+ 确定性 DOM/Canvas 2D 宿主运行环境（以及本机/CI 可用无头浏览器探针，若系统已安装）完成全链路协议、布局、事件与 HTTP/SSE 热重编实测，不依赖人工点浏览器；核心不变量无降级分支。

任务特定说明：

- **执行目录与环境准入**：本任务工作目录固定为 `/Users/draco/Work/fluxionlab/basis/web-preview-vertical-spine`。主 agent 与各子角色每次执行 shell 命令时第一行必须先 `cd "/Users/draco/Work/fluxionlab/basis/web-preview-vertical-spine"` 并导出 `export PATH="$HOME/.moon/bin:$PATH"`（缺 `node` 时按 `scripts/ci.sh` 自动探测 `$HOME/.nvm/versions/node`）。本机运行 `scripts/ci.sh` / `scripts/test-ios.sh` / `scripts/test-ios-ui.sh` 会独占本机唯一已启动的 iOS Simulator，任何时刻必须串行运行，严禁并发启动多个模拟器测试进程。验收者做干净克隆核验时，在临时目录检出目标提交并传入 `DELTA_DIR`、`LAYOUT_DIR`、`LOCUS_DIR`、`HEADLESS_DIR` 指向只读上游后运行 `bash scripts/ensure-deps.sh`，核验完毕清理临时克隆。
- **隔离 worktree 与合入 `main` 规程**：本任务在隔离 worktree `/Users/draco/Work/fluxionlab/basis/web-preview-vertical-spine`（分支 `web-preview-vertical-spine`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin web-preview-vertical-spine`（因组织级 `macos-latest` 并发槽位有限，建议全部功能里程碑在本机 `bash scripts/ci.sh` 通过后再在最后里程碑一次性开启正式 PR 跑三平台全量检查，避免中间草稿推送重复占用 `macos-latest` 队列）。把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机 `bash scripts/ci.sh` 通过后先 `git push -u origin web-preview-vertical-spine`，创建或转正 PR（`gh pr create --base main --head web-preview-vertical-spine --fill` 或 `gh pr ready web-preview-vertical-spine`），轮询确认检查已注册（`until [ "$(gh pr checks web-preview-vertical-spine --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks`）后执行 `gh pr checks web-preview-vertical-spine --watch`（确认 `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04` Android API 35 模拟器作业全绿）后 `gh pr merge web-preview-vertical-spine --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/web-preview-vertical-spine && (git diff --cached --quiet || git commit -m "docs(web-preview-vertical-spine): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin web-preview-vertical-spine`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
- **队列接力条款**：本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/web-preview-vertical-spine/` 的终态记录提交落盘（执行 `git add -A docs/web-preview-vertical-spine && (git diff --cached --quiet || git commit -m "docs(web-preview-vertical-spine): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin web-preview-vertical-spine` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-web-preview/basis-web-preview.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 模型放置

| 角色 | 模型 | 强度 | 来源 | 理由 |
|---|---|---|---|---|
| 主 agent | Gemini Neon (High) | High | 用户指定 | 顶层会话 `--model gemini-4-neon-high`，负责立项与再设计、派发、工作者答疑及执行评审与验收结论 |
| 独立评审 | Gemini Neon (High) | High | 用户指定 | `invoke_subagent` 显式传 `Model: "Gemini Neon (High)"`，判定座位使用最强指定模型 |
| 工作者 | Gemini Helium (High) | High | 用户指定 | `invoke_subagent` 显式传 `Model: "Gemini Helium (High)"`；仅当验收者连续两圈在同一类问题上退回时升级为 `Model: "Gemini Neon (High)"` 并记入 `retro.md` |
| 验收者 | Gemini Neon (High) | High | 用户指定 | `invoke_subagent` 显式传 `Model: "Gemini Neon (High)"`，在干净克隆上独立复验并作对抗性审查 |

运行中改变某个角色的模型或强度是一项记录在运行记录中的决定（原因、改前改后），不是静默替换；配置的模型不可用（额度、故障）时，主 agent 记录替代模型并继续，不因此停摆。

---

## 角色

### 主 agent

你是主 agent。目的：写出独立评审能判断、工作者能执行的设计；按状态头派发子 agent；回答工作者的问题；执行独立评审与验收者的结论；把每一步的状态写进文件。你不写产品代码，不判定成果是否完成，不审查自己的设计（固定约束 2、3、6）。先读状态头判断进入方式。

**首次进入**（设计文档不存在）：

1. 调研任务要求、项目规则、相关源码和测试，核实 Task 的准入分类与价值判断在当前代码上成立。
2. 按「设计文档要求」写出七部分：属于立项期义务的风险本轮用最小实验退休，其余写明消除它的里程碑与分支；每份契约在一个真实切片上运行一次；第一个里程碑竖切；每个里程碑写出初始的步划分。
3. 用 runner 初始化状态头：`status: 立项中`、`design-round: 0/3`、`cycle: 0/C`、`milestones: 0/N`、`risks: <已退休>/<总数>`、`progress: <量名>(<方向>): <立项切片的初值>`、`reentries: 0`、`next-step: 待评审`。
4. 向 `retro.md` 写运行标题与生成印记，追加本轮记录。
5. 起独立评审（brief：本文件路径、角色「独立评审」、进入方式「首次立项的评审」），等待其结束，读账本与状态头，按「执行独立评审的结论」处理。

**再设计**（`status: 立项中` 且账本有 `open` 项，或独立评审结论为「再设计」）：

1. 先存快照：评审返回时 `snapshot design-d<d>`，再入时 `snapshot design-r<reentries>`；读账本中全部 `open` 项（再入时读复评结论）。
2. 对每项二选一并用 `ledger set` 记录：**修**，写明改动的 `D-n`、契约字段、`R-n` 或里程碑，一次改完同一根因的全部同类位置，新写的关键技术主张用最小实验证明，改动的契约在真实切片上重跑；**驳**，附源码、测试、项目规则或逻辑推演证据。分析解决不了的阻塞问题转为风险，记 `closed` 并写明 `R-n`。
3. 新决定只作为被采纳问题的修正引入；注意事项与范围外发现不写入设计。
4. 再入时按复评结论修正受证据影响的决定、风险、验收方法、计量、估算与后续里程碑，保留已完成工作、历史和仍成立的义务。
5. 追加本轮记录到 `retro.md`，起独立评审（进入方式「首次立项的评审」或「运行期复评」中与来源对应的一种），等待其结束，按「执行独立评审的结论」处理。

**执行独立评审的结论**（读状态头与账本最后一条结论）：

- `协议失败`、`停止尝试`、`不可实现`：按「运行记录」补充总结，向用户报告，结束。
- `需要修订`：进入「再设计」。
- `再设计`（运行期）：进入「再设计」。
- `通过` 或 `继续`：进入「派发一步」。

**派发一步**（`status: 实现中`，`next-step` 指向具体的步）：

1. 核对状态头与验收记录「下一步要达成的结果」一致；不一致时以状态头为准并记录。
2. 起工作者（brief：本文件路径、角色「工作者」、步编号；按「模型放置」指定模型与强度），记录派发时刻。工作者提问时按「对话边界」回答。
3. 工作者结束后，核对它留下了检查点提交与「工作者提案」；缺任一项时续用同一工作者补齐，不自己补。
4. 起验收者（brief：本文件路径、角色「验收者」、圈编号 `c+1`），等待其结束，读验收记录与状态头。
5. 按验收结论处理：
   - `不接受` 且同一步：续用同一工作者，追加要求（转述「下一步要达成的结果」与「未闭合缺陷」），回到第 3 步。续用两次后仍 `不接受`，或工作者会话已不可续用，起新工作者执行同一步。
   - `接受`：`next-step` 已由验收者写好，回到第 1 步，起新工作者。
   - `提请复评`：起独立评审（进入方式「运行期复评」），等待其结束，按「执行独立评审的结论」处理。
   - `已完成`、`停止尝试`：按「运行记录」补充总结，向用户报告，结束。
6. 每次派发前后各追加一条运行记录（派发对象、模型、用量、结论摘要）。

**主会话中断后的恢复**：新的主 agent 读本段、状态头、账本最后一条结论与 `retro.md` 最后一条；按状态头的 `status` 与 `next-step` 进入对应入口；上一条运行记录显示有子 agent 正在执行时，先确认它是否仍在运行（执行环境的会话列表或检查点提交时间），仍在运行则等待，否则按该角色的结束条件判断是续用还是新起。

### 工作者

你是工作者。目的：完成 `next-step` 指向的一步，交出一个验收者能判断的成果；你不判定自己的成果是否完成。读本文件共享规范、设计文档、验收记录「下一步要达成的结果」与「未闭合缺陷」。按以下流程执行：

1. 读状态头的 `next-step`，执行它，不自选工作：指向风险时产出是退休它的实验或切片及证据；指向里程碑的某一步时只推进该步，完成它所必需的测试、脚本、环境配置和缺陷修复都属于本步。
2. 先在真实切片上端到端跑通，再扩人口，优先复用项目测试体系。按「探索边界」确认本步范围。首次发现或接手缺陷，先复现，按「同类一次处理」和「复现与结构性修改」排查，再修复。
3. 遇到 Task、设计或项目规则没有回答的问题时，向主 agent 提问并等待回答；不自行猜测，不以此为由提前结束。等待期间继续本步中不依赖该回答的完成条件。
4. 运行受本步改动影响的验收命令与契约判定器，输出放进 `evidence/cycle-<c+1>/`；准备标 `待审` 时运行当前里程碑的全部验收命令与契约。
5. 发现决定被证伪、估算失准或进度量不能表示剩余工作时，记录证据并在提案中提出复评或换量，不自行改目标或计划（结构性修改要求的决定修订除外：改写前 `snapshot work-c<c>`，由验收者核对）。
6. 执行受本步修改影响的项目基础检查；以任务开始前的基线记录为准，不新增失败。
7. 交给验收前先自查（「交给验收前先自查」）。里程碑的验收命令与契约全部通过且自查通过时标 `待审`；否则保持 `开放` 并记录具体阻塞。不标 `已完成`。
8. 按项目规则提交检查点（每步至少一次，长步按阶段多次），写明提交标识。
9. 在验收记录末尾写「工作者提案」段：本步做了什么、实际投入、对照预期的完成情况、进度量的本步值及来源、下一步提案及理由、复评或换量提案、向主 agent 提过的问题及得到的回答。涉及修复时引用同类范围、排除依据和先红后绿的证据。
10. 确认「资源等待不结束轮次」允许结束后，追加本轮记录到 `retro.md`，结束并返回「工作者提案」的位置。无论你认为完成与否，都交给验收者判定。被主 agent 续用时，从追加的要求继续，不重做已接受的部分。

### 验收者

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。在最后一个代码提交的干净克隆（或项目画像规定的等价环境）上核验。按以下顺序执行：

1. 先核对上一圈写下的预期（验收记录「下一步要达成的结果」），以及工作者与此前独立评审在运行记录中写明的偏离与方法实验：逐条判命中、未命中或无法判断，写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评。然后按「验收的范围」复验：受本圈改动影响的验收命令与判定器、可能受影响的已完成里程碑、风险抽查；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。
2. 按「探索边界」对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。以具体输入发现漏检时先交给对应的判定器运行：报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录供下次独立评审参考，不据此退回或单独发起复评（见「探索边界」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 按「同类一次处理」独立核对范围、预期和反例。对每个实现缺陷按「复现与结构性修改」判断根因和复发，结论与复发时的漏检原因写入卡片。结构性原因写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/web-preview-vertical-spine/web-preview-vertical-spine-acceptance.md`，保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据）、**根因与范围**（逃逸证明、逃逸类别、同类普查、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
9. `cycle advance`，`state set next-step` 为接受的下一步；需复评时写「复评：<原因与证据>；恢复点：<当前里程碑与状态>」。追加本轮记录到 `retro.md`。
10. 确认「资源等待不结束轮次」允许结束后，写下本圈结论并结束，结论取其一：
   - `停止尝试`：用户明确的硬预算已耗尽且任务未完成；`state set status 停止尝试`，记录约束来源、已用量、成果与剩余工作。
   - `已完成`：全部里程碑 `已完成` 且全部风险 `已退休`，且最终核验（全部里程碑命令、契约、核心目标与经合法取舍的编号要求、项目基础检查）全部通过；`state set status 已完成`。核验失败则记录真实失败，把它作为最后一个里程碑的完成条件（该里程碑恢复为 `开放`），改写 `next-step`，结论改为 `不接受`。
   - `提请复评`：本轮决定需要复评（主动提出或接受工作者提案），或认为有证据支持核心目标不可达；不自行判不可实现。
   - `不接受`：本步未达成「下一步要达成的结果」或有阻塞的实现缺陷；`next-step` 仍指向本步。
   - `接受`：其它情况；`next-step` 指向下一步。

### 独立评审

你是独立评审者，独立指不是作者并亲自核验证据，不指不了解历史。目的：首次立项时判断设计是否可以开始实现；运行期判断推进方式是否仍有效、怎样继续最有价值，包括主 agent 提出的改变冻结项或停止的请求；你不替主 agent 设计实现，不读主 agent 的推理，只读文件。读任务正文、设计、账本、验收记录和运行记录中的相关证据，按 brief 的进入方式执行。

**首次立项的评审**（`status: 立项中`）：

1. `d > 0` 时先 `diff design-d<d>`，逐项核验上一轮 `open` 项的修、驳或转换；不成立的改回 `open` 并写明理由。未改动且已有结论的决定只凭新证据重开。
2. 按「评审条件」核验决定、风险、实验、契约的切片运行、单位成本、估算与步划分，涉及可验证事实时亲自读代码或运行测试与实验。
3. 新问题用 `ledger add` 记入账本：阻塞问题写攻击对象与后果，缺一项记 `note`，范围外发现记 `out-of-scope`；同一根因只记一项并列明同类检查范围。
4. 追加结论到账本：四个条件全部成立即 `通过`，否则 `需要修订`；目标不可达或当前尝试无下一步的，按概念 7 给出证据记 `不可实现` 或 `停止尝试`。不以注意事项数量阻塞通过，不修改作者的技术方案。
5. 按结论更新状态头：`通过` 时 `state set status 实现中`，`state set next-step` 为 M-01 的第一步，并在验收记录「下一步要达成的结果」写明它的预期与预计投入；`需要修订` 且 `d < 3` 时 `d` 加一；`需要修订` 且 `d = 3` 时 `state set status 协议失败`，记录仍开放的问题与任务定义需要澄清之处；`不可实现` 或 `停止尝试` 时写入对应状态。追加本轮记录到 `retro.md`，结束。

**运行期复评**（`status: 实现中`；由验收者提请，或主 agent 因「何时复评」所列情形请求）：

1. 按「复评与停止」对整个任务的推进方式作独立判断，先核对上一圈的预期、历次核对结果，以及工作者、验收者与主 agent 在运行记录中写明的偏离与回答工作者问题时作出的决定（不满足目的的按未完成处理或改判）。在再设计之后进入时，先 `diff design-r<reentries>` 了解主 agent 的修正并核验其实验，未成立的结论不视为已解决；差异只用于定位证据，不限定复评范围。主 agent 请求改变冻结项时，按同一标准判断该改变是否有证据支持。
2. 将结论与证据追加到账本；修正计划、估算或进度量时先 `snapshot review-c<c>`，改写设计中对应段落，更新状态头。改变完成条件时同步修订设计、验收口径及下一步，撤销或替换的条件保留历史与理由。
3. 确认「资源等待不结束轮次」允许结束后 `cycle advance`，向 `retro.md` 追加复评结论。选择继续时，按实测修正 `C`。结论取其一并写入账本与状态头：
   - `不可实现`：`state set status 不可实现`，写明目标、约束与证据。
   - `停止尝试`：`state set status 停止尝试`，保存成果、剩余工作与恢复条件。
   - `再设计`：`reentries` 加一，`next-step` 写「再入：<要修正的问题与证据>；恢复点：<里程碑与状态>」。
   - `继续`：`state set next-step` 为具体下一步，在验收记录「下一步要达成的结果」写明它的预期与预计投入。
