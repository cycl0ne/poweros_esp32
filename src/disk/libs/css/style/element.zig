// SPDX-License-Identifier: MIT
//! An element as the cascade is told of it - what `css.Element` holds,
//! read by the selectors (`selectors.zig`) and the cascade.
//!
//! A caller walks its tree and hands each element over as it enters it:
//! its name, namespace, id, classes and attributes; its place among its
//! siblings; its state. The cascade keeps the open elements above it and
//! the siblings before it, so a selector is matched without calling back
//! into the caller's tree. What only a look ahead could tell - `:has()`,
//! `:nth-last-child(... of S)` - a first walk works out and leaves in
//! `marks`, which the caller keeps on its node and hands back in the
//! second walk (the plan's §3.3).

const std = @import("std");
const css = @import("sdk").css;

pub const Attribute = struct {
    /// The attribute's local name; in lower case for an HTML element.
    name: []const u8,
    /// Its namespace's address; empty for none (most attributes).
    namespace: []const u8 = "",
    value: []const u8,
};

pub const Direction = enum(u8) { ltr, rtl };

/// The states selectors ask about, as the caller knows them. `:visited`
/// matches a link with `visited` only while the cascade works out its
/// visited colours (1.48, `MatchContext.visited`): what else a page
/// can see stays as if no link were visited.
pub const State = packed struct(u64) {
    /// An `<a>`, `<area>` or `<link>` with an address (`:link`, `:any-link`).
    link: bool = false,
    hover: bool = false,
    active: bool = false,
    focus: bool = false,
    focus_visible: bool = false,
    focus_within: bool = false,
    target: bool = false,
    target_within: bool = false,
    checked: bool = false,
    indeterminate: bool = false,
    default: bool = false,
    disabled: bool = false,
    /// A form control that can be disabled and is not.
    enabled: bool = false,
    required: bool = false,
    optional: bool = false,
    valid: bool = false,
    invalid: bool = false,
    user_valid: bool = false,
    user_invalid: bool = false,
    in_range: bool = false,
    out_of_range: bool = false,
    read_write: bool = false,
    placeholder_shown: bool = false,
    autofill: bool = false,
    open: bool = false,
    modal: bool = false,
    popover_open: bool = false,
    fullscreen: bool = false,
    picture_in_picture: bool = false,
    playing: bool = false,
    paused: bool = false,
    seeking: bool = false,
    buffering: bool = false,
    stalled: bool = false,
    muted: bool = false,
    volume_locked: bool = false,
    /// A custom element that is defined, or any element that is not a
    /// custom one (`:defined`).
    defined: bool = true,
    /// Not read: `:host` matches a shadow host by its place, the top of
    /// a tree whose `featureless_host` is set (row 19).
    host: bool = false,
    /// A node of a WebVTT cue whose time the film has passed (`:past`),
    /// or has yet to reach (`:future`); neither for any other element
    /// (row 21).
    past: bool = false,
    future: bool = false,
    /// A scroll marker whose target is the one scrolled to
    /// (`:target-current`, 1.47): the element a marker is asked of while
    /// its marker is, or a link of a `scroll-target-group: auto`.
    target_current: bool = false,
    /// A visited link (1.48): `:visited` in the visited pass.
    visited: bool = false,
    /// The scroll bar part asked for (1.49): its pseudo-classes
    /// `:horizontal` .. `:corner-present`, read in `pseudo_state` only.
    bar_horizontal: bool = false,
    bar_vertical: bool = false,
    bar_decrement: bool = false,
    bar_increment: bool = false,
    bar_start: bool = false,
    bar_end: bool = false,
    bar_double_button: bool = false,
    bar_single_button: bool = false,
    bar_no_button: bool = false,
    bar_corner_present: bool = false,
    _: u12 = 0,
};

pub const Element = struct {
    /// The local name; in lower case for an HTML element in an HTML
    /// document, whose name selectors match in any case.
    name: []const u8,
    /// The namespace's address: HTML's, SVG's, MathML's, or empty.
    namespace: []const u8 = html_namespace,
    /// An HTML element in an HTML document: its name and its attributes'
    /// names are matched in any case, and the values of some attributes
    /// too (Selectors 4's list for `[type=...]` and the like).
    html: bool = true,
    id: []const u8 = "",
    classes: []const []const u8 = &.{},
    attributes: []const Attribute = &.{},
    /// The language its `lang` (or `xml:lang`) gives it; null when it
    /// has none of its own, and the one it is in is its parent's.
    lang: ?[]const u8 = null,
    /// The language it is in where it has none of its own, as the cascade
    /// worked it out from the elements above it: its parent's in its own
    /// tree, its host's at the top of a shadow tree (row 19); null where
    /// that is not known and `:lang()` asks the elements above it in the
    /// tree the selectors read.
    inherited_lang: ?[]const u8 = null,
    /// Its directionality, as HTML works it out (`:dir()`).
    direction: Direction = .ltr,
    state: State = .{},
    /// The states of the scroll marker or button asked for while it is
    /// (`scrollPseudoMatched`, 1.47): what a state after the
    /// pseudo-element asks - `::scroll-marker:hover` -, `state` staying
    /// the element's own for what is before it.
    pseudo_state: State = .{},
    /// `:state()`'s names (a custom element's custom states).
    custom_states: []const []const u8 = &.{},
    /// The document's element (`:root`).
    root: bool = false,
    /// No children but comments and processing instructions (`:empty`).
    empty: bool = false,
    /// Its place among its parent's elements, from 1, and how many there
    /// are; and among those of its name and namespace.
    index: u32 = 1,
    count: u32 = 1,
    type_index: u32 = 1,
    type_count: u32 = 1,
    /// What the first walk left for the second: a bit for each of the
    /// sheets' look-ahead questions (`:has()`'s arguments,
    /// `:nth-last-child(... of S)`), as the cascade numbers them. The
    /// caller keeps `CascadeMarkWords` words on each node, zeroed before
    /// the first walk; the cascade sets bits in them during the first
    /// walk and reads them in the second. Null on a walk that needs
    /// none.
    marks: ?[*]u32 = null,
    /// A `<select>` whose own `appearance` computes to `base-select`, or
    /// an element inside one (1.47): what the system's sheet's
    /// `:-internal-base-select` matches. The cascade works it out as it
    /// styles the element - the select's own style twice -, not the
    /// caller.
    base_select: bool = false,

    pub fn attribute(element: *const Element, name: []const u8, namespace: ?[]const u8) ?*const Attribute {
        for (element.attributes) |*a| {
            if (namespace) |ns| if (!std.mem.eql(u8, a.namespace, ns)) continue;
            const same = if (element.html) std.ascii.eqlIgnoreCase(a.name, name) else std.mem.eql(u8, a.name, name);
            if (same) return a;
        }
        return null;
    }

    pub fn hasClass(element: *const Element, name: []const u8, quirks: bool) bool {
        for (element.classes) |class| {
            if (if (quirks) std.ascii.eqlIgnoreCase(class, name) else std.mem.eql(u8, class, name)) return true;
        }
        return false;
    }

    pub fn mark(element: *const Element, bit: u32) bool {
        const words = element.marks orelse return false;
        return words[bit / 32] & (@as(u32, 1) << @intCast(bit % 32)) != 0;
    }

    pub fn setMark(element: *const Element, bit: u32) void {
        const words = element.marks orelse return;
        words[bit / 32] |= @as(u32, 1) << @intCast(bit % 32);
    }
};

/// The script of the language `lang`, a BCP 47 tag, that Chrome picks a
/// generic family by (`css.FontMetrics.script`, 1.37): `ja`, `ko` and
/// `zh` - traditional for `Hant` and the regions TW, HK and MO,
/// simplified else -, a script subtag deciding where there is one.
pub fn scriptOfLanguage(lang: []const u8) css.FontScript {
    var parts = std.mem.tokenizeAny(u8, lang, "-_");
    const primary = parts.next() orelse return .none;
    var script: ?[]const u8 = null;
    var region: ?[]const u8 = null;
    // BCP 47: extended language subtags of three letters, a script of
    // four, a region of two letters or three digits.
    while (parts.next()) |part| {
        if (part.len == 4 and script == null and region == null) {
            script = part;
        } else if (region == null and (part.len == 2 or (part.len == 3 and std.ascii.isDigit(part[0])))) {
            region = part;
        } else if (part.len > 4 or part.len == 1) {
            break;
        }
    }
    const eq = std.ascii.eqlIgnoreCase;
    if (script) |s| {
        if (eq(s, "jpan") or eq(s, "hira") or eq(s, "kana") or eq(s, "hrkt")) return .ja;
        if (eq(s, "kore") or eq(s, "hang")) return .ko;
        if (eq(s, "hans")) return .zh_hans;
        if (eq(s, "hant")) return .zh_hant;
        if (!eq(s, "hani")) return .none;
    }
    if (eq(primary, "ja")) return .ja;
    if (eq(primary, "ko")) return .ko;
    if (eq(primary, "zh")) {
        if (region) |r| {
            if (eq(r, "tw") or eq(r, "hk") or eq(r, "mo")) return .zh_hant;
        }
        return .zh_hans;
    }
    return .none;
}

pub const html_namespace = "http://www.w3.org/1999/xhtml";
pub const svg_namespace = "http://www.w3.org/2000/svg";
pub const mathml_namespace = "http://www.w3.org/1998/Math/MathML";

/// Where an element stands in the walk: the open elements from the root
/// down, and before each the siblings already walked. The cascade keeps
/// it; selectors read it.
pub const Tree = struct {
    /// The open elements, the root first; the last is the one entered
    /// last (the one being styled).
    open: []const *const Element,
    /// For each open element, its siblings before it, the first first.
    before: []const []const *const Element,
    /// The document is in quirks mode: classes and ids in any case.
    quirks: bool = false,
    /// The language of a document whose root says none (a `Content-
    /// Language` the caller was told of); empty when unknown.
    document_lang: []const u8 = "",
    /// `open[0]` is a shadow host as the rules of its shadow tree see it
    /// (CSS Scoping 1 §3.1, row 19): featureless - no name, id, class nor
    /// attribute, no siblings, nothing above it -, matched by `:host`,
    /// `:host()`, `:host-context()`, `:scope`, `:has()` of its shadow
    /// tree, and `:is()` and `:where()` of those.
    featureless_host: bool = false,
    /// What `:host()` and `:host-context()` ask of that host; null where
    /// nothing is known of it but what `open[0]` holds.
    host: ?*const Host = null,
};

/// A shadow host as `:host()` and `:host-context()` see it (row 19).
pub const Host = struct {
    /// The host in its own tree, its last open element: what `:host()`'s
    /// compound is matched in; null where it is not known.
    tree: ?*const Tree = null,
    /// The host and the elements above it in the flat tree, the root
    /// first, the host last: what `:host-context()` looks at.
    flat: []const *const Element = &.{},
    /// As many empty lists as `flat` has elements: the siblings each of
    /// them is seen with.
    none_before: []const []const *const Element = &.{},
};

/// A place in the tree: an open element (`sibling` null) or one of the
/// siblings before it.
pub const Place = struct {
    depth: u32,
    sibling: ?u32 = null,

    pub fn element(place: Place, tree: *const Tree) *const Element {
        if (place.sibling) |i| return tree.before[place.depth][i];
        return tree.open[place.depth];
    }

    /// The element's parent: the open element above (a sibling's parent
    /// is the same as the element's).
    pub fn parent(place: Place) ?Place {
        if (place.depth == 0) return null;
        return .{ .depth = place.depth - 1 };
    }

    /// The sibling just before.
    pub fn previous(place: Place, tree: *const Tree) ?Place {
        const at = place.sibling orelse tree.before[place.depth].len;
        if (at == 0) return null;
        return .{ .depth = place.depth, .sibling = @intCast(at - 1) };
    }
};

test "a place's parent and siblings" {
    const a = Element{ .name = "a" };
    const b = Element{ .name = "b" };
    const c = Element{ .name = "c" };
    const d = Element{ .name = "d" };
    const open = [_]*const Element{ &a, &d };
    const none = [_]*const Element{};
    const siblings = [_]*const Element{ &b, &c };
    const before = [_][]const *const Element{ &none, &siblings };
    const tree = Tree{ .open = &open, .before = &before };
    const here = Place{ .depth = 1 };
    try std.testing.expectEqualStrings("d", here.element(&tree).name);
    const prev = here.previous(&tree).?;
    try std.testing.expectEqualStrings("c", prev.element(&tree).name);
    try std.testing.expectEqualStrings("b", prev.previous(&tree).?.element(&tree).name);
    try std.testing.expectEqual(null, prev.previous(&tree).?.previous(&tree));
    try std.testing.expectEqualStrings("a", prev.parent().?.element(&tree).name);
}
