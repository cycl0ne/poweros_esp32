#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the files of the Unicode Character Database that tools/foldgen
# makes the system's character tables from, at a pinned version, each
# checked against its sha256. Nothing of it is committed: it lands in
# toolchain/unicode/<version>, and foldgen is run by hand on it - the
# tables it writes are committed, the build never runs it.
set -eu
version=16.0.0
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/unicode/$version"
mkdir -p "$out"
cd "$out"
for name in UnicodeData.txt CaseFolding.txt EastAsianWidth.txt Scripts.txt PropertyValueAliases.txt \
    CompositionExclusions.txt NormalizationTest.txt DerivedCoreProperties.txt \
    auxiliary/GraphemeBreakProperty.txt auxiliary/GraphemeBreakTest.txt emoji/emoji-data.txt \
    emoji/emoji-variation-sequences.txt ArabicShaping.txt extracted/DerivedBidiClass.txt \
    BidiBrackets.txt BidiMirroring.txt BidiCharacterTest.txt LineBreak.txt auxiliary/LineBreakTest.txt \
    SpecialCasing.txt auxiliary/WordBreakProperty.txt auxiliary/WordBreakTest.txt VerticalOrientation.txt; do
    curl -sSfL -o "${name##*/}" "https://www.unicode.org/Public/$version/ucd/$name"
done
# The collation element table is beside the database, not in it.
curl -sSfL -o allkeys.txt "https://www.unicode.org/Public/UCA/$version/allkeys.txt"
sha256sum -c --quiet <<EOF
ff58e5823bd095166564a006e47d111130813dcf8bf234ef79fa51a870edb48f  UnicodeData.txt
6f1f9c588eb4a5c718d9e8f93b782685e5c7fec872cf05e8e6878053599e09bb  CaseFolding.txt
43adc76c0686a42cb370764eb8cfe2b2a45b10b855e5572a2db4a0eecce15d5b  EastAsianWidth.txt
9e88f0a677df47311106340be8ede2ecdacd9c1c931831218d2be6d5508e0039  Scripts.txt
440fd3e5460b9bfe31da67b6f923992e1989d31fe2ed91e091c4b8f8e2620bf9  PropertyValueAliases.txt
89e83cf9cc8bef6c1f8bf77e42cf6f0341dfa42e66261f4dbe9b492e7a23c8ee  CompositionExclusions.txt
d811971453e7075e1ad56fb1b301eece5aa80757b81f6156e74a1bfb3ae5ceb1  NormalizationTest.txt
39d35161f2954497f69e08bdb9e701493f476a3d30222de20028feda36c1dabd  DerivedCoreProperties.txt
c29360bd6f7132811d701d29069541e827eb44bfc4c8fbde8c370d6982689dc1  GraphemeBreakProperty.txt
ee2b9354d270ac061b29f09662cafea06341d77e704b8cc6bd72aaeeda363cb5  GraphemeBreakTest.txt
f1365a5173eee18e1f98b240cdc492e84a25f1ce7e0c9d1094eb29c41a22696a  emoji-data.txt
71d93ec015011371a027ba2bc0a63155d381c6e0b94a586c1a88a49400cd6864  emoji-variation-sequences.txt
764f420cedfc8b43d9fec251c957a5d55fc45d40f6573f162990ed1dce7e36e0  ArabicShaping.txt
71ed943a49c58568d8d92e80ecc2ba2f06e62aee9c8ebb0e6e8bd2c3ed8b180e  DerivedBidiClass.txt
b8f32554c6f658821fb0ee742d21c5b1f2086b9bf13071fed04894b022f93d67  BidiBrackets.txt
d7afdadd1bbd66f5a663ac0e8f7958f18fd9491fc0bc59ec5877cb82db71db7d  BidiMirroring.txt
d04a51a90052dcd71c4e91ee5b3a9d973ee35c12406b5a99875ac8163c8f2804  BidiCharacterTest.txt
e97e4259d0d20fab150b9c7b4b28abfae5cd78ca97e7f4ac6ed20d685d5f4a7c  LineBreak.txt
910759a611a479f37df4f535d2e64d7589be3c5ac5f7491cf1fb4fa4cdb211e9  LineBreakTest.txt
8d5de354eef79f2395a54c9c7dcebbaf3d30fc962d0f85611ea97aa973a0c451  SpecialCasing.txt
476464e71a4b7b779b8ba7c5671f4338fea77da8e6b6b05fb82b3fdd14603779  WordBreakProperty.txt
ad985d5721f3fa6b45495663dfe44180f2f68976100dee0ea7451ef1a8f838e8  WordBreakTest.txt
24ac1474554eb55c85ace5c16d551535a8c52cdc2f4c13cf68c3839214339bbe  VerticalOrientation.txt
7b47769f4a95615ada83b6812dea1d2a76d74580b1e4d7af48d383eb902017f0  allkeys.txt
EOF
echo "Unicode $version in $out"
