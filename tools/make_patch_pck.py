"""生成「运行时补丁 pck」: 只含替换用的脚本字节码, 不碰主 czt.pck.

    python tools/make_patch_pck.py <GDRE目录> <输出.pck> [--godot=引擎] [--mark]

为什么这样做:
  主 pck 里的脚本字节码要改, Godot 只有两条路 —— 重打整个 pck (覆盖式, 上游一更新就得
  重来一遍), 或者运行时 load_resource_pack 叠加一个只含差异文件的小 pck。本工具走后者。

分工:
  主 pck  = make win 产出 (上游源码 + 本仓库新增的 boot/pad/portable/guide_panel),
            跟着上游走, 上游更新时重出一次。
  补丁 pck = 本工具产出, 只含「我们改过的脚本」的 .gdc:
               vendor/lazy-patch 的 14 个 (懒人补丁作者的全部改动)
               pad.gd / field/guide_panel.gd (本仓库自有改动; portable 不需要 —— 补丁里的
               game/mod_manager 已内联便携判断, 不依赖 Portable 类)
             主 pck 换了版本, 补丁照旧叠加 —— 只要上游没动这 17 个文件。

运行时: boot.gd (必须留在主 pck, 且是第一个 autoload) 把 <程序目录>/patches/*.pck
按文件名排序依次 load_resource_pack(p, true) 叠加; 它执行时 Game/State/Mods/Pad 尚未
实例化, 所以被替换的字节码从第一个脚本起就生效。

--mark: 给补丁里的 mod_manager 加可见标记, 用于确认补丁真的生效 (验证用, 别发布)。
"""
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I 隔离模式不把脚本目录加进 sys.path
import make_portable_mods as m

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VENDOR = os.path.join(ROOT, "vendor", "lazy-patch", "scripts")
GODOT_DIR = os.path.join(ROOT, "godot")

# 名字 -> (源文件相对 ROOT, pck 内 res:// 路径)
TARGETS = {
    # 懒人补丁作者的 14 个 (与 tools/build_vendor_pck.py 保持一致)
    "game":         ("vendor/lazy-patch/scripts/game.gd",              "scripts/game.gdc"),
    "title":        ("vendor/lazy-patch/scripts/title.gd",             "scripts/title.gdc"),
    "mod_manager":  ("vendor/lazy-patch/scripts/mod_manager.gd",       "scripts/mod_manager.gdc"),
    "hd_textures":  ("vendor/lazy-patch/scripts/hd_textures.gd",       "scripts/hd_textures.gdc"),
    "fx":           ("vendor/lazy-patch/scripts/fx.gd",                "scripts/fx.gdc"),
    "dialog":       ("vendor/lazy-patch/scripts/field/dialog.gd",      "scripts/field/dialog.gdc"),
    "field":        ("vendor/lazy-patch/scripts/field/field.gd",       "scripts/field/field.gdc"),
    "field_actor":  ("vendor/lazy-patch/scripts/field/field_actor.gd", "scripts/field/field_actor.gdc"),
    "main_menu":    ("vendor/lazy-patch/scripts/field/main_menu.gd",   "scripts/field/main_menu.gdc"),
    "menu_jizai":   ("vendor/lazy-patch/scripts/field/menu_jizai.gd",  "scripts/field/menu_jizai.gdc"),
    "menu_tianshu": ("vendor/lazy-patch/scripts/field/menu_tianshu.gd", "scripts/field/menu_tianshu.gdc"),
    "minimap":      ("vendor/lazy-patch/scripts/field/minimap.gd",     "scripts/field/minimap.gdc"),
    "battle":       ("vendor/lazy-patch/scripts/battle/battle.gd",     "scripts/battle/battle.gdc"),
    "battle_hud":   ("vendor/lazy-patch/scripts/battle/battle_hud.gd", "scripts/battle/battle_hud.gdc"),
    # 本仓库自有 (主 pck 里已有同内容, 放进来让补丁自带完整自有代码; boot.gd 除外 —— 它正在运行)
    "pad":          ("godot/scripts/pad.gd",                           "scripts/pad.gdc"),
    "guide_panel":  ("godot/scripts/field/guide_panel.gd",             "scripts/field/guide_panel.gdc"),
    # 被上面那些文件「调用」的宿主脚本 —— 不打进去的话, 补丁装到官方 pck 上会缺成员而编译失败:
    #   state.gd       status_mask / set_status_mask / clear_status (战斗结束写回地图状态位, 解毒道具要用)
    #   tianshu_prod   egg_item / 转生台表 (menu_tianshu 的转生台页要用)
    #   fame.gd        便携 fame.json 路径
    #   pod_key.gd     主密钥 (官方 pck 没有; 少了它加密的 .pod 攻略包装不上)
    "state":        ("godot/scripts/state.gd",                         "scripts/state.gdc"),
    "tianshu_prod": ("godot/scripts/field/tianshu_prod.gd",            "scripts/field/tianshu_prod.gdc"),
    "fame":         ("godot/scripts/fame.gd",                          "scripts/fame.gdc"),
    "pod_key":      ("godot/scripts/pod_key.gd",                       "scripts/pod_key.gdc"),
}

# 补丁里「主 pck 原本没有」的新脚本 (其余 18 个是整替已有条目)。
# 它们必须额外带一张 .remap 重定向表, 否则 load("res://xxx.gd") / preload 找不到 .gdc ——
# 官方 pck 里原有脚本都自带 .remap, 只有新加的没有, 导出时才会自动生成。
NEW_SCRIPTS = [
    "scripts/field/guide_panel.gdc",   # field.gd 里 preload 的就是 .gd 这个路径
    "scripts/pod_key.gdc",             # pod.gd 的 KEY_SCRIPT = res://scripts/pod_key.gd
]

# 原样注入补丁 (不编译) 的附属文件: pck 内路径 -> 内容。
# 注意文件名是「原路径 + .remap」(xxx.gd.remap), 不是 xxx.gdc.remap —— 引擎找的是前者。
RAW = {
    gdc[:-len(".gdc")] + ".gd.remap": ('[remap]\n\npath="res://%s"\n' % gdc).encode()
    for gdc in NEW_SCRIPTS
}

MARK_FROM = 'print("MODS %s" % str('
MARK_TO = 'print("MODS [PATCH] %s" % str('
# 场景脚本 (Boot 之后才加载) 的标记: 用来区分「补丁 pck 挂上了但只对新加载的资源生效」和「完全没生效」
MARK_TITLE_FROM = 'print("TITLE screen entered")'
MARK_TITLE_TO = 'print("TITLE [PATCH] screen entered")'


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

    os.makedirs(os.path.dirname(out_pck), exist_ok=True)
    work = tempfile.mkdtemp(prefix="czt_patch_")
    plan = []
    for name, (rel, res) in TARGETS.items():
        src = os.path.join(ROOT, rel.replace("/", os.sep))
        if not os.path.isfile(src):
            sys.exit(f"缺少源文件: {src}")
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
        # 补丁里放编译好的字节码, 路径与主 pck 完全一致 (.gdc), 才会被覆盖
        gdc_path = os.path.join(work, res.replace("/", os.sep))
        os.makedirs(os.path.dirname(gdc_path), exist_ok=True)
        open(gdc_path, "wb").write(gdc_bytes)
        plan.append(["res://" + res, gdc_path])
        print(f"{name:14s} {len(gdc_bytes):7d}B -> {res}")

    # 原样注入 (不编译) 的附属文件。新增脚本必须带 .remap, 否则 load("res://scripts/xxx.gd")
    # 找不到 .gdc —— 官方 pck 里原有脚本都有 .remap, 只有我们新加的要自己补。
    for res, data in RAW.items():
        p = os.path.join(work, res.replace("/", os.sep))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(data)
        plan.append(["res://" + res, p])
        print(f"{'remap':14s} {len(data):7d}B -> {res}")

    plan_json = os.path.join(work, "plan.json")
    with open(plan_json, "w", encoding="utf-8") as f:
        json.dump(plan, f, ensure_ascii=False)

    if check_only:
        print(f"{len(plan)} 个脚本全部编译通过 (--check, 未打包)")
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
