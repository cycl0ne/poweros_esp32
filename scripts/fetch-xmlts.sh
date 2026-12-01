#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the W3C's XML Conformance Test Suite of 23 September 2013: the
# cases of Sun, IBM, OASIS and NIST, James Clark, Fuji Xerox and the
# University of Edinburgh, each under the terms its files carry. The
# host tests of the `html` module read its XML 1.0 and Namespaces 1.0
# cases with the library's XML reader (src/disk/libs/html/engine/tests/
# xmlconf.zig), and skip them where they are not fetched.
#
# Checked against its sha256. Nothing of it is committed: it lands in
# toolchain/xmlts as the archive has it - xmlconf/ and its catalogs -
# with `version`, the archive it is.
set -eu

archive=xmlts20130923.tar.gz
archive_sha256=9b61db9f5dbffa545f4b8d78422167083a8568c59bd1129f94138f936cf6fc1f

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/xmlts"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/$archive" "https://www.w3.org/XML/Test/$archive"
(cd "$work" && echo "$archive_sha256  $archive" | sha256sum -c --quiet)
tar xzf "$work/$archive" -C "$work" xmlconf
rm -rf "$out"
mkdir -p "$out"
mv "$work/xmlconf" "$out/"
echo "$archive" > "$out/version"
echo "the XML conformance suite in $out"
