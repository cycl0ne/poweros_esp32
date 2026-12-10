#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the examples markdown.datatype's converter is written to, at
# pinned commits: CommonMark's specification 0.31.2 (commonmark/
# commonmark-spec, by John MacFarlane, CC BY-SA 4.0), every example the
# Markdown and the HTML it makes, and GitHub's (github/cmark-gfm
# 0.29.0.gfm.13, BSD-2-Clause and others, COPYING): its specification
# with the examples of its extensions, and cmark-gfm's own examples of
# them. The host tests of the converter read them
# (src/disk/classes/datatypes/markdown/tests/spec.zig), and skip them
# where they are not fetched.
#
# Checked against their sha256s. Nothing of them is committed: they land
# in toolchain/commonmark - commonmark-spec/ with spec.txt and its
# licence, cmark-gfm/ with spec.txt, extensions.txt and COPYING - with
# `commit`, the commits they are.
set -eu

spec=9103e341a973013013bb1a80e13567007c5cef6f # commonmark/commonmark-spec, 0.31.2
spec_sha256=ff2a2dfbda6132fb6ae619f09e22a783f652a9f439eb413e13bc7d2154fa8e63
gfm=587a12bb54d95ac37241377e6ddc93ea0e45439b # github/cmark-gfm, 0.29.0.gfm.13
gfm_sha256=9214b42f13a471fc2984e9806c37bf0f42a13027854ab19103bd6d8085eb3416

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/commonmark"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/spec.tar.gz" "https://github.com/commonmark/commonmark-spec/archive/$spec.tar.gz"
curl -sSfL -o "$work/gfm.tar.gz" "https://github.com/github/cmark-gfm/archive/$gfm.tar.gz"
(cd "$work" && echo "$spec_sha256  spec.tar.gz" | sha256sum -c --quiet)
(cd "$work" && echo "$gfm_sha256  gfm.tar.gz" | sha256sum -c --quiet)
spec_top="commonmark-spec-$spec"
gfm_top="cmark-gfm-$gfm"
tar xzf "$work/spec.tar.gz" -C "$work" "$spec_top/spec.txt" "$spec_top/LICENSE"
tar xzf "$work/gfm.tar.gz" -C "$work" "$gfm_top/test/spec.txt" "$gfm_top/test/extensions.txt" "$gfm_top/COPYING"
rm -rf "$out"
mkdir -p "$out/commonmark-spec" "$out/cmark-gfm"
mv "$work/$spec_top/spec.txt" "$work/$spec_top/LICENSE" "$out/commonmark-spec/"
mv "$work/$gfm_top/test/spec.txt" "$work/$gfm_top/test/extensions.txt" "$work/$gfm_top/COPYING" "$out/cmark-gfm/"
printf 'commonmark-spec %s\ncmark-gfm %s\n' "$spec" "$gfm" > "$out/commit"
echo "CommonMark's and GitHub's examples in $out"
