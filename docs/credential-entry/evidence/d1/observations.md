# CE-D0-01 接缝重放

原 d0 编辑器输入及交接日志重验。初次运行漏加 ~/.moon/bin，moon ide 不可用。按共同约定导出 PATH 后，python3 scripts/check-editor-coverage.py --ios _build/hosts/editor/ios.txt 五次退出 0，整道中位 1411.4 ms，W1 n=32 scale=2 实际 8/0/0，峰值 5、分配 5、复用 10。step 4 的 work 第七项 5 改为 0，副本被拒为 unexpected W1 record。两端输入入口见 EditorTests.m windowReplay 与 WindowTest.java trace。以下只列本机 UIKit 的实测。尚未增加提示。
    BasisWindow mode=2 scale=2 W1 n=32 step=0 action=-1 offset=0 content=640,3088 rows=1:1:0:96:640:0/2:2:96:97:640:96/3:3:193:96:640:193/4:4:289:97:640:289 work=1,0,5,4,4,0,0,4
    BasisWindow mode=2 scale=2 W1 n=32 step=1 action=-1 offset=0 content=640,3088 rows=1:1:0:96:640:0/2:2:96:97:640:96/3:3:193:96:640:193/4:4:289:97:640:289 work=0,0,5,4,4,0,0,4
    BasisWindow mode=2 scale=2 W1 n=32 step=2 action=96 offset=96 content=640,3088 rows=1:1:0:96:640:-96/2:2:96:97:640:0/3:3:193:96:640:97/4:4:289:97:640:193/5:5:386:96:640:290 work=1,0,6,5,5,0,0,5
    BasisWindow mode=2 scale=2 W1 n=32 step=3 action=122 offset=122 content=640,3088 rows=1:1:0:96:640:-122/2:2:96:97:640:-26/3:3:193:96:640:71/4:4:289:97:640:167/5:5:386:96:640:264 work=0,0,6,5,5,0,0,5
    BasisWindow mode=2 scale=2 W1 n=32 step=4 action=965 offset=965 content=640,3088 rows=10:6:868:97:640:-97/11:7:965:96:640:0/12:8:1061:97:640:96/13:9:1158:96:640:193/14:10:1254:97:640:289 work=1,0,11,10,5,5,5,5
    BasisWindow mode=2 scale=2 W1 n=32 step=5 action=-2 offset=965 content=640,3088 rows=10:6:868:97:640:-97/11:7:965:96:640:0/12:8:1061:97:640:96/13:9:1158:96:640:193/14:10:1254:97:640:289 work=0,0,11,10,5,5,0,5
    BasisWindow mode=2 scale=2 W1 n=32 step=6 action=122 offset=122 content=640,3088 rows=1:11:0:96:640:-122/2:12:96:97:640:-26/3:13:193:96:640:71/4:14:289:97:640:167/5:15:386:96:640:264 work=1,0,16,15,5,10,5,5
    BasisWindow mode=2 scale=2 W1 n=32 step=7 action=0 offset=0 content=640,3088 rows=1:11:0:96:640:0/2:12:96:97:640:96/3:13:193:96:640:193/4:14:289:97:640:289 work=1,0,16,15,5,10,0,5

同 d0 的 check-editor-platform.py、check-editor-handover.py 和 run.sh 各五次，分别 93/0/0、7/0/0、3/0/0，中位 19.05、16.98、1110.8 ms。新 V 是对待实现服务的输入约束，未实测。前置的完整 CI 见 d0，本轮仅修订立项文档。
