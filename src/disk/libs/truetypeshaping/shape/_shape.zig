// SPDX-License-Identifier: MIT
//! A run shaped: the stages a call takes it through.
//!
//! `shape` works on a buffer the caller filled with the run's glyphs in
//! the order they are read, and on a font's three tables as bytes. It
//! needs nothing of the system but memory, so a tool on the host shapes
//! with the same code.
//!
//! The stages, in their order:
//!
//!   - Each glyph gets the bits of the features that hold for it. A
//!     feature that holds for the whole run, and whose tag the list has
//!     once, shares one bit with all such; every other feature gets a bit
//!     of its own, of which there are 31. Where two features of one tag
//!     hold for a glyph, the later one's bit replaces the earlier one's.
//!   - Each glyph is sorted by `GDEF`; where the font does not sort its
//!     glyphs, a glyph keeps the kind the caller gave it.
//!   - `GSUB`'s lookups for the features, in the order the table lists
//!     them.
//!   - Each glyph's advance, from the font.
//!   - `GPOS`'s lookups, likewise, and the offsets of what they attached
//!     worked out.
//!   - A run read from right to left is turned around: the answer is in
//!     the order it is drawn.
//!
//! A variable font is shaped at the place on its axes the caller says
//! with the font's coordinates (`Font.coords`): the features a table
//! replaces under conditions on the axes are the ones for that place,
//! and the kernings and anchors `GPOS` varies are what they are there
//! (`_variation.zig`). The advances are the caller's to give for the
//! place, and so is what an item of `GDEF`'s store of deltas adds there
//! (`Font.deltaFn`): the store is read by the font, not here.
//!
//! A run that is a text (`Order.text`) goes through more:
//!
//!   - `GSUB` is applied in two goes: first the lookups of `rvrn`, which
//!     picks the glyphs a variable font draws in their stead, with what
//!     the language requires; then those of every other feature. A
//!     lookup of the second go so finds the glyphs the first one left.
//!   - After `GSUB` the characters a text does not show are taken out,
//!     unless a lookup made something of them. The bytes of one fall to
//!     the glyph drawn before it, which in a run read from right to left
//!     is the one behind it in the text.
//!   - A space of a set width that is drawn with the font's space glyph
//!     gets its width in place of that glyph's advance, unless a lookup
//!     made a ligature of it.
//!   - After `GPOS`, where the language has no `kern` feature there, the
//!     font's `kern` table sets pairs closer or apart: each glyph the
//!     feature holds for and the next one that is no mark, the left of
//!     the two taking the value on its advance.
//!   - Then a mark's advance is 0. In a font without `GPOS`, read from
//!     left to right, the mark is set on the glyph before it by the two
//!     outlines' boxes (`setMarks`), or moves back by what its advance
//!     was where there are none.
//!
//! A text of a script with a model (`Order.model`, `_indic.zig`) is
//! shaped by its syllables: `GSUB` is applied in the model's goes
//! (`substituteByModel`), with the syllables numbered, arranged and
//! finished between them, and its marks keep the advances the font
//! gives them and stay where they are.
//!
//! A text of a script whose letters join (`Order.joining`,
//! `_joining.zig`) carries the form each letter takes in its items, and
//! `GSUB` is applied in the joining model's goes (`substituteInGoes`):
//! a joining form's feature holds for the items of that form alone. A
//! text of Arabic in a font without the joining forms' features is drawn
//! with the presentation forms the font has glyphs for
//! (`_forms.zig`), after its `rlig`.
//! The pieces its `stch` lookups made are repeated over the word behind
//! them once the glyphs have their places (`_joining.stretch`).
//!
//! A run set upright in a column (`Order.down`, `TTS_TOP_TO_BOTTOM`) is
//! read from the top down and answered so. Each glyph's advance is its
//! advance down the column (`Font.columnFn`), and its offsets start as
//! the way from the column's point to its own origin: left by
//! `origin_x`, down by `origin_y`. `GPOS` then works down the page
//! (`_gpos.zig`). `vert` is looked for under any script where neither
//! table lists it for the script and the language, as HarfBuzz looks for
//! it. A text in a column is not kerned by the `kern` table, whose pairs
//! are for a line, and its stretched pieces are not repeated. In a font
//! without `GPOS` its marks are set on their letters from the letters'
//! own origins (`setMarks`).

const sdk = @import("sdk");
const truetypeshaping = sdk.truetypeshaping;
const VerticalMetrics = sdk.truetype.VerticalMetrics;
const Feature = truetypeshaping.Feature;
const _tables = @import("_tables.zig");
const Table = _tables.Table;
const _buffer = @import("_buffer.zig");
const Buffer = _buffer.Buffer;
const Memory = _buffer.Memory;
const Gdef = @import("_gdef.zig").Gdef;
const _match = @import("_match.zig");
const _lookup = @import("_lookup.zig");
const _plan = @import("_plan.zig");
const _gpos = @import("_gpos.zig");
const _normal = @import("_normal.zig");
const _variation = @import("_variation.zig");
const _indic = @import("_indic.zig");
const _joining = @import("_joining.zig");
const _forms = @import("_forms.zig");
const _syllable = @import("_syllable.zig");

/// What a font gives the shaping: its tables, of no length where it has
/// none, its place on its axes, its glyphs' advances there and what its
/// store of deltas adds there. A text asks it for more: the glyph of a
/// character, the one of a character with a selector behind it (0 where
/// the font has none for the two), its `kern` table, and how many units
/// its em has, by which a space the font lacks gets its width.
pub const Font = struct {
    gdef: Table = Table.none,
    gsub: Table = Table.none,
    gpos: Table = Table.none,
    /// A variable font's place: a coordinate an axis, in 14 bits of
    /// fraction, -16384 to 16384. Empty for a font at its default, and
    /// for one that has no axes.
    coords: []const i16 = &.{},
    context: *anyopaque,
    advanceFn: *const fn (context: *anyopaque, glyph: u32) i32,
    /// What the font's `kern` table has for two glyphs side by side, the
    /// left one first; null where the call does not ask.
    kerningFn: ?*const fn (context: *anyopaque, left: u32, right: u32) i32 = null,
    glyphFn: ?*const fn (context: *anyopaque, char: u32) u32 = null,
    /// The box of a glyph's outline, in the font's units, y up from the
    /// baseline; false for a glyph of none. Null where the call does not
    /// ask: marks are then set by their advances alone.
    boxFn: ?*const fn (context: *anyopaque, glyph: u32, box: *Box) bool = null,
    variantFn: ?*const fn (context: *anyopaque, char: u32, selector: u32) u32 = null,
    /// How many of the font's units an em has.
    emFn: ?*const fn (context: *anyopaque) u32 = null,
    /// What an item of a store of deltas adds at the font's place; null
    /// for a font whose numbers are not varied.
    deltaFn: ?_variation.DeltaFn = null,
    /// A glyph's measures standing upright in a column - truetype.library's
    /// `GlyphVerticalMetrics` - at the font's place; null where the call
    /// sets no column.
    columnFn: ?*const fn (context: *anyopaque, glyph: u32) VerticalMetrics = null,

    /// A glyph's advance along the line, or down the column for `down`.
    pub fn advanceOf(font: *const Font, glyph: u32, down: bool) i32 {
        if (down) {
            if (font.columnFn) |columnFn| return columnFn(font.context, glyph).advance;
        }
        return font.advanceFn(font.context, glyph);
    }
};

/// The box of a glyph's outline.
pub const Box = struct {
    x_min: i32 = 0,
    y_min: i32 = 0,
    x_max: i32 = 0,
    y_max: i32 = 0,
};

/// Where a mark goes on its letter, by its combining class.
const Side = enum { none, above, below };
const Edge = enum { middle, left, right };
const Seat = struct { side: Side, edge: Edge = .middle, gap: bool = true };

fn seatOf(combining: u8) Seat {
    return switch (combining) {
        230 => .{ .side = .above },
        228 => .{ .side = .above, .edge = .left },
        232 => .{ .side = .above, .edge = .right },
        214 => .{ .side = .above, .gap = false },
        216 => .{ .side = .above, .edge = .right, .gap = false },
        220 => .{ .side = .below },
        218 => .{ .side = .below, .edge = .left },
        222 => .{ .side = .below, .edge = .right },
        202 => .{ .side = .below, .gap = false },
        200 => .{ .side = .below, .edge = .left, .gap = false },
        else => .{ .side = .none },
    };
}

/// Sets the marks of a text read from left to right on the glyphs
/// before them, in a font without `GPOS`: each mark's advance becomes 0.
/// Where the font says its glyphs' boxes (`boxFn`), a mark is put over
/// the middle of its letter's box - at its left or right edge where its
/// combining class says so - and, where the class says above or below,
/// lifted or lowered until it clears what is there, with a sixteenth of
/// an em between: the letter, and the marks set on that side before it.
/// A mark that clears it already stays at its height. Without the boxes,
/// or for a mark or a letter of no outline, the mark moves back by what
/// its advance was and no further.
///
/// In a column (`Order.down`) the same is done from the letter's own
/// origin, which its offsets place away from the column's point: the
/// mark's offsets become the letter's, and the letter's advance down the
/// column, with the move by the boxes added. Without the boxes the mark
/// moves up by what its advance was, onto the letter above it.
fn setMarks(order: *const Order, buffer: *Buffer) void {
    const font = &order.font;
    const gap: i32 = if (font.emFn) |emFn| @intCast(emFn(font.context) / 16) else 0;
    var base: ?Box = null;
    var base_advance: i32 = 0;
    var base_x: i32 = 0;
    var base_y: i32 = 0;
    var top: i32 = 0;
    var bottom: i32 = 0;
    for (buffer.slice()) |*item| {
        if (item.class != _buffer.CLASS_MARK) {
            base = null;
            base_advance = item.advance;
            base_x = item.x_offset;
            base_y = item.y_offset;
            if (font.boxFn) |boxFn| {
                var box: Box = .{};
                if (boxFn(font.context, item.glyph, &box)) {
                    base = box;
                    top = box.y_max;
                    bottom = box.y_min;
                }
            }
            continue;
        }
        const advance = item.advance;
        item.advance = 0;
        var own: Box = .{};
        const on = base orelse {
            moveBack(item, advance, order.down);
            continue;
        };
        if (!font.boxFn.?(font.context, item.glyph, &own)) {
            moveBack(item, advance, order.down);
            continue;
        }
        const seat = seatOf(item.combining);
        // From the point behind the letter to the letter's own point,
        // and from there to where the mark's box belongs.
        const across = switch (seat.edge) {
            .middle => on.x_min + @divTrunc((on.x_max - on.x_min) - (own.x_max - own.x_min), 2) - own.x_min,
            .left => on.x_min - own.x_min,
            .right => on.x_max - own.x_max,
        };
        if (order.down) {
            item.x_offset = across +| base_x;
            item.y_offset = base_y +| base_advance;
        } else {
            item.x_offset +|= across -| base_advance;
        }
        const room: i32 = if (seat.gap) gap else 0;
        switch (seat.side) {
            .above => {
                const lift = top + room - own.y_min;
                if (lift > 0) item.y_offset +|= lift;
                top = own.y_max + @max(lift, 0);
            },
            .below => {
                const drop = bottom - room - own.y_max;
                if (drop < 0) item.y_offset +|= drop;
                bottom = own.y_min + @min(drop, 0);
            },
            .none => {},
        }
    }
}

/// Moves a mark whose advance was `advance` back by it, onto the glyph
/// before it: left, or in a column (`down`) up.
fn moveBack(item: *_buffer.Item, advance: i32, down: bool) void {
    if (down) item.y_offset +|= advance else item.x_offset -|= advance;
}

/// What a call asks for.
pub const Order = struct {
    memory: Memory,
    font: Font,
    /// The script's tag, and the other one of a script that has two,
    /// tried where a table does not list the first; 0 for none.
    script: u32 = 0,
    other_script: u32 = 0,
    language: u32 = 0,
    /// The run is read from right to left.
    backward: bool = false,
    /// The run is set upright in a column, read from the top down: see
    /// the file's head. It needs `Font.columnFn`.
    down: bool = false,
    features: []const Feature = &.{},
    /// The run is a text: see the file's head.
    text: bool = false,
    /// The run is left in the order it is read, for a caller that turns
    /// several around as one.
    unturned: bool = false,
    /// The run is a text of a script with a model (`_indic.zig`): its
    /// items say what their characters are, and the first `own` of the
    /// features are the model's.
    model: bool = false,
    /// The run is a text of a script whose letters join
    /// (`_joining.zig`): its items carry their forms, and the first
    /// `own` of the features are the text's defaults and the model's.
    joining: bool = false,
    own: u32 = 0,
    /// The text before the run ends in the middle of a word.
    after_letter: bool = false,
};

/// What every stage of a call works with.
const Call = struct {
    order: *const Order,
    gdef: *const Gdef,
    buffer: *Buffer,
    places: [*]u32,
};

const variations_tag = truetypeshaping.featureTag("rvrn");
const kerning_tag = truetypeshaping.featureTag("kern");
const column_tag = truetypeshaping.featureTag("vert");

/// The bits a call has for features of their own.
const own_bits = 31;

/// How much work a table may do on a run of `length` glyphs
/// (`Apply.spend`): 65536 pieces a glyph, and a million for a short run.
pub fn workFor(length: u32) u32 {
    const work = @as(u64, length) * 0x0001_0000;
    return if (work < 0x0010_0000) 0x0010_0000 else if (work > 0xFFFF_FFFF) 0xFFFF_FFFF else @intCast(work);
}

/// Whether `features` has the tag of its entry `index` in another entry
/// too.
fn tagTwice(features: []const Feature, index: usize) bool {
    for (features, 0..) |feature, other| {
        if (other != index and feature.tag == features[index].tag) return true;
    }
    return false;
}

/// Gives each of `features` its bit, in `wanted`. False when there are
/// more that need one of their own than there are bits.
fn assignBits(features: []const Feature, wanted: []_plan.Wanted) bool {
    var used: u32 = 0;
    for (features, wanted, 0..) |feature, *want, index| {
        want.* = .{ .tag = feature.tag, .mask = 0, .value = feature.value };
        if (feature.value == 0) continue;
        if (feature.first == 0 and feature.last == 0xFFFF_FFFF and !tagTwice(features, index)) {
            want.mask = _plan.whole_run;
            continue;
        }
        // One bit serves every entry of a tag and a value: they hold
        // for different parts, and a glyph has the bit or has it not.
        for (wanted[0..index]) |earlier| {
            if (earlier.tag != feature.tag or earlier.value != feature.value) continue;
            if (earlier.mask == 0 or earlier.mask == _plan.whole_run) continue;
            want.mask = earlier.mask;
            break;
        }
        if (want.mask != 0) continue;
        if (used >= own_bits) return false;
        used += 1;
        want.mask = @as(u32, 1) << @intCast(used);
    }
    return true;
}

/// The bits of a glyph of the cluster `cluster`.
fn maskOf(features: []const Feature, wanted: []const _plan.Wanted, cluster: u32) u32 {
    var mask: u32 = _plan.whole_run;
    for (features, wanted, 0..) |feature, want, index| {
        if (want.mask == _plan.whole_run) continue;
        if (cluster < feature.first or cluster > feature.last) continue;
        for (wanted[0..index]) |earlier| {
            if (earlier.tag == feature.tag) mask &= ~earlier.mask;
        }
        mask |= want.mask;
    }
    return mask;
}

/// Applies the lookups `table` has for the features `wanted` to the
/// buffer - with `required`, those the language requires before them.
fn stage(call: *const Call, table: Table, kind: _match.Kind, wanted: []const _plan.Wanted, required: bool) i32 {
    const order = call.order;
    const buffer = call.buffer;
    const layout = _plan.Layout.init(table, order.script, order.other_script, order.language, order.font.coords);
    var none: [0]_plan.Entry = .{};
    const count = layout.collect(wanted, required, &none);
    if (count == 0) return truetypeshaping.TTS_OK;
    const block = order.memory.alloc(@as(usize, count) * @sizeOf(_plan.Entry)) orelse return truetypeshaping.TTSERR_NOMEM;
    defer order.memory.free(block);
    const all: [*]_plan.Entry = @ptrCast(@alignCast(block));
    const entries = all[0..count];
    _ = layout.collect(wanted, required, entries);
    const kept = _plan.arrange(entries);
    var apply: _match.Apply = .{
        .buffer = buffer,
        .gdef = call.gdef,
        .kind = kind,
        .lookups = layout.lookups,
        .backward = order.backward,
        .down = order.down,
        .places = call.places,
        .place = .{
            .varied = order.font.coords.len != 0,
            .store = call.gdef.store,
            .context = order.font.context,
            .deltaFn = order.font.deltaFn,
        },
        .work = workFor(buffer.len),
    };
    for (entries[0..kept]) |entry| {
        apply.forms = entry.forms;
        apply.per_syllable = entry.per_syllable and kind == .substitute;
        apply.by_hand = entry.by_hand;
        _lookup.run(&apply, entry.lookup, entry.mask, entry.value);
        if (buffer.failed) return truetypeshaping.TTSERR_NOMEM;
        if (apply.work == 0) break;
    }
    return truetypeshaping.TTS_OK;
}

/// Moves the entries of `rvrn` to the front of `wanted`, the others
/// keeping their order. Answers how many there are.
fn variationsFirst(wanted: []_plan.Wanted) usize {
    var early: usize = 0;
    for (wanted, 0..) |want, index| {
        if (want.tag != variations_tag) continue;
        var place = index;
        while (place > early) : (place -= 1) wanted[place] = wanted[place - 1];
        wanted[early] = want;
        early += 1;
    }
    return early;
}

/// The font's `kern` table applied to a text, where `GPOS` has no `kern`
/// feature for the language: the pairs are taken as they are drawn, and
/// the left glyph of a pair takes the value on its advance.
fn kernByTable(order: *const Order, wanted: []const _plan.Wanted, buffer: *Buffer) void {
    const kerningFn = order.font.kerningFn orelse return;
    var mask: u32 = 0;
    for (wanted) |want| {
        if (want.tag == kerning_tag and want.value != 0) mask |= want.mask;
    }
    if (mask == 0) return;
    const layout = _plan.Layout.init(order.font.gpos, order.script, order.other_script, order.language, order.font.coords);
    if (layout.has(kerning_tag)) return;
    const items = buffer.slice();
    // `drawn` counts the glyphs from the left; the buffer is in the order
    // read.
    var drawn: usize = 0;
    while (drawn < items.len) {
        const left = &items[if (order.backward) items.len - 1 - drawn else drawn];
        drawn += 1;
        if (left.mask & mask == 0) continue;
        var other = drawn;
        while (other < items.len) : (other += 1) {
            const right = &items[if (order.backward) items.len - 1 - other else other];
            if (right.class == _buffer.CLASS_MARK) continue;
            if (right.mask & mask == 0) break;
            left.advance +|= kerningFn(order.font.context, left.glyph, right.glyph);
            drawn = other;
            break;
        }
    }
}

/// The substitutions of a run a script's model shapes: the goes through
/// A vowel letter and the vowel signs that would make it look like
/// another letter of the script: Unicode has that letter as a character
/// of its own, and the two written apart are kept apart.
const VowelPair = struct { letter: u32, signs: []const u32 };
const vowel_pairs = [_]VowelPair{
    .{ .letter = 0x0905, .signs = &.{ 0x093A, 0x093B, 0x093E, 0x0945, 0x0946, 0x0949, 0x094A, 0x094B, 0x094C, 0x094F, 0x0956, 0x0957 } },
    .{ .letter = 0x0906, .signs = &.{ 0x093A, 0x0945, 0x0946, 0x0947, 0x0948 } },
    .{ .letter = 0x0909, .signs = &.{0x0941} },
    .{ .letter = 0x090F, .signs = &.{ 0x0945, 0x0946, 0x0947 } },
};

/// Puts the glyph `circle` between a vowel letter and a sign behind it
/// that would make it look like another letter (`vowel_pairs`), and
/// between a ra with its halant and the letter i (U+0907), which would
/// look like the long one: the sign then stands on the circle, of the
/// sign's cluster. The glyphs are still the characters' own. False
/// without the memory to grow.
fn partVowels(buffer: *Buffer, font: *const Font, circle: u32) bool {
    const glyphFn = font.glyphFn orelse return true;
    if (circle == 0) return true;
    const kind = _syllable.kindOf(_syllable.dotted_circle);
    var at: u32 = 0;
    while (at + 1 < buffer.len) : (at += 1) {
        const items = buffer.slice();
        var behind: u32 = 0;
        if (items[at].category == _syllable.CATEGORY_VOWEL) {
            for (vowel_pairs) |pair| {
                if (items[at].glyph != glyphFn(font.context, pair.letter)) continue;
                for (pair.signs) |sign| {
                    if (items[at + 1].glyph == glyphFn(font.context, sign)) behind = at + 1;
                }
            }
        } else if (items[at].category == _syllable.CATEGORY_RA and at + 2 < buffer.len and
            items[at + 1].category == _syllable.CATEGORY_HALANT and
            items[at + 2].glyph == glyphFn(font.context, 0x0907))
        {
            behind = at + 2;
        }
        if (behind == 0) continue;
        if (!buffer.replace(behind, 1, 2)) {
            if (buffer.failed) return false;
            break;
        }
        const stand = &buffer.slice()[behind];
        stand.* = .{
            .glyph = circle,
            .cluster = stand.cluster,
            .mask = stand.mask,
            .category = kind.category,
            .position = kind.position,
        };
        at = behind;
    }
    return true;
}

/// `GSUB` in the model's order, with its work on the syllables between
/// them. `wanted` comes back in the order of the goes.
fn substituteByModel(call: *const Call, wanted: []_plan.Wanted) i32 {
    const order = call.order;
    const font = &order.font;
    const buffer = call.buffer;
    const layout = _plan.Layout.init(font.gsub, order.script, order.other_script, order.language, font.coords);
    const virama = if (font.glyphFn) |glyphFn| glyphFn(font.context, _indic.halant) else 0;
    const model = _indic.Model.init(&layout, order.features, wanted, virama);
    _indic.inGoes(wanted);
    var first: usize = 0;
    var go: u8 = 0;
    while (go < _indic.go_count) : (go += 1) {
        switch (go) {
            _indic.GO_LANGUAGE => {
                const circle = if (font.glyphFn) |glyphFn| glyphFn(font.context, _syllable.dotted_circle) else 0;
                const before = buffer.len;
                if (!partVowels(buffer, font, circle)) return truetypeshaping.TTSERR_NOMEM;
                _syllable.number(buffer.slice());
                if (!_syllable.mend(buffer, circle)) return truetypeshaping.TTSERR_NOMEM;
                // A circle put in is a glyph of its own kind, not the
                // sign's it was copied from.
                if (buffer.len != before) {
                    const gdef = Gdef.init(font.gdef);
                    for (buffer.slice()) |*item| {
                        if (item.glyph == circle and item.category == _syllable.CATEGORY_DOTTED_CIRCLE) gdef.classify(item, _buffer.CLASS_BASE);
                    }
                }
            },
            _indic.GO_FORMS => if (!model.arrange(buffer)) return truetypeshaping.TTSERR_NOMEM,
            _indic.GO_REST => model.finish(buffer, order.after_letter),
            else => {},
        }
        var last = first;
        while (last < wanted.len and wanted[last].go == go) last += 1;
        if (last > first or go == 0) {
            const result = stage(call, font.gsub, .substitute, wanted[first..last], go == 0);
            if (result != truetypeshaping.TTS_OK) return result;
        }
        first = last;
    }
    return truetypeshaping.TTS_OK;
}

/// Applies `GSUB` to a text whose letters join, in the joining model's
/// goes: the lookups of one go all before those of the next.
fn substituteInGoes(call: *const Call, wanted: []_plan.Wanted) i32 {
    _joining.inGoes(wanted);
    var first: usize = 0;
    var go: u8 = 0;
    while (go < _joining.go_count) : (go += 1) {
        var last = first;
        while (last < wanted.len and wanted[last].go == go) last += 1;
        if (last > first or go == 0) {
            if (go == _joining.GO_STRETCH) _joining.beforeStretch(call.buffer);
            const result = stage(call, call.order.font.gsub, .substitute, wanted[first..last], go == 0);
            if (result != truetypeshaping.TTS_OK) return result;
            if (go == _joining.GO_STRETCH) _joining.afterStretch(call.buffer);
        }
        if (go == _joining.GO_REQUIRED and _forms.needed(call.order)) {
            const result = _forms.substitute(call.order, call.gdef, call.buffer, call.places, wanted);
            if (result != truetypeshaping.TTS_OK) return result;
        }
        first = last;
    }
    return truetypeshaping.TTS_OK;
}

/// In a column: where neither `GSUB` nor `GPOS` lists `vert` for the
/// script and the language, each of the two takes its first `vert`,
/// under whatever script it stands (HarfBuzz's global search).
fn searchAnywhere(order: *const Order, wanted: []_plan.Wanted) void {
    const font = &order.font;
    for ([_]Table{ font.gsub, font.gpos }) |table| {
        const layout = _plan.Layout.init(table, order.script, order.other_script, order.language, font.coords);
        if (layout.has(column_tag)) return;
    }
    for (wanted) |*want| {
        if (want.tag == column_tag) want.anywhere = true;
    }
}

/// Shapes the glyphs in `buffer` - each with its number and its cluster,
/// in the order they are read - as `order` says. Answers `TTS_OK` with
/// the buffer holding the shaped run in the order it is drawn, or one of
/// the `TTSERR_` numbers.
pub fn shape(order: *const Order, buffer: *Buffer) i32 {
    const memory = order.memory;
    const font = &order.font;
    const features = order.features;
    // A column is measured by the font's vertical metrics, or not set.
    if (order.down and font.columnFn == null) return truetypeshaping.TTSERR_DIRECTION;
    const places_size = _match.nesting_limit * _match.context_limit * @sizeOf(u32);
    const block = memory.alloc(places_size + features.len * @sizeOf(_plan.Wanted)) orelse return truetypeshaping.TTSERR_NOMEM;
    defer memory.free(block);
    const places: [*]u32 = @ptrCast(@alignCast(block));
    const wanted_block: [*]_plan.Wanted = @ptrCast(@alignCast(block + places_size));
    const wanted = wanted_block[0..features.len];
    if (!assignBits(features, wanted)) return truetypeshaping.TTSERR_FEATURES;
    if (order.model) _indic.plan(wanted, order.own);
    if (order.joining) _joining.plan(wanted, order.own, order.script);
    if (order.down) searchAnywhere(order, wanted);

    const gdef = Gdef.init(font.gdef);
    for (buffer.slice()) |*item| {
        item.mask = maskOf(features, wanted, item.cluster);
        gdef.classify(item, item.class);
    }
    const call: Call = .{ .order = order, .gdef = &gdef, .buffer = buffer, .places = places };
    // The masks are set: the entries need not stand beside their
    // features any longer.
    var result: i32 = truetypeshaping.TTS_OK;
    if (order.model) {
        result = substituteByModel(&call, wanted);
        if (result != truetypeshaping.TTS_OK) return result;
        buffer.removeIgnorables(order.backward);
    } else if (order.joining) {
        result = substituteInGoes(&call, wanted);
        if (result != truetypeshaping.TTS_OK) return result;
        buffer.removeIgnorables(order.backward);
    } else {
        const early = if (order.text) variationsFirst(wanted) else wanted.len;
        result = stage(&call, font.gsub, .substitute, wanted[0..early], true);
        if (result != truetypeshaping.TTS_OK) return result;
        if (order.text) {
            result = stage(&call, font.gsub, .substitute, wanted[early..], false);
            if (result != truetypeshaping.TTS_OK) return result;
            buffer.removeIgnorables(order.backward);
        }
    }
    for (buffer.slice()) |*item| {
        if (order.down) {
            // From the column's point to the glyph's own origin.
            const column = font.columnFn.?(font.context, item.glyph);
            item.advance = column.advance;
            item.x_offset -|= column.origin_x;
            item.y_offset -|= column.origin_y;
        } else {
            item.advance = font.advanceFn(font.context, item.glyph);
        }
        if (item.space != 0 and item.flags & _buffer.ITEM_LIGATED == 0) {
            item.advance = _normal.spaceAdvance(font, item.space, item.advance, order.down);
        }
    }
    result = stage(&call, font.gpos, .position, wanted, true);
    if (result != truetypeshaping.TTS_OK) return result;
    if (order.text) {
        if (!order.down) kernByTable(order, wanted, buffer);
        // A model's marks keep the advances the font gives them.
        if (!order.model) {
            if (!order.backward and font.gpos.empty()) {
                setMarks(order, buffer);
            } else for (buffer.slice()) |*item| {
                if (item.class == _buffer.CLASS_MARK) item.advance = 0;
            }
        }
    }
    _gpos.finish(buffer, order.backward, order.down);
    if (order.joining and !order.down) {
        _joining.stretch(font, buffer, order.backward);
        if (buffer.failed) return truetypeshaping.TTSERR_NOMEM;
    }
    if (order.backward and !order.unturned) buffer.reverse();
    return truetypeshaping.TTS_OK;
}
