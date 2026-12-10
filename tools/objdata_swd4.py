"""黑龙 (SWD4.exe V1.04c) ObjData.GLL 解析器 —— 依据 read_Item 0x404f60 逆向.

用法:
    import swd4_objdata as O
    objs = O.load('/path/SWD4/ObjData.GLL')      # {游戏编号: {字段: 值}}
    python3 swd4_objdata.py <ObjData.GLL> <out.json>

文件: GLL022 头 16 字节 + u32 偏移表 (相对第 16 字节). 读取 0x404da0: 整个表读入 [0x52e694],
条数 [0x52e698] = 偏移表里第一个 0xffffffff 之前的项数. read_Item(N, rec) 0x404f60:
  N &= 0x7fff; 记录 = 表 + 表[N-1]  →  游戏编号 = GLL 下标 + 1 (同苍之涛 0x4037b2);
  记录开头两个 u16 为 0, 0xffff 时报错 (占位); rec 清零 0x240 字节, rec+0x5c = N;
  然后循环: u16 键 → 分派 (0x40501e 起; 跳表 0x405de4/0x405dfc, 0x405e24, 0x405e4c/0x405e78, 0x405ed1),
  键 0x26b1 结束 (后面固定 ffff), 未知键报错 0x405dae.
  文本键 (0x26b2/0x26b6/0x26b7) 用 0x404ed0 拷到 '%Q' 为止 (无长度上限; 0x26b6/0x26b7 先拷到全局
  0x52e38c 再 rep movsd 0x100/0x40 字节进记录, 末字节清 0).
每个键的载荷长度、写到运行时记录的偏移都用 unicorn 跑原版 read_Item 对 795 条逐键核对过 (verify.py).
字段名: 含义已在 exe 里确认、且与苍之涛 battle.json objs 同义的用同名; 黑龙特有的另起名;
含义未确认的一律用 x<键> (如 x7d2), 只给原始拆分. 每个字段的 rec 偏移见 FIELDS.
"""
import json
import os
import struct
import sys

try:  # 复用仓库里的 Big5 解码 / 繁→简 (与苍之涛工具一致)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from extract_text import T2S, big5  # noqa: E402
except Exception:  # pragma: no cover
    def big5(b):
        return b.decode('big5', 'replace')

    def T2S(s):
        return s

END = 0x26B1
TEXT = {0x26B2: 'name', 0x26B6: 'desc', 0x26B7: 'note'}

# 键 → (载荷字节数, [(字段, 类型, rec 偏移)])   类型: B=u8 b=s8 H=u16 h=s16 I=u32 i=s32
# 证据地址见 report; '!' 前缀 = 只在非 0 时写入 (0x7d9/0x7da), '|' = 按位或进字节 (0x7d7/0x7d8)
FIELDS = {
    0x26B3: (2, [('level', 'H', 0xAE)]),
    0x26B4: (16, [('attr_coef', '8H', 0x68)]),         # rec 里是 float[8] = 值 / 10.0 (0x40525c)
    0x26B5: (2, [('sub', 'H', 0xAC)]),
    0x26B8: (2, [('kind', 'H', 0x5E)]),
    0x3E9: (4, [('x3e9', 'I', 0x28)]),
    0x3F2: (1, [('spd', 'B', 0xDE)]),
    0x3FC: (2, [('ai', 'H', 0x62)]),
    0x406: (10, [('skills', '5H', 0xB2)]),
    0x410: (5, [('uses', '5B', 0xBC)]),
    0x41A: (2, [('x41a', 'H', 0x42)]),
    0x44C: (6, [('drop_rate', 'B', 0xC6), ('drop_id', 'H', 0xC2), ('steal_x', 'B', 0xC7), ('steal_id', 'H', 0xC4)]),
    0x44D: (10, [('money', 'H', 0xC8), ('res0', 'H', 0xCC), ('res1', 'H', 0xCE), ('res2', 'H', 0xD0), ('exp', 'H', 0xB0)]),
    0x4B0: (2, [('x4b0', '2B', 0xFB)]),
    0x514: (1, [('x514', 'B', 0xF9)]),
    0x5DC: (5, [('x5dc', '4B', 0xDF), ('x5dc_4', 'B', 0xE3)]),
    0x7D1: (5, [('locked', 'B', 0xF5), ('price', 'I', 0x24)]),
    0x7D2: (3, [('flags', 'B', 0xF3), ('x7d2_f6', 'B', 0xF6), ('x7d2_f7', 'B', 0xF7)]),
    0x7D3: (10, [('atk', 'h', 0x3C), ('def', 'h', 0x3E), ('spd', 'h', 0x44), ('matk', 'h', 0x46), ('mdef', 'h', 0x48)]),
    0x7D4: (7, [('x7d4', '3H', 0x52), ('x7d4_3', 'b', 0x58)]),   # 第 4 项 movsx byte → word
    0x7D5: (4, [('x7d5', '4B', 0xEE)]),
    0x7D6: (2, [('x7d6', 'H', 0x64)]),
    0x7D7: (1, [('x7d7', '|B', 0xF8)]),                 # rec+0xf8 |= v
    0x7D8: (1, [('x7d8', '|B', 0xF8)]),                 # rec+0xf8 |= v << 4
    0x7D9: (10, [('fx_hp', '!h', 0x4C), ('fx_sp', '!h', 0x50), ('fx_atk', '!h', 0x3C), ('fx_def', '!h', 0x3E), ('x7d9_4', '!h', 0x40)]),
    0x7DA: (12, [('fx_mp', '!h', 0x4E), ('fx_matk', '!h', 0x46), ('fx_mdef', '!h', 0x48), ('x7da_3', '!h', 0x4A), ('fx_spd', '!i', 0x44)]),
    0x7DB: (4, [('x7db', '2h', 0xD4)]),
    0x7DC: (1, [('x7dc', 'B', 0xE9)]),
    0x7DD: (2, [('talisman', '2B', 0xEA)]),              # [祭符属性, 需要等级] 0x477950
    0x7DF: (1, [('x7df', 'B', 0xF2)]),
    0x7E3: (3, [('status_id', 'B', 0xE4), ('status_rate', 'H', 0xE6)]),
    0x7E4: (2, [('x7e4', 'h', 0xCA)]),
    0x803: (1, [('x803', 'B', 0xF9)]),
    0x834: (8, [('x834', '4H', 0xCC)]),
    0x835: (10, [('x835', '5H', 0xD4)]),
    0x837: (4, [('x837', '4B', 0xDF)]),
    0x898: (1, [('x898', 'B', 0xE8)]),
    0x9C4: (2, [('atk_id', 'H', 0x60)]),
}
TEXT_OFS = {0x26B2: 0x00, 0x26B6: 0x13F, 0x26B7: 0xFF}


def read_gll(path):
    b = open(path, 'rb').read()
    assert b[:6] == b'GLL022', path
    first = struct.unpack_from('<I', b, 16)[0]
    offs = list(struct.unpack_from('<%dI' % (first // 4), b, 16))
    starts = sorted({o + 16 for o in offs if o != 0xFFFFFFFF}) + [len(b)]
    nxt = {s: starts[i + 1] for i, s in enumerate(starts[:-1])}
    return [(i, o, None if o == 0xFFFFFFFF else b[o + 16:nxt[o + 16]]) for i, o in enumerate(offs)]


def _vals(t, d, p):
    t = t.lstrip('!|')
    n = int(t[:-1]) if len(t) > 1 else 1
    c = t[-1]
    v = list(struct.unpack_from('<%d%s' % (n, c), d, p))
    return (v if len(t) > 1 else v[0]), p + n * struct.calcsize(c)


def parse_record(d):
    """一条记录 → (字段 dict, 键顺序). 结构错误抛 ValueError."""
    r, keys, p = {}, [], 0
    while True:
        if p + 2 > len(d):
            raise ValueError('缺结束键 0x26b1')
        k = struct.unpack_from('<H', d, p)[0]
        p += 2
        keys.append(k)
        if k == END:
            if d[p:p + 2] != b'\xff\xff' or p + 2 != len(d):
                raise ValueError('0x26b1 之后不是 ffff 结尾')
            return r, keys
        if k in TEXT:
            q = d.find(b'%Q', p)
            if q < 0:
                raise ValueError('文本缺 %%Q (键 %#x)' % k)
            raw = d[p:q]
            r[TEXT[k] + '_tc'] = raw.decode('cp950', 'replace')  # 黑龙有倚天扩展字 (F9xx), big5 表没有
            r[TEXT[k]] = T2S(r[TEXT[k] + '_tc'])
            p = q + 2
            continue
        if k not in FIELDS:
            raise ValueError('未知键 %#x @%d' % (k, p - 2))
        n, spec = FIELDS[k]
        q = p
        for name, t, _ in spec:
            v, q = _vals(t, d, q)
            if t.startswith('!') and v == 0:
                continue              # 原版只在非 0 时写入
            r[name] = v
        if q != p + n:
            raise AssertionError('FIELDS 长度不符 %#x' % k)
        p += n


def _f32(x):
    return struct.unpack('<f', struct.pack('<f', x))[0]


def unit_stats(o):
    """单位建立 0x4505f0 (0x4507a3–0x450d22) 的数值推导: 8 项基础属性 + 生命/灵力/体力上限等.
    attr[i] = ftol(f32((coef[i]/10 · 15 · m + 等级·15) / 10)), m: 从 6 级起每 5 级 ×1.2 (≤60) / ×1.1, 到 <100 且 ≤等级;
    生命 = ftol(f32(a0·5 + a3/2 + a6/2) · 1.02^(等级+1)) (子类 130 再 ×5); 其余见下."""
    lv = o.get('level', 0)
    coef = [_f32(c / 10.0) for c in o.get('attr_coef', [0] * 8)]
    m, k = _f32(1.0), 6
    while k < 100 and k <= lv:
        m = _f32(m * (_f32(1.2) if k <= 60 else _f32(1.1)))
        k += 5
    a = [int(_f32((c * 15.0 * m + lv * 15) / 10.0)) for c in coef]
    hm = _f32(1.02)
    for _ in range(lv):
        hm = _f32(hm * _f32(1.02))
    t = lambda x, y: int(x / y)  # noqa: E731  C 截断除法 (值非负)
    base = a[0] * 5 + t(a[3], 2) + t(a[6], 2)
    hp = int(_f32(float(base)) * hm * (5.0 if o.get('sub') == 130 else 1.0))
    return {
        'attr': a,                                                        # rec+0x88..0x96
        'hp': hp,                                                         # rec+0x2c (=0x30)
        'sp': t(a[1] * 5 + t(a[4], 2) + t(a[6], 2), 4) * 6,               # rec+0x3a (=0x38) 体力
        'mp': t(a[7] * 5 + t(a[2] + a[5], 4) + t(a[6], 2), 4) * 6,        # rec+0x36 (=0x34) 灵力
        'atk': int((a[1] * 5 + t(a[4], 2) + t(a[6], 2)) / 2.5),           # rec+0x98 攻击力
        'def': t(a[0] * 5 + t(a[3], 2) + t(a[6], 2), 10),                 # rec+0x9a 防御力
        'x9c': t(a[3] * 2 + a[4] + a[6], 4),                              # rec+0x9c (命中率? 未确认)
        'matk': t(a[2] * 3 + t(a[7], 2) + t(a[6], 2), 3),                 # rec+0xa0 仙攻
        'mdef': t(a[5] * 3 + t(a[7], 2) + t(a[6], 2), 10),                # rec+0xa2 仙防
        'mhit': t(a[2] + a[3] + a[4] + a[6], 4),                          # rec+0xa4 仙命
    }


def load(path):
    """→ {游戏编号 (= GLL 下标 + 1): 字段 dict}. 占位 (偏移与 0 号相同) 的项跳过."""
    entries = read_gll(path)
    ph = entries[0][1]
    out = {}
    for i, o, d in entries:
        if d is None or (o == ph and i != 0):
            continue
        r, keys = parse_record(d)
        r['index'] = i
        r['keys'] = ['%#x' % k for k in keys]
        if r.get('kind') == 1 and 'attr_coef' in r:
            r['derived'] = unit_stats(r)
        out[i + 1] = r
    return out


if __name__ == '__main__':
    objs = load(sys.argv[1])
    os.makedirs(os.path.dirname(os.path.abspath(sys.argv[2])), exist_ok=True)
    json.dump({str(k): v for k, v in objs.items()}, open(sys.argv[2], 'w'), ensure_ascii=False, indent=1)
    print(len(objs), 'records')
