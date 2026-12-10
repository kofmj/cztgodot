"""Godot 4.4+ PCK 读写 (pack_version 4, 实测 4.7.2 导出).

格式 (全部小端):
  header 0x70 字节:
    0x00 u32 magic "GDPC"
    0x04 u32 pack_version
    0x08 u32 version_major / 0x0c minor / 0x10 patch
    0x14 u32 pack_flags
    0x18 u64 file_base        (数据区起点, 导出默认 0x70)
    0x20 u64 directory_offset (文件表起点, 在文件末尾)
    0x28 16 * u32 reserved
    0x68 8 字节保留
  数据区: file_base 起, 各文件原始字节
  目录:   directory_offset 起
    u32 file_count
    每条: u32 path_len(已按 4 字节对齐, 含结尾 \\0) + path + u64 offset + u64 size + 16 字节 md5 + u32 flags

本模块只做「读 → 替换若干条 → 重排数据区 → 重写目录」, 其余字节原样搬运。
不依赖 GDRE / Godot, 纯标准库。
"""
import hashlib
import struct

HEADER_SIZE = 0x70
MAGIC = b"GDPC"
ALIGN = 16


class Pck:
    def __init__(self, raw: bytes):
        if raw[:4] != MAGIC:
            raise ValueError("不是 PCK 文件 (magic 不是 GDPC)")
        self.raw = raw
        self.pack_version, self.major, self.minor, self.patch, self.flags = \
            struct.unpack("<IIIII", raw[4:24])
        self.file_base = struct.unpack("<Q", raw[0x18:0x20])[0]
        self.dir_offset = struct.unpack("<Q", raw[0x20:0x28])[0]
        self.items = self._parse_dir()

    def _parse_dir(self):
        b, off = self.raw, self.dir_offset
        count = struct.unpack("<I", b[off:off + 4])[0]
        off += 4
        items = []
        for _ in range(count):
            plen = struct.unpack("<I", b[off:off + 4])[0]
            path = b[off + 4:off + 4 + plen].rstrip(b"\x00").decode("utf-8")
            off += 4 + plen
            foff, fsize = struct.unpack("<QQ", b[off:off + 16])
            md5 = b[off + 16:off + 32]
            flags = struct.unpack("<I", b[off + 32:off + 36])[0]
            off += 36
            items.append({"path": path, "offset": foff, "size": fsize,
                          "md5": md5, "flags": flags})
        # 目录尾部可能跟一段「结束标记」: GDRE 写回的 pck 是 8×00 + "GDPC" (共 12 字节),
        # Godot 自己导出的一般没有。引擎两种都接受, 所以这里只记录、不报错, 重写时原样带回。
        rest = b[off:]
        if len(rest) <= 16 and (rest.rstrip(b"\x00").endswith(MAGIC) or rest.strip(b"\x00") == b""):
            self.trailer = rest
        elif rest:
            raise ValueError(f"目录解析后剩余 {len(rest)} 字节, 格式与预期不符 (版本 {self.pack_version})")
        else:
            self.trailer = b""
        return items

    def read(self, path: str) -> bytes:
        for it in self.items:
            if it["path"] == path:
                s = self.file_base + it["offset"]      # offset 是相对 file_base 的
                return self.raw[s:s + it["size"]]
        raise KeyError(path)

    def paths(self):
        return [it["path"] for it in self.items]

    def rebuild(self, replacements: dict, additions: dict = None) -> bytes:
        """replacements: {路径: 新字节} 替换已有条目; additions: {路径: 新字节} 追加新条目。

        条目里的 offset 是相对 file_base 的, 所以数据区从 file_base 起排, 写回时再减回去。
        上游官方 pck 里没有我们新增的 guide_panel / portable 等文件, 必须靠 additions 补进去,
        否则 field.gdc 引用 GuidePanel 会报类找不到。
        """
        base = self.file_base
        out = bytearray(self.raw[:base])          # header + 到数据区起点的填充
        new_items = []
        for it in self.items:
            data = replacements.get(it["path"])
            if data is None:
                s = base + it["offset"]
                data = self.raw[s:s + it["size"]]
            pad = (-len(out)) % ALIGN
            out += b"\x00" * pad
            new_items.append({"path": it["path"], "offset": len(out) - base,
                              "size": len(data), "flags": it["flags"],
                              "md5": hashlib.md5(data).digest()})
            out += data
        for path, data in (additions or {}).items():
            pad = (-len(out)) % ALIGN
            out += b"\x00" * pad
            new_items.append({"path": path, "offset": len(out) - base,
                              "size": len(data), "flags": 0,
                              "md5": hashlib.md5(data).digest()})
            out += data
        pad = (-len(out)) % ALIGN
        out += b"\x00" * pad
        dir_off = len(out)
        out += struct.pack("<I", len(new_items))
        for it in new_items:
            pb = it["path"].encode("utf-8")
            plen = (len(pb) + 4) // 4 * 4          # 原 pck 的 path_len 含结尾 \0 并按 4 对齐
            out += struct.pack("<I", plen) + pb + b"\x00" * (plen - len(pb))
            out += struct.pack("<QQ", it["offset"], it["size"])
            out += it["md5"] + struct.pack("<I", it["flags"])
        out[0x20:0x28] = struct.pack("<Q", dir_off)
        out += self.trailer                       # 原 pck 的目录结束标记 (没有就是空)
        return bytes(out)


def load(path: str) -> Pck:
    with open(path, "rb") as f:
        return Pck(f.read())
