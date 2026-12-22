"""生成「一键补丁包」czt-patch.pck: 只含我们改过/新增的脚本字节码 + 基线清单.

    python tools/make_patch_pck.py <GDRE目录> <输出.pck> [--godot=引擎] [--base=官方pck] [--mark] [--check]

产物用法: 用户侧 czt-patch-tool.exe 把它写进 czt.pck (自动备份 czt.pck.orig, 可随时恢复).
本工具不碰主 pck.

补丁集合由 tools/patch_sources.py 自动推导 (vendor 全部 + 相对 origin/main 有改动的宿主脚本),
不再手写白名单 —— 以后新增/修改脚本自动进补丁.

基线清单 (__patch__/manifest.txt, 纯文本, 供 Rust 工具免依赖解析):
    CZTPATCH 1
    base <commit> <上游提交标题>
    file <pck内路径> <原版md5|-> <补丁后md5> <replace|add>
  · 原版md5 来自 --base 指定的官方 pck; "-" 表示基线里本来没有 (新增脚本);
    "*" 表示没给官方 pck、该文件的基线未知 (工具跳过该文件的校验)
  · 工具打补丁前逐条比对: 目标 pck 的 md5 必须等于「原版」或「补丁后」,
    否则说明目标 pck 与补丁基线不符 (上游已更新/被别的补丁改过), 直接拒绝并列出冲突文件.

--mark: 给 mod_manager / title 加可见标记, 用于确认补丁真的生效 (验证用, 别发布).
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I 隔离模式不把脚本目录加进 sys.path
import make_portable_mods as m
import patch_sources as ps
from pckfile import Pck

ROOT = ps.ROOT
GODOT_DIR = os.path.join(ROOT, "godot")
MANIFEST_PATH = "__patch__/manifest.txt"

MARK_FROM = 'print("MODS %s" % str('
MARK_TO = 'print("MODS [PATCH] %s" % str('
MARK_TITLE_FROM = 'print("TITLE screen entered")'
MARK_TITLE_TO = 'print("TITLE [PATCH] screen entered")'


def md5hex(data: bytes) -> str:
    return hashlib.md5(data).hexdigest()


def read_base_md5(base_pck: str) -> dict:
    """官方 pck 里各条目的内容 md5: {路径: hex}"""
    p = Pck(open(base_pck, "rb").read())
    return {it["path"]: md5hex(p.read(it["path"])) for it in p.items}


def build_manifest(entries, base_pck, new_md5: dict) -> str:
    lines = ["CZTPATCH 1", f"base {ps.base_commit()} {ps.base_label()}"]
    base = read_base_md5(base_pck) if base_pck else None
    for t in entries:
        res = t["res"]
        if base is not None:
            orig = base.get(res, "-")
            kind = "replace" if res in base else "add"
        else:
            orig = "-" if t["is_new"] else "*"
            kind = "add" if t["is_new"] else "replace"
        lines.append(f"file {res} {orig} {new_md5[res]} {kind}")
    return "\n".join(lines) + "\n"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = {a.split("=")[0]: a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--") and "=" in a}
    mark = "--mark" in sys.argv[1:]
    check_only = "--check" in sys.argv[1:]
    if len(args) != 2:
        sys.exit(__doc__)
    m.GDRE_DIR = os.path.abspath(args[0])
    out_pck = os.path.abspath(args[1])
    godot = opts.get("--godot") or os.path.join(os.path.dirname(m.GDRE_DIR), "Godot_v4.7.2-stable_win64_console.exe")
    if not os.path.isfile(godot):
        sys.exit(f"找不到 Godot 引擎: {godot} (用 --godot= 指定)")

    base_pck = opts.get("--base")
    if base_pck:
        base_pck = os.path.abspath(base_pck)
        if not os.path.isfile(base_pck):
            sys.exit(f"找不到官方基线 pck: {base_pck} (用 --base= 指定, 或省略)")
    entries = ps.collect()
    if not entries:
        sys.exit("推导不出任何补丁目标 (patch_sources.collect() 为空)")

    os.makedirs(os.path.dirname(out_pck), exist_ok=True)
    work = tempfile.mkdtemp(prefix="czt_patch_")
    plan = []
    new_md5 = {}
    for t in entries:
        name, src, res = t["name"], t["src"], t["res"]
        text = open(src, encoding="utf-8").read()
        if mark and name == "mod_manager":
            if MARK_FROM not in text:
                sys.exit("--mark 没命中 mod_manager 的 MODS 打印行")
            text = text.replace(MARK_FROM, MARK_TO, 1)
        if mark and name == "title":
            if MARK_TITLE_FROM not in text:
                sys.exit("--mark 没命中 title 的 TITLE 打印行")
            text = text.replace(MARK_TITLE_FROM, MARK_TITLE_TO, 1)
        wd = os.path.join(work, name)
        os.makedirs(wd, exist_ok=True)
        gd = os.path.join(wd, name + ".gd")
        with open(gd, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        gdc_bytes = m.compile_gd(wd, gd, os.path.join(wd, "o"))
        gdc_path = os.path.join(work, res.replace("/", os.sep))
        os.makedirs(os.path.dirname(gdc_path), exist_ok=True)
        open(gdc_path, "wb").write(gdc_bytes)
        plan.append(["res://" + res, gdc_path])
        new_md5[res] = md5hex(gdc_bytes)
        tag = "新增" if t["is_new"] else "替换"
        print(f"{tag} {t['source']:6s} {name:16s} {len(gdc_bytes):7d}B -> {res}")

    # 新增脚本 (官方 pck 里没有的) 必须带 .gd.remap 重定向表, 否则
    # load("res://xxx.gd") / preload 找不到 .gdc; 文件名是「原路径 + .remap」.
    for t in entries:
        if not t["is_new"]:
            continue
        res = t["res"]
        remap_path = res[:-len(".gdc")] + ".gd.remap"
        data = ('[remap]\n\npath="res://%s"\n' % res).encode()
        p = os.path.join(work, remap_path.replace("/", os.sep))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(data)
        plan.append(["res://" + remap_path, p])
        print(f"remap  {'':6s} {'':16s} {len(data):7d}B -> {remap_path}")

    # 基线清单: 工具用它校验目标 pck 是否与补丁基线一致
    manifest = build_manifest(entries, base_pck, new_md5)
    mp = os.path.join(work, "manifest.txt")
    open(mp, "wb").write(manifest.encode("utf-8"))
    plan.append(["res://" + MANIFEST_PATH, mp])
    print(f"清单   base={ps.base_commit()} {ps.base_label()}  官方pck基线={'有' if base_pck else '无(跳过原版校验)'}")

    plan_json = os.path.join(work, "plan.json")
    with open(plan_json, "w", encoding="utf-8") as f:
        json.dump(plan, f, ensure_ascii=False)

    if check_only:
        print(f"{len(entries)} 个脚本全部编译通过 (--check, 未打包)")
        return

    cmd = [godot, "--headless", "--path", GODOT_DIR, "-s",
           "res://scripts/tools/make_patch_pck.gd", "--", plan_json, out_pck]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    for line in (r.stdout or "").splitlines():
        if "PATCH" in line or "ERROR" in line:
            print(line)
    if r.returncode != 0 or not os.path.isfile(out_pck):
        sys.exit(f"打包失败 (rc={r.returncode}):\n{r.stdout}\n{r.stderr}")
    print(f"补丁 pck: {out_pck}  {os.path.getsize(out_pck)} 字节")


if __name__ == "__main__":
    main()
