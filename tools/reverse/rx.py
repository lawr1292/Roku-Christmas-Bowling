#!/usr/bin/env python3
"""
Tiny reverse-engineering helper for elfbowl.exe (read-only).

Finds where the game's code uses a name (a bitmap, sound or sprite name),
lists callers of a function, and prints disassembly with the strings the
code pushes annotated. Used to recover the original's game logic; see
NOTES.md for what has been decoded so far.

    pip install pefile capstone
    python tools/reverse/rx.py path/to/elfbowl.exe find MarkerHalf
    python tools/reverse/rx.py path/to/elfbowl.exe dis 0x412260
    python tools/reverse/rx.py path/to/elfbowl.exe callers 0x41237c
    python tools/reverse/rx.py path/to/elfbowl.exe uses 0x460554      (a global)
    python tools/reverse/rx.py path/to/elfbowl.exe dwords 0x458840 10

Addresses are virtual addresses as in NOTES.md.
"""
import struct
import sys

try:
    import pefile
    from capstone import Cs, CS_ARCH_X86, CS_MODE_32
except ImportError:
    sys.exit("needs:  pip install pefile capstone")


class Exe:
    def __init__(self, path):
        self.pe = pefile.PE(path)
        self.base = self.pe.OPTIONAL_HEADER.ImageBase
        with open(path, "rb") as fh:
            self.raw = fh.read()
        text = [s for s in self.pe.sections if s.Characteristics & 0x20000000][0]
        self.code = text.get_data()
        self.tva = self.base + text.VirtualAddress
        self.md = Cs(CS_ARCH_X86, CS_MODE_32)

    def cstr(self, va):
        off = self.pe.get_offset_from_rva(va - self.base)
        return self.raw[off:self.raw.index(b"\0", off)].decode("latin-1")

    def find_str(self, s):
        """Strings equal to `s`, or `s` plus an extension (MarkerHalf -> MarkerHalf.bmp)"""
        out, i, b = [], 0, s.encode()
        while True:
            i = self.raw.find(b"\0" + b, i)
            if i < 0:
                return out
            nxt = self.raw[i + 1 + len(b):i + 2 + len(b)]
            if nxt in (b"\0", b"."):
                try:
                    out.append(self.base + self.pe.get_rva_from_offset(i + 1))
                except Exception:
                    pass
            i += 1

    def code_refs(self, va):
        pat, out, j = struct.pack("<I", va), [], 0
        while True:
            j = self.code.find(pat, j)
            if j < 0:
                return out
            out.append(self.tva + j)
            j += 1

    def fstart(self, a):
        o = a - self.tva
        while o > 0 and self.code[o:o + 3] != b"\x55\x8b\xec":   # push ebp; mov ebp, esp
            o -= 1
        return self.tva + o

    def callers(self, addr):
        out = []
        for i in range(len(self.code) - 5):
            if self.code[i] == 0xE8 and self.tva + i + 5 + struct.unpack_from("<i", self.code, i + 1)[0] == addr:
                out.append(self.tva + i)
        return out

    def dis(self, start, maxn=300):
        n = 0
        for ins in self.md.disasm(self.code[start - self.tva:start - self.tva + maxn * 8], start):
            txt = "%08x  %-6s %s" % (ins.address, ins.mnemonic, ins.op_str)
            if ins.mnemonic == "push" and ins.op_str.startswith("0x4"):
                try:
                    s = self.cstr(int(ins.op_str, 16))
                    if 0 < len(s) < 40 and s.isprintable():
                        txt += '   ; "%s"' % s
                except Exception:
                    pass
            print(txt)
            n += 1
            if ins.mnemonic == "ret" or n >= maxn:
                break

    def dwords(self, va, n):
        off = self.pe.get_offset_from_rva(va - self.base)
        return list(struct.unpack_from("<%di" % n, self.raw, off))


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    x = Exe(sys.argv[1])
    cmd, arg = sys.argv[2], sys.argv[3]
    if cmd == "find":
        for va in x.find_str(arg):
            refs = x.code_refs(va)
            print("%s at %08x, used by: %s" % (x.cstr(va), va, ", ".join("%08x (fn %08x)" % (r, x.fstart(r)) for r in refs) or "-"))
    elif cmd == "dis":
        x.dis(int(arg, 16), int(sys.argv[4]) if len(sys.argv) > 4 else 300)
    elif cmd == "callers":
        for c in x.callers(int(arg, 16)):
            print("%08x in fn %08x" % (c, x.fstart(c)))
    elif cmd == "uses":
        for f in sorted({x.fstart(r) for r in x.code_refs(int(arg, 16))}):
            print("fn %08x" % f)
    elif cmd == "dwords":
        print(x.dwords(int(arg, 16), int(sys.argv[4]) if len(sys.argv) > 4 else 16))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
