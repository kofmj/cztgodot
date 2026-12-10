"""黑龙 (SWD4.exe) 天书生产清单导出 → <out>/game/sw4_prodlist.json (只对黑龙跑)

依据 SWD4.exe: 0x408870(k) 游标 = [0x52e6ac + 4k] = MAPS.DAT 池头 +0x28 + 4k (0x406a13..0x406a4f) = 段 10 + k;
0x4088a0(键) 迭代: 记录 u16 键, u16 旗标, u16 n, u16 物品[n], 0xffff 结束; 键相等且 test_flag(旗标) 才产出物品。
天书状态 2 (武器) 用 k=1 (段 11)、3 (防具) k=2 (段 12)、4 (道具) k=0 (段 10)、5 (法宝) k=3 (段 13)。

输出: {"10": [[键, 旗标, [物品…]], …], "11": …, "12": …, "13": …}
用法: python3 tools/export_swd4_prodlist.py <黑龙原版目录> <提取目录 (例 out/swd4_survey/ext)>
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gameid  # noqa: E402
from mapsdat import MapsDat  # noqa: E402


def records(seg):
    out, p = [], 0
    while True:
        key = struct.unpack_from('<H', seg, p)[0]
        if key == 0xFFFF:
            return out
        flag, n = struct.unpack_from('<HH', seg, p + 2)
        out.append([key, flag, list(struct.unpack_from('<%dH' % n, seg, p + 6))])
        p += 6 + 2 * n


def main():
    game, out_dir = sys.argv[1], sys.argv[2]
    if gameid.detect(game) != 'swd4':
        print('不是黑龙目录, 跳过:', game)
        return
    md = MapsDat(game)
    data = {str(i): records(md.seg(i)) for i in (10, 11, 12, 13)}
    dst = os.path.join(out_dir, 'game', 'sw4_prodlist.json')
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    print('写出', dst, {k: [len(r[2]) for r in v] for k, v in data.items()})


if __name__ == '__main__':
    main()
