#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch what tools/htmlgen makes the `html` module's tables from: the
# HTML standard's named character references (entities.json, a list the
# standard says will not change), and the Encoding Standard's labels and
# the indexes of its single-byte encodings and of its Chinese, Japanese
# and Korean ones at a pinned commit - the WHATWG's, under CC BY 4.0. Run
# by hand, before htmlgen; the tables it writes are committed
# (src/disk/libs/html/engine/entities_table.zig, encodings_table.zig,
# encodings_cjk_table.zig) and the build never needs these. The `html`
# module's host tests read the indexes of the Chinese, Japanese and
# Korean encodings when they are there.
#
# Each checked against its sha256. Nothing of it is committed: it lands
# in toolchain/whatwg - entities.json, encodings.json, the index-*.txt
# files and the Encoding Standard's licence - with `commit`, the
# Encoding Standard's commit.
set -eu

encoding=7d2e3e08e11f57ba1b080390b490d53648c6f69c # whatwg/encoding, 20.11.2026
encoding_sha256=881251d196304a4959c6c8df163dae4036189dfc373d9c30a43ba72c60687281
entities_sha256=d741d877ac77c4194c4ad526b5b4a19aef8dfe411ab840a466891cdbb9f362e6

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/whatwg"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/encoding.tar.gz" "https://github.com/whatwg/encoding/archive/$encoding.tar.gz"
curl -sSfL -o "$work/entities.json" "https://html.spec.whatwg.org/entities.json"
(cd "$work" && printf '%s  encoding.tar.gz\n%s  entities.json\n' "$encoding_sha256" "$entities_sha256" | sha256sum -c --quiet)
top="encoding-$encoding"
tar xzf "$work/encoding.tar.gz" -C "$work" "$top/encodings.json" "$top/LICENSE" --wildcards "$top/index-*.txt"
rm -rf "$out"
mkdir -p "$out"
mv "$work/$top/encodings.json" "$work/$top/LICENSE" "$work/entities.json" "$out/"
mv "$work/$top"/index-*.txt "$out/"
echo "$encoding" > "$out/commit"
echo "the WHATWG's tables in $out"
