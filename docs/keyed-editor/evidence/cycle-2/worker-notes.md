# M-02 步 2 的复验入口

工作基线 eeaeac1。env.txt 记录工具、三项上游和已启动的模拟器。接口生成见 interfaces.txt，同构接口只增加 App::editor_branch。G 的原始输出在 worker-ci.txt。按 E2 path、E4 path、E2Duplicate、E4Close、K2 ListPatch、Rejected editor 定位。

## 同一份业务输入

- src/app/editor_wbtest.mbt 的 e2、e4 动作表由 scripts/editor-journey.py 生成 C 数组。src/app/editor_fixture_wbtest.mbt 对真实 RxList 写入，Z（90）表示列表后面的可选编辑子树，和列表行共用挂载路径与专用父作用域。初始 ABB、A、空列表均走 mount。E1 路径 2 也执行 E4 要求的拒后直接销毁。
- bash scripts/build-button-root.sh editor replay 在临时工作树把相同业务写入函数编入最终入口，测试用 basis_editor_fixture 仅选择下一次挂载的初值或在两次 tick 之间写入业务源。它不创建宿主控件，不生成帧或向协调器注入假补丁。回放库检查 9 项导出和 5 个回调，含额外的纯标量测试导出，真实解码、提交、拒绝与应用路径不变。另在隔离目录构建常规 editor，product-abi.txt 为声明和符号核对，8 项导出和 5 个回调，不含测试入口。常规库此次单独核对符号，实际回放用前者。
- E2 的 0–4 点重放组合拒帧至确认。后续顺序遵循设计。第 13 点混批为 Splice、SetAt、Reorder。第 14 点同批两次 SetAt 后拒绝，不写控件。第 15 点合法恢复。最后一次旧 tag 回调在事件入口拒绝，新的空 B 不聚焦。列表生产方保留自己的原始数据，协调器只将合法批末的结果投影到活动行。另测拒重复后仅用 SetAt 纠正、批中暂时重复、拒删除后回调和相同 key 新挂载。
- E4 路径 1、2 各一次从 A 开始，依次插 B、开关 Z、取掉 A 与 B。路径 3 在首帧后排入 B，断言 pending 为 1，直接关闭，App::dispose 要求无新增作用域且回调和调度队列清空。路径 4 先观测空列表，父级清理回调分别尝试投影 A 和 Z，要求两次均拒绝且没有新增作用域、信号、效果、依赖边或布局节点。额外内存用例在同一活父级中连续两轮与未挂载行基线逐项对比。
- worker-compare.txt 取 G 的三后端与 C11 按轨迹逐条比较。E1 共 21 条，E2 共 21 条，E4 共 18 条，含退出及首挂拒绝。另单独运行真实归档五次记录进程耗时，只表示本机 C11 回放成本。独立预期由 scripts/check-editor-coverage.py 从固定业务结果推导，编译器、Clang 和 delta/patch/pkg.generated.mbti 给出协议和 ListPatch 人口。
- keys 为业务顺序。shown 每项按键、实例 tag、UTF-16 代码单元、版本、选区起止、组合起止、焦点记录。逐步核对行身份、作用域与布局节点、宿主对象地址、业务与宿主值及框。content 为根内容尺寸。work 是帧内提交次数、累计同步测量、已应用框和值。stats 按 basis.h 和 editor.h 的顺序记录，0–23 沿用 E1，24–32 补充四种补丁的实际成员数、拒批数、作用域清理回调次数、专用父级是否存活且为空、业务框数与已确认框数。E1 的活跃作用域增加一个专用父级。E4 的空列表基线为 7 个活跃作用域，含根与专用父级，父级为空。这里没有同步仲裁入口。平台控件内部测量和排版留至 M-03。

## 先红后绿与检查边界

- red.txt 与 green.txt 在相同测试下先后运行，首个同 key SetAt 在原先只支持 Reorder 的分支返回 false。普查五种补丁及所有条件挂载路径后，共用一次按批末键认领和显式子作用域分配。没有修改上游，未把窗口化、真输入法或 E3 的程序回写提前计入本步。
- 从仓库根以 PATH 含 ~/.moon/bin、TMPDIR 指向仓内 _build/tmp 运行 bash docs/keyed-editor/evidence/cycle-2/worker-mutants.sh，结果见 worker-mutants.txt。错父级、漏释放在 MoonBit 断言失败，漏刷新或漏 SetAt 计数时测试流程可走完而独立期望拒绝。恢复后重跑通过。worker-mutant-setup.txt 留存首轮探针，第三个改动没有形成有效的错误输出，且临时目录未复制平台头文件，故该次结果不计，后续补齐夹具并用实际漏刷新和漏计数替换。开发中一次将 MoonBit 输出送入 head 触发管道提前关闭，后续用完整文件重跑。G 另含新增的六个错记录负例。
- 本步只对内存与真实 C11 归档声明结果。既有 iOS 双根仍运行设备链接及模拟器 XCTest。Android 缺 SDK、NDK、JDK、Gradle、adb，现有 Clang/JNI 编译及 ABI 检查照跑。E3 待步 3，原生编辑控件与对照待步 4、5。Linux 真实运行、Android 设备与真输入法按环境分级交 Q-10，命令与预期沿用设计第 5 节和第一圈验证索引。
