#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch test262's generated tests of regular expressions, at pinned
# commits, laid out as test262 keeps them:
#
# - test/built-ins/RegExp/property-escapes and unicodeSets: the Unicode
#   property escapes of every property, the properties of strings and
#   the `v` flag's class sets, by Mathias Bynens' generator, which
#   test262 takes them from, at its commit of Unicode 18.0.0 - the
#   version of unicode.library's tables; with its harness
#   (harness/regExpUtils.js), under the MIT licence
#   (LICENSE-generator.txt).
# - test/built-ins/RegExp/CharacterClassEscapes: \d \s \w and their
#   complements, from test262 itself, under its BSD licence (LICENSE).
#
# `zig build regexp-suite` matches them with regexp.library's code
# (tools/regexpsuite). Each part is checked against its sha256. Nothing
# of it is committed: it lands in toolchain/test262, with `commit`, the
# commits it is of.
set -eu

generator=ce3f614ae7976518fd14195071513286b64b0747 # mathiasbynens/unicode-property-escapes-tests, Unicode 18.0.0, 01.10.2026
generator_sha256=d4e21c35ea525aff856f3a2de9e5afd7e25a2bf63597f6f8b9d5f71ada68a392
test262=d13898713a32f2078d86b3248e03c3dd5bd8fbcd # tc39/test262, 08.12.2026
# The twelve files of CharacterClassEscapes in the order of their names,
# then test262's LICENSE, one after the other.
test262_sha256=9cad5709401a8ac366b884c90d35fe961b1333d7e466e900d3434166ecc8f93e

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/test262"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/generator.tar.gz" "https://github.com/mathiasbynens/unicode-property-escapes-tests/archive/$generator.tar.gz"
(cd "$work" && echo "$generator_sha256  generator.tar.gz" | sha256sum -c --quiet)
top="unicode-property-escapes-tests-$generator"
tar xzf "$work/generator.tar.gz" -C "$work" "$top/output" "$top/harness/regExpUtils.js" "$top/LICENSE-MIT.txt"

mkdir -p "$work/escapes"
for escape in digit non-digit whitespace non-whitespace word non-word; do
	for kind in positive negative; do
		name="character-class-$escape-class-escape-$kind-cases.js"
		curl -sSfL -o "$work/escapes/$name" "https://raw.githubusercontent.com/tc39/test262/$test262/test/built-ins/RegExp/CharacterClassEscapes/$name"
	done
done
curl -sSfL -o "$work/LICENSE" "https://raw.githubusercontent.com/tc39/test262/$test262/LICENSE"
(cd "$work" && cat $(ls escapes/*.js | LC_ALL=C sort) LICENSE | sha256sum | grep -q "^$test262_sha256 ") || {
	echo "test262's files do not match their sha256" >&2
	exit 1
}

rm -rf "$out"
mkdir -p "$out/test/built-ins/RegExp" "$out/harness"
mv "$work/$top/output/property-escapes" "$work/$top/output/unicodeSets" "$out/test/built-ins/RegExp/"
mv "$work/escapes" "$out/test/built-ins/RegExp/CharacterClassEscapes"
mv "$work/$top/harness/regExpUtils.js" "$out/harness/"
mv "$work/$top/LICENSE-MIT.txt" "$out/LICENSE-generator.txt"
mv "$work/LICENSE" "$out/LICENSE"
printf 'generator %s\ntest262 %s\n' "$generator" "$test262" > "$out/commit"
echo "test262's tests of regular expressions in $out"
