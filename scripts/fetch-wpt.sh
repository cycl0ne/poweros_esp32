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
# html.library 1.0: the parser's tree construction tests. Rows 4 to 7,
# the layout: the reftests of the directories their checks name, which
# tools/htmlcompare draws (`zig build wpt-reftests`), with the fonts -
# Ahem -, the pictures and the references they share. Row 8, pictures
# and paint: the parsing tests and reftests of backgrounds and borders,
# pictures and gradients, masks and clips, filters, blending, 2D
# transforms, outlines and motion paths. Row 9, grids: css-grid's
# parsing tests and reftests. Row 10, state, forms and scrolling: the
# parsing tests and reftests of snapping, overscroll and anchoring,
# CSSOM View's, and HTML's semantics and rendering - its fields,
# `<details>`, dialogs and popovers. Row 13, containment and containers:
# css-contain's parsing tests and reftests (css-conditional's container
# queries and css-sizing's contain-intrinsic-size are fetched already).
# Row 14, columns: css-multicol's and css-break's parsing tests and
# reftests. Row 15, animations and transitions: css-animations',
# css-transitions', css-easing's and scroll-animations' parsing tests
# and reftests. Row 17, vertical and East Asian text: css-writing-modes'
# and css-ruby's parsing tests and reftests. Row 19, shadow trees from
# markup: css-shadow's reftests (css-scoping's and css-shadow-parts'
# before WPT joined them) and shadow-dom's. Row 20, MathML: mathml's
# reftests (the fonts of their MATH tables are in /fonts/math/). Row
# 21, video and sound in a page: webvtt's parsing tests (data: cue
# text and whole files, src/disk/libs/html/engine/tests/webvtt.zig) and
# its reftests of cues over a film, with the films of /media/ and the
# scripts of /common/ they load. Row 22, SVG's foreignObject laid out:
# svg/extensibility's reftests, and the two files of svg/render's
# reftests that blend into a foreignObject. Round 24, `zoom`:
# css-viewport's tests (its zoom/ reftests). Round 34, what Chrome does
# without script: the reftests of anchor positioning, gap decorations,
# box alignment, will-change, CSS1, style attributes, namespaces, motion
# paths and form controls' base appearance; and two references tests
# fetched already name - quirks' green square (css-grid's percentage
# quirk tests) and svg/struct's green 100x100 (svg/extensibility's).
# And the harness check-layout tests load, which htmlcompare does not
# run but Chrome does where tools/htmlcompare/chrome/ asks it for its
# verdicts (wpt-chrome-fail.txt). Round 36, quirks mode: the whole of
# quirks/, its quirky margins and the rest of what a page without a
# doctype does. Round 41, SVG's geometry properties: svg/geometry's and
# svg/path's reftests (x, y, cx, cy, r, rx, ry and d set from CSS).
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
/css/css-position/parsing/
/svg/painting/parsing/
/svg/pservers/parsing/
/svg/styling/
/svg/text/parsing/
/html/syntax/parsing/
/fonts/
/images/
/css/reference/
/css/CSS2/support/
/css/CSS2/reference/
/css/CSS2/normal-flow/
/css/CSS2/margin-padding-clear/
/css/CSS2/linebox/
/css/CSS2/text/
/css/CSS2/fonts/
/css/CSS2/lists/
/css/CSS2/generated-content/
/css/CSS2/bidi-text/
/css/css-display/
/css/css-sizing/
/css/css-box/
/css/css-inline/
/css/css-text/
/css/css-text-decor/
/css/css-fonts/
/css/css-lists/
/css/css-counter-styles/
/css/css-pseudo/
/css/CSS2/tables/
/css/css-tables/
/css/CSS2/floats/
/css/CSS2/floats-clear/
/css/CSS2/positioning/
/css/CSS2/abspos/
/css/CSS2/zindex/
/css/css-shapes/
/css/css-position/
/css/css-overflow/
/css/css-scrollbars/
/css/css-flexbox/
/css/css-backgrounds/
/css/css-borders/
/css/css-images/
/css/css-masking/
/css/filter-effects/
/css/compositing/
/css/css-transforms/
/css/css-ui/
/css/motion/
/css/css-grid/
/css/css-scroll-snap/
/css/css-overscroll-behavior/
/css/css-scroll-anchoring/
/css/cssom-view/parsing/
/html/semantics/
/html/rendering/
/css/css-contain/
/css/css-multicol/
/css/css-break/
/css/css-animations/
/css/css-transitions/
/css/css-easing/
/scroll-animations/
/css/css-writing-modes/
/css/css-ruby/
/css/css-shadow/
/shadow-dom/
/mathml/
/webvtt/
/media/
/common/
/svg/extensibility/
/svg/render/reftests/blending-svg-foreign-object.html
/svg/render/reftests/blending-svg-foreign-object-ref.html
/css/css-viewport/
/css/css-anchor-position/
/css/css-gaps/
/css/css-align/
/css/css-will-change/
/css/CSS1/
/css/css-style-attr/
/css/css-namespaces/
/css/css-motion-path/
/css/css-forms/
/quirks/
/svg/struct/reftests/reference/green-100x100.html
/resources/testharness.js
/resources/testharnessreport.js
/resources/check-layout-th.js
/svg/geometry/
/svg/path/
"

root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/toolchain/wpt"
# A checkout of the same commit is kept: the directories added since are
# checked out into it, their files alone fetched.
if [ -d "$out/.git" ] && [ "$(cat "$out/commit" 2>/dev/null)" = "$wpt" ]; then
    # shellcheck disable=SC2086
    git -C "$out" sparse-checkout set --no-cone $paths 2>/dev/null
    echo "web-platform-tests in $out: $(git -C "$out" log -1 --format=%cs) $(find "$out" -type f -not -path '*/.git/*' | wc -l) files"
    exit 0
fi
rm -rf "$out"
git init -q "$out"
git -C "$out" remote add origin https://github.com/web-platform-tests/wpt
git -C "$out" fetch -q --depth 1 --filter=blob:none origin "$wpt"
# shellcheck disable=SC2086
git -C "$out" sparse-checkout set --no-cone $paths 2>/dev/null
git -C "$out" checkout -q FETCH_HEAD
echo "$wpt" > "$out/commit"
echo "web-platform-tests in $out: $(git -C "$out" log -1 --format=%cs) $(find "$out" -type f -not -path '*/.git/*' | wc -l) files"
