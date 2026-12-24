"""Check the arm64 LiveKit payload before export or inside a Godot APK."""
import struct
import sys
import zipfile
from pathlib import Path

LIBS = ("libgodot-livekit.android.arm64.so", "liblivekit.so", "liblivekit_ffi.so")


def check_elf(name, data):
    if data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", data, 18)[0] != 183:
        raise ValueError(f"{name} is not an arm64 ELF")
    offset, = struct.unpack_from("<Q", data, 32)
    size, count = struct.unpack_from("<HH", data, 54)
    loads = []
    for pos in range(offset, offset + size * count, size):
        kind, _, file_offset, address, _, _, _, alignment = struct.unpack_from("<II6Q", data, pos)
        if kind == 1:
            loads.append(alignment)
            if alignment < 16384 or (file_offset - address) % 16384:
                raise ValueError(f"{name} lacks 16 KB LOAD alignment ({alignment} bytes)")
    if not loads:
        raise ValueError(f"No LOAD segments in {name}")


def cpp_symbols(data, imports):
    """Strong imports / visible exports from ELF64 .dynsym and its linked string table."""
    offset, = struct.unpack_from("<Q", data, 40)
    size, count = struct.unpack_from("<HH", data, 58)
    sections = [struct.unpack_from("<IIQQQQIIQQ", data, offset + i * size) for i in range(count)]
    table = next((s for s in sections if s[1] == 11), None)
    if not table:
        raise ValueError("Missing dynamic symbol table")
    strings = sections[table[6]][4]
    for pos in range(table[4], table[4] + table[5], table[9]):
        index, info, visibility, section = struct.unpack_from("<IBBH", data, pos)
        if imports and (section or info >> 4 != 1):
            continue
        if not imports and (not section or visibility & 3 in (1, 2)):
            continue
        start = strings + index
        name = data[start:data.index(b"\0", start)]
        if b"__ndk1" in name:
            yield name


def verify(path):
    if path.is_dir():
        for name in LIBS:
            file = path / name if name == LIBS[0] else path / "android-arm64" / name
            check_elf(name, file.read_bytes())
        with zipfile.ZipFile(path / "libwebrtc.jar") as jar:
            if not any(n.endswith("/PeerConnection.class") for n in jar.namelist()):
                raise ValueError("Missing WebRTC Java API")
        return
    with zipfile.ZipFile(path) as apk:
        runtime = apk.read("lib/arm64-v8a/libc++_shared.so")
        check_elf("libc++_shared.so", runtime)
        exports = set(cpp_symbols(runtime, imports=False))
        imports = {}
        for name in LIBS:
            data = apk.read("lib/arm64-v8a/" + name)
            check_elf(name, data)
            exports.update(cpp_symbols(data, imports=False))
            imports[name] = set(cpp_symbols(data, imports=True))
        for name, required in imports.items():
            missing = required - exports
            if missing:
                raise ValueError(f"{name} requires newer libc++_shared.so: {sorted(missing)[:3]}")
        if not any(b"livekit/org/webrtc/PeerConnection;" in apk.read(n)
                   for n in apk.namelist() if n.startswith("classes") and n.endswith(".dex")):
            raise ValueError("WebRTC classes missing from DEX")
        for name in ("assets/addons/godot-livekit/godot-livekit.gdextension",
                     "assets/assets/livekit-MIT.txt"):
            apk.getinfo(name)


if __name__ == "__main__":
    try:
        verify(Path(sys.argv[1]))
    except (ValueError, KeyError, OSError, zipfile.BadZipFile, struct.error) as error:
        sys.exit(f"LiveKit validation failed: {error}")
    print("LiveKit arm64 libraries and Java API OK (16 KB)")
