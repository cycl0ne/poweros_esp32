// SPDX-License-Identifier: MIT
//! What an element is to the selectors besides its names: its
//! pseudo-classes of state in a page nobody has touched, as HTML's
//! §4.16.3 has them with no script, no user and no address - read from
//! its attributes and where it stands, into the `css.ElementState`
//! css.library matches against: `:link` (`:any-link`), `:checked`,
//! `:default`, `:indeterminate`, `:disabled`, `:enabled`, `:required`,
//! `:optional`, `:read-write` (`:read-only`), `:placeholder-shown`,
//! `:open` and `:defined`. And its directionality, for `:dir()`, and
//! its own language, for `:lang()`.
//!
//! What a user or a script makes - `:hover`, `:focus`, `:target`,
//! `:visited`, `:valid`, `:modal`, `:popover-open`, a video playing - is
//! never set: a `<video>` and an `<audio>` are `:paused`, as one not yet
//! played is (since 1.58; the page's players say otherwise,
//! `page/media.zig`). A form control's owner is the nearest `form` above it, or
//! the one its `form` attribute names: the parser's form pointer, which
//! a misnested table gives a control outside its form, is not kept.
//!
//! The first strong character `dir="auto"` looks for is found by the
//! scripts' ranges - Hebrew, Arabic, Syriac, Thaana, NKo and the others
//! from U+0590 to U+08FF and their presentation forms, and the right to
//! left scripts past U+10800 read from right to left; letters of the
//! other scripts from left to right -, not by Unicode's Bidi_Class,
//! which comes with the bidi of the page's layout.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const tree = @import("tree.zig");
const selects = @import("selects.zig");

const Node = tree.Node;
const isHtml = tree.isHtml;

fn has(node: *const Node, name: []const u8) bool {
    return tree.attribute(node, name) != null;
}

/// An attribute's value is the keyword, in any case.
fn valueIs(node: *const Node, name: []const u8, keyword: []const u8) bool {
    const value = tree.attributeValue(node, name) orelse return false;
    return std.ascii.eqlIgnoreCase(value, keyword);
}

/// The element's states, as `css.Element.state` takes them.
pub fn of(node: *const Node) css.ElementState {
    var state = css.ElementState{};
    if (node.kind != tree.ELEMENT) return state;
    state.defined = isDefined(node);
    if (node.space == tree.NS_SVG) {
        state.link = svgLinkAddress(node) != null;
    }
    if (node.space != tree.NS_HTML) {
        state.read_write = isEditable(node);
        return state;
    }
    switch (tree.tagIn(node)) {
        .a, .area => state.link = has(node, "href"),
        .video, .audio => state.paused = true,
        .input => input(node, &state),
        .button => {
            control(node, &state);
            state.default = isDefaultButton(node);
        },
        .select => {
            control(node, &state);
            required(node, &state, true);
        },
        .textarea => {
            control(node, &state);
            required(node, &state, true);
            state.read_write = !state.disabled and !has(node, "readonly");
            state.placeholder_shown = has(node, "placeholder") and textIsEmpty(node);
        },
        .optgroup => {
            state.disabled = has(node, "disabled");
            state.enabled = !state.disabled;
        },
        .option => {
            state.disabled = has(node, "disabled") or (node.parent != null and isHtml(node.parent.?, .optgroup) and has(node.parent.?, "disabled"));
            state.enabled = !state.disabled;
            state.checked = selects.selectedness(node);
            state.default = has(node, "selected");
        },
        .fieldset => {
            state.disabled = has(node, "disabled") or inDisabledFieldset(node);
            state.enabled = !state.disabled;
        },
        .details, .dialog => state.open = has(node, "open"),
        .progress => state.indeterminate = !has(node, "value"),
        else => {},
    }
    if (!isHtml(node, .input) and !isHtml(node, .textarea)) state.read_write = isEditable(node);
    return state;
}

/// An SVG `<a>`'s address, as Chrome 159 follows it: its `href`, else
/// XLink's (SVG 2's 16.2); null for none, or another element (since
/// 1.62, which follows it and gives it the focus).
pub fn svgLinkAddress(node: *const Node) ?[]const u8 {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_SVG or !mem.eql(u8, tree.nameOf(node), "a")) return null;
    if (tree.attributeValue(node, "href")) |v| return v;
    for (tree.attributesOf(node)) |a| {
        if (a.space == tree.NS_XLINK and mem.eql(u8, mem.span(a.name), "href")) return a.value[0..a.length];
    }
    return null;
}

/// `:disabled` and `:enabled` of a button, an input, a select, a
/// textarea: its own `disabled`, or a disabled fieldset's outside its
/// first legend.
fn control(node: *const Node, state: *css.ElementState) void {
    state.disabled = has(node, "disabled") or inDisabledFieldset(node);
    state.enabled = !state.disabled;
}

fn inDisabledFieldset(node: *const Node) bool {
    var child = node;
    var at = node.parent;
    while (at) |a| : ({
        child = a;
        at = a.parent;
    }) {
        if (!isHtml(a, .fieldset) or !has(a, "disabled")) continue;
        if (child != firstLegend(a)) return true;
    }
    return false;
}

fn firstLegend(fieldset: *const Node) ?*const Node {
    var child = fieldset.first;
    while (child) |c| : (child = c.next) {
        if (isHtml(c, .legend)) return c;
    }
    return null;
}

fn required(node: *const Node, state: *css.ElementState, applies: bool) void {
    if (applies and has(node, "required")) state.required = true else state.optional = true;
}

/// An input's type: its keyword in lower case, `text` for none and for
/// one the standard does not name.
pub fn inputType(node: *const Node) []const u8 {
    const value = tree.attributeValue(node, "type") orelse return "text";
    for (input_types) |t| {
        if (std.ascii.eqlIgnoreCase(value, t)) return t;
    }
    return "text";
}

const input_types = [_][]const u8{ "hidden", "text", "search", "tel", "url", "email", "password", "date", "month", "week", "time", "datetime-local", "number", "range", "color", "checkbox", "radio", "file", "submit", "image", "reset", "button" };

fn typeIn(t: []const u8, comptime list: []const []const u8) bool {
    inline for (list) |one| {
        if (mem.eql(u8, t, one)) return true;
    }
    return false;
}

fn input(node: *const Node, state: *css.ElementState) void {
    const t = inputType(node);
    control(node, state);
    required(node, state, !typeIn(t, &.{ "hidden", "range", "color", "submit", "image", "reset", "button" }));
    if (typeIn(t, &.{ "checkbox", "radio" })) {
        state.checked = has(node, "checked");
        state.default = state.checked;
        if (mem.eql(u8, t, "radio")) state.indeterminate = !radioGroupChecked(node);
    }
    if (typeIn(t, &.{ "submit", "image" })) state.default = isDefaultButton(node);
    const text_like = typeIn(t, &.{ "text", "search", "url", "tel", "email", "password", "number" });
    if (text_like or typeIn(t, &.{ "date", "month", "week", "time", "datetime-local" })) {
        state.read_write = !state.disabled and !has(node, "readonly");
    }
    if (text_like and has(node, "placeholder")) {
        const value = tree.attributeValue(node, "value") orelse "";
        state.placeholder_shown = value.len == 0;
    }
}

fn textIsEmpty(node: *const Node) bool {
    var child = node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == tree.TEXT and c.length > 0) return false;
    }
    return true;
}

/// The form a control belongs to: the one its `form` attribute names,
/// else the nearest above it.
fn formOwner(node: *const Node) ?*const Node {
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

fn isSubmitButton(node: *const Node) bool {
    if (isHtml(node, .button)) {
        const value = tree.attributeValue(node, "type") orelse return true;
        return !std.ascii.eqlIgnoreCase(value, "reset") and !std.ascii.eqlIgnoreCase(value, "button");
    }
    if (isHtml(node, .input)) return typeIn(inputType(node), &.{ "submit", "image" });
    return false;
}

/// Whether the submit button is its form's default: the first submit
/// button in the tree whose form is that form.
fn isDefaultButton(node: *const Node) bool {
    if (!isSubmitButton(node)) return false;
    const form = formOwner(node) orelse return false;
    const root = tree.rootOf(node);
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind == tree.ELEMENT and isSubmitButton(n) and formOwner(n) == form) return n == node;
    }
    return false;
}

/// Whether a radio button's group has one checked: those of its form
/// and name in its tree, or it alone where it has no name.
fn radioGroupChecked(node: *const Node) bool {
    if (has(node, "checked")) return true;
    const name = tree.attributeValue(node, "name") orelse return false;
    if (name.len == 0) return false;
    const form = formOwner(node);
    const root = tree.rootOf(node);
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n == node or !isHtml(n, .input) or !mem.eql(u8, inputType(n), "radio")) continue;
        const other = tree.attributeValue(n, "name") orelse continue;
        if (mem.eql(u8, other, name) and formOwner(n) == form and has(n, "checked")) return true;
    }
    return false;
}

/// Whether text may be edited in it: an HTML element of
/// `contenteditable` true, empty or `plaintext-only`, or inside one, up
/// to one of `false`.
fn isEditable(node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = n.parent) {
        if (n.kind != tree.ELEMENT) return false;
        if (n.space != tree.NS_HTML) continue;
        const value = tree.attributeValue(n, "contenteditable") orelse continue;
        if (value.len == 0 or std.ascii.eqlIgnoreCase(value, "true") or std.ascii.eqlIgnoreCase(value, "plaintext-only")) return true;
        if (std.ascii.eqlIgnoreCase(value, "false")) return false;
    }
    return false;
}

/// `:defined`: every element but an HTML one named as a custom element,
/// or given `is`, which no script has defined.
fn isDefined(node: *const Node) bool {
    if (node.space != tree.NS_HTML) return true;
    if (has(node, "is")) return false;
    return !isCustomElementName(tree.nameOf(node));
}

const reserved_names = [_][]const u8{ "annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph" };

/// A valid custom element name: a lower-case ASCII letter first, a
/// hyphen in it, no ASCII upper-case letter, and none of the names SVG
/// and MathML had.
pub fn isCustomElementName(name: []const u8) bool {
    if (name.len == 0 or name[0] < 'a' or name[0] > 'z') return false;
    if (mem.indexOfScalar(u8, name, '-') == null) return false;
    for (name) |c| {
        if (c >= 0x80) continue;
        if (!(std.ascii.isLower(c) or std.ascii.isDigit(c) or c == '-' or c == '.' or c == '_')) return false;
    }
    for (reserved_names) |r| {
        if (mem.eql(u8, name, r)) return false;
    }
    return true;
}

// --- language and direction -----------------------------------------------------

/// The element's own language: its `xml:lang`, else, on an HTML or an
/// SVG element, its `lang`; null for none.
pub fn languageOf(node: *const Node) ?[*:0]const u8 {
    for (tree.attributesOf(node)) |a| {
        if (a.space == tree.NS_XML and mem.eql(u8, mem.span(a.name), "lang")) return a.value;
    }
    if (node.space != tree.NS_HTML and node.space != tree.NS_SVG) return null;
    const a = tree.attribute(node, "lang") orelse return null;
    return a.value;
}

pub const Direction = enum { none, ltr, rtl };

/// Whether the element is read from right to left (`:dir(rtl)`), as
/// HTML works an element's directionality out: up its parents, and from
/// a shadow root on its host's (an element assigned to a slot takes its
/// host's, not its slot's, as Blink has it).
pub fn isRightToLeft(node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = parentOrHost(n)) {
        if (n.kind != tree.ELEMENT) return false;
        if (n.space != tree.NS_HTML) continue;
        if (valueIs(n, "dir", "ltr")) return false;
        if (valueIs(n, "dir", "rtl")) return true;
        if (valueIs(n, "dir", "auto") or (isHtml(n, .bdi) and !hasValidDir(n))) return autoDirection(n) == .rtl;
        if (isHtml(n, .input) and valueIs(n, "type", "tel")) return false;
    }
    return false;
}

/// A node's parent; for an element at the top of a shadow tree, the
/// tree's host.
fn parentOrHost(node: *const Node) ?*const Node {
    const p = node.parent orelse return null;
    if (p.kind == tree.FRAGMENT) {
        if (p.host) |host| if (host.shadow == p) return host;
    }
    return p;
}

fn hasValidDir(node: *const Node) bool {
    return valueIs(node, "dir", "ltr") or valueIs(node, "dir", "rtl") or valueIs(node, "dir", "auto");
}

/// `dir="auto"`: the first strong character of the element's value - an
/// input's, a textarea's text - or of its text, outside `bdi`, `script`,
/// `style`, `textarea` and what has a `dir` of its own; left to right
/// where there is none.
fn autoDirection(node: *const Node) Direction {
    if (isHtml(node, .input)) return firstStrong(tree.attributeValue(node, "value") orelse "");
    var at = node.first;
    while (at) |n| {
        if (n.kind == tree.TEXT) {
            const found = firstStrong(n.text.?[0..n.length]);
            if (found != .none) return found;
        }
        const skip = n.kind == tree.ELEMENT and !isHtml(node, .textarea) and
            (isHtml(n, .bdi) or isHtml(n, .script) or isHtml(n, .style) or isHtml(n, .textarea) or (n.space == tree.NS_HTML and hasValidDir(n)));
        at = if (skip) tree.nextSkipping(n, node) else tree.nextInTree(n, node);
    }
    return .ltr;
}

pub fn firstStrong(text: []const u8) Direction {
    var view = std.unicode.Utf8View.initUnchecked(text);
    var it = view.iterator();
    while (it.nextCodepoint()) |cp| {
        const d = strong(cp);
        if (d != .none) return d;
    }
    return .none;
}

const Range = struct { u21, u21 };

/// Characters written from right to left (Hebrew, Arabic, Syriac,
/// Thaana, NKo, Samaritan, Mandaic and their presentation forms, the
/// marks of right to left), the digits among them taken out below.
const right_to_left = [_]Range{
    .{ 0x05BE, 0x05BE }, .{ 0x05C0, 0x05C0 }, .{ 0x05C3, 0x05C3 },   .{ 0x05C6, 0x05C6 },
    .{ 0x05D0, 0x05FF }, .{ 0x0608, 0x0608 }, .{ 0x060B, 0x060B },   .{ 0x060D, 0x060D },
    .{ 0x061B, 0x064A }, .{ 0x066D, 0x066F }, .{ 0x0671, 0x06D5 },   .{ 0x06E5, 0x06E6 },
    .{ 0x06EE, 0x06EF }, .{ 0x06FA, 0x0710 }, .{ 0x0712, 0x072F },   .{ 0x074D, 0x07A5 },
    .{ 0x07B1, 0x07EA }, .{ 0x07F4, 0x0815 }, .{ 0x081A, 0x081A },   .{ 0x0824, 0x0824 },
    .{ 0x0828, 0x0828 }, .{ 0x0830, 0x0858 }, .{ 0x085E, 0x0897 },   .{ 0x08A0, 0x08C9 },
    .{ 0x200F, 0x200F }, .{ 0xFB1D, 0xFB1D }, .{ 0xFB1F, 0xFB28 },   .{ 0xFB2A, 0xFDCF },
    .{ 0xFDF0, 0xFDFC }, .{ 0xFE70, 0xFEFE }, .{ 0x10800, 0x10FFF }, .{ 0x1E800, 0x1EFFF },
};

/// Letters of the scripts written from left to right, by their blocks.
const left_to_right = [_]Range{
    .{ 0x00AA, 0x00AA },   .{ 0x00B5, 0x00B5 }, .{ 0x00BA, 0x00BA },   .{ 0x00C0, 0x00D6 },
    .{ 0x00D8, 0x00F6 },   .{ 0x00F8, 0x02B8 }, .{ 0x0370, 0x0373 },   .{ 0x0376, 0x037D },
    .{ 0x037F, 0x0383 },   .{ 0x0386, 0x0386 }, .{ 0x0388, 0x03F5 },   .{ 0x03F7, 0x0482 },
    .{ 0x048A, 0x0589 },   .{ 0x0903, 0x0939 }, .{ 0x093B, 0x0940 },   .{ 0x0949, 0x094C },
    .{ 0x094E, 0x0950 },   .{ 0x0958, 0x0961 }, .{ 0x0964, 0x0980 },   .{ 0x0982, 0x0DFF },
    .{ 0x0E01, 0x0E30 },   .{ 0x0E32, 0x0E33 }, .{ 0x0E40, 0x0E46 },   .{ 0x0E4F, 0x0FFF },
    .{ 0x1000, 0x135C },   .{ 0x1360, 0x167F }, .{ 0x1681, 0x169A },   .{ 0x16A0, 0x1711 },
    .{ 0x1780, 0x17B3 },   .{ 0x1800, 0x18FF }, .{ 0x1900, 0x1AFF },   .{ 0x1B04, 0x1FBC },
    .{ 0x1FBE, 0x1FBE },   .{ 0x1FC2, 0x1FCC }, .{ 0x1FD0, 0x1FDB },   .{ 0x1FE0, 0x1FEC },
    .{ 0x1FF2, 0x1FFC },   .{ 0x200E, 0x200E }, .{ 0x2071, 0x2071 },   .{ 0x207F, 0x207F },
    .{ 0x2090, 0x209C },   .{ 0x2102, 0x2102 }, .{ 0x2107, 0x2107 },   .{ 0x210A, 0x2113 },
    .{ 0x2115, 0x2115 },   .{ 0x2119, 0x211D }, .{ 0x2124, 0x2124 },   .{ 0x2126, 0x2126 },
    .{ 0x2128, 0x2128 },   .{ 0x212A, 0x212D }, .{ 0x212F, 0x2139 },   .{ 0x213C, 0x213F },
    .{ 0x2145, 0x2149 },   .{ 0x214E, 0x214F }, .{ 0x2160, 0x2188 },   .{ 0x2C00, 0x2CE4 },
    .{ 0x2CEB, 0x2CEE },   .{ 0x2D00, 0x2D7F }, .{ 0x2D80, 0x2DDE },   .{ 0x3005, 0x3007 },
    .{ 0x3021, 0x3029 },   .{ 0x3031, 0x3035 }, .{ 0x3038, 0x303C },   .{ 0x3041, 0x3096 },
    .{ 0x309D, 0x309F },   .{ 0x30A1, 0x30FA }, .{ 0x30FC, 0x31BF },   .{ 0x31F0, 0x321C },
    .{ 0x3260, 0x327B },   .{ 0x327F, 0x32B0 }, .{ 0x32C0, 0x32CB },   .{ 0x32D0, 0x3376 },
    .{ 0x337B, 0x33DD },   .{ 0x33E0, 0x33FE }, .{ 0x3400, 0x4DBF },   .{ 0x4E00, 0xA48C },
    .{ 0xA4D0, 0xA60C },   .{ 0xA610, 0xA66E }, .{ 0xA680, 0xA69D },   .{ 0xA6A0, 0xA6EF },
    .{ 0xA722, 0xA787 },   .{ 0xA789, 0xA801 }, .{ 0xA803, 0xA805 },   .{ 0xA807, 0xA80A },
    .{ 0xA80C, 0xA824 },   .{ 0xA827, 0xA827 }, .{ 0xA830, 0xA837 },   .{ 0xA840, 0xA873 },
    .{ 0xA880, 0xA8C3 },   .{ 0xA8CE, 0xA8D9 }, .{ 0xA8F2, 0xA8FE },   .{ 0xA900, 0xA925 },
    .{ 0xA92E, 0xA946 },   .{ 0xA952, 0xA97C }, .{ 0xA983, 0xA9B2 },   .{ 0xA9B4, 0xA9B5 },
    .{ 0xA9BA, 0xA9BB },   .{ 0xA9BE, 0xA9E4 }, .{ 0xA9E6, 0xAA28 },   .{ 0xAA2F, 0xAA30 },
    .{ 0xAA33, 0xAA34 },   .{ 0xAA40, 0xAA42 }, .{ 0xAA44, 0xAA4B },   .{ 0xAA4D, 0xAAAF },
    .{ 0xAAB1, 0xAAB1 },   .{ 0xAAB5, 0xAAB6 }, .{ 0xAAB9, 0xAABD },   .{ 0xAAC0, 0xAAC0 },
    .{ 0xAAC2, 0xAAEB },   .{ 0xAAEE, 0xAAF5 }, .{ 0xAB01, 0xABE4 },   .{ 0xABE6, 0xABE7 },
    .{ 0xABE9, 0xABEC },   .{ 0xABF0, 0xD7FF }, .{ 0xF900, 0xFB17 },   .{ 0xFF21, 0xFF3A },
    .{ 0xFF41, 0xFF5A },   .{ 0xFF66, 0xFFDC }, .{ 0x10000, 0x107FF }, .{ 0x11000, 0x1E7FF },
    .{ 0x20000, 0x3FFFF },
};

fn inRanges(cp: u21, ranges: []const Range) bool {
    var low: usize = 0;
    var high = ranges.len;
    while (low < high) {
        const middle = (low + high) / 2;
        const r = ranges[middle];
        if (cp < r[0]) {
            high = middle;
        } else if (cp > r[1]) {
            low = middle + 1;
        } else return true;
    }
    return false;
}

fn strong(cp: u21) Direction {
    if (cp < 0x80) return if (std.ascii.isAlphabetic(@intCast(cp))) .ltr else .none;
    if (inRanges(cp, &right_to_left)) return .rtl;
    if (inRanges(cp, &left_to_right)) return .ltr;
    return .none;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const memory_mod = @import("memory.zig");
const parse = @import("parse.zig");

/// The states of each element with an id, `id:` and the names of those
/// set, a line each.
fn expectStates(page: []const u8, expected: []const u8) !void {
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    const root = parsed.doc.public.node;
    var at = root.first;
    while (at) |n| : (at = tree.nextInTree(n, root)) {
        if (n.kind != tree.ELEMENT) continue;
        const id = tree.attributeValue(n, "id") orelse continue;
        try out.print(testing.allocator, "{s}:", .{id});
        const state = of(n);
        inline for (@typeInfo(css.ElementState).@"struct".fields) |f| {
            if (f.type == bool and !comptime mem.eql(u8, f.name, "defined")) {
                if (@field(state, f.name)) try out.print(testing.allocator, " {s}", .{f.name});
            }
        }
        if (!state.defined) try out.appendSlice(testing.allocator, " undefined");
        if (isRightToLeft(n)) try out.appendSlice(testing.allocator, " rtl");
        try out.append(testing.allocator, '\n');
    }
    try testing.expectEqualStrings(expected, out.items);
}

test "a page's states, read from its attributes and where its elements stand" {
    try expectStates(
        \\<a id=a1 href=x></a><a id=a2></a>
        \\<form id=f><input id=i1><input id=i2 type=CHECKBOX checked required><input id=i3 type=hidden required>
        \\<input id=i4 placeholder=p><input id=i5 placeholder=p value=v readonly><input id=i6 type=submit><input id=i7 type=submit>
        \\<input id=r1 type=radio name=g><input id=r2 type=radio name=g checked><input id=r3 type=radio name=h></form>
        \\<button id=b1 form=f></button>
        \\<fieldset id=fs disabled><legend><input id=l1></legend><input id=l2><fieldset id=fs2><input id=l3></fieldset></fieldset>
        \\<select id=s><option id=o1>a<optgroup disabled><option id=o2>b</optgroup><option id=o3 disabled>c</select>
        \\<select id=m multiple><option id=o4>a<option id=o5 selected>b</select>
        \\<textarea id=t placeholder=p></textarea><textarea id=t2 disabled>x</textarea>
        \\<details id=d open></details><progress id=p></progress><progress id=p2 value=1></progress>
        \\<div id=e contenteditable><span id=e2></span><span id=e3 contenteditable=false></span></div>
        \\<my-element id=c></my-element><button id=c2 is=my-button></button><svg><a id=sa href=x></a></svg>
    ,
        \\a1: link
        \\a2:
        \\f:
        \\i1: enabled optional read_write
        \\i2: checked default enabled required
        \\i3: enabled optional
        \\i4: enabled optional read_write placeholder_shown
        \\i5: enabled optional
        \\i6: default enabled optional
        \\i7: enabled optional
        \\r1: enabled optional
        \\r2: checked default enabled optional
        \\r3: indeterminate enabled optional
        \\b1: enabled
        \\fs: disabled
        \\l1: enabled optional read_write
        \\l2: disabled optional
        \\fs2: disabled
        \\l3: disabled optional
        \\s: enabled optional
        \\o1: checked enabled
        \\o2: disabled
        \\o3: disabled
        \\m: enabled optional
        \\o4: enabled
        \\o5: checked default enabled
        \\t: enabled optional read_write placeholder_shown
        \\t2: disabled optional
        \\d: open
        \\p: indeterminate
        \\p2:
        \\e: read_write
        \\e2: read_write
        \\e3:
        \\c: undefined
        \\c2: enabled undefined
        \\sa: link
        \\
    );
}

test "directions as HTML works them out, and languages" {
    try expectStates(
        \\<div id=a dir=rtl><p id=b>x<span id=c dir=LTR>y</span></p></div>
        \\<p id=d dir=auto>12 <b dir=ltr>abc</b> <span>&#x5D0;</span></p><p id=e dir=auto>123</p>
        \\<bdi id=f>&#x627;</bdi><input id=g dir=auto value="&#x5D0;"><input id=h dir=rtl type=tel>
    ,
        \\a: rtl
        \\b: rtl
        \\c:
        \\d: rtl
        \\e:
        \\f: rtl
        \\g: enabled optional read_write rtl
        \\h: enabled optional read_write rtl
        \\
    );
    const parsed = try parse.parse(memory_mod.test_memory, "<p id=a lang=de><svg id=b lang=fr></svg><math id=c lang=x></math></p>", .{});
    defer parsed.doc.destroy();
    const root = parsed.doc.public.node;
    try testing.expectEqualStrings("de", mem.span(languageOf(tree.findId(root, "a").?).?));
    try testing.expectEqualStrings("fr", mem.span(languageOf(tree.findId(root, "b").?).?));
    try testing.expect(languageOf(tree.findId(root, "c").?) == null);
    const xml = try parse.parse(memory_mod.test_memory, "<a xml:lang='en' lang='de'/>", .{ .xml = true });
    defer xml.doc.destroy();
    try testing.expectEqualStrings("en", mem.span(languageOf(xml.doc.public.root.?).?));
    try testing.expect(isCustomElementName("x-y"));
    try testing.expect(!isCustomElementName("font-face"));
    try testing.expect(!isCustomElementName("X-y"));
    try testing.expect(!isCustomElementName("xy"));
}
