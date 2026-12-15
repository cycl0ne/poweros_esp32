#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch sqllogictest, SQLite's corpus of SQL tests with its runner
# (https://www.sqlite.org/sqllogictest; D. Richard Hipp, under the GPL,
# BSD, MIT or CC0 licence, as its user likes): 622 .test files - some
# 5.9 million statements and queries with the answers SQLite, PostgreSQL,
# MySQL, SQL Server and Oracle agree on - and the five files of the
# runner, sqllogictest.c with slt_sqlite.c, slt_odbc3.c, md5.c and
# sqllogictest.h. Its own copy of SQLite is left behind: the runner is
# built against the SQLite of this tree (scripts/sqllogictest.sh).
#
# The repository is a fossil one, and sqlite.org hands its tarballs only
# to a browser, so fossil has to be installed (`pacman -S fossil`,
# `apt install fossil`, `brew install fossil`). The repository is cloned,
# the check-in pinned below opened - fossil checks each file's hash
# against it -, and what is taken checked once more against a sha256 of
# its own: the sha256sum lines of the files, in byte order of their
# names, hashed.
#
# It is what sqlite.library's stage 1.1 is measured by. Nothing of it is
# committed: the files land in toolchain/sqllogictest (src/ and test/,
# 1.1 GB), with `checkin`, the check-in they are.
set -eu

checkin=ab599cbdd0976a63c5cfc7755588f716a7621f27
sha256=c4357342510ece0982099f1b65d315a59d4d47cc8d7757fb0b7666c2b3fa4762

command -v fossil >/dev/null || {
    echo "$0: fossil is not installed" >&2
    exit 1
}
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/sqllogictest"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fossil clone https://www.sqlite.org/sqllogictest "$work/slt.fossil" >/dev/null
mkdir "$work/tree"
(cd "$work/tree" && fossil open -q "$work/slt.fossil" "$checkin" >/dev/null)
[ "$(cat "$work/tree/manifest.uuid")" = "$checkin" ] || {
    echo "$0: the check-in opened is not $checkin" >&2
    exit 1
}
got=$(cd "$work/tree" && {
    for f in sqllogictest.c sqllogictest.h slt_sqlite.c slt_odbc3.c md5.c; do echo "src/$f"; done
    find test -name '*.test'
    echo COPYRIGHT.md
} | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -d' ' -f1)
[ "$got" = "$sha256" ] || {
    echo "$0: the files' sha256 is $got, not $sha256" >&2
    exit 1
}

rm -rf "$out"
mkdir -p "$out/src"
for f in sqllogictest.c sqllogictest.h slt_sqlite.c slt_odbc3.c md5.c; do
    mv "$work/tree/src/$f" "$out/src/"
done
find "$work/tree/test" -type f ! -name '*.test' -delete
mv "$work/tree/test" "$work/tree/COPYRIGHT.md" "$out/"
printf '%s\n' "$checkin" > "$out/checkin"
echo "sqllogictest $checkin in $out"
