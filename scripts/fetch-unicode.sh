#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the files of the Unicode Character Database that tools/foldgen
# makes the system's character tables from, at a pinned version, each
# checked against its sha256. Nothing of it is committed: it lands in
# toolchain/unicode/<version>, and foldgen is run by hand on it - the
# tables it writes are committed, the build never runs it.
set -eu
version=18.0.0
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/unicode/$version"
mkdir -p "$out"
cd "$out"
for name in UnicodeData.txt CaseFolding.txt EastAsianWidth.txt Scripts.txt PropertyValueAliases.txt \
    CompositionExclusions.txt NormalizationTest.txt DerivedCoreProperties.txt \
    auxiliary/GraphemeBreakProperty.txt auxiliary/GraphemeBreakTest.txt emoji/emoji-data.txt \
    emoji/emoji-variation-sequences.txt ArabicShaping.txt extracted/DerivedBidiClass.txt \
    BidiBrackets.txt BidiMirroring.txt BidiCharacterTest.txt LineBreak.txt auxiliary/LineBreakTest.txt \
    SpecialCasing.txt auxiliary/WordBreakProperty.txt auxiliary/WordBreakTest.txt \
    PropList.txt PropertyAliases.txt ScriptExtensions.txt DerivedNormalizationProps.txt \
    extracted/DerivedBinaryProperties.txt VerticalOrientation.txt; do
    curl -sSfL -o "${name##*/}" "https://www.unicode.org/Public/$version/ucd/$name"
done
# The emoji sequences are beside the database too.
for name in emoji-sequences.txt emoji-zwj-sequences.txt; do
    curl -sSfL -o "$name" "https://www.unicode.org/Public/$version/emoji/$name"
done
# The collation element table is beside the database, not in it.
curl -sSfL -o allkeys.txt "https://www.unicode.org/Public/$version/uca/allkeys.txt"
sha256sum -c --quiet <<EOF
0736451de439ae7baf1425136617da495e09ee5afbe6e394374db7009ea08950  UnicodeData.txt
a004797658a457bec4dc11683e39f69249ea3b595b752dbea6721c4c9f587b0d  CaseFolding.txt
a0cf29eacd00cfcaec4381c6b7c281685f18dbb4e7ff82b4076ccb342ca839aa  EastAsianWidth.txt
0071fd81b6aeae25f6e8bce8efec3066a6476a91b49bdb2f52dc76e817862a6a  Scripts.txt
06c4c8eaf7b0bf34abe73b113da1215bd784ac254d4c223600b90267caa4bbbd  PropertyValueAliases.txt
c759b100e9ae8960ae6b50fc5765950a7581fd9f30d4ef95f68f25a6d97e818e  CompositionExclusions.txt
25a50d816764b04abfb4a646d3eb2b2a803284c3873d9a06757b94fe4513dde3  NormalizationTest.txt
09c928886a178fcafd93c29e4bd59073a058e5a100b716d425cb563ab50f68c9  DerivedCoreProperties.txt
0839dcb79e4ac639ecd538b1abf7c9d22e3f9dd265b7e182d33627aa4d75b45a  GraphemeBreakProperty.txt
b0cf047ee94485bbdc846de2b902f5f8a815f6b674f9d04223cddadd91c9df31  GraphemeBreakTest.txt
80d00f8e616a0ef27fd6b8de3b758c06383b5d917e2977709578e68baf733bf1  emoji-data.txt
ff1707564aa1f1b2fcf4ec92d609d4cb26940bc0d4dcf07f5328ad6879e84da3  emoji-variation-sequences.txt
8ccde4ebd070500a68e8bcb9d5514522fb0bebe57b9ebad3ff925b8e1e669f83  ArabicShaping.txt
d9e23222522551348ea1ccfbb4f62efbf98982afb95840f8959c08ed992c5607  DerivedBidiClass.txt
4b3b62e4a14b84ee752808c810c602534921c09a4a1bf78cfbee566d66c125b3  BidiBrackets.txt
cd54810ebf52f0e61a730c8b9cb25975de6c85f6d788a559b416afd548923fd6  BidiMirroring.txt
045b24d2c8ab066951bd32fe8c6b4de34647f72b5b1c7df0265f24ab53573e01  BidiCharacterTest.txt
ae8cf1970c73f3f1a12d77852df96c4b2b1723ca8b388e36bb5739250c6849de  LineBreak.txt
fd9ff9eca411080085b41471bba79ae19d9db2e16924f9770b8509f1affd3f95  LineBreakTest.txt
8538dea57c184f1ef3783885ea79677b10f6efa06423717157e63712f14d1ad2  SpecialCasing.txt
8dbfa17063e11084201f33c3e76d485d3b9166930c71db8e39ed1c9234171aec  WordBreakProperty.txt
3dd70c071781276067c680d87303f60434adce7b067bd063194af374edad86a5  WordBreakTest.txt
9b7539f54715e9b9f6686eee87fd846185e689eef7f182ac23fd5eae1eca5814  allkeys.txt
f438f532e8737bb8a2702126cdf9c4af5e357c58c7acf9d9eb2fc7c1a1d955d6  PropList.txt
83b8df695f9da543dba02b0be2b8bd72f0b52836ad264be113c6d285021ef025  PropertyAliases.txt
5c9d34a922f687726f2a8bcf57d49f905987e51f1b21b58c95a00fbe255cec23  ScriptExtensions.txt
98ac7f67d985fe781e317f6182e885e94cabb0c314769e6dd73e48b226931ccd  DerivedNormalizationProps.txt
f4336d325727d94c31f06b660488f5213a5b6f6cf8bb55b090f87bac704805a5  DerivedBinaryProperties.txt
1823dce71f3dd9cb0ad1976797baee4ffbdc1909756f43af8ce4c57f732843a4  emoji-sequences.txt
f61b5213bdf85a57741a9f903cb38d0f39a3d13be6ff4aca3b39857e859a9191  emoji-zwj-sequences.txt
0803e09669d7aa7137de678e55b848bd418c6632694fa1b05f0b40941103c748  VerticalOrientation.txt
EOF
echo "Unicode $version in $out"
