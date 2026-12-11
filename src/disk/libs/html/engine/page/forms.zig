// SPDX-License-Identifier: MIT
//! A page's forms as they are used (html.library 1.6, E46): what the
//! user and the program did to the fields - a field's value once it was
//! changed (HTML's dirty value), a checkbox's or a radio button's
//! checkedness, the options chosen, the files a file field holds,
//! whether the user has changed a field (its user validity), the caret
//! in the field with the focus -, and what the standard works out from
//! them: a field's value, sanitised as its type says (§4.10.5.1), its
//! validity (§4.10.20) and the pseudo-classes of both.
//!
//! What no one changed is read from the tree as the page was read:
//! `value`, `checked`, `selected`, a `<textarea>`'s text. A field's
//! value here is the program's to set too (`SetFieldValue`).
//!
//! A field's `pattern` is judged by the host's patterns
//! (`seam.Patterns`): a page without them takes no `pattern` for a
//! constraint.
//!
//! Not yet: the `:indeterminate` a script gives a checkbox, the values
//! of the date and time fields checked as dates.

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const states = @import("../states.zig");
const selects = @import("../selects.zig");
const memory_mod = @import("../memory.zig");
const fields = @import("fields.zig");
const seam = @import("seam.zig");

const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Node = tree.Node;
const isHtml = tree.isHtml;

pub const Error = memory_mod.Error;

/// What was done to a field.
pub const FieldState = struct {
    /// Its value once changed - typed, or set by the program -, the
    /// page's memory; null for its default. A file field's: the names
    /// of its files, one a line.
    value: ?[]u8 = null,
    /// A checkbox's or a radio button's checkedness once changed.
    checked: ?bool = null,
    /// Changed by the user: `:user-valid` and `:user-invalid` match it
    /// (HTML's user validity), and `minlength` and `maxlength` count.
    touched: bool = false,
    /// A textarea's caret and the other end of its mark, kept as it lost
    /// the focus, for Tab to bring back (Blink's cached selection, since
    /// 1.42); null where it never had them - Tab puts the caret at the
    /// start then.
    kept: ?[2]u32 = null,
};

/// What a mark in a text field grows by as the pointer drags it
/// (`Forms.mark_unit`).
pub const MarkUnit = enum { character, word, line };

pub const Forms = struct {
    memory: Memory,
    fields: memory_mod.PointerMap(FieldState) = .{},
    /// The options chosen or not, once changed.
    options: memory_mod.PointerMap(bool) = .{},
    /// The field the caret is in, and where in its value: the caret and
    /// the other end of what is marked, in bytes.
    caret_field: ?*const Node = null,
    caret: u32 = 0,
    anchor: u32 = 0,
    /// What the pointer last marked in it by (`MarkField`, since 1.36):
    /// characters - a press, a key -, a word or a line, and the word or
    /// the line it marked first, which a drag after it and a press with
    /// Shift keep marked as they grow the mark by the same.
    mark_unit: MarkUnit = .character,
    mark_from: u32 = 0,
    mark_to: u32 = 0,
    /// The select whose list is open; none (`:open` matches it).
    picker: ?*const Node = null,
    /// What judges a field's value by its `pattern`: the page's.
    patterns: ?seam.Patterns = null,

    pub fn init(memory: Memory) Forms {
        return .{ .memory = memory };
    }

    pub fn deinit(f: *Forms) void {
        for (f.fields.room) |e| {
            if (e.key != 0) if (e.value.value) |v| f.memory.free(u8, v);
        }
        f.fields.deinit(f.memory);
        f.options.deinit(f.memory);
    }

    fn state(f: *Forms, node: *const Node) Error!*FieldState {
        if (f.fields.get(node)) |s| return s;
        try f.fields.put(f.memory, node, .{});
        return f.fields.get(node).?;
    }

    /// A field's value set: kept as its value, sanitised as its type
    /// says. `touched` where the user changed it.
    pub fn setValue(f: *Forms, node: *const Node, text: []const u8, by_user: bool) Error!void {
        var clean: List(u8) = .{};
        defer clean.deinit(f.memory);
        try sanitise(f.memory, node, text, &clean);
        const s = try f.state(node);
        const copy = f.memory.alloc(u8, clean.len) orelse return error.OutOfMemory;
        @memcpy(copy, clean.items());
        if (s.value) |old| f.memory.free(u8, old);
        s.value = copy;
        if (by_user) s.touched = true;
        if (f.caret_field == node) {
            f.caret = @min(f.caret, @as(u32, @intCast(copy.len)));
            f.anchor = @min(f.anchor, @as(u32, @intCast(copy.len)));
        }
        // The program's value: the caret kept after it, as a script's
        // value leaves it.
        if (!by_user and tree.isHtml(node, .textarea)) s.kept = .{ @intCast(copy.len), @intCast(copy.len) };
    }

    /// A textarea's caret and mark kept as it loses the focus (since
    /// 1.42).
    pub fn keep(f: *Forms, node: *const Node, caret: u32, anchor: u32) Error!void {
        (try f.state(node)).kept = .{ caret, anchor };
    }

    /// The caret and mark a textarea kept, within `length` bytes; null
    /// where it kept none.
    pub fn kept(f: *const Forms, node: *const Node, length: usize) ?[2]u32 {
        const s = f.fields.get(node) orelse return null;
        const k = s.kept orelse return null;
        const most: u32 = @intCast(length);
        return .{ @min(k[0], most), @min(k[1], most) };
    }

    /// A field's value as the user typed it, kept as it is: a number
    /// field's text that is no number yet among it, which its value reads
    /// as none. A file field's names, a line each.
    pub fn setRaw(f: *Forms, node: *const Node, text: []const u8, by_user: bool) Error!void {
        const s = try f.state(node);
        const copy = f.memory.alloc(u8, text.len) orelse return error.OutOfMemory;
        @memcpy(copy, text);
        if (s.value) |old| f.memory.free(u8, old);
        s.value = copy;
        if (by_user) s.touched = true;
    }

    /// A field made the user's: `:user-valid` and `:user-invalid` match
    /// it from now on.
    pub fn touch(f: *Forms, node: *const Node) Error!void {
        (try f.state(node)).touched = true;
    }

    /// A checkbox or a radio button checked or not; a radio button
    /// checked takes the check from the others of its group.
    pub fn setChecked(f: *Forms, node: *const Node, on: bool, by_user: bool) Error!void {
        const s = try f.state(node);
        s.checked = on;
        if (by_user) s.touched = true;
        if (!on or !isRadio(node)) return;
        const name = tree.attributeValue(node, "name") orelse return;
        if (name.len == 0) return;
        const form = formOwner(node);
        const root = tree.rootOf(node);
        var at = root.first;
        while (at) |n| : (at = tree.nextInTree(n, root)) {
            if (n == node or !isRadio(n)) continue;
            const other = tree.attributeValue(n, "name") orelse continue;
            if (!mem.eql(u8, other, name) or formOwner(n) != form) continue;
            (try f.state(n)).checked = false;
        }
    }

    /// An option chosen, or no more; in a select without `multiple`, the
    /// one chosen alone.
    pub fn choose(f: *Forms, option: *const Node, chosen: bool) Error!void {
        const select = selectOf(option);
        if (select != null and chosen and tree.attribute(select.?, "multiple") == null) {
            var at = fields.firstOption(select.?);
            while (at) |o| : (at = fields.nextOptionOf(select.?, o)) try f.options.put(f.memory, o, false);
        }
        try f.options.put(f.memory, option, chosen);
        if (select) |s| (try f.state(s)).touched = true;
    }

    /// A form's fields given back their defaults (HTML's reset
    /// algorithm): their values, checkedness and options as the page
    /// was read, none of them touched.
    pub fn reset(f: *Forms, form: *const Node) void {
        const root = tree.rootOf(form);
        var at = root.first;
        while (at) |n| : (at = tree.nextInTree(n, root)) {
            if (n.kind != tree.ELEMENT or formOwner(n) != form) continue;
            if (f.fields.get(n)) |s| {
                if (s.value) |v| f.memory.free(u8, v);
                s.* = .{};
            }
            if (isHtml(n, .select)) {
                var o = fields.firstOption(n);
                while (o) |option| : (o = fields.nextOptionOf(n, option)) {
                    if (f.options.get(option)) |chosen| chosen.* = selects.selectedness(option);
                }
            }
        }
    }
};

// --- what a field holds ----------------------------------------------------------------

/// A field's value, written into `out` (cleared first): an `<input>`'s,
/// sanitised; a `<textarea>`'s; a select's first chosen option's; a
/// checkbox's and a radio button's `value`, or `on`.
pub fn value(forms: ?*const Forms, node: *const Node, out: *List(u8), memory: Memory) Error!void {
    out.clear();
    if (forms) |f| if (f.fields.get(node)) |s| if (s.value) |v| {
        // What was typed, sanitised as it is read: a number field's text
        // that is no number is no value.
        if (isHtml(node, .input) and mem.eql(u8, states.inputType(node), "number")) {
            if (validFloat(v)) try out.appendSlice(memory, v);
            return;
        }
        return out.appendSlice(memory, v);
    };
    if (isHtml(node, .textarea)) {
        var child = node.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == tree.TEXT) if (c.text) |t| {
                // Its line ends as one, LF.
                var i: usize = 0;
                const s = t[0..c.length];
                while (i < s.len) : (i += 1) {
                    if (s[i] == '\r') {
                        try out.append(memory, '\n');
                        if (i + 1 < s.len and s[i + 1] == '\n') i += 1;
                    } else try out.append(memory, s[i]);
                }
            };
        }
        return;
    }
    if (isHtml(node, .select)) {
        const o = chosenOption(forms, node) orelse return;
        return optionValue(o, out, memory);
    }
    // A button's: its `value`.
    if (isHtml(node, .button)) return out.appendSlice(memory, tree.attributeValue(node, "value") orelse "");
    if (!isHtml(node, .input)) return;
    const t = states.inputType(node);
    const attribute = tree.attributeValue(node, "value");
    if (mem.eql(u8, t, "checkbox") or mem.eql(u8, t, "radio")) return out.appendSlice(memory, attribute orelse "on");
    if (mem.eql(u8, t, "file")) return;
    try sanitise(memory, node, attribute orelse "", out);
}

/// What a field shows of its value: what was typed as it was typed, else
/// its value.
pub fn shownValue(forms: ?*const Forms, node: *const Node, out: *List(u8), memory: Memory) Error!void {
    out.clear();
    if (changed(forms, node)) |v| return out.appendSlice(memory, v);
    return value(forms, node, out, memory);
}

/// An option's value: its `value`, else its text, white space stripped
/// and collapsed.
pub fn optionValue(option: *const Node, out: *List(u8), memory: Memory) Error!void {
    if (tree.attributeValue(option, "value")) |v| return out.appendSlice(memory, v);
    var room: [512]u8 = undefined;
    var w = fields.Out{ .buffer = &room };
    textOf(option, &w);
    try out.appendSlice(memory, room[0..@min(w.len, room.len)]);
}

/// An option's text, white space stripped and collapsed (its label's
/// text without `label`); public since 1.57, for a range's tick marks.
pub fn textOf(option: *const Node, w: *fields.Out) void {
    var space = false;
    var any = false;
    var at: ?*const Node = option.first;
    while (at) |n| : (at = tree.nextInTree(n, option)) {
        if (n.kind != tree.TEXT) continue;
        const t = n.text orelse continue;
        for (t[0..n.length]) |c| {
            if (c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\x0C') {
                space = any;
                continue;
            }
            if (space) w.add(" ");
            space = false;
            any = true;
            w.add(&.{c});
        }
    }
}

/// A value sanitised as an `<input>`'s type says (HTML's §4.10.5.1).
fn sanitise(memory: Memory, node: *const Node, text: []const u8, out: *List(u8)) Error!void {
    out.clear();
    if (!isHtml(node, .input)) return out.appendSlice(memory, text);
    const t = states.inputType(node);
    if (oneOf(t, &.{ "text", "search", "tel", "password" })) {
        for (text) |c| if (c != '\n' and c != '\r') try out.append(memory, c);
        return;
    }
    if (oneOf(t, &.{ "url", "email" })) {
        for (mem.trim(u8, text, " \t\n\r\x0C")) |c| if (c != '\n' and c != '\r') try out.append(memory, c);
        return;
    }
    if (mem.eql(u8, t, "number")) {
        if (fields.number(text) != null and validFloat(text)) try out.appendSlice(memory, text);
        return;
    }
    if (mem.eql(u8, t, "range")) {
        const r = rangeOf(node);
        var v = if (validFloat(text)) fields.number(text) orelse r.default else r.default;
        v = std.math.clamp(v, r.min, r.max);
        if (r.step) |step| {
            const n = @round((v - r.base) / step);
            v = r.base + n * step;
            if (v > r.max) v -= step;
            if (v < r.min) v += step;
        }
        var room: [numeral.shortest_room]u8 = undefined;
        return out.appendSlice(memory, numeral.shortest(v, &room));
    }
    if (mem.eql(u8, t, "color")) {
        const ok = text.len == 7 and text[0] == '#' and for (text[1..]) |c| {
            if (!std.ascii.isHex(c)) break false;
        } else true;
        if (!ok) return out.appendSlice(memory, "#000000");
        for (text) |c| try out.append(memory, std.ascii.toLower(c));
        return;
    }
    try out.appendSlice(memory, text);
}

fn oneOf(t: []const u8, comptime list: []const []const u8) bool {
    inline for (list) |one| {
        if (mem.eql(u8, t, one)) return true;
    }
    return false;
}

/// A valid floating-point number as HTML writes one: digits with a point
/// and an exponent, a minus before, nothing else.
pub fn validFloat(text: []const u8) bool {
    var i: usize = 0;
    if (i < text.len and text[i] == '-') i += 1;
    const whole = i;
    while (i < text.len and std.ascii.isDigit(text[i])) i += 1;
    var digits = i > whole;
    if (i < text.len and text[i] == '.') {
        i += 1;
        const frac = i;
        while (i < text.len and std.ascii.isDigit(text[i])) i += 1;
        if (i == frac) return false;
        digits = true;
    }
    if (!digits) return false;
    if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
        i += 1;
        if (i < text.len and (text[i] == '-' or text[i] == '+')) i += 1;
        const exp = i;
        while (i < text.len and std.ascii.isDigit(text[i])) i += 1;
        if (i == exp) return false;
    }
    return i == text.len;
}

/// A range's limits, its default value and its step (§4.10.5.1.13).
const Range = struct { min: f64, max: f64, default: f64, step: ?f64, base: f64 };

fn rangeOf(node: *const Node) Range {
    const min = attrNumber(node, "min") orelse 0;
    var max = attrNumber(node, "max") orelse 100;
    if (max < min) max = min;
    return .{ .min = min, .max = max, .default = if (max < min) min else min + (max - min) / 2, .step = stepOf(node, 1), .base = min };
}

fn attrNumber(node: *const Node, name: []const u8) ?f64 {
    const text = tree.attributeValue(node, name) orelse return null;
    if (!validFloat(mem.trim(u8, text, " \t\n\r\x0C"))) return null;
    return fields.number(text);
}

/// A field's step: its `step` where that is a number above 0, the
/// type's default otherwise; null for `any`.
fn stepOf(node: *const Node, default: f64) ?f64 {
    const text = tree.attributeValue(node, "step") orelse return default;
    if (std.ascii.eqlIgnoreCase(mem.trim(u8, text, " \t\n\r\x0C"), "any")) return null;
    const v = attrNumber(node, "step") orelse return default;
    return if (v > 0) v else default;
}

/// A field's value as it was changed; null for one never changed.
pub fn changed(forms: ?*const Forms, node: *const Node) ?[]const u8 {
    if (forms) |f| if (f.fields.get(node)) |s| return s.value;
    return null;
}

/// A checkbox or a radio button checked.
pub fn checked(forms: ?*const Forms, node: *const Node) bool {
    if (forms) |f| if (f.fields.get(node)) |s| if (s.checked) |c| return c;
    return tree.attribute(node, "checked") != null;
}

/// An option chosen.
pub fn selected(forms: ?*const Forms, option: *const Node) bool {
    if (forms) |f| if (f.options.get(option)) |c| return c.*;
    return selects.selectedness(option);
}

/// The option a select shows as chosen: its first chosen.
pub fn chosenOption(forms: ?*const Forms, select: *const Node) ?*const Node {
    var at = fields.firstOption(select);
    while (at) |o| : (at = fields.nextOptionOf(select, o)) {
        if (selected(forms, o)) return o;
    }
    return null;
}

/// A field changed by the user.
pub fn touched(forms: ?*const Forms, node: *const Node) bool {
    if (forms) |f| if (f.fields.get(node)) |s| return s.touched;
    return false;
}

fn isRadio(node: *const Node) bool {
    return isHtml(node, .input) and mem.eql(u8, states.inputType(node), "radio");
}

fn isCheckbox(node: *const Node) bool {
    return isHtml(node, .input) and mem.eql(u8, states.inputType(node), "checkbox");
}

/// The select an option is chosen in.
fn selectOf(option: *const Node) ?*const Node {
    var at = option.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .select)) return a;
        if (!isHtml(a, .optgroup)) return null;
    }
    return null;
}

/// The form a control belongs to: the one its `form` attribute names,
/// else the nearest above it.
pub fn formOwner(node: *const Node) ?*const Node {
    if (!isHtml(node, .input) and !isHtml(node, .button) and !isHtml(node, .select) and !isHtml(node, .textarea) and
        !isHtml(node, .fieldset) and !isHtml(node, .output) and !isHtml(node, .object)) return null;
    if (tree.attributeValue(node, "form")) |id| {
        const found = tree.findId(tree.rootOf(node), id) orelse return null;
        return if (isHtml(found, .form)) found else null;
    }
    var at = node.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .form)) return a;
    }
    return null;
}

// --- validity -------------------------------------------------------------------------

/// Whether an element's validity is checked (§4.10.20.1's candidates
/// for constraint validation): a field not disabled, not read only,
/// not a button that sends nothing, not in a `<datalist>`.
pub fn candidate(node: *const Node) bool {
    if (node.space != tree.NS_HTML) return false;
    switch (tree.tagIn(node)) {
        .input => {
            const t = states.inputType(node);
            if (oneOf(t, &.{ "hidden", "reset", "button" })) return false;
            if (tree.attribute(node, "readonly") != null and !oneOf(t, &.{ "checkbox", "radio", "file", "range", "color", "submit", "image" })) return false;
        },
        .select => {},
        .textarea => if (tree.attribute(node, "readonly") != null) return false,
        .button => {
            // A submit button, which a type it does not know makes too.
            const t = tree.attributeValue(node, "type") orelse "submit";
            if (std.ascii.eqlIgnoreCase(t, "reset") or std.ascii.eqlIgnoreCase(t, "button")) return false;
        },
        else => return false,
    }
    if (states.of(node).disabled) return false;
    var at = node.parent;
    while (at) |a| : (at = a.parent) {
        if (isHtml(a, .datalist)) return false;
    }
    return true;
}

/// Why a field is not valid; none of them for one that is.
pub const Validity = packed struct {
    missing: bool = false,
    type_mismatch: bool = false,
    too_long: bool = false,
    too_short: bool = false,
    underflow: bool = false,
    overflow: bool = false,
    step: bool = false,
    /// A number field's text that is no number.
    bad_input: bool = false,
    /// A value its `pattern` does not match.
    pattern_mismatch: bool = false,

    pub fn valid(v: Validity) bool {
        return !(v.missing or v.type_mismatch or v.too_long or v.too_short or v.underflow or v.overflow or v.step or v.bad_input or v.pattern_mismatch);
    }
};

/// A field's validity, as its constraints judge its value (§4.10.20).
/// `scratch` is room for its value.
pub fn validity(forms: ?*const Forms, node: *const Node, scratch: *List(u8), memory: Memory) Error!Validity {
    var v = Validity{};
    const required = tree.attribute(node, "required") != null;
    if (isHtml(node, .select)) {
        if (!required) return v;
        // A placeholder option chosen is none chosen.
        const chosen = chosenOption(forms, node) orelse {
            v.missing = true;
            return v;
        };
        if (tree.attribute(node, "multiple") == null and fields.displaySize(node) == 1 and chosen == fields.firstOption(node) and chosen.parent == node) {
            try optionValue(chosen, scratch, memory);
            if (scratch.len == 0) v.missing = true;
        }
        return v;
    }
    if (isCheckbox(node)) {
        v.missing = required and !checked(forms, node);
        return v;
    }
    if (isRadio(node)) {
        v.missing = radioGroupRequired(node) and !radioGroupChecked(forms, node);
        return v;
    }
    const t: []const u8 = if (isHtml(node, .input)) states.inputType(node) else "textarea";
    if (oneOf(t, &.{ "submit", "image", "range", "color" }) or isHtml(node, .button)) return v;
    if (mem.eql(u8, t, "number")) if (changed(forms, node)) |typed| {
        v.bad_input = typed.len > 0 and !validFloat(typed);
    };
    try value(forms, node, scratch, memory);
    const text = scratch.items();
    if (required and text.len == 0 and !v.bad_input) v.missing = true;
    if (text.len == 0) return v;
    if (mem.eql(u8, t, "email")) v.type_mismatch = !validEmails(text, tree.attribute(node, "multiple") != null);
    if (mem.eql(u8, t, "url")) v.type_mismatch = !validUrl(text);
    if (oneOf(t, &.{ "text", "search", "url", "tel", "email", "password" })) if (tree.attributeValue(node, "pattern")) |pattern| {
        if (forms) |used| if (used.patterns) |patterns| {
            v.pattern_mismatch = !patternHolds(patterns, pattern, text, mem.eql(u8, t, "email") and tree.attribute(node, "multiple") != null);
        };
    };
    // Lengths count only where the user changed the value.
    // In UTF-16 code units, as Blink counts them (since 1.37).
    if (touched(forms, node) and oneOf(t, &.{ "text", "search", "url", "tel", "email", "password", "textarea" })) {
        const n = fields.codeUnits(text);
        if (attrLength(node, "maxlength")) |most| v.too_long = n > most;
        if (attrLength(node, "minlength")) |least| v.too_short = n < least;
    }
    if (mem.eql(u8, t, "number")) {
        const x = fields.number(text) orelse return v;
        if (attrNumber(node, "min")) |lo| v.underflow = x < lo;
        if (attrNumber(node, "max")) |hi| v.overflow = x > hi;
        if (stepOf(node, 1)) |step| {
            const base = attrNumber(node, "min") orelse attrNumber(node, "value") orelse 0;
            const n = (x - base) / step;
            v.step = @abs(n - @round(n)) > 1e-9;
        }
    }
    return v;
}

/// Whether `text` is what `pattern` asks for: the whole of it, or of each
/// address of a list of them by commas (`multiple`). A pattern that does
/// not compile asks for nothing.
fn patternHolds(patterns: seam.Patterns, pattern: []const u8, text: []const u8, multiple: bool) bool {
    if (!multiple) return patterns.matches(pattern, text) orelse true;
    var it = mem.splitScalar(u8, text, ',');
    while (it.next()) |one| {
        const address = mem.trim(u8, one, " \t\n\r\x0C");
        if (!(patterns.matches(pattern, address) orelse true)) return false;
    }
    return true;
}

fn attrLength(node: *const Node, name: []const u8) ?u32 {
    const text = tree.attributeValue(node, name) orelse return null;
    return fields.nonNegative(text);
}

/// An email address as HTML's valid e-mail address has it, loosely: a
/// local part, an `@`, a domain of labels; with `multiple`, a list of
/// them by commas.
fn validEmails(text: []const u8, multiple: bool) bool {
    if (!multiple) return validEmail(text);
    var it = mem.splitScalar(u8, text, ',');
    while (it.next()) |one| {
        if (!validEmail(mem.trim(u8, one, " \t\n\r\x0C"))) return false;
    }
    return true;
}

fn validEmail(text: []const u8) bool {
    const at = mem.indexOfScalar(u8, text, '@') orelse return false;
    if (at == 0 or at + 1 >= text.len) return false;
    for (text[0..at]) |c| {
        if (!(std.ascii.isAlphanumeric(c) or mem.indexOfScalar(u8, ".!#$%&'*+/=?^_`{|}~-", c) != null)) return false;
    }
    var labels = mem.splitScalar(u8, text[at + 1 ..], '.');
    while (labels.next()) |label| {
        if (label.len == 0 or label.len > 63 or label[0] == '-' or label[label.len - 1] == '-') return false;
        for (label) |c| if (!(std.ascii.isAlphanumeric(c) or c == '-')) return false;
    }
    return true;
}

/// An absolute URL, loosely: a scheme of a letter and letters, digits,
/// `+`, `-` and `.`, a colon, and no white space.
fn validUrl(text: []const u8) bool {
    const colon = mem.indexOfScalar(u8, text, ':') orelse return false;
    if (colon == 0 or !std.ascii.isAlphabetic(text[0])) return false;
    for (text[0..colon]) |c| if (!(std.ascii.isAlphanumeric(c) or c == '+' or c == '-' or c == '.')) return false;
    for (text) |c| if (c == ' ' or c == '\t' or c == '\n') return false;
    return true;
}

/// The radio buttons of a group: those of its form and name in its tree,
/// or it alone where it has no name.
fn sameGroup(a: *const Node, b: *const Node) bool {
    if (a == b) return true;
    if (!isRadio(b)) return false;
    const name = tree.attributeValue(a, "name") orelse return false;
    if (name.len == 0) return false;
    const other = tree.attributeValue(b, "name") orelse return false;
    return mem.eql(u8, name, other) and formOwner(a) == formOwner(b);
}

fn radioGroupChecked(forms: ?*const Forms, node: *const Node) bool {
    const root = tree.rootOf(node);
    var at: ?*const Node = node;
    if (checked(forms, node)) return true;
    at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n != node and sameGroup(node, n) and checked(forms, n)) return true;
    }
    return false;
}

fn radioGroupRequired(node: *const Node) bool {
    if (tree.attribute(node, "required") != null) return true;
    const root = tree.rootOf(node);
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n != node and sameGroup(node, n) and tree.attribute(n, "required") != null and !states.of(n).disabled) return true;
    }
    return false;
}

/// Whether a field's type has a range (`:in-range`, `:out-of-range`):
/// a number field with a `min` or a `max`, a range.
fn hasRange(node: *const Node) bool {
    if (!isHtml(node, .input)) return false;
    const t = states.inputType(node);
    if (mem.eql(u8, t, "range")) return true;
    if (!oneOf(t, &.{ "number", "date", "month", "week", "time", "datetime-local" })) return false;
    return attrNumber(node, "min") != null or attrNumber(node, "max") != null;
}

/// An element's states with what was done to the page's fields: its
/// checkedness, its options, whether its placeholder shows, its
/// validity and the user's, its range.
pub fn adjust(forms: ?*const Forms, node: *const Node, state: *css.ElementState, scratch: *List(u8), memory: Memory) Error!void {
    if (node.space != tree.NS_HTML) return;
    if (forms) |f| if (f.picker == node) {
        state.open = true;
    };
    switch (tree.tagIn(node)) {
        .input => {
            const t = states.inputType(node);
            if (oneOf(t, &.{ "checkbox", "radio" })) {
                state.checked = checked(forms, node);
                if (mem.eql(u8, t, "radio")) state.indeterminate = !radioGroupChecked(forms, node);
            }
            if (state.placeholder_shown or (tree.attribute(node, "placeholder") != null and oneOf(t, &.{ "text", "search", "url", "tel", "email", "password", "number" }))) {
                try value(forms, node, scratch, memory);
                state.placeholder_shown = scratch.len == 0 and tree.attribute(node, "placeholder") != null;
            }
        },
        .textarea => if (tree.attribute(node, "placeholder") != null) {
            try value(forms, node, scratch, memory);
            state.placeholder_shown = scratch.len == 0;
        },
        .option => state.checked = selected(forms, node),
        .form, .fieldset => {
            const invalid = try holdsInvalid(forms, node, scratch, memory);
            state.valid = !invalid;
            state.invalid = invalid;
            return;
        },
        else => {},
    }
    if (!candidate(node)) return;
    const v = try validity(forms, node, scratch, memory);
    state.valid = v.valid();
    state.invalid = !state.valid;
    if (touched(forms, node)) {
        state.user_valid = state.valid;
        state.user_invalid = state.invalid;
    }
    if (hasRange(node)) {
        state.out_of_range = v.underflow or v.overflow;
        state.in_range = !state.out_of_range;
    }
}

/// Whether a form or a fieldset holds a field not valid: a form its
/// own fields, wherever they are; a fieldset those in it.
fn holdsInvalid(forms: ?*const Forms, node: *const Node, scratch: *List(u8), memory: Memory) Error!bool {
    const is_form = isHtml(node, .form);
    const root = if (is_form) tree.rootOf(node) else node;
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind != tree.ELEMENT) continue;
        if (is_form and formOwner(n) != node) continue;
        if (!candidate(n)) continue;
        if (!(try validity(forms, n, scratch, memory)).valid()) return true;
    }
    return false;
}
