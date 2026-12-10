"""离线合并补丁: 把 patches/czt-patch.pck 里的脚本合进主 czt.pck, 产出一份「直接能用」的 pck.

    python tools/apply_patch_pck.py <GDRE目录> <主czt.pck> <补丁pck> [--out=新pck] [--keep-backup]

和运行时叠加的区别:
  运行时叠加 (游戏侧, boot.gd 自动做): 主 pck 不动, patches/*.pck 启动时 load_resource_pack
    叠上去。好处是上游更新只要换主 pck, 补丁原样继续生效; 代价是游戏目录多一个 patches 目录。
  离线合并 (本工具): 把补丁里的 17 个 .gdc 真的写进主 pck, 产出单个 pck, 拷进游戏目录即用,
    和以前的「覆盖 czt.pck」完全一样。原 pck 自动备份成 <主pck>.orig。

两种方式产出的游戏行为一致 —— 补丁里就是那 17 个脚本的字节码。
合并后再放 patches 也不会出错 (同内容再覆盖一次), 但没必要。

实现: GDRE 的 --pck-patch 一次只吃一个 --patch-file, 所以逐个注入 (17 次读写,
约 1 分钟)。每次注入后立刻替换原文件, 中途失败可以用 .orig 回滚。
"""
import os
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_portable_mods as m


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = {a.split("=")[0]: a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--") and "=" in a}
    keep_backup = "--keep-backup" in sys.argv[1:]
    if len(args) != 3:
        sys.exit(__doc__)
    m.GDRE_DIR = os.path.abspath(args[0])
    main_pck = os.path.abspath(args[1])
    patch_pck = os.path.abspath(args[2])
    out_pck = os.path.abspath(opts["--out"]) if "--out" in opts else main_pck
    for p in (main_pck, patch_pck):
        if not os.path.isfile(p):
            sys.exit(f"找不到: {p}")

    work = tempfile.mkdtemp(prefix="czt_apply_")
    # 1) 拆补丁 pck, 拿到里面每个 .gdc 的 res:// 路径
    m.run_gdre("--headless", f"--extract={patch_pck}", f"--output={work}")
    files = []
    for root, _, names in os.walk(work):
        for n in names:
            if not n.endswith(".gdc"):
                continue
            full = os.path.join(root, n)
            rel = os.path.relpath(full, work).replace("\\", "/")
            files.append(("res://" + rel, open(full, "rb").read()))
    if not files:
        sys.exit("补丁 pck 里没有 .gdc, 是不是传错了文件")
    files.sort()
    print(f"补丁含 {len(files)} 个脚本")

    # 2) 备份主 pck (已有 .orig 就不覆盖, 保住最早的干净版本)
    bak = out_pck + ".orig"
    if not os.path.isfile(bak):
        shutil.copy2(main_pck, bak)
        print("已备份原 pck ->", bak)
    else:
        print("原 pck 备份已存在, 保留:", bak)

    # 3) 逐个注入 (GDRE 一次只吃一个 --patch-file)
    target = main_pck
    if out_pck != main_pck:
        shutil.copy2(main_pck, out_pck)
        target = out_pck
    for i, (res, data) in enumerate(files, 1):
        m.inject_named(target, res, data, f"ap{i}")
        print(f"  [{i}/{len(files)}] {res}")

    print(f"合并完成: {target}  {os.path.getsize(target)} 字节")
    if not keep_backup:
        print(f"回滚用: 把 {bak} 改名回 czt.pck 即可")


if __name__ == "__main__":
    main()
