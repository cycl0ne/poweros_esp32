// SPDX-License-Identifier: MIT
//! An element matched against the index's rules (moved out of
//! cascade.zig): the filters that pass over rules it cannot match,
//! container queries, selectors matched in their scopes, shadow trees
//! and their parts, and which declarations win.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const List = memory_module.List;
const properties = @import("../properties.zig");
const computed = @import("../computed.zig");
const element = @import("../element.zig");
const sheet_module = @import("../sheet.zig");
const Sheet = sheet_module.Sheet;
const selectors = @import("../selectors.zig");
const media = @import("../media.zig");
const zoom_module = @import("../zoom.zig");
const none = sheet_module.none;
const cascade_mod = @import("../cascade.zig");
const Error = cascade_mod.Error;
const Level = cascade_mod.Level;
const Shadow = cascade_mod.Shadow;
const TreeRoom = cascade_mod.TreeRoom;
const Matched = cascade_mod.Matched;
const Part = cascade_mod.Part;
const classOf = cascade_mod.classOf;
const Decision = cascade_mod.Decision;
const Pass = cascade_mod.Pass;
const max_contexts = cascade_mod.max_contexts;
const lowerFind = cascade_mod.lowerFind;
const Roots = cascade_mod.Roots;
const hints_layer = cascade_mod.hints_layer;
const attribute_layer = cascade_mod.attribute_layer;
const makeKey = cascade_mod.makeKey;
const Walk = cascade_mod.Walk;
const pseudoOf = cascade_mod.pseudoOf;
const Standalone = cascade_mod.Standalone;
const cascade_index = @import("index.zig");
const Occurrence = cascade_index.Occurrence;
const unstyled = cascade_index.unstyled;
const Filed = cascade_index.Filed;
const cascade_compute = @import("compute.zig");
const sameTokens = cascade_compute.sameTokens;
const own_context = cascade_compute.own_context;
const host_context = cascade_compute.host_context;
const cue_code = cascade_compute.cue_code;
const wideOfText = cascade_compute.wideOfText;
const physicalOf = cascade_compute.physicalOf;
const cascade_custom = @import("custom.zig");
const CustomEntry = cascade_custom.CustomEntry;
const CustomMap = cascade_custom.CustomMap;

/// A compound of a rule's selector that tests a state given an element
/// (`stateEffects`), and what an element it may match reaches when
/// such a state of it changes: `css.CSSSE_*`.
pub const StateSite = struct {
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
pub const Also = struct {
    list: *const selectors.SelectorList,
    compound: u32,
};

/// The bit of `css.ElementState` a pseudo-class tests; null for one that
/// tests none (`stateEffects`).
pub fn stateBit(class: selectors.PseudoClass) ?u6 {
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
pub fn mayMatchCompound(list: *const selectors.SelectorList, compound: *const selectors.Compound, e: *const css.Element) bool {
    return mayMatchDepth(list, compound, e, 0);
}

pub fn mayMatchDepth(list: *const selectors.SelectorList, compound: *const selectors.Compound, e: *const css.Element, depth: u32) bool {
    // Before `::part()` and `::slotted()` stands another element than
    // the one they reach (row 19): which is not told here.
    const simples = list.simplesOf(compound);
    if (holderOf(simples).len < simples.len) return true;
    return mayMatchSimples(list, simples, e, depth);
}

/// What stands before a compound's `::part()` or `::slotted()` (row
/// 19), of the host or the slot; all of it where it has neither.
pub fn holderOf(simples: []const selectors.Simple) []const selectors.Simple {
    for (simples, 0..) |simple, i| switch (simple) {
        .pseudo_element => |pe| if (pe.element == .part or pe.element == .slotted) return simples[0..i],
        else => {},
    };
    return simples;
}

pub fn mayMatchSimples(list: *const selectors.SelectorList, simples: []const selectors.Simple, e: *const css.Element, depth: u32) bool {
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
pub fn constrains(list: *const selectors.SelectorList, compound: *const selectors.Compound) bool {
    for (list.simplesOf(compound)) |simple| switch (simple) {
        .type, .id, .class, .attribute, .nesting => return true,
        .pseudo_class => |pc| if (pc.class == .is or pc.class == .where) return true,
        else => {},
    };
    return false;
}

/// Whether an element may be the subject of one of `complexes`.
pub fn mayMatchAny(list: *const selectors.SelectorList, complexes: []const selectors.Complex, e: *const css.Element, depth: u32) bool {
    for (complexes) |*complex| {
        if (complex.invalid) continue;
        const compounds = list.compoundsOf(complex);
        if (compounds.len > 0 and mayMatchDepth(list, &compounds[compounds.len - 1], e, depth)) return true;
    }
    return false;
}

/// Whether a container has the name `name` among its `container-name`s.
pub fn containerNamed(box: *const css.Containment, name: []const u8) bool {
    const names = box.container_names orelse return false;
    for (names[0..box.container_name_count]) |n| {
        if (std.mem.eql(u8, std.mem.span(n), name)) return true;
    }
    return false;
}

/// Whether a container of a type answers a query that asks the sizes
/// `asks`: a size container every axis, an inline-size one its inline
/// axis alone.
pub fn eligibleContainer(kind: css.ContainerType, vertical: bool, asks: media.Asks) bool {
    return switch (kind) {
        .normal => false,
        .size => true,
        .inline_size => !asks.block_axis and !(if (vertical) asks.width else asks.height),
    };
}

/// `style()`'s features asked of a container (row 13): its custom
/// properties' values; a property of CSS's own is not asked, as in
/// Blink.
pub const StyleProbe = struct {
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

/// Whether the `@container` conditions a matched rule is under hold
/// for the element styled, or for its pseudo-element where `pseudo`
/// is not 0 (row 13): each condition one of whose list holds.
pub fn containersHold(w: *Walk, found: Matched, pseudo: u8) Error!bool {
    const occurrence = &w.cascade.index.occurrences.items()[found.occurrence];
    const rule = &occurrence.sheet.rules.items()[found.rule];
    return w.containersOf(occurrence.sheet, rule.condition, pseudo);
}

/// `containersHold` of the conditions from `first` out of a sheet.
pub fn containersOf(w: *Walk, sheet: *const Sheet, first: u32, pseudo: u8) Error!bool {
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
pub fn containerHolds(w: *Walk, list: *const media.MediaList, index: usize, pseudo: u8) Error!media.Truth {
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
pub fn queryContainers(w: *const Walk, pseudo: u8, context: *computed.Context) void {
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
pub fn treeOf(w: *Walk, room: *TreeRoom, level: usize, children: bool, host_room: ?*TreeRoom) Error!*const element.Tree {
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
pub fn topSiblings(w: *Walk, top: u32) []const *const element.Element {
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
pub fn siblingsBefore(w: *Walk, l: u32) []const *const element.Element {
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
pub fn shadowAt(w: *Walk, index: usize) ?*Shadow {
    var i = w.shadow_depth;
    while (i > 0) {
        i -= 1;
        const s = &w.shadows.items()[i];
        if (s.base <= index) return s;
    }
    return null;
}

/// What the matching of the element entered last is asked with.
pub fn matchContext(w: *const Walk, scope: ?u32, pseudo: u8, pass: Pass) selectors.MatchContext {
    return .{
        .scope = scope,
        .pseudo = if (pseudoOf(pseudo)) |p| .{ .element = p, .axes = w.button_axes orelse .{ 0, 0 } } else null,
        .registry = if (w.cascade.index.uses_look_ahead) &w.cascade.index.registry else null,
        .slotted = pass.slotted,
        .part = pass.part,
        .cue = pass.cue,
        .visited = w.visited_pass,
    };
}

/// Where the open element at level `d` stands among the trees (row
/// 19): one assigned to a slot of a shadow tree with a host is that
/// host's child in the host's tree; a shadow tree's top element is
/// its tree's; any other its parent's.
pub fn placeLevel(w: *Walk, given: *const css.Element, d: usize) void {
    const levels = w.levels.items();
    const level = &levels[d];
    level.tree_parent = none;
    level.tree = 0;
    level.host = none;
    level.shadow_tree = given.shadow_tree;
    level.slotted = false;
    // In a visited link (1.48), as Blink's `InsideLink`: a link's own
    // state, else the element it is in's.
    level.visited_link = if (given.state.link) given.state.visited else d > 0 and levels[d - 1].visited_link;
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
pub fn langAbove(w: *Walk, d: usize) ?[]const u8 {
    const levels = w.levels.items();
    const above = if (levels[d].tree_parent != none) levels[d].tree_parent else if (levels[d].host != none) levels[d].host else return null;
    const e = levels[above].element;
    return e.lang orelse e.inherited_lang;
}

/// The script of the language `e` is in - its own `lang`, the one
/// it inherits, else the document's - as its fonts are measured in
/// it (`css.FontMetrics.script`, 1.37).
pub fn scriptOf(w: *const Walk, e: *const element.Element) css.FontScript {
    const lang = e.lang orelse e.inherited_lang orelse w.cascade.settings.language;
    return element.scriptOfLanguage(lang);
}

/// A custom property's number, the name numbered now if it is new;
/// while several walks style, only one numbered before
/// (`Cascade.freeze`) - another is a miss, and what the walk styles
/// then is not answered from (`missed`).
pub fn numberOf(w: *Walk, name: []const u8) Error!u32 {
    if (w.cascade.lock == null) return w.cascade.names.intern(name);
    if (w.cascade.names.find(name)) |number| return number;
    w.missed = true;
    return 0;
}

/// A style's custom properties as a map, copied: what a shadow tree's
/// top elements inherit from a host outside the walk.
pub fn customsOf(w: *Walk, style: *const css.Style) Error!*const CustomMap {
    const group = style.custom;
    if (group.count == 0) return &cascade_custom.empty_customs;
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
pub fn match(w: *Walk, d: usize) Error!void {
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
pub fn featureless(w: *const Walk, alone: *const [1]*const element.Element, host: *const element.Host) element.Tree {
    const no = struct {
        const before = [_][]const *const element.Element{&.{}};
    };
    return .{ .open = alone, .before = &no.before, .quirks = w.cascade.settings.quirks, .document_lang = w.cascade.settings.language, .featureless_host = true, .host = host };
}

/// An element's own rules matched where it is filed by them.
pub fn matchFiled(w: *Walk, filed: *const Filed, t: *const element.Tree, place: element.Place, pass: Pass) Error!void {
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
pub fn matchParts(w: *Walk, d: usize, target: selectors.Target) Error!void {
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
pub fn exportParts(w: *Walk, host: *const element.Element) Error!void {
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

pub fn matchList(w: *Walk, numbers: []const u32, t: *const element.Tree, place: element.Place, pass: Pass) Error!void {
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
        // `::scroll-button(*)` and a physical one asked as each button
        // (1.47).
        const buttons = [_]u8{ button_codes[0], button_codes[1], button_codes[2], button_codes[3] };
        const own = [_]u8{entry.pseudo};
        const codes: []const u8 = if (entry.any_button) &buttons else &own;
        for (codes) |code| {
            var proximity: u32 = std.math.maxInt(u32);
            if (rule.scope != none) {
                proximity = try w.scopeProximity(occurrence, rule.scope, rule.selectors, entry.complex, code, t, place, pass) orelse continue;
            } else if (!selectors.matchesSelector(rule.selectors, entry.complex, t, place, w.matchContext(null, code, pass))) continue;
            const found = Matched{ .occurrence = entry.occurrence, .rule = entry.rule, .specificity = entry.specificity, .proximity = proximity, .pseudo = code, .container = entry.container, .starting = entry.starting, .context = pass.context };
            if (code == 0) {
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
}

/// The four scroll buttons' codes (1.47), in `css.Pseudo`'s order.
const button_codes = [4]u8{
    @intFromEnum(css.Pseudo.scroll_button_block_start) + 1,
    @intFromEnum(css.Pseudo.scroll_button_inline_start) + 1,
    @intFromEnum(css.Pseudo.scroll_button_inline_end) + 1,
    @intFromEnum(css.Pseudo.scroll_button_block_end) + 1,
};

/// How near the root of a scope the rule's selector matches the
/// element from, in generations: the nearest root it is in the scope
/// of and matches from. Null when it matches from none.
pub fn scopeProximity(w: *Walk, occurrence: *const Occurrence, scope_index: u32, list: *const selectors.SelectorList, complex: u32, pseudo: u8, t: *const element.Tree, place: element.Place, pass: Pass) Error!?u32 {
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
pub fn rootsFor(w: *Walk, occurrence: *const Occurrence, scope_index: u32, columns: u32) Error!Roots {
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
pub fn isRoot(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, d: u32, roots: Roots, row: u32) bool {
    const known = &roots.known[row * roots.columns + d];
    if (known.* != 0) return known.* == 2;
    const answer = w.rootHere(occurrence, scope_index, t, d, roots, row);
    known.* = if (answer) 2 else 1;
    return answer;
}

/// `isRoot`'s answer, worked out.
pub fn rootHere(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, d: u32, roots: Roots, row: u32) bool {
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
pub fn inScopeOf(w: *Walk, occurrence: *const Occurrence, scope_index: u32, t: *const element.Tree, place: element.Place, root: u32) bool {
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
pub fn standaloneScope(w: *Walk) ?u32 {
    if (w.scope_level == 0) return null;
    return w.rooms[0].depthOf(w.scope_level - 1) orelse std.math.maxInt(u32);
}

// --- cascading ----------------------------------------------------------------------

/// The parts of the matched rules, the hints and the style attribute,
/// sorted from the weakest up.
pub fn gatherParts(w: *Walk, given: ?*const css.Element, matched: []const Matched, pseudo: u8) Error!void {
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
pub fn gatherCueParts(w: *Walk) Error!void {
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
pub fn matchCueSheets(w: *Walk, node: ?selectors.Target) Error!void {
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
pub fn decide(w: *Walk, writing: css.WritingMode, direction: css.Direction, only: ?[]const properties.Id, customs: bool) Error!void {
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

pub fn nextStamp(w: *Walk) void {
    w.stamp +%= 1;
    if (w.stamp == 0) {
        for (w.decisions) |*d| d.* = .{};
        w.stamp = 1;
    }
}

pub fn nextCustomStamp(w: *Walk) void {
    w.custom_stamp +%= 1;
    if (w.custom_stamp == 0) {
        for (w.custom_decisions.items()) |*d| d.* = .{};
        w.custom_stamp = 1;
    }
}

/// Whether a declaration found walking down decides a property: true
/// when it is the first that is not reverted away; a `revert` keyword
/// decides nothing but what is passed over below it.
pub fn considered(w: *const Walk, decision: *Decision, part: *const Part, value: anytype) bool {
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

pub fn decisionOf(w: *const Walk, property: properties.Id) ?*const properties.Declaration {
    const decision = &w.decisions[property];
    if (decision.stamp != w.stamp or !decision.decided) return null;
    const part = &w.parts.items()[decision.part];
    return &part.declared.declarationsOf(part.block)[decision.index];
}

pub fn partOf(w: *const Walk, property: properties.Id) *const Part {
    return &w.parts.items()[w.decisions[property].part];
}

/// The style of the box an element's boxes go into, past a parent
/// that is `display: contents` (CSS Display 3 §2.5): the nearest open
/// element's above it that makes boxes. Null where that is the
/// parent itself.
pub fn layoutParentOf(w: *const Walk, parent_style: ?*const css.Style) ?*const css.Style {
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
pub fn parentAt(w: *Walk, d: usize) ?*const element.Element {
    if (w.shadowAt(d)) |sh| if (sh.base == d) return null;
    return if (d > 0) w.levels.items()[d - 1].element else null;
}

/// The effective zoom of the parent of the open element at `d`: the
/// level above it, or its shadow tree's host (1.33).
pub fn parentZoomAt(w: *Walk, d: usize) f64 {
    if (w.shadowAt(d)) |sh| if (sh.base == d) return sh.host_zoom;
    return if (d > 0) w.levels.items()[d - 1].zoom else 1;
}

/// `style` unzoomed - its lengths divided by `zoom`, its effective
/// zoom - in the walk's arena: what a child inherits and works its
/// values out against (`computed.Context.parent_zoom`, 1.33). Made
/// once for a style and a zoom while it is kept (`unzoomed`).
pub fn unzoomedOf(w: *Walk, style: *const css.Style, zoom: f64) Error!*const css.Style {
    const h = (@intFromPtr(style) >> 4) ^ @as(usize, @truncate(@as(u64, @bitCast(zoom)) >> 32));
    const slot = &w.unzoomed[h % w.unzoomed.len];
    if (slot.style == style and slot.zoom == zoom) if (slot.copy) |copy| return copy;
    const context = computed.Context{ .memory = w.arena.memory(), .kept = &w.cascade.kept };
    const copy = try zoom_module.scaledStyle(&context, style, 1 / zoom);
    slot.* = .{ .style = style, .zoom = zoom, .copy = copy };
    return copy;
}

// --- shadow trees -----------------------------------------------------------------------

/// An HTML `slot`: one of a shadow tree assigned to another slot, none
/// of that one's `::slotted()` reaches it, as in Blink (row 19).
pub fn isSlot(e: *const element.Element) bool {
    return e.html and std.mem.eql(u8, e.name, "slot");
}

pub fn trimSpace(text: []const u8) []const u8 {
    return std.mem.trim(u8, text, " \t\n\r\x0C");
}

/// A name `exportparts` may give: one word, not `*` (row 19).
pub fn isPartName(name: []const u8) bool {
    if (name.len == 0 or std.mem.eql(u8, name, "*")) return false;
    for (name) |ch| switch (ch) {
        ' ', '\t', '\n', '\r', 0x0C, ':', ',' => return false,
        else => {},
    };
    return true;
}
