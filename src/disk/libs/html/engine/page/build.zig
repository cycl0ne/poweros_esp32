// SPDX-License-Identifier: MIT
//! A page's tree styled and made into boxes, in one walk (the plan's
//! §3.5, steps 1 and 2).
//!
//! **Styling.** Each element is handed to the cascade as the walk enters
//! it, described as `css.Element` has it (`walk.Describer`), with its
//! `style` attribute and its presentational hints (`hints.zig`) as
//! declarations, and left once what it holds is walked. Where the sheets
//! ask about what comes after an element (`:has()`), a first walk over
//! the whole tree answers that in each element's marks.
//!
//! **Boxes** (CSS Display 3, CSS 2's 9.2): an element gets the box its
//! `display` makes - none for `none`, and none of its own for
//! `contents`, its content going into the box above -; text a box of its
//! own in its parent's style; `<br>` a forced break; `::before` and
//! `::after` the boxes their `content` makes, a list item its marker.
//! A block inside an inline box splits the inline box around it, the
//! parts on either side its continuations. When a block's children are
//! all in, those that are inline beside blocks are wrapped in anonymous
//! blocks, so every block holds either blocks or lines; runs of nothing
//! but collapsible white space there are dropped.
//!
//! **Not yet** (later rows of the plan): tables, flex and grid are laid
//! out as blocks; a replaced element is a box of the size its style
//! gives; a shadow tree is not walked; `::first-line` and
//! `::first-letter` are not made.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("../tree.zig");
const walk = @import("../walk.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const hints_mod = @import("hints.zig");
const counters_mod = @import("counters.zig");

const Box = box_mod.Box;
const Node = tree.Node;

pub const Error = memory_mod.Error;

/// The deepest boxes nest. An element deeper has no box of its own,
/// what it holds going into the box above, as if it were `display:
/// contents` - as Blink's parser puts elements deeper than 512 beside
/// each other rather than inside -, so laying out never goes deeper.
pub const max_depth = 256;

/// An element the walk is in.
const Open = struct {
    node: *const Node,
    style: *const css.Style,
    /// Its box; null for one with none of its own.
    box: ?*Box,
    /// The box what it holds goes into.
    into: *Box,
    /// Its `::after`'s style, made as it was entered.
    after: ?*const css.Style = null,
    /// How deep it is among the elements, from 1.
    depth: u32,
};

pub const Builder = struct {
    memory: Memory,
    pool: *Pool,
    styler: seam.Styler,
    cascade: *css.Cascade,
    describer: walk.Describer,
    open: List(Open) = .{},
    counters: counters_mod.Counters,
    /// The boxes that nest: blocks and inline boxes above the one being
    /// filled.
    box_depth: u32 = 0,
    /// Quotes opened and not yet closed, for `open-quote`.
    quote_depth: u32 = 0,
    root: ?*Box = null,
    /// What the cascade was made with: it is reset with them after the
    /// first walk.
    settings: *const seam.Settings,

    pub fn init(memory: Memory, pool: *Pool, styler: seam.Styler, cascade: *css.Cascade, settings: *const seam.Settings, html_document: bool) Builder {
        return .{
            .memory = memory,
            .pool = pool,
            .styler = styler,
            .cascade = cascade,
            .settings = settings,
            .describer = .{ .memory = memory, .html_document = html_document },
            .counters = .{ .memory = memory },
        };
    }

    pub fn deinit(b: *Builder) void {
        b.describer.deinit();
        b.open.deinit(b.memory);
        b.counters.deinit();
    }

    /// The tree under `top` - a document's node - styled and made into
    /// boxes: its root element's box, or null where it has none.
    pub fn build(b: *Builder, top: *const Node) Error!?*Box {
        const s = b.styler;
        var marks: []u32 = &.{};
        defer b.memory.free(u32, marks);
        var words: u32 = 0;
        if (s.vtable.usesHas(s.context, b.cascade)) {
            words = s.vtable.markWords(s.context, b.cascade);
            marks = b.memory.alloc(u32, walk.countElements(top) * words) orelse return error.OutOfMemory;
            @memset(marks, 0);
            var w = try walk.Walk.init(b.memory, top);
            defer w.deinit();
            var order: usize = 0;
            while (try w.next()) |event| switch (event) {
                .enter => |e| {
                    const element = try b.describer.describe(e.node, e.place, marks[order * words ..].ptr);
                    order += 1;
                    if (!s.vtable.mark(s.context, b.cascade, &element)) return error.OutOfMemory;
                },
                .leave => s.vtable.leave(s.context, b.cascade),
                .text => {},
            };
            s.vtable.reset(s.context, b.cascade, b.settings);
        }

        var w = try walk.Walk.init(b.memory, top);
        defer w.deinit();
        w.with_text = true;
        var order: usize = 0;
        while (try w.next()) |event| switch (event) {
            .enter => |e| {
                const element_marks: ?[*]u32 = if (words > 0) marks[order * words ..].ptr else null;
                order += 1;
                if (!try b.enter(e.node, e.place, element_marks)) {
                    // No box: what it holds is not walked, and its marks
                    // are passed over.
                    w.skipChildren();
                    order += walk.countElements(e.node) - 1;
                    s.vtable.leave(s.context, b.cascade);
                }
            },
            .leave => try b.leave(),
            .text => |node| try b.text(node),
        };
        return b.root;
    }

    /// An element entered: styled, and given its box; false where it
    /// has none and what it holds is not walked.
    fn enter(b: *Builder, node: *const Node, place: walk.Place, marks: ?[*]u32) Error!bool {
        const s = b.styler;
        var element = try b.describer.describe(node, place, marks);
        var own: ?*css.Declarations = null;
        var hinted: ?*css.Declarations = null;
        defer {
            if (own) |d| s.vtable.disposeDeclarations(s.context, d);
            if (hinted) |d| s.vtable.disposeDeclarations(s.context, d);
        }
        if (tree.attributeValue(node, "style")) |declared| {
            if (node.space == tree.NS_HTML or node.space == tree.NS_SVG or node.space == tree.NS_MATHML) {
                own = s.vtable.parseDeclarations(s.context, declared);
                element.style = own;
            }
        }
        if (node.space == tree.NS_HTML) {
            var h = hints_mod.Hints{};
            hints_mod.of(node, &h);
            if (h.count > 0) {
                hinted = s.vtable.parseHints(s.context, h.items());
                element.hints = hinted;
            }
        }
        const style = s.vtable.style(s.context, b.cascade, &element) orelse return error.OutOfMemory;
        const display = style.box.display;
        if (display.box == .none) return false;
        const parent: ?*const Open = if (b.open.len > 0) &b.open.items()[b.open.len - 1] else null;
        if (parent == null and b.root != null) return false;
        const depth: u32 = if (parent) |p| p.depth + 1 else 1;
        try b.counters.apply(style.generated, depth, display.list_item and display.box != .contents);

        const tag = tree.tagIn(node);
        var made: ?*Box = null;
        if (display.box == .contents or b.box_depth >= max_depth) {
            made = null;
        } else if (tag == .br) {
            made = try b.newBox(.line_break, node, style);
        } else if (tag == .wbr) {
            made = try b.newBox(.text, node, style);
            made.?.text = "\u{200B}";
        } else {
            made = try b.newBox(kindOf(display), node, style);
            const box = made.?;
            if (box.kind == .inline_block) box.flags.flow_root = true;
            if (box.kind == .block and establishesFlowRoot(style, parent == null)) box.flags.flow_root = true;
            if (isReplaced(node)) {
                box.flags.replaced = true;
                if (box.kind == .@"inline") box.kind = .inline_block;
            }
            box.flags.list_item = display.list_item and box.kind != .@"inline";
            box.flags.root = parent == null;
            box.flags.hidden = style.text.visibility != .visible;
        }

        const into: *Box = if (made) |box| box else if (parent) |p| p.into else {
            // A root with no box of its own: nothing is drawn.
            return false;
        };
        if (made) |box| {
            if (parent) |p| try b.attach(p.into, box) else b.root = box;
        }
        // Its children are walked only where they make boxes: not those
        // of a replaced element, a `<br>`, an SVG or MathML root here.
        const walks_children = if (made) |box| !(box.flags.replaced or box.kind == .line_break or box.kind == .text) else true;

        if (!walks_children) {
            b.counters.leave(depth);
            return false;
        }
        var opened = Open{ .node = node, .style = style, .box = made, .into = into, .depth = depth };
        if (made) |box| {
            b.box_depth += 1;
            if (box.flags.list_item) try b.makeMarker(box, node);
        }
        if (s.vtable.stylePseudo(s.context, b.cascade, .before)) |before| try b.generate(into, node, before, .before, depth);
        opened.after = s.vtable.stylePseudo(s.context, b.cascade, .after);
        try b.open.append(b.memory, opened);
        return true;
    }

    /// The element last entered left: its `::after` made, its block's
    /// children put in order.
    fn leave(b: *Builder) Error!void {
        const s = b.styler;
        const top = b.open.pop().?;
        if (top.after) |after| try b.generate(top.into, top.node, after, .after, top.depth);
        s.vtable.leave(s.context, b.cascade);
        b.counters.leave(top.depth);
        if (top.box) |box| {
            b.box_depth -= 1;
            if (box.kind == .block or box.kind == .inline_block) try b.finish(box);
        }
    }

    fn text(b: *Builder, node: *const Node) Error!void {
        if (b.open.len == 0 or node.length == 0) return;
        const top = &b.open.items()[b.open.len - 1];
        const box = try b.newBox(.text, node, top.style);
        box.flags.anonymous = true;
        box.text = node.text.?[0..node.length];
        try b.attach(top.into, box);
    }

    fn newBox(b: *Builder, kind: box_mod.Kind, node: ?*const Node, style: *const css.Style) Error!*Box {
        const box = b.pool.create(Box) orelse return error.OutOfMemory;
        box.* = .{ .kind = kind, .node = node, .style = style };
        return box;
    }

    /// `child` put into `parent`; a block into an inline box splits the
    /// inline boxes it is in around it (CSS 2's 9.2.1.1), the block going
    /// into the block they are in, between their two parts, and what
    /// follows into the second parts.
    fn attach(b: *Builder, parent: *Box, child: *Box) Error!void {
        if (child.kind != .block or parent.kind != .@"inline") {
            parent.append(child);
            return;
        }
        var chain: [max_depth]*Box = undefined;
        var n: usize = 0;
        var at = parent;
        while (at.kind == .@"inline" and n < chain.len) : (at = at.parent.?) {
            chain[n] = at;
            n += 1;
        }
        const container = at;
        container.append(child);
        var into = container;
        var i = n;
        while (i > 0) {
            i -= 1;
            const first_part = chain[i];
            const second = b.pool.create(Box) orelse return error.OutOfMemory;
            second.* = .{ .kind = .@"inline", .node = first_part.node, .style = first_part.style, .flags = first_part.flags, .pseudo = first_part.pseudo };
            second.flags.split_start = true;
            first_part.flags.split_end = true;
            into.append(second);
            // The open elements whose content went into the first part
            // put theirs into the second from now on.
            for (b.open.items()) |*o| {
                if (o.into == first_part) o.into = second;
                if (o.box == first_part) o.box = second;
            }
            into = second;
        }
    }

    /// A block's children in order: inline ones beside blocks wrapped in
    /// anonymous blocks, white space alone between blocks dropped; a
    /// block of inline children alone holds lines.
    fn finish(b: *Builder, box: *Box) Error!void {
        var blocks = false;
        var inlines = false;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) blocks = true else inlines = true;
        }
        if (!blocks) {
            box.flags.lines = inlines;
            return;
        }
        if (!inlines) return;
        // Rebuilt: each run of inline children in an anonymous block,
        // unless it is white space alone.
        var at = box.first;
        box.first = null;
        box.last = null;
        while (at) |c| {
            if (c.kind == .block) {
                at = c.next;
                box.append(c);
                continue;
            }
            const run_start = c;
            var run_end = c;
            var only_space = isCollapsibleSpace(c);
            while (run_end.next) |n| {
                if (n.kind == .block) break;
                only_space = only_space and isCollapsibleSpace(n);
                run_end = n;
            }
            at = run_end.next;
            if (only_space) continue;
            const anonymous = try b.newBox(.block, null, box.style);
            anonymous.flags.anonymous = true;
            anonymous.flags.lines = true;
            var item: ?*Box = run_start;
            const stop = run_end.next;
            while (item != stop) {
                const it = item.?;
                item = it.next;
                anonymous.append(it);
            }
            box.append(anonymous);
        }
    }

    /// A list item's marker: its `::marker`'s content where it has one,
    /// else the counter in the item's `list-style-type`.
    fn makeMarker(b: *Builder, item: *Box, node: *const Node) Error!void {
        const s = b.styler;
        const style = s.vtable.stylePseudo(s.context, b.cascade, .marker) orelse item.style;
        var room: [128]u8 = undefined;
        var w = counters_mod.Writer{ .buffer = &room };
        switch (style.generated.content) {
            .none => return,
            .list => b.contentText(style, node, &w),
            .normal => {
                const list = style.list;
                if (list.list_style_type.kind == .none) return;
                const name = mem.span(list.list_style_type.name);
                if (list.list_style_type.kind == .string) {
                    w.write(name);
                } else {
                    counters_mod.marker(name, b.counters.value("list-item"), &w);
                }
            },
        }
        if (w.len == 0) return;
        const marker = try b.newBox(.@"inline", node, style);
        marker.pseudo = .marker;
        const run = try b.newBox(.text, node, style);
        run.flags.anonymous = true;
        run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
        marker.append(run);
        item.marker = marker;
        item.flags.marker_outside = item.style.list.list_style_position == .outside;
    }

    /// `::before` or `::after`: a box of the content its style makes,
    /// into `into`.
    fn generate(b: *Builder, into: *Box, node: *const Node, style: *const css.Style, which: box_mod.Pseudo, depth: u32) Error!void {
        if (style.generated.content != .list) return;
        const display = style.box.display;
        if (display.box == .none) return;
        try b.counters.apply(style.generated, depth + 1, false);
        defer b.counters.leave(depth);
        var room: [1024]u8 = undefined;
        var w = counters_mod.Writer{ .buffer = &room };
        b.contentText(style, node, &w);
        const box = try b.newBox(if (display.box == .contents) .@"inline" else kindOf(display), node, style);
        box.pseudo = which;
        if (box.kind == .inline_block) box.flags.flow_root = true;
        if (w.len > 0) {
            const run = try b.newBox(.text, node, style);
            run.flags.anonymous = true;
            run.text = (b.pool.dupeZ(w.written()) orelse return error.OutOfMemory)[0..w.len];
            run.pseudo = which;
            box.append(run);
        }
        try b.attach(into, box);
        if (box.kind == .block or box.kind == .inline_block) try b.finish(box);
    }

    /// What a `content` list says, as text: strings, attributes,
    /// counters and quotes; pictures are row 8's.
    fn contentText(b: *Builder, style: *const css.Style, node: *const Node, w: *counters_mod.Writer) void {
        const g = style.generated;
        const items = g.content_items orelse return;
        for (items[0..g.content_count]) |item| switch (item.kind) {
            .string => w.write(mem.span(item.text)),
            .attr => if (tree.attributeValue(node, mem.span(item.text))) |v| w.write(v),
            .counter => counters_mod.format(mem.span(item.style), b.counters.value(mem.span(item.text)), w),
            .counters => b.counters.writeAll(mem.span(item.text), mem.span(item.style), mem.span(item.separator), w),
            .open_quote => {
                w.write(quoteOf(style, b.quote_depth, true));
                b.quote_depth += 1;
            },
            .close_quote => {
                if (b.quote_depth == 0) continue;
                b.quote_depth -= 1;
                w.write(quoteOf(style, b.quote_depth, false));
            },
            .no_open_quote => b.quote_depth += 1,
            .no_close_quote => b.quote_depth -|= 1,
            .url => {},
        };
    }
};

/// The box a `display` makes.
fn kindOf(display: css.Display) box_mod.Kind {
    if (display.internal != .none) return .block;
    return switch (display.outside) {
        .block, .run_in => .block,
        .@"inline" => switch (display.inside) {
            .flow, .ruby, .math => .@"inline",
            else => .inline_block,
        },
    };
}

/// A block that begins a block formatting context: the root, a flow
/// root, a table, flex or grid laid out as a block for now, one whose
/// overflow is not visible.
fn establishesFlowRoot(style: *const css.Style, root: bool) bool {
    if (root) return true;
    const d = style.box.display;
    if (d.inside != .flow) return true;
    if (d.internal != .none) return true;
    return style.box.overflow_x != .visible or style.box.overflow_y != .visible;
}

/// The elements whose content is not laid out as boxes.
fn isReplaced(node: *const Node) bool {
    if (node.space == tree.NS_SVG) return tree.isNamed(node, tree.NS_SVG, "svg");
    return switch (tree.tagIn(node)) {
        .img, .video, .canvas, .iframe, .embed, .audio, .input, .select, .textarea, .meter, .progress => true,
        else => false,
    };
}

/// Whether a box is text of nothing but white space that collapses.
fn isCollapsibleSpace(box: *const Box) bool {
    if (box.kind != .text or box.pseudo != .none) return false;
    if (box.style.text.white_space_collapse != .collapse) return false;
    for (box.text) |c| switch (c) {
        ' ', '\t', '\n', '\r', '\x0C' => {},
        else => return false,
    };
    return true;
}

/// The quote of a level, as `quotes` gives it: its own list, or for
/// `auto` the English ones.
fn quoteOf(style: *const css.Style, depth: u32, open: bool) []const u8 {
    const q = style.text.quotes;
    switch (q.kind) {
        .none => return "",
        .list => {
            const strings = q.strings orelse return "";
            const pairs = q.count / 2;
            if (pairs == 0) return "";
            const level = @min(depth, pairs - 1);
            return mem.span(strings[level * 2 + @intFromBool(!open)]);
        },
        else => {
            const auto = [_][]const u8{ "\u{201C}", "\u{201D}", "\u{2018}", "\u{2019}" };
            const level: usize = @min(depth, 1);
            return auto[level * 2 + @intFromBool(!open)];
        },
    }
}
