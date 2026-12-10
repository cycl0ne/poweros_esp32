#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch RFC 7932 (Brotli) at its one version, checked against its
# sha256, into toolchain/brotli, and make of its appendices the static
# dictionary compression.library unpacks with: Appendix A's bytes,
# checked against the CRC-32 the RFC gives, written to
# src/disk/libs/compression/brotli/dictionary.bin, which is committed -
# the build never runs this. Appendix B's transforms are printed as the
# Zig of _tables.zig's `transforms`, for comparing by hand.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/brotli"
mkdir -p "$out"
cd "$out"
curl -sSfL -o rfc7932.txt https://www.rfc-editor.org/rfc/rfc7932.txt
sha256sum -c --quiet <<SUM
394abd1879e016f4eac89512c2acaf92f7b2d67feb8ab58b6b118c213be07146  rfc7932.txt
SUM
python3 -I "$root/scripts/rfc7932.py" rfc7932.txt "$root/src/disk/libs/compression/brotli/dictionary.bin" transforms.zig
echo "RFC 7932 in $out; the transforms in $out/transforms.zig"
