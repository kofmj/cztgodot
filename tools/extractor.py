"""发行版的素材提取程序 (PyInstaller 打包成单个可执行文件, 游戏首次启动时调用; 不分发任何原版素材)

用法: extractor --game <正版安装目录> --out <提取目录> [--only 步骤,...] [--force] [--expect czt|swd4]
      (正版目录里有 SWD4.exe 时按《轩辕剑肆·黑龙》提取: STEPS_SWD4, 版本 'swd4-<VERSION_SWD4>'; 否则按苍之涛: STEPS, VERSION)
      extractor --selftest      (只检查打包是否完整: 导入全部工具模块、找 masks.bin / ffmpeg)
      extractor --apply-update <zip> --sha256 <hex> --target <安装目录> --wait-pid <pid> --relaunch <czt.exe>
                                (自动更新: 等游戏退出后替换文件再启动游戏, 见 tools/apply_update.py)
      extractor --hd 2|4 --esrgan <realesrgan-ncnn-vulkan> --out <提取目录>
                                (高清素材 → <提取目录>_hd / _4k, 见 run_hd; 进度协议同上)
      extractor --hd-video --game <正版安装目录> --esrgan <realesrgan-ncnn-vulkan> --out <提取目录>
                                (高清过场动画 → <提取目录>_hdvideo/video/*.ogv, 见 run_hd_video)
  按顺序执行下面的步骤, 结果和开发时 make 提取的完全相同 (调用的是同一批 tools/*.py);
  每步完成后写 <out>/.steps/<步骤>.done, 再次运行时跳过 (中断后接着跑); --force 全部重做
  提取规则版本 VERSION: 和 <out>/.steps/version 不同时 (工具更新过) 清掉全部 .done 重新提取;
  全部完成后写 <out>/.steps/complete (内容 = VERSION), 游戏以它判断素材可用 (Game.EXTRACT_VERSION 要一起改)
输出给游戏读的进度 (每行一条, UTF-8):
  STEP <序号> <总数> <步骤名> <说明>     开始一步
  DONE <步骤名> <秒数>                  完成
  SKIP <步骤名>                         之前已完成
  FAIL <步骤名> <错误>                   失败 (进程退出码 1)
  PROG <已完成> <总数> <名称>          步骤内进度 (只有慢的步骤: 角色模型、过场动画; 最多每 0.5 秒一行)
  ALL_DONE <总秒数>
"""
import argparse
import glob
import importlib
import importlib.util
import multiprocessing
import os
import shutil
import sys
import time
import traceback

VERSION = 2
# 版本升级时只需重做的步骤: {旧版本: (要重做的步骤, 要清掉的输出)}; 不在表里的旧版本整个重来。
# 2: ply2gltf 去重改成连骨骼段号一起比 (以前不同段上局部几何相同的部件被当成重复删掉, 256 个 PLY 共 15100 个面),
#    用到 ply2gltf.export 的步骤 (战斗标记模型 / 游戏数据里的手持物与脸 / 角色模型 / 技能特效) 重做, 其余保留
PARTIAL = {'1': (['models', 'preview', 'game', 'actors', 'effects'], ['models', 'preview', 'game', 'effects'])}

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)


def _argv(*a):
    sys.argv = ['extractor'] + [str(x) for x in a]


def _mod(name, *argv):
    """有的模块在 import 时就读 sys.argv (export_records / export_tianshu), 先设好再 import"""
    _argv(*argv)
    return importlib.import_module(name)


def _masks():
    # 打包后数据文件在 sys._MEIPASS 下
    base = getattr(sys, '_MEIPASS', os.path.join(HERE, '..', 'godot', 'data'))
    for p in (os.path.join(base, 'title_glyphs', 'masks.bin'), os.path.join(HERE, '..', 'godot', 'data', 'title_glyphs', 'masks.bin')):
        if os.path.exists(p):
            return p
    raise FileNotFoundError('masks.bin')


def step_ui(g, o):
    _mod('tsw2png').main(g, os.path.join(o, 'ui'))


def step_title(g, o):
    _mod('title_buttons_masks').main(o, _masks())


def step_text(g, o):
    _mod('extract_text', g, os.path.join(o, 'text')).main()


def step_stats(g, o):
    _mod('extract_stats').main(g, os.path.join(o, 'stats'))


def step_music(g, o):
    _mod('extract_music').main(g, os.path.join(o, 'text', 'music.json'))


def step_scene_map(g, o):
    _mod('match_scenes').main(g, os.path.join(o, 'text', 'maps.json'), os.path.join(o, 'text', 'wld_models.json'),
                              os.path.join(o, 'scene_map.json'))


def step_levels(g, o):
    _mod('build_levels').main(os.path.join(o, 'text', 'maps.json'), os.path.join(o, 'scene_map.json'),
                              os.path.join(o, 'text', 'map_graph.json'), os.path.join(o, 'levels'))


def step_scripts(g, o):
    _mod('disasm_script').main(g, os.path.join(o, 'scripts'))


def step_scenes(g, o):
    _mod('wld2gltf').run(g, os.path.join(o, 'scenes'))


def step_models(g, o):
    # 运行时只用到战斗的选择标记 SYS00017 (battle_hud.gd MARK_GLB)
    out = os.path.join(o, 'models', 'SYS', 'SYS00017.glb')
    os.makedirs(os.path.dirname(out), exist_ok=True)
    _mod('ply2gltf').export(g, ['SYS00017'], out)


def step_preview(g, o):
    _mod('skill_catalog').main(g, os.path.join(o, 'preview'))


def step_game(g, o):
    _mod('export_game').main(g, o)
    _mod('export_battle').main(g, o)
    _mod('game_lists').main(o)
    _mod('export_records', g, o).main()
    _mod('export_tianshu', g, o).main()
    _mod('export_minimap').main(g, o)   # 用 ui/index.json (ui 步骤) 找小地图图片


def step_actors(g, o):
    lst = os.path.join(o, 'game', 'actors_needed.txt')
    ids = [int(x) for x in open(lst).read().split() if x.strip()]
    m = _mod('export_actors')
    m.PROGRESS = progress
    m.main(g, os.path.join(o, 'game', 'actors'), ids)
    _mod('export_held').main(g, o)
    _mod('export_faces').main(g, o)
    _mod('export_ui_acts').main(g, o)


def step_effects(g, o):
    sk = ','.join(os.path.join(o, *p) for p in (('preview', 'skills.json'), ('game', 'battle_fx_src.json'), ('game', 'field_fx_src.json')))
    _mod('effects').main([g, os.path.join(o, 'effects'), '--skills', sk, '--extra', '7042:0-1,8139:0-7,8117:0', '--particles', '2095,2023'])


def step_audio(g, o):
    # 原版音乐 / 音效复制到 audio/ (游戏 Game.audio_path 优先读这里, 运行时不再碰原版目录)
    dst = os.path.join(o, 'audio')
    os.makedirs(os.path.join(dst, 'Music'), exist_ok=True)
    os.makedirs(os.path.join(dst, 'ACT'), exist_ok=True)
    pairs = [(os.path.join(g, 'Music', f), os.path.join(dst, 'Music', f))
             for f in os.listdir(os.path.join(g, 'Music')) if os.path.isfile(os.path.join(g, 'Music', f))]
    pairs.append((os.path.join(g, 'ACT', 'all.snd'), os.path.join(dst, 'ACT', 'all.snd')))
    for src, d in pairs:
        _copy(src, d)


def _copy(src, dst):
    # 只复制内容: copy2 会带上原版文件的属性 (网络盘上 chflags 报 Operation not permitted; Windows 只读属性会让下次覆盖失败)
    # 大小相同视为已复制 (中断后续跑不重复); 先写 .part 再改名, 中断不会留下半个文件
    if os.path.isfile(dst) and os.path.getsize(dst) == os.path.getsize(src):
        return
    shutil.copyfile(src, dst + '.part')
    os.replace(dst + '.part', dst)


def step_video(g, o):
    # 过场动画 VIDEO/*.bik → video/*.ogv (同 make video; 已转好的跳过)
    m = _mod('convert_video')
    m.PROGRESS = progress
    m.main([g, o])


# 顺序同 Makefile (ui → text → stats → music → scene-map → levels → disasm → scenes → preview → game-data)
STEPS = [
    ('ui', '界面图片', step_ui),
    ('title', '标题按钮', step_title),
    ('text', '文本', step_text),
    ('stats', '数值', step_stats),
    ('music', '音乐表', step_music),
    ('scene_map', '地图与场景配对', step_scene_map),
    ('levels', '关卡触发区', step_levels),
    ('scripts', '剧情脚本', step_scripts),
    ('scenes', '场景模型', step_scenes),
    ('models', '战斗标记模型', step_models),
    ('preview', '技能数据', step_preview),
    ('game', '游戏数据', step_game),
    ('actors', '角色模型', step_actors),
    ('effects', '技能特效', step_effects),
    ('audio', '音乐与音效', step_audio),
    ('video', '过场动画', step_video),
]

# ---------------- 《轩辕剑肆·黑龙舞兮云飞扬》(SWD4.exe; gameid.detect 认出来时走这一套) ----------------
# 只做黑龙运行时要读的 (godot/scripts 逐处核对) 和后面步骤要用的中间结果:
#   ui/ (含 acts.json)、text/ (swd4/menu_jizai_swd4.gd 读 text/gll/*.json; export_game / export_battle 也要)、scenes/、game/、
#   models/ (ui/acts.json 引用的 3D 界面模型: 标题竹简 SYS00019 / 00020、选目标标记 SYS00017 …)、effects/、audio/、video/
# 苍之涛专有、黑龙不做的: title (标题按钮字形是苍之涛的字)、stats / preview (extract_stats 只认苍之涛 ObjDATA; 黑龙数值在 battle.json)、
#   scripts / scene_map / levels (运行时不读, 黑龙后面的步骤也不用)、export_records / export_tianshu (苍之涛的记载 / 天书; 黑龙用下面三个 export_swd4_*)
# 黑龙自己的提取规则版本: 写进 .steps/version / complete 的是 'swd4-<n>' (和苍之涛的整数不会相同, 游戏按 GameProfiles 的 extract_version 判断);
#   改黑龙的步骤只加这个, 苍之涛的 VERSION 不动 (苍之涛玩家不用重新提取)
VERSION_SWD4 = 4   # 2 = ATK 0x06 / 0x07 按粒子系统导出 (墨家拳拳影 3024、普攻火花 3000 等), 招式引用的粒子和外观一起导出
#                    3 = 敌人死亡爆炸粒子 3007 / 3008 (0x456ae4, swd4/battle_swd4.gd _death_fx)
#                    4 = 事件 7980–8000 (Talks3 上限以前按苍之涛写死 7979): 天书茅屋、墨家大寨→无名山丘迷宫的入口事件
# 黑龙旧版本只重做的步骤 (同 PARTIAL): swd4-2 → 特效 + 游戏数据, swd4-3 → 游戏数据
PARTIAL_SWD4 = {'swd4-2': (['effects', 'game'], ['effects']), 'swd4-3': (['game'], [])}   # swd4-3 → 只重跑游戏数据 (覆盖写事件 JSON, 不删目录)


def _ci(root, *parts):
    """原版目录里的路径, 不分大小写 (黑龙是 Act / Video / ObjData.GLL, 苍之涛是 ACT / VIDEO / ObjDATA.GLL; Windows 本来就不分)"""
    p = root
    for x in parts:
        q = os.path.join(p, x)
        if not os.path.exists(q) and os.path.isdir(p):
            q = next((os.path.join(p, n) for n in os.listdir(p) if n.lower() == x.lower()), q)
        p = q
    return p


def s4_game(g, o):
    _mod('export_game').main(g, o)
    _mod('export_battle').main(g, o)        # 黑龙分支 main_swd4 (objdata_swd4 / level_swd4)
    _mod('game_lists').main(o)              # 黑龙分支 main_swd4: 只写 actors_needed.txt
    _mod('export_minimap').main(g, o)       # 用 ui/index.json
    _mod('export_swd4_prodlist', g, o).main()   # game/sw4_prodlist.json (天书生产清单, MAPS.DAT 段 10–13)
    _mod('export_swd4_tianshu_objs', _ci(g, 'ObjData.GLL'), os.path.join(o, 'game', 'tianshu_objs.json')).main()   # 天书设施记录 9901–9929
    races = _mod('export_swd4_ts_races').races(_ci(g, 'MAPS.DAT'))   # 种族名 (MAPS.DAT 段 8), 同 export_swd4_ts_races.py 命令行的输出
    with open(os.path.join(o, 'game', 'ts4_races.json'), 'w', encoding='utf-8') as f:
        import json
        json.dump(races, f, ensure_ascii=False, indent=1)


def s4_actors(g, o):
    step_actors(g, o)   # 角色模型 (actors_needed.txt) → 手持物 → 表情 → 界面 ACT (acts.json, 黑龙 3D 帧带 model)
    # 按 ACT 换贴图 (MAPS.DAT 第 19 段) 跟提取结果走 (GameProfiles tex_swaps_file); 要 faces.json、ui/acts.json 和 game/actors
    _mod('export_tex_swaps').main(g, o, os.path.join(o, 'game', 'tex_swaps.json'))


def s4_models(g, o):
    # 界面 ACT 的 3D 帧引用的模型 (export_ui_acts 黑龙分支写的 {"model": "models/<类>/<PLY>.glb"}), 每个按自己的 PLY 单独导出
    import json
    acts = json.load(open(os.path.join(o, 'ui', 'acts.json'), encoding='utf-8'))
    need = set()
    for qs in acts.values():
        for e in qs.values():
            for fr in e.get('frames', []):
                if len(fr) > 5 and isinstance(fr[5], dict) and fr[5].get('model'):
                    need.add(fr[5]['model'])
    m = _mod('ply2gltf')
    for rel in sorted(need):
        out = os.path.join(o, *rel.split('/'))
        if os.path.exists(out):
            continue
        os.makedirs(os.path.dirname(out), exist_ok=True)
        m.export(g, [os.path.splitext(os.path.basename(rel))[0]], out + '.part')
        os.replace(out + '.part', out)


def s4_effects(g, o):
    # 招式特效: ATK 脚本里的 effect 全在 battle.json (黑龙没有 skill_catalog 的 preview/skills.json); 逻辑 35 帧/秒。
    # --extra 13 项 / 粒子 3022: 同开发机 out/swd4_survey/ext 的导出 (development.md 2026-11-30「黑龙技能特效补全」;
    #   6039_1 收伏、6513 / 6014 / 6056 见 swd4/battle_swd4.gd; 其余几项和 3022 是更早一次导出留下的, 来源未确认, 照开发机保留)
    # 粒子 1000 收伏 / 1001 跑步白烟 / 1005 替身 / 3007 爆炸、3008 機關爆炸 (敌人死亡 0x456ae4) (程序直接建, swd4/battle_swd4.gd)
    _mod('effects').main([g, os.path.join(o, 'effects'), '--skills', os.path.join(o, 'game', 'battle.json'),
                          '--extra', '35:231,6006:0,6037:0,6038:0,6039:0-1,6048:0,7104:0,8999:0,9007:1,6513:0,6014:0,6056:0',
                          '--particles', '1000,1001,1005,3022,3007,3008', '--fps', '35'])


def s4_audio(g, o):
    # 同苍之涛: 音乐 Music/ 和音效 Act/all.snd 复制到 audio/ (游戏读 audio/Music、audio/ACT/all.snd)
    dst = os.path.join(o, 'audio')
    os.makedirs(os.path.join(dst, 'Music'), exist_ok=True)
    os.makedirs(os.path.join(dst, 'ACT'), exist_ok=True)
    music = _ci(g, 'Music')
    pairs = [(os.path.join(music, f), os.path.join(dst, 'Music', f)) for f in os.listdir(music) if os.path.isfile(os.path.join(music, f))]
    pairs.append((_ci(g, 'ACT', 'all.snd'), os.path.join(dst, 'ACT', 'all.snd')))
    for src, d in pairs:
        _copy(src, d)


def s4_video(g, o):
    # 过场动画 Video/*.bik → video/*.ogv (同苍之涛 convert_video; 全部 23 段都转, 含事件 2035 播的 Rich6Demo)
    m = _mod('convert_video')
    m.PROGRESS = progress
    if not os.path.isdir(os.path.join(g, 'VIDEO')):   # convert_video 按 <游戏>/VIDEO 找; 黑龙原版是 Video, Windows / mac 不分大小写
        raise SystemExit('找不到过场动画目录 Video')
    m.main([g, o])


STEPS_SWD4 = [
    ('ui', '界面图片', step_ui),
    ('text', '文本', step_text),
    ('music', '音乐表', step_music),
    ('scenes', '场景模型', step_scenes),
    ('game', '游戏数据', s4_game),
    ('actors', '角色模型', s4_actors),
    ('models', '界面模型', s4_models),
    ('effects', '技能特效', s4_effects),
    ('audio', '音乐与音效', s4_audio),
    ('video', '过场动画', s4_video),
]
WIPE_SWD4 = ['ui', 'text', 'scenes', 'game', 'models', 'effects']   # 版本变化时删掉 (不含 audio / video)


def _game_steps(kind):
    """(步骤表, 写进 .steps 的版本字符串, 版本变化时删的目录)"""
    if kind == 'swd4':
        return STEPS_SWD4, 'swd4-%d' % VERSION_SWD4, WIPE_SWD4
    return STEPS, str(VERSION), WIPE


# ---------------- 高清 (--hd 2|4): Real-ESRGAN 放大, 同 make hd / make hd4 (发行版只要贴图 tex/ 和界面图, 不写整份 GLB) ----------------
HD_CACHE = os.path.join('_cache', 'out_realesr-animevideov3_x2')
HD_VERSION = 3   # 高清规则版本: 和结果目录 .steps/hdversion 不同时整个目录删掉重做
#   3 = Windows 改用 DirectML (Vulkan 版在部分笔记本上花屏) + 更严的坏图检查; 2 = 检查黑图; 1 生成的可能有全黑贴图
HD_ONNX = os.path.join('models', 'realesr-animevideov3-x2.onnx')   # 高清放大程序包里 (和 realesrgan 同一个模型, tools/ncnn2onnx.py 转)


def hd_steps(ext, scale, esrgan):
    """[(步骤名, 说明, 函数, 结果目录)]; 4K = 2K 的放大结果再 ×2, 所以先做 2K (2K 也能用)"""
    d2, d4 = ext.rstrip('/\\') + '_hd', ext.rstrip('/\\') + '_4k'
    onnx = os.path.join(os.path.dirname(esrgan), HD_ONNX)
    # Windows: onnxruntime DirectML (显卡不行自动用 CPU); 2026-11-08 用户笔记本 Vulkan (realesrgan) 每批设备丢失、结果花屏
    eng = ['--onnx', onnx] if os.name == 'nt' and os.path.isfile(onnx) else []

    def up2(g, o):
        m = _mod('hd_assets')
        m.PROGRESS = progress
        m.main([ext, d2, '--esrgan', esrgan, '--no-glb', '--keep-cache', '--tile', '128'] + eng)

    def tex2(g, o):
        _mod('hd_textures').main(ext, d2, 2)

    def up4(g, o):
        m = _mod('hd_assets')
        m.PROGRESS = progress
        m.main([ext, d4, '--esrgan', esrgan, '--base', os.path.join(d2, HD_CACHE), '--no-glb', '--keep-cache', '--tile', '128'] + eng)

    def tex4(g, o):
        _mod('hd_textures').main(ext, d4, 4)
    steps = [('hd2', '2K 放大贴图', up2, d2), ('hd2tex', '2K 整理贴图', tex2, d2)]
    if scale == 4:
        steps += [('hd4', '4K 放大贴图', up4, d4), ('hd4tex', '4K 整理贴图', tex4, d4)]
    return steps


def run_hd(ext, scale, esrgan):
    """高清素材 → <提取目录>_hd (2K) / <提取目录>_4k (4K); 每步完成写 <结果目录>/.steps/<步>.done, 中断后接着做;
    全部完成写 <结果目录>/.steps/complete (游戏只认有 complete 的), 删掉放大缓存"""
    if not os.path.isfile(os.path.join(ext, '.steps', 'complete')):
        emit('FAIL check 素材还没有提取完')
        return 1
    if not os.path.isfile(esrgan):
        emit('FAIL check 找不到放大程序 ' + esrgan)
        return 1
    steps = hd_steps(ext, scale, esrgan)
    for d in {x[3] for x in steps}:
        vf = os.path.join(d, '.steps', 'hdversion')
        if os.path.isdir(d) and (not os.path.exists(vf) or open(vf).read().strip() != str(HD_VERSION)):
            # 旧规则生成的 (可能有坏图): 整个重做; 删不掉的 (别的程序开着, 例 旧版游戏把日志写在这里) 跳过, 不影响重做
            shutil.rmtree(d, ignore_errors=True)
            for sub in ('.steps', 'tex'):   # 这两处一定要清掉: 留下 complete / 旧黑图会被当成已完成 / 已有
                shutil.rmtree(os.path.join(d, sub), ignore_errors=True)
        os.makedirs(os.path.join(d, '.steps'), exist_ok=True)
        open(vf, 'w').write('%d\n' % HD_VERSION)
    t_all = time.time()
    for k, (name, desc, fn, d) in enumerate(steps):
        marks = os.path.join(d, '.steps')
        os.makedirs(marks, exist_ok=True)
        mark = os.path.join(marks, name + '.done')
        if os.path.exists(mark):
            emit('SKIP', name)
            continue
        emit('STEP', k + 1, len(steps), name, desc)
        t0 = time.time()
        real = sys.stdout
        sys.stdout = sys.stderr
        try:
            fn(None, None)
        except (Exception, SystemExit) as e:  # noqa: BLE001
            traceback.print_exc()
            emit('FAIL', name, (str(e) if isinstance(e, SystemExit) else repr(e))[:300].replace('\n', ' '))
            return 1
        finally:
            sys.stdout = real
        open(mark, 'w').write('%.1f\n' % (time.time() - t0))
        emit('DONE', name, '%.1f' % (time.time() - t0))
        if name in ('hd2tex', 'hd4tex'):
            open(os.path.join(marks, 'complete'), 'w').write('%d\n' % (2 if name == 'hd2tex' else 4))
    for d in {x[3] for x in steps}:   # 放大缓存 (2K 约 2.4GB) 用完删掉; 4K 要用 2K 的缓存, 所以最后一起删
        shutil.rmtree(os.path.join(d, '_cache'), ignore_errors=True)
    emit('ALL_DONE', '%.1f' % (time.time() - t_all))
    return 0


def run_hd_video(game, ext, esrgan):
    """过场动画 2 倍高清 → <提取目录>_hdvideo/video/<名>.ogv (convert_video.hd_segmented)。
    单独一个目录: 不跟着贴图高清 (run_hd) 的版本重做被删, 也不需要先生成高清贴图; 做完一个视频游戏就能用一个。
    放大用放大程序包里的 ONNX 模型 (onnxruntime; Windows 走 DirectML), 没有就用 realesrgan 程序。
    每 30 秒一段, 中断后已完成的视频和分段都保留"""
    if not os.path.isdir(os.path.join(game, 'VIDEO')):
        emit('FAIL check 游戏目录里没有 VIDEO 文件夹')
        return 1
    onnx = os.path.join(os.path.dirname(esrgan), HD_ONNX)
    if os.path.isfile(onnx):
        eng = ['--onnx', onnx]
    elif os.path.isfile(esrgan):
        eng = ['--esrgan', esrgan]
    else:
        emit('FAIL check 找不到放大程序 ' + esrgan)
        return 1
    out = ext.rstrip('/\\') + '_hdvideo'
    emit('STEP', 1, 1, 'hdvideo', '高清过场动画')
    t0 = time.time()
    real = sys.stdout
    sys.stdout = sys.stderr
    try:
        m = _mod('convert_video')
        m.PROGRESS = progress
        m.main([game, ext, '--hd', out] + eng)
    except (Exception, SystemExit) as e:  # noqa: BLE001
        traceback.print_exc()
        emit('FAIL', 'hdvideo', (str(e) if isinstance(e, SystemExit) else repr(e))[:300].replace('\n', ' '))
        return 1
    finally:
        sys.stdout = real
    emit('DONE', 'hdvideo', '%.1f' % (time.time() - t0))
    emit('ALL_DONE', '%.1f' % (time.time() - t0))
    return 0


# 版本变化时删掉的提取结果 (不含 audio / video)
WIPE = ['ui', 'text', 'stats', 'scene_map.json', 'levels', 'scripts', 'scenes', 'models', 'preview', 'game', 'effects']

MODULES = ['tsw2png', 'title_buttons_masks', 'extract_text', 'extract_stats', 'extract_music', 'match_scenes',
           'build_levels', 'disasm_script', 'wld2gltf', 'ply2gltf', 'skill_catalog', 'export_game', 'export_battle',
           'game_lists', 'export_records', 'export_tianshu', 'export_actors', 'export_held', 'export_faces',
           'export_ui_acts', 'effects', 'convert_video', 'export_minimap', 'apply_update', 'hd_assets', 'hd_textures',
           # 黑龙 (STEPS_SWD4) 另外用到的
           'gameid', 'objdata_swd4', 'level_swd4', 'export_tex_swaps', 'export_swd4_prodlist', 'export_swd4_tianshu_objs',
           'export_swd4_ts_races']


# 提取工具用到的第三方库 (tools/ 下全部模块的 import 扫出来的; 新加依赖要同时加到 extractor.spec 和打包脚本的 pip 列表)
THIRD_PARTY = ['numpy', 'PIL', 'opencc', 'pefile', 'capstone', 'onnxruntime']


def selftest():
    """打包检查: 模块都能导入 (export_records / export_tianshu 在 import 时读 argv, 跳过)、数据文件在、ffmpeg 有 Theora"""
    bad = []
    for m in MODULES:
        if m in ('export_records', 'export_tianshu'):
            if importlib.util.find_spec(m) is None:
                bad.append(m)
            continue
        try:
            _mod(m)
        except Exception as e:  # noqa: BLE001
            bad.append('%s: %r' % (m, e))
    # 第三方库要真的导入 (上面跳过的 export_tianshu 顶层就 import capstone / pefile; 2026-11-07 打包漏了 capstone, 提取到天书一步才报错)
    for m in THIRD_PARTY:
        try:
            importlib.import_module(m)
        except Exception as e:  # noqa: BLE001
            bad.append('第三方库 %s: %r' % (m, e))
    try:   # capstone 带原生库, 实际反汇编一条指令
        import capstone
        ins = list(capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_32).disasm(b'\x55', 0))
        emit('capstone', ins[0].mnemonic if ins else '?')
        if not ins or ins[0].mnemonic != 'push':
            bad.append('capstone 反汇编结果不对')
    except Exception as e:  # noqa: BLE001
        bad.append('capstone: %r' % e)
    try:   # onnxruntime 带原生库 (+ VC++ 运行库); Windows 要有 DirectML
        import onnxruntime as ort
        emit('onnxruntime', ort.__version__, ','.join(ort.get_available_providers()))
        if os.name == 'nt' and 'DmlExecutionProvider' not in ort.get_available_providers():
            bad.append('onnxruntime 没有 DirectML (要装 onnxruntime-directml)')
    except Exception as e:  # noqa: BLE001
        bad.append('onnxruntime: %r' % e)
    try:
        emit('masks', _masks())
    except Exception as e:  # noqa: BLE001
        bad.append('masks.bin: %r' % e)
    try:   # 黑龙: disasm_script.use_game 从自己所在目录读战斗指令覆盖表 (extractor.spec 的 datas)
        ds = importlib.import_module('disasm_script')
        p = os.path.join(os.path.dirname(os.path.abspath(ds.__file__)), 'battle_vm_swd4.json')
        emit('battle_vm_swd4', p if os.path.isfile(p) else '没有')
        if not os.path.isfile(p):
            bad.append('battle_vm_swd4.json 没打包进来')
    except Exception as e:  # noqa: BLE001
        bad.append('battle_vm_swd4.json: %r' % e)
    emit('utf8_mode', sys.flags.utf8_mode)
    if getattr(sys, 'frozen', False) and os.name == 'nt' and not sys.flags.utf8_mode:
        bad.append('没有开 UTF-8 模式 (extractor.spec 的 X utf8)')
    cv = importlib.import_module('convert_video')
    emit('ffmpeg', cv._bin('ffmpeg'), 'libtheora' if cv.libtheora() else '无 libtheora')
    if not cv.libtheora() and cv._bin('ffmpeg2theora') == 'ffmpeg2theora' and not shutil.which('ffmpeg2theora'):
        bad.append('ffmpeg 没有 libtheora 编码器, 也找不到 ffmpeg2theora')
    else:   # 实际编一段: 1 秒测试画面 + 正弦音 → .ogv (同过场动画的编码流程)
        import tempfile
        tmp = tempfile.mkdtemp(prefix='czt_selftest_')
        try:
            src = os.path.join(tmp, 'src.mkv')
            cv.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc=size=320x240:rate=15:duration=1',
                    '-f', 'lavfi', '-i', 'sine=duration=1', '-c:v', 'ffv1', '-c:a', 'flac', src])
            out = os.path.join(tmp, 'out.ogv')
            cv.encode(['-i', src], src, out, tmp, 8)
            r = cv._sp(['ffprobe', '-v', 'error', '-show_entries', 'stream=codec_name', '-of', 'csv=p=0', out],
                       capture_output=True, text=True)
            codecs = sorted(r.stdout.split())
            emit('encode', ','.join(codecs))
            if codecs != ['theora', 'vorbis']:
                bad.append('Theora 编码结果不对: %s' % codecs)
        except (Exception, SystemExit) as e:  # noqa: BLE001
            bad.append('Theora 编码失败: %s' % e)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    for b in bad:
        emit('BAD', b)
    emit('SELFTEST', 'OK' if not bad else 'FAIL')
    return 1 if bad else 0


def emit(*a):
    print(*a, flush=True)


_prog_t = 0.0


def progress(done, total, label=''):
    """步骤内进度 (慢的步骤: 角色模型按个数、过场动画按字节): PROG <已完成> <总数> <名称>; 最多每 0.5 秒一行, 完成时必出"""
    global _prog_t
    now = time.time()
    if done < total and now - _prog_t < 0.5:
        return
    _prog_t = now
    # 步骤运行时 sys.stdout 换成了 stderr (工具日志), 进度行要写到真正的 stdout
    print('PROG', int(done), int(total), str(label).replace('\n', ' '), file=sys.__stdout__, flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--game')
    ap.add_argument('--out')
    ap.add_argument('--selftest', action='store_true')
    ap.add_argument('--only', default='')
    ap.add_argument('--force', action='store_true')
    ap.add_argument('--expect', default='', help='czt / swd4: 正版目录必须是这部游戏 (黑龙的游戏端传; 苍之涛的游戏端不传)')
    ap.add_argument('--hd', type=int, choices=(2, 4), help='高清素材: 放大 --out (提取目录) 里的贴图, 要 --esrgan')
    ap.add_argument('--esrgan', default='')
    ap.add_argument('--hd-video', action='store_true', help='过场动画 2 倍高清: 要 --game、--out (提取目录) 和 --esrgan (用它旁边的 ONNX 模型)')
    ap.add_argument('--apply-update', help='自动更新: 替换安装目录里的文件 (见 tools/apply_update.py)')
    ap.add_argument('--sha256', default='')
    ap.add_argument('--target')
    ap.add_argument('--wait-pid', type=int, default=0)
    ap.add_argument('--relaunch', default='')
    a = ap.parse_args()
    if a.apply_update:
        if not a.target:
            ap.error('--apply-update 需要 --target')
        return _mod('apply_update').main(a)
    if a.selftest:
        return selftest()
    if a.hd_video:
        if not a.game or not a.out or not a.esrgan:
            ap.error('--hd-video 需要 --game、--out 和 --esrgan')
        return run_hd_video(os.path.abspath(a.game), os.path.abspath(a.out), os.path.abspath(a.esrgan))
    if a.hd:
        if not a.out or not a.esrgan:
            ap.error('--hd 需要 --out (提取目录) 和 --esrgan')
        return run_hd(os.path.abspath(a.out), a.hd, os.path.abspath(a.esrgan))
    if not a.game or not a.out:
        ap.error('需要 --game 和 --out')
    game, out = os.path.abspath(a.game), os.path.abspath(a.out)
    gameid = importlib.import_module('gameid')
    kind = gameid.detect(game) if os.path.isdir(game) else ''   # 看到 SWD4.exe 是黑龙, 否则按苍之涛 (同时设好 Big5 / cp950 解码表)
    if a.expect and kind != a.expect:   # 游戏端 (黑龙) 传 --expect: 选错成另一部游戏的目录时不提取
        emit('FAIL check ' + {'swd4': '不是《轩辕剑肆·黑龙舞兮云飞扬》的安装目录（缺少 SWD4.exe）',
                              'czt': '不是《轩辕剑外传·苍之涛》的安装目录'}.get(a.expect, '游戏不对'))
        return 1
    if kind == 'swd4':
        if not os.path.isdir(_ci(game, 'Model')) or not os.path.isfile(_ci(game, 'ACT', 'all.snd')):
            emit('FAIL check 不是《轩辕剑肆·黑龙舞兮云飞扬》的安装目录（缺少 Model 或 Act/all.snd）')
            return 1
    elif not os.path.isdir(os.path.join(game, 'Model')) or not os.path.isfile(os.path.join(game, 'ACT', 'all.snd')):
        emit('FAIL check 不是《轩辕剑外传·苍之涛》的安装目录（缺少 Model 或 ACT/all.snd）')
        return 1
    steps, ver, wipe = _game_steps(kind)
    only = set(x for x in a.only.split(',') if x)
    marks = os.path.join(out, '.steps')
    os.makedirs(marks, exist_ok=True)
    vf = os.path.join(marks, 'version')
    old = open(vf).read().strip() if os.path.exists(vf) else ''
    if old and old.startswith('swd4-') != (kind == 'swd4'):
        # 提取目录里是另一部游戏的结果: 不删 (默认目录两部游戏不同: extracted / extracted_swd4, 只有手动指错才会到这里)
        emit('FAIL check 提取目录里已经是另一部游戏的素材，请换一个目录：' + out)
        return 1
    partial = PARTIAL_SWD4 if kind == 'swd4' else PARTIAL
    if old in partial and not a.force:   # 旧版本: 只重做受影响的步骤
        psteps, pdirs = partial[old]
        for s in psteps:
            p = os.path.join(marks, s + '.done')
            if os.path.exists(p):
                os.remove(p)
        if os.path.exists(os.path.join(marks, 'complete')):
            os.remove(os.path.join(marks, 'complete'))
        for d in pdirs:
            p = os.path.join(out, d)
            if os.path.isdir(p):
                shutil.rmtree(p)
        open(vf, 'w').write('%s\n' % ver)
    elif old != ver or a.force:
        # 提取规则变了: 旧结果整个删掉重做 (有的工具按修改时间跳过已有文件, 只删 .done 不够);
        # 视频 (转一次很慢, 规则很少变) 和音频 (原样复制) 保留, 它们的步骤照样重跑, 已有文件跳过
        for f in glob.glob(os.path.join(marks, '*.done')) + glob.glob(os.path.join(marks, 'complete')):
            os.remove(f)   # 全新目录里还没有 complete, 用 glob 只删存在的
        for d in wipe if old or a.force else []:   # 只清提取器自己建过的目录 (有 version), 不碰开发用的 extracted/
            p = os.path.join(out, d)
            if os.path.isdir(p):
                shutil.rmtree(p)
            elif os.path.exists(p):
                os.remove(p)
        open(vf, 'w').write('%s\n' % ver)   # 苍之涛: str(VERSION), 和以前的 '%d' 写法字节相同
    t_all = time.time()
    todo = [s for s in steps if not only or s[0] in only]
    for k, (name, desc, fn) in enumerate(todo):
        mark = os.path.join(marks, name + '.done')
        if os.path.exists(mark):
            emit('SKIP', name)
            continue
        emit('STEP', k + 1, len(todo), name, desc)
        t0 = time.time()
        cwd = os.getcwd()
        try:
            # 各工具的日志打到 stderr, stdout 只留进度行
            real = sys.stdout
            sys.stdout = sys.stderr
            try:
                fn(game, out)
            finally:
                sys.stdout = real
                os.chdir(cwd)
        except (Exception, SystemExit) as e:  # noqa: BLE001  工具里有 sys.exit('原因')
            traceback.print_exc()
            msg = str(e) if isinstance(e, SystemExit) else repr(e)
            emit('FAIL', name, msg[:300].replace('\n', ' '))
            return 1
        open(mark, 'w').write('%.1f\n' % (time.time() - t0))
        emit('DONE', name, '%.1f' % (time.time() - t0))
    if not only:
        open(os.path.join(marks, 'complete'), 'w').write('%s\n' % ver)
    emit('ALL_DONE', '%.1f' % (time.time() - t_all))
    return 0


if __name__ == '__main__':
    multiprocessing.freeze_support()   # 打包后多进程 (场景导出) 的子进程从这里进入
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
        sys.stderr.reconfigure(encoding='utf-8', errors='replace')
    sys.exit(main())
