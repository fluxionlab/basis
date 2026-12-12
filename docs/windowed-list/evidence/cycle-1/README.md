# M-01 S1 复验入口

在仓根把 `$HOME/.moon/bin` 加到 PATH。执行 `bash scripts/update-mbti.sh`，核对生成接口后执行 `bash scripts/ci.sh`。完整门禁从 `moon test --outline` 核对实跑用例，经 `scripts/test-moon.sh` 和 `scripts/test-native-hosts.sh` 分别把三后端内存与真实归档输出交给 `python3 scripts/check-editor-coverage.py <日志>`。单独复验时须传入一份完整日志，例如 `_build/hosts/editor/roundtrip.txt`。首次运行的外层 zsh 记录命令误用只读变量，见 wrapper.txt。为获得可直接核对的门禁退出码，改用 Bash 重跑。本目录的 memory.txt 和 c11.txt 是本轮日志中 W1 全部逐帧行和退出行，ci.txt 摘录判定与负例，environment.txt 记录平台和上游版本。

- 共用输入位于 `src/app/editor_wbtest.mbt` 的 `window_sizes` 和 `w1`。原生回放从 `scripts/editor-journey.py` 生成同一输入。每侧每规模 8 帧，包括首挂、空闲、5 次位置报告及首次离场后另投 key 1 原 tag 的「旧」。action 取半点，-1 空 tick，-2 迟到输入。offset 和 content 同为半点，rows 按 key、tag、内容 y、高、宽、屏幕 y 记录，后四项以半点为单位。横坐标单独断言为 0。
- work 依次是当帧提交次数，累计测量、应用框、写值、分配、复用，当帧复用，活跃控件峰值。stats 从 `basis.h`、`editor.h` 定义的 0 至 EDITOR_FIRST 依次取数，34–40 是累计索引行、查找探测、窗口投影，行和节点峰值，当前空隔数及实际首见 key。无输入仲裁。各宿主在调用点和映射实际变更处测量。大表只在装入时建索引。纯滚动先二分查找再访问窗口，源码在 `src/app/editor_window.mbt`。W1 全程不触发源补丁。
- `editor_fixture_action(app, 90)` 在内存和 C11 每帧读回实际树、存活节点、提交框、确认映射和编辑值，每个 N=32 样本额外用独立 Runtime、全量 layout 冷求解，比较每个已物化行及根的 rect 与 content_size，销毁冷树。两侧各自核对物理控件、业务身份和迟到输入。Python 参考按全部行的半开区间扫描、独立累计边缘，核对物化差集、首见 key、行内偏移、资源、工作量和退出。固定 W1 无焦点保留。测试用全量树不参与生产和生产计数。
- 越界复现见 resize-red.txt 和 resize-green.txt。命令为 `moon test src/app --target native --filter '*window bounds*'`。首挂、滚到尾部 1424、视口高度从 120 改为 200，偏移须为 1344。旧逻辑只在首挂发偏移，内部已夹紧但宿主仍停在 1424。现在首挂或实际报告与夹紧结果不符时，同批末项携带位置与事件序号，普通滚动不写回。附加检查覆盖过大偏移、后续空闲、错误代数和序号、无窗口与未提交、非法参数和超过物化上限。C11 的 `window_bounds` 也经过真实归档。
- 本机不含 Linux 或 Android SDK、NDK、Gradle、系统 JDK 和模拟器。本次真实 iOS 测试覆盖既有 E 系列和按钮，W1 的 UIKit 验证留给 S2。Q-10 的补跑入口是 Linux 上的 `bash scripts/ci.sh` 和 Android API 35 环境内的 `BASIS_ANDROID=required bash scripts/ci.sh`，工具版本与参数见 `.github/workflows/ci.yml`。真机与 Android W1 本步未测。
