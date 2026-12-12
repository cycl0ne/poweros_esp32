#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Build SQLite's shell, sqlite3, for PowerOS from the amalgamation as
# sqlite.org hands it out - sqlite3.c and shell.c unchanged - through
# poweros-cc, against libc.library (1.4 or later):
#
#   scripts/build-sqlite.sh <rv64|a64|a64v80|x64> [<folder>]
#
# The load file is <folder>/sqlite3, by default
# zig-out/sqlite/<chip>/sqlite3: copy it onto a disk (dropped into
# disk/ at the tree's root it is on the next disk image built, see
# build.zig: disk_tree) and run it from a shell. LIBS:libc.library has
# to be on that disk.
#
# The amalgamation is fetched if it is not there
# (scripts/fetch-sqlite.sh), and the compiler made (`zig build cc` in
# sdk/) every time, so that the C names linked in are the library's of
# this tree.
#
# What the build says to SQLite, and why - each names something
# PowerOS has not, none changes what SQLite does with what there is:
#
#   -DSQLITE_THREADSAFE=0           no threads: there is no pthread.h
#                                   yet (docs/libc-todo.md). SQLite's
#                                   mutexes are left out, and a program
#                                   uses it from one task.
#   -DSQLITE_OMIT_LOAD_EXTENSION    no dlopen: an extension cannot be
#                                   loaded from a file (`.load`,
#                                   load_extension()).
#   -DSQLITE_OMIT_WAL               no mmap, so no memory shared
#                                   between processes: the write-ahead
#                                   log's index is a file mapped into
#                                   each. Journals are the rollback
#                                   journal's kinds; `PRAGMA
#                                   journal_mode=WAL` answers the mode
#                                   that was, and a database another
#                                   system left in WAL mode "is not a
#                                   database" until it is put back to
#                                   journal_mode=DELETE there.
#   -DSQLITE_OMIT_POPEN             (the shell alone) no popen: no
#                                   pipes to and from other programs
#                                   (`.output |cmd`, `.once |cmd`,
#                                   `.import |cmd`, `.read |cmd` say
#                                   "pipes are not supported in this
#                                   OS"). `.shell` and `.system` are
#                                   system()'s and work.
#
# The database file is not mapped either, without an option for it:
# SQLITE_MAX_MMAP_SIZE is 0 of itself on a system SQLite does not know
# by name (`PRAGMA mmap_size` stays 0, every page is read and written).
#
# More options for both sources are taken from the environment, as a
# Makefile takes CFLAGS:
#
#   SQLITE_OPTIONS="-DSQLITE_ENABLE_MATH_FUNCTIONS -DSQLITE_ENABLE_FTS5" \
#       scripts/build-sqlite.sh rv64 zig-out/sqlite/rv64-more
#
# Beside the two sources one small C file is linked in, written here:
#
#   int __posix_paths = 1;          SQLite makes a name absolute by
#                                   putting getcwd() and a slash in
#                                   front, and looks for /tmp: it needs
#                                   POSIX's paths (sdk/docs/guides/c.md).
#                                   A database is named
#                                   /Work/dir/file.db, Work:dir/file.db
#                                   or by a name in the current
#                                   directory.
#   unsigned long __stack_size      1 MiB in place of the 256 KiB a C
#                                   program gets: SQLite's parser and
#                                   its tree walkers recurse as deep as
#                                   a statement nests, and one nested
#                                   900 deep (SQLite allows 1000) runs
#                                   past 256 KiB.
set -eu

case "${1:-}" in
rv64 | a64 | a64v80 | x64) chip=$1 ;;
*)
    echo "usage: $0 <rv64|a64|a64v80|x64> [<folder>]" >&2
    exit 2
    ;;
esac

root=$(cd "$(dirname "$0")/.." && pwd)
out=${2:-$root/zig-out/sqlite/$chip}
src="$root/toolchain/sqlite"
[ -f "$src/sqlite3.c" ] && [ -f "$src/shell.c" ] || sh "$root/scripts/fetch-sqlite.sh"

(cd "$root/sdk" && ../zig build cc)
cc="$root/sdk/zig-out/bin/poweros-$chip-cc"

options="-DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_OMIT_WAL ${SQLITE_OPTIONS:-}"

mkdir -p "$out"
cat > "$out/poweros.c" <<'EOF'
/* What SQLite's shell needs said to the start of a C program on PowerOS
   (written by scripts/build-sqlite.sh). */
int __posix_paths = 1;
unsigned long __stack_size = 1024 * 1024;
EOF

# shellcheck disable=SC2086 # the options are words
"$cc" -O2 $options -c "$src/sqlite3.c" -o "$out/sqlite3.o"
# shellcheck disable=SC2086
"$cc" -O2 $options -DSQLITE_OMIT_POPEN -I"$src" -c "$src/shell.c" -o "$out/shell.o"
"$cc" -O2 -c "$out/poweros.c" -o "$out/poweros.o"
"$cc" -o "$out/sqlite3" "$out/shell.o" "$out/sqlite3.o" "$out/poweros.o"
echo "SQLite $(cat "$src/version")'s shell for $chip: $out/sqlite3"
