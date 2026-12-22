# 轩辕剑外传·苍之涛 资源提取 / 同人复刻
# 用法: make help
# 游戏目录只读, 绝不修改。换机器时: make GAME=/path/to/轩辕剑4外传苍之涛 ...

GAME   ?= /Volumes/Users/kingsearch/Desktop/czt/轩辕剑4外传苍之涛
OUT    ?= extracted
GODOT  ?= /Applications/Godot-stable.app/Contents/MacOS/Godot
ESRGAN ?= $(HOME)/Downloads/realesrgan-ncnn-vulkan-20220424-macos/realesrgan-ncnn-vulkan
HD_OUT ?= $(OUT)_hd
UHD_OUT ?= $(OUT)_4k
# make start HD=1 用高清素材, HD=0 用普通素材; 不写则按游戏里的设置 (默认普通)
HD     ?=
HD_ARG := $(if $(filter 1,$(HD)),--hd,$(if $(filter 0,$(HD)),--sd,))
VENV   := .venv
# Windows 的 venv 在 Scripts/, macOS/Linux 在 bin/
PY     := $(if $(wildcard $(VENV)/Scripts/python.exe),$(VENV)/Scripts/python.exe,$(VENV)/bin/python) -I
T      := tools
# GDRE 工具链 (反编译/编译 .gdc, 打补丁 pck 用); 默认放在仓库同级 tools-bin/gdre
GDRE   ?= ../tools-bin/gdre

# 产物的「代表文件」: 存在且比依赖新就不重做
TEXTURES := $(OUT)/textures/.done
UI       := $(OUT)/ui/index.json
MODELS   := $(OUT)/models/models_index.json
SCENES   := $(OUT)/scenes/.done
TEXT     := $(OUT)/text/maps.json
SCENEMAP := $(OUT)/scene_map.json
LEVELS   := $(OUT)/levels/levels_index.json
STATS    := $(OUT)/stats/monsters.json
MUSIC    := $(OUT)/text/music.json
SCRIPTS  := $(OUT)/scripts/coverage.json
PSEUDO   := $(OUT)/scripts/pseudo/.done
AI       := $(OUT)/scripts/battle/AI/.done
VIDEOS   := $(OUT)/video/.done
PREVIEW  := $(OUT)/preview/skills.json
EFFECTS  := $(OUT)/effects/effects.json
STORY    := $(OUT)/story/index.html
VALIDATOR := $(T)/validate/node_modules/.package-lock.json

.DEFAULT_GOAL := help
.PHONY: win-lite help setup all assets data scripts textures ui models scenes text scene-map levels stats music \
        disasm pseudo ai game-data story story-open autoplay demo-video hd hd-video video validate start preview preview-data effects godot godot-import godot-shot check-game check-godot clean clean-godot

help: ## 显示所有命令
	@echo "游戏目录: $(GAME)"
	@echo "输出目录: $(OUT)"
	@echo
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-13s %s\n", $$1, $$2}'

# ---------------- 环境 ----------------

setup: $(VENV)/.ok ## 创建 Python 虚拟环境并安装依赖

$(VENV)/.ok:
	python3 -m venv $(VENV)
	$(VENV)/bin/pip install -q pillow numpy opencc-python-reimplemented
	@touch $@

check-game:
	@test -d "$(GAME)/Model" || { echo "找不到游戏目录: $(GAME)  (用 make GAME=... 指定)"; exit 1; }

# ---------------- 总目标 ----------------

all: assets data scripts ## 全部提取 (贴图、界面、模型、场景、文本、关卡、数值、脚本)

assets: textures ui models scenes ## 美术: 贴图 + 2D 界面 + 模型 + 场景

data: text scene-map levels stats music ## 数据: 文本、关卡、数值、音乐表

scripts: disasm pseudo ai ## 脚本: 反汇编 + 伪代码 + AI 人话

# ---------------- 美术 ----------------

textures: $(TEXTURES) ## 贴图 → PNG (~30s)
$(TEXTURES): $(T)/tex2png.py $(T)/lzo1x.py | setup check-game
	$(PY) $(T)/tex2png.py "$(GAME)" $(OUT)/textures
	@touch $@

ui: $(UI) ## ACT/*.tsw 2D 界面/立绘/图标 → PNG (~30s)
$(UI): $(T)/tsw2png.py $(T)/tex2png.py | setup check-game
	$(PY) $(T)/tsw2png.py "$(GAME)" $(OUT)/ui

models: $(MODELS) ## 角色/道具/法术模型 → GLB (~2min)
$(MODELS): $(T)/batch_export.py $(T)/ply2gltf.py $(T)/ply.py | setup check-game
	$(PY) $(T)/batch_export.py "$(GAME)" $(OUT)/models

scenes: $(SCENES) ## 场景 WLD → GLB (~20s)
$(SCENES): $(T)/wld2gltf.py $(T)/wld.py $(T)/ply2gltf.py $(T)/scene_anim.py | setup check-game
	$(PY) $(T)/wld2gltf.py "$(GAME)" $(OUT)/scenes
	@touch $@

# ---------------- 数据 ----------------

text: $(TEXT) ## 对白、任务、物件、地图、战场 → JSON/简体文本
$(TEXT): $(T)/extract_text.py | setup check-game
	$(PY) $(T)/extract_text.py "$(GAME)" $(OUT)/text

scene-map: $(SCENEMAP) ## 关卡地图 ↔ 场景模型配对
$(SCENEMAP): $(T)/match_scenes.py $(TEXT)
	$(PY) $(T)/match_scenes.py "$(GAME)" $(OUT)/text/maps.json $(OUT)/text/wld_models.json $@

levels: $(LEVELS) ## 每张地图的触发区 (世界坐标 / glTF 坐标)
$(LEVELS): $(T)/build_levels.py $(SCENEMAP) $(TEXT)
	$(PY) $(T)/build_levels.py $(OUT)/text/maps.json $(SCENEMAP) $(OUT)/text/map_graph.json $(OUT)/levels

stats: $(STATS) ## 角色/怪物/道具/装备/法术数值表
$(STATS): $(T)/extract_stats.py | setup check-game
	$(PY) $(T)/extract_stats.py "$(GAME)" $(OUT)/stats

music: $(MUSIC) ## 曲目 ID → 文件名, 地图默认音乐
$(MUSIC): $(T)/extract_music.py $(TEXT)
	$(PY) $(T)/extract_music.py "$(GAME)" $@

# ---------------- 脚本 ----------------

disasm: $(SCRIPTS) ## 事件/FIGTALK/ATK 脚本反汇编 + 指令表 opcodes.md
$(SCRIPTS): $(T)/disasm_script.py $(T)/battle_vm.json $(TEXT) $(MUSIC) $(STATS)
	$(PY) $(T)/disasm_script.py "$(GAME)" $(OUT)/scripts

pseudo: $(PSEUDO) ## 事件脚本 → 结构化伪代码
$(PSEUDO): $(T)/decompile_script.py $(T)/disasm_script.py $(TEXT) $(MUSIC)
	$(PY) $(T)/decompile_script.py "$(GAME)" $(OUT)/scripts/pseudo
	@touch $@

ai: $(AI) ## 战斗 AI → 人话
$(AI): $(T)/decompile_ai.py $(STATS)
	$(PY) $(T)/decompile_ai.py "$(GAME)" $(OUT)/scripts/battle/AI
	@touch $@

game-data: $(TEXT) $(STATS) $(SCRIPTS) $(PREVIEW) ## Godot 正式游戏的数据: 事件脚本 / 地图 / 碰撞 / 战斗 (战场、数值、招式、AI、战斗剧情) / 序章角色模型 / 战斗特效
	$(PY) $(T)/export_game.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_battle.py "$(GAME)" $(OUT)
	$(PY) $(T)/game_lists.py $(OUT)
	$(PY) $(T)/export_records.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_tianshu.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_actors.py "$(GAME)" $(OUT)/game/actors --list $(OUT)/game/actors_needed.txt
	$(PY) $(T)/export_held.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_faces.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_ui_acts.py "$(GAME)" $(OUT)
	$(PY) $(T)/export_minimap.py "$(GAME)" $(OUT)
	$(PY) $(T)/effects.py "$(GAME)" $(OUT)/effects --skills $(OUT)/preview/skills.json,$(OUT)/game/battle_fx_src.json,$(OUT)/game/field_fx_src.json --extra 7042:0-1,8139:0-7,8117:0 --particles 2095,2023

story: $(STORY) ## 剧情 / 文本浏览页 (本地 HTML, 按章节、NPC、任务、战斗对白、图鉴整理; 含原版文本, 请勿分发)
$(STORY): $(T)/story_html.py $(wildcard $(T)/story_assets/*) $(PSEUDO) $(SCRIPTS) $(STATS) $(TEXT)
	$(PY) $(T)/story_html.py $(OUT) $(OUT)/story --game "$(GAME)"

story-open: $(STORY) ## 生成并用浏览器打开剧情浏览页
	open $(STORY)

autoplay: ## 自动通关测试: 机器人从新游戏一路触发剧情直到到达第二段曲沃城, 日志 out/autoplay.log (AP DONE / AP STUCK)
	@mkdir -p out
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --sd --autoplay --speed=4 --auto-battle --auto-advance=0.05 --no-encounter --no-voice --ap-limit=3600 > ../out/autoplay.log 2>&1; \
	  grep -E "^AP .*(PROGRESS|DONE|STUCK|LIMIT)|SCRIPT ERROR|AP BATTLE" ../out/autoplay.log | tail -40

.PHONY: test-loading test-ground-item test-wave test-boss-hp test-figtalk-choice test-item-use test-equip-preview test-pad test-minimap packs win editor editor-run editor-test podtool pod-key test-mod-m1 test-mod-m6 test-mod-m7 test-mod-m8 test-mod-m9 test-mod-m10 test-mod-e2 test-mod-e4 test-mod-t1 test-swd4-mod-e2 test-swd4-mod-e4 test-swd4-mod-m1 test-swd4-mod-m10 test-swd4-mod-m6 test-swd4-mod-m7 test-swd4-mod-m8 test-swd4-mod-m9 test-swd4-mod-pod test-swd4-mod-t1 test-swd4-workshop test-rebirth rebirth-data test-guishen-upgrade
pod-key: ## 生成 .pod 主密钥的本地副本 (不进仓库; 已有 masterkey.go 时沿用, 只补游戏端)
	python3 -I $(T)/gen_pod_key.py

EXTRACTOR_SRC ?= /Volumes/Users/kingsearch/Desktop/cztextractor
extractor-src: ## 同步提取程序源码到 Windows 打包目录 $(EXTRACTOR_SRC) (那边双击 build.bat → czt_extract.zip); 不含密钥 / 发布脚本
	@mkdir -p "$(EXTRACTOR_SRC)/tools" "$(EXTRACTOR_SRC)/godot/data/title_glyphs"
	@rm -f "$(EXTRACTOR_SRC)"/tools/*.py
	@for f in $(T)/*.py; do case "$$(basename $$f)" in gen_pod_key.py|gen_cnb_key.py|release.py|test_update_e2e.py) ;; *) cp "$$f" "$(EXTRACTOR_SRC)/tools/";; esac; done
	cp $(T)/battle_vm.json $(T)/battle_vm_swd4.json $(T)/extractor.spec "$(EXTRACTOR_SRC)/tools/"
	cp godot/data/title_glyphs/masks.bin "$(EXTRACTOR_SRC)/godot/data/title_glyphs/"
	cp $(T)/extractor_build/build.ps1 $(T)/extractor_build/build.bat $(T)/extractor_build/说明.txt "$(EXTRACTOR_SRC)/"
	@echo "已同步到 $(EXTRACTOR_SRC) ($$(ls "$(EXTRACTOR_SRC)/tools" | wc -l | tr -d ' ') 个文件)"

tex-swaps: ## 按 ACT 换贴图表 (MAPS.DAT 第 18 段, 例 晋兵乙青绿配色) → godot/data/tex_swaps.json 打进 czt.pck; 要原版目录, 玩家不用重新提取 (不进仓库)
	python3 tools/export_tex_swaps.py "$(GAME)" $(OUT) godot/data/tex_swaps.json

rebirth-data: ## 天书转生台召唤清单 (MAPS.DAT 第 14 段 {旗标, 怪物, 封印之蛋数}) → godot/data/ts_rebirth.json 打进 czt.pck; 要原版目录, 玩家不用重新提取 (不进仓库)
	python3 -I tools/export_ts_rebirth.py "$(GAME)" godot/data/ts_rebirth.json

dojo-data: ## 仙术道场修练需要值 (仙术记录 kv 0x3F9) → godot/data/dojo_need.json 打进 czt.pck; 以我们提取的为准, 玩家本机提取的数据表没有这一项也能用 (不进仓库)
	python3 -I -c "import json; d=json.load(open('$(OUT)/game/battle.json'))['objs']; json.dump({k: v['learn_need'] for k, v in d.items() if v.get('learn_need')}, open('godot/data/dojo_need.json', 'w'), sort_keys=True); print('dojo_need', sum(1 for v in d.values() if v.get('learn_need')))"

cnb-key: ## 生成游戏内置的 CNB 只读令牌 godot/scripts/cnb_read_key.gd (自动更新用; 取 .cnbkey 的 swd-read 段, 不进仓库, 不打印)
	python3 -I $(T)/gen_cnb_key.py

test-update: ## 自动更新: 替换程序 (AU) + 端到端 (UE, 本地 http 模拟 CNB, 测试密钥; 不碰 CNB)
	.venv/bin/python $(T)/test_apply_update.py | grep -E "^AU (FAIL|PASS)"
	.venv/bin/python $(T)/test_update_e2e.py "$(GODOT)" | grep -E "^UE (FAIL|PASS)"

editor: pod-key ## 构建工坊编辑器 (Go + Wails + shadcn/ui) → editor/build/bin/苍之涛工坊编辑器.app (外部链接 + ad-hoc 签名, 原因同 podtool)
	cd editor && wails build -ldflags "-linkmode=external" && codesign -s - --deep -f "build/bin/苍之涛工坊编辑器.app"

editor-run: editor ## 构建并启动工坊编辑器
	open "editor/build/bin/苍之涛工坊编辑器.app"

editor-test: pod-key ## 编辑器后端测试 (事件积木编译、校验、存取); EDITOR_M1_OUT=目录 时把 M1 工程存下来给游戏端验收
	cd editor && go test -ldflags=-linkmode=external . ./internal/...

podtool: pod-key ## 构建 .pod 打包工具 → out/podtool (Go 1.22.4 在新 macOS 上要外部链接 + ad-hoc 签名, 否则缺 LC_UUID 被拒绝运行)
	@mkdir -p out
	cd tools/podtool && go build -ldflags=-linkmode=external -o ../../out/podtool ./cmd/podtool && codesign -s - -f ../../out/podtool

test-pad: ## 手柄验收: 用模拟的手柄事件走一遍地图 / 菜单 / 镜头 → PAD PASS / FAIL
	"$(GODOT)" --path godot res://scenes/field.tscn -- --bg --map=12609 --pos=20997,1448,17745 --no-encounter --pad-test 2>&1 | grep -E "^  (ok|FAIL)|^PAD"

test-minimap: ## 小地图验收: 三态、按钮、拖动、楼层、事件中隐藏、存档字段 → MINIMAP PASS / FAIL
	"$(GODOT)" --path godot res://scenes/field.tscn -- --bg --map=12606 --pos=5912,7843,8029 --no-encounter --ts-init --minimap-test 2>&1 | grep -E "^  (ok|FAIL)|^MINIMAP"

test-mod-m1: ## 创意工坊 M1 验收: 加载 mods/cheyun-gold, 令狐国东城老伯对话给 9999 金 (只一次, 存档保持) → M1 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/cheyun-gold --map=12201 --sd --auto-advance=0.05 --mod-m1-test 2>&1 | grep -E "^M1 (ok|FAIL|PASS)"

test-rebirth: ## 天书转生台 (状态 9, 0x4bdae5 / 0x4bdb6f / 0x4bdfd0): 建造、打开、清单 / 颜色、召唤一次、蛋不够 / 已召唤 / 住不下、存读档 → REBIRTH PASS / FAIL
	"$(GODOT)" --headless --path godot -s res://scripts/tests/rebirth_test_run.gd -- --map=12201 --sd --no-encounter --no-music 2>&1 | grep -E "^REBIRTH|SCRIPT ERROR"

test-guishen-upgrade: ## 天书鬼神阵升级 (按钮 0x49ff24 → 升级预览 0x4a0ede / 0x49d97b → 扣费 0x4a2907 → 特效后 0x4a35a7 +1 级): 焦点 / 取消、小键盘 Enter / 手柄 A、资源不足、2–5 级费用、特效期间工具栏不收、配置画面状态 7 (0x4a3f78: 位置 1–5、放入 / 交换 / 迁出递补 / 预览)、5 级封顶、存读档 → GSUP PASS / FAIL
	"$(GODOT)" --headless --path godot -s res://scripts/tests/guishen_upgrade_test_run.gd -- --map=12201 --sd --no-encounter --no-music 2>&1 | grep -E "^GSUP|SCRIPT ERROR"

test-boss-hp: ## 魔王生命上限按无符号 16 位读 (0x403b36 movzx; 睚眦 42000 / 最终桓远之 64800 等 22 个, 以前被截成 1) → BOSSHP PASS / FAIL
	$(GODOT) --headless --path godot -s res://scripts/tests/boss_hp_test.gd 2>&1 | grep -E "^BOSSHP"

test-guard-battle: ## 战斗里的鬼神阵护驾: 记录 0x4a54c7 (后备每只各自整除再加, 第 0 格空 = 没有护驾) + 阵亡 0x4b132f (递补 0x4a8033 → 往前挪 0x4a7fe0, 只删住在这座的) → GUARD PASS / FAIL
	"$(GODOT)" --headless --path godot -s res://scripts/tests/guard_battle_test.gd 2>&1 | grep -E "^GUARD|SCRIPT ERROR"

test-kb-mode: ## 键盘模式 [0xafdc4c] / [0xb3dd34] 全局共用: 战斗鼠标 0x44d1d1 (按键才清)、主菜单各页置位的键、各画面本地副本改成全局 → KB PASS / FAIL
	"$(GODOT)" --headless --path godot -s res://scripts/tests/kb_mode_test.gd 2>&1 | grep -E "^KB|SCRIPT ERROR"

test-wave: ## 实际画面验收: 苍之涛 FIGTALK 0x9a 同一场战斗里换战场 (0x4458b9: 敌人换波、累计经验 / 我方状态保留、新一波图鉴 +5) + 战场 177 强制胜利 0x96 / 0x99 两条分支 + 换波清特效 / 雨线 + 黑龙 0x9a (0x46b020); 每种 150 秒超时 → WAVE PASS / FAIL (要窗口: --bg --park-mouse)
	@fail=0; for c in w35 b177a b177b fxclr s92; do \
	  case $$c in s92) a="--game=swd4 --sd --map=12103";; *) a="--map=12609 --pos=20997,1448,17745 --flags=1,2,3";; esac; \
	  log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --no-encounter --no-music $$a --wave-test=$$c > $$log 2>&1 ) & pid=$$!; \
	  for i in $$(seq 1 150); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "WAVE FAIL $$c 超时"; wait $$pid 2>/dev/null; \
	  grep -E "^WAVE (ok|FAIL|note)|SCRIPT ERROR" $$log | sed "s|^|[$$c] |"; grep -q "^WAVE PASS" $$log || fail=1; rm -f $$log; \
	done; rm -f godot/override.cfg; [ $$fail = 0 ] && echo "WAVE PASS" || echo "WAVE FAIL"

test-screen-kb: ## 实际画面验收: 苍之涛 指令环按当前方向确认 (0x44ce3b) / 键盘模式 (0x44d1d1) / 掉落 (0x45aa24) / 强制胜利 0x96 0x97 (0x45cb95 / 0x45cb64)、商店键盘模式 (0x45d688)、物品 / 装备页悬停 (0x487b14 / 0x4806ad); 黑龙 R 逃跑 (0x47240f) / 掉落 (0x47dac0)、主菜单 / 召唤 / 大地图询问框 (0x48d380); 每种 150 秒超时 → SKB PASS / FAIL (要窗口: --bg --park-mouse)
	@fail=0; for c in ring fv2 shop menu itempop swd4/swflee swd4/swring swd4/swask; do \
	  case $$c in swd4/swask) a="--game=swd4 --sd --map=12001 --pos=1000,0,1000 --flags=1,2,4 --screen-kb-test=$${c#swd4/}";; swd4/*) a="--game=swd4 --sd --map=12103 --screen-kb-test=$${c#swd4/}";; *) a="--map=12609 --pos=20997,1448,17745 --screen-kb-test=$$c";; esac; \
	  log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --no-encounter --no-music $$a > $$log 2>&1 ) & pid=$$!; \
	  for i in $$(seq 1 150); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "SKB FAIL $$c 超时"; wait $$pid 2>/dev/null; \
	  grep -E "^SKB (ok|FAIL|note)|SCRIPT ERROR" $$log | sed "s|^|[$$c] |"; grep -q "^SKB PASS" $$log || fail=1; rm -f $$log; \
	done; rm -f godot/override.cfg; [ $$fail = 0 ] && echo "SKB PASS" || echo "SKB FAIL"

test-figtalk-choice: ## 战斗剧情选项: 井陉树精 战场 49「是 / 否」(0x465656) 键盘 / 手柄 / 鼠标 × 是 / 否 × 有 / 没有神木精元 + 键盘模式 [0xafdc4c] 3 种; 黑龙 墨地 战场 9 两项选项 (0x48d380) 键盘 / 鼠标 / 键盘模式; 每种 150 秒超时 → FTC PASS / FAIL (要窗口: --bg --park-mouse)
	@fail=0; for c in key:0:none key:1:none key:0:item key:1:item pad:1:none pad:0:item mouse:0:none mouse:1:none mouse:1:item kbclick:0:item kbrclick:1:none kbmotion:1:item \
	    swd4/key:1 swd4/mouse:0 swd4/mouse:1 swd4/kbclick:1 swd4/kbmotion:1; do \
	  case $$c in swd4/*) a="--game=swd4 --sd --map=12103 --figtalk-choice-test=$${c#swd4/}";; *) a="--map=12609 --pos=20997,1448,17745 --figtalk-choice-test=$$c";; esac; \
	  log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --no-encounter --no-music $$a > $$log 2>&1 ) & pid=$$!; \
	  for i in $$(seq 1 150); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "FTC FAIL $$c 超时"; wait $$pid 2>/dev/null; \
	  grep -E "^FTC (ok|FAIL)|SCRIPT ERROR" $$log | sed "s|^|[$$c] |"; grep -q "^FTC PASS" $$log || fail=1; rm -f $$log; \
	done; rm -f godot/override.cfg; if [ $$fail = 0 ]; then echo "FTC PASS"; else echo "FTC FAIL"; fi

test-hidden-spot: ## 隐藏调查点: 令狐国古井 2060 (开局隐藏, 乞丐说出秘密后 show_actor) 调查 21 次得一百钱、再 11 次得恩居图一 → HS PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --map=12201 --sd --auto-advance=0.05 --no-encounter --no-music --hidden-spot-test 2>&1 | grep -E "^HS (ok|FAIL|PASS)"

test-act-frozen: ## 黑龙地图角色不带 0x20 时 ACT 不推进 (0x4afae0 / 0x4b003d): 墨家大寨 2042 载入停第一帧、set_pose 置 0x20 开播、清 0x20 定格、walk_to 走动中推进 / 走完置 0x20 → AF PASS / FAIL (要窗口: --bg --park-mouse)
	@log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --game=swd4 --sd --map=12101 --pos=4495,505,3500 --auto-advance=0.05 --no-encounter --no-music --act-frozen-test > $$log 2>&1 ) & pid=$$!; \
	for i in $$(seq 1 120); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "AF FAIL 超时"; wait $$pid 2>/dev/null; \
	grep -E "^AF (ok|FAIL|PASS)|SCRIPT ERROR" $$log; rm -f $$log godot/override.cfg

test-loading: ## 换地图读取画面: 苍之涛 0x46e1ba (9005) / 黑龙 0x49af20 (背景 9027「读取」640×480 每画一次推进一帧、进度条 9070 动作 3 / 框动作 4 在 (200,430)) → LD PASS / FAIL (要窗口: --bg --park-mouse)
	@for g in czt swd4; do log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --game=$$g --sd $$( [ $$g = swd4 ] && echo --map=12101 || echo --map=12201 --loading-dest=12403 ) --no-music --no-encounter --loading-test > $$log 2>&1 ) & pid=$$!; \
	for i in $$(seq 1 120); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "LD FAIL $$g 超时"; wait $$pid 2>/dev/null; \
	echo "[$$g]"; grep -E "^LD (ok|FAIL|PASS)|SCRIPT ERROR" $$log; rm -f $$log godot/override.cfg; done

test-ground-item: ## 黑龙地上物品 (墨家大寨瞭望台 4032, ACT 30 动作 14, 标志 0x6c4): 鼠标点击重新拾取不跳过 0x200 (0x4ad468) / 距离 > 350 不拿、空格拾取、拾取后隐藏且粒子停发、换图回来仍隐藏 → GI PASS / FAIL (要窗口: --bg --park-mouse)
	@log=$$(mktemp); ( cd godot && exec "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --game=swd4 --sd --map=12101 --pos=6653,500,8300 --auto-advance=0.05 --no-encounter --no-music --ground-item-test > $$log 2>&1 ) & pid=$$!; \
	for i in $$(seq 1 150); do kill -0 $$pid 2>/dev/null || break; sleep 1; done; kill $$pid 2>/dev/null && echo "GI FAIL 超时"; wait $$pid 2>/dev/null; \
	grep -E "^GI (ok|FAIL|PASS)|SCRIPT ERROR" $$log; rm -f $$log godot/override.cfg

test-item-use: ## 地图菜单使用道具: 可用判断 (0x488af9)、永久加值 / 回复 / 对象类别 / 全体 / 复活 (0x48982f, 0x488ffa) → IU PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --map=12201 --sd --no-encounter --no-music --item-use-test 2>&1 | grep -E "^IU (ok|FAIL|PASS)|SCRIPT ERROR"

test-equip-preview: ## 装备页换装备预览 (0x48202d): 武器 / 防具 / 饰品 / 鞋 的五项增减、编号相同不画、预览不改装备 → EP PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --game=czt --map=12201 --sd --no-encounter --no-music --equip-preview-test 2>&1 | grep -E "^EP (ok|FAIL|PASS)|SCRIPT ERROR"

test-mod-m6: ## 创意工坊 M6 验收: mods/m6-items 自定义物品 (复制原版记录、对话拿到、地图使用、存读档、失效物品) → M6 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/m6-items --map=12201 --sd --auto-advance=0.05 --mod-m6-test --quit-after=6000 2>&1 | grep -E "^M6 (ok|FAIL|PASS)"

test-mod-m7: ## 创意工坊 M7 验收: mods/m7-quest 任务 (接任务、记载页、交物品、完成) → M7 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/m7-quest --map=12201 --sd --auto-advance=0.05 --mod-m7-test --quit-after=6000 2>&1 | grep -E "^M7 (ok|FAIL|PASS)"

test-mod-m8: ## 创意工坊 M8 验收: mods/m8-battle 自定义怪物 + 战斗 (复制原版熊 / 战场、对话开战、经验金钱掉落、图鉴) → M8 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/m8-battle --map=12201 --sd --auto-battle --speed=4 --auto-advance=0.05 --mod-m8-test --quit-after=12000 2>&1 | grep -E "^M8 (ok|FAIL|PASS)|SCRIPT ERROR"

test-mod-m9: ## 创意工坊 M9 验收: mods/m9-model 自定义战斗模型 (动作表照抄原版熊、普攻 / 受伤播自定义动画、打赢) → M9 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/m9-model --map=12201 --sd --auto-battle --speed=4 --auto-advance=0.05 --mod-m9-test --quit-after=30000 2>&1 | grep -E "^M9 |SCRIPT ERROR"

test-mod-m10: ## 创意工坊 M10 验收: mods/m10-encounter 遇敌 + 变量 (晋国大地图遇敌加 mod 战斗、打倒计数、mod 怪物不能收化、按计数领赏) → M10 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/m10-encounter --map=12201 --sd --auto-battle --speed=4 --auto-advance=0.05 --mod-m10-test --quit-after=20000 2>&1 | grep -E "^M10 |SCRIPT ERROR"

test-mod-e2: ## 创意工坊 E2 验收: mods/e2-override 方案覆盖原版 (改原版事件、改 / 删原版 NPC、原版没改的照旧) → E2 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/e2-override --map=12201 --sd --auto-advance=0.05 --mod-e2-test --quit-after=8000 2>&1 | grep -E "^E2 |SCRIPT ERROR"

test-mod-t1: ## 创意工坊 T1 验收: mods/t1-tweaks 的 tweaks.json (Esc 开菜单到系统页、滚轮调镜头、Tab 复原、飘字样式解析) → T1 PASS / FAIL
	cd godot && "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --mod=../mods/t1-tweaks --map=12201 --sd --mod-t1-test --quit-after=30000 2>&1 | grep -E "^T1 |SCRIPT ERROR"

test-mod-e4: ## 创意工坊 E4 验收: mods/e4-chars 改队员 (名字 / 初始数值 / 成长表 / 地图模型) 和开局 (金钱 / 物品 / 开局队伍) → E4 PASS / FAIL
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../mods/e4-chars --map=12201 --sd --mod-e4-test --quit-after=6000 2>&1 | grep -E "^E4 |SCRIPT ERROR"

# ---- 黑龙创意工坊验收 (mods/swd4-*, scripts/tests/swd4_mod_*_test.gd; field --swd4-mod-test=名) ----
SWD4_MOD_RUN = cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --game=swd4 --sd --auto-advance=0.05 --no-music

test-swd4-workshop: ## 黑龙工坊界面验收: user://swd4/mods 放临时 mod → 默认不启用、Enter 启用 (设置节 [mods_swd4])、Shift+↓ 排序、刷新、苍之涛 mod 无法加载、删除确认 → SWWS PASS / FAIL
	"$(GODOT)" --path godot -s res://scripts/tests/swd4_workshop_test.gd -- --bg --park-mouse --game=swd4 --no-music 2>&1 | grep -E "^SWWS |SCRIPT ERROR"

test-swd4-mod-pod: podtool ## 黑龙工坊 .pod: 用临时测试密钥把 swd4-npc-gold / cheyun-gold 打成 .pod → 黑龙加载黑龙包跑 M1、拒绝苍之涛包; 苍之涛跑 M1 时拒绝黑龙包 → SWM1 PASS + M1 PASS
	@mkdir -p out/podtest
	@[ -f out/podtest/test_author.pem ] || out/podtool keygen out/podtest/test_author.pem >/dev/null
	@out/podtool pack mods/swd4-npc-gold out/podtest/swd4-npc-gold.pod out/podtest/test_author.pem >/dev/null
	@out/podtool pack mods/cheyun-gold out/podtest/cheyun-gold.pod out/podtest/test_author.pem >/dev/null
	$(SWD4_MOD_RUN) --mod=../out/podtest/swd4-npc-gold.pod --mod=../out/podtest/cheyun-gold.pod --map=12103 --no-encounter --swd4-mod-test=m1 --quit-after=6000 2>&1 | grep -E "^SWM1 (FAIL|PASS)|MOD |SCRIPT ERROR"
	cd godot && "$(GODOT)" --headless --path . res://scenes/field.tscn -- --mod=../out/podtest/cheyun-gold.pod --mod=../out/podtest/swd4-npc-gold.pod --map=12201 --sd --auto-advance=0.05 --mod-m1-test 2>&1 | grep -E "^M1 (FAIL|PASS)|MOD |SCRIPT ERROR"

test-swd4-mod-m1: ## 黑龙工坊 M1 验收: mods/swd4-npc-gold 洛阳城老伯给 9999 钱 (只一次、存读档)、苍之涛 mod 在黑龙里不加载 → SWM1 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-npc-gold --map=12103 --no-encounter --swd4-mod-test=m1 --quit-after=6000 2>&1 | grep -E "^SWM1 |SCRIPT ERROR"

test-swd4-mod-e2: ## 黑龙工坊 E2 验收: mods/swd4-e2-override 改原版事件 2174、改 / 删原版 NPC、没改的照旧 → SWE2 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-e2-override --map=12103 --no-encounter --swd4-mod-test=e2 --quit-after=8000 2>&1 | grep -E "^SWE2 |SCRIPT ERROR"

test-swd4-mod-m7: ## 黑龙工坊 M7 验收: mods/swd4-m7-quest 任务 (記載「事」页未完成 / 已完成、草药不够不收、交任务 +500 钱、存读档) → SWM7 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-m7-quest --map=12103 --no-encounter --swd4-mod-test=m7 --quit-after=8000 2>&1 | grep -E "^SWM7 |SCRIPT ERROR"

test-swd4-mod-m6: ## 黑龙工坊 M6 验收: mods/swd4-m6-items 自定义物品 (复制草药 / 地脉血泉、对话拿到、菜单使用、商店买、存读档、失效物品、校验) → SWM6 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-m6-items --map=12103 --no-encounter --swd4-mod-test=m6 --quit-after=8000 2>&1 | grep -E "^SWM6 |SCRIPT ERROR"

test-swd4-mod-m8: ## 黑龙工坊 M8 验收: mods/swd4-m8-battle 自定义怪物 (复制原版黏怪、按等级 / 系数现算数值) + 战斗 (复制原版战场 3)、对话开战、经验金钱资源掉落 → SWM8 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-m8-battle --map=12103 --no-encounter --auto-battle --speed=4 --swd4-mod-test=m8 --quit-after=20000 2>&1 | grep -E "^SWM8 |SCRIPT ERROR"

test-swd4-mod-e4: ## 黑龙工坊 E4 / E5 验收: mods/swd4-e4-chars 改队员 (名字 / 开局等级 / 属性系数 / 成长行)、开局 (金钱 / 物品 / 技能 / 在队)、新技能、改原版技能 → SWE4 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-e4-chars --map=12103 --no-encounter --swd4-mod-test=e4 --quit-after=6000 2>&1 | grep -E "^SWE4 |SCRIPT ERROR"

test-swd4-mod-t1: ## 黑龙工坊 T1 验收: mods/swd4-t1-tweaks (Esc 开黑龙主菜单到系統页、滚轮调镜头 / 标志 0x20 不动、Tab 复原、战斗飘字换 mod 样式) → SWT1 PASS / FAIL (要窗口: --bg --park-mouse)
	cd godot && "$(GODOT)" --path . res://scenes/field.tscn -- --bg --park-mouse --game=swd4 --sd --no-music --no-encounter --mod=../mods/swd4-t1-tweaks --map=12103 --swd4-mod-test=t1 --quit-after=40000 2>&1 | grep -E "^SWT1 |SCRIPT ERROR"; rm -f override.cfg

test-swd4-mod-m10: ## 黑龙工坊 M10 验收: mods/swd4-m10-encounter 墨丘大地图遇敌加 mod 战斗、打倒计数变量、mod 怪物不能收化、按变量领赏 → SWM10 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-m10-encounter --map=12103 --no-encounter --auto-battle --speed=4 --swd4-mod-test=m10 --quit-after=20000 2>&1 | grep -E "^SWM10 |SCRIPT ERROR"

test-swd4-mod-m9: ## 黑龙工坊 M9 验收: mods/swd4-m9-model 自定义战斗模型 (动作表照抄原版黏怪、待机 24 / 受伤 27 / 出手播指定动画、打赢) → SWM9 PASS / FAIL
	$(SWD4_MOD_RUN) --mod=../mods/swd4-m9-model --map=12103 --no-encounter --auto-battle --speed=4 --swd4-mod-test=m9 --quit-after=30000 2>&1 | grep -E "^SWM9 |SCRIPT ERROR"

demo-video: ## 录制演示视频: 声明 → 标题 → 序章开场演出 (Godot 录像模式, 自动翻页) → out/prologue_demo.mp4 (含原版素材, 请勿分发)
	@mkdir -p out
	cd godot && "$(GODOT)" --path . --write-movie ../out/prologue_demo.avi --fixed-fps 30 -- --demo $(HD_ARG)
	ffmpeg -v error -y -i out/prologue_demo.avi -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart out/prologue_demo.mp4
	rm -f out/prologue_demo.avi

hd: ## 高清素材: Real-ESRGAN (realesr-animevideov3 ×2) 放大界面图、精灵图和场景/角色/特效 GLB 的贴图 → $(HD_OUT)
	@test -x "$(ESRGAN)" || { echo "找不到 realesrgan-ncnn-vulkan: $(ESRGAN)  (用 make hd ESRGAN=... 指定)"; exit 1; }
	$(PY) $(T)/hd_assets.py $(OUT) $(HD_OUT) --esrgan "$(ESRGAN)" --keep-cache
	$(PY) $(T)/hd_textures.py $(OUT) $(HD_OUT)

hd4: ## 4K 素材: 2K 的放大结果再 Real-ESRGAN ×2 (= ×4) → $(UHD_OUT) (先 make hd); 过场视频 4K 版还没做, 先硬链接 2K 版
	@test -x "$(ESRGAN)" || { echo "找不到 realesrgan-ncnn-vulkan: $(ESRGAN)"; exit 1; }
	$(PY) $(T)/hd_assets.py $(OUT) $(UHD_OUT) --esrgan "$(ESRGAN)" --base $(abspath $(HD_OUT))/_cache/out_realesr-animevideov3_x2 --no-glb --keep-cache
	$(PY) $(T)/hd_textures.py $(OUT) $(UHD_OUT) 4
	@mkdir -p $(UHD_OUT)/video && ln -f $(HD_OUT)/video/*.ogv $(UHD_OUT)/video/

VLANG ?= sichuan
VOICE ?= extracted_voice/$(VLANG)
VOICE_NAME = $(if $(filter minnan,$(VLANG)),台湾话,四川话)
COSY_PY ?= $(HOME)/tts/CosyVoice/.venv/bin/python
voice-pod: podtool ## 对白配音 → 创意工坊 mod out/<方言>配音.pod (VLANG=sichuan 四川话 / minnan 台湾话; voice/<key>.ogg 响度拉齐 + 封面 + mod.json; 作者密钥签名)
	@rm -rf out/voice_mod_$(VLANG)/mod.json && mkdir -p out/voice_mod_$(VLANG)/voice
	"$(COSY_PY)" tools/voice_norm.py $(VOICE) out/voice_mod_$(VLANG)/voice
	"$(COSY_PY)" tools/voice_preview.py out/voice_mod_$(VLANG)/voice out/voice_mod_$(VLANG)/preview.png $(VLANG)
	@printf '{"id": "czt.%s-voice", "name": "%s配音", "version": "%s", "author": "苍之涛同人复刻", "game": "0.1.24", "description": "对白配音（%s，CosyVoice3 合成）。配音包一次只能启用一个。启用后在标题画面「设定」里可以开关、调音量。共 %s 句。"}\n' "$(VLANG)" "$(VOICE_NAME)" "$$(date +%Y.%m%d)" "$(VOICE_NAME)" "$$(ls out/voice_mod_$(VLANG)/voice | wc -l | tr -d ' ')" > out/voice_mod_$(VLANG)/mod.json
	out/podtool pack out/voice_mod_$(VLANG) "out/$(VOICE_NAME)配音.pod"
	@ls -la "out/$(VOICE_NAME)配音.pod"

test-voice: ## 对白配音: Dialog 有语音文件就播、关窗停、不打断别的窗口、mod 配音、设定关掉不播 (先 gen_voice.py 生成 talks1-1 事件 10) → VOICE PASS / FAIL
	cd godot && "$(GODOT)" --path . -s res://scripts/tests/voice_test.gd -- --bg --park-mouse 2>&1 | grep -E "^  (ok|FAIL)|^VOICE"

test-hd-tex: ## 高清贴图换图: 标清 GLB + hd_textures.gd 的贴图是标清的 2 / 4 倍, 2K 再和完整高清 GLB 逐像素比较 → HDTEX PASS / FAIL (开窗口跑; 4K: K4=1)
	cd godot && "$(GODOT)" --path . -s res://scripts/tests/hd_textures_test.gd -- --bg $(if $(filter 1,$(K4)),--4k,--2k) 2>&1 | grep -E "^HDTEX"

# ---------------- 视频 ----------------

hd-video: ## 高清过场视频: 逐帧 Real-ESRGAN ×2 → $(HD_OUT)/video/*.ogv (很慢, 约为片长的 6 倍)
	@test -x "$(ESRGAN)" || { echo "找不到 realesrgan-ncnn-vulkan: $(ESRGAN)"; exit 1; }
	$(PY) $(T)/convert_video.py "$(GAME)" $(OUT) --hd $(HD_OUT) --esrgan "$(ESRGAN)"


video: $(VIDEOS) ## VIDEO/*.bik → Theora .ogv (供 Godot 播放; 需要 ffmpeg 和 ffmpeg2theora: brew install ffmpeg2theora)
$(VIDEOS): | check-game
	$(PY) $(T)/convert_video.py "$(GAME)" $(OUT)
	@touch $@

# ---------------- 检查 ----------------

validate: $(VALIDATOR) ## 用官方 glTF Validator 检查全部模型和场景 GLB
	node $(T)/validate/validate.mjs $(OUT)/models $(OUT)/scenes

$(VALIDATOR): $(T)/validate/package.json
	cd $(T)/validate && npm install --silent

# ---------------- Godot ----------------

start: $(UI) $(TEXT) godot-import ## 启动游戏 (缺少的素材会先自动提取; 带 --wip-games, 启动时列出还没做完的黑龙); make start HD=1 高清 / HD=0 普通
	"$(GODOT)" --path godot -- --wip-games $(HD_ARG)

godot: start ## 同 make start

preview-data: $(PREVIEW) ## 生成技能预览数据 (主角技能 → ATK 动作序列 + 角色 GLB)
$(PREVIEW): $(T)/skill_catalog.py $(T)/act.py $(T)/ply2gltf.py $(STATS) | setup check-game
	$(PY) $(T)/skill_catalog.py "$(GAME)" $(OUT)/preview

effects: $(EFFECTS) ## 技能特效 (ATK 特效编号 → ACT 特效动作 + MGC 模型/精灵/粒子)
$(EFFECTS): $(T)/effects.py $(T)/ply2gltf.py $(PREVIEW) | setup check-game
	$(PY) $(T)/effects.py "$(GAME)" $(OUT)/effects --skills $(PREVIEW),$(OUT)/game/battle_fx_src.json,$(OUT)/game/field_fx_src.json

CHAR ?= 嬴诗
preview: $(EFFECTS) $(UI) $(TEXT) godot-import ## 技能观看器: 用战斗引擎施放游戏里的全部技能 (三人 + 怪物)
	"$(GODOT)" --path godot res://scenes/skill_preview.tscn -- $(HD_ARG)

PACKS ?= out/packs
HD2   ?= 1
HD4   ?= 0
packs: check-godot ## 发行版素材包: 提取结果按 公共 + 各章节 打成 .pck → $(PACKS); 默认含 2K 覆盖包 hd2.pck (不要: make packs HD2=0; 4K 包 hd4.pck: HD4=1, 先 make hd4)
	@rm -f $(PACKS)/*.pck
	$(PY) $(T)/pack_plan.py $(OUT) "$(GAME)" $(PACKS)/plan.json $(if $(filter 1,$(HD2)),--hd2 $(HD_OUT),) $(if $(filter 1,$(HD4)),--hd4 $(UHD_OUT),)
	"$(GODOT)" --headless --path godot -s res://scripts/tools/make_packs.gd -- $(abspath $(PACKS))/plan.json $(abspath $(PACKS))

win: check-godot ## 导出 Windows 版 → out/win/czt.exe (+ czt.pck), 素材包硬链接到 out/win/packs/ (先 make packs); 4K 包单独放 out/hd4.pck (另外分发)
	@mkdir -p out/win/packs
	"$(GODOT)" --headless --path godot --export-release "Windows Desktop" ../out/win/czt.exe
	@rm -f out/win/packs/*.pck
	@for f in $(PACKS)/*.pck; do case "$$f" in */hd4.pck) ln -f "$$f" out/hd4.pck;; *) ln -f "$$f" out/win/packs/;; esac; done
	@cp tools/win_readme.txt out/win/说明.txt

# 官方原版 pck (补丁基线校验用; 没有就跳过原版 md5 校验, 工具退回命中率判断)
BASE_PCK ?= ../game/czt.pck.orig

patch: ## 一键补丁数据 → out/patch/czt-patch.pck (补丁集合由 tools/patch_sources.py 自动推导; 由 czt-patch-tool.exe 写进用户的 czt.pck, 官方原版 pck 同样适用)
	$(PY) $(T)/make_patch_pck.py "$(GDRE)" out/patch/czt-patch.pck --godot="$(GODOT)" $(if $(wildcard $(BASE_PCK)),--base="$(BASE_PCK)",)

patch-check: ## 只验证补丁脚本都能编译, 不产出 pck
	$(PY) $(T)/make_patch_pck.py "$(GDRE)" out/patch/_check.pck --godot="$(GODOT)" --check

win-lite: check-godot cnb-key dojo-data tex-swaps rebirth-data ## 导出 Windows 本机提取版 → out/win_lite/ (czt.exe + czt.pck + 说明; 提取程序由游戏从 CNB 自动下载, 见 updater.gd); 发布: tools/release.py publish
	@rm -rf out/win_lite && mkdir -p out/win_lite
	"$(GODOT)" --headless --path godot --export-release "Windows Desktop" ../out/win_lite/czt.exe
	@cp tools/win_lite_readme.txt out/win_lite/说明.txt

check-godot:
	@test -x "$(GODOT)" || { echo "找不到 Godot: $(GODOT)  (用 make GODOT=... 指定 Godot 4.7 可执行文件)"; exit 1; }

godot-import: check-godot ## 让 Godot 导入/刷新项目 (首次运行前)
	"$(GODOT)" --headless --path godot --import >/dev/null 2>&1 || true

SHOT ?= /tmp/czt_title.png
godot-shot: godot-import ## 标题画面截图 (make godot-shot SHOT=out.png)
	"$(GODOT)" --path godot res://scenes/title.tscn -- --bg --shot=$(abspath $(SHOT)) --shot-delay=3
	@echo "截图: $(abspath $(SHOT))"

# ---------------- 清理 ----------------

clean: ## 删除全部提取结果 (extracted/)
	rm -rf ./extracted

clean-godot: ## 删除 Godot 导入缓存 (godot/.godot)
	rm -rf ./godot/.godot
