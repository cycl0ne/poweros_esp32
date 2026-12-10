// SPDX-License-Identifier: MPL-2.0
//! What a style is once intuition has read it, and how a property is found.
//!
//! A style is given as a tag list (`sdk/libs/intuition/style.zig`) and read
//! once, by `keep`, into a block of entries: one for each part and state the
//! list names, holding the properties the list gave it. Within one list the
//! first value met for a part, a state and a property is the one kept,
//! `TAG_MORE` included. Drawing never walks a tag list again.
//!
//! **Finding a property** (`look`) asks up to four kept styles - a gadget's
//! own, its screen's, the system's (`SetStyle` with no screen), the
//! system's default - in this order:
//!
//! 1. the most particular state first: the exact combination of states,
//!    then each single state by `style.state_order`, then normal;
//! 2. for each state, the gadget's, then the screen's, then the system's,
//!    then the default;
//! 3. within each, the exact part, then the part it falls back to.
//!
//! A style given `STYLE_Alone` cuts the order short: after it comes the
//! default and nothing else - a gadget's own skips its screen's and the
//! system's, a screen's skips the system's.
//!
//! **A screen's style and the system's can be replaced while others draw**
//! (`SetStyle`), on either core. So `look` reads them under the look's
//! lock (`look_lock`), from the DrawInfo rather than from a pointer its
//! caller took earlier, and copies out all it found - a fill style too -
//! before it lets go; the old style is freed after the new one is put in
//! place under the same lock.
//!
//! Every property is found on its own, so a list that gives a pressed
//! button a colour and nothing else leaves its border to whatever the
//! normal state, or the default, says. What no style says at all is the
//! fixed value of `Look`'s fields.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const style = sdk.intuition.style;
const sc = sdk.intuition.screens;
const ic = sdk.intuition.imageclass;
const TagItem = utility.TagItem;
const Pen = graphics.Pen;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;

/// The properties an entry may hold, each a bit in `Entry.set`.
pub const Prop = enum(u5) {
    background,
    border,
    border_colour,
    shine,
    shadow,
    border_x,
    border_y,
    joins,
    gap,
    radius,
    text,
    padding_x,
    padding_y,
    opacity,
    transition,
};
const prop_count = @typeInfo(Prop).@"enum".fields.len;
const all_props: u32 = (1 << prop_count) - 1;

/// One part in one state, and what a list said about it.
const Entry = extern struct {
    part: u32,
    states: u32,
    /// A bit per `Prop` the list gave a value for.
    set: u32 = 0,
    /// A bit per `Prop` whose value is 0xAARRGGBB rather than a pen index.
    rgb: u32 = 0,
    /// A bit per `Prop` whose value is a fill style: an index into the
    /// kept style's copies of them.
    fill: u32 = 0,
    values: [prop_count]u32 = @splat(0),
};

/// A kept style: its entries and its copies of the fill styles they name,
/// in the one block `keep` allocated. What `sdk.intuition.Style` stands
/// for.
const Kept = extern struct {
    count: u32,
    /// Where the fill styles start, from the start of the block.
    fills_at: u32,
    /// Whether it stands on the default alone (`STYLE_Alone`).
    alone: u32,
    entries: [0]Entry,

    fn all(kept: *const Kept) []const Entry {
        const first: [*]const Entry = @ptrCast(&kept.entries);
        return first[0..kept.count];
    }

    fn fillAt(kept: *const Kept, index: u32) *const graphics.FillStyle {
        const base: [*]const u8 = @ptrCast(kept);
        const first: [*]const graphics.FillStyle = @ptrCast(@alignCast(base + kept.fills_at));
        return &first[index];
    }
};

/// How a property's value is given.
const Given = enum { number, rgb, fill };

/// Which properties a tag sets, and how its value is given. Null for a tag
/// that is not a property.
fn propsOf(tag: utility.Tag) ?struct { props: u32, given: Given } {
    const bit = struct {
        fn of(p: Prop) u32 {
            return @as(u32, 1) << @intFromEnum(p);
        }
    }.of;
    return switch (tag) {
        style.STYLE_Background => .{ .props = bit(.background), .given = .number },
        style.STYLE_BackgroundRGB => .{ .props = bit(.background), .given = .rgb },
        style.STYLE_BackgroundFill => .{ .props = bit(.background), .given = .fill },
        style.STYLE_Border => .{ .props = bit(.border), .given = .number },
        style.STYLE_BorderPen => .{ .props = bit(.border_colour), .given = .number },
        style.STYLE_BorderRGB => .{ .props = bit(.border_colour), .given = .rgb },
        style.STYLE_ShinePen => .{ .props = bit(.shine), .given = .number },
        style.STYLE_ShineRGB => .{ .props = bit(.shine), .given = .rgb },
        style.STYLE_ShadowPen => .{ .props = bit(.shadow), .given = .number },
        style.STYLE_ShadowRGB => .{ .props = bit(.shadow), .given = .rgb },
        style.STYLE_BorderWidth => .{ .props = bit(.border_x) | bit(.border_y), .given = .number },
        style.STYLE_BorderX => .{ .props = bit(.border_x), .given = .number },
        style.STYLE_BorderY => .{ .props = bit(.border_y), .given = .number },
        style.STYLE_Joins => .{ .props = bit(.joins), .given = .number },
        style.STYLE_BorderGap => .{ .props = bit(.gap), .given = .number },
        style.STYLE_Radius => .{ .props = bit(.radius), .given = .number },
        style.STYLE_TextPen => .{ .props = bit(.text), .given = .number },
        style.STYLE_TextRGB => .{ .props = bit(.text), .given = .rgb },
        style.STYLE_Padding => .{ .props = bit(.padding_x) | bit(.padding_y), .given = .number },
        style.STYLE_PaddingX => .{ .props = bit(.padding_x), .given = .number },
        style.STYLE_PaddingY => .{ .props = bit(.padding_y), .given = .number },
        style.STYLE_Opacity => .{ .props = bit(.opacity), .given = .number },
        style.STYLE_Transition => .{ .props = bit(.transition), .given = .number },
        else => null,
    };
}

/// Read a style's tag list into a block of its own. Null for no list, a
/// list with no properties in it, or no memory.
///
/// INPUTS:
/// - `ib` - the library: utility.library to walk the list, exec for the
///   memory.
/// - `tags` - the list.
pub fn keep(ib: *IntuitionBase, tags: ?[*]const TagItem) ?*style.Style {
    const ub = ib.utility_base;
    // As many entries as the list could need: one wherever a property comes
    // first after a marker, or first of all - a marker followed straight by
    // another starts nothing. A part and state named twice is counted
    // twice, which costs an entry and is rare. And as many fill styles as
    // the list names, copied into the same block.
    var bound: u32 = 0;
    var fill_bound: u32 = 0;
    var starts = true;
    var alone = false;
    var walk: ?[*]const TagItem = tags;
    while (ub.NextTagItem(&walk)) |item| {
        if (item.tag == style.STYLE_Alone) {
            alone = alone or item.data != 0;
        } else if (item.tag == style.STYLE_Part or item.tag == style.STYLE_State) {
            starts = true;
        } else if (propsOf(item.tag) != null) {
            if (starts) bound += 1;
            starts = false;
        }
        if (item.tag == style.STYLE_BackgroundFill and item.data != 0) fill_bound += 1;
    }
    // A style alone with no property is still one: the default by itself.
    if (bound == 0 and !alone) return null;

    const align_fill = @alignOf(graphics.FillStyle);
    const fills_at = (@sizeOf(Kept) + bound * @sizeOf(Entry) + align_fill - 1) / align_fill * align_fill;
    const bytes = fills_at + fill_bound * @sizeOf(graphics.FillStyle);
    const memory = ib.sys_base.AllocVec(bytes, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    const kept: *Kept = @ptrCast(@alignCast(memory));
    kept.fills_at = @intCast(fills_at);
    kept.alone = @intFromBool(alone);
    const room: [*]Entry = @ptrCast(&kept.entries);
    const fill_room: [*]graphics.FillStyle = @ptrCast(@alignCast(@as([*]u8, @ptrCast(memory)) + fills_at));
    var fill_count: u32 = 0;

    var part: u32 = style.PART_MAIN;
    var states: u32 = style.STATE_NORMAL;
    var current: ?*Entry = null;
    walk = tags;
    while (ub.NextTagItem(&walk)) |item| {
        switch (item.tag) {
            style.STYLE_Part => {
                part = @truncate(item.data);
                states = style.STATE_NORMAL;
                current = null;
            },
            style.STYLE_State => {
                states = @truncate(item.data);
                current = null;
            },
            else => {
                const what = propsOf(item.tag) orelse continue;
                // A fill style that is not there is no value at all.
                if (what.given == .fill and item.data == 0) continue;
                const entry = current orelse found: {
                    // The same part and state named a second time - further
                    // down, or through TAG_MORE - adds to the entry already
                    // there rather than starting another.
                    for (room[0..kept.count]) |*e| {
                        if (e.part == part and e.states == states) break :found e;
                    }
                    room[kept.count] = .{ .part = part, .states = states };
                    kept.count += 1;
                    break :found &room[kept.count - 1];
                };
                current = entry;
                // First one wins: a property already given is left alone.
                const fresh = what.props & ~entry.set;
                if (fresh == 0) continue;
                var value: u32 = @truncate(item.data);
                if (what.given == .fill) {
                    fill_room[fill_count] = @as(*const graphics.FillStyle, @ptrFromInt(item.data)).*;
                    value = fill_count;
                    fill_count += 1;
                }
                var bits = fresh;
                while (bits != 0) : (bits &= bits - 1) entry.values[@ctz(bits)] = value;
                entry.set |= fresh;
                if (what.given == .rgb) entry.rgb |= fresh;
                if (what.given == .fill) entry.fill |= fresh;
            },
        }
    }
    if (kept.count == 0 and !alone) {
        ib.sys_base.FreeVec(memory);
        return null;
    }
    return @ptrCast(kept);
}

/// Whether a list names any property at all, or stands alone: a list
/// that does neither is no style, and `keep` answers null for it as it
/// does for no memory.
pub fn names(ib: *IntuitionBase, tags: ?[*]const TagItem) bool {
    var walk: ?[*]const TagItem = tags;
    while (ib.utility_base.NextTagItem(&walk)) |item| {
        if (propsOf(item.tag) != null) return true;
        if (item.tag == style.STYLE_Alone and item.data != 0) return true;
    }
    return false;
}

fn isAlone(maybe: ?*const style.Style) bool {
    const kept: *const Kept = @ptrCast(@alignCast(maybe orelse return false));
    return kept.alone != 0;
}

/// The styles asked, in order: a gadget's own, its screen's, the system's,
/// the default - cut short after one that stands alone.
fn chain(ib: *const IntuitionBase, own: ?*const style.Style, screen: ?*const style.Style) [4]?*const style.Style {
    if (isAlone(own)) return .{ own, null, null, ib.default_style };
    if (isAlone(screen)) return .{ own, screen, null, ib.default_style };
    return .{ own, screen, ib.system_style, ib.default_style };
}

/// Give back what `keep` made. Null is allowed.
pub fn drop(ib: *IntuitionBase, kept: ?*style.Style) void {
    if (kept) |k| ib.sys_base.FreeVec(k);
}

/// A part in a state, every property found. What no style says is the
/// value given here.
pub const Look = struct {
    values: [prop_count]u32 = blk: {
        var v: [prop_count]u32 = @splat(0);
        v[@intFromEnum(Prop.opacity)] = 255;
        break :blk v;
    },
    rgb: u32 = 0,
    /// The background, when it was given as a fill style: a copy, and the
    /// style's own, which stays valid only while that style is in place.
    has_fill: bool = false,
    fill: graphics.FillStyle = undefined,
    fill_source: ?*const graphics.FillStyle = null,

    /// The background's fill style, or null when it is a colour.
    pub fn backgroundFill(l: *const Look) ?*const graphics.FillStyle {
        return if (l.has_fill) &l.fill else null;
    }

    pub fn get(l: *const Look, p: Prop) u32 {
        return l.values[@intFromEnum(p)];
    }

    /// A colour property as a pen: its own colour, the screen pen it
    /// names, or the screen pens it blends (`style.blend`). A pen index
    /// the screen does not have is its first pen.
    pub fn colour(l: *const Look, p: Prop, pens: [*]const Pen, num_pens: u32) Pen {
        const value = l.get(p);
        if (l.rgb & @as(u32, 1) << @intFromEnum(p) != 0) return value;
        if (style.isBlend(value)) return style.blendColour(value, pens, num_pens);
        return pens[if (value < num_pens) value else 0];
    }
};

/// The entry for a part in a state exactly, in one kept style.
fn entryOf(kept: *const Kept, part: u32, states: u32) ?*const Entry {
    for (kept.all()) |*e| {
        if (e.part == part and e.states == states) return e;
    }
    return null;
}

/// Every property of a part in a state, found by the rule at the top of
/// this file.
///
/// INPUTS:
/// - `ib` - the library, for the system's style and the default.
/// - `own` - a gadget's own style, or null.
/// - `draw_info` - its screen's, for the screen's style; or null.
/// - `part` - the part.
/// - `states` - the states it is in.
pub fn look(ib: *const IntuitionBase, own: ?*const style.Style, draw_info: ?*const sc.DrawInfo, part: u32, states: u32) Look {
    const lock = @constCast(&ib.look_lock);
    ib.sys_base.AcquireLock(lock);
    defer ib.sys_base.ReleaseLock(lock);
    const screen: ?*const style.Style = if (draw_info) |dri| dri.style else null;
    var result = lookIn(chain(ib, own, screen), part, states);
    if (result.fill_source) |source| {
        result.fill = source.*;
        result.has_fill = true;
    }
    if (draw_info) |dri| {
        if (dri.flags & sc.DRIF_INACTIVE != 0 and showsChoice(part, states)) greyLook(&result, dri);
    }
    return result;
}

/// Whether a part in these states shows a choice or a value - what a
/// window that is not the active one draws in grey: an indicator, a knob, a
/// selection, and any part pressed or checked.
fn showsChoice(part: u32, states: u32) bool {
    return switch (part & style.PART_BASE_MASK) {
        style.PART_INDICATOR, style.PART_KNOB, style.PART_SELECTION => true,
        else => states & (style.STATE_PRESSED | style.STATE_CHECKED) != 0,
    };
}

/// A look's colours made their greys, for a window that is not the active
/// one: every colour property, and every stop of a fill. A colour that is
/// the screen's background stays as it is - a checked box that keeps the
/// ground keeps the ground the window is on, whatever its colour.
fn greyLook(l: *Look, dri: *const sc.DrawInfo) void {
    const pens = dri.pens;
    const ground = pens[sc.BACKGROUNDPEN];
    for (colour_props) |p| {
        const colour = l.colour(p, pens, dri.num_pens);
        if (colour == ground) continue;
        l.values[@intFromEnum(p)] = greyOf(colour);
        l.rgb |= @as(u32, 1) << @intFromEnum(p);
    }
    if (l.has_fill) {
        for (&l.fill.stops) |*stop| stop.pen = greyOf(stop.pen);
    }
}

/// A colour's grey: its lightness in all three channels - red, green and
/// blue weighed as the eye weighs them, 299, 587 and 114 parts of 1000 -
/// its alpha kept. Text on a colour reads as well on its grey.
pub fn greyOf(colour: Pen) Pen {
    const red: u32 = (colour >> 16) & 0xFF;
    const green: u32 = (colour >> 8) & 0xFF;
    const blue: u32 = colour & 0xFF;
    const light = (299 * red + 587 * green + 114 * blue + 500) / 1000;
    return (colour & 0xFF00_0000) | light << 16 | light << 8 | light;
}

/// `look`'s search through the styles in the order they are asked.
fn lookIn(layers: [4]?*const style.Style, part: u32, states: u32) Look {
    var result = Look{};
    var have: u32 = 0;

    // The states to ask, most particular first.
    var asks: [style.state_order.len + 2]u32 = undefined;
    var ask_count: usize = 0;
    if (@popCount(states) > 1) {
        asks[ask_count] = states;
        ask_count += 1;
    }
    for (style.state_order) |single| {
        if (states & single != 0) {
            asks[ask_count] = single;
            ask_count += 1;
        }
    }
    asks[ask_count] = style.STATE_NORMAL;
    ask_count += 1;

    const base = part & style.PART_BASE_MASK;
    const parts = [_]u32{ part, base };
    const part_count: usize = if (base != part) 2 else 1;

    for (asks[0..ask_count]) |st| {
        for (layers) |maybe| {
            const kept: *const Kept = @ptrCast(@alignCast(maybe orelse continue));
            for (parts[0..part_count]) |p| {
                const e = entryOf(kept, p, st) orelse continue;
                const take = e.set & ~have;
                var bits = take;
                while (bits != 0) : (bits &= bits - 1) result.values[@ctz(bits)] = e.values[@ctz(bits)];
                result.rgb = (result.rgb & ~take) | (e.rgb & take);
                const background: u32 = @as(u32, 1) << @intFromEnum(Prop.background);
                if (take & background != 0) {
                    result.fill_source = if (e.fill & background != 0) kept.fillAt(e.values[@intFromEnum(Prop.background)]) else null;
                }
                have |= take;
                if (have == all_props) return result;
            }
        }
    }
    return result;
}

/// Whether any of the styles names `state` for any part: whether a gadget
/// can look different in it at all. Under the system's default alone no
/// gadget is drawn again for being hovered, since nothing would change.
/// The default itself is not asked: it names hovering for the tool part
/// alone (`ic.PART_TOOL`), whose gadgets say so themselves
/// (`GFLG_HOVERLOOK`).
pub fn mentions(ib: *const IntuitionBase, own: ?*const style.Style, draw_info: ?*const sc.DrawInfo, state: u32) bool {
    const lock = @constCast(&ib.look_lock);
    ib.sys_base.AcquireLock(lock);
    defer ib.sys_base.ReleaseLock(lock);
    const screen: ?*const style.Style = if (draw_info) |dri| dri.style else null;
    const layers = chain(ib, own, screen);
    for (layers[0 .. layers.len - 1]) |maybe| {
        const kept: *const Kept = @ptrCast(@alignCast(maybe orelse continue));
        for (kept.all()) |e| if (e.states & state != 0) return true;
    }
    return false;
}

/// The colour properties: mixed channel by channel.
const colour_props = [_]Prop{ .background, .border_colour, .shine, .shadow, .text };
/// The number properties: mixed and rounded.
const number_props = [_]Prop{ .border_x, .border_y, .gap, .radius, .padding_x, .padding_y, .opacity };

/// One colour channel by channel, `amount` of 255 of the way.
fn mixColour(from: Pen, to: Pen, amount: u32) Pen {
    var mixed: Pen = 0;
    var shift: u5 = 0;
    while (true) : (shift += 8) {
        const a: i32 = @intCast((from >> shift) & 0xFF);
        const b: i32 = @intCast((to >> shift) & 0xFF);
        const channel = a + @divFloor((b - a) * @as(i32, @intCast(amount)) + 127, 255);
        mixed |= @as(Pen, @intCast(channel)) << shift;
        if (shift == 24) break;
    }
    return mixed;
}

/// A fill style as `look` found it, or one plain colour as a fill.
fn fillOf(l: *const Look, pens: [*]const Pen, num_pens: u32) graphics.FillStyle {
    if (l.backgroundFill()) |fill| return fill.*;
    const colour = l.colour(.background, pens, num_pens);
    return .{ .stops = .{ .{ .at = 0, .pen = colour }, .{ .at = graphics.FILL_ONE, .pen = colour }, .{}, .{} } };
}

/// The look `amount` of 255 of the way from `from` to `to`: every colour
/// mixed channel by channel (and so as a colour, the pens looked up),
/// every number mixed and rounded, a fill style stop by stop, the kind of
/// border and joins the nearer state's.
pub fn mixLooks(from: *const Look, to: *const Look, amount: u32, pens: [*]const Pen, num_pens: u32) Look {
    var result = if (amount >= 128) to.* else from.*;
    for (colour_props) |p| {
        result.values[@intFromEnum(p)] = mixColour(from.colour(p, pens, num_pens), to.colour(p, pens, num_pens), amount);
        result.rgb |= @as(u32, 1) << @intFromEnum(p);
    }
    for (number_props) |p| {
        const a: i32 = @intCast(from.get(p));
        const b: i32 = @intCast(to.get(p));
        result.values[@intFromEnum(p)] = @intCast(a + @divFloor((b - a) * @as(i32, @intCast(amount)) + 127, 255));
    }
    if (from.has_fill or to.has_fill) {
        const a = fillOf(from, pens, num_pens);
        const b = fillOf(to, pens, num_pens);
        var mixed = if (amount >= 128) b else a;
        for (&mixed.stops, a.stops, b.stops) |*stop, sa, sb| {
            stop.pen = mixColour(sa.pen, sb.pen, amount);
            stop.at = @intCast(@as(i64, sa.at) + @divFloor((@as(i64, sb.at) - sa.at) * amount + 127, 255));
        }
        result.fill = mixed;
        result.has_fill = true;
        result.fill_source = null;
    }
    return result;
}

/// What `DrawPart` and `GetStyleAttr` draw by for `state`: its look, or
/// for a mixed state (`style.STATE_MIXED`) the two states' looks mixed.
pub fn lookFor(ib: *const IntuitionBase, own: ?*const style.Style, draw_info: ?*const sc.DrawInfo, part: u32, state: u32, pens: [*]const Pen, num_pens: u32) Look {
    if (state & style.STATE_MIXED == 0) return look(ib, own, draw_info, part, state);
    const from = look(ib, own, draw_info, part, style.mixFrom(state));
    const to = look(ib, own, draw_info, part, style.mixTo(state));
    return mixLooks(&from, &to, style.mixAmount(state), pens, num_pens);
}

/// The state bits an image state stands for. `IDS_SELECTED` is pressed:
/// an image is told it is selected, not why.
pub fn statesOfImage(ids: u32) u32 {
    return ic.statesOfImage(ids);
}

// --- the system's default ---------------------------------------------------

/// The system's default style, read from `default_tags` by the compiler by
/// the same rules `keep` reads a list by: it is in the ROM's constant data
/// and takes no memory, however many parts it comes to describe.
pub fn defaultStyle() *const style.Style {
    return @ptrCast(&default_kept);
}

const default_kept = blk: {
    @setEvalBranchQuota(200_000);
    var entries: [default_tags.len]Entry = undefined;
    var count: usize = 0;
    var part: u32 = style.PART_MAIN;
    var states: u32 = style.STATE_NORMAL;
    var current: ?usize = null;
    for (default_tags) |item| {
        if (item.tag == utility.TAG_DONE) break;
        switch (item.tag) {
            style.STYLE_Part => {
                part = item.data;
                states = style.STATE_NORMAL;
                current = null;
            },
            style.STYLE_State => {
                states = item.data;
                current = null;
            },
            else => {
                const what = propsOf(item.tag) orelse continue;
                if (what.given == .fill) @compileError("the default style names no fill style");
                const index = current orelse found: {
                    for (entries[0..count], 0..) |e, i| {
                        if (e.part == part and e.states == states) break :found i;
                    }
                    entries[count] = .{ .part = part, .states = states };
                    count += 1;
                    break :found count - 1;
                };
                current = index;
                const fresh = what.props & ~entries[index].set;
                var bits = fresh;
                while (bits != 0) : (bits &= bits - 1) entries[index].values[@ctz(bits)] = item.data;
                entries[index].set |= fresh;
                if (what.given == .rgb) entries[index].rgb |= fresh;
            },
        }
    }
    // The same shape as a kept block: its count, then its entries.
    const Block = extern struct { count: u32, fills_at: u32, alone: u32, entries: [count]Entry };
    break :blk Block{ .count = count, .fills_at = 0, .alone = 0, .entries = entries[0..count].* };
};

/// A tool's grounds and edges, blended from the screen's pens: on the
/// built-in grey, #CBCDD0 under the pointer, #A4ACB9 pressed, #B9C1CE on,
/// edges #6A6A6A and #33445E.
const tool_hovered = style.blend(&.{ .{ .pen = sc.BACKGROUNDPEN, .weight = 8 }, .{ .pen = sc.SHINEPEN, .weight = 7 }, .{ .pen = sc.FILLPEN } });
const tool_pressed = style.blend(&.{ .{ .pen = sc.BACKGROUNDPEN, .weight = 10 }, .{ .pen = sc.SHINEPEN, .weight = 2 }, .{ .pen = sc.FILLPEN, .weight = 4 } });
const tool_checked = style.blend(&.{ .{ .pen = sc.BACKGROUNDPEN, .weight = 6 }, .{ .pen = sc.SHINEPEN, .weight = 6 }, .{ .pen = sc.FILLPEN, .weight = 4 } });
const tool_edge = style.blend(&.{ .{ .pen = sc.BACKGROUNDPEN, .weight = 10 }, .{ .pen = sc.TEXTPEN, .weight = 6 } });
const tool_edge_strong = style.blend(&.{ .{ .pen = sc.FILLPEN }, .{ .pen = sc.TEXTPEN } });
/// A disabled tool's text, faded into the ground as far as its picture is
/// (command.image's disabled look): #606060 on the built-in grey.
const tool_text_disabled = style.blend(&.{ .{ .pen = sc.BACKGROUNDPEN, .weight = 9 }, .{ .pen = sc.TEXTPEN, .weight = 7 } });

fn pair(t: utility.Tag, data: usize) TagItem {
    return .{ .tag = t, .data = data };
}

/// A part's normal entry: everything a fixed part must say, so that a
/// lookup always ends somewhere.
fn complete(part: u32, border: u32, background: u32, text: u32, bx: u32, by: u32, px: u32, py: u32, joins: u32) [16]TagItem {
    return .{
        pair(style.STYLE_Part, part),
        pair(style.STYLE_State, style.STATE_NORMAL),
        pair(style.STYLE_Border, border),
        pair(style.STYLE_BorderPen, sc.SHADOWPEN),
        pair(style.STYLE_ShinePen, sc.SHINEPEN),
        pair(style.STYLE_ShadowPen, sc.SHADOWPEN),
        pair(style.STYLE_BorderX, bx),
        pair(style.STYLE_BorderY, by),
        pair(style.STYLE_Joins, joins),
        pair(style.STYLE_Radius, 0),
        pair(style.STYLE_Background, background),
        pair(style.STYLE_TextPen, text),
        pair(style.STYLE_PaddingX, px),
        pair(style.STYLE_PaddingY, py),
        pair(style.STYLE_Opacity, 255),
        pair(style.STYLE_Transition, 0),
    };
}

/// The system's default style: the look every frame had before there were
/// styles, in the screen's pens, so that a screen given no style looks
/// exactly as it always has.
///
/// A bevel's side strokes are two pixels and its top and bottom one, since
/// a pixel is taller than it is wide on the displays this look came from,
/// and the room inside is one stroke of each. A plain frame is one pixel
/// all round and meets at its corners square; the rest meet on the
/// diagonal. A pressed or checked thing is sunk and filled with the fill
/// pen; a disabled one keeps its normal look, and the gadget lays its
/// ghost over it.
pub const default_tags = complete(style.PART_MAIN, style.BORDER_RAISED, sc.BACKGROUNDPEN, sc.TEXTPEN, 2, 1, 2, 1, style.JOINS_ANGLED) ++ [_]TagItem{
    pair(style.STYLE_State, style.STATE_PRESSED),
    pair(style.STYLE_Border, style.BORDER_RECESSED),
    pair(style.STYLE_Background, sc.FILLPEN),
    pair(style.STYLE_TextPen, sc.FILLTEXTPEN),
    pair(style.STYLE_State, style.STATE_CHECKED),
    pair(style.STYLE_Border, style.BORDER_RECESSED),
    pair(style.STYLE_Background, sc.FILLPEN),
    pair(style.STYLE_TextPen, sc.FILLTEXTPEN),
    pair(style.STYLE_State, style.STATE_DISABLED),
    pair(style.STYLE_Border, style.BORDER_RAISED),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    pair(style.STYLE_TextPen, sc.TEXTPEN),
    // frameiclass's plain frame: one pixel all round, square corners.
    pair(style.STYLE_Part, ic.PART_FRAME_PLAIN),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_PaddingX, 1),
    pair(style.STYLE_Joins, style.JOINS_NONE),
} ++ complete(style.PART_GROUP, style.BORDER_RIDGE, sc.BACKGROUNDPEN, sc.TEXTPEN, 2, 1, 2, 1, style.JOINS_ANGLED) ++ [_]TagItem{
    pair(style.STYLE_State, style.STATE_PRESSED),
    pair(style.STYLE_Border, style.BORDER_GROOVE),
    pair(style.STYLE_Background, sc.FILLPEN),
    pair(style.STYLE_State, style.STATE_CHECKED),
    pair(style.STYLE_Border, style.BORDER_GROOVE),
    pair(style.STYLE_Background, sc.FILLPEN),
    pair(style.STYLE_State, style.STATE_DISABLED),
    pair(style.STYLE_Border, style.BORDER_RIDGE),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    // frameiclass's drop box: a broad ridge, its inner bevel a border's
    // thickness in from the outer one, with room inside it for an icon.
    pair(style.STYLE_Part, ic.PART_FRAME_DROPBOX),
    pair(style.STYLE_BorderGap, 1),
    pair(style.STYLE_PaddingX, 2),
    pair(style.STYLE_PaddingY, 1),
    // sysiclass's check box and radio button: checked, the box keeps its
    // raised look and its ground - the tick or the dot says it is on, not
    // the box sinking as a pressed button does.
    pair(style.STYLE_Part, ic.PART_CHECK),
    pair(style.STYLE_State, style.STATE_CHECKED),
    pair(style.STYLE_Border, style.BORDER_RAISED),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    pair(style.STYLE_Part, ic.PART_RADIO),
    pair(style.STYLE_State, style.STATE_CHECKED),
    pair(style.STYLE_Border, style.BORDER_RAISED),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    // The tick in the text pen; the dot is an indicator's own colour.
    pair(style.STYLE_Part, ic.PART_CHECKMARK),
    pair(style.STYLE_Background, sc.TEXTPEN),
    // strgclass's field: sunk, one pixel, square corners; the fill pen
    // behind the text while it is being edited.
    pair(style.STYLE_Part, ic.PART_FIELD),
    pair(style.STYLE_Border, style.BORDER_RECESSED),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_Joins, style.JOINS_NONE),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    pair(style.STYLE_TextPen, sc.TEXTPEN),
    pair(style.STYLE_State, style.STATE_FOCUSED),
    pair(style.STYLE_Background, sc.FILLPEN),
    // A window that is not active: its border and gadgets on the
    // background, its title in the text pen.
    pair(style.STYLE_Part, ic.PART_TITLE_INACTIVE),
    pair(style.STYLE_Background, sc.BACKGROUNDPEN),
    pair(style.STYLE_TextPen, sc.TEXTPEN),
    // A screen's bar in the bar pens, the line under it in the trim pen.
    pair(style.STYLE_Part, ic.PART_SCREEN_BAR),
    pair(style.STYLE_Background, sc.BARBLOCKPEN),
    pair(style.STYLE_TextPen, sc.BARDETAILPEN),
    pair(style.STYLE_BorderPen, sc.BARTRIMPEN),
    // A menu's panel: the bar's ground, an edge of the bar's writing two
    // pixels at the sides and one along the top and bottom.
    pair(style.STYLE_Part, ic.PART_MENU),
    pair(style.STYLE_Border, style.BORDER_FLAT),
    pair(style.STYLE_BorderPen, sc.BARDETAILPEN),
    pair(style.STYLE_BorderX, 2),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_Background, sc.BARBLOCKPEN),
    pair(style.STYLE_TextPen, sc.BARDETAILPEN),
    pair(style.STYLE_Radius, 0),
    // The frame round a window: one pixel, raised, square corners - the
    // plain frame's look, as a part of the title bar's.
    pair(style.STYLE_Part, ic.PART_WINDOW_BORDER),
    pair(style.STYLE_Border, style.BORDER_RAISED),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_Joins, style.JOINS_NONE),
    // A tool's button: flat at rest; under the pointer, pressed and on, a
    // one-pixel edge round a ground blended from the screen's pens - the
    // background lifted toward the shine with some of the fill in it, light
    // enough that a coloured picture keeps its colours, its text the
    // text's. Disabled, flat, its text faded into the ground as its
    // picture is - no ghost laid over it. Without a border the room it
    // takes is padding, so what is inside stays where it is as the border
    // comes and goes.
    pair(style.STYLE_Part, ic.PART_TOOL),
    pair(style.STYLE_Border, style.BORDER_NONE),
    pair(style.STYLE_Radius, 3),
    pair(style.STYLE_PaddingX, 4),
    pair(style.STYLE_PaddingY, 2),
    pair(style.STYLE_State, style.STATE_HOVERED),
    pair(style.STYLE_Border, style.BORDER_FLAT),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_BorderPen, tool_edge),
    pair(style.STYLE_Background, tool_hovered),
    pair(style.STYLE_PaddingX, 3),
    pair(style.STYLE_PaddingY, 1),
    pair(style.STYLE_State, style.STATE_PRESSED),
    pair(style.STYLE_Border, style.BORDER_FLAT),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_BorderPen, tool_edge_strong),
    pair(style.STYLE_Background, tool_pressed),
    pair(style.STYLE_TextPen, sc.TEXTPEN),
    pair(style.STYLE_PaddingX, 3),
    pair(style.STYLE_PaddingY, 1),
    pair(style.STYLE_State, style.STATE_CHECKED),
    pair(style.STYLE_Border, style.BORDER_FLAT),
    pair(style.STYLE_BorderX, 1),
    pair(style.STYLE_BorderY, 1),
    pair(style.STYLE_BorderPen, tool_edge_strong),
    pair(style.STYLE_Background, tool_checked),
    pair(style.STYLE_TextPen, sc.TEXTPEN),
    pair(style.STYLE_PaddingX, 3),
    pair(style.STYLE_PaddingY, 1),
    pair(style.STYLE_State, style.STATE_DISABLED),
    pair(style.STYLE_Border, style.BORDER_NONE),
    pair(style.STYLE_TextPen, tool_text_disabled),
    pair(style.STYLE_PaddingX, 4),
    pair(style.STYLE_PaddingY, 2),
} ++ complete(style.PART_INDICATOR, style.BORDER_NONE, sc.FILLPEN, sc.FILLTEXTPEN, 0, 0, 0, 0, style.JOINS_ANGLED) ++
    complete(style.PART_KNOB, style.BORDER_RAISED, sc.FILLPEN, sc.TEXTPEN, 1, 1, 0, 0, style.JOINS_NONE) ++
    complete(style.PART_TRACK, style.BORDER_RECESSED, sc.BACKGROUNDPEN, sc.TEXTPEN, 1, 1, 0, 0, style.JOINS_NONE) ++
    complete(style.PART_SELECTION, style.BORDER_NONE, sc.FILLPEN, sc.FILLTEXTPEN, 0, 0, 0, 0, style.JOINS_ANGLED) ++
    complete(style.PART_TITLE, style.BORDER_NONE, sc.FILLPEN, sc.FILLTEXTPEN, 0, 0, 0, 0, style.JOINS_ANGLED) ++
    [_]TagItem{.{}};
