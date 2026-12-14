# M-02 步 3 复验索引

在本仓工作区或按设计建立的干净克隆执行。环境见 tools.txt。代码 d5e3ccf，基线 6a6fa61。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- 'src/**/*.mbti'
bash scripts/ci.sh
```

- interfaces.txt 为更新后核对的唯一接口差异。原生内部表新增 basis_copied，统计当前实例在切换已确认映射前排队的前缀长度。C11 和 JNI 的函数表与声明由 G 编译核对。
- red.txt 的旧归档探针复用 roundtrip.c 的 start/finish，将原入口改名并补 return 0。在同一宿主依次发送 kind 5..11。旧版全部返回 0，新版同一探针七次均入队。直接隐藏布局节点的回归先用文件参数误选零项，改用 `moon test --target native ./src/app --filter '*layout hide*'` 后命中第 9 行。两个最小轨迹均在 green.txt 复验。
- deferred-red.txt 先确认换绑，再把原代数的回调伪装成提交中已复制的输入。hidden-red.txt 在隐藏且共享时换池再显示，首次显示标题不得丢失。定向命令分别使用上条的 `--filter '*late slot*'`、`--filter '*same-frame return*'`。green.txt 末尾三次单项依次为直接隐藏、冒称复制、隐藏换池。ci.txt 中有最终全部名称、计数和退出码。
- probes.txt 在仓内 _build/c3/verify 副本单次替换所列语句，运行对应 MoonBit 测试或用严格 C11 选项重链 counter 归档。六个 MoonBit 变异、七个 C11 变异均在目标断言失败，逐个还原。夹具首次对格式化前字符串做替换和再次复制已存在的 README 链接失败，按格式化后条件和隔离副本重跑，两次夹具故障未计入命中。
- K1、K2 运行输出在 ci.txt。脚本从 src/app/journey_wbtest.mbt 生成双根 C 行，内存和 C11 均核对 S4 的 9 行、S5 的 7 行以及 S1–S3。S4 以物理控件、布局节点、槽代和显示顺序区分身份。S5 让按钮标题和标签共用段落，两次独立绘制引用跨换文存续到根关闭后。实测分配三份、树五次采纳与退役、末次归还时物理释放总数到三。另在旧池挂起绘制后换到同号新池。真实平台的控件重放仍属 M-03。
- 两份 iOS 原回归、Clang JNI 编译及符号验证见 ci.txt。本机未运行 Android SDK/NDK 构建与设备测试、Linux、远端 CI、真机。Q-10 在 Linux 运行 `bash scripts/ci.sh` 核验两份 release 归档、C11 和 JNI，在 macOS 运行 `BASIS_IOS=required bash scripts/ci.sh` 核验设备链接和模拟器 XCTest，在专用 Android 作业运行 `BASIS_ANDROID=required bash scripts/ci.sh` 核验 .so、单测和设备 Views。真机按指南 §7.2 追验。
