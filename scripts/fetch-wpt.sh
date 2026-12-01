#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch the parts of web-platform-tests - the tests the browser makers
# share, under the 3-clause BSD licence - that the `css` and `html`
# modules' host tests read, at a pinned commit: the directories the rows
# of docs/html-css-plan.md name, nothing else. Their `parsing` tests are
# data in a script's clothes: each test_valid_value, test_invalid_value
# and test_computed_value line names a property, a value written and the
# value expected, and the host tests read them without running the
# script (src/disk/libs/css/style/tests/wpt.zig). The HTML parser's tree
# construction tests are html5lib's, kept here since 2026:
# html/syntax/parsing/resources/*.dat (src/disk/libs/html/engine/tests/).
#
# The one commit is fetched without its history and without the files
# outside the directories, then checked out: git's hashes check what
# came. Nothing of it is committed: it lands in toolchain/wpt, with
# `commit`, the commit it is.
set -eu

wpt=08726d104863f84b97b28e4f83973e03442ca084 # web-platform-tests/wpt, 01.12.2026

# Row 1, css.library 1.0: values, colours, the cascade, custom and
# registered properties, logical properties, @supports, media queries,
# nesting, selectors, syntax; and the parsing tests of the properties it
# knows - SVG's (row 2) and those of the normal flow (row 4). Row 3,
# html.library 1.0: the parser's tree construction tests.
paths="
/LICENSE.md
/css/support/
/css/css-values/
/css/css-color/
/css/css-cascade/
/css/css-variables/
/css/css-properties-values-api/
/css/css-logical/
/css/css-conditional/
/css/mediaqueries/
/css/css-nesting/
/css/selectors/
/css/css-syntax/
/css/css-color-adjust/parsing/
/css/css-fonts/parsing/
/css/css-text/parsing/
/css/css-text-decor/parsing/
/css/css-lists/parsing/
/css/css-content/parsing/
/css/css-box/parsing/
/css/css-sizing/parsing/
/css/css-display/parsing/
/css/css-inline/parsing/
/css/css-writing-modes/parsing/
/css/css-backgrounds/parsing/
/css/css-position/parsing/
/css/css-masking/parsing/
/css/filter-effects/parsing/
/css/compositing/parsing/
/css/css-transforms/parsing/
/css/css-ui/parsing/
/svg/painting/parsing/
/svg/pservers/parsing/
/svg/styling/
/svg/text/parsing/
/html/syntax/parsing/
"

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/wpt"
rm -rf "$out"
git init -q "$out"
git -C "$out" remote add origin https://github.com/web-platform-tests/wpt
git -C "$out" fetch -q --depth 1 --filter=blob:none origin "$wpt"
# shellcheck disable=SC2086
git -C "$out" sparse-checkout set --no-cone $paths 2>/dev/null
git -C "$out" checkout -q FETCH_HEAD
echo "$wpt" > "$out/commit"
echo "web-platform-tests in $out: $(git -C "$out" log -1 --format=%cs) $(find "$out" -type f -not -path '*/.git/*' | wc -l) files"
