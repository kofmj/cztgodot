"""补丁目标推导: 从构建输入自动算出「补丁要带哪些脚本」, 不再手写白名单.

补丁集合 = 最终发行 pck 与上游官方 pck 的差集:
  1. vendor/lazy-patch/scripts/**/*.gd  —— 懒人补丁作者的全部改动, 整替同名脚本
  2. godot/scripts/**/*.gd 中相对上游基线 (默认 origin/main) 有改动或新增的脚本
     (排除 boot.gd / portable.gd / tools/ / tests/ —— 见 EXCLUDE 注释)
  vendor 覆盖 godot 同名路径时以 vendor 为准 (与 build_vendor_pck 的注入顺序一致).

基线用 git 取, 所以上游更新后只要 git merge 过, 补丁集合会自动跟着变,
不会出现「改了脚本忘了加进 TARGETS」的漏项。
"""
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VENDOR_DIR = os.path.join(ROOT, "vendor", "lazy-patch", "scripts")
GODOT_DIR = os.path.join(ROOT, "godot", "scripts")

# 基线分支/提交: 上游官方 pck 就是从它导出的
BASE_REF = os.environ.get("CZTPATCH_BASE", "origin/main")

# 不参与补丁的 godot 脚本:
#   boot.gd     —— 我们主 pck 的 autoload 入口; 官方 pck 的 project.godot 不引用它, 打进去没用
#   portable.gd —— 便携模式工具类; 补丁脚本已全部内联便携判断, 不依赖 Portable 类
#   tools/      —— 构建期脚本 (make_patch_pck.gd 等), 不进运行时
#   tests/      —— 单元测试
EXCLUDE = {"boot.gd", "portable.gd"}
EXCLUDE_DIRS = {"tools", "tests"}


def _git(*args, binary=False):
    r = subprocess.run(["git", "-C", ROOT, *args], capture_output=True)
    if r.returncode != 0:
        return None
    return r.stdout if binary else r.stdout.decode("utf-8", "replace")


def base_blob(rel: str):
    """上游基线里 godot/ 下某文件的原始内容; 基线没有该文件返回 None."""
    return _git("show", f"{BASE_REF}:godot/{rel}", binary=True)


def base_commit() -> str:
    out = _git("rev-parse", "--short", BASE_REF)
    return out.strip() if out else "unknown"


def base_label() -> str:
    out = _git("log", "-1", "--format=%s", BASE_REF)
    return out.strip() if out else "unknown"


def _walk_gd(root):
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = os.path.relpath(dirpath, root).replace(os.sep, "/")
        if rel_dir == ".":
            dirnames[:] = [d for d in sorted(dirnames) if d not in EXCLUDE_DIRS]
        for fn in sorted(filenames):
            if fn.endswith(".gd"):
                rel = (rel_dir + "/" + fn) if rel_dir != "." else fn
                yield rel.replace("\\", "/"), os.path.join(dirpath, fn)


def _norm(data: bytes) -> bytes:
    return data.replace(b"\r\n", b"\n")


def vendor_targets():
    """vendor 脚本: [(name, src_abs, res_gdc)]"""
    out = []
    for rel, src in _walk_gd(VENDOR_DIR):
        res = "scripts/" + rel[:-3] + ".gdc"
        out.append((rel[:-3].replace("/", "_"), src, res))
    return out


def host_targets():
    """godot/scripts 里相对上游基线有改动/新增的脚本: [(name, src_abs, res_gdc, is_new)]"""
    out = []
    for rel, src in _walk_gd(GODOT_DIR):
        if rel in EXCLUDE:
            continue
        cur = _norm(open(src, "rb").read())
        old = base_blob("scripts/" + rel)
        if old is not None and _norm(old) == cur:
            continue                      # 与上游一致, 不需要进补丁
        res = "scripts/" + rel[:-3] + ".gdc"
        out.append((rel[:-3].replace("/", "_"), src, res, old is None))
    return out


def collect():
    """合并后的补丁目标.

    返回 list[dict(name, src, res, source, is_new)], 按 res 排序:
      source: "vendor" | "host"
      is_new: 上游 pck 里没有这个脚本 (需要追加条目 + 生成 .gd.remap)
    """
    merged = {}
    for name, src, res in vendor_targets():
        merged[res] = {"name": name, "src": src, "res": res, "source": "vendor", "is_new": False}
    for name, src, res, is_new in host_targets():
        if res in merged:
            continue                      # vendor 覆盖同名脚本, 以 vendor 为准
        merged[res] = {"name": name, "src": src, "res": res, "source": "host", "is_new": is_new}
    return [merged[k] for k in sorted(merged)]


if __name__ == "__main__":
    print(f"基线: {BASE_REF} = {base_commit()}  {base_label()}")
    for t in collect():
        tag = "新增" if t["is_new"] else "替换"
        print(f"  {tag} [{t['source']:6s}] {t['res']:36s} <- {os.path.relpath(t['src'], ROOT)}")
    print(f"共 {len(collect())} 个")
