// SPDX-License-Identifier: MIT
//! HTML's presentational hints: what an element's attributes say about
//! its look, as the HTML standard's rendering section maps them onto CSS
//! properties - `bgcolor` onto `background-color`, `align` onto
//! `text-align`, `<font size>` onto `font-size` - each read by the
//! standard's own rules: a legacy colour, a dimension, a non-negative
//! integer. They go to css.library as one block (`ParseHints`), which
//! the cascade puts below every rule of the page's own.
//!
//! The rows of the plan add theirs as they lay out what they are for:
//! tables', a list's numbers, pictures', forms'. A MathML element's
//! (`mathOf`, since 1.53) are Chrome's: `dir`, `mathsize`, `mathcolor`,
//! `mathbackground`, `scriptlevel`, `displaystyle`, an `<mi>`'s
//! `mathvariant="normal"`, an `<mspace>`'s and an `<mpadded>`'s sizes -
//! each only as strict as Chrome reads it, else none. Since 1.53 an
//! `align` is Chrome's too: a `<div>`'s, a `<p>`'s and a table part's
//! the `-webkit-` values of `text-align` (css.library 1.26), which move
//! the element's blocks as well, any other element's its plain
//! `text-align`, over the `-webkit-center` the sheet gives `<center>`
//! (`look.zig`).

const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const css = @import("sdk").css;
const tree = @import("../tree.zig");

const Node = tree.Node;

/// The most hints one element gives.
pub const most = 16;

/// An element's hints: each a property's name and its value written in
/// CSS, the values in `bytes`.
pub const Hints = struct {
    list: [most]css.Hint = undefined,
    count: usize = 0,
    bytes: [most * 64]u8 = undefined,
    used: usize = 0,

    pub fn items(h: *const Hints) []const css.Hint {
        return h.list[0..h.count];
    }

    fn add(h: *Hints, name: [*:0]const u8, comptime format: []const u8, args: anytype) void {
        if (h.count == most) return;
        const written = std.fmt.bufPrint(h.bytes[h.used..], format, args) catch return;
        h.list[h.count] = .{ .name = name, .value = written.ptr, .length = written.len };
        h.count += 1;
        h.used += written.len;
    }

    fn addColour(h: *Hints, name: [*:0]const u8, value: []const u8) void {
        const c = legacyColour(value) orelse return;
        h.add(name, "#{x:0>6}", .{c});
    }

    fn addPixels(h: *Hints, name: [*:0]const u8, px: u32) void {
        h.add(name, "{d}px", .{px});
    }

    /// The picture an attribute names, as a `url()` of its address; none
    /// for an empty one, or one too long for the room.
    fn addUrl(h: *Hints, name: [*:0]const u8, value: []const u8) void {
        const address = mem.trim(u8, value, " \t\n\r\x0C");
        if (address.len == 0 or h.count == most) return;
        const room = h.bytes[h.used..];
        var n: usize = 0;
        const put = struct {
            fn bytes(into: []u8, at: *usize, what: []const u8) bool {
                if (at.* + what.len > into.len) return false;
                @memcpy(into[at.*..][0..what.len], what);
                at.* += what.len;
                return true;
            }
        }.bytes;
        if (!put(room, &n, "url(\"")) return;
        for (address) |c| {
            // `"` and `\` escaped, and a control by its number.
            var one: [4]u8 = undefined;
            const what: []const u8 = switch (c) {
                '"', '\\' => escaped: {
                    one[0] = '\\';
                    one[1] = c;
                    break :escaped one[0..2];
                },
                0...0x1F, 0x7F => std.fmt.bufPrint(&one, "\\{x} ", .{c}) catch return,
                else => plain: {
                    one[0] = c;
                    break :plain one[0..1];
                },
            };
            if (!put(room, &n, what)) return;
        }
        if (!put(room, &n, "\")")) return;
        h.list[h.count] = .{ .name = name, .value = room.ptr, .length = n };
        h.count += 1;
        h.used += n;
    }

    fn addDimension(h: *Hints, name: [*:0]const u8, value: []const u8, zero_ok: bool) void {
        const d = dimension(value) orelse return;
        if (d.value == 0 and !zero_ok) return;
        if (d.percent) h.add(name, "{d}%", .{d.value}) else h.add(name, "{d}px", .{d.value});
    }
};

/// Whether the hints of `node` in an element styled `parent` are other
/// than those `of` gives it in none: a header cell's, which is centred
/// only where what it is in is aligned at its start. What an element
/// whose hints were made before its parent was styled (an element
/// gathered, `build.zig`) has made again (since 1.57).
pub fn asksParent(node: *const Node, parent: ?*const css.Style) bool {
    const p = parent orelse return false;
    return p.text.text_align != .start and tree.tagIn(node) == .th;
}

/// The hints of `node`, an HTML element; `parent` the style of the
/// element it is in, where it has one.
pub fn of(node: *const Node, h: *Hints, parent: ?*const css.Style) void {
    h.count = 0;
    h.used = 0;
    const tag = tree.tagIn(node);
    switch (tag) {
        .table => tableHints(node, h),
        .td, .th => {
            // A header cell is centred where what it is in says nothing
            // of its text's alignment - Blink's sheet's
            // `-internal-center` -, under an `align` it gives
            // (`partHints`, after this).
            if (tag == .th and (parent == null or parent.?.text.text_align == .start)) h.add("text-align", "center", .{});
            partHints(node, h);
            if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, false);
            if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, false);
            if (tree.attribute(node, "nowrap") != null) h.add("white-space", "nowrap", .{});
            if (tableAbove(node)) |t| cellHintsOf(t, h);
        },
        .tr => {
            partHints(node, h);
            if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, true);
            if (tableAbove(node)) |t| {
                if (rulesOf(t) == .rows) {
                    h.add("border-top", "1px solid", .{});
                    h.add("border-bottom", "1px solid", .{});
                }
            }
        },
        .thead, .tbody, .tfoot => {
            partHints(node, h);
            if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, true);
            if (tableAbove(node)) |t| {
                if (rulesOf(t) == .groups) {
                    h.add("border-top", "1px solid", .{});
                    h.add("border-bottom", "1px solid", .{});
                }
            }
        },
        .col, .colgroup => {
            partHints(node, h);
            if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, true);
            if (tag == .colgroup) {
                if (tableAbove(node)) |t| {
                    if (rulesOf(t) == .groups) {
                        h.add("border-left", "1px solid", .{});
                        h.add("border-right", "1px solid", .{});
                    }
                }
            }
        },
        .body => {
            if (tree.attributeValue(node, "bgcolor")) |v| h.addColour("background-color", v);
            // Its picture, read against the page's address (15.3.4);
            // a table's and its cells' come with the tables, row 5.
            if (tree.attributeValue(node, "background")) |v| h.addUrl("background-image", v);
            if (tree.attributeValue(node, "text")) |v| h.addColour("color", v);
            // The margins: the first of the attributes that is given.
            const sides = [_]struct { [*:0]const u8, [2][]const u8 }{
                .{ "margin-top", .{ "marginheight", "topmargin" } },
                .{ "margin-bottom", .{ "marginheight", "bottommargin" } },
                .{ "margin-left", .{ "marginwidth", "leftmargin" } },
                .{ "margin-right", .{ "marginwidth", "rightmargin" } },
            };
            for (sides) |side| {
                for (side[1]) |attribute| {
                    const v = tree.attributeValue(node, attribute) orelse continue;
                    if (dimension(v)) |d| {
                        if (d.percent) h.add(side[0], "{d}%", .{d.value}) else h.add(side[0], "{d}px", .{d.value});
                    }
                    break;
                }
            }
        },
        .p, .div => if (tree.attributeValue(node, "align")) |v| alignBlocks(h, v, false),
        // A legend's `align`: its `text-align` and `justify-self`, as
        // Chrome 158 maps it - which side of its fieldset's border a
        // rendered legend is at (`flow.layOutLegend`; since 1.54).
        .legend => if (tree.attributeValue(node, "align")) |v| {
            for ([_][]const u8{ "left", "right", "center" }) |side| {
                if (ascii.eqlIgnoreCase(v, side)) {
                    h.add("text-align", "{s}", .{side});
                    h.add("justify-self", "{s}", .{side});
                }
            }
        },
        .caption => {
            // Its `text-align: -webkit-center` is the sheet's (`look.zig`);
            // its `align` says only which side of the table it is on.
            if (tree.attributeValue(node, "align")) |v| {
                if (ascii.eqlIgnoreCase(v, "bottom")) h.add("caption-side", "bottom", .{});
            }
        },
        .font => {
            if (tree.attributeValue(node, "color")) |v| h.addColour("color", v);
            if (tree.attributeValue(node, "face")) |v| {
                if (v.len > 0 and v.len < 48 and mem.indexOfAny(u8, v, "\"\\;{}") == null) h.add("font-family", "{s}", .{v});
            }
            if (tree.attributeValue(node, "size")) |v| {
                if (legacyFontSize(v)) |keyword| h.add("font-size", "{s}", .{keyword});
            }
        },
        .hr => hrHints(node, h),
        .img => imageHints(node, h),
        // A canvas's size in pixels its ratio, not its size (HTML's
        // §15.4.3).
        .canvas => ratioHint(node, h),
        // A video's `width` and `height` its size, and its ratio until
        // its film gives its own (HTML's §15.4.3; since 1.58).
        .video => {
            if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, true);
            if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, true);
            ratioHint(node, h);
        },
        // An image button is drawn as an `<img>` is (HTML's §15.4.3).
        .input => if (tree.attributeValue(node, "type")) |t| {
            if (ascii.eqlIgnoreCase(t, "image")) imageHints(node, h);
        },
        .ol => {
            if (tree.attributeValue(node, "type")) |v| {
                if (listType(v, true)) |t| h.add("list-style-type", "{s}", .{t});
            }
            // Its numbers (CSS Lists 3's sheet for HTML): from `start`,
            // and down where it is `reversed`.
            const start: ?i64 = if (tree.attributeValue(node, "start")) |v| integer(v) else null;
            if (tree.attribute(node, "reversed") != null) {
                if (start) |n| {
                    h.add("counter-reset", "reversed(list-item) {d}", .{clamp(n + 1)});
                } else h.add("counter-reset", "reversed(list-item)", .{});
            } else if (start) |n| h.add("counter-reset", "list-item {d}", .{clamp(n - 1)});
        },
        .ul => {
            if (tree.attributeValue(node, "type")) |v| {
                if (listType(v, false)) |t| h.add("list-style-type", "{s}", .{t});
            }
        },
        .li => {
            if (tree.attributeValue(node, "type")) |v| {
                if (listType(v, true) orelse listType(v, false)) |t| h.add("list-style-type", "{s}", .{t});
            }
            if (tree.attributeValue(node, "value")) |v| {
                if (integer(v)) |n| h.add("counter-set", "list-item {d}", .{clamp(n)});
            }
        },
        .pre => {
            if (tree.attribute(node, "wrap") != null) h.add("white-space", "pre-wrap", .{});
        },
        // A line break that clears the floats (HTML's 15.3.3): the line
        // after it below them, the block past them where it ends its
        // last (since 1.39).
        .br => if (tree.attributeValue(node, "clear")) |v| {
            if (ascii.eqlIgnoreCase(v, "left")) {
                h.add("clear", "left", .{});
            } else if (ascii.eqlIgnoreCase(v, "right")) {
                h.add("clear", "right", .{});
            } else if (ascii.eqlIgnoreCase(v, "all") or ascii.eqlIgnoreCase(v, "both")) h.add("clear", "both", .{});
        },
        else => {},
    }
    if (alignsText(tag)) alignText(node, h);
}

/// The hints of `node`, a MathML element (MathML Core's 2.1.3, as
/// Chrome's `CollectStyleForPresentationAttribute` maps them, since
/// 1.53): `dir` onto `direction`, `mathsize` onto `font-size`,
/// `mathcolor` and `mathbackground` onto `color` and `background-color`,
/// `scriptlevel` onto `math-depth` - `+n` and `-n` added (`add()`), `n`
/// set -, `displaystyle` onto `math-style`, an `<mi>`'s `mathvariant`
/// of `normal` onto `text-transform: none`; an `<mspace>`'s `width`
/// onto `width` and its `height` and `depth` onto `height`, an
/// `<mpadded>`'s `width` onto `width`. The sizes only where they are
/// lengths as Chrome reads them (`mathLength`); any other value
/// css.library does not take is dropped there, as Chrome drops it.
pub fn mathOf(node: *const Node, h: *Hints) void {
    h.count = 0;
    h.used = 0;
    if (tree.attributeValue(node, "dir")) |v| {
        if (ascii.eqlIgnoreCase(v, "ltr")) h.add("direction", "ltr", .{});
        if (ascii.eqlIgnoreCase(v, "rtl")) h.add("direction", "rtl", .{});
    }
    if (mathLength(tree.attributeValue(node, "mathsize"), true)) |v| h.add("font-size", "{s}", .{v});
    if (tree.attributeValue(node, "mathbackground")) |v| h.add("background-color", "{s}", .{v});
    if (tree.attributeValue(node, "mathcolor")) |v| h.add("color", "{s}", .{v});
    if (tree.attributeValue(node, "scriptlevel")) |v| {
        // `+n` or `-n` is added, a whole number `n` set, as written:
        // nothing else, not even white space around it.
        const signed = v.len > 0 and (v[0] == '+' or v[0] == '-');
        const digits = v[@intFromBool(signed)..];
        const whole = digits.len > 0 and for (digits) |c| {
            if (!ascii.isDigit(c)) break false;
        } else true;
        if (whole) {
            if (signed) h.add("math-depth", "add({s})", .{v}) else h.add("math-depth", "{s}", .{v});
        }
    }
    if (tree.attributeValue(node, "displaystyle")) |v| {
        if (ascii.eqlIgnoreCase(v, "false")) h.add("math-style", "compact", .{});
        if (ascii.eqlIgnoreCase(v, "true")) h.add("math-style", "normal", .{});
    }
    const name = tree.nameOf(node);
    if (mem.eql(u8, name, "mi")) {
        if (tree.attributeValue(node, "mathvariant")) |v| {
            if (ascii.eqlIgnoreCase(v, "normal")) h.add("text-transform", "none", .{});
        }
    } else if (mem.eql(u8, name, "mspace")) {
        if (mathLength(tree.attributeValue(node, "width"), false)) |w| h.add("width", "{s}", .{w});
        const height = mathLength(tree.attributeValue(node, "height"), false);
        const depth = mathLength(tree.attributeValue(node, "depth"), false);
        if (height != null and depth != null) {
            h.add("height", "calc({s} + {s})", .{ height.?, depth.? });
        } else if (height orelse depth) |one| h.add("height", "{s}", .{one});
    } else if (mem.eql(u8, name, "mpadded")) {
        if (mathLength(tree.attributeValue(node, "width"), false)) |w| h.add("width", "{s}", .{w});
    }
}

/// A MathML length attribute's value as Chrome takes it for a size
/// (`ParseMathLength`, not negative): a number and a unit of CSS's, a
/// percentage where `percent`, or a zero alone - as written, the white
/// space around it taken off; null for none.
fn mathLength(value: ?[]const u8, percent: bool) ?[]const u8 {
    const lengths = @import("math/lengths.zig");
    const v = std.mem.trim(u8, value orelse return null, lengths.space);
    const parsed = lengths.parse(v) orelse return null;
    if ((parsed.unit == .percent and !percent) or parsed.value < 0) return null;
    return v;
}

/// What a part of a table - a cell, a row, a row group, a column -
/// says of its look: its colour and picture, its content's alignment
/// across and down.
fn partHints(node: *const Node, h: *Hints) void {
    if (tree.attributeValue(node, "bgcolor")) |v| h.addColour("background-color", v);
    if (tree.attributeValue(node, "background")) |v| h.addUrl("background-image", v);
    if (tree.attributeValue(node, "valign")) |v| {
        for ([_][]const u8{ "top", "middle", "bottom", "baseline" }) |word| {
            if (ascii.eqlIgnoreCase(v, word)) h.add("vertical-align", "{s}", .{word});
        }
    }
    if (tree.attributeValue(node, "align")) |v| alignBlocks(h, v, true);
}

/// A table's `border`: its width in pixels - 1 where it is given and
/// not a number, as Blink reads it -; null where it is not given.
fn borderOf(table: *const Node) ?u32 {
    const v = tree.attributeValue(table, "border") orelse return null;
    return nonNegative(v) orelse 1;
}

const Rules = enum { unset, none, groups, rows, cols, all };

/// A table's `rules`, where it is one of its words.
fn rulesOf(table: *const Node) Rules {
    const v = tree.attributeValue(table, "rules") orelse return .unset;
    inline for (.{ "none", "groups", "rows", "cols", "all" }) |word| {
        if (ascii.eqlIgnoreCase(v, word)) return @field(Rules, word);
    }
    return .unset;
}

/// The table element a part of a table is in.
fn tableAbove(node: *const Node) ?*const Node {
    var at = node.parent;
    while (at) |n| : (at = n.parent) {
        if (tree.isHtml(n, .table)) return n;
    }
    return null;
}

/// An `<img>`'s hints, an image button's too: its size and ratio, its
/// spaces, its border, its place (`align`, HTML's §15.4.3).
fn imageHints(node: *const Node, h: *Hints) void {
    if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, true);
    if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, true);
    ratioHint(node, h);
    if (tree.attributeValue(node, "hspace")) |v| {
        h.addDimension("margin-left", v, true);
        h.addDimension("margin-right", v, true);
    }
    if (tree.attributeValue(node, "vspace")) |v| {
        h.addDimension("margin-top", v, true);
        h.addDimension("margin-bottom", v, true);
    }
    if (tree.attributeValue(node, "border")) |v| {
        if (nonNegative(v)) |n| {
            h.add("border-width", "{d}px", .{n});
            h.add("border-style", "solid", .{});
        }
    }
    if (tree.attributeValue(node, "align")) |v| {
        if (ascii.eqlIgnoreCase(v, "left")) h.add("float", "left", .{}) //
        else if (ascii.eqlIgnoreCase(v, "right")) h.add("float", "right", .{}) //
        else if (ascii.eqlIgnoreCase(v, "top")) h.add("vertical-align", "top", .{}) //
        else if (ascii.eqlIgnoreCase(v, "middle") or ascii.eqlIgnoreCase(v, "absmiddle") or ascii.eqlIgnoreCase(v, "abscenter")) h.add("vertical-align", "middle", .{}) //
        else if (ascii.eqlIgnoreCase(v, "bottom") or ascii.eqlIgnoreCase(v, "baseline")) h.add("vertical-align", "baseline", .{});
    }
}

/// `width` and `height` as a ratio, until a picture gives its own (the
/// standard's "map to the aspect-ratio property (using dimension
/// rules)").
fn ratioHint(node: *const Node, h: *Hints) void {
    const wv = tree.attributeValue(node, "width") orelse return;
    const hv = tree.attributeValue(node, "height") orelse return;
    const w = dimension(wv);
    const ht = dimension(hv);
    if (w != null and ht != null and !w.?.percent and !ht.?.percent and w.?.value > 0 and ht.?.value > 0) {
        h.add("aspect-ratio", "auto {d} / {d}", .{ w.?.value, ht.?.value });
    }
}

/// A table's own hints: its colour and picture, its cells' spacing, its
/// size, its place (`align`), its borders - `border`, `frame`,
/// `bordercolor`, `rules`, as Blink reads them.
fn tableHints(node: *const Node, h: *Hints) void {
    if (tree.attributeValue(node, "bgcolor")) |v| h.addColour("background-color", v);
    if (tree.attributeValue(node, "background")) |v| h.addUrl("background-image", v);
    if (tree.attributeValue(node, "cellspacing")) |v| {
        if (dimension(v)) |d| {
            if (!d.percent) h.add("border-spacing", "{d}px", .{d.value});
        }
    }
    if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, false);
    if (tree.attributeValue(node, "height")) |v| h.addDimension("height", v, false);
    if (tree.attributeValue(node, "align")) |v| {
        if (ascii.eqlIgnoreCase(v, "left")) h.add("float", "left", .{}) //
        else if (ascii.eqlIgnoreCase(v, "right")) h.add("float", "right", .{}) //
        else if (ascii.eqlIgnoreCase(v, "center")) {
            h.add("margin-inline-start", "auto", .{});
            h.add("margin-inline-end", "auto", .{});
        }
    }
    const border = borderOf(node);
    if (border) |n| h.add("border-width", "{d}px", .{n});
    const colour = tree.attributeValue(node, "bordercolor");
    if (colour) |v| h.addColour("border-color", v);
    const rules = rulesOf(node);
    if (tree.attributeValue(node, "frame")) |v| {
        const frames = [_]struct { []const u8, []const u8 }{
            .{ "void", "hidden" },
            .{ "above", "outset hidden hidden hidden" },
            .{ "below", "hidden hidden outset hidden" },
            .{ "hsides", "outset hidden outset hidden" },
            .{ "lhs", "hidden hidden hidden outset" },
            .{ "rhs", "hidden outset hidden hidden" },
            .{ "vsides", "hidden outset" },
            .{ "box", "outset" },
            .{ "border", "outset" },
        };
        for (frames) |f| {
            if (ascii.eqlIgnoreCase(v, f[0])) h.add("border-style", "{s}", .{f[1]});
        }
    } else if (border != null and border.? > 0) {
        h.add("border-style", "{s}", .{if (colour != null) "solid" else "outset"});
    } else if (rules != .unset) {
        h.add("border-style", "hidden", .{});
    }
    if (rules != .unset) h.add("border-collapse", "collapse", .{});
}

/// What a table gives its cells: `cellpadding` as their paddings, and
/// the borders its `rules` or its `border` give them, in the colour of
/// what they are in.
fn cellHintsOf(table: *const Node, h: *Hints) void {
    if (tree.attributeValue(table, "cellpadding")) |v| {
        if (dimension(v)) |d| {
            if (!d.percent) h.add("padding", "{d}px", .{d.value});
        }
    }
    switch (rulesOf(table)) {
        .none, .groups => return,
        .all => h.add("border", "1px solid", .{}),
        .cols => {
            h.add("border-left", "1px solid", .{});
            h.add("border-right", "1px solid", .{});
        },
        .rows => {
            h.add("border-top", "1px solid", .{});
            h.add("border-bottom", "1px solid", .{});
        },
        .unset => {
            const border = borderOf(table) orelse return;
            if (border == 0) return;
            const solid = tree.attributeValue(table, "bordercolor") != null;
            h.add("border", "1px {s}", .{if (solid) "solid" else "inset"});
        },
    }
    h.add("border-color", "inherit", .{});
}

/// Whether an HTML element's `align` is its text's alignment as any
/// element's is (`alignText`): not where it says more - a `<div>`'s, a
/// `<p>`'s and a table part's (`alignBlocks`), a caption's side, a
/// table's, a picture's or a rule's place - nor where Chrome reads none:
/// a button's, a field's, a `<marquee>`'s.
fn alignsText(tag: tree.Tag) bool {
    return switch (tag) {
        .p, .div, .td, .th, .tr, .thead, .tbody, .tfoot, .col, .colgroup, .caption => false,
        .table, .img, .hr, .iframe, .object, .embed, .input, .button, .select, .textarea, .marquee => false,
        else => true,
    };
}

/// `align` on an element, as Blink's `HTMLElement` maps it: `middle` is
/// `center`, any other value its text's alignment as CSS reads it -
/// `left`, `justify`, `-webkit-center`, `inherit`, ` center ` -, none
/// where CSS does not take it.
fn alignText(node: *const Node, h: *Hints) void {
    const v = tree.attributeValue(node, "align") orelse return;
    if (ascii.eqlIgnoreCase(v, "middle")) h.add("text-align", "center", .{}) else h.add("text-align", "{s}", .{v});
}

/// `align` on a `<div>` or a `<p>`, or on a part of a table (`part`), as
/// Blink maps it: `center` and `middle` are `-webkit-center`, `left`
/// and `right` `-webkit-left` and `-webkit-right` - the element's blocks
/// moved to that side too (`flow.alignsWithin`), and its descendants',
/// who inherit it -, a part's `absmiddle` `center`; any other value its
/// text's alignment as CSS reads it.
fn alignBlocks(h: *Hints, v: []const u8, part: bool) void {
    if (ascii.eqlIgnoreCase(v, "center") or ascii.eqlIgnoreCase(v, "middle")) {
        h.add("text-align", "-webkit-center", .{});
    } else if (ascii.eqlIgnoreCase(v, "left")) {
        h.add("text-align", "-webkit-left", .{});
    } else if (ascii.eqlIgnoreCase(v, "right")) {
        h.add("text-align", "-webkit-right", .{});
    } else if (part and ascii.eqlIgnoreCase(v, "absmiddle")) {
        h.add("text-align", "center", .{});
    } else h.add("text-align", "{s}", .{v});
}

/// A side blocks are put at (`flow.Containing.align_blocks`): what a
/// `text-align` of `-webkit-left`, `-webkit-right` or `-webkit-center`
/// names.
pub const Alignment = enum(u8) { left, right, center };

fn hrHints(node: *const Node, h: *Hints) void {
    if (tree.attributeValue(node, "align")) |v| {
        if (ascii.eqlIgnoreCase(v, "left")) {
            h.add("margin-left", "0", .{});
            h.add("margin-right", "auto", .{});
        } else if (ascii.eqlIgnoreCase(v, "right")) {
            h.add("margin-left", "auto", .{});
            h.add("margin-right", "0", .{});
        } else if (ascii.eqlIgnoreCase(v, "center")) {
            h.add("margin-left", "auto", .{});
            h.add("margin-right", "auto", .{});
        }
    }
    const colour = tree.attributeValue(node, "color");
    const noshade = tree.attribute(node, "noshade") != null;
    if (colour) |v| {
        // As Chrome 158 maps it (`HTMLHRElement`; since 1.55): solid
        // whatever its value, its border and its background - not its
        // text - in it where it is a colour.
        h.add("border-style", "solid", .{});
        if (legacyColour(v)) |c| {
            h.add("border-color", "#{x:0>6}", .{c});
            h.add("background-color", "#{x:0>6}", .{c});
        }
    } else if (noshade) {
        h.add("border-style", "solid", .{});
        h.add("background-color", "gray", .{});
    }
    if (tree.attributeValue(node, "size")) |v| {
        if (nonNegative(v)) |n| {
            if (colour != null or noshade) {
                h.add("border-width", "{d}px", .{n / 2});
                h.add("height", "{d}px", .{n -| 2});
            } else if (n == 1) {
                h.add("border-bottom-width", "0", .{});
            } else if (n > 1) {
                h.add("height", "{d}px", .{n - 2});
            }
        }
    }
    if (tree.attributeValue(node, "width")) |v| h.addDimension("width", v, false);
}

fn listType(v: []const u8, ordered: bool) ?[]const u8 {
    if (ordered) {
        if (mem.eql(u8, v, "1")) return "decimal";
        if (mem.eql(u8, v, "a")) return "lower-alpha";
        if (mem.eql(u8, v, "A")) return "upper-alpha";
        if (mem.eql(u8, v, "i")) return "lower-roman";
        if (mem.eql(u8, v, "I")) return "upper-roman";
        return null;
    }
    if (ascii.eqlIgnoreCase(v, "none")) return "none";
    if (ascii.eqlIgnoreCase(v, "disc")) return "disc";
    if (ascii.eqlIgnoreCase(v, "circle")) return "circle";
    if (ascii.eqlIgnoreCase(v, "square")) return "square";
    return null;
}

/// `<font size>`: 1 to 7, or more or less than 3, as a keyword.
fn legacyFontSize(input: []const u8) ?[]const u8 {
    const v = mem.trim(u8, input, " \t\n\r\x0C");
    if (v.len == 0) return null;
    var at: usize = 0;
    var mode: enum { absolute, plus, minus } = .absolute;
    if (v[0] == '+') {
        mode = .plus;
        at = 1;
    } else if (v[0] == '-') {
        mode = .minus;
        at = 1;
    }
    var value: i64 = 0;
    var digits: usize = 0;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) {
        value = @min(value * 10 + (v[at] - '0'), 1000);
        digits += 1;
    }
    if (digits == 0) return null;
    value = switch (mode) {
        .absolute => value,
        .plus => 3 + value,
        .minus => 3 - value,
    };
    const size = @max(1, @min(7, value));
    return switch (size) {
        1 => "x-small",
        2 => "small",
        3 => "medium",
        4 => "large",
        5 => "x-large",
        6 => "xx-large",
        else => "xxx-large",
    };
}

/// The standard's rules for parsing non-negative integers.
pub fn nonNegative(input: []const u8) ?u32 {
    const v = mem.trimStart(u8, input, " \t\n\r\x0C");
    var at: usize = 0;
    if (at < v.len and v[at] == '+') at += 1;
    var value: u64 = 0;
    const start = at;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) value = @min(value * 10 + (v[at] - '0'), std.math.maxInt(u31));
    if (at == start) return null;
    return @intCast(value);
}

/// The standard's rules for parsing integers: white space, a sign,
/// digits, and what follows them passed over (`10xyz` and `10e10` are
/// 10).
pub fn integer(input: []const u8) ?i64 {
    const v = mem.trimStart(u8, input, " \t\n\r\x0C");
    var at: usize = 0;
    var negative = false;
    if (at < v.len and (v[at] == '-' or v[at] == '+')) {
        negative = v[at] == '-';
        at += 1;
    }
    var value: i64 = 0;
    const start = at;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) value = @min(value * 10 + (v[at] - '0'), 1 << 40);
    if (at == start) return null;
    return if (negative) -value else value;
}

/// An integer as CSS holds it.
fn clamp(n: i64) i32 {
    return @intCast(std.math.clamp(n, std.math.minInt(i32), std.math.maxInt(i32)));
}

pub const Dimension = struct { value: u32, percent: bool };

/// The standard's rules for parsing dimension values, the fraction
/// dropped: a length in pixels, or a percentage.
pub fn dimension(input: []const u8) ?Dimension {
    const v = mem.trimStart(u8, input, " \t\n\r\x0C");
    var at: usize = 0;
    var value: u64 = 0;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) value = @min(value * 10 + (v[at] - '0'), std.math.maxInt(u31));
    if (at == 0) return null;
    if (at < v.len and v[at] == '.') {
        at += 1;
        while (at < v.len and ascii.isDigit(v[at])) at += 1;
    }
    return .{ .value = @intCast(value), .percent = at < v.len and v[at] == '%' };
}

/// The standard's rules for parsing a legacy colour value: 0xRRGGBB, or
/// null for none.
pub fn legacyColour(input: []const u8) ?u32 {
    const v = mem.trim(u8, input, " \t\n\r\x0C");
    if (v.len == 0 or ascii.eqlIgnoreCase(v, "transparent")) return null;
    if (namedColour(v)) |c| return c;
    if (v.len == 4 and v[0] == '#' and ascii.isHex(v[1]) and ascii.isHex(v[2]) and ascii.isHex(v[3])) {
        var c: u32 = 0;
        for (v[1..4]) |d| c = (c << 8) | (hexValue(d) * 17);
        return c;
    }
    // At most 128 characters, each above U+FFFF as "00", every one not a
    // hex digit a 0.
    var digits: [256]u8 = undefined;
    var n: usize = 0;
    var at: usize = if (v[0] == '#') 1 else 0;
    var chars: usize = 0;
    while (at < v.len and chars < 128) : (chars += 1) {
        const len = std.unicode.utf8ByteSequenceLength(v[at]) catch 1;
        if (len == 4) {
            digits[n] = '0';
            digits[n + 1] = '0';
            n += 2;
        } else {
            digits[n] = if (len == 1 and ascii.isHex(v[at])) v[at] else '0';
            n += 1;
        }
        at += @min(len, v.len - at);
    }
    while (n == 0 or n % 3 != 0) : (n += 1) digits[n] = '0';
    var length = n / 3;
    var parts = [3][]const u8{ digits[0..length], digits[length .. 2 * length], digits[2 * length .. 3 * length] };
    if (length > 8) {
        for (&parts) |*p| p.* = p.*[length - 8 ..];
        length = 8;
    }
    while (length > 2 and parts[0][0] == '0' and parts[1][0] == '0' and parts[2][0] == '0') {
        for (&parts) |*p| p.* = p.*[1..];
        length -= 1;
    }
    if (length > 2) {
        for (&parts) |*p| p.* = p.*[0..2];
    }
    var c: u32 = 0;
    for (parts) |p| {
        var component: u32 = 0;
        for (p) |d| component = component * 16 + hexValue(d);
        c = (c << 8) | component;
    }
    return c;
}

fn hexValue(d: u8) u32 {
    return std.fmt.charToDigit(d, 16) catch 0;
}

/// CSS's named colours, as `legacyColour` takes them.
fn namedColour(name: []const u8) ?u32 {
    var lower: [24]u8 = undefined;
    if (name.len > lower.len) return null;
    const key = ascii.lowerString(&lower, name);
    return named.get(key);
}

const named = std.StaticStringMap(u32).initComptime(.{
    .{ "aliceblue", 0xf0f8ff },         .{ "antiquewhite", 0xfaebd7 },         .{ "aqua", 0x00ffff },
    .{ "aquamarine", 0x7fffd4 },        .{ "azure", 0xf0ffff },                .{ "beige", 0xf5f5dc },
    .{ "bisque", 0xffe4c4 },            .{ "black", 0x000000 },                .{ "blanchedalmond", 0xffebcd },
    .{ "blue", 0x0000ff },              .{ "blueviolet", 0x8a2be2 },           .{ "brown", 0xa52a2a },
    .{ "burlywood", 0xdeb887 },         .{ "cadetblue", 0x5f9ea0 },            .{ "chartreuse", 0x7fff00 },
    .{ "chocolate", 0xd2691e },         .{ "coral", 0xff7f50 },                .{ "cornflowerblue", 0x6495ed },
    .{ "cornsilk", 0xfff8dc },          .{ "crimson", 0xdc143c },              .{ "cyan", 0x00ffff },
    .{ "darkblue", 0x00008b },          .{ "darkcyan", 0x008b8b },             .{ "darkgoldenrod", 0xb8860b },
    .{ "darkgray", 0xa9a9a9 },          .{ "darkgreen", 0x006400 },            .{ "darkgrey", 0xa9a9a9 },
    .{ "darkkhaki", 0xbdb76b },         .{ "darkmagenta", 0x8b008b },          .{ "darkolivegreen", 0x556b2f },
    .{ "darkorange", 0xff8c00 },        .{ "darkorchid", 0x9932cc },           .{ "darkred", 0x8b0000 },
    .{ "darksalmon", 0xe9967a },        .{ "darkseagreen", 0x8fbc8f },         .{ "darkslateblue", 0x483d8b },
    .{ "darkslategray", 0x2f4f4f },     .{ "darkslategrey", 0x2f4f4f },        .{ "darkturquoise", 0x00ced1 },
    .{ "darkviolet", 0x9400d3 },        .{ "deeppink", 0xff1493 },             .{ "deepskyblue", 0x00bfff },
    .{ "dimgray", 0x696969 },           .{ "dimgrey", 0x696969 },              .{ "dodgerblue", 0x1e90ff },
    .{ "firebrick", 0xb22222 },         .{ "floralwhite", 0xfffaf0 },          .{ "forestgreen", 0x228b22 },
    .{ "fuchsia", 0xff00ff },           .{ "gainsboro", 0xdcdcdc },            .{ "ghostwhite", 0xf8f8ff },
    .{ "gold", 0xffd700 },              .{ "goldenrod", 0xdaa520 },            .{ "gray", 0x808080 },
    .{ "green", 0x008000 },             .{ "greenyellow", 0xadff2f },          .{ "grey", 0x808080 },
    .{ "honeydew", 0xf0fff0 },          .{ "hotpink", 0xff69b4 },              .{ "indianred", 0xcd5c5c },
    .{ "indigo", 0x4b0082 },            .{ "ivory", 0xfffff0 },                .{ "khaki", 0xf0e68c },
    .{ "lavender", 0xe6e6fa },          .{ "lavenderblush", 0xfff0f5 },        .{ "lawngreen", 0x7cfc00 },
    .{ "lemonchiffon", 0xfffacd },      .{ "lightblue", 0xadd8e6 },            .{ "lightcoral", 0xf08080 },
    .{ "lightcyan", 0xe0ffff },         .{ "lightgoldenrodyellow", 0xfafad2 }, .{ "lightgray", 0xd3d3d3 },
    .{ "lightgreen", 0x90ee90 },        .{ "lightgrey", 0xd3d3d3 },            .{ "lightpink", 0xffb6c1 },
    .{ "lightsalmon", 0xffa07a },       .{ "lightseagreen", 0x20b2aa },        .{ "lightskyblue", 0x87cefa },
    .{ "lightslategray", 0x778899 },    .{ "lightslategrey", 0x778899 },       .{ "lightsteelblue", 0xb0c4de },
    .{ "lightyellow", 0xffffe0 },       .{ "lime", 0x00ff00 },                 .{ "limegreen", 0x32cd32 },
    .{ "linen", 0xfaf0e6 },             .{ "magenta", 0xff00ff },              .{ "maroon", 0x800000 },
    .{ "mediumaquamarine", 0x66cdaa },  .{ "mediumblue", 0x0000cd },           .{ "mediumorchid", 0xba55d3 },
    .{ "mediumpurple", 0x9370db },      .{ "mediumseagreen", 0x3cb371 },       .{ "mediumslateblue", 0x7b68ee },
    .{ "mediumspringgreen", 0x00fa9a }, .{ "mediumturquoise", 0x48d1cc },      .{ "mediumvioletred", 0xc71585 },
    .{ "midnightblue", 0x191970 },      .{ "mintcream", 0xf5fffa },            .{ "mistyrose", 0xffe4e1 },
    .{ "moccasin", 0xffe4b5 },          .{ "navajowhite", 0xffdead },          .{ "navy", 0x000080 },
    .{ "oldlace", 0xfdf5e6 },           .{ "olive", 0x808000 },                .{ "olivedrab", 0x6b8e23 },
    .{ "orange", 0xffa500 },            .{ "orangered", 0xff4500 },            .{ "orchid", 0xda70d6 },
    .{ "palegoldenrod", 0xeee8aa },     .{ "palegreen", 0x98fb98 },            .{ "paleturquoise", 0xafeeee },
    .{ "palevioletred", 0xdb7093 },     .{ "papayawhip", 0xffefd5 },           .{ "peachpuff", 0xffdab9 },
    .{ "peru", 0xcd853f },              .{ "pink", 0xffc0cb },                 .{ "plum", 0xdda0dd },
    .{ "powderblue", 0xb0e0e6 },        .{ "purple", 0x800080 },               .{ "rebeccapurple", 0x663399 },
    .{ "red", 0xff0000 },               .{ "rosybrown", 0xbc8f8f },            .{ "royalblue", 0x4169e1 },
    .{ "saddlebrown", 0x8b4513 },       .{ "salmon", 0xfa8072 },               .{ "sandybrown", 0xf4a460 },
    .{ "seagreen", 0x2e8b57 },          .{ "seashell", 0xfff5ee },             .{ "sienna", 0xa0522d },
    .{ "silver", 0xc0c0c0 },            .{ "skyblue", 0x87ceeb },              .{ "slateblue", 0x6a5acd },
    .{ "slategray", 0x708090 },         .{ "slategrey", 0x708090 },            .{ "snow", 0xfffafa },
    .{ "springgreen", 0x00ff7f },       .{ "steelblue", 0x4682b4 },            .{ "tan", 0xd2b48c },
    .{ "teal", 0x008080 },              .{ "thistle", 0xd8bfd8 },              .{ "tomato", 0xff6347 },
    .{ "turquoise", 0x40e0d0 },         .{ "violet", 0xee82ee },               .{ "wheat", 0xf5deb3 },
    .{ "white", 0xffffff },             .{ "whitesmoke", 0xf5f5f5 },           .{ "yellow", 0xffff00 },
    .{ "yellowgreen", 0x9acd32 },
});

test "legacy colours, dimensions and font sizes" {
    const t = std.testing;
    try t.expectEqual(@as(?u32, 0xff0000), legacyColour("Red"));
    try t.expectEqual(@as(?u32, 0xc00000), legacyColour("chucknorris"));
    try t.expectEqual(@as(?u32, 0x00ff00), legacyColour("#0f0"));
    try t.expectEqual(@as(?u32, 0x0f0f0f), legacyColour("fff"));
    try t.expectEqual(@as(?u32, 0x123456), legacyColour(" #123456 "));
    try t.expectEqual(@as(?u32, null), legacyColour("transparent"));
    try t.expectEqual(@as(?u32, null), legacyColour(""));
    try t.expectEqual(Dimension{ .value = 50, .percent = true }, dimension("50.5%").?);
    try t.expectEqual(Dimension{ .value = 120, .percent = false }, dimension(" 120px").?);
    try t.expectEqual(@as(?Dimension, null), dimension("px"));
    try t.expectEqualStrings("x-large", legacyFontSize("+2").?);
    try t.expectEqualStrings("x-small", legacyFontSize("-7").?);
    try t.expectEqualStrings("xxx-large", legacyFontSize("9").?);
    try t.expectEqual(@as(?[]const u8, null), legacyFontSize("big"));
    // HTML's lists-styles test: start="10xyz" and value="10e10" are 10.
    try t.expectEqual(@as(?i64, 10), integer("10xyz"));
    try t.expectEqual(@as(?i64, 10), integer(" 10e10"));
    try t.expectEqual(@as(?i64, -3), integer("-3"));
    try t.expectEqual(@as(?i64, 4), integer("+4"));
    try t.expectEqual(@as(?i64, null), integer("x1"));
    try t.expectEqual(@as(?i64, null), integer("-"));
    try t.expectEqual(@as(i32, std.math.maxInt(i32)), clamp(integer("99999999999").? + 1));
}
