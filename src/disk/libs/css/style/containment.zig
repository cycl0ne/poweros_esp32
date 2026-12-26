// SPDX-License-Identifier: MIT
//! The containment group (css.library 1.15, E49): CSS Containment 2's
//! `contain`, `content-visibility` and `contain-intrinsic-width` and
//! `-height`, and CSS Containment 3's `container-type` and
//! `container-name` - what contains an element's layout and painting,
//! and what makes it a container that `@container` and the `cq` units
//! ask - worked out into `css.Containment`. The handlers are
//! computed.zig's slots', which read the values as the other groups' do.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// `contain`: `none`, `strict`, `content`, or its kinds together.
pub fn contain(b: *Builder, s: Source) Error!void {
    var bits: u32 = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        bits |= if (eql(word, "strict"))
            css.CSSCN_SIZE | css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT
        else if (eql(word, "content"))
            css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT
        else if (eql(word, "size"))
            css.CSSCN_SIZE
        else if (eql(word, "inline-size"))
            css.CSSCN_INLINE_SIZE
        else if (eql(word, "layout"))
            css.CSSCN_LAYOUT
        else if (eql(word, "style"))
            css.CSSCN_STYLE
        else if (eql(word, "paint"))
            css.CSSCN_PAINT
        else
            0;
    }
    b.containment.contain = bits;
}

/// `contain-intrinsic-width` (0) and `-height` (1): `auto` before
/// `none` or a length.
pub fn intrinsicInto(comptime index: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var size = css.IntrinsicSize{};
            for (s.matches) |m| {
                if (m.role != .leaf) continue;
                if (m.node.kind == .keyword) {
                    if (eql(m.node.text, "auto")) size.auto = true else size.none = true;
                    continue;
                }
                const env = b.environment();
                size.none = false;
                size.length = @floatCast(@max(try computed.pixels(b, s, m, &env), 0));
            }
            if (index == 0) b.containment.intrinsic_width = size else b.containment.intrinsic_height = size;
        }
    }.f;
}

/// `container-name`: `none`, or names, kept as written.
pub fn containerName(b: *Builder, s: Source) Error!void {
    var names: [32][*:0]const u8 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or n == names.len) continue;
        const t = computed.token(s, m);
        if (t.kind != .ident) continue;
        const word = s.values.string(t.value);
        if (m.node.kind == .keyword and eql(word, "none")) continue;
        names[n] = try computed.keep(b, word);
        n += 1;
    }
    b.containment.container_name_count = @intCast(n);
    b.containment.container_names = if (n == 0) null else try computed.keepSlice(b, [*:0]const u8, names[0..n]);
}

/// `scroll-marker-group` (CSS Overflow 5, 1.47): `none`, or `before` or
/// `after` and `links` or `tabs` (`links` where it names neither).
pub fn scrollMarkerGroup(b: *Builder, s: Source) Error!void {
    var group = css.ScrollMarkerGroup{};
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = m.node.text;
        if (eql(word, "before")) group.place = .before;
        if (eql(word, "after")) group.place = .after;
        if (eql(word, "tabs")) group.tabs = true;
    }
    b.containment.scroll_marker_group = group;
}

/// `scroll-target-group` (1.47): `none` or `auto`.
pub fn scrollTargetGroup(b: *Builder, s: Source) Error!void {
    b.containment.scroll_target_group_auto = false;
    for (s.matches) |m| {
        if (m.role == .leaf and m.node.kind == .keyword and eql(m.node.text, "auto")) b.containment.scroll_target_group_auto = true;
    }
}
