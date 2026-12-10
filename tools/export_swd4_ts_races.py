"""黑龙 (SWD4.exe) 种族名表 → out/swd4_survey/ext/game/ts4_races.json (只对黑龙跑; 天书屋舍页派工资料面板用)。

0x4089d0(种族号, buf): 查 MAPS.DAT 第 8 段 (池 [0x52e6e4] = 池 + 偏移表[8]): 每条 u16 编号 + Big5 文本, u16 0x5125 ("%Q") 结尾, 0xffff 结束。
用法: python3 tools/export_swd4_ts_races.py <SWD4 原版目录>/MAPS.DAT <输出 json>
"""
import json
import os
import struct
import sys


def races(maps_dat):
    b = open(maps_dat, 'rb').read()
    base = struct.unpack_from('<H', b, 8)[0] * 16
    pool = b[base:]
    p = struct.unpack_from('<26I', pool, 0)[8]
    out = {}
    while True:
        i = struct.unpack_from('<H', pool, p)[0]
        if i == 0xffff:
            break
        q = p + 2
        while struct.unpack_from('<H', pool, q)[0] != 0x5125:
            q += 1
        out[str(i)] = pool[p + 2:q].decode('cp950', 'replace').strip('\x00')
        p = q + 2
    return out


if __name__ == '__main__':
    r = races(sys.argv[1])
    os.makedirs(os.path.dirname(os.path.abspath(sys.argv[2])), exist_ok=True)
    json.dump(r, open(sys.argv[2], 'w'), ensure_ascii=False, indent=1)
    print(len(r), 'races')
