// 苍之涛 · 攻略面板补丁工具
//
// 把 czt-patch.pck 里的脚本写进 czt.pck（原文件备份成 czt.pck.orig），可随时恢复。
// 纯 std 实现，不依赖 GDRE / Godot / Python，编译后约 300KB。
//
// 用法:
//   czt-patch-tool.exe              交互菜单
//   czt-patch-tool.exe --apply      直接打补丁
//   czt-patch-tool.exe --apply --force  跳过基线校验强制覆盖（目标 pck 与补丁基线不符时）
//   czt-patch-tool.exe --restore    直接恢复原版
//
// 补丁包 (czt-patch.pck) 自带 __patch__/manifest.txt:
//   逐条记录 路径 / 原版md5 / 补丁后md5 / replace|add。打补丁前对目标 pck (备份) 逐条比对:
//   目标 md5 必须等于「原版」或「补丁后」, 否则说明目标 pck 与补丁基线不符
//   (上游已更新 / 被别的补丁改过), 直接拒绝并列出冲突文件, 不会静默覆盖上游修复。
//
// PCK 格式 (Godot 4.4+, pack_version 4, 实测 4.7.2):
//   header 0x70:
//     0x00 "GDPC" | 0x04 pack_version | 0x08/0x0c/0x10 引擎版本 | 0x14 flags
//     0x18 u64 file_base | 0x20 u64 directory_offset | 0x28..0x68 reserved
//   目录 (在文件末尾): u32 条目数, 每条:
//     u32 path_len(向上对齐到 4) + path + u64 offset(相对 file_base) + u64 size + md5[16] + u32 flags

use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::process::Command;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn SetConsoleOutputCP(cp: u32) -> i32;
}

const HEADER: usize = 0x70;
const ALIGN: usize = 16;
const DATA_NAMES: [&str; 3] = ["czt-patch.pck", "patch.pck", "czt_patch.pck"];
/// 补丁包里的基线清单条目; 只用于校验, 不会写进目标 pck
const MANIFEST_PATH: &str = "__patch__/manifest.txt";

struct Item {
    path: String,
    offset: u64,
    size: u64,
    digest: [u8; 16],
    flags: u32,
}

struct Pck {
    raw: Vec<u8>,
    file_base: u64,
    items: Vec<Item>,
}

fn u32le(b: &[u8], o: usize) -> u32 {
    u32::from_le_bytes([b[o], b[o + 1], b[o + 2], b[o + 3]])
}

fn u64le(b: &[u8], o: usize) -> u64 {
    u64::from_le_bytes([b[o], b[o + 1], b[o + 2], b[o + 3], b[o + 4], b[o + 5], b[o + 6], b[o + 7]])
}

impl Pck {
    fn load(p: &Path) -> Result<Pck, String> {
        let raw = fs::read(p).map_err(|e| format!("读不了 {}: {}", p.display(), e))?;
        if raw.len() < HEADER || &raw[0..4] != b"GDPC" {
            return Err("不是 PCK 文件（magic 不是 GDPC）".into());
        }
        let file_base = u64le(&raw, 0x18);
        let dir_off = u64le(&raw, 0x20) as usize;
        if dir_off + 4 > raw.len() {
            return Err("PCK 目录偏移越界，文件可能损坏".into());
        }
        let count = u32le(&raw, dir_off) as usize;
        let mut off = dir_off + 4;
        let mut items = Vec::with_capacity(count);
        for _ in 0..count {
            if off + 4 > raw.len() {
                return Err("PCK 目录被截断".into());
            }
            let plen = u32le(&raw, off) as usize;
            off += 4;
            if off + plen > raw.len() {
                return Err("PCK 路径越界".into());
            }
            let path = String::from_utf8_lossy(&raw[off..off + plen])
                .trim_end_matches('\0')
                .to_string();
            off += plen;
            if off + 36 > raw.len() {
                return Err("PCK 条目被截断".into());
            }
            let offset = u64le(&raw, off);
            let size = u64le(&raw, off + 8);
            let mut digest = [0u8; 16];
            digest.copy_from_slice(&raw[off + 16..off + 32]);
            let flags = u32le(&raw, off + 32);
            off += 36;
            items.push(Item { path, offset, size, digest, flags });
        }
        Ok(Pck { raw, file_base, items })
    }

    fn data_of(&self, it: &Item) -> &[u8] {
        let s = self.file_base as usize + it.offset as usize;
        &self.raw[s..s + it.size as usize]
    }

    /// 校验目录里每个条目的 md5 与内容一致 (发现下载损坏 / 文件被截断)
    fn verify(&self) -> Result<(), String> {
        for it in &self.items {
            if md5(self.data_of(it)) != it.digest {
                return Err(format!("条目校验失败: {}", it.path));
            }
        }
        Ok(())
    }

    fn find(&self, path: &str) -> Option<&Item> {
        self.items.iter().find(|i| i.path == path)
    }

    fn rebuild(&self, repl: &HashMap<String, Vec<u8>>, adds: &[(String, Vec<u8>)]) -> Vec<u8> {
        let base = self.file_base as usize;
        let mut out: Vec<u8> = Vec::with_capacity(self.raw.len() + (1 << 16));
        out.extend_from_slice(&self.raw[..base]);
        let mut rows: Vec<(String, u64, u64, [u8; 16], u32)> = Vec::with_capacity(self.items.len() + adds.len());
        for it in &self.items {
            let owned;
            let data: &[u8] = match repl.get(&it.path) {
                Some(d) => d,
                None => {
                    owned = self.data_of(it).to_vec();
                    &owned
                }
            };
            while out.len() % ALIGN != 0 {
                out.push(0);
            }
            rows.push((it.path.clone(), (out.len() - base) as u64, data.len() as u64, md5(data), it.flags));
            out.extend_from_slice(data);
        }
        for (path, data) in adds {
            while out.len() % ALIGN != 0 {
                out.push(0);
            }
            rows.push((path.clone(), (out.len() - base) as u64, data.len() as u64, md5(data), 0));
            out.extend_from_slice(data);
        }
        while out.len() % ALIGN != 0 {
            out.push(0);
        }
        let dir_off = out.len();
        out.extend_from_slice(&(rows.len() as u32).to_le_bytes());
        for (path, off, size, digest, flags) in &rows {
            let pb = path.as_bytes();
            let plen = (pb.len() + 3) / 4 * 4;
            out.extend_from_slice(&(plen as u32).to_le_bytes());
            out.extend_from_slice(pb);
            out.extend(std::iter::repeat(0u8).take(plen - pb.len()));
            out.extend_from_slice(&off.to_le_bytes());
            out.extend_from_slice(&size.to_le_bytes());
            out.extend_from_slice(digest);
            out.extend_from_slice(&flags.to_le_bytes());
        }
        out[0x20..0x28].copy_from_slice(&(dir_off as u64).to_le_bytes());
        out
    }
}

/// 标准 MD5（PCK 条目里存的是内容摘要，替换文件后必须重算）
fn md5(input: &[u8]) -> [u8; 16] {
    const S: [u32; 64] = [
        7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9,
        14, 20, 5, 9, 14, 20, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 6, 10, 15,
        21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ];
    let mut k = [0u32; 64];
    for (i, kv) in k.iter_mut().enumerate() {
        *kv = ((i as f64 + 1.0).sin().abs() * 4294967296.0) as u32;
    }
    let mut a0: u32 = 0x67452301;
    let mut b0: u32 = 0xefcdab89;
    let mut c0: u32 = 0x98badcfe;
    let mut d0: u32 = 0x10325476;
    let mut msg = input.to_vec();
    let bit_len = (input.len() as u64) * 8;
    msg.push(0x80);
    while msg.len() % 64 != 56 {
        msg.push(0);
    }
    msg.extend_from_slice(&bit_len.to_le_bytes());
    for chunk in msg.chunks(64) {
        let mut m = [0u32; 16];
        for i in 0..16 {
            m[i] = u32le(chunk, i * 4);
        }
        let (mut a, mut b, mut c, mut d) = (a0, b0, c0, d0);
        for i in 0..64 {
            let (f, g) = match i / 16 {
                0 => ((b & c) | (!b & d), i),
                1 => ((d & b) | (!d & c), (5 * i + 1) % 16),
                2 => (b ^ c ^ d, (3 * i + 5) % 16),
                _ => (c ^ (b | !d), (7 * i) % 16),
            };
            let tmp = d;
            d = c;
            c = b;
            let sum = a
                .wrapping_add(f)
                .wrapping_add(k[i])
                .wrapping_add(m[g]);
            b = b.wrapping_add(sum.rotate_left(S[i]));
            a = tmp;
        }
        a0 = a0.wrapping_add(a);
        b0 = b0.wrapping_add(b);
        c0 = c0.wrapping_add(c);
        d0 = d0.wrapping_add(d);
    }
    let mut out = [0u8; 16];
    out[0..4].copy_from_slice(&a0.to_le_bytes());
    out[4..8].copy_from_slice(&b0.to_le_bytes());
    out[8..12].copy_from_slice(&c0.to_le_bytes());
    out[12..16].copy_from_slice(&d0.to_le_bytes());
    out
}

// ---------------- 补丁基线清单 ----------------

#[derive(Clone, Copy, PartialEq)]
enum Orig {
    Md5([u8; 16]),
    Absent,
    Unknown,
}

struct MEntry {
    path: String,
    orig: Orig,
    new: [u8; 16],
    add: bool,
}

struct Manifest {
    commit: String,
    label: String,
    entries: Vec<MEntry>,
}

fn unhex16(s: &str) -> Option<[u8; 16]> {
    if s.len() != 32 {
        return None;
    }
    let b = s.as_bytes();
    let mut out = [0u8; 16];
    for i in 0..16 {
        let hi = (b[i * 2] as char).to_digit(16)?;
        let lo = (b[i * 2 + 1] as char).to_digit(16)?;
        out[i] = ((hi << 4) | lo) as u8;
    }
    Some(out)
}

fn parse_manifest(text: &str) -> Option<Manifest> {
    let mut lines = text.lines();
    if lines.next()?.trim() != "CZTPATCH 1" {
        return None;
    }
    let mut commit = String::new();
    let mut label = String::new();
    let mut entries = Vec::new();
    for line in lines {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some(rest) = line.strip_prefix("base ") {
            let mut parts = rest.splitn(2, ' ');
            commit = parts.next().unwrap_or("").to_string();
            label = parts.next().unwrap_or("").to_string();
        } else if let Some(rest) = line.strip_prefix("file ") {
            let f: Vec<&str> = rest.split_whitespace().collect();
            if f.len() != 4 {
                continue;
            }
            let orig = match f[1] {
                "-" => Orig::Absent,
                "*" => Orig::Unknown,
                h => Orig::Md5(unhex16(h)?),
            };
            entries.push(MEntry {
                path: f[0].to_string(),
                orig,
                new: unhex16(f[2])?,
                add: f[3] == "add",
            });
        }
    }
    Some(Manifest { commit, label, entries })
}

fn exe_dir() -> PathBuf {
    std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|x| x.to_path_buf()))
        .unwrap_or_else(|| PathBuf::from("."))
}

fn find(names: &[&str], near: Option<&Path>) -> Option<PathBuf> {
    let mut dirs: Vec<PathBuf> = Vec::new();
    if let Some(n) = near {
        dirs.push(n.to_path_buf());
    }
    dirs.push(exe_dir());
    if let Ok(cwd) = std::env::current_dir() {
        dirs.push(cwd);
    }
    if let Some(p) = exe_dir().parent() {
        dirs.push(p.to_path_buf());
    }
    for d in dirs {
        for n in names {
            let p = d.join(n);
            if p.is_file() {
                return Some(p);
            }
        }
    }
    None
}

fn size_mb(p: &Path) -> f64 {
    fs::metadata(p).map(|m| m.len() as f64 / 1048576.0).unwrap_or(0.0)
}

fn size_kb(p: &Path) -> f64 {
    fs::metadata(p).map(|m| m.len() as f64 / 1024.0).unwrap_or(0.0)
}

fn same_file(a: &Path, b: &Path) -> bool {
    match (fs::read(a), fs::read(b)) {
        (Ok(x), Ok(y)) => x == y,
        _ => false,
    }
}

fn status(pck: &Path) -> &'static str {
    let bak = with_ext(pck, "orig");
    if !bak.is_file() {
        "未打补丁（还没有备份）"
    } else if same_file(pck, &bak) {
        "已备份，当前是原版"
    } else {
        "已打补丁"
    }
}

fn with_ext(p: &Path, ext: &str) -> PathBuf {
    let mut s = p.as_os_str().to_os_string();
    s.push(".");
    s.push(ext);
    PathBuf::from(s)
}

fn apply(pck: &Path, data: &Path, force: bool) -> Result<(), String> {
    let bak = with_ext(pck, "orig");
    if !bak.is_file() {
        fs::copy(pck, &bak).map_err(|e| format!("备份失败: {}", e))?;
        println!("  已备份原版 -> {}", bak.file_name().unwrap_or_default().to_string_lossy());
    } else {
        println!("  沿用已有备份 {}（保留最早的原版）", bak.file_name().unwrap_or_default().to_string_lossy());
    }
    let src = Pck::load(&bak)?;
    let patch = Pck::load(data)?;
    patch
        .verify()
        .map_err(|e| format!("补丁包损坏: {}（请重新下载 czt-patch.pck）", e))?;

    // 基线清单: 校验目标 pck 是否与补丁基线一致, 不符就拒绝 (避免覆盖上游更新)
    let manifest = patch
        .find(MANIFEST_PATH)
        .and_then(|it| std::str::from_utf8(patch.data_of(it)).ok())
        .and_then(parse_manifest);
    if let Some(m) = &manifest {
        println!("  补丁基线: {} ({})", m.label, m.commit);
        let src_md5: HashMap<&str, [u8; 16]> = src
            .items
            .iter()
            .map(|i| (i.path.as_str(), md5(src.data_of(i))))
            .collect();
        let mut conflicts: Vec<&str> = Vec::new();
        for e in &m.entries {
            let cur = src_md5.get(e.path.as_str());
            let ok = if e.add {
                cur.is_none() || cur == Some(&e.new)
            } else {
                match e.orig {
                    Orig::Md5(o) => cur == Some(&o) || cur == Some(&e.new),
                    Orig::Unknown => true,
                    Orig::Absent => cur.is_none() || cur == Some(&e.new),
                }
            };
            if !ok {
                conflicts.push(e.path.as_str());
            }
        }
        if !conflicts.is_empty() {
            if !force {
                let mut msg = format!("目标 czt.pck 与补丁基线不符: {} 个文件对不上\n", conflicts.len());
                for p in conflicts.iter().take(8) {
                    msg.push_str(&format!("    {}\n", p));
                }
                if conflicts.len() > 8 {
                    msg.push_str(&format!("    … 另有 {} 个\n", conflicts.len() - 8));
                }
                msg.push_str("  可能原因: czt.pck 已被上游更新 / 被其它补丁改过 / 已整合过本补丁。\n");
                msg.push_str("  已放弃, 原 pck 未改动。请下载与当前版本对应的补丁; 确需覆盖请加 --force");
                return Err(msg);
            }
            println!("  --force: 忽略 {} 个与基线不符的文件", conflicts.len());
        } else {
            println!("  基线校验通过: {} 个文件与补丁对应", m.entries.len());
        }
    }

    let have: HashSet<&str> = src.items.iter().map(|i| i.path.as_str()).collect();
    let mut repl: HashMap<String, Vec<u8>> = HashMap::new();
    let mut adds: Vec<(String, Vec<u8>)> = Vec::new();
    for it in &patch.items {
        if it.path == MANIFEST_PATH {
            continue; // 清单只用于校验, 不写进目标 pck
        }
        if have.contains(it.path.as_str()) {
            repl.insert(it.path.clone(), patch.data_of(it).to_vec());
        } else {
            adds.push((it.path.clone(), patch.data_of(it).to_vec()));
        }
    }
    let total = repl.len() + adds.len();
    if manifest.is_none() && (total == 0 || repl.len() * 2 < total) {
        return Err(format!(
            "补丁 {} 个脚本里只命中 {} 个 —— 版本对不上，已放弃（原 pck 未改动）",
            total,
            repl.len()
        ));
    }
    if total == 0 {
        return Err("补丁包里没有任何脚本，已放弃（原 pck 未改动）".into());
    }
    let out = src.rebuild(&repl, &adds);
    let tmp = with_ext(pck, "tmp");
    fs::write(&tmp, &out).map_err(|e| format!("写入失败: {}", e))?;
    fs::rename(&tmp, pck).map_err(|e| format!("替换失败: {}", e))?;
    print!("  补丁完成: 替换 {} 个脚本", repl.len());
    if !adds.is_empty() {
        let names: Vec<String> = adds
            .iter()
            .map(|(p, _)| p.rsplit('/').next().unwrap_or(p).to_string())
            .collect();
        print!("，新增 {} 个（{}）", adds.len(), names.join(", "));
    }
    println!();
    println!(
        "  输出 {} 字节，原版 {} 字节",
        out.len(),
        fs::metadata(&bak).map(|m| m.len()).unwrap_or(0)
    );
    Ok(())
}

fn restore(pck: &Path) -> Result<(), String> {
    let bak = with_ext(pck, "orig");
    if !bak.is_file() {
        return Err("没有备份文件，无法恢复".into());
    }
    let tmp = with_ext(pck, "tmp");
    fs::copy(&bak, &tmp).map_err(|e| format!("复制失败: {}", e))?;
    fs::rename(&tmp, pck).map_err(|e| format!("替换失败: {}", e))?;
    println!("  已恢复原版");
    Ok(())
}

fn launch(pck: &Path) {
    let exe = pck.parent().unwrap_or(Path::new(".")).join("czt.exe");
    if exe.is_file() {
        println!("  启动 {} ...", exe.file_name().unwrap_or_default().to_string_lossy());
        let _ = Command::new(&exe).current_dir(exe.parent().unwrap_or(Path::new("."))).spawn();
    }
}

fn menu(pck: &Path, data: Option<&Path>) {
    loop {
        println!();
        println!("{}", "=".repeat(54));
        println!("  苍之涛 · 攻略面板补丁工具");
        println!("{}", "=".repeat(54));
        println!("  游戏目录: {}", pck.parent().unwrap_or(Path::new(".")).display());
        println!("  czt.pck : {:.1} MB", size_mb(pck));
        println!("  状态    : {}", status(pck));
        match data {
            Some(d) => println!("  补丁数据: {} ({:.0} KB)", d.file_name().unwrap_or_default().to_string_lossy(), size_kb(d)),
            None => println!("  补丁数据: 没找到 czt-patch.pck"),
        }
        println!();
        println!("  [1] 打补丁（自动备份原 pck）");
        println!("  [2] 恢复原版");
        println!("  [3] 打补丁并启动游戏");
        println!("  [0] 退出");
        println!();
        print!("请选择: ");
        let _ = io::stdout().flush();
        let mut line = String::new();
        if io::stdin().read_line(&mut line).is_err() {
            return;
        }
        match line.trim() {
            "1" => {
                if let Some(d) = data {
                    if let Err(e) = apply(pck, d, false) {
                        println!("  {}", e);
                    }
                } else {
                    println!("  找不到补丁数据，无法打补丁");
                }
            }
            "2" => {
                if let Err(e) = restore(pck) {
                    println!("  {}", e);
                }
            }
            "3" => {
                if let Some(d) = data {
                    if apply(pck, d, false).is_ok() {
                        launch(pck);
                        return;
                    }
                } else {
                    println!("  找不到补丁数据，无法打补丁");
                }
            }
            "0" | "" => return,
            _ => {}
        }
    }
}

fn main() {
    unsafe {
        SetConsoleOutputCP(65001);
    }
    let args: Vec<String> = std::env::args().skip(1).collect();
    let restore_mode = args.iter().any(|a| a == "--restore");
    let apply_mode = args.iter().any(|a| a == "--apply");
    let force = args.iter().any(|a| a == "--force");

    let pck = match find(&["czt.pck"], None) {
        Some(p) => p,
        None => {
            println!("苍之涛 · 攻略面板补丁工具");
            println!("找不到 czt.pck —— 请把本程序放到游戏目录（czt.exe 旁边）再运行。");
            pause();
            std::process::exit(2);
        }
    };
    let data = find(&DATA_NAMES, pck.parent());

    if restore_mode {
        if let Err(e) = restore(&pck) {
            println!("  {}", e);
            pause();
            std::process::exit(3);
        }
        return;
    }
    if apply_mode {
        match data {
            Some(d) => {
                if let Err(e) = apply(&pck, &d, force) {
                    println!("  {}", e);
                    pause();
                    std::process::exit(4);
                }
            }
            None => {
                println!("找不到补丁数据 czt-patch.pck");
                pause();
                std::process::exit(2);
            }
        }
        return;
    }
    menu(&pck, data.as_deref());
}

fn pause() {
    print!("按回车键退出...");
    let _ = io::stdout().flush();
    let mut s = String::new();
    let _ = io::stdin().read_line(&mut s);
}
