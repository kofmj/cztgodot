# 便携 + 上游修复合并处理指南（补丁产物改造）—— 项目更新后的处理

> 适用场景：上游发行包 / 「懒人补丁包.exe」更新后，需要重新让 `game\` 满足
> "整个文件夹拷到任意机器、双击 `czt.exe` 即用"（存档 / Mod / 设置 / 音频目录全便携，
> 不依赖 APPDATA、不使用目录联接），**同时保住上游 PR 对 battle/main_menu 等被补丁
> 整替脚本的修复**。
> **项目更新后在新对话中处理本问题时，直接按第 4 节流程执行即可。**

---

## 1. 结论（TL;DR）

第三方「懒人补丁包」整替 14 个脚本字节码、且基于旧版 main 编译——上游新修复只要涉及
这 14 个脚本，打完补丁就在运行时被覆盖。现在有三套处理路线：

**路线 P（当前主用，推荐）—— 运行时补丁 pck，不碰主 pck：**
- 主 `czt.pck` 保持"上游源码 + 本仓库新增脚本"的**纯净导出**（`make win` 直接产物，不注入任何东西）。
- 我们改过的 17 个脚本编译成**独立补丁包** `patches/czt-patch.pck`（约 600 KB），
  由 `boot.gd` 在启动最早期 `load_resource_pack(..., true)` 叠加。
- 上游更新时**只换主 pck，`patches/` 原样留着继续生效**；我们日常改脚本只重出 600 KB 补丁。
- 构建：`make win`（主 pck）+ `make patch`（补丁），两步互不覆盖。
- 限制：主 pck 必须含 `boot.gd`（挂载代码），所以**不能直接拿上游官方 pck 用**，要用我们导出的。
- 细节见第 4 节「路线 P」；验证看日志 `[PATCH] 已叠加` + `MODS [...]` 正常。

**路线 V（备选，保留）—— vendor 源码合并 + 整替注入：**
- 补丁作者的全部改动（约 1600 行）已**源码级并入 `vendor/lazy-patch/`**（14 个 .gd，
  在上游含 PR #14/#15 + 本仓库便携改动的基础上逐函数合入作者特性）。
- 构建 `make win` → `tools/build_vendor_pck.py`：编译 vendor 的 14 个 .gd 整替回 pck。
- 上游更新 = 正常 `git merge`；若新 diff 命中这 14 个文件，**按第 4 节 V① 的三方合并流程**
  重同步 vendor（`git merge-file`，比 `tools/apply_author_hunks.py` 逐段套用可靠得多）后重编。
- 完整性证明：`vendor/lazy-patch/MANIFEST.txt` 记录 14 个文件"编译→反编译"与发行版
  pck 反编译**语义等价**；运行时 17 项特征断言全过（见第 4 节 V 流程）。
- 署名与规则见 `vendor/lazy-patch/NOTICE.md`。`godot/scripts/` 保持上游干净，PR 可正常提。
- **当前基线：上游 0.1.38 / build 40**（2026-12-10 重同步，见 4.6 节记录）。

**路线 B（回退，历史方案，工具仍在）—— 字节码手术：**
若某版补丁作者改动太大不便并进 vendor，可回退到"反编译补丁产物 → 改 → 重编译 → 注回"
（工具链实测 GDRE v2.7.4 原样往返字节一致）：
1. 便携 Mod 路径：`tools/make_portable_mods.py` —— `mod_manager` 的
   `const ROOT := "user://mods"` → `Portable.path_in("mods", "user://mods")`。
2. 上游修复合入补丁：`tools/merge_pr_items.py` —— PR #15（battle/main_menu）+
   PR #14（menu_tianshu）函数级拼接。
3. 流水线：打官方补丁 → make_portable_mods.py → merge_pr_items.py。

> 下面第 2 节背景对两条路线都成立；第 4 节「V 流程」是新主用流程，「B 流程」为字节码回退。

## 2. 背景与原理

### 2.1 问题

第三方「懒人补丁包.exe」是 .NET 补丁器，会**整体替换 14 个脚本的字节码**
（`game` / `title` / `mod_manager` / `hd_textures` / `field` / `battle` 等）。
补丁版 `mod_manager.gdc` 把 Mod 目录写死为常量 `user://mods`（= APPDATA），
导致拷贝到新机器后 Mod 落在 APPDATA、识别不到游戏文件夹里的 `packs/`。

### 2.2 补丁整替清单（实测 cmp_pck.py，v22 = 14 个脚本）

`game / title / mod_manager / hd_textures / fx / field/dialog / field/field /
field/field_actor / field/main_menu / field/menu_jizai / field/menu_tianshu /
field/minimap / battle/battle / battle/battle_hud`

**上游 PR 只要动这 14 个文件，运行时就会被补丁覆盖**（例：PR #15 动了 battle/main_menu，
state.gd 不在清单所以它的修复不受影响）。处理办法 = merge_pr_items.py 的函数级拼接；
拼接前先 diff 补丁版 vs 旧官方反编译，确认作者自有改动与 PR 改动函数不重叠（PR #15 已核：
battle 作者加的是物理插值/遮挡物/调试 HUD，main_menu 作者改动不涉及 PR #15 的 5 个函数）。

### 2.3 便携架构（v3 + 路线 A）

| 数据 | 机制 | 宿主是否被补丁替换 |
|---|---|---|
| 存档 / 认识度 | `state`/`fame` 脚本直接经 `Portable.path_in()` 写 `<程序目录>\userdata` | 否（补丁清单不含 state/fame/boot/portable） |
| 设置 settings.cfg | `Boot` autoload（排 `Game` 前）启动最早期 `Portable.sync_settings()` 双向同步（新者胜） | `game.gd` 被替换，但路径固定 `user://settings.cfg` 改不了 → 用同步兜底 |
| 原版音频 game_dir | `Portable.heal_game_dir()` 启动时自动把 `<程序目录>\orig` 写进设置（仅缺失/无效时） | 补丁版 game.gd 无 orig 回退逻辑 → 由 Boot 补 |
| **Mod 目录** | **路线 A：直接改补丁版 `mod_manager.gdc` 的 ROOT 为 `Portable.path_in("mods", "user://mods")`** | 是 → 所以改补丁产物本身 |
| logs / shader_cache | 留在系统目录（引擎 `_ready` 前就持有，挪不动，也无需挪） | — |

关键文件：

- `godot/scripts/portable.gd` — `class_name Portable`：root 检测（程序旁有 `orig/` 即便携）、
  `path_in()`、`sync_settings()`、`heal_game_dir()`。
- `godot/scripts/boot.gd` — autoload `Boot`，只做 `sync_settings()` + `heal_game_dir()`。
- `tools/make_portable_mods.py` — 便携 ROOT 注入（pck 提取 → 反编译 → 替换 ROOT →
  重编译 → `--pck-patch` 注回）。
- `tools/merge_pr_items.py` — 上游 PR 修复合入补丁字节码（同一流水线；当前含 PR #15 的
  5 处 battle/main_menu 拼接）。**上游新 PR 若动 2.2 清单内文件，就在这里加块**：
  `git diff origin/main..<PR>` 逐函数抄成 (旧块 → 新块)，锚点必须在补丁反编译文本中唯一。
- `tools/cmp_pck.py` — 比对两个 pck 的条目差异 = 补丁器实际替换清单（补丁换版本时先用它核对）。
- **`vendor/lazy-patch/scripts/*.gd`** — 14 个脚本的合并版源码（上游 + PR#14/#15 + 便携 +
  作者特性）；`NOTICE.md` 署名，`MANIFEST.txt` 等价性记录。
- **`tools/build_vendor_pck.py`** — 路线 V 构建：编译 vendor 14 个 .gd → `--pck-patch`
  整替回 pck（一步取代 ②③④）。`--check` 只编译不写回。
- **`tools/apply_author_hunks.py`** — 把「上游新 diff（旧反编译 vs 新反编译）」自动套到
  vendor 源码（上下文逐步扩展定位；无法自动套的 hunk 列清单，人工处理）。用于上游更新后维护 vendor。
- **`tools/unpack_patch.py`** — 从 pck 解包 14 个 .gd 源码快照 + 无损重出闸标注（取证 / 维护辅助）。
- 工具链：`D:\AI\Work\test\tools-bin\gdre\`（GDRE Tools v2.7.4 / gdsdecomp）。

### 2.3 为什么无损性重要

`mod_manager.gdc` 是 GDSC 字节码（zstd 压缩，bytecode ver 101，对应 Godot 4.7.2）。
只有在「不改代码原样往返 = 字节完全一致」的前提下，替换一行后重编译的产物才可信。
实测 GDRE v2.7.4 + `--bytecode=4.7.2` 对本发行是 BYTE-IDENTICAL；
`make_portable_mods.py` 每次运行都先做这个自检，版本不匹配时直接拒绝修改，不会悄悄改坏补丁。

## 3. 已验证的事实与坑（勿重复踩）

- **Godot API**：`OS.set_user_data_dir` 不存在；`._sc_` 自包含模式对导出游戏无效；
  `use_custom_user_dir` 只接受 app_userdata 子目录名且运行时改无效；
  取 mtime 唯一可用的是 `FileAccess.get_modified_time`（静态方法）；
  `DirAccess.is_link` 对 Windows junction 返回 true（4.7.2 实测）。
- **旧 junction 方案已退役**：user:// 根目录联接 + RESTART 不可行（引擎 `_ready` 前已持有
  `user://logs`；headless 沙箱 `create_process` 子进程不执行；`--log-file` 不生效）。
  曾改用 mods 子目录 junction，路线 A 落地后彻底移除。
- **GDRE CLI 坑**：`--path` 必须空格分隔（`--path=` 拒绝）；选项值不能含反斜杠
  （脚本内统一 `replace("\\","/")`）；反编译/编译输出按 **cwd** 解析 `res://`，
  必须 `cwd=工作目录`；`--pck-patch` 注回需 `--pck-version=4 --pck-engine-version=4.4.0`
  （索引带 sha256 字段须 4.5+ 引擎写回，gdRE 内置 4.8 满足）。
- **单文件反编译检查**会出现 `Identifier not found: Game` 假象——是 autoload 单例不在
  检查上下文所致，对照组已证明与改动无关，忽略即可。
- **补丁容器格式**：懒人补丁包内嵌 `.text` 中 `[path\0 | u32 长度 | GDSC blob]`；
  补丁作者本版本只加了 skins 系统、未动路径逻辑，与本项目改动无冲突。
- 中文路径建联接需 `chcp 65001` 的 UTF-8 bat（`Portable._make_link` 仍保留该函数，
  但发行流程已不使用 junction；`portable_subdir()` 为遗留接口，boot.gd 不再调用）。
- **无损性只对「补丁版字节码」成立**：gdRE 往返对官方自编译的 .gdc 不保证字节一致
  （差异可达数万字节）。两个工具都必须跑在**打完懒人补丁的 pck** 上，顺序不可颠倒，
  也不能对着未打补丁的发行 pck 跑（自检会拒绝，这是特性不是故障）。
- **字节码明文不能用作合并特征**：新增标识符（`add_status` 等）经 zstd 前缀复用压缩后
  在明文里不可见。合并结果验证必须"重编译 → 再反编译 → 行级断言"（merge_pr_items 已内置）。
- 合并块幂等：apply_blocks 以"锚点不在且目标在"判已合并，重跑安全；作者日后若把补丁
  基于含 PR 的新 main 重编，PR_MARKS 检测到特征自动跳过对应文件。

## 4. 项目更新后的处理流程（新对话按此执行）

前提：`D:\AI\Work\test\tools-bin\gdre\`（GDRE v2.7.4）与项目 venv 的 `zstandard` 可用。
（用 `cztgodot\.venv\Scripts\python.exe` 跑，PATH 里裸 python 没有 zstandard。）

### 路线 P —— 运行时补丁 pck（当前主用）

```text
P① make win
    → out/win/czt.pck 是「上游源码 + boot/pad/portable/guide_panel」的纯净导出, 不含任何注入。
    拷入 game\czt.pck (回滚点: 先 copy 一份 czt.pck.beforepatch_<日期>)。

P② make patch   (= tools/make_patch_pck.py <GDRE> out/patch/czt-patch.pck --godot=<引擎>)
    编译 17 个脚本成 .gdc, 用 PCKPacker 打成 patches/czt-patch.pck:
      14 个 vendor/lazy-patch (懒人补丁作者改动) + pad.gd + portable.gd + field/guide_panel.gd
    路径必须是 res://scripts/xxx.gdc, 与主 pck 条目一字不差, 否则覆盖不上。

P③ 拷入 game\patches\czt-patch.pck。游戏启动即叠加, 日志打印 [PATCH] 已叠加 czt-patch.pck。

P③' 想只要一个 pck (离线合并, 发行包默认走这条):
    python tools\apply_patch_pck.py <GDRE目录> game\czt.pck out\patch\czt-patch.pck
    把补丁里 17 个 .gdc 真的写进主 pck (GDRE --pck-patch 逐个注入, 约 1 分钟),
    原 pck 自动备份成 czt.pck.orig。产出的 pck 单独拷进游戏目录就能用, 不需要 patches 目录。
    两种方式游戏行为完全一致; 合并后再放 patches 也只是同内容覆盖一次, 无害。

P④ 验证:
    - 日志有 [PATCH] 已叠加 + MODS ["..."] 正常 (mod_manager 被替换 → ROOT 走 Portable 才找得到 mods)
    - 反编译补丁 pck 做 16 项特征断言 (见 V④ 清单; tools/unpack_patch.py 直接吃补丁 pck)
    - 删掉 patches\ 目录再启动 = 纯净上游行为 (回退/对照用)

上游更新时:
    git merge origin/main → 命中 vendor 14 文件则按 V① 三方合并 → make win + make patch 重出两件套。
    用户侧只需替换 czt.pck; patches\czt-patch.pck 在补丁重出前也照常生效 (它按路径覆盖, 与主 pck 内容无关)。
```

**为什么挂在 `boot.gd` 的 `_init` 里（关键坑，实测）**：
- `_ready` → 太晚：整棵 autoload 树就绪才触发，Game/Mods/Pad 的脚本早已加载并缓存，
  补丁只对之后加载的场景脚本生效（title 变了、MODS 没变）。
- `_enter_tree` → 仍然太晚：实测同上（引擎在 add_child 之前就 load 了整批 autoload 脚本）。
- `_init` → 有效：`Boot.new()` 时执行，早于 Game 的 load。实测 `MODS [PATCH]` 与
  `TITLE [PATCH]` 同时出现，autoload + 场景脚本全部被替换。
- 推论：**`boot.gd` 必须留在主 pck**（它正在运行，补丁换不掉自己），且必须是第一个 autoload。

**为什么不用 `override.cfg` 注入 boot（让官方 pck 也能用）**：
`override.cfg` 的 autoload 只认 `res://`（在 pck 里，官方 pck 没有 boot）或 `user://`（= APPDATA，
破便携），且导出用 `script_export_mode=2`，发行模板没有 GDScript 编译器，**加载不了明文 .gd**。
所以「官方 pck + 外置 boot」这条路走不通，主 pck 只能由我们导出。

### 路线 V —— vendor 源码合并（备选 / 回退）

```text
V① 仓库侧先合上游：git fetch origin; git merge origin/main (或 git fetch origin pull/N/head:prN; git merge prN)。
    若上游新 diff 命中 vendor 的 14 个文件 → 三方合并重同步 vendor（不要用 apply_author_hunks 逐段套，
    63 段里会有 20+ 段定位失败；git merge-file 的 22 个冲突块全是真语义冲突，可逐个裁决）：
      对每个命中文件（vendor 是 CRLF、上游是 LF，先统一成 LF）：
        git show <旧基线>:godot/<f> | tr -d '\r' > base
        git show origin/main:godot/<f> | tr -d '\r' > new
        tr -d '\r' < vendor/lazy-patch/<f> > mine
        git merge-file -p --diff3 mine base new > merged
     逐个解决 <<<<<<< 冲突块，写回时换回 CRLF。
    裁决原则：① 作者特性一律保留；② 上游已自行实现同一功能的，采用上游（例 0.1.38 的 TianshuRebirth
    逐地址逆完 420 行，取代本仓库 PR #14 的 TianshuProd 简化版）；③ 便携改动叠加在上游新接口上
    （`Portable.path_in(<名>, Game.user_path(<名>))`）；④ 上游新增的 GameProfiles 节名 / 场景名等
    抽象照抄，不要保留旧的硬编码。
    没命中 14 文件（state/fame/tianshu_prod 等）→ 源码合码即可，vendor 不动。

V② make win 重出 exe+pck（用合并后的分支源码；含 boot/portable/state/tianshu_prod 等原生修复）
    → czt.exe 拷入 game\；czt.pck 留作 V③ 的输入。回滚点：
      copy game\czt.pck  game\czt.pck.beforevendor_<日期>   （只保留一份最新的）

V③ 一次注入（取代打补丁器三步）：
    python tools\build_vendor_pck.py D:\AI\Work\test\tools-bin\gdre game\czt.pck
    - 先加 --check 只验证 14 个 .gd 全部能编译 + 回读函数在位（不写回）。
    - 报"回读缺函数"= 该 .gd 语法/结构问题，看编译日志修 vendor 文件。

V④ 内容级验证（从最终 pck 反编译看行，17 项特征断言全过）：
    PR#14: tianshu_prod 原生 REBIRTH_TIERS/egg_item + menu_tianshu 转生台/蛋数/提示；
    PR#15: battle 状态位4处 + main_menu 道具修复5处；
    作者特性: battle physics_interpolation+遮挡剔除 / 宽屏 _R / QUIT_OPTS 三选项+回主菜单 /
      皮肤 skin_bytes / 自动剧情 auto_story / minimap _restore_center+目标 / vsync+fps 设置 /
      field_actor PI / dialog 配音同步 vbusy / title 全屏复选框同步；
    便携: mod_manager ROOT = Portable.path_in。

V⑤ 端到端：同 B⑥（删 APPDATA mods 残留 → 冒烟两次启动 0 SCRIPT ERROR → MODS 从
    userdata\mods 加载 → 游戏内核对 PR 项）。
```

维护要点：
- 上游 PR 命中 14 文件是**唯一**需要动 vendor 的情况；其余一律 git merge + make win 直接生效。
- `vendor/lazy-patch/MANIFEST.txt` 每次上游大版本更新后重生成一次（脚本见 NOTICE），
  确认"vendor 编译 vs 参考 pck 反编译"仍语义等价。
- vendor 内作者改动都带 `[懒人补丁]` 标注，与上游/便携代码可区分。

### 4.6 三方合并的坑（0.1.33 → 0.1.38 实测）

- **换行符**：`vendor/lazy-patch/scripts/**` 是 CRLF，上游 `godot/scripts/**` 是 LF。不先统一，
  `diff` 会把整个文件算成差异（battle.gd 报 8942 行差异，实际作者改动只有 253 行）。
- **同名函数重复**：`git merge-file` 只在同位置冲突；上游**新增**一个与作者已有的同名函数
  （如 0.1.38 给 `game.gd` 加了「鼠标动了退出键盘模式」的 `_input`，作者也有一个 Alt+Enter 全屏的
  `_input`）时不会报冲突，结果是两个 `_input` 并存 → `Parse Error: Function "_input" has the same
  name as a previously declared function`。合并后必须扫一遍**同缩进层**的重名函数：
  按 `^(\t*)(?:static )?func (\w+)` 分组，同名同层就是真重复（不同缩进层 = 内嵌类，正常）。
- **上游删/改的符号**：作者曾整体删掉宽屏居中那套（`_corner()` / `Game.ui_warp()`），
  改成自己的 `corner` CanvasLayer + `_scroll_pos()`。三方合并若保留了上游引用这些已删符号的新行，
  会直接编译失败。裁决时以"作者的这套是否还在"为准，别再补回上游的旧写法。
- **启动多了一层**：0.1.38 起 `GameProfiles` 里苍之涛和黑龙都是 `ready: true`，
  `GameProfiles.selectable().size() > 1` → 启动先进 `scenes/launcher.tscn`（选游戏画面）。
  冒烟必须带 `--game=czt` 才直接进标题。
- **用户参数位置**：导出 exe 的 `OS.get_cmdline_user_args()` 只认 `--` **之后**的参数。
  `czt.exe --game=czt` 无效（会被当成引擎参数丢掉），要写 `czt.exe --log-file x.log --fixed-fps 30
  --quit-after 700 -- --game=czt --bg --no-encounter`。引擎参数在前，游戏参数在后。
- **导出 exe 不支持场景路径覆盖**：`czt.exe res://scenes/field.tscn` 直接
  `Scene path was specified on the command line, but this Godot binary was compiled without support
  for path overrides`。所以攻略面板 / 地图内功能只能**用编辑器跑**验证：把 vendor 的 14 个 .gd
  临时拷进 `godot/scripts/`（同名整替，正是 pck 里跑的那份代码），跑完 `git checkout --` 还原。
- **懒加载脚本的语法错抓不到**：`--headless --quit` 只会实例化 autoload（game/boot/state/mods），
  `battle.gd` / `dialog.gd` 这类要进战斗/开对话框才加载，语法错不会暴露。
  真正的编译闸是 `build_vendor_pck.py --check`（14 个文件全部过 gdRE 编译 + 回读函数）。

### 路线 B —— 字节码手术（回退：仅当 vendor 无法及时跟进某版补丁时用）

```text
① 仓库侧先合上游：git fetch origin; git merge origin/main (或对应 PR ref)；
   make win 重出 czt.exe + czt.pck（boot/portable 等源码改动走 exe/pck 正常导出）
   → 拷入 game\（回滚点只保留一份最新的 beforepatch_*）

② 对新版发行 pck 双击运行 懒人补丁包.exe（或上游给出的新补丁器）
   补丁器换新版本时先用 tools/cmp_pck.py 比对新旧 pck，核对 2.2 替换清单是否变化；
   清单扩大了（新动到上游 PR 的文件）→ 需给 merge_pr_items.py 补对应块

③ 无损自检（只验证工具链与本发行是否匹配，不写回）：
   python tools\make_portable_mods.py D:\AI\Work\test\tools-bin\gdre game\czt.pck --check
   python tools\merge_pr_items.py    D:\AI\Work\test\tools-bin\gdre game\czt.pck --check
   - 通过 → 继续 ④
   - 失败（往返字节不一致）→ 停止。说明 GDRE 版本或补丁字节码与发行不符，
     需先对齐 GDRE / --bytecode 版本，不要强行修改。

④ 注入（顺序固定：先便携 ROOT，再 PR 合并；两脚本可重复跑、幂等）：
   python tools\make_portable_mods.py D:\AI\Work\test\tools-bin\gdre game\czt.pck
   python tools\merge_pr_items.py    D:\AI\Work\test\tools-bin\gdre game\czt.pck
   - make_portable_mods 报「没找到 ROOT 行」→ 补丁结构已变：反编译 mod_manager.gdc
     核对新写法，更新 ROOT_RE/NEW_ROOT 后重跑。
   - merge_pr_items 报「锚点出现 0/多次」→ 对应 PR 的锚点函数被补丁作者动过：
     反编译该脚本人工核对，更新对应块后重跑。
   - 报「补丁已含 PR #15, 无需合并」→ 作者补丁已基于新 main，正常现象。

⑤ 内容级验证（从最终 pck 反编译回来看行）：
   PR #15 五处在 battle/main_menu、mod_manager ROOT = Portable.path_in、
   补丁作者自有特性（如 battle 的 physics_interpolation）仍在。
   （merge_pr_items 注回前已自动做过行级断言，这步是独立复核。）

⑥ 端到端验证：
   1. 删除 %APPDATA%\<游戏名>\mods（旧联接或残留）
   2. 双击 czt.exe（或无头冒烟：czt.exe --write-movie 跑 ~25s 看日志）
      → PORTABLE game_dir / MODS [...配音包...] / TITLE screen entered；无 SCRIPT ERROR
      （--write-movie 在 Windows 下报一次 "Can't find movie writer: nul" 属正常，忽略）
   3. 确认 %APPDATA%\<游戏名>\ 不再出现 mods 目录
   4. 再启动一次（幂等性）；拷贝整个 game\ 到空目录/另一台机器重复验证
   5. 游戏内核对 PR #15：地图吃状态药真解除异常状态、神兵令蓄劲+、属性药加对字段、
      装备页上限显示含装备加成
```

## 5. 判定边界

- 便携判定 = 程序（或编辑器工程上级目录）旁**存在 `orig/`**。没有 `orig/` 时
  `Portable.root == ""`，`path_in()` 返回原 `user://` 路径、Boot 全部空操作——
  与官方单机安装行为完全一致。
- 上游补丁更新本身**不需要**重新发明方案：只要 ③ 自检通过，重跑 ②④ 即可；
  自检失败或锚点匹配失败才需要人工介入（见 ③④ 的失败分支）。
- **不在 2.2 清单里的文件**（state/fame/boot/portable/dialog 之外的 field 多数脚本等）：
  上游修复经 ① 的源码合码 + make win 直接生效，无需字节码合并。
- **在清单里但没有对应合并块的 PR**：会被补丁静默覆盖。所以每次上游有合并的 PR，
  若其 diff 涉及 2.2 清单文件，就要给 merge_pr_items.py 加块（这是硬约束，不是可选项）。
