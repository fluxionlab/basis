# M-02 步 3 自查

## 入口与顺序

- 业务按 key 调用 App::editor_snapshot 取得宿主代数、行实例 tag 和 Editing。App::write_editor 只接受对应版本的合法文本与 UTF-16 选区。对同帧多次合法请求采用最后一次，显式请求优先于当帧同一行列表刷新，原生新快照优先于两者。写入仍经 EditorRow::resolve、订阅、Value 帧及确认。没有另设原生入口。版本号归原生，程序写不增加它。
- 更新到达和写控件之间的交错分两处验证。resolve 对存续实例的供值版本和当前原生版本做比较，拒绝重复或倒序快照。主动回写、SetAt、Splice、ReplaceAll、条件分支、Clear 同批重插都走这一处。Reorder 只换位置，真正删除项不继续解析，后续重建使用新 tag。提交期间进入的更高版本回调另由 Memory::apply_editors 和 editor_value_applies 写前核对，通过队列在下一帧处理。editor_input_wbtest 覆盖拒帧后的新编辑、提交内回调、清空、同 key 重建、换宿主后迟交和销毁。历史同类 KE-C2-01 与 KE-C3-01 保留原验证。
- 快照包括选区、组合、焦点。原生组合结束须发送新版本，重复版本按旧回调处理。E3 的 1、2、3 路各自从版本 2 的 ni 暂存“拟”，提交“你”、取消到空串、保留 ni 结束均产生版本 3。只有按新序号写入的“好”、“正”、“准”分别一次生效。第 5 路直接从暂存退出，无下一帧。第 0 路的代理对用两单位，先只改选区，再原样提交，最后只换文本。首挂后文字、选区累计变化依次为 (0,1)、(0,1)、(1,1)，原生输入数停在 3。第 4 路覆盖重复、倒序和旧宿主。编辑原生事件为可重复注入，计数依据宿主调用、内存写入及 C11 实际控制对象的变更。此步无系统控件、无同步触摸仲裁和段落测量。
- 非法样本包括未知事件、过长、非正版本、选区反向或越界、组合半空、焦点非布尔、孤立代理单元。每条路径均先检验拒绝与序号不变，再送合法快照。旧 E1 对实际两种事件、三种命令逐类注入无效字段，沿用对生成接口、C 符号、类型、测试发现和上游五种补丁的核对。

## 复验

1. red.txt 来自本步加上待写计数字段、尚未改变旧 resolve 的实际源刷新测试。原逻辑丢掉组合期刷新，计数 0，期望 1。worker-ci.txt 的同名用例在三个后端通过。完整改动后执行 bash docs/keyed-editor/evidence/cycle-6/qualify.sh，可在仓内隔离副本取消组合暂存，重新构建真实归档和内存测试，两个判定均在 E3 第 1 路第 3 步退出 1。见 qualify.txt。
2. bash scripts/update-mbti.sh 只新增三项同构公开方法，见 interfaces.txt。bash scripts/ci.sh 见 worker-ci.txt。python3 docs/keyed-editor/evidence/cycle-6/compare.py 在该输出中按轨迹核对三端与归档，篡改各路观测、交换顺序、删除非法输入记录或追加未知轨迹均拒绝。见 compare.txt。首次整理对照输入按前缀分组导致 E2Duplicate 错置，被判定器检出，脚本已保留真实归档原顺序。
3. M-03 可复用 scripts/editor-journey.py 产生的 e3 和 e3_samples，先包含 basis.h。70 至 78 经 basis_editor_fixture 调业务，80 换宿主，66 由原宿主发送。真实平台按实际原生快照序号核对，不能以此处合成快照替代真实系统控件或真输入法候选。Android 仅在本机检查可移植 C/JNI 和 ABI，设备作业按 BASIS_ANDROID=required bash scripts/ci.sh 交 Q-10，须实载 .so 并操作 Views。
