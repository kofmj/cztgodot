# 黑龙同人复刻 · Mod 制作指南（给 AI 用）

这份文档写给帮人给《轩辕剑肆·黑龙舞兮云飞扬》（下面简称黑龙）做 Mod 的 AI（也适合人看）。黑龙和苍之涛是同一个程序，Mod 的打包、密钥、事件写法、模型、`tweaks.json` 都和苍之涛一样，**这份文档只写黑龙不同的地方**，相同的部分直接引用 [mod_skill.md](mod_skill.md) 的章节。

格式以游戏端代码为准：通用部分看 `godot/scripts/mod_manager.gd` 开头的注释，黑龙专用的数据文件看 `godot/scripts/swd4/mod_swd4.gd`（`ModSwd4`）。这份文档跟代码不一致时，以代码为准。

---

## 0. 先弄清楚几件事

- **`mod.json` 必须写 `"target": "swd4"`。** 不写就是苍之涛的 Mod，黑龙里会显示「无法加载」；反过来黑龙 Mod 在苍之涛里也加载不了。一个 Mod 只能给一部游戏用。
- **黑龙的原版数据格式和苍之涛不同。** `items.json`、`monsters.json`、`battles.json`、`skills.json`、`characters.json`、`newgame.json`、`quests.json` 这七种文件按黑龙原版的记录解析，字段和苍之涛**不一样**（第 4 节）。照苍之涛的写法写，会被拒绝加载并提示哪个字段不能改。
- **黑龙的数值大多是现算的。** 怪物、队员的生命 / 攻防等不是存好的数，是按等级和 8 项属性系数用原版公式算出来的，所以 Mod 只能改等级和系数，不能直接写「生命 600」。
- **事件只能用黑龙原版事件里出现过的指令**（第 5 节）。苍之涛有、黑龙没有的指令，在黑龙里算不认识，整个 Mod 拒绝加载。
- **不支持的**：对白配音 `voice/`（配音是按苍之涛剧本做的）、`characters.json` 的 `map_act`（主角模型牵涉手持武器、表情、载具，还没逆向完）、机关术技能、武器 / 护具 / 饰品 / 法宝类物品。
- **不要往 Mod 里放原版游戏的台词、图片、模型**，需要原版的东西就用编号引用。

---

## 1. 准备环境

和 [mod_skill.md 第 1 节](mod_skill.md#1-准备环境) 一样，另外需要**黑龙的提取数据**：

- 发行版玩家：在游戏里选黑龙、提取完，提取目录在程序旁边的 `extracted_swd4/`（或用户数据目录里）。
- 开发机：按 README「轩辕剑肆·黑龙舞兮云飞扬」一节提取到 `extracted_swd4/`，并在 `godot/local_paths.cfg` 的 `[paths_swd4]` 里填好。

常用数据位置（都在 `extracted_swd4/game/` 下）：

| 文件 | 内容 |
|---|---|
| `names.json` | `people` 人物号 → 名字，`items` 物品号 → 名字，`maps` 地图号 → 地图名，`battlefields` 战场，`music` 音乐 |
| `maps.json` | 每张地图：`npcs` 原版 NPC（角色号、`act` 模型、`pos` 坐标、`event`）、`encounters` / `zones` 遇敌区域 |
| `events/*.json` | 原版事件：`events` 事件号 → 代码键，`codes` 代码键 → 指令列表。写事件时照抄格式最稳 |
| `battle.json` | `objs` 物品 / 怪物 / 技能记录（ObjData），`battlefields` 战场，`figtalk` 战斗脚本，`level_segments` 队员升级表 |
| `new_game.json` | 原版开局（金钱、物品、装备、技能） |

ObjData 记录的分类（`kind` / `sub`）：

| 分类 | 编号大致范围 | 说明 |
|---|---|---|
| 怪物 `kind 1`，`sub 110–118` | 几十到一千多 | 普通妖怪，可以当 Mod 怪物的底子 |
| 怪物 `sub 130` | | 人类 / 首领 / 剧情角色，不能当底子 |
| 一般物品 `kind 2`，`sub 201` | 3001–3198 | 恢复、永久加成类可以当底子 |
| 剧情物品 `sub 205` | 4101–4158 | 没有使用演出（`atk_id` 为 0）的可以当底子 |
| 武器 / 护具 / 饰品 / 法宝 `sub 202–204、206` | | 不开放 |
| 技能 `kind 3`：武术 `300`、奇术 `303`、绝技 `305` | 5001–5992 | 可以复制 / 修改（见 4.6） |
| 机关术 `sub 304` | | 不开放 |

常用地图号：12001 墨丘（大地图），12002 韩地，12003 齐地，12101 墨家据点，12103 洛阳城，12104 临淄城，12105 多毛国，12106 水鱼国，12108 下邳城。完整列表看 `names.json` 的 `maps`。

队员：黑龙队员槽 1 / 2 / 3 = 水镜 / 姬良 / 疾鹏（对应 ObjData 1 / 2 / 4）。事件里主角的角色号是 1。

---

## 2. 密钥

和苍之涛**完全一样**，同一把主密钥、同一个作者私钥、同一个 podtool，见 [mod_skill.md 第 2 节](mod_skill.md#2-密钥)。

---

## 3. Mod 文件夹结构

```
mods/作者.名字/
  mod.json            必须（要写 "target": "swd4"）
  preview.png         可选：工坊封面
  maps/<地图号>.json   可选：加 / 改 / 删 NPC，加遇敌
  events.json         可选：Mod 自己的事件
  overrides.json      可选：整段替换原版事件
  items.json          可选：自定义物品（黑龙格式）
  monsters.json       可选：自定义怪物（黑龙格式）
  battles.json        可选：自定义战斗（黑龙格式）
  quests.json         可选：任务（記載「事」页）
  skills.json         可选：新技能 / 改原版技能（黑龙格式）
  characters.json     可选：改队员（黑龙格式）
  newgame.json        可选：改开局（黑龙格式）
  models.json + models/*.glb   可选：自定义模型
  tweaks.json         可选：操作 / 画面微调
  fonts/ images/      可选：tweaks.json 用到的字体、图片
```

`voice/` 在黑龙里不用。

### 3.1 mod.json

```json
{
  "id": "yourname.swd4-npc-gold",
  "name": "水镜的盘缠",
  "version": "1.0.0",
  "author": "yourname",
  "target": "swd4",
  "game": "0.1.34",
  "description": "洛阳城新增一位老伯，和他说话得 9999 钱，只能领一次。"
}
```

`id` 的规则同 [mod_skill.md 3.1](mod_skill.md#31-modjson)：发布后不要改。

### 3.2 符号引用

写法和范围同 [mod_skill.md 3.2](mod_skill.md#32-符号引用mod-里的编号)：`@npc` / `@event` / `@flag` / `@item` / `@monster` / `@battle` / `@skill` / `@model`。换算出来的实际编号都在黑龙原版范围之外（黑龙原版最大：角色 11518、事件 324360、旗标 8108），不会冲突。

各文件里 N 的范围：

| 写法 | N |
|---|---|
| `@item:N`、`@monster:N`、`@skill:N`（新技能） | 1–255 |
| `@battle:N` | 1–63 |
| `@flag:N`（任务用的） | 1–999 |

---

## 4. 各文件格式

例子都来自仓库 `mods/swd4-*` 里能跑通的验收用例。

### 4.1 地图：`maps/<地图号>.json`

和苍之涛一样（[mod_skill.md 4.1](mod_skill.md#41-加-npcmaps地图号json)）：`npcs` 加 NPC，`npc_edits` 改 / 删原版 NPC，`encounters` 加遇敌。坐标、`act` 模型号查 `extracted_swd4/game/maps.json`。

```json
{"npcs": [{"id": "@npc:1", "name": "送盘缠的老伯", "act": 1017, "pose": 0, "facing": 0,
           "pos": [6700, 1076, 9900], "event": "@event:1", "ai": 0, "flags": 8224}]}
```

```json
{"npc_edits": [{"actor": 2160, "remove": true},
               {"actor": 2189, "name": "改过名的 NPC", "pos": [9812, 1076, 12400]},
               {"actor": 2158, "event": "@event:1"}]}
```

```json
{"encounters": [{"battle": "@battle:1", "weight": 20, "zones": []}]}
```

`encounters` 只能加到原版就有遇敌的地图（例：12001 墨丘）。

### 4.2 事件：`events.json` / `overrides.json`

格式、模板、`text` 指令的写法同 [mod_skill.md 4.2](mod_skill.md#42-事件eventsjson--overridesjson)。黑龙要注意：

- 主角是**水镜**，角色号 1。
- 得到东西的音效照验收用例用 `play_sound 23`（苍之涛是 527）。
- 只能用第 5 节列出的指令；参数不确定就去 `extracted_swd4/game/events/*.json` 搜同名指令，照黑龙原版的用法抄。
- `start_battle` 在黑龙里只有一个参数：战场号（Mod 战斗写 `"@battle:N"`）。

`mods/swd4-npc-gold/events.json` 是完整的「只给一次奖励」模板：开头 `if_flag_goto "@flag:1"` 判断领过没有，`script_begin` → `set_flag 8080` → 对白 → `add_money 9999` → `set_flag "@flag:1"` → `clear_flag 8080` → `script_end` → `end`。

`overrides.json` 的键是黑龙原版事件号，整段替换（例：`mods/swd4-e2-override` 改事件 2174）。

### 4.3 物品：`items.json`

```json
{"1": {"base": 3001, "name": "熊胆续命丹", "desc": "洪掌柜祖传的疗伤丹药。", "note": "单人【命】恢复 250",
       "price": 120, "fx_hp": 250},
 "2": {"base": 3011, "name": "清心露", "desc": "提神醒脑的露水。", "note": "单人【体】恢复 150，【灵】恢复 30",
       "price": 90, "fx_sp": 150, "fx_mp": 30}}
```

- 复制原版物品 `base`：分类、图标、使用演出、单人 / 群体、可用场合、复活照抄，只改下面这些字段。
- 能当 `base` 的：一般物品（`sub 201`）里的**恢复类或永久加成类**，以及**没有使用演出的剧情物品**（`sub 205`）。按编号写死逻辑的 3058、3071、3074、3075、3076、4155 不行。
- 能改的字段：`name`、`desc`、`note`（菜单里的效果说明），以及可选的 `name_tc` / `desc_tc` / `note_tc`（繁体；不写就用简体那份）；`price` 买价 0–65535（卖价是一半）；`fx_hp` / `fx_mp` / `fx_sp` 恢复量 0–9999（只收定值，**不收百分比**；剧情物品不能改）。
- 和苍之涛的区别：苍之涛用 `fx1` / `fx2` 数组，黑龙用 `fx_hp` / `fx_mp` / `fx_sp`，并多一个 `note`。
- 商店：事件 `open_shop` 的物品列表里写 `"@item:N"`。Mod 物品不进道具图鉴。

### 4.4 怪物、战斗、遇敌

`monsters.json`：

```json
{"1": {"base": 148, "name": "山贼黏怪", "desc": "跟着山贼混饭吃的黏怪。", "level": 8,
       "attr_coef": [100, 100, 75, 80, 75, 60, 35, 65], "spd": 16,
       "exp": 200, "money": 230, "res": [1, 2, 3], "drop": [100, 3001]}}
```

- `base`：黑龙原版怪物，`sub 110–118`，并且在某个原版战场里当过敌人。`sub 130`（人类 / 首领 / 剧情角色）不行。普攻、技能、AI、属性抗性、偷窃物照抄。
- 能改的字段：

| 字段 | 说明 |
|---|---|
| `name` / `desc` | 名字、说明 |
| `level` | 等级 1–99。生命、灵力、体力、攻防等**按等级和 `attr_coef` 用原版公式现算** |
| `attr_coef` | 8 项属性系数，8 个数，0–65535 |
| `spd` | 行动值增长 |
| `exp` / `money` | 被打倒时得到的经验、金钱 |
| `res` | [金属, 木材, 煤]，被打倒时得到的资源 |
| `drop` | [几率 %, 物品号]，胜利时按几率得到；物品可以写 `"@item:N"` |
| `counter` | 被打倒时 Mod 变量 N 加 1（同苍之涛 M10） |
| `model` / `poses` | 自定义战斗模型，见 4.8 |

- 和苍之涛的区别：**没有** `hp`、`mp`、`sp`、`atk`、`def`、`matk`、`mdef`、`hit`、`eva`、`mhit`、`meva`，写了会被拒绝；多了 `attr_coef`、`res`。
- Mod 怪物不能被收化，所以也不进「人」图鉴。

`battles.json`：

```json
{"1": {"base": 3, "enemies": [{"at": 0, "monster": "@monster:1"}, {"at": 1, "monster": 114}]}}
```

- 复制原版**普通战场**（场景、镜头、雾、战斗脚本），只换敌人；`at` 是原版战场第几个敌人的站位，不能超过原版的敌人数。
- 普通战场 = 战斗脚本里只有放音乐 / 开打 / 跑回合 / 结束这几种指令；剧情战不行。
- 事件里 `start_battle "@battle:1"` 开打；随机遇敌见 4.1 的 `encounters`。

### 4.5 任务：`quests.json`

```json
{"1": {"text": "◇替药铺掌柜收集三株草药", "accept": "@flag:901", "done": "@flag:951"}}
```

- 格式和苍之涛一样，但黑龙的记号是 **`◆` 主线 / `◇` 支线**（苍之涛是 ★ / ☆）。
- 显示在主菜单「記載」的「事」页，接在原版任务后面：`accept` 开、`done` 没开 → 「未完成任務」；`done` 开 → 「已完成任務」。
- 只能用本 Mod 的 `@flag`（1–999），`accept` 和 `done` 不能相同。「歷史相關」页不开放。

### 4.6 技能：`skills.json`

```json
{"1": {"base": 5101, "name": "墨家拳·改", "desc": "测试用新技能。", "note": "单人，武术攻击（mod）",
       "power": 400, "cost": {"sp": 25}},
 "5304": {"power": 350}}
```

- 键是 1–255 并写 `base`：新技能 `@skill:N`，复制原版技能（演出、范围、属性、状态照抄）。
- 键是原版技能号、不写 `base`：改原版这个技能。
- 能复制 / 修改的：武术 `300`、奇术 `303`、绝技 `305`，并且战斗里能用（不是各人的占位记录）、有招式演出。机关术 `304` 不开放。
- 能改的字段：`name`、`desc`、`note`（战斗技能表优先显示 `note`）、`power` 威力、`cost` 消耗 `{"hp", "sp", "mp", "juji"}`（`juji` 必杀值 0–100）、`fx_hp` / `fx_mp` / `fx_sp` 回复量（≤ 10000 定值，> 10000 上限百分比）。
- 和苍之涛的区别：可复制的分类不同（苍之涛是 201 / 202 / 203 / 305），回复量用 `fx_*` 而不是 `fx1` / `fx2`。
- 让队员学会：`characters.json` 的 `growth` 最后一列，或 `newgame.json` 的 `skills`，都可以写 `"@skill:N"`。

### 4.7 队员和开局：`characters.json` / `newgame.json`

```json
{"1": {"name": "小镜", "level": 5, "attr_coef": [60, 50, 10, 90, 80, 20, 20, 20],
       "growth": [[6, 10, 20, 0, 0, 0, 0, 0, 0, 5102]]}}
```

- 键是队员槽：`1` 水镜、`2` 姬良、`3` 疾鹏。
- 能改的字段：`name`、`desc`、`level` 开局等级 1–60、`attr_coef` 8 项属性系数（0–9999）、`growth`。数值按原版公式从等级和系数现算，**不能直接写生命、攻击等结果**。
- `growth` 每行 10 个数：`[等级 1–60, 8 项属性加值, 这一级学会的技能]`，只改写到的那几级，技能写 0 表示不学。（苍之涛是 14 列。）
- 不开放：`map_act`、经验表。

```json
{"money": 5000, "items": [3001, 3001, 3201], "skills": {"1": [5001, 5101, "@skill:1"]}, "party": [1, 2]}
```

- `newgame.json` 只能写 `money`、`items`、`equip`（`{"队员槽": [8 格]}`，0 = 空）、`skills`（`{"队员槽": [技能...]}`）、`party`（开局在队的队员槽）。
- 黑龙的「在队」就是旗标 1 / 2 / 4，`party` 会设这几个旗标。
- 只对新开的游戏生效。

### 4.8 自定义模型：`models.json`

和苍之涛一样（[mod_skill.md 4.8](mod_skill.md#48-自定义模型modelsjson--modelsglb)）。区别：怪物换战斗模型时，没指定动画的动作用**待机动作 24** 的动画（苍之涛是 14）；动作表照抄来源怪物，受伤是 27。验收用例 `mods/swd4-m9-model` 用了第三方模型，不随仓库分发。

### 4.9 操作和画面微调：`tweaks.json`

格式同 [mod_skill.md 4.10](mod_skill.md#410-操作和画面微调tweaksjson)。黑龙里：

- `field_menu.page`：`item` / `equip` / `qishu` / `jiguan` / `tianshu` / `jizai` / `system` 直达黑龙主菜单的物品 / 裝備 / 奇術 / 機關 / 天書 / 記載 / 系統；`status` 只打开主菜单。天书没开放时（原版旗标 9）会照原版提示「尚未啟動」。
- `damage_numbers`：黑龙没有金钱飘字，`money` 用不到。

例子：`mods/swd4-t1-tweaks/tweaks.json`。

---

## 5. 事件指令完整列表

只有这些指令能用（数据来自黑龙原版全部事件，游戏加载 Mod 时也是按黑龙提取目录里的事件现场核对的）。参数个数取自原版；含义不确定的，去 `extracted_swd4/game/events/*.json` 里搜同名指令，看原版怎么用。

| 指令 | 参数个数 | 原版用了几次 |
|---|---|---|
| `text` | 11 | 10798 |
| `window_color` | 4 | 10794 |
| `text_char_spacing` | 1 | 10794 |
| `text_line_spacing` | 1 | 10794 |
| `wait_text` | 1 | 10434 |
| `set_pose` | 2 | 8513 |
| `set_caption` | 1 | 4769 |
| `end` | 0 | 3566 |
| `set_expression` | 3 | 3232 |
| `script_end` | 0 | 2256 |
| `camera_mode` | 1 | 2190 |
| `camera_angle` | 4 | 2141 |
| `set_flag` | 1 | 2112 |
| `camera_distance` | 1 | 2095 |
| `clear_flag` | 1 | 2068 |
| `reset_move_speed` | 0 | 1800 |
| `play_sound` | 1 | 1703 |
| `fade` | 6 | 1650 |
| `camera_control` | 1 | 1589 |
| `script_begin` | 0 | 1518 |
| `hide_actor` | 1 | 1433 |
| `wait_anim` | 2 | 1287 |
| `camera_zoom` | 3 | 1280 |
| `if_flag_goto` | 2 | 1172 |
| `set_facing` | 3 | 1162 |
| `camera_target` | 3 | 1080 |
| `camera_target_actor` | 3 | 1071 |
| `add_actor_var` | 3 | 1047 |
| `camera_angle_speed` | 1 | 996 |
| `camera_distance_speed` | 1 | 984 |
| `camera_target_speed` | 1 | 981 |
| `look_at` | 3 | 954 |
| `show_actor` | 1 | 853 |
| `cutscene_end` | 0 | 837 |
| `cutscene_begin` | 0 | 832 |
| `goto` | 1 | 743 |
| `place_actor` | 4 | 680 |
| `nop` | 0 | 658 |
| `wait_move` | 1 | 535 |
| `clear_actor_flag3` | 1 | 522 |
| `change_map` | 6 | 520 |
| `add_wood` | 1 | 516 |
| `place_actor_map` | 5 | 508 |
| `camera_batch_begin` | 0 | 506 |
| `camera_batch_end` | 0 | 506 |
| `play_actor_action` | 3 | 498 |
| `wait` | 1 | 446 |
| `if_actor_var_ge_goto` | 4 | 416 |
| `walk_to` | 4 | 403 |
| `camera_nowait` | 0 | 379 |
| `add_metal` | 1 | 344 |
| `add_coal` | 1 | 329 |
| `set_actor_event` | 2 | 295 |
| `give_item` | 2 | 285 |
| `set_move_speed` | 1 | 277 |
| `heal_member` | 4 | 266 |
| `add_ani_on_actor` | 3 | 261 |
| `set_trigger` | 2 | 218 |
| `if_near_actor_goto` | 3 | 214 |
| `wait_ani` | 2 | 212 |
| `play_effect_at_actor` | 2 | 200 |
| `random_goto` | 1 | 194 |
| `play_music` | 5 | 165 |
| `fade_actor_alpha` | 4 | 162 |
| `move_to_follow_cam` | 5 | 159 |
| `call_event` | 1 | 156 |
| `camera_restore` | 0 | 151 |
| `menu_switch` | 1 | 134 |
| `set_actor_flag3` | 1 | 133 |
| `set_actor_flag_80` | 2 | 132 |
| `set_act` | 2 | 105 |
| `set_music_fade` | 1 | 101 |
| `actor_path_to` | 7 | 100 |
| `set_self_flag_66d` | 1 | 91 |
| `wait_camera` | 0 | 86 |
| `camera_wait` | 0 | 83 |
| `music_control` | 1 | 80 |
| `wait_turn` | 1 | 78 |
| `wait_actor_fade` | 1 | 77 |
| `set_map_music` | 5 | 67 |
| `set_actor_flag_1a8` | 1 | 64 |
| `start_battle` | 1 | 64 |
| `set_collision` | 2 | 63 |
| `set_anim_speed` | 2 | 54 |
| `set_0073_mode` | 0 | 51 |
| `set_camera_fov` | 1 | 43 |
| `camera_type` | 1 | 42 |
| `set_actor_flag_1000` | 2 | 40 |
| `if_actor_var_eq_goto` | 4 | 40 |
| `set_actor_ai` | 2 | 40 |
| `play_video` | 1 | 39 |
| `if_all_flags_goto` | 2 | 38 |
| `camera_eye_pos` | 3 | 33 |
| `open_save_menu` | 0 | 32 |
| `actor_move_to` | 6 | 30 |
| `if_money_ge_goto` | 2 | 29 |
| `if_not_flag_goto` | 2 | 27 |
| `set_actor_flag_200000` | 1 | 26 |
| `crossfade_speed` | 1 | 23 |
| `sub_money` | 1 | 22 |
| `set_actor_var` | 3 | 22 |
| `wait_crossfade` | 0 | 21 |
| `add_money` | 1 | 21 |
| `set_screen_color` | 3 | 20 |
| `set_event_active` | 1 | 20 |
| `take_item` | 2 | 19 |
| `open_shop` | 1 | 19 |
| `set_actor_scale` | 2 | 19 |
| `set_weapon_model` | 4 | 18 |
| `if_item_goto` | 3 | 15 |
| `if_actors_collide_goto` | 3 | 15 |
| `if_actor_stopped_goto` | 2 | 15 |
| `reset_frame_rate` | 0 | 10 |
| `artifact_exp_all` | 1 | 10 |
| `op_00c7` | 1 | 9 |
| `add_text_list` | 1 | 9 |
| `restore_view_state` | 0 | 8 |
| `set_ghost_move` | 2 | 7 |
| `nop_a7` | 0 | 7 |
| `set_move_params` | 5 | 7 |
| `return_to_title` | 0 | 6 |
| `add_monster` | 1 | 6 |
| `clear_actor_flag31` | 1 | 6 |
| `remove_monster` | 1 | 6 |
| `if_actor_var_le_goto` | 4 | 5 |
| `add_ani_move` | 9 | 5 |
| `set_actor_flag31` | 1 | 5 |
| `set_battle_countdown` | 8 | 4 |
| `sync_player_angle` | 0 | 4 |
| `screen_shake` | 1 | 4 |
| `learn_skill` | 2 | 3 |
| `if_monster_room_goto` | 1 | 3 |
| `set_actor_flag5` | 2 | 3 |
| `if_has_monster_goto` | 3 | 3 |
| `clear_actor_flag_1a8` | 1 | 2 |
| `save_view_state` | 0 | 2 |
| `set_reg0` | 1 | 2 |
| `close_text` | 1 | 2 |
| `player_free` | 1 | 2 |
| `camera_angle_mode` | 1 | 2 |
| `wait_signal_8f` | 3 | 2 |
| `set_path_speed` | 2 | 1 |
| `game_clear_save` | 0 | 1 |
| `nop_stub` | 0 | 1 |
| `camera_eye_mode` | 1 | 1 |
| `camera_distance_mode` | 1 | 1 |
| `turn_actor_by` | 3 | 1 |
| `add_actor_effect` | 3 | 1 |
| `remove_actor_effect` | 3 | 1 |
| `del_ani_wait` | 2 | 1 |
| `wait_flag_a83cec` | 0 | 1 |
---

## 6. 测试

黑龙要带 `--game=swd4`：

```sh
godot --path godot res://scenes/field.tscn -- --game=swd4 --mod=/绝对路径/mods/yourname.swd4-npc-gold --map=12103
```

- 加载结果的打印同 [mod_skill.md 第 6 节](mod_skill.md#6-测试)：失败打印 `MOD <id>: 原因`，比如「黑龙还不支持 …」「怪物 1 不能改字段 hp」「这是《轩辕剑外传·苍之涛》的 mod，不能用于本作」。
- 仓库自带的黑龙验收可以照着改（见 Makefile）：

| 命令 | 用例 | 验什么 |
|---|---|---|
| `make test-swd4-mod-m1` | `mods/swd4-npc-gold` | 加 NPC、领一次奖励、存读档 |
| `make test-swd4-mod-e2` | `mods/swd4-e2-override` | 改原版事件、改 / 删原版 NPC |
| `make test-swd4-mod-m6` | `mods/swd4-m6-items` | 自定义物品 |
| `make test-swd4-mod-m7` | `mods/swd4-m7-quest` | 任务 |
| `make test-swd4-mod-m8` | `mods/swd4-m8-battle` | 自定义怪物 + 战斗 |
| `make test-swd4-mod-m10` | `mods/swd4-m10-encounter` | 遇敌、打倒计数 |
| `make test-swd4-mod-e4` | `mods/swd4-e4-chars` | 改队员、开局、技能 |
| `make test-swd4-mod-t1` | `mods/swd4-t1-tweaks` | tweaks |
| `make test-swd4-mod-pod` | 临时打包 | `.pod` 在两部游戏间互不加载 |
| `make test-swd4-workshop` | 临时 mod | 黑龙工坊界面 |

自查清单（在 [mod_skill.md 第 6 节](mod_skill.md#6-测试) 的清单之外）：

- [ ] `mod.json` 写了 `"target": "swd4"`
- [ ] 没有用苍之涛格式的字段（`fx1` / `fx2`、怪物的 `hp` / `atk`、成长表 14 列……）
- [ ] 只用了第 5 节里的指令
- [ ] 没有 `voice/`、`map_act`

---

## 7. 打包成 .pod、在游戏里启用

打包同 [mod_skill.md 第 7 节](mod_skill.md#7-打包成-pod)。

安装：黑龙标题 → 系統設定 → 同人設定 → 创意工坊 → 打开 mod 文件夹（`user://swd4/mods/`），把 `.pod` 放进去，回工坊按 R / F5 刷新，选中后 Enter 启用（新放进来的默认不启用），重新开始或读取游戏后生效。启用列表存在设置的 `[mods_swd4]` 节，和苍之涛的 Mod 互不影响。

也可以用工坊编辑器（`make editor-run`）新建方案时选黑龙：编辑器只管 `mod.json` 基础信息和打包 `.pod`（会自动写 `"target": "swd4"`），`events.json`、`maps/*.json` 等内容文件手写放进方案目录，保存时原样保留。

---

## 8. 和苍之涛对照

| | 苍之涛 | 黑龙 |
|---|---|---|
| `mod.json` `target` | `"czt"` 或不写 | `"swd4"` |
| mod 文件夹 | `user://mods/` | `user://swd4/mods/` |
| 设置节 | `[mods]` | `[mods_swd4]` |
| 主角（事件角色号 1） | 车芸 | 水镜 |
| 队员槽 1 / 2 / 3 | 车芸 / 嬴诗 / 桓远之 | 水镜 / 姬良 / 疾鹏 |
| 物品恢复量 | `fx1` / `fx2` 数组，支持百分比 | `fx_hp` / `fx_mp` / `fx_sp`，0–9999 定值 |
| 怪物数值 | 直接写 `hp`、`atk` …… | 只能写 `level` + `attr_coef`，现算 |
| 可复制的技能分类 | 201 / 202 / 203 / 305 | 300 / 303 / 305 |
| 成长表一行 | 14 列 | 10 列 |
| 任务记号 | ★ / ☆ | ◆ / ◇ |
| 怪物待机动作 | 14 | 24 |
| 对白配音 | 支持 | 不支持 |
| `map_act` | 支持 | 不支持 |
| 工坊编辑器 | 可视化编辑 + 打包 | 只管基础信息和打包 `.pod`，内容文件手写 |
