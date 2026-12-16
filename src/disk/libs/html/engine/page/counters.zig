// SPDX-License-Identifier: MIT
//! CSS counters as the walk meets them (CSS Lists 3): each element's
//! `counter-reset` makes counters, its `counter-increment` and
//! `counter-set` change them, and a list item steps `list-item` by one
//! where it names no step of its own - down, in a reversed list. A
//! counter an element makes is seen by it, by what it holds and by its
//! siblings after it, so it is kept until the walk leaves the element's
//! parent. A reversed counter made with no value starts where the
//! elements after it make it start, known once the walk has passed
//! them: a text that read it before is written again then
//! (`View.waits`). Inside an element with style containment (CSS
//! Contain 2's 3.3) what steps or sets a counter steps or sets one made
//! inside it - a new one where there is none -; the counters outside
//! are read there still.
//!
//! And the counter styles a counter is written in (CSS Counter Styles
//! 3): since 1.71 the style css.library 1.41 answers for a name
//! (`CounterStyle`, `css.CounterStyle`) - a page's `@counter-style`, a
//! predefined style, a `symbols()` -, written here by its system's
//! algorithm (§3.1, and §7's for the Chinese, Korean and Ethiopic
//! longhand styles, as Blink writes them), its range, negative sign,
//! pad and fallbacks; the prefix and suffix about a marker's alone.
//! With an older css.library, or a styler that cannot tell, the styles
//! this module knows its own (`builtinFormat`); a name nothing defines
//! is `decimal`, as CSS says.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const seam = @import("seam.zig");
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;

pub const Error = memory_mod.Error;

/// A counter as the walk keeps it.
pub const Counter = struct {
    name: []const u8,
    value: i32,
    /// The depth of the element that made it: it is given up when the
    /// walk leaves that element's parent.
    depth: u32,
    /// Made by `reversed()`: a list item steps it down, not up.
    reversed: bool = false,
    /// Made by `reversed()` with no value: its value is `value` and the
    /// start counted for it (`Start`), until a value is set.
    start: ?u32 = null,
};

/// The start of a reversed counter made with no value, as CSS Lists 3
/// counts it: each element that steps or sets the counter, from the one
/// that made it on, adds its step negated - the first one's twice - and
/// the first that sets it adds the value it sets and ends the count. A
/// reversed list of three items starts at 4, and its first item is 3.
pub const Start = struct {
    value: i32 = 0,
    first: bool = true,
    /// Counted to its end: a value set, or the counter's scope left.
    known: bool = false,
};

/// What one element does to a start still counted.
const Touch = struct {
    start: u32,
    step: i32 = 0,
    set: ?i32 = null,
};

/// Where style containment begins: the element's depth, and how many
/// counters there were as it was entered - made outside it.
const Floor = struct {
    depth: u32,
    at: usize,
};

pub const Counters = struct {
    memory: Memory,
    /// Where the styles the counters are written in are looked up.
    styles: Styles = .{},
    list: List(Counter) = .{},
    starts: List(Start) = .{},
    touched: List(Touch) = .{},
    floors: List(Floor) = .{},

    pub fn deinit(c: *Counters) void {
        c.list.deinit(c.memory);
        c.starts.deinit(c.memory);
        c.touched.deinit(c.memory);
        c.floors.deinit(c.memory);
    }

    /// An element at `depth` with style containment, its own counters
    /// applied: what it holds steps and sets only the counters made in
    /// it (CSS Contain 2's 3.3).
    pub fn contain(c: *Counters, depth: u32) Error!void {
        try c.floors.append(c.memory, .{ .depth = depth, .at = c.list.len });
    }

    /// The element at `depth` left: its containment, and that of those
    /// in it, ends.
    pub fn uncontain(c: *Counters, depth: u32) void {
        while (c.floors.len > 0 and c.floors.items()[c.floors.len - 1].depth >= depth) c.floors.len -= 1;
    }

    /// What `generated` does to the counters, for an element at `depth`
    /// (its parent's depth plus one); `list_item` for a list item.
    pub fn apply(c: *Counters, generated: *const css.Generated, depth: u32, list_item: bool) Error!void {
        c.touched.clear();
        if (generated.counter_reset) |resets| {
            for (resets[0..generated.reset_count]) |r| {
                const name = mem.span(r.name);
                var made = Counter{ .name = name, .value = r.value, .depth = depth, .reversed = r.reversed };
                if (r.reversed and !r.value_given) {
                    try c.starts.append(c.memory, .{});
                    made.value = 0;
                    made.start = @intCast(c.starts.len - 1);
                }
                // A counter of the name the element's earlier sibling
                // made is replaced, not nested.
                if (c.findAt(name, depth)) |found| {
                    c.close(found.*);
                    found.* = made;
                } else try c.list.append(c.memory, made);
            }
        }
        var stepped_list_item = false;
        if (generated.counter_increment) |steps| {
            for (steps[0..generated.increment_count]) |s| {
                const name = mem.span(s.name);
                if (mem.eql(u8, name, "list-item")) stepped_list_item = true;
                try c.step(try c.innermostOrNew(name, depth), s.value);
            }
        }
        if (list_item and !stepped_list_item) {
            // The items of a reversed list count down.
            const counter = try c.innermostOrNew("list-item", depth);
            try c.step(counter, if (counter.reversed) -1 else 1);
        }
        if (generated.counter_set) |sets| {
            for (sets[0..generated.set_count]) |s| {
                const counter = try c.innermostOrNew(mem.span(s.name), depth);
                if (counter.start) |at| (try c.touch(at)).set = s.value;
                counter.value = s.value;
                counter.start = null;
            }
        }
        for (c.touched.items()) |t| {
            const start = &c.starts.items()[t.start];
            if (start.known) continue;
            const negated = 0 -% t.step;
            if (start.first) {
                start.value +%= negated;
                start.first = false;
            }
            if (t.set) |v| {
                start.value +%= v;
                start.known = true;
            } else start.value +%= negated;
        }
    }

    /// The walk left an element at `depth`: the counters its children
    /// made are given up.
    pub fn leave(c: *Counters, depth: u32) void {
        while (c.list.len > 0 and c.list.items()[c.list.len - 1].depth > depth) {
            c.close(c.list.items()[c.list.len - 1]);
            c.list.len -= 1;
        }
    }

    /// The walk left an element of `display: contents` at `depth`, which
    /// makes no box: the counters its children made stay, as its
    /// following siblings' would - Blink counts in the boxes, where its
    /// children are its siblings -, each replacing one of its name an
    /// earlier sibling made (since 1.71).
    pub fn leaveContents(c: *Counters, depth: u32) void {
        c.leave(depth + 1);
        var i: usize = 0;
        while (i < c.list.len) {
            const k = c.list.items()[i];
            if (k.depth != depth + 1) {
                i += 1;
                continue;
            }
            var same: ?usize = null;
            for (c.list.items()[0..i], 0..) |e, j| {
                if (e.depth == depth and mem.eql(u8, e.name, k.name)) same = j;
            }
            if (same) |j| {
                c.close(c.list.items()[j]);
                c.list.items()[j] = k;
                c.list.items()[j].depth = depth;
                c.list.orderedRemove(i);
                continue;
            }
            c.list.items()[i].depth = depth;
            i += 1;
        }
    }

    /// The walk is done: every start is known.
    pub fn finish(c: *Counters) void {
        for (c.starts.items()) |*start| start.known = true;
    }

    /// The counters as they stand, for what generated content reads.
    pub fn view(c: *Counters) View {
        return .{ .list = c.list.items(), .starts = c.starts.items(), .styles = &c.styles };
    }

    /// The innermost counter of `name`'s value; 0 where there is none.
    pub fn value(c: *Counters, name: []const u8) i32 {
        var v = c.view();
        return v.value(name);
    }

    /// Every counter of `name`, outermost first, each written in `style`
    /// and `separator` between them (`counters()`).
    pub fn writeAll(c: *Counters, name: []const u8, style: [:0]const u8, separator: []const u8, out: *Writer) void {
        var v = c.view();
        v.writeAll(name, style, separator, out);
    }

    /// A counter stepped by `by`; one it would take past what an i32
    /// holds keeps its value, as Blink keeps it (`CheckAdd`).
    fn step(c: *Counters, counter: *Counter, by: i32) Error!void {
        const sum = @addWithOverflow(counter.value, by);
        if (sum[1] != 0) return;
        counter.value = sum[0];
        if (counter.start) |at| (try c.touch(at)).step +%= by;
    }

    fn touch(c: *Counters, at: u32) Error!*Touch {
        for (c.touched.items()) |*t| {
            if (t.start == at) return t;
        }
        try c.touched.append(c.memory, .{ .start = at });
        return &c.touched.items()[c.touched.len - 1];
    }

    /// A counter's scope ended: nothing more steps it.
    fn close(c: *Counters, counter: Counter) void {
        if (counter.start) |at| c.starts.items()[at].known = true;
    }

    fn findAt(c: *Counters, name: []const u8, depth: u32) ?*Counter {
        var i = c.list.len;
        while (i > 0) {
            i -= 1;
            const k = &c.list.items()[i];
            if (k.depth < depth) return null;
            if (k.depth == depth and mem.eql(u8, k.name, name)) return k;
        }
        return null;
    }

    /// The innermost counter of `name` an element may step or set - one
    /// made inside the style containment it is in -, else one made.
    fn innermostOrNew(c: *Counters, name: []const u8, depth: u32) Error!*Counter {
        const floor = if (c.floors.len > 0) c.floors.items()[c.floors.len - 1].at else 0;
        var i = c.list.len;
        while (i > floor) {
            i -= 1;
            const k = &c.list.items()[i];
            if (mem.eql(u8, k.name, name)) return k;
        }
        try c.list.append(c.memory, .{ .name = name, .value = 0, .depth = depth });
        return &c.list.items()[c.list.len - 1];
    }
};

/// The counters at one moment, as generated content reads them: the
/// walk's own, or a copy kept for a text written again once the starts
/// of its reversed counters are known.
pub const View = struct {
    list: []const Counter,
    starts: []const Start,
    /// Where the counter styles are looked up; none, and they are those
    /// this module knows its own.
    styles: ?*Styles = null,
    /// The text group of what the counters are written into: a
    /// disclosure triangle points by its direction and writing mode.
    flow: ?*const css.Text = null,
    /// A value read was a reversed counter's whose start is not yet
    /// known: the text is to be written again.
    waits: bool = false,

    /// The innermost counter of `name`'s value; 0 where there is none.
    pub fn value(v: *View, name: []const u8) i32 {
        var i = v.list.len;
        while (i > 0) {
            i -= 1;
            if (mem.eql(u8, v.list[i].name, name)) return v.of(v.list[i]);
        }
        return 0;
    }

    /// Every counter of `name`, outermost first, each written in `style`
    /// and `separator` between them (`counters()`).
    pub fn writeAll(v: *View, name: []const u8, style: [:0]const u8, separator: []const u8, out: *Writer) void {
        var first = true;
        for (v.list) |k| {
            if (!mem.eql(u8, k.name, name)) continue;
            if (!first) out.write(separator);
            first = false;
            formatIn(v.styles, style, v.of(k), v.flow, out);
        }
        if (first) formatIn(v.styles, style, 0, v.flow, out);
    }

    /// The innermost counter of `name` written in `style` (`counter()`).
    pub fn write(v: *View, name: []const u8, style: [:0]const u8, out: *Writer) void {
        formatIn(v.styles, style, v.value(name), v.flow, out);
    }

    fn of(v: *View, k: Counter) i32 {
        const at = k.start orelse return k.value;
        const start = v.starts[at];
        if (!start.known) v.waits = true;
        return k.value +% start.value;
    }
};

/// Text written into a buffer; what does not fit is dropped. With
/// `memory` (since 1.71) a text too long for its buffer is moved into a
/// block of that memory twice as large, and so on up to `most` bytes, as
/// Chrome writes a marker and generated content of any length - 120
/// symbols of a counter style, each as long as it is -; `deinit` gives
/// the block back.
pub const Writer = struct {
    buffer: []u8,
    len: usize = 0,
    memory: ?Memory = null,
    /// `buffer` is a block of `memory`'s.
    owned: bool = false,

    /// The most a text grows to in `memory`.
    pub const most = 1 << 20;

    pub fn deinit(w: *Writer) void {
        if (w.owned) w.memory.?.free(u8, w.buffer);
        w.owned = false;
    }

    /// Room for `more` bytes after the text, made where it can be: how
    /// many there are.
    fn reserve(w: *Writer, more: usize) usize {
        const free = w.buffer.len - w.len;
        if (more <= free) return more;
        const m = w.memory orelse return free;
        const want = @min(w.len + more, most);
        if (want <= w.buffer.len) return free;
        var size = @max(w.buffer.len * 2, 256);
        while (size < want) size *= 2;
        size = @min(size, most);
        const block = m.alloc(u8, size) orelse return free;
        @memcpy(block[0..w.len], w.buffer[0..w.len]);
        if (w.owned) m.free(u8, w.buffer);
        w.buffer = block;
        w.owned = true;
        return @min(more, size - w.len);
    }

    pub fn write(w: *Writer, text: []const u8) void {
        const n = w.reserve(text.len);
        @memcpy(w.buffer[w.len..][0..n], text[0..n]);
        w.len += n;
    }

    /// `text` put in before what was written from `at` on; what does not
    /// fit after it is dropped.
    pub fn insert(w: *Writer, at: usize, text: []const u8) void {
        if (text.len == 0) return;
        const room = w.reserve(text.len);
        const keep = w.len - at;
        if (room == text.len) {
            std.mem.copyBackwards(u8, w.buffer[at + text.len ..][0..keep], w.buffer[at..][0..keep]);
            @memcpy(w.buffer[at..][0..text.len], text);
            w.len += text.len;
            return;
        }
        // Too little room: the text in, the end of what followed it
        // dropped.
        const total = w.len + room;
        const put = @min(text.len, total - at);
        const moved = total - at - put;
        std.mem.copyBackwards(u8, w.buffer[at + put ..][0..moved], w.buffer[at..][0..moved]);
        @memcpy(w.buffer[at..][0..put], text[0..put]);
        w.len = total;
    }

    pub fn written(w: *const Writer) []const u8 {
        return w.buffer[0..w.len];
    }

    fn char(w: *Writer, c: u21) void {
        var room: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(c, &room) catch return;
        w.write(room[0..n]);
    }
};

/// Where the counter styles are looked up (since 1.71): the styling
/// seam's `counterStyle` - css.library 1.41's `CounterStyle` - for the
/// cascade, the last few names answered kept. None, or a styler that
/// cannot tell, and a style is one this module knows its own.
pub const Styles = struct {
    styler: ?seam.Styler = null,
    cascade: ?*css.Cascade = null,
    kept: [8]Kept = undefined,
    kept_count: usize = 0,
    /// The next of `kept` to be written over.
    next: usize = 0,

    const Kept = struct { name: [*:0]const u8, style: ?*const css.CounterStyle };

    /// The styles answered forgotten: the cascade is put in order again.
    pub fn forget(s: *Styles) void {
        s.kept_count = 0;
        s.next = 0;
    }

    /// The style `name` names: `.style`, null for one nothing defines
    /// (`decimal`); `.builtin` where the styler cannot tell. `decimal`,
    /// which no page defines again, is null without asking; a name met
    /// lately is answered from what was kept - by the name's pointer
    /// first, a computed style's names being kept once each (since
    /// 1.71). Eight are kept: the builder is on `Page.style`'s stack,
    /// and a page of more styles than that asks the cascade again at
    /// under 1 % (a list of 5,000 items of 40 styles in turn).
    pub fn lookup(s: *Styles, name: [:0]const u8) Found {
        const styler = s.styler orelse return .builtin;
        const cascade = s.cascade orelse return .builtin;
        const ask = styler.vtable.counterStyle orelse return .builtin;
        if (mem.eql(u8, name, "decimal")) return .{ .style = null };
        const kept = s.kept[0..s.kept_count];
        for (kept) |k| {
            if (k.name == name.ptr) return .{ .style = k.style };
        }
        for (kept) |k| {
            if (mem.eql(u8, mem.span(k.name), name)) return .{ .style = k.style };
        }
        var answer: ?*const css.CounterStyle = null;
        if (!ask(styler.context, cascade, name.ptr, &answer)) return .builtin;
        s.kept[s.next] = .{ .name = name.ptr, .style = answer };
        s.next = (s.next + 1) % s.kept.len;
        s.kept_count = @min(s.kept_count + 1, s.kept.len);
        return .{ .style = answer };
    }
};

pub const Found = union(enum) {
    style: ?*const css.CounterStyle,
    builtin,
};

/// Whether `style` is a symbol rather than a number: a marker of it is
/// the symbol and a space, not the number and a full stop.
pub fn isSymbolic(style: []const u8) bool {
    for ([_][]const u8{ "disc", "circle", "square", "disclosure-open", "disclosure-closed" }) |s| {
        if (mem.eql(u8, style, s)) return true;
    }
    return false;
}

/// Whether a marker of `style` is a symbol Blink paints as a shape
/// (`css.CounterStyle.symbol_marker`, css.library 1.41): `disc`,
/// `circle`, `square`, the disclosure triangles and a style that extends
/// a triangle; by the name where the styler cannot tell.
pub fn symbolMarker(styles: ?*Styles, style: [:0]const u8) bool {
    const found: Found = if (styles) |s| s.lookup(style) else .builtin;
    return switch (found) {
        .style => |cs| if (cs) |one| one.symbol_marker else false,
        .builtin => isSymbolic(style),
    };
}

/// A list item's marker in `style` at `value`: the style's prefix, the
/// counter's representation and its suffix. A disclosure triangle
/// points as Blink paints it in `flow` (`disclosureTowards`), the
/// triangle and a space, as Chrome paints a symbol marker: a prefix and
/// a suffix of a style that extends one neither drawn nor measured.
pub fn marker(styles: ?*Styles, style: [:0]const u8, value: i32, flow: ?*const css.Text, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    const found: Found = if (styles) |s| s.lookup(style) else .builtin;
    if (flow) |f| if (disclosureKind(style, found)) |open| {
        out.char(disclosureTowards(open, f));
        out.write(" ");
        return;
    };
    switch (found) {
        .builtin => builtinMarker(style, value, out),
        .style => |cs| {
            const one = cs orelse return writeDecimalMarker(value, out);
            out.write(mem.span(one.prefix));
            represent(one, value, out);
            out.write(mem.span(one.suffix));
        },
    }
}

fn writeDecimalMarker(value: i32, out: *Writer) void {
    decimal(value, out);
    out.write(". ");
}

/// `value` written in the counter style `style`, without its prefix and
/// suffix (`counter()`, `counters()`).
pub fn format(styles: ?*Styles, style: [:0]const u8, value: i32, out: *Writer) void {
    formatIn(styles, style, value, null, out);
}

/// `format` into text of `flow`'s direction and writing mode: a
/// disclosure triangle - of `disclosure-open`, `disclosure-closed` or a
/// style that extends one - pointing as Blink paints it
/// (`disclosureTowards`), which the painter draws so.
pub fn formatIn(styles: ?*Styles, style: [:0]const u8, value: i32, flow: ?*const css.Text, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    const found: Found = if (styles) |s| s.lookup(style) else .builtin;
    if (flow) |f| if (disclosureKind(style, found)) |open| return out.char(disclosureTowards(open, f));
    switch (found) {
        .builtin => builtinFormat(style, value, out),
        .style => |cs| represent(cs, value, out),
    }
}

/// Whether a style is a disclosure triangle, and the open one: by its
/// name, or a style that extends one, which Blink paints as it - a
/// symbol marker (`css.CounterStyle.symbol_marker`, css.library 1.41)
/// whose one cyclic symbol is the triangle of one; a page's own
/// triangle is text -; null for any other.
fn disclosureKind(name: []const u8, found: Found) ?bool {
    if (mem.eql(u8, name, "disclosure-open")) return true;
    if (mem.eql(u8, name, "disclosure-closed")) return false;
    const cs = switch (found) {
        .style => |one| one orelse return null,
        .builtin => return null,
    };
    if (!cs.symbol_marker or cs.system != .cyclic or cs.symbol_count != 1) return null;
    const symbol = mem.span(cs.symbols.?[0]);
    if (mem.eql(u8, symbol, "\u{25BE}")) return true;
    if (mem.eql(u8, symbol, "\u{25B8}")) return false;
    return null;
}

/// The triangle that points to the block's end (open) or the line's
/// (closed) in `flow`'s writing mode and direction, as Blink's
/// `GetDisclosureOrientation` has it: U+25BE down, U+25B4 up, U+25B8
/// right, U+25C2 left - which the painter draws as it points.
fn disclosureTowards(open: bool, flow: *const css.Text) u21 {
    const down: u21 = 0x25BE;
    const up: u21 = 0x25B4;
    const right: u21 = 0x25B8;
    const left: u21 = 0x25C2;
    const rtl = flow.direction == .rtl;
    return switch (flow.writing_mode) {
        .horizontal_tb => if (open) down else if (rtl) left else right,
        .vertical_rl, .sideways_rl => if (open) left else if (rtl) up else down,
        .vertical_lr => if (open) right else if (rtl) up else down,
        .sideways_lr => if (open) right else if (rtl) down else up,
    };
}

// --- a counter style's representation (CSS Counter Styles 3) ------------------------

/// The most symbols a representation takes, as Blink takes them
/// (`kCounterLengthLimit`): a longer one is the fallback's.
const length_limit = 120;

/// `value` in the style `given` (§2's "generate a counter
/// representation"): where it is out of the style's range or its system
/// cannot write it, in its fallback, and so on down the chain - null
/// being `decimal`; the negative sign about it, and padded.
pub fn represent(given: ?*const css.CounterStyle, value: i32, out: *Writer) void {
    var at = given;
    while (at) |cs| : (at = cs.fallback) {
        if (cs.pad_length > length_limit) continue;
        // Written where it goes, the sign and the padding put in before
        // it once it is known how long it is - no copy of it on the
        // stack (since 1.71).
        const start = out.len;
        if (!initialRepresentation(cs, value, out)) {
            out.len = start;
            continue;
        }
        const negative = needsNegative(cs.system, value);
        var length = graphemes(out.written()[start..]);
        if (negative) length += graphemes(mem.span(cs.negative_before)) + graphemes(mem.span(cs.negative_after));
        var pad = if (cs.pad_length > length) cs.pad_length - length else 0;
        const symbol = mem.span(cs.pad_symbol);
        while (pad > 0) : (pad -= 1) out.insert(start, symbol);
        if (negative) {
            out.insert(start, mem.span(cs.negative_before));
            out.write(mem.span(cs.negative_after));
        }
        return;
    }
    decimal(value, out);
}

/// Whether a value the style writes takes the negative sign (§3.3): a
/// value below 0 of a system that counts up from it.
fn needsNegative(system: css.CounterSystem, value: i32) bool {
    return value < 0 and system != .cyclic and system != .fixed;
}

/// Whether `value` is in the style's range: its `range`, or its
/// system's own (§3.5).
fn inRange(cs: *const css.CounterStyle, value: i32) bool {
    if (cs.range_count > 0) {
        for (cs.ranges.?[0..cs.range_count]) |bounds| {
            if (value >= bounds[0] and value <= bounds[1]) return true;
        }
        return false;
    }
    return switch (cs.system) {
        .symbolic, .alphabetic, .ethiopic_numeric, .lower_armenian, .upper_armenian => value >= 1,
        .additive, .japanese_informal, .japanese_formal, .hebrew => value >= 0,
        else => true,
    };
}

/// The representation of `value` by the style's system, without a
/// negative sign or padding; false where the value is out of range or
/// the system cannot write it.
fn initialRepresentation(cs: *const css.CounterStyle, value: i32, out: *Writer) bool {
    if (!inRange(cs, value)) return false;
    const magnitude: u32 = @abs(value);
    const symbols: []const [*:0]const u8 = if (cs.symbols) |list| list[0..cs.symbol_count] else &.{};
    switch (cs.system) {
        .cyclic => {
            if (symbols.len == 0) return false;
            const n: i64 = @intCast(symbols.len);
            out.write(mem.span(symbols[@intCast(@mod(@as(i64, value) - 1, n))]));
        },
        .fixed => {
            const index = @as(i64, value) - cs.first_value;
            if (index < 0 or index >= symbols.len) return false;
            out.write(mem.span(symbols[@intCast(index)]));
        },
        .symbolic => {
            if (magnitude == 0 or symbols.len == 0) return false;
            const n: u32 = @intCast(symbols.len);
            const repeat = (@as(u64, magnitude) + n - 1) / n;
            if (repeat > length_limit) return false;
            const symbol = mem.span(symbols[(magnitude - 1) % n]);
            for (0..@intCast(repeat)) |_| out.write(symbol);
        },
        .alphabetic => {
            if (magnitude == 0 or symbols.len < 2) return false;
            const n: u32 = @intCast(symbols.len);
            var digits: [32]u32 = undefined;
            var count: usize = 0;
            var v = magnitude;
            while (v > 0) : (count += 1) {
                v -= 1;
                digits[count] = v % n;
                v /= n;
            }
            while (count > 0) {
                count -= 1;
                out.write(mem.span(symbols[digits[count]]));
            }
        },
        .additive, .japanese_informal, .japanese_formal => return additive(cs, magnitude, out),
        .korean_hangul_formal, .korean_hanja_informal, .korean_hanja_formal, .simp_chinese_informal, .simp_chinese_formal, .trad_chinese_informal, .trad_chinese_formal => cjk(cs.system, magnitude, out),
        .ethiopic_numeric => return ethiopic(magnitude, out),
        .hebrew => return hebrew(magnitude, out),
        .lower_armenian => return armenian(magnitude, 0x561, out),
        .upper_armenian => return armenian(magnitude, 0x531, out),
        // `numeric`, and a system a later css.library adds, read as it.
        else => {
            if (symbols.len < 2) return false;
            const n: u32 = @intCast(symbols.len);
            var digits: [32]u32 = undefined;
            var count: usize = 0;
            var v = magnitude;
            while (true) {
                digits[count] = v % n;
                count += 1;
                v /= n;
                if (v == 0) break;
            }
            while (count > 0) {
                count -= 1;
                out.write(mem.span(symbols[digits[count]]));
            }
        },
    }
    return true;
}

/// An additive system (§3.1.6): the symbols of the greatest weights that
/// sum to the value, each as often as it fits; 0 the symbol of weight 0
/// where there is one. What it wrote before it found it cannot is the
/// caller's to take back (`represent`).
fn additive(cs: *const css.CounterStyle, magnitude: u32, out: *Writer) bool {
    const tuples: []const css.AdditiveSymbol = if (cs.additive_symbols) |list| list[0..cs.additive_count] else &.{};
    if (tuples.len == 0) return false;
    if (magnitude == 0) {
        if (tuples[tuples.len - 1].weight != 0) return false;
        out.write(mem.span(tuples[tuples.len - 1].symbol));
        return true;
    }
    // Whether it can be written, before a symbol is: the value summed up
    // of 120 symbols at most (Blink's `kCounterLengthLimit`).
    var v = magnitude;
    var used: usize = 0;
    for (tuples) |t| {
        if (v == 0 or t.weight == 0) break;
        const repeat = v / t.weight;
        if (used + repeat > length_limit) return false;
        used += repeat;
        v %= t.weight;
    }
    if (v != 0) return false;
    v = magnitude;
    for (tuples) |t| {
        if (v == 0 or t.weight == 0) break;
        for (0..v / t.weight) |_| out.write(mem.span(t.symbol));
        v %= t.weight;
    }
    return true;
}

/// A table of a CJK longhand style, as Blink keeps it: the group markers
/// of 10^4 and 10^8 (two characters each, 0 for none), the digit markers
/// of 10, 100 and 1000, the digits 0 to 9.
const Cjk = struct {
    lang: enum { chinese, korean },
    formal: bool,
    table: [20]u21,
};

fn cjkTable(system: css.CounterSystem) Cjk {
    return switch (system) {
        .simp_chinese_informal => .{ .lang = .chinese, .formal = false, .table = .{ 0, 0x4E07, 0, 0x4EBF, 0, 0x4E07, 0x4EBF, 0x5341, 0x767E, 0x5343, 0x96F6, 0x4E00, 0x4E8C, 0x4E09, 0x56DB, 0x4E94, 0x516D, 0x4E03, 0x516B, 0x4E5D } },
        .simp_chinese_formal => .{ .lang = .chinese, .formal = true, .table = .{ 0, 0x4E07, 0, 0x4EBF, 0, 0x4E07, 0x4EBF, 0x62FE, 0x4F70, 0x4EDF, 0x96F6, 0x58F9, 0x8D30, 0x53C1, 0x8086, 0x4F0D, 0x9646, 0x67D2, 0x634C, 0x7396 } },
        .trad_chinese_informal => .{ .lang = .chinese, .formal = false, .table = .{ 0, 0x842C, 0, 0x5104, 0, 0x5146, 0, 0x5341, 0x767E, 0x5343, 0x96F6, 0x4E00, 0x4E8C, 0x4E09, 0x56DB, 0x4E94, 0x516D, 0x4E03, 0x516B, 0x4E5D } },
        .trad_chinese_formal => .{ .lang = .chinese, .formal = true, .table = .{ 0, 0x842C, 0, 0x5104, 0, 0x5146, 0, 0x62FE, 0x4F70, 0x4EDF, 0x96F6, 0x58F9, 0x8CB3, 0x53C3, 0x8086, 0x4F0D, 0x9678, 0x67D2, 0x634C, 0x7396 } },
        .korean_hangul_formal => .{ .lang = .korean, .formal = true, .table = .{ 0, 0xB9CC, 0, 0xC5B5, 0, 0xC870, 0, 0xC2ED, 0xBC31, 0xCC9C, 0xC601, 0xC77C, 0xC774, 0xC0BC, 0xC0AC, 0xC624, 0xC721, 0xCE60, 0xD314, 0xAD6C } },
        .korean_hanja_informal => .{ .lang = .korean, .formal = false, .table = .{ 0, 0x842C, 0, 0x5104, 0, 0x5146, 0, 0x5341, 0x767E, 0x5343, 0x96F6, 0x4E00, 0x4E8C, 0x4E09, 0x56DB, 0x4E94, 0x516D, 0x4E03, 0x516B, 0x4E5D } },
        else => .{ .lang = .korean, .formal = true, .table = .{ 0, 0x842C, 0, 0x5104, 0, 0x5146, 0, 0x62FE, 0x767E, 0x4EDF, 0x96F6, 0x58F9, 0x8CB3, 0x53C3, 0x56DB, 0x4E94, 0x516D, 0x4E03, 0x516B, 0x4E5D } },
    };
}

/// The Chinese and Korean longhand styles (§7.1.2, §7.1.3), as Blink
/// writes them (`CJKIdeoGraphicAlgorithm`) over every value: each group
/// of four digits with its digit markers, the groups' markers, zeros
/// between written once in Chinese and none in Korean, a Korean group
/// marker followed by a space, the informal styles' 1 before 10 left
/// out (Chinese: below 20; Korean: before every marker).
fn cjk(system: css.CounterSystem, magnitude: u32, out: *Writer) void {
    const style = cjkTable(system);
    const t = style.table;
    const group_2: u8 = 1;
    const group_3: u8 = 3;
    const group_4: u8 = 5;
    const digit_2: u8 = 7;
    const digit_3: u8 = 8;
    const digit_4: u8 = 9;
    const digit_0: u8 = 10;
    const chinese = style.lang == .chinese;
    const korean_informal = style.lang == .korean and !style.formal;
    if (magnitude == 0) return out.char(t[digit_0]);
    // Four groups of nine places: four digits, three digit markers, a
    // group marker of two characters; 0 for none, an index of `t` + 1
    // else.
    var buffer: [36]u8 = @splat(0);
    var number = magnitude;
    for (0..4) |i| {
        const group_value = number % 10000;
        number /= 10000;
        const g = buffer[(3 - i) * 9 ..][0..9];
        if (group_value != 0 and i > 0) {
            g[8] = group_2 + @as(u8, @intCast(i)) + 1;
            g[7] = group_2 - 1 + @as(u8, @intCast(i)) + 1;
        }
        var digit = group_value % 10;
        var trailing_zero = chinese and digit == 0;
        if (digit != 0) {
            const drop_one = korean_informal and digit == 1 and i > 0;
            if (!drop_one) g[6] = digit_0 + @as(u8, @intCast(digit)) + 1;
        }
        if (number != 0 or group_value > 9) {
            digit = (group_value / 10) % 10;
            const drop_one = korean_informal and digit == 1;
            if ((digit != 0 and !drop_one) or (digit == 0 and !trailing_zero)) g[4] = digit_0 + @as(u8, @intCast(digit)) + 1;
            trailing_zero = trailing_zero and digit == 0;
            if (digit != 0) g[5] = digit_2 + 1;
        }
        if (number != 0 or group_value > 99) {
            digit = (group_value / 100) % 10;
            const drop_one = korean_informal and digit == 1;
            if ((digit != 0 and !drop_one) or (digit == 0 and !trailing_zero)) g[2] = digit_0 + @as(u8, @intCast(digit)) + 1;
            trailing_zero = trailing_zero and digit == 0;
            if (digit != 0) g[3] = digit_3 + 1;
        }
        if (number != 0 or group_value > 999) {
            digit = group_value / 1000;
            const drop_one = korean_informal and digit == 1;
            if ((digit != 0 and !drop_one) or (digit == 0 and !trailing_zero)) g[0] = digit_0 + @as(u8, @intCast(digit)) + 1;
            if (digit != 0) g[1] = digit_4 + 1;
        }
        if (trailing_zero and i > 0) {
            g[6] = g[7];
            g[7] = g[8];
            g[8] = digit_0 + 1;
        }
        // The informal Chinese styles leave out the tens' digit of a
        // group below 20, keeping its marker.
        if (chinese and !style.formal and group_value < 20) g[4] = 0;
        if (number == 0) break;
    }
    // Into characters: runs of zeros written once - in Chinese; none in
    // Korean - and a zero at the end left out.
    var chars: [48]u21 = undefined;
    var length: usize = 0;
    var last: u8 = 0;
    for (buffer) |held| {
        if (held == 0) continue;
        const a = held - 1;
        if (a != digit_0 or (chinese and last != digit_0)) {
            const c = t[a];
            if (c != 0) {
                chars[length] = c;
                length += 1;
                if (style.lang == .korean and (a == group_2 or a == group_3 or a == group_4)) {
                    chars[length] = ' ';
                    length += 1;
                }
            }
        }
        last = a;
    }
    if (length > 0 and ((chinese and last == digit_0) or chars[length - 1] == ' ')) length -= 1;
    for (chars[0..length]) |c| out.char(c);
}

/// Ethiopic numbering (§7.2): the value in groups of two digits, each
/// with its tens' and ones' numerals, ፻ (100) after an odd group, ፼
/// (10000) after an even one but the last; a group of 1 written by its
/// marker alone where it leads or is odd. False for 0.
fn ethiopic(magnitude: u32, out: *Writer) bool {
    const units = [9]u21{ 0x1369, 0x136A, 0x136B, 0x136C, 0x136D, 0x136E, 0x136F, 0x1370, 0x1371 };
    const tens = [9]u21{ 0x1372, 0x1373, 0x1374, 0x1375, 0x1376, 0x1377, 0x1378, 0x1379, 0x137A };
    if (magnitude == 0) return false;
    if (magnitude < 10) {
        out.char(units[magnitude - 1]);
        return true;
    }
    // Written from the end, then turned round.
    var chars: [40]u21 = undefined;
    var n: usize = 0;
    var v = magnitude;
    var odd = false;
    while (v > 0) : (odd = !odd) {
        const group_value = v % 100;
        v /= 100;
        if (!odd) {
            chars[n] = 0x137C;
            n += 1;
        } else if (group_value != 0) {
            chars[n] = 0x137B;
            n += 1;
        }
        const most = v == 0;
        const drop = group_value == 0 or (group_value == 1 and most) or (group_value == 1 and odd);
        if (!drop) {
            if (group_value % 10 != 0) {
                chars[n] = units[group_value % 10 - 1];
                n += 1;
            }
            if (group_value / 10 != 0) {
                chars[n] = tens[group_value / 10 - 1];
                n += 1;
            }
        }
    }
    // The first group's ፼ is none.
    var i = n;
    while (i > 1) {
        i -= 1;
        out.char(chars[i]);
    }
    return true;
}

/// Blink's `hebrew` (`HebrewAlgorithm`): 0 אפס; below 1000 the
/// hundreds - ת (400) as often as it goes in, then ק, ר or ש -, the
/// tens and the ones, 15 and 16 טו and טז; to 999999 the thousands so,
/// a geresh (U+05F3), then the rest. False past 999999.
fn hebrew(magnitude: u32, out: *Writer) bool {
    if (magnitude > 999999) return false;
    if (magnitude == 0) {
        out.write("\u{5D0}\u{5E4}\u{5E1}");
        return true;
    }
    if (magnitude >= 1000) {
        hebrewUnder1000(magnitude / 1000, out);
        out.char(0x5F3);
    }
    hebrewUnder1000(magnitude % 1000, out);
    return true;
}

fn hebrewUnder1000(value: u32, out: *Writer) void {
    const tens = [9]u21{ 0x5D9, 0x5DB, 0x5DC, 0x5DE, 0x5E0, 0x5E1, 0x5E2, 0x5E4, 0x5E6 };
    var v = value;
    while (v >= 400) : (v -= 400) out.char(0x5EA);
    if (v >= 100) {
        out.char(0x5E7 + @as(u21, @intCast(v / 100)) - 1);
        v %= 100;
    }
    if (v == 15 or v == 16) {
        out.char(0x5D8);
        out.char(0x5D0 + @as(u21, @intCast(v - 9)) - 1);
        return;
    }
    if (v >= 10) out.char(tens[v / 10 - 1]);
    if (v % 10 != 0) out.char(0x5D0 + @as(u21, @intCast(v % 10)) - 1);
}

/// Blink's Armenian styles (`ArmenianAlgorithm`) from the letter of 1,
/// `one` (U+0531 or U+0561): the thousands', hundreds', tens' and ones'
/// letters, nine of each in a row from `one`; past 9999 the ten
/// thousands so before the rest, each of their letters followed by a
/// circumflex (U+0302). False for 0 and past 99999999.
fn armenian(magnitude: u32, one: u21, out: *Writer) bool {
    if (magnitude == 0 or magnitude > 99999999) return false;
    armenianUnder10000(magnitude / 10000, one, true, out);
    armenianUnder10000(magnitude % 10000, one, false, out);
    return true;
}

fn armenianUnder10000(value: u32, one: u21, circumflex: bool, out: *Writer) void {
    // How far the letters of 1000, 100, 10 and 1 are from `one`.
    const firsts = [4]u21{ 27, 18, 9, 0 };
    const places = [4]u32{ 1000, 100, 10, 1 };
    for (places, firsts) |place, from| {
        const digit = value / place % 10;
        if (digit == 0) continue;
        out.char(one + from + @as(u21, @intCast(digit)) - 1);
        if (circumflex) out.char(0x302);
    }
}

/// How many characters a text is as a reader counts them: its code
/// points but the marks that join the one before (Blink counts grapheme
/// clusters) - a mark with none before it one of its own, as Blink
/// counts a `negative` or `pad` of a combining mark alone (since 1.71).
fn graphemes(text: []const u8) u32 {
    var count: u32 = 0;
    var view = std.unicode.Utf8View.init(text) catch return @intCast(text.len);
    var it = view.iterator();
    while (it.nextCodepoint()) |c| {
        const joins = (c >= 0x300 and c <= 0x36F) or (c >= 0x1AB0 and c <= 0x1AFF) or (c >= 0x1DC0 and c <= 0x1DFF) or
            (c >= 0x20D0 and c <= 0x20FF) or (c >= 0xFE00 and c <= 0xFE0F) or (c >= 0xFE20 and c <= 0xFE2F) or c == 0x200D;
        if (!joins or count == 0) count += 1;
    }
    return count;
}

// --- the styles this module knows its own (before css.library 1.41) -----------------

/// A list item's marker in `style` at `value`, by the styles this
/// module knows its own: the counter's representation and its suffix.
pub fn builtinMarker(style: []const u8, value: i32, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    builtinFormat(style, value, out);
    out.write(if (isSymbolic(style)) " " else ". ");
}

/// `value` written in the counter style `style`, as far as this module
/// knows it; any other is `decimal`.
pub fn builtinFormat(style: []const u8, value: i32, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    if (mem.eql(u8, style, "disc")) return out.char(0x2022);
    if (mem.eql(u8, style, "circle")) return out.char(0x25E6);
    // Blink's square, not CSS Counter Styles 3's U+25FE.
    if (mem.eql(u8, style, "square")) return out.char(0x25A0);
    if (mem.eql(u8, style, "disclosure-open")) return out.char(0x25BE);
    if (mem.eql(u8, style, "disclosure-closed")) return out.char(0x25B8);
    if (mem.eql(u8, style, "decimal-leading-zero")) {
        if (value >= 0 and value < 10) out.write("0");
        return decimal(value, out);
    }
    if (mem.eql(u8, style, "lower-roman")) return roman(value, false, out);
    if (mem.eql(u8, style, "upper-roman")) return roman(value, true, out);
    if (mem.eql(u8, style, "lower-alpha") or mem.eql(u8, style, "lower-latin")) return alphabetic(value, 'a', 26, out);
    if (mem.eql(u8, style, "upper-alpha") or mem.eql(u8, style, "upper-latin")) return alphabetic(value, 'A', 26, out);
    if (mem.eql(u8, style, "lower-greek")) return greek(value, out);
    decimal(value, out);
}

fn decimal(value: i32, out: *Writer) void {
    var room: [12]u8 = undefined;
    out.write(std.fmt.bufPrint(&room, "{d}", .{value}) catch return);
}

/// An alphabetic style: a, b ... z, aa, ab ...; from 1 only, else
/// decimal.
fn alphabetic(value: i32, first: u8, letters: u32, out: *Writer) void {
    if (value < 1) return decimal(value, out);
    var digits: [8]u8 = undefined;
    var n: usize = 0;
    var v: u32 = @intCast(value);
    while (v > 0 and n < digits.len) {
        v -= 1;
        digits[n] = first + @as(u8, @intCast(v % letters));
        v /= letters;
        n += 1;
    }
    mem.reverse(u8, digits[0..n]);
    out.write(digits[0..n]);
}

fn greek(value: i32, out: *Writer) void {
    if (value < 1) return decimal(value, out);
    // α to ω without the final sigma.
    const letters = [_]u21{ 0x3B1, 0x3B2, 0x3B3, 0x3B4, 0x3B5, 0x3B6, 0x3B7, 0x3B8, 0x3B9, 0x3BA, 0x3BB, 0x3BC, 0x3BD, 0x3BE, 0x3BF, 0x3C0, 0x3C1, 0x3C3, 0x3C4, 0x3C5, 0x3C6, 0x3C7, 0x3C8, 0x3C9 };
    var digits: [8]u21 = undefined;
    var n: usize = 0;
    var v: u32 = @intCast(value);
    while (v > 0 and n < digits.len) {
        v -= 1;
        digits[n] = letters[v % letters.len];
        v /= letters.len;
        n += 1;
    }
    while (n > 0) {
        n -= 1;
        out.char(digits[n]);
    }
}

/// Roman numerals from 1 to 3999, else decimal.
fn roman(value: i32, upper: bool, out: *Writer) void {
    if (value < 1 or value > 3999) return decimal(value, out);
    const table = [_]struct { u32, []const u8 }{
        .{ 1000, "m" }, .{ 900, "cm" }, .{ 500, "d" }, .{ 400, "cd" }, .{ 100, "c" }, .{ 90, "xc" },
        .{ 50, "l" },   .{ 40, "xl" },  .{ 10, "x" },  .{ 9, "ix" },   .{ 5, "v" },   .{ 4, "iv" },
        .{ 1, "i" },
    };
    var v: u32 = @intCast(value);
    for (table) |entry| {
        while (v >= entry[0]) {
            v -= entry[0];
            if (upper) {
                var room: [2]u8 = undefined;
                out.write(std.ascii.upperString(room[0..entry[1].len], entry[1]));
            } else out.write(entry[1]);
        }
    }
}

test "counter styles and markers" {
    const t = std.testing;
    var room: [32]u8 = undefined;
    const cases = [_]struct { [:0]const u8, i32, []const u8 }{
        .{ "decimal", 7, "7. " },       .{ "lower-roman", 14, "xiv. " },        .{ "upper-roman", 1999, "MCMXCIX. " },
        .{ "lower-alpha", 28, "ab. " }, .{ "upper-alpha", 1, "A. " },           .{ "disc", 3, "\u{2022} " },
        .{ "lower-greek", 25, "αα. " },
        .{ "unknown", -3, "-3. " },     .{ "decimal-leading-zero", 5, "05. " }, .{ "none", 1, "" },
    };
    for (cases) |case| {
        var w = Writer{ .buffer = &room };
        marker(null, case[0], case[1], null, &w);
        try t.expectEqualStrings(case[2], w.written());
    }
}

test "counters made, stepped and given up as the walk goes" {
    const t = std.testing;
    var c = Counters{ .memory = memory_mod.test_memory };
    defer c.deinit();
    const reset = [_]css.Counter{.{ .name = "list-item", .value = 0 }};
    // <ol> at depth 1 resets list-item; two <li> at depth 2.
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reset }, 1, false);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 1), c.value("list-item"));
    c.leave(2);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 2), c.value("list-item"));
    // A nested <ol> in the second item.
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reset }, 3, false);
    try c.apply(&.{}, 4, true);
    var room: [32]u8 = undefined;
    var w = Writer{ .buffer = &room };
    c.writeAll("list-item", "decimal", ".", &w);
    try t.expectEqualStrings("2.1", w.written());
    c.leave(2);
    try t.expectEqual(@as(i32, 2), c.value("list-item"));
    c.leave(0);
    try t.expectEqual(@as(i32, 0), c.value("list-item"));
}

test "a reversed counter starts where its items make it start" {
    const t = std.testing;
    var c = Counters{ .memory = memory_mod.test_memory };
    defer c.deinit();
    // <ol reversed> at depth 1: three items, the second with value=6
    // (li-value-reversed-001: 7, 6, 5).
    const reversed = [_]css.Counter{.{ .name = "list-item", .value = 0, .reversed = true, .value_given = false }};
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reversed }, 1, false);
    try c.apply(&.{}, 2, true);
    var v = c.view();
    _ = v.value("list-item");
    try t.expect(v.waits);
    const kept = c.list.items()[0];
    c.leave(1);
    const six = [_]css.Counter{.{ .name = "list-item", .value = 6 }};
    try c.apply(&.{ .set_count = 1, .counter_set = &six }, 2, true);
    try t.expectEqual(@as(i32, 6), c.value("list-item"));
    c.leave(1);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 5), c.value("list-item"));
    // The set ended the count: the first item is 7.
    var first = View{ .list = &.{kept}, .starts = c.starts.items() };
    try t.expectEqual(@as(i32, 7), first.value("list-item"));
    try t.expect(!first.waits);

    // Three items and no value: 3, 2, 1, known when the list is left.
    c.leave(0);
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reversed }, 1, false);
    var items: [3]Counter = undefined;
    for (&items) |*item| {
        try c.apply(&.{}, 2, true);
        item.* = c.list.items()[c.list.len - 1];
        c.leave(1);
    }
    c.leave(0);
    for (items, 0..) |item, i| {
        var w = View{ .list = &.{item}, .starts = c.starts.items() };
        try t.expectEqual(@as(i32, 3) - @as(i32, @intCast(i)), w.value("list-item"));
    }
    // A reversed counter with a value counts down from it.
    const from = [_]css.Counter{.{ .name = "list-item", .value = 21, .reversed = true }};
    try c.apply(&.{ .reset_count = 1, .counter_reset = &from }, 1, false);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 20), c.value("list-item"));
}
