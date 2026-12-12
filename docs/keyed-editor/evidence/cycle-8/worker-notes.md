# c8 · KE-C7-01 首帧输入交接

## 复现与修正

首测以 097eba2 的代码为基准（当时工作树 HEAD 在派发后仅含流程文件差异），在本仓 `_build/editor-c8` 隔离克隆合并 c7 验收者的 accept-extra.m 和 accept-variants.m 两个片段，沿用测试工程和实际 editor 入口。按下列顺序可在新目录重放同一判定。脚本复跑固定检出该代码提交，默认目录 `_build/editor-c8-recheck`，再次运行可设不同的 PROBE_ID。

```sh
bash docs/keyed-editor/evidence/cycle-8/probe.sh red
bash docs/keyed-editor/evidence/cycle-8/probe.sh green
```

第一条退出 65。probe-red.json 的最小交接显示 system=-1、business=0、write pending=1。path 0、1、2 的实际组合范围为 (-1,-1)，业务为 (0,2)。第二条只替换三个生产文件 Editor.h、Editor.m、Counter.m，退出 0。probe-green.json 和 probe-green.txt 显示原样用例及对照 9/9。固定的业务回放没有更换。

- 检索既有跨边界丢字段记录，FR-03 对应标题框宽度，本例涉及活动标记、焦点、版本及 UTF-16 选区。业务层 App::reconnect 保留行状态和有序输入，清空上一宿主待写和展示基准。Memory::apply_editors 在新实例上安装完整值。共享 editor_decode 值包括标记两端。UIKit 唯一安装入口此前只设置文本和选区，却缓存了含标记的业务值。普通新行的标记为空，存续控件增量回写受 editor_value_applies 拦截，只有新宿主首帧恢复活动编辑穿过该缺口。
- 新建输入框先恢复已提交部分，在原文标记起点调用系统 setMarkedText:selectedRange: 插入组合，选区由文档绝对偏移换算为组合内偏移。首帧全部安装后回读系统焦点、文字、标记与选区。未能落实的首次挂接丢弃尚未确认的列并重试。既有视图的增量路径不进入该分支。恢复自身不回声，版本随实际原生变化推进。仅检查可重复注入的系统编辑状态，没有实测候选词。
- 新增退出扩展时 testRelease 曾把聚焦和标记合成单次刷新，得到版本 1，与操作 74 需要版本 2 的前提不符，见 test-setup.json。交接样本先单独刷新焦点，再带着待刷新的组合交接。原先直接退出的同帧样本保留。设备链接和常规模拟器运行统一由 test-ios.sh 重新构建，直接复用其他根的旧归档会缺少测试导出，未据此判定验收结果。

## 交接矩阵和计数

`src/app/editor_wbtest.mbt` 的 handover 是内存和 UIKit 的共同输入表。七条都从聚焦空 B、标记 ni 开始。0 暂存后交接，1 暂存再重排拒绝，2 组合未刷新，3–5 分别在交接前解除标记、取消和提交“你”，6 是最小轨迹。前 3 条和第 6 条恢复 v2 的 [0,2)，选区 [2,2)。其余恢复 v3 无组合。已交接的旧宿主不能发事件，旧暂存无效。未结束的向新宿主写“拟”继续暂存，按提交、取消、保留原文的路径结束后不覆盖 v3。随后写旧版“迟”失败，当前版“好”生效，光标 1，只有首挂和写入两次提交。各次都以字段断言比较系统控件、业务快照及共同期望，另比较输出并校验退出。

额外覆盖表情前缀、正文后缀和内部非空选区，交接前后标记 [2,5)、选区 [3,4)，提交后为“😀您中”。新窗口挂接前试提交，首帧未确认且整列撤回，挂接后重试恢复标记。弱表还覆盖交接后、交接后再暂存的无下一帧退出。

`bash scripts/update-mbti.sh` 和环境见 worker-environment.txt，无接口变化。G 使用 `bash scripts/ci.sh`，见 worker-ci.txt。对该输出执行 `python3 docs/keyed-editor/evidence/cycle-8/qualify.py`，见 qualify.txt。三后端分别与 UIKit 七条一致，七处删行、35 处状态错误及未知行均被拒绝。Android 缺 SDK、NDK、JDK、Gradle 与 adb，当前仅验 Clang/JNI 和 ABI。步 5 继续 Android 与跨端对照，Linux、真机及真实输入法候选按 c7 口径交 Q-10。
