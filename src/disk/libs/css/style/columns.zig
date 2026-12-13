// SPDX-License-Identifier: MIT
//! The columns group (css.library 1.16, E51): CSS Multi-column Layout
//! 1's `column-count`, `column-width`, `column-rule-*`, `column-span`
//! and `column-fill`, and CSS Fragmentation 3's `break-before`,
//! `break-after`, `break-inside`, `widows`, `orphans` and
//! `box-decoration-break` - the columns an element lays its content out
//! in, and where boxes may be broken across them -, and Multi-column
//! Layout 2's `column-height` and `column-wrap` (1.34), worked out into
//! `css.Columns`. The handlers are computed.zig's slots', which read the
//! values as the other groups' do.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// `column-count`: `auto` (0), or a count of 1 at least.
pub fn count(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    b.columns.count = if (m.node.kind == .keyword) 0 else @intCast(@max(1, try computed.integerOf(b, s, m)));
}

/// `column-width`: `auto`, or a length not below 0.
pub fn width(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    if (m.node.kind == .keyword) {
        b.columns.width_auto = true;
        b.columns.width = 0;
        return;
    }
    const env = b.environment();
    b.columns.width_auto = false;
    b.columns.width = @floatCast(@max(0, try computed.pixels(b, s, m, &env)));
}

/// `column-height` (1.34): `auto`, or a length not below 0.
pub fn height(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    if (m.node.kind == .keyword) {
        b.columns.height_auto = true;
        b.columns.height = 0;
        return;
    }
    const env = b.environment();
    b.columns.height_auto = false;
    b.columns.height = @floatCast(@max(0, try computed.pixels(b, s, m, &env)));
}

/// `column-rule-width`: as a border's width.
pub fn ruleWidth(b: *Builder, s: Source) Error!void {
    b.columns.rule_width = try computed.borderWidth(b, s);
}

/// `column-span`: `all`, or `none`.
pub fn span(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    b.columns.span_all = eql(m.node.text, "all");
}

/// `widows` (0) and `orphans` (1): a count of lines, 1 at least.
pub fn linesInto(comptime index: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = computed.firstLeaf(s) orelse return;
            const n: u32 = @intCast(@max(1, try computed.integerOf(b, s, m)));
            if (index == 0) b.columns.widows = n else b.columns.orphans = n;
        }
    }.f;
}

/// `box-decoration-break`: `clone`, or `slice`.
pub fn decorationBreak(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    b.columns.decoration_clone = eql(m.node.text, "clone");
}
