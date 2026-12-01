#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch css-parsing-tests, by Simon Sapin and the others who wrote them,
# under CC0 1.0, at a pinned commit: JSON files that pair CSS with what a
# parser makes of it - tokens and component values, rules and
# declarations, a sheet's bytes and their encoding, An+B, colours. The
# host tests of the `css` module read them
# (src/disk/libs/css/style/tests/), and skip them where they are not
# fetched.
#
# Checked against its sha256. Nothing of it is committed: it lands in
# toolchain/css-parsing-tests - the JSON files, the README that says how
# to read them and the licence - with `commit`, the commit it is.
set -eu

tests=203ce36bffd617db7f118c551e32794561fb273d # SimonSapin/css-parsing-tests, 24.09.2025
tests_sha256=54592ac53f24afd4fe3dab113b5d04a84fc524975419ca0ef7eeededd66e6144

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/css-parsing-tests"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/tests.tar.gz" "https://github.com/SimonSapin/css-parsing-tests/archive/$tests.tar.gz"
(cd "$work" && echo "$tests_sha256  tests.tar.gz" | sha256sum -c --quiet)
top="css-parsing-tests-$tests"
tar xzf "$work/tests.tar.gz" -C "$work"
rm -rf "$out"
mkdir -p "$out"
mv "$work/$top"/*.json "$work/$top/README.rst" "$work/$top/LICENSE" "$out/"
echo "$tests" > "$out/commit"
echo "css-parsing-tests in $out"
