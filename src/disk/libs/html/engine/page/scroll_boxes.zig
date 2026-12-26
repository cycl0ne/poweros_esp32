// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//! Scroll markers and scroll buttons (CSS Overflow 5's 3 and 4, as
//! Chrome 159 makes them; since 1.77, css.library 1.47).
//!
//! A scroll container whose `scroll-marker-group` is not `none` gets a
//! `::scroll-marker-group`: a block put beside it - before it, or after
//! it and its buttons -, a sibling of its box (a root's goes into the
//! root's box). Each element in it with a `::scroll-marker` whose
//! `content` is not `none` puts its marker into the group of the nearest
//! scroll container it is in whose containing block chain holds it; a
//! multi-column scroller's `::column::scroll-marker` makes one for each
//! of its columns. A marker is `:target-current` where its target is the
//! one its scroller is scrolled to (`update`).
//!
//! Any element with a `::scroll-button()` gets the button after its box,
//! in the order block-start, inline-start, inline-end, block-end; one is
//! `:disabled` where its scroller cannot be scrolled that way any more -
//! every one of an element that does not scroll.
//!
//! The builder asks the styles with the states the page found after it
//! was laid out last (`Marks`); the page laid out, they are found again
//! (`update`), and where any changed the page is styled again. A link of
//! a `scroll-target-group: auto` element (`<a href="#id">`) is
//! `:target-current` the same way, its target taken for a marker's.
//!
//! Clicking a marker scrolls its target into view; a button scrolls its
//! scroller by a page, as Blink's `ScrollableArea::PageStep` has it
//! (`press`).
//!
//! Markers and buttons take the focus as Chrome 159 gives it to them
//! (`Focus`): Tab goes through a scroller's markers - those in its
//! group, in their order - then its buttons not disabled, before the
//! scroller and what it holds (`stopsOf`); Space or Enter presses the
//! one with it. A press on a button gives it the focus; one on a marker
//! leaves the focus nowhere, Tab going on from its target. A button
//! that becomes disabled loses it.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const box_mod = @import("box.zig");
const build = @import("build.zig");
const position = @import("position.zig");
const page_mod = @import("page.zig");
const scrolling = @import("scrolling.zig");

const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = build.Error;
const Box = box_mod.Box;
const Node = tree.Node;
const Builder = build.Builder;
const Page = page_mod.Page;

/// A scroll button's `:disabled`, by its logical direction.
pub const block_start: u8 = 1;
pub const inline_start: u8 = 2;
pub const inline_end: u8 = 4;
pub const block_end: u8 = 8;
const all_ends: u8 = 0xF;

/// What the page found of an element after it was laid out: which of its
/// scroll buttons are disabled, whether its marker - or, a link, it - is
/// `:target-current`; a multi-column scroller's, how many columns it has
/// and which is scrolled to.
pub const Mark = struct {
    disabled: u8 = block_start | inline_start,
    current: bool = false,
    columns: u16 = 1,
    column: u16 = 0,
    /// A link of a `scroll-target-group: auto` element: its own state.
    link: bool = false,
};

pub const Marks = memory_mod.PointerMap(Mark);

/// An element the builder made scroll markers or buttons of, in the
/// order of the tree: one with buttons, one with a marker (`scroller`
/// the element whose group it is in), a multi-column scroller with
/// column markers, a link in a `scroll-target-group: auto` element
/// (`scroller` that element). `viewport`: the scroller is the root's,
/// the viewport scrolls.
pub const Subject = struct {
    node: *const Node,
    kind: Kind,
    scroller: ?*const Node = null,
    viewport: bool = false,
    /// What it was styled with.
    used: Mark = .{},
    /// An element's buttons made, by the bits of their `:disabled`.
    buttons: u8 = 0,
};

/// A scroll marker or button with the focus, or one Tab goes to: the
/// element it is of - a marker's target, a column marker's or a
/// button's scroller -, which it is, and a column marker's column.
pub const Focus = struct {
    node: *const Node,
    pseudo: box_mod.Pseudo,
    nth: u16 = 0,

    pub fn eql(a: Focus, z: Focus) bool {
        return a.node == z.node and a.pseudo == z.pseudo and a.nth == z.nth;
    }
};

/// The markers of `node`'s group and its buttons not disabled, in the
/// order Tab goes through them (Chrome 159's): its markers first,
/// wherever its group is, then its buttons.
pub fn stopsOf(page: *const Page, node: *const Node, out: *List(Focus)) Error!void {
    const m = page.memory;
    const subjects = page.scroll_subjects.items();
    for (subjects) |sub| {
        if (sub.scroller != node) continue;
        switch (sub.kind) {
            .marker => try out.append(m, .{ .node = sub.node, .pseudo = .scroll_marker }),
            .columns => {
                const count = if (page.scroll_marks.get(sub.node)) |mk| mk.columns else sub.used.columns;
                for (0..count) |i| try out.append(m, .{ .node = sub.node, .pseudo = .column_scroll_marker, .nth = @intCast(i) });
            },
            .buttons, .link => {},
        }
    }
    for (subjects) |sub| {
        if (sub.kind != .buttons or sub.node != node) continue;
        const off = if (page.scroll_marks.get(node)) |mk| mk.disabled else sub.used.disabled;
        for (button_boxes, 0..) |p, i| {
            const bit = @as(u8, 1) << @intCast(i);
            if (sub.buttons & bit != 0 and off & bit == 0) try out.append(m, .{ .node = node, .pseudo = p });
        }
    }
}

/// Where among its scroller's stops `f` is: its markers first, then
/// its buttons in `button_boxes`' order.
pub fn stopRank(f: Focus) u8 {
    for (button_boxes, 0..) |p, i| {
        if (p == f.pseudo) return @intCast(i + 1);
    }
    return 0;
}

/// The marker or button `box` is, as the focus keeps it.
pub fn focusOf(box: *const Box) ?Focus {
    const node = box.node orelse return null;
    if (!box.pseudo.scrollPressed()) return null;
    return .{ .node = node, .pseudo = box.pseudo, .nth = if (box.pseudo == .column_scroll_marker) columnIndex(box) else 0 };
}

/// Whether the marker or button the builder is styling - `pseudo` of
/// `node`, a column marker's `nth` - has the focus: the states its
/// style is asked with, the element's own taken away.
fn focusState(b: *const Builder, element: *css.Element, node: *const Node, pseudo: box_mod.Pseudo, nth: u16) void {
    const me: Focus = .{ .node = node, .pseudo = pseudo, .nth = nth };
    const has = if (b.scroll_focus) |f| f.eql(me) else false;
    element.state.focus = has;
    element.state.focus_visible = has and b.scroll_focus_shown;
    element.state.hover = if (b.scroll_hover) |f| f.eql(me) else false;
    element.state.active = if (b.scroll_active) |f| f.eql(me) else false;
}

pub const Kind = enum(u8) { buttons, marker, columns, link };

/// An open element's: its group, made as it was entered, and its
/// buttons' styles, made while the cascade had it.
pub const Opened = struct {
    group: ?*Box = null,
    after: bool = false,
    root: bool = false,
    buttons: [4]?*const css.Style = .{ null, null, null, null },

    pub fn any(o: *const Opened) bool {
        if (o.group != null) return true;
        for (o.buttons) |st| if (st != null) return true;
        return false;
    }
};

const button_pseudos = [4]css.Pseudo{ .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end };
const button_boxes = [4]box_mod.Pseudo{ .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end };

fn markOf(b: *const Builder, node: *const Node) ?Mark {
    const marks = b.scroll_marks orelse return null;
    const m = marks.get(node) orelse return null;
    return m.*;
}

fn record(b: *Builder, subject: Subject) Error!void {
    const list = b.scroll_subjects orelse return;
    try list.append(b.memory, subject);
}

/// The element entered last (`node`, `element` as the cascade has it,
/// its box `made`): its `::scroll-marker`, into the group of the scroll
/// container it is in; a link in a `scroll-target-group: auto` element
/// kept.
pub fn markerOf(b: *Builder, node: *const Node, element: *css.Element, made: ?*Box, depth: u32) Error!void {
    const open = b.open.items();
    if (tree.isHtml(node, .a)) try linkOf(b, node);
    const box = made orelse return;
    if (b.scroll_groups == 0) return;
    const at = groupFor(b, box.out, open.len) orelse return;
    const o = &open[at];
    const group = o.scroll.group.?;
    const s = b.styler;
    const was = element.state;
    defer element.state = was;
    const current = if (markOf(b, node)) |m| m.current else false;
    element.state.target_current = current;
    focusState(b, element, node, .scroll_marker, 0);
    const st = try laidIn(b, group, s.vtable.stylePseudo(s.context, b.cascade, .scroll_marker) orelse return);
    b.aside = true;
    defer b.aside = false;
    const marker = (try b.generated(group, node, st, null, .scroll_marker, depth)) orelse return;
    _ = marker;
    try record(b, .{ .node = node, .kind = .marker, .scroller = o.node, .viewport = o.scroll.root, .used = .{ .current = current } });
}

/// A link to a fragment in a `scroll-target-group: auto` element: kept,
/// its `:target-current` to be found.
fn linkOf(b: *Builder, node: *const Node) Error!void {
    const href = tree.attributeValue(node, "href") orelse return;
    if (href.len < 2 or href[0] != '#') return;
    const open = b.open.items();
    var i = open.len;
    while (i > 0) {
        i -= 1;
        if (!open[i].style.containment.scroll_target_group_auto) continue;
        const current = if (markOf(b, node)) |m| m.current else false;
        return record(b, .{ .node = node, .kind = .link, .scroller = open[i].node, .used = .{ .current = current } });
    }
}

/// A marker's or a button's style as the box it goes into lays it out:
/// blockified in a flex or grid container, as its layout parent there
/// (CSS Display 3's 2.7) - the cascade styled it by the element it is
/// of.
fn laidIn(b: *Builder, into: *const Box, style: *const css.Style) Error!*const css.Style {
    const p = into.style.box.display;
    if (p.box != .normal or p.internal != .none or (p.inside != .flex and p.inside != .grid)) return style;
    const d = style.box.display;
    if (d.box != .normal or d.outside == .block and d.internal == .none) return style;
    var out = d;
    if (d.internal != .none) {
        out = .{ .outside = .block, .inside = .flow, .list_item = d.list_item, .box = d.box };
    } else {
        out.outside = .block;
        if (out.inside == .flow_root) out.inside = .flow;
    }
    const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
    const group = b.pool.create(css.Box) orelse return error.OutOfMemory;
    group.* = style.box.*;
    group.display = out;
    own.* = style.*;
    own.box = group;
    return own;
}

/// A group's style with its layout contained, whatever its `contain`
/// says, and its size where it is in the flow - one positioned
/// absolutely or fixed is sized by what it holds -, as Chrome 159 has
/// it (its computed `contain` "size layout", "layout" when positioned
/// so): a page's `contain: none` takes neither away.
fn contained(b: *Builder, style: *const css.Style) Error!*const css.Style {
    const out = style.layout.position == .absolute or style.layout.position == .fixed;
    const want = css.CSSCN_LAYOUT | if (out) 0 else css.CSSCN_SIZE;
    const has = style.containment.contain;
    const now = if (out) has & ~(css.CSSCN_SIZE | css.CSSCN_INLINE_SIZE) | want else has | want;
    if (now == has) return style;
    const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
    const c = b.pool.create(css.Containment) orelse return error.OutOfMemory;
    c.* = style.containment.*;
    c.contain = now;
    own.* = style.*;
    own.containment = c;
    return own;
}

/// The open element below `below` whose group a box of `out` puts its
/// marker into: the nearest scroll container with a group whose
/// containing block chain holds it - one positioned absolutely, in a
/// positioned box or one holding those `fixed`; one `fixed`, in one
/// holding those.
fn groupFor(b: *const Builder, out: box_mod.Out, below: usize) ?usize {
    const open = b.open.items();
    var pending: box_mod.Out = switch (out) {
        .absolute, .fixed => out,
        else => .none,
    };
    var i = below;
    while (i > 0) {
        i -= 1;
        const o = &open[i];
        const holds = if (o.box) |ob| switch (pending) {
            .absolute => ob.flags.positioned or position.holdsFixed(ob),
            .fixed => position.holdsFixed(ob),
            else => true,
        } else pending == .none;
        if (o.scroll.group != null and (holds or o.scroll.root)) return i;
        if (holds) pending = .none;
        // Out of flow itself: what holds it is further up.
        if (o.box) |ob| switch (ob.out) {
            .absolute, .fixed => pending = ob.out,
            else => {},
        };
    }
    return null;
}

/// The element entered last, its box made (`outer` the one in the flow,
/// a table's wrapper): its group made, before its box where it is
/// `before`; its columns' markers; its buttons' styles, each with the
/// `:disabled` the page found for it.
pub fn entered(b: *Builder, so: *Opened, node: *const Node, element: *css.Element, style: *const css.Style, made: ?*Box, outer: ?*Box, root: bool) Error!void {
    const s = b.styler;
    so.root = root;
    const scrolls = if (made) |box| box.flags.scrolls or root else false;
    const place = style.containment.scroll_marker_group.place;
    if (place != .none and scrolls) group: {
        const gs = try contained(b, s.vtable.stylePseudo(s.context, b.cascade, .scroll_marker_group) orelse break :group);
        const display = gs.box.display;
        if (display.box == .none) break :group;
        const group = try b.newBox(if (display.box == .contents) .block else build.kindOf(display), node, gs);
        group.pseudo = .scroll_marker_group;
        if (display.box != .contents) group.part = build.partOf(display);
        // Its size and layout contained (the UA sheet's `contain`): a
        // formatting context of its own.
        if (group.part == .none) group.flags.flow_root = true;
        const host = if (root) made.? else (outer orelse made.?);
        build.placeOutOfFlow(group, gs, if (root) style else if (host.parent) |p| p.style else style, true);
        if (place == .before) {
            if (root) {
                made.?.append(group);
            } else if (host.parent) |p| {
                p.insertBefore(group, host);
            } else break :group;
        }
        so.group = group;
        so.after = place == .after;
        b.scroll_groups += 1;
    }
    // A multi-column scroller's markers of its columns, as many as it had
    // when it was laid out last.
    if (made) |box| if (box.flags.multicol and scrolls) columns: {
        // Into its own group, else the one it would put its own marker
        // into.
        var group: *Box = undefined;
        var owner = node;
        var owner_root = root;
        if (so.group) |g| {
            group = g;
        } else {
            const at = groupFor(b, box.out, b.open.len) orelse break :columns;
            const o = &b.open.items()[at];
            group = o.scroll.group.?;
            owner = o.node;
            owner_root = o.scroll.root;
        }
        const m = markOf(b, node) orelse Mark{};
        const was = element.state;
        defer element.state = was;
        b.aside = true;
        defer b.aside = false;
        var made_any = false;
        for (0..m.columns) |i| {
            element.state.target_current = m.column == i;
            focusState(b, element, node, .column_scroll_marker, @intCast(i));
            const st = try laidIn(b, group, s.vtable.stylePseudo(s.context, b.cascade, .column_scroll_marker) orelse break);
            if (try b.generated(group, node, st, null, .column_scroll_marker, @intCast(b.open.len + 1)) != null) made_any = true;
        }
        if (made_any or m.columns > 0) try record(b, .{ .node = node, .kind = .columns, .scroller = owner, .viewport = owner_root, .used = m });
    };
    // Its buttons' styles, each with its own `:disabled`.
    const m = markOf(b, node) orelse Mark{ .disabled = if (scrolls) block_start | inline_start else all_ends };
    const was = element.state;
    defer element.state = was;
    var shown: u8 = 0;
    for (button_pseudos, 0..) |p, i| {
        const off = m.disabled & (@as(u8, 1) << @intCast(i)) != 0;
        element.state.disabled = off;
        element.state.enabled = !off;
        focusState(b, element, node, button_boxes[i], 0);
        so.buttons[i] = s.vtable.stylePseudo(s.context, b.cascade, p);
        if (so.buttons[i]) |st| {
            if (st.generated.content == .list and st.box.display.box != .none) shown |= @as(u8, 1) << @intCast(i) else so.buttons[i] = null;
        }
    }
    if (shown != 0) try record(b, .{ .node = node, .kind = .buttons, .scroller = node, .viewport = root, .used = m, .buttons = shown });
}

/// An element left (`box` its own, `into` where its parent's content
/// goes): its buttons after it, then its group where it is `after`; its
/// group's content put in order.
pub fn left(b: *Builder, so: *const Opened, node: *const Node, depth: u32, box: ?*Box, into: ?*Box) Error!void {
    const to: ?*Box = if (so.root) box else into;
    if (to) |parent| {
        for (so.buttons, 0..) |maybe, i| {
            const st = try laidIn(b, parent, maybe orelse continue);
            const button = (try b.generated(parent, node, st, null, button_boxes[i], depth)) orelse continue;
            // Drawn as a `<button>` is where its look is the UA's.
            button.field = .button;
            button.flags.flow_root = true;
        }
    }
    const group = so.group orelse return;
    b.scroll_groups -= 1;
    if (so.after) {
        if (to) |parent| {
            try b.attach(parent, group);
            try b.placed(group);
        }
    }
    try b.finish(group);
}

// --- After layout -------------------------------------------------------------

/// The page laid out: its buttons' ends and its markers' targets found
/// again; whether any changed from what it was styled with, the page then
/// to be styled again.
pub fn update(page: *Page) Error!bool {
    const subjects = page.scroll_subjects.items();
    if (subjects.len == 0) {
        page.scroll_marks.clear();
        return false;
    }
    const m = page.memory;
    var marks: Marks = .{};
    defer marks.deinit(m);
    // Asked while the page settles, its boxes laid out but not yet
    // painted: where its elements are is known.
    const laid = page.laid;
    page.laid = true;
    defer page.laid = laid;
    // The page as large as its root's box is now: the viewport's
    // scroll range (`Page.layOut` sets it once it settles).
    const size = [2]i32{ page.width, page.height };
    defer {
        page.width = size[0];
        page.height = size[1];
    }
    if (page.root) |root| {
        page.width = @max(page.width, root.x +| root.width +| root.margin[box_mod.right]);
        page.height = @max(page.height, root.y +| root.height +| root.margin[box_mod.bottom]);
    }
    for (subjects) |sub| switch (sub.kind) {
        .buttons => {
            const mk = try slot(&marks, m, sub.node);
            mk.disabled = disabledOf(page, sub);
        },
        .columns => try columnsOf(page, &marks, sub),
        .marker, .link => {},
    };
    for (subjects, 0..) |sub, i| {
        if (sub.kind != .marker and sub.kind != .link) continue;
        const first = for (subjects[0..i]) |o| {
            if (o.kind == sub.kind and o.scroller == sub.scroller) break false;
        } else true;
        if (first) try choose(page, &marks, subjects[i..], sub);
    }
    var changed = false;
    for (subjects) |sub| {
        const now: Mark = if (marks.get(sub.node)) |mk| mk.* else .{ .disabled = all_ends };
        const had = sub.used;
        const same = switch (sub.kind) {
            .buttons => now.disabled == had.disabled,
            .marker, .link => now.current == had.current,
            .columns => now.columns == had.columns and now.column == had.column,
        };
        if (!same) changed = true;
    }
    // The focus lost by a button now disabled, or a marker or button
    // gone, as Chrome 159 drops it.
    if (page.scroll_focus) |f| {
        const kept = for (subjects) |sub| {
            if (sub.node != f.node) continue;
            switch (f.pseudo) {
                .scroll_marker => if (sub.kind == .marker) break true,
                .column_scroll_marker => if (sub.kind == .columns) {
                    const count = if (marks.get(sub.node)) |mk| mk.columns else 1;
                    break f.nth < count;
                },
                else => if (sub.kind == .buttons) {
                    const bit = buttonBit(f.pseudo);
                    const off = if (marks.get(sub.node)) |mk| mk.disabled else all_ends;
                    break sub.buttons & bit != 0 and off & bit == 0;
                },
            }
        } else false;
        if (!kept) {
            page.scroll_focus = null;
            if (buttonBit(f.pseudo) != 0) page.tab_ghost = f;
            changed = true;
        }
    }
    // Kept for the next styling whatever it is: a build with no marks
    // yet asked its defaults.
    std.mem.swap(Marks, &marks, &page.scroll_marks);
    return changed;
}

fn slot(marks: *Marks, m: Memory, node: *const Node) Error!*Mark {
    if (marks.get(node)) |mk| return mk;
    try marks.put(m, node, .{ .disabled = 0 });
    return marks.get(node).?;
}

/// The scroller of a subject: the viewport for the root's.
fn scrollerFor(page: *Page, node: ?*const Node, viewport: bool) ?scrolling.Scroller {
    return scrolling.scrollerOf(page, if (viewport) null else node);
}

/// Which way a scroller cannot be scrolled any more, by its writing
/// mode's directions: all where the element does not scroll.
fn disabledOf(page: *Page, sub: Subject) u8 {
    const sc = scrollerFor(page, sub.node, sub.viewport) orelse return all_ends;
    const style = if (sub.viewport) (scrolling.styleOf(page, sub.node) orelse sc.style) else sc.style;
    const left_end = sc.at[0] <= 0;
    const right_end = sc.at[0] >= sc.most[0];
    const top_end = sc.at[1] <= 0;
    const bottom_end = sc.at[1] >= sc.most[1];
    const rtl = style.text.direction == .rtl;
    var bs: bool = undefined;
    var be: bool = undefined;
    var is: bool = undefined;
    var ie: bool = undefined;
    switch (style.text.writing_mode) {
        .horizontal_tb => {
            bs = top_end;
            be = bottom_end;
            is = if (rtl) right_end else left_end;
            ie = if (rtl) left_end else right_end;
        },
        .vertical_rl, .sideways_rl => {
            bs = right_end;
            be = left_end;
            is = if (rtl) bottom_end else top_end;
            ie = if (rtl) top_end else bottom_end;
        },
        .vertical_lr, .sideways_lr => {
            // A sideways-lr line runs up.
            const up = rtl != (style.text.writing_mode == .sideways_lr);
            bs = left_end;
            be = right_end;
            is = if (up) bottom_end else top_end;
            ie = if (up) top_end else bottom_end;
        },
    }
    var d: u8 = 0;
    if (bs) d |= block_start;
    if (is) d |= inline_start;
    if (ie) d |= inline_end;
    if (be) d |= block_end;
    return d;
}

/// Which of the candidates still `in` stay in along an axis, as Blink's
/// ScrollMarkerChooser picks them (Chrome 159, measured on probe pages):
/// each at the scroll position that brings its start to the scrollport's
/// start; those within an eighth of the scrollport of an end of the range
/// - or past it - spread linearly over that eighth, so that each can be
/// scrolled to; then the last at or before the scroll position, or the
/// first after it within half the scrollport where that is nearer.
fn chooseAxis(items: []Candidate, sc: scrolling.Scroller, axis: usize) void {
    const most: f64 = @floatFromInt(sc.most[axis]);
    if (most <= 0) return;
    const port: f64 = @floatFromInt(sc.port[axis]);
    const reserved = port / 8;
    var min_c: ?f64 = null;
    var max_c: ?f64 = null;
    for (items) |*c| {
        if (!c.in) continue;
        c.pos = @floatFromInt(@as(i64, c.at[axis]) - sc.origin[axis]);
        min_c = @min(min_c orelse c.pos, c.pos);
        max_c = @max(max_c orelse c.pos, c.pos);
    }
    const lo = min_c orelse return;
    const hi = max_c.?;
    const after_start = most - reserved;
    for (items) |*c| {
        if (!c.in) continue;
        if (c.pos < reserved) {
            c.pos = (c.pos - lo) / (reserved - lo) * reserved;
        } else if (c.pos > after_start) {
            c.pos = (c.pos - after_start) / (hi - after_start) * reserved + after_start;
        }
    }
    const intended: f64 = @floatFromInt(sc.at[axis]);
    var before: ?f64 = null;
    var after: ?f64 = null;
    for (items) |c| {
        if (!c.in) continue;
        if (c.pos <= intended) {
            before = @max(before orelse c.pos, c.pos);
        } else if (c.pos < intended + port / 2) {
            after = @min(after orelse c.pos, c.pos);
        }
    }
    if (before == null) before = lo_pos: {
        var least: ?f64 = null;
        for (items) |c| if (c.in) {
            least = @min(least orelse c.pos, c.pos);
        };
        break :lo_pos least;
    };
    const want = if (after) |a| (if (a - intended < intended - before.?) a else before.?) else before.?;
    for (items) |*c| {
        if (c.in and c.pos != want) c.in = false;
    }
}

fn blockAxis(style: *const css.Style) usize {
    return if (style.text.writing_mode == .horizontal_tb) 1 else 0;
}

/// A multi-column scroller's columns, and the one scrolled to.
fn columnsOf(page: *Page, marks: *Marks, sub: Subject) Error!void {
    const mk = try slot(marks, page.memory, sub.node);
    const root = page.root orelse return;
    const box = page_mod.scrollerOf(root, sub.node) orelse return;
    const mc = box.multicol orelse return;
    var count: u16 = 0;
    for (mc.pieces) |p| {
        if (p.height != 0) count +|= 1;
    }
    mk.columns = @max(count, 1);
    const sc = scrolling.scrollerOf(page, sub.node) orelse return;
    const axis: usize = 1 - blockAxis(sc.style);
    // Its columns' starts from the first's, as its scroll positions.
    var pieces: [32]Candidate = undefined;
    var n: usize = 0;
    var first: ?[2]i64 = null;
    for (mc.pieces) |p| {
        if (p.height == 0) continue;
        if (n == pieces.len) break;
        const f = first orelse [2]i64{ p.left, p.top };
        first = f;
        pieces[n] = .{ .node = sub.node, .target = sub.node, .at = .{
            @intCast(p.left - f[0] + sc.origin[0]),
            @intCast(p.top - f[1] + sc.origin[1]),
        } };
        n += 1;
    }
    if (n == 0) return;
    chooseAxis(pieces[0..n], sc, axis);
    var i: u16 = 0;
    mk.column = 0;
    for (pieces[0..n]) |c| {
        if (c.in) mk.column = i;
        i += 1;
    }
}

/// The marker of `first`'s scroller - or link of its group - that is
/// `:target-current`: the one whose target is where it is scrolled to,
/// block axis first, then inline (`chooseAxis`).
fn choose(page: *Page, marks: *Marks, rest: []const Subject, first: Subject) Error!void {
    const m = page.memory;
    var targets: List(Candidate) = .{};
    defer targets.deinit(m);
    for (rest) |sub| {
        if (sub.kind != first.kind or sub.scroller != first.scroller) continue;
        const target: *const Node = if (sub.kind == .link) (linkTarget(page, sub.node) orelse continue) else sub.node;
        const r = page.nodeBox(target) orelse continue;
        try targets.append(m, .{ .node = sub.node, .target = target, .at = .{ r.x, r.y } });
        (try slot(marks, m, sub.node)).link = sub.kind == .link;
    }
    if (targets.len == 0) return;
    const sc: scrolling.Scroller = if (first.kind == .link)
        (linksScroller(page, targets.items()) orelse return)
    else
        (scrollerFor(page, first.scroller, first.viewport) orelse return);
    const block = blockAxis(sc.style);
    const axes = [2]usize{ block, 1 - block };
    const items = targets.items();
    for (items) |*c| c.in = true;
    chooseAxis(items, sc, axes[0]);
    var kept: usize = 0;
    for (items) |c| {
        if (c.in) kept += 1;
    }
    if (kept == 0) {
        for (items) |*c| c.in = true;
    }
    if (kept != 1) chooseAxis(items, sc, axes[1]);
    // The last of those alike, as Blink takes it.
    var pick: ?usize = null;
    for (items, 0..) |c, k| {
        if (c.in) pick = k;
    }
    if (pick) |k| (try slot(marks, m, items[k].node)).current = true;
}

const Candidate = struct { node: *const Node, target: *const Node, at: [2]i32, in: bool = true, pos: f64 = 0 };

/// A link's target: the element its `href`'s fragment names.
fn linkTarget(page: *Page, node: *const Node) ?*const Node {
    const href = tree.attributeValue(node, "href") orelse return null;
    if (href.len < 2 or href[0] != '#') return null;
    return tree.findId(page.document.node, href[1..]);
}

/// The scroller a group's links' targets are in: the nearest that holds
/// them all, the viewport where none does.
fn linksScroller(page: *Page, items: []const Candidate) ?scrolling.Scroller {
    const root = page.root orelse return null;
    var at = flat.parentOf(items[0].target);
    while (at) |a| : (at = flat.parentOf(a)) {
        if (a.kind != tree.ELEMENT) continue;
        if (a.parent != null and a.parent.?.kind != tree.ELEMENT) break;
        const box = page_mod.scrollerOf(root, a) orelse continue;
        _ = box;
        const all = for (items[1..]) |c| {
            if (!flat.isInclusiveAncestor(a, c.target)) break false;
        } else true;
        if (all) return scrolling.scrollerOf(page, a);
    }
    return scrolling.scrollerOf(page, null);
}

// --- A press ------------------------------------------------------------------------

/// A press on a scroll marker or button (`Box.Pseudo.scrollPressed`):
/// a marker's target scrolled into view as a fragment is gone to - by
/// its `scroll-snap-align` and `scroll-margin` (`scrolling.reveal`) -, a
/// column's marker its scroller to its column's start, a button its
/// scroller by a page its way: 87.5 % of its scrollport, as Blink's
/// `ScrollableArea::PageStep` has it. Whether anything moved.
pub fn press(page: *Page, box: *const Box) Error!bool {
    return pressFocus(page, focusOf(box) orelse return false);
}

/// A column marker's place among its scroller's.
fn columnIndex(box: *const Box) u16 {
    var index: u16 = 0;
    var at = if (box.parent) |g| g.first else null;
    while (at) |p| : (at = p.next) {
        if (p == box) break;
        if (p.pseudo == .column_scroll_marker and p.node == box.node) index +|= 1;
    }
    return index;
}

/// The bit of a button's `:disabled`.
fn buttonBit(pseudo: box_mod.Pseudo) u8 {
    for (button_boxes, 0..) |p, i| {
        if (p == pseudo) return @as(u8, 1) << @intCast(i);
    }
    return 0;
}

/// `press` by the marker or button the focus keeps (`Focus`): Space or
/// Enter on one.
pub fn pressFocus(page: *Page, f: Focus) Error!bool {
    const node = f.node;
    switch (f.pseudo) {
        .scroll_marker => return (try scrolling.reveal(page, node)) != null,
        .column_scroll_marker => {
            const index: usize = f.nth;
            const root = page.root orelse return false;
            const scroller = page_mod.scrollerOf(root, node) orelse return false;
            const mc = scroller.multicol orelse return false;
            const sc = scrolling.scrollerOf(page, node) orelse return false;
            const axis: usize = 1 - blockAxis(sc.style);
            var first: ?i32 = null;
            var i: usize = 0;
            for (mc.pieces) |p| {
                if (p.height == 0) continue;
                const start = if (axis == 0) p.left else p.top;
                if (first == null) first = start;
                if (i == index) {
                    var to = sc.at;
                    to[axis] = std.math.clamp(start -| first.?, 0, sc.most[axis]);
                    return (try page.scrollNode(node, to[0], to[1])) != null;
                }
                i += 1;
            }
            return false;
        },
        .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => {
            const viewport = if (node.parent) |p| p.kind != tree.ELEMENT else false;
            const sc = scrollerFor(page, node, viewport) orelse return false;
            const style = if (viewport) (scrolling.styleOf(page, node) orelse sc.style) else sc.style;
            const block = blockAxis(style);
            const inline_axis = f.pseudo == .scroll_button_inline_start or f.pseudo == .scroll_button_inline_end;
            const axis = if (inline_axis) 1 - block else block;
            const forward = f.pseudo == .scroll_button_inline_end or f.pseudo == .scroll_button_block_end;
            // Which way the axis runs: a block axis from the right in
            // `vertical-rl`, an inline axis from the end under `rtl`
            // (or up in a sideways-lr line).
            const flipped = if (inline_axis)
                (style.text.direction == .rtl) != (style.text.writing_mode == .sideways_lr)
            else
                style.text.writing_mode == .vertical_rl or style.text.writing_mode == .sideways_rl;
            const step: i32 = @intCast(@divTrunc(@as(i64, sc.port[axis]) * 7, 8));
            const down = forward != flipped;
            var to = sc.at;
            to[axis] = std.math.clamp(if (down) sc.at[axis] +| step else sc.at[axis] -| step, 0, sc.most[axis]);
            if (to[axis] == sc.at[axis]) return false;
            return (try page.scrollNode(if (viewport) null else node, to[0], to[1])) != null;
        },
        else => return false,
    }
}
