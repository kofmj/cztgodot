"""黑龙 LEVEL.GLL 解析 + 开局三位队员的初始数值 (按 exe 公式重算) → swd4_level.json

用法: python3 swd4_level.py <黑龙游戏目录> <输出.json>

LEVEL.gll (open_exp_data 0x404340; EXP.DAT 只出现在报错字串里, exe 不读):
  文件头 0x10 字节跳过, 主体 = 4 个 u32 段偏移 (相对主体, 0x52e374..0x52e380) + 段数据
  段 k = 队员槽 k (0x404530 / 0x4045a0 的第 1 参数是槽号 0..2, 不是 ObjData 号), 每行 0x18 字节:
    +0x00 u16 等级  +0x02 u16×8 该级属性加值  +0x12 u16 该级习得法术 (ObjData 号, 0 无)  +0x14 u32 升到下一级的累计经验
  行首 u16 == 0x26b1 结束
队员初值 (0x49e680): 槽 0/1/2 ← ObjData 1/2/4 (read_Item 0x404f60):
  键 0x26b4 u16×8 / 10.0 → 成长系数 F[8] (+0x51c f32), 键 0x26b3 → 初始等级 (+0x55a)
"""
import json
import os
import struct
import sys

F32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]  # noqa: E731  x87 结果存成 f32 时的截断


def ftol(x):  # 0x504a70: 控制字置 RC=11 (截断) 后 fistp
    return int(x)


def level_gll(path):
    b = open(path, 'rb').read()
    body = b[0x10:]
    offs = struct.unpack_from('<4I', body, 0)
    segs = []
    for o in offs:
        rows, p = [], o
        while struct.unpack_from('<H', body, p)[0] != 0x26b1:
            lv, *inc = struct.unpack_from('<9H', body, p)
            skill, = struct.unpack_from('<H', body, p + 0x12)
            exp, = struct.unpack_from('<I', body, p + 0x14)
            rows.append({'lv': lv, 'inc': inc, 'skill': skill, 'exp_next': exp})
            p += 0x18
        segs.append(rows)
    return segs


def objdata(path, ids):
    """只解析队员记录用到的键 (分派表见 keymap.py / swd4_objdata_keys.json)"""
    b = open(path, 'rb').read()
    body = b[0x10:]
    out = {}
    for gid in ids:
        o, = struct.unpack_from('<I', body, 4 * (gid - 1))   # [表 + N*4 - 4] (0x404fb5)
        p, r = o, {}
        while True:
            k, = struct.unpack_from('<H', body, p)
            p += 2
            if k == 0x26b1:
                break
            if k in (0x26b2, 0x26b6, 0x26b7):                # 字串到 '%Q' (0x404ed0)
                q = body.index(b'%Q', p)
                r[hex(k)] = body[p:q].decode('cp950', 'replace')
                p = q + 2
            elif k == 0x26b4:
                r['F'] = [x / 10.0 for x in struct.unpack_from('<8H', body, p)]
                p += 16
            elif k in (0x26b3, 0x26b5, 0x26b8, 0x9c4):
                r[hex(k)] = struct.unpack_from('<H', body, p)[0]
                p += 2
            elif k == 0x4b0:
                r[hex(k)] = list(body[p:p + 2])
                p += 2
            else:
                raise ValueError('ObjData %d: 未处理的键 %#x' % (gid, k))
        out[gid] = r
    return out


def base_attrs(F, lv, mult):
    # 0x49e95d / 0x40474a: A[i] = ftol((F[i]*15*mult + lv*15) / 10)
    return [ftol(F32(F32(F32(F32(f) * 15.0) * mult) + float(lv * 15)) / 10.0) for f in F]


def derived(A, F, lv, bonus=None):
    """0x404800 (bonus = 道具永久加成 +0x4f4/+0x4f6/+0x4f8/+0x566/+0x568/+0x56e/+0x570, 开局为 0)"""
    bo = bonus or {}
    g = lambda k: bo.get(k, 0)  # noqa: E731
    m = F32(1.02)
    for _ in range(lv):
        m = F32(m * F32(1.02))
    t = lambda x, d: int(x / d)  # noqa: E731  cdq/sar 有符号截断
    hp = ftol(F32((A[0] * 5 + F32(A[3] / 2.0) + F32(A[6] / 2.0)) * m) + g('0x4f4') + 80.0)
    sp_max = g('0x4f8') + t(A[1] * 5 + t(A[4], 2) + t(A[6], 2), 4) * 6
    mp_max = g('0x4f6') + t(A[7] * 5 + t(A[2] + A[5], 4) + t(A[6], 2), 4) * 6
    return {
        '+0x4e4 HP上限 (= +0x4e0 当前)': hp,
        '+0x4ee 第二项上限 (= +0x4ec)': mp_max,
        '+0x4f2 第三项上限 (= +0x4f0)': sp_max,
        '+0x54c': ftol((A[1] * 5 + t(A[4], 2) + t(A[6], 2)) / 2.5 + g('0x566')),
        '+0x54e': g('0x568') + t(A[0] * 5 + t(A[3], 2) + t(A[6], 2), 4),
        '+0x550': t(A[3] * 2 + A[4] + A[6], 4),
        '+0x552': ftol(F32(F32((100 - lv) / 7.0) + F32((A[3] + A[4]) / 15.0))),
        '+0x554': g('0x56e') + t(A[2] * 3 + t(A[7], 2) + t(A[6], 2), 3),
        '+0x556': g('0x570') + t(A[5] * 3 + t(A[7], 2) + t(A[6], 2), 4),
        '+0x558': t(A[2] + A[3] + A[4] + A[6], 4),
        '+0x55e': (lv * 10 + (ftol(F32(sum(F32(x) for x in F) * 10.0)) & 0xffff) + sum(A)) & 0xffff,
    }


def init_mult(lv):
    # 0x49e8a4: 开局版 —— >60 分支把循环变量乘 1.1 (而不是乘系数), 系数只乘 1.2
    m, i = 1.0, 6
    while i < 100 and i <= lv:
        if i <= 60:
            m = F32(m * F32(1.2))
        else:
            i = ftol(i * F32(1.1))
        i += 5
    return m


def levelup_mult(lv):
    # 0x4046cd: 升级版 —— ≤60 乘 1.2, >60 乘 1.1
    m, i = 1.0, 6
    while i < 100 and i <= lv:
        m = F32(m * F32(1.2 if i <= 60 else 1.1))
        i += 5
    return m


def main():
    game, dst = sys.argv[1], sys.argv[2]
    segs = level_gll(os.path.join(game, 'LEVEL.GLL'))
    objs = objdata(os.path.join(game, 'ObjData.GLL'), [1, 2, 4])
    party = []
    for slot, gid in enumerate([1, 2, 4]):
        r = objs[gid]
        lv = r['0x26b3']
        F = r['F']
        m = init_mult(lv)
        A = base_attrs(F, lv, m)
        ex = {row['lv']: row['exp_next'] for row in segs[slot]}
        party.append({'slot': slot, 'objdata': gid, 'name_objdata': r.get('0x26b2'),
                      'lv': lv, 'F(+0x51c)': F, 'mult(+0x4c0)': m, 'A(+0x53c)': A,
                      'exp(+0x4c4)': ex.get(lv - 1, 0) if lv > 1 else 0, 'exp_next(+0x4c8)': ex.get(lv, 0),
                      'derived': derived(A, F, lv), 'objdata_other_keys': {k: v for k, v in r.items() if k not in ('F', '0x26b3', '0x26b2')}})
    # 升级后数值 (0x4045a0): A[i] = 公式(新等级, 升级版系数) + 该级行 inc[i] (覆盖, 不累加以前各级的 inc)
    def at_level(slot, lv):
        F = party[slot]['F(+0x51c)']
        A = base_attrs(F, lv, levelup_mult(lv))
        row = next((x for x in segs[slot] if x['lv'] == lv), None)
        if row:
            A = [(a + d) & 0xffff for a, d in zip(A, row['inc'])]
        return {'lv': lv, 'A': A, 'derived': derived(A, F, lv)}
    curves = {str(s): [at_level(s, lv) for lv in range(party[s]['lv'] + 1, 61)] for s in range(3)}
    out = {'segments': {str(k): v for k, v in enumerate(segs)}, 'party_init': party, 'levelup_curve': curves,
           '_说明': {'segments': 'LEVEL.GLL 段 k = 队员槽 k (第 4 段槽 3, 开局不初始化); 行: lv, inc[8], skill, exp_next (累计)',
                     'level_cap': '升级条件 +0x4c4 >= +0x4c8 且 等级 < 60 (0x47adbe)',
                     'levelup_curve': '按 0x4045a0 → 0x4046b0 → 0x404800 推算, 不含装备 (0x486d60 随后加装备) 和道具永久加成'}}
    json.dump(out, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    for p in party:
        print(p['slot'], p['objdata'], p['name_objdata'], 'lv', p['lv'], 'A', p['A(+0x53c)'], p['derived'], p['exp(+0x4c4)'], p['exp_next(+0x4c8)'])
    print('segment rows', [len(s) for s in segs], 'lv range', [(s[0]['lv'], s[-1]['lv']) for s in segs])


if __name__ == '__main__':
    main()
