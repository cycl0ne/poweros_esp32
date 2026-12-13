#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Build Lua 5.4.7 for PowerOS, unchanged, by its own Makefile through
# poweros-cc: the acceptance of libc.library's stage 1.1
# (docs/libc-todo.md).
#
#   scripts/build-lua.sh <rv64|a64|a64v80|x64> [disk]
#
# Fetches Lua and its tests if toolchain/lua is not there
# (scripts/fetch-lua.sh), installs poweros-cc (`zig build cc` in sdk/),
# copies Lua's sources into zig-out/lua/<chip>/ - nothing is built in
# toolchain/ - and runs
#
#   make -C src generic CC=poweros-<chip>-cc AR="poweros-ar rcu" RANLIB=poweros-ranlib \
#       MYLDFLAGS=-Wl,-z,stack-size=1048576
#
# `generic` is Lua's target for ISO C alone (`posix` wants sys/wait.h,
# popen, sigaction and _setjmp, which libc.library has not). The stack:
# Lua lets C calls nest 200 deep (LUAI_MAXCCALLS, "compatible with the
# size of the C stack"), and the 256 KiB a C program's main gets here do
# not hold that - the suite's cstack.lua, a function calling itself
# through string.gsub, runs off them -, so it is linked for 1 MiB. The
# load files are zig-out/lua/<chip>/lua-5.4.7/src/lua and .../luac, ready
# for a disk.
#
# With `disk` they go into the tree's disk/ folder too, which the build
# puts onto the machines' system disk (build.zig: disk_tree): SYS:lua/lua,
# SYS:lua/luac and Lua's test suite in SYS:lua/tests. disk/ holds one
# chip's programs at a time. The suite is then run on the machine by
#
#   CD SYS:lua/tests
#   Set LUA_PATH ?.lua
#   Set PATH C:
#   /lua -e _U=true all.lua
#
# `_U=true` is the suite's portable mode. LUA_PATH, because Lua's own
# default looks for "./?.lua", and "." is no directory to dos; PATH,
# because files.lua wants the variable to be there. `/lua` is the lua
# one directory up.
set -eu

case "${1:-}" in
rv64 | a64 | a64v80 | x64) chip=$1 ;;
*)
    echo "usage: $0 <rv64|a64|a64v80|x64> [disk]" >&2
    exit 2
    ;;
esac
to_disk=${2:-}

version=5.4.7
root=$(cd "$(dirname "$0")/.." && pwd)
lua="$root/toolchain/lua"
bin="$root/sdk/zig-out/bin"
work="$root/zig-out/lua/$chip"

[ -f "$lua/lua-$version/src/lua.c" ] && [ -f "$lua/lua-$version-tests/all.lua" ] || sh "$root/scripts/fetch-lua.sh"
(cd "$root/sdk" && ../zig build cc)

rm -rf "$work"
mkdir -p "$work"
cp -r "$lua/lua-$version" "$work/"
if ! make -C "$work/lua-$version/src" generic \
    CC="$bin/poweros-$chip-cc" AR="$bin/poweros-ar rcu" RANLIB="$bin/poweros-ranlib" \
    MYLDFLAGS=-Wl,-z,stack-size=1048576 \
    > "$work/make.log" 2>&1; then
    tail -n 40 "$work/make.log" >&2
    echo "make failed: $work/make.log" >&2
    exit 1
fi
echo "Lua $version for $chip: $work/lua-$version/src/lua and luac (make's output in $work/make.log)"

if [ "$to_disk" = disk ]; then
    rm -rf "$root/disk/lua"
    mkdir -p "$root/disk/lua"
    cp "$work/lua-$version/src/lua" "$work/lua-$version/src/luac" "$root/disk/lua/"
    cp -r "$lua/lua-$version-tests" "$root/disk/lua/tests"
    echo "and in $root/disk/lua with the tests: SYS:lua on the machine's disk"
fi
