#!/usr/bin/env python3
"""XOR/RC4-шифрование __TEXT,__cstring в собранном dylib.

  python3 tools/enc_cstring.py <dylib>            # XOR
  python3 tools/enc_cstring.py --strong <dylib>   # RC4-поток, ключ 16 байт
"""
import struct, sys, pathlib, random

MAGIC, FAT, LC_SEGMENT_64 = 0xFEEDFACF, 0xCAFEBABE, 0x19
strong = "--strong" in sys.argv
path = pathlib.Path(sys.argv[-1])
data = bytearray(path.read_bytes())

if struct.unpack_from(">I", data, 0)[0] == FAT:
    sys.exit("fat-бинарь: собери с ARCHS=arm64")
if struct.unpack_from("<I", data, 0)[0] != MAGIC:
    sys.exit("не 64-битный thin Mach-O")

ncmds = struct.unpack_from("<I", data, 16)[0]
off, target = 32, None
for _ in range(ncmds):
    cmd, cmdsize = struct.unpack_from("<II", data, off)
    if cmd == LC_SEGMENT_64 and data[off + 8:off + 24].split(b"\0")[0] == b"__TEXT":
        nsects = struct.unpack_from("<I", data, off + 64)[0]
        soff = off + 72
        
        for _ in range(nsects):
            if data[soff:soff + 16].split(b"\0")[0] == b"__cstring":
                target = (
                    struct.unpack_from("<Q", data, soff + 32)[0],
                    struct.unpack_from("<Q", data, soff + 40)[0],
                    struct.unpack_from("<I", data, soff + 48)[0]
                )
                break

            soff += 80

    if target:
        break
    off += cmdsize

    soff += 80
    if target:
        break
    off += cmdsize

if not target:
    sys.exit("__cstring не найдена")
addr, size, foff = target
if size < 16:
    sys.exit(f"__cstring слишком мала: {size}")

hdr = pathlib.Path("HMOOD/gen/cstring_info.h")
hdr.parent.mkdir(parents=True, exist_ok=True)

if strong:
    key = bytes(random.randrange(256) for _ in range(16))
    S = list(range(256)); j = 0
    for i in range(256):
        j = (j + S[i] + key[i % 16]) & 0xFF
        S[i], S[j] = S[j], S[i]
    i = j = 0
    for k in range(size):
        i = (i + 1) & 0xFF
        j = (j + S[i]) & 0xFF
        S[i], S[j] = S[j], S[i]
        data[foff + k] ^= S[(S[i] + S[j]) & 0xFF]
    hdr.write_text("#pragma once\n#include <stdint.h>\n#define CS_ALGO 1\n"
                   f"#define CS_SIZE {size}\n"
                   f"static const uint8_t CS_RC4KEY[16] = {{{','.join(map(str, key))}}};\n")
    print(f"__cstring: {size} байт, RC4")
else:
    key = random.randrange(1, 255)
    for k in range(size):
        data[foff + k] ^= (key + k * 31) & 0xFF
    hdr.write_text("#pragma once\n#include <stdint.h>\n#define CS_ALGO 0\n"
                   f"#define CS_SIZE {size}\n#define CS_KEY {key}\n")
    print(f"__cstring: {size} байт, XOR {key}")

path.write_bytes(bytes(data))
