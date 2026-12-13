#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch SQLite's amalgamation, version 3.49.1 (public domain,
# https://www.sqlite.org): sqlite3.c, sqlite3.h, sqlite3ext.h and the
# shell's shell.c, the zip sqlite.org hands out, checked against its
# sha256 (sqlite.org itself names its SHA3-256,
# e7eb4cfb2d95626e782cfa748f534c74482f2c3c93f13ee828b9187ce05b2da7).
#
# It is what libc.library's stage 1.2 is measured by: the amalgamation
# with shell.c builds unchanged through poweros-cc and runs on the
# 64-bit machines (scripts/build-sqlite.sh). Nothing of it is committed:
# the four files land in toolchain/sqlite, with `version`, the version
# they are.
set -eu

version=3.49.1
zip=sqlite-amalgamation-3490100
sha256=6cebd1d8403fc58c30e93939b246f3e6e58d0765a5cd50546f16c00fd805d2c3

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/sqlite"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/$zip.zip" "https://www.sqlite.org/2025/$zip.zip"
(cd "$work" && echo "$sha256  $zip.zip" | sha256sum -c --quiet)
unzip -q "$work/$zip.zip" -d "$work"
rm -rf "$out"
mkdir -p "$out"
mv "$work/$zip/sqlite3.c" "$work/$zip/sqlite3.h" "$work/$zip/sqlite3ext.h" "$work/$zip/shell.c" "$out/"
printf '%s\n' "$version" > "$out/version"
echo "SQLite $version's amalgamation in $out"
