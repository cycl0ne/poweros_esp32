// SPDX-License-Identifier: MIT
//! Selectors read from component values into the block a
//! `selectors.SelectorList` is (`selectors.zig` has the types):
//! Selectors 4's grammar, and what browsers check besides it - which
//! pseudo-classes may follow a pseudo-element, that `:has()` holds no
//! `:has()` and no pseudo-element, that `:host()`, `:host-context()`
//! and `::slotted()` hold one compound and no `:has()`.
//!
//! What is being read waits in the `open_` lists, and moves over to the
//! list's own once it is finished, so each compound's simple selectors,
//! each selector's compounds and each list's selectors stand in one run
//! however deep the lists in them go. A forgiving list's item that is no
//! selector takes back what reading it added, and is kept as written.

const std = @import("std");
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const List = memory_zig.List;
const syntax = @import("syntax.zig");
const anb = @import("anb.zig");
const selectors = @import("selectors.zig");

const Error = selectors.Error;
const Simple = selectors.Simple;
const Compound = selectors.Compound;
const Complex = selectors.Complex;
const SelectorList = selectors.SelectorList;
const Span = selectors.Span;
const Piece = selectors.Piece;
const Combinator = selectors.Combinator;
const Namespace = selectors.Namespace;
const PseudoClass = selectors.PseudoClass;
const PseudoElement = selectors.PseudoElement;
const PseudoClassSelector = selectors.PseudoClassSelector;
const PseudoElementSelector = selectors.PseudoElementSelector;
const ParseContext = selectors.ParseContext;
const Specificity = selectors.Specificity;
const add = selectors.addSpecificity;

/// The selectors in `range`, read as `context` says; null when they are
/// not a list of selectors. The list is in `memory`, until its `deinit`.
pub fn parse(memory: Memory, values: *const syntax.Values, range: syntax.Range, context: ParseContext) Error!?SelectorList {
    var p = Parser{ .memory = memory, .values = values, .context = context };
    defer p.deinit();
    const top = try p.list(range, .{
        .relative = switch (context.relative) {
            .none => .none,
            .nesting => .nesting,
            .scope => .scope,
        },
        .pseudo_elements = context.pseudo_elements,
    }) orelse return null;
    return try p.finish(top);
}

/// The most lists a list is read inside - `:is()`, `:not()`, `:where()`,
/// `:has()`, `:nth-child(… of)` and the rest in each other, and the outer
/// rules' lists `&` stands for, which matching goes into as it goes into
/// an `:is()`. A selector with one deeper is none at all, so its rule is
/// dropped: the stack that reading, matching and writing it back take
/// stays in bounds. 32 as Firefox's bug 2019101 proposes for these.
///
/// And the most compounds of a selector in `:has()`: what its argument
/// matched is found by trying each way back from the element it ends at,
/// one call deeper for each compound.
pub const max_depth = 32;

/// What may stand where a list is read.
const Rules = struct {
    /// An item that is no selector is kept, matching nothing (`:is()`,
    /// `:where()`).
    forgiving: bool = false,
    relative: Relative = .none,
    pseudo_elements: bool = true,
    /// In `:has()`, which holds no `:has()`.
    in_has: bool = false,
    /// One compound only: in `:host()`, `:host-context()`, `::slotted()`,
    /// `::cue()` and what they hold, and after a pseudo-element.
    compound_only: bool = false,
    /// In `:is()`, `:where()` or `:not()` after this pseudo-element:
    /// only the pseudo-classes that may follow it.
    after: ?PseudoElement = null,
};

const Relative = enum {
    none,
    /// `:has()`'s: relative to the element it asks about.
    has,
    nesting,
    scope,
};

const Parser = struct {
    memory: Memory,
    values: *const syntax.Values,
    context: ParseContext,
    /// What the list will hold, each in the order it was finished.
    simples: List(Simple) = .{},
    compounds: List(Compound) = .{},
    complexes: List(Complex) = .{},
    text: List(u8) = .{},
    /// What is being read.
    open_simples: List(Simple) = .{},
    open_compounds: List(Compound) = .{},
    open_complexes: List(Complex) = .{},
    /// Look-ahead questions numbered so far.
    questions: u32 = 0,
    /// The `&`s and `:scope`s read so far, at any depth.
    nestings: u32 = 0,
    scopes: u32 = 0,
    /// How many lists the one being read is inside: 0 for the outermost,
    /// 1 in its `:is()`, 2 in an `:is()` in that.
    depth: u32 = 0,
    /// A list lay deeper than `max_depth`: the whole is no selector, a
    /// forgiving list around it too.
    too_deep: bool = false,
    /// The deepest a list read so far goes, counted as `SelectorList.depth`.
    most: u32 = 0,
    /// The default namespace's address, once copied into `text`.
    default_url: ?Piece = null,

    fn deinit(p: *Parser) void {
        p.simples.deinit(p.memory);
        p.compounds.deinit(p.memory);
        p.complexes.deinit(p.memory);
        p.text.deinit(p.memory);
        p.open_simples.deinit(p.memory);
        p.open_compounds.deinit(p.memory);
        p.open_complexes.deinit(p.memory);
    }

    fn push(p: *Parser, comptime T: type, list_: *List(T), item_: T) Error!void {
        if (!list_.append(p.memory, item_)) return error.OutOfMemory;
    }

    fn piece(p: *Parser, bytes: []const u8) Error!Piece {
        const start: u32 = @intCast(p.text.len);
        if (!p.text.appendSlice(p.memory, bytes)) return error.OutOfMemory;
        return .{ .start = start, .len = @intCast(bytes.len) };
    }

    /// A name for `selectors.Names`.
    fn addName(p: *Parser, kind: u8, bytes: []const u8) Error!void {
        try p.push(u8, &p.text, kind);
        if (!p.text.appendSlice(p.memory, bytes)) return error.OutOfMemory;
        try p.push(u8, &p.text, 0);
    }

    const Saved = struct {
        simples: usize,
        compounds: usize,
        complexes: usize,
        text: usize,
        questions: u32,
        nestings: u32,
        scopes: u32,
        default_url: ?Piece,
    };

    fn save(p: *const Parser) Saved {
        return .{
            .simples = p.simples.len,
            .compounds = p.compounds.len,
            .complexes = p.complexes.len,
            .text = p.text.len,
            .questions = p.questions,
            .nestings = p.nestings,
            .scopes = p.scopes,
            .default_url = p.default_url,
        };
    }

    fn restore(p: *Parser, saved: Saved) void {
        p.simples.len = saved.simples;
        p.compounds.len = saved.compounds;
        p.complexes.len = saved.complexes;
        p.text.len = saved.text;
        p.questions = saved.questions;
        p.nestings = saved.nestings;
        p.scopes = saved.scopes;
        p.default_url = saved.default_url;
    }

    // --- the values ------------------------------------------------------------

    fn item(p: *const Parser, index: u32) *const syntax.Value {
        return &p.values.items()[index];
    }

    fn next(p: *const Parser, index: u32) u32 {
        return p.item(index).end;
    }

    fn kindAt(p: *const Parser, index: u32, end: u32) syntax.Kind {
        return if (index >= end) .eof else p.item(index).kind;
    }

    fn isDelim(p: *const Parser, index: u32, end: u32, c: u8) bool {
        return index < end and p.item(index).kind == .delim and p.values.text[p.item(index).from] == c;
    }

    fn name(p: *const Parser, index: u32) []const u8 {
        return p.values.string(p.item(index).value);
    }

    fn skipSpace(p: *const Parser, index: u32, end: u32) u32 {
        var i = index;
        while (i < end and p.item(i).kind == .whitespace) i = p.next(i);
        return i;
    }

    fn findComma(p: *const Parser, start: u32, end: u32) u32 {
        var i = start;
        while (i < end and p.item(i).kind != .comma) i = p.next(i);
        return i;
    }

    /// A bad token, or a closing bracket that closes nothing, anywhere in
    /// the range: what `<any-value>`, a forgiving list's argument, may
    /// not hold.
    fn hasBadValue(p: *const Parser, range: syntax.Range) bool {
        for (p.values.items()[range.start..range.end]) |value| switch (value.kind) {
            .bad_string, .bad_url, .close_paren, .close_square, .close_curly => return true,
            else => {},
        };
        return false;
    }

    /// The range's text as written, white space at its ends left out.
    fn written(p: *const Parser, range: syntax.Range) []const u8 {
        var first: ?u32 = null;
        var last: u32 = 0;
        var i = range.start;
        while (i < range.end) : (i = p.next(i)) {
            if (p.item(i).kind == .whitespace) continue;
            if (first == null) first = i;
            last = i;
        }
        const start = first orelse return "";
        return p.values.text[p.item(start).from..p.item(last).to];
    }

    fn combinatorAt(p: *const Parser, index: u32, end: u32) ?Combinator {
        if (index >= end or p.item(index).kind != .delim) return null;
        return switch (p.values.text[p.item(index).from]) {
            '>' => .child,
            '+' => .next_sibling,
            '~' => .later_sibling,
            else => null,
        };
    }

    // --- lists and selectors ---------------------------------------------------

    /// A comma-separated list of selectors, moved into `complexes` in
    /// one run; null when it is not one, or lies deeper than `max_depth`.
    fn list(p: *Parser, range: syntax.Range, rules: Rules) Error!?Span {
        if (p.depth > max_depth) {
            p.too_deep = true;
            return null;
        }
        p.depth += 1;
        p.most = @max(p.most, p.depth);
        defer p.depth -= 1;
        const base = p.open_complexes.len;
        defer p.open_complexes.len = base;
        if (p.skipSpace(range.start, range.end) >= range.end) {
            if (!rules.forgiving) return null;
            return .{ .first = @intCast(p.complexes.len), .count = 0 };
        }
        if (rules.forgiving and p.hasBadValue(range)) return null;
        var start = range.start;
        while (true) {
            const comma = p.findComma(start, range.end);
            const part = syntax.Range{ .start = start, .end = comma };
            const saved = p.save();
            if (try p.complex(part, rules)) |complex_| {
                try p.push(Complex, &p.open_complexes, complex_);
            } else if (rules.forgiving and !p.too_deep) {
                p.restore(saved);
                // After a scrollbar's part (`::-webkit-scrollbar:is(:hover,
                // .a)`) dropped, not kept as written: Chrome 159 writes
                // it back `:is(:hover)` (r41's review).
                if (!barPart(rules.after)) {
                    const text = try p.piece(p.written(part));
                    try p.push(Complex, &p.open_complexes, .{ .invalid = true, .text = text });
                }
            } else return null;
            if (comma >= range.end) break;
            start = p.next(comma);
        }
        const first: u32 = @intCast(p.complexes.len);
        if (!p.complexes.appendSlice(p.memory, p.open_complexes.items()[base..])) return error.OutOfMemory;
        return .{ .first = first, .count = @intCast(p.open_complexes.len - base) };
    }

    /// One complex selector (a relative one where the rules allow it),
    /// its compounds moved into `compounds`; null when it is none.
    fn complex(p: *Parser, range: syntax.Range, rules: Rules) Error!?Complex {
        const base = p.open_compounds.len;
        defer p.open_compounds.len = base;
        const end = range.end;
        var at = p.skipSpace(range.start, end);
        if (at >= end) return null;
        const nestings = p.nestings;
        const scopes = p.scopes;
        var leading: Combinator = .none;
        if (rules.relative != .none) {
            if (p.combinatorAt(at, end)) |c| {
                leading = c;
                at = p.skipSpace(p.next(at), end);
                if (at >= end) return null;
            }
        }
        var spec: Specificity = 0;
        var combinator: Combinator = .none;
        while (true) {
            const read = try p.compound(&at, end, rules) orelse return null;
            try p.push(Compound, &p.open_compounds, .{ .simples = read.simples, .combinator = combinator });
            spec = add(spec, read.specificity);
            const space = at;
            at = p.skipSpace(at, end);
            if (at >= end) break;
            if (p.combinatorAt(at, end)) |c| {
                combinator = c;
                at = p.skipSpace(p.next(at), end);
                if (at >= end) return null;
            } else if (at > space) {
                combinator = .descendant;
            } else return null;
            // No combinator after a pseudo-element, nor where one
            // compound is all there may be.
            if (rules.compound_only or read.pseudo_element) return null;
        }
        // A selector in `:has()` is matched a call deeper for each
        // compound.
        if (rules.relative == .has and p.open_compounds.len - base > max_depth) {
            p.too_deep = true;
            return null;
        }
        var relative = leading;
        switch (rules.relative) {
            .none => {},
            .has => {
                if (leading == .none) relative = .descendant;
            },
            .scope => {
                if (leading == .none and p.nestings == nestings and p.scopes == scopes) relative = .descendant;
            },
            .nesting => {
                relative = .none;
                if (leading != .none or p.nestings == nestings) {
                    if (!p.throughParent()) return null;
                    try p.prependNesting(base, if (leading != .none) leading else .descendant);
                    spec = add(spec, p.parentSpecificity());
                }
            },
        }
        const compounds: Span = .{ .first = @intCast(p.compounds.len), .count = @intCast(p.open_compounds.len - base) };
        if (!p.compounds.appendSlice(p.memory, p.open_compounds.items()[base..])) return error.OutOfMemory;
        return .{
            .compounds = compounds,
            .leading = relative,
            .specificity = spec,
            .ancestors = p.ancestorHashes(compounds),
        };
    }

    /// `&` put before the compounds read from `base` on, which stand to
    /// it as `combinator` says.
    fn prependNesting(p: *Parser, base: usize, combinator: Combinator) Error!void {
        const simple: u32 = @intCast(p.simples.len);
        try p.push(Simple, &p.simples, .nesting);
        p.open_compounds.items()[base].combinator = combinator;
        try p.push(Compound, &p.open_compounds, undefined);
        const open = p.open_compounds.items();
        std.mem.copyBackwards(Compound, open[base + 1 ..], open[base .. open.len - 1]);
        open[base] = .{ .simples = .{ .first = simple, .count = 1 } };
        p.nestings += 1;
    }

    /// `&` read in a list `depth` deep: matching goes on from here into
    /// the outer rule's list, and as deep again as that one goes. False,
    /// and the whole no selector, where that is deeper than `max_depth`.
    fn throughParent(p: *Parser) bool {
        const parent = p.context.parent orelse return true;
        const through = p.depth + parent.depth;
        if (through > max_depth + 1) {
            p.too_deep = true;
            return false;
        }
        p.most = @max(p.most, through);
        return true;
    }

    const Read = struct { simples: Span, specificity: Specificity, pseudo_element: bool };

    /// One compound selector from `at.*` on, its simple selectors moved
    /// into `simples`; null when it is none. It ends at what no simple
    /// selector starts with, which the complex selector looks at.
    fn compound(p: *Parser, at: *u32, end: u32, rules: Rules) Error!?Read {
        const base = p.open_simples.len;
        defer p.open_simples.len = base;
        var spec: Specificity = 0;
        // The last pseudo-element read: what follows it must be allowed
        // to.
        var element: ?PseudoElement = null;
        var i = at.*;
        switch (try p.typeSelector(&i, end)) {
            .none => {},
            .invalid => return null,
            .simple => |simple| {
                if (rules.after != null) return null;
                if (simple == .type) spec = selectors.one_type;
                try p.push(Simple, &p.open_simples, simple);
            },
        }
        while (i < end) {
            const value = p.item(i);
            const subclass = switch (value.kind) {
                .hash, .open_square => true,
                .delim => p.values.text[value.from] == '.' or p.values.text[value.from] == '&',
                else => false,
            };
            // Only pseudo-classes and pseudo-elements after a
            // pseudo-element.
            if (subclass and (element != null or rules.after != null)) return null;
            switch (value.kind) {
                .hash => {
                    if (!value.flags.id) return null;
                    try p.push(Simple, &p.open_simples, .{ .id = try p.piece(p.name(i)) });
                    spec = add(spec, selectors.one_id);
                    i = value.end;
                },
                .open_square => {
                    const simple = try p.attribute(i) orelse return null;
                    try p.push(Simple, &p.open_simples, simple);
                    spec = add(spec, selectors.one_class);
                    i = value.end;
                },
                .delim => switch (p.values.text[value.from]) {
                    '.' => {
                        const class = value.end;
                        if (p.kindAt(class, end) != .ident) return null;
                        try p.push(Simple, &p.open_simples, .{ .class = try p.piece(p.name(class)) });
                        spec = add(spec, selectors.one_class);
                        i = p.next(class);
                    },
                    '&' => {
                        if (!p.throughParent()) return null;
                        try p.push(Simple, &p.open_simples, .nesting);
                        spec = add(spec, p.parentSpecificity());
                        p.nestings += 1;
                        i = value.end;
                    },
                    else => break,
                },
                .colon => {
                    const read = try p.pseudo(&i, end, rules, element) orelse return null;
                    switch (read.simple) {
                        .pseudo_element => |pe| {
                            if (!rules.pseudo_elements or rules.after != null) return null;
                            if (element) |before| if (!selectors.mayFollowElement(before, pe.element)) return null;
                            if (element == .column and pe.element == .scroll_marker) {
                                // `::column::scroll-marker` (1.47): one
                                // pseudo-element, of both's specificity.
                                element = .column_scroll_marker;
                                const last = &p.open_simples.items()[p.open_simples.len - 1];
                                last.pseudo_element.element = .column_scroll_marker;
                                spec = add(spec, read.specificity);
                                continue;
                            }
                            if ((element == .before or element == .after) and pe.element == .marker and p.open_simples.items()[p.open_simples.len - 1] == .pseudo_element) {
                                // `::before::marker` and `::after::marker`
                                // (1.48): one pseudo-element, of both's
                                // specificity, as `StylePseudo` asks for it;
                                // with a pseudo-class between, still two,
                                // which match nothing.
                                const nested: PseudoElement = if (element == .before) .before_marker else .after_marker;
                                const last = &p.open_simples.items()[p.open_simples.len - 1];
                                element = nested;
                                last.pseudo_element.element = nested;
                                spec = add(spec, read.specificity);
                                continue;
                            }
                            element = pe.element;
                        },
                        .pseudo_class => |pc| {
                            if (element) |before| if (!selectors.mayFollow(before, pc.class)) return null;
                            if (rules.after) |before| if (!selectors.mayFollow(before, pc.class)) return null;
                        },
                        else => unreachable,
                    }
                    try p.push(Simple, &p.open_simples, read.simple);
                    spec = add(spec, read.specificity);
                },
                else => break,
            }
        }
        if (p.open_simples.len == base) return null;
        at.* = i;
        const simples: Span = .{ .first = @intCast(p.simples.len), .count = @intCast(p.open_simples.len - base) };
        if (!p.simples.appendSlice(p.memory, p.open_simples.items()[base..])) return error.OutOfMemory;
        return .{ .simples = simples, .specificity = spec, .pseudo_element = element != null };
    }

    const TypeRead = union(enum) { none, invalid, simple: Simple };

    /// A type or universal selector, with its namespace prefix.
    fn typeSelector(p: *Parser, at: *u32, end: u32) Error!TypeRead {
        const i = at.*;
        if (i >= end) return .none;
        var namespace: ?Namespace = null;
        var target = i;
        if (p.item(i).kind == .ident or p.isDelim(i, end, '*')) {
            const bar = p.next(i);
            if (p.isDelim(bar, end, '|')) {
                target = p.next(bar);
                if (p.item(i).kind == .ident) {
                    namespace = try p.prefixed(p.name(i)) orelse return .invalid;
                } else namespace = .{ .kind = .any, .written = .any };
            }
        } else if (p.isDelim(i, end, '|')) {
            target = p.next(i);
            namespace = .{ .kind = .none, .written = .none };
        } else return .none;
        const is_name = p.kindAt(target, end) == .ident;
        if (!is_name and !p.isDelim(target, end, '*')) return .invalid;
        const ns = namespace orelse try p.defaultNamespace();
        at.* = p.next(target);
        if (is_name) return .{ .simple = .{ .type = .{ .name = try p.piece(p.name(target)), .namespace = ns } } };
        return .{ .simple = .{ .universal = ns } };
    }

    /// A type selector's namespace when no prefix is written.
    fn defaultNamespace(p: *Parser) Error!Namespace {
        const url = p.context.namespaces.default orelse return .{};
        if (url.len == 0) return .{ .kind = .none };
        if (p.default_url == null) p.default_url = try p.piece(url);
        return .{ .kind = .url, .url = p.default_url.? };
    }

    /// `prefix|`'s namespace; null when the prefix is not declared.
    fn prefixed(p: *Parser, prefix: []const u8) Error!?Namespace {
        const url = p.context.namespaces.lookup(prefix) orelse return null;
        return Namespace{
            .kind = if (url.len == 0) .none else .url,
            .written = .prefix,
            .prefix = try p.piece(prefix),
            .url = try p.piece(url),
        };
    }

    /// An attribute selector, from its `[` block.
    fn attribute(p: *Parser, index: u32) Error!?Simple {
        const inside = syntax.inside(p.values, index);
        const end = inside.end;
        var i = p.skipSpace(inside.start, end);
        var selector = selectors.Attribute{ .name = .{} };
        var name_at: u32 = undefined;
        if (p.kindAt(i, end) == .ident) {
            const bar = p.next(i);
            if (p.isDelim(bar, end, '|') and p.kindAt(p.next(bar), end) == .ident) {
                selector.namespace = try p.prefixed(p.name(i)) orelse return null;
                name_at = p.next(bar);
            } else name_at = i;
        } else if (p.isDelim(i, end, '*') or p.isDelim(i, end, '|')) {
            const any = p.isDelim(i, end, '*');
            const bar = if (any) p.next(i) else i;
            if (!p.isDelim(bar, end, '|') or p.kindAt(p.next(bar), end) != .ident) return null;
            selector.namespace = if (any) .{ .kind = .any, .written = .any } else .{ .kind = .none, .written = .none };
            name_at = p.next(bar);
        } else return null;
        selector.name = try p.piece(p.name(name_at));
        i = p.skipSpace(p.next(name_at), end);
        if (i >= end) return .{ .attribute = selector };
        // The operator: `=`, or one of five delims and `=`.
        if (p.isDelim(i, end, '=')) {
            selector.operator = .equals;
            i = p.next(i);
        } else {
            if (p.item(i).kind != .delim) return null;
            selector.operator = switch (p.values.text[p.item(i).from]) {
                '~' => .includes,
                '|' => .dash,
                '^' => .prefix,
                '$' => .suffix,
                '*' => .substring,
                else => return null,
            };
            const equals = p.next(i);
            if (!p.isDelim(equals, end, '=')) return null;
            i = p.next(equals);
        }
        i = p.skipSpace(i, end);
        switch (p.kindAt(i, end)) {
            .ident, .string => selector.value = try p.piece(p.name(i)),
            else => return null,
        }
        i = p.skipSpace(p.next(i), end);
        if (i < end) {
            if (p.item(i).kind != .ident) return null;
            const flag = p.name(i);
            if (std.ascii.eqlIgnoreCase(flag, "i")) {
                selector.case = .insensitive;
            } else if (std.ascii.eqlIgnoreCase(flag, "s")) {
                selector.case = .sensitive;
            } else return null;
            i = p.skipSpace(p.next(i), end);
        }
        if (i < end) return null;
        return .{ .attribute = selector };
    }

    // --- pseudo-classes and pseudo-elements ------------------------------------

    const PseudoRead = struct { simple: Simple, specificity: Specificity };

    /// A pseudo-class or pseudo-element, from its colon; `element` the
    /// compound's pseudo-element before it, if any.
    fn pseudo(p: *Parser, at: *u32, end: u32, rules: Rules, element: ?PseudoElement) Error!?PseudoRead {
        var i = p.next(at.*);
        var double = false;
        if (p.kindAt(i, end) == .colon) {
            double = true;
            i = p.next(i);
        }
        if (i >= end) return null;
        const value = p.item(i);
        const text = p.name(i);
        at.* = value.end;
        switch (value.kind) {
            .ident => {
                if (double) {
                    if (PseudoElement.lookup(text, false)) |which| return .{ .simple = .{ .pseudo_element = .{ .element = which } }, .specificity = selectors.one_type };
                    // WebKit's (1.44), as Chrome 159 reads any.
                    const which = PseudoElement.webkit(text) orelse return null;
                    var selector = PseudoElementSelector{ .element = which, .webkit = true };
                    if (which == .webkit_custom) selector.names = try p.piece(text);
                    return .{ .simple = .{ .pseudo_element = selector }, .specificity = selectors.one_type };
                }
                if (PseudoClass.lookup(text, false)) |class| {
                    if (class == .internal_base_select and !p.context.user_agent) return null;
                    if (class == .scope) p.scopes += 1;
                    return .{ .simple = .{ .pseudo_class = .{ .class = class } }, .specificity = selectors.one_class };
                }
                const which = PseudoElement.lookup(text, false) orelse return null;
                if (!which.legacy()) return null;
                return .{ .simple = .{ .pseudo_element = .{ .element = which, .legacy = true } }, .specificity = selectors.one_type };
            },
            .function => {
                const inside = syntax.inside(p.values, i);
                if (double) return p.elementFunction(text, inside);
                return p.classFunction(text, inside, rules, element orelse rules.after);
            },
            else => return null,
        }
    }

    fn barPart(after: ?PseudoElement) bool {
        const e = after orelse return false;
        return switch (e) {
            .webkit_scrollbar, .webkit_scrollbar_button, .webkit_scrollbar_track, .webkit_scrollbar_track_piece, .webkit_scrollbar_thumb, .webkit_scrollbar_corner, .webkit_resizer => true,
            else => false,
        };
    }

    fn classFunction(p: *Parser, text: []const u8, inside: syntax.Range, rules: Rules, after: ?PseudoElement) Error!?PseudoRead {
        const class = PseudoClass.lookup(text, true) orelse return null;
        var selector = PseudoClassSelector{ .class = class };
        var spec: Specificity = selectors.one_class;
        switch (class) {
            // Compounds alone, none forgiven, of a class's specificity,
            // as Blink reads `:-webkit-any()` (1.44).
            .webkit_any => selector.list = try p.list(inside, .{
                .pseudo_elements = false,
                .in_has = true,
                .compound_only = true,
            }) orelse return null,
            .is, .where, .not => {
                selector.list = try p.list(inside, .{
                    .forgiving = class != .not and p.context.forgiving,
                    .pseudo_elements = false,
                    .in_has = rules.in_has,
                    .compound_only = rules.compound_only or after != null,
                    .after = after,
                }) orelse return null;
                spec = if (class == .where) 0 else p.maxSpecificity(selector.list);
            },
            .has => {
                if (rules.in_has or after != null) return null;
                selector.list = try p.list(inside, .{
                    .relative = .has,
                    .pseudo_elements = false,
                    .in_has = true,
                    .compound_only = rules.compound_only,
                }) orelse return null;
                spec = p.maxSpecificity(selector.list);
                selector.question = p.ask();
            },
            .nth_child, .nth_last_child, .nth_of_type, .nth_last_of_type => {
                var numbers = inside;
                if (class == .nth_child or class == .nth_last_child) {
                    if (p.findOf(inside)) |of| {
                        numbers.end = of;
                        selector.list = try p.list(.{ .start = p.next(of), .end = inside.end }, .{
                            .pseudo_elements = false,
                            .in_has = rules.in_has,
                            .compound_only = rules.compound_only,
                        }) orelse return null;
                        spec = add(spec, p.maxSpecificity(selector.list));
                        if (class == .nth_last_child) selector.question = p.ask();
                    }
                }
                const value = anb.parse(p.values, numbers) orelse return null;
                selector.a = value.a;
                selector.b = value.b;
            },
            .lang => selector.names = try p.nameList(inside, true) orelse return null,
            .active_view_transition_type => selector.names = try p.nameList(inside, false) orelse return null,
            .state => selector.names = try p.oneName(inside, false) orelse return null,
            .dir => selector.names = try p.oneName(inside, true) orelse return null,
            .host, .host_context => {
                // One compound, and no `:has()` in it, as Blink reads
                // them: a rule with another is dropped.
                selector.list = try p.list(inside, .{
                    .pseudo_elements = false,
                    .in_has = true,
                    .compound_only = true,
                }) orelse return null;
                if (selector.list.count != 1) return null;
                spec = add(spec, p.maxSpecificity(selector.list));
            },
            else => return null,
        }
        return .{ .simple = .{ .pseudo_class = selector }, .specificity = spec };
    }

    fn elementFunction(p: *Parser, text: []const u8, inside: syntax.Range) Error!?PseudoRead {
        const which = PseudoElement.lookup(text, true) orelse return null;
        var selector = PseudoElementSelector{ .element = which, .function = true };
        var spec: Specificity = selectors.one_type;
        switch (which) {
            .part => selector.names = try p.partNames(inside) orelse return null,
            .highlight => selector.names = try p.oneName(inside, false) orelse return null,
            // `::scroll-button()` (1.47): a logical name its own button,
            // `*` and a physical name all four's.
            .scroll_button_block_start => {
                const at = p.skipSpace(inside.start, inside.end);
                if (at >= inside.end) return null;
                if (p.skipSpace(p.next(at), inside.end) < inside.end) return null;
                const value = p.item(at);
                if (value.kind == .delim and p.values.text[value.from] == '*') {
                    selector.button = .any;
                } else {
                    if (value.kind != .ident) return null;
                    const word = p.name(at);
                    const names = [_]struct { []const u8, PseudoElement, selectors.ScrollButton }{
                        .{ "block-start", .scroll_button_block_start, .logical },
                        .{ "inline-start", .scroll_button_inline_start, .logical },
                        .{ "inline-end", .scroll_button_inline_end, .logical },
                        .{ "block-end", .scroll_button_block_end, .logical },
                        .{ "up", .scroll_button_block_start, .up },
                        .{ "down", .scroll_button_block_start, .down },
                        .{ "left", .scroll_button_block_start, .left },
                        .{ "right", .scroll_button_block_start, .right },
                    };
                    for (names) |one| {
                        if (std.ascii.eqlIgnoreCase(word, one[0])) {
                            selector.element = one[1];
                            selector.button = one[2];
                            break;
                        }
                    } else return null;
                }
            },
            // `::picker(select)`, the one picker there is (1.47).
            .picker_select => {
                const at = p.skipSpace(inside.start, inside.end);
                if (p.kindAt(at, inside.end) != .ident or !std.ascii.eqlIgnoreCase(p.name(at), "select")) return null;
                if (p.skipSpace(p.next(at), inside.end) < inside.end) return null;
            },
            .slotted, .cue => {
                // `::slotted()` holds no `:has()` in Blink.
                selector.list = try p.list(inside, .{ .pseudo_elements = false, .compound_only = true, .in_has = which == .slotted }) orelse return null;
                if (which == .slotted) {
                    if (selector.list.count != 1) return null;
                    spec = add(spec, p.maxSpecificity(selector.list));
                }
            },
            .view_transition_group, .view_transition_image_pair, .view_transition_old, .view_transition_new => {
                const any = try p.transitionNames(inside, &selector.names) orelse return null;
                if (any) spec = 0;
            },
            else => return null,
        }
        return .{ .simple = .{ .pseudo_element = selector }, .specificity = spec };
    }

    /// The next look-ahead question's number.
    fn ask(p: *Parser) u32 {
        p.questions += 1;
        return p.questions - 1;
    }

    /// `:nth-child()`'s `of`, on the function's own level.
    fn findOf(p: *const Parser, range: syntax.Range) ?u32 {
        var i = range.start;
        while (i < range.end) : (i = p.next(i)) {
            if (p.item(i).kind == .ident and std.ascii.eqlIgnoreCase(p.name(i), "of")) return i;
        }
        return null;
    }

    /// The range's names, as `selectors.Names` holds them.
    fn namesFrom(p: *const Parser, start: usize) Piece {
        return .{ .start = @intCast(start), .len = @intCast(p.text.len - start) };
    }

    /// One identifier; `:dir()`'s `ltr` and `rtl` kept in lower case.
    fn oneName(p: *Parser, range: syntax.Range, direction: bool) Error!?Piece {
        const i = p.skipSpace(range.start, range.end);
        if (p.kindAt(i, range.end) != .ident) return null;
        if (p.skipSpace(p.next(i), range.end) < range.end) return null;
        const start = p.text.len;
        const text = p.name(i);
        if (direction and std.ascii.eqlIgnoreCase(text, "ltr")) {
            try p.addName('i', "ltr");
        } else if (direction and std.ascii.eqlIgnoreCase(text, "rtl")) {
            try p.addName('i', "rtl");
        } else try p.addName('i', text);
        return p.namesFrom(start);
    }

    /// Comma-separated identifiers, or strings too (`:lang()`).
    fn nameList(p: *Parser, range: syntax.Range, strings: bool) Error!?Piece {
        const start = p.text.len;
        var i = range.start;
        var want_name = true;
        while (true) {
            i = p.skipSpace(i, range.end);
            if (i >= range.end) break;
            const value = p.item(i);
            if (want_name) {
                switch (value.kind) {
                    .ident => try p.addName('i', p.name(i)),
                    .string => if (strings) try p.addName('s', p.name(i)) else return null,
                    else => return null,
                }
            } else if (value.kind != .comma) return null;
            want_name = !want_name;
            i = value.end;
        }
        if (want_name) return null;
        return p.namesFrom(start);
    }

    /// `::part()`'s identifiers, white space between them.
    fn partNames(p: *Parser, range: syntax.Range) Error!?Piece {
        const start = p.text.len;
        var i = p.skipSpace(range.start, range.end);
        if (i >= range.end) return null;
        while (i < range.end) {
            if (p.item(i).kind != .ident) return null;
            try p.addName('i', p.name(i));
            i = p.skipSpace(p.next(i), range.end);
        }
        return p.namesFrom(start);
    }

    /// A view transition's name (`*` for any) and classes; whether it is
    /// `*` alone, which counts nothing; null when it is none.
    fn transitionNames(p: *Parser, range: syntax.Range, names: *Piece) Error!?bool {
        const start = p.text.len;
        const end = range.end;
        var i = p.skipSpace(range.start, end);
        var any = false;
        if (p.isDelim(i, end, '*')) {
            try p.addName('*', "");
            any = true;
            i = p.next(i);
        } else if (p.kindAt(i, end) == .ident) {
            try p.addName('i', p.name(i));
            i = p.next(i);
        }
        while (p.isDelim(i, end, '.')) {
            const class = p.next(i);
            if (p.kindAt(class, end) != .ident) return null;
            try p.addName('.', p.name(class));
            any = false;
            i = p.next(class);
        }
        if (p.text.len == start or p.skipSpace(i, end) < end) return null;
        names.* = p.namesFrom(start);
        return any;
    }

    // --- specificity, hashes, the block ----------------------------------------

    fn maxSpecificity(p: *const Parser, span: Span) Specificity {
        var most: Specificity = 0;
        for (p.complexes.items()[span.first..][0..span.count]) |c| {
            if (!c.invalid) most = @max(most, c.specificity);
        }
        return most;
    }

    /// What `&` counts: the outer rule's most specific selector, or
    /// nothing where `&` is `:where(:scope)`.
    fn parentSpecificity(p: *const Parser) Specificity {
        const parent = p.context.parent orelse return 0;
        var most: Specificity = 0;
        for (parent.items()) |c| most = @max(most, c.specificity);
        return most;
    }

    /// The hashes the subject's ancestors must have: from the compounds
    /// a descendant or child combinator puts above it, nearest first -
    /// ids, then classes, then names. Not one a sibling combinator puts
    /// beside an ancestor (`.q` of `.q + div span`): that is no
    /// ancestor, as Blink's descendant hashes skip it.
    fn ancestorHashes(p: *const Parser, span: Span) [4]u32 {
        var hashes: [4]u32 = .{ 0, 0, 0, 0 };
        var n: usize = 0;
        const compounds = p.compounds.items()[span.first..][0..span.count];
        var ancestor = false;
        var i = compounds.len;
        while (i > 1 and n < hashes.len) {
            const link = compounds[i - 1].combinator;
            const up = link == .descendant or link == .child;
            if (up) ancestor = true;
            i -= 1;
            if (!ancestor or !up) continue;
            const simples = p.simples.items()[compounds[i - 1].simples.first..][0..compounds[i - 1].simples.count];
            for (0..3) |round| {
                for (simples) |simple| {
                    if (n == hashes.len) break;
                    const piece_: ?Piece = switch (simple) {
                        .id => |id| if (round == 0) id else null,
                        .class => |class| if (round == 1) class else null,
                        .type => |t| if (round == 2) t.name else null,
                        else => null,
                    };
                    if (piece_) |one| {
                        hashes[n] = selectors.hashName(p.text.items()[one.start..][0..one.len]);
                        n += 1;
                    }
                }
            }
        }
        return hashes;
    }

    /// The list in one block: its simple selectors, compounds, complex
    /// selectors, a copy of the outer rule's list, and its text.
    fn finish(p: *Parser, top: Span) Error!SelectorList {
        var size: usize = 0;
        const simples_at = size;
        size = alignUp(size + p.simples.len * @sizeOf(Simple));
        const compounds_at = size;
        size = alignUp(size + p.compounds.len * @sizeOf(Compound));
        const complexes_at = size;
        size = alignUp(size + p.complexes.len * @sizeOf(Complex));
        const parent_at = size;
        if (p.context.parent != null) size = alignUp(size + @sizeOf(SelectorList));
        const default_namespace = if (p.context.namespaces.default) |url| try p.piece(url) else null;
        const text_at = size;
        size = alignUp(size + p.text.len);
        const block = p.memory.alloc(u64, size / 8) orelse return error.OutOfMemory;
        const bytes: [*]u8 = @ptrCast(block.ptr);
        const simples: [*]Simple = @ptrCast(@alignCast(bytes + simples_at));
        @memcpy(simples[0..p.simples.len], p.simples.items());
        const compounds: [*]Compound = @ptrCast(@alignCast(bytes + compounds_at));
        @memcpy(compounds[0..p.compounds.len], p.compounds.items());
        const complexes: [*]Complex = @ptrCast(@alignCast(bytes + complexes_at));
        @memcpy(complexes[0..p.complexes.len], p.complexes.items());
        @memcpy(bytes[text_at..][0..p.text.len], p.text.items());
        var result = SelectorList{
            .simples = simples[0..p.simples.len],
            .compounds = compounds[0..p.compounds.len],
            .complexes = complexes[0..p.complexes.len],
            .text = bytes[text_at..][0..p.text.len],
            .top = top,
            .default_namespace = default_namespace,
            .questions = p.questions,
            .depth = @max(p.most, 1),
            .block = block,
        };
        if (p.context.parent) |parent| {
            const copy: *SelectorList = @ptrCast(@alignCast(bytes + parent_at));
            copy.* = parent.*;
            copy.block = &.{};
            result.parent = copy;
        }
        return result;
    }
};

fn alignUp(size: usize) usize {
    return (size + 7) & ~@as(usize, 7);
}
