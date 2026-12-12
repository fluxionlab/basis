# keyed-editor 验收记录

## 未闭合缺陷

第 1 圈接受，M-01 三组命中，R-02 已退休。当前无缺陷卡。M-02 的 E2、E4、E3 尚无完整运行，初值 0。原生系统控件和真输入法未在本圈验证。

## 根因与范围

1. 显式父级与按 key 重排命中。干净检出 efc0f88，核对 src/app/editor.mbt 的 mount_row 和 consume，首挂时先取子作用域，Reorder 只移动存续行。内存实测物理身份和同批双向移动，归档检查控件地址、作用域和布局节点代数。三行保持一次列表订阅、三次挂载，根内容 320 × 144。见 evidence/cycle-1/accept-ci.txt。
2. 拒帧两时序与退出命中。组合中拒帧后业务 BAC、展示 ABC、基准 1，重试确认后 BAC、基准 2，两个框变化，未写 Value。提交“你”后版本 3、光标 1、无组合，三种退出均排空。另把提交放在拒绝和重试的提交回调内各一次，均无重入、无回声且排空，见 accept-interleave.c 与 accept-interleave.txt。
3. 首步判定和分层计数命中。三后端与真实归档各 18 个轨迹点及 3 次退出逐行一致，事件 2、命令 3、Reorder 1，失败和未知均零。核对上游 tree/solver.mbt 的 visited_nodes 只在缓存未命中后增长。G 拒绝六个编辑负例，另改基准、版本、写次数和释放记录均被拒，见 accept-compare.txt。其余四种补丁归 M-02，平台控件归 M-03。未发现需复评的偏离。

## 下一步要达成的结果

M-02 步 2，执行设计 E2/E4，预计工作 15–35 分钟、验收 4–8 分钟。该里程碑按 E2、E4、E3 三组计，本步预期前两组成立。

1. E2 从已重排且 B 组合中开始，逐步核对同 key 与换 key、插删、替换、混批、条件开关、拒重复与合法恢复、清空后重插。按整批业务 key 保留实例和实际宿主映射，核对文本、焦点、选区、组合、行框与内容尺寸。首挂或批末重复均无部分结果，旧行回调不能改变新行。
2. E4 的两轮提前摘除、销毁中的父级、flush 前卸载和拒帧后直接退出均按设计核对。无失效父级上的新分配，父级销毁前持有和登记回到基线，退出后逐层排空。
3. 内存与 C11 归档按同输入独立核对 E2/E4，K2 五类实际补丁及本步可达协议、身份、订阅、分层工作与释放计数有正反证据，无未知、失败或 E1 退化。E3 版本与回写全量留步 3。

## 门禁

当前未覆盖 E2 和 E4 全部路径，四种非 Reorder 补丁仍待交付。代码修改后 bash scripts/update-mbti.sh 并核对生成接口，完成应通过 bash scripts/ci.sh 及本步 K1/K2，保留现有三根、适用平台及负例。独立验收沿用设计第 5 节的干净克隆。

本圈环境见 evidence/cycle-1/accept-env.txt。bash scripts/ensure-deps.sh、bash scripts/update-mbti.sh、git diff --exit-code、预启动模拟器后 bash scripts/ci.sh 均退出 0，三后端各 32/32，三归档各 8 导出和 5 回调，既有 iOS 两根各 9/9。Android 仅 Clang/JNI 与 ABI，缺 SDK、NDK、Gradle、JDK、adb，设备与 Linux 追验按 worker-notes.md 交 Q-10。

## 工作者提案

M-01 步 1 检查点 efc0f88，18:44:43–18:56 约 12 分钟。证据均在 evidence/cycle-1/，入口 worker-notes.md。三组提案值 3，来自 worker-ci.txt 的 E1、E1Close、K1/K2、Rejected editor 与 worker-compare.txt。请独立复验。

1. 通过现有 mount 与 release 入口替换 editor 业务根。整批 Reorder 以 key 复用显式子作用域、节点与实例，内存检查对象相同，C11 从业务 stat 读取 key、实例、作用域和布局代数并比对真实分配的控件地址。另测同批两次反向移动，零额外求解和写入。
2. E1 含重试前后两种提交与拒后直接退出。重排尝试和重试都仅有顺序与两条变化框，无值写回。重试后共六个已应用框、三次初始赋值，空闲无增量。三后端与真实归档均逐点观测并核对焦点、选区、组合、业务及展示，退出检查资源归零。按既定边界，当前不是系统控件实测。
3. bash scripts/update-mbti.sh 与 bash scripts/ci.sh 退出 0。三后端各 32 项，三份归档分别核对 ABI，既有双根各 9 项 XCTest。E1 每次 18 条轨迹、3 条退出、2 种事件、3 种命令、1 种补丁均无失败或未知，6 个新负例均按预期退出 1。适用范围与未跑项见 worker-notes.md。

建议按设计转 M-02 步 2 验 E2/E4。当前只实现 Reorder，Splice、SetAt、ReplaceAll、Clear 仍待实现，其他类型回调现在使 flush 返回 false。小列表协议容量取 64 行、每行 256 UTF-16 单元。后续还需验程序回写与两端实际控件，Android 本机只完成 Clang/JNI 编译和 ABI。无复评、换量或向主 agent 的问题。
