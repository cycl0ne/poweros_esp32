// SPDX-License-Identifier: MIT
//! Custom properties (moved out of cascade.zig): the maps of an
//! element's own and inherited ones, registered properties' initial
//! values, and `var()` substituted in them.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const computed = @import("../computed.zig");
const custom = @import("../custom.zig");
const intern = @import("../intern.zig");
const element_mod = @import("../element.zig");
const cascade_mod = @import("../cascade.zig");
const Error = cascade_mod.Error;
const Walk = cascade_mod.Walk;
const cascade_compute = @import("compute.zig");
const sameEntries = cascade_compute.sameEntries;
const wideOfText = cascade_compute.wideOfText;
const ownEntry = cascade_compute.ownEntry;
const inSheet = cascade_compute.inSheet;
const Ranked = cascade_compute.Ranked;

/// A custom property's computed value on an element; `kept` once its
/// text is the one the styles keep, ended by a 0 (`customGroup`).
pub const CustomEntry = struct { number: u32, kept: bool = false, value: custom.Value };

/// An element's custom properties, by number; shared with its parent's
/// when it declares none.
pub const CustomMap = struct {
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

    pub fn find(map: *const CustomMap, number: u32) ?custom.Value {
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
    pub fn iterator(map: *const CustomMap) Entries {
        return .{ .own = map.entries, .base = if (map.base) |b| b.entries else &.{} };
    }

    const Entries = struct {
        own: []const CustomEntry,
        base: []const CustomEntry,
        i: usize = 0,
        j: usize = 0,

        pub fn next(it: *Entries) ?*const CustomEntry {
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
pub const most_differing = 32;

pub const empty_customs = CustomMap{};

/// A custom property an element declares: its number, and the text of
/// the declaration that decides it - in its sheet, which stays as it is
/// while the sheets are in order, or, from a style attribute or the
/// hints, which may be others' as the element is styled again, a copy
/// kept with the map (`Cascade.ownKey`, `keepOwn`).
pub const OwnCustom = struct { number: u32, len: u32, text: [*]const u8 };

/// The maps of custom properties worked out, by what they were worked
/// out of: where an element styled again - with the parent's map it had
/// and the same declarations of its own - finds the map it had
/// (`Cascade.customProperties`). What else they are made of, the
/// registered properties and their initial values, changes only as the
/// sheets are put in order again or the cascade is reset, and the table
/// is emptied there; the maps are in the arena.
pub const CustomMaps = struct {
    table: intern.Table(CustomMap) = .{},

    pub fn deinit(set: *CustomMaps, table: Memory) void {
        set.table.deinit(table);
    }

    pub fn clear(set: *CustomMaps, table: Memory) void {
        set.table.clear(table);
    }

    /// A step of the hash of a parent's map and declarations (`ownKey`):
    /// a word put in.
    pub fn mix(h: u64, word: u64) u64 {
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
pub fn sameOwn(a: []const OwnCustom, b: []const OwnCustom) bool {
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
pub const CustomGroups = struct {
    table: intern.Table(CustomMap) = .{},

    pub fn deinit(set: *CustomGroups, table: Memory) void {
        set.table.deinit(table);
    }

    pub fn clear(set: *CustomGroups, table: Memory) void {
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

/// The element's custom properties: its parent's, with those it
/// declares put over them and worked out.
pub fn customProperties(w: *Walk, parent: *const CustomMap, builder: ?*computed.Builder) Error!*const CustomMap {
    const values_memory = w.arena.memory();
    // Whether the parent has a registered one that does not inherit.
    const resets = for (w.cascade.index.not_inherited.items()) |number| {
        if (parent.find(number) != null) break true;
    } else false;
    if (w.custom_decided.len == 0 and !resets) return parent;
    // One whose value may read the element's attributes (`attr()`,
    // 1.47) is worked out against its element, and not kept.
    const reads_attributes = ownMentionsAttr(w);
    // Worked out before of the same parent's map and the same
    // declarations, as an element is styled again: that map. Not
    // with the builder, whose element's font and colour the
    // registered properties compute by.
    const keyed = builder == null and !reads_attributes;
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
    if (reads_attributes and w.depth > 0) work.element = w.open.items()[w.depth - 1];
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

/// Whether a custom property the element declares may name `attr()`
/// (1.47): its value then the element's own.
pub fn ownMentionsAttr(w: *const Walk) bool {
    const parts = w.parts.items();
    const decisions = w.custom_decisions.items();
    for (w.custom_decided.items()) |number| {
        const d = decisions[number];
        const part = &parts[d.part];
        if (custom.mentionsAttr(part.declared.customsOf(part.block)[d.index].value)) return true;
    }
    return false;
}

/// The declarations that decide the element's custom properties, in
/// the order `decide` found them, put in `own_key`, and their hash
/// with the parent's map: a declaration in a sheet hashed by where
/// its text is, one of the style attribute or the hints by its text.
pub fn ownKey(w: *Walk, parent: *const CustomMap) Error!u64 {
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
pub fn keepOwn(w: *Walk) Error![]const OwnCustom {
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
pub fn declaresRegistered(w: *const Walk) bool {
    if (w.cascade.index.registered.len == 0) return false;
    for (w.custom_decided.items()) |number| {
        if (w.cascade.registeredOf(number) != null) return true;
    }
    return false;
}

/// The custom property the element declares, `number`, put at the end
/// of `list` (whose room it has) as it is declared: a CSS-wide
/// keyword taken at once, the parent's value or none.
pub fn ownCustom(w: *Walk, list: *List(Pending), parent: *const CustomMap, number: u32) void {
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
pub fn keepStyle(w: *Walk, b: *const computed.Builder, custom_group: *const css.Custom) Error!*const css.Style {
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
pub fn customGroup(w: *Walk, map: *const CustomMap) Error!*const css.Custom {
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
pub fn keepGroup(w: *Walk, map: *const CustomMap, h: u64, in_order: []const css.CustomProperty) Error!*const css.Custom {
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
pub fn keepMap(w: *Walk, map: *const CustomMap) Error!void {
    if (w.cascade.lock == null or map.parent == null) return;
    try w.cascade.custom_maps.put(w.cascade.tables, w.cascade.lock, map);
}

/// A custom property's name as the styles keep it.
pub fn keptName(w: *Walk, number: u32) Error![*:0]const u8 {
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
pub fn initialOf(w: *Walk, number: u32) Error!?custom.Value {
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
    const b = try w.takeBuilder();
    defer w.giveBuilder();
    b.begin(&context);
    const text = (try w.registeredValue(r.registration, initial.text, b)) orelse initial.text;
    const value = try custom.valueOf(w.memory, text);
    while (w.cascade.initials.len <= number) if (!w.cascade.initials.append(w.memory, null)) return error.OutOfMemory;
    w.cascade.initials.items()[number] = value;
    return value;
}

/// A registered property's value: null when its syntax does not take
/// it; with an element's builder, as the syntax computes it (kept
/// with the styles), else as it is.
pub fn registeredValue(w: *Walk, registration: *const custom.Registration, text: []const u8, builder: ?*computed.Builder) Error!?[]const u8 {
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

// --- custom properties -----------------------------------------------------------------

/// How deep custom properties naming others are worked out: one that
/// names its way deeper is invalid (`CustomWork`).
pub const custom_work_depth = 64;

/// How many of `CustomWork`'s depths keep the memory they work in from
/// one value to the next (`Cascade.custom_rooms`): a chain of names
/// deeper than that is rare, and each deeper one would keep its own.
pub const kept_rooms = 4;

pub const Pending = struct {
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
pub const CustomWork = struct {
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
    /// The element whose attributes `attr()` reads (1.47); null where
    /// its declarations name none.
    element: ?*const element_mod.Element = null,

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
        const ok = try custom.substituteIn(c.memory, room, entry.value.text, .{ .context = w, .variable = variable, .attribute = if (w.element != null) attribute else null }, depth);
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

    fn attribute(context: *anyopaque, name: []const u8) ?[]const u8 {
        const w: *CustomWork = @ptrCast(@alignCast(context));
        const a = w.element.?.attribute(name, "") orelse return null;
        return a.value;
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
pub const substitution_slots = 64;

/// A value with var() in it as it was read last.
pub const Substituted = struct {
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
    /// An `attr()` in it read the element's attributes (1.47): it is
    /// that element's, not found again for another.
    read_attribute: bool = false,

    pub fn clear(s: *Substituted, m: Memory) void {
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
pub const MapResolver = struct {
    walk: *Walk,
    map: *const CustomMap,
    /// The element styled, whose attributes `attr()` reads (1.47); null
    /// where none is.
    element: ?*const element_mod.Element = null,
    /// An `attr()` read one of its attributes: what was put in is the
    /// element's own.
    read_attribute: bool = false,

    pub fn resolver(r: *MapResolver) custom.Resolver {
        return .{ .context = r, .variable = variable, .attribute = if (r.element != null) attribute else null };
    }

    fn attribute(context: *anyopaque, name: []const u8) ?[]const u8 {
        const r: *MapResolver = @ptrCast(@alignCast(context));
        r.read_attribute = true;
        const a = r.element.?.attribute(name, "") orelse return null;
        return a.value;
    }

    fn variable(context: *anyopaque, name: []const u8, depth: u32) Error!?custom.Value {
        _ = depth;
        const r: *MapResolver = @ptrCast(@alignCast(context));
        const number = r.walk.cascade.names.find(name) orelse return null;
        if (r.map.find(number)) |v| return v;
        return r.walk.initialOf(number);
    }
};
