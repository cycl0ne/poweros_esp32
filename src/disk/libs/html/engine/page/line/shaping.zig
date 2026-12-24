// SPDX-License-Identifier: MIT
//! How a paragraph's text is measured (moved out of line.zig): its bidi
//! levels, where `text-autospace` puts room, the widths of its pieces as
//! shaped in their fonts and kerned across their joins, and what vertical
//! text and emphasis marks ask of the fonts.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const unicode = @import("sdk").unicode;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../../memory.zig");
const List = memory_mod.List;
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const flow = @import("../flow.zig");
const Box = box_mod.Box;
const Face = box_mod.Face;
const Item = box_mod.Item;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const line_mod = @import("../line.zig");
const none = line_mod.none;
const Vertical = line_mod.Vertical;
const Controls = line_mod.Controls;
const pdf = line_mod.pdf;
const lro = line_mod.lro;
const rlo = line_mod.rlo;
const controlsOf = line_mod.controlsOf;
const Content = line_mod.Content;
const hasEdge = line_mod.hasEdge;
const Symbol = line_mod.Symbol;
const symbolOf = line_mod.symbolOf;
const symbolWidth = line_mod.symbolWidth;
const line_breaking = @import("breaking.zig");
const spacingOf = line_breaking.spacingOf;
const wraps = line_breaking.wraps;
const languageOf = line_breaking.languageOf;
const line_placing = @import("placing.zig");
const takeNextLevels = line_placing.takeNextLevels;
const embedding = line_placing.embedding;
const takenOut = line_placing.takenOut;

/// The places of the text where `text-autospace: normal` puts a
/// space (CSS Text 4's 6.4), as Blink's `InlineNode::
/// ApplyTextAutoSpace` finds them: between an ideograph and a letter
/// or numeral (`autospaceClass`) side by side in text items of
/// `normal` - across the edges of inline boxes, not across an inline
/// block, a forced break, a box out of the flow, a text set upright
/// down a column or combined across it. The space is an eighth of
/// the font size of the character before it (Blink's ideographic
/// advance where the face has its own `水`, an em in the CJK faces),
/// put after that character (`autospaceIn`), and none at the end of
/// a line, as Chrome 159 lays it out.
pub fn findAutospaces(c: *Content) Error!void {
    c.autospaces.clear();
    if (!c.l.text_autospace) return;
    const text = c.text.items();
    var last: AutospaceClass = .other;
    var amount: i32 = 0;
    // Where the character before began.
    var before: usize = 0;
    for (c.items.items()) |item| {
        switch (item.kind) {
            .open, .close => continue,
            .text => {},
            else => {
                last = .other;
                continue;
            },
        }
        if (item.end == item.start) continue;
        const st = item.style;
        if (st.text.text_autospace != .normal or c.standsDown(st) or c.combined(item)) {
            last = .other;
            continue;
        }
        // Chinese: its punctuation of `zhPunctuation` as letters.
        var chinese: ?bool = null;
        var i: usize = item.start;
        while (i < item.end) {
            const r = utf8.read(text[i..item.end]);
            i += @max(r.length, 1);
            var class = autospaceClass(c.l.unicode_base, r.char);
            // A mark is of the character it is on: no space before
            // it, the one after it as after that character.
            if (class == .mark) continue;
            if (class == .other and zhPunctuation(r.char)) {
                if (chinese == null) chinese = isChinese(languageOf(c.l, item.box));
                if (chinese.?) class = .letter;
            }
            const at = i - @max(r.length, 1);
            if ((class == .ideograph and last == .letter) or (class == .letter and last == .ideograph)) {
                // After a run read from right to left, before the
                // character of the run after it.
                const ahead = c.levels_found and c.levelAt(@intCast(before)) & 1 != 0 and c.levelAt(@intCast(before)) != c.levelAt(@intCast(at));
                try c.autospaces.append(c.l.memory, .{ .at = @intCast(at), .amount = amount, .ahead = ahead });
            }
            before = at;
            last = class;
            amount = @intFromFloat(@round(st.font.size * @as(f32, seam.unit) / 8));
        }
    }
}

/// The width `text-autospace` puts in the text from `start` to `end`
/// (`findAutospaces`): after each of its characters a space follows,
/// its last's too - and before each, its first's too, that follows a
/// run read from right to left (`AutoSpace.ahead`).
pub fn autospaceIn(c: *const Content, start: u32, end: u32) i32 {
    const all = c.autospaces.items();
    if (all.len == 0 or end <= start) return 0;
    var k = if (start > 0) autospaceAfter(all, start - 1) else 0;
    var sum: i32 = 0;
    while (k < all.len and all[k].at <= end) : (k += 1) {
        const a = all[k];
        if (if (a.ahead) a.at < end else a.at > start) sum +|= a.amount;
    }
    return sum;
}

/// The space `text-autospace` puts after the character before `at`
/// (not `AutoSpace.ahead`): none at a line's end; 0 for none.
pub fn autospaceEnding(c: *const Content, at: u32) i32 {
    const all = c.autospaces.items();
    if (all.len == 0 or at == 0) return 0;
    const k = autospaceAfter(all, at - 1);
    return if (k < all.len and all[k].at == at and !all[k].ahead) all[k].amount else 0;
}

/// The space `text-autospace` puts before the character at `at`
/// after a run read from right to left (`AutoSpace.ahead`): a piece
/// of text begun there is drawn after it (`buildLine`); 0 for none.
pub fn autospaceAhead(c: *const Content, at: u32) i32 {
    const all = c.autospaces.items();
    if (all.len == 0 or at == 0) return 0;
    const k = autospaceAfter(all, at - 1);
    return if (k < all.len and all[k].at == at and all[k].ahead) all[k].amount else 0;
}

/// The first place of `findAutospaces` after `start` and before
/// `limit`, where a piece of text drawn ends (`build`); else null.
pub fn autospaceCut(c: *const Content, start: u32, limit: u32) ?u32 {
    const all = c.autospaces.items();
    if (all.len == 0) return null;
    const k = autospaceAfter(all, start);
    return if (k < all.len and all[k].at < limit) all[k].at else null;
}

/// The levels of the bidirectional algorithm of the block's text,
/// where anything in it may be read from right to left: the block
/// or an inline box in it does, or it has a character from U+0580
/// on. The text is put to the seam with the controls CSS Writing
/// Modes 3's 2.4.2 puts in for `unicode-bidi`, as Blink puts them in
/// (`EnterInline`, `EnterBlock`), a U+FFFC for each box out of the
/// flow as for an inline block, and a line feed for each forced
/// break, a paragraph's end, with the embeddings, overrides and
/// isolates open across it ended before it and begun again after.
/// The block's `direction` is the level of its paragraphs, or each
/// is at its first letter's of a direction where its `unicode-bidi`
/// is `plaintext`. Where the seam has no levels the text is all at
/// level 0 and only the paragraphs at the block's.
pub fn resolveLevels(c: *Content) Error!void {
    const m = c.l.memory;
    const items = c.items.items();
    const text = c.text.items();
    const block_style = c.block.style;
    // Upright in a column, every character is a strong one read from
    // left to right (CSS Writing Modes 3's 5.1, since 1.29).
    if (c.columnOf(block_style) == .upright) return;
    const block_rtl = block_style.text.direction == .rtl;
    var rtl_box = false;
    for (items) |item| {
        if (item.kind == .open and item.box.style.text.direction == .rtl) rtl_box = true;
    }
    var wanted = block_rtl or rtl_box;
    if (!wanted) {
        for (text) |byte| {
            if (byte >= 0xD6) {
                wanted = true;
                break;
            }
        }
    }
    if (!wanted) return;

    // The text the algorithm reads, and where each item is in it.
    var bidi: List(u8) = .{};
    defer bidi.deinit(m);
    const at = m.alloc(u32, items.len) orelse return error.OutOfMemory;
    defer m.free(u32, at);
    var open: List(Controls) = .{};
    defer open.deinit(m);
    const block_controls: Controls = switch (block_style.box.unicode_bidi) {
        .bidi_override, .isolate_override => if (block_rtl) .{ .enter = rlo, .exit = pdf } else .{ .enter = lro, .exit = pdf },
        else => .{},
    };
    try bidi.appendSlice(m, block_controls.enter);
    for (items, 0..) |item, i| {
        at[i] = @intCast(bidi.len);
        switch (item.kind) {
            .open => {
                const controls = controlsOf(item.box.style);
                try bidi.appendSlice(m, controls.enter);
                try open.append(m, controls);
            },
            .close => {
                const controls = open.pop() orelse Controls{};
                try bidi.appendSlice(m, controls.exit);
            },
            .text, .atomic => try bidi.appendSlice(m, text[item.start..item.end]),
            .out => try bidi.appendSlice(m, "\u{FFFC}"),
            .line_break => {
                var k = open.len;
                while (k > 0) {
                    k -= 1;
                    try bidi.appendSlice(m, open.items()[k].exit);
                }
                try bidi.appendSlice(m, block_controls.exit);
                at[i] = @intCast(bidi.len);
                try bidi.append(m, '\n');
                try bidi.appendSlice(m, block_controls.enter);
                for (open.items()) |controls| try bidi.appendSlice(m, controls.enter);
            },
        }
    }
    try bidi.appendSlice(m, block_controls.exit);
    // Each paragraph ends with a separator, the last too: its level
    // is the paragraph's (L1).
    try bidi.append(m, '\n');

    const levels = m.alloc(u8, bidi.len) orelse return error.OutOfMemory;
    defer m.free(u8, levels);
    const base: seam.Base = if (block_style.box.unicode_bidi == .plaintext) .first_strong else if (block_rtl) .right_to_left else .left_to_right;
    const found = c.l.fonts.levels(bidi.items(), base, levels);
    if (found) takeNextLevels(bidi.items(), levels) else @memset(levels, 0);
    c.levels_found = found;
    const paragraph_level: u8 = @intFromBool(block_rtl);

    try c.levels.reserve(m, text.len);
    c.levels.len = text.len;
    @memset(c.levels.items(), 0);
    try c.item_levels.reserve(m, items.len);
    c.item_levels.len = items.len;
    var nonzero = false;
    var first: u32 = 0;
    for (items, 0..) |item, i| {
        const level = levels[at[i]];
        c.item_levels.items()[i] = level;
        switch (item.kind) {
            .text, .atomic => @memcpy(c.levels.items()[item.start..item.end], levels[at[i]..][0 .. item.end - item.start]),
            .line_break => {
                try c.paragraphs.append(m, .{ .first = first, .level = if (found) level else paragraph_level });
                first = @intCast(i + 1);
            },
            else => {},
        }
    }
    try c.paragraphs.append(m, .{ .first = first, .level = if (found) levels[bidi.len - 1] else paragraph_level });
    for (c.levels.items()) |level| nonzero = nonzero or level != 0;
    for (c.item_levels.items()) |level| nonzero = nonzero or level != 0;
    for (c.paragraphs.items()) |p| nonzero = nonzero or p.level != 0;
    c.bidi = nonzero or rtl_box;
}

/// The level of the byte at `at` of the text: 0 where the lines keep
/// the content's order.
pub fn levelAt(c: *const Content, at: u32) u8 {
    if (!c.bidi or at >= c.levels.len) return 0;
    return c.levels.items()[at];
}

/// Whether a line may break between the characters of items `a` and
/// `b`: as the nearest box both are in wraps (CSS Text 3's 5.1).
pub fn wrapsBetween(c: *const Content, a: u32, b: u32) bool {
    const vs = c.vertical.items();
    var x = vs[a].parent;
    var y = vs[b].parent;
    var dx: u32 = 0;
    var dy: u32 = 0;
    var at = x;
    while (at != none) : (at = vs[at].parent) dx += 1;
    at = y;
    while (at != none) : (at = vs[at].parent) dy += 1;
    while (dx > dy) : (dx -= 1) x = vs[x].parent;
    while (dy > dx) : (dy -= 1) y = vs[y].parent;
    while (x != y) {
        x = vs[x].parent;
        y = vs[y].parent;
    }
    return wraps(if (x == none) c.block.style else c.items.items()[x].style);
}

/// Where the level that the byte at `at` has ends, before `end`.
pub fn levelEnd(c: *const Content, at: u32, end: u32) u32 {
    if (!c.bidi) return end;
    const levels = c.levels.items();
    var e = at + 1;
    while (e < end and levels[e] == levels[at]) e += 1;
    return e;
}

/// The level of item `item`: its U+FFFC's, its line feed's, a
/// text's first byte's.
pub fn itemLevel(c: *const Content, item: u32) u8 {
    if (!c.bidi or item >= c.item_levels.len) return 0;
    return c.item_levels.items()[item];
}

/// The level of the paragraph item `item` is in: the block's
/// `direction` where the lines keep the content's order.
pub fn paragraphLevel(c: *const Content, item: u32) u8 {
    const ps = c.paragraphs.items();
    if (ps.len == 0) return @intFromBool(c.block.style.text.direction == .rtl);
    var k = ps.len;
    while (k > 1 and ps[k - 1].first > item) k -= 1;
    return ps[k - 1].level;
}

/// How far the text from `start` to `end` of text item `item`, one
/// level's, moves the point, read in that level's direction: down
/// its column in a block of columns. Shaped with the letters of its
/// word beside it in the run it is shaped in (`aroundAt`), and with
/// the letters it joins beside it joined (`joinsAt`; since 1.57) -
/// down a column too, since 1.69.
pub fn widthOf(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing) i32 {
    return c.widthWith(item, start, end, spacing, c.aroundAt(start, end));
}

/// `widthOf` with the text `around` the piece it is shaped with: a
/// side shaped so joins by it, the other with a zero width joiner
/// where its letters join; where the seam shapes no text with what
/// is around it, every side that joins with a joiner (since 1.57).
/// Down a column the same, set as the column sets it
/// (`seam.Fonts.lengthAround`, since 1.69).
/// With `text-autospace`'s spaces in it (`autospaceIn`, since 1.73).
pub fn widthWith(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing, around: Around) i32 {
    return c.bareWidth(item, start, end, spacing, around) +| c.autospaceIn(start, end);
}

pub fn bareWidth(c: *const Content, item: Item, start: u32, end: u32, spacing: seam.Spacing, around: Around) i32 {
    if (c.symbolLength(item, start, end)) |length| return length;
    if (c.combined(item)) return combinedLength(item, start, end);
    const rtl = c.levelAt(start) & 1 != 0;
    const text = c.text.items();
    const font = item.face.?.font;
    const column = c.columnOf(item.style);
    const joins = c.joinsAt(start, end);
    if (around.any()) {
        const rest = Joins{ .before = joins.before and around.before == 0, .after = joins.after and around.after == 0 };
        if (shapedWidth(c.l, font, item.face.?.metrics.kerned, text[start - around.before .. start], text[start..end], text[end .. end + around.after], rest, spacing, column, rtl)) |width| return width;
    }
    if (joins.before or joins.after) return joinedWidth(c.l, font, text[start..end], joins, spacing, column, rtl);
    return c.l.fonts.lengthIn(font, text[start..end], spacing, column, rtl);
}

/// The bytes of the text before the piece from `start` to `end` and
/// after it that it is shaped with (`Around`, since 1.57): where it
/// begins a text item, the letters of its word at the end of the
/// texts before it that are shaped in one run with it - and where it
/// ends one, at the start of those after it -, as many as
/// `most_around` characters. Blink shapes the texts of one font,
/// spacing and direction together while what is between them is an
/// inline box's edge with no margin, border or padding, aligned on
/// the baseline and set apart for nothing bidirectional
/// (`breaksShaping`): `ال<span>سل</span>ام` kerned and joined as
/// `السلام`, `A<span>V</span>` kerned. A space ends the letters
/// taken; none are taken across levels. Down a column too (since
/// 1.69), from texts that stand as it does (`shapedAlike`), as Blink
/// shapes vertical text: `国<span>：</span>` shaped as Han, in
/// simplified Chinese its upright colon, Mongolian letters joined
/// across a span; before, each item down a column was shaped by
/// itself. A side of
/// characters no text shows alone (`ignorable`) - a soft hyphen a
/// line ends at, a joiner in a span of its own - is none (since
/// 1.68): it joins nothing, and the piece is joined by it as
/// `joinsAt` tells; before it, a shaper that takes them out, with no
/// glyph before them, would give the piece's first glyph their
/// cluster, as HarfBuzz does, and the glyph count as theirs.
pub fn aroundAt(c: *const Content, start: u32, end: u32) Around {
    if (start >= end) return .{};
    return c.seen(start, end, .{ .before = c.shapedBefore(start), .after = c.shapedAfter(end) });
}

/// `aroundAt` within a line's text, from `from` to `to`: no letters of
/// the lines before and after it, which a line's ends cut.
pub fn aroundIn(c: *const Content, start: u32, end: u32, from: u32, to: u32) Around {
    var around = c.aroundAt(start, end);
    around.before = @intCast(@min(around.before, start -| from));
    around.after = @intCast(@min(around.after, to -| end));
    return c.seen(start, end, around);
}

/// The bidi level of the first or the last character from byte
/// `from` to `to` that the bidirectional algorithm does not take out
/// (`takenOut`) - the one a piece's text beside it is shaped with
/// where it is of that level, as Blink shapes a run of one level: an
/// override's start at a text's end has the level of the text after
/// it (`takeNextLevels`), which is not shaped with the text before
/// it (`a&#x202E;l&#x202D;<span>c</span>`). Null where all are
/// embeddings' and overrides' starts and ends: a piece that shows
/// nothing - an override's start alone, as `::before { content:
/// "\202E" }` makes one - is shaped with nothing beside it, as the
/// shaper gives what it takes out to the glyph beside it, which
/// would be drawn twice. Where all are taken out but not all of
/// those - a soft hyphen alone, a hyphen where a line ends at it -,
/// the level of the first or last of them.
pub fn shownLevel(c: *const Content, from: u32, to: u32, which: enum { first, last }) ?u8 {
    const text = c.text.items();
    const end = @min(to, @as(u32, @intCast(text.len)));
    if (from >= end) return null;
    switch (which) {
        .first => {
            var at: usize = from;
            var shows = false;
            while (at < end) {
                const char_at: u32 = @intCast(at);
                const char = utf8.next(text[0..end], &at);
                if (!takenOut(char)) return c.levelAt(char_at);
                if (!embedding(char)) shows = true;
            }
            return if (shows) c.levelAt(from) else null;
        },
        .last => {
            var at: u32 = end;
            var shows: ?u32 = null;
            while (at > from) {
                const last = utf8.readLast(text[from..at]);
                at -= @intCast(last.length);
                if (!takenOut(last.char)) return c.levelAt(at);
                if (shows == null and !embedding(last.char)) shows = at;
            }
            return if (shows) |one| c.levelAt(one) else null;
        },
    }
}

/// Whether text item `it` is shaped by itself, with no letters of the
/// texts beside it (`aroundAt`): down a column of `text-orientation:
/// mixed`, where Blink shapes each inline box's text apart - with
/// the text about it as context, so that its letters still join
/// (`joinsAt`), but neither kerned nor ligated with it: `A<span>V
/// </span>A` down a column as long as `AVA` unkerned in Chrome 159,
/// `AV<span>A</span>` as `AV` kerned and `A`, where turned sideways
/// (`sideways`, `sideways-rl`) it is kerned as across (1.72). Not one
/// of no script (`scriptless`), shaped after its ideograph for its
/// script's forms.
pub fn shapedAlone(c: *const Content, it: Item) bool {
    const o = c.columnOf(it.style) orelse return false;
    return o == .mixed and !c.scriptless(it);
}

/// How many bytes before byte `at`, which a text item begins at, the
/// piece beginning there is shaped with (`aroundAt`).
pub fn shapedBefore(c: *const Content, at: u32) u8 {
    const text = c.text.items();
    if (at == 0 or at >= text.len or isSpace(text[at])) return 0;
    const items = c.items.items();
    const k = c.textItemAt(at, .starting) orelse return 0;
    if (c.shapedAlone(items[k])) return 0;
    const level = c.shownLevel(at, c.items.items()[k].end, .first) orelse return 0;
    var from = at;
    var taken: u32 = 0;
    var j = k;
    while (j > 0) {
        j -= 1;
        const it = items[j];
        switch (it.kind) {
            .open => if (breaksShaping(it.box, .start)) break,
            .close => if (breaksShaping(it.box, .end)) break,
            .text => {
                if (it.end == it.start) continue;
                if (it.end != from) break;
                if (!c.shapedAlike(it, items[k])) {
                    if (from == at and c.scriptless(items[k])) from = c.hanBefore(at, level);
                    break;
                }
                while (from > it.start and taken < most_around) {
                    const last = utf8.readLast(text[it.start..from]);
                    const char_at: u32 = from - @as(u32, @intCast(last.length));
                    if (last.char < 0x80 and isSpace(@intCast(last.char))) return @intCast(at - from);
                    if (c.levelAt(char_at) != level) return @intCast(at - from);
                    from = char_at;
                    taken += 1;
                }
                if (from > it.start) break;
            },
            else => break,
        }
    }
    return @intCast(at - from);
}

/// How many bytes after byte `at`, which a text item ends at, the
/// piece ending there is shaped with (`aroundAt`).
pub fn shapedAfter(c: *const Content, at: u32) u8 {
    const text = c.text.items();
    if (at == 0 or at >= text.len) return 0;
    // A piece that ends in a space is shaped with the one character
    // after it, which the space kerns with (`edgeKerning`), and one
    // that ends in a letter with the one space after it but for one
    // taken out at the end (`spacesTakenOut`): Blink shapes the run
    // whole across the edges of inline boxes (`<span>FIRST</span> `
    // kerned as `FIRST `).
    const spaced = isSpace(text[at - 1]);
    if (spaced and text[at - 1] != ' ') return 0;
    const items = c.items.items();
    const k = c.textItemAt(at, .ending) orelse return 0;
    if (spaced) {
        // Not where the space is of the script before it and what
        // follows of another (`spaceScriptDiffers`, 1.72).
        var next: usize = at;
        if (c.spaceScriptDiffers(at - 1, utf8.next(text, &next))) return 0;
    }
    if (c.shapedAlone(items[k])) return 0;
    const level = c.shownLevel(c.items.items()[k].start, at, .last) orelse return 0;
    var to = at;
    var taken: u32 = 0;
    var j = k + 1;
    while (j < items.len) : (j += 1) {
        const it = items[j];
        switch (it.kind) {
            .open => if (breaksShaping(it.box, .start)) break,
            .close => if (breaksShaping(it.box, .end)) break,
            .text => {
                if (it.end == it.start) continue;
                if (it.start != to) break;
                if (!c.shapedAlike(it, items[k])) {
                    if (to == at and c.scriptless(items[k])) to = c.hanAfter(at, level);
                    break;
                }
                while (to < it.end and taken < most_around) {
                    var next: usize = to;
                    const char = utf8.next(text[0..it.end], &next);
                    if (c.levelAt(to) != level) return @intCast(to - at);
                    if (char < 0x80 and isSpace(@intCast(char))) {
                        const kerns = !spaced and char == ' ' and taken == 0 and !c.spacesTakenOut(it, to);
                        return @intCast((if (kerns) next else to) - at);
                    }
                    to = @intCast(next);
                    taken += 1;
                    if (spaced) return @intCast(to - at);
                }
                if (to < it.end) break;
            },
            else => break,
        }
    }
    return @intCast(to - at);
}

/// Where the ideograph, kana or hangul nearest before byte `at` of
/// the text begins, with nothing but fullwidth punctuation between
/// (`seam.Fonts.scriptlessChar`) - at most `most_around` characters,
/// all of `level` -, which a text of no script at `at` is shaped
/// after (`scriptless`); `at` where there is none. Blink gives a
/// character of no script the script of the text before it in the
/// whole paragraph, across inline boxes and the texts in other
/// faces between: `国<b>）</b>’` shapes the quote as Han, in
/// simplified Chinese its corner bracket down a column, as the one
/// in `国）’` (since 1.69; before, only an ideograph just before it).
pub fn hanBefore(c: *const Content, at: u32, level: u8) u32 {
    const text = c.text.items();
    var from = at;
    var taken: u32 = 0;
    while (from > 0 and taken < most_around) : (taken += 1) {
        const last = utf8.readLast(text[0..from]);
        const char_at: u32 = from - @as(u32, @intCast(last.length));
        if (c.levelAt(char_at) != level) return at;
        if (ofHan(last.char)) return char_at;
        if (!seam.Fonts.scriptlessChar(last.char)) return at;
        from = char_at;
    }
    return at;
}

/// Where the ideograph, kana or hangul nearest after byte `at` ends,
/// with nothing but fullwidth punctuation between (`hanBefore`);
/// `at` where there is none.
pub fn hanAfter(c: *const Content, at: u32, level: u8) u32 {
    const text = c.text.items();
    var to: usize = at;
    var taken: u32 = 0;
    while (to < text.len and taken < most_around) : (taken += 1) {
        if (c.levelAt(@intCast(to)) != level) return at;
        var next = to;
        const char = utf8.next(text, &next);
        if (ofHan(char)) return @intCast(next);
        if (!seam.Fonts.scriptlessChar(char)) return at;
        to = next;
    }
    return at;
}

/// The text item, of some bytes, that begins at byte `at` - or ends
/// there.
pub fn textItemAt(c: *const Content, at: u32, side: enum { starting, ending }) ?u32 {
    const items = c.items.items();
    // The first item that ends at `at` or after it: the items are in
    // the order of the text.
    var lo: usize = 0;
    var hi: usize = items.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (items[mid].end < at) lo = mid + 1 else hi = mid;
    }
    var i = lo;
    while (i < items.len and items[i].start <= at) : (i += 1) {
        const item = items[i];
        if (item.kind != .text or item.end == item.start) continue;
        if (if (side == .starting) item.start == at else item.end == at) return @intCast(i);
    }
    return null;
}

/// Whether two text items are shaped in one run (`aroundAt`): in one
/// face, with the same letter and word spacing, neither set upright
/// as one. A bracket or dot `text-spacing-trim` set apart is of the
/// run of its face before it was (`trimPlain`; since 1.67), halved
/// or whole, as Blink shapes the run with `halt` on it alone: a
/// fullwidth colon shaped as Han beside its ideographs, in the
/// language's forms. Down a column, two set in one orientation
/// (`text-orientation`), as Blink's font for vertical text is of its
/// orientation (since 1.69).
pub fn shapedAlike(c: *const Content, a: Item, b: Item) bool {
    if (c.combined(a) or c.combined(b)) return false;
    if (a.face != b.face and c.trimPlain(a) != c.trimPlain(b)) return false;
    if (c.column and c.columnOf(a.style) != c.columnOf(b.style)) return false;
    const sa = spacingOf(c.l, a.style);
    const sb = spacingOf(c.l, b.style);
    return sa.letter == sb.letter and sa.word == sb.word;
}

/// Whether a text item is of fullwidth punctuation alone - the
/// brackets, dots and colons of CJK text -, which is of no script:
/// it is shaped with the one ideograph, kana or hangul beside it in
/// another face (`shapedBefore`, `shapedAfter`; since 1.67), so it
/// is shaped as that script, in the language's forms - as Blink
/// shapes each text in the script the paragraph's text around it
/// gives it: a colon in a `<span>` of its own in simplified
/// Chinese at the left of its square.
pub fn scriptless(c: *const Content, it: Item) bool {
    if (it.kind != .text or it.end == it.start) return false;
    return seam.Fonts.scriptless(c.text.items()[it.start..it.end]);
}

/// The face a text item is in apart from `text-spacing-trim`: a
/// bracket's or dot's of `trims` its plain one, which it is halved
/// from (since 1.67); any other's its own.
pub fn trimPlain(c: *const Content, it: Item) ?*const Face {
    const trims = c.trims.items();
    if (trims.len == 0) return it.face;
    const items = c.items.items();
    // The trims are in the order of their items, so of their text.
    var lo: usize = 0;
    var hi: usize = trims.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (items[trims[mid].item].start < it.start) lo = mid + 1 else hi = mid;
    }
    if (lo < trims.len and items[trims[lo].item].start == it.start and items[trims[lo].item].end == it.end) return trims[lo].plain;
    return it.face;
}

/// The letters the text from `start` to `end` joins beside it
/// (`joinsOf`) - down columns too since 1.69, as Blink shapes a
/// text with the text beside it in its context there as across:
/// Mongolian letters joined across a span in italics.
pub fn joinsAt(c: *const Content, start: u32, end: u32) Joins {
    var joins = joinsOf(c.l.unicode_base, c.text.items(), start, end);
    if (joins.before and c.partsAt(start)) joins.before = false;
    if (joins.after and c.partsAt(end)) joins.after = false;
    return joins;
}

/// Whether the letters on either side of byte `at` of the text are
/// kept apart, not joined (`joinsAt`), as Chrome sets them (since
/// 1.57): by a forced break - a line feed in Blink's text -, or an
/// inline box set apart for the bidirectional algorithm beginning or
/// ending there - `unicode-bidi: isolate`, `isolate-override` or
/// `plaintext`, a `<bdi>`, an element with `dir`. A float or a box
/// positioned absolutely between them keeps them joined, as in
/// Chrome; an inline block is a U+FFFC in the text, which joins
/// nothing.
pub fn partsAt(c: *const Content, at: u32) bool {
    const items = c.items.items();
    // The first item that ends at `at` or after it: the items are
    // in the order of the text.
    var lo: usize = 0;
    var hi: usize = items.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (items[mid].end < at) lo = mid + 1 else hi = mid;
    }
    var i = lo;
    while (i < items.len and items[i].start <= at) : (i += 1) {
        const item = items[i];
        if (item.start != at) continue;
        switch (item.kind) {
            .line_break => return true,
            .open, .close => switch (item.box.style.box.unicode_bidi) {
                .isolate, .isolate_override, .plaintext => return true,
                else => {},
            },
            .text, .atomic, .out => {},
        }
    }
    return false;
}

/// How far the word from `start` to `word_end` of text item `item`
/// moves the point, with its spaces after it up to `end`: kerned
/// with the first of them (`spaceKerning`), at a line's end too where
/// they hang - Chrome counts a glyph's kerning in its advance (`xx
/// AAAA` fits 61.36 pixels of Liberation Sans, its `A` and space 0.88
/// closer).
pub fn wordWidth(c: *const Content, item: Item, start: u32, word_end: u32, end: u32, spacing: seam.Spacing) i32 {
    // A word that begins with spaces of the script before them -
    // where the level changes after another script - shaped apart
    // from them, as its fragment is (`scriptCut`, 1.72).
    if (start < word_end and c.text.items()[start] == ' ') {
        if (c.scriptCut(item, start, word_end)) |cut| {
            if (cut == start + 1 or mem.allEqual(u8, c.text.items()[start .. cut - 1], ' ')) {
                return c.widthOf(item, start, cut, spacing) + c.wordWidth(item, cut, word_end, end, spacing);
            }
        }
    }
    const word = c.widthOf(item, start, word_end, spacing);
    if (word_end == start or word_end == end) return word;
    if (c.spacesTakenOut(item, word_end)) return word;
    return word + c.spaceKerning(item, word_end, .left);
}

/// Whether the spaces of text item `item` from byte `at` on are the
/// last of the block's text, or of its line before a forced break -
/// nothing after them but boxes ending, boxes out of the flow and
/// spaces - and collapse: Blink takes such spaces out of the text
/// before it shapes it (`NGInlineItemsBuilder`'s trailing
/// collapsible space), so the word before them is not kerned with
/// them - ` PA ` floated as wide as `PA` in Liberation Sans, where
/// the spaces a line wraps at hang and are shaped with it.
pub fn spacesTakenOut(c: *const Content, item: Item, at: u32) bool {
    const collapse = item.style.text.white_space_collapse;
    if (collapse != .collapse and collapse != .preserve_breaks) return false;
    const text = c.text.items();
    if (item.end > text.len or at > item.end) return false;
    for (text[at..item.end]) |char| switch (char) {
        ' ', '\t' => {},
        '\n' => if (collapse == .preserve_breaks) return true,
        else => return false,
    };
    const items = c.items.items();
    const k = c.textItemAt(item.start, .starting) orelse return false;
    for (items[k + 1 ..]) |next| switch (next.kind) {
        .close, .out => {},
        .line_break => return true,
        .text => for (text[next.start..next.end]) |char| switch (char) {
            ' ', '\t' => {},
            '\n' => if (next.style.text.white_space_collapse == .preserve_breaks) return true,
            else => return false,
        },
        else => return false,
    };
    return true;
}

/// How far the spaces from `word_end` to `end` of text item `item`
/// move the point: each its font's space with the spacing - as they
/// stand down a column -, the last kerned with what goes on after it
/// (`spaceKerning`).
pub fn spacesWidth(c: *const Content, item: Item, word_end: u32, end: u32, spacing: seam.Spacing) i32 {
    if (end == word_end) return 0;
    if (c.symbolLength(item, word_end, end)) |length| return length;
    if (c.column) return c.widthOf(item, word_end, end, spacing);
    const spaces: i32 = @intCast(end - word_end);
    const edge = if (end == item.end) c.edgeKerning(item) else 0;
    return spaces * (item.face.?.metrics.space + spacing.letter + spacing.word) + c.spaceKerning(item, end - 1, .right) + edge;
}

/// The text item shaped in one run with the text item `k` after it,
/// across the edges of inline boxes that do not break a run
/// (`shapedAfter`): the one starting where it ends; null for none.
pub fn runAfter(c: *const Content, k: u32) ?u32 {
    const items = c.items.items();
    const own = items[k];
    var j: usize = k + 1;
    while (j < items.len) : (j += 1) {
        const it = items[j];
        switch (it.kind) {
            .open => if (breaksShaping(it.box, .start)) return null,
            .close => if (breaksShaping(it.box, .end)) return null,
            .text => {
                if (it.end == it.start) continue;
                if (it.start != own.end or !c.shapedAlike(it, own)) return null;
                return @intCast(j);
            },
            else => return null,
        }
    }
    return null;
}

/// The kerning of the space text item `item` ends with with the
/// first character of the text item after it in the run
/// (`runAfter`), as `spaceKerning` has it inside an item and as the
/// piece is shaped with it (`shapedAfter`) - Blink shapes the run
/// whole, across the edges of inline boxes (` <span>Second` as
/// ` Second`). None where there is no such item, and where that
/// begins with a space too or the item does not end with one.
pub fn edgeKerning(c: *const Content, item: Item) i32 {
    if (!item.face.?.metrics.kerned or c.column or c.combined(item) or item.end <= item.start) return 0;
    const k = c.textItemAt(item.start, .starting) orelse return 0;
    const next = c.items.items()[c.runAfter(k) orelse return 0];
    const text = c.text.items();
    const last = utf8.readLast(text[item.start..item.end]);
    const from: u32 = item.end - @as(u32, @intCast(last.length));
    var after: usize = next.start;
    const first = utf8.next(text[0..next.end], &after);
    const to: u32 = @intCast(after);
    if (last.char != ' ' or first == ' ' or isSpace(text[next.start])) return 0;
    if (c.levelAt(from) != c.levelAt(to - 1)) return 0;
    if (c.spaceScriptDiffers(from, first)) return 0;
    const unspaced: seam.Spacing = .{};
    // The two together and each alone, none shaped with what is
    // beside them: the space alone is shaped with the character
    // after it (`shapedAfter`), which took the kerning out of both
    // sides (`Y<span>A </span>Y` 0.72 pixels wider than Chrome's in
    // 40 pixels of Liberation Sans), and the two together with what
    // follows them, which counted its kerning twice (1.72).
    const alone: Around = .{};
    return c.widthWith(item, from, to, unspaced, alone) - c.widthWith(item, from, item.end, unspaced, alone) - c.widthWith(next, next.start, to, unspaced, alone);
}

/// The kerning of the space at `space` in text item `item` with the
/// character on its `side` in the item, of its level: the two read
/// apart less the two read together, as a browser shapes an item
/// whole (Chrome: `die Ausleihzah-` in 179.66 pixels of Liberation
/// Sans, not 180.55, its space before `A` 0.88 narrower). 0 where the
/// font's measures are not kerned ones (`Metrics.kerned`), down a
/// column of text set upright (`text-orientation: upright`), in text
/// set upright as one. Down a column of text turned sideways - Latin
/// in one of `mixed` - as across (1.72): Chrome 159 kerns `Y ` before
/// a span there as `Y A`.
pub fn spaceKerning(c: *const Content, item: Item, space: u32, side: enum { left, right }) i32 {
    if (!item.face.?.metrics.kerned or c.columnOf(item.style) == .upright or c.combined(item)) return 0;
    const text = c.text.items();
    var from = space;
    var to = space + 1;
    switch (side) {
        .left => {
            if (space <= item.start) return 0;
            from = space - 1;
            while (from > item.start and text[from] & 0xC0 == 0x80) from -= 1;
        },
        .right => {
            if (to >= item.end) return 0;
            const next = text[to];
            if (next == ' ' or next == '\t' or next == '\n') return 0;
            const size: u32 = std.unicode.utf8ByteSequenceLength(next) catch 1;
            to = @min(to + size, item.end);
            var after: usize = space + 1;
            if (c.spaceScriptDiffers(space, utf8.next(text[0..to], &after))) return 0;
        },
    }
    if (c.levelAt(from) != c.levelAt(to - 1)) return 0;
    const unspaced: seam.Spacing = .{};
    // Kept with the layout for the bytes it was measured from and
    // how, which make it (`flow.Layout.keptMeasure`): a page of
    // words measures most of its pairs once, not each word's three
    // times more (1.72).
    const pieces = [3][2]u32{ .{ from, to }, if (side == .left) .{ from, space } else .{ space + 1, to }, .{ space, space + 1 } };
    var key: [48]u8 = undefined;
    var key_len: usize = 0;
    var lo: u32 = from;
    var hi: u32 = to;
    var arounds: [3]Around = undefined;
    // Pieces inside the item, none at its edges, are shaped with
    // nothing around them (`aroundAt`), as no item begins or ends
    // inside another.
    const inside = from > item.start and to < item.end;
    for (pieces, 0..) |piece, i| {
        arounds[i] = if (inside) .{} else c.aroundAt(piece[0], piece[1]);
        lo = @min(lo, piece[0] - arounds[i].before);
        hi = @max(hi, piece[1] + arounds[i].after);
    }
    const how: u8 = @intFromBool(side == .left);
    if (hi - lo <= key.len - 16) {
        for (pieces, arounds) |piece, around| {
            const joins = c.joinsAt(piece[0], piece[1]);
            key[key_len..][0..5].* = .{ @intCast(piece[0] - lo), @intCast(piece[1] - lo), around.before, around.after, @as(u8, @intFromBool(joins.before)) | @as(u8, @intFromBool(joins.after)) << 1 | (c.levelAt(piece[0]) & 1) << 2 };
            key_len += 5;
        }
        key[key_len] = if (c.columnOf(item.style)) |o| @intFromEnum(o) + 1 else 0;
        key_len += 1;
        @memcpy(key[key_len..][0 .. hi - lo], text[lo..hi]);
        key_len += hi - lo;
        if (c.l.keptMeasure(item.face.?, key[0..key_len], how)) |kern| return kern;
    } else key_len = 0;
    const other = c.widthWith(item, pieces[1][0], pieces[1][1], unspaced, arounds[1]);
    const kern = c.widthWith(item, from, to, unspaced, arounds[0]) - other - c.widthWith(item, space, space + 1, unspaced, arounds[2]);
    if (key_len > 0) c.l.keepMeasure(item.face.?, key[0..key_len], how, kern);
    return kern;
}

/// Whether the space at `space` is of another script than the
/// character `after` it: Blink gives a space the script of the text
/// before it (`ScriptRunIterator`) and shapes it in that run, not
/// with what follows - `ם T` not kerned as ` T`, Chrome 159 0.73
/// pixels wider in 40 pixels of Liberation Sans (1.72). Not where
/// nothing before it has a script, nor before a character of none;
/// Han and kana go together.
pub fn spaceScriptDiffers(c: *const Content, space: u32, after: u32) bool {
    const next = c.scriptOf(after);
    if (next == unicode.SCRIPT_COMMON or next == unicode.SCRIPT_INHERITED) return false;
    const text = c.text.items();
    var at: usize = space;
    var looked: u32 = 0;
    while (at > 0 and looked < most_script_back) : (looked += 1) {
        const last = utf8.readLast(text[0..at]);
        at -= last.length;
        const own = c.scriptOf(last.char);
        if (own == unicode.SCRIPT_COMMON or own == unicode.SCRIPT_INHERITED) continue;
        return own != next and !(ideographic(own) and ideographic(next));
    }
    return false;
}

/// The script of `char` (`unicode.CharScript`): an ASCII letter's
/// Latin and the rest of ASCII common, as Unicode has them, without
/// asking the library - a page of words asks for most of its spaces.
pub fn scriptOf(c: *const Content, char: u32) u32 {
    if (char < 0x80) return if (std.ascii.isAlphabetic(@intCast(char))) script_latin else unicode.SCRIPT_COMMON;
    return c.l.unicode_base.CharScript(char, unicode.UNICODE_SCRIPT);
}

/// The place after the first space from `from` to `to` of text item
/// `item` - not its last byte - that is of another script than what
/// follows it (`spaceScriptDiffers`); null for none, and where the
/// item's font's measures are not kerned ones, the space shaped
/// with it then changing nothing.
pub fn scriptCut(c: *const Content, item: Item, from: u32, to: u32) ?u32 {
    if (!item.face.?.metrics.kerned or c.column or to <= from + 1) return null;
    const text = c.text.items();
    var at = from;
    while (at + 1 < to) : (at += 1) {
        if (text[at] != ' ') continue;
        const next = text[at + 1];
        if (next == ' ' or next == '\t' or next == '\n') continue;
        // Letters of Latin on both sides are of one script.
        const before: u8 = if (at > 0) text[at - 1] else ' ';
        if (next < 0x80 and before < 0x80 and std.ascii.isAlphanumeric(before)) continue;
        var after: usize = at + 1;
        if (c.spaceScriptDiffers(at, utf8.next(text[0..to], &after))) return at + 1;
    }
    return null;
}

/// How far `text` in text item `item`'s font moves the point, read
/// as `rtl` says: down its column in a block of columns.
pub fn lengthOf(c: *const Content, item: Item, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (c.column) return c.l.fonts.lengthIn(item.face.?.font, text, spacing, c.columnOf(item.style), rtl);
    return c.l.fonts.widthRead(item.face.?.font, text, spacing, rtl);
}

/// The text beside the piece from `start` to `end` of text fragment
/// `f` that it is shaped with where a justified line cuts the
/// fragment there (`justify`, since 1.67): at the fragment's ends
/// what the fragment is shaped with (`aroundIn`), else as many as
/// `most_around` characters of its text beside the piece and of
/// that - no space among them, none on a side the piece has a space
/// at; down columns too since 1.69 -, as the whole fragment was shaped: a
/// fullwidth colon cut from the ideographs before it still shaped
/// as Han, in its language's forms, as Blink shapes a line before
/// it justifies it. A side of characters no text shows alone is
/// none (`seen`).
pub fn pieceAround(c: *const Content, f: box_mod.Fragment, start: u32, end: u32) Around {
    if (start >= end) return .{};
    const text = c.text.items();
    var around: Around = .{ .before = f.around_before, .after = f.around_after };
    if (start > f.start) {
        const low = f.start - f.around_before;
        var from = start;
        var taken: u32 = 0;
        if (!isSpace(text[start])) while (from > low and taken < most_around) {
            const last = utf8.readLast(text[low..from]);
            if (last.char < 0x80 and isSpace(@intCast(last.char))) break;
            from -= @intCast(last.length);
            taken += 1;
        };
        around.before = @intCast(@min(start - from, std.math.maxInt(u8)));
    }
    if (end < f.end) {
        const high = f.end + f.around_after;
        var to = end;
        var taken: u32 = 0;
        if (!isSpace(text[end - 1])) while (to < high and taken < most_around) {
            var next: usize = to;
            const char = utf8.next(text[0..high], &next);
            if (char < 0x80 and isSpace(@intCast(char))) break;
            to = @intCast(next);
            taken += 1;
        };
        around.after = @intCast(@min(to - end, std.math.maxInt(u8)));
    }
    return c.seen(start, end, around);
}

/// How wide the piece from `start` to `end` of text fragment `f` is
/// with `spacing`, shaped with the text beside it (`pieceAround`) as
/// it is drawn - down its column in a block of columns.
pub fn pieceLength(c: *const Content, item: Item, f: box_mod.Fragment, start: u32, end: u32, spacing: seam.Spacing) i32 {
    if (c.symbolLength(item, start, end)) |length| return length;
    const text = c.text.items();
    const around = c.pieceAround(f, start, end);
    if (around.any() and !c.combined(item)) {
        if (c.l.fonts.lengthAround(item.face.?.font, text[start - around.before .. start], text[start..end], text[end .. end + around.after], spacing, c.columnOf(item.style), f.rtl())) |w| return w;
    }
    return c.lengthOf(item, text[start..end], spacing, f.rtl());
}

/// The block's own marker `b` where it is inside and Blink sets it
/// as a symbol (`symbolOf`, since 1.71): which symbol.
pub fn insideSymbol(c: *const Content, b: *const Box) ?Symbol {
    const marker = c.block.marker orelse return null;
    if (b != marker or c.block.flags.marker_outside) return null;
    // `list-style-image`'s picture in its place is set off as a
    // picture is (`Builder.makeMarker`).
    const run = b.first orelse return null;
    if (run.kind != .text) return null;
    return symbolOf(b);
}

/// The length of the piece from `start` to `end` of a text item of
/// an inside marker Blink sets as a symbol (`insideSymbol`): the
/// symbol's width (`symbolWidth`) for its first character, which is
/// the symbol, nothing for the suffix's space after it - as Blink
/// measures the marker's whole text (`LineBreaker`, since 1.71);
/// null for any other text.
pub inline fn symbolLength(c: *const Content, item: Item, start: u32, end: u32) ?i32 {
    const symbol = c.symbol orelse return null;
    if (item.kind != .text or item.box.parent != c.block.marker) return null;
    if (start > item.start or end <= item.start) return 0;
    return symbolWidth(symbol, item.face.?);
}

/// Whether text item `item` is set across as one upright unit
/// (`combinedIn`, since 1.34).
pub fn combined(c: *const Content, item: Item) bool {
    return c.combines and item.kind == .text and combinedIn(c.block.style.text.writing_mode, item.style);
}

/// Whether `style` is the line's own in a select's inner block, its
/// `line-height` `normal`: as high as its font's ascent and descent
/// without the gap the font asks between lines, as Chrome's select's
/// line is, whatever it looks like (measured in Liberation Sans and
/// Serif from 13.33 to 40 pixels: a pixel less than a block's from
/// 16; since 1.46).
pub fn menuLine(c: *const Content, style: *const css.Style) bool {
    if (style != c.block.style or !c.block.flags.field_inner or style.font.line_height.kind != .normal) return false;
    const field = c.block.parent orelse return false;
    return field.field == .menu;
}

/// How far the fonts other than its own that the text from `start`
/// to `end` of text item `item` is drawn in reach above the line it
/// stands on and below it, each with the leading its own line asks
/// (`seam.Fonts.fallbacks`): what a line counts of them where the
/// item's `line-height` is `normal`, as Blink unites the fonts a text
/// is drawn in into its box's (`InlineBoxState::AccumulateUsedFonts`,
/// since 1.57) - in a block of columns, each font's line split as
/// its orientation splits it (`verticalIn`). Null where it is drawn
/// in its own font alone, which a text of ASCII is taken to be, or
/// its line height is not `normal`.
///
/// A text `text-fit` scales counts its own font too: its line, with
/// its leading split, at the size the text was laid out at, scaled
/// (`Face.fit_from`) - Blink's shape result is of that size, the
/// half of the leading above down to a whole pixel there (since
/// 1.73): its line box that much higher than its strut alone.
pub fn fallbackReach(c: *const Content, item: Item, start: u32, end: u32) ?[2]i32 {
    if (item.kind != .text or item.style.font.line_height.kind != .normal or c.menuLine(item.style)) return null;
    const face = item.face orelse return null;
    var reach: [2]i32 = .{ std.math.minInt(i32), std.math.minInt(i32) };
    if (face.fit_from) |base| if (c.columnOf(item.style) == null) {
        const v = verticalLed(base.metrics.normalLineHeight(), base.metrics.ascent, base.metrics.descent);
        const s: f64 = face.fit;
        reach = .{ @intFromFloat(@round(@as(f64, @floatFromInt(v.ascent)) * s)), @intFromFloat(@round(@as(f64, @floatFromInt(v.descent)) * s)) };
    };
    const own: ?[2]i32 = if (reach[0] == std.math.minInt(i32)) null else reach;
    const text = c.text.items()[@min(start, c.text.len)..@min(end, c.text.len)];
    for (text) |byte| {
        if (byte >= 0x80) break;
    } else return own;
    var lines: [8]seam.Fonts.Line = undefined;
    const n = c.l.fonts.fallbacks(face.font, text, &lines);
    if (n == 0) return own;
    for (lines[0..n]) |line| {
        const m = seam.Metrics{ .ascent = line.ascent, .descent = line.descent, .line_gap = line.line_gap };
        const sides: [2]i32 = if (c.columnOf(item.style)) |o| o.sides(&m) else .{ m.ascent, m.descent };
        const v = verticalLed(m.normalLineHeight(), sides[0], sides[1]);
        reach = .{ @max(reach[0], v.ascent), @max(reach[1], v.descent) };
    }
    return reach;
}

/// How far the em boxes of the fonts the text from `start` to `end`
/// of text item `item` is drawn in reach above the line it stands on
/// and below it, as Blink measures a ruby's base and annotation by
/// them (`ComputeEmHeight`), whatever its line height: those of its
/// own font, where any of its characters is in it, and of the
/// fallbacks the rest is drawn in (`seam.Fonts.fallbacks`), each
/// split as its typographic line splits it (`Metrics.emBox`) - about
/// the central baseline in a column of mixed or upright text, half
/// and half -, each side up to a whole pixel and no further than its
/// own font's content area reaches there. Since 1.62.
pub fn emReach(c: *const Content, item: Item, start: u32, end: u32) [2]i32 {
    const face = item.face orelse return .{ 0, 0 };
    const text = c.text.items()[@min(start, c.text.len)..@min(end, c.text.len)];
    return emSides(c.l.fonts, face, text, c.columnOf(item.style));
}

/// How far the em boxes of the text of the base of the ruby column
/// whose `open` item is `column` - the items put in after it - reach
/// from the block's baseline, up and down (`emReach`): what Blink
/// sets the column's annotations on (`RubyBlockPositionCalculator`);
/// the column's own font's em box where the base holds no text.
/// Since 1.62.
pub fn baseEm(c: *const Content, column: u32) [2]i32 {
    const items = c.items.items();
    const verticals = c.vertical.items();
    var reach: ?[2]i32 = null;
    for (items[column + 1 ..], verticals[column + 1 ..]) |item, v| {
        if (item.kind != .text or item.end <= item.start) continue;
        const em = c.emReach(item, item.start, item.end);
        const at: [2]i32 = .{ em[0] - v.shift, em[1] + v.shift };
        reach = if (reach) |r| .{ @max(r[0], at[0]), @max(r[1], at[1]) } else at;
    }
    if (reach) |r| return r;
    const cv = verticals[column];
    const face = items[column].face orelse return .{ cv.font_ascent - cv.shift, cv.font_descent + cv.shift };
    const own: [2]i32 = if (c.columnOf(items[column].style)) |o| o.sides(&face.metrics) else .{ face.metrics.ascent, face.metrics.descent };
    const box = face.metrics.emBox(face.size);
    return .{ @min(box[0], own[0]) - cv.shift, @min(box[1], own[1]) + cv.shift };
}

/// Where what hangs at the end of the unit or run from `at` to `end` of
/// text item `item` begins: its spaces, and its ideographic spaces
/// (U+3000), which Blink hangs as other space separators with the
/// spaces and tabs after them (`IsHangingSpace`, since 1.67) - but not
/// where white space collapses and the run of white space they are in
/// begins with a space: Blink ends the line after that space, and the
/// ideographic spaces begin the next as its content.
pub fn hangStart(text: []const u8, item: Item, at: u32, end: u32) u32 {
    const w = hangingFrom(text, at, end);
    if (item.style.text.white_space_collapse == .preserve) return w;
    const run = hangingFrom(text, item.start, end);
    if (run < end and text[run] != ' ' and text[run] != '\t') return w;
    var e = end;
    while (e > at and (text[e - 1] == ' ' or text[e - 1] == '\t')) e -= 1;
    return e;
}

/// Where the spaces, tabs and ideographic spaces at the end of
/// `text[from..end]` begin.
pub fn hangingFrom(text: []const u8, from: u32, end: u32) u32 {
    var at = end;
    while (at > from) {
        if (text[at - 1] == ' ' or text[at - 1] == '\t') {
            at -= 1;
        } else if (at >= from + 3 and mem.eql(u8, text[at - 3 .. at], ideographic_space)) {
            at -= 3;
        } else break;
    }
    return at;
}

pub const ideographic_space = "\u{3000}";

/// Whether `text` is spaces only.
pub fn allBlank(text: []const u8) bool {
    for (text) |ch| {
        if (ch != ' ') return false;
    }
    return true;
}

pub fn isSpace(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == '\x0C';
}

/// Whether `ch` is white space to a text whose white space is set as
/// `collapse`: a form feed is no white space where white space
/// collapses, but a character of its own - drawn as one the font lacks
/// -, as Blink keeps it (since 1.62).
pub fn spaceIn(collapse: css.WhiteSpaceCollapse, ch: u8) bool {
    if (ch == '\x0C' and (collapse == .collapse or collapse == .preserve_breaks)) return false;
    return isSpace(ch);
}

/// Whether `ch` is left out of a text whose white space is set as
/// `collapse`: a carriage return and a form feed where spaces are kept,
/// which Blink neither shapes nor draws (`ShouldIgnore`, since 1.62).
pub fn ignoredIn(collapse: css.WhiteSpaceCollapse, ch: u8) bool {
    return (ch == '\r' or ch == '\x0C') and (collapse == .preserve or collapse == .break_spaces);
}

/// Which sides of a piece of a block's text join the letters beside it
/// (`joinsOf`): its first letter the one before it, its last the one
/// after it. Since 1.57.
pub const Joins = struct { before: bool = false, after: bool = false };

/// How many characters a piece's neighbour is looked for past the marks
/// and controls that join nothing themselves.
pub const most_passed = 8;

/// Whether the piece from `start` to `end` of a block's `text` joins
/// the letters beside it, in a script whose letters join (Arabic,
/// Syriac, N'Ko, Mongolian and the like, unicode.library's
/// `CharJoining`): its first letter - past the marks and controls,
/// which are passed over - one that joins what is before it, and the
/// nearest letter before it one that joins what is after it; and so at
/// its end. As Chrome shapes each piece of a text with the whole text
/// as its context (HarfBuzz's), whatever cuts it - an inline box's edge,
/// even one with padding or of another font, `::first-letter`, a line
/// broken inside a word, at a soft hyphen too -, the piece is measured
/// and drawn with a zero width joiner on each side it joins (CSS Text
/// 3's 7.3): it takes no room and gives the letters there their joined
/// forms. A space, an inline block's U+FFFC or a line feed between
/// joins nothing. Since 1.57.
pub fn joinsOf(unicode_base: *UnicodeBase, text: []const u8, start: u32, end: u32) Joins {
    if (start >= end or end > text.len) return .{};
    var joins: Joins = .{};
    // A character of ASCII joins nothing: Latin text asks nothing.
    if (start > 0 and text[start] >= 0x80 and text[start - 1] >= 0x80) {
        const first = solidAfter(unicode_base, text[start..end]);
        const before = solidBefore(unicode_base, text[0..start]);
        joins.before = joinsBack(first) and joinsOn(before);
    }
    if (end < text.len and text[end - 1] >= 0x80 and text[end] >= 0x80) {
        const last = solidBefore(unicode_base, text[start..end]);
        const after = solidAfter(unicode_base, text[end..]);
        joins.after = joinsOn(last) and joinsBack(after);
    }
    return joins;
}

/// The joining type of the first character of `text` that is not passed
/// over (`UNICODE_JOIN_TRANSPARENT`); none where there is none near.
pub fn solidAfter(unicode_base: *UnicodeBase, text: []const u8) u32 {
    var at: usize = 0;
    var seen: usize = 0;
    while (at < text.len and seen < most_passed) : (seen += 1) {
        const char = utf8.next(text, &at);
        if (isolate(char)) return unicode.UNICODE_JOIN_NONE;
        const kind = unicode_base.CharJoining(char);
        if (kind != unicode.UNICODE_JOIN_TRANSPARENT) return kind;
    }
    return unicode.UNICODE_JOIN_NONE;
}

/// An isolate's start or its end (U+2066 to U+2069): what is on its
/// two sides is not joined, though Unicode passes over it as a format
/// character - as Chrome sets it.
pub fn isolate(char: u32) bool {
    return char >= 0x2066 and char <= 0x2069;
}

/// The joining type of the last character of `text` that is not passed
/// over; none where there is none near.
pub fn solidBefore(unicode_base: *UnicodeBase, text: []const u8) u32 {
    var end = text.len;
    var seen: usize = 0;
    while (end > 0 and seen < most_passed) : (seen += 1) {
        const last = utf8.readLast(text[0..end]);
        end -= last.length;
        if (isolate(last.char)) return unicode.UNICODE_JOIN_NONE;
        const kind = unicode_base.CharJoining(last.char);
        if (kind != unicode.UNICODE_JOIN_TRANSPARENT) return kind;
    }
    return unicode.UNICODE_JOIN_NONE;
}

/// A character of this joining type joins the one before it.
pub fn joinsBack(kind: u32) bool {
    return switch (kind) {
        unicode.UNICODE_JOIN_RIGHT, unicode.UNICODE_JOIN_DUAL, unicode.UNICODE_JOIN_CAUSING, unicode.UNICODE_JOIN_ALAPH, unicode.UNICODE_JOIN_DALATH_RISH => true,
        else => false,
    };
}

/// A character of this joining type joins the one after it.
pub fn joinsOn(kind: u32) bool {
    return switch (kind) {
        unicode.UNICODE_JOIN_LEFT, unicode.UNICODE_JOIN_DUAL, unicode.UNICODE_JOIN_CAUSING => true,
        else => false,
    };
}

/// The bytes of a block's text before a piece of it and after it that
/// it is shaped with (`Content.aroundAt`, since 1.57).
pub const Around = struct {
    before: u8 = 0,
    after: u8 = 0,

    pub fn any(a: Around) bool {
        return a.before != 0 or a.after != 0;
    }
};

/// How far `text`, a text of its own - a marker's, an option's label -,
/// moves the point in `font`: each stretch of one bidirectional level
/// measured read as that level is, as Blink shapes the text and the
/// painter draws a marker's (`paint.Painter.markerRuns`) - an Arabic
/// `ال` in a list read from left to right shaped from the right, joined,
/// not turned as an override's (1.72). `rtl` its own direction; as one
/// text where the seam gives no levels.
pub fn widthInLevels(l: *Layout, font: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (!rtl) {
        for (text) |ch| {
            if (ch >= 0x80) break;
        } else return l.fonts.width(font, text, spacing);
    }
    var levels: [256]u8 = undefined;
    if (text.len > levels.len or !l.fonts.levels(text, if (rtl) .right_to_left else .left_to_right, levels[0..text.len])) return l.fonts.widthRead(font, text, spacing, rtl);
    // UAX #9's L1: the white space that ends it at its own level.
    var end = text.len;
    while (end > 0 and (text[end - 1] == ' ' or text[end - 1] == '\t')) : (end -= 1) levels[end - 1] = @intFromBool(rtl);
    var total: i32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        var e = at + 1;
        while (e < text.len and levels[e] == levels[at]) e += 1;
        total +|= l.fonts.widthRead(font, text[at..e], spacing, levels[at] & 1 != 0);
        at = e;
    }
    return total;
}

/// How many characters before a space are looked through for its script
/// (`Content.spaceScriptDiffers`).
pub const most_script_back = 64;

/// Latin's four letters, `Latn` (`Content.scriptOf`).
pub const script_latin: u32 = 0x4C61_746E;

/// Whether `script` is Han, Hiragana or Katakana, which Blink shapes in
/// one run.
pub fn ideographic(script: u32) bool {
    return script == 0x48616E69 or script == 0x48697261 or script == 0x4B616E61;
}

/// The most characters of the texts beside a piece it is shaped with
/// (`Around`): what a font's kerning, joining and ligatures look at.
pub const most_around = 8;

/// Whether an inline box's edge on `side` - the side its text starts
/// on, or ends on - cuts a run of shaping, as Blink's
/// `ShouldBreakShapingBeforeBox` and `...AfterBox` have it (CSS Text 3's
/// 7.3): a margin, a border or padding there, a `vertical-align` other
/// than `baseline`, or the box set apart for the bidirectional
/// algorithm (`unicode-bidi`), which puts a control in Blink's text.
pub fn breaksShaping(b: *const Box, side: enum { start, end }) bool {
    const rtl = b.style.text.direction == .rtl;
    const at: usize = if ((side == .start) != rtl) left else right;
    return hasEdge(b, at) or b.style.box.vertical_align.kind != .baseline or b.style.box.unicode_bidi != .normal;
}

/// How far `text` moves the point in `font` shaped with `before` and
/// `after` it (`seam.Fonts.lengthAround`) - down a column set as
/// `column` says where there is one (since 1.69) -, and with the zero
/// width joiners `joins` asks for on its other sides (`joinsOf`); null
/// where the seam shapes no text with what is around it.
pub fn shapedWidth(l: *Layout, font: *anyopaque, kerned: bool, before: []const u8, text: []const u8, after: []const u8, joins: Joins, spacing: seam.Spacing, column: ?seam.Orientation, rtl: bool) ?i32 {
    // Kept with the layout for its bytes and how they were shaped
    // (`flow.Layout.keptMeasure`): a piece beside an inline box's edge
    // measured once, not again as each line, each width tried and each
    // layout after the first measures it (1.72).
    var key: [64]u8 = undefined;
    var key_len: usize = 0;
    const how = shaped_width_how;
    if (spacing.letter == 0 and spacing.word == 0 and before.len + text.len + after.len + 4 <= key.len) {
        key[0..4].* = .{ @intCast(before.len), @intCast(text.len), @as(u8, @intFromBool(joins.before)) | @as(u8, @intFromBool(joins.after)) << 1 | @as(u8, @intFromBool(rtl)) << 2, if (column) |o| @intFromEnum(o) + 1 else 0 };
        key_len = 4;
        for ([_][]const u8{ before, text, after }) |part| {
            @memcpy(key[key_len..][0..part.len], part);
            key_len += part.len;
        }
        if (l.keptMeasure(font, key[0..key_len], how)) |width| return width;
    }
    const width = if (kerned and pairKerned(before, text, after, joins, column, rtl))
        l.fonts.lengthIn(font, text, spacing, column, rtl) + pairKerning(l, font, text[text.len - 1], after[0])
    else width: {
        var room: [256]u8 = undefined;
        var owned = false;
        const joined = if (joins.before or joins.after) box_mod.joinedText(l.memory, text, joins.before, joins.after, &room, &owned) orelse text else text;
        defer if (owned) l.memory.free(u8, @constCast(joined));
        break :width l.fonts.lengthAround(font, before, joined, after, spacing, column, rtl) orelse return null;
    };
    if (key_len > 0) l.keepMeasure(font, key[0..key_len], how, width);
    return width;
}

/// Whether `text` shaped with `before` and `after` it is as wide as
/// alone with the kerning of its last character and the one after it
/// (`pairKerning`), in a font whose measures are kerned ones
/// (`seam.Metrics.kerned`): nothing before it and one character after
/// it, both ASCII and one a space - two letters may join in a ligature,
/// `of<span>f</span>` its `ff` -, read from left to right along a line,
/// nothing joined. A space
/// and the letter beside it across an inline box's edge
/// (`Content.shapedAfter`) kern as a pair and no more - Liberation
/// Sans's `fluff <span>Tower</span>`, its space before `T` -, so the
/// piece is not shaped again with what follows it on each line and
/// width a layout tries, its width alone and the pair's kept by the
/// seam (1.72).
pub fn pairKerned(before: []const u8, text: []const u8, after: []const u8, joins: Joins, column: ?seam.Orientation, rtl: bool) bool {
    if (before.len != 0 or after.len != 1 or text.len == 0 or joins.before or joins.after or column != null or rtl) return false;
    const last = text[text.len - 1];
    return after[0] < 0x80 and last < 0x80 and (after[0] == ' ' or last == ' ');
}

/// The kerning of ASCII characters `first` and `second` in `font`, the
/// two together less each alone, unspaced; kept with the layout
/// (`flow.Layout.keptMeasure`).
pub fn pairKerning(l: *Layout, font: *anyopaque, first: u8, second: u8) i32 {
    const pair = [2]u8{ first, second };
    if (l.keptMeasure(font, &pair, pair_kerning_how)) |kern| return kern;
    const unspaced: seam.Spacing = .{};
    const kern = l.fonts.width(font, &pair, unspaced) - l.fonts.width(font, pair[0..1], unspaced) - l.fonts.width(font, pair[1..2], unspaced);
    l.keepMeasure(font, &pair, pair_kerning_how, kern);
    return kern;
}

/// The measure `pairKerning` keeps (`flow.Measured.how`).
pub const pair_kerning_how = 3;

/// The measure `shapedWidth` keeps (`flow.Measured.how`), beside the
/// kernings of spaces' sides 0 and 1.
pub const shaped_width_how = 2;

/// How far `text` moves the point in `font` with the zero width joiners
/// `joins` asks for beside it (`joinsOf`) - down a column set as
/// `column` says where there is one (since 1.69); as it is alone where
/// there is not the memory.
pub fn joinedWidth(l: *Layout, font: *anyopaque, text: []const u8, joins: Joins, spacing: seam.Spacing, column: ?seam.Orientation, rtl: bool) i32 {
    var room: [256]u8 = undefined;
    var owned = false;
    const joined = box_mod.joinedText(l.memory, text, joins.before, joins.after, &room, &owned) orelse return l.fonts.lengthIn(font, text, spacing, column, rtl);
    defer if (owned) l.memory.free(u8, joined);
    return l.fonts.lengthIn(font, joined, spacing, column, rtl);
}

/// The capital sigma, which `lowercase` lowers to `ς` at a word's end.
pub const capital_sigma: u32 = 0x3A3;

/// Whether a character of a text in `font-variant-emoji: shown`
/// that begins with the byte `ch` may be an emoji `selectorFor` gives a
/// selector: none with `normal` and `unicode`, any but ASCII with
/// `text`, and a keycap's digit, `#` and `*` too with `emoji`.
pub fn mayPresent(shown: css.VariantEmoji, ch: u8) bool {
    return switch (shown) {
        .text => ch >= 0x80,
        .emoji => ch >= 0x80 or ch == '#' or ch == '*' or (ch >= '0' and ch <= '9'),
        .normal, .unicode => false,
    };
}

/// The variation selector `font-variant-emoji: shown` puts behind the
/// emoji `char`, `length` bytes at `at` in `text`, as Chrome draws it:
/// U+FE0E (its text) behind one drawn as a picture by default with
/// `text`, U+FE0F (its picture) behind one drawn as text by default -
/// a heart, a digit, `©` - with `emoji`. graphics.library draws one
/// with no selector as Unicode has it by default, so `unicode` asks for
/// none, as `normal`. None either where a selector stands behind it
/// already, or where it is part of a sequence that is drawn as a whole:
/// a flag's regional indicators, what a joiner (U+200D) stands before
/// or behind, a pictograph before a skin tone or tag characters.
pub fn selectorFor(unicode_base: *UnicodeBase, shown: css.VariantEmoji, text: []const u8, at: usize, length: usize, char: u32) ?u32 {
    const selector: u32 = switch (unicode_base.CharEmoji(char)) {
        .picture, .toned_picture => if (shown == .text) 0xFE0E else return null,
        .text, .toned_text => if (shown == .emoji) 0xFE0F else return null,
        .none, .tone => return null,
    };
    if (char >= 0x1F1E6 and char <= 0x1F1FF) return null;
    if (at >= 3 and std.mem.eql(u8, text[at - 3 .. at], "\u{200D}")) return null;
    if (at + length < text.len) {
        const next = utf8.read(text[at + length ..]).char;
        if (next == 0xFE0E or next == 0xFE0F or next == 0x200D or (next >= 0xE0020 and next <= 0xE007F) or
            unicode_base.CharEmoji(next) == .tone) return null;
    }
    return selector;
}

/// Whether `text` holds nothing but what a word's case reads past
/// (unicode.library's `IsCaseIgnorable`).
pub fn onlyIgnorable(unicode_base: *UnicodeBase, text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        if (!unicode_base.IsCaseIgnorable(utf8.next(text, &at))) return false;
    }
    return true;
}

/// A walk through a text item's source beside the block's text it came
/// to: its white space collapsed again from where the item began, as
/// `addText` collapsed it, and a character `text-transform` wrote
/// otherwise taken whole, as its anchor says.
pub const Walk = struct {
    src: []const u8,
    collapse: css.WhiteSpaceCollapse,
    /// The anchors from the first at or after the item's start.
    anchors: []const box_mod.Anchor,
    /// The item's end in the block's text.
    end: u32,
    /// The next byte of the source, the byte of the block's text it
    /// comes to, and whether a space that collapses was put in last.
    i: usize,
    out: u32,
    after: bool,

    pub fn of(anchors: []const box_mod.Anchor, item: *const Item) Walk {
        var low: usize = 0;
        var high: usize = anchors.len;
        while (low < high) {
            const middle = low + (high - low) / 2;
            if (anchors[middle].start < item.start) low = middle + 1 else high = middle;
        }
        return .{
            .src = item.box.text,
            .collapse = item.style.text.white_space_collapse,
            .anchors = anchors[low..],
            .end = item.end,
            .i = item.source,
            .out = item.start,
            .after = item.after_space,
        };
    }

    /// A byte of the source, a character an anchor holds, or a white
    /// space, and what it came to in the block's text - nothing for a
    /// space that collapsed.
    pub const Step = struct {
        from: usize,
        to: usize,
        start: u32,
        end: u32,
        /// White space, as it was collapsed or kept.
        space: bool,
        /// A character `text-transform` wrote otherwise.
        anchored: bool = false,
    };

    /// The next step; null at the item's end: its end in the block's
    /// text, a line feed kept, or the end of its source.
    pub fn next(w: *Walk) ?Step {
        if (w.i >= w.src.len or w.out >= w.end) return null;
        const from = w.i;
        const start = w.out;
        if (w.anchors.len > 0 and w.anchors[0].source == from and w.anchors[0].start == start) {
            const a = w.anchors[0];
            w.anchors = w.anchors[1..];
            w.i = a.source_end;
            w.out = a.end;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = isSpace(w.src[from]), .anchored = true };
        }
        const ch = w.src[from];
        if (ignoredIn(w.collapse, ch)) {
            w.i += 1;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = true };
        }
        if (!spaceIn(w.collapse, ch)) {
            w.i += 1;
            w.out += 1;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = false };
        }
        switch (w.collapse) {
            .collapse, .preserve_breaks => {
                if (w.collapse == .preserve_breaks and ch == '\n') return null;
                if (!w.after) {
                    w.out += 1;
                    w.after = true;
                }
            },
            .preserve, .break_spaces => {
                if (ch == '\n') return null;
                w.out += 1;
            },
            .preserve_spaces => w.out += 1,
        }
        w.i += 1;
        return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = true };
    }
};

/// The byte of its box's text that the place `at` of a text item's text
/// - a byte of the block's text, from `item.start` to `item.end` - came
/// from; a place inside the characters a transformed one came to is
/// that one's start. `anchors` are the block's.
pub fn sourceOf(anchors: []const box_mod.Anchor, item: *const Item, at: u32) u32 {
    var w = Walk.of(anchors, item);
    while (w.out < at) {
        const step = w.next() orelse break;
        if (step.end > at) return @intCast(step.from);
    }
    // Past the spaces that went, to the character the place is at.
    if (w.collapse == .collapse or w.collapse == .preserve_breaks) {
        while (w.i < w.src.len and w.after and spaceIn(w.collapse, w.src[w.i]) and w.src[w.i] != '\n') w.i += 1;
    }
    return @intCast(w.i);
}

/// Whether a ruby annotation (`Flags.ruby_annotation`) has a padding, a
/// border or a margin on the sides its lines are stacked to: its line
/// then as high as its font's content area (`heightOf`), as Blink then
/// takes its box's height for its own (`AnnotationBoxBlockAxisMargins`).
/// Since 1.62.
pub fn boxedAnnotation(b: *const Box) bool {
    return b.padding[top] != 0 or b.padding[bottom] != 0 or b.border[top] != 0 or b.border[bottom] != 0 or b.margin[top] != 0 or b.margin[bottom] != 0;
}

/// How far the em boxes of `text` set in `face` reach from its
/// baseline, over and under - down a column as `orientation` turns it,
/// about the central line for upright text -, in 64ths: those of the
/// fonts its glyphs come from (the face's own where it has one of
/// them, the fallbacks' - `seam.Fonts.fallbacks` - for the rest), each
/// side up to a whole pixel but no further than the face's own line
/// reaches. What Blink sets a ruby's annotations on and its emphasis
/// marks beside (`ComputeEmHeight`, `AdjustTextOverUnderOffsetsForEmHeight`).
/// Since 1.62.
pub fn emSides(fonts: seam.Fonts, face: *const Face, text: []const u8, orientation: ?seam.Orientation) [2]i32 {
    const size = face.size;
    const central = if (orientation) |o| o.central() else false;
    const own: [2]i32 = if (orientation) |o| o.sides(&face.metrics) else .{ face.metrics.ascent, face.metrics.descent };
    const half: [2]i32 = .{ size - @divTrunc(size, 2), @divTrunc(size, 2) };
    var ascii = true;
    for (text) |byte| {
        if (byte >= 0x80) ascii = false;
    }
    var used = false;
    var em: [2]i32 = .{ 0, 0 };
    if (ascii or fonts.vtable.glyph == null or ownGlyphIn(fonts, face.font, text)) {
        used = true;
        em = if (central) half else face.metrics.emBox(size);
    }
    if (!ascii) {
        var lines: [8]seam.Fonts.Line = undefined;
        const n = fonts.fallbacks(face.font, text, &lines);
        for (lines[0..n]) |line| {
            const m = seam.Metrics{ .ascent = line.ascent, .descent = line.descent, .em_ascent = line.em_ascent };
            const box = if (central) half else m.emBox(size);
            em = if (used) .{ @max(em[0], box[0]), @max(em[1], box[1]) } else box;
            used = true;
        }
    }
    if (!used) em = if (central) half else face.metrics.emBox(size);
    return .{ @min(wholeUp(em[0]), own[0]), @min(wholeUp(em[1]), own[1]) };
}

/// The em box of the font emphasis mark `mark` is drawn in, over and
/// under its baseline, in 64ths not rounded: `face`'s own -
/// the text's font at half its size - where it has the mark's glyph, else
/// the first fallback's that has (Blink's `EmphasisMarkAscent` and
/// `EmphasisMarkDescent`, a normalized typo ascent and descent); its
/// middle where `central`. Since 1.62.
pub fn markEm(fonts: seam.Fonts, face: *const Face, mark: []const u8, central: bool) [2]i32 {
    const size = face.size;
    if (central) return .{ size - @divTrunc(size, 2), @divTrunc(size, 2) };
    var ascii = true;
    for (mark) |byte| {
        if (byte >= 0x80) ascii = false;
    }
    if (ascii or fonts.vtable.glyph == null or ownGlyphIn(fonts, face.font, mark)) return face.metrics.emBox(size);
    var lines: [8]seam.Fonts.Line = undefined;
    const n = fonts.fallbacks(face.font, mark, &lines);
    if (n == 0) return face.metrics.emBox(size);
    const m = seam.Metrics{ .ascent = lines[0].ascent, .descent = lines[0].descent, .em_ascent = lines[0].em_ascent };
    return m.emBox(size);
}

/// `v` (64ths) up to a whole pixel.
pub fn wholeUp(v: i32) i32 {
    return @divFloor(v + seam.unit - 1, seam.unit) * seam.unit;
}

/// Whether any character of `text` (UTF-8) is in `font`
/// (`seam.Fonts.glyph`): whether the font is one the text is drawn in,
/// not its fallbacks alone (`emSides`).
pub fn ownGlyphIn(fonts: seam.Fonts, font: *anyopaque, text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        const r = utf8.read(text[at..]);
        at += r.length;
        // The separators are the font's space (truetypeshaping 1.16).
        if (r.char == 0x2028 or r.char == 0x2029) return true;
        if (fonts.glyph(font, r.char) != 0) return true;
    }
    return false;
}

/// Whether an overflow is no scroll container's: `visible` or `clip`.
pub fn placesAll(o: css.Overflow) bool {
    return o == .visible or o == .clip;
}

/// A field's baseline, whatever its overflow: its first line's - a line
/// of text's, a select's, a button's, as Blink has them. A text field of
/// lines and a list, which scroll, have the bottom of their margin box.
/// Since 1.67 as Chrome 159 has them: a button of no line the bottom of
/// its content box, as Blink makes one up for a flex container with
/// none; a colour field its swatch's bottom (`colourBaseline`).
pub fn fieldBaseline(b: *const Box) ?i32 {
    return switch (b.field) {
        .text, .menu, .file => b.first_baseline,
        .button => b.first_baseline orelse b.height -| b.border[bottom] -| b.padding[bottom],
        .color => colourBaseline(b),
        else => null,
    };
}

/// A colour field's baseline, where Chrome 159 has it: at the bottom of
/// its swatch, which Blink's sheet sets in a wrapper as high as the
/// field's content box, 4 pixels above and below it (each times the
/// zoom), the swatch filling what is left, no less than its frame's
/// two lines; a wrapper higher than the content box in the middle of
/// it.
pub fn colourBaseline(b: *const Box) i32 {
    const z: f32 = if (b.zoom > 0 and std.math.isFinite(b.zoom)) b.zoom else 1;
    const room: i32 = @intFromFloat(@min(@round(4 * z * seam.unit), 1e6));
    const frame: i32 = @intFromFloat(@min(@max(@floor(z), 1) * seam.unit, 1e6));
    const content_top = b.border[top] +| b.padding[top];
    const content: i32 = @max(0, b.height -| content_top -| b.border[bottom] -| b.padding[bottom]);
    const wrapper: i32 = @max(content, 2 * room);
    const swatch: i32 = @max(wrapper - 2 * room, 2 * frame);
    return content_top +| @divFloor(content - wrapper, 2) +| room +| swatch;
}

/// The used line height of a box in `face`: `normal` the font's own,
/// a number times the font's size, a length as it is.
pub fn lineHeight(style: *const css.Style, face: *const Face) i32 {
    const lh = style.font.line_height;
    return switch (lh.kind) {
        .normal => if (face.normal > 0) face.normal else face.metrics.normalLineHeight(),
        .number => seam.fromPx(lh.value * style.font.size),
        .length => seam.fromPx(lh.value),
    };
}

/// A box's ascent and descent with its leading, half above and half
/// below, the half above down to a whole pixel, as Blink splits it
/// (`CalculateLeadingSpace`).
pub fn verticalOf(l: *Layout, style: *const css.Style, face: *const Face) Vertical {
    _ = l;
    return verticalAbout(style, face, face.metrics.ascent, face.metrics.descent);
}

/// How a text in `style` stands in a column of a block whose writing
/// mode is `mode`, a vertical one (CSS Writing Modes 3's 5.1): as its
/// `text-orientation` says, all of it turned in `sideways-rl` and
/// `sideways-lr`. Since 1.29.
pub fn orientationIn(mode: css.WritingMode, style: *const css.Style) seam.Orientation {
    // Text combined stands as one upright unit (since 1.34).
    if (combinedIn(mode, style)) return .upright;
    return switch (mode) {
        .sideways_rl => .sideways,
        .sideways_lr => .sideways_left,
        .horizontal_tb, .vertical_rl, .vertical_lr => switch (style.text.text_orientation) {
            .mixed => .mixed,
            .upright => .upright,
            .sideways => .sideways,
        },
    };
}

/// Whether `char` is an ideograph, a kana or a hangul: of the scripts
/// fullwidth punctuation beside it is shaped in (`Content.scriptless`,
/// since 1.67).
pub fn ofHan(char: u32) bool {
    return (char >= 0x3040 and char <= 0x30FA) or (char >= 0x30FC and char <= 0x30FF) or
        (char >= 0x3400 and char <= 0x4DBF) or (char >= 0x4E00 and char <= 0x9FFF) or
        (char >= 0xF900 and char <= 0xFAFF) or (char >= 0xAC00 and char <= 0xD7AF) or
        (char >= 0x1100 and char <= 0x11FF) or (char >= 0x20000 and char <= 0x3FFFF);
}

/// Whether a text in `style` is set across as one upright unit an em
/// long in a column of a block whose writing mode is `mode`
/// (`text-combine-upright: all`, CSS Writing Modes 3's 9.1): in
/// `vertical-rl` and `vertical-lr`; the sideways modes and lines across
/// set no text so. Since 1.34.
pub fn combinedIn(mode: css.WritingMode, style: *const css.Style) bool {
    return style.text.text_combine_upright == .all and (mode == .vertical_rl or mode == .vertical_lr);
}

/// The length down its column of the text from `start` to `end` of a
/// text item combined (`combinedIn`): the em for all of it, a part its
/// share by bytes. Its letter and word spacing count for nothing, as
/// the layout rules of CSS Writing Modes 3's 9.1 have it.
pub fn combinedLength(item: Item, start: u32, end: u32) i32 {
    const whole = item.end - item.start;
    if (end <= start or whole == 0) return 0;
    const em: i64 = item.face.?.size;
    return @intCast(@divTrunc(em * (end - start), whole));
}

/// Whether a text fragment of `item` is a text combined (`combinedIn`)
/// once its line is put back in its column (`frame.linesBack`): it
/// stands upright, as a text that asks to be combined stands only where
/// it is. Since 1.34.
pub fn combinedFragment(item: *const Item, f: box_mod.Fragment) bool {
    return f.column == @intFromEnum(seam.Orientation.upright) and item.style.text.text_combine_upright == .all;
}

/// `verticalOf` with the font's line split into `a` above the line its
/// text stands on and `d` below it.
pub fn verticalAbout(style: *const css.Style, face: *const Face, a: i32, d: i32) Vertical {
    return verticalLed(lineHeight(style, face), a, d);
}

/// A line `height` high about a font's `a` above and `d` below.
pub fn verticalLed(height: i32, a: i32, d: i32) Vertical {
    const lead = height - (a + d);
    const above = @divFloor(@divTrunc(lead, 2), seam.unit) * seam.unit;
    return .{ .ascent = a + above, .descent = d + (lead - above), .font_ascent = a, .font_descent = d };
}

/// Where `vertical-align` puts a box's baseline against its parent's.
pub fn placeVertically(l: *Layout, v: *Vertical, style: *const css.Style, parent: *const Vertical, parent_face: *const Face) void {
    const va = style.box.vertical_align;
    const size = parent_face.size;
    const x_height = parent_face.metrics.x_height;
    v.shift = parent.shift + switch (va.kind) {
        .baseline => 0,
        .sub => @divTrunc(size, 5) + seam.unit,
        .super => -(@divTrunc(size, 3) + seam.unit),
        .text_top => -parent.font_ascent + v.ascent,
        .text_bottom => parent.font_descent - v.descent,
        .middle => -@divTrunc(x_height, 2) - @divTrunc(v.descent - v.ascent, 2),
        .length => -l.length(va.value, v.ascent + v.descent),
        .top, .bottom => 0,
    };
    v.edge = switch (va.kind) {
        .top => .top,
        .bottom => .bottom,
        else => .no,
    };
}

/// A space `text-autospace` puts before the character at `at` of the
/// content's text, after the one before it (`Content.findAutospaces`):
/// `amount` wide (64ths). Where the one before is in a run read from
/// right to left and the one at `at` is not of it (`ahead`), the space
/// goes before the run after it, as Blink puts it at the start of the
/// next item where the one before is not left to right
/// (`TextAutoSpace::InsertSpaceBefore`): drawn on that run's side.
pub const AutoSpace = struct { at: u32, amount: i32, ahead: bool = false };

/// What `text-autospace` puts a space between (CSS Text 4's 6.4.1), as
/// Blink's `TextAutoSpace::GetType` sorts a character: an ideograph -
/// of the Han script, or one of U+3041 to U+30FF and U+31C0 to U+31FF
/// that is no punctuation -; a letter, a mark or a decimal digit that
/// is not fullwidth; or another.
/// A mark (`mark`) is of the character before it.
pub const AutospaceClass = enum { ideograph, letter, mark, other };

/// The punctuation Chrome 159 spaces as letters in a text of Chinese
/// (`lang="zh"`): `! # % & , . : ; ? @ \ §` - not `" ' * /`, a bracket,
/// `·` or `…` -, as measured there.
pub fn zhPunctuation(char: u32) bool {
    return switch (char) {
        '!', '#', '%', '&', ',', '.', ':', ';', '?', '@', '\\', 0xA7 => true,
        else => false,
    };
}

/// Whether a language (`languageOf`) is Chinese: `zh`, or `zh-` and more.
pub fn isChinese(language: ?[]const u8) bool {
    const lang = language orelse return false;
    if (lang.len < 2 or std.ascii.toLower(lang[0]) != 'z' or std.ascii.toLower(lang[1]) != 'h') return false;
    return lang.len == 2 or lang[2] == '-' or lang[2] == '_';
}

pub fn autospaceClass(unicode_base: *UnicodeBase, char: u32) AutospaceClass {
    if (char < 0x80) {
        const ch: u8 = @intCast(char);
        return if (std.ascii.isAlphanumeric(ch)) .letter else .other;
    }
    const class = unicode_base.CharClass(char);
    const punctuation = class == .punctuation or class == .dash or class == .open;
    if (((char >= 0x3041 and char <= 0x30FF) or (char >= 0x31C0 and char <= 0x31FF)) and !punctuation) return .ideograph;
    const han: u32 = @as(u32, 'H') << 24 | @as(u32, 'a') << 16 | @as(u32, 'n') << 8 | 'i';
    if (unicode_base.CharScript(char, unicode.UNICODE_SCRIPT) == han) return .ideograph;
    if (class == .mark) return .mark;
    const letter = switch (class) {
        .upper, .lower, .title, .letter, .digit => true,
        else => false,
    };
    // Fullwidth (East Asian Width F): the ideographic space and the
    // forms of U+FF01 to U+FF60 and U+FFE0 to U+FFE6.
    const fullwidth = char == 0x3000 or (char >= 0xFF01 and char <= 0xFF60) or (char >= 0xFFE0 and char <= 0xFFE6);
    return if (letter and !fullwidth) .letter else .other;
}

/// The first of `all` (in order) after `start`.
pub fn autospaceAfter(all: []const AutoSpace, start: u32) usize {
    var low: usize = 0;
    var high: usize = all.len;
    while (low < high) {
        const mid = (low + high) / 2;
        if (all[mid].at <= start) low = mid + 1 else high = mid;
    }
    return low;
}
