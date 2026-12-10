"""原版目录是哪一部游戏: 'czt' (苍之涛, SWDMD_GB.EXE) / 'swd4' (轩辕剑肆 黑龙, SWD4.exe)。
各工具里按苍之涛逆向、黑龙还没核对的部分用它分开 (黑龙那边先跳过并打印提示, 不按苍之涛的格式硬读)。"""
import os


def detect(game):
    names = {n.upper() for n in os.listdir(game)}
    global CODEC
    if 'SWD4.EXE' in names:
        CODEC = 'cp950'
        return 'swd4'
    CODEC = 'big5'
    return 'czt'


# 剧本/名字文字的解码表。黑龙用了倚天扩展字 (F9xx, 如 F9DC 嫺 = 屈嫺), Python 的 big5 表没有这些字,
# cp950 才有; 但两表对 A1/A2 区 11 个标点映射不同 (A145 • / ‧ 等), 苍之涛必须保持 big5 输出逐字节不变。
# detect() 识别出黑龙时顺带切到 cp950。
CODEC = 'big5'


def text(b, errors='replace'):
    return b.decode(CODEC, errors)
