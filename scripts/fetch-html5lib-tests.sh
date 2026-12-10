#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch html5lib-tests, by the html5lib authors (AUTHORS.rst), under the
# MIT licence, at a pinned commit: the HTML standard's tokenizer as JSON
# cases - markup, the state it is read in, and the tokens it makes - and
# the encoding a page's bytes are read in, found as the standard finds
# it. The host tests of the `html` module read them
# (src/disk/libs/html/engine/tests/), and skip them where they are not
# fetched. The tree construction tests moved from here to
# web-platform-tests in 2026 (html/syntax/parsing/resources/*.dat),
# which scripts/fetch-wpt.sh fetches.
#
# Checked against its sha256. Nothing of it is committed: it lands in
# toolchain/html5lib-tests - tokenizer/ and encoding/ as the suite keeps
# them, the licence and the authors - with `commit`, the commit it is.
set -eu

tests=c5495c539ca8a79c3c5107f5f14010bcff9a35d5 # html5lib/html5lib-tests, 05.11.2026
tests_sha256=b900a3c3c4b942498a8d272aebef3c113b81b2f5c4ba36eb0333a642e937f622

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/html5lib-tests"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/tests.tar.gz" "https://github.com/html5lib/html5lib-tests/archive/$tests.tar.gz"
(cd "$work" && echo "$tests_sha256  tests.tar.gz" | sha256sum -c --quiet)
top="html5lib-tests-$tests"
tar xzf "$work/tests.tar.gz" -C "$work" "$top/tokenizer" "$top/encoding" "$top/LICENSE" "$top/AUTHORS.rst"
rm -rf "$out"
mkdir -p "$out"
mv "$work/$top/tokenizer" "$work/$top/encoding" "$work/$top/LICENSE" "$work/$top/AUTHORS.rst" "$out/"
echo "$tests" > "$out/commit"
echo "html5lib-tests in $out"
