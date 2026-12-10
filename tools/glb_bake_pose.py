"""把角色 GLB (tools/export_actors.py 导出的 act_<号>_g<组>.glb) 烘焙成某个姿势的静态模型, 给重拓扑 / AI 工具 (Meshy 等) 用

原版角色是分块刚体: 每块网格的顶点都在它那根骨骼的局部坐标里, 逆绑定矩阵全是单位矩阵。Godot / Blender 套上骨骼才正常,
只读原始顶点的工具 (多数重拓扑 / AI 处理) 会把几十块全叠在原点 —— 变成一坨。
这里取一个动作的某一帧, 按骨骼把每块摆好, 合成一个不带骨骼 / 动画的普通网格 (保留贴图、UV、顶点色), 单位米。

用法: python3 tools/glb_bake_pose.py <输入.glb> <输出.glb> [--pose pose_0] [--frame 0]
例:   python3 tools/glb_bake_pose.py extracted/game/actors/act_1_g0.glb out/车芸_站立.glb
"""
import argparse
import json
import struct

import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def read_glb(path):
    b = open(path, 'rb').read()
    jl = struct.unpack_from('<I', b, 12)[0]
    j = json.loads(b[20:20 + jl])
    bl = struct.unpack_from('<I', b, 20 + jl)[0]
    return j, b[28 + jl:28 + jl + bl]


def accessor(j, binb, i):
    a = j['accessors'][i]
    bv = j['bufferViews'][a['bufferView']]
    dt = np.dtype(CT[a['componentType']])
    n = NC[a['type']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', dt.itemsize * n)
    rows = [np.frombuffer(binb, dt, n, off + k * stride) for k in range(a['count'])]
    arr = np.array(rows, dtype=dt).reshape(a['count'], n)
    if a.get('normalized') and dt != np.float32:
        arr = arr.astype(np.float32) / np.iinfo(dt).max
    return arr


def quat_mat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def trs(t, r, s):
    m = np.eye(4)
    m[:3, :3] = quat_mat(r) * np.array(s)
    m[:3, 3] = t
    return m


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src')
    ap.add_argument('dst')
    ap.add_argument('--pose', default='pose_0', help='动画名 (pose_<动作号>), 默认 pose_0 站立')
    ap.add_argument('--frame', type=int, default=0, help='取第几个关键帧')
    a = ap.parse_args()
    j, binb = read_glb(a.src)
    nodes = j['nodes']
    local = {i: [list(n.get('translation', [0, 0, 0])), list(n.get('rotation', [0, 0, 0, 1])), list(n.get('scale', [1, 1, 1]))]
             for i, n in enumerate(nodes)}
    anim = next((x for x in j.get('animations', []) if x.get('name') == a.pose), None)
    if anim is None:
        raise SystemExit('没有动画 %s (有: %s…)' % (a.pose, ', '.join(x['name'] for x in j.get('animations', [])[:8])))
    for ch in anim['channels']:
        path = ch['target']['path']
        if path not in ('translation', 'rotation', 'scale'):
            continue
        out = accessor(j, binb, anim['samplers'][ch['sampler']]['output'])
        local[ch['target']['node']][('translation', 'rotation', 'scale').index(path)] = list(out[min(a.frame, len(out) - 1)])
    world = {}

    def walk(i, parent):
        world[i] = parent @ trs(*local[i])
        for c in nodes[i].get('children', []):
            walk(c, world[i])
    for r in j['scenes'][j.get('scene', 0)]['nodes']:
        walk(r, np.eye(4))
    skin = j['skins'][0]
    ibm = accessor(j, binb, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)   # glTF 列主序
    jm = np.array([world[jn] @ ibm[k] for k, jn in enumerate(skin['joints'])])

    out = bytearray()
    views, accs = [], []

    def add(arr, ctype, typ, target=None, minmax=False):
        while len(out) % 4:
            out.append(0)
        raw = np.ascontiguousarray(arr).tobytes()
        bv = {'buffer': 0, 'byteOffset': len(out), 'byteLength': len(raw)}
        if target:
            bv['target'] = target
        out.extend(raw)
        views.append(bv)
        ac = {'bufferView': len(views) - 1, 'componentType': ctype, 'count': len(arr), 'type': typ}
        if minmax:
            ac['min'] = [float(x) for x in arr.min(0)]
            ac['max'] = [float(x) for x in arr.max(0)]
        accs.append(ac)
        return len(accs) - 1

    prims = []
    for p in j['meshes'][0]['primitives']:
        at = p['attributes']
        pos = accessor(j, binb, at['POSITION']).astype(np.float64)
        nrm = accessor(j, binb, at['NORMAL']).astype(np.float64)
        jt = accessor(j, binb, at['JOINTS_0']).astype(int)
        wt = accessor(j, binb, at['WEIGHTS_0']).astype(np.float64)
        ph = np.c_[pos, np.ones(len(pos))]
        P = np.zeros((len(pos), 3))
        N = np.zeros((len(pos), 3))
        for k in range(4):
            m = jm[jt[:, k]]
            P += wt[:, k:k + 1] * np.einsum('nij,nj->ni', m, ph)[:, :3]
            N += wt[:, k:k + 1] * np.einsum('nij,nj->ni', m[:, :3, :3], nrm)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        np_ = {'attributes': {'POSITION': add(P.astype(np.float32), 5126, 'VEC3', 34962, True),
                              'NORMAL': add(N.astype(np.float32), 5126, 'VEC3', 34962)}}
        for key in ('TEXCOORD_0', 'COLOR_0'):
            if key in at:
                v = accessor(j, binb, at[key]).astype(np.float32)
                np_['attributes'][key] = add(v, 5126, {2: 'VEC2', 3: 'VEC3', 4: 'VEC4'}[v.shape[1]], 34962)
        if 'indices' in p:
            np_['indices'] = add(accessor(j, binb, p['indices']).astype(np.uint32).ravel(), 5125, 'SCALAR', 34963)
        if 'material' in p:
            np_['material'] = p['material']
        prims.append(np_)
    images = []
    for im in j.get('images', []):
        bv = j['bufferViews'][im['bufferView']]
        o = bv.get('byteOffset', 0)
        while len(out) % 4:
            out.append(0)
        views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': bv['byteLength']})
        out.extend(binb[o:o + bv['byteLength']])
        images.append({k: v for k, v in im.items() if k != 'bufferView'} | {'bufferView': len(views) - 1})
    while len(out) % 4:
        out.append(0)
    g = {'asset': {'version': '2.0', 'generator': 'czt glb_bake_pose'},
         'scene': 0, 'scenes': [{'nodes': [0]}],
         'nodes': [{'name': j['meshes'][0].get('name', 'mesh') + '_' + a.pose, 'mesh': 0}],
         'meshes': [{'name': j['meshes'][0].get('name', 'mesh'), 'primitives': prims}],
         'materials': j.get('materials', []), 'textures': j.get('textures', []), 'samplers': j.get('samplers', []),
         'images': images, 'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(out)}]}
    js = json.dumps(g, ensure_ascii=False).encode('utf-8')
    js += b' ' * (-len(js) % 4)
    with open(a.dst, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out)))
        f.write(struct.pack('<II', len(js), 0x4E4F534A) + js)
        f.write(struct.pack('<II', len(out), 0x004E4942) + bytes(out))
    allp = np.vstack([np.array(accessor({'accessors': accs, 'bufferViews': views}, bytes(out), pr['attributes']['POSITION'])) for pr in prims])
    print('%s → %s  (%s 第 %d 帧, 尺寸 %s 米)' % (a.src, a.dst, a.pose, a.frame, np.round(allp.max(0) - allp.min(0), 2)))


if __name__ == '__main__':
    main()
