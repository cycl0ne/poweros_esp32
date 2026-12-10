#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""RFC 7932's static dictionary and word transforms, read from the
RFC's text and checked against the CRC-32s it gives:
rfc7932.py RFC_TXT OUT_DICTIONARY OUT_TRANSFORMS (scripts/fetch-brotli.sh).
"""
import re, sys, zlib
text = open(sys.argv[1], encoding="ascii").read()
# Pages' headers and footers out.
lines = [l for l in text.split("\n") if not l.startswith("RFC 7932 ") and not l.startswith("Alakuijala & Szabadka") and "\f" not in l]
body = "\n".join(lines)
a = body.index("Appendix A.  Static Dictionary Data")
b = body.index("The number of words for each length", a)
hexs = "".join(re.findall(r"^\s{6}([0-9a-f]+)\s*$", body[a:b], re.M))
d = bytes.fromhex(hexs)
assert len(d) == 122784, len(d)
assert zlib.crc32(d) == 0x5136cb04, hex(zlib.crc32(d))
open(sys.argv[2], "wb").write(d)
c = body.index("ID       Prefix     Transform            Suffix", b)
e = body.index("Appendix C.", c)
rows = re.findall(r'^\s+(\d+)\s+("(?:[^"\\]|\\.)*")\s+(\w+)\s+("(?:[^"\\]|\\.)*")\s*$', body[c:e], re.M)
assert len(rows) == 121, len(rows)
def unc(s):
    s = s[1:-1]
    out = bytearray(); i = 0
    while i < len(s):
        if s[i] == "\\" and s[i + 1] == "x":
            out.append(int(s[i + 2:i + 4], 16)); i += 4
        elif s[i] == "\\":
            n = s[i + 1]
            out += {"n": b"\n", "t": b"\t", "\"": b"\"", "\\": b"\\", "'": b"'"}.get(n, None) or (_ for _ in ()).throw(ValueError(n))
            i += 2
        else:
            out += s[i].encode("ascii"); i += 1
    return bytes(out)
kinds = {"Identity": 0, "FermentFirst": 1, "FermentAll": 2}
for k in range(1, 10):
    kinds["OmitFirst%d" % k] = 2 + k
    kinds["OmitLast%d" % k] = 11 + k
seq = bytearray()
out = []
for i, (ident, pre, kind, suf) in enumerate(rows):
    assert int(ident) == i
    p, s = unc(pre), unc(suf)
    seq += p + b"\0" + bytes([kinds[kind]]) + s + b"\0"
    out.append((p, kind, s))
assert len(seq) == 648, len(seq)
assert zlib.crc32(seq) == 0x3d965f81, hex(zlib.crc32(seq))
def zs(b):
    r = ""
    for ch in b:
        c = chr(ch)
        r += "\\x%02x" % ch if ch >= 0x80 else "\\n" if c == "\n" else "\\t" if c == "\t" else "\\\"" if c == "\"" else "\\\\" if c == "\\" else c
    return '"' + r + '"'
names = {"Identity": ".identity", "FermentFirst": ".upper_first", "FermentAll": ".upper_all"}
for k in range(1, 10):
    names["OmitFirst%d" % k] = ".{ .omit_first = %d }" % k
    names["OmitLast%d" % k] = ".{ .omit_last = %d }" % k
with open(sys.argv[3], "w") as f:
    for p, kind, s in out:
        f.write("    .{ .prefix = %s, .kind = %s, .suffix = %s },\n" % (zs(p), names[kind], zs(s)))
print("dictionary", len(d), "transforms", len(out))
