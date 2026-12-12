# KE-C3-01 第二次续修证据

## 复现与同类范围

基线 a1a72d2，协调器版本 045b037。依据 D-01、D-02、E2 的 c4 补验和验收记录。检索 docs/*/retro.md 的异步竞态、FR-02 与 KE-C2-01。换池后的来源判别另有 FR-02 覆盖。此次与 KE-C2-01 同为存续实例的源刷新和原生提交竞争。上次五路供值都在合法批次，原 E2 拒绝恢复又全量重供，漏掉了拒绝后游标或条件请求再次用于合法投影的时序。

1. 先用原归档和第 3 圈验收者的 accept-repair.mbt、accept-repair.c 运行本目录 repro.sh。red.txt 记录内存三端每端 5 个旧值回放，新增探针各失败一次。归档拒绝时为 4f60，弹出后变 006e 开头，版本仍为 3，多写一次。green.txt 是同脚本和同一探针在本次 G 构建后重放的结果。三端原探针均通过，归档仍是 4f60、光标 1、版本 3、无额外写入，退出 0。
2. 上游 ListPatch 中 SetAt、ReplaceAll、Splice 可向存续 key 再供值。Clear 加 Splice 同批恢复也能保留实例，单独 Clear 无存续行。Reorder 携带位置变化，不提供文本。列表外的 editor_branch 可提供同一条件行的后续文本。E2 与原拒删除测试覆盖跨批删除重挂后的旧事件。新增内存测试让 A、B 的两处更新因第三项重复一同被拒，恢复时把 B 移到首位，同时只修正 C。拒批时 A 仍是 A，修正后 A 写“甲”一次，B 保留同一控件和原生提交，空闲无重放。
3. 在修改协调器前先用新增的同输入回放和判定器核验。checker-red.txt 记录 Native 和 C11 真实归档均拒绝 15 个旧值回放和弹出重复项的第 16 个错误，5 个明确给“新”的对照未误判。再以 qualify.sh 在隔离副本中只撤去供值版本比较，保留新数据结构和唯一写入者。qualify.txt 记录内存与归档各在相同的 16 条路径上被拒绝。

## 修正和自查

- EditorSupply 同时携带 EditorItem 和供值时已消费的原生版本。列表各补丁与条件入口由同一个 supplier 取样。重复、重排或只修正其他项不会给保留的旧值换版本。投影合法后，EditorRow::resolve 仍是编辑原子的唯一写者。新原生快照优先，否则按供值依据和当前版本是否相同判断刷新，并消费该变动。每个存续行独立判断，拒批不会隐含丢弃其他行的变更。版本取自同一行已绑定状态，新增行按现有挂载路径处理。无 ABI 与公共接口改动。
- src/app/editor_wbtest.mbt 的 repair 表为内存和 C 端共用输入。第 10–29 路按 SetAt、ReplaceAll、Splice、条件、Clear 后重插分组。每组依次为提交后拒绝、拒绝后再提交、两次拒绝、修正时明确给“新”。第 30 路重放原归档的删除重复项对照。scripts/check-editor-coverage.py 独立构造预期，按 139 个动作、21 次退出逐项比较身份、版本、文本、焦点、选区、组合、补丁、布局、读写、计数和资源。宿主与内存另检查实际实例复用和释放。保留 E1、E2、E4、KE2 及单一写入者机检。
- compare.py 从 worker-ci.txt 逐类比对三端和真实归档，每端 276 条。保持归档输入顺序，独立篡改全部 21 路的修正值，每路均须精确拒绝。变异前后原值通过，见 compare.txt。首次试跑按前缀重组记录把 E2Duplicate 提到 E4 前，被顺序判定拒绝。已改用原始顺序。G 另常设分支双拒后回放、合法新值丢失及删除末尾重复项记录缺失三个反例。
- 从仓库根先运行 bash scripts/update-mbti.sh、git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'、bash scripts/ci.sh，然后运行本目录的 bash repro.sh、bash qualify.sh 和 python3 compare.py（参数传仓库相对路径）。env.txt 记录接口、模拟器和前置检查，worker-ci.txt 为 G 实测。既有双根 iOS XCTest 不含新系统编辑控件。Android 缺 SDK、NDK、JDK、Gradle、adb，当前仅 ABI 和 Clang/JNI。编辑平台留 M-03，Linux、Android 设备及真输入法按设计分级移交。
