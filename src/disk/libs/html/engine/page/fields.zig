// SPDX-License-Identifier: MIT
//! Form controls as a page shows them (row 10): HTML's §4.10 for what
//! each is, its rendering's §15.3.10 and §15.5 for how, CSS UI 4 for
//! `appearance`, `accent-color` and `field-sizing`.
//!
//! **What a field is made of.** A line of text, a text field of lines,
//! a button, a select shown as its chosen option and a file field are
//! boxes of their own with their text in them, as a browser's shadow
//! tree has it: the value, or the placeholder in `::placeholder`'s
//! style where there is none (`Pseudo.value`, `.placeholder`); the
//! chosen option's label; a file field's button (`::file-selector-
//! button`) and what it chose. Their text is laid out and drawn as any
//! text is - its font, `text-align`, `text-overflow` -, and centred in
//! the field's height as a browser centres it (`align-content: safe
//! center`, HTML's anonymous button content box). A select shown as a
//! list holds its options, as blocks. The checkboxes, radio buttons,
//! ranges, colours, meters and progress bars are replaced: drawn whole
//! by `fx.Widget` where their `appearance` is not `none`.
//!
//! **How large.** A line of text is `size` characters wide (20 where it
//! names none), a character the advance of the font's `0` as Blink
//! takes it where a font has no average of its own; a text field of
//! lines `cols` characters wide and `rows` lines high, with room for a
//! scroll bar; a select as wide as its widest option, with room for
//! its arrow; a list as high as `size` options (4 where it names none).
//! `field-sizing: content` takes the size of what is typed instead. The
//! replaced ones have Blink's sizes: 13 pixels for a checkbox or a radio
//! button, 129 by 16 for a range; a meter and a progress bar are sized
//! by the system's sheet (`look.zig`), as are the fonts, the borders,
//! the paddings and the colours of them all, chosen to look as the
//! fields of the browsers do.
//!
//! **Down a column** (a vertical writing mode, web-features'
//! `vertical-form-controls`, since 1.32): a field with content of its
//! own is laid out in a turned frame as any element is (`frame.zig`) -
//! `size` characters down, a line across; its text set down its column,
//! the caret and what is marked drawn across it, a select's arrow at
//! its foot pointing to the side its blocks go to. A range runs down
//! (16 by 129), a meter and a progress bar fill down from their
//! inline-start side - their bottom read up -, a checkbox, a radio
//! button and a colour stay upright. The arrows are turned with the
//! column as Blink and Gecko turn them (`act.zig`).

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const states = @import("../states.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const forms_mod = @import("forms.zig");
const Forms = forms_mod.Forms;

const Node = tree.Node;
const Box = box_mod.Box;
pub const Field = box_mod.Field;
const isHtml = tree.isHtml;

/// The field an element makes; `none` for an element that is no field,
/// and for an `<input>` that shows nothing of its own (`hidden`) or a
/// picture (`image`).
pub fn kindOf(node: *const Node) Field {
    if (node.space != tree.NS_HTML) return .none;
    return switch (tree.tagIn(node)) {
        .input => inputKind(states.inputType(node)),
        .textarea => .textarea,
        .select => if (isList(node)) .list else .menu,
        .button => .button,
        .meter => .meter,
        .progress => .progress,
        else => .none,
    };
}

fn inputKind(t: []const u8) Field {
    const kinds = [_]struct { []const u8, Field }{
        .{ "checkbox", .checkbox }, .{ "radio", .radio },   .{ "range", .range },
        .{ "color", .color },       .{ "file", .file },     .{ "submit", .button },
        .{ "reset", .button },      .{ "button", .button }, .{ "hidden", .none },
        .{ "image", .none },
    };
    for (kinds) |k| if (mem.eql(u8, t, k[0])) return k[1];
    return .text;
}

/// Whether an `<input>` is of a date or a time: its content is its
/// parts', the same whatever it holds, so as wide at its content's size
/// as at its own (Gecko's and Blink's date and time fields).
pub fn ofDate(node: *const Node) bool {
    if (!isHtml(node, .input)) return false;
    const t = states.inputType(node);
    for ([_][]const u8{ "date", "month", "week", "time", "datetime-local" }) |d| {
        if (mem.eql(u8, t, d)) return true;
    }
    return false;
}

/// The fields that show content of their own, not their children's: a
/// line of text, a text field of lines, a select shown as its option, a
/// file field, an `<input>`'s button. A `<button>` shows its children,
/// a list its options.
pub fn ownContent(f: Field, node: *const Node) bool {
    return switch (f) {
        .text, .textarea, .menu, .file => true,
        .button => isHtml(node, .input),
        else => false,
    };
}

/// The fields drawn whole, whose content is no boxes.
pub fn isReplaced(f: Field) bool {
    return switch (f) {
        .checkbox, .radio, .range, .color, .meter, .progress => true,
        else => false,
    };
}

/// Whether a field `f` in `style` is a checkbox or a radio button the
/// system draws - its `appearance` not `none` -: one with no padding
/// and no border whatever the page gives it, as Blink's
/// `LayoutTheme::AdjustCheckboxStyle` resets them (`Builder.checkStyle`,
/// since 1.57).
pub fn drawnCheck(f: Field, style: *const css.Style) bool {
    return (f == .checkbox or f == .radio) and style.ui.appearance != .none;
}

/// A select shown as a list: one with `multiple`, or a `size` above 1
/// (HTML's §15.5.15).
pub fn isList(select: *const Node) bool {
    return displaySize(select) > 1;
}

/// A select's display size: its `size`, or 4 with `multiple` and 1
/// without where it names none or 0.
pub fn displaySize(select: *const Node) u32 {
    if (tree.attributeValue(select, "size")) |v| {
        if (nonNegative(v)) |n| if (n > 0) return n;
    }
    return if (tree.attribute(select, "multiple") != null) 4 else 1;
}

/// A field's size attribute (`size`, `cols`, `rows`): its number where
/// it is above 0, else `default`.
pub fn sizeOf(node: *const Node, name: []const u8, default: u32) u32 {
    const v = tree.attributeValue(node, name) orelse return default;
    const n = nonNegative(v) orelse return default;
    return if (n > 0) n else default;
}

/// A line of text's width in characters: its `size`, else a number
/// field's as many as its `min`, `max` and `step` need (Blink's, HTML
/// issue 10390), else 20.
pub fn textSize(node: *const Node) u32 {
    if (tree.attributeValue(node, "size")) |v| {
        if (nonNegative(v)) |n| if (n > 0) return n;
    }
    if (mem.eql(u8, states.inputType(node), "number")) {
        if (numberSize(node)) |n| return n;
    }
    return 20;
}

/// The characters a number field's values take: the most its minimum,
/// its maximum and its step each write, the digits before the point
/// and those after with the point; null where it has no minimum or no
/// maximum, or steps by `any`.
fn numberSize(node: *const Node) ?u32 {
    const step_text = tree.attributeValue(node, "step");
    if (step_text) |t| if (std.ascii.eqlIgnoreCase(mem.trim(u8, t, " \t\n\r\x0C"), "any")) return null;
    const lo = number(tree.attributeValue(node, "min") orelse return null) orelse return null;
    const hi = number(tree.attributeValue(node, "max") orelse return null) orelse return null;
    const step = if (step_text) |t| number(t) orelse 1 else 1;
    var before: u32 = 0;
    var after: u32 = 0;
    for ([_]f64{ lo, hi, if (step > 0) step else 1 }) |v| {
        var room: [numeral.shortest_room]u8 = undefined;
        const text = numeral.shortest(v, &room);
        const point = mem.indexOfScalar(u8, text, '.') orelse text.len;
        before = @max(before, @as(u32, @intCast(point)));
        after = @max(after, @as(u32, @intCast(text.len - point)));
    }
    return before + after;
}

/// HTML's rules for parsing non-negative integers.
pub fn nonNegative(text: []const u8) ?u32 {
    const t = mem.trimStart(u8, text, " \t\n\r\x0C");
    var i: usize = 0;
    if (i < t.len and t[i] == '+') i += 1;
    const start = i;
    var n: u64 = 0;
    while (i < t.len and std.ascii.isDigit(t[i])) : (i += 1) {
        n = @min(n * 10 + (t[i] - '0'), std.math.maxInt(u32));
    }
    if (i == start) return null;
    return @intCast(n);
}

/// How long text is as `maxlength` and `minlength` count it: in UTF-16
/// code units, as a script's string is - a character past U+FFFF two
/// (since 1.37).
pub fn codeUnits(text: []const u8) usize {
    var n: usize = 0;
    for (text) |c| {
        if (c & 0xC0 != 0x80) n += 1;
        if (c >= 0xF0) n += 1;
    }
    return n;
}

// --- what a field shows ---------------------------------------------------------------

/// A button's label where its `value` names none (Blink's English
/// words): a submit button's, a reset button's; a file field's button
/// and what it says with no file chosen.
pub const submit_label = "Submit";
pub const reset_label = "Reset";
pub const file_button_label = "Choose File";
pub const no_file_label = "No file chosen";

/// What a field shows as its value, written into `out` where that is
/// given, its length either way: an `<input>`'s value (`value`, as
/// `forms.value` has it) - its line ends taken out, a password's
/// characters each a bullet -, an input button's label, a text field of
/// lines' text, a select's chosen option's label.
pub fn shown(forms: ?*const Forms, node: *const Node, f: Field, value: []const u8, out: ?[]u8) usize {
    var w = Out{ .buffer = out };
    switch (f) {
        .text => {
            if (isPassword(node)) {
                var it = std.unicode.Utf8View.initUnchecked(value).iterator();
                while (it.nextCodepoint()) |c| {
                    if (c == '\n' or c == '\r') continue;
                    w.add("\u{2022}");
                }
            } else {
                for (value) |c| {
                    if (c != '\n' and c != '\r') w.add(&.{c});
                }
            }
        },
        .button => if (isHtml(node, .input)) w.add(buttonLabel(node)),
        .textarea => w.add(value),
        .menu => if (forms_mod.chosenOption(forms, node)) |o| labelOf(o, &w),
        else => {},
    }
    return w.len;
}

/// An input button's label: its `value`, or the type's own word.
pub fn buttonLabel(node: *const Node) []const u8 {
    if (tree.attributeValue(node, "value")) |v| return v;
    const t = states.inputType(node);
    if (mem.eql(u8, t, "submit")) return submit_label;
    if (mem.eql(u8, t, "reset")) return reset_label;
    return "";
}

fn isPassword(node: *const Node) bool {
    return mem.eql(u8, states.inputType(node), "password");
}

/// A field's placeholder, shown in `::placeholder`'s style where its
/// value is empty: an `<input>`'s that takes text, its line ends taken
/// out, or a text field of lines'.
pub fn placeholderOf(node: *const Node, f: Field) ?[]const u8 {
    if (f != .text and f != .textarea) return null;
    const p = tree.attributeValue(node, "placeholder") orelse return null;
    if (p.len == 0) return null;
    return p;
}

/// A placeholder written into `out` where that is given, its line ends
/// taken out of an `<input>`'s; its length either way.
pub fn placeholderText(text: []const u8, f: Field, out: ?[]u8) usize {
    var w = Out{ .buffer = out };
    for (text) |c| {
        if (f == .text and (c == '\n' or c == '\r')) continue;
        w.add(&.{c});
    }
    return w.len;
}

/// A select's options in order, those of its groups among them.
pub fn firstOption(select: *const Node) ?*const Node {
    return nextOptionOf(select, null);
}

/// Its options as HTML's select's new content model has them, as
/// Chrome 159 does (since 1.77): those anywhere under it whose nearest
/// select it is (`optionSelect`) - in a `<div>` too -, none under
/// another option, a `<datalist>`, an `<hr>` or another select.
pub fn nextOptionOf(select: *const Node, after: ?*const Node) ?*const Node {
    var at: ?*const Node = if (after) |a| tree.nextSkipping(a, select) else select.first;
    while (at) |n| {
        if (isHtml(n, .option)) {
            if (optionSelect(n) == select) return n;
            at = tree.nextSkipping(n, select);
            continue;
        }
        const past = n.kind != tree.ELEMENT or isHtml(n, .select) or isHtml(n, .datalist) or isHtml(n, .hr);
        at = if (past) tree.nextSkipping(n, select) else tree.nextInTree(n, select);
    }
    return null;
}

/// An option's nearest select (HTML's "option element's nearest
/// ancestor select", since 1.77): none past a `<datalist>`, an `<hr>`,
/// another option or a second group.
pub fn optionSelect(option: *const Node) ?*const Node {
    var group = false;
    var at = option.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != tree.ELEMENT) return null;
        if (isHtml(a, .select)) return a;
        if (isHtml(a, .datalist) or isHtml(a, .hr) or isHtml(a, .option)) return null;
        if (isHtml(a, .optgroup)) {
            if (group) return null;
            group = true;
        }
    }
    return null;
}

/// A group's nearest select, as an option's (`optionSelect`): none past
/// a `<datalist>`, an `<hr>`, an option or another group.
pub fn groupSelect(group: *const Node) ?*const Node {
    var at = group.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != tree.ELEMENT) return null;
        if (isHtml(a, .select)) return a;
        if (isHtml(a, .datalist) or isHtml(a, .hr) or isHtml(a, .option) or isHtml(a, .optgroup)) return null;
    }
    return null;
}

/// An option's label (HTML's §4.10.10): its `label` where that is not
/// empty, else its text, white space stripped and collapsed.
pub fn labelOf(option: *const Node, w: *Out) void {
    if (tree.attributeValue(option, "label")) |l| {
        if (l.len > 0) return w.add(l);
    }
    var space = false;
    var any = false;
    var at: ?*const Node = option.first;
    while (at) |n| {
        if (n.kind == tree.TEXT) {
            if (n.text) |t| for (t[0..n.length]) |c| {
                if (c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\x0C') {
                    space = any;
                    continue;
                }
                if (space) w.add(" ");
                space = false;
                any = true;
                w.add(&.{c});
            };
        }
        // A script's text is no part of it.
        at = if (isHtml(n, .script) or (n.space == tree.NS_SVG and mem.eql(u8, tree.nameOf(n), "script"))) tree.nextSkipping(n, option) else tree.nextInTree(n, option);
    }
}

/// Bytes written where there is room, counted all the same.
pub const Out = struct {
    buffer: ?[]u8 = null,
    len: usize = 0,

    pub fn add(w: *Out, bytes: []const u8) void {
        if (w.buffer) |b| {
            const room = b.len -| w.len;
            const n = @min(room, bytes.len);
            @memcpy(b[w.len..][0..n], bytes[0..n]);
        }
        w.len += bytes.len;
    }
};

// --- how large ----------------------------------------------------------------------------

/// Blink's sizes of the replaced fields, in CSS pixels: a checkbox's
/// and a radio button's square, a range's track and thumb, a colour's
/// swatch.
pub const check_size: i32 = 13;
pub const range_width: i32 = 129;
pub const range_height: i32 = 16;
pub const colour_width: i32 = 44;
pub const colour_height: i32 = 23;

/// A replaced field's natural size, in 64ths; null for one that has none
/// (a meter's and a progress bar's are their style's).
pub fn naturalSize(f: Field) ?[2]i32 {
    return switch (f) {
        .checkbox, .radio => .{ check_size * seam.unit, check_size * seam.unit },
        .range => .{ range_width * seam.unit, range_height * seam.unit },
        .color => .{ colour_width * seam.unit, colour_height * seam.unit },
        else => null,
    };
}

/// A character of a field's width (Blink's `AvgCharWidth` for a font
/// with no average of its own): the advance of `0`, else half an em.
pub fn charWidth(metrics: seam.Metrics, size: i32) i32 {
    return if (metrics.zero > 0) metrics.zero else @divTrunc(size, 2);
}

/// How long a field of `n` characters is along its lines, in whole
/// pixels as 64ths, as Blink's `PreferredContentLogicalWidth` measures
/// it (since 1.35): a line of text (`line`) `n` of the font's average
/// characters and what its widest has past one of them, a text field of
/// lines `n` of them. The average is the font's own (`Metrics.average`),
/// rounded where that makes it larger; the widest its box's width,
/// rounded. A font with no average, or one as wide as its full-width
/// characters (a CJK font's, as Blink's heuristic has it), counts in
/// the advance of `0` with nothing past it.
pub fn fieldLength(metrics: seam.Metrics, size: i32, n: u32, line: bool) i32 {
    const unit: f64 = @floatFromInt(seam.unit);
    const count: f64 = @floatFromInt(n);
    // In pixels at the em the font is drawn at, its 64ths.
    const scale = @as(f64, @floatFromInt(size)) / unit / @as(f64, @floatFromInt(@max(metrics.units_per_em, 1)));
    const a = @as(f64, @floatFromInt(metrics.average)) * scale;
    const full = @as(f64, @floatFromInt(if (metrics.ideograph > 0) metrics.ideograph else size)) / unit;
    var length: f64 = 0;
    if (metrics.units_per_em > 0 and a > 0 and a < full * 0.9) {
        const char = @max(a, @round(a));
        const widest = @round(@as(f64, @floatFromInt(metrics.widest)) * scale);
        length = if (line and widest > 0) char * (count - 1) + widest else char * count;
    } else {
        length = @as(f64, @floatFromInt(charWidth(metrics, size))) / unit * count;
    }
    // Whole pixels, up.
    return @as(i32, @intFromFloat(@ceil(length - 1e-6))) * seam.unit;
}

/// The room a select's arrow takes at its end, in 64ths, as Blink's menu
/// list has it (`LayoutThemeDefault::PopupInternalPaddingEnd`): a pixel
/// and a scroll bar's arrow, 15 - whatever its font's size, as measured
/// in Chrome from 10 to 40 pixels (since 1.46; 1.5 times the font's size
/// before, at least 16).
pub const arrow_room: i32 = 16 * seam.unit;

/// 64ths as CSS pixels.
pub fn px(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / @as(f32, @floatFromInt(seam.unit));
}

/// The room text takes at the start of a select shown as its option.
pub const menu_start: i32 = 4 * seam.unit;

/// A select's room at `zoom` (since 1.67), in 64ths, as Blink keeps it:
/// at its start `menu_start` and above and below a pixel, each times
/// the zoom (`MenuListInternalPadding`); at its end a pixel times the
/// zoom and its arrow's 15 times it, at least 15
/// (`PopupInternalPaddingEnd`, `ClampedMenuListArrowPaddingSize`) -
/// each to a whole pixel down. At 1, `menu_start`, `arrow_room` and 1.
pub const MenuRoom = struct { start: i32, end: i32, edge: i32 };

pub fn menuRoom(zoom: f32) MenuRoom {
    const z: f32 = if (zoom > 0 and std.math.isFinite(zoom)) zoom else 1;
    const whole = struct {
        fn of(v: f32) i32 {
            return @as(i32, @intFromFloat(@min(@trunc(v), 1e6))) * seam.unit;
        }
    }.of;
    return .{ .start = whole(4 * z), .end = whole(z + 15 * @max(z, 1)), .edge = whole(z) };
}

/// The thickness of the scroll bar a text field of lines keeps room for
/// across.
pub const bar_room: i32 = 15 * seam.unit;

// --- what the drawn fields show ---------------------------------------------------------

/// A checkbox or a radio button checked.
pub fn isChecked(forms: ?*const Forms, node: *const Node) bool {
    return forms_mod.checked(forms, node);
}

/// A field disabled: its own `disabled` or a disabled fieldset's.
pub fn isDisabled(node: *const Node) bool {
    return states.of(node).disabled;
}

/// HTML's rules for parsing floating-point number values, the digits read
/// by numeral.library; null for none.
pub fn number(text: []const u8) ?f64 {
    const t = mem.trim(u8, text, " \t\n\r\x0C");
    if (t.len == 0) return null;
    // Not the forms parseFloat takes beyond the standard's: no `inf`, no
    // hex, no leading `+`.
    if (t[0] == '+' or std.ascii.isAlphabetic(t[0])) return null;
    var end: usize = 0;
    while (end < t.len and (std.ascii.isDigit(t[end]) or mem.indexOfScalar(u8, "-.eE+", t[end]) != null)) : (end += 1) {}
    const v = numeral.read(t[0..end]) orelse return null;
    if (!std.math.isFinite(v)) return null;
    return v;
}

fn numberOf(node: *const Node, name: []const u8) ?f64 {
    return number(tree.attributeValue(node, name) orelse return null);
}

/// How far along a range's thumb is, 0 to 1 (HTML's §4.10.5.1.13): its
/// value between its minimum and its maximum, the middle where it has
/// none; its step not taken.
pub fn rangePosition(forms: ?*const Forms, node: *const Node) f32 {
    const lo = numberOf(node, "min") orelse 0;
    var hi = numberOf(node, "max") orelse 100;
    if (hi < lo) hi = lo;
    const given = if (forms_mod.changed(forms, node)) |v| number(v) else numberOf(node, "value");
    const v = std.math.clamp(given orelse lo + (hi - lo) / 2, lo, hi);
    if (hi == lo) return 0;
    return @floatCast((v - lo) / (hi - lo));
}

/// A range's tick marks where it has a `<datalist>`, in CSS pixels, as
/// Blink's `ThemePainter::PaintSliderTicks` draws them: each 1 along the
/// range and 4 across it, 7 past its middle across it; and how far
/// across the range then is at least (html.css's `min-block-size:
/// 22px` for `:-internal-has-datalist`: twice 7 and 4). Since 1.57.
pub const tick_offset: i32 = 7;
pub const tick_length: i32 = 4;
pub const range_list_height: i32 = 22;

/// The `<datalist>` a range's `list` attribute names: the first element
/// in the range's own tree with that id, where it is one; null for none
/// (Blink's `HTMLInputElement::DataList`). Since 1.57.
pub fn rangeList(node: *const Node) ?*const Node {
    const id = tree.attributeValue(node, "list") orelse return null;
    if (id.len == 0) return null;
    const found = tree.findId(tree.rootOf(node), id) orelse return null;
    return if (isHtml(found, .datalist)) found else null;
}

/// The values a range has tick marks at (`Ticks.next`). Since 1.57.
pub const Ticks = struct {
    list: *const Node,
    at: ?*const Node,
    lo: f64,
    hi: f64,
    base: f64,
    /// Null for `step="any"`.
    step: ?f64,

    /// The next tick mark, how far along the range it is, 0 to 1: of
    /// the next option of the datalist, in tree order, that is not
    /// disabled and whose value (`forms.optionValue`) the range could
    /// have - a valid floating-point number (`validNumber`) within its
    /// minimum and its maximum and on its step (Blink's
    /// `HTMLInputElement::IsValidValue`). Null past the last.
    pub fn next(t: *Ticks) ?f64 {
        while (t.at) |n| {
            t.at = tree.nextInTree(n, t.list);
            if (!isHtml(n, .option) or states.of(n).disabled) continue;
            var room: [512]u8 = undefined;
            const text = if (tree.attributeValue(n, "value")) |v| v else text: {
                var w = Out{ .buffer = &room };
                forms_mod.textOf(n, &w);
                if (w.len > room.len) continue;
                break :text room[0..w.len];
            };
            const v = validNumber(text) orelse continue;
            if (v < t.lo or v > t.hi) continue;
            if (t.step) |s| if (!onStep(v, t.base, s)) continue;
            return (v - t.lo) / (t.hi - t.lo);
        }
        return null;
    }
};

/// A range's tick marks (`Ticks`); null where it has no `<datalist>`
/// (`rangeList`) or its minimum is not below its maximum. Its step base
/// its minimum, else its value, else 0; its step 1 where it gives none
/// that is above 0 (HTML's §4.10.5.3.8, Blink's `StepRange`). Since
/// 1.57.
pub fn rangeTicks(node: *const Node) ?Ticks {
    const list = rangeList(node) orelse return null;
    const lo = numberOf(node, "min") orelse 0;
    const hi = @max(numberOf(node, "max") orelse 100, lo);
    if (lo >= hi) return null;
    const given = tree.attributeValue(node, "step");
    const step: ?f64 = if (given != null and std.ascii.eqlIgnoreCase(given.?, "any")) null else step: {
        const s = number(given orelse "") orelse 1;
        break :step if (s > 0) s else 1;
    };
    return .{
        .list = list,
        .at = list.first,
        .lo = lo,
        .hi = hi,
        .base = numberOf(node, "min") orelse numberOf(node, "value") orelse 0,
        .step = step,
    };
}

/// Whether `v` is on a step of `step` from `base`, within the error a
/// float has (Blink's `StepRange::StepMismatch`).
fn onStep(v: f64, base: f64, step: f64) bool {
    const d = @abs(v - base);
    if (!std.math.isFinite(d) or d / 9007199254740992.0 > step) return true;
    const remainder = @abs(d - step * @round(d / step));
    const err = step / 16777216.0;
    return !(err < remainder and remainder < step - err);
}

/// HTML's valid floating-point number, read: a `-` or none, digits, a
/// fraction or both, an exponent or none - nothing else, no white space
/// and no `+` before it; null for any other text (Blink's
/// `ParseToDoubleForNumberType`). Since 1.57.
pub fn validNumber(text: []const u8) ?f64 {
    var i: usize = if (text.len > 0 and text[0] == '-') 1 else 0;
    const whole = digitsEnd(text, i);
    var any = whole > i;
    i = whole;
    if (i < text.len and text[i] == '.') {
        const fraction = digitsEnd(text, i + 1);
        if (fraction == i + 1) return null;
        any = true;
        i = fraction;
    }
    if (!any) return null;
    if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
        i += 1;
        if (i < text.len and (text[i] == '-' or text[i] == '+')) i += 1;
        const exponent = digitsEnd(text, i);
        if (exponent == i) return null;
        i = exponent;
    }
    if (i != text.len) return null;
    const v = numeral.read(text) orelse return null;
    if (!std.math.isFinite(v)) return null;
    return if (v == 0) 0 else v;
}

fn digitsEnd(text: []const u8, from: usize) usize {
    var i = from;
    while (i < text.len and std.ascii.isDigit(text[i])) : (i += 1) {}
    return i;
}

/// A meter's gauge (HTML's §4.10.14): how far along it is, and whether
/// its value is in the optimum region, the next, or the one past it.
pub const Gauge = struct { at: f32, region: enum { optimum, suboptimal, even_less_good } };

pub fn meterGauge(node: *const Node) Gauge {
    const lo = numberOf(node, "min") orelse 0;
    var hi = numberOf(node, "max") orelse 1;
    if (hi < lo) hi = lo;
    const v = std.math.clamp(numberOf(node, "value") orelse 0, lo, hi);
    const low = std.math.clamp(numberOf(node, "low") orelse lo, lo, hi);
    const high = std.math.clamp(numberOf(node, "high") orelse hi, low, hi);
    const optimum = std.math.clamp(numberOf(node, "optimum") orelse lo + (hi - lo) / 2, lo, hi);
    const at: f32 = if (hi == lo) 0 else @floatCast((v - lo) / (hi - lo));
    // The optimum in the low region: lower is better; in the high one,
    // higher; between them, the middle.
    const region: @FieldType(Gauge, "region") = if (optimum < low)
        (if (v <= low) .optimum else if (v <= high) .suboptimal else .even_less_good)
    else if (optimum > high)
        (if (v >= high) .optimum else if (v >= low) .suboptimal else .even_less_good)
    else
        (if (v >= low and v <= high) .optimum else .suboptimal);
    return .{ .at = at, .region = region };
}

/// How far along a progress bar is, 0 to 1; null for one that does not
/// say (no `value`: indeterminate).
pub fn progressPosition(node: *const Node) ?f32 {
    const v = numberOf(node, "value") orelse return null;
    var hi = numberOf(node, "max") orelse 1;
    if (hi <= 0) hi = 1;
    return @floatCast(std.math.clamp(v, 0, hi) / hi);
}

/// A colour field's colour: its value where it is a valid simple colour
/// (`#rrggbb`, any case), else black.
pub fn colourValue(forms: ?*const Forms, node: *const Node) u32 {
    const v = forms_mod.changed(forms, node) orelse tree.attributeValue(node, "value") orelse return 0xFF000000;
    if (v.len != 7 or v[0] != '#') return 0xFF000000;
    const rgb = std.fmt.parseInt(u32, v[1..], 16) catch return 0xFF000000;
    return 0xFF000000 | rgb;
}
