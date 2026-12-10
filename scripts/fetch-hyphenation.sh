#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the hyphenation patterns tools/hyphgen makes LOCALE:Hyphenation
# of: hyph-utf8's patterns for German (orthography of 1996, the
# traditional one of 1901 and the Swiss one) and English (British and
# American) - Liang's patterns as TeX uses them, and English's words that
# break where the patterns would not. A pinned commit, each file checked
# against its sha256. Nothing of it is committed: it lands in
# toolchain/hyphenation/<commit>, where the build looks for it; the
# licences it comes under are in tools/hyphgen/licences.
set -eu
commit=5684c0f51c0b81133db2efbe60a408b4155a3ff5
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/hyphenation/$commit"
mkdir -p "$out"
cd "$out"
base="https://raw.githubusercontent.com/hyphenation/tex-hyphen/$commit/hyph-utf8/tex/generic/hyph-utf8/patterns/txt"
for name in hyph-de-1996.pat.txt hyph-de-1901.pat.txt hyph-de-ch-1901.pat.txt \
    hyph-en-gb.pat.txt hyph-en-gb.hyp.txt hyph-en-us.pat.txt hyph-en-us.hyp.txt; do
    curl -sSfL -o "$name" "$base/$name"
done
sha256sum -c --quiet <<EOF
24a5c91566116120625ccd79beb46deec28f89cf382f08afd1a9b1c871b4a83e  hyph-de-1901.pat.txt
0570839683e4843a6210b188e2a586fe06f2b6b73952ec8106a634209d735adb  hyph-de-1996.pat.txt
dd77dff72013d0a0b2fe628da94a6ba95b206ea3dd3108e214b5eb401f994bf5  hyph-de-ch-1901.pat.txt
947b7b8e76f6a0d8ebe296178ff92ad624e4912ffbaaf59b26f81a395124e366  hyph-en-gb.hyp.txt
651b89b4a0d4051995db8586e81ab109a4c7395d7706c06483893ebab5af013b  hyph-en-gb.pat.txt
5e785c27e151f878c312991d937b5582615b77737ab30bac413d5967d6aa21da  hyph-en-us.hyp.txt
0f57318b878b132547ae92db39a6e1d1cf2a05d9008874955d6ecb910007a463  hyph-en-us.pat.txt
EOF
echo "hyph-utf8 patterns of $commit in $out"
