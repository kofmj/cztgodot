"""一键补丁工具: 把补丁包里的脚本写进上游 czt.pck, 原 pck 自动备份, 可随时恢复.

双击 exe 直接进入交互菜单 (打补丁 / 恢复原版 / 启动游戏)。
也支持命令行 (自动化用):
    czt-patch-tool.exe                    交互菜单
    czt-patch-tool.exe --apply            直接打补丁
    czt-patch-tool.exe --restore          直接恢复原版
    czt-patch-tool.exe --pck=x.pck --data=y.pck --out=z.pck

安全:
  · 备份只做一次 (已有 .orig 就保留最早那份), 重复运行不会把已打过补丁的 pck 当成原版。
  · 每次都从 .orig 重新合并, 反复运行结果一致 (幂等)。
  · 先写临时文件再原子替换, 中途失败不会留下半个 pck。
"""
import hashlib
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pckfile

APP = "苍之涛 · 攻略面板补丁工具"
DATA_NAMES = ("czt-patch.pck", "patch.pck", "czt_patch.pck")


def app_dir():
    """exe (或脚本) 所在目录。PyInstaller 单文件时 sys.argv[0] 才是用户看到的位置。"""
    if getattr(sys, "frozen", False):
        return os.path.dirname(os.path.abspath(sys.argv[0]))
    return os.path.dirname(os.path.abspath(__file__))


def bundle_dir():
    """打包进 exe 的资源所在目录 (单文件模式是临时解包目录)。"""
    return getattr(sys, "_MEIPASS", app_dir())


def find_file(names, explicit=None, near=None):
    if explicit:
        p = os.path.abspath(explicit)
        return p if os.path.isfile(p) else None
    dirs = []
    if near:
        dirs.append(near)          # 游戏目录优先: 补丁数据一般和 czt.pck 放一起
    dirs += [app_dir(), os.getcwd(), os.path.join(app_dir(), "..")]
    for d in dirs:
        for n in names:
            p = os.path.abspath(os.path.join(d, n))
            if os.path.isfile(p):
                return p
    return None


def find_pck(explicit=None):
    return find_file(("czt.pck",), explicit)


def find_data(explicit=None, near=None):
    p = find_file(DATA_NAMES, explicit, near)
    if p:
        return p
    # 没放在外面就用打包进来的那份
    for n in DATA_NAMES:
        p = os.path.join(bundle_dir(), n)
        if os.path.isfile(p):
            return p
    return None


def sha(path, limit=1 << 20):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(limit)
            if not b:
                break
            h.update(b)
    return h.hexdigest()[:12]


def status(pck):
    bak = pck + ".orig"
    if not os.path.isfile(bak):
        return "未打补丁（还没有备份）"
    if sha(pck) == sha(bak):
        return "已备份，当前是原版"
    return "已打补丁"


def apply_patch(pck, data):
    bak = pck + ".orig"
    if not os.path.isfile(bak):
        shutil.copy2(pck, bak)
        print(f"  已备份原版 -> {os.path.basename(bak)}")
    else:
        print(f"  沿用已有备份 {os.path.basename(bak)}（保留最早的原版）")
    src = pckfile.load(bak)
    patch = pckfile.load(data)
    have = set(src.paths())
    repl, add = {}, {}
    for p in patch.paths():
        if p in have:
            repl[p] = patch.read(p)
        else:
            add[p] = patch.read(p)      # 上游 pck 里没有的新增脚本 (guide_panel / portable 等), 直接追加
    total = len(repl) + len(add)
    if total == 0 or len(repl) * 2 < total:
        print(f"  补丁 {total} 个脚本里只命中 {len(repl)} 个 —— 版本对不上，已放弃（原 pck 未改动）")
        return False
    out = src.rebuild(repl, add)
    tmp = pck + ".tmp"
    with open(tmp, "wb") as f:
        f.write(out)
    os.replace(tmp, pck)
    msg = f"  补丁完成: 替换 {len(repl)} 个脚本"
    if add:
        msg += f"，新增 {len(add)} 个（{', '.join(sorted(os.path.basename(p) for p in add))}）"
    print(msg)
    print(f"  输出 {len(out)} 字节，原版 {os.path.getsize(bak)} 字节")
    return True


def restore(pck):
    bak = pck + ".orig"
    if not os.path.isfile(bak):
        print("  没有备份文件，无法恢复")
        return False
    tmp = pck + ".tmp"
    shutil.copy2(bak, tmp)
    os.replace(tmp, pck)
    print("  已恢复原版")
    return True


def launch(pck):
    exe = os.path.join(os.path.dirname(pck), "czt.exe")
    if os.path.isfile(exe):
        print(f"  启动 {os.path.basename(exe)} ...")
        os.startfile(exe)   # noqa: 只在 Windows 打包版用到
        return True
    return False


def menu(pck, data):
    while True:
        print()
        print("=" * 52)
        print(f"  {APP}")
        print("=" * 52)
        print(f"  游戏目录: {os.path.dirname(pck)}")
        print(f"  czt.pck : {os.path.getsize(pck) / 1048576:.1f} MB")
        print(f"  状态    : {status(pck)}")
        if data:
            print(f"  补丁数据: {os.path.basename(data)} ({os.path.getsize(data) / 1024:.0f} KB)")
        else:
            print("  补丁数据: 没找到 czt-patch.pck")
        print()
        print("  [1] 打补丁（自动备份原 pck）")
        print("  [2] 恢复原版")
        print("  [3] 打补丁并启动游戏")
        print("  [0] 退出")
        print()
        try:
            c = input("请选择: ").strip()
        except (EOFError, KeyboardInterrupt):
            return 0
        if c == "1":
            if not data:
                print("  找不到补丁数据，无法打补丁")
                continue
            apply_patch(pck, data)
        elif c == "2":
            restore(pck)
        elif c == "3":
            if not data:
                print("  找不到补丁数据，无法打补丁")
                continue
            if apply_patch(pck, data):
                launch(pck)
                return 0
        elif c == "0" or c == "":
            return 0


def main():
    argv = sys.argv[1:]
    opts = {a.split("=")[0]: a.split("=", 1)[1] for a in argv if a.startswith("--") and "=" in a}
    pck = find_pck(opts.get("--pck"))
    if not pck:
        print(f"{APP}")
        print("找不到 czt.pck —— 请把本程序放到游戏目录（czt.exe 旁边）再运行。")
        try:
            input("按回车键退出...")
        except EOFError:
            pass
        return 2
    data = find_data(opts.get("--data"), near=os.path.dirname(pck))

    if "--restore" in argv:
        return 0 if restore(pck) else 3
    if "--apply" in argv:
        if not data:
            print("找不到补丁数据 czt-patch.pck")
            return 2
        return 0 if apply_patch(pck, data) else 4
    rc = menu(pck, data)
    return rc


if __name__ == "__main__":
    sys.exit(main())
