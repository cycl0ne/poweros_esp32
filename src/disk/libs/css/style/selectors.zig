// SPDX-License-Identifier: MIT
//! Selectors: what a style rule's prelude, `@scope`'s, `querySelector()`
//! and `@supports selector()` read - Selectors 4 as every browser has
//! it (the plan's §3.3) - and how an element is matched against them.
//!
//! **A list is one block.** `parse` (`selectors_parse.zig`) reads a list
//! of selectors from component values into one allocation: the simple
//! selectors, the compounds they make, the complex selectors those make
//! and the names they hold, the lists `:is()` and its kin hold too. Each
//! selector's specificity is worked out as it is read, and a list is
//! written back as CSSOM's `selectorText` writes it (`serialize`).
//!
//! **Matching runs right to left** (`selectors_match.zig`): the
//! subject's compound first, then the compounds on its left among the
//! ancestors and earlier siblings the cascade keeps (`element.Tree`),
//! backtracking as browsers do and giving up where no other try could
//! match. What only a look ahead could tell - `:has()`,
//! `:nth-last-child(... of S)` - a first walk leaves in marks
//! (`Registry`); a counting Bloom filter of the ancestors' names, ids
//! and classes (`Bloom`) passes over most rules without matching them.
//!
//! **Nesting.** In a style rule nested in another, `&` is the outer
//! rule's selectors (`ParseContext.parent`), and a selector that starts
//! with a combinator or holds no `&` gets one put in front, as CSS
//! Nesting writes it back. In the rules of `@scope`, a selector holding
//! neither `&` nor `:scope` is relative to `:scope` instead, and is kept
//! as written.

const std = @import("std");
const Writer = std.Io.Writer;
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const syntax = @import("syntax.zig");
const serialize_zig = @import("serialize.zig");
const reading = @import("selectors_parse.zig");
const matching = @import("selectors_match.zig");

pub const Error = error{OutOfMemory};
pub const WriteError = serialize_zig.Error;

pub const parse = reading.parse;
pub const MatchContext = matching.MatchContext;
pub const Target = matching.Target;
pub const Part = matching.Part;
pub const Pseudo = matching.Pseudo;
pub const Registry = matching.Registry;
pub const Bloom = matching.Bloom;
pub const matches = matching.matches;
pub const matchesSelector = matching.matchesSelector;
pub const inScope = matching.inScope;
pub const stateOf = matching.stateOf;

// --- specificity -------------------------------------------------------------------

/// A selector's specificity (A, B, C) as one number that sorts as the
/// three do: A << 20 | B << 10 | C, each kept at 1023 at most.
pub const Specificity = u32;

pub const one_id: Specificity = 1 << 20;
pub const one_class: Specificity = 1 << 10;
pub const one_type: Specificity = 1;

pub fn specificity(a: u32, b: u32, c: u32) Specificity {
    return @as(u32, @min(a, 1023)) << 20 | @as(u32, @min(b, 1023)) << 10 | @min(c, 1023);
}

/// The three counts.
pub fn specificityParts(s: Specificity) [3]u32 {
    return .{ s >> 20, (s >> 10) & 1023, s & 1023 };
}

/// Two specificities added, each count on its own.
pub fn addSpecificity(x: Specificity, y: Specificity) Specificity {
    const a = specificityParts(x);
    const b = specificityParts(y);
    return specificity(a[0] + b[0], a[1] + b[1], a[2] + b[2]);
}

// --- what a list holds -------------------------------------------------------------

/// A piece of a list's text: a name, a value.
pub const Piece = struct { start: u32 = 0, len: u32 = 0 };

/// A run of a list's simple selectors, compounds or complex selectors.
pub const Span = struct { first: u32 = 0, count: u32 = 0 };

pub const Combinator = enum(u8) {
    /// Before the leftmost compound of a selector that is not relative.
    none,
    descendant,
    child,
    next_sibling,
    later_sibling,
};

/// A type, universal or attribute selector's namespace.
pub const Namespace = struct {
    pub const Kind = enum(u8) {
        /// An element or attribute in any namespace.
        any,
        /// In none.
        none,
        /// In `url`'s.
        url,
    };
    pub const Written = enum(u8) {
        /// No prefix: the default namespace for a type selector (any
        /// when none is declared), none for an attribute.
        nothing,
        /// `*|`.
        any,
        /// `|`.
        none,
        /// `prefix|`.
        prefix,
    };
    kind: Kind = .any,
    written: Written = .nothing,
    prefix: Piece = .{},
    url: Piece = .{},
};

pub const Simple = union(enum) {
    /// `E`, `ns|E`.
    type: Type,
    /// `*`, `ns|*`.
    universal: Namespace,
    /// `#id`.
    id: Piece,
    /// `.class`.
    class: Piece,
    /// `[att]`, `[att=value i]`.
    attribute: Attribute,
    pseudo_class: PseudoClassSelector,
    pseudo_element: PseudoElementSelector,
    /// `&`: the outer rule's selectors, or `:where(:scope)` where there
    /// is none.
    nesting,
};

pub const Type = struct {
    /// As written; matched in any case against an HTML element.
    name: Piece,
    namespace: Namespace = .{},
};

pub const Attribute = struct {
    /// As written; matched in any case against an HTML element's.
    name: Piece,
    namespace: Namespace = .{ .kind = .none },
    operator: Operator = .exists,
    case: Case = .default,
    value: Piece = .{},
};

pub const Operator = enum(u8) {
    /// `[att]`.
    exists,
    /// `=`.
    equals,
    /// `~=`: one of its white-space-separated words.
    includes,
    /// `|=`: the value, or the value and a `-` first.
    dash,
    /// `^=`.
    prefix,
    /// `$=`.
    suffix,
    /// `*=`.
    substring,
};

pub const Case = enum(u8) {
    /// As HTML says: in any case for some attributes of HTML elements
    /// (`type`, `lang`, `dir`, ...), else as written.
    default,
    /// `i`.
    insensitive,
    /// `s`.
    sensitive,
};

pub const PseudoClassSelector = struct {
    class: PseudoClass,
    /// The nth- ones' An+B.
    a: i32 = 0,
    b: i32 = 0,
    /// The selectors it holds: `:is()`'s and its kin's, `:nth-child()`'s
    /// and `:nth-last-child()`'s `of S`, `:host()`'s.
    list: Span = .{},
    /// The names it holds (`Names`): `:lang()`'s ranges, `:dir()`'s,
    /// `:state()`'s, `:active-view-transition-type()`'s.
    names: Piece = .{},
    /// `:has()`'s and `:nth-last-child(... of S)`'s number among the
    /// list's look-ahead questions (`Registry`).
    question: u32 = 0,
};

pub const PseudoElementSelector = struct {
    element: PseudoElement,
    /// Written with one colon (`:before`); written back with two.
    legacy: bool = false,
    /// Written as a function: `::cue()`, not `::cue`.
    function: bool = false,
    /// Written with its `-webkit-` name (`::-webkit-input-placeholder`,
    /// 1.44); written back so.
    webkit: bool = false,
    /// The names it holds (`Names`): `::part()`'s, `::highlight()`'s, a
    /// view transition's name (`*` for any) and its classes.
    names: Piece = .{},
    /// `::slotted()`'s and `::cue()`'s selectors.
    list: Span = .{},
    /// `::scroll-button()`'s name (1.47): a logical one stands in
    /// `element`; `*` and the physical ones are filed for all four.
    button: ScrollButton = .logical,
};

/// What `::scroll-button()` names beside its element (1.47): its own
/// logical button, all four (`*`), or a physical side mapped to one
/// under the scroll container's writing mode and direction.
pub const ScrollButton = enum(u8) {
    logical,
    any,
    up,
    down,
    left,
    right,

    /// The logical button a physical side is for a container in
    /// `writing` (`css.WritingMode`'s number) and `rtl`.
    pub fn logicalOf(side: ScrollButton, writing: u8, rtl: bool) PseudoElement {
        // horizontal-tb 0, vertical-rl 1, vertical-lr 2, sideways-rl 3,
        // sideways-lr 4.
        const vertical = writing != 0;
        // Which physical side the block and inline axes start at.
        const block_start: ScrollButton = if (!vertical) .up else if (writing == 2 or writing == 4) .left else .right;
        const inline_start: ScrollButton = if (!vertical)
            (if (rtl) .right else .left)
        else if (writing == 4)
            (if (rtl) .up else .down)
        else
            (if (rtl) .down else .up);
        if (side == block_start) return .scroll_button_block_start;
        if (side == inline_start) return .scroll_button_inline_start;
        if (side == opposite(block_start)) return .scroll_button_block_end;
        return .scroll_button_inline_end;
    }

    fn opposite(side: ScrollButton) ScrollButton {
        return switch (side) {
            .up => .down,
            .down => .up,
            .left => .right,
            .right => .left,
            else => side,
        };
    }
};

/// How a pseudo-class or pseudo-element is written.
pub const Form = enum { name, function, either };

pub const PseudoClass = enum(u8) {
    // Logical and relational.
    is,
    where,
    not,
    has,
    // Tree-structural.
    root,
    empty,
    first_child,
    last_child,
    only_child,
    first_of_type,
    last_of_type,
    only_of_type,
    nth_child,
    nth_last_child,
    nth_of_type,
    nth_last_of_type,
    scope,
    // Linguistic.
    lang,
    dir,
    // Location.
    link,
    any_link,
    visited,
    target,
    target_within,
    // User action.
    hover,
    active,
    focus,
    focus_visible,
    focus_within,
    // Input.
    enabled,
    disabled,
    read_only,
    read_write,
    placeholder_shown,
    autofill,
    webkit_autofill,
    default,
    checked,
    indeterminate,
    valid,
    invalid,
    in_range,
    out_of_range,
    required,
    optional,
    user_valid,
    user_invalid,
    // Elements' states.
    defined,
    modal,
    popover_open,
    open,
    fullscreen,
    picture_in_picture,
    playing,
    paused,
    seeking,
    buffering,
    stalled,
    muted,
    volume_locked,
    // WebVTT cues' nodes (row 21).
    past,
    future,
    // Shadow trees and custom elements.
    host,
    /// `:host-context()`, as Blink has it (1.25).
    host_context,
    state,
    // View transitions: read, never matched (row 1*).
    active_view_transition,
    active_view_transition_type,
    // WebKit's that Chrome 159 reads (1.44): `:-webkit-any()`, `:is()`
    // of compounds with a class's specificity; `:-webkit-any-link` and
    // `:-webkit-full-screen` the standard's; the others never matched.
    webkit_any,
    webkit_any_link,
    webkit_full_screen,
    webkit_full_screen_ancestor,
    webkit_full_page_media,
    webkit_drag,
    // A scrollbar's part's (`::-webkit-scrollbar:horizontal`), never
    // matched: no scrollbar is styled so.
    horizontal,
    vertical,
    decrement,
    increment,
    start,
    end,
    double_button,
    single_button,
    no_button,
    corner_present,
    window_inactive,
    // Scroll markers' (1.47): `:target-current` the marker whose target
    // is scrolled to (`ElementState.target_current`); `:target-before`
    // and `:target-after` read, never matched.
    target_current,
    target_before,
    target_after,
    /// `:-internal-base-select` (1.47), which only the system's sheets
    /// may name: a `<select>` whose own `appearance` computes to
    /// `base-select`, and what is inside it (`Element.base_select`).
    internal_base_select,

    pub fn name(class: PseudoClass) []const u8 {
        return switch (class) {
            .internal_base_select => "-internal-base-select",
            .webkit_autofill => "-webkit-autofill",
            .webkit_any => "-webkit-any",
            .webkit_any_link => "-webkit-any-link",
            .webkit_full_screen => "-webkit-full-screen",
            .webkit_full_screen_ancestor => "-webkit-full-screen-ancestor",
            .webkit_full_page_media => "-webkit-full-page-media",
            .webkit_drag => "-webkit-drag",
            inline else => |c| comptime dashed(@tagName(c)),
        };
    }

    /// One of a scrollbar's, which follows a scrollbar's pseudo-element
    /// alone (1.44).
    pub fn scrollbar(class: PseudoClass) bool {
        return @intFromEnum(class) >= @intFromEnum(PseudoClass.horizontal) and @intFromEnum(class) <= @intFromEnum(PseudoClass.window_inactive);
    }

    pub fn form(class: PseudoClass) Form {
        return switch (class) {
            .is, .where, .not, .has, .nth_child, .nth_last_child, .nth_of_type, .nth_last_of_type, .lang, .dir, .state, .host_context, .active_view_transition_type, .webkit_any => .function,
            .host => .either,
            else => .name,
        };
    }

    /// The pseudo-class a name is, written as a function or not; any
    /// case.
    pub fn lookup(text: []const u8, function: bool) ?PseudoClass {
        inline for (@typeInfo(PseudoClass).@"enum".fields) |field| {
            const class: PseudoClass = @enumFromInt(field.value);
            const allowed = if (function) class.form() != .name else class.form() != .function;
            if (allowed and std.ascii.eqlIgnoreCase(text, comptime class.name())) return class;
        }
        return null;
    }
};

/// The pseudo-elements. The first thirty-three stand in the order of the
/// SDK's `css.Pseudo`, so that their numbers are the `CSSPE_` ones
/// `StylePseudo` asks for; the rest are none of its.
pub const PseudoElement = enum(u8) {
    before,
    after,
    marker,
    first_line,
    first_letter,
    placeholder,
    selection,
    backdrop,
    file_selector_button,
    details_content,
    target_text,
    spelling_error,
    grammar_error,
    cue,
    // css.Pseudo's values of 1.47 (scroll markers and buttons, the
    // base-select picker, the permission icon): named in `unread` until
    // their selectors are read.
    scroll_marker,
    scroll_marker_group,
    scroll_button_block_start,
    scroll_button_inline_start,
    scroll_button_inline_end,
    scroll_button_block_end,
    column_scroll_marker,
    picker_select,
    picker_icon,
    checkmark,
    permission_icon,
    /// `::before::marker` and `::after::marker` (css.Pseudo's of 1.48),
    /// each read as two into one.
    before_marker,
    after_marker,
    /// A scroll bar's parts (css.Pseudo's of 1.49): `::-webkit-scrollbar`,
    /// its button, track, track piece, thumb and corner, and
    /// `::-webkit-resizer`; styled with the part's states the caller
    /// sets in `Element.pseudo_state`.
    webkit_scrollbar,
    webkit_scrollbar_button,
    webkit_scrollbar_track,
    webkit_scrollbar_track_piece,
    webkit_scrollbar_thumb,
    webkit_scrollbar_corner,
    webkit_resizer,
    /// `::column` (1.47): read, never styled alone; `::column::scroll-marker`
    /// is `column_scroll_marker`.
    column,
    part,
    slotted,
    highlight,
    view_transition,
    view_transition_group,
    view_transition_image_pair,
    view_transition_old,
    view_transition_new,
    /// Any other `::-webkit-` one Chrome 159 reads (1.44), its name in
    /// `names`: another of WebKit's; never matched.
    webkit_custom,

    pub fn name(element: PseudoElement) []const u8 {
        return switch (element) {
            .picker_select => "picker",
            .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => "scroll-button",
            .column_scroll_marker => "column::scroll-marker",
            .before_marker => "before::marker",
            .after_marker => "after::marker",
            inline .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer => |e| comptime "-" ++ dashed(@tagName(e)),
            inline else => |e| comptime dashed(@tagName(e)),
        };
    }

    /// A `::-webkit-` name as Chrome 159 reads it (1.44): the two it
    /// takes for the standard's, a scrollbar's part, or another one.
    pub fn webkit(text: []const u8) ?PseudoElement {
        if (text.len < "-webkit-".len or !std.ascii.eqlIgnoreCase(text[0.."-webkit-".len], "-webkit-")) return null;
        if (std.ascii.eqlIgnoreCase(text, "-webkit-input-placeholder")) return .placeholder;
        if (std.ascii.eqlIgnoreCase(text, "-webkit-file-upload-button")) return .file_selector_button;
        const scrollbars = [_]PseudoElement{ .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer };
        inline for (scrollbars) |one| if (std.ascii.eqlIgnoreCase(text, comptime one.name())) return one;
        return .webkit_custom;
    }

    /// A scroll bar's part (1.49).
    pub fn isScrollbar(element: PseudoElement) bool {
        return switch (element) {
            .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer => true,
            else => false,
        };
    }

    pub fn form(element: PseudoElement) Form {
        return switch (element) {
            .cue => .either,
            .part, .slotted, .highlight, .picker_select, .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end, .view_transition_group, .view_transition_image_pair, .view_transition_old, .view_transition_new => .function,
            else => .name,
        };
    }

    /// One of CSS 2's, which may be written with one colon.
    pub fn legacy(element: PseudoElement) bool {
        return switch (element) {
            .before, .after, .first_line, .first_letter => true,
            else => false,
        };
    }

    pub fn isViewTransition(element: PseudoElement) bool {
        return switch (element) {
            .view_transition, .view_transition_group, .view_transition_image_pair, .view_transition_old, .view_transition_new => true,
            else => false,
        };
    }

    /// The ones no selector names yet (1.47's, until they are read),
    /// and those not found by a name of their own: the scroll buttons
    /// but the first (`::scroll-button()` reads its name into it),
    /// `::column::scroll-marker`, `::before::marker` and
    /// `::after::marker`, read as two.
    fn unread(element: PseudoElement) bool {
        return switch (element) {
            .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end, .column_scroll_marker, .before_marker, .after_marker => true,
            else => false,
        };
    }

    /// A scroll button (1.47).
    pub fn isScrollButton(element: PseudoElement) bool {
        return switch (element) {
            .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => true,
            else => false,
        };
    }

    /// A scroll marker or button, which takes the focus as an element
    /// does (1.47).
    pub fn scrollFocusable(element: PseudoElement) bool {
        return element.isScrollButton() or element == .scroll_marker or element == .column_scroll_marker;
    }

    pub fn lookup(text: []const u8, function: bool) ?PseudoElement {
        inline for (@typeInfo(PseudoElement).@"enum".fields) |field| {
            const element: PseudoElement = @enumFromInt(field.value);
            if (comptime unread(element)) continue;
            const allowed = if (function) element.form() != .name else element.form() != .function;
            if (allowed and std.ascii.eqlIgnoreCase(text, comptime element.name())) return element;
        }
        return null;
    }
};

fn dashed(comptime tag: []const u8) []const u8 {
    var out: [tag.len]u8 = tag[0..tag.len].*;
    for (&out) |*c| {
        if (c.* == '_') c.* = '-';
    }
    const final = out;
    return &final;
}

/// Whether a pseudo-class may follow a pseudo-element in a compound
/// (Selectors 4 §3.6.3, CSS Shadow Parts, CSS View Transitions, and
/// what browsers take): after `::part()` any that asks about the element
/// alone and not its place in the tree; after `::slotted()` only `:is()`
/// and `:where()`, whose selectors are all invalid there, as Blink keeps
/// `::slotted(*):is(:hover)` and drops `::slotted(*):hover`; after a
/// view transition's `:only-child`; after the others the user-action
/// ones, and `:is()`, `:where()` and `:not()` of those.
pub fn mayFollow(element: PseudoElement, class: PseudoClass) bool {
    if (element.isViewTransition()) return class == .only_child;
    return switch (element) {
        .part => switch (class) {
            .root, .empty, .first_child, .last_child, .only_child, .first_of_type, .last_of_type, .only_of_type => false,
            .nth_child, .nth_last_child, .nth_of_type, .nth_last_of_type, .has, .scope, .host, .host_context => false,
            else => true,
        },
        .slotted => class == .is or class == .where,
        // A scrollbar's part its own too, and `::selection` an inactive
        // window's, as Chrome 159 reads them (1.44); a scrollbar's part
        // `:hover`, `:active`, `:enabled` and `:disabled` of the
        // element's, but not the focus ones (1.49, as Chrome 159).
        .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer => switch (class) {
            .hover, .active, .enabled, .disabled, .is, .where, .not => true,
            else => class.scrollbar(),
        },
        .selection => class == .window_inactive or mayFollow(.webkit_custom, class),
        // Scroll markers and buttons their own states too (1.47); a
        // marker group, a column and a picker's parts none (Chrome 159
        // drops `::scroll-marker-group:focus`).
        .scroll_marker, .column_scroll_marker => switch (class) {
            .target_current, .target_before, .target_after => true,
            else => mayFollow(.webkit_custom, class),
        },
        .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => switch (class) {
            .disabled, .enabled => true,
            else => mayFollow(.webkit_custom, class),
        },
        .scroll_marker_group, .column => false,
        else => switch (class) {
            .hover, .active, .focus, .focus_visible, .focus_within, .is, .where, .not => true,
            else => false,
        },
    };
}

/// Whether a pseudo-element may follow another: `::part()`'s element's
/// own (`::part(x)::before`, `::part(x)::cue`, as Blink keeps them), the
/// tree-abiding ones after `::slotted()`, and `::marker` after
/// `::before` and `::after`.
pub fn mayFollowElement(first: PseudoElement, second: PseudoElement) bool {
    return switch (first) {
        .part => !(second == .part or second == .slotted),
        .slotted => switch (second) {
            .before, .after, .marker, .placeholder, .file_selector_button, .details_content => true,
            // Those of a customizable select and a permission element
            // (1.47), tree-abiding as Blink has them.
            .picker_select, .picker_icon, .checkmark, .permission_icon => true,
            else => false,
        },
        .before, .after => second == .marker,
        // `::column::scroll-marker` (1.47), read into one.
        .column => second == .scroll_marker,
        else => false,
    };
}

/// A list's names, one after another: each a byte that says what it is
/// - `i` an identifier, `s` a string, `*` the any of a view transition,
/// `.` a view transition's class - then its text and a 0.
pub const Names = struct {
    text: []const u8,

    pub const Name = struct { kind: u8, text: []const u8 };

    pub fn next(names: *Names) ?Name {
        if (names.text.len == 0) return null;
        const end = std.mem.indexOfScalar(u8, names.text, 0) orelse names.text.len;
        const one = Name{ .kind = names.text[0], .text = names.text[1..end] };
        names.text = names.text[@min(end + 1, names.text.len)..];
        return one;
    }
};

pub const Compound = struct {
    simples: Span,
    /// How it stands to the compound on its left: `.none` for the
    /// leftmost.
    combinator: Combinator = .none,
};

pub const Complex = struct {
    /// Left to right.
    compounds: Span = .{},
    /// A relative selector's combinator to what it is relative to - the
    /// element `:has()` asks about, `:scope` in `@scope`'s rules -
    /// `.descendant` when none is written; `.none` for one that is not
    /// relative.
    leading: Combinator = .none,
    /// An item of a forgiving list (`:is()`, `:where()`) that is no
    /// selector: kept as written (`text`), matching nothing.
    invalid: bool = false,
    text: Piece = .{},
    specificity: Specificity = 0,
    /// Hashes (`hashName`) of names, ids and classes the subject's
    /// ancestors must have, for `Bloom.mayMatch`; 0 past the last.
    ancestors: [4]u32 = .{ 0, 0, 0, 0 },
};

/// A list of selectors, in one block of the caller's memory.
pub const SelectorList = struct {
    simples: []const Simple = &.{},
    compounds: []const Compound = &.{},
    complexes: []const Complex = &.{},
    text: []const u8 = &.{},
    /// The list's own selectors among `complexes`; the others are those
    /// of the lists it holds.
    top: Span = .{},
    /// What `&` stands for: a copy of the outer rule's list, kept in this
    /// one's block (the outer list's block must stay as long as this one
    /// does); null where `&` is `:where(:scope)`.
    parent: ?*const SelectorList = null,
    /// The default namespace declared, when one is: `*|` is written back
    /// then.
    default_namespace: ?Piece = null,
    /// How many look-ahead questions it asks: `:has()`s and
    /// `:nth-last-child(... of S)`s.
    questions: u32 = 0,
    /// How many lists deep matching it goes: 1 for a list that holds
    /// none, one more for each list in a list, and through `&` as deep
    /// again as the outer rule's list goes - at most `max_depth` + 1
    /// (`selectors_parse.zig`).
    depth: u32 = 1,
    block: []u64 = &.{},

    pub fn deinit(list: *SelectorList, memory: Memory) void {
        memory.free(u64, list.block);
        list.* = .{};
    }

    /// The selectors of the list, as written.
    pub fn items(list: *const SelectorList) []const Complex {
        return list.listOf(list.top);
    }

    pub fn listOf(list: *const SelectorList, span: Span) []const Complex {
        return list.complexes[span.first..][0..span.count];
    }

    pub fn compoundsOf(list: *const SelectorList, complex: *const Complex) []const Compound {
        return list.compounds[complex.compounds.first..][0..complex.compounds.count];
    }

    pub fn simplesOf(list: *const SelectorList, compound: *const Compound) []const Simple {
        return list.simples[compound.simples.first..][0..compound.simples.count];
    }

    pub fn string(list: *const SelectorList, piece: Piece) []const u8 {
        return list.text[piece.start..][0..piece.len];
    }

    pub fn names(list: *const SelectorList, piece: Piece) Names {
        return .{ .text = list.string(piece) };
    }
};

// --- reading -----------------------------------------------------------------------

/// What a list is read as.
pub const ParseContext = struct {
    /// The sheet's `@namespace` rules.
    namespaces: Namespaces = .{},
    /// What `&` stands for: the selectors of the style rule this one is
    /// nested in (or of the rule `@scope` is nested in, for its start);
    /// null where it is in none - `&` is `:where(:scope)` then.
    parent: ?*const SelectorList = null,
    relative: Relative = .none,
    /// `:is()` and `:where()` keep what they cannot read, as an item
    /// that matches nothing; false for `@supports selector()`, which
    /// reads them unforgiving.
    forgiving: bool = true,
    /// Pseudo-elements may stand in it: not in `@scope`'s start and end.
    pseudo_elements: bool = true,
    /// A system's sheet's: `:-internal-base-select` may stand in it (1.47).
    user_agent: bool = false,
};

pub const Namespaces = struct {
    /// The default namespace's address; null when none is declared.
    default: ?[]const u8 = null,
    prefixes: []const Prefix = &.{},

    pub const Prefix = struct { prefix: []const u8, url: []const u8 };

    /// A prefix's address: the last declared for it.
    pub fn lookup(namespaces: Namespaces, prefix: []const u8) ?[]const u8 {
        var i = namespaces.prefixes.len;
        while (i > 0) {
            i -= 1;
            if (std.mem.eql(u8, namespaces.prefixes[i].prefix, prefix)) return namespaces.prefixes[i].url;
        }
        return null;
    }
};

pub const Relative = enum {
    /// Selectors as they stand: a style rule's at a sheet's top or in a
    /// conditional rule there, `querySelector()`'s, `@scope`'s start.
    none,
    /// A style rule's nested in a style rule: one that starts with a
    /// combinator, or holds no `&`, gets `&` put in front (and a
    /// descendant combinator when none is written).
    nesting,
    /// A style rule's right in `@scope`, and `@scope`'s end: one that
    /// starts with a combinator, or holds neither `&` nor `:scope`, is
    /// relative to `:scope`, and kept as written.
    scope,
};

/// Whether a list asks what only a first walk can tell (the plan's
/// `CascadeUsesHas`).
pub fn usesLookAhead(list: *const SelectorList) bool {
    return list.questions > 0;
}

// --- the rule index ----------------------------------------------------------------

/// What a rule is filed under: its subject's id, else a class, else its
/// name, else `:root`, else an attribute's name, else nothing. A tag
/// and an attribute's name are as written: the cascade lower-cases
/// them, and the names of HTML elements and their attributes, to look
/// them up; classes and ids too in quirks mode.
pub const Key = union(enum) {
    id: []const u8,
    class: []const u8,
    tag: []const u8,
    root,
    attribute: []const u8,
    universal,
};

pub fn key(list: *const SelectorList, complex: *const Complex) Key {
    const found = keys(list, complex);
    if (found.id) |id| return .{ .id = id };
    if (found.class) |class| return .{ .class = class };
    if (found.tag) |tag| return .{ .tag = tag };
    if (found.root) return .root;
    if (found.attribute) |name| return .{ .attribute = name };
    return .universal;
}

/// All a rule may be filed under: its subject's first id, its first
/// class, its name, whether it is `:root` and its first attribute's
/// name, each null when it has none - for an index that passes over
/// some, as one in quirks mode may pass over ids and classes.
pub const Keys = struct {
    id: ?[]const u8 = null,
    class: ?[]const u8 = null,
    tag: ?[]const u8 = null,
    root: bool = false,
    attribute: ?[]const u8 = null,
};

pub fn keys(list: *const SelectorList, complex: *const Complex) Keys {
    var found = Keys{};
    if (complex.invalid or complex.compounds.count == 0) return found;
    const compounds = list.compoundsOf(complex);
    for (list.simplesOf(&compounds[compounds.len - 1])) |simple| switch (simple) {
        .id => |piece| {
            if (found.id == null) found.id = list.string(piece);
        },
        .class => |piece| {
            if (found.class == null) found.class = list.string(piece);
        },
        .type => |t| found.tag = list.string(t.name),
        .pseudo_class => |pc| {
            if (pc.class == .root) found.root = true;
        },
        .attribute => |a| {
            if (found.attribute == null) found.attribute = list.string(a.name);
        },
        .pseudo_element => break,
        else => {},
    };
    return found;
}

/// What a subject that has nothing to be filed under of its own
/// (`keys`) may be filed under: the keys of each selector of an `:is()`
/// or `:where()` of it, in `room`, where each that can match has one - it
/// matches one of them. Null where none is so, or `room` is too small.
pub fn branchKeys(list: *const SelectorList, complex: *const Complex, room: []Keys) ?[]Keys {
    if (complex.invalid or complex.compounds.count == 0) return null;
    const compounds = list.compoundsOf(complex);
    for (list.simplesOf(&compounds[compounds.len - 1])) |simple| switch (simple) {
        .pseudo_class => |pc| if (pc.class == .is or pc.class == .where) {
            var n: usize = 0;
            const all = for (list.listOf(pc.list)) |*branch| {
                // One that is invalid matches nothing.
                if (branch.invalid or branch.compounds.count == 0) continue;
                const found = keys(list, branch);
                if (found.id == null and found.class == null and found.tag == null and !found.root and found.attribute == null) break false;
                if (n == room.len) break false;
                room[n] = found;
                n += 1;
            } else true;
            if (all and n > 0) return room[0..n];
        },
        .pseudo_element => break,
        else => {},
    };
    return null;
}

/// `@supports selector(...)`: whether `range` is one complex selector,
/// read unforgiving with the sheet's namespaces.
pub fn supported(memory: Memory, values: *const syntax.Values, range: syntax.Range, namespaces: Namespaces) Error!bool {
    var list = (try parse(memory, values, range, .{ .namespaces = namespaces, .forgiving = false })) orelse return false;
    defer list.deinit(memory);
    // A `::-webkit-` pseudo-element Chrome's own controls have alone
    // (1.44): another is read but not answered for, as Chrome 159 has it.
    for (list.simples) |simple| switch (simple) {
        .pseudo_element => |pe| if (pe.element == .webkit_custom and !knownWebkit(list.string(pe.names))) return false,
        else => {},
    };
    return list.items().len == 1;
}

/// The `::-webkit-` pseudo-elements of Chrome's own controls but the
/// scrollbar's parts and the two standard ones (`@supports selector()`).
const known_webkit = [_][]const u8{
    "calendar-picker-indicator",          "color-swatch",                                 "color-swatch-wrapper",
    "date-and-time-value",                "datetime-edit",                                "datetime-edit-ampm-field",
    "datetime-edit-day-field",            "datetime-edit-fields-wrapper",                 "datetime-edit-hour-field",
    "datetime-edit-millisecond-field",    "datetime-edit-minute-field",                   "datetime-edit-month-field",
    "datetime-edit-second-field",         "datetime-edit-text",                           "datetime-edit-week-field",
    "datetime-edit-year-field",           "inner-spin-button",                            "media-controls",
    "media-controls-enclosure",           "media-controls-panel",                         "media-controls-play-button",
    "media-controls-timeline",            "media-controls-current-time-display",          "media-controls-time-remaining-display",
    "media-controls-mute-button",         "media-controls-volume-slider",                 "media-controls-fullscreen-button",
    "media-controls-overlay-play-button", "media-controls-toggle-closed-captions-button", "media-controls-overlay-enclosure",
    "media-controls-timeline-container",  "media-text-track-container",                   "media-text-track-display",
    "media-text-track-region",            "media-text-track-region-container",            "meter-bar",
    "meter-even-less-good-value",         "meter-inner-element",                          "meter-optimum-value",
    "meter-suboptimum-value",             "progress-bar",                                 "progress-inner-element",
    "progress-value",                     "search-cancel-button",                         "slider-container",
    "slider-runnable-track",              "slider-thumb",                                 "textfield-decoration-container",
    "media-slider-container",             "media-slider-thumb",
};

fn knownWebkit(name: []const u8) bool {
    const rest = name["-webkit-".len..];
    for (known_webkit) |one| if (std.ascii.eqlIgnoreCase(one, rest)) return true;
    return false;
}

/// What a selector's subject compound styles (row 19): the element it
/// matches, or the one `::slotted()` or `::part()` reaches from it - an
/// element assigned to the slot it matches, a part of the shadow tree of
/// the host it matches -; and the pseudo-element of that element, if it
/// names one.
pub const Subject = struct {
    reach: Reach = .element,
    pseudo: ?PseudoElement = null,
    /// A scroll button named by `*` or a physical side (1.47): any of
    /// the four may be the one.
    any_button: bool = false,

    pub const Reach = enum { element, slotted, part };
};

pub fn subjectOf(list: *const SelectorList, complex: *const Complex) Subject {
    var found = Subject{};
    if (complex.invalid or complex.compounds.count == 0) return found;
    const compounds = list.compoundsOf(complex);
    for (list.simplesOf(&compounds[compounds.len - 1])) |simple| {
        if (simple != .pseudo_element) continue;
        switch (simple.pseudo_element.element) {
            .slotted => found.reach = .slotted,
            .part => found.reach = .part,
            else => |pe| if (found.pseudo == null) {
                found.pseudo = pe;
                found.any_button = simple.pseudo_element.button != .logical;
            },
        }
    }
    return found;
}

/// Whether a selector's subject may be a shadow host as its own shadow
/// tree's rules see it - featureless, matched only by `:host`, `:host()`,
/// `:host-context()` and `:scope` (row 19): its compound holds one of
/// them, itself or in a selector of an `:is()` or a `:where()` of it, or
/// of the rule `&` names (`:where(:scope)` where it names none).
pub fn mayMatchHost(list: *const SelectorList, complex: *const Complex) bool {
    return subjectHasHost(list, complex, 0);
}

fn subjectHasHost(list: *const SelectorList, complex: *const Complex, depth: u32) bool {
    if (complex.invalid or complex.compounds.count == 0 or depth > max_list_depth) return false;
    const compounds = list.compoundsOf(complex);
    for (list.simplesOf(&compounds[compounds.len - 1])) |simple| switch (simple) {
        .pseudo_class => |pc| switch (pc.class) {
            .host, .host_context, .scope => return true,
            .is, .where, .webkit_any => for (list.listOf(pc.list)) |*inner| {
                if (subjectHasHost(list, inner, depth + 1)) return true;
            },
            else => {},
        },
        .nesting => {
            const parent = list.parent orelse return true;
            for (parent.items()) |*inner| if (subjectHasHost(parent, inner, depth + 1)) return true;
        },
        else => {},
    };
    return false;
}

const max_list_depth = reading.max_depth + 1;

/// Whether a list holds a `:host()` with its compound or a
/// `:host-context()`: what is matched against the host in its own tree,
/// or the elements above it (row 19).
pub fn asksAboutHost(list: *const SelectorList) bool {
    for (list.simples) |simple| switch (simple) {
        .pseudo_class => |pc| switch (pc.class) {
            .host => if (pc.list.count > 0) return true,
            .host_context => return true,
            else => {},
        },
        else => {},
    };
    if (list.parent) |parent| return asksAboutHost(parent);
    return false;
}

/// A name's hash for the Bloom filter: FNV-1a of it in lower case, so
/// that what matches in any case hashes alike; never 0.
pub fn hashName(name: []const u8) u32 {
    var h: u32 = 0x811c9dc5;
    for (name) |c| {
        h ^= std.ascii.toLower(c);
        h *%= 0x01000193;
    }
    return if (h == 0) 1 else h;
}

// --- writing -----------------------------------------------------------------------

/// The list as CSSOM's `selectorText` writes it.
pub fn serialize(out: *Writer, list: *const SelectorList) WriteError!void {
    try writeList(out, list, list.top);
}

/// One selector of a list.
pub fn serializeSelector(out: *Writer, list: *const SelectorList, complex: *const Complex) WriteError!void {
    try writeComplex(out, list, complex);
}

fn writeList(out: *Writer, list: *const SelectorList, span: Span) WriteError!void {
    for (list.listOf(span), 0..) |*complex, i| {
        if (i > 0) try out.writeAll(", ");
        try writeComplex(out, list, complex);
    }
}

fn writeComplex(out: *Writer, list: *const SelectorList, complex: *const Complex) WriteError!void {
    if (complex.invalid) return out.writeAll(list.string(complex.text));
    switch (complex.leading) {
        .child => try out.writeAll("> "),
        .next_sibling => try out.writeAll("+ "),
        .later_sibling => try out.writeAll("~ "),
        .none, .descendant => {},
    }
    for (list.compoundsOf(complex), 0..) |*compound, i| {
        if (i > 0) try out.writeAll(switch (compound.combinator) {
            .child => " > ",
            .next_sibling => " + ",
            .later_sibling => " ~ ",
            .none, .descendant => " ",
        });
        const simples = list.simplesOf(compound);
        for (simples) |*simple| {
            // A universal selector says nothing beside others, unless
            // its namespace is written.
            if (simples.len > 1 and simple.* == .universal and !typeNamespaceWritten(list, simple.universal)) continue;
            try writeSimple(out, list, simple);
        }
    }
}

fn typeNamespaceWritten(list: *const SelectorList, namespace: Namespace) bool {
    return switch (namespace.written) {
        .nothing => false,
        .any => list.default_namespace != null,
        .none => true,
        .prefix => switch (namespace.kind) {
            .none => true,
            .url => if (list.default_namespace) |default|
                !std.mem.eql(u8, list.string(default), list.string(namespace.url))
            else
                true,
            .any => false,
        },
    };
}

/// A type or universal selector's prefix, as CSSOM writes it: none for
/// the default namespace, `|` for none, `*|` for any only where a
/// default one is declared.
fn writeTypeNamespace(out: *Writer, list: *const SelectorList, namespace: Namespace) WriteError!void {
    if (!typeNamespaceWritten(list, namespace)) return;
    switch (namespace.written) {
        .any => try out.writeAll("*|"),
        .none => try out.writeByte('|'),
        .prefix => if (namespace.kind == .none) try out.writeByte('|') else {
            try serialize_zig.identifier(out, list.string(namespace.prefix));
            try out.writeByte('|');
        },
        .nothing => {},
    }
}

fn writeSimple(out: *Writer, list: *const SelectorList, simple: *const Simple) WriteError!void {
    switch (simple.*) {
        .type => |t| {
            try writeTypeNamespace(out, list, t.namespace);
            try serialize_zig.identifier(out, list.string(t.name));
        },
        .universal => |namespace| {
            try writeTypeNamespace(out, list, namespace);
            try out.writeByte('*');
        },
        .id => |piece| {
            try out.writeByte('#');
            try serialize_zig.identifier(out, list.string(piece));
        },
        .class => |piece| {
            try out.writeByte('.');
            try serialize_zig.identifier(out, list.string(piece));
        },
        .attribute => |a| {
            try out.writeByte('[');
            switch (a.namespace.written) {
                .any => try out.writeAll("*|"),
                .prefix => if (a.namespace.kind == .url) {
                    try serialize_zig.identifier(out, list.string(a.namespace.prefix));
                    try out.writeByte('|');
                },
                .nothing, .none => {},
            }
            try serialize_zig.identifier(out, list.string(a.name));
            if (a.operator != .exists) {
                try out.writeAll(switch (a.operator) {
                    .equals => "=",
                    .includes => "~=",
                    .dash => "|=",
                    .prefix => "^=",
                    .suffix => "$=",
                    .substring => "*=",
                    .exists => unreachable,
                });
                try serialize_zig.string(out, list.string(a.value));
                switch (a.case) {
                    .insensitive => try out.writeAll(" i"),
                    .sensitive => try out.writeAll(" s"),
                    .default => {},
                }
            }
            try out.writeByte(']');
        },
        .pseudo_class => |*pc| try writePseudoClass(out, list, pc),
        .pseudo_element => |*pe| try writePseudoElement(out, list, pe),
        .nesting => try out.writeByte('&'),
    }
}

fn writePseudoClass(out: *Writer, list: *const SelectorList, pc: *const PseudoClassSelector) WriteError!void {
    try out.writeByte(':');
    try out.writeAll(pc.class.name());
    switch (pc.class) {
        .is, .where, .not, .has, .webkit_any => {
            try out.writeByte('(');
            try writeList(out, list, pc.list);
            try out.writeByte(')');
        },
        .nth_child, .nth_last_child, .nth_of_type, .nth_last_of_type => {
            try out.writeByte('(');
            try writeAnB(out, pc.a, pc.b);
            if (pc.list.count > 0) {
                try out.writeAll(" of ");
                try writeList(out, list, pc.list);
            }
            try out.writeByte(')');
        },
        .host, .host_context => if (pc.list.count > 0) {
            try out.writeByte('(');
            try writeList(out, list, pc.list);
            try out.writeByte(')');
        },
        .lang, .dir, .state, .active_view_transition_type => {
            try out.writeByte('(');
            try writeNames(out, list, pc.names, ", ");
            try out.writeByte(')');
        },
        else => {},
    }
}

fn writePseudoElement(out: *Writer, list: *const SelectorList, pe: *const PseudoElementSelector) WriteError!void {
    try out.writeAll("::");
    switch (pe.element) {
        // In lower case, as Chrome 159 writes them (1.44).
        .webkit_custom => for (list.string(pe.names)) |c| try out.writeByte(std.ascii.toLower(c)),
        .placeholder => try out.writeAll(if (pe.webkit) "-webkit-input-placeholder" else "placeholder"),
        .file_selector_button => try out.writeAll(if (pe.webkit) "-webkit-file-upload-button" else "file-selector-button"),
        else => try out.writeAll(pe.element.name()),
    }
    if (!pe.function) return;
    try out.writeByte('(');
    switch (pe.element) {
        .slotted, .cue => try writeList(out, list, pe.list),
        .part => try writeNames(out, list, pe.names, " "),
        .picker_select => try out.writeAll("select"),
        .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end => try out.writeAll(switch (pe.button) {
            .any => "*",
            .logical => switch (pe.element) {
                .scroll_button_block_start => "block-start",
                .scroll_button_inline_start => "inline-start",
                .scroll_button_inline_end => "inline-end",
                else => "block-end",
            },
            inline else => |side| @tagName(side),
        }),
        else => try writeNames(out, list, pe.names, ""),
    }
    try out.writeByte(')');
}

fn writeNames(out: *Writer, list: *const SelectorList, piece: Piece, separator: []const u8) WriteError!void {
    var names = list.names(piece);
    var first = true;
    while (names.next()) |one| {
        if (!first) try out.writeAll(separator);
        first = false;
        switch (one.kind) {
            's' => try serialize_zig.string(out, one.text),
            '*' => try out.writeByte('*'),
            '.' => {
                try out.writeByte('.');
                try serialize_zig.identifier(out, one.text);
            },
            else => try serialize_zig.identifier(out, one.text),
        }
    }
}

/// An+B as CSS Syntax writes it: `2n+1`, `-n`, `3`.
pub fn writeAnB(out: *Writer, a: i32, b: i32) WriteError!void {
    if (a == 0) return out.print("{d}", .{b});
    switch (a) {
        1 => try out.writeByte('n'),
        -1 => try out.writeAll("-n"),
        else => try out.print("{d}n", .{a}),
    }
    if (b > 0) try out.print("+{d}", .{b}) else if (b < 0) try out.print("{d}", .{b});
}

// --- tests -------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_zig.test_memory;

test {
    _ = reading;
    _ = matching;
}

/// A list read from `text` and written back into `buffer`; null when it
/// is none.
fn writtenBack(text: []const u8, context: ParseContext, buffer: []u8) !?[]const u8 {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var list = (try parse(test_memory, &values, values.all(), context)) orelse return null;
    defer list.deinit(test_memory);
    var writer = Writer.fixed(buffer);
    try serialize(&writer, &list);
    return writer.buffered();
}

fn expectWritten(cases: []const struct { []const u8, ?[]const u8 }, context: ParseContext) !void {
    for (cases) |case| {
        var buffer: [256]u8 = undefined;
        const got = try writtenBack(case[0], context, &buffer);
        if (case[1]) |expected| {
            if (got == null) {
                std.debug.print("\"{s}\": invalid, expected \"{s}\"\n", .{ case[0], expected });
                return error.TestExpectedEqual;
            }
            if (!std.mem.eql(u8, got.?, expected)) {
                std.debug.print("\"{s}\": \"{s}\", expected \"{s}\"\n", .{ case[0], got.?, expected });
                return error.TestExpectedEqual;
            }
        } else if (got) |text| {
            std.debug.print("\"{s}\": \"{s}\", expected it invalid\n", .{ case[0], text });
            return error.TestExpectedEqual;
        }
    }
}

/// `prefix`, `depth` times `open`, `inner`, as many `)` and `suffix`.
fn nestedIn(buffer: []u8, prefix: []const u8, open: []const u8, depth: usize, inner: []const u8, suffix: []const u8) []const u8 {
    var at: usize = 0;
    @memcpy(buffer[at..][0..prefix.len], prefix);
    at += prefix.len;
    for (0..depth) |_| {
        @memcpy(buffer[at..][0..open.len], open);
        at += open.len;
    }
    @memcpy(buffer[at..][0..inner.len], inner);
    at += inner.len;
    @memset(buffer[at..][0..depth], ')');
    at += depth;
    @memcpy(buffer[at..][0..suffix.len], suffix);
    at += suffix.len;
    return buffer[0..at];
}

test "selectors: no deeper than 32 lists in each other, a selector one deeper none at all" {
    const max_depth = reading.max_depth;
    try testing.expectEqual(32, max_depth);
    var text_buffer: [24 * (max_depth + 1) + 64]u8 = undefined;
    var out_buffer: [text_buffer.len]u8 = undefined;
    const context = ParseContext{};
    for ([_][]const u8{ ":is(", ":not(", ":where(", ":nth-child(2n of ", ":is(.a, " }) |open| {
        // As deep as it may be: read, and written back as it was.
        const deepest = nestedIn(&text_buffer, "", open, max_depth, "p", "");
        const written = (try writtenBack(deepest, context, &out_buffer)) orelse {
            std.debug.print("{s}: invalid\n", .{deepest});
            return error.TestUnexpectedResult;
        };
        try testing.expectEqualStrings(deepest, written);
        // One deeper, in forgiving lists too, and beside a selector that
        // is one: no list at all.
        for ([_][]const u8{ "", "div, " }) |prefix| {
            const deeper = nestedIn(&text_buffer, prefix, open, max_depth + 1, "p", "");
            if (try writtenBack(deeper, context, &out_buffer)) |got| {
                std.debug.print("{s}: \"{s}\", expected it invalid\n", .{ deeper, got });
                return error.TestExpectedEqual;
            }
        }
    }
    // `:has()` holds no `:has()`, but lists in it count the same.
    const in_has = nestedIn(&text_buffer, "div:has(", ":is(", max_depth - 1, "p", ")");
    try testing.expect(try writtenBack(in_has, context, &out_buffer) != null);
    const too_deep_in_has = nestedIn(&text_buffer, "div:has(", ":is(", max_depth, "p", ")");
    try testing.expect(try writtenBack(too_deep_in_has, context, &out_buffer) == null);
}

/// `prefix`, `count` compounds `compound` joined by `combinator`, `suffix`.
fn compoundsIn(buffer: []u8, prefix: []const u8, compound: []const u8, combinator: []const u8, count: usize, suffix: []const u8) []const u8 {
    var w = Writer.fixed(buffer);
    w.writeAll(prefix) catch unreachable;
    for (0..count) |i| {
        if (i > 0) w.writeAll(combinator) catch unreachable;
        w.writeAll(compound) catch unreachable;
    }
    w.writeAll(suffix) catch unreachable;
    return w.buffered();
}

test "selectors: & as deep as the outer rule's list, and as deep in all no deeper than 32 lists" {
    const max_depth = reading.max_depth;
    var text_buffer: [24 * (max_depth + 2) + 64]u8 = undefined;
    var out_buffer: [text_buffer.len]u8 = undefined;
    // The outer rule's list, 21 lists deep: 20 :is() in it.
    const outer_text = nestedIn(&text_buffer, "", ":is(", 20, "a", "");
    var outer_values = try syntax.read(test_memory, outer_text, .{});
    defer outer_values.deinit(test_memory);
    var outer = (try parse(test_memory, &outer_values, outer_values.all(), .{})).?;
    defer outer.deinit(test_memory);
    try testing.expectEqual(21, outer.depth);
    const nested = ParseContext{ .parent = &outer, .relative = .nesting };
    // `&` in 11 :is() goes 12 + 21 = 33 lists deep, in 12 one more.
    try testing.expect(try writtenBack(nestedIn(&text_buffer, "", ":is(", 11, "&", ""), nested, &out_buffer) != null);
    try testing.expect(try writtenBack(nestedIn(&text_buffer, "", ":is(", 12, "&", ""), nested, &out_buffer) == null);
    try testing.expect(try writtenBack(nestedIn(&text_buffer, "b, ", ":where(", 12, "&", ""), nested, &out_buffer) == null);
    // The `&` a selector without one is relative to stands where the list
    // begins: 1 + 21, and its own :is() as deep as they go.
    try testing.expect(try writtenBack(nestedIn(&text_buffer, "", ":is(", max_depth, "b", ""), nested, &out_buffer) != null);
    {
        var values = try syntax.read(test_memory, nestedIn(&text_buffer, "", ":is(", max_depth, "a", ""), .{});
        defer values.deinit(test_memory);
        var deepest = (try parse(test_memory, &values, values.all(), .{})).?;
        defer deepest.deinit(test_memory);
        try testing.expectEqual(max_depth + 1, deepest.depth);
        // Below an outer list as deep as a list goes, only what holds no
        // `&` and is relative to none.
        const below = ParseContext{ .parent = &deepest, .relative = .nesting };
        try testing.expect(try writtenBack("b", below, &out_buffer) == null);
        try testing.expect(try writtenBack("& b", below, &out_buffer) == null);
        try testing.expect(try writtenBack("> b", below, &out_buffer) == null);
    }
}

test "selectors: no more than 32 compounds in a selector in :has()" {
    const max_depth = reading.max_depth;
    var text_buffer: [8 * (max_depth + 2) + 64]u8 = undefined;
    var out_buffer: [text_buffer.len]u8 = undefined;
    for ([_][]const u8{ " ", " > ", " + ", " ~ " }) |combinator| {
        const most = compoundsIn(&text_buffer, "div:has(", "a", combinator, max_depth, ")");
        try testing.expect(try writtenBack(most, .{}, &out_buffer) != null);
        const more = compoundsIn(&text_buffer, "div:has(", "a", combinator, max_depth + 1, ")");
        try testing.expect(try writtenBack(more, .{}, &out_buffer) == null);
        const more_in_is = compoundsIn(&text_buffer, ":is(div, p:has(", "a", combinator, max_depth + 1, "))");
        try testing.expect(try writtenBack(more_in_is, .{}, &out_buffer) == null);
    }
    // Outside :has(), as many as there are.
    const long = compoundsIn(&text_buffer, "", "a", " ", max_depth * 2, "");
    try testing.expect(try writtenBack(long, .{}, &out_buffer) != null);
}

test "selectors: read and written back" {
    try expectWritten(&.{
        .{ "div", "div" },
        .{ "DIV", "DIV" },
        .{ "*", "*" },
        .{ "*.a", ".a" },
        .{ "div  >  p", "div > p" },
        .{ "a+b", "a + b" },
        .{ "a~b", "a ~ b" },
        .{ "a\t\nb", "a b" },
        .{ "a/**/.b", "a.b" },
        .{ " a , b ", "a, b" },
        .{ "#x.y[z]", "#x.y[z]" },
        .{ "[a=b]", "[a=\"b\"]" },
        .{ "[a='b' i]", "[a=\"b\" i]" },
        .{ "[a=\"b\"S]", "[a=\"b\" s]" },
        .{ "[ a ~= b ]", "[a~=\"b\"]" },
        .{ "[a|=b][c^=d][e$=f][g*=h]", "[a|=\"b\"][c^=\"d\"][e$=\"f\"][g*=\"h\"]" },
        .{ "[a=\"q\\\"\"]", "[a=\"q\\\"\"]" },
        .{ ".a\\:b", ".a\\:b" },
        .{ ":HOVER", ":hover" },
        .{ "a:before", "a::before" },
        .{ "::BEFORE", "::before" },
        .{ "a::before:hover", "a::before:hover" },
        .{ "::before::marker", "::before::marker" },
        .{ "::before:is(:hover, :focus)", "::before:is(:hover, :focus)" },
        .{ ":nth-child(2n+1)", ":nth-child(2n+1)" },
        .{ ":nth-child(odd of .a,.b)", ":nth-child(2n+1 of .a, .b)" },
        .{ ":nth-last-of-type( -n + 3 )", ":nth-last-of-type(-n+3)" },
        .{ ":nth-of-type(even)", ":nth-of-type(2n)" },
        .{ ":nth-child(+5)", ":nth-child(5)" },
        .{ ":lang(en, \"*-CH\")", ":lang(en, \"*-CH\")" },
        .{ ":dir(RTL)", ":dir(rtl)" },
        .{ ":is(a, :unknown, b)", ":is(a, :unknown, b)" },
        .{ ":where()", ":where()" },
        .{ ":is( )", ":is()" },
        .{ ":is(,,,)", ":is(, , , )" },
        .{ ":is(::before)", ":is(::before)" },
        .{ ":is(div ) .a", ":is(div) .a" },
        .{ "::part(a  b)", "::part(a b)" },
        .{ "::view-transition-group(*)", "::view-transition-group(*)" },
        .{ "::view-transition-old(x.y)", "::view-transition-old(x.y)" },
        .{ "::view-transition-new(.y)", "::view-transition-new(.y)" },
        .{ "::view-transition", "::view-transition" },
        .{ ":host", ":host" },
        .{ ":host(.a)", ":host(.a)" },
        .{ ":HOST-context( .a )", ":host-context(.a)" },
        .{ ":host-context(.a)::before", ":host-context(.a)::before" },
        .{ ":host-context(.a) .b", ":host-context(.a) .b" },
        .{ ":host:has(.a)", ":host:has(.a)" },
        .{ "::part(x)::cue", "::part(x)::cue" },
        .{ "::part(x)::view-transition-new(*)", "::part(x)::view-transition-new(*)" },
        .{ "::slotted(*):is(:hover)", "::slotted(*):is(:hover)" },
        .{ "::slotted(*):where(#id)", "::slotted(*):where(#id)" },
        .{ "::slotted(p)::marker", "::slotted(p)::marker" },
        .{ "::slotted(*)", "::slotted(*)" },
        .{ "::highlight(x)", "::highlight(x)" },
        .{ "video::cue", "video::cue" },
        .{ "video::cue(b, i)", "video::cue(b, i)" },
        .{ ":-WEBKIT-autofill", ":-webkit-autofill" },
        .{ ":state(--x)", ":state(--x)" },
        .{ ":active-view-transition-type(a, b)", ":active-view-transition-type(a, b)" },
        .{ "&", "&" },
        .{ "& > .a", "& > .a" },
        .{ ":is(a", ":is(a)" },
        .{ "[a", "[a]" },
        // WPT's css/selectors/parsing/parse-is-where.html, whose calls a
        // script works out.
        .{ ":is(div + bar, div ~ .baz)", ":is(div + bar, div ~ .baz)" },
        .{ ":where(:is(div))", ":where(:is(div))" },
        .{ ":host(:is(div ))", ":host(:is(div))" },
        .{ ":host(:where(div .foo))", ":host(:where(div .foo))" },
        .{ ":is(div)::before", ":is(div)::before" },
        .{ ":where(div) + bar", ":where(div) + bar" },
        .{ "::part(foo):is(:hover)", "::part(foo):is(:hover)" },
        .{ "::part(foo):where([attr='value'])", "::part(foo):where([attr='value'])" },
        .{ ":not(:is(div .foo))", ":not(:is(div .foo))" },
        .{ ":host(:is(.a, .b+.c, .d))", ":host(:is(.a, .b+.c, .d))" },
        .{ ":where(::before:HOVER, .a)", ":where(::before:HOVER, .a)" },
        .{ ":has(:is(:has(.a+.b)))", ":has(:is(:has(.a+.b)))" },
        .{ ":is(::before:HOVER  )", ":is(::before:HOVER)" },
        .{ ":host(:where(,,,))", ":host(:where(, , , ))" },
        // Not selectors.
        .{ "", null },
        .{ "a,", null },
        .{ ",a", null },
        .{ "a , , b", null },
        .{ "a >", null },
        .{ "> a", null },
        .{ "a >> b", null },
        .{ "a || b", null },
        .{ "#1", null },
        .{ ".1", null },
        .{ "a. b", null },
        .{ "a::before b", null },
        .{ "a::before.b", null },
        .{ "::before::before", null },
        .{ "::before:first-child", null },
        .{ ":hover()", null },
        .{ ":is", null },
        .{ "::part", null },
        .{ ":unknown", null },
        .{ "::unknown", null },
        .{ ":-moz-any(a)", null },
        .{ "ns|a", null },
        .{ "&div", null },
        .{ "a*", null },
        .{ "[a=1]", null },
        .{ "[a=b c]", null },
        .{ "[]", null },
        .{ "[a=]", null },
        .{ "[*=a]", null },
        .{ ":nth-child(of .a)", null },
        .{ ":nth-child(2 of)", null },
        .{ ":nth-of-type(2 of .a)", null },
        .{ ":lang()", null },
        .{ ":lang(en,)", null },
        .{ ":dir()", null },
        .{ ":not(::before)", null },
        .{ ":has(:has(a))", null },
        .{ ":has(::before)", null },
        .{ ":host(.a .b)", null },
        .{ "::slotted(.a .b)", null },
        .{ "::slotted(a):hover", null },
        // Shadow trees as Blink reads them (row 19).
        .{ ":host-context", null },
        .{ ":host-context(.a .b)", null },
        .{ ":host-context(.a, .b)", null },
        .{ ":host-context(:has(.a))", null },
        .{ ":host(:has(.a))", null },
        .{ "::slotted(:has(b))", null },
        .{ "::slotted(p)::first-letter", null },
        .{ "::slotted(p) b", null },
        .{ "::part(a):host", null },
        .{ "::part(a):host-context(.x)", null },
        .{ "::part(a)::part(b)", null },
        .{ "::part(a):first-child", null },
        .{ "::part(a).c", null },
        .{ ":is(a)b", null },
        .{ "a)", null },
        .{ ":is([a)", null },
        .{ ":is(\"a\n)", null },
    }, .{});
}

test "selectors: @supports selector() reads them unforgiving" {
    try expectWritten(&.{
        .{ ":is(a, b)", ":is(a, b)" },
        .{ ":is(a, :unknown)", null },
        .{ ":where()", null },
        .{ ":is(::before)", null },
        .{ ":host(:where(div .foo))", null },
        .{ "::part(foo):where([attr='value'])", null },
        .{ "::slotted(*):is(:hover)", null },
        .{ ":has(:is(:has(.a+.b)))", null },
        .{ ":is(div + bar, div ~ .baz)", ":is(div + bar, div ~ .baz)" },
    }, .{ .forgiving = false });
}

test "selectors: nested in a style rule" {
    var values = try syntax.read(test_memory, ".foo", .{});
    defer values.deinit(test_memory);
    var parent = (try parse(test_memory, &values, values.all(), .{})).?;
    defer parent.deinit(test_memory);
    const nested = ParseContext{ .parent = &parent, .relative = .nesting };
    // WPT's css/css-nesting/parsing.html.
    try expectWritten(&.{
        .{ "&", "&" },
        .{ "&.bar", "&.bar" },
        .{ "& .bar", "& .bar" },
        .{ "& > .bar", "& > .bar" },
        .{ "> .bar", "& > .bar" },
        .{ "> & .bar", "& > & .bar" },
        .{ "+ .bar &", "& + .bar &" },
        .{ "+ .bar, .foo, > .baz", "& + .bar, & .foo, & > .baz" },
        .{ ".foo", "& .foo" },
        .{ ".test > & .bar", ".test > & .bar" },
        .{ ".foo, .foo &", "& .foo, .foo &" },
        .{ ".foo, .bar", "& .foo, & .bar" },
        .{ ":is(.bar, .baz)", "& :is(.bar, .baz)" },
        .{ "&:is(.bar, .baz)", "&:is(.bar, .baz)" },
        .{ ":is(.bar, &.baz)", ":is(.bar, &.baz)" },
        .{ "&:is(.bar, &.baz)", "&:is(.bar, &.baz)" },
        .{ "div&", "div&" },
        .{ "&div", null },
        .{ ".class&", ".class&" },
        .{ "&.class", "&.class" },
        .{ "[attr]&", "[attr]&" },
        .{ "&[attr]", "&[attr]" },
        .{ "#id&", "#id&" },
        .{ "&#id", "&#id" },
        .{ ":hover&", ":hover&" },
        .{ "&:hover", "&:hover" },
        .{ ":is(div)&", ":is(div)&" },
        .{ "&:is(div)", "&:is(div)" },
        .{ "& .bar & .baz & .qux", "& .bar & .baz & .qux" },
        .{ "&&", "&&" },
        .{ "& > section, & > article", "& > section, & > article" },
        .{ ">", null },
        .{ "> > a", null },
    }, nested);

    // The outer rule's selectors count as `:is()` would.
    var inner_values = try syntax.read(test_memory, ".a, #b", .{});
    defer inner_values.deinit(test_memory);
    var inner = (try parse(test_memory, &inner_values, inner_values.all(), nested)).?;
    defer inner.deinit(test_memory);
    try testing.expectEqual(specificity(0, 2, 0), inner.items()[0].specificity);
    try testing.expectEqual(specificity(1, 1, 0), inner.items()[1].specificity);
    try testing.expectEqual(specificity(0, 1, 0), inner.parent.?.items()[0].specificity);
}

test "selectors: in @scope" {
    try expectWritten(&.{
        .{ "> .foo", "> .foo" },
        .{ ".b", ".b" },
        .{ ":scope .b", ":scope .b" },
        .{ "& > &", "& > &" },
        .{ "~ .b, + .c", "~ .b, + .c" },
    }, .{ .relative = .scope });
    try expectWritten(&.{.{ "div::before", null }}, .{ .pseudo_elements = false });

    var values = try syntax.read(test_memory, ".b, :scope .b, & .b, > .c", .{});
    defer values.deinit(test_memory);
    var list = (try parse(test_memory, &values, values.all(), .{ .relative = .scope })).?;
    defer list.deinit(test_memory);
    const items = list.items();
    // Relative to `:scope`, which counts nothing; `&` is `:where(:scope)`.
    try testing.expectEqual(Combinator.descendant, items[0].leading);
    try testing.expectEqual(specificity(0, 1, 0), items[0].specificity);
    try testing.expectEqual(Combinator.none, items[1].leading);
    try testing.expectEqual(specificity(0, 2, 0), items[1].specificity);
    try testing.expectEqual(Combinator.none, items[2].leading);
    try testing.expectEqual(specificity(0, 1, 0), items[2].specificity);
    try testing.expectEqual(Combinator.child, items[3].leading);
}

test "selectors: namespaces" {
    const prefixes = [_]Namespaces.Prefix{
        .{ .prefix = "svg", .url = "http://www.w3.org/2000/svg" },
        .{ .prefix = "h", .url = "http://www.w3.org/1999/xhtml" },
        .{ .prefix = "no", .url = "" },
    };
    const with_default = ParseContext{ .namespaces = .{ .default = "http://www.w3.org/1999/xhtml", .prefixes = &prefixes } };
    try expectWritten(&.{
        .{ "svg|rect", "svg|rect" },
        .{ "h|div", "div" },
        .{ "no|a", "|a" },
        .{ "*|rect", "*|rect" },
        .{ "|rect", "|rect" },
        .{ "rect", "rect" },
        .{ "*|*", "*|*" },
        .{ "*|*.a", "*|*.a" },
        .{ "*.a", ".a" },
        .{ "svg|*.a", "svg|*.a" },
        .{ "[svg|href]", "[svg|href]" },
        .{ "[*|href]", "[*|href]" },
        .{ "[|href]", "[href]" },
        .{ "foo|rect", null },
        .{ "[foo|href]", null },
        .{ "svg|", null },
        .{ "svg | rect", null },
    }, with_default);
    try expectWritten(&.{
        .{ "*|*", "*" },
        .{ "*|*:has(*)", ":has(*)" },
        .{ ":not(*|*)", ":not(*)" },
        .{ "*|a", "a" },
        .{ "svg|a", "svg|a" },
    }, .{ .namespaces = .{ .prefixes = &prefixes } });
}

test "selectors: specificity" {
    const cases = [_]struct { []const u8, [3]u32 }{
        .{ "*", .{ 0, 0, 0 } },
        .{ "li", .{ 0, 0, 1 } },
        .{ "ul li", .{ 0, 0, 2 } },
        .{ "ul ol+li", .{ 0, 0, 3 } },
        .{ "h1 + *[rel=up]", .{ 0, 1, 1 } },
        .{ "ul ol li.red", .{ 0, 1, 3 } },
        .{ "li.red.level", .{ 0, 2, 1 } },
        .{ "#x34y", .{ 1, 0, 0 } },
        .{ "#s12:not(FOO)", .{ 1, 0, 1 } },
        .{ ".foo :is(.bar, #baz)", .{ 1, 1, 0 } },
        .{ ":where(#a) .b", .{ 0, 1, 0 } },
        .{ ":is(a, :unknown)", .{ 0, 0, 1 } },
        .{ ":nth-child(2n of .a, #b)", .{ 1, 1, 0 } },
        .{ ":nth-last-child(2)", .{ 0, 1, 0 } },
        .{ "::before", .{ 0, 0, 1 } },
        .{ "a:before", .{ 0, 0, 2 } },
        .{ "::view-transition-group(*)", .{ 0, 0, 0 } },
        .{ "::view-transition-group(x)", .{ 0, 0, 1 } },
        .{ ":has(> .a, #b)", .{ 1, 0, 0 } },
        .{ "::slotted(.a)", .{ 0, 1, 1 } },
        .{ ":host", .{ 0, 1, 0 } },
        .{ ":host(.a)", .{ 0, 2, 0 } },
        .{ ":host-context(.a)", .{ 0, 2, 0 } },
        .{ ":host-context(div#a)", .{ 1, 1, 1 } },
        .{ "::part(x)", .{ 0, 0, 1 } },
        .{ "::part(x y)", .{ 0, 0, 1 } },
        .{ ":host::part(x):hover", .{ 0, 2, 1 } },
        .{ ".a > slot::slotted(p.b)", .{ 0, 2, 3 } },
        .{ "&", .{ 0, 0, 0 } },
        .{ ":where(&) .a", .{ 0, 1, 0 } },
    };
    for (cases) |case| {
        var values = try syntax.read(test_memory, case[0], .{});
        defer values.deinit(test_memory);
        var list = (try parse(test_memory, &values, values.all(), .{})).?;
        defer list.deinit(test_memory);
        testing.expectEqual(specificity(case[1][0], case[1][1], case[1][2]), list.items()[0].specificity) catch |err| {
            std.debug.print("\"{s}\": {any}\n", .{ case[0], specificityParts(list.items()[0].specificity) });
            return err;
        };
    }
    try testing.expect(specificity(0, 1, 0) > specificity(0, 0, 1023));
    try testing.expectEqual(specificity(1023, 0, 1023), addSpecificity(specificity(1000, 0, 1000), specificity(100, 0, 100)));
}

test "selectors: rule keys, pseudo-elements and ancestor hashes" {
    var values = try syntax.read(test_memory, "div#a.b, .b span, a.c.d, *, ::before, .x::before, .p > .q ~ .r, ul li", .{});
    defer values.deinit(test_memory);
    var list = (try parse(test_memory, &values, values.all(), .{})).?;
    defer list.deinit(test_memory);
    const items = list.items();
    try testing.expectEqualStrings("a", key(&list, &items[0]).id);
    try testing.expectEqualStrings("span", key(&list, &items[1]).tag);
    try testing.expectEqualStrings("c", key(&list, &items[2]).class);
    try testing.expect(key(&list, &items[3]) == .universal);
    try testing.expect(key(&list, &items[4]) == .universal);
    try testing.expectEqualStrings("x", key(&list, &items[5]).class);
    const all = keys(&list, &items[0]);
    try testing.expectEqualStrings("a", all.id.?);
    try testing.expectEqualStrings("b", all.class.?);
    try testing.expectEqualStrings("div", all.tag.?);
    try testing.expectEqual(Keys{}, keys(&list, &items[4]));
    var more = try syntax.read(test_memory, ":root, [data-mode=dark][lang], :root[data-mode], a[href]", .{});
    defer more.deinit(test_memory);
    var others = (try parse(test_memory, &more, more.all(), .{})).?;
    defer others.deinit(test_memory);
    const kinds = others.items();
    try testing.expect(key(&others, &kinds[0]) == .root);
    try testing.expectEqualStrings("data-mode", key(&others, &kinds[1]).attribute);
    try testing.expect(key(&others, &kinds[2]) == .root);
    try testing.expectEqualStrings("a", key(&others, &kinds[3]).tag);
    var forms = try syntax.read(test_memory, ":is(ul, .x, [y]):hover, :where(.a) :is(ol, *)", .{});
    defer forms.deinit(test_memory);
    var branched = (try parse(test_memory, &forms, forms.all(), .{})).?;
    defer branched.deinit(test_memory);
    const two = branched.items();
    var room: [4]Keys = undefined;
    const found = branchKeys(&branched, &two[0], &room).?;
    try testing.expectEqual(@as(usize, 3), found.len);
    try testing.expectEqualStrings("ul", found[0].tag.?);
    try testing.expectEqualStrings("x", found[1].class.?);
    try testing.expectEqualStrings("y", found[2].attribute.?);
    // `*` has nothing: the selector is filed under nothing.
    try testing.expectEqual(null, branchKeys(&branched, &two[1], &room));
    try testing.expectEqual(Subject{}, subjectOf(&list, &items[0]));
    try testing.expectEqual(Subject{ .pseudo = .before }, subjectOf(&list, &items[5]));
    // What `::slotted()` and `::part()` reach, and its pseudo-element;
    // whether the subject may be a host its tree's rules see.
    var shadow = try syntax.read(test_memory, "::slotted(p)::before, x::part(a):hover, :is(.a, :host(.b)), & .c, :scope, :host-context(.d) p", .{});
    defer shadow.deinit(test_memory);
    var reached = (try parse(test_memory, &shadow, shadow.all(), .{})).?;
    defer reached.deinit(test_memory);
    const ways = reached.items();
    try testing.expectEqual(Subject{ .reach = .slotted, .pseudo = .before }, subjectOf(&reached, &ways[0]));
    try testing.expectEqual(Subject{ .reach = .part }, subjectOf(&reached, &ways[1]));
    try testing.expectEqualSlices(bool, &.{ false, false, true, false, true, false }, &.{
        mayMatchHost(&reached, &ways[0]), mayMatchHost(&reached, &ways[1]), mayMatchHost(&reached, &ways[2]),
        mayMatchHost(&reached, &ways[3]), mayMatchHost(&reached, &ways[4]), mayMatchHost(&reached, &ways[5]),
    });
    try testing.expect(asksAboutHost(&reached));
    try testing.expect(!asksAboutHost(&list));
    try testing.expect(!usesLookAhead(&list));
    // `.b span`: the ancestor's class; `.p > .q ~ .r`: `.p` is the
    // subject's parent, `.q` only a sibling.
    try testing.expectEqual([4]u32{ hashName("b"), 0, 0, 0 }, items[1].ancestors);
    try testing.expectEqual([4]u32{ hashName("p"), 0, 0, 0 }, items[6].ancestors);
    try testing.expectEqual([4]u32{ hashName("UL"), 0, 0, 0 }, items[7].ancestors);

    var has_values = try syntax.read(test_memory, ":has(a), :nth-last-child(1 of :has(b))", .{});
    defer has_values.deinit(test_memory);
    var has = (try parse(test_memory, &has_values, has_values.all(), .{})).?;
    defer has.deinit(test_memory);
    try testing.expect(usesLookAhead(&has));
    try testing.expectEqual(3, has.questions);
}

test "selectors: @supports selector()" {
    const namespaces = Namespaces{ .prefixes = &.{.{ .prefix = "ns", .url = "http://example.com/" }} };
    const cases = [_]struct { []const u8, bool }{
        .{ "a > b", true },     .{ "a, b", false }, .{ ":is(:foo)", false }, .{ ":is(a, b)", true },
        .{ "> a", false },      .{ "ns|a", true },  .{ "no|a", false },      .{ "::before", true },
        .{ ":has(> a)", true }, .{ "", false },     .{ "a,", false },        .{ ":where(:is(a, :foo))", false },
    };
    for (cases) |case| {
        var values = try syntax.read(test_memory, case[0], .{});
        defer values.deinit(test_memory);
        testing.expectEqual(case[1], try supported(test_memory, &values, values.all(), namespaces)) catch |e| {
            std.debug.print("selector({s})\n", .{case[0]});
            return e;
        };
    }
}

test "selectors: one selector written back" {
    var values = try syntax.read(test_memory, "a > b, c", .{});
    defer values.deinit(test_memory);
    var list = (try parse(test_memory, &values, values.all(), .{})).?;
    defer list.deinit(test_memory);
    var buffer: [64]u8 = undefined;
    var writer = Writer.fixed(&buffer);
    try serializeSelector(&writer, &list, &list.items()[0]);
    try testing.expectEqualStrings("a > b", writer.buffered());
}
