// SPDX-License-Identifier: MIT
//! The cascade's index of the sheets (moved out of cascade.zig): each
//! rule filed under what its subject must have, the sheets placed in
//! their layers and under their media, the `@font-face`, `@counter-style`,
//! `@keyframes` and `@position-try` rules found, and the states the rules
//! depend on.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const custom = @import("../custom.zig");
const sheet_module = @import("../sheet.zig");
const Sheet = sheet_module.Sheet;
const Origin = sheet_module.Origin;
const selectors = @import("../selectors.zig");
const media = @import("../media.zig");
const transitions = @import("../transitions.zig");
const none = sheet_module.none;
const cascade_mod = @import("../cascade.zig");
const Error = cascade_mod.Error;
const Groups = cascade_mod.Groups;
const rankLayers = cascade_mod.rankLayers;
const sameKeys = cascade_mod.sameKeys;
const PositionTryFound = cascade_mod.PositionTryFound;
const Cascade = cascade_mod.Cascade;
const pseudoCode = cascade_mod.pseudoCode;
const cascade_matching = @import("matching.zig");
const StateSite = cascade_matching.StateSite;
const Also = cascade_matching.Also;
const stateBit = cascade_matching.stateBit;
const mayMatchCompound = cascade_matching.mayMatchCompound;
const holderOf = cascade_matching.holderOf;
const mayMatchSimples = cascade_matching.mayMatchSimples;
const constrains = cascade_matching.constrains;
const cascade_compute = @import("compute.zig");
const Allowed = cascade_compute.Allowed;
const Keyframes = cascade_compute.Keyframes;
const physicalOf = cascade_compute.physicalOf;

// --- the index ------------------------------------------------------------------------

/// A sheet where it stands in the cascade: added, or imported by one that
/// is.
pub const Occurrence = struct {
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
pub const LayerNode = struct {
    parent: u32,
    name: []const u8,
    first_child: u32 = none,
    last_child: u32 = none,
    next: u32 = none,
    rank: u16 = 0,
};

/// One complex selector of a rule, filed.
pub const Entry = struct {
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
    /// `::scroll-button(*)` or a physical one (1.47): filed as the
    /// first button, matched as each of the four.
    any_button: bool = false,
};

/// The `element.State` bits a selector's subject compound asks of the
/// element it is matched at, each set: the pseudo-classes of its own
/// that test a state alone - not those in a list it holds, nor those
/// after a pseudo-element, which are asked of another element or of the
/// pseudo-element's states.
pub fn requiredStates(list: *const selectors.SelectorList, complex: *const selectors.Complex) u64 {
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

pub const unstyled: u8 = 0xFF;

/// The rules of one tree filed (row 19): those of a shadow tree's author
/// sheets, or of the document's; or those of the user agent's and the
/// user's, which every tree's elements are matched against.
pub const Filed = struct {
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
pub const Buckets = struct {
    const Slot = struct { key: []const u8, list: u32 };

    slots: []?Slot = &.{},
    lists: List(List(u32)) = .{},

    fn deinit(b: *Buckets, m: Memory) void {
        for (b.lists.items()) |*l| l.deinit(m);
        b.lists.deinit(m);
        m.free(?Slot, b.slots);
        b.* = .{};
    }

    pub fn find(b: *const Buckets, key: []const u8) ?[]const u32 {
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
pub const Registered = struct {
    registration: *const custom.Registration,
    /// Its initial value, null for none (the guaranteed-invalid value).
    initial: ?custom.Value,
};

pub const Index = struct {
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
    /// A rule's subject is `::scroll-button(*)` or a physical one
    /// (1.47): a button of a container in another writing mode is
    /// matched again with it.
    any_buttons: bool = false,
    /// The scroll pseudo-elements a rule not the system's names (1.47),
    /// one bit for each by its code less the first's (`scrollBit`).
    scroll_named: u32 = 0,
    /// The scroll bar's parts a rule not the system's names (1.49), one
    /// bit for each by its code less the first's (`barBit`).
    bar_named: u32 = 0,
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

    pub fn deinit(index: *Index, m: Memory) void {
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
    pub fn filedOf(index: *const Index, tree: u32) ?*const Filed {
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
pub const TreeRoot = struct { tree: u32, node: u32 };

/// What a state reaches where any element may be styled by it.
pub const any_reach = css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS;

// --- the index ----------------------------------------------------------------------

pub fn build(c: *Cascade) Error!void {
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
pub fn layerRoot(c: *Cascade, origin: Origin, tree_of: u32) Error!u32 {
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
pub fn readFontRules(c: *Cascade) Error!void {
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
pub fn buildStates(c: *Cascade) Error!void {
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
pub fn statesOf(c: *Cascade, list: *const selectors.SelectorList, complex: *const selectors.Complex, outer: ?u32, anywhere: bool, also: ?Also) Error!void {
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
pub fn gatherCounterRules(c: *Cascade) Error!void {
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
pub fn placeSheet(c: *Cascade, sheet: *const Sheet, origin: Origin, base_layer: u32, active: bool, depth: u32, tree_of: u32) Error!void {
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
pub fn layerNode(c: *Cascade, occurrence: Occurrence, layer: u32) Error!u32 {
    const map = c.index.layer_map.items()[occurrence.layer_map..][0..occurrence.sheet.layers.len];
    if (map[layer] != none) return map[layer];
    const l = occurrence.sheet.layers.items()[layer];
    const parent = if (l.parent == none) occurrence.base_layer else try c.layerNode(occurrence, l.parent);
    const node = try c.childLayer(parent, l.name);
    c.index.layer_map.items()[occurrence.layer_map + layer] = node;
    return node;
}

/// A layer of a name in a parent; an anonymous one is always new.
pub fn childLayer(c: *Cascade, parent: u32, layer_name: []const u8) Error!u32 {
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

pub fn ruleActive(c: *const Cascade, occurrence: *const Occurrence, rule: *const sheet_module.Rule) bool {
    return c.conditionsHold(occurrence, rule.condition);
}

/// Whether the condition `first` of an occurrence's sheet holds, and
/// every one it is in.
pub fn conditionsHold(c: *const Cascade, occurrence: *const Occurrence, first: u32) bool {
    var at = first;
    const conditions = occurrence.sheet.conditions.items();
    while (at != none) : (at = conditions[at].parent) {
        if (!c.index.condition_answers.items()[occurrence.conditions + at]) return false;
    }
    return true;
}

/// Whether the condition `first` of an occurrence's sheet is, or is
/// in, an `@container` rule.
pub fn underContainer(c: *const Cascade, occurrence: *const Occurrence, first: u32) bool {
    return c.under(occurrence, first, .container);
}

/// Whether the condition `first` of an occurrence's sheet is, or is
/// in, a condition of that kind.
pub fn under(c: *const Cascade, occurrence: *const Occurrence, first: u32, kind: @FieldType(sheet_module.Condition, "kind")) bool {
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

pub fn mediaHolds(c: *const Cascade, queries: *const media.MediaList) Error!bool {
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
pub fn file(c: *Cascade, occurrence: u32, rule_index: u32, rule: *const sheet_module.Rule) Error!void {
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
            .any_button = subject.any_button,
        };
        if (subject.any_button) c.index.any_buttons = true;
        // A scroll pseudo-element (1.47) a rule of the page's or the
        // user's names: one no such rule names makes no box.
        if (o.origin != .user_agent and entry.pseudo != 0) {
            if (subject.any_button) c.index.scroll_named |= scroll_button_bits else if (scrollBit(entry.pseudo)) |bit| c.index.scroll_named |= bit;
            if (barBit(entry.pseudo)) |bit| c.index.bar_named |= bit;
        }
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
pub fn fileable(c: *const Cascade, found: selectors.Keys) bool {
    if (!c.settings.quirks and (found.id != null or found.class != null)) return true;
    return found.tag != null or found.root or found.attribute != null;
}

/// The entry `number` filed under what its subject has (`fileable`).
pub fn fileUnder(c: *Cascade, filed: *Filed, found: selectors.Keys, number: u32) Error!void {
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
pub fn ask(c: *Cascade, list: *const selectors.SelectorList, tree_of: ?u32) Error!void {
    if (!selectors.usesLookAhead(list)) return;
    c.index.uses_look_ahead = true;
    try c.index.registry.add(c.memory, list, tree_of);
}

/// A name a rule is filed under, in lower case, kept by the index in
/// `keys`.
pub fn lowerKey(c: *Cascade, keys: *List([]u8), name: []const u8) Error![]const u8 {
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
pub fn register(c: *Cascade) Error!void {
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

pub fn registeredOf(c: *const Cascade, number: u32) ?Registered {
    if (number >= c.index.registered.len) return null;
    return c.index.registered.items()[number];
}

/// The `@keyframes` rule of a name (CSS Animations 1 §3): of those
/// whose conditions hold, the one in the strongest layer, the last of
/// them (CSS Cascade 5 §6.4.3); names are compared as written. Of the
/// page's sheets, those of the tree `tree_of` alone, as Blink looks
/// them up (row 19); null for any tree's.
pub fn keyframesOf(c: *const Cascade, name: []const u8, tree_of: ?u32) ?Keyframes {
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
pub fn positionTryOf(c: *const Cascade, name: []const u8, tree_of: ?u32) ?PositionTryFound {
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
pub fn rankNames(c: *Cascade) Error!void {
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

/// The bit of `Index.scroll_named` for a pseudo-element's code (1.47),
/// none for one that is not a scroll pseudo-element.
pub fn scrollBit(code: u8) ?u32 {
    const first: u8 = @intFromEnum(css.Pseudo.scroll_marker) + 1;
    const last: u8 = @intFromEnum(css.Pseudo.column_scroll_marker) + 1;
    if (code < first or code > last) return null;
    return @as(u32, 1) << @intCast(code - first);
}

/// The bit of `Index.bar_named` for a pseudo-element's code (1.49),
/// none for one that is not a scroll bar's part.
pub fn barBit(code: u8) ?u32 {
    const first: u8 = @intFromEnum(css.Pseudo.webkit_scrollbar) + 1;
    const last: u8 = @intFromEnum(css.Pseudo.webkit_resizer) + 1;
    if (code < first or code > last) return null;
    return @as(u32, 1) << @intCast(code - first);
}

/// The bits of the four scroll buttons (1.47).
const scroll_button_bits: u32 = blk: {
    var bits: u32 = 0;
    for ([_]css.Pseudo{ .scroll_button_block_start, .scroll_button_inline_start, .scroll_button_inline_end, .scroll_button_block_end }) |p| bits |= @as(u32, 1) << (@intFromEnum(p) - @intFromEnum(css.Pseudo.scroll_marker));
    break :blk bits;
};
