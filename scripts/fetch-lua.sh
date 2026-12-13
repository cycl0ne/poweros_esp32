#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch Lua 5.4.7 (lua.org, PUC-Rio, MIT) and its official test suite
# (lua-5.4.7-tests, the same authors and licence): the C project
# libc.library's stage 1.1 is measured by - Lua builds unchanged by its
# own Makefile through poweros-cc and passes its tests
# (docs/libc-todo.md). scripts/build-lua.sh builds it and puts it, with
# the tests, onto a machine's disk.
#
# Both archives are checked against their sha256s. Nothing of them is
# committed: they land in toolchain/lua - lua-5.4.7/ (Makefile, README,
# doc/, src/) and lua-5.4.7-tests/ (all.lua and the test files, libs/,
# ltests/) - with `version`, what they are.
set -eu

version=5.4.7
lua_sha256=9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30
tests_sha256=8a4898ffe4c7613c8009327a0722db7a41ef861d526c77c5b46114e59ebf811e

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/lua"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -sSfL -o "$work/lua.tar.gz" "https://www.lua.org/ftp/lua-$version.tar.gz"
curl -sSfL -o "$work/tests.tar.gz" "https://www.lua.org/tests/lua-$version-tests.tar.gz"
(cd "$work" && echo "$lua_sha256  lua.tar.gz" | sha256sum -c --quiet)
(cd "$work" && echo "$tests_sha256  tests.tar.gz" | sha256sum -c --quiet)
tar xzf "$work/lua.tar.gz" -C "$work"
tar xzf "$work/tests.tar.gz" -C "$work"
rm -rf "$out"
mkdir -p "$out"
mv "$work/lua-$version" "$work/lua-$version-tests" "$out/"
printf 'lua %s\nlua-tests %s\n' "$version" "$version" > "$out/version"
echo "Lua $version and its tests in $out"
