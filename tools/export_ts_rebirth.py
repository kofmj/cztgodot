"""导出天书「转生台」召唤清单 (MAPS.DAT 第 14 段) → godot/data/ts_rebirth.json

用法: python export_ts_rebirth.py <游戏目录> <输出 json>      (只读游戏文件; 只适用苍之涛)
原版 (SWDMD_GB.EXE, 逆向确认):
  MAPS.DAT 池偏移表第 14 项 (0x40406c 读取 → 0x40410c 写 [0x4e885c]): 每条 6 字节 u16 {旗标, 怪物 id, 封印之蛋数量}, 旗标 = 0xffff 结束。
  0x405422: 旗标置位的条数 (= 清单条数 [0xea63f4]); 0x40544f(结构, 下标 k): 取第 k 条, 旗标没置位时旗标写成 0xffff,
    怪物记录 +0x98 (子类) 是 0x77 / 0x78 且已经是天书居民 (0x4b11c8) 时 +8 = 1 (已召唤)。
  转生台画面 (天书状态 9): 初始化 0x4bdae5, 输入 0x4bdb6f, 绘制 0x4bdfd0。
输出: {"entries": [[旗标, 怪物 id, 封印之蛋数量], …]} (按原顺序; 原版数据, 不进仓库, make rebirth-data 生成后打进 czt.pck)
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mapsdat import MapsDat  # noqa: E402


def table(game):
    m = MapsDat(game)
    if m.kind != 'czt':
        raise SystemExit('只适用苍之涛 (黑龙的 MAPS.DAT 段号不同, 也没有转生台)')
    s = m.seg(14)
    out = []
    p = 0
    while p + 2 <= len(s):
        flag = struct.unpack_from('<H', s, p)[0]
        if flag == 0xFFFF:
            break
        mid, cost = struct.unpack_from('<2H', s, p + 2)
        out.append([flag, mid, cost])
        p += 6
    return out


def main(game, dst):
    ents = table(game)
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    with open(dst, 'w', encoding='utf-8') as f:
        json.dump({'entries': ents}, f, separators=(',', ':'))
    print('转生台清单: %d 条' % len(ents))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
