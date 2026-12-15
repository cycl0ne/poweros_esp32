#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# sqllogictest (scripts/fetch-sqllogictest.sh) run against the SQLite of
# this tree: on the host, and on PowerOS through sqlite.library.
#
#   scripts/sqllogictest.sh host [<file.test> ...]
#   scripts/sqllogictest.sh <rv64|a64|a64v80|x64> [<folder>]
#
# host: the runner built with toolchain/sqlite/sqlite3.c and the options
# of sqlite.library's build that change what SQL does
# (SQLITE_OMIT_LOAD_EXTENSION, SQLITE_OMIT_WAL, SQLITE_MAX_MMAP_SIZE=0),
# every file given - all 622 when none is - run in -verify mode, as many
# at once as there are processors, each on a database of its own. A line
# for each file with an error, a summary, and 1 when any failed.
#
# A chip: the runner built by poweros-cc against the SDK's sqlite3.h,
# so that its SQLite is sqlite.library (1.1 or later); with it a slice
# of the corpus and an AmigaDOS script that runs it, in <folder>/slt -
# by default zig-out/sqllogictest/<chip>/slt. Copied into disk/ at the
# tree's root it is on the next disk image (build.zig: disk_tree):
#
#   Execute SYS:slt/run
#
# runs each file on RAM:slt.db and prints the runner's line for it,
# "0 errors out of 1031 tests in SYS:slt/test/select1.test - 0 skipped.".
# The slice: test/evidence and select1 to select5 whole, the two
# smallest files of each kind of test/index and the first of each group
# of test/random - 37 files, 36 MB, which fit beside the system on the
# disk image's System volume.
#
# Two settings from the environment, for a folder the machine reads from
# elsewhere - a share, a stick:
#
#   SLT_AT=MEDIA:poweros/slt    where the machine sees <folder>/slt, for
#                               the script's lines (SYS:slt)
#   SLT_FILES=all               all 622 files, 1.1 GB, not the slice
#
#   SLT_AT=MEDIA:poweros/slt SLT_FILES=all \
#       scripts/sqllogictest.sh x64 /mnt/media/poweros
#
# The runner's sources are taken as they are. Two things are said to
# them on the compiler's command line: OMIT_ODBC (no ODBC here), and on
# PowerOS that sqlite3_test_control - which the runner calls only for
# `-parameters optimizer=N`, and which sqlite.library leaves out - fails.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
slt="$root/toolchain/sqllogictest"
[ -f "$slt/src/sqllogictest.c" ] || sh "$root/scripts/fetch-sqllogictest.sh"
[ -f "$root/toolchain/sqlite/sqlite3.c" ] || sh "$root/scripts/fetch-sqlite.sh"

case "${1:-}" in
host)
    shift
    out="$root/zig-out/sqllogictest/host"
    mkdir -p "$out"
    "$root/zig" cc -c -O2 -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION=1 -DSQLITE_OMIT_WAL=1 -DSQLITE_MAX_MMAP_SIZE=0 \
        "$root/toolchain/sqlite/sqlite3.c" -o "$out/sqlite3.o"
    "$root/zig" cc -O2 -DOMIT_ODBC -I"$root/toolchain/sqlite" \
        "$slt/src/sqllogictest.c" "$slt/src/md5.c" "$out/sqlite3.o" -o "$out/sqllogictest"
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    if [ $# -eq 0 ]; then
        (cd "$slt" && find test -name '*.test' | LC_ALL=C sort) > "$work/files"
    else
        for f in "$@"; do (cd "$(dirname "$f")" && echo "$PWD/$(basename "$f")"); done > "$work/files"
    fi
    (cd "$slt" && xargs -P "$(nproc)" -I{} sh -c \
        'n=$(echo "$1" | tr / _); "$0" -verify -connection "$2/$n.db" "$1" 2>&1 | tail -1; rm -f "$2/$n.db"' \
        "$out/sqllogictest" {} "$work" < "$work/files") > "$work/lines"
    grep -v '^0 errors out of' "$work/lines" || true
    awk '/ errors out of / { e += $1; t += $5; s += $(NF - 1); n++ }
         END { printf "sqllogictest on the host: %d files, %d tests, %d skipped, %d errors\n", n, t, s, e; exit e != 0 }' "$work/lines"
    ;;
rv64 | a64 | a64v80 | x64)
    chip=$1
    out=${2:-$root/zig-out/sqllogictest/$chip}/slt
    at=${SLT_AT:-SYS:slt}
    (cd "$root/sdk" && ../zig build cc)
    cc="$root/sdk/zig-out/bin/poweros-$chip-cc"
    rm -rf "$out"
    mkdir -p "$out"
    "$cc" -O2 -DOMIT_ODBC '-Dsqlite3_test_control(...)=SQLITE_ERROR' \
        "$slt/src/sqllogictest.c" "$slt/src/md5.c" -o "$out/sqllogictest"
    cd "$slt"
    if [ "${SLT_FILES:-}" = all ]; then
        find test -name '*.test' -size +0 | LC_ALL=C sort
    else
        ls test/evidence/*.test test/select*.test
        for k in test/index/*/; do
            find "$k" -name '*.test' -size +0 -printf '%s %p\n' | LC_ALL=C sort -k1,1n -k2 | head -2 | cut -d' ' -f2
        done
        for d in test/random/*/; do ls "$d"*.test | sort -V | head -1; done
    fi > "$out/files"
    {
        echo "; sqllogictest's slice for sqlite.library (scripts/sqllogictest.sh)"
        while read -r f; do
            mkdir -p "$out/$(dirname "$f")"
            cp "$f" "$out/$f"
            echo "$at/sqllogictest -verify -connection RAM:slt.db $at/$f"
        done < "$out/files"
        echo "Delete RAM:slt.db QUIET"
    } > "$out/run"
    rm "$out/files"
    echo "sqllogictest for $chip: $out (Execute $at/run)"
    ;;
*)
    echo "usage: $0 host [<file.test> ...] | <rv64|a64|a64v80|x64> [<folder>]" >&2
    exit 2
    ;;
esac
