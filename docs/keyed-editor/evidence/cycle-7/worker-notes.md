# c7 · UIKit 编辑与卸载复核

## 复现

本步用 macOS 27.2.1、Xcode 27.2、arm64 iPhone 18 Pro 模拟器 iOS 27.2 Release。依赖与版本见 environment.txt。仓库根执行 `bash scripts/update-mbti.sh`，核对接口见 worker-interface.txt。再执行 `bash scripts/ci.sh`，见 worker-ci.txt。仅跑 UIKit 回放可在同一工作区执行以下命令。

```sh
bash scripts/build-button-root.sh editor replay
bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3 > _build/hosts/editor/ios.txt
python3 scripts/check-editor-platform.py _build/hosts/editor/roundtrip.txt _build/hosts/editor/ios.txt
python3 docs/keyed-editor/evidence/cycle-7/qualify.py
```

第三条使用本次 G 生成且已经 check-editor-coverage.py 检验的 C11 记录。第四条复核同目录 worker-ci.txt。第一条使用实际应用入口和测试专用业务操作导出，常规 `bash scripts/build-button-root.sh editor` 不含该导出。设备产物仅交叉构建和链接。iOS 实际输入使用 UITextInput API 可重复注入。真机键盘、候选栏、第三方输入法和性能未实测。交 Q-10 在 iPhone 上使用系统简体拼音，按 E1 两时序在标记 ni 中重排和拒帧后选“你”，对比同一控件、焦点、组合和最终选区，另实测取消与候选切换。Android 开发环境缺项见 environment.txt，步 5 另交 Android 工程和实测口径。Linux 作业待对应环境执行。

## K1 / K2

- 首切片见 slice.txt，已在原应用的 scene 和就绪窗口内通过 E1 组合、拒绝、重排和提交。完整回放使用原 MoonBit 表经 editor-journey.py 生成的输入，在同一控制器和共享 C11 事务下挂载。action 18、64–66 为捕获后延迟的快照，其他原生输入读 UITextField，业务操作走 fixture。重排只交换同父级下的视图。每步在测试内查窗口、类、指针、代理、内部控件顺序及 320 × 120 逻辑视口中每行 48 的框、内容尺寸、宿主代数、标签、业务键、作用域及布局节点两部分 ID。屏幕按实际比例取整，本例边缘全为整数。交接新宿主允许更换平台对象，原身份六项继续做同值检查。
- 由编译产物 nm 方法、xcresult 测试发现与实跑、应用镜像内注册的 UITextInput 类及实际根视图子控件互查。E1 18 点、E2 19 点、E3 45 点及 10 次关闭、1 次首挂重复拒绝共 93 条。qualify.py 核对三后端内存记录与 C11 原文，再对 UIKit 逐条删行、互换相邻行、篡改关键状态和计数。范围限冻结轨迹与测试中列出的额外边界。资格化输出见 qualify.txt。
- stats 及 work 定义沿用 C11 和独立参考 check-editor-coverage.py。work 首项为当帧实际批次入口次数，含被拒尝试。E3 末两项是已安装行的文本和逻辑选区各自变化数，setters 另计显式赋值选区次数。UIKit 改字后光标有时已经在目标处，E3 路 2、3 最后一次业务回写各变动选区一次，均无需显式 setter。layouts 是控件 layoutSubviews 实际调用，measures 是 intrinsicContentSize 及 sizeThatFits: 入口之和，均按宿主累计。当前固定尺寸不用控件测量及同步段落测量，不推断 UIKit 内部私有排版。decisions 为本地输入长度同步校验次数，无触摸仲裁。snapshots 为原生控件发出的去重快照数，同一帧内多次文本、选区及组合通知在提交前合取最终状态，提交中发生的新输入在写前复查，按共享事件队列交下帧。原生提交“你”、取消为空串、unmarkText 保留 ni 均从版本 2 升至 3。E3 路 0 第 4 步只改选区，第二次同值无提交，随后写入新文本，原生快照数仍为 3。
- Clear 后实际控件、焦点、代理与目标解除。关闭时检查断开 CADisplayLink、列、所有回调、挂载与移除数、平台持有和 basis_close 清洁返回。testPendingAndInFlight 在提交中输入并验证下帧排空，还在待调度插入时直接关闭。testRelease 三轮建立焦点、标记输入后直接关闭，不靠后续帧释放。弱引用表追踪三个控制器、三个列及九个系统输入框。最初将弱表自身作为 XCTest 谓词的被观察对象时超时，见 release-red.json。单独将被观察对象从窗口改回弱表可重现，见 release-isolated-red.json。现以窗口作为被观察对象，在内层自动释放池中读取弱表，仍要求全部弱引用消失。见 release-green.json 与 G。
- 补充边界从 editor.h 的 EDITOR_UNITS 派生。只有代理方法校验时，满 256 单元控件直接 insertText: 表情后下一次 flush 失败，见 input-limit-red.json 与 input-limit.txt。该输入绕过代理，首测的 E1/E2/E3 合法长度没有暴露。依本机 SDK UITextInput.h 的 UIKeyInput 插入、必需替换、标记以及 UITextField 代理共用长度校验。删除和解除标记不增加长度。业务回写经 editor_valid，另有 C11 负例。testInputLimit 验证普通、选区和组合三种替换范围，越界无改动，等长代理对合法，见 input-limit-green.json 和 G。未将可选富文本扩展或其他键盘能力纳入本次声明。
