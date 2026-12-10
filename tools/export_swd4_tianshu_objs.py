"""黑龙 (SWD4.exe) 天书设施 ObjData 记录 (kind 4, 记录 9901..9929) → game/tianshu_objs.json。

battle.json 的 objs 只收 kind 1/2/3 (export_battle.py), 天书建造 / 升级要的设施记录 (名字 rec+0、说明 rec+0x13f、
造价 x834 = rec+0xcc 金屬 / +0xce 木材 / +0xd0 煤炭 / +0xd2 金錢, 读取 0x4dfc60 / 0x4de6a0 / 0x4d7500) 单独导出。
只对黑龙跑:
    python3 tools/export_swd4_tianshu_objs.py <SWD4/ObjData.GLL> <out/swd4_survey/ext/game/tianshu_objs.json>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import objdata_swd4 as O  # noqa: E402


def main():
    objs = O.load(sys.argv[1])
    out = {}
    for n in range(9901, 9930):
        r = objs.get(n)
        if not r:
            continue
        out[str(n)] = {
            'name': r.get('name_tc', ''),       # Big5 原文 (繁体)
            'desc': r.get('desc_tc', ''),
            'note': r.get('note_tc', ''),
            'level': r.get('level', 0),
            'sub': r.get('sub', 0),
            'x834': r.get('x834', [0, 0, 0, 0]),
        }
    with open(sys.argv[2], 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print('%d records → %s' % (len(out), sys.argv[2]))


if __name__ == '__main__':
    main()
