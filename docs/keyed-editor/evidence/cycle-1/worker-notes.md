# M-01 步 1 验证索引

- 环境见 env.txt。当前分支 codex/basis-integration，起点 ef3d618。执行 bash scripts/update-mbti.sh 后只出现 src/app/pkg.generated.mbti 的同构接口差异，见 interfaces.txt。挂载、提交、确认和 C 导出入口沿用既有接口。
- worker-ci.txt 为 bash scripts/ci.sh 完整输出。检索 E1 path、E1Close、K1 E1、K2 Editor、K2 ListPatch、K2 edit teardown、Rejected editor。scripts/check-editor-coverage.py 读取 Moon 编译器、Clang AST 和上游 patch/pkg.generated.mbti，按冻结 E1 独立核对每条输出。scripts/editor-journey.py 生成 C11 使用的动作表。首次开发用 moon test 的文件过滤未命中测试，改用 --filter '*E1*' 并核对执行记录。开发中首跑原生 runner 时检查脚本尚未落盘，补齐后走 G 验证。
- worker-compare.txt 逐行对照三后端各自 18 条动作和 3 条退出记录与真实 release 归档，另测 5 次 C11 进程全程，含启动和负例解码。原生执行与计数断言见 platforms/shared/editor_roundtrip.c，内存断言见 src/app/editor_wbtest.mbt。路径 0 先恢复再提交，1 在恢复前提交，2 在首次拒帧后直接销毁。
- keys、shown 是业务顺序和确认后的宿主顺序。65、66、67 表示 A、B、C。edit 先列原生版本、选区起止、组合起止（空为两个 -1）、焦点，再按 UTF-16 代码单元列出原生文本。逐点断言业务值与控件一致、控件对象地址稳定、行作用域及布局节点代数有效、行框宽 320 高 48、根 320 × 120、内容 320 × 144。
- work 前三项是当帧的提交调用、Box、Value 指令次数，含被拒尝试。后三项是累计测量回调、实际应用的框、实际应用的值。stats 依次对应 platforms/shared/basis.h 的 BASIS_BUILDS 至 BASIS_QUEUED、editor.h 的 EDITOR_MOUNTS 至 EDITOR_RETRY。对整批回调、Reorder 成员、订阅、读取、缓存命中与访问、命令及字节、活跃和待处理资源分别断言。两个事件都是排队输入，协议没有同步仲裁入口，故同步仲裁调用为零。没有平台控件时的测量和应用只说明内存与 C11 回放行为。
- 协议第 2 版先支持 64 行、每行 256 个 UTF-16 代码单元的有界小列表。首切片以 Reorder 和原生 Snapshot 为范围，其他补丁、程序写入及交错由 M-02 扩展。M-03 再接系统输入框，在 iOS 与 Android 工程验证控件对象、真实焦点、平台排版及回声。当前 iOS 测试为既有两个根。没有进行真输入法候选测试。Android 无 SDK、NDK、JDK、Gradle、adb，当前本机只跑 Clang/JNI 编译和符号，Q-10 用 BASIS_ANDROID=required bash scripts/ci.sh 在配齐环境和模拟器或设备后追验 .so、宿主单测及实际 Views。Linux 真实归档执行待对应 CI。
