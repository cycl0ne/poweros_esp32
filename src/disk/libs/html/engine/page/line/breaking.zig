// SPDX-License-Identifier: MIT
//! Where a paragraph's lines break (moved out of line.zig): its units and
//! their break opportunities, hyphenation and word breaking, balanced and
//! pretty wrapping, and `text-fit`.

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
const wrap = @import("../wrap.zig");
const ruby = @import("../ruby.zig");
const tree = @import("../../tree.zig");
const flat = @import("../../flat.zig");
const states = @import("../../states.zig");
const Box = box_mod.Box;
const Face = box_mod.Face;
const Item = box_mod.Item;
const Layout = flow.Layout;
const Error = flow.Error;
const line_mod = @import("../line.zig");
const none = line_mod.none;
const Later = line_mod.Later;
const Vertical = line_mod.Vertical;
const Content = line_mod.Content;
const line_shaping = @import("shaping.zig");
const hangStart = line_shaping.hangStart;
const ideographic_space = line_shaping.ideographic_space;
const allBlank = line_shaping.allBlank;
const Walk = line_shaping.Walk;
const AutoSpace = line_shaping.AutoSpace;
const line_collect = @import("collect.zig");
const Unit = line_collect.Unit;
const soft_hyphen = line_collect.soft_hyphen;
const hyphenOf = line_collect.hyphenOf;
const Tab = line_collect.Tab;
const tabOf = line_collect.tabOf;
const spacesHang = line_collect.spacesHang;
const Pen = line_collect.Pen;
const hangAfter = line_collect.hangAfter;
const line_placing = @import("placing.zig");
const buildLine = line_placing.buildLine;
const onlySpaces = line_placing.onlySpaces;

pub fn spacingOf(l: *Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

/// The soft wrap opportunities `breaks` without those inside a text
/// combined (`combinedIn`, since 1.34): a unit no line breaks in. Those
/// at its ends are its characters', as Blink breaks lines there.
pub fn keepCombined(c: *const Content, breaks: *List(u32)) void {
    const items = c.items.items();
    const found = breaks.items();
    var kept: usize = 0;
    // The first item that ends past the opportunity looked at.
    var k: usize = 0;
    for (found) |at| {
        while (k < items.len and items[k].end <= at) k += 1;
        var inside = false;
        var j = k;
        while (j < items.len and items[j].start < at) : (j += 1) {
            if (c.combined(items[j])) inside = true;
        }
        if (inside) continue;
        found[kept] = at;
        kept += 1;
    }
    breaks.len = kept;
}

/// The soft wrap opportunities of the block's text, in order: each where
/// the text item the character before it is in lets it break, by its
/// box's `line-break`, `word-break` and `hyphens` - the block's for an
/// inline block's character. Unicode's rules read the whole text in each
/// tailoring the items ask for, one in most blocks.
pub fn breaksOf(c: *Content, breaks: *List(u32)) Error!void {
    try unicodeBreaks(c, breaks);
    // `break-spaces`: one after every space too, between two as well
    // (CSS Text 3's 5.1) - and after every ideographic space, as Blink
    // breaks there (since 1.67), and every tab (since 1.76).
    const m = c.l.memory;
    const text = c.text.items();
    var spaces: List(u32) = .{};
    defer spaces.deinit(m);
    for (c.items.items()) |item| {
        if (item.kind != .text) continue;
        // White space kept in a box that does not wrap, after a space:
        // one there too, which the space's box gives where it wraps -
        // the line breaking rules run spaces together, Blink ends the
        // run at the box (`X <span style="white-space: pre">\t</span>`).
        if (!wraps(item.style) and item.start > 0 and item.start < item.end and vanishes(text[item.start]) and vanishes(text[item.start - 1])) try spaces.append(m, item.start);
        try southeastAsianBreaks(c, item, &spaces);
        if (item.style.text.white_space_collapse != .break_spaces) continue;
        var at = item.start;
        while (at < item.end) : (at += 1) {
            if ((text[at] == ' ' or text[at] == '\t') and at + 1 < text.len) try spaces.append(m, at + 1);
            if (at + 3 <= item.end and at + 3 < text.len and mem.eql(u8, text[at .. at + 3], ideographic_space)) try spaces.append(m, at + 3);
        }
    }
    if (spaces.len == 0) return;
    // An item's breaks between clusters before its spaces'.
    std.mem.sort(u32, spaces.items(), {}, std.sort.asc(u32));
    var merged: List(u32) = .{};
    defer merged.deinit(m);
    const found = breaks.items();
    const more = spaces.items();
    var i: usize = 0;
    var j: usize = 0;
    while (i < found.len or j < more.len) {
        const next = if (j == more.len or (i < found.len and found[i] <= more[j])) found[i] else more[j];
        if (i < found.len and found[i] == next) i += 1;
        if (j < more.len and more[j] == next) j += 1;
        try merged.append(m, next);
    }
    breaks.len = 0;
    for (merged.items()) |at| try breaks.append(m, at);
}

/// Where text of Thai, Lao, Khmer, Myanmar and the Tai scripts may break
/// besides (since 1.76): UAX 14 leaves their words (class SA) to a
/// dictionary, which Chrome has and this has not, so they break between
/// their syllables' clusters instead - not after a leading vowel, a
/// virama or a coeng, nor before a vowel set after its consonant -,
/// as a line of them wraps in Chrome where it is too long rather than
/// running out of its box. Not where the item keeps its words whole
/// (`word-break: keep-all`), breaks anywhere already, or does not wrap.
fn southeastAsianBreaks(c: *Content, item: Item, into: *List(u32)) Error!void {
    if (item.kind != .text or !wraps(item.style)) return;
    const t = item.style.text;
    if (t.word_break == .keep_all or t.line_break == .anywhere) return;
    const text = c.text.items()[0..item.end];
    // Their UTF-8 begins E0 B8 to E0 BB, or E1 80 to E1 82, E1 9E, E1
    // 9F, E1 A6 to E1 AA, or EA A7 to EA A9: none else to look at.
    if (mem.indexOfAny(u8, text[item.start..], "\xE0\xE1\xEA") == null) return;
    const unicode_base = c.l.unicode_base;
    var at: usize = item.start;
    var before: u32 = 0;
    while (at < text.len) {
        const end = @max(at + 1, @min(text.len, unicode_base.ClusterEnd(text.ptr, text.len, at)));
        const first = utf8.read(text[at..end]).char;
        if (before != 0 and southeastAsian(before) and southeastAsian(first) and !keepsAfter(before) and !keepsBefore(first)) try into.append(c.l.memory, @intCast(at));
        before = utf8.readLast(text[at..end]).char;
        at = end;
    }
}

/// A letter or sign of the scripts `southeastAsianBreaks` breaks: not
/// their digits and punctuation.
fn southeastAsian(char: u32) bool {
    return switch (char) {
        0x0E01...0x0E2E, 0x0E30...0x0E3A, 0x0E40...0x0E45, 0x0E47...0x0E4E => true,
        0x0E81...0x0EBF, 0x0EC0...0x0EC6, 0x0EC8...0x0ECE, 0x0EDC...0x0EDF => true,
        0x1000...0x103F, 0x1050...0x108F, 0x109A...0x109D, 0xA9E0...0xA9EF, 0xA9FA...0xA9FE, 0xAA60...0xAA7F => true,
        0x1780...0x17D3, 0x17D7, 0x17DC, 0x17DD => true,
        0x1950...0x1974, 0x1980...0x19AB, 0x19B0...0x19C9, 0x1A20...0x1A5E, 0x1A60...0x1A7C => true,
        else => false,
    };
}

/// What the next cluster keeps with: a vowel written before its
/// consonant, a virama, a coeng (Khmer's sign for a consonant set
/// below), Myanmar's killer before a stacked consonant.
fn keepsAfter(char: u32) bool {
    return switch (char) {
        0x0E40...0x0E44, 0x0EC0...0x0EC4, 0x19B5...0x19B7, 0x19BA, 0xAAB5, 0xAAB6, 0xAAB9, 0xAABB, 0xAABC => true,
        0x1039, 0x17D2, 0x1A60 => true,
        else => false,
    };
}

/// A vowel or sign of a cluster of its own that is set after the
/// consonant before it: kept with it.
fn keepsBefore(char: u32) bool {
    return switch (char) {
        0x0E30, 0x0E32, 0x0E33, 0x0E45, 0x0EB0, 0x0EB2, 0x0EB3 => true,
        0x102B...0x103E, 0x1056...0x1059, 0x105E...0x1060, 0x1062...0x1064, 0x1067...0x106D, 0x1071...0x1074, 0x1082...0x108D, 0x108F, 0x109A...0x109D => true,
        0x17B4...0x17D3, 0x17DD => true,
        else => false,
    };
}

/// The soft wrap opportunities UAX 14 finds, each character's by its
/// own box's tailoring.
pub fn unicodeBreaks(c: *Content, breaks: *List(u32)) Error!void {
    const m = c.l.memory;
    const unicode_base = c.l.unicode_base;
    var place: unicode.LineBreak = undefined;
    const text = c.text.items();
    const items = c.items.items();
    // The tailorings asked for, the block's first; each text item's
    // worked out once (its language looked for up the tree).
    var tailorings: [tailoring_count]unicode.LineTailoring = undefined;
    tailorings[0] = tailoringOf(c.l, c.block, c.block.style);
    var count: usize = 1;
    const of_item = m.alloc(u8, items.len) orelse return error.OutOfMemory;
    defer m.free(u8, of_item);
    for (items, of_item) |item, *index| {
        index.* = if (item.kind == .text) tailoringIndex(&tailorings, &count, tailoringOf(c.l, item.box, item.style)) else 0;
    }
    if (count == 1) {
        var breaker: unicode.LineBreaker = .{ .text = text, .tailoring = tailorings[0] };
        while (unicode_base.NextLineBreak(&breaker, &place)) {
            if (place.at >= text.len) break;
            try breaks.append(m, @intCast(place.at));
        }
        return;
    }
    // Whose tailoring each byte's character has.
    const which = m.alloc(u8, text.len) orelse return error.OutOfMemory;
    defer m.free(u8, which);
    @memset(which, 0);
    for (items, of_item) |item, index| {
        if (item.kind == .text) @memset(which[item.start..item.end], index);
    }
    const allowed = m.alloc(bool, text.len) orelse return error.OutOfMemory;
    defer m.free(bool, allowed);
    @memset(allowed, false);
    for (tailorings[0..count], 0..) |t, index| {
        var breaker: unicode.LineBreaker = .{ .text = text, .tailoring = t };
        while (unicode_base.NextLineBreak(&breaker, &place)) {
            if (place.at >= text.len) break;
            if (place.at > 0 and which[place.at - 1] == index) allowed[place.at] = true;
        }
    }
    for (allowed, 0..) |yes, at| {
        if (yes) try breaks.append(m, @intCast(at));
    }
}

/// As many line break tailorings as there are: each strictness with each
/// `word-break`, soft hyphens breaking or not, tailored for Chinese and
/// Japanese or not.
pub const tailoring_count = @typeInfo(@FieldType(unicode.LineTailoring, "strictness")).@"enum".fields.len *
    @typeInfo(@FieldType(unicode.LineTailoring, "word_break")).@"enum".fields.len * 2 * 2;

/// Where `t` is in `list`, put at its end if it is not yet there.
pub fn tailoringIndex(list: *[tailoring_count]unicode.LineTailoring, count: *usize, t: unicode.LineTailoring) u8 {
    for (list[0..count.*], 0..) |known, i| {
        if (std.meta.eql(known, t)) return @intCast(i);
    }
    list[count.*] = t;
    count.* += 1;
    return @intCast(count.* - 1);
}

/// The line break tailoring of box `b`'s text in `style`: its
/// `line-break`, `word-break` and `hyphens`, and its language as Chrome
/// asks ICU's rules for one - the language's primary subtag, read as ICU
/// reads a locale (`ja-JP`, `zh_TW`, `ZH`, `zho`; not ` zh` or
/// `zh.utf8`). Chinese is tailored for (`cjk`) with `line-break: auto`,
/// `normal` and `loose`; Japanese and Korean with `normal` and `loose`
/// only: `auto` asks ICU for a language's default rules, which for
/// Japanese are those of no language, and for Korean a file Chrome's ICU
/// lacks, so the default language's. Korean broken strictly asks for
/// that file too, and is broken normally.
pub fn tailoringOf(l: *Layout, b: *const Box, style: *const css.Style) unicode.LineTailoring {
    const t = style.text;
    var strictness: unicode.LineStrictness = switch (t.line_break) {
        .strict => .strict,
        .loose => .loose,
        .anywhere => .anywhere,
        .auto, .normal => .normal,
    };
    var cjk = false;
    if (t.line_break != .anywhere) {
        const language = languageOf(l, b) orelse "";
        const primary = language[0 .. mem.indexOfAny(u8, language, "-_") orelse language.len];
        const same = std.ascii.eqlIgnoreCase;
        if (same(primary, "zh") or same(primary, "zho")) {
            cjk = true;
        } else if (same(primary, "ja") or same(primary, "jpn") or same(primary, "ko") or same(primary, "kor")) {
            cjk = t.line_break == .normal or t.line_break == .loose;
            if (t.line_break == .strict and (same(primary, "ko") or same(primary, "kor"))) strictness = .normal;
        }
    }
    return .{
        .strictness = strictness,
        .word_break = switch (t.word_break) {
            .break_all => .break_all,
            .keep_all => .keep_all,
            else => .normal,
        },
        .soft_hyphens = t.hyphens != .none,
        .cjk = cjk,
    };
}

/// Whether text in `style` may wrap.
pub fn wraps(style: *const css.Style) bool {
    return style.text.text_wrap_mode == .wrap;
}

/// Whether a line may break after unit `j` - the end of a text that does
/// not wrap, or the last of the boxes closed and the boxes out of the
/// flow after it - when the block's words break (`overflow-wrap`), as
/// Blink breaks between such boxes (since 1.76): not after a space, nor
/// where the nearest box holding both the text and what follows does
/// not wrap (`wrapsBetween`).
pub fn nowrapBoundary(c: *const Content, units: []const Unit, j: usize) bool {
    const items = c.items.items();
    if (j + 1 >= units.len) return false;
    switch (items[units[j + 1].item].kind) {
        .close, .out => return false,
        else => {},
    }
    var p = j;
    while (p > 0) : (p -= 1) switch (items[units[p].item].kind) {
        .close, .out => {},
        else => break,
    };
    const u = units[p];
    const item = items[u.item];
    if (item.kind != .text or wraps(item.style) or u.end != item.end) return false;
    if (u.end == 0 or c.text.items()[u.end - 1] == ' ') return false;
    var q = j + 1;
    while (q < units.len and items[units[q].item].kind == .open) q += 1;
    if (q == units.len) return false;
    return switch (items[units[q].item].kind) {
        .text, .atomic => c.wrapsBetween(u.item, units[q].item),
        else => false,
    };
}

/// How text in `style` lets a word break where a line has nowhere else
/// to: `overflow-wrap`, and `word-break: break-word`, which is
/// `anywhere`; not at all where the text does not wrap.
pub const WordBreaking = enum { no, break_word, anywhere };

pub fn wordBreakingOf(style: *const css.Style) WordBreaking {
    const t = style.text;
    if (!wraps(style)) return .no;
    if (t.word_break == .break_word or t.overflow_wrap == .anywhere) return .anywhere;
    if (t.overflow_wrap == .break_word) return .break_word;
    return .no;
}

/// Whether an inline box's content begins with text that collapsed to
/// nothing: white space only, collapsible.
fn collapsedFirst(b: *const Box) bool {
    const t = b.first orelse return false;
    if (t.kind != .text or t.style.text.white_space_collapse != .collapse) return false;
    const own = t.text[@min(t.text_from, t.text.len)..];
    if (own.len == 0) return false;
    for (own) |ch| if (ch != ' ' and ch != '\t' and ch != '\n' and ch != '\r' and ch != 0x0c) return false;
    return true;
}

/// The content cut into units, each measured.
pub fn unitsOf(c: *Content, units: *List(Unit)) Error!void {
    const l = c.l;
    const m = l.memory;
    const text = c.text.items();
    // The soft wrap opportunities, in order.
    var breaks: List(u32) = .{};
    defer breaks.deinit(m);
    try breaksOf(c, &breaks);
    if (c.combines) keepCombined(c, &breaks);
    // Those inside text that does not wrap dropped: a line may break
    // between two characters only where both may wrap - an inline
    // block's by the box it is in.
    const items = c.items.items();
    const may_wrap = m.alloc(bool, text.len) orelse return error.OutOfMemory;
    defer m.free(bool, may_wrap);
    @memset(may_wrap, wraps(c.block.style));
    for (items, 0..) |item, index| {
        const style = switch (item.kind) {
            .text => item.style,
            .atomic => blk: {
                const parent = c.vertical.items()[index].parent;
                break :blk if (parent == none) c.block.style else items[parent].style;
            },
            else => continue,
        };
        @memset(may_wrap[item.start..item.end], wraps(style));
    }
    // A wrap opportunity after a space is the space's box's to give
    // (CSS Text 3's 5.1): before a box that does not wrap too. One between
    // two letters is the nearest box's they are both in: a line breaks
    // between two boxes that do not wrap in one that does.
    const owner = m.alloc(u32, text.len) orelse return error.OutOfMemory;
    defer m.free(u32, owner);
    @memset(owner, none);
    for (items, 0..) |item, index| switch (item.kind) {
        .text, .atomic => @memset(owner[item.start..item.end], @intCast(index)),
        else => {},
    };
    var kept: usize = 0;
    for (breaks.items()) |at| {
        if (at == 0) continue;
        // None before a space that hangs - `line-break: anywhere`
        // gives one there -: it ends the line before it, as Blink
        // keeps a line's spaces at its end (since 1.78).
        if ((text[at] == ' ' or text[at] == '\t') and owner[at] != none and items[owner[at]].kind == .text and
            spacesHang(items[owner[at]].style)) continue;
        if (vanishes(text[at - 1])) {
            if (!may_wrap[at - 1]) continue;
        } else if (owner[at - 1] == owner[at] or owner[at - 1] == none or owner[at] == none) {
            if (!may_wrap[at - 1] or !may_wrap[at]) continue;
        } else if (!c.wrapsBetween(owner[at - 1], owner[at])) continue;
        breaks.items()[kept] = at;
        kept += 1;
    }
    breaks.len = kept;

    var next_break: usize = 0;
    var next_trim: usize = 0;
    var claimed: u32 = none;
    // The unit after an inline block may begin a line.
    var force_next = false;
    for (items, 0..) |item, index| {
        const i: u32 = @intCast(index);
        switch (item.kind) {
            // Ruby: an annotation is no place a line breaks, and takes no
            // room (`ruby.fit`).
            .atomic => if (item.box.flags.ruby_annotation) {
                try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .least = c.least.items()[index], .edge = true });
                continue;
            },
            else => {},
        }
        switch (item.kind) {
            .open, .atomic => {
                var u = Unit{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = c.least.items()[index], .edge = item.kind == .open };
                while (next_break < breaks.len and breaks.items()[next_break] < item.start) next_break += 1;
                if (next_break < breaks.len and breaks.items()[next_break] == item.start and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                if (item.kind == .atomic and may_wrap[item.start] and item.start > 0 and claimed != item.start) {
                    // Always a soft wrap opportunity beside an inline
                    // block (CSS Text 3's 5.1), where it may wrap.
                    u.break_before = true;
                    claimed = item.start;
                }
                if (force_next and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                force_next = item.kind == .atomic and may_wrap[item.start];
                try units.append(m, u);
            },
            // A line that ends after a box closed on a soft hyphen ends
            // with its hyphen still.
            .close => try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = item.width, .hyphen = if (units.len > 0) units.items()[units.len - 1].hyphen else 0, .edge = true }),
            .line_break => {
                force_next = false;
                try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .forced = true });
            },
            // Taking no room, and no place a line breaks.
            .out => try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .least = c.least.items()[index], .edge = true }),
            .text => {
                if (item.style.text.hyphens == .auto and l.hyphenation != null) c.auto_hyphens = true;
                const spacing = spacingOf(l, item.style);
                var tab: ?Tab = null;
                var at = item.start;
                // A bracket or dot of `text-spacing-trim` alone in it:
                // how wide it is whole and halved (since 1.66).
                var trimmed: u32 = none;
                while (next_trim < c.trims.len and c.trims.items()[next_trim].item < i) next_trim += 1;
                if (next_trim < c.trims.len and c.trims.items()[next_trim].item == i) {
                    trimmed = @intCast(next_trim);
                    const t = &c.trims.items()[next_trim];
                    var it = item;
                    it.face = t.plain;
                    t.whole = c.widthOf(it, item.start, item.end, spacing);
                    it.face = t.halted;
                    t.half = c.widthOf(it, item.start, item.end, spacing);
                }
                while (at < item.end) {
                    while (next_break < breaks.len and breaks.items()[next_break] < at) next_break += 1;
                    var u = Unit{ .item = i, .start = at, .trimmed = trimmed };
                    // Not before a space after an inline block, which
                    // hangs at the end of its line - the place is after
                    // it -, as Chrome 159 breaks (inline-replaced-width-002;
                    // since html.library 1.77).
                    const space_hangs = force_next and text[at] == ' ' and item.style.text.white_space_collapse != .break_spaces;
                    if (next_break < breaks.len and breaks.items()[next_break] == at and claimed != at and !space_hangs) {
                        u.break_before = true;
                        claimed = at;
                    }
                    if (force_next and claimed != at and !space_hangs) {
                        u.break_before = true;
                        claimed = at;
                    }
                    force_next = false;
                    var end = item.end;
                    var n = next_break;
                    while (n < breaks.len and breaks.items()[n] <= at) n += 1;
                    if (n < breaks.len and breaks.items()[n] < end) end = breaks.items()[n];
                    // A unit is of one level: another begins where it
                    // changes, which is no place a line breaks for that.
                    end = c.levelEnd(at, end);
                    // A tab kept is a unit of its own.
                    if (text[at] == '\t') {
                        if (tab == null) tab = tabOf(c, item.style);
                        u.end = at + 1;
                        u.tab = tab;
                        try units.append(m, u);
                        at += 1;
                        continue;
                    }
                    if (mem.indexOfScalarPos(u8, text[0..end], at, '\t')) |t| end = @intCast(t);
                    u.end = end;
                    // Its trailing spaces hang.
                    var word_end = end;
                    const hangs = spacesHang(item.style) and !c.combined(item);
                    if (hangs) {
                        word_end = hangStart(text, item, at, word_end);
                    }
                    const word = c.wordWidth(item, at, word_end, end, spacing);
                    u.ideographic = !allBlank(text[word_end..end]);
                    u.hang = if (u.ideographic) c.widthOf(item, word_end, end, spacing) else c.spacesWidth(item, word_end, end, spacing);
                    // A space `text-autospace` puts after it hangs too:
                    // none at the end of a line (since 1.73).
                    u.kept = item.style.text.white_space_collapse == .preserve;
                    u.width = word + u.hang;
                    if (word_end == end and end > at) u.hang +|= c.autospaceEnding(end);
                    u.least = u.width;
                    if (item.style.text.hyphens != .none and mem.endsWith(u8, text[at..end], soft_hyphen)) {
                        u.hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false);
                    }
                    try units.append(m, u);
                    at = end;
                }
            },
        }
    }
    // Inline boxes opened where a line may break, white space that
    // collapsed away inside them after: those opened before it left on
    // the line before - its trailing white space, which Blink's line
    // breaker takes with the tags among it -, the break after it, before
    // the next box opened or what follows. Those opened after it, or
    // with none, go to the next line (Blink's `RewindTrailingOpenTags`;
    // position-absolute-in-inline-004; since 1.75).
    const all = units.items();
    for (all, 0..) |*u, index| {
        if (!u.break_before or items[u.item].kind != .open) continue;
        var to: ?usize = null;
        var j = index;
        while (j < all.len) : (j += 1) {
            const kind = items[all[j].item].kind;
            if (kind == .close) continue;
            if (kind != .open) break;
            if (collapsedFirst(items[all[j].item].box)) to = j + 1;
        }
        // Past the white space: before the first box opened after it.
        const at = to orelse continue;
        var k = at;
        while (k < j and items[all[k].item].kind == .close) k += 1;
        if (k >= all.len or all[k].break_before) continue;
        u.break_before = false;
        all[k].break_before = true;
    }
    // Empty inline boxes where a line may break - opened and closed with
    // only tags between - stay at the end of the line before, as
    // Blink's line breaker takes them with its trailing items (Chrome
    // 159; since 1.79): the break after them.
    for (all, 0..) |*u, index| {
        if (!u.break_before or items[u.item].kind != .open) continue;
        var to: ?usize = null;
        var depth: u32 = 0;
        var j = index;
        while (j < all.len) : (j += 1) {
            switch (items[all[j].item].kind) {
                .open => depth += 1,
                .close => {
                    if (depth == 0) break;
                    depth -= 1;
                    if (depth == 0) to = j + 1;
                },
                else => break,
            }
        }
        // The boxes they close after them too.
        var k = to orelse continue;
        while (k < all.len and items[all[k].item].kind == .close) k += 1;
        if (k >= all.len or all[k].break_before) continue;
        u.break_before = false;
        all[k].break_before = true;
    }
    // Ruby: each column one piece, as wide as it is laid out.
    c.hangs.len = 0;
    if (c.ruby) try ruby.fit(m, text, c.items.items(), units.items(), c.least.items(), &c.hangs, RubyMeasure{ .c = c });
}

/// What `ruby.fit` measures with: a piece of a text item, from `start`
/// to `end`, as wide as the item lays it out, with its spacing.
pub const RubyMeasure = struct {
    c: *const Content,

    /// A tab's width where it stands, `x` from the start of the block's
    /// content.
    pub fn tab(_: RubyMeasure, u: Unit, x: i32) i32 {
        return u.tab.?.width(x);
    }

    pub fn width(m: RubyMeasure, item: u32, start: u32, end: u32) i32 {
        const it = m.c.items.items()[item];
        return m.c.widthOf(it, start, end, spacingOf(m.c.l, it.style));
    }
};

/// The lines: each a range of units, and how far in it begins.
pub const Span = struct { first: u32, end: u32, indent: i32 };

/// `text-indent`: how far in, and which lines it moves - the first, and
/// each after a forced break too (`each-line`), or all others
/// (`hanging`).
pub const Indent = struct {
    amount: i32 = 0,
    hanging: bool = false,
    each_line: bool = false,
    /// Its block's first line is the first formatted line of an element
    /// (`formatsFirst`).
    formats_first: bool = true,

    pub fn of(in: Indent, first: bool) i32 {
        return if ((first and in.formats_first) != in.hanging) in.amount else 0;
    }
};

/// Whether `block`'s first line is the first formatted line of an
/// element, which `text-indent` indents: not where it is an anonymous
/// block after something else in a block container, as Blink asks
/// (`CanContainFirstFormattedLine`; since 1.73) - an anonymous flex or
/// grid item is indented still -, under `each-line` too, as Chrome 159
/// has it (WPT's text-indent-each-line-after-block-level-box asks
/// otherwise).
pub fn formatsFirst(block: *const Box) bool {
    if (!block.flags.anonymous or block.node != null or block.pseudo != .none) return true;
    const up = block.parent orelse return true;
    const inside = up.style.box.display.inside;
    if (inside != .flow and inside != .flow_root) return true;
    return up.first == block;
}

/// Where a line that ends at the forced break `units[i]` ends: past the
/// ends of the boxes closed right after it, which Blink keeps on it -
/// no box goes on to the next line with nothing of it there.
pub fn pastForced(c: *const Content, units: []const Unit, i: u32) u32 {
    const items = c.items.items();
    var e = i + 1;
    while (e < units.len and items[units[e].item].kind == .close) e += 1;
    return e;
}

/// The first line, which a first putting in found to end inside a word
/// broken with a hyphen, ending so again: its last text's unit with the
/// hyphen in that text's style.
pub fn endFirstHyphenated(c: *Content, units: []Unit) void {
    const items = c.items.items();
    var k = c.first_end;
    while (k > 0) {
        k -= 1;
        const item = items[units[k].item];
        if (item.kind != .text) continue;
        units[k].hyphen = c.lengthOf(item, hyphenOf(item.style), spacingOf(c.l, item.style), false);
        return;
    }
}

/// Whether the line that ends before `units[end]` ends at a forced
/// break, the ends of boxes after it or not.
pub fn endsForced(c: *const Content, units: []const Unit, end: u32) bool {
    const items = c.items.items();
    var k = end;
    while (k > 0 and items[units[k - 1].item].kind == .close) k -= 1;
    return k > 0 and units[k - 1].forced;
}

pub fn breakLines(c: *Content, units: *List(Unit), available: i32, indent: Indent, spans: *List(Span)) Error!void {
    const l = c.l;
    var line_start: u32 = 0;
    var first = true;
    var line_indent = indent.of(true);
    var x: i32 = line_indent;
    // Where the line's tabs and ruby columns stand (`Pen`).
    var pen: Pen = .{};
    // What hangs at the line's end if it ends here, and what its last
    // closing bracket may give back (`giveAfter`, since 1.66).
    var hang: i32 = 0;
    var give: i32 = 0;
    // The line was begun by a soft wrap (`startDelta`).
    var soft = false;
    var candidate: u32 = none;
    var i: u32 = 0;
    while (i < units.len) : (i += 1) {
        if (i == c.first_end and line_start == 0 and i > 0) {
            // The first line ends where its content in its own styles
            // ended it.
            try spans.append(l.memory, .{ .first = 0, .end = i, .indent = line_indent });
            line_start = i;
            first = false;
            line_indent = indent.of(false);
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = true;
            candidate = none;
        }
        const u = units.items()[i];
        if (i > line_start and u.break_before and takes(units.items(), i, x - hang, available, candidate, line_start)) candidate = i;
        const w = pen.width(c, units.items(), i, x) +| c.startDelta(units.items(), line_start, i, soft);
        x +|= w;
        hang = hangAfter(u, w, hang);
        give = c.giveAfter(u, give);
        if (u.forced) {
            const end = pastForced(c, units.items(), i);
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            i = end - 1;
            first = indent.each_line;
            line_indent = indent.of(first);
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = false;
            candidate = none;
            continue;
        }
        while (x -| hang -| give > available) {
            // The word that overflows broken with a hyphen where it may
            // be, else the line at its last place to break.
            var end = candidate;
            if (try hyphenationOf(c, units.items(), line_start, line_indent, i, available, candidate)) |h| {
                try splitHyphenated(c, units, h);
                if (h.unit <= i) i += 1;
                end = h.unit + 1;
                // Broken past the unit that overflowed: on after it.
                if (end > i + 1) i = end - 1;
            } else if (candidate == none or candidate <= line_start) break;
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            first = false;
            line_indent = indent.of(false);
            candidate = none;
            soft = true;
            // The units moved to the new line, its tabs where they stand
            // now.
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            var j = line_start;
            while (j <= i) : (j += 1) {
                const uj = units.items()[j];
                if (j > line_start and uj.break_before and takes(units.items(), j, x - hang, available, candidate, line_start)) candidate = j;
                const wj = pen.width(c, units.items(), j, x) +| c.startDelta(units.items(), line_start, j, soft);
                x +|= wj;
                hang = hangAfter(uj, wj, hang);
                give = c.giveAfter(uj, give);
            }
        }
        // Too wide still, with nowhere to break: inside a word, where its
        // text lets it break.
        if (x -| hang -| give > available) {
            const b = try wordBreakOf(c, units.items()[0 .. i + 1], line_start, line_indent, available) orelse continue;
            if (b.at < units.items()[b.unit].end) try splitUnit(c, units, b);
            const end = pastClosing(c, units.items(), b.unit + 1);
            try spans.append(l.memory, .{ .first = line_start, .end = end, .indent = line_indent });
            line_start = end;
            first = false;
            line_indent = indent.of(false);
            candidate = none;
            x = line_indent;
            pen = .{};
            hang = 0;
            give = 0;
            soft = true;
            // On from the rest of the word, on the next line.
            i = end - 1;
        }
    }
    if (line_start < units.len) try spans.append(l.memory, .{ .first = line_start, .end = @intCast(units.len), .indent = line_indent });
}

/// Whether a line breaks before unit `i` rather than where it would
/// have, `used` wide up to it: unless the hyphen a soft hyphen before it
/// shows there takes it past its room, and it has another place.
pub fn takes(units: []const Unit, i: u32, used: i32, available: i32, candidate: u32, line_start: u32) bool {
    const hyphen = units[i - 1].hyphen;
    if (hyphen == 0 or used + hyphen <= available) return true;
    return candidate == none or candidate <= line_start;
}

/// The most places a word is broken at with a hyphen, and the most bytes
/// of a word that is: one of 64 letters, each of four bytes at most.
pub const most_points = 64;

pub const most_word = 4 * 64;

/// The places a word may break at with a hyphen (`pointsOf`), in order:
/// where in the text each is, and the unit it is inside.
pub const Points = struct {
    at: [most_points]u32 = undefined,
    unit: [most_points]u32 = undefined,
    count: usize = 0,

    /// Whether one is inside unit `unit`.
    pub fn inside(p: *const Points, unit: u32) bool {
        for (p.unit[0..p.count]) |k| {
            if (k == unit) return true;
        }
        return false;
    }
};

/// The units of the word unit `i` is in, on a line from unit
/// `line_start`: from the last that begins a word - a line may break
/// before it, and it is not the rest of one broken inside -, that
/// follows a forced break or begins the line, to the next that begins a
/// word or is a forced break.
pub fn wordAround(units: []const Unit, line_start: u32, i: u32) [2]u32 {
    var first = i;
    while (first > line_start) : (first -= 1) {
        const u = units[first];
        if ((u.break_before and !u.inside) or units[first - 1].forced) break;
    }
    var end = i + 1;
    while (end < units.len) : (end += 1) {
        const u = units[end];
        if ((u.break_before and !u.inside) or u.forced) break;
    }
    return .{ first, end };
}

/// The language of box `b`'s text, as Blink takes a style's locale: the
/// `lang` - in XML `xml:lang` - of the nearest element over it that has
/// one, else the document's own (`documentLanguage`); null where there
/// is none. An empty `lang` is no language.
///
/// The answer is kept for the element the walk up begins at
/// (`Layout.languages`), as each of its texts asks it again - each line
/// breaking item, each word hyphenated -; what is kept is let go as the
/// boxes are made again, when the document's own is looked for anew.
pub fn languageOf(l: *Layout, b: *const Box) ?[]const u8 {
    var box: ?*const Box = b;
    const start = while (box) |at| : (box = at.parent) {
        if (at.node) |n| break n;
    } else return null;
    // The element the walk up the flat tree begins at - a text's
    // parent -, which its texts share.
    var element: ?*const tree.Node = start;
    while (element) |n| : (element = flat.parentOf(n)) {
        if (n.kind == tree.ELEMENT) break;
    }
    if (!l.language_found) {
        // The boxes made again: what was kept may be stale. The
        // document's own language looked for now, which marks them made.
        l.languages = @splat(.{});
        l.languages_next = 0;
        var document = start;
        while (flat.parentOf(document)) |p| document = p;
        _ = documentLanguage(l, document);
    }
    const key = element orelse start;
    for (l.languages) |known| {
        if (known.node == key) return known.language;
    }
    // Up the flat tree, as a style's locale is inherited.
    var node: ?*const tree.Node = key;
    var document = key;
    const found: ?[]const u8 = while (node) |n| : (node = flat.parentOf(n)) {
        document = n;
        if (n.kind != tree.ELEMENT) continue;
        if (states.languageOf(n)) |lang| break mem.span(lang);
    } else documentLanguage(l, document);
    l.languages[l.languages_next] = .{ .node = key, .language = found };
    l.languages_next = (l.languages_next + 1) % @as(u8, l.languages.len);
    return found;
}

/// The document's own language, HTML's pragma-set default language
/// (4.2.5.3): the `content` of its last `<meta
/// http-equiv="content-language">` - its first run of what is not white
/// space -, one that holds a comma passed over; none where it is longer
/// than a tag is kept. Looked for once the boxes are made
/// (`Layout.language`), `document` the document's node.
pub fn documentLanguage(l: *Layout, document: *const tree.Node) ?[]const u8 {
    if (!l.language_found) {
        l.language_found = true;
        l.language_length = 0;
        const white = " \t\n\r\x0C";
        var at: ?*const tree.Node = document;
        while (at) |n| : (at = tree.nextInTree(n, document)) {
            if (!tree.isHtml(n, .meta)) continue;
            const equiv = tree.attributeValue(n, "http-equiv") orelse continue;
            if (!std.ascii.eqlIgnoreCase(equiv, "content-language")) continue;
            const content = tree.attributeValue(n, "content") orelse continue;
            if (mem.indexOfScalar(u8, content, ',') != null) continue;
            const from = mem.trimStart(u8, content, white);
            const tag = from[0 .. mem.indexOfAny(u8, from, white) orelse from.len];
            if (tag.len == 0) continue;
            l.language_length = if (tag.len <= l.language.len) @intCast(tag.len) else 0;
            @memcpy(l.language[0..l.language_length], tag[0..l.language_length]);
        }
    }
    if (l.language_length == 0) return null;
    return l.language[0..l.language_length];
}

/// Whether a word to be hyphenated is read past `char` before it: a
/// space, or punctuation that opens or quotes - UAX #14's OP and QU, as
/// Blink reads past them (`ShouldSkipLeadingChar`).
pub fn skippedBefore(unicode_base: *UnicodeBase, char: u32) bool {
    return switch (char) {
        ' ', '\t', '\n', 0xA0 => true,
        '"', '\'', 0xA1, 0xAB, 0xBB, 0xBF, 0x2018, 0x2019, 0x201B...0x201D, 0x201F, 0x2039, 0x203A => true,
        0x275B...0x2760, 0x2E00...0x2E0D, 0x2E1C, 0x2E1D, 0x2E20, 0x2E21, 0x1F676...0x1F678 => true,
        else => unicode_base.CharClass(char) == .open,
    };
}

/// Whether one is read past `char` after it: a space, punctuation or a
/// control (Blink's `ShouldSkipTrailingChar`).
pub fn skippedAfter(unicode_base: *UnicodeBase, char: u32) bool {
    return switch (unicode_base.CharClass(char)) {
        .space, .punctuation, .dash, .open, .control => true,
        else => false,
    };
}

/// Where the line a word is broken on begins, in the text, and whether
/// the word is its paragraph's last (`lastWord`): what `pointsOf` asks
/// of a word broken as a line is (`hyphenationOf`), not of one measured
/// for the least width.
pub const OnLine = struct { from: u32, last: bool };

/// The places the word of units `first` to `end` may break at with a
/// hyphen by its language's hyphenation (`hyphens: auto`), into `into`,
/// as Chrome finds them: each text item's part of it on its own - Blink
/// breaks a word in the item that overflows -, the word read from that
/// part's start, or the word's where that is later, to the word's end.
/// The word is read past the spaces and the punctuation that opens or
/// quotes before it and the spaces, punctuation and controls after it;
/// one of fewer letters than `hyphenate-limit-chars` asks (5 for `auto`)
/// has none, nor in English one that begins with a capital, nor where
/// any letter may end a line (`word-break: break-all`, `line-break:
/// anywhere`); a hyphen leaves at least as many letters before and after
/// it as that asks, and never fewer than two before and three after
/// (Chrome's patterns' own). The item's style says whether it is
/// hyphenated, in which language and by which limits; a place counts
/// inside a unit of the item, not at its edges. On a line (`on`), the
/// paragraph's last word is not hyphenated where it begins neither the
/// line nor its item and something but spaces stands before it in the
/// block (Blink's `ShouldHyphenate`). False where there is none.
pub fn pointsOf(c: *Content, units: []const Unit, first: u32, end: u32, on: ?OnLine, into: *Points) bool {
    into.count = 0;
    const items = c.items.items();
    const text = c.text.items();
    const word_start = units[first].start;
    const word_end = units[end - 1].end;
    var k = first;
    while (k < end) {
        const index = units[k].item;
        var e = k + 1;
        while (e < end and units[e].item == index) e += 1;
        defer k = e;
        const item = items[index];
        if (item.kind != .text) continue;
        const start = @max(word_start, item.start);
        if (on) |line| {
            if (line.last and start > line.from and start > item.start and !onlySpaces(text[0..start])) continue;
        }
        partPoints(c, units, k, e, start, word_end, into);
    }
    return into.count > 0;
}

/// The places of `pointsOf` inside the units `first` to `end` of one
/// text item, its word read from `start` to `stop` in the text.
pub fn partPoints(c: *Content, units: []const Unit, first: u32, end: u32, start: u32, stop: u32, into: *Points) void {
    const hyphenation = c.l.hyphenation orelse return;
    const unicode_base = c.l.unicode_base;
    const text = c.text.items();
    const item = c.items.items()[units[first].item];
    const t = item.style.text;
    if (t.hyphens != .auto or !wraps(item.style) or t.word_break == .break_all or t.line_break == .anywhere) return;
    const language = languageOf(c.l, item.box) orelse return;
    if (language.len == 0) return;
    var from = start;
    var to = stop;
    while (from < to) {
        const read = utf8.read(text[from..to]);
        if (!skippedBefore(unicode_base, read.char)) break;
        from += @intCast(read.length);
    }
    while (to > from) {
        const read = utf8.readLast(text[from..to]);
        if (!skippedAfter(unicode_base, read.char)) break;
        to -= @intCast(read.length);
    }
    const word = text[from..to];
    if (word.len == 0 or word.len > most_word) return;
    var letters: u32 = 0;
    var capital = false;
    var i: usize = 0;
    while (i < word.len) : (letters += 1) {
        const char = utf8.next(word, &i);
        if (letters == 0) capital = unicode_base.CharClass(char) == .upper;
    }
    const limits = t.hyphenate_limit_chars;
    if (letters < if (limits.word == 0) 5 else limits.word) return;
    if (capital and std.ascii.startsWithIgnoreCase(language, "en")) return;
    const before: u32 = @max(2, limits.before);
    const after: u32 = @max(3, limits.after);
    var found: [most_word]u8 = undefined;
    if (hyphenation.hyphenate(language, word, found[0..word.len], before, after) == 0) return;
    var k = first;
    for (found[0..word.len], 0..) |yes, offset| {
        if (yes == 0) continue;
        const at: u32 = from + @as(u32, @intCast(offset));
        while (k < end and units[k].end <= at) k += 1;
        if (k == end or into.count == most_points) return;
        const u = units[k];
        if (u.start >= at or u.tab != null or c.combined(item)) continue;
        into.at[into.count] = at;
        into.unit[into.count] = k;
        into.count += 1;
    }
}

/// Whether the word that ends before unit `end` is its paragraph's last,
/// as Blink tells it (`ShouldHyphenate`): after it nothing but white
/// space, forced breaks, the edges of inline boxes and boxes out of the
/// flow - an inline block is a word after it.
pub fn lastWord(c: *const Content, units: []const Unit, end: u32) bool {
    const items = c.items.items();
    const text = c.text.items();
    for (units[end..]) |u| {
        switch (items[u.item].kind) {
            .text => if (mem.trim(u8, text[u.start..u.end], " \t\n").len > 0) return false,
            .atomic => return false,
            else => {},
        }
    }
    return true;
}

/// A place inside a word a line breaks at with a hyphen: in unit `unit`,
/// at `at` in the text, the unit `width` wide up to it; the hyphen it
/// ends with `hyphen` wide.
pub const Hyphenated = struct {
    unit: u32,
    at: u32,
    width: i32,
    hyphen: i32,
};

/// Where a line from unit `line_start`, `line_indent` in, that
/// overflows its room with unit `i`, breaks inside the word that
/// overflows it by its language's hyphenation (`pointsOf`), as Chrome
/// breaks it: at the word's last place where what is before it on the
/// line and its hyphen - the style's of the text it is in - fit, though
/// the word would fit whole on the next line. The word begins no
/// earlier than the line: the rest of one broken on the line before is
/// hyphenated as a word of its own. Where no place fits and the line has
/// nowhere else to break - no `candidate` - at its first, past the room,
/// unless its text lets a word break (`overflow-wrap`), which breaks it
/// then without a hyphen. Null where the word is not broken so.
pub fn hyphenationOf(c: *Content, units: []const Unit, line_start: u32, line_indent: i32, i: u32, available: i32, candidate: u32) Error!?Hyphenated {
    if (!c.auto_hyphens) return null;
    const items = c.items.items();
    const word = wordAround(units, line_start, i);
    var points: Points = .{};
    const on = OnLine{ .from = units[line_start].start, .last = lastWord(c, units, word[1]) };
    if (!pointsOf(c, units, word[0], word[1], on, &points)) return null;
    var p: usize = 0;
    var fitting: ?Hyphenated = null;
    var first: ?Hyphenated = null;
    var x = line_indent;
    var pen: Pen = .{};
    var k = line_start;
    find: while (k < word[1] and p < points.count) : (k += 1) {
        const u = units[k];
        while (p < points.count and points.unit[p] == k) : (p += 1) {
            const item = items[u.item];
            const spacing = spacingOf(c.l, item.style);
            const h = Hyphenated{
                .unit = k,
                .at = points.at[p],
                .width = c.widthOf(item, u.start, points.at[p], spacing),
                .hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false),
            };
            if (first == null) first = h;
            // Each place on is wider.
            if (x + h.width + h.hyphen > available) break :find;
            fitting = h;
        }
        x += pen.width(c, units, k, x);
    }
    if (fitting) |h| return h;
    if (candidate != none and candidate > line_start) return null;
    const h = first orelse return null;
    if (wordBreakingOf(items[units[h.unit].item].style) != .no) return null;
    return h;
}

/// A place inside a word a line may break at: the end of a cluster of
/// unit `unit`'s, at `at` in the text, the unit `width` wide up to it.
pub const WordBreak = struct {
    unit: u32,
    at: u32,
    width: i32,
};

/// Where a line from unit `line_start`, overflowing its room with
/// nowhere to break, breaks inside a word: after the last cluster that
/// fits of text that lets a word break - so that the place is the end of
/// a unit when all of it fits -, or after the first of them where none
/// fits. Null where no text on the line lets a word break.
pub fn wordBreakOf(c: *Content, units: []const Unit, line_start: u32, line_indent: i32, available: i32) Error!?WordBreak {
    const l = c.l;
    const text = c.text.items();
    const items = c.items.items();
    var last: ?WordBreak = null;
    var first: ?WordBreak = null;
    var x = line_indent;
    var pen: Pen = .{};
    var j = line_start;
    while (j < units.len) : (j += 1) {
        const u = units[j];
        const w = pen.width(c, units, j, x);
        const start_x = x;
        x +|= w;
        const item = items[u.item];
        // The end of a text that does not wrap, where the block breaks
        // words: a place to break at, as Blink breaks between such boxes
        // (overflow-wrap-break-word-nowrap-span-001, since 1.76).
        // One too wide breaks after it (its second test).
        if (wordBreakingOf(c.block.style) != .no and nowrapBoundary(c, units, j)) {
            const at = WordBreak{ .unit = j, .at = u.end, .width = w };
            if (start_x + w - u.hang <= available) last = at else if (first == null) first = at;
            continue;
        }
        if (item.kind != .text or u.tab != null or wordBreakingOf(item.style) == .no or c.combined(item)) continue;
        // Its clusters, up to the spaces at its end.
        var word_end = u.end;
        word_end = hangStart(text, item, u.start, word_end);
        if (word_end == u.start) continue;
        const spacing = spacingOf(l, item.style);
        if (first == null) {
            const at: u32 = @intCast(c.l.unicode_base.ClusterEnd(text.ptr, word_end, u.start));
            first = if (at == word_end)
                .{ .unit = j, .at = u.end, .width = w }
            else
                .{ .unit = j, .at = at, .width = c.widthOf(item, u.start, at, spacing) };
        }
        if (start_x + w - u.hang <= available) {
            last = .{ .unit = j, .at = u.end, .width = w };
            continue;
        }
        // The last of its clusters that fits, found by halves; nothing
        // after it fits.
        var ends: List(u32) = .{};
        defer ends.deinit(l.memory);
        var at: usize = u.start;
        while (at < word_end) {
            at = c.l.unicode_base.ClusterEnd(text.ptr, word_end, at);
            try ends.append(l.memory, @intCast(at));
        }
        var low: usize = 0;
        var high: usize = ends.len;
        var fitted: i32 = 0;
        while (low < high) {
            const middle = low + (high - low) / 2;
            const width = c.widthOf(item, u.start, ends.items()[middle], spacing);
            if (start_x + width <= available) {
                low = middle + 1;
                fitted = width;
            } else {
                high = middle;
            }
        }
        if (low > 0) last = .{ .unit = j, .at = ends.items()[low - 1], .width = fitted };
        break;
    }
    return last orelse first;
}

/// Where a line a word break ends (`wordBreakOf`) ends after unit
/// `end - 1`: past the spaces that hang after it and the boxes that
/// close there, which end the line with what they hold, as Blink keeps
/// a box's end on its last line (since 1.78).
pub fn pastClosing(c: *const Content, units: []const Unit, end: u32) u32 {
    const items = c.items.items();
    const text = c.text.items();
    var e = end;
    while (e < units.len and !units[e].break_before) : (e += 1) {
        const u = units[e];
        const item = items[u.item];
        switch (item.kind) {
            .close => {},
            // Spaces that hang, theirs too.
            .text => {
                if (!spacesHang(item.style) or u.end <= u.start) break;
                for (text[u.start..u.end]) |ch| if (!vanishes(ch)) return e;
            },
            else => break,
        }
    }
    return e;
}

/// The unit a word breaks inside cut there (`b`): the part before ends
/// its line, the rest - with the spaces after the word - begins the
/// next.
pub fn splitUnit(c: *Content, units: *List(Unit), b: WordBreak) Error!void {
    try cutUnit(c, units, b.unit, b.at, b.width);
    c.split = true;
}

/// The unit a word breaks inside with a hyphen cut there (`h`, from
/// `hyphenationOf`): the part before ends its line with the hyphen. The
/// place is one where the lines may be broken again for
/// `text-wrap-style`.
pub fn splitHyphenated(c: *Content, units: *List(Unit), h: Hyphenated) Error!void {
    try cutUnit(c, units, h.unit, h.at, h.width);
    units.items()[h.unit].hyphen = h.hyphen;
}

/// Unit `unit` cut at `at` in the text, the part before `width` wide:
/// that part ends there, the rest - with the spaces after the word and
/// what the unit's end adds - begins inside the word, a line breaking
/// before it.
pub fn cutUnit(c: *Content, units: *List(Unit), unit: u32, at: u32, width: i32) Error!void {
    const l = c.l;
    const text = c.text.items();
    const u = units.items()[unit];
    const item = c.items.items()[u.item];
    var word_end = u.end;
    // Its spaces part of its word where they do not hang, as the unit
    // was measured (`break-spaces`, since 1.76).
    if (spacesHang(item.style) and !c.combined(item)) word_end = hangStart(text, item, at, word_end);
    var rest = u;
    rest.start = at;
    rest.break_before = true;
    rest.inside = true;
    // `text-autospace`'s space at its end counted once, in its hang
    // (since 1.73); the one at the cut hangs off the piece before.
    const spaced = if (word_end == u.end and u.end > at) c.autospaceEnding(u.end) else 0;
    rest.width = c.wordWidth(item, at, word_end, u.end, spacingOf(l, item.style)) + u.hang - spaced;
    rest.least = rest.width;
    var before = u;
    before.end = at;
    before.width = width;
    before.least = width;
    before.hang = c.autospaceEnding(at);
    before.hyphen = 0;
    units.items()[unit] = before;
    try units.insert(l.memory, unit + 1, rest);
    // The unit the first line ends before is one on.
    if (c.first_end != none and unit < c.first_end) c.first_end += 1;
}

/// `text-wrap-style`'s `balance` and `pretty`: the greedy lines of
/// `spans` broken again where they score better (`wrap.zig`), as Blink
/// breaks them. A paragraph runs to a forced break. For `pretty` its
/// last four lines, where the last is one word shorter than a third of
/// its room, or the two before it end with hyphens. For `balance` the
/// block's first paragraph, of two to six lines; where too few places
/// to break at give no score and the block has no forced break, its
/// lines are broken in the narrowest room, to a pixel, that keeps them
/// as many (`bisect`). In a block a clamp cuts (`line-clamp`), `balance`
/// balances the lines it keeps among themselves, and `pretty` keeps them
/// greedy.
pub fn wrapStyled(c: *Content, units: *List(Unit), spans: *List(Span), width: i32, indent: Indent) Error!void {
    const style = c.block.style;
    const how = style.text.text_wrap_style;
    if (how != .balance and how != .pretty) return;
    if (!wraps(style) or c.split) return;
    // A block whose lines are clamped, where the clamp cuts them: its
    // `pretty` lines kept greedy; for `balance` the lines the clamp
    // keeps balanced among themselves, as Blink balances them - what
    // the greedy lines hold, the ellipsis after it not counted. Where
    // they all fit in it, nothing is cut, and they are broken as any
    // are.
    var shown = spans.len;
    // In a block in the flow of a vertical `-webkit-box` the clamp
    // counts lines through, the lines it has left (since 1.78).
    const clamp_left: ?u32 = left: {
        const wc = c.l.webkit_clamp;
        if (wc.container == null or wc.container == c.block or wc.past or wc.left == 0) break :left null;
        break :left wc.left;
    };
    if (flow.clampOf(style) orelse clamp_left) |most_lines| {
        if (spans.len > most_lines) {
            if (how == .pretty) return;
            shown = most_lines;
        }
    }
    var first: usize = 0;
    var line: usize = 0;
    while (line < shown) : (line += 1) {
        const all = spans.items();
        const ends = line + 1 == shown or endsForced(c, units.items(), all[line].end);
        if (!ends) continue;
        const count = line + 1 - first;
        if (how == .pretty) {
            const from = line + 1 - @min(count, wrap.most_optimal);
            if (shouldPretty(c, units.items(), all[from .. line + 1], width)) _ = try rebreak(c, units.items(), all[from .. line + 1], width, .pretty);
        } else {
            if (count >= 2 and count <= wrap.most_balanced and !try rebreak(c, units.items(), all[first .. line + 1], width, .balance)) {
                if (shown == spans.len and !hasForced(units.items())) try bisect(c, units, spans, width, indent, count);
            }
            return;
        }
        first = line + 1;
    }
}

/// Whether `pretty` scores the last lines of a paragraph: the last is
/// a single word shorter than a third of its room, or the two before it
/// end with hyphens (Blink's `ShouldOptimize`).
pub fn shouldPretty(c: *const Content, units: []const Unit, lines: []const Span, width: i32) bool {
    if (lines.len < 2) return false;
    const last = lines[lines.len - 1];
    var x: i32 = last.indent;
    var pen: Pen = .{};
    var hang: i32 = 0;
    var inside = false;
    for (units[last.first..last.end], last.first..) |u, i| {
        if (i > last.first and u.break_before) inside = true;
        const w = pen.width(c, units, @intCast(i), x);
        x += w;
        hang = hangAfter(u, w, hang);
    }
    const used = x - last.indent - hang;
    if (!inside and used * 3 < width - last.indent) return true;
    if (lines.len >= 3) {
        const a = lines[lines.len - 2];
        const b = lines[lines.len - 3];
        if (units[a.end - 1].hyphen > 0 and units[b.end - 1].hyphen > 0) return true;
    }
    return false;
}

pub fn hasForced(units: []const Unit) bool {
    for (units) |u| {
        if (u.forced) return true;
    }
    return false;
}

pub fn px(value: i32) f32 {
    return @as(f32, @floatFromInt(value)) / @as(f32, @floatFromInt(seam.unit));
}

/// The lines `lines` of one paragraph broken again where `wrap` scores
/// them best, in place; false where it found nothing better. The places
/// are where its lines could break, along it as if it were one line; a
/// tab's width is where it stands, which that cannot know, so a
/// paragraph with tabs keeps its lines.
pub fn rebreak(c: *Content, units: []const Unit, lines: []Span, width: i32, mode: wrap.Mode) Error!bool {
    const m = c.l.memory;
    const from = lines[0].first;
    const to = lines[lines.len - 1].end;
    for (units[from..to]) |u| {
        if (u.tab != null) return false;
    }
    const most = to - from + 1;
    const candidates = m.alloc(wrap.Candidate, most) orelse return error.OutOfMemory;
    defer m.free(wrap.Candidate, candidates);
    const where = m.alloc(u32, most) orelse return error.OutOfMemory;
    defer m.free(u32, where);
    const rooms = m.alloc(f32, lines.len) orelse return error.OutOfMemory;
    defer m.free(f32, rooms);
    for (lines, rooms) |line, *room| room.* = px(width - line.indent);
    const style = c.block.style;
    const options = wrap.Options{
        .mode = mode,
        .justified = style.text.text_align == .justify,
        .font_size = style.font.size,
        .width = px(width),
        .rooms = rooms,
    };
    const hyphen_penalty = wrap.hyphenPenalty(options);
    candidates[0] = .{ .no_break = 0, .if_break = 0 };
    where[0] = from;
    var count: usize = 1;
    var x: i32 = 0;
    var hang: i32 = 0;
    for (units[from..to], from..) |u, i| {
        if (i > from and u.break_before) {
            const hyphen = units[i - 1].hyphen;
            candidates[count] = .{
                .no_break = px(x),
                .if_break = px(x - hang + hyphen),
                .penalty = if (hyphen > 0) hyphen_penalty else 0,
                .hyphenated = hyphen > 0,
            };
            where[count] = @intCast(i);
            count += 1;
        }
        x += u.width;
        hang = hangAfter(u, u.width, hang);
    }
    candidates[count] = .{ .no_break = px(x), .if_break = px(x - hang) };
    where[count] = to;
    count += 1;
    const ends = m.alloc(u32, lines.len) orelse return error.OutOfMemory;
    defer m.free(u32, ends);
    if (!try wrap.optimize(m, candidates[0..count], options, lines.len, ends)) return false;
    var start = from;
    for (lines, ends) |*line, end| {
        line.first = start;
        line.end = where[end];
        start = line.end;
    }
    return true;
}

/// Blink's other way to `balance`: the narrowest room, to a pixel, in
/// which the block's `count` lines stay as many, sought by halves from
/// four fifths of their mean width up; the lines broken there, laid out
/// in the whole room still.
pub fn bisect(c: *Content, units: *List(Unit), spans: *List(Span), width: i32, indent: Indent, count: usize) Error!void {
    const m = c.l.memory;
    var sum: i32 = 0;
    for (spans.items()) |line| {
        var x: i32 = line.indent;
        var pen: Pen = .{};
        var hang: i32 = 0;
        for (units.items()[line.first..line.end], line.first..) |u, i| {
            const w = pen.width(c, units.items(), @intCast(i), x);
            x += w;
            hang = hangAfter(u, w, hang);
        }
        sum += x - line.indent - hang;
    }
    var lower: i32 = @divTrunc(@divTrunc(sum, @as(i32, @intCast(count))) * 8 + 5, 10);
    // No narrower than its widest piece: in less room a word overflows,
    // or `overflow-wrap` breaks it, which Blink's balancing takes as too
    // narrow (`ParagraphLineBreaker`, since 1.76).
    for (units.items()) |u| {
        if (u.tab != null or u.forced) continue;
        lower = @max(lower, u.width -| u.hang -| 1);
    }
    var upper: i32 = width;
    var trial: List(Span) = .{};
    defer trial.deinit(m);
    var copy: List(Unit) = .{};
    defer copy.deinit(m);
    while (lower + seam.unit < upper) {
        const middle = @divTrunc(upper + lower, 2);
        copy.len = 0;
        try copy.appendSlice(m, units.items());
        trial.len = 0;
        const was = c.split;
        try breakLines(c, &copy, middle, indent, &trial);
        c.split = was;
        if (trial.len <= count) upper = middle else lower = middle;
    }
    if (upper >= width) return;
    spans.len = 0;
    try breakLines(c, units, upper, indent, spans);
}

/// `text-fit` (CSS Text 5's 9.1, since 1.73): the content of a block put
/// in again at a scale - each style its boxes' content is put in made
/// again with its font `scale` times as large (`Content.fitStyle`), all
/// else as it is: lengths computed (`em` too), a line height given as a
/// length, as Blink leaves them unscaled.
pub const Fitting = struct {
    scale: f32,
    styles: List(FitStyle) = .{},
};

pub const FitStyle = struct { from: *const css.Style, to: *const css.Style };

/// The content of a block put in again at a scale (`Fit.contentAt`):
/// whether it came to the same items as the block's own, which it is
/// laid out in place of where it did.
pub const Alt = struct {
    c: Content,
    fitting: Fitting,
    same: bool = false,
};

/// A piece of text on a line built at another scale (`Fit`): its
/// fragment, and the style and the face its item had there.
pub const FitMark = struct { fragment: u32, style: *const css.Style, face: ?*const Face };

/// How `text-fit` grows or shrinks a block's lines to fill its width, as
/// Chrome 159 does (Blink's `MeasurePerBlockScale` and `LineFitter`):
/// the lines broken at the fonts' own sizes, then each line's text
/// scaled - its inline boxes' margins, borders and padding, its inline
/// blocks, its fixed letter and word spacing as they are - so that the
/// line is as wide as the block: `consistent` all lines by the least
/// scale any line takes (one within 2 pixels of the width taking none),
/// `per-line-all` each line by its own, `per-line` each but the last; a
/// `grow` only up, a `shrink` only down, a percentage the most it may
/// go. Chrome draws a line's text scaled as it paints it; here its
/// content is put in again with its fonts at the scale (`Fitting`) and
/// the line built in that - its height from the scaled fonts, a line
/// height of a length not scaled - and the items of each line given the
/// styles and faces they were built in (`apply`). Not in a block with a
/// float, an initial letter or ruby in it, as Blink has it.
pub const Fit = struct {
    /// Each line's scale; none where no line is fitted.
    scales: List(f32) = .{},
    /// The content put in at the last scale asked for.
    alt: ?*Alt = null,
    marks: List(FitMark) = .{},
    /// The content the line being built is built in (`begin`), swapped
    /// into the block's.
    current: ?*Content = null,

    /// Line `index` built in the content put in at its scale, in place
    /// of the block's own (`swapMeasures`), till `end`. Out of `layout`,
    /// whose frame stays small.
    fn begin(fit: *Fit, c: *Content, styled_first: bool, index: usize) Error!void {
        const l = c.l;
        fit.current = null;
        const scale = fit.scaleOf(index);
        if (scale == 1) return;
        const alt = try fit.contentAt(l, c, styled_first, scale) orelse return;
        swapMeasures(c, alt);
        fit.current = alt;
    }

    /// The line `begin` began, its fragments `frags` from `first`:
    /// marked, and the block's content swapped back.
    fn end(fit: *Fit, c: *Content, frags: []const box_mod.Fragment, first: u32) Error!void {
        const l = c.l;
        const alt = fit.current orelse return;
        fit.current = null;
        defer swapMeasures(c, alt);
        try fit.mark(l, c, frags, first);
    }

    /// The scales of the lines of `c` (`measure`), kept off `layout`'s
    /// stack; null where none is fitted.
    pub noinline fn make(c: *Content, units: []const Unit, spans: []const Span, width: i32, styled_first: bool) Error!?*Fit {
        const l = c.l;
        const fit = l.memory.create(Fit) orelse return error.OutOfMemory;
        fit.* = .{};
        errdefer destroy(l, fit);
        try fit.measure(c, units, spans, width);
        if (fit.scales.len == 0) {
            destroy(l, fit);
            return null;
        }
        try fit.begin(c, styled_first, 0);
        return fit;
    }

    /// The line built ended (`end`), its fragments from `first`, and
    /// line `index` begun (`begin`) - after the last, the text of the
    /// lines put in `out` in the styles and faces they were built in
    /// (`apply`), the faces `text-spacing-trim` gave first as `layout`
    /// gives them for a block not fitted: one call a line, `layout`'s
    /// frame kept small.
    pub noinline fn next(fit: *Fit, c: *Content, first: u32, styled_first: bool, index: usize, out: *box_mod.Lines, lines: []const box_mod.Line, fragments: []box_mod.Fragment) Error!void {
        try fit.end(c, fragments[first..], first);
        if (index < fit.scales.len) return fit.begin(c, styled_first, index);
        for (c.trims.items()) |t| out.items[t.item].face = c.items.items()[t.item].face;
        try fit.apply(c, out, lines, fragments);
    }

    pub noinline fn destroy(l: *Layout, fit: *Fit) void {
        fit.deinit(l);
        l.memory.destroy(Fit, fit);
    }

    noinline fn deinit(fit: *Fit, l: *Layout) void {
        fit.drop(l);
        fit.scales.deinit(l.memory);
        fit.marks.deinit(l.memory);
    }

    noinline fn drop(fit: *Fit, l: *Layout) void {
        const a = fit.alt orelse return;
        a.c.deinit();
        a.fitting.styles.deinit(l.memory);
        l.memory.destroy(Alt, a);
        fit.alt = null;
    }

    fn scaleOf(fit: *const Fit, line: usize) f32 {
        return if (line < fit.scales.len) fit.scales.items()[line] else 1;
    }

    /// Whether `text-fit` fits the lines of the content `c`.
    pub fn applies(l: *const Layout, c: *const Content) bool {
        if (!l.text_fit or c.block.style.text.text_fit.kind == .none) return false;
        return !c.sizing and !c.has_floats and c.letter == none and !c.ruby;
    }

    /// The scale of each line of `spans`, from the lines built at the
    /// fonts' own sizes (`buildLine`, its fragments let go).
    fn measure(fit: *Fit, c: *Content, units: []const Unit, spans: []const Span, width: i32) Error!void {
        const l = c.l;
        const m = l.memory;
        // Each line's width, how much of it is text that scales, and
        // whether it ends its paragraph - the block's last line, or one
        // a forced break ends (Blink's `LineInfo::IsLastLine`).
        var measured: List([3]i32) = .{};
        defer measured.deinit(m);
        {
            var scratch: List(box_mod.Fragment) = .{};
            defer scratch.deinit(m);
            var open: List(u32) = .{};
            defer open.deinit(m);
            const after = c.after.len;
            defer c.after.len = after;
            var soft = false;
            for (spans, 0..) |span, index| {
                const last_line = index + 1 == spans.len;
                const forced = endsForced(c, units, span.end);
                const on = units[span.first..span.end];
                c.trimLine(on, width, span.indent, soft);
                soft = !forced;
                scratch.len = 0;
                const used = try buildLine(l, c, on, &scratch, &open, span.indent, width, !last_line and !forced);
                try measured.append(m, .{ used, flexibleOf(l, c, scratch.items()), @intFromBool(last_line or forced) });
            }
        }
        const tf = c.block.style.text.text_fit;
        const grow = tf.kind == .grow;
        const limit: ?f32 = if (tf.limit > 0) tf.limit / 100 else null;
        // Blink's epsilon: two device pixels.
        const epsilon = 2 * seam.unit;
        if (tf.method == .consistent) {
            var least = std.math.inf(f32);
            for (measured.items()) |u| {
                const remaining = width - u[0];
                if (remaining > -epsilon and remaining < epsilon) continue;
                if (u[1] <= 0 or remaining + u[1] <= 0) continue;
                least = @min(least, @as(f32, @floatFromInt(remaining + u[1])) / @as(f32, @floatFromInt(u[1])));
            }
            if (!std.math.isFinite(least)) return;
            const s = restrictFit(least, grow, limit);
            if (s == 1 or (s < 1 and grow) or (s > 1 and !grow)) return;
            for (measured.items()) |_| try fit.scales.append(m, s);
            return;
        }
        var any = false;
        for (measured.items()) |u| {
            const diff = width - u[0];
            var s: f32 = 1;
            const near = diff > -epsilon and diff < epsilon;
            const wrong_way = (diff > 0 and !grow) or (diff < 0 and grow);
            // `per-line` keeps a paragraph's last line as it is - before
            // a forced break too, as Blink's `LineFitter::MeasureScale`.
            const last_kept = tf.method == .per_line and u[2] != 0;
            if (!near and !wrong_way and !last_kept and u[1] > 0) {
                s = restrictFit(@as(f32, @floatFromInt(width - (u[0] - u[1]))) / @as(f32, @floatFromInt(u[1])), grow, limit);
            }
            if (!(s > 0) or !std.math.isFinite(s)) s = 1;
            if (s != 1) any = true;
            try fit.scales.append(m, s);
        }
        if (!any) fit.scales.len = 0;
    }

    /// The content of `c`'s block put in again at `scale`, kept for the
    /// lines after; null where it did not come to the same items.
    noinline fn contentAt(fit: *Fit, l: *Layout, c: *const Content, styled_first: bool, scale: f32) Error!?*Content {
        if (fit.alt) |a| {
            if (a.fitting.scale == scale) return if (a.same) &a.c else null;
            fit.drop(l);
        }
        const a = l.memory.create(Alt) orelse return error.OutOfMemory;
        a.* = .{ .c = .{ .l = l, .block = c.block, .inner = c.inner, .first = styled_first, .switch_item = c.switch_item, .switch_at = c.switch_at }, .fitting = .{ .scale = scale } };
        a.c.fitting = &a.fitting;
        fit.alt = a;
        try a.c.begin();
        a.same = sameItems(c, &a.c);
        return if (a.same) &a.c else null;
    }

    /// Notes the styles and faces of the text of a line built in the
    /// content put in at its scale.
    noinline fn mark(fit: *Fit, l: *Layout, c: *const Content, frags: []const box_mod.Fragment, first: u32) Error!void {
        const items = c.items.items();
        for (frags, 0..) |f, k| {
            if (f.kind != .text) continue;
            const item = items[f.item];
            try fit.marks.append(l.memory, .{ .fragment = first + @as(u32, @intCast(k)), .style = item.style, .face = item.face });
        }
    }

    /// The items of the lines given the styles and faces their text was
    /// built in (`marks`): a text item whose pieces are on lines of other
    /// scales cut where each such line begins, each part an item of its
    /// own - its source and white space walked to where it begins
    /// (`Walk`) -, in the order of the content; the fragments pointed at
    /// the items as they are now.
    fn apply(fit: *Fit, c: *const Content, out: *box_mod.Lines, lines: []const box_mod.Line, fragments: []box_mod.Fragment) Error!void {
        if (fit.marks.len == 0) return;
        const l = c.l;
        const text_length = c.text.len;
        const anchors = c.anchors.items();
        const m = l.memory;
        const old = out.items;
        const mark_of = m.alloc(u32, fragments.len) orelse return error.OutOfMemory;
        defer m.free(u32, mark_of);
        @memset(mark_of, none);
        for (fit.marks.items(), 0..) |mk, k| mark_of[mk.fragment] = @intCast(k);
        const line_of = m.alloc(u32, fragments.len) orelse return error.OutOfMemory;
        defer m.free(u32, line_of);
        @memset(line_of, 0);
        for (lines, 0..) |ln, k| @memset(line_of[ln.first..][0..ln.count], @intCast(k));
        // Each item's text fragments in the order of the lines.
        const from = m.alloc(u32, old.len + 1) orelse return error.OutOfMemory;
        defer m.free(u32, from);
        @memset(from, 0);
        for (fragments) |f| {
            if (f.kind == .text) from[f.item + 1] += 1;
        }
        for (1..from.len) |k| from[k] += from[k - 1];
        const order = m.alloc(u32, from[old.len]) orelse return error.OutOfMemory;
        defer m.free(u32, order);
        {
            const fill = m.alloc(u32, old.len) orelse return error.OutOfMemory;
            defer m.free(u32, fill);
            @memcpy(fill, from[0..old.len]);
            for (fragments, 0..) |f, k| {
                if (f.kind != .text) continue;
                order[fill[f.item]] = @intCast(k);
                fill[f.item] += 1;
            }
        }
        const moved = m.alloc(u32, old.len) orelse return error.OutOfMemory;
        defer m.free(u32, moved);
        var made: List(Item) = .{};
        defer made.deinit(m);
        const Piece = struct { line: u32, start: u32, mark: u32 };
        var pieces: List(Piece) = .{};
        defer pieces.deinit(m);
        const marks = fit.marks.items();
        for (old, 0..) |item, index| {
            moved[index] = @intCast(made.len);
            const own = order[from[index]..from[index + 1]];
            if (item.kind != .text or own.len == 0) {
                try made.append(m, item);
                continue;
            }
            pieces.len = 0;
            for (own) |k| {
                const f = fragments[k];
                const start: u32 = if (f.start >= text_length) std.math.maxInt(u32) else f.start;
                if (pieces.len > 0) {
                    const last = &pieces.items()[pieces.len - 1];
                    if (last.line == line_of[k] or sameMark(marks, last.mark, mark_of[k])) {
                        if (last.line == line_of[k]) last.start = @min(last.start, start);
                        continue;
                    }
                }
                try pieces.append(m, .{ .line = line_of[k], .start = start, .mark = mark_of[k] });
            }
            // A part begins where its first line's text does, after the
            // part before it.
            var kept: usize = 1;
            for (pieces.items()[1..]) |p| {
                const floor = if (kept == 1) item.start else pieces.items()[kept - 1].start;
                if (p.start == std.math.maxInt(u32) or p.start <= floor or p.start >= item.end) continue;
                pieces.items()[kept] = p;
                kept += 1;
            }
            pieces.len = kept;
            var walk = Walk.of(anchors, &item);
            for (pieces.items(), 0..) |p, k| {
                var part = item;
                if (k > 0) {
                    part.start = p.start;
                    while (walk.out < p.start) _ = walk.next() orelse break;
                    part.source = @intCast(walk.i);
                    part.after_space = walk.after;
                }
                if (k + 1 < pieces.len) part.end = pieces.items()[k + 1].start;
                if (p.mark != none) {
                    part.style = marks[p.mark].style;
                    part.face = marks[p.mark].face;
                }
                try made.append(m, part);
            }
            // Its fragments of the part of their line.
            for (own) |k| {
                var p: usize = 0;
                while (p + 1 < pieces.len and pieces.items()[p + 1].line <= line_of[k]) p += 1;
                fragments[k].item = moved[index] + @as(u32, @intCast(p));
            }
        }
        for (fragments) |*f| {
            if (f.kind != .text) f.item = moved[f.item];
        }
        const items = l.pool.alloc(Item, made.len) orelse return error.OutOfMemory;
        @memcpy(items, made.items());
        out.items = items;
    }

    fn sameMark(marks: []const FitMark, a: u32, b: u32) bool {
        if (a == b) return true;
        if (a == none or b == none) return false;
        return marks[a].style == marks[b].style and marks[a].face == marks[b].face;
    }
};

/// A scale kept within `text-fit`'s limit, a factor (Blink's
/// `RestrictScale`): a growth no more than it, a shrink no less.
pub fn restrictFit(scale: f32, grow: bool, limit: ?f32) f32 {
    const most = limit orelse return scale;
    return if (grow) @min(scale, @max(most, 1)) else @max(scale, @min(most, 1));
}

/// Whether the content put in again at a scale came to the same items
/// as the block's own.
pub fn sameItems(a: *const Content, b: *const Content) bool {
    if (!mem.eql(u8, a.text.items(), b.text.items()) or a.items.len != b.items.len) return false;
    if (a.vertical.len != b.vertical.len or a.later.len != b.later.len or a.trims.len != b.trims.len or a.autospaces.len != b.autospaces.len) return false;
    for (a.items.items(), b.items.items()) |x, y| {
        if (x.kind != y.kind or x.box != y.box or x.start != y.start or x.end != y.end) return false;
    }
    return true;
}

/// What of a line's text `text-fit` scales (Blink's flexible size): its
/// text's widths, the fixed letter and word spacing in them left out -
/// but not what hangs, its tabs and its hyphen.
pub fn flexibleOf(l: *Layout, c: *const Content, frags: []const box_mod.Fragment) i32 {
    const items = c.items.items();
    var sum: i32 = 0;
    for (frags) |f| {
        if (f.kind != .text or f.hangs or f.tab or f.hyphen) continue;
        const item = items[f.item];
        const t = item.style.text;
        const letter: i32 = if (!t.letter_spacing.normal and t.letter_spacing.value.kind == .length) seam.fromPx(t.letter_spacing.value.px) else 0;
        const word: i32 = if (t.word_spacing.kind == .length) seam.fromPx(t.word_spacing.px) else 0;
        if (letter == 0 and word == 0) {
            sum +|= f.width;
            continue;
        }
        var spacing = spacingOf(l, item.style);
        spacing.letter -= letter;
        spacing.word -= word;
        sum +|= c.widthWith(item, f.start, f.end, spacing, .{ .before = f.around_before, .after = f.around_after });
    }
    return sum;
}

/// The measures of a block's content and those of its content put in at
/// a scale changed over, the one laid out in the other's place
/// (`Fit`): its items, how they sit, its root inline box, the brackets
/// of `text-spacing-trim`, the spaces of `text-autospace`, its scale.
pub noinline fn swapMeasures(a: *Content, b: *Content) void {
    mem.swap(List(Item), &a.items, &b.items);
    mem.swap(List(Vertical), &a.vertical, &b.vertical);
    mem.swap(Vertical, &a.root, &b.root);
    mem.swap(Vertical, &a.root_first, &b.root_first);
    mem.swap(List(Later), &a.later, &b.later);
    mem.swap(*const Face, &a.block_face, &b.block_face);
    mem.swap(List(Content.Trimmed), &a.trims, &b.trims);
    mem.swap(List(AutoSpace), &a.autospaces, &b.autospaces);
    mem.swap(?*Fitting, &a.fitting, &b.fitting);
}

/// Whether a line broken after `ch` loses it: a space, a tab.
pub fn vanishes(ch: u8) bool {
    return ch == ' ' or ch == '\t';
}
