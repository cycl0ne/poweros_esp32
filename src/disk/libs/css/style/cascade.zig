// SPDX-License-Identifier: MIT
//! The cascade: sheets put in order, and a tree walked through them, each
//! element answered with its computed style (the plan's §3.3).
//!
//! **The sheets** are flattened once into an index: each sheet where it
//! stands - its imports first, in the layer and under the media they name
//! -, its layers put in one order with every other sheet's of its origin
//! (CSS Cascade 5), and each complex selector of each rule filed under
//! what its subject must have - an id, a class, a name - as browsers file
//! them, so an element is matched against the rules that could match it.
//!
//! **The walk** is the caller's: `enter` an element as it is reached in
//! document order, `leave` it once its children are done. The cascade
//! keeps the open elements and the siblings before each, which is all a
//! selector looks at, and a Bloom filter of the open elements' names,
//! ids and classes that passes over most rules a descendant selector
//! cannot match. A shadow tree is walked inside its host's walk
//! (`enterShadow`): the selectors see nothing above it, and its top
//! elements inherit from its host (CSS Scoping 1, SVG 2's `use`).
//!
//! **Shadow trees from markup** (row 19, as Blink styles them). A page's
//! sheet is of a tree (`Sheet.tree`): its rules are filed apart, with
//! layers of their own, and style that tree's elements alone; the user
//! agent's and the user's style every tree. While no sheet is of a
//! shadow tree the document's rules are filed with the user agent's, and
//! an element is looked up once, as before row 19. The walk is the flat tree's:
//! each open element keeps its parent in its own tree (`Level`) - an
//! element put in a slot has the slot's host for one -, and `treeOf`
//! makes the tree the selectors read from them, a shadow tree's host
//! featureless at its top where the tree is the host's `shadow_tree`.
//! An element is matched in its own tree; as a host by its shadow
//! tree's `:host` rules; put in a slot, by the `::slotted()` rules of
//! the slot's tree and of the slots that one is put in; as a part, by
//! the `::part()` rules of its host's tree, and out through the hosts
//! that export it. Each way is a context (`Matched.context`), sorted
//! before the style attribute and the layers. The Bloom filter holds the
//! flat tree's open elements: more than any tree's ancestors, so it
//! passes over no rule that could match.
//!
//! **Each element** is cascaded as CSS Cascade 5 and 6 say: the
//! declarations that apply sorted by origin and importance, context, the
//! style attribute, layer, scope's nearness, specificity and order; for each
//! property the one on top, `revert`, `revert-layer` and `revert-rule`
//! looking further down; logical properties put on the sides the
//! element's writing mode and direction make them; custom properties
//! worked out, `var()` put in, a cycle invalid; and the values computed
//! (`computed.zig`), each group kept once (`intern.zig`).

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const properties = @import("properties.zig");
const computed = @import("computed.zig");
const anchors = @import("anchors.zig");
const fontrules = @import("fontrules.zig");
const counter_styles = @import("counter_styles.zig");
const custom = @import("custom.zig");
const intern = @import("intern.zig");
const element = @import("element.zig");
const sheet_module = @import("sheet.zig");
const Sheet = sheet_module.Sheet;
const Origin = sheet_module.Origin;
const selectors = @import("selectors.zig");
const media = @import("media.zig");
const values_module = @import("values.zig");
const animations = @import("animations.zig");
const interpolate = @import("interpolate.zig");
const transitions = @import("transitions.zig");
const zoom_module = @import("zoom.zig");

pub const Error = error{OutOfMemory};

const none = sheet_module.none;

/// What a cascade is made with, and remade with when it is reset.
pub const Settings = struct {
    /// The viewport, in CSS pixels.
    width: f64 = 1024,
    height: f64 = 768,
    /// The user prefers a dark scheme.
    dark: bool = false,
    /// Dots per CSS inch.
    dpi: f64 = 96,
    /// `medium`, in pixels.
    font_size: f64 = 16,
    /// `medium` for a text in `monospace` alone, in pixels.
    monospace_size: f64 = 13,
    palette: ?*const css.Palette = null,
    font_hook: ?*const css.FontHook = null,
    quirks: bool = false,
    /// The document's language where its root names none.
    language: []const u8 = "",
    /// The user prefers less motion: `prefers-reduced-motion: reduce`
    /// (1.17, `CSSA_ReducedMotion`).
    reduced_motion: bool = false,
    more_contrast: bool = false,
    print: bool = false,
    /// This walk only works out the look-ahead marks (`:has()` ...): no
    /// style is made.
    mark_walk: bool = false,
    /// How many walks may style ahead at once, the caller's among them
    /// (1.30, `CSSA_Workers`): no more than the helpers' cores.
    workers: u32 = 1,
};

// --- the index ------------------------------------------------------------------------

/// A sheet where it stands in the cascade: added, or imported by one that
/// is.
const Occurrence = struct {
    sheet: *const Sheet,
    origin: Origin,
    /// The tree whose sheet it is (row 19): the added sheet's
    /// `CSSA_Tree`, an import's that of the sheet it is imported by.
    tree: u32 = 0,
    /// Its layers' nodes in the cascade's tree, from `layer_map`.
    layer_map: u32,
    /// The node its rules outside any layer of its own are in: the
    /// import's layer, or the origin's root.
    base_layer: u32,
    /// Whether its media (the import's, the sheet's own) hold.
    active: bool,
    /// Its conditions' answers, from `condition_answers`.
    conditions: u32,
    /// The number of its first rule among all the cascade's.
    first_rule: u32,
};

/// A layer of the cascade's: its name in its parent, its children in
/// order, and its place in the order of all (after its children).
const LayerNode = struct {
    parent: u32,
    name: []const u8,
    first_child: u32 = none,
    last_child: u32 = none,
    next: u32 = none,
    rank: u16 = 0,
};

/// One complex selector of a rule, filed.
const Entry = struct {
    occurrence: u32,
    /// The rule's index in its sheet.
    rule: u32,
    /// The selector's index in its rule's list.
    complex: u32,
    specificity: u32,
    /// 0 for the element itself, else the pseudo-element's `Pseudo` plus
    /// one; `unstyled` for one `StylePseudo` is never asked for.
    pseudo: u8,
    /// The rule is under an `@container` condition, asked of each
    /// element it matches (row 13).
    container: bool = false,
    /// The rule is under `@starting-style`: it holds for an element
    /// styled for its starting style alone (1.17).
    starting: bool = false,
    /// What its subject styles (row 19): the element it matches, or the
    /// one `::slotted()` or `::part()` reaches; `pseudo` is that one's.
    reach: selectors.Subject.Reach = .element,
    /// The selector's `Complex.ancestors`, kept here so that a rule the
    /// Bloom filter passes over is not read further.
    ancestors: [4]u32 = .{ 0, 0, 0, 0 },
    /// The states the element its subject compound is matched at must
    /// have (`requiredStates`): one that lacks any is passed over.
    states: u64 = 0,
};

/// The `element.State` bits a selector's subject compound asks of the
/// element it is matched at, each set: the pseudo-classes of its own
/// that test a state alone - not those in a list it holds, nor those
/// after a pseudo-element, which are asked of another element or of the
/// pseudo-element's states.
fn requiredStates(list: *const selectors.SelectorList, complex: *const selectors.Complex) u64 {
    if (complex.invalid or complex.compounds.count == 0) return 0;
    const compounds = list.compoundsOf(complex);
    var states: u64 = 0;
    for (list.simplesOf(&compounds[compounds.len - 1])) |simple| switch (simple) {
        .pseudo_class => |pc| if (selectors.stateOf(pc.class)) |bit| {
            states |= @as(u64, 1) << bit;
        },
        .pseudo_element => break,
        else => {},
    };
    return states;
}

const unstyled: u8 = 0xFF;

/// The rules of one tree filed (row 19): those of a shadow tree's author
/// sheets, or of the document's; or those of the user agent's and the
/// user's, which every tree's elements are matched against.
const Filed = struct {
    tree: u32 = 0,
    ids: Buckets = .{},
    classes: Buckets = .{},
    tags: Buckets = .{},
    /// By the name of an attribute, in lower case.
    attributes: Buckets = .{},
    /// Those whose subject is `:root`.
    roots: List(u32) = .{},
    universal: List(u32) = .{},
    /// Those whose subject may be the tree's host as its rules see it,
    /// featureless (`:host`, `:host()`, `:host-context()`, `:scope`):
    /// matched against the host as it is styled, besides where they are
    /// filed above.
    hosts: List(u32) = .{},
    /// Those whose subject names `::slotted()`: matched against the
    /// elements assigned to the tree's slots.
    slotted: List(u32) = .{},
    /// Those whose subject names `::part()`: matched against the parts
    /// of the shadow trees of the hosts they match.
    parts: List(u32) = .{},

    fn deinit(f: *Filed, m: Memory) void {
        f.ids.deinit(m);
        f.classes.deinit(m);
        f.tags.deinit(m);
        f.attributes.deinit(m);
        f.roots.deinit(m);
        f.universal.deinit(m);
        f.hosts.deinit(m);
        f.slotted.deinit(m);
        f.parts.deinit(m);
    }
};

/// Lists of entries by a name: an id, a class or an element's name.
const Buckets = struct {
    const Slot = struct { key: []const u8, list: u32 };

    slots: []?Slot = &.{},
    lists: List(List(u32)) = .{},

    fn deinit(b: *Buckets, m: Memory) void {
        for (b.lists.items()) |*l| l.deinit(m);
        b.lists.deinit(m);
        m.free(?Slot, b.slots);
        b.* = .{};
    }

    fn find(b: *const Buckets, key: []const u8) ?[]const u32 {
        if (b.slots.len == 0) return null;
        const mask = b.slots.len - 1;
        var at = hashKey(key) & mask;
        while (b.slots[at]) |slot| : (at = (at + 1) & mask) {
            if (std.mem.eql(u8, slot.key, key)) return b.lists.items()[slot.list].items();
        }
        return null;
    }

    fn add(b: *Buckets, m: Memory, key: []const u8, entry: u32) Error!void {
        if ((b.lists.len + 1) * 2 > b.slots.len) try b.grow(m);
        const mask = b.slots.len - 1;
        var at = hashKey(key) & mask;
        while (b.slots[at]) |slot| : (at = (at + 1) & mask) {
            if (std.mem.eql(u8, slot.key, key)) {
                if (!b.lists.items()[slot.list].append(m, entry)) return error.OutOfMemory;
                return;
            }
        }
        if (!b.lists.append(m, .{})) return error.OutOfMemory;
        const list: u32 = @intCast(b.lists.len - 1);
        if (!b.lists.items()[list].append(m, entry)) return error.OutOfMemory;
        b.slots[at] = .{ .key = key, .list = list };
    }

    fn grow(b: *Buckets, m: Memory) Error!void {
        const size = @max(b.slots.len * 2, 64);
        const slots = m.alloc(?Slot, size) orelse return error.OutOfMemory;
        @memset(slots, null);
        const old = b.slots;
        b.slots = slots;
        const mask = size - 1;
        for (old) |slot| if (slot) |s| {
            var at = hashKey(s.key) & mask;
            while (slots[at] != null) at = (at + 1) & mask;
            slots[at] = s;
        };
        m.free(?Slot, old);
    }

    fn hashKey(key: []const u8) usize {
        return @truncate(std.hash.Wyhash.hash(2, key));
    }
};

/// A registered custom property, the last `@property` of its name.
const Registered = struct {
    registration: *const custom.Registration,
    /// Its initial value, null for none (the guaranteed-invalid value).
    initial: ?custom.Value,
};

const Index = struct {
    built: bool = false,
    occurrences: List(Occurrence) = .{},
    layers: List(LayerNode) = .{},
    layer_map: List(u32) = .{},
    condition_answers: List(bool) = .{},
    entries: List(Entry) = .{},
    /// The rules of the user agent's and the user's sheets, which style
    /// every tree; and the page's while none of its sheets is of a shadow
    /// tree (`merged`), so that a page without them looks its rules up
    /// once.
    every: Filed = .{},
    /// No page sheet is of a shadow tree: the document's rules are filed
    /// in `every`, and `trees` is empty.
    merged: bool = false,
    /// The rules of the page's sheets by the tree they are of, in the
    /// order of the trees' numbers (row 19).
    trees: List(Filed) = .{},
    /// The layers' root of each shadow tree's page sheets: each tree
    /// orders its layers on its own (row 19). The document's, the user
    /// agent's and the user's are the first three nodes.
    tree_roots: List(TreeRoot) = .{},
    /// A list asks `:host()` with a compound or `:host-context()`: the
    /// host's own tree and the elements above it are made out for them.
    host_args: bool = false,
    rule_count: u32 = 0,
    /// Registered custom properties by their number.
    registered: List(?Registered) = .{},
    /// The numbers of those registered that do not inherit.
    not_inherited: List(u32) = .{},
    uses_look_ahead: bool = false,
    /// The look-ahead questions of every list, numbered.
    registry: selectors.Registry = .{},
    /// The element names rules are filed under, in lower case.
    tag_keys: List([]u8) = .{},
    /// The attribute names rules are filed under, in lower case.
    attribute_keys: List([]u8) = .{},
    /// What `stateEffects` reads (1.14), made the first time it is
    /// asked: the compounds that test a state.
    state_sites: List(StateSite) = .{},
    states_built: bool = false,

    fn deinit(index: *Index, m: Memory) void {
        index.state_sites.deinit(m);
        for (index.tag_keys.items()) |key| m.free(u8, key);
        index.tag_keys.deinit(m);
        for (index.attribute_keys.items()) |key| m.free(u8, key);
        index.attribute_keys.deinit(m);
        index.occurrences.deinit(m);
        index.layers.deinit(m);
        index.layer_map.deinit(m);
        index.condition_answers.deinit(m);
        index.entries.deinit(m);
        index.every.deinit(m);
        for (index.trees.items()) |*f| f.deinit(m);
        index.trees.deinit(m);
        index.tree_roots.deinit(m);
        index.registered.deinit(m);
        index.not_inherited.deinit(m);
        index.registry.deinit(m);
        index.* = .{};
    }

    /// The rules of a tree's page sheets, where they are filed on their
    /// own; null where it has none, and for the document's while they are
    /// `merged`.
    fn filedOf(index: *const Index, tree: u32) ?*const Filed {
        const all = index.trees.items();
        var low: usize = 0;
        var high: usize = all.len;
        while (low < high) {
            const mid = (low + high) / 2;
            if (all[mid].tree == tree) return &all[mid];
            if (all[mid].tree < tree) low = mid + 1 else high = mid;
        }
        return null;
    }

    /// Where the rules of an origin's sheets of a tree are filed, made
    /// when it is new.
    fn filedFor(index: *Index, m: Memory, origin: Origin, tree: u32) Error!*Filed {
        if (origin != .author or index.merged) return &index.every;
        const all = index.trees.items();
        var at: usize = 0;
        while (at < all.len and all[at].tree < tree) at += 1;
        if (at < all.len and all[at].tree == tree) return &all[at];
        if (!index.trees.append(m, .{})) return error.OutOfMemory;
        const grown = index.trees.items();
        std.mem.copyBackwards(Filed, grown[at + 1 ..], grown[at .. grown.len - 1]);
        grown[at] = .{ .tree = tree };
        return &grown[at];
    }
};

/// A shadow tree's root of its page sheets' layers (row 19).
const TreeRoot = struct { tree: u32, node: u32 };

/// What a state reaches where any element may be styled by it.
const any_reach = css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS;

/// A compound of a rule's selector that tests a state given an element
/// (`stateEffects`), and what an element it may match reaches when
/// such a state of it changes: `css.CSSSE_*`.
const StateSite = struct {
    list: *const selectors.SelectorList,
    /// Its index among the list's compounds.
    compound: u32,
    /// The `css.ElementState` bits it tests, in it or in a list it holds.
    states: u64,
    reach: u32,
    /// For the subject of a selector in a list a compound holds that is
    /// of the same element - `:is()`, `:not()`, `:where()`, the rule `&`
    /// names -: that compound, which the element must match too.
    also: ?Also = null,
    /// Of what stands before the compound's `::part()` or `::slotted()`
    /// (row 19): the host or the slot, which matches that alone.
    holder: bool = false,
};

/// A compound by its list and its index among the list's compounds.
const Also = struct {
    list: *const selectors.SelectorList,
    compound: u32,
};

/// The bit of `css.ElementState` a pseudo-class tests; null for one that
/// tests none (`stateEffects`).
fn stateBit(class: selectors.PseudoClass) ?u6 {
    const name: []const u8 = switch (class) {
        .any_link => "link",
        .read_only => "read_write",
        .webkit_autofill => "autofill",
        .host, .visited => return null,
        inline else => |c| @tagName(c),
    };
    inline for (@typeInfo(css.ElementState).@"struct".fields, 0..) |field, bit| {
        if (std.mem.eql(u8, field.name, name)) return @intCast(bit);
    }
    return null;
}

/// Whether an element may be matched by a compound, its pseudo-classes
/// aside: its name, id, classes and attributes' names, in any case, and
/// those of a subject of `:is()` and `:where()` and of the rule `&`
/// names - so that it may answer yes where the compound would not match,
/// never no where it would.
fn mayMatchCompound(list: *const selectors.SelectorList, compound: *const selectors.Compound, e: *const css.Element) bool {
    return mayMatchDepth(list, compound, e, 0);
}

fn mayMatchDepth(list: *const selectors.SelectorList, compound: *const selectors.Compound, e: *const css.Element, depth: u32) bool {
    // Before `::part()` and `::slotted()` stands another element than
    // the one they reach (row 19): which is not told here.
    const simples = list.simplesOf(compound);
    if (holderOf(simples).len < simples.len) return true;
    return mayMatchSimples(list, simples, e, depth);
}

/// What stands before a compound's `::part()` or `::slotted()` (row
/// 19), of the host or the slot; all of it where it has neither.
fn holderOf(simples: []const selectors.Simple) []const selectors.Simple {
    for (simples, 0..) |simple, i| switch (simple) {
        .pseudo_element => |pe| if (pe.element == .part or pe.element == .slotted) return simples[0..i],
        else => {},
    };
    return simples;
}

fn mayMatchSimples(list: *const selectors.SelectorList, simples: []const selectors.Simple, e: *const css.Element, depth: u32) bool {
    for (simples) |simple| switch (simple) {
        .pseudo_class => |pc| switch (pc.class) {
            .is, .where => if (depth < 8 and !mayMatchAny(list, list.listOf(pc.list), e, depth + 1)) return false,
            else => {},
        },
        .nesting => if (list.parent) |parent| {
            if (depth < 8 and !mayMatchAny(parent, parent.items(), e, depth + 1)) return false;
        },
        .type => |t| if (!std.ascii.eqlIgnoreCase(list.string(t.name), std.mem.span(e.name))) return false,
        .id => |piece| {
            const id = e.id orelse return false;
            if (!std.ascii.eqlIgnoreCase(list.string(piece), std.mem.span(id))) return false;
        },
        .class => |piece| {
            const want = list.string(piece);
            const classes = if (e.classes) |c| c[0..e.class_count] else &.{};
            for (classes) |class| {
                if (std.ascii.eqlIgnoreCase(want, std.mem.span(class))) break;
            } else return false;
        },
        .attribute => |a| {
            const want = list.string(a.name);
            const attributes = if (e.attributes) |at| at[0..e.attribute_count] else &.{};
            for (attributes) |attribute| {
                if (std.ascii.eqlIgnoreCase(want, std.mem.span(attribute.name))) break;
            } else return false;
        },
        else => {},
    };
    return true;
}

/// Whether a compound names anything an element may be told by
/// (`mayMatchCompound`): a name, an id, a class, an attribute, a list of
/// `:is()` or `:where()`, the rule `&` names.
fn constrains(list: *const selectors.SelectorList, compound: *const selectors.Compound) bool {
    for (list.simplesOf(compound)) |simple| switch (simple) {
        .type, .id, .class, .attribute, .nesting => return true,
        .pseudo_class => |pc| if (pc.class == .is or pc.class == .where) return true,
        else => {},
    };
    return false;
}

/// Whether an element may be the subject of one of `complexes`.
fn mayMatchAny(list: *const selectors.SelectorList, complexes: []const selectors.Complex, e: *const css.Element, depth: u32) bool {
    for (complexes) |*complex| {
        if (complex.invalid) continue;
        const compounds = list.compoundsOf(complex);
        if (compounds.len > 0 and mayMatchDepth(list, &compounds[compounds.len - 1], e, depth)) return true;
    }
    return false;
}

// --- the walk -------------------------------------------------------------------------

/// Memory taken and given back in the order of the walk: the elements
/// below an element are given back when it is left.
const Stack = struct {
    backing: Memory,
    chunks: List([]align(8) u8) = .{},
    chunk: usize = 0,
    used: usize = 0,
    /// The size of the chunks taken: `chunk_size`, or the gathered
    /// elements' larger ones (`Gathered.piece`).
    piece: usize = chunk_size,

    const Mark = struct { chunk: usize, used: usize };
    const chunk_size = 16 * 1024;

    fn deinit(s: *Stack) void {
        for (s.chunks.items()) |c| s.backing.freeFn(s.backing.context, c.ptr, c.len);
        s.chunks.deinit(s.backing);
    }

    fn mark(s: *const Stack) Mark {
        return .{ .chunk = s.chunk, .used = s.used };
    }

    fn release(s: *Stack, m: Mark) void {
        s.chunk = m.chunk;
        s.used = m.used;
    }

    fn alloc(s: *Stack, comptime T: type, n: usize) Error![]T {
        if (n == 0) return &.{};
        const size = std.mem.alignForward(usize, n * @sizeOf(T), 8);
        while (true) {
            if (s.chunk < s.chunks.len) {
                const c = s.chunks.items()[s.chunk];
                if (s.used + size <= c.len) {
                    const at: [*]align(8) u8 = @alignCast(c.ptr + s.used);
                    s.used += size;
                    const items: [*]T = @ptrCast(at);
                    return items[0..n];
                }
                if (s.chunk + 1 < s.chunks.len) {
                    s.chunk += 1;
                    s.used = 0;
                    continue;
                }
            }
            const bytes = @max(s.piece, size);
            const block = s.backing.allocFn(s.backing.context, bytes) orelse return error.OutOfMemory;
            if (!s.chunks.append(s.backing, block[0..bytes])) {
                s.backing.freeFn(s.backing.context, block, bytes);
                return error.OutOfMemory;
            }
            s.chunk = s.chunks.len - 1;
            s.used = 0;
        }
    }
};

/// A custom property's computed value on an element; `kept` once its
/// text is the one the styles keep, ended by a 0 (`customGroup`).
const CustomEntry = struct { number: u32, kept: bool = false, value: custom.Value };

/// An element's custom properties, by number; shared with its parent's
/// when it declares none.
const CustomMap = struct {
    /// Its entries in the order of their numbers: all of them, or -
    /// where `base` is set - those it has otherwise than that one, each
    /// over the entry of its number there.
    entries: []const CustomEntry = &.{},
    /// The map it differs from in a few entries alone, which it shares:
    /// its parent's, or the one that is the base of its parent's. Never
    /// one with a base of its own. Where a page's root declares some
    /// thousand custom properties and many elements one or two of their
    /// own, those are not copied for each.
    base: ?*const CustomMap = null,
    /// The group they are in the styles, once made (`customGroup`).
    group: ?*const css.Custom = null,
    /// What it was worked out of, where it is kept to be taken again
    /// (`Cascade.custom_maps`): its parent's map, and the declarations of
    /// its element's own.
    parent: ?*const CustomMap = null,
    own: []const OwnCustom = &.{},
    /// The hash of `parent` and `own` it is kept by (`CustomMaps`).
    key_hash: u64 = 0,

    fn find(map: *const CustomMap, number: u32) ?custom.Value {
        if (findEntry(map.entries, number)) |value| return value;
        const base = map.base orelse return null;
        return findEntry(base.entries, number);
    }

    fn findEntry(entries: []const CustomEntry, number: u32) ?custom.Value {
        var low: usize = 0;
        var high: usize = entries.len;
        while (low < high) {
            const mid = (low + high) / 2;
            const e = entries[mid];
            if (e.number == number) return e.value;
            if (e.number < number) low = mid + 1 else high = mid;
        }
        return null;
    }

    /// How many entries it has, its base's with them.
    fn count(map: *const CustomMap) usize {
        const base = map.base orelse return map.entries.len;
        var n = base.entries.len;
        for (map.entries) |e| {
            if (findEntry(base.entries, e.number) == null) n += 1;
        }
        return n;
    }

    /// Its entries in the order of their numbers, its base's among them.
    fn iterator(map: *const CustomMap) Entries {
        return .{ .own = map.entries, .base = if (map.base) |b| b.entries else &.{} };
    }

    const Entries = struct {
        own: []const CustomEntry,
        base: []const CustomEntry,
        i: usize = 0,
        j: usize = 0,

        fn next(it: *Entries) ?*const CustomEntry {
            if (it.i < it.own.len) {
                const o = &it.own[it.i];
                if (it.j < it.base.len) {
                    const b = &it.base[it.j];
                    if (b.number < o.number) {
                        it.j += 1;
                        return b;
                    }
                    // One of its own over the base's.
                    if (b.number == o.number) it.j += 1;
                }
                it.i += 1;
                return o;
            }
            if (it.j < it.base.len) {
                it.j += 1;
                return &it.base[it.j - 1];
            }
            return null;
        }
    };
};

/// How many entries a map that has a base holds at most (`CustomMap`):
/// one with more is made whole.
const most_differing = 32;

const empty_customs = CustomMap{};

/// A custom property an element declares: its number, and the text of
/// the declaration that decides it - in its sheet, which stays as it is
/// while the sheets are in order, or, from a style attribute or the
/// hints, which may be others' as the element is styled again, a copy
/// kept with the map (`Cascade.ownKey`, `keepOwn`).
const OwnCustom = struct { number: u32, len: u32, text: [*]const u8 };

/// The maps of custom properties worked out, by what they were worked
/// out of: where an element styled again - with the parent's map it had
/// and the same declarations of its own - finds the map it had
/// (`Cascade.customProperties`). What else they are made of, the
/// registered properties and their initial values, changes only as the
/// sheets are put in order again or the cascade is reset, and the table
/// is emptied there; the maps are in the arena.
const CustomMaps = struct {
    table: intern.Table(CustomMap) = .{},

    fn deinit(set: *CustomMaps, table: Memory) void {
        set.table.deinit(table);
    }

    fn clear(set: *CustomMaps, table: Memory) void {
        set.table.clear(table);
    }

    /// A step of the hash of a parent's map and declarations (`ownKey`):
    /// a word put in.
    fn mix(h: u64, word: u64) u64 {
        const x = (h ^ word) *% 0x9E3779B97F4A7C15;
        return x ^ (x >> 32);
    }

    const Probe = struct { parent: *const CustomMap, own: []const OwnCustom };

    fn same(key: Probe, map: *const CustomMap) bool {
        return map.parent == key.parent and sameOwn(map.own, key.own);
    }

    /// The map worked out of `parent` and `own`, if one is kept.
    fn find(set: *const CustomMaps, h: u64, parent: *const CustomMap, own: []const OwnCustom) ?*const CustomMap {
        return set.table.find(h, Probe{ .parent = parent, .own = own }, same);
    }

    /// `map` kept, its `parent`, `own` and `key_hash` set.
    fn put(set: *CustomMaps, table: Memory, lock: ?*const intern.Lock, map: *const CustomMap) Error!void {
        _ = try set.table.put(table, lock, map.key_hash, map, Probe{ .parent = map.parent.?, .own = map.own }, same, 64);
    }
};

/// Whether two lists of declarations are the same, one for one: the
/// same properties, with the same texts - compared byte by byte where
/// they are not in the same place.
fn sameOwn(a: []const OwnCustom, b: []const OwnCustom) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x.number != y.number or x.len != y.len) return false;
        if (x.text != y.text and !std.mem.eql(u8, x.text[0..x.len], y.text[0..y.len])) return false;
    }
    return true;
}

/// The maps whose groups were made, by their entries: where a map with
/// the entries of one before it - its element styled again, which makes
/// a map anew - finds that one's group (`Cascade.customGroup`). The maps
/// are in the arena, as the groups are, and forgotten as it is emptied.
const CustomGroups = struct {
    table: intern.Table(CustomMap) = .{},

    fn deinit(set: *CustomGroups, table: Memory) void {
        set.table.deinit(table);
    }

    fn clear(set: *CustomGroups, table: Memory) void {
        set.table.clear(table);
    }

    /// The entries' numbers and texts hashed: what `sameEntries`
    /// compares.
    fn hashOf(map: *const CustomMap) u64 {
        var h: u64 = map.count();
        var it = map.iterator();
        while (it.next()) |e| h = std.hash.Wyhash.hash(h ^ e.number, e.value.text);
        return h;
    }

    fn same(map: *const CustomMap, kept: *const CustomMap) bool {
        return sameEntries(kept, map);
    }

    /// The group of a map kept with the entries of `map`.
    fn find(set: *const CustomGroups, h: u64, map: *const CustomMap) ?*const css.Custom {
        const kept = set.table.find(h, map, same) orelse return null;
        return kept.group;
    }

    /// `map` kept, its group made.
    fn put(set: *CustomGroups, table: Memory, lock: ?*const intern.Lock, h: u64, map: *const CustomMap) Error!void {
        _ = try set.table.put(table, lock, h, map, map, same, 64);
    }
};

/// What a style is worked out of besides the declarations that apply to
/// it (`Shared`): its parent's style, the style of the box its boxes go
/// into, the root's (`rem`), its parent's custom properties, the size
/// containers its `cq` units are of, and the pseudo-element, the MathML
/// element or HTML `table` it is, and whether a rule's `@container`
/// condition asked a container.
const ShareKey = struct {
    parent: ?*const css.Style,
    layout_parent: ?*const css.Style,
    root: ?*const css.Style,
    customs: *const CustomMap,
    query: [2]u64,
    bits: u32,
    /// The parent's effective zoom, as bits (1.33): two parents of one
    /// style may be of two zooms.
    zoom: u64 = @bitCast(@as(f64, 1)),

    fn hash(k: *const ShareKey, parts: []const Part) u64 {
        var h = CustomMaps.mix(@intFromPtr(k.parent), @intFromPtr(k.layout_parent) ^ k.zoom);
        h = CustomMaps.mix(h, @intFromPtr(k.root));
        h = CustomMaps.mix(h, @intFromPtr(k.customs));
        h = CustomMaps.mix(h, k.query[0] ^ (k.query[1] << 1));
        h = CustomMaps.mix(h, @as(u64, k.bits) << 32 | parts.len);
        for (parts) |*part| h = CustomMaps.mix(h, part.key.high ^ (part.key.low *% 0xC2B2AE3D27D4EB4F));
        return h;
    }

    fn same(a: *const ShareKey, b: *const ShareKey) bool {
        return a.parent == b.parent and a.layout_parent == b.layout_parent and a.root == b.root and
            a.customs == b.customs and a.query[0] == b.query[0] and a.query[1] == b.query[1] and a.bits == b.bits and a.zoom == b.zoom;
    }
};

/// A style shared by the elements that are worked out of the same: as
/// Blink's matched properties cache, an element whose declarations - the
/// rules it matched, in the same places of the cascade - and whose
/// `ShareKey` are another's takes the style that one was given, and its
/// custom properties, without cascading and computing them again. A
/// part's key says which declarations it is (`makeKey`: the rule's place,
/// its importance and how it was matched), so the keys alone are kept. A
/// style that read anything else - a font's measures, the element's place
/// among its siblings, its animations' times - is not shared, nor that of
/// an element with declarations of its own (`mayShare`).
const Shared = struct {
    hash: u64,
    key: ShareKey,
    parts: []const Key,
    style: ?*const css.Style,
    customs: *const CustomMap,
};

/// The styles shared, by what they were worked out of; until the cascade
/// is reset, or its sheets are put in order again. The entries are in the
/// arena of the walk that made them, the table in the cascade's `tables`.
///
/// Several walks style with a cascade at once while it styles ahead
/// (1.30, `styleAhead`): each has its own arena and the lists it works
/// in (`custom_rooms`, `map_entries`, `group_ranked`, `group_sorted`,
/// `own_key`); this table, the groups, the maps of custom properties
/// (`CustomMaps`, `CustomGroups`), the kept tables and the colours made
/// from `currentcolor` (`computed.MadeColours`) are shared, read without
/// a lock and added to under `Cascade.lock` (`intern.Table`): an entry
/// is put there whole - a map once its `group` is set, a shared style
/// once it is made -, and whichever walk puts one first, the others
/// take that one, so the styles are the pointers one task makes.
const SharedStyles = struct {
    table: intern.Table(Shared) = .{},

    fn deinit(set: *SharedStyles, table: Memory) void {
        set.table.deinit(table);
    }

    fn clear(set: *SharedStyles, table: Memory) void {
        set.table.clear(table);
    }

    const Probe = struct { key: *const ShareKey, parts: []const Part };

    fn same(k: Probe, entry: *const Shared) bool {
        if (entry.parts.len != k.parts.len or !entry.key.same(k.key)) return false;
        for (entry.parts, k.parts) |key, *part| {
            if (key.high != part.key.high or key.low != part.key.low) return false;
        }
        return true;
    }

    fn find(set: *const SharedStyles, key: *const ShareKey, parts: []const Part) ?*const Shared {
        return set.table.find(key.hash(parts), Probe{ .key = key, .parts = parts }, same);
    }

    /// A style kept for the elements worked out of the same as one.
    fn put(set: *SharedStyles, table: Memory, lock: ?*const intern.Lock, values: Memory, key: *const ShareKey, parts: []const Part, style: ?*const css.Style, customs: *const CustomMap) Error!void {
        const keys = values.alloc(Key, parts.len) orelse return error.OutOfMemory;
        for (keys, parts) |*k, *part| k.* = part.key;
        const entry = values.create(Shared) orelse return error.OutOfMemory;
        const h = key.hash(parts);
        entry.* = .{ .hash = h, .key = key.*, .parts = keys, .style = style, .customs = customs };
        _ = try set.table.put(table, lock, h, entry, Probe{ .key = key, .parts = parts }, same, 256);
    }
};

/// The font hook handed to the values in place of the cascade's, which
/// it calls: whether a value asked a font's measures (`Shared`).
const HookProbe = struct {
    hook: css.FontHook = .{ .function = call },
    real: ?*const css.FontHook,
    asked: bool = false,

    fn call(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const p: *HookProbe = @constCast(@fieldParentPtr("hook", hook));
        p.asked = true;
        const real = p.real orelse return false;
        return real.function(real, font, size, metrics);
    }
};

/// Whether two maps' entries are the same properties with the same
/// texts: what their groups are made of, besides the registered ones.
fn sameEntries(a: *const CustomMap, b: *const CustomMap) bool {
    if (a.base == b.base and a.entries.len == b.entries.len and a.entries.ptr == b.entries.ptr) return true;
    var x = a.iterator();
    var y = b.iterator();
    while (true) {
        const one = x.next();
        const other = y.next();
        if (one == null or other == null) return one == null and other == null;
        const p = one.?;
        const q = other.?;
        if (p.number != q.number) return false;
        if (p.value.text.ptr == q.value.text.ptr and p.value.text.len == q.value.text.len) continue;
        if (!std.mem.eql(u8, p.value.text, q.value.text)) return false;
    }
}

/// Whether a container has the name `name` among its `container-name`s.
fn containerNamed(box: *const css.Containment, name: []const u8) bool {
    const names = box.container_names orelse return false;
    for (names[0..box.container_name_count]) |n| {
        if (std.mem.eql(u8, std.mem.span(n), name)) return true;
    }
    return false;
}

/// Whether a container of a type answers a query that asks the sizes
/// `asks`: a size container every axis, an inline-size one its inline
/// axis alone.
fn eligibleContainer(kind: css.ContainerType, vertical: bool, asks: media.Asks) bool {
    return switch (kind) {
        .normal => false,
        .size => true,
        .inline_size => !asks.block_axis and !(if (vertical) asks.width else asks.height),
    };
}

/// `style()`'s features asked of a container (row 13): its custom
/// properties' values; a property of CSS's own is not asked, as in
/// Blink.
const StyleProbe = struct {
    walk: *Walk,
    level: *const Level,

    fn hook(p: *StyleProbe) media.StyleHook {
        return .{ .context = p, .ask = ask };
    }

    fn ask(context: *anyopaque, name: []const u8, value: ?[]const u8) media.Error!media.Truth {
        const p: *StyleProbe = @ptrCast(@alignCast(context));
        if (!std.mem.startsWith(u8, name, "--")) return .unknown;
        const c = p.walk.cascade;
        const number = c.names.find(name);
        const has: ?[]const u8 = if (number) |n| (if (p.level.customs.find(n)) |v| v.text else null) else null;
        // A registered property's initial value, where it has one.
        const initial: ?[]const u8 = if (number) |n| (if (c.registeredOf(n)) |r| (if (r.initial) |v| v.text else null) else null) else null;
        const current = has orelse initial;
        const wanted = value orelse return media.Truth.of(current != null and !sameTokens(current.?, initial orelse ""));
        return media.Truth.of(sameTokens(current orelse "", wanted));
    }
};

/// Two values alike but for the white space about and between their
/// tokens, which is one space wherever there is any.
fn sameTokens(a: []const u8, b: []const u8) bool {
    var i: usize = 0;
    var j: usize = 0;
    const x = std.mem.trim(u8, a, " \t\n\r\x0C");
    const y = std.mem.trim(u8, b, " \t\n\r\x0C");
    while (i < x.len and j < y.len) {
        const space_x = std.ascii.isWhitespace(x[i]);
        const space_y = std.ascii.isWhitespace(y[j]);
        if (space_x and space_y) {
            while (i < x.len and std.ascii.isWhitespace(x[i])) i += 1;
            while (j < y.len and std.ascii.isWhitespace(y[j])) j += 1;
            continue;
        }
        if (space_x or space_y or x[i] != y[j]) return false;
        i += 1;
        j += 1;
    }
    return i == x.len and j == y.len;
}

const Level = struct {
    element: *element.Element,
    style: ?*const css.Style = null,
    customs: *const CustomMap = &empty_customs,
    /// Its children left so far: the siblings before its next child. A
    /// shadow host's, while its shadow tree is open: the elements
    /// assigned to the tree's slots left so far, in the order of the
    /// host's children (row 19).
    children: List(*const element.Element) = .{},
    /// Its parent in its own tree, as a level: the open element above,
    /// or - assigned to a slot - the host whose child it is (row 19);
    /// `none` at the top of a tree.
    tree_parent: u32 = none,
    /// The tree whose page sheets style it: a shadow tree's number, 0
    /// for the document's (row 19).
    tree: u32 = 0,
    /// The level of the host of its tree as that tree's rules see it,
    /// featureless; `none` for the document's tree, and one entered with
    /// a host style or after an element with no shadow tree of its own
    /// (SVG's `use`).
    host: u32 = none,
    /// The shadow tree it hosts (`css.Element.shadow_tree`).
    shadow_tree: u32 = 0,
    /// It is assigned to a slot, and its tree's parent is the slot's
    /// host (`tree_parent`): the slot's tree styles it with
    /// `::slotted()`.
    slotted: bool = false,
    /// The walk's memory after the element was kept.
    mark: Stack.Mark,
    /// Its names are in the Bloom filter, to be taken out when it is
    /// left.
    in_bloom: bool = false,
    /// The rules its `::first-line` and `::first-letter` match: what
    /// `styleOver` styles them by from an element inside it.
    firsts: List(Matched) = .{},
    /// Its content box as a size container, where it was laid out
    /// (`css.Element.container_width`, `ElementFlags.container_laid`).
    container_size: [2]f64 = .{ 0, 0 },
    container_laid: bool = false,
    /// What was styled ahead for it, where it was answered from that
    /// (1.30, `Ahead`).
    answer: ?*const Answer = null,
    /// Its effective zoom: its `zoom` times its parent's on up (1.33,
    /// `zoom.zig`), what its children's values are unzoomed by.
    zoom: f64 = 1,
};

/// A shadow tree the walk is in (`enterShadow`): the elements entered
/// until it is left are its, and the selectors see nothing above them.
const Shadow = struct {
    /// The levels above it: the open elements outside it.
    base: usize = 0,
    /// Its top elements left so far: the siblings before the next.
    roots: List(*const element.Element) = .{},
    /// What its top elements inherit: the host's style and custom
    /// properties.
    host: ?*const css.Style = null,
    customs: *const CustomMap = &empty_customs,
    /// The walk's memory when it was entered: what its elements took is
    /// given back when it is left.
    mark: Stack.Mark = .{ .chunk = 0, .used = 0 },
    /// Shadow trees entered in it that could not be opened, for
    /// `leaveShadow` to pass over.
    lost: usize = 0,
    /// The tree whose page sheets style its elements (row 19): the
    /// host's `shadow_tree`; else the tree of the element it was entered
    /// after, 0 for none.
    tree: u32 = 0,
    /// The level of its host as its rules see it, featureless: the
    /// element it was entered after, which hosts a shadow tree
    /// (`css.Element.shadow_tree`); `none` for a tree entered with a
    /// host style or after an element that hosts none.
    host_level: u32 = none,
    /// The host's effective zoom (1.33): its top elements' parent's.
    host_zoom: f64 = 1,
};

/// A tree as the selectors read it, made in the cascade's memory (row
/// 19): the elements from its top down to an open one, its host first
/// where it is a shadow tree's that has one, and the siblings before
/// each.
const TreeRoom = struct {
    open: List(*const element.Element) = .{},
    before: List([]const *const element.Element) = .{},
    /// The level of each of `open`, the host's too.
    levels: List(u32) = .{},
    tree: element.Tree = .{ .open = &.{}, .before = &.{} },
    host: element.Host = .{},

    fn deinit(r: *TreeRoom, m: Memory) void {
        r.open.deinit(m);
        r.before.deinit(m);
        r.levels.deinit(m);
    }

    /// Where the element at a level stands in it; null where it is not
    /// in it.
    fn depthOf(r: *const TreeRoom, level: usize) ?u32 {
        for (r.levels.items(), 0..) |l, d| if (l == level) return @intCast(d);
        return null;
    }

    fn last(r: *const TreeRoom) element.Place {
        return .{ .depth = @intCast(r.tree.open.len - 1) };
    }
};

/// What stands for an element `enter` could not keep.
var nobody = element.Element{ .name = "" };

/// The groups of the styles made, each kept once.
const Groups = struct {
    font: intern.Set(css.Font) = .{},
    text: intern.Set(css.Text) = .{},
    list: intern.Set(css.List) = .{},
    painting: intern.Set(css.Painting) = .{},
    box: intern.Set(css.Box) = .{},
    edges: intern.Set(css.Edges) = .{},
    position: intern.Set(css.Position) = .{},
    background: intern.Set(css.Background) = .{},
    shape: intern.Set(css.Shape) = .{},
    generated: intern.Set(css.Generated) = .{},
    layout: intern.Set(css.Layout) = .{},
    effects: intern.Set(css.Effects) = .{},
    grid: intern.Set(css.Grid) = .{},
    ui: intern.Set(css.UI) = .{},
    containment: intern.Set(css.Containment) = .{},
    columns: intern.Set(css.Columns) = .{},
    animations: intern.Set(css.Animations) = .{},
    gaps: intern.Set(css.Gaps) = .{},
    custom: intern.Set(css.Custom) = .{},
    style: intern.Set(css.Style) = .{},

    fn deinit(g: *Groups, m: Memory) void {
        inline for (@typeInfo(Groups).@"struct".fields) |f| @field(g, f.name).deinit(m);
    }

    fn clear(g: *Groups, m: Memory) void {
        inline for (@typeInfo(Groups).@"struct".fields) |f| @field(g, f.name).clear(m);
    }
};

/// The group of each kind a walk was given back last (`intern.Set`):
/// the next is often the same, as an element's group often is its
/// parent's or sibling's. A walk's own, as several walk at once (1.30);
/// forgotten as the groups are.
const GroupLasts = struct {
    font: ?*const css.Font = null,
    text: ?*const css.Text = null,
    list: ?*const css.List = null,
    painting: ?*const css.Painting = null,
    box: ?*const css.Box = null,
    edges: ?*const css.Edges = null,
    position: ?*const css.Position = null,
    background: ?*const css.Background = null,
    shape: ?*const css.Shape = null,
    generated: ?*const css.Generated = null,
    layout: ?*const css.Layout = null,
    effects: ?*const css.Effects = null,
    grid: ?*const css.Grid = null,
    ui: ?*const css.UI = null,
    containment: ?*const css.Containment = null,
    columns: ?*const css.Columns = null,
    animations: ?*const css.Animations = null,
    gaps: ?*const css.Gaps = null,
    custom: ?*const css.Custom = null,
    style: ?*const css.Style = null,
};

/// The effective zoom of `kept`, styled `style`, its parent `parent`
/// of the effective zoom `parent_zoom` (1.33): its `zoom` times that -
/// but for an element of an `<svg>`'s (`inSvg`), whose lengths are
/// its user units, 1.
fn zoomOf(kept: *const element.Element, parent: ?*const element.Element, parent_zoom: f64, style: ?*const css.Style) f64 {
    if (inSvg(kept, parent)) return 1;
    return parent_zoom * (if (style) |st| st.box.zoom else 1);
}

/// Whether `kept`, its parent `parent`, is an SVG element in an
/// `<svg>` - not one straight in a `<foreignObject>`, nor the outermost
/// `<svg>` -: its lengths are user units, the outermost svg's zoom its
/// whole drawing's, as Chrome 159 draws it - `zoom` on a `<g>`, a shape
/// or a foreignObject scales nothing it draws (1.33).
fn inSvg(kept: *const element.Element, parent: ?*const element.Element) bool {
    if (!std.mem.eql(u8, kept.namespace, element.svg_namespace)) return false;
    const up = parent orelse return false;
    return std.mem.eql(u8, up.namespace, element.svg_namespace) and !std.mem.eql(u8, up.name, "foreignObject");
}

/// A style unzoomed (`Walk.unzoomedOf`, 1.33).
const Unzoomed = struct {
    style: ?*const css.Style = null,
    zoom: f64 = 1,
    copy: ?*const css.Style = null,
};

/// A rule an element matched.
const Matched = struct {
    occurrence: u32,
    rule: u32,
    specificity: u32,
    /// How far the scope's root is, in generations; maxInt outside a
    /// scope.
    proximity: u32 = std.math.maxInt(u32),
    pseudo: u8,
    /// Its rule is under an `@container` condition (`Entry.container`).
    container: bool = false,
    /// Its rule is under `@starting-style` (`Entry.starting`).
    starting: bool = false,
    /// The context it was matched in (CSS Cascade 5 §6.1, row 19): the
    /// element's own tree `own_context`, a tree further in more, further
    /// out less.
    context: u8 = own_context,
};

/// The contexts an element's rules are matched in (row 19), in the order
/// of the trees in shadow-including tree order: the trees of the hosts
/// whose parts it is (`::part()`) before its own, its own, the trees of
/// the slots it is assigned to (`::slotted()`) the outer slot's first,
/// and last the shadow tree it hosts (`:host`).
const own_context: u8 = 64;
const host_context: u8 = 128;

const first_line_code: u8 = @intFromEnum(css.Pseudo.first_line) + 1;
const first_letter_code: u8 = @intFromEnum(css.Pseudo.first_letter) + 1;
const before_code: u8 = @intFromEnum(css.Pseudo.before) + 1;
const after_code: u8 = @intFromEnum(css.Pseudo.after) + 1;
const cue_code: u8 = @intFromEnum(css.Pseudo.cue) + 1;
const content_id = properties.id("content");

/// Longhands, by number: those a pseudo-element takes.
const Allowed = std.StaticBitSet(properties.table.len);

/// The properties `::first-line` takes (CSS Pseudo 4's 2.1.3), as Blink
/// has them (`valid_for_first_line`), and `font-width`, which Blink
/// calls `font-stretch`; those not in the table are passed over, and a
/// logical one is taken as the physical one it is.
const first_line_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "box-shadow",
    "color",
    "font-family",
    "font-feature-settings",
    "font-kerning",
    "font-optical-sizing",
    "font-palette",
    "font-size",
    "font-size-adjust",
    "font-stretch",
    "font-style",
    "font-synthesis-small-caps",
    "font-synthesis-style",
    "font-synthesis-weight",
    "font-variant-alternates",
    "font-variant-caps",
    "font-variant-east-asian",
    "font-variant-emoji",
    "font-variant-ligatures",
    "font-variant-numeric",
    "font-variant-position",
    "font-variation-settings",
    "font-weight",
    "font-width",
    "letter-spacing",
    "line-height",
    "opacity",
    "ruby-position",
    "text-decoration-color",
    "text-decoration-inset",
    "text-decoration-line",
    "text-decoration-skip-ink",
    "text-decoration-skip-spaces",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-justify",
    "text-shadow",
    "text-transform",
    "text-underline-offset",
    "text-underline-position",
    "vertical-align",
    "visibility",
    "word-spacing",
};

/// `::first-letter`'s (2.2.2): the first line's but `ruby-position`, and
/// the box's own - margins, paddings, borders, `float` - as Blink has
/// them (`valid_for_first_letter`).
const first_letter_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "border-bottom-color",
    "border-bottom-left-radius",
    "border-bottom-right-radius",
    "border-bottom-style",
    "border-bottom-width",
    "border-end-end-radius",
    "border-end-start-radius",
    "border-image-outset",
    "border-image-repeat",
    "border-image-slice",
    "border-image-source",
    "border-image-width",
    "border-left-color",
    "border-left-style",
    "border-left-width",
    "border-right-color",
    "border-right-style",
    "border-right-width",
    "border-start-end-radius",
    "border-start-start-radius",
    "border-top-color",
    "border-top-left-radius",
    "border-top-right-radius",
    "border-top-style",
    "border-top-width",
    "box-shadow",
    "color",
    "corner-bottom-left-shape",
    "corner-bottom-right-shape",
    "corner-end-end-shape",
    "corner-end-start-shape",
    "corner-start-end-shape",
    "corner-start-start-shape",
    "corner-top-left-shape",
    "corner-top-right-shape",
    "float",
    "font-family",
    "font-feature-settings",
    "font-kerning",
    "font-optical-sizing",
    "font-palette",
    "font-size",
    "font-size-adjust",
    "font-stretch",
    "font-style",
    "font-synthesis-small-caps",
    "font-synthesis-style",
    "font-synthesis-weight",
    "font-variant-alternates",
    "font-variant-caps",
    "font-variant-east-asian",
    "font-variant-emoji",
    "font-variant-ligatures",
    "font-variant-numeric",
    "font-variant-position",
    "font-variation-settings",
    "font-weight",
    "font-width",
    "initial-letter",
    "letter-spacing",
    "line-height",
    "margin-bottom",
    "margin-left",
    "margin-right",
    "margin-top",
    "opacity",
    "padding-bottom",
    "padding-left",
    "padding-right",
    "padding-top",
    "text-decoration-color",
    "text-decoration-inset",
    "text-decoration-line",
    "text-decoration-skip-ink",
    "text-decoration-skip-spaces",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-justify",
    "text-shadow",
    "text-transform",
    "text-underline-offset",
    "text-underline-position",
    "vertical-align",
    "visibility",
    "word-spacing",
};

/// What a cue's root and its nodes take from `::cue` and `::cue()`
/// rules (1.31), as Chrome applies them, measured: the colour, opacity,
/// visibility, the decorations and shadows of the text, the backgrounds,
/// the outline, the fonts but `font-variant`, `line-height` and
/// `white-space` - not the list of WebVTT 1's 7.4, which names
/// `font-variant`, `text-combine-upright` and `ruby-position` too.
const cue_names = [_][]const u8{
    "background-attachment",
    "background-blend-mode",
    "background-clip",
    "background-color",
    "background-image",
    "background-origin",
    "background-position-x",
    "background-position-y",
    "background-repeat",
    "background-size",
    "color",
    "font-family",
    "font-size",
    "font-style",
    "font-weight",
    "font-width",
    "line-height",
    "opacity",
    "outline-color",
    "outline-offset",
    "outline-style",
    "outline-width",
    "text-decoration-color",
    "text-decoration-line",
    "text-decoration-style",
    "text-decoration-thickness",
    "text-shadow",
    "text-wrap-mode",
    "text-wrap-style",
    "visibility",
    "white-space-collapse",
};

const first_line_allowed = allowedSet(&first_line_names);
const first_letter_allowed = allowedSet(&first_letter_names);
const cue_allowed = allowedSet(&cue_names);

fn allowedSet(comptime names: []const []const u8) Allowed {
    @setEvalBranchQuota(1_000_000);
    var set = Allowed.initEmpty();
    for (names) |name| {
        if (properties.lookup(name)) |property| set.set(property);
    }
    return set;
}

/// Where a part stands, the weakest first: class, layer and
/// specificity, then scope's nearness and order.
const Key = struct {
    high: u64,
    low: u64,

    fn less(a: Key, b: Key) bool {
        return a.high < b.high or (a.high == b.high and a.low < b.low);
    }
};

/// Declarations that apply, of one block and one importance, with where
/// they stand in the cascade.
const Part = struct {
    key: Key,
    declared: *const sheet_module.Declared,
    block: sheet_module.Block,
    important: bool,
    origin: Origin,
    /// For revert-layer: the class and layer it is in; for revert-rule
    /// the rule.
    layer: u32,
    rule: u32,
    /// The tree whose sheet it is of (row 19): where `animation-name`'s
    /// `@keyframes` are looked for.
    tree: u32 = 0,
};

/// Classes of declarations, the weakest first (CSS Cascade 5's origins
/// and importance, the style attribute in between).
const Class = enum(u8) {
    user_agent,
    user,
    author,
    author_attribute,
    author_important,
    author_attribute_important,
    user_important,
    user_agent_important,
};

fn classOf(origin: Origin, important: bool, attribute: bool) Class {
    return switch (origin) {
        .user_agent => if (important) .user_agent_important else .user_agent,
        .user => if (important) .user_important else .user,
        .author => if (important)
            (if (attribute) .author_attribute_important else .author_important)
        else
            (if (attribute) .author_attribute else .author),
    };
}

/// A longhand's or custom property's state while the parts are walked
/// down for it.
const Decision = struct {
    stamp: u32 = 0,
    decided: bool = false,
    /// The declaration found: its part and index in the part's block.
    part: u32 = 0,
    index: u32 = 0,
    skip_origin: ?Origin = null,
    skip_layer: ?struct { class: Class, layer: u32 } = null,
    skip_rule: ?u32 = null,
};

fn sameMedia(a: Settings, b: Settings) bool {
    return a.width == b.width and a.height == b.height and a.dark == b.dark and a.dpi == b.dpi and
        a.font_size == b.font_size and a.reduced_motion == b.reduced_motion and
        a.more_contrast == b.more_contrast and a.print == b.print;
}

/// The layers from `root` down ranked from 0, each after its
/// children, in their order: a walk along the links, not a recursion,
/// for layers go as deep as imports in imports have them.
fn rankLayers(layers: []LayerNode, root: u32) void {
    var rank: u16 = 0;
    var node = root;
    while (true) {
        // Down to the first that has no children.
        while (layers[node].first_child != none) node = layers[node].first_child;
        // Ranked, and the ones above it whose last child it is.
        while (true) {
            layers[node].rank = rank;
            rank += 1;
            if (node == root) return;
            if (layers[node].next != none) {
                node = layers[node].next;
                break;
            }
            node = layers[node].parent;
        }
    }
}

/// Whether two selectors' subjects are filed alike.
fn sameKeys(a: selectors.Keys, b: selectors.Keys) bool {
    return sameName(a.id, b.id) and sameName(a.class, b.class) and sameName(a.tag, b.tag) and a.root == b.root and sameName(a.attribute, b.attribute);
}

fn sameName(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

/// One way the element entered last is matched (row 19): in the
/// context `context`, as itself, as what `::slotted()` of a slot it
/// is assigned to reaches, or as a part `::part()` reaches.
const Pass = struct {
    context: u8 = own_context,
    slotted: ?selectors.Target = null,
    part: ?selectors.Part = null,
    /// The tree whose page rules it matches: those of another filed
    /// with the user agent's (`Index.merged`) are passed over.
    page: u32 = 0,
    /// Whether it matches the user agent's and the user's rules.
    base: bool = true,
    /// A node of a WebVTT cue (`styleCue`, 1.31): only the `::cue()`
    /// rules are matched, their compounds asked of it.
    cue: ?selectors.Target = null,
};

/// The sheets of a WebVTT track - its file's `STYLE` blocks - attached
/// to the cues of an open element (`Walk.attachCueSheets`, 1.33), and
/// their rules that may style a cue, filed once: as Blink's
/// `MatchVTTRules` collects them, cascaded where a style attribute's
/// declarations stand (`Walk.gatherCueParts`).
const CueSheets = struct {
    /// The level they are attached at: `depth` with their element
    /// entered last; 0 for none attached.
    depth: usize = 0,
    sheets: List(*const Sheet) = .{},
    entries: List(CueEntry) = .{},
    /// The rules a cue's root or node matched, while it is styled.
    found: List(CueFound) = .{},

    fn deinit(cs: *CueSheets, m: Memory) void {
        cs.sheets.deinit(m);
        cs.entries.deinit(m);
        cs.found.deinit(m);
        cs.depth = 0;
    }

    fn clear(cs: *CueSheets) void {
        cs.sheets.clear();
        cs.entries.clear();
        cs.found.clear();
        cs.depth = 0;
    }
};

/// A complex selector of a rule of a sheet attached to the cues whose
/// subject is `::cue` or `::cue()`.
const CueEntry = struct {
    sheet: u32,
    rule: u32,
    complex: u32,
    specificity: u32,
    /// The rule's place among the attached sheets' rules, in the order
    /// of the sheets and of their rules.
    order: u32,
    /// The rule is under an `@container` condition, asked of each cue.
    container: bool,
};

/// A rule of a sheet attached to the cues that matched: the highest
/// specificity of its selectors that did.
const CueFound = struct {
    sheet: u32,
    rule: u32,
    order: u32,
    specificity: u32,
};

/// Whether a condition of a sheet is, or is in, a condition of that
/// kind.
fn sheetUnder(sheet: *const Sheet, first: u32, kind: @FieldType(sheet_module.Condition, "kind")) bool {
    var at = first;
    const conditions = sheet.conditions.items();
    while (at != none) : (at = conditions[at].parent) {
        if (conditions[at].kind == kind) return true;
    }
    return false;
}

/// `css.Element` as the selectors read it, kept in the walk's memory:
/// its strings copied, one after another in one piece - the caller's
/// last only the call, and `MatchSelector` may ask of any attribute.
fn keepElement(given: *const css.Element, stack: *Stack) Error!*element.Element {
    const e = &(try stack.alloc(element.Element, 1))[0];
    const classes = try stack.alloc([]const u8, given.class_count);
    for (classes, 0..) |*class, i| class.* = std.mem.span(given.classes.?[i]);
    const attributes = try stack.alloc(element.Attribute, given.attribute_count);
    for (attributes, 0..) |*a, i| {
        const from = given.attributes.?[i];
        a.* = .{ .name = std.mem.span(from.name), .namespace = if (from.namespace) |ns| std.mem.span(ns) else "", .value = std.mem.span(from.value) };
    }

    const states = try stack.alloc([]const u8, given.custom_state_count);
    for (states, 0..) |*s, i| s.* = std.mem.span(given.custom_states.?[i]);
    e.* = .{
        .name = std.mem.span(given.name),
        .namespace = if (given.namespace) |ns| std.mem.span(ns) else element.html_namespace,
        .html = !given.flags.not_html,
        .id = if (given.id) |id| std.mem.span(id) else "",
        .classes = classes,
        .attributes = attributes,
        .lang = if (given.lang) |l| std.mem.span(l) else null,
        .direction = if (given.flags.rtl) .rtl else .ltr,
        .state = @bitCast(given.state),
        .custom_states = states,
        .root = given.flags.root,
        .empty = given.flags.empty,
        .index = given.index,
        .count = given.count,
        .type_index = given.type_index,
        .type_count = given.type_count,
        .marks = given.marks,
    };
    var size = e.name.len + e.namespace.len + e.id.len + (if (e.lang) |l| l.len else 0);
    for (classes) |class| size += class.len;
    for (attributes) |a| size += a.name.len + a.namespace.len + a.value.len;
    for (states) |state| size += state.len;
    var text = Text{ .room = try stack.alloc(u8, size) };
    e.name = text.keep(e.name);
    e.namespace = text.keep(e.namespace);
    e.id = text.keep(e.id);
    if (e.lang) |l| e.lang = text.keep(l);
    for (classes) |*class| class.* = text.keep(class.*);
    for (attributes) |*a| a.* = .{ .name = text.keep(a.name), .namespace = text.keep(a.namespace), .value = text.keep(a.value) };
    for (states) |*state| state.* = text.keep(state.*);
    return e;
}

/// Strings copied one after another into a piece of the walk's memory
/// of their size.
const Text = struct {
    room: []u8,
    used: usize = 0,

    fn keep(t: *Text, given: []const u8) []const u8 {
        const copy = t.room[t.used..][0..given.len];
        @memcpy(copy, given);
        t.used += given.len;
        return copy;
    }
};

/// How many trees out or in an element's rules are looked for.
const max_contexts = 63;

/// The rules filed in `buckets` under `name` in lower case.
fn lowerFind(buckets: *const Buckets, keys: []const []u8, name: []const u8) ?[]const u32 {
    var lower: [64]u8 = undefined;
    if (name.len <= lower.len) {
        for (name, 0..) |ch, i| lower[i] = std.ascii.toLower(ch);
        return buckets.find(lower[0..name.len]);
    }
    // A name longer than any filed: the rules of its name are looked
    // for among them all.
    for (keys) |key| if (std.ascii.eqlIgnoreCase(key, name)) return buckets.find(key);
    return null;
}

/// Which open elements are roots of a scope and of each scope it is
/// nested in, as far as `isRoot` has found out: a row for the scope,
/// then one for each further out, a byte for each depth - 0 not asked
/// yet, 1 no root, 2 a root. Each is worked out once. Asked again for
/// every way out through the scopes around, scopes nested in each
/// other whose roots are few would take time that grows with the
/// depth to the power of the nesting: ten `@scope (span)` in each
/// other over 32 elements took 17 seconds.
const Roots = struct {
    known: []u8,
    columns: u32,
};

const hints_layer: u32 = none - 1;

const attribute_layer: u32 = none - 2;

/// The rule of an `@position-try` rule's part (1.42), which `revert-rule`
/// passes over.
const try_layer: u32 = none - 3;

const try_fallbacks_id = properties.id("position-try-fallbacks");

/// An option of `position-try-fallbacks` an element is styled with
/// (`Walk.stylePositionTry`).
const PositionTry = struct {
    part: ?Part = null,
    flip: anchors.Flip,
    area: css.PositionArea = .{},
};

/// A `@position-try` rule found: the sheet it is in, and itself.
const PositionTryFound = struct { sheet: *const Sheet, rule: *const sheet_module.PositionTryRule };

/// Where declarations stand, as CSS Cascade 6 sorts them: origin
/// and importance; context - for the page's, the tree it was matched
/// in (row 19): one further out stronger, one further in when
/// important -; the style attribute; layer (turned over when
/// important); specificity; scope's nearness; order. The hints have
/// no context nor rank: they are below every page declaration. The
/// style attribute's has none: its context is above every layer.
fn makeKey(origin: Origin, important: bool, attribute: bool, context: ?u8, rank: ?u16, proximity: u32, specificity: u32, order: u32) Key {
    const class: u64 = switch (origin) {
        .user_agent => if (important) 5 else 0,
        .user => if (important) 4 else 1,
        .author => if (important) 3 else 2,
    };
    // The user agent's and the user's sheets style every tree alike.
    const strength: u64 = if (origin != .author) 0 else if (context) |n| (if (important) @as(u64, n) else 255 - @as(u64, n)) else 0;
    const layer: u64 = if (rank) |r| (if (important) 0x10000 - @as(u64, r) else @as(u64, r) + 1) else 0;
    // Nearer is stronger; outside a scope is the farthest.
    const near: u64 = if (proximity == std.math.maxInt(u32)) 0 else 0xFFFF - @as(u64, @min(proximity, 0xFFFE));
    return .{
        .high = (class << 60) | (strength << 52) | (@as(u64, @intFromBool(attribute)) << 51) | (layer << 34) | specificity,
        .low = (near << 32) | order,
    };
}

/// A custom property's value as a CSS-wide keyword, when it is one.
fn wideOfText(text: []const u8) ?properties.Wide {
    const t = custom.trim(text);
    for (grammar.wide_keywords, 0..) |word, i| if (std.ascii.eqlIgnoreCase(t, word)) return @enumFromInt(i);
    return null;
}

// --- computing ----------------------------------------------------------------------

/// The longhands worked out first, in this order: what the others'
/// values need - the font for its units, the colour for
/// `currentcolor`, the writing mode for the logical units -, and
/// `math-depth` before the size `font-size: math` scales by it.
const early = [_]properties.Id{
    // The effective zoom before the widths that are snapped zoomed
    // (1.33).
    properties.id("zoom"),
    properties.id("color-scheme"),
    properties.id("writing-mode"),
    properties.id("direction"),
    properties.id("text-orientation"),
    properties.id("font-family"),
    properties.id("font-style"),
    properties.id("font-weight"),
    properties.id("font-width"),
    properties.id("math-depth"),
    properties.id("font-size"),
    properties.id("font-size-adjust"),
    properties.id("line-height"),
    properties.id("color"),
};

const early_set: Allowed = build: {
    var set = Allowed.initEmpty();
    for (early) |property| set.set(property);
    break :build set;
};

const flow = [_]properties.Id{ properties.id("writing-mode"), properties.id("direction") };

/// The longhands the pseudo-element `pseudo` (its number, 0 for the
/// element) takes from its rules; null for all of them.
fn allowedOf(pseudo: u8) ?*const Allowed {
    if (pseudo == first_line_code) return &first_line_allowed;
    if (pseudo == first_letter_code) return &first_letter_allowed;
    if (pseudo == cue_code) return &cue_allowed;
    return null;
}

// --- styles shared ------------------------------------------------------------------

/// Whether a style may be shared (`Shared`): not one of an element
/// with a style attribute or hints - the caller's declarations, known
/// by no rule -, one styled for its starting style, or one with
/// transitions running.
fn mayShare(given: ?*const css.Element, pseudo: u8) bool {
    const g = given orelse return pseudo != 0;
    if (pseudo != 0) return false;
    return g.style == null and g.hints == null and !g.flags.starting_style and g.transitions == null;
}

/// What a style is worked out of besides the declarations that apply.
fn shareKeyOf(context: *const computed.Context, customs: *const CustomMap, pseudo: u8, asked_container: bool) ShareKey {
    var bits: u32 = pseudo;
    if (context.mathml) bits |= 1 << 8;
    if (context.html_table) bits |= 1 << 9;
    if (asked_container) bits |= 1 << 10;
    var query: [2]u64 = .{ 0, 0 };
    for (0..2) |axis| {
        if (context.query_found[axis]) bits |= @as(u32, 1) << @intCast(11 + axis);
        if (context.query[axis]) |size| {
            bits |= @as(u32, 1) << @intCast(13 + axis);
            query[axis] = @bitCast(size);
        }
    }
    // The script of its language, which its font keeps (`css.Font.
    // script`, 1.38) and its font's units are measured in (1.37).
    bits |= @as(u32, @intFromEnum(context.script)) << 16;
    return .{ .parent = context.parent, .layout_parent = context.layout_parent, .root = context.root, .customs = customs, .query = query, .bits = bits, .zoom = @as(u64, @bitCast(context.parent_zoom)) ^ @intFromBool(context.zoom_ignored) };
}

/// Whether the element's style runs animations, which its times
/// decide: not shared.
fn runsAnimations(b: *const computed.Builder, pseudo: u8) bool {
    if (pseudo != 0) return false;
    const a = &b.animations;
    for (0..a.name_count) |k| {
        if (a.names.?[k] != null) return true;
    }
    return false;
}

/// The address the declarations' `url()`s are read against; null for
/// none.
fn addressOf(declared: *const sheet_module.Declared) ?[]const u8 {
    return if (declared.address.len == 0) null else declared.address;
}

// --- animations and transitions (1.17) -----------------------------------------------

/// A `@keyframes` rule found: the sheet it is in, and itself.
const Keyframes = struct { sheet: *const Sheet, rule: *const sheet_module.KeyframesRule };

/// Whether keyframe `n`'s value of `property` is mixed by its type,
/// as Blink reads keyframes' values (1.26): `math-depth` only where
/// the keyframe gives an integer - not `add()` nor `auto-add`, not the
/// value beneath where it gives none (`n` below 0) -, `font-size`
/// not where it is `math`; every other property always.
fn keyframeMixes(declared: *const sheet_module.Declared, list: []const sheet_module.Keyframe, n: isize, property: properties.Id) bool {
    const depth = property == properties.id("math-depth");
    if (!depth and property != properties.id("font-size")) return true;
    if (n < 0) return !depth;
    var mixes = !depth;
    for (declared.declarationsOf(list[@intCast(n)].block)) |d| {
        if (d.property != property) continue;
        mixes = switch (d.value) {
            .matches => |run| mixes: {
                for (declared.store.matches.items()[run.start..][0..run.count]) |m| {
                    const keyword = m.role == .leaf and m.node.kind == .keyword;
                    if (depth and (keyword or m.role == .function)) break :mixes false;
                    if (!depth and keyword and std.ascii.eqlIgnoreCase(m.node.text, "math")) break :mixes false;
                }
                break :mixes true;
            },
            else => !depth,
        };
    }
    return mixes;
}

fn keyframeGives(declared: *const sheet_module.Declared, f: sheet_module.Keyframe, property: properties.Id) bool {
    for (declared.declarationsOf(f.block)) |d| if (d.property == property) return true;
    return false;
}

/// An element's own custom property put in its map where it has a
/// value (`customProperties`).
fn ownEntry(merged: *List(CustomEntry), p: Pending) void {
    if (p.state != .done) return;
    merged.room[merged.len] = .{ .number = p.number, .value = p.value, .kept = p.kept };
    merged.len += 1;
}

/// Whether a part's declarations are in a sheet: not the style
/// attribute's or the hints, which are the caller's.
fn inSheet(part: *const Part) bool {
    return part.layer != attribute_layer and part.layer != hints_layer;
}

/// A custom property and its name's place among all the names.
const Ranked = struct { rank: u32, property: css.CustomProperty };

pub const Cascade = struct {
    memory: Memory,
    /// What the kept tables are made in - the groups' and values' sets,
    /// the styles shared, the maps of custom properties -: memory any
    /// task may take at once (1.30), the cascade's own where one task
    /// styles alone.
    tables: Memory,
    settings: Settings,
    /// What the styles of the cascade's own walk are kept in until the
    /// cascade is reset.
    arena: intern.Arena,
    kept: computed.Kept,
    /// The sheets' `@font-face`, `@font-feature-values` and
    /// `@font-palette-values` that hold, read when the sheets are put in
    /// order (1.12).
    font_rules: fontrules.FontRules,
    /// The sheets' `@counter-style` rules that hold and the predefined
    /// styles, worked out as they are asked for (1.41).
    counter_rules: counter_styles.Rules,
    groups: Groups = .{},
    sheets: List(*Sheet) = .{},
    /// Selector lists on their own whose look-ahead questions the walk
    /// that looks ahead answers as well (`AddSelector`), the caller's.
    added: List(*const Standalone) = .{},
    names: custom.Names,
    index: Index = .{},
    /// The cascade's own walk: the caller's (1.30).
    walk: Walk,
    /// What the kept tables are added to under while several walks
    /// style at once (1.30); null while one does.
    lock: ?*const intern.Lock = null,
    /// What was gathered and styled ahead (1.30, `styleAhead`).
    ahead: Ahead,
    /// What runs the helpers that style ahead; none, and the caller's
    /// walk styles ahead alone (1.30).
    helpers: ?Helpers = null,
    /// The helpers' walks, kept for the next `styleAhead` (1.30).
    workers: [most_workers - 1]?*Worker = @splat(null),
    /// The fewest elements gathered a walk of `styleAheadAsked` has
    /// (`ahead_per_walk`; a test may make it fewer).
    per_walk: u32 = ahead_per_walk,
    /// The custom properties' names the sheets' declarations hold are
    /// numbered (`freeze`): until the index is built again.
    names_frozen: bool = false,
    /// The custom properties' names by number in the order of their
    /// text, and each one's place in that order (`rankNames`): what a
    /// style's custom group is sorted by.
    name_order: List(u32) = .{},
    name_ranks: List(u32) = .{},
    /// Each custom property's name as the styles keep it, by number,
    /// once kept; until the cascade is reset.
    kept_names: List(?[*:0]const u8) = .{},
    /// The registered properties' initial values as they compute, by
    /// number, each worked out when first needed; until the cascade is
    /// reset, or its sheets are put in order again.
    initials: List(?custom.Value) = .{},
    /// The custom group of an element that has no custom property but
    /// the registered ones' initial values.
    empty_group: ?*const css.Custom = null,
    /// The maps whose groups were made, by their entries; until the
    /// cascade is reset, or its sheets are put in order again.
    custom_groups: CustomGroups = .{},
    /// The maps of custom properties worked out, by what they were worked
    /// out of; until the cascade is reset, or its sheets are put in order
    /// again.
    custom_maps: CustomMaps = .{},
    /// The styles shared by the elements worked out of the same
    /// (`Shared`); until the cascade is reset, or its sheets are put in
    /// order again.
    shared: SharedStyles = .{},
    /// How many elements' transitions (`css.Transitions`) are not given
    /// back: their values hold the numbers of the colours made from
    /// `currentcolor` (`computed.MadeColours`), which a reset keeps while
    /// any is.
    transition_sets: usize = 0,
    /// Whether the cascade takes its shortcuts (1.29): styles shared
    /// (`Shared`), maps of custom properties over a base
    /// (`CustomMap.base`), rules passed over by the states their subject
    /// asks (`Entry.states`), the selectors in a `:has()` by what their
    /// subject asks (`Registry.filter`). The tests turn them off to hold
    /// what is worked out without them against what is with them.
    shortcuts: bool = true,

    pub fn init(m: Memory, settings: Settings) Error!*Cascade {
        return initWith(m, m, settings);
    }

    /// A cascade whose kept tables are made in `tables`, which several
    /// tasks may take memory from at once (1.30).
    pub fn initWith(m: Memory, tables: Memory, settings: Settings) Error!*Cascade {
        const c = m.create(Cascade) orelse return error.OutOfMemory;
        c.* = .{
            .memory = m,
            .tables = tables,
            .settings = settings,
            .arena = .{ .backing = m },
            .kept = .{ .table = tables },
            .font_rules = fontrules.FontRules.init(m),
            .counter_rules = counter_styles.Rules.init(m),
            .names = .{ .memory = m },
            .walk = undefined,
            .ahead = .{ .gathered = .{ .stack = .{ .backing = m, .piece = Gathered.piece } } },
        };
        c.walk.init(c, m, &c.arena) catch {
            m.destroy(Cascade, c);
            return error.OutOfMemory;
        };
        return c;
    }

    pub fn deinit(c: *Cascade) void {
        const m = c.memory;
        c.walk.resetWalk();
        for (&c.workers) |*slot| if (slot.*) |worker| {
            worker.walk.deinit();
            worker.arena.reset();
            m.destroy(Worker, worker);
            slot.* = null;
        };
        c.ahead.gathered.deinit(m);
        c.ahead.jobs.deinit(m);
        c.index.deinit(m);
        c.font_rules.clear();
        c.counter_rules.clear();
        c.groups.deinit(c.tables);
        c.custom_groups.deinit(c.tables);
        c.custom_maps.deinit(c.tables);
        c.shared.deinit(c.tables);
        c.kept.deinit();
        c.walk.deinit();
        c.arena.reset();
        c.sheets.deinit(m);
        c.added.deinit(m);
        c.names.deinit();
        c.name_order.deinit(m);
        c.name_ranks.deinit(m);
        c.kept_names.deinit(m);
        c.initials.deinit(m);
        m.destroy(Cascade, c);
    }

    /// A sheet added after those added before it.
    pub fn addSheet(c: *Cascade, sheet: *Sheet) Error!void {
        if (!c.sheets.append(c.memory, sheet)) return error.OutOfMemory;
        c.index.built = false;
    }

    /// A selector list on its own whose look-ahead questions the walk
    /// that looks ahead answers with the sheets', so that
    /// `matchStandalone` answers them; one that asks none is matched
    /// without, and is not kept.
    pub fn addSelector(c: *Cascade, standalone: *const Standalone) Error!void {
        if (!selectors.usesLookAhead(&standalone.list)) return;
        for (c.added.items()) |known| if (known == standalone) return;
        if (!c.added.append(c.memory, standalone)) return error.OutOfMemory;
        c.index.built = false;
    }

    /// The styles given back and the walk begun again with new settings.
    pub fn reset(c: *Cascade, settings: Settings) void {
        c.walk.endWalk();
        c.dropAhead();
        c.groups.clear(c.tables);
        c.walk.lasts = .{};
        c.walk.unzoomed = @splat(.{});
        c.kept.clear();
        c.kept_names.clear();
        // The custom properties' maps they were read with are given
        // back.
        c.forgetSubstitutions();
        c.arena.reset();
        for (c.workers) |slot| if (slot) |worker| {
            worker.arena.reset();
            worker.walk.lasts = .{};
            worker.walk.unzoomed = @splat(.{});
            worker.walk.root_style = null;
        };
        c.initials.clear();
        c.empty_group = null;
        c.custom_groups.clear(c.tables);
        c.custom_maps.clear(c.tables);
        c.shared.clear(c.tables);
        // No style is left that holds a colour made from currentcolor,
        // nor a transition: their numbers are free again.
        if (c.transition_sets == 0) c.kept.made.deinit(c.kept.table);
        c.walk.root_style = null;
        // What the media ask, and how the quirks file ids and classes,
        // are worked out again when they changed.
        if (!sameMedia(c.settings, settings) or settings.quirks != c.settings.quirks) c.index.built = false;
        c.settings = settings;
    }

    /// The walk begun again, the styles answered kept (1.14's
    /// `RestartCascade`): the next element entered begins a tree.
    pub fn restart(c: *Cascade) void {
        c.walk.endWalk();
        c.settings.mark_walk = false;
        c.dropAhead();
    }

    /// Every walk's values with var() in them given back
    /// (`Walk.substitutedOf`): the custom properties they were read with
    /// are, or what var() names may be registered otherwise.
    fn forgetSubstitutions(c: *Cascade) void {
        c.walk.forgetSubstitutions();
        for (c.workers) |slot| if (slot) |worker| worker.walk.forgetSubstitutions();
    }

    // --- the walk, the caller's ---------------------------------------------------------

    /// The element reached: matched, cascaded and computed against the
    /// one it is in. Null on a walk that only marks.
    pub fn enter(c: *Cascade, given: *const css.Element) Error!?*const css.Style {
        // A walk that gathers makes no style (1.30): the element is
        // passed over, and nothing of the walk styled ahead.
        if (c.ahead.gathering) {
            _ = c.lose();
            return null;
        }
        return c.walk.enter(given);
    }

    /// The element reached in the walk that looks ahead (`MarkElement`):
    /// the first such element after a reset or a restart begins that
    /// walk. False where it could not be entered, and while a walk that
    /// styles is open: the element is not entered then, and its `leave`
    /// passes over it.
    pub fn mark(c: *Cascade, given: *const css.Element) bool {
        if (!c.settings.mark_walk) {
            const w = &c.walk;
            if (w.depth > 0 or w.roots.len > 0 or w.lost > 0 or c.ahead.gathering) {
                w.lost += 1;
                return false;
            }
            c.forgetAhead();
            c.settings.mark_walk = true;
            // On a cascade of several walks, the walk that looks ahead
            // gathers too (1.30).
            if (c.walksFor(0) > 1) c.ahead.gathering = true;
        }
        if (c.ahead.gathering) return c.gatherEnter(given);
        _ = c.walk.enter(given) catch return false;
        return true;
    }

    /// The element left, once its children are done.
    pub fn leave(c: *Cascade) void {
        if (c.ahead.gathering) c.gatherLeave();
        c.walk.leave();
    }

    /// A shadow tree entered (`Walk.enterShadow`).
    pub fn enterShadow(c: *Cascade, host: ?*const css.Style) Error!void {
        if (c.ahead.gathering) return c.gatherEnterShadow(host);
        return c.walk.enterShadow(host);
    }

    /// The shadow tree entered last left, and the elements still open in
    /// it with it.
    pub fn leaveShadow(c: *Cascade) void {
        if (c.ahead.gathering) return c.gatherLeaveShadow();
        c.walk.leaveShadow();
    }

    /// Whether the element entered last is one the list names
    /// (`Walk.matchStandalone`).
    pub fn matchStandalone(c: *Cascade, standalone: *const Standalone) Error!bool {
        return c.walk.matchStandalone(standalone);
    }

    /// The element entered last made `:scope` to `matchStandalone` until
    /// it is left.
    pub fn scopeElement(c: *Cascade) void {
        c.walk.scopeElement();
    }

    /// A pseudo-element of the element entered last; null when it makes
    /// none.
    pub fn stylePseudo(c: *Cascade, pseudo: css.Pseudo) Error!?*const css.Style {
        return c.walk.stylePseudo(pseudo);
    }

    /// The element entered last styled again, or a pseudo-element of it
    /// or of one above it, over `parent` (`Walk.styleOver`).
    pub fn styleOver(c: *Cascade, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
        return c.walk.styleOver(pseudo, up, parent);
    }

    /// A node of a WebVTT cue of the element entered last (`StyleCue`,
    /// 1.31).
    pub fn styleCue(c: *Cascade, node: *const css.Element, parent: *const css.Style) Error!?*const css.Style {
        return c.walk.styleCue(node, parent);
    }

    /// The element entered last with an option of its
    /// `position-try-fallbacks` (`StylePositionTry`, 1.42;
    /// `Walk.stylePositionTry`).
    pub fn stylePositionTry(c: *Cascade, style: *const css.Style, index: u32) Error!?*const css.Style {
        return c.walk.stylePositionTry(style, index);
    }

    /// A track's sheets attached to the cues of the element entered last
    /// (`AttachCueSheets`, 1.33; `Walk.attachCueSheets`).
    pub fn attachCueSheets(c: *Cascade, sheets: []const *const Sheet) Error!bool {
        if (c.ahead.gathering) return false;
        return c.walk.attachCueSheets(sheets);
    }

    /// Whether the conditions a rule of a sheet attached to the cues is
    /// under hold as far as they are known once: its `@media`; never
    /// `@starting-style`, as no cue is styled for its starting style;
    /// `@container` is asked of each cue (`Walk.containersOf`).
    fn cueConditionsHold(c: *const Cascade, sheet: *const Sheet, first: u32) Error!bool {
        const conditions = sheet.conditions.items();
        var at = first;
        while (at != none) : (at = conditions[at].parent) {
            switch (conditions[at].kind) {
                .media => if (!try c.mediaHolds(conditions[at].queries.?)) return false,
                .container => {},
                .starting_style => return false,
            }
        }
        return true;
    }

    // --- styled ahead, on several cores (1.30) ------------------------------------------

    /// The element reached in a walk that gathers (`GatherElement`): kept,
    /// with where it stands, for `styleAhead` to style; no style is made.
    /// The first after `init`, `reset` or `restart` - or after the walk
    /// `styleAhead` answers - begins the walk. False where it could not
    /// be kept, and while another walk is open: the element is not
    /// entered then, and its `leave` passes over it.
    pub fn gather(c: *Cascade, given: *const css.Element) bool {
        if (!c.ahead.gathering) {
            const w = &c.walk;
            if (w.depth > 0 or w.roots.len > 0 or w.lost > 0 or w.shadow_depth > 0 or c.settings.mark_walk) {
                w.lost += 1;
                return false;
            }
            c.forgetAhead();
            c.ahead.gathering = true;
        }
        return c.gatherEnter(given);
    }

    /// Every element gathered given back, and the answers styled ahead.
    fn forgetAhead(c: *Cascade) void {
        c.ahead.gathered.clear();
        c.ahead.gathering = false;
        c.ahead.answering = false;
    }

    /// `forgetAhead`, and the room they were kept in given back too: on
    /// `reset` and `restart`, which end the walk that was answered - the
    /// room is some hundred bytes an element gathered. The next walk that
    /// gathers takes room for as many again at once.
    fn dropAhead(c: *Cascade) void {
        c.ahead.gathered.release(c.memory);
        c.ahead.jobs.deinit(c.memory);
        c.forgetAhead();
    }

    /// An element nothing is styled ahead for, as the walk that gathers
    /// could not keep it.
    fn lose(c: *Cascade) bool {
        c.ahead.gathered.broken = true;
        c.walk.lost += 1;
        return false;
    }

    fn gatherEnter(c: *Cascade, given: *const css.Element) bool {
        const g = &c.ahead.gathered;
        const w = &c.walk;
        const m = c.memory;
        const d = w.depth;
        if (w.lost > 0) return c.lose();
        if (g.nodes.room.len == 0) g.reserveExpected(m);
        if (!g.nodes.reserve(m, 1) or !g.answers.reserve(m, 1) or !g.events.reserve(m, 1) or !g.open.reserve(m, 1)) return c.lose();
        // The orders are an element's place in the page: some thousand.
        const ordered = given.flags.ordered and given.order < 1 << 24;
        if (ordered) while (g.by_order.len <= given.order) if (!g.by_order.append(m, none)) return c.lose();
        const kept = keepElement(given, &g.stack) catch return c.lose();
        const shadow_top = w.shadow_depth > 0 and w.shadows.items()[w.shadow_depth - 1].base == d;
        const parent: u32 = if (d == 0 or shadow_top) none else g.open.items()[d - 1];
        _ = w.enterWith(given, kept, given) catch {
            g.broken = true;
            if (w.depth > d) _ = g.open.append(m, none);
            return false;
        };
        const n: u32 = @intCast(g.nodes.len);
        _ = g.nodes.append(m, .{
            .kept = kept,
            .given = given.*,
            .event = @intCast(g.events.len),
            .parent = parent,
            .depth = @intCast(d),
            .in_shadow = w.shadow_depth > 0,
            .plain = w.shadow_depth == 0,
        });
        _ = g.answers.append(m, .{});
        _ = g.events.append(m, .{ .kind = .enter, .at = n });
        _ = g.open.append(m, n);
        if (ordered) g.by_order.items()[given.order] = n;
        return true;
    }

    /// The element entered last in a walk that gathers left: the shadow
    /// trees entered in it and not left with it.
    fn gatherLeave(c: *Cascade) void {
        const w = &c.walk;
        const g = &c.ahead.gathered;
        const m = c.memory;
        if (w.lost > 0 or w.depth == 0) return;
        var k = w.shadow_depth;
        while (k > 0 and w.shadows.items()[k - 1].base >= w.depth) : (k -= 1) g.record(m, .leave_shadow, 0);
        const n = g.open.pop() orelse return;
        if (n == none) return;
        g.record(m, .leave, n);
        const node = &g.nodes.items()[n];
        node.end = @intCast(g.events.len);
        node.size = @intCast(g.nodes.len - n);
    }

    fn gatherEnterShadow(c: *Cascade, host: ?*const css.Style) Error!void {
        const w = &c.walk;
        const g = &c.ahead.gathered;
        const m = c.memory;
        const before = w.shadow_depth;
        w.enterShadow(host) catch |err| {
            g.broken = true;
            return err;
        };
        if (w.shadow_depth == before or !g.hosts.append(m, host)) {
            g.broken = true;
            return;
        }
        g.record(m, .enter_shadow, @intCast(g.hosts.len - 1));
        // Its top elements are no kids its parent may hand out.
        if (w.depth > 0) {
            const open = g.open.items()[w.depth - 1];
            if (open != none) g.nodes.items()[open].plain = false;
        } else g.top_plain = false;
    }

    fn gatherLeaveShadow(c: *Cascade) void {
        const w = &c.walk;
        if (w.lostShadow().* > 0 or w.shadow_depth == 0) return w.leaveShadow();
        const base = w.shadows.items()[w.shadow_depth - 1].base;
        while (w.depth > base) {
            c.gatherLeave();
            w.leave();
        }
        c.ahead.gathered.record(c.memory, .leave_shadow, 0);
        w.leaveShadow();
    }

    /// The elements gathered since the walk that gathers began styled
    /// ahead (`StyleAheadTagList`): the root down, each element against
    /// its parent's style as `enter` would style it there, with the
    /// pseudo-elements `pseudos` names (`1 << css.CSSPE_BEFORE | ...`);
    /// the kids of an element once it is styled by whichever walk is
    /// free - the caller's one of them, and as many as `workers` says (0
    /// for `Settings.workers`), no more than `Settings.workers` nor the
    /// helpers' cores (`walksFor`). A
    /// subtree under an element of `display: none` is not styled. The
    /// walk that gathered is closed, and one begun as `restart` begins
    /// it, whose `enter` answers an element gathered (`flags.ordered`)
    /// what was styled for it. How many elements were styled ahead; 0
    /// where none could be, and the walk styles them as before.
    pub fn styleAhead(c: *Cascade, pseudos: u32, workers: u32) u32 {
        const a = &c.ahead;
        if (!a.gathering) return 0;
        // The walk that gathered closed: what is still open in it left.
        const w = &c.walk;
        w.lost = 0;
        while (w.depth > 0) {
            c.gatherLeave();
            w.leave();
        }
        while (w.shadow_depth > 0) c.gatherLeaveShadow();
        w.endWalk();
        c.settings.mark_walk = false;
        a.gathering = false;
        // Answered from only once there is something to answer: on 0 the
        // walk after styles as after `restart`.
        a.answering = false;
        const g = &a.gathered;
        if (g.broken or g.nodes.len == 0 or !g.finish(c.memory)) return 0;
        c.build() catch return 0;
        c.freeze() catch return 0;
        // The walks: the caller's and the helpers'.
        var walks = c.walksFor(workers);
        var made: u32 = 1;
        while (made < walks) : (made += 1) if (c.workerAt(made) == null) break;
        walks = made;
        a.walks = walks;
        // The queue, with room for a job a node.
        a.jobs.clear();
        if (!a.jobs.reserveExact(c.memory, g.nodes.len + 1)) return 0;
        a.answering = true;
        a.queue = .{};
        a.styled = 0;
        a.pseudos = pseudos;
        a.root_style = w.root_style;
        const count: u32 = @intCast(g.nodes.len);
        a.grain = if (a.check) 4 else if (walks == 1) std.math.maxInt(u32) else @max(16, count / (walks * 8));
        a.lock = if (c.helpers) |h| h.lock else a.spin.lock();
        if (g.top_plain) {
            a.pushKids(none, 0, g.tops.len);
        } else a.push(.{ .parent = none, .first = 0, .from = 0, .to = @intCast(g.events.len) });
        const several = walks > 1;
        a.desk = .{ .real = c.settings.font_hook, .lock = &a.lock.?, .table = c.tables };
        if (several) {
            c.lock = &a.lock.?;
            c.kept.lock = c.lock;
            if (c.settings.font_hook != null) {
                w.font_hook = &a.desk.here;
                for (c.workers[0 .. walks - 1]) |worker| worker.?.walk.font_hook = &a.desk.helper;
            }
        }
        const helpers = c.helpers;
        const started = if (several) helpers.?.startFn(helpers.?.context, walks - 1, runHelper, c) else 0;
        c.work(w, true);
        if (started > 0) helpers.?.waitFn(helpers.?.context);
        a.styled = w.styled_ahead;
        w.styled_ahead = 0;
        for (c.workers[0 .. walks - 1]) |worker| {
            a.styled += worker.?.walk.styled_ahead;
            worker.?.walk.styled_ahead = 0;
        }
        c.lock = null;
        c.kept.lock = null;
        w.font_hook = null;
        for (c.workers[0 .. walks - 1]) |worker| {
            worker.?.walk.font_hook = null;
            worker.?.walk.shed();
        }
        a.desk.forget();
        w.resetWalk();
        w.root_style = a.root_style;
        w.last_given = null;
        return a.styled;
    }

    /// `styleAhead` as css.library's StyleAheadTagList asks it, and a
    /// tool on the host's threads (`threads.zig`): with a walk for each
    /// `per_walk` elements gathered at most; with one walk - one core,
    /// no helpers, `workers` 1, or fewer than twice `per_walk` elements
    /// gathered - nothing is styled ahead, and the walk that gathered is
    /// ended as `restart` ends it, so that the walk after it styles
    /// every element itself.
    pub fn styleAheadAsked(c: *Cascade, pseudos: u32, workers: u32) u32 {
        // A walk for each `per_walk` elements gathered, no more.
        const gathered = c.ahead.gathered.nodes.len / @max(c.per_walk, 1);
        const walks = @min(c.walksFor(workers), @max(1, @min(gathered, most_workers)));
        if (walks < 2) {
            if (c.ahead.gathering) c.restart();
            return 0;
        }
        return c.styleAhead(pseudos, @intCast(walks));
    }

    /// How many walks `styleAhead` styles with, `workers` asked (0 for
    /// `Settings.workers`): no more than `Settings.workers` - a call asks
    /// fewer (`CSSA_Workers`) -, the helpers' cores, nor `most_workers`;
    /// 1 without helpers.
    pub fn walksFor(c: *const Cascade, workers: u32) u32 {
        const own = @min(c.settings.workers, most_workers);
        const asked = if (workers != 0) @min(workers, own) else own;
        const h = c.helpers orelse return 1;
        return @max(1, @min(asked, @max(h.cores, 1)));
    }

    /// What the walks read and must not add to while several style:
    /// every custom property's name a declaration the sheets, the
    /// elements gathered and their hosts hold numbered, their kept names
    /// made, ranked, the registered ones' initial values worked out, and
    /// the custom group of an element with none of its own made.
    fn freeze(c: *Cascade) Error!void {
        const g = &c.ahead.gathered;
        // The sheets' names once an index: some thousand on a page whose
        // root declares a theme's.
        if (!c.names_frozen) {
            for (c.index.occurrences.items()) |occurrence| {
                for (occurrence.sheet.declared.customs.items()) |cd| _ = try c.names.intern(cd.name);
            }
            c.names_frozen = true;
        }
        for (g.nodes.items()) |*n| {
            for ([_]?*const css.Declarations{ n.given.style, n.given.hints }) |held| {
                const d: *const sheet_module.Declarations = @ptrCast(@alignCast(held orelse continue));
                for (d.declared.customsOf(d.block)) |cd| _ = try c.names.intern(cd.name);
            }
        }
        for (g.hosts.items()) |held| {
            const style = held orelse continue;
            const group = style.custom;
            for (0..group.count) |i| _ = try c.names.intern(std.mem.span(group.properties.?[i].name));
        }
        try c.rankNames();
        for (0..c.names.list.len) |number| _ = try c.walk.keptName(@intCast(number));
        for (c.index.registered.items(), 0..) |r, number| {
            if (r != null) _ = try c.walk.initialOf(@intCast(number));
        }
        _ = try c.walk.customGroup(&empty_customs);
    }

    /// Helper `index`'s walk (from 1), made the first time.
    fn workerAt(c: *Cascade, index: u32) ?*Worker {
        if (c.workers[index - 1]) |worker| return worker;
        const h = c.helpers orelse return null;
        const m = h.memoryFn(h.context, index) orelse return null;
        const worker = c.memory.create(Worker) orelse return null;
        worker.* = .{ .arena = .{ .backing = m }, .walk = undefined };
        worker.walk.init(c, m, &worker.arena) catch {
            c.memory.destroy(Worker, worker);
            return null;
        };
        c.workers[index - 1] = worker;
        return worker;
    }

    /// A helper: a walk of its own taken, and jobs from the queue until
    /// none is left.
    fn runHelper(arg: *anyopaque) void {
        const c: *Cascade = @ptrCast(@alignCast(arg));
        const a = &c.ahead;
        const index = @atomicRmw(u32, &a.queue.joined, .Add, 1, .acq_rel) + 1;
        if (index >= a.walks) return;
        const worker = c.workers[index - 1] orelse return;
        c.work(&worker.walk, false);
    }

    /// Jobs taken and done until none is left or being done; the caller
    /// answers the helpers' fonts meanwhile.
    fn work(c: *Cascade, w: *Walk, caller: bool) void {
        const a = &c.ahead;
        while (true) {
            if (a.take()) |job| {
                w.runJob(job, caller);
                _ = @atomicRmw(u32, &a.queue.pending, .Sub, 1, .release);
                continue;
            }
            if (@atomicLoad(u32, &a.queue.pending, .acquire) == 0) return;
            if (caller) a.desk.serve();
            std.atomic.spinLoopHint();
        }
    }

    pub fn usesLookAhead(c: *Cascade) Error!bool {
        try c.build();
        return c.index.uses_look_ahead;
    }

    /// The words of marks each node keeps for the look-ahead questions.
    pub fn markWords(c: *Cascade) Error!u32 {
        try c.build();
        return c.index.registry.words();
    }

    // --- the index ----------------------------------------------------------------------

    fn build(c: *Cascade) Error!void {
        if (c.index.built) return;
        const m = c.memory;
        c.index.deinit(m);
        c.names_frozen = false;
        // The rules are numbered again: no style is shared by them.
        c.shared.clear(c.tables);
        // What var() names may be registered otherwise.
        c.forgetSubstitutions();
        // The layers' roots, one per origin - and one for each shadow
        // tree's page sheets, whose layers are their own (row 19).
        for (0..3) |_| if (!c.index.layers.append(m, .{ .parent = none, .name = "" })) return error.OutOfMemory;
        for (c.sheets.items()) |sheet| {
            const tree_of = if (sheet.origin == .author) sheet.tree else 0;
            try c.placeSheet(sheet, sheet.origin, try c.layerRoot(sheet.origin, tree_of), true, 0, tree_of);
        }
        // The layers ranked: each after its children, the origin's
        // unlayered rules last.
        for (0..3) |root| rankLayers(c.index.layers.items(), @intCast(root));
        for (c.index.tree_roots.items()) |root| rankLayers(c.index.layers.items(), root.node);
        // The rules filed, and the questions of the scopes' roots and
        // limits numbered with theirs: the page's with the user agent's
        // and the user's while none is of a shadow tree.
        c.index.merged = for (c.index.occurrences.items()) |occurrence| {
            if (occurrence.origin == .author and occurrence.tree != 0) break false;
        } else true;
        for (c.index.occurrences.items(), 0..) |occurrence, o| {
            if (!occurrence.active) continue;
            const asked: ?u32 = if (occurrence.origin == .author) occurrence.tree else null;
            for (occurrence.sheet.scopes.items()) |scope| {
                if (scope.start) |list| try c.ask(list, asked);
                if (scope.end) |list| try c.ask(list, asked);
            }
            for (occurrence.sheet.rules.items(), 0..) |*rule, r| {
                if (!c.ruleActive(&occurrence, rule)) continue;
                try c.file(@intCast(o), @intCast(r), rule);
            }
        }
        // The selector lists added on their own, after the sheets'.
        for (c.added.items()) |standalone| try c.ask(&standalone.list, null);
        try c.register();
        try c.readFontRules();
        c.counter_rules.clear();
        c.index.built = true;
    }

    /// The root of the layers of an origin's sheets, of a tree's for the
    /// page's (row 19): made when it is new.
    fn layerRoot(c: *Cascade, origin: Origin, tree_of: u32) Error!u32 {
        if (origin != .author or tree_of == 0) return @intFromEnum(origin);
        for (c.index.tree_roots.items()) |root| if (root.tree == tree_of) return root.node;
        if (!c.index.layers.append(c.memory, .{ .parent = none, .name = "" })) return error.OutOfMemory;
        const node: u32 = @intCast(c.index.layers.len - 1);
        if (!c.index.tree_roots.append(c.memory, .{ .tree = tree_of, .node = node })) return error.OutOfMemory;
        return node;
    }

    /// The sheets' rules of fonts that hold read, in the order of the
    /// sheets (1.12); a shadow tree's are left out, as Blink leaves them
    /// out (row 19).
    fn readFontRules(c: *Cascade) Error!void {
        c.font_rules.clear();
        for (c.index.occurrences.items()) |*occurrence| {
            if (!occurrence.active or occurrence.tree != 0) continue;
            for (occurrence.sheet.kept.items()) |*rule| {
                switch (rule.kind) {
                    .font_face, .font_feature_values, .font_palette_values => {},
                    else => continue,
                }
                if (!c.conditionsHold(occurrence, rule.condition)) continue;
                try c.font_rules.add(occurrence.sheet, rule, c.memory);
            }
        }
    }

    /// What a change of the states `states` of the element `given`
    /// describes - its name, id, classes and attributes; its own states
    /// are not read - reaches of the rules that hold: `css.CSSSE_*`
    /// (1.14's `StateEffects`). The states that change are those `states`
    /// has otherwise than `css.ElementState`'s defaults: `defined` by
    /// false.
    pub fn stateEffects(c: *Cascade, given: *const css.Element, states: css.ElementState) Error!u32 {
        try c.buildStates();
        const bits = @as(u64, @bitCast(states)) ^ @as(u64, @bitCast(css.ElementState{}));
        var reach: u32 = 0;
        for (c.index.state_sites.items()) |site| {
            if (site.states & bits == 0 or reach & site.reach == site.reach) continue;
            const compound = &site.list.compounds[site.compound];
            if (site.holder) {
                if (!mayMatchSimples(site.list, holderOf(site.list.simplesOf(compound)), given, 0)) continue;
            } else if (!mayMatchCompound(site.list, compound, given)) continue;
            if (site.also) |a| {
                if (!mayMatchCompound(a.list, &a.list.compounds[a.compound], given)) continue;
            }
            reach |= site.reach;
        }
        return reach;
    }

    /// The compounds of the rules that hold which test a state, found
    /// once for the rules as they are filed.
    fn buildStates(c: *Cascade) Error!void {
        try c.build();
        if (c.index.states_built) return;
        c.index.state_sites.clear();
        for (c.index.entries.items()) |entry| {
            const occurrence = &c.index.occurrences.items()[entry.occurrence];
            const list = occurrence.sheet.rules.items()[entry.rule].selectors;
            try c.statesOf(list, &list.items()[entry.complex], null, false, null);
        }
        for (c.index.occurrences.items()) |occurrence| {
            if (!occurrence.active) continue;
            for (occurrence.sheet.scopes.items()) |scope| {
                for ([2]?*const selectors.SelectorList{ scope.start, scope.end }) |limit| {
                    const list = limit orelse continue;
                    for (list.items()) |*complex| try c.statesOf(list, complex, null, true, null);
                }
            }
        }
        c.index.states_built = true;
    }

    /// A complex selector's compounds that test a state filed, with what
    /// an element each matches reaches: itself where the compound is the
    /// subject - or, for a selector in a list a compound holds (`outer`),
    /// what that compound reaches -, what it holds where a descendant or
    /// child combinator follows, its later siblings where a sibling one
    /// does. Before `::part()` and `::slotted()` stands the host or the
    /// slot: what it holds in the flat tree, where the element they reach
    /// is; `::slotted()`'s compound is of that element. Where elements
    /// above or before it may be styled by it (`anywhere`) - in `:has()`,
    /// `:nth-last-child(... of S)`, `@scope`'s roots and limits and
    /// `::cue()` -, anything. The subject, where the list is of the
    /// element of a compound that holds it, must match that compound too
    /// (`also`).
    fn statesOf(c: *Cascade, list: *const selectors.SelectorList, complex: *const selectors.Complex, outer: ?u32, anywhere: bool, also: ?Also) Error!void {
        if (complex.invalid) return;
        const compounds = list.compoundsOf(complex);
        for (compounds, 0..) |*compound, i| {
            const at = complex.compounds.first + @as(u32, @intCast(i));
            // A subject that names nothing itself passes on what holds it.
            const same: ?Also = if (i + 1 == compounds.len and also != null and !constrains(list, compound)) also else .{ .list = list, .compound = at };
            const reach: u32 = if (anywhere) any_reach else if (i + 1 == compounds.len) outer orelse css.CSSSE_SELF else switch (compounds[i + 1].combinator) {
                .descendant, .child => css.CSSSE_DESCENDANTS,
                else => css.CSSSE_SIBLINGS,
            };
            const simples = list.simplesOf(compound);
            // What stands before `::part()` or `::slotted()` (row 19): the
            // host or the slot, whose flat tree holds what they reach.
            const held = holderOf(simples).len;
            const holder: u32 = if (anywhere) any_reach else css.CSSSE_DESCENDANTS;
            var states: [2]u64 = .{ 0, 0 };
            for (simples, 0..) |simple, j| {
                const before = held < simples.len and j < held;
                const here = if (before) holder else reach;
                switch (simple) {
                    .pseudo_class => |pc| {
                        if (stateBit(pc.class)) |bit| states[@intFromBool(before)] |= @as(u64, 1) << bit;
                        if (pc.list.count == 0) continue;
                        // `:nth-child(An+B of S)` counts the earlier
                        // siblings that match S: their states reach the
                        // later ones; `:nth-last-child()` the later: the
                        // earlier.
                        for (list.listOf(pc.list)) |*inner| switch (pc.class) {
                            .has, .nth_last_child => try c.statesOf(list, inner, null, true, null),
                            // The host or an element above it (row 19):
                            // what is in it, the host too.
                            .host_context => try c.statesOf(list, inner, here | css.CSSSE_SELF | css.CSSSE_DESCENDANTS, anywhere, null),
                            .nth_child => try c.statesOf(list, inner, here | css.CSSSE_SIBLINGS, anywhere, null),
                            else => try c.statesOf(list, inner, here, anywhere, if (before) null else same),
                        };
                    },
                    .pseudo_element => |pe| for (list.listOf(pe.list)) |*inner| switch (pe.element) {
                        // Of the element in the slot, which it styles.
                        .slotted => try c.statesOf(list, inner, reach, anywhere, null),
                        else => try c.statesOf(list, inner, null, true, null),
                    },
                    .nesting => if (list.parent) |parent| {
                        for (parent.items()) |*inner| try c.statesOf(parent, inner, here, anywhere, if (before) null else same);
                    },
                    else => {},
                }
            }
            for (states, [2]u32{ reach, holder }, 0..) |bits, to, k| {
                if (bits == 0) continue;
                const subject = i + 1 == compounds.len and k == 0;
                const site = StateSite{ .list = list, .compound = at, .states = bits, .reach = to, .also = if (subject) also else null, .holder = k == 1 };
                if (!c.index.state_sites.append(c.memory, site)) return error.OutOfMemory;
            }
        }
    }

    /// The `index`th face of the sheets' `@font-face` rules that hold,
    /// in their order; null past the last (1.12).
    pub fn fontFace(c: *Cascade, index: u32) Error!?*const css.FontFace {
        try c.build();
        if (index >= c.font_rules.faces.len) return null;
        return &c.font_rules.faces.items()[index];
    }

    /// The counter style `name` names (1.41): the strongest of the
    /// sheets' `@counter-style` rules of the name that holds and that its
    /// system can do with, else the predefined style; the anonymous
    /// style of a `symbols()` function; null for a name nothing defines.
    /// Kept until the sheets are put in order again.
    pub fn counterStyle(c: *Cascade, name: []const u8) Error!?*const css.CounterStyle {
        try c.build();
        if (!c.counter_rules.gathered) try c.gatherCounterRules();
        return c.counter_rules.style(name);
    }

    /// The sheets' `@counter-style` rules that hold, in their order, each
    /// with its origin's and its layer's strength, as `keyframesOf` ranks
    /// them; a shadow tree's are left out, as the fonts' are.
    fn gatherCounterRules(c: *Cascade) Error!void {
        for (c.index.occurrences.items()) |*occurrence| {
            if (!occurrence.active or occurrence.tree != 0) continue;
            for (occurrence.sheet.kept.items()) |*rule| {
                if (rule.kind != .counter_style) continue;
                if (!c.conditionsHold(occurrence, rule.condition)) continue;
                const layer_node = if (rule.layer == none) occurrence.base_layer else c.index.layer_map.items()[occurrence.layer_map + rule.layer];
                const rank = (@as(u32, @intFromEnum(occurrence.origin)) << 16) | c.index.layers.items()[layer_node].rank;
                try c.counter_rules.add(&occurrence.sheet.declared.values, rule.prelude, rule.block, rank);
            }
        }
        c.counter_rules.gathered = true;
    }

    /// A sheet placed: its imports first, then its own rules. `tree_of`
    /// is the tree whose page sheet it is (row 19).
    fn placeSheet(c: *Cascade, sheet: *const Sheet, origin: Origin, base_layer: u32, active: bool, depth: u32, tree_of: u32) Error!void {
        const m = c.memory;
        if (depth > sheet_module.max_import_depth) return;
        var holds = active;
        if (sheet.queries) |q| holds = holds and try c.mediaHolds(q);
        const index: u32 = @intCast(c.index.occurrences.len);
        const occurrence = Occurrence{
            .sheet = sheet,
            .origin = origin,
            .tree = tree_of,
            .layer_map = @intCast(c.index.layer_map.len),
            .base_layer = base_layer,
            .active = holds,
            .conditions = @intCast(c.index.condition_answers.len),
            .first_rule = 0,
        };
        // Its layers' nodes, named in its order, its imports' layers
        // where they stand among them.
        if (!c.index.layer_map.reserve(m, sheet.layers.len)) return error.OutOfMemory;
        for (0..sheet.layers.len) |_| if (!c.index.layer_map.append(m, none)) return error.OutOfMemory;
        // Its conditions answered.
        for (sheet.conditions.items()) |condition| {
            const answer = switch (condition.kind) {
                .media => try c.mediaHolds(condition.queries.?),
                // Asked of each element a rule under it matches.
                .container => true,
                // Asked of each element a rule under it matches: those
                // styled for their starting style (1.17).
                .starting_style => true,
            };
            if (!c.index.condition_answers.append(m, answer)) return error.OutOfMemory;
        }
        // The imported sheets before its own rules, their layers where
        // the imports stand among the sheet's own.
        var next_layer: u32 = 0;
        for (sheet.imports.items()) |import| {
            while (next_layer < import.layers_before) : (next_layer += 1) _ = try c.layerNode(occurrence, next_layer);
            const imported = import.sheet orelse continue;
            const layer = if (import.layer == none) base_layer else try c.layerNode(occurrence, import.layer);
            const import_holds = holds and (if (import.queries) |q| try c.mediaHolds(q) else true);
            try c.placeSheet(imported, origin, layer, import_holds, depth + 1, tree_of);
        }
        while (next_layer < sheet.layers.len) : (next_layer += 1) _ = try c.layerNode(occurrence, next_layer);
        var o = occurrence;
        o.first_rule = c.index.rule_count;
        c.index.rule_count += @intCast(sheet.rules.len);
        _ = index;
        if (!c.index.occurrences.append(m, o)) return error.OutOfMemory;
    }

    /// The cascade's node for a layer of an occurrence's sheet, made with
    /// its parents when it is new.
    fn layerNode(c: *Cascade, occurrence: Occurrence, layer: u32) Error!u32 {
        const map = c.index.layer_map.items()[occurrence.layer_map..][0..occurrence.sheet.layers.len];
        if (map[layer] != none) return map[layer];
        const l = occurrence.sheet.layers.items()[layer];
        const parent = if (l.parent == none) occurrence.base_layer else try c.layerNode(occurrence, l.parent);
        const node = try c.childLayer(parent, l.name);
        c.index.layer_map.items()[occurrence.layer_map + layer] = node;
        return node;
    }

    /// A layer of a name in a parent; an anonymous one is always new.
    fn childLayer(c: *Cascade, parent: u32, layer_name: []const u8) Error!u32 {
        const layers = c.index.layers.items();
        if (layer_name.len > 0) {
            var child = layers[parent].first_child;
            while (child != none) : (child = layers[child].next) {
                if (std.mem.eql(u8, layers[child].name, layer_name)) return child;
            }
        }
        if (!c.index.layers.append(c.memory, .{ .parent = parent, .name = layer_name })) return error.OutOfMemory;
        const node: u32 = @intCast(c.index.layers.len - 1);
        const all = c.index.layers.items();
        if (all[parent].last_child == none) all[parent].first_child = node else all[all[parent].last_child].next = node;
        all[parent].last_child = node;
        return node;
    }

    fn ruleActive(c: *const Cascade, occurrence: *const Occurrence, rule: *const sheet_module.Rule) bool {
        return c.conditionsHold(occurrence, rule.condition);
    }

    /// Whether the condition `first` of an occurrence's sheet holds, and
    /// every one it is in.
    fn conditionsHold(c: *const Cascade, occurrence: *const Occurrence, first: u32) bool {
        var at = first;
        const conditions = occurrence.sheet.conditions.items();
        while (at != none) : (at = conditions[at].parent) {
            if (!c.index.condition_answers.items()[occurrence.conditions + at]) return false;
        }
        return true;
    }

    /// Whether the condition `first` of an occurrence's sheet is, or is
    /// in, an `@container` rule.
    fn underContainer(c: *const Cascade, occurrence: *const Occurrence, first: u32) bool {
        return c.under(occurrence, first, .container);
    }

    /// Whether the condition `first` of an occurrence's sheet is, or is
    /// in, a condition of that kind.
    fn under(c: *const Cascade, occurrence: *const Occurrence, first: u32, kind: @FieldType(sheet_module.Condition, "kind")) bool {
        _ = c;
        var at = first;
        const conditions = occurrence.sheet.conditions.items();
        while (at != none) : (at = conditions[at].parent) {
            if (conditions[at].kind == kind) return true;
        }
        return false;
    }

    /// Whether a media query list, as `<source media>` or `matchMedia()`
    /// writes one, holds for the cascade's screen; an empty one does.
    pub fn matchMedia(c: *const Cascade, text: []const u8) Error!bool {
        var list = try media.parseText(c.memory, text);
        defer list.deinit(c.memory);
        return c.mediaHolds(&list);
    }

    /// The width a `sizes` attribute gives a picture on the cascade's
    /// screen, in CSS pixels (`media.sourceSize`); null for none.
    pub fn sourceSize(c: *const Cascade, text: []const u8) Error!?f64 {
        const env = c.mediaEnvironment();
        return media.sourceSize(c.memory, text, &env);
    }

    fn mediaHolds(c: *const Cascade, queries: *const media.MediaList) Error!bool {
        const env = c.mediaEnvironment();
        return media.evaluate(queries, &env, c.memory);
    }

    /// The screen as media queries ask about it.
    pub fn mediaEnvironment(c: *const Cascade) media.Environment {
        return .{
            .medium = if (c.settings.print) .print else .screen,
            .width = c.settings.width,
            .height = c.settings.height,
            .device_width = c.settings.width,
            .device_height = c.settings.height,
            .resolution = c.settings.dpi / 96,
            .color_scheme = if (c.settings.dark) .dark else .light,
            .reduced_motion = if (c.settings.reduced_motion) .reduce else .no_preference,
            .contrast = if (c.settings.more_contrast) .more else .no_preference,
            .font_size = c.settings.font_size,
        };
    }

    /// A rule's complex selectors filed under what each one's subject
    /// must have: its id, else a class, else its name, else to be the
    /// root, else an attribute, else what each selector of an `:is()` or
    /// `:where()` of it has, else nothing. In quirks mode ids and classes
    /// are matched in any case, so a rule is filed under one of the
    /// others then.
    fn file(c: *Cascade, occurrence: u32, rule_index: u32, rule: *const sheet_module.Rule) Error!void {
        const m = c.memory;
        const list = rule.selectors;
        const o = c.index.occurrences.items()[occurrence];
        try c.ask(list, if (o.origin == .author) o.tree else null);
        if (selectors.asksAboutHost(list)) c.index.host_args = true;
        const under_container = c.underContainer(&o, rule.condition);
        const under_starting = c.under(&o, rule.condition, .starting_style);
        for (list.items(), 0..) |*complex, i| {
            if (complex.invalid) continue;
            const subject = selectors.subjectOf(list, complex);
            const entry = Entry{
                .occurrence = occurrence,
                .rule = rule_index,
                .complex = @intCast(i),
                .specificity = complex.specificity,
                .pseudo = pseudoCode(subject.pseudo),
                .container = under_container,
                .starting = under_starting,
                .reach = subject.reach,
                .ancestors = complex.ancestors,
                .states = requiredStates(list, complex),
            };
            if (!c.index.entries.append(m, entry)) return error.OutOfMemory;
            const number: u32 = @intCast(c.index.entries.len - 1);
            // Filed where its tree's are: its origin's for the user
            // agent's and the user's, its tree's for the page's (row 19).
            const filed = try c.index.filedFor(m, o.origin, o.tree);
            switch (subject.reach) {
                // Matched against the elements assigned to the tree's
                // slots, and the parts of its hosts' trees, alone.
                .slotted => {
                    if (!filed.slotted.append(m, number)) return error.OutOfMemory;
                    continue;
                },
                .part => {
                    if (!filed.parts.append(m, number)) return error.OutOfMemory;
                    continue;
                },
                .element => {},
            }
            if (selectors.mayMatchHost(list, complex) and !filed.hosts.append(m, number)) return error.OutOfMemory;
            const found = selectors.keys(list, complex);
            if (c.fileable(found)) {
                try c.fileUnder(filed, found, number);
                continue;
            }
            // Else under what each selector of an `:is()` of its subject
            // has, where each has something: it is one of them.
            var room: [8]selectors.Keys = undefined;
            if (selectors.branchKeys(list, complex, &room)) |branches| {
                const all = for (branches) |k| {
                    if (!c.fileable(k)) break false;
                } else true;
                if (all) {
                    for (branches, 0..) |k, b| {
                        const again = for (branches[0..b]) |earlier| {
                            if (sameKeys(earlier, k)) break true;
                        } else false;
                        if (!again) try c.fileUnder(filed, k, number);
                    }
                    continue;
                }
            }
            if (!filed.universal.append(m, number)) return error.OutOfMemory;
        }
    }

    /// Whether a rule can be filed under what its subject has.
    fn fileable(c: *const Cascade, found: selectors.Keys) bool {
        if (!c.settings.quirks and (found.id != null or found.class != null)) return true;
        return found.tag != null or found.root or found.attribute != null;
    }

    /// The entry `number` filed under what its subject has (`fileable`).
    fn fileUnder(c: *Cascade, filed: *Filed, found: selectors.Keys, number: u32) Error!void {
        const m = c.memory;
        if (!c.settings.quirks) {
            if (found.id) |id| return filed.ids.add(m, id, number);
            if (found.class) |class| return filed.classes.add(m, class, number);
        }
        if (found.tag) |tag| return filed.tags.add(m, try c.lowerKey(&c.index.tag_keys, tag), number);
        if (found.root) {
            if (!filed.roots.append(m, number)) return error.OutOfMemory;
            return;
        }
        if (found.attribute) |name| return filed.attributes.add(m, try c.lowerKey(&c.index.attribute_keys, name), number);
    }

    /// A list's look-ahead questions numbered, if it asks any; asked of
    /// the elements of the tree `tree_of`, null for every tree's (row
    /// 19).
    fn ask(c: *Cascade, list: *const selectors.SelectorList, tree_of: ?u32) Error!void {
        if (!selectors.usesLookAhead(list)) return;
        c.index.uses_look_ahead = true;
        try c.index.registry.add(c.memory, list, tree_of);
    }

    /// A name a rule is filed under, in lower case, kept by the index in
    /// `keys`.
    fn lowerKey(c: *Cascade, keys: *List([]u8), name: []const u8) Error![]const u8 {
        const m = c.memory;
        const key = m.alloc(u8, name.len) orelse return error.OutOfMemory;
        for (name, key) |from, *to| to.* = std.ascii.toLower(from);
        if (!keys.append(m, key)) {
            m.free(u8, key);
            return error.OutOfMemory;
        }
        return key;
    }

    /// The registrations of every sheet; of a name, the last one's. A
    /// shadow tree's are left out, as Blink leaves them out (row 19).
    fn register(c: *Cascade) Error!void {
        const m = c.memory;
        c.initials.clear();
        c.empty_group = null;
        c.custom_groups.clear(c.tables);
        c.custom_maps.clear(c.tables);
        for (c.index.occurrences.items()) |occurrence| {
            if (occurrence.tree != 0) continue;
            for (occurrence.sheet.registrations.items()) |*r| {
                const number = try c.names.intern(r.name);
                while (c.index.registered.len <= number) if (!c.index.registered.append(m, null)) return error.OutOfMemory;
                var initial: ?custom.Value = null;
                if (r.initial) |text| initial = try custom.valueOf(m, custom.trim(text));
                c.index.registered.items()[number] = .{ .registration = r, .initial = initial };
            }
        }
        for (c.index.registered.items(), 0..) |r, number| {
            const known = r orelse continue;
            if (!known.registration.inherits and !c.index.not_inherited.append(m, @intCast(number))) return error.OutOfMemory;
        }
    }

    fn registeredOf(c: *const Cascade, number: u32) ?Registered {
        if (number >= c.index.registered.len) return null;
        return c.index.registered.items()[number];
    }

    /// The `@keyframes` rule of a name (CSS Animations 1 §3): of those
    /// whose conditions hold, the one in the strongest layer, the last of
    /// them (CSS Cascade 5 §6.4.3); names are compared as written. Of the
    /// page's sheets, those of the tree `tree_of` alone, as Blink looks
    /// them up (row 19); null for any tree's.
    fn keyframesOf(c: *const Cascade, name: []const u8, tree_of: ?u32) ?Keyframes {
        var best: ?Keyframes = null;
        var best_rank: u32 = 0;
        for (c.index.occurrences.items()) |*occurrence| {
            if (!occurrence.active) continue;
            if (tree_of) |n| if (occurrence.origin == .author and occurrence.tree != n) continue;
            for (occurrence.sheet.keyframes.items()) |*rule| {
                if (!std.mem.eql(u8, rule.name, name)) continue;
                if (!c.conditionsHold(occurrence, rule.condition)) continue;
                const layer_node = if (rule.layer == none) occurrence.base_layer else c.index.layer_map.items()[occurrence.layer_map + rule.layer];
                const rank = (@as(u32, @intFromEnum(occurrence.origin)) << 16) | c.index.layers.items()[layer_node].rank;
                if (best == null or rank >= best_rank) {
                    best = .{ .sheet = occurrence.sheet, .rule = rule };
                    best_rank = rank;
                }
            }
        }
        return best;
    }

    /// The `@position-try` rule of a name (1.42), as `keyframesOf` finds
    /// a `@keyframes` rule.
    fn positionTryOf(c: *const Cascade, name: []const u8, tree_of: ?u32) ?PositionTryFound {
        var best: ?PositionTryFound = null;
        var best_rank: u32 = 0;
        for (c.index.occurrences.items()) |*occurrence| {
            if (!occurrence.active) continue;
            if (tree_of) |n| if (occurrence.origin == .author and occurrence.tree != n) continue;
            for (occurrence.sheet.position_tries.items()) |*rule| {
                if (!std.mem.eql(u8, rule.name, name)) continue;
                if (!c.conditionsHold(occurrence, rule.condition)) continue;
                const layer_node = if (rule.layer == none) occurrence.base_layer else c.index.layer_map.items()[occurrence.layer_map + rule.layer];
                const rank = (@as(u32, @intFromEnum(occurrence.origin)) << 16) | c.index.layers.items()[layer_node].rank;
                if (best == null or rank >= best_rank) {
                    best = .{ .sheet = occurrence.sheet, .rule = rule };
                    best_rank = rank;
                }
            }
        }
        return best;
    }

    /// The element's transitions kept up as its style changes from
    /// `before` to `after` (`StartTransitions`): the properties `after`'s
    /// animations give start none.
    pub fn startTransitions(c: *Cascade, given: *css.Element, before: *const css.Style, after: *const css.Style) Error!bool {
        try c.build();
        var animated = Allowed.initEmpty();
        const a = after.animations;
        for (0..a.name_count) |k| {
            const name = a.names.?[k] orelse continue;
            const found = c.keyframesOf(std.mem.span(name), null) orelse continue;
            for (found.sheet.keyframe_list.items()[found.rule.first..][0..found.rule.count]) |f| {
                for (found.sheet.declared.declarationsOf(f.block)) |d| animated.set(physicalOf(d.property, after.text.writing_mode, after.text.direction));
            }
        }
        // The sets counted: what keeps the colours made from
        // `currentcolor` past a reset (`transition_sets`).
        const had = given.transitions != null;
        defer {
            const has = given.transitions != null;
            if (has and !had) c.transition_sets += 1;
            if (had and !has) c.transition_sets -|= 1;
        }
        return transitions.start(c.memory, given, before, after, &animated, &physicalOf);
    }

    pub fn freeTransitions(c: *Cascade, given: ?*css.Transitions) void {
        if (given != null) c.transition_sets -|= 1;
        transitions.free(c.memory, given);
    }

    /// The custom properties' names put in the order of their text:
    /// those named since it was last done sorted, and merged with the
    /// others.
    fn rankNames(c: *Cascade) Error!void {
        const m = c.memory;
        const count = c.names.list.len;
        const ranked = c.name_order.len;
        if (ranked == count) return;
        if (!c.name_order.reserve(m, count - ranked) or !c.name_ranks.reserve(m, count - ranked)) return error.OutOfMemory;
        for (ranked..count) |n| _ = c.name_order.append(m, @intCast(n));
        c.name_ranks.len = count;
        const order = c.name_order.items();
        const Less = struct {
            fn less(names: *const custom.Names, a: u32, b: u32) bool {
                return std.mem.lessThan(u8, names.nameOf(a), names.nameOf(b));
            }
        };
        const names: *const custom.Names = &c.names;
        m.sort(u32, order[ranked..], names, Less.less);
        if (ranked > 0) {
            // No two names are alike.
            const merged = m.alloc(u32, count) orelse return error.OutOfMemory;
            defer m.free(u32, merged);
            var i: usize = 0;
            var j: usize = ranked;
            for (merged) |*slot| {
                if (j == count or (i < ranked and Less.less(names, order[i], order[j]))) {
                    slot.* = order[i];
                    i += 1;
                } else {
                    slot.* = order[j];
                    j += 1;
                }
            }
            @memcpy(order, merged);
        }
        for (order, 0..) |n, rank| c.name_ranks.items()[n] = @intCast(rank);
    }

    /// The groups and styles made so far: how many of each, to measure
    /// the sharing.
    pub fn counts(c: *const Cascade) struct { styles: usize, groups: usize } {
        var groups: usize = 0;
        inline for (@typeInfo(Groups).@"struct".fields) |f| {
            if (!std.mem.eql(u8, f.name, "style")) groups += @field(c.groups, f.name).count();
        }
        return .{ .styles = c.groups.style.count(), .groups = groups };
    }
};

/// A walk through a tree (1.30): what a cascade keeps while elements are
/// entered and left - the open elements, the siblings before each, the
/// Bloom filter, the shadow trees, the rules matched - and its scratch,
/// in memory of its own. A cascade's own walk is its caller's; it styles
/// ahead on walks of its own, one a worker (`StyleAheadTagList`), each
/// reading the index and the sheets and keeping its styles in the tables
/// all of them share.
pub const Walk = struct {
    cascade: *Cascade,
    /// What its lists and scratch are in: one task's.
    memory: Memory,
    /// What the styles it makes are kept in until the cascade is reset:
    /// the cascade's for its own walk.
    arena: *intern.Arena,
    stack: Stack,
    levels: List(Level) = .{},
    depth: usize = 0,
    /// Elements entered that could not even be opened, for `leave` to
    /// pass over.
    lost: usize = 0,
    roots: List(*const element.Element) = .{},
    open: List(*const element.Element) = .{},
    bloom: selectors.Bloom = .{},
    /// The shadow trees entered and not yet left, the innermost last:
    /// `shadow_depth` of them (those after are kept for their memory).
    shadows: List(Shadow) = .{},
    shadow_depth: usize = 0,
    /// Shadow trees entered outside any that could not be opened.
    lost_shadows: usize = 0,
    /// Where the elements assigned to a slot are kept (row 19): they
    /// stay their host's children after their slot is left, until the
    /// outermost shadow tree is.
    side: Stack,
    /// The trees the selectors read while an element is matched: its
    /// own and its host's, and two more for the slots and hosts
    /// `::slotted()` and `::part()` go through (row 19).
    rooms: [4]TreeRoom = .{ .{}, .{}, .{}, .{} },
    /// As many empty lists as elements are open: the siblings
    /// `:host-context()` sees each with.
    no_siblings: List([]const *const element.Element) = .{},
    /// The part names `::part()` is asked of, as one host after another
    /// passes them on (`exportparts`).
    part_names: List([]const u8) = .{},
    part_mapped: List([]const u8) = .{},
    /// The level (`depth` when it was entered) of the open element that
    /// is `:scope` to `matchStandalone` (`ScopeElement`); 0 for none,
    /// where `:scope` is the root.
    scope_level: usize = 0,
    /// The document's root's style, which `rem` is of (CSS Values 4):
    /// the top element styled last outside a shadow tree; kept for a
    /// shadow tree walked later on its own.
    root_style: ?*const css.Style = null,
    // What the last element matched, for its pseudo-elements.
    matched: List(Matched) = .{},
    pseudo_matched: List(Matched) = .{},
    /// What `styleCue` matches a cue's node by, kept apart from the
    /// element's own pseudo-elements' (1.31).
    cue_matched: List(Matched) = .{},
    /// The sheets of a track attached to the cues of an open element
    /// (`attachCueSheets`, 1.33).
    cue_sheets: CueSheets = .{},
    /// The node of a cue `styleCue` is styling; null for a cue's root.
    cue_node: ?selectors.Target = null,
    /// The parts gathered last hold the declarations of a sheet attached
    /// to the cues: a style made of them is not shared, as their keys
    /// tell their places among those sheets alone.
    cue_parts: bool = false,
    /// An option of `position-try-fallbacks` the element entered last is
    /// styled with (`stylePositionTry`, 1.42): its `@position-try` rule's
    /// declarations a part of their own, its tactics' flip, its area.
    position_try: ?PositionTry = null,
    /// The element entered last as it was given, for `styleOver` to read
    /// its `style` and hints again; null once an element is left.
    last_given: ?*const css.Element = null,
    /// The style being made asked a size container's size by a rule's
    /// `@container` condition (row 13).
    asked_container: bool = false,
    /// The longhands a pseudo-element being styled takes, where it takes
    /// only some (`allowedOf`).
    allowed: ?*const Allowed = null,
    // Scratch.
    parts: List(Part) = .{},
    stamps: List(u32) = .{},
    stamp: u32 = 0,
    /// The stamp of `custom_decisions`: theirs, as they are decided once
    /// for an element, before its longhands are decided again by its
    /// writing mode.
    custom_stamp: u32 = 0,
    /// What `isRoot` has found out in one `scopeProximity` (`Roots`).
    scope_roots: List(u8) = .{},
    decisions: []Decision = &.{},
    custom_decisions: List(Decision) = .{},
    /// The longhands the last `decide` found a declaration for.
    decided: Allowed = .initEmpty(),
    /// The custom properties the last `decide` that decided them found
    /// one for, by number.
    custom_decided: List(u32) = .{},
    text: List(u8) = .{},
    /// A custom group's properties by their names' places, while it is
    /// made: an index plus one, 0 where none is.
    group_slots: List(u32) = .{},
    /// A custom group's properties while it is made, as they come and
    /// in their order: kept from one group to the next, as a page's
    /// groups are often each of some thousand.
    group_ranked: List(Ranked) = .{},
    group_sorted: List(css.CustomProperty) = .{},
    /// A map of custom properties while it is made, before it is copied
    /// into the arena (`customProperties`); kept from one to the next.
    map_entries: List(CustomEntry) = .{},
    /// What the custom properties being worked out are read into and
    /// substituted into, one for each of the first depths of
    /// `CustomWork`'s stack.
    custom_rooms: [kept_rooms]custom.Room = @splat(.{}),
    /// Values with var() in them as they were last read, by their text
    /// and the custom properties put in (`substitutedOf`); made when
    /// first needed, forgotten when the cascade is reset or its sheets
    /// put in order again.
    substitutions: []?*Substituted = &.{},
    /// The declarations of the element's custom properties as
    /// `customProperties` finds its map by (`ownKey`).
    own_key: List(OwnCustom) = .{},
    /// The groups it was given back last (1.30).
    lasts: GroupLasts = .{},
    /// Styles unzoomed (`unzoomedOf`, 1.33), each by the style and the
    /// zoom it was made of; forgotten as its arena is emptied.
    unzoomed: [16]Unzoomed = @splat(.{}),
    /// The font hook its styles ask; null for the settings' (1.30: a
    /// helper's asks the caller's task, `FontDesk`).
    font_hook: ?*const css.FontHook = null,
    /// The level `matched` and `pseudo_matched` are of: the element
    /// entered last's, or `unmatched` where it was answered from what was
    /// styled ahead and is matched only once a call asks for its rules
    /// (1.30).
    matched_at: usize = 0,
    /// The gathered element entered last as it stands in the walk: its
    /// place, flags and sizes as it was gathered, its declarations,
    /// transitions and times as the caller hands them (1.30).
    merged: css.Element = .{ .name = "" },
    /// A custom property's name not numbered before was asked while
    /// several walks style (1.30): what the walk styled since is not
    /// answered from (`numberOf`).
    missed: bool = false,
    /// The elements this walk styled ahead in the last `styleAhead`.
    styled_ahead: u32 = 0,

    /// Made where it is kept: a walk is too large to be made on the
    /// caller's stack and copied.
    fn init(w: *Walk, c: *Cascade, m: Memory, arena: *intern.Arena) Error!void {
        w.* = .{ .cascade = c, .memory = m, .arena = arena, .stack = .{ .backing = m }, .side = .{ .backing = m } };
        w.decisions = m.alloc(Decision, properties.table.len) orelse return error.OutOfMemory;
        @memset(w.decisions, .{});
    }

    fn deinit(w: *Walk) void {
        const m = w.memory;
        w.resetWalk();
        for (w.levels.items()) |*l| {
            l.children.deinit(m);
            l.firsts.deinit(m);
        }
        w.levels.deinit(m);
        for (w.shadows.items()) |*s| s.roots.deinit(m);
        w.shadows.deinit(m);
        for (&w.rooms) |*r| r.deinit(m);
        w.no_siblings.deinit(m);
        w.part_names.deinit(m);
        w.part_mapped.deinit(m);
        w.side.deinit();
        w.roots.deinit(m);
        w.open.deinit(m);
        w.matched.deinit(m);
        w.pseudo_matched.deinit(m);
        w.cue_matched.deinit(m);
        w.cue_sheets.deinit(m);
        w.parts.deinit(m);
        w.stamps.deinit(m);
        w.scope_roots.deinit(m);
        w.custom_decisions.deinit(m);
        w.custom_decided.deinit(m);
        w.text.deinit(m);
        w.group_slots.deinit(m);
        w.group_ranked.deinit(m);
        w.group_sorted.deinit(m);
        w.map_entries.deinit(m);
        w.own_key.deinit(m);
        for (&w.custom_rooms) |*room| room.deinit(m);
        w.forgetSubstitutions();
        m.free(?*Substituted, w.substitutions);
        w.substitutions = &.{};
        w.stack.deinit();
        m.free(Decision, w.decisions);
        w.decisions = &.{};
    }

    /// Any walk still open closed; one that marked, its roots' level
    /// closed too.
    fn endWalk(w: *Walk) void {
        while (w.depth > 0) w.leave();
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead) {
            // The walk that marked is over: the roots' level is closed,
            // for `:nth-last-child(... of S)` among them.
            const roots = [_][]const *const element.Element{w.roots.items()};
            const t = element.Tree{ .open = &.{}, .before = &roots, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language };
            w.cascade.index.registry.close(&t, 0);
        }
        w.resetWalk();
    }

    /// The lists only an element's styling holds things in given back -
    /// a helper's, once the call that styled ahead is over: sized by the
    /// sheets, a rule or a custom property each, they would be held for
    /// every core (1.30). Grown again as the walk styles.
    fn shed(w: *Walk) void {
        const m = w.memory;
        w.stamps.deinit(m);
        w.custom_decisions.deinit(m);
        w.custom_decided.deinit(m);
        w.group_slots.deinit(m);
        w.group_ranked.deinit(m);
        w.group_sorted.deinit(m);
        w.map_entries.deinit(m);
        w.own_key.deinit(m);
    }

    fn resetWalk(w: *Walk) void {
        while (w.depth > 0) w.leave();
        while (w.shadow_depth > 0) w.closeShadow();
        w.lost = 0;
        w.lost_shadows = 0;
        w.scope_level = 0;
        w.roots.clear();
        w.stack.release(.{ .chunk = 0, .used = 0 });
        w.side.release(.{ .chunk = 0, .used = 0 });
        w.bloom.clear();
    }

    /// Whether the `@container` conditions a matched rule is under hold
    /// for the element styled, or for its pseudo-element where `pseudo`
    /// is not 0 (row 13): each condition one of whose list holds.
    fn containersHold(w: *Walk, found: Matched, pseudo: u8) Error!bool {
        const occurrence = &w.cascade.index.occurrences.items()[found.occurrence];
        const rule = &occurrence.sheet.rules.items()[found.rule];
        return w.containersOf(occurrence.sheet, rule.condition, pseudo);
    }

    /// `containersHold` of the conditions from `first` out of a sheet.
    fn containersOf(w: *Walk, sheet: *const Sheet, first: u32, pseudo: u8) Error!bool {
        const conditions = sheet.conditions.items();
        var at = first;
        while (at != none) : (at = conditions[at].parent) {
            const condition = conditions[at];
            if (condition.kind != .container) continue;
            const list = condition.queries orelse return false;
            var holds = false;
            for (0..list.queries.len) |i| {
                if (try w.containerHolds(list, i, pseudo) == .yes) {
                    holds = true;
                    break;
                }
            }
            if (!holds) return false;
        }
        return true;
    }

    /// Condition `index` of an `@container` list against its container
    /// (CSS Conditional 5): the nearest element above the element - from
    /// the element itself on for a pseudo-element - with the name the
    /// condition gives, and a size container on each axis its query asks
    /// the size of. Unknown without one, and while that one is not laid
    /// out; a style asks it then, and is to be styled again
    /// (`css.Containment.queried`).
    fn containerHolds(w: *Walk, list: *const media.MediaList, index: usize, pseudo: u8) Error!media.Truth {
        const name = media.containerName(list, index);
        const asks = media.containerAsks(list, index);
        var at: usize = w.depth - @as(usize, if (pseudo == 0) 1 else 0);
        while (at > 0) {
            at -= 1;
            const level = &w.levels.items()[at];
            const style = level.style orelse continue;
            const box = style.containment;
            if (name.len > 0 and !containerNamed(box, name)) continue;
            const vertical = style.text.writing_mode != .horizontal_tb;
            if (asks.any()) {
                if (!eligibleContainer(box.container_type, vertical, asks)) continue;
                w.asked_container = true;
                if (!level.container_laid) return .unknown;
            }
            // In CSS pixels, its zoom taken off (1.33): Chrome asks a
            // container of `zoom: 2` and 100 pixels for 100.
            const env = media.Environment{
                .width = level.container_size[0] / level.zoom,
                .height = level.container_size[1] / level.zoom,
                .vertical = vertical,
                .font_size = style.font.size / level.zoom,
            };
            var probe = StyleProbe{ .walk = w, .level = level };
            return media.evaluateContainer(list, index, &env, probe.hook(), w.memory);
        }
        return .unknown;
    }

    /// The `cq` units' containers of the element styled, or of its
    /// pseudo-element where `pseudo` is not 0: the nearest size container
    /// above it on each axis (CSS Containment 3).
    fn queryContainers(w: *const Walk, pseudo: u8, context: *computed.Context) void {
        var at: usize = w.depth - @as(usize, if (pseudo == 0) 1 else 0);
        while (at > 0 and !(context.query_found[0] and context.query_found[1])) {
            at -= 1;
            const level = &w.levels.items()[at];
            const style = level.style orelse continue;
            const kind = style.containment.container_type;
            if (kind == .normal) continue;
            const vertical = style.text.writing_mode != .horizontal_tb;
            for (0..2) |axis| {
                if (context.query_found[axis]) continue;
                // An inline-size container's inline axis alone.
                if (kind == .inline_size and (axis == 0) == vertical) continue;
                context.query_found[axis] = true;
                if (level.container_laid) context.query[axis] = level.container_size[axis] / level.zoom;
            }
        }
    }
    // --- the walk -----------------------------------------------------------------------

    /// The tree the open element at `level` is in as the selectors read
    /// it, made in `room` (row 19): the elements from the tree's top down
    /// to it - one assigned to a slot has the slot's host for its parent
    /// -, the tree's host first, featureless, where it is a shadow tree's
    /// that has one (`Shadow.host_level`), and the siblings before each.
    /// A shadow tree's selectors see nothing above it (CSS Scoping 1).
    /// With `children`, the siblings of the element's next child too.
    /// The host's own tree is made in `host_room`, where it is given and
    /// a list asks `:host()` with a compound or `:host-context()`.
    fn treeOf(w: *Walk, room: *TreeRoom, level: usize, children: bool, host_room: ?*TreeRoom) Error!*const element.Tree {
        const m = w.memory;
        room.open.clear();
        room.before.clear();
        room.levels.clear();
        const levels = w.levels.items();
        // The way up from the element to its tree's top.
        var at: u32 = @intCast(level);
        while (true) {
            if (!room.levels.append(m, at)) return error.OutOfMemory;
            const up = levels[at].tree_parent;
            if (up == none) break;
            at = up;
        }
        const top = at;
        const host = levels[top].host;
        if (host != none and !room.levels.append(m, host)) return error.OutOfMemory;
        const path = room.levels.items();
        std.mem.reverse(u32, path);
        if (!room.open.reserve(m, path.len) or !room.before.reserve(m, path.len + 1)) return error.OutOfMemory;
        for (path, 0..) |l, d| {
            _ = room.open.append(m, levels[l].element);
            const siblings: []const *const element.Element = if (d == 0 and host != none)
                &.{}
            else if (l == top)
                w.topSiblings(top)
            else
                w.siblingsBefore(l);
            _ = room.before.append(m, siblings);
        }
        if (children) _ = room.before.append(m, levels[level].children.items());
        room.tree = .{
            .open = room.open.items(),
            .before = room.before.items(),
            .quirks = w.cascade.settings.quirks,
            .document_lang = w.cascade.settings.language,
            .featureless_host = host != none,
        };
        if (host != none) {
            while (w.no_siblings.len < w.depth) if (!w.no_siblings.append(m, &.{})) return error.OutOfMemory;
            room.host = .{ .flat = w.open.items()[0 .. host + 1], .none_before = w.no_siblings.items()[0 .. host + 1] };
            if (host_room) |own| if (w.cascade.index.host_args) {
                room.host.tree = try w.treeOf(own, host, false, null);
            };
            room.tree.host = &room.host;
        }
        return &room.tree;
    }

    /// The siblings before the top element of a tree at level `top` left
    /// so far: a shadow tree's top elements, the document's roots.
    fn topSiblings(w: *Walk, top: u32) []const *const element.Element {
        var i = w.shadow_depth;
        while (i > 0) {
            i -= 1;
            const s = &w.shadows.items()[i];
            if (s.base == top) return s.roots.items();
            if (s.base < top) break;
        }
        if (top == 0) return w.roots.items();
        return &.{};
    }

    /// The siblings before the open element at level `l` in its tree:
    /// its parent's children left so far; for one assigned to a slot,
    /// those of the host's children assigned to slots that stand before
    /// it among them (row 19).
    fn siblingsBefore(w: *Walk, l: u32) []const *const element.Element {
        const levels = w.levels.items();
        const all = levels[levels[l].tree_parent].children.items();
        if (!levels[l].slotted) return all;
        const index = levels[l].element.index;
        var k: usize = 0;
        while (k < all.len and all[k].index < index) k += 1;
        return all[0..k];
    }

    /// The shadow tree the open element at `index` is in: the innermost
    /// one that begins at or above it. Null for the document.
    fn shadowAt(w: *Walk, index: usize) ?*Shadow {
        var i = w.shadow_depth;
        while (i > 0) {
            i -= 1;
            const s = &w.shadows.items()[i];
            if (s.base <= index) return s;
        }
        return null;
    }

    /// What the matching of the element entered last is asked with.
    fn matchContext(w: *const Walk, scope: ?u32, pseudo: u8, pass: Pass) selectors.MatchContext {
        return .{
            .scope = scope,
            .pseudo = if (pseudoOf(pseudo)) |p| .{ .element = p } else null,
            .registry = if (w.cascade.index.uses_look_ahead) &w.cascade.index.registry else null,
            .slotted = pass.slotted,
            .part = pass.part,
            .cue = pass.cue,
        };
    }

    /// Where the open element at level `d` stands among the trees (row
    /// 19): one assigned to a slot of a shadow tree with a host is that
    /// host's child in the host's tree; a shadow tree's top element is
    /// its tree's; any other its parent's.
    fn placeLevel(w: *Walk, given: *const css.Element, d: usize) void {
        const levels = w.levels.items();
        const level = &levels[d];
        level.tree_parent = none;
        level.tree = 0;
        level.host = none;
        level.shadow_tree = given.shadow_tree;
        level.slotted = false;
        const shadow = w.shadowAt(d);
        if (given.flags.slotted and d > 0 and levels[d - 1].host != none) {
            const h = levels[d - 1].host;
            level.tree_parent = h;
            level.tree = levels[h].tree;
            level.host = levels[h].host;
            level.slotted = true;
        } else if (shadow != null and shadow.?.base == d) {
            level.tree = shadow.?.tree;
            level.host = shadow.?.host_level;
        } else if (d > 0) {
            level.tree_parent = @intCast(d - 1);
            level.tree = levels[d - 1].tree;
            level.host = levels[d - 1].host;
        }
    }

    /// The language the open element at level `d` is in where it has
    /// none of its own: its tree's parent's, or at the top of a shadow
    /// tree its host's; null for a tree's top.
    fn langAbove(w: *Walk, d: usize) ?[]const u8 {
        const levels = w.levels.items();
        const above = if (levels[d].tree_parent != none) levels[d].tree_parent else if (levels[d].host != none) levels[d].host else return null;
        const e = levels[above].element;
        return e.lang orelse e.inherited_lang;
    }

    /// The script of the language `e` is in - its own `lang`, the one
    /// it inherits, else the document's - as its fonts are measured in
    /// it (`css.FontMetrics.script`, 1.37).
    fn scriptOf(w: *const Walk, e: *const element.Element) css.FontScript {
        const lang = e.lang orelse e.inherited_lang orelse w.cascade.settings.language;
        return element.scriptOfLanguage(lang);
    }

    /// The element reached: matched, cascaded and computed against the
    /// one it is in. Null on a walk that only marks or gathers. One
    /// gathered (`flags.ordered`) after `styleAhead` is answered what
    /// was styled ahead for it, its rules matched only where a call asks
    /// for them (1.30).
    pub fn enter(w: *Walk, given: *const css.Element) Error!?*const css.Style {
        if (given.flags.ordered) if (w.cascade.ahead.nodeOf(given.order)) |n| {
            const g = &w.cascade.ahead.gathered;
            const node = &g.nodes.items()[n];
            w.merged = mergedOf(node, given);
            const answer = &g.answers.items()[n];
            // Styled ahead for its starting style or not, as it is now.
            const same = node.given.flags.starting_style == given.flags.starting_style;
            if (same and @atomicLoad(u32, &answer.done, .acquire) != 0) return w.enterAnswered(given, n, answer);
            return w.enterWith(&w.merged, g.nodes.items()[n].kept, given);
        };
        return w.enterWith(given, null, given);
    }

    /// `enter`, the element kept already where it was gathered; `asked`
    /// what `styleOver` reads its declarations from again.
    fn enterWith(w: *Walk, given: *const css.Element, gathered: ?*element.Element, asked: *const css.Element) Error!?*const css.Style {
        const m = w.memory;
        // The level opened first, so that `leave` closes it whatever
        // fails after.
        if (w.depth == w.levels.len) {
            if (!w.levels.append(m, .{ .element = &nobody, .mark = w.stack.mark() })) {
                w.lost += 1;
                return error.OutOfMemory;
            }
        }
        if (!w.open.reserve(m, 1)) {
            w.lost += 1;
            return error.OutOfMemory;
        }
        const level = &w.levels.items()[w.depth];
        level.element = &nobody;
        level.style = null;
        level.customs = &empty_customs;
        level.children.clear();
        level.firsts.clear();
        level.in_bloom = false;
        level.answer = null;
        level.mark = w.stack.mark();
        level.container_size = .{ given.container_width, given.container_height };
        level.container_laid = given.flags.container_laid;
        level.tree_parent = none;
        level.tree = 0;
        level.host = none;
        level.shadow_tree = 0;
        level.slotted = false;
        _ = w.open.append(m, &nobody);
        w.depth += 1;

        try w.cascade.build();
        const d = w.depth - 1;
        w.placeLevel(given, d);
        // One assigned to a slot stays its host's child after the slot
        // is left: it is kept apart (`side`).
        const kept = gathered orelse try keepElement(given, if (level.slotted) &w.side else &w.stack);
        // A gathered one's was set as it was gathered: other walks may be
        // reading it.
        if (gathered == null or w.cascade.ahead.gathering) kept.inherited_lang = w.langAbove(d);
        level.element = kept;
        level.mark = w.stack.mark();
        w.open.items()[d] = kept;
        if (w.cascade.settings.mark_walk or w.cascade.ahead.gathering) {
            if (w.cascade.settings.mark_walk and w.cascade.index.uses_look_ahead) {
                const t = try w.treeOf(&w.rooms[0], d, false, &w.rooms[1]);
                w.cascade.index.registry.filter = w.cascade.shortcuts;
                try w.cascade.index.registry.enter(w.memory, t, level.tree);
            }
            return null;
        }
        try w.match(d);
        w.matched_at = d;
        w.bloom.push(kept);
        level.in_bloom = true;
        for (w.pseudo_matched.items()) |found| {
            if (found.pseudo != first_line_code and found.pseudo != first_letter_code) continue;
            if (!level.firsts.append(m, found)) return error.OutOfMemory;
        }
        w.last_given = asked;
        // A shadow tree's top element is its host's child; the
        // document's top element its root.
        var host: Level = undefined;
        const shadow = w.shadowAt(w.depth - 1);
        const parent: ?*const Level = if (shadow != null and shadow.?.base == w.depth - 1) blk: {
            host = .{ .element = &nobody, .style = shadow.?.host, .customs = shadow.?.customs, .mark = w.stack.mark(), .zoom = shadow.?.host_zoom };
            break :blk &host;
        } else if (w.depth >= 2) &w.levels.items()[w.depth - 2] else null;
        if (shadow == null and w.depth == 1) w.root_style = null;
        const style = try w.styleOf(given, kept, parent, w.matched.items(), 0);
        w.levels.items()[w.depth - 1].style = style;
        w.levels.items()[w.depth - 1].zoom = zoomOf(kept, if (parent) |p| p.element else null, if (parent) |p| p.zoom else 1, style);
        if (shadow == null and w.depth == 1) w.root_style = style;
        return style;
    }

    /// A gathered element entered with what was styled ahead for it: its
    /// style, custom properties and the rules of its first line and
    /// letter as they were worked out, its own rules not matched again.
    /// Held against those worked out again in the walk where the cascade
    /// checks (`Ahead.check`).
    fn enterAnswered(w: *Walk, given: *const css.Element, n: u32, answer: *const Answer) Error!?*const css.Style {
        const kept = w.cascade.ahead.gathered.nodes.items()[n].kept;
        if (w.cascade.ahead.check) {
            const fresh = try w.enterWith(&w.merged, kept, given);
            w.levels.items()[w.depth - 1].answer = answer;
            w.cascade.ahead.compare(answer.style, fresh);
            return fresh;
        }
        _ = try w.openAnswered(&w.merged, kept, answer);
        w.last_given = given;
        w.matched_at = unmatched;
        return answer.style;
    }

    /// The font hook the walk's styles ask.
    fn fontHook(w: *const Walk) ?*const css.FontHook {
        return w.font_hook orelse w.cascade.settings.font_hook;
    }

    /// A custom property's number, the name numbered now if it is new;
    /// while several walks style, only one numbered before
    /// (`Cascade.freeze`) - another is a miss, and what the walk styles
    /// then is not answered from (`missed`).
    fn numberOf(w: *Walk, name: []const u8) Error!u32 {
        if (w.cascade.lock == null) return w.cascade.names.intern(name);
        if (w.cascade.names.find(name)) |number| return number;
        w.missed = true;
        return 0;
    }

    /// A level opened for a gathered element with what was styled ahead
    /// for it, as `enter` would have left it but for the rules it
    /// matched.
    fn openAnswered(w: *Walk, given: *const css.Element, kept: *element.Element, answer: *const Answer) Error!*Level {
        const m = w.memory;
        if (w.depth == w.levels.len) {
            if (!w.levels.append(m, .{ .element = &nobody, .mark = w.stack.mark() })) {
                w.lost += 1;
                return error.OutOfMemory;
            }
        }
        if (!w.open.reserve(m, 1)) {
            w.lost += 1;
            return error.OutOfMemory;
        }
        const level = &w.levels.items()[w.depth];
        level.element = &nobody;
        level.style = null;
        level.customs = &empty_customs;
        level.children.clear();
        level.firsts.clear();
        level.in_bloom = false;
        level.answer = null;
        level.mark = w.stack.mark();
        level.container_size = .{ given.container_width, given.container_height };
        level.container_laid = given.flags.container_laid;
        _ = w.open.append(m, &nobody);
        w.depth += 1;
        try w.cascade.build();
        const d = w.depth - 1;
        w.placeLevel(given, d);
        level.element = kept;
        w.open.items()[d] = kept;
        w.bloom.push(kept);
        level.in_bloom = true;
        if (!level.firsts.reserve(m, answer.firsts.len)) return error.OutOfMemory;
        for (answer.firsts) |found| _ = level.firsts.append(m, found);
        level.answer = answer;
        level.style = answer.style;
        level.zoom = zoomOf(kept, w.parentAt(d), w.parentZoomAt(d), answer.style);
        level.customs = answer.customs;
        if (w.shadowAt(d) == null and w.depth == 1) w.root_style = answer.style;
        return level;
    }

    /// The way down to a job's parent opened as it was styled: the top
    /// elements before it, each element on the way with its kids before
    /// the next, and the job's parent with its kids before the job's
    /// first.
    fn openPath(w: *Walk, job: Job) Error!void {
        const m = w.memory;
        const g = &w.cascade.ahead.gathered;
        const nodes = g.nodes.items();
        const path = &w.rooms[3].levels;
        path.clear();
        var at = job.parent;
        while (at != none) : (at = nodes[at].parent) if (!path.append(m, at)) return error.OutOfMemory;
        std.mem.reverse(u32, path.items());
        const tops = g.tops.items();
        const top_slot = if (path.len > 0) nodes[path.items()[0]].slot else job.first;
        if (!w.roots.reserve(m, top_slot)) return error.OutOfMemory;
        for (tops[0..top_slot]) |t| _ = w.roots.append(m, nodes[t].kept);
        for (path.items(), 0..) |n, i| {
            const node = &nodes[n];
            const answer = &g.answers.items()[n];
            if (@atomicLoad(u32, &answer.done, .acquire) == 0) return error.OutOfMemory;
            const level = try w.openAnswered(&node.given, node.kept, answer);
            const before = if (i + 1 < path.len) nodes[path.items()[i + 1]].slot else job.first;
            const kids = g.kidsOf(n)[0..before];
            if (!level.children.reserve(m, kids.len)) return error.OutOfMemory;
            for (kids) |k| _ = level.children.append(m, nodes[k].kept);
        }
        w.last_given = null;
        w.matched_at = unmatched;
    }

    /// A job's elements styled: its events walked again, each element
    /// entered styled and answered, a subtree under one that is not
    /// styled - `display: none`, or that could not be - passed over, the
    /// kids of one with many elements below it handed out to the queue.
    fn runJob(w: *Walk, job: Job, caller: bool) void {
        const a = &w.cascade.ahead;
        const g = &a.gathered;
        w.resetWalk();
        w.root_style = a.root_style;
        defer w.resetWalk();
        w.openPath(job) catch return;
        const nodes = g.nodes.items();
        const events = g.events.items();
        var i = job.from;
        var to = job.to;
        while (i < to) {
            const e = events[i];
            switch (e.kind) {
                .enter => {
                    const node = &nodes[e.at];
                    w.missed = false;
                    const entered = w.enterWith(&node.given, node.kept, &node.given);
                    const style = entered catch null;
                    const kept_on = if (entered) |_| w.keepAnswer(e.at, style) else |_| false;
                    if (caller) a.desk.serve();
                    const descend = kept_on and style != null and style.?.box.display.box != .none;
                    if (!descend) {
                        w.leave();
                        i = node.end;
                        continue;
                    }
                    if (node.plain and node.kid_count > 0 and node.size > a.grain) {
                        const kids = g.kidsOf(e.at)[0..node.kid_count];
                        if (node.end != to) {
                            // More of the job after it - the top elements
                            // after it, one job where a shadow tree was
                            // entered at the top -: all its kids handed
                            // out, and this walk goes on past it.
                            a.pushKids(e.at, 0, kids.len);
                            w.leave();
                            i = node.end;
                            continue;
                        }
                        // Its kids handed out but the one with the most
                        // elements below it, which this walk goes on
                        // with: it is in its parent already, and the
                        // elements down to the many at the root of a
                        // page are styled with no wait between them.
                        var big: usize = 0;
                        for (kids, 0..) |k, at| {
                            if (nodes[k].size > nodes[kids[big]].size) big = at;
                        }
                        a.pushKids(e.at, 0, big);
                        a.pushKids(e.at, big + 1, kids.len);
                        // The kids before it, its siblings.
                        const level = &w.levels.items()[w.depth - 1];
                        if (!level.children.reserve(w.memory, big)) {
                            a.pushKids(e.at, big, big + 1);
                            w.leave();
                            i = node.end;
                            continue;
                        }
                        for (kids[0..big]) |k| _ = level.children.append(w.memory, nodes[k].kept);
                        i = nodes[kids[big]].event;
                        to = nodes[kids[big]].end;
                        w.last_given = null;
                        continue;
                    }
                    i += 1;
                },
                .leave => {
                    w.leave();
                    i += 1;
                },
                .enter_shadow => {
                    const before = w.shadow_depth;
                    w.enterShadow(g.hosts.items()[e.at]) catch {};
                    // A tree that could not be opened: what is in it is not
                    // styled ahead.
                    if (w.shadow_depth == before) return;
                    i += 1;
                },
                .leave_shadow => {
                    w.leaveShadow();
                    i += 1;
                },
            }
        }
    }

    /// What was styled for the element entered last kept as its answer,
    /// with those of its pseudo-elements `Ahead.pseudos` names that may
    /// be asked of it (`askable`). False where it is not kept.
    fn keepAnswer(w: *Walk, n: u32, style: ?*const css.Style) bool {
        const a = &w.cascade.ahead;
        const level = &w.levels.items()[w.depth - 1];
        const values = w.arena.memory();
        var named: u32 = 0;
        for (w.pseudo_matched.items()) |found| named |= Answer.bit(found.pseudo);
        var got = Answer{ .style = style, .customs = level.customs, .named = named };
        if (level.firsts.len > 0) {
            const firsts = values.alloc(Matched, level.firsts.len) orelse return false;
            @memcpy(firsts, level.firsts.items());
            got.firsts = firsts;
        }
        if (style) |own| {
            var list: ?*[pseudo_count]?*const css.Style = null;
            var bits = a.pseudos & ((@as(u32, 1) << pseudo_count) - 1);
            while (bits != 0) : (bits &= bits - 1) {
                const p: u8 = @intCast(@ctz(bits));
                const pseudo: css.Pseudo = @enumFromInt(p);
                const code = p + 1;
                if (!askable(pseudo, named & Answer.bit(code) != 0, own, &a.gathered.nodes.items()[n])) continue;
                const made = w.stylePseudo(pseudo) catch return false;
                if (made != null) {
                    if (list == null) {
                        list = values.create([pseudo_count]?*const css.Style) orelse return false;
                        list.?.* = @splat(null);
                    }
                    list.?[p] = made;
                }
                got.known |= Answer.bit(code);
            }
            got.pseudos = list;
        }
        if (w.missed) return false;
        const answer_at = &a.gathered.answers.items()[n];
        answer_at.* = got;
        @atomicStore(u32, &answer_at.done, 1, .release);
        w.styled_ahead += 1;
        return true;
    }

    /// Whether a pseudo-element of an element of style `own` is styled
    /// ahead (`named` where a rule names it): `::before` and `::after`
    /// of each, as each is asked for them; `::marker` of a list item;
    /// the pseudo-elements of a field, a file field, a details and an
    /// element in the top layer only of those - a sheet may name them
    /// for every element, as the UA's does, and styled for every element
    /// no caller asks, they cost more than styling ahead saves -; any
    /// other where a rule names it. One not styled ahead is worked out
    /// where it is asked (`stylePseudo`).
    fn askable(pseudo: css.Pseudo, named: bool, own: *const css.Style, node: *const Gathered.Node) bool {
        const state = node.given.state;
        return switch (pseudo) {
            .before, .after => true,
            .marker => own.box.display.list_item,
            .placeholder => named and (isHtml(node.kept, "input") or isHtml(node.kept, "textarea")),
            .file_selector_button => named and isHtml(node.kept, "input"),
            .details_content => named and isHtml(node.kept, "details"),
            .backdrop => named and (state.modal or state.popover_open or state.fullscreen),
            else => named,
        };
    }

    fn isHtml(kept: *const element.Element, name: []const u8) bool {
        return std.mem.eql(u8, kept.name, name) and std.mem.eql(u8, kept.namespace, element.html_namespace);
    }

    /// The rules of the element entered last matched, where it was
    /// answered from what was styled ahead and a call asks for them.
    fn ensureMatched(w: *Walk) Error!void {
        if (w.matched_at != unmatched or w.depth == 0) return;
        try w.match(w.depth - 1);
        w.matched_at = w.depth - 1;
    }

    /// The element left, once its children are done.
    pub fn leave(w: *Walk) void {
        if (w.lost > 0) {
            w.lost -= 1;
            return;
        }
        if (w.depth == 0) return;
        // A shadow tree entered in it and not left is left first.
        while (w.shadow_depth > 0 and w.shadows.items()[w.shadow_depth - 1].base >= w.depth) w.closeShadow();
        const level = &w.levels.items()[w.depth - 1];
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead and level.element != &nobody) {
            // Its children are all known: those that are an
            // `:nth-last-child(... of S)` marked.
            if (w.treeOf(&w.rooms[0], w.depth - 1, true, null)) |t| w.cascade.index.registry.close(t, level.tree) else |_| {}
        }
        if (level.in_bloom) w.bloom.pop(level.element);
        w.last_given = null;
        // Its descendants given back; it stays as a sibling before the
        // next.
        w.stack.release(level.mark);
        level.children.clear();
        _ = w.open.pop();
        if (w.scope_level == w.depth) w.scope_level = 0;
        w.depth -= 1;
        // The sheets attached to its cues (1.33) with it.
        if (w.cue_sheets.depth > w.depth) w.cue_sheets.clear();
        // One that could not be kept is no sibling the selectors see.
        if (level.element == &nobody) return;
        if (level.slotted) {
            // Assigned to a slot: its host's child, among the others
            // assigned to slots in the order of the host's children.
            const children = &w.levels.items()[level.tree_parent].children;
            if (!children.append(w.memory, level.element)) return;
            const all = children.items();
            var k = all.len - 1;
            while (k > 0 and all[k - 1].index > level.element.index) : (k -= 1) all[k] = all[k - 1];
            all[k] = level.element;
            return;
        }
        const shadow = w.shadowAt(w.depth);
        const siblings = if (shadow != null and shadow.?.base == w.depth)
            &shadow.?.roots
        else if (w.depth == 0)
            &w.roots
        else
            &w.levels.items()[w.depth - 1].children;
        _ = siblings.append(w.memory, level.element);
    }

    /// A shadow tree entered: the elements entered until it is left are
    /// its, the selectors see nothing above them (CSS Scoping 1), and its
    /// top elements inherit from `host`, a style made for a host outside
    /// the walk, or - null - from the element entered last. Entered with
    /// null after an element that hosts a shadow tree
    /// (`css.Element.shadow_tree`), it is that tree, styled by its page
    /// sheets with its host featureless above it (row 19); else it is
    /// styled by the sheets of the tree it is entered in.
    pub fn enterShadow(w: *Walk, host: ?*const css.Style) Error!void {
        const m = w.memory;
        // What the top elements inherit worked out first: a tree that
        // cannot be opened is passed over by `leaveShadow`.
        var style: ?*const css.Style = null;
        var customs: *const CustomMap = &empty_customs;
        var tree_of: u32 = 0;
        var host_level: u32 = none;
        if (host) |given| {
            style = given;
            customs = w.customsOf(given) catch |err| {
                w.lostShadow().* += 1;
                return err;
            };
            if (w.depth > 0) tree_of = w.levels.items()[w.depth - 1].tree;
        } else if (w.depth > 0) {
            const level = &w.levels.items()[w.depth - 1];
            style = level.style;
            customs = level.customs;
            if (level.shadow_tree != 0 and level.element != &nobody) {
                tree_of = level.shadow_tree;
                host_level = @intCast(w.depth - 1);
            } else tree_of = level.tree;
        }
        if (w.shadow_depth == w.shadows.len) {
            if (!w.shadows.append(m, .{})) {
                w.lostShadow().* += 1;
                return error.OutOfMemory;
            }
        }
        const s = &w.shadows.items()[w.shadow_depth];
        s.base = w.depth;
        s.roots.clear();
        s.host = style;
        s.customs = customs;
        s.mark = w.stack.mark();
        s.lost = 0;
        s.tree = tree_of;
        s.host_level = host_level;
        // The host's effective zoom: the element entered last's, or a
        // style given for none of the open ones its own `zoom` (1.33).
        s.host_zoom = 1;
        if (w.depth > 0 and (host == null or w.levels.items()[w.depth - 1].style == host)) {
            s.host_zoom = w.levels.items()[w.depth - 1].zoom;
        } else if (style) |st| s.host_zoom = st.box.zoom;
        w.shadow_depth += 1;
    }

    /// The shadow tree entered last left, and the elements still open in
    /// it with it.
    pub fn leaveShadow(w: *Walk) void {
        const lost = w.lostShadow();
        if (lost.* > 0) {
            lost.* -= 1;
            return;
        }
        if (w.shadow_depth > 0) w.closeShadow();
    }

    /// Where a shadow tree that could not be opened is counted: in the
    /// innermost one it was entered in.
    fn lostShadow(w: *Walk) *usize {
        if (w.shadow_depth > 0) return &w.shadows.items()[w.shadow_depth - 1].lost;
        return &w.lost_shadows;
    }

    fn closeShadow(w: *Walk) void {
        const s = &w.shadows.items()[w.shadow_depth - 1];
        while (w.depth > s.base) w.leave();
        const host: ?*Level = if (s.host_level != none) &w.levels.items()[s.host_level] else null;
        if (w.cascade.settings.mark_walk and w.cascade.index.built and w.cascade.index.uses_look_ahead) {
            // Its top level is closed, for `:nth-last-child(... of S)`
            // among its top elements; below its host where it has one.
            const quirks = w.cascade.settings.quirks;
            const lang = w.cascade.settings.language;
            if (host) |h| {
                const open = [_]*const element.Element{h.element};
                const before = [_][]const *const element.Element{ &.{}, s.roots.items() };
                const t = element.Tree{ .open = &open, .before = &before, .quirks = quirks, .document_lang = lang, .featureless_host = true };
                w.cascade.index.registry.close(&t, s.tree);
                // The host's children assigned to its slots are all
                // known too: their level closed in the host's tree.
                if (h.children.len > 0) {
                    if (w.treeOf(&w.rooms[0], s.host_level, true, null)) |own| w.cascade.index.registry.close(own, h.tree) else |_| {}
                }
            } else {
                const roots = [_][]const *const element.Element{s.roots.items()};
                const t = element.Tree{ .open = &.{}, .before = &roots, .quirks = quirks, .document_lang = lang };
                w.cascade.index.registry.close(&t, s.tree);
            }
        }
        // The host's children assigned to its slots are none of the
        // siblings its next children see.
        if (host) |h| h.children.clear();
        // What its elements took given back: the selectors see them no
        // more.
        w.stack.release(s.mark);
        s.roots.clear();
        w.shadow_depth -= 1;
        // Those assigned to slots too, once out of every shadow tree.
        if (w.shadow_depth == 0) w.side.release(.{ .chunk = 0, .used = 0 });
    }

    /// A style's custom properties as a map, copied: what a shadow tree's
    /// top elements inherit from a host outside the walk.
    fn customsOf(w: *Walk, style: *const css.Style) Error!*const CustomMap {
        const group = style.custom;
        if (group.count == 0) return &empty_customs;
        const values = w.arena.memory();
        const entries = values.alloc(CustomEntry, group.count) orelse return error.OutOfMemory;
        for (entries, group.properties.?[0..group.count]) |*e, p| {
            const text = std.mem.span(p.value);
            const copy = values.alloc(u8, text.len) orelse return error.OutOfMemory;
            @memcpy(copy, text);
            e.* = .{ .number = try w.numberOf(std.mem.span(p.name)), .value = .{ .text = copy } };
        }
        w.memory.sort(CustomEntry, entries, {}, struct {
            fn less(_: void, a: CustomEntry, b: CustomEntry) bool {
                return a.number < b.number;
            }
        }.less);
        const map = values.create(CustomMap) orelse return error.OutOfMemory;
        map.* = .{ .entries = entries };
        return map;
    }
    // --- matching -----------------------------------------------------------------------

    /// The rules the element entered last, at level `d`, matches, its
    /// own and its pseudo-elements': in its own tree; as a shadow host,
    /// its shadow tree's `:host` rules; assigned to a slot, the
    /// `::slotted()` rules of the slot's tree and of each slot that slot
    /// is assigned to; a part of a shadow tree, the `::part()` rules of
    /// the trees its host is in, and on through the hosts that export it
    /// (row 19).
    fn match(w: *Walk, d: usize) Error!void {
        const m = w.memory;
        w.matched.clear();
        w.pseudo_matched.clear();
        // A stamp a rule: a rule matched twice (by two of its selectors)
        // is counted once, with the greater specificity.
        while (w.stamps.len < w.cascade.index.rule_count) if (!w.stamps.append(m, 0)) return error.OutOfMemory;
        w.stamp +%= 1;
        if (w.stamp == 0) {
            @memset(w.stamps.items(), 0);
            w.stamp = 1;
        }
        const level = w.levels.items()[d];
        const own = try w.treeOf(&w.rooms[0], d, false, &w.rooms[1]);
        const place = w.rooms[0].last();
        const in_tree = Pass{ .page = level.tree };
        try w.matchFiled(&w.cascade.index.every, own, place, in_tree);
        if (w.cascade.index.filedOf(level.tree)) |filed| try w.matchFiled(filed, own, place, in_tree);
        if (level.shadow_tree != 0) {
            // A shadow host, as its shadow tree's rules see it:
            // featureless.
            while (w.no_siblings.len < w.depth) if (!w.no_siblings.append(m, &.{})) return error.OutOfMemory;
            const host = element.Host{ .tree = own, .flat = w.open.items()[0 .. d + 1], .none_before = w.no_siblings.items()[0 .. d + 1] };
            const alone = [_]*const element.Element{level.element};
            const t = w.featureless(&alone, &host);
            const pass = Pass{ .context = host_context, .page = level.shadow_tree };
            try w.matchList(w.cascade.index.every.hosts.items(), &t, .{ .depth = 0 }, pass);
            if (w.cascade.index.filedOf(level.shadow_tree)) |filed| try w.matchList(filed.hosts.items(), &t, .{ .depth = 0 }, pass);
        }
        const target = selectors.Target{ .tree = own, .place = place };
        if (level.slotted and !(level.host != none and isSlot(level.element))) {
            // The slot it is assigned to, and the slot that one is, and
            // on: each further in (CSS Scoping 1 §3.2.4). A slot of a
            // shadow tree assigned to a slot is none of its `::slotted()`,
            // as Blink has it; one of the document's is an element as any.
            var at = d;
            var j: u8 = 1;
            while (true) : (j += 1) {
                const slot = at - 1;
                const slot_level = w.levels.items()[slot];
                const t = try w.treeOf(&w.rooms[2], slot, false, &w.rooms[3]);
                const pass = Pass{ .context = own_context + j, .slotted = target, .page = slot_level.tree };
                try w.matchList(w.cascade.index.every.slotted.items(), t, w.rooms[2].last(), pass);
                if (w.cascade.index.filedOf(slot_level.tree)) |filed| try w.matchList(filed.slotted.items(), t, w.rooms[2].last(), pass);
                if (!slot_level.slotted or j == max_contexts) break;
                at = slot;
            }
        }
        if (level.host != none) try w.matchParts(d, target);
    }

    /// A tree of a shadow host alone, as its shadow tree's rules see it.
    fn featureless(w: *const Walk, alone: *const [1]*const element.Element, host: *const element.Host) element.Tree {
        const no = struct {
            const before = [_][]const *const element.Element{&.{}};
        };
        return .{ .open = alone, .before = &no.before, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language, .featureless_host = true, .host = host };
    }

    /// An element's own rules matched where it is filed by them.
    fn matchFiled(w: *Walk, filed: *const Filed, t: *const element.Tree, place: element.Place, pass: Pass) Error!void {
        const e = place.element(t);
        if (e.id.len > 0) if (filed.ids.find(e.id)) |list| try w.matchList(list, t, place, pass);
        for (e.classes) |class| if (filed.classes.find(class)) |list| try w.matchList(list, t, place, pass);
        if (lowerFind(&filed.tags, w.cascade.index.tag_keys.items(), e.name)) |list| try w.matchList(list, t, place, pass);
        if (e.root) try w.matchList(filed.roots.items(), t, place, pass);
        if (filed.attributes.lists.len > 0) for (e.attributes, 0..) |a, k| {
            const list = lowerFind(&filed.attributes, w.cascade.index.attribute_keys.items(), a.name) orelse continue;
            // Two attributes of a name (in two namespaces) look it up
            // once.
            const again = for (e.attributes[0..k]) |earlier| {
                if (std.ascii.eqlIgnoreCase(earlier.name, a.name)) break true;
            } else false;
            if (!again) try w.matchList(list, t, place, pass);
        };
        try w.matchList(filed.universal.items(), t, place, pass);
    }

    /// The `::part()` rules a part of a shadow tree matches (CSS Shadow
    /// Parts 1): by the names its `part` gives it, those of the tree its
    /// host is in - and of its own tree, after `:host` -; then by the
    /// names the host gives those with `exportparts`, those of the tree
    /// out from that, and on.
    fn matchParts(w: *Walk, d: usize, target: selectors.Target) Error!void {
        const m = w.memory;
        w.part_names.clear();
        const own = w.levels.items()[d].element;
        if (own.attribute("part", "")) |a| {
            var words = std.mem.tokenizeAny(u8, a.value, " \t\n\r\x0C");
            while (words.next()) |word| if (!w.part_names.append(m, word)) return error.OutOfMemory;
        }
        var at = d;
        var k: u8 = 1;
        while (w.part_names.len > 0 and k <= max_contexts) : (k += 1) {
            const levels = w.levels.items();
            const h = levels[at].host;
            if (h == none) break;
            const part = selectors.Part{ .target = target, .names = w.part_names.items() };
            const host_tree = try w.treeOf(&w.rooms[2], h, false, &w.rooms[3]);
            // The tree it is in styles it as its host's part, with
            // `:host::part()`: its host featureless.
            while (w.no_siblings.len < w.depth) if (!w.no_siblings.append(m, &.{})) return error.OutOfMemory;
            const host = element.Host{ .tree = host_tree, .flat = w.open.items()[0 .. h + 1], .none_before = w.no_siblings.items()[0 .. h + 1] };
            const alone = [_]*const element.Element{levels[h].element};
            const t = w.featureless(&alone, &host);
            const inner = Pass{ .context = own_context + 1 - k, .part = part, .page = levels[at].tree };
            try w.matchList(w.cascade.index.every.parts.items(), &t, .{ .depth = 0 }, inner);
            if (w.cascade.index.filedOf(levels[at].tree)) |filed| try w.matchList(filed.parts.items(), &t, .{ .depth = 0 }, inner);
            // The tree the host is in, with `::part()` of the host.
            const outer = Pass{ .context = own_context - k, .part = part, .page = levels[h].tree, .base = false };
            const filed = if (w.cascade.index.merged) &w.cascade.index.every else w.cascade.index.filedOf(levels[h].tree);
            if (filed) |f| try w.matchList(f.parts.items(), host_tree, w.rooms[2].last(), outer);
            // The names the host passes on.
            try w.exportParts(levels[h].element);
            at = h;
        }
    }

    /// `part_names` as a host's `exportparts` passes them on: each it
    /// names, by the name it gives it (`inner: outer`); the rest not.
    /// `*` and a pseudo-element's name pass nothing on, as in Blink.
    fn exportParts(w: *Walk, host: *const element.Element) Error!void {
        const m = w.memory;
        w.part_mapped.clear();
        const a = host.attribute("exportparts", "") orelse {
            w.part_names.clear();
            return;
        };
        var items = std.mem.splitScalar(u8, a.value, ',');
        while (items.next()) |item| {
            const colon = std.mem.indexOfScalar(u8, item, ':');
            const inner = trimSpace(if (colon) |i| item[0..i] else item);
            const outer = if (colon) |i| trimSpace(item[i + 1 ..]) else inner;
            if (!isPartName(inner) or !isPartName(outer)) continue;
            for (w.part_names.items()) |name| {
                if (!std.mem.eql(u8, name, inner)) continue;
                if (!w.part_mapped.append(m, outer)) return error.OutOfMemory;
                break;
            }
        }
        std.mem.swap(List([]const u8), &w.part_names, &w.part_mapped);
    }

    fn matchList(w: *Walk, numbers: []const u32, t: *const element.Tree, place: element.Place, pass: Pass) Error!void {
        const m = w.memory;
        // The document's rules and the user agent's are all those filed
        // where the document's elements are matched: the rules of others
        // are sorted out of those filed together (`Index.merged`).
        const sift = pass.page != 0 or !pass.base;
        const entries = w.cascade.index.entries.items();
        const has: u64 = @bitCast(place.element(t).state);
        for (numbers) |number| {
            const entry = &entries[number];
            if (entry.pseudo == unstyled) continue;
            if (pass.cue != null and entry.pseudo != cue_code) continue;
            // What the entry tells alone first: the states its subject
            // asks, and the ancestors' names.
            if (entry.states & ~has != 0 and w.cascade.shortcuts) continue;
            if (!w.bloom.mayMatchHashes(entry.ancestors)) continue;
            const occurrence = &w.cascade.index.occurrences.items()[entry.occurrence];
            if (sift) {
                if (occurrence.origin == .author) {
                    if (occurrence.tree != pass.page) continue;
                } else if (!pass.base) continue;
            }
            const rule = &occurrence.sheet.rules.items()[entry.rule];
            var proximity: u32 = std.math.maxInt(u32);
            if (rule.scope != none) {
                proximity = try w.scopeProximity(occurrence, rule.scope, rule.selectors, entry.complex, entry.pseudo, t, place, pass) orelse continue;
            } else if (!selectors.matchesSelector(rule.selectors, entry.complex, t, place, w.matchContext(null, entry.pseudo, pass))) continue;
            const found = Matched{ .occurrence = entry.occurrence, .rule = entry.rule, .specificity = entry.specificity, .proximity = proximity, .pseudo = entry.pseudo, .container = entry.container, .starting = entry.starting, .context = pass.context };
            if (entry.pseudo == 0) {
                const global = occurrence.first_rule + entry.rule;
                if (w.stamps.items()[global] == w.stamp) {
                    // Matched before by another selector of the rule.
                    for (w.matched.items()) |*earlier| if (earlier.occurrence == found.occurrence and earlier.rule == found.rule) {
                        earlier.specificity = @max(earlier.specificity, found.specificity);
                        earlier.proximity = @min(earlier.proximity, found.proximity);
                    };
                    continue;
                }
                w.stamps.items()[global] = w.stamp;
                if (!w.matched.append(m, found)) return error.OutOfMemory;
            } else {
                var merged = false;
                for (w.pseudo_matched.items()) |*earlier| if (earlier.occurrence == found.occurrence and earlier.rule == found.rule and earlier.pseudo == found.pseudo) {
                    earlier.specificity = @max(earlier.specificity, found.specificity);
                    earlier.proximity = @min(earlier.proximity, found.proximity);
                    merged = true;
                };
                if (!merged and !w.pseudo_matched.append(m, found)) return error.OutOfMemory;
            }
        }
    }

    /// How near the root of a scope the rule's selector matches the
    /// element from, in generations: the nearest root it is in the scope
    /// of and matches from. Null when it matches from none.
    fn scopeProximity(w: *Walk, occurrence: *const Occurrence, scope_index: u32, list: *const selectors.SelectorList, complex: u32, pseudo: u8, t: *const element.Tree, place: element.Place, pass: Pass) Error!?u32 {
        const roots = try w.rootsFor(occurrence, scope_index, place.depth + 1);
        var root: u32 = place.depth + 1;
        while (root > 0) {
            root -= 1;
            if (!w.isRoot(occurrence, scope_index, t, root, roots, 0)) continue;
            if (!w.inScopeOf(occurrence, scope_index, t, place, root)) continue;
            if (selectors.matchesSelector(list, complex, t, place, w.matchContext(root, pseudo, pass))) return place.depth - root;
        }
        return null;
    }

    /// `Roots` for a scope, with nothing found out yet, over the open
    /// elements less deep than `columns`.
    fn rootsFor(w: *Walk, occurrence: *const Occurrence, scope_index: u32, columns: u32) Error!Roots {
        const scopes = occurrence.sheet.scopes.items();
        var rows: usize = 1;
        var outer = scopes[scope_index].parent;
        while (outer != none) : (outer = scopes[outer].parent) rows += 1;
        const size = rows * columns;
        w.scope_roots.clear();
        if (!w.scope_roots.reserve(w.memory, size)) return error.OutOfMemory;
        w.scope_roots.len = size;
        @memset(w.scope_roots.items(), 0);
        return .{ .known = w.scope_roots.items(), .columns = columns };
    }

    /// Whether the open element at depth `d` is a root of a scope: one
    /// its start matches - in the scope it is nested in, from a root of
    /// that one -, or, with no start, the document's root or the outer
    /// scope's root. `row` is the scope's in `roots`.
    fn isRoot(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, d: u32, roots: Roots, row: u32) bool {
        const known = &roots.known[row * roots.columns + d];
        if (known.* != 0) return known.* == 2;
        const answer = w.rootHere(occurrence, scope_index, t, d, roots, row);
        known.* = if (answer) 2 else 1;
        return answer;
    }

    /// `isRoot`'s answer, worked out.
    fn rootHere(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, d: u32, roots: Roots, row: u32) bool {
        const scope = occurrence.sheet.scopes.items()[scope_index];
        const here = element.Place{ .depth = d };
        if (scope.parent == none) {
            const start = scope.start orelse return d == 0;
            return selectors.matches(start, t, here, w.matchContext(null, 0, .{}));
        }
        var outer: u32 = d + 1;
        while (outer > 0) {
            outer -= 1;
            if (!w.isRoot(occurrence, scope.parent, t, outer, roots, row + 1)) continue;
            if (!w.inScopeOf(occurrence, scope.parent, t, here, outer)) continue;
            const start = scope.start orelse {
                if (d == outer) return true;
                continue;
            };
            if (selectors.matches(start, t, here, w.matchContext(outer, 0, .{}))) return true;
        }
        return false;
    }

    /// Whether `place` is in a scope from the root at depth `root`: at or
    /// below it, and not at or below a limit.
    fn inScopeOf(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, place: element.Place, root: u32) bool {
        const scope = occurrence.sheet.scopes.items()[scope_index];
        return selectors.inScope(scope.end, t, place, root, w.matchContext(root, 0, .{}));
    }

    /// Whether the element entered last is one a selector list read on
    /// its own names.
    /// Whether the element entered last is one the list names: its
    /// look-ahead questions answered from the marks where it was added
    /// (`addSelector`) before the walk that looked ahead, else false;
    /// `:scope` the element `scopeElement` made it, or the root.
    pub fn matchStandalone(w: *Walk, standalone: *const Standalone) Error!bool {
        if (w.depth == 0 or w.cascade.settings.mark_walk) return false;
        const t = try w.treeOf(&w.rooms[0], w.depth - 1, false, &w.rooms[1]);
        return selectors.matches(&standalone.list, t, w.rooms[0].last(), w.matchContext(w.standaloneScope(), 0, .{}));
    }

    /// The element entered last made `:scope` to `matchStandalone` until
    /// it is left; nothing in the walk that looks ahead, or where that
    /// element could not be entered.
    pub fn scopeElement(w: *Walk) void {
        if (w.depth == 0 or w.lost > 0 or w.cascade.settings.mark_walk) return;
        w.scope_level = w.depth;
    }

    /// `:scope` to `matchStandalone` as `MatchContext` takes it: the
    /// scope's depth in the tree of the element entered last (in
    /// `rooms[0]`); a depth no element is at where the scope is in
    /// another tree (a shadow tree's selectors see nothing outside it but
    /// its host); null for the root.
    fn standaloneScope(w: *Walk) ?u32 {
        if (w.scope_level == 0) return null;
        return w.rooms[0].depthOf(w.scope_level - 1) orelse std.math.maxInt(u32);
    }
    // --- cascading ----------------------------------------------------------------------

    /// The parts of the matched rules, the hints and the style attribute,
    /// sorted from the weakest up.
    fn gatherParts(w: *Walk, given: ?*const css.Element, matched: []const Matched, pseudo: u8) Error!void {
        const m = w.memory;
        w.parts.clear();
        for (matched) |found| {
            if (found.pseudo != pseudo) continue;
            if (found.container and !try w.containersHold(found, pseudo)) continue;
            if (found.starting and !(if (given) |g| g.flags.starting_style else false)) continue;
            const occurrence = &w.cascade.index.occurrences.items()[found.occurrence];
            const rule = &occurrence.sheet.rules.items()[found.rule];
            const layer_node = if (rule.layer == none) occurrence.base_layer else w.cascade.index.layer_map.items()[occurrence.layer_map + rule.layer];
            const rank = w.cascade.index.layers.items()[layer_node].rank;
            const global = occurrence.first_rule + found.rule;
            for ([_]bool{ false, true }) |important| {
                // A block with no important declaration has nothing
                // in its important part.
                if (important and !rule.block.important) continue;
                if (!w.parts.append(m, .{
                    .key = makeKey(occurrence.origin, important, false, found.context, rank, found.proximity, found.specificity, global),
                    .declared = &occurrence.sheet.declared,
                    .block = rule.block,
                    .important = important,
                    .origin = occurrence.origin,
                    .layer = layer_node,
                    .rule = global,
                    .tree = occurrence.tree,
                })) return error.OutOfMemory;
            }
        }
        if (given) |g| {
            // The element's own tree's (row 19).
            const own_tree = if (w.depth > 0) w.levels.items()[w.depth - 1].tree else 0;
            // Presentational hints: the author's, before every context
            // and layer.
            if (g.hints) |hints| {
                const d: *const sheet_module.Declarations = @ptrCast(@alignCast(hints));
                if (!w.parts.append(m, .{ .key = makeKey(.author, false, false, null, null, std.math.maxInt(u32), 0, 0), .declared = &d.declared, .block = d.block, .important = false, .origin = .author, .layer = hints_layer, .rule = hints_layer, .tree = own_tree })) return error.OutOfMemory;
            }
            // The style attribute: in the element's own context, over
            // its rules there.
            if (g.style) |style| {
                const d: *const sheet_module.Declarations = @ptrCast(@alignCast(style));
                for ([_]bool{ false, true }) |important| {
                    if (important and !d.block.important) continue;
                    if (!w.parts.append(m, .{ .key = makeKey(.author, important, true, own_context, null, std.math.maxInt(u32), 0, 0), .declared = &d.declared, .block = d.block, .important = important, .origin = .author, .layer = attribute_layer, .rule = attribute_layer, .tree = own_tree })) return error.OutOfMemory;
                }
            }
        }
        // An option of `position-try-fallbacks` (1.42): its rule's
        // declarations over every normal one of the page's, under its
        // important ones, as Blink's kPositionFallback origin stands.
        if (w.position_try) |t| if (t.part) |part| {
            if (!w.parts.append(m, part)) return error.OutOfMemory;
        };
        // A cue's root or node of the element whose cues have a track's
        // sheets attached (1.33): theirs too.
        w.cue_parts = false;
        if (pseudo == cue_code and w.cueSheetsHere()) try w.gatherCueParts();
        // Every key ends in its rule's place, so no two parts that differ
        // compare alike: any sort puts them in the same order. An element's
        // are a few, put in their places one by one; many go through the
        // caller's sort.
        const parts = w.parts.items();
        if (parts.len < 2) return;
        if (parts.len > 32) {
            m.sort(Part, parts, {}, struct {
                fn less(_: void, a: Part, b: Part) bool {
                    return a.key.less(b.key);
                }
            }.less);
            return;
        }
        for (1..parts.len) |i| {
            const part = parts[i];
            var j = i;
            while (j > 0 and part.key.less(parts[j - 1].key)) : (j -= 1) parts[j] = parts[j - 1];
            parts[j] = part;
        }
    }

    /// The parts of the rules of the sheets attached to the cues
    /// (`attachCueSheets`, 1.33) that the cue's root - or `cue_node` -
    /// matches, as Blink's `MatchVTTRules` sorts them in
    /// (`SortAndTransferMatchedRules` with `is_vtt_embedded_style`): the
    /// author's, with the bit a style attribute sets - over the page's
    /// rules of any layer and specificity, under the page's `!important`
    /// but for their own -, in the element's own context, in no layer
    /// (`attribute_layer`, which `revert-layer` passes over to the
    /// page's), by specificity, then the order of the sheets and their
    /// rules after every rule of the page's.
    fn gatherCueParts(w: *Walk) Error!void {
        const m = w.memory;
        try w.matchCueSheets(w.cue_node);
        const tree_of = w.levels.items()[w.depth - 1].tree;
        const sheets = w.cue_sheets.sheets.items();
        for (w.cue_sheets.found.items()) |found| {
            const sheet = sheets[found.sheet];
            const rule = &sheet.rules.items()[found.rule];
            const global = w.cascade.index.rule_count + found.order;
            for ([_]bool{ false, true }) |important| {
                if (important and !rule.block.important) continue;
                if (!w.parts.append(m, .{
                    .key = makeKey(.author, important, true, own_context, null, std.math.maxInt(u32), found.specificity, global),
                    .declared = &sheet.declared,
                    .block = rule.block,
                    .important = important,
                    .origin = .author,
                    .layer = attribute_layer,
                    .rule = global,
                    .tree = tree_of,
                })) return error.OutOfMemory;
                w.cue_parts = true;
            }
        }
    }

    /// The rules of the sheets attached to the cues whose selectors
    /// match a cue's root - `node` null - or a node of it, into
    /// `cue_sheets.found`: `::cue()`'s compound asked of the node, and
    /// what is before `::cue` of an element with no name and in no
    /// namespace, outside the tree - no root, with no parent, no
    /// siblings and no children -, as Chrome matches a track's rules
    /// (measured in Chrome 158 and 159: `video::cue` and `:root::cue`
    /// match nothing there, `*`, `:not(video)`, `:empty` and
    /// `:first-child` before `::cue` match). `:has()` matches nothing
    /// there either.
    fn matchCueSheets(w: *Walk, node: ?selectors.Target) Error!void {
        const found = &w.cue_sheets.found;
        found.clear();
        const nameless = element.Element{ .name = "", .namespace = "", .html = false, .empty = true };
        const alone = [_]*const element.Element{&nameless};
        const no_siblings = [_][]const *const element.Element{&.{}};
        const t = element.Tree{ .open = &alone, .before = &no_siblings, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language };
        const context = selectors.MatchContext{ .pseudo = .{ .element = .cue }, .cue = node };
        const sheets = w.cue_sheets.sheets.items();
        for (w.cue_sheets.entries.items()) |entry| {
            const sheet = sheets[entry.sheet];
            const rule = &sheet.rules.items()[entry.rule];
            if (!selectors.matchesSelector(rule.selectors, entry.complex, &t, .{ .depth = 0 }, context)) continue;
            // Another selector of the rule matched: the entries of a
            // rule are filed one after another.
            if (found.len > 0) {
                const last = &found.items()[found.len - 1];
                if (last.order == entry.order) {
                    last.specificity = @max(last.specificity, entry.specificity);
                    continue;
                }
            }
            if (entry.container and !try w.containersOf(sheet, rule.condition, cue_code)) continue;
            if (!found.append(w.memory, .{ .sheet = entry.sheet, .rule = entry.rule, .order = entry.order, .specificity = entry.specificity })) return error.OutOfMemory;
        }
    }

    /// The declaration that wins for each property, walking the parts
    /// from the strongest down; `only` limits it to some longhands;
    /// with `customs`, each custom property's too - which no writing
    /// mode changes, so decided once for an element.
    fn decide(w: *Walk, writing: css.WritingMode, direction: css.Direction, only: ?[]const properties.Id, customs: bool) Error!void {
        std.debug.assert(!customs or only == null);
        w.nextStamp();
        w.decided = .initEmpty();
        if (customs) {
            w.nextCustomStamp();
            w.custom_decided.clear();
        }
        const parts = w.parts.items();
        var p = parts.len;
        while (p > 0) {
            p -= 1;
            const part = &parts[p];
            const declarations = part.declared.declarationsOf(part.block);
            var i = declarations.len;
            while (i > 0) {
                i -= 1;
                const d = &declarations[i];
                if (d.important != part.important) continue;
                var property = d.property;
                if (only) |list| {
                    if (std.mem.indexOfScalar(properties.Id, list, property) == null) continue;
                } else if (properties.get(property).logical != null) {
                    property = physicalOf(property, writing, direction);
                }
                if (w.allowed) |allowed| {
                    if (!allowed.isSet(property)) continue;
                }
                const decision = &w.decisions[property];
                if (decision.stamp != w.stamp) decision.* = .{ .stamp = w.stamp };
                if (w.considered(decision, part, d.value)) {
                    decision.decided = true;
                    decision.part = @intCast(p);
                    decision.index = @intCast(i);
                    w.decided.set(property);
                }
            }
            if (customs) {
                const declared = part.declared.customsOf(part.block);
                var j = declared.len;
                while (j > 0) {
                    j -= 1;
                    const cd = &declared[j];
                    if (cd.important != part.important) continue;
                    const number = try w.numberOf(cd.name);
                    while (w.custom_decisions.len <= number) if (!w.custom_decisions.append(w.memory, .{})) return error.OutOfMemory;
                    const decision = &w.custom_decisions.items()[number];
                    if (decision.stamp != w.custom_stamp) decision.* = .{ .stamp = w.custom_stamp };
                    if (w.considered(decision, part, wideOfText(cd.value))) {
                        decision.decided = true;
                        decision.part = @intCast(p);
                        decision.index = @intCast(j);
                        if (!w.custom_decided.append(w.memory, number)) return error.OutOfMemory;
                    }
                }
            }
        }
    }

    fn nextStamp(w: *Walk) void {
        w.stamp +%= 1;
        if (w.stamp == 0) {
            for (w.decisions) |*d| d.* = .{};
            w.stamp = 1;
        }
    }

    fn nextCustomStamp(w: *Walk) void {
        w.custom_stamp +%= 1;
        if (w.custom_stamp == 0) {
            for (w.custom_decisions.items()) |*d| d.* = .{};
            w.custom_stamp = 1;
        }
    }

    /// Whether a declaration found walking down decides a property: true
    /// when it is the first that is not reverted away; a `revert` keyword
    /// decides nothing but what is passed over below it.
    fn considered(w: *const Walk, decision: *Decision, part: *const Part, value: anytype) bool {
        _ = w;
        if (decision.decided) return false;
        if (decision.skip_origin) |o| if (part.origin == o) return false;
        const class = classOf(part.origin, part.important, part.layer == attribute_layer);
        if (decision.skip_layer) |s| if (s.class == class and s.layer == part.layer) return false;
        if (decision.skip_rule) |r| if (r == part.rule) return false;
        const wide: ?properties.Wide = switch (@TypeOf(value)) {
            properties.Specified => switch (value) {
                .wide => |wide| wide,
                else => null,
            },
            else => value,
        };
        if (wide) |keyword| switch (keyword) {
            .revert => {
                decision.skip_origin = part.origin;
                return false;
            },
            .revert_layer => {
                decision.skip_layer = .{ .class = class, .layer = part.layer };
                return false;
            },
            .revert_rule => {
                decision.skip_rule = part.rule;
                return false;
            },
            else => {},
        };
        return true;
    }

    fn decisionOf(w: *const Walk, property: properties.Id) ?*const properties.Declaration {
        const decision = &w.decisions[property];
        if (decision.stamp != w.stamp or !decision.decided) return null;
        const part = &w.parts.items()[decision.part];
        return &part.declared.declarationsOf(part.block)[decision.index];
    }

    fn partOf(w: *const Walk, property: properties.Id) *const Part {
        return &w.parts.items()[w.decisions[property].part];
    }

    /// The style of the box an element's boxes go into, past a parent
    /// that is `display: contents` (CSS Display 3 §2.5): the nearest open
    /// element's above it that makes boxes. Null where that is the
    /// parent itself.
    fn layoutParentOf(w: *const Walk, parent_style: ?*const css.Style) ?*const css.Style {
        const ps = parent_style orelse return null;
        if (ps.box.display.box != .contents) return null;
        const levels = w.levels.items()[0..w.depth];
        var k = levels.len;
        while (k > 0) {
            k -= 1;
            if (levels[k].style == ps) break;
        } else return null;
        while (k > 0) {
            k -= 1;
            const s = levels[k].style orelse return null;
            if (s.box.display.box != .contents) return s;
        }
        return null;
    }

    /// The element the open element at `d` inherits from: the one
    /// above it; none for a shadow tree's top or the root.
    fn parentAt(w: *Walk, d: usize) ?*const element.Element {
        if (w.shadowAt(d)) |sh| if (sh.base == d) return null;
        return if (d > 0) w.levels.items()[d - 1].element else null;
    }

    /// The effective zoom of the parent of the open element at `d`: the
    /// level above it, or its shadow tree's host (1.33).
    fn parentZoomAt(w: *Walk, d: usize) f64 {
        if (w.shadowAt(d)) |sh| if (sh.base == d) return sh.host_zoom;
        return if (d > 0) w.levels.items()[d - 1].zoom else 1;
    }

    /// `style` unzoomed - its lengths divided by `zoom`, its effective
    /// zoom - in the walk's arena: what a child inherits and works its
    /// values out against (`computed.Context.parent_zoom`, 1.33). Made
    /// once for a style and a zoom while it is kept (`unzoomed`).
    fn unzoomedOf(w: *Walk, style: *const css.Style, zoom: f64) Error!*const css.Style {
        const h = (@intFromPtr(style) >> 4) ^ @as(usize, @truncate(@as(u64, @bitCast(zoom)) >> 32));
        const slot = &w.unzoomed[h % w.unzoomed.len];
        if (slot.style == style and slot.zoom == zoom) if (slot.copy) |copy| return copy;
        const context = computed.Context{ .memory = w.arena.memory(), .kept = &w.cascade.kept };
        const copy = try zoom_module.scaledStyle(&context, style, 1 / zoom);
        slot.* = .{ .style = style, .zoom = zoom, .copy = copy };
        return copy;
    }

    fn styleOf(w: *Walk, given: ?*const css.Element, kept: *const element.Element, parent: ?*const Level, matched: []const Matched, pseudo: u8) Error!?*const css.Style {
        w.asked_container = false;
        try w.gatherParts(given, matched, pseudo);
        // A pseudo-element that takes only some properties.
        w.allowed = allowedOf(pseudo);
        defer w.allowed = null;
        const parent_style: ?*const css.Style = if (parent) |p| p.style else null;
        // The document's root's: in a shadow tree too, as `rem` is the
        // document's (CSS Scoping 1).
        const root_style: ?*const css.Style = if (w.depth >= 2 or w.shadowAt(w.depth - 1) != null) w.root_style else null;
        var context = computed.Context{
            .memory = w.arena.memory(),
            .parent = parent_style,
            .layout_parent = w.layoutParentOf(parent_style),
            .root = root_style,
            .medium = w.cascade.settings.font_size,
            .monospace = w.cascade.settings.monospace_size,
            .quirks = w.cascade.settings.quirks,
            .viewport = .{ w.cascade.settings.width, w.cascade.settings.height },
            .font_hook = w.fontHook(),
            .dark = w.cascade.settings.dark,
            .palette = w.cascade.settings.palette,
            .kept = &w.cascade.kept,
            .fonts = &w.cascade.font_rules,
            .mathml = pseudo == 0 and std.mem.eql(u8, kept.namespace, element.mathml_namespace),
            .html_table = pseudo == 0 and std.mem.eql(u8, kept.namespace, element.html_namespace) and std.mem.eql(u8, kept.name, "table"),
            .parent_zoom = if (parent) |p| p.zoom else 1,
            .zoom_ignored = inSvg(kept, if (parent) |p| p.element else null),
            // The languages' scripts its fonts are measured in (1.37).
            .script = w.scriptOf(kept),
            .parent_script = if (parent) |p| w.scriptOf(p.element) else .none,
            .root_script = if (root_style != null) w.scriptOf(w.levels.items()[0].element) else .none,
        };
        if (pseudo == 0) {
            const e = w.open.items()[w.depth - 1];
            context.sibling_index = @floatFromInt(e.index);
            context.sibling_count = @floatFromInt(e.count);
        }
        if (w.depth > 0) w.queryContainers(pseudo, &context);
        const parent_customs: *const CustomMap = if (parent) |p| p.customs else &empty_customs;
        // Styled again for its starting style (1.17, `StyleOver`): what
        // its children take stays its own style's.
        const own_level = pseudo == 0 and !(if (given) |g| g.flags.starting_style and w.levels.items()[w.depth - 1].style != null else false);
        // The style worked out before from the same declarations and the
        // same of everything else it is worked out of: that one.
        var share: ?ShareKey = null;
        if (w.cascade.shortcuts and mayShare(given, pseudo) and !w.cue_parts and w.position_try == null) {
            share = shareKeyOf(&context, parent_customs, pseudo, w.asked_container);
            if (w.cascade.shared.find(&share.?, w.parts.items())) |hit| {
                if (own_level) w.levels.items()[w.depth - 1].customs = hit.customs;
                return hit.style;
            }
        }
        // The font hook watched: a style worked out with a font's measures
        // is not shared, as the font may be another once it is loaded.
        var hook = HookProbe{ .real = w.fontHook() };
        if (share != null and context.font_hook != null) context.font_hook = &hook.hook;
        // What it inherits and works its values out against unzoomed
        // (1.33): the parent's lengths divided by its effective zoom.
        if (context.parent_zoom != 1) if (parent_style) |ps| {
            context.parent = try w.unzoomedOf(ps, context.parent_zoom);
        };
        var b: computed.Builder = undefined;
        b.begin(&context);
        var customs: *const CustomMap = parent_customs;
        const style = try w.workOut(given, parent_customs, own_level, pseudo, &b, &customs);
        // Not one made with a custom property's name missed (`missed`,
        // 1.30): it is not answered, nor shared.
        if (share) |*key| {
            if (!w.missed and !hook.asked and !b.sibling_read and !runsAnimations(&b, pseudo)) try w.cascade.shared.put(w.cascade.tables, w.cascade.lock, w.arena.memory(), key, w.parts.items(), style, customs);
        }
        return style;
    }

    /// The rest of `styleOf`: the element's declarations decided and its
    /// values worked out into `b`, its custom properties put in `customs`.
    fn workOut(w: *Walk, given: ?*const css.Element, parent_customs: *const CustomMap, own_level: bool, pseudo: u8, b: *computed.Builder, customs: **const CustomMap) Error!?*const css.Style {
        // Custom properties first: every other value may name them.
        try w.decide(.horizontal_tb, .ltr, null, true);
        // ::before and ::after make a box only with content, which no
        // rule gives them here.
        if ((pseudo == before_code or pseudo == after_code) and !w.decided.isSet(content_id)) return null;
        customs.* = try w.customProperties(parent_customs, null);
        if (own_level) w.levels.items()[w.depth - 1].customs = customs.*;
        // The writing mode and direction, which the logical properties
        // are mapped by.
        try w.decide(.horizontal_tb, .ltr, &flow, false);
        for (flow) |property| try w.computeOne(b, property, customs.*);
        try w.decide(b.text.writing_mode, b.text.direction, null, false);
        for (early) |property| {
            try w.computeOne(b, property, customs.*);
            // The size a family of `monospace` alone takes, before the
            // line height and the units of the rest are worked out.
            if (property == properties.id("font-size")) b.settleFontSize();
        }
        // Its effective zoom, `zoom` inherited or initial too (1.33).
        b.settleZoom();
        // The registered properties the element declares computed as
        // their syntaxes say, now that its font and colour are known, and
        // those that name them put together again: what the rest of its
        // values and its children take.
        if (customs.* != parent_customs and w.declaresRegistered()) {
            customs.* = try w.customProperties(parent_customs, b);
            if (own_level) w.levels.items()[w.depth - 1].customs = customs.*;
        }
        // The rest in the order of their ids: those no declaration
        // decides keep their defaults.
        var late = w.decided.iterator(.{});
        while (late.next()) |i| {
            if (early_set.isSet(i)) continue;
            const property: properties.Id = @intCast(i);
            if (computed.slotOf(property) == null) continue;
            try w.computeOne(b, property, customs.*);
        }
        // An option of `position-try-fallbacks` (1.42): its area in place
        // of the element's own, its tactics flipping the values.
        if (w.position_try) |t| {
            if (t.area.first != .none) b.position.position_area = t.area;
            try anchors.applyFlip(b, t.flip);
        }
        // Its animations and transitions at its time (1.17).
        if (pseudo == 0) if (given) |g| try w.animate(b, g, customs.*);
        try b.finish();
        // Its lengths zoomed, as the layout takes them (1.33).
        b.settleZoom();
        try zoom_module.zoomBuilder(b);
        // A size container's size asked by a rule's condition.
        if (w.asked_container) b.containment.queried = true;
        if (pseudo == before_code or pseudo == after_code) {
            // ::before and ::after make a box only with content.
            if (b.generated.content != .list) return null;
        }
        return try w.keepStyle(b, try w.customGroup(customs.*));
    }

    /// One longhand's winning declaration applied to the builder; with
    /// none, its default is already there (inherited or initial).
    fn computeOne(w: *Walk, b: *computed.Builder, property: properties.Id, customs: *const CustomMap) Error!void {
        const declaration = w.decisionOf(property) orelse return;
        try w.applySpecified(b, property, w.partOf(property).declared, declaration.value, customs);
    }

    /// A declared value applied to the builder.
    fn applySpecified(w: *Walk, b: *computed.Builder, property: properties.Id, declared: *const sheet_module.Declared, value: properties.Specified, customs: *const CustomMap) Error!void {
        const inherited = properties.get(property).inherited;
        switch (value) {
            .matches => |run| try b.apply(property, .{
                .values = &declared.values,
                .store = &declared.store,
                .matches = declared.store.matches.items()[run.start..][0..run.count],
                .address = addressOf(declared),
            }),
            .initial => b.reset(property),
            .wide => |wide| switch (wide) {
                .inherit => b.inherit(property),
                .initial => b.reset(property),
                // unset, and a revert that found nothing below it.
                else => if (inherited) b.inherit(property) else b.reset(property),
            },
            .pending => |pending| try w.computePending(b, property, declared, pending, customs),
        }
    }

    /// A value with var() in it: the custom properties put in, read as
    /// the property it was written for, and applied; invalid at
    /// computed-value time when it is no value, and then unset.
    fn computePending(w: *Walk, b: *computed.Builder, property: properties.Id, declared: *const sheet_module.Declared, pending: anytype, customs: *const CustomMap) Error!void {
        const inherited = properties.get(property).inherited;
        const text = declared.textOf(.{ .start = pending.start, .end = pending.end });
        const read = try w.substitutedOf(text, pending.from, pending.unitless, customs);
        if (read.valid) {
            for (read.out.items()) |d| {
                if (d.property != property and !(properties.get(d.property).logical != null and physicalOf(d.property, b.text.writing_mode, b.text.direction) == property)) continue;
                switch (d.value) {
                    .matches => |run| {
                        return b.apply(property, .{ .values = &read.values, .store = &read.store, .matches = read.store.matches.items()[run.start..][0..run.count], .address = addressOf(declared) });
                    },
                    .initial => return b.reset(property),
                    .wide => |wide| return switch (wide) {
                        .inherit => b.inherit(property),
                        .initial => b.reset(property),
                        else => if (inherited) b.inherit(property) else b.reset(property),
                    },
                    .pending => break,
                }
            }
        }
        if (inherited) b.inherit(property) else b.reset(property);
    }

    /// The value `text`, written for the property `from`, with the custom
    /// properties `customs` put in and read: as it was read last for the
    /// same, else read again. A shorthand's is read once for all its
    /// longhands, and a rule's once for the elements that have the same
    /// custom properties.
    fn substitutedOf(w: *Walk, text: []const u8, from: properties.Id, unitless: bool, customs: *const CustomMap) Error!*const Substituted {
        const m = w.memory;
        if (w.substitutions.len == 0) {
            w.substitutions = m.alloc(?*Substituted, substitution_slots) orelse return error.OutOfMemory;
            @memset(w.substitutions, null);
        }
        var hasher = std.hash.Wyhash.init(@intFromPtr(customs));
        hasher.update(text);
        hasher.update(std.mem.asBytes(&from));
        hasher.update(&.{@intFromBool(unitless)});
        const at = &w.substitutions[@as(usize, @truncate(hasher.final())) & (substitution_slots - 1)];
        const slot = at.* orelse made: {
            const made = m.create(Substituted) orelse return error.OutOfMemory;
            made.* = .{};
            at.* = made;
            break :made made;
        };
        if (slot.customs == customs and slot.from == from and slot.unitless == unitless and std.mem.eql(u8, slot.written, text)) {
            return slot;
        }
        slot.clear(m);
        errdefer slot.clear(m);
        w.text.clear();
        var resolver = MapResolver{ .walk = w, .map = customs };
        const ok = try custom.substitute(m, text, resolver.resolver(), &w.text, 0);
        slot.written = m.alloc(u8, text.len) orelse return error.OutOfMemory;
        @memcpy(slot.written, text);
        if (ok) {
            slot.text = m.alloc(u8, w.text.len) orelse return error.OutOfMemory;
            @memcpy(slot.text, w.text.items());
            slot.values = try syntax.read(m, slot.text, .{});
            slot.valid = try properties.parseWith(m, &slot.values, &slot.store, from, slot.values.all(), false, &slot.out, .{ .unitless = unitless });
        }
        slot.from = from;
        slot.unitless = unitless;
        slot.customs = customs;
        return slot;
    }

    /// Every value `substitutedOf` keeps given back.
    fn forgetSubstitutions(w: *Walk) void {
        for (w.substitutions) |*at| if (at.*) |slot| {
            slot.clear(w.memory);
            w.memory.destroy(Substituted, slot);
            at.* = null;
        };
    }

    /// The element's animations at the times `css.Element` gives, and its
    /// transitions at its time, put over its values (CSS Animations 1 §4,
    /// CSS Transitions 1 §3): each animation over those before it, the
    /// transitions over them all (CSS Cascade 5 §6.1's origins).
    fn animate(w: *Walk, b: *computed.Builder, given: *const css.Element, customs: *const CustomMap) Error!void {
        const a = &b.animations;
        var named = false;
        for (0..a.name_count) |k| {
            if (a.names.?[k] != null) named = true;
        }
        const set = transitions.setOf(given.transitions);
        const transitioning = if (set) |s| s.list.len > 0 else false;
        if (!transitioning and !named) return;
        const m = w.memory;
        // The values worked out, `currentcolor` as well, are what is mixed.
        const work = m.create(computed.Builder) orelse return error.OutOfMemory;
        defer m.destroy(computed.Builder, work);
        work.* = b.*;
        try work.finish();
        var animated = Allowed.initEmpty();
        // The transitions whose end is still the value: held against the
        // values zoomed, as the styles they were taken from keep them
        // (1.33).
        var zoomed: ?*computed.Builder = null;
        defer if (zoomed) |z| m.destroy(computed.Builder, z);
        if (transitioning) {
            work.settleZoom();
            if (work.zoom != 1) {
                const z = m.create(computed.Builder) orelse return error.OutOfMemory;
                z.* = work.*;
                zoomed = z;
                try zoom_module.zoomBuilder(z);
            }
        }
        if (set) |s| for (s.list.items()) |t| {
            const seen = zoomed orelse work;
            t.applied = if (interpolate.valueOf(seen, t.property)) |v| interpolate.same(t.property, v, t.to.value()) else false;
        };
        // The tree of the declaration that names them: its `@keyframes`
        // (row 19).
        const name_id = properties.id("animation-name");
        const tree_of: u32 = if (w.decisionOf(name_id) != null) w.partOf(name_id).tree else w.levels.items()[w.depth - 1].tree;
        if (named) for (0..a.name_count) |k| {
            const name = a.names.?[k] orelse continue;
            // One without a time has just begun.
            const time = if (k < given.animation_time_count) given.animation_times.?[k] else 0;
            if (std.math.isNan(time)) continue;
            const found = w.cascade.keyframesOf(std.mem.span(name), tree_of) orelse continue;
            const timing = animations.timingOf(a, k);
            const progress = animations.progressOf(timing, time) orelse continue;
            try w.runKeyframes(b, work, found, timing, progress, customs, &animated);
        };
        if (set) |s| for (s.list.items()) |t| {
            if (!t.applied) continue;
            const p = transitions.progressOf(t, given.time) orelse continue;
            _ = try interpolate.mix(work, t.property, t.from.value(), t.to.value(), p, true);
            // Mixed of zoomed values: unzoomed, as the rest is (1.33).
            if (zoomed != null) try zoom_module.scaleProperty(work, t.property, 1 / work.zoom);
            animated.set(t.property);
        };
        var it = animated.iterator(.{});
        while (it.next()) |i| interpolate.copySlot(b, work, @intCast(i));
    }

    /// One animation's keyframes at `progress`, mixed into `work` for
    /// each property they give (CSS Animations 1 §3): between the two
    /// keyframes on either side that give it, a keyframe at 0% and at
    /// 100% that does not taken as the value beneath.
    fn runKeyframes(w: *Walk, b: *const computed.Builder, work: *computed.Builder, found: Keyframes, timing: animations.Timing, progress: f64, customs: *const CustomMap, animated: *Allowed) Error!void {
        const m = w.memory;
        const declared = &found.sheet.declared;
        const all = found.sheet.keyframe_list.items()[found.rule.first..][0..found.rule.count];
        // A view timeline's named ranges are not placed yet: those
        // keyframes are left out.
        var frames: List(sheet_module.Keyframe) = .{};
        defer frames.deinit(m);
        for (all) |f| if (f.range == .normal) {
            if (!frames.append(m, f)) return error.OutOfMemory;
        };
        const list = frames.items();
        if (list.len == 0) return;
        // In order of their offsets, those of one offset as written.
        std.sort.insertion(sheet_module.Keyframe, list, {}, struct {
            fn less(_: void, x: sheet_module.Keyframe, y: sheet_module.Keyframe) bool {
                return x.offset < y.offset;
            }
        }.less);
        // What each gives, and its values once worked out, made when
        // first needed.
        const gives = m.alloc(Allowed, list.len) orelse return error.OutOfMemory;
        defer m.free(Allowed, gives);
        const built = m.alloc(?*computed.Builder, list.len) orelse return error.OutOfMemory;
        @memset(built, null);
        defer {
            for (built) |kb| if (kb) |x| m.destroy(computed.Builder, x);
            m.free(?*computed.Builder, built);
        }
        var any = Allowed.initEmpty();
        for (list, gives) |f, *g| {
            g.* = Allowed.initEmpty();
            for (declared.declarationsOf(f.block)) |d| {
                const property = physicalOf(d.property, b.text.writing_mode, b.text.direction);
                if (interpolate.animatable(property)) g.set(property);
            }
            any.setUnion(g.*);
        }
        const timing_function = properties.id("animation-timing-function");
        // A keyframe's `font-size: math` shown: worked out again once
        // `math-depth` is mixed, as Blink applies it after (1.26).
        var size_math = false;
        defer if (size_math) work.mathFontSize();
        var it = any.iterator(.{});
        while (it.next()) |i| {
            const property: properties.Id = @intCast(i);
            // The keyframes on either side, -1 for the value beneath.
            var before: isize = -1;
            var before_offset: f64 = 0;
            var after: isize = -1;
            var after_offset: f64 = 1;
            for (list, gives, 0..) |f, g, n| {
                if (!g.isSet(property)) continue;
                const offset: f64 = f.offset;
                if (offset <= progress) {
                    before = @intCast(n);
                    before_offset = offset;
                } else {
                    after = @intCast(n);
                    after_offset = offset;
                    break;
                }
            }
            // At a keyframe of 100%, its value.
            if (after < 0 and before >= 0 and before_offset >= 1) {
                after = before;
                after_offset = before_offset;
            }
            const span = after_offset - before_offset;
            const local = if (span <= 0) 1 else (progress - before_offset) / span;
            // The keyframe's own easing, else the animation's.
            var easing = timing.easing;
            if (before >= 0) {
                const kb = try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs);
                if (keyframeGives(declared, list[@intCast(before)], timing_function) and kb.animations.easing_count > 0) easing = kb.animations.easings.?[0];
            }
            // `animation-composition`: each keyframe's value put over the
            // value beneath (CSS Animations 2 §3.8, Web Animations 1
            // §5.4.4); a keyframe missing is the value beneath itself.
            if (timing.composition != .replace) {
                const beneath = interpolate.valueOf(work, property) orelse continue;
                if (before >= 0) try interpolate.compose(try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs), property, beneath, timing.composition == .accumulate);
                if (after >= 0 and after != before) try interpolate.compose(try w.keyframeBuilder(b, declared, list, built, @intCast(after), customs), property, beneath, timing.composition == .accumulate);
            }
            const x = if (before >= 0) interpolate.valueOf(try w.keyframeBuilder(b, declared, list, built, @intCast(before), customs), property) else interpolate.valueOf(work, property);
            const y = if (after >= 0) interpolate.valueOf(try w.keyframeBuilder(b, declared, list, built, @intCast(after), customs), property) else interpolate.valueOf(work, property);
            const p = animations.ease(easing, local);
            if (keyframeMixes(declared, list, before, property) and keyframeMixes(declared, list, after, property)) {
                _ = try interpolate.mixByType(work, property, x orelse continue, y orelse continue, p, false);
            } else {
                // Flipped half way.
                _ = try interpolate.mix(work, property, x orelse continue, y orelse continue, if (p < 0.5) 0 else 1, false);
                const shown = if (p < 0.5) before else after;
                if (property == properties.id("font-size") and shown >= 0 and !keyframeMixes(declared, list, shown, property)) size_math = true;
            }
            animated.set(property);
        }
    }

    /// A keyframe's values: the element's, its declarations put over them
    /// - those of the font first, which the others' units take -, and
    /// worked out.
    fn keyframeBuilder(w: *Walk, b: *const computed.Builder, declared: *const sheet_module.Declared, list: []const sheet_module.Keyframe, built: []?*computed.Builder, n: usize, customs: *const CustomMap) Error!*computed.Builder {
        if (built[n]) |kb| return kb;
        const kb = w.memory.create(computed.Builder) orelse return error.OutOfMemory;
        kb.* = b.*;
        built[n] = kb;
        const declarations = declared.declarationsOf(list[n].block);
        // The early ones in their order (`math-depth` before `font-size`),
        // then the rest as written.
        for (early) |first| {
            for (declarations) |d| {
                if (physicalOf(d.property, kb.text.writing_mode, kb.text.direction) != first) continue;
                if (!interpolate.animatable(first)) continue;
                try w.applySpecified(kb, first, declared, d.value, customs);
                if (first == properties.id("font-size")) kb.settleFontSize();
            }
        }
        for (declarations) |d| {
            const property = physicalOf(d.property, kb.text.writing_mode, kb.text.direction);
            if (early_set.isSet(property)) continue;
            if (!interpolate.animatable(property) and property != properties.id("animation-timing-function")) continue;
            try w.applySpecified(kb, property, declared, d.value, customs);
        }
        try kb.finish();
        return kb;
    }

    /// The element's custom properties: its parent's, with those it
    /// declares put over them and worked out.
    fn customProperties(w: *Walk, parent: *const CustomMap, builder: ?*computed.Builder) Error!*const CustomMap {
        const values_memory = w.arena.memory();
        // Whether the parent has a registered one that does not inherit.
        const resets = for (w.cascade.index.not_inherited.items()) |number| {
            if (parent.find(number) != null) break true;
        } else false;
        if (w.custom_decided.len == 0 and !resets) return parent;
        // Worked out before of the same parent's map and the same
        // declarations, as an element is styled again: that map. Not
        // with the builder, whose element's font and colour the
        // registered properties compute by.
        const keyed = builder == null;
        const h = if (keyed) try w.ownKey(parent) else 0;
        if (keyed and w.cascade.shortcuts) if (w.cascade.custom_maps.find(h, parent, w.own_key.items())) |map| {
            // While several walks style, a map is kept once its group is
            // made (`keepGroup`); one kept before without - its
            // element's `::before` that made no box, or one whose
            // registered properties were worked out again - is not
            // taken, as its group would be made in place while others
            // read it.
            if (w.cascade.lock == null or map.group != null) return map;
        };
        const kept_own: []const OwnCustom = if (keyed) try w.keepOwn() else &.{};
        // The element's own, in the order of their numbers, each worked
        // out: var() put in, cycles found. What they name and the element
        // does not declare is its parent's.
        const own = w.custom_decided.items();
        w.memory.sort(u32, own, {}, struct {
            fn less(_: void, a: u32, b: u32) bool {
                return a < b;
            }
        }.less);
        var list: List(Pending) = .{};
        defer list.deinit(w.memory);
        if (!list.reserve(w.memory, own.len)) return error.OutOfMemory;
        for (own) |number| w.ownCustom(&list, parent, number);
        var work = CustomWork{ .walk = w, .list = list.items(), .parent = parent, .builder = builder };
        for (0..list.len) |i| _ = try work.resolve(@intCast(i), 0);
        // The parent's, those that do not inherit left off, and the
        // element's own over them, the invalid ones left off.
        const merged = &w.map_entries;
        merged.clear();
        const mine = list.items();
        // A few entries over the parent's, or its base's, where none is
        // left off: those alone, over the base's (`CustomMap.base`).
        const base: ?*const CustomMap = if (!w.cascade.shortcuts) null else parent.base orelse (if (parent.entries.len > 0) parent else null);
        const differs = for (mine) |p| {
            if (p.state != .done) break false;
        } else !resets and mine.len <= most_differing and (parent.base == null or parent.entries.len + mine.len <= most_differing * 2);
        if (base != null and differs) {
            // Those of the parent's own that differ from the base, and
            // the element's own over them.
            if (!merged.reserve(w.memory, (if (parent.base != null) parent.entries.len else 0) + mine.len)) return error.OutOfMemory;
            const theirs: []const CustomEntry = if (parent.base != null) parent.entries else &.{};
            var k: usize = 0;
            for (theirs) |e| {
                while (k < mine.len and mine[k].number < e.number) : (k += 1) ownEntry(merged, mine[k]);
                if (k < mine.len and mine[k].number == e.number) {
                    ownEntry(merged, mine[k]);
                    k += 1;
                    continue;
                }
                merged.room[merged.len] = e;
                merged.len += 1;
            }
            while (k < mine.len) : (k += 1) ownEntry(merged, mine[k]);
            if (merged.len <= most_differing) {
                const entries = values_memory.alloc(CustomEntry, merged.len) orelse return error.OutOfMemory;
                @memcpy(entries, merged.items());
                const map = values_memory.create(CustomMap) orelse return error.OutOfMemory;
                map.* = .{ .entries = entries, .base = base };
                if (keyed) {
                    map.parent = parent;
                    map.own = kept_own;
                    map.key_hash = h;
                    if (w.cascade.lock == null) try w.cascade.custom_maps.put(w.cascade.tables, null, map);
                }
                return map;
            }
            merged.clear();
        }
        if (!merged.reserve(w.memory, parent.count() + mine.len)) return error.OutOfMemory;
        const sift = w.cascade.index.not_inherited.len > 0;
        var k: usize = 0;
        var theirs = parent.iterator();
        while (theirs.next()) |e| {
            while (k < mine.len and mine[k].number < e.number) : (k += 1) ownEntry(merged, mine[k]);
            if (k < mine.len and mine[k].number == e.number) {
                ownEntry(merged, mine[k]);
                k += 1;
                continue;
            }
            if (sift) if (w.cascade.registeredOf(e.number)) |r| if (!r.registration.inherits) continue;
            merged.room[merged.len] = e.*;
            merged.len += 1;
        }
        while (k < mine.len) : (k += 1) ownEntry(merged, mine[k]);
        const entries = values_memory.alloc(CustomEntry, merged.len) orelse return error.OutOfMemory;
        @memcpy(entries, merged.items());
        const map = values_memory.create(CustomMap) orelse return error.OutOfMemory;
        map.* = .{ .entries = entries };
        if (keyed) {
            map.parent = parent;
            map.own = kept_own;
            map.key_hash = h;
            if (w.cascade.lock == null) try w.cascade.custom_maps.put(w.cascade.tables, null, map);
        }
        return map;
    }

    /// The declarations that decide the element's custom properties, in
    /// the order `decide` found them, put in `own_key`, and their hash
    /// with the parent's map: a declaration in a sheet hashed by where
    /// its text is, one of the style attribute or the hints by its text.
    fn ownKey(w: *Walk, parent: *const CustomMap) Error!u64 {
        w.own_key.clear();
        if (!w.own_key.reserve(w.memory, w.custom_decided.len)) return error.OutOfMemory;
        const parts = w.parts.items();
        const decisions = w.custom_decisions.items();
        var h = CustomMaps.mix(@intFromPtr(parent), w.custom_decided.len);
        for (w.custom_decided.items()) |number| {
            const d = decisions[number];
            const part = &parts[d.part];
            const text = part.declared.customsOf(part.block)[d.index].value;
            w.own_key.room[w.own_key.len] = .{ .number = number, .len = @intCast(text.len), .text = text.ptr };
            w.own_key.len += 1;
            h = CustomMaps.mix(h, @as(u64, number) << 32 | text.len);
            h = CustomMaps.mix(h, if (inSheet(part)) @intFromPtr(text.ptr) else std.hash.Wyhash.hash(0, text));
        }
        return h;
    }

    /// `own_key` kept with a map: the texts of the declarations not in a
    /// sheet copied.
    fn keepOwn(w: *Walk) Error![]const OwnCustom {
        const values = w.arena.memory();
        const kept = values.alloc(OwnCustom, w.own_key.len) orelse return error.OutOfMemory;
        @memcpy(kept, w.own_key.items());
        const parts = w.parts.items();
        const decisions = w.custom_decisions.items();
        for (kept, w.custom_decided.items()) |*o, number| {
            if (inSheet(&parts[decisions[number].part])) continue;
            const copy = values.alloc(u8, o.len) orelse return error.OutOfMemory;
            @memcpy(copy, o.text[0..o.len]);
            o.text = copy.ptr;
        }
        return kept;
    }

    /// Whether the element declares a registered custom property: the
    /// others' values are the same once its font and colour are known.
    fn declaresRegistered(w: *const Walk) bool {
        if (w.cascade.index.registered.len == 0) return false;
        for (w.custom_decided.items()) |number| {
            if (w.cascade.registeredOf(number) != null) return true;
        }
        return false;
    }

    /// The custom property the element declares, `number`, put at the end
    /// of `list` (whose room it has) as it is declared: a CSS-wide
    /// keyword taken at once, the parent's value or none.
    fn ownCustom(w: *Walk, list: *List(Pending), parent: *const CustomMap, number: u32) void {
        const d = w.custom_decisions.items()[number];
        const part = &w.parts.items()[d.part];
        const text = custom.trim(part.declared.customsOf(part.block)[d.index].value);
        const wide = wideOfText(text) orelse {
            list.room[list.len] = .{ .number = number, .value = .{ .text = text }, .state = .pending };
            list.len += 1;
            return;
        };
        const inherit = switch (wide) {
            .inherit => true,
            .initial => false,
            else => if (w.cascade.registeredOf(number)) |r| r.registration.inherits else true,
        };
        // Inherited or initial: none where neither has a value, over
        // the parent's.
        const value = (if (inherit) parent.find(number) else null) orelse {
            list.room[list.len] = .{ .number = number, .value = .{ .text = "" }, .state = .absent };
            list.len += 1;
            return;
        };
        list.room[list.len] = .{ .number = number, .value = value, .state = .done };
        list.len += 1;
    }

    /// The groups kept once, and the style of them.
    fn keepStyle(w: *Walk, b: *const computed.Builder, custom_group: *const css.Custom) Error!*const css.Style {
        const table = w.cascade.tables;
        const lock = w.cascade.lock;
        const values = w.arena.memory();
        const style = css.Style{
            .font = try w.cascade.groups.font.intern(table, lock, values, &w.lasts.font, &b.font),
            .text = try w.cascade.groups.text.intern(table, lock, values, &w.lasts.text, &b.text),
            .list = try w.cascade.groups.list.intern(table, lock, values, &w.lasts.list, &b.list),
            .painting = try w.cascade.groups.painting.intern(table, lock, values, &w.lasts.painting, &b.painting),
            .box = try w.cascade.groups.box.intern(table, lock, values, &w.lasts.box, &b.box),
            .edges = try w.cascade.groups.edges.intern(table, lock, values, &w.lasts.edges, &b.edges),
            .position = try w.cascade.groups.position.intern(table, lock, values, &w.lasts.position, &b.position),
            .background = try w.cascade.groups.background.intern(table, lock, values, &w.lasts.background, &b.background),
            .shape = try w.cascade.groups.shape.intern(table, lock, values, &w.lasts.shape, &b.shape),
            .generated = try w.cascade.groups.generated.intern(table, lock, values, &w.lasts.generated, &b.generated),
            .custom = custom_group,
            .layout = try w.cascade.groups.layout.intern(table, lock, values, &w.lasts.layout, &b.layout),
            .effects = try w.cascade.groups.effects.intern(table, lock, values, &w.lasts.effects, &b.effects),
            .grid = try w.cascade.groups.grid.intern(table, lock, values, &w.lasts.grid, &b.grid),
            .ui = try w.cascade.groups.ui.intern(table, lock, values, &w.lasts.ui, &b.ui),
            .containment = try w.cascade.groups.containment.intern(table, lock, values, &w.lasts.containment, &b.containment),
            .columns = try w.cascade.groups.columns.intern(table, lock, values, &w.lasts.columns, &b.columns),
            .animations = try w.cascade.groups.animations.intern(table, lock, values, &w.lasts.animations, &b.animations),
            .gaps = try w.cascade.groups.gaps.intern(table, lock, values, &w.lasts.gaps, &b.gaps),
        };
        return w.cascade.groups.style.intern(table, lock, values, &w.lasts.style, &style);
    }

    /// The custom properties as a style holds them: the map's, and the
    /// initial value of each registered property it has not, in the
    /// order of their names; kept once, and made once for each map and
    /// for the maps with the same entries.
    fn customGroup(w: *Walk, map: *const CustomMap) Error!*const css.Custom {
        const empty = map == &empty_customs;
        if (empty) {
            if (w.cascade.empty_group) |g| return g;
        } else if (map.group) |g| return g;
        // A map with the entries of one made before, as an element is
        // styled again: that one's group.
        const h = CustomGroups.hashOf(map);
        if (!empty) if (w.cascade.custom_groups.find(h, map)) |g| {
            @constCast(map).group = g;
            try w.keepMap(map);
            return g;
        };
        const m = w.memory;
        const values = w.arena.memory();
        const strings = &w.cascade.kept.strings;
        const sorted = &w.group_sorted;
        sorted.clear();
        // A map that differs from its base in a few entries, the base's
        // group made: that group's properties, those entries put in.
        if (map.base) |base| if (base.group) |base_group| {
            const n = base_group.count;
            if (!sorted.reserve(m, n + map.entries.len)) return error.OutOfMemory;
            if (n > 0) @memcpy(sorted.room[0..n], base_group.properties.?[0..n]);
            sorted.len = n;
            for (@constCast(map.entries)) |*e| {
                if (!e.kept) {
                    const text = try strings.intern(w.cascade.kept.table, w.cascade.lock, values, e.value.text);
                    e.value.text = text[0..e.value.text.len];
                    e.kept = true;
                }
                const property = css.CustomProperty{ .name = try w.keptName(e.number), .value = @ptrCast(e.value.text.ptr) };
                // Its place among the names, in the order of their text.
                const items = sorted.items();
                var low: usize = 0;
                var high = items.len;
                const same = while (low < high) {
                    const mid = (low + high) / 2;
                    const order = if (items[mid].name == property.name) .eq else std.mem.orderZ(u8, items[mid].name, property.name);
                    switch (order) {
                        .eq => {
                            low = mid;
                            break true;
                        },
                        .lt => low = mid + 1,
                        .gt => high = mid,
                    }
                } else false;
                if (same) {
                    items[low].value = property.value;
                } else {
                    sorted.len += 1;
                    const all = sorted.items();
                    std.mem.copyBackwards(css.CustomProperty, all[low + 1 ..], all[low .. all.len - 1]);
                    all[low] = property;
                }
            }
            return w.keepGroup(map, h, sorted.items());
        };
        try w.cascade.rankNames();
        const ranks = w.cascade.name_ranks.items();
        const list = &w.group_ranked;
        list.clear();
        if (!list.reserve(m, map.count())) return error.OutOfMemory;
        // The map's entries take the texts kept, for its children's, which
        // are copied from them.
        var entries = map.iterator();
        while (entries.next()) |entry| {
            const e = @constCast(entry);
            if (!e.kept) {
                const text = try strings.intern(w.cascade.kept.table, w.cascade.lock, values, e.value.text);
                e.value.text = text[0..e.value.text.len];
                e.kept = true;
            }
            const value: [*:0]const u8 = @ptrCast(e.value.text.ptr);
            list.room[list.len] = .{ .rank = ranks[e.number], .property = .{ .name = try w.keptName(e.number), .value = value } };
            list.len += 1;
        }
        for (w.cascade.index.registered.items(), 0..) |r, n| {
            if (r == null or map.find(@intCast(n)) != null) continue;
            const initial = (try w.initialOf(@intCast(n))) orelse continue;
            const value = try strings.intern(w.cascade.kept.table, w.cascade.lock, values, initial.text);
            if (!list.append(m, .{ .rank = ranks[n], .property = .{ .name = try w.keptName(@intCast(n)), .value = value } })) return error.OutOfMemory;
        }
        // In the order of their names, by their places among all the
        // names: each put in its place where they are many, sorted where
        // they are few.
        if (!sorted.reserve(m, list.len)) return error.OutOfMemory;
        if (list.len * 16 >= ranks.len) {
            while (w.group_slots.len < ranks.len) if (!w.group_slots.append(m, 0)) return error.OutOfMemory;
            const slots = w.group_slots.items();
            for (list.items(), 0..) |e, i| slots[e.rank] = @intCast(i + 1);
            for (slots) |*slot| if (slot.* != 0) {
                _ = sorted.append(m, list.items()[slot.* - 1].property);
                slot.* = 0;
            };
        } else {
            m.sort(Ranked, list.items(), {}, struct {
                fn less(_: void, a: Ranked, b: Ranked) bool {
                    return a.rank < b.rank;
                }
            }.less);
            for (list.items()) |e| _ = sorted.append(m, e.property);
        }
        return w.keepGroup(map, h, sorted.items());
    }

    /// A map's group made of its properties in order, kept with it.
    fn keepGroup(w: *Walk, map: *const CustomMap, h: u64, in_order: []const css.CustomProperty) Error!*const css.Custom {
        const values = w.arena.memory();
        const items = try w.cascade.kept.listOf(css.CustomProperty).intern(w.cascade.kept.table, w.cascade.lock, values, in_order);
        const group = try w.cascade.groups.custom.intern(w.cascade.tables, w.cascade.lock, values, &w.lasts.custom, &.{
            .count = @intCast(items.len),
            .properties = if (items.len == 0) null else items.ptr,
        });
        // Not kept where a custom property's name was missed (`missed`,
        // 1.30): made of names not numbered, no other element takes it.
        if (w.missed) return group;
        if (map == &empty_customs) {
            w.cascade.empty_group = group;
        } else {
            @constCast(map).group = group;
            try w.cascade.custom_groups.put(w.cascade.tables, w.cascade.lock, h, map);
            try w.keepMap(map);
        }
        return group;
    }

    /// A map whose group is made now kept to be taken again, while
    /// several walks style: then only now, whole, as no task writes it
    /// any more (`customProperties`).
    fn keepMap(w: *Walk, map: *const CustomMap) Error!void {
        if (w.cascade.lock == null or map.parent == null) return;
        try w.cascade.custom_maps.put(w.cascade.tables, w.cascade.lock, map);
    }

    /// A custom property's name as the styles keep it.
    fn keptName(w: *Walk, number: u32) Error![*:0]const u8 {
        if (w.cascade.lock != null and number >= w.cascade.kept_names.len) {
            // Kept before several walks style (`Ahead.freeze`).
            w.missed = true;
            return "";
        }
        while (w.cascade.kept_names.len <= number) if (!w.cascade.kept_names.append(w.memory, null)) return error.OutOfMemory;
        const slot = &w.cascade.kept_names.items()[number];
        if (slot.*) |name| return name;
        const name = try w.cascade.kept.strings.intern(w.cascade.kept.table, w.cascade.lock, w.arena.memory(), w.cascade.names.nameOf(number));
        slot.* = name;
        return name;
    }

    /// A registered property's initial value as it computes: the same on
    /// every element, as it may need nothing of one, so worked out once.
    fn initialOf(w: *Walk, number: u32) Error!?custom.Value {
        const r = w.cascade.registeredOf(number) orelse return null;
        const initial = r.initial orelse return null;
        if (r.registration.syntax.universal) return initial;
        if (number < w.cascade.initials.len) if (w.cascade.initials.items()[number]) |v| return v;
        if (w.cascade.lock != null) {
            // Worked out before several walks style (`Ahead.freeze`).
            w.missed = true;
            return initial;
        }
        var context = computed.Context{
            .memory = w.arena.memory(),
            .medium = w.cascade.settings.font_size,
            .monospace = w.cascade.settings.monospace_size,
            .quirks = w.cascade.settings.quirks,
            .viewport = .{ w.cascade.settings.width, w.cascade.settings.height },
            .dark = w.cascade.settings.dark,
            .palette = w.cascade.settings.palette,
            .kept = &w.cascade.kept,
        };
        var b: computed.Builder = undefined;
        b.begin(&context);
        const text = (try w.registeredValue(r.registration, initial.text, &b)) orelse initial.text;
        const value = try custom.valueOf(w.memory, text);
        while (w.cascade.initials.len <= number) if (!w.cascade.initials.append(w.memory, null)) return error.OutOfMemory;
        w.cascade.initials.items()[number] = value;
        return value;
    }

    /// A registered property's value: null when its syntax does not take
    /// it; with an element's builder, as the syntax computes it (kept
    /// with the styles), else as it is.
    fn registeredValue(w: *Walk, registration: *const custom.Registration, text: []const u8, builder: ?*computed.Builder) Error!?[]const u8 {
        if (registration.syntax.universal) return text;
        const m = w.memory;
        var values = try syntax.read(m, text, .{});
        defer values.deinit(m);
        var store: grammar.Store = .{};
        defer store.deinit(m);
        if (!try custom.matchesSyntax(m, &registration.syntax, &values, values.all(), &store, properties.grammars)) return null;
        const b = builder orelse return text;
        const source = computed.Source{ .values = &values, .store = &store, .matches = store.matches.items() };
        // Written into the styles' memory, a larger piece tried while it
        // does not fit.
        var size = text.len * 4 + 64;
        while (true) : (size *= 2) {
            const buffer = w.arena.memory().alloc(u8, size) orelse return error.OutOfMemory;
            var out = std.Io.Writer.fixed(buffer);
            computed.registeredText(b, source, &out) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.WriteFailed => {
                    if (size > 1 << 20) return text;
                    continue;
                },
            };
            return out.buffered();
        }
    }

    /// A pseudo-element of the element entered last; null when it makes
    /// none.
    pub fn stylePseudo(w: *Walk, pseudo: css.Pseudo) Error!?*const css.Style {
        if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
        const level = &w.levels.items()[w.depth - 1];
        const code: u8 = @intCast(@intFromEnum(pseudo) + 1);
        // A cue's root with a track's sheets attached (1.33) is styled
        // here: what was styled ahead knew none.
        if (level.answer) |a| if (w.last_given != null and a.knows(code) and !(code == cue_code and w.cueSheetsHere())) {
            const answered = a.pseudoOf(code);
            if (!w.cascade.ahead.check) return answered;
            const fresh = try w.pseudoMatched(level, pseudo, code);
            w.cascade.ahead.compare(answered, fresh);
            return fresh;
        };
        return w.pseudoMatched(level, pseudo, code);
    }

    /// `stylePseudo` worked out from the element's rules.
    fn pseudoMatched(w: *Walk, level: *const Level, pseudo: css.Pseudo, code: u8) Error!?*const css.Style {
        try w.ensureMatched();
        var any = false;
        for (w.pseudo_matched.items()) |found| {
            if (found.pseudo == code) any = true;
        }
        if (!any and (pseudo == .before or pseudo == .after)) return null;
        // Its parent is its element.
        const as_parent = Level{ .element = level.element, .style = level.style, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
        return w.styleOf(null, level.element, &as_parent, w.pseudo_matched.items(), code);
    }

    /// The element entered last styled again (`pseudo` null), its
    /// `::before`, `::after` or `::selection`, or the `::first-line` or
    /// `::first-letter` of the element `up` levels above it, as if what
    /// it inherits came from `parent`: CSS Pseudo 4's first line and
    /// first letter, as
    /// Blink styles them - the part of an inline on a block's first line
    /// inherits from the block's `::first-line`, and so does what its
    /// `::before` and `::after` make there; a block's `::first-line`
    /// applies over the style of the first block inside it where its
    /// first line is that block's; `::first-letter` inherits from the
    /// element its letter is in; a selection's colours where a page
    /// names them, so that one that does not costs no style. Null where
    /// no rule names that pseudo-element - `::before` and `::after` with
    /// no content, as `stylePseudo` has them -; for the element itself
    /// once another has been left since it was entered.
    pub fn styleOver(w: *Walk, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
        if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering or up >= w.depth) return null;
        const last = &w.levels.items()[w.depth - 1];
        // A pseudo-element over the element's own style: as it was styled
        // ahead.
        if (last.answer) |a| if (w.last_given != null and up == 0 and parent == last.style) if (pseudo) |which| {
            if (which == .cue and w.cueSheetsHere()) return w.overMatched(last, pseudo, up, parent);
            if (a.over(which)) |answered| {
                if (!w.cascade.ahead.check) return answered;
                const fresh = try w.overMatched(last, pseudo, up, parent);
                w.cascade.ahead.compare(answered, fresh);
                return fresh;
            }
        };
        return w.overMatched(last, pseudo, up, parent);
    }

    /// A node of a WebVTT cue of the element entered last (1.31): the
    /// `::cue()` rules whose compound matches the node and whose part
    /// before `::cue` matches the element, cascaded over `parent` and cut
    /// to what a cue takes, as `::cue`'s are. The node stands alone: it
    /// is no root, and has no parent and no siblings but those its
    /// `index` and `count` tell. Null in a walk that looks ahead or
    /// gathers, and with no element entered.
    pub fn styleCue(w: *Walk, node: *const css.Element, parent: *const css.Style) Error!?*const css.Style {
        if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
        const d = w.depth - 1;
        const level = &w.levels.items()[d];
        const mark = w.stack.mark();
        defer w.stack.release(mark);
        const kept = try keepElement(node, &w.stack);
        const alone = [_]*const element.Element{kept};
        const no_siblings = [_][]const *const element.Element{&.{}};
        const cue_tree = element.Tree{ .open = &alone, .before = &no_siblings, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language };
        // Matched into a list of their own: the element's pseudo-elements
        // keep theirs.
        std.mem.swap(List(Matched), &w.pseudo_matched, &w.cue_matched);
        defer std.mem.swap(List(Matched), &w.pseudo_matched, &w.cue_matched);
        w.pseudo_matched.clear();
        const own = try w.treeOf(&w.rooms[0], d, false, &w.rooms[1]);
        const place = w.rooms[0].last();
        const pass = Pass{ .page = level.tree, .cue = .{ .tree = &cue_tree, .place = .{ .depth = 0 } } };
        try w.matchFiled(&w.cascade.index.every, own, place, pass);
        if (w.cascade.index.filedOf(level.tree)) |filed| try w.matchFiled(filed, own, place, pass);
        const over = Level{ .element = level.element, .style = parent, .customs = level.customs, .mark = level.mark, .zoom = level.zoom };
        // The rules of a track's sheets attached (1.33) asked of it too.
        w.cue_node = pass.cue;
        defer w.cue_node = null;
        return w.styleOf(null, level.element, &over, w.pseudo_matched.items(), cue_code);
    }

    /// The sheets of a WebVTT track - its file's `STYLE` blocks -
    /// attached to the cues of the element entered last (1.33,
    /// `AttachCueSheets`) until it is left or this is called again;
    /// those attached before let go. Their rules whose subject is `::cue`
    /// or `::cue()` are filed, in the order of the sheets and of their
    /// rules: every `@layer` of theirs passed over - their rules are in
    /// none -, those under `@media` that does not hold, `@scope` or
    /// `@starting-style` left out, those under `@container` asked of each
    /// cue; their `@import`s, `@font-face`, `@property` and `@keyframes`
    /// not read. A sheet's own origin and tree are not read: they are
    /// the page's, in the element's tree. False with no element entered,
    /// in a walk that looks ahead or gathers, and without the memory -
    /// none attached then.
    pub fn attachCueSheets(w: *Walk, sheets: []const *const Sheet) Error!bool {
        w.cue_sheets.clear();
        if (w.depth == 0 or w.lost > 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return false;
        const m = w.memory;
        const cues = &w.cue_sheets;
        errdefer cues.clear();
        var order: u32 = 0;
        for (sheets, 0..) |sheet, s| {
            defer order += @intCast(sheet.rules.len);
            if (!cues.sheets.append(m, sheet)) return error.OutOfMemory;
            if (sheet.queries) |q| if (!try w.cascade.mediaHolds(q)) continue;
            for (sheet.rules.items(), 0..) |*rule, r| {
                if (rule.scope != none) continue;
                if (!try w.cascade.cueConditionsHold(sheet, rule.condition)) continue;
                const container = sheetUnder(sheet, rule.condition, .container);
                const list = rule.selectors;
                for (list.items(), 0..) |*complex, i| {
                    if (complex.invalid) continue;
                    const subject = selectors.subjectOf(list, complex);
                    if (subject.reach != .element or pseudoCode(subject.pseudo) != cue_code) continue;
                    if (!cues.entries.append(m, .{
                        .sheet = @intCast(s),
                        .rule = @intCast(r),
                        .complex = @intCast(i),
                        .specificity = complex.specificity,
                        .order = order + @as(u32, @intCast(r)),
                        .container = container,
                    })) return error.OutOfMemory;
                }
            }
        }
        cues.depth = w.depth;
        return true;
    }

    /// Whether a track's sheets are attached to the cues of the element
    /// entered last, and nothing is open inside it.
    fn cueSheetsHere(w: *const Walk) bool {
        return w.depth > 0 and w.cue_sheets.depth == w.depth;
    }

    /// `styleOver` worked out from the rules.
    /// The element entered last styled with the `index`th option of its
    /// `position-try-fallbacks` (`StylePositionTry`, 1.42): `own` its
    /// style as the cascade answered it. Null past the last option, for
    /// a name no `@position-try` rule of its tree holds, for an element
    /// left, and in a walk that looks ahead or gathers.
    pub fn stylePositionTry(w: *Walk, own: *const css.Style, index: u32) Error!?*const css.Style {
        if (w.depth == 0 or w.cascade.settings.mark_walk or w.cascade.ahead.gathering) return null;
        if (index >= own.position.try_count) return null;
        const last = &w.levels.items()[w.depth - 1];
        if (last.style != own) return null;
        const given = w.last_given orelse return null;
        try w.ensureMatched();
        // The option: of the declaration that decides the list.
        try w.gatherParts(given, w.matched.items(), 0);
        try w.decide(own.text.writing_mode, own.text.direction, &.{try_fallbacks_id}, false);
        const declaration = w.decisionOf(try_fallbacks_id) orelse return null;
        const declared = w.partOf(try_fallbacks_id).declared;
        const option = switch (declaration.value) {
            .matches => |run| anchors.optionOf(&declared.values, declared.store.matches.items()[run.start..][0..run.count], index),
            .pending => |pending| pending: {
                const read = try w.substitutedOf(declared.textOf(.{ .start = pending.start, .end = pending.end }), pending.from, pending.unitless, last.customs);
                if (!read.valid) return null;
                for (read.out.items()) |d| {
                    if (d.property != try_fallbacks_id) continue;
                    switch (d.value) {
                        .matches => |run| break :pending anchors.optionOf(&read.values, read.store.matches.items()[run.start..][0..run.count], index),
                        else => return null,
                    }
                }
                return null;
            },
            else => null,
        } orelse return null;
        var work = PositionTry{ .area = option.area, .flip = anchors.flipOf(option.tactics[0..option.tactic_count], anchors.modeOf(own.text.writing_mode, own.text.direction)) };
        if (option.name) |name| {
            const found = w.cascade.positionTryOf(name, last.tree) orelse return null;
            work.part = .{
                .key = makeKey(.author, false, true, 0, 0xFFFF, std.math.maxInt(u32), std.math.maxInt(u32), std.math.maxInt(u32)),
                .declared = &found.sheet.declared,
                .block = found.rule.block,
                .important = false,
                .origin = .author,
                .layer = attribute_layer,
                .rule = try_layer,
                .tree = last.tree,
            };
        }
        // Over its parent, as the element was styled.
        var host: Level = undefined;
        const shadow = w.shadowAt(w.depth - 1);
        const parent: ?*const Level = if (shadow != null and shadow.?.base == w.depth - 1) blk: {
            host = .{ .element = &nobody, .style = shadow.?.host, .customs = shadow.?.customs, .mark = w.stack.mark(), .zoom = shadow.?.host_zoom };
            break :blk &host;
        } else if (w.depth >= 2) &w.levels.items()[w.depth - 2] else null;
        w.position_try = work;
        defer w.position_try = null;
        return w.styleOf(given, last.element, parent, w.matched.items(), 0);
    }

    fn overMatched(w: *Walk, last: *const Level, pseudo: ?css.Pseudo, up: usize, parent: *const css.Style) Error!?*const css.Style {
        if (up == 0) if (pseudo) |p| switch (p) {
            .before, .after, .selection, .target_text, .cue => try w.ensureMatched(),
            else => {},
        } else try w.ensureMatched();
        const which = pseudo orelse {
            if (up != 0) return null;
            const given = w.last_given orelse return null;
            // Its starting style (1.17): none where no rule under
            // `@starting-style` holds for it - its style would be the
            // one it has.
            if (given.flags.starting_style) {
                const any = for (w.matched.items()) |found| {
                    if (found.starting) break true;
                } else false;
                if (!any) return null;
            }
            // Its custom properties are still its parent's: no property
            // of the first line is one.
            const shadow = w.shadowAt(w.depth - 1);
            const customs: *const CustomMap = if (shadow != null and shadow.?.base == w.depth - 1)
                shadow.?.customs
            else if (w.depth >= 2)
                w.levels.items()[w.depth - 2].customs
            else
                &empty_customs;
            const over = Level{ .element = last.element, .style = parent, .customs = customs, .mark = last.mark, .zoom = w.parentZoomAt(w.depth - 1) };
            return w.styleOf(given, last.element, &over, w.matched.items(), 0);
        };
        // A cue's root (1.31) as `::before` and `::after`: over the box
        // its cues are laid out in.
        if (which == .before or which == .after or which == .cue) {
            if (up != 0) return null;
            const over = Level{ .element = last.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
            return w.styleOf(null, last.element, &over, w.pseudo_matched.items(), @intCast(@intFromEnum(which) + 1));
        }
        // The highlights: what is marked, and a fragment's text found
        // (`::target-text`, since 1.11).
        if (which == .selection or which == .target_text) {
            if (up != 0) return null;
            const code: u8 = @intCast(@intFromEnum(which) + 1);
            var named = false;
            for (w.pseudo_matched.items()) |found| {
                if (found.pseudo == code) named = true;
            }
            if (!named) return null;
            const over = Level{ .element = last.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
            return w.styleOf(null, last.element, &over, w.pseudo_matched.items(), code);
        }
        if (which != .first_line and which != .first_letter) return null;
        const level = &w.levels.items()[w.depth - 1 - up];
        const code: u8 = @intCast(@intFromEnum(which) + 1);
        var any = false;
        for (level.firsts.items()) |found| {
            if (found.pseudo == code) any = true;
        }
        if (!any) return null;
        // It is inside the element entered last, whose custom
        // properties it sees.
        const over = Level{ .element = level.element, .style = parent, .customs = last.customs, .mark = last.mark, .zoom = last.zoom };
        return w.styleOf(null, level.element, &over, level.firsts.items(), code);
    }
};

// --- custom properties -----------------------------------------------------------------

/// How deep custom properties naming others are worked out: one that
/// names its way deeper is invalid (`CustomWork`).
const custom_work_depth = 64;

/// How many of `CustomWork`'s depths keep the memory they work in from
/// one value to the next (`Cascade.custom_rooms`): a chain of names
/// deeper than that is rare, and each deeper one would keep its own.
const kept_rooms = 4;

const Pending = struct {
    number: u32,
    value: custom.Value,
    state: State,
    /// Its text is the one the styles keep, where it is the parent's.
    kept: bool = false,

    /// `absent`: declared `initial`, or `inherit` with nothing to
    /// inherit - none, over the parent's.
    const State = enum { pending, working, done, invalid, absent };
};

/// The element's custom properties worked out, each when first needed.
const CustomWork = struct {
    walk: *Walk,
    /// The element's own, by number; the others it names are its
    /// parent's.
    list: []Pending,
    parent: *const CustomMap,
    /// The element's values worked out so far, once its font and colour
    /// are: the registered properties are then computed.
    builder: ?*computed.Builder = null,
    /// The numbers being worked out, outermost first: a reference back
    /// to one of them is a cycle.
    stack: [custom_work_depth]u32 = undefined,
    depth: usize = 0,
    in_cycle: [custom_work_depth]bool = undefined,

    fn indexOf(w: *const CustomWork, number: u32) ?usize {
        var low: usize = 0;
        var high: usize = w.list.len;
        while (low < high) {
            const mid = (low + high) / 2;
            const n = w.list[mid].number;
            if (n == number) return mid;
            if (n < number) low = mid + 1 else high = mid;
        }
        return null;
    }

    /// The value of the property at `i`, worked out, its text substituted
    /// `depth` deep (`custom.max_depth`); null when it is invalid.
    fn resolve(w: *CustomWork, i: u32, depth: u32) Error!?custom.Value {
        const entry = &w.list[i];
        switch (entry.state) {
            .done => return entry.value,
            .invalid => return null,
            .absent => return null,
            .working => {
                // A cycle: everything from it up the stack is in it.
                var k = w.depth;
                while (k > 0) {
                    k -= 1;
                    w.in_cycle[k] = true;
                    if (w.stack[k] == entry.number) break;
                }
                return null;
            },
            .pending => {},
        }
        if (w.depth == w.stack.len) {
            entry.state = .invalid;
            return null;
        }
        entry.state = .working;
        const c = w.walk;
        // Its own room: a value it names is worked out in the next. The
        // first few are kept from one value to the next, a deeper one
        // given back at once (`kept_rooms`).
        const at = w.depth;
        var own_room: custom.Room = .{};
        const room = if (at < kept_rooms) &c.custom_rooms[at] else &own_room;
        defer if (at < kept_rooms) room.trim(c.memory) else room.deinit(c.memory);
        w.stack[w.depth] = entry.number;
        w.in_cycle[w.depth] = false;
        w.depth += 1;
        const ok = try custom.substituteIn(c.memory, room, entry.value.text, .{ .context = w, .variable = variable }, depth);
        const out = &room.out;
        w.depth -= 1;
        const cycle = w.in_cycle[w.depth];
        if (!ok or cycle) {
            entry.state = .invalid;
            return try w.invalidValue(entry.number);
        }
        // The text kept with the styles.
        const kept = c.arena.memory().alloc(u8, out.len) orelse return error.OutOfMemory;
        @memcpy(kept, out.items());
        var value = try custom.valueIn(c.memory, room, kept);
        // A registered property takes only what its syntax allows, and
        // computes as it says.
        if (c.cascade.registeredOf(entry.number)) |r| {
            const text = (try c.registeredValue(r.registration, kept, w.builder)) orelse {
                entry.state = .invalid;
                return try w.invalidValue(entry.number);
            };
            value = try custom.valueOf(c.memory, text);
        }
        entry.value = value;
        entry.state = .done;
        return value;
    }

    /// What a property invalid at computed-value time is: unregistered,
    /// none; registered, inherited or initial.
    fn invalidValue(w: *CustomWork, number: u32) Error!?custom.Value {
        const r = w.walk.cascade.registeredOf(number) orelse return null;
        const value = if (r.registration.inherits) w.parent.find(number) orelse try w.walk.initialOf(number) else try w.walk.initialOf(number);
        if (w.indexOf(number)) |i| {
            if (value) |v| {
                w.list[i].value = v;
                w.list[i].state = .done;
            }
        }
        return value;
    }

    fn variable(context: *anyopaque, name: []const u8, depth: u32) Error!?custom.Value {
        const w: *CustomWork = @ptrCast(@alignCast(context));
        const c = w.walk.cascade;
        const number = c.names.find(name) orelse return null;
        if (w.indexOf(number)) |i| {
            if (w.list[i].state != .absent) return w.resolve(@intCast(i), depth + 1);
            return w.walk.initialOf(number);
        }
        // The parent's, where it inherits.
        if (w.parent.find(number)) |value| {
            const r = c.registeredOf(number);
            if (r == null or r.?.registration.inherits) return value;
        }
        return w.walk.initialOf(number);
    }
};

/// How many values with var() in them a cascade keeps read at most
/// (`substitutedOf`): each in the slot its hash picks, the one there
/// before given back.
const substitution_slots = 64;

/// A value with var() in it as it was read last.
const Substituted = struct {
    /// What it is found by: the value as written, the property it was
    /// written for and how it is read, and the custom properties put in.
    written: []u8 = &.{},
    from: properties.Id = 0,
    unitless: bool = false,
    customs: ?*const CustomMap = null,
    /// The text they made, read, and its declarations; `valid` false
    /// where it is invalid at computed-value time.
    text: []u8 = &.{},
    values: syntax.Values = .{ .text = "" },
    store: grammar.Store = .{},
    out: List(properties.Declaration) = .{},
    valid: bool = false,

    fn clear(s: *Substituted, m: Memory) void {
        m.free(u8, s.written);
        m.free(u8, s.text);
        s.values.deinit(m);
        s.store.deinit(m);
        s.out.deinit(m);
        s.* = .{};
    }
};

/// What var() names once the element's custom properties are worked
/// out: its map, then a registration's initial value.
const MapResolver = struct {
    walk: *Walk,
    map: *const CustomMap,

    fn resolver(r: *MapResolver) custom.Resolver {
        return .{ .context = r, .variable = variable };
    }

    fn variable(context: *anyopaque, name: []const u8, depth: u32) Error!?custom.Value {
        _ = depth;
        const r: *MapResolver = @ptrCast(@alignCast(context));
        const number = r.walk.cascade.names.find(name) orelse return null;
        if (r.map.find(number)) |v| return v;
        return r.walk.initialOf(number);
    }
};

// --- logical properties ------------------------------------------------------------------

/// Each logical longhand's physical ones, by id, known at compile time.
const logical_targets = build: {
    @setEvalBranchQuota(500_000);
    var list: [properties.table.len][4]properties.Id = undefined;
    for (properties.table, 0..) |p, i| {
        if (p.logical) |l| {
            var ids: [4]properties.Id = undefined;
            for (l.physical, 0..) |name, k| ids[k] = properties.id(name);
            list[i] = ids;
        }
    }
    break :build list;
};

/// The side a logical property names in a writing mode and direction:
/// 0 top, 1 right, 2 bottom, 3 left; for an axis 0 width, 1 height; for
/// a corner 0 top left, 1 top right, 2 bottom right, 3 bottom left.
pub fn physicalOf(property: properties.Id, writing: css.WritingMode, direction: css.Direction) properties.Id {
    const l = properties.get(property).logical orelse return property;
    const targets = logical_targets[property];
    const horizontal = writing == .horizontal_tb;
    const block_start: u2 = switch (writing) {
        .horizontal_tb => 0,
        .vertical_rl, .sideways_rl => 1,
        .vertical_lr, .sideways_lr => 3,
    };
    // The inline axis runs from top to bottom in vertical modes (bottom
    // to top in sideways-lr), left to right across; rtl turns it round.
    var inline_start: u2 = if (horizontal) 3 else if (writing == .sideways_lr) 2 else 0;
    if (direction == .rtl) inline_start = opposite(inline_start);
    const side: u2 = switch (l.which) {
        .block_start => block_start,
        .block_end => opposite(block_start),
        .inline_start => inline_start,
        .inline_end => opposite(inline_start),
        .inline_axis => return targets[if (horizontal) 0 else 1],
        .block_axis => return targets[if (horizontal) 1 else 0],
        .start_start => return targets[corner(block_start, inline_start)],
        .start_end => return targets[corner(block_start, opposite(inline_start))],
        .end_start => return targets[corner(opposite(block_start), inline_start)],
        .end_end => return targets[corner(opposite(block_start), opposite(inline_start))],
    };
    return targets[side];
}

fn opposite(side: u2) u2 {
    return side +% 2;
}

/// The corner two sides meet at: 0 top left, 1 top right, 2 bottom
/// right, 3 bottom left.
fn corner(a: u2, b: u2) usize {
    const top = a == 0 or b == 0;
    const left = a == 3 or b == 3;
    if (top) return if (left) 0 else 1;
    return if (left) 3 else 2;
}

// --- shadow trees -----------------------------------------------------------------------

/// An HTML `slot`: one of a shadow tree assigned to another slot, none
/// of that one's `::slotted()` reaches it, as in Blink (row 19).
fn isSlot(e: *const element.Element) bool {
    return e.html and std.mem.eql(u8, e.name, "slot");
}

fn trimSpace(text: []const u8) []const u8 {
    return std.mem.trim(u8, text, " \t\n\r\x0C");
}

/// A name `exportparts` may give: one word, not `*` (row 19).
fn isPartName(name: []const u8) bool {
    if (name.len == 0 or std.mem.eql(u8, name, "*")) return false;
    for (name) |ch| switch (ch) {
        ' ', '\t', '\n', '\r', 0x0C, ':', ',' => return false,
        else => {},
    };
    return true;
}

// --- pseudo-elements and selectors on their own ------------------------------------------

/// The code a selector's pseudo-element is filed with: 0 for none, a
/// `css.Pseudo` plus one, or `unstyled` for one no caller asks for.
fn pseudoCode(pseudo: ?selectors.PseudoElement) u8 {
    const p = pseudo orelse return 0;
    inline for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (@hasField(selectors.PseudoElement, f.name) and p == @field(selectors.PseudoElement, f.name)) return f.value + 1;
    }
    return unstyled;
}

/// The selectors' pseudo-element a code stands for; null for the element.
fn pseudoOf(code: u8) ?selectors.PseudoElement {
    if (code == 0 or code == unstyled) return null;
    inline for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (f.value + 1 == code) return @field(selectors.PseudoElement, f.name);
    }
    return null;
}

comptime {
    // Every pseudo-element a caller may ask for is one the selectors read.
    for (@typeInfo(css.Pseudo).@"enum".fields) |f| {
        if (!@hasField(selectors.PseudoElement, f.name)) @compileError("css.Pseudo." ++ f.name ++ " is no pseudo-element of the selectors'");
    }
}

/// A selector list read on its own (`ParseSelector`).
pub const Standalone = struct {
    memory: Memory,
    list: selectors.SelectorList,
};

/// A selector list on its own, as `querySelector()` reads one: null when
/// it is none.
pub fn parseSelector(m: Memory, text: []const u8) Error!?*Standalone {
    const input = @import("input.zig");
    const preprocessed = try input.fromText(m, text);
    defer m.free(u8, preprocessed);
    var values = try syntax.read(m, preprocessed, .{});
    defer values.deinit(m);
    var list = (try selectors.parse(m, &values, values.all(), .{})) orelse return null;
    const standalone = m.create(Standalone) orelse {
        list.deinit(m);
        return error.OutOfMemory;
    };
    standalone.* = .{ .memory = m, .list = list };
    return standalone;
}

pub fn disposeSelector(standalone: *Standalone) void {
    const m = standalone.memory;
    standalone.list.deinit(m);
    m.destroy(Standalone, standalone);
}

// --- styled ahead, on several cores (1.30) ---------------------------------------------

/// Where `Walk.matched_at` says no level's rules are matched.
const unmatched = std.math.maxInt(usize);

/// How many walks style for a cascade at once at most, its caller's
/// among them (`Settings.workers`).
pub const most_workers = 32;

/// The fewest elements gathered for each walk `styleAheadAsked` styles
/// with: a helper takes about a millisecond to begin to style on the
/// host - its caches filled with the sheets' rules -, about what one
/// task styles 250 elements in where the cascade's tables know most of
/// their styles, and must have more than that to style for anything to
/// be saved.
pub const ahead_per_walk = 256;

const pseudo_count = @typeInfo(css.Pseudo).@"enum".fields.len;

/// The pseudo-elements styled ahead with each element where the caller
/// names none (`CSSA_Pseudos`): `::before`, `::after` and `::marker`.
pub const default_pseudos: u32 = 1 << css.CSSPE_BEFORE | 1 << css.CSSPE_AFTER | 1 << css.CSSPE_MARKER;

/// What runs the helpers of a cascade that styles ahead: exec's workers
/// in the library (`PostWork`), the host's threads in a test or a tool
/// (`threads.zig`).
pub const Helpers = struct {
    context: ?*anyopaque = null,
    /// How many tasks may run at once (exec's `CoreCount()`): the most
    /// walks `Settings.workers` is taken for.
    cores: u32 = 1,
    /// `count` helpers started, each calling `run(arg)` once on a task
    /// of its own: how many were.
    startFn: *const fn (context: ?*anyopaque, count: u32, run: *const fn (arg: *anyopaque) void, arg: *anyopaque) u32,
    /// Returns once every helper started has returned from `run`.
    waitFn: *const fn (context: ?*anyopaque) void,
    /// The memory helper `index` (from 1) styles in, one task's: kept by
    /// the caller for the next call; null without it.
    memoryFn: *const fn (context: ?*anyopaque, index: u32) ?Memory,
    /// What the kept tables are added to under while the helpers run.
    lock: intern.Lock,
};

/// A gathered element's element as the walk after `styleAhead` takes
/// it: its place, flags and sizes as it was gathered, its declarations,
/// transitions and times as the caller hands them now.
fn mergedOf(n: *const Gathered.Node, given: *const css.Element) css.Element {
    var e = n.given;
    e.style = given.style;
    e.hints = given.hints;
    e.transitions = given.transitions;
    e.time = given.time;
    e.animation_time_count = given.animation_time_count;
    e.animation_times = given.animation_times;
    e.flags.starting_style = given.flags.starting_style;
    return e;
}

/// What was styled ahead for a gathered element.
const Answer = struct {
    /// Set - last, with release - once the rest is.
    done: u32 = 0,
    style: ?*const css.Style = null,
    customs: *const CustomMap = &empty_customs,
    /// The pseudo-elements its rules name, by code (`1 << code`).
    named: u32 = 0,
    /// Those whose `stylePseudo` is known, by code.
    known: u32 = 0,
    /// Their styles, by `css.Pseudo`; null where none is not null.
    pseudos: ?*const [pseudo_count]?*const css.Style = null,
    /// The rules of its `::first-line` and `::first-letter`.
    firsts: []const Matched = &.{},

    fn bit(code: u8) u32 {
        return @as(u32, 1) << @intCast(code);
    }

    fn knows(a: *const Answer, code: u8) bool {
        return a.known & bit(code) != 0;
    }

    fn pseudoOf(a: *const Answer, code: u8) ?*const css.Style {
        const list = a.pseudos orelse return null;
        return list[code - 1];
    }

    /// `styleOver` of a pseudo-element over the element's own style,
    /// where it is known: `stylePseudo`'s where a rule names it, null
    /// where none does or it is one `styleOver` gives none of. Null where
    /// it is not known.
    fn over(a: *const Answer, which: css.Pseudo) ??*const css.Style {
        const code: u8 = @intCast(@intFromEnum(which) + 1);
        switch (which) {
            // A cue's root is always a style, as `stylePseudo` has it.
            .before, .after, .cue => {},
            .selection, .target_text, .first_line, .first_letter => if (a.named & bit(code) == 0) return @as(?*const css.Style, null),
            else => return @as(?*const css.Style, null),
        }
        if (!a.knows(code)) return null;
        return a.pseudoOf(code);
    }
};

/// The elements a walk that gathers saw (`Cascade.gather`), in its
/// order: each kept, with the element as it was handed and where it
/// stands; and the walk's steps, for the helpers to walk them again.
const Gathered = struct {
    const Node = struct {
        /// Its strings copied: what the selectors of every walk see.
        kept: *element.Element,
        /// As the caller handed it; its strings are not read.
        given: css.Element,
        /// Its enter in `events`, and the event after its leave.
        event: u32,
        end: u32 = 0,
        /// The node it was entered in; `none` at the top of the document
        /// or of a shadow tree.
        parent: u32,
        /// Its place among its parent's kids, or the top elements'.
        slot: u32 = 0,
        /// Its kids: `kids[first_kid..][0..kid_count]`.
        first_kid: u32 = 0,
        kid_count: u32 = 0,
        /// The elements of its subtree, itself among them.
        size: u32 = 1,
        depth: u32,
        in_shadow: bool,
        /// In no shadow tree, with none entered among its children: its
        /// children may be styled by other walks.
        plain: bool,
    };

    const Kind = enum(u8) { enter, leave, enter_shadow, leave_shadow };

    /// The chunks the elements are kept in (`stack`): large, so that a
    /// memory that keeps the small blocks it cuts until it goes - the
    /// library's cascade heap - takes them from exec, and `release` gives
    /// them back there: some hundred bytes an element (1.30).
    const piece = 64 * 1024;
    const Event = struct { kind: Kind, at: u32 };

    nodes: List(Node) = .{},
    answers: List(Answer) = .{},
    events: List(Event) = .{},
    /// The styles shadow trees were entered with (`enter_shadow`'s).
    hosts: List(?*const css.Style) = .{},
    /// The nodes by `css.Element.order`; `none` where none is.
    by_order: List(u32) = .{},
    /// The node open at each depth of the walk; `none` where none is.
    open: List(u32) = .{},
    kids: List(u32) = .{},
    /// The document's top elements: the kids of no node.
    tops: List(u32) = .{},
    /// Where the elements are kept.
    stack: Stack,
    /// No shadow tree was entered at the top: the top elements may be
    /// styled by several walks.
    top_plain: bool = true,
    /// An element or a shadow tree could not be gathered: nothing is
    /// styled ahead.
    broken: bool = false,
    /// How many elements were gathered before the room was given back
    /// (`release`).
    expect: usize = 0,

    fn deinit(g: *Gathered, m: Memory) void {
        g.nodes.deinit(m);
        g.answers.deinit(m);
        g.events.deinit(m);
        g.hosts.deinit(m);
        g.by_order.deinit(m);
        g.open.deinit(m);
        g.kids.deinit(m);
        g.tops.deinit(m);
        g.stack.deinit();
    }

    /// Every list's room given back and the stack's, as many elements as
    /// were gathered remembered.
    fn release(g: *Gathered, m: Memory) void {
        const expect = if (g.nodes.len > 0) g.nodes.len else g.expect;
        const backing = g.stack.backing;
        const size = g.stack.piece;
        g.deinit(m);
        g.* = .{ .stack = .{ .backing = backing, .piece = size }, .expect = expect };
    }

    /// Room for as many elements as were gathered last, taken at once
    /// and no more, rather than grown to by doubling; without it, grown
    /// to as before.
    fn reserveExpected(g: *Gathered, m: Memory) void {
        if (g.expect == 0) return;
        _ = g.nodes.reserveExact(m, g.expect);
        _ = g.answers.reserveExact(m, g.expect);
        _ = g.events.reserveExact(m, g.expect * 2);
        _ = g.by_order.reserveExact(m, g.expect);
    }

    fn clear(g: *Gathered) void {
        g.nodes.clear();
        g.answers.clear();
        g.events.clear();
        g.hosts.clear();
        g.by_order.clear();
        g.open.clear();
        g.kids.clear();
        g.tops.clear();
        g.stack.release(.{ .chunk = 0, .used = 0 });
        g.top_plain = true;
        g.broken = false;
    }

    /// The event recorded, where there is room for it; else nothing is
    /// styled ahead.
    fn record(g: *Gathered, m: Memory, kind: Kind, at: u32) void {
        if (!g.events.append(m, .{ .kind = kind, .at = at })) g.broken = true;
    }

    /// The kids of each node and the top elements listed, once the walk
    /// is over.
    fn finish(g: *Gathered, m: Memory) bool {
        const nodes = g.nodes.items();
        g.kids.clear();
        g.tops.clear();
        if (!g.kids.reserve(m, nodes.len) or !g.tops.reserve(m, nodes.len)) return false;
        for (nodes) |*n| n.kid_count = 0;
        for (nodes) |*n| {
            if (n.parent != none) {
                nodes[n.parent].kid_count += 1;
            } else if (n.depth == 0 and !n.in_shadow) {
                n.slot = @intCast(g.tops.len);
                _ = g.tops.append(m, @intCast(n - nodes.ptr));
            }
        }
        var first: u32 = 0;
        for (nodes) |*n| {
            n.first_kid = first;
            first += n.kid_count;
            n.kid_count = 0;
        }
        g.kids.len = first;
        const kids = g.kids.items();
        for (nodes, 0..) |*n, i| {
            if (n.parent == none) continue;
            const p = &nodes[n.parent];
            n.slot = p.kid_count;
            kids[p.first_kid + p.kid_count] = @intCast(i);
            p.kid_count += 1;
        }
        return true;
    }

    fn kidsOf(g: *const Gathered, n: u32) []const u32 {
        if (n == none) return g.tops.items();
        const node = &g.nodes.items()[n];
        return g.kids.items()[node.first_kid..][0..node.kid_count];
    }
};

/// The font hook as the walks that style ahead ask it: answered on the
/// caller's task alone, one call at a time - a helper asks the caller
/// and waits -, each font's measures once.
const FontDesk = struct {
    real: ?*const css.FontHook = null,
    /// The caller's walk's hook, and the helpers'.
    here: css.FontHook = .{ .function = askHere },
    helper: css.FontHook = .{ .function = askCaller },
    /// The measures asked so far, the last first: read without a lock.
    known: ?*Known = null,
    /// What the helpers ask, under the lock.
    asked: ?*Request = null,
    waiting: u32 = 0,
    lock: ?*const intern.Lock = null,
    table: ?Memory = null,

    const Known = struct {
        font: css.Font,
        size: f32,
        metrics: css.FontMetrics,
        ok: bool,
        next: ?*Known,
    };

    const Request = struct {
        font: *const css.Font,
        size: f32,
        metrics: css.FontMetrics = .{},
        ok: bool = false,
        done: u32 = 0,
        next: ?*Request = null,
    };

    fn forget(d: *FontDesk) void {
        var at = d.known;
        while (at) |k| {
            at = k.next;
            d.table.?.destroy(Known, k);
        }
        d.known = null;
    }

    /// What was asked for `font` at `size` in a language of `script`
    /// (1.37).
    fn find(d: *const FontDesk, font: *const css.Font, size: f32, script: css.FontScript) ?*const Known {
        var at = @atomicLoad(?*Known, &d.known, .acquire);
        while (at) |k| : (at = k.next) {
            if (k.size == size and k.metrics.script == script and intern.equal(css.Font, &k.font, font)) return k;
        }
        return null;
    }

    /// The real hook asked, its answer kept.
    fn answer(d: *FontDesk, font: *const css.Font, size: f32, metrics: *css.FontMetrics) bool {
        if (d.find(font, size, metrics.script)) |k| {
            metrics.* = k.metrics;
            return k.ok;
        }
        const real = d.real orelse return false;
        var got = metrics.*;
        const ok = real.function(real, font, size, &got);
        // What it was asked for kept, whatever the hook wrote (1.37).
        got.script = metrics.script;
        metrics.* = got;
        const k = d.table.?.create(Known) orelse return ok;
        k.* = .{ .font = font.*, .size = size, .metrics = got, .ok = ok, .next = null };
        const lock = d.lock.?;
        lock.acquire();
        k.next = d.known;
        @atomicStore(?*Known, &d.known, k, .release);
        lock.release();
        return ok;
    }

    fn askHere(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const d: *FontDesk = @constCast(@fieldParentPtr("here", hook));
        return d.answer(font, size, metrics);
    }

    fn askCaller(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const d: *FontDesk = @constCast(@fieldParentPtr("helper", hook));
        if (d.find(font, size, metrics.script)) |k| {
            metrics.* = k.metrics;
            return k.ok;
        }
        var request = Request{ .font = font, .size = size, .metrics = metrics.* };
        const lock = d.lock.?;
        lock.acquire();
        request.next = d.asked;
        d.asked = &request;
        _ = @atomicRmw(u32, &d.waiting, .Add, 1, .release);
        lock.release();
        while (@atomicLoad(u32, &request.done, .acquire) == 0) std.atomic.spinLoopHint();
        metrics.* = request.metrics;
        return request.ok;
    }

    /// What the helpers asked answered: on the caller's task.
    fn serve(d: *FontDesk) void {
        if (@atomicLoad(u32, &d.waiting, .acquire) == 0) return;
        const lock = d.lock.?;
        lock.acquire();
        var at = d.asked;
        d.asked = null;
        lock.release();
        while (at) |r| {
            at = r.next;
            r.ok = d.answer(r.font, r.size, &r.metrics);
            _ = @atomicRmw(u32, &d.waiting, .Sub, 1, .monotonic);
            @atomicStore(u32, &r.done, 1, .release);
        }
    }
};

/// Some of a node's kids, and the elements below them, for a walk to
/// style: the walk opens the way down to `parent` as it was styled, its
/// kids before `first` the siblings before, and walks `events[from..to]`.
const Job = struct { parent: u32, first: u32, from: u32, to: u32 };

/// A helper's walk, kept by the cascade for the next `styleAhead`.
const Worker = struct {
    arena: intern.Arena,
    walk: Walk,
};

/// What `styleAhead` works with (1.30): the elements gathered, what was
/// styled ahead for them, and the queue the walks take their work from.
pub const Ahead = struct {
    gathered: Gathered,
    /// A walk that gathers is open: `enter` keeps the elements.
    gathering: bool = false,
    /// The walk after `styleAhead`: `enter` answers what was styled
    /// ahead.
    answering: bool = false,
    /// Every element answered is styled again in the walk and held
    /// against what was styled ahead, which is answered nowhere (a test
    /// aid, as `Cascade.shortcuts`).
    check: bool = false,
    /// How many answers were held against the walk's, and how many were
    /// not the same.
    checked: usize = 0,
    mismatches: usize = 0,
    /// The queue's jobs, room for every one made before the walks begin.
    jobs: List(Job) = .{},
    queue: Queue = .{},
    /// The walks styling, the caller's among them.
    walks: u32 = 1,
    /// The elements styled.
    styled: u32 = 0,
    /// A node with more elements below it than this hands its kids out
    /// to the queue.
    grain: u32 = std.math.maxInt(u32),
    /// The pseudo-elements styled with each element (`CSSA_Pseudos`).
    pseudos: u32 = default_pseudos,
    /// The document's root's style the walk would have had at its
    /// beginning.
    root_style: ?*const css.Style = null,
    lock: ?intern.Lock = null,
    spin: intern.SpinLock = .{},
    desk: FontDesk = .{},

    /// What the walks write as they take jobs and push them, on cache
    /// lines of its own: a walk waiting for a job reads `next` and `len`
    /// over and over, without the lock, and its reads must not take the
    /// lines from the walks that style.
    const Queue = extern struct {
        apart: [64]u8 = @splat(0),
        /// The next job taken, and how many were pushed: changed under
        /// the lock.
        next: usize = 0,
        len: usize = 0,
        /// The jobs not done yet.
        pending: u32 = 0,
        /// The helpers that have taken a walk.
        joined: u32 = 0,
        apart_too: [64]u8 = @splat(0),
    };

    /// The node of an element the walk after `styleAhead` is handed.
    fn nodeOf(a: *const Ahead, order: u32) ?u32 {
        if (!a.answering) return null;
        const list = a.gathered.by_order.items();
        if (order >= list.len) return null;
        const n = list[order];
        return if (n == none) null else n;
    }

    fn compare(a: *Ahead, answered: ?*const css.Style, fresh: ?*const css.Style) void {
        a.checked += 1;
        if (answered != fresh) a.mismatches += 1;
    }

    /// The next job, null where none is queued: whether one is, read
    /// first without the lock, so that a walk that waits for one does
    /// not hold up those that push.
    fn take(a: *Ahead) ?Job {
        const q = &a.queue;
        if (@atomicLoad(usize, &q.next, .monotonic) >= @atomicLoad(usize, &q.len, .acquire)) return null;
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        if (q.next == q.len) return null;
        const job = a.jobs.room[q.next];
        @atomicStore(usize, &q.next, q.next + 1, .monotonic);
        return job;
    }

    /// A job queued, under the lock: the room for every one was made
    /// before the walks began.
    fn pushLocked(a: *Ahead, job: Job) void {
        const q = &a.queue;
        a.jobs.room[q.len] = job;
        _ = @atomicRmw(u32, &q.pending, .Add, 1, .monotonic);
        @atomicStore(usize, &q.len, q.len + 1, .release);
    }

    fn push(a: *Ahead, job: Job) void {
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        a.pushLocked(job);
    }

    /// The kids of `parent` from `first` to `last` handed out in jobs of
    /// about `grain` elements each.
    fn pushKids(a: *Ahead, parent: u32, first: usize, last: usize) void {
        if (first >= last) return;
        const g = &a.gathered;
        const kids = g.kidsOf(parent);
        const nodes = g.nodes.items();
        const lock = &a.lock.?;
        lock.acquire();
        defer lock.release();
        var start = first;
        var size: u32 = 0;
        for (first..last) |k| {
            size += nodes[kids[k]].size;
            if (size < a.grain and k + 1 < last) continue;
            a.pushLocked(.{ .parent = parent, .first = @intCast(start), .from = nodes[kids[start]].event, .to = nodes[kids[k]].end });
            start = k + 1;
            size = 0;
        }
    }
};

test {
    _ = @import("tests/cascade.zig");
    _ = @import("tests/shared_styles.zig");
    _ = @import("tests/styled_ahead.zig");
    _ = @import("tests/cues.zig");
    _ = @import("tests/cue_sheets.zig");
    _ = @import("tests/internal_center.zig");
    _ = @import("tests/zoom.zig");
    _ = @import("tests/columns_height.zig");
    _ = @import("tests/ruby_overhang.zig");
    _ = @import("tests/spacing_trim.zig");
    _ = @import("tests/text_justify.zig");
    _ = @import("tests/text_box.zig");
    _ = @import("tests/initial_letter.zig");
    _ = @import("tests/review34b.zig");
    _ = @import("tests/font_script.zig");
    _ = @import("tests/counter_styles.zig");
    _ = @import("tests/anchor_position.zig");
    _ = @import("tests/gap_decorations.zig");
    _ = @import("tests/review34c.zig");
    _ = @import("tests/review33b.zig");
    _ = @import("tests/boxtrim.zig");
    _ = @import("tests/decor.zig");
    _ = @import("tests/review35c.zig");
    _ = @import("tests/review35f.zig");
    _ = @import("tests/review35e.zig");
    _ = @import("tests/review35d.zig");
}
