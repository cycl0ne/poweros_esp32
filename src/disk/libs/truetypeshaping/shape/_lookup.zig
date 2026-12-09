// SPDX-License-Identifier: MIT
//! A lookup applied: to the whole run, or at one place of it.
//!
//! A lookup is a kind of work, flags, and a list of subtables; at each
//! glyph the first subtable that applies there is the one that does. `run`
//! takes a lookup through the run from its first glyph to its last, at
//! every glyph that carries the lookup's feature and that the lookup's
//! flags do not leave out - a lookup of the reverse kind from the last
//! glyph to the first. `nested` applies one at a single place, for a
//! context lookup; how deep that goes is bounded (`nesting_limit`), so
//! lookups that name each other end. And a table's work on a run is
//! counted (`Apply.spend`): each glyph a lookup comes by, each subtable
//! looked at there, each lookup applied from within one, and what the
//! subtables count of their own. When what the run has is spent, the
//! table does no more to it - so a table whose lists reach over each
//! other takes no more time than the run's length allows any table.
//!
//! An extension subtable only says where the real one is, with an offset
//! of 32 bits; it is followed here, once.

const _tables = @import("_tables.zig");
const Table = _tables.Table;
const _match = @import("_match.zig");
const Apply = _match.Apply;
const _context = @import("_context.zig");
const _gsub = @import("_gsub.zig");
const _gpos = @import("_gpos.zig");

const GSUB_CONTEXT = 5;
const GSUB_CHAINED = 6;
const GSUB_EXTENSION = 7;
const GSUB_REVERSE = 8;
const GPOS_CONTEXT = 7;
const GPOS_CHAINED = 8;
const GPOS_EXTENSION = 9;

const Lookup = struct {
    table: Table,
    kind: u32,
    flags: u32,
    mark_set: u32,
    subtables: u32,
};

/// The lookup of number `index` in the table's list.
fn find(apply: *const Apply, index: u32) ?Lookup {
    const list = apply.lookups;
    if (index >= list.count(0, 2, 2)) return null;
    const table = list.partAt(2 + index * 2);
    if (table.empty()) return null;
    const flags = table.word(2);
    return .{
        .table = table,
        .kind = table.word(0),
        .flags = flags,
        // The set's number stands after the subtables' offsets.
        .mark_set = if (flags & _match.LOOKUP_USE_MARK_SET != 0) table.word(6 + table.word(4) * 2) else 0,
        .subtables = table.count(4, 6, 2),
    };
}

/// A subtable and its kind, an extension followed.
const Subtable = struct { table: Table, kind: u32 };

fn subtable(apply: *const Apply, lookup: Lookup, index: u32) Subtable {
    const table = lookup.table.partAt(6 + index * 2);
    const extension: u32 = if (apply.kind == .substitute) GSUB_EXTENSION else GPOS_EXTENSION;
    if (lookup.kind != extension) return .{ .table = table, .kind = lookup.kind };
    if (table.word(0) != 1 or table.word(2) == extension) return .{ .table = Table.none, .kind = 0 };
    return .{ .table = table.partAtLong(4), .kind = table.word(2) };
}

/// Applies the first of `lookup`'s subtables that applies at `at`.
/// Answers the place to go on from, or null when none does.
fn applyAt(apply: *Apply, lookup: Lookup, at: u32) ?u32 {
    for (0..lookup.subtables) |index| {
        if (!apply.spend()) return null;
        const sub = subtable(apply, lookup, @intCast(index));
        if (sub.table.empty()) continue;
        const next = switch (apply.kind) {
            .substitute => switch (sub.kind) {
                GSUB_CONTEXT => _context.context(apply, sub.table, at),
                GSUB_CHAINED => _context.chained(apply, sub.table, at),
                else => _gsub.substitute(apply, sub.kind, sub.table, at),
            },
            .position => switch (sub.kind) {
                GPOS_CONTEXT => _context.context(apply, sub.table, at),
                GPOS_CHAINED => _context.chained(apply, sub.table, at),
                else => _gpos.position(apply, sub.kind, sub.table, at),
            },
        };
        if (next) |place| return place;
        if (apply.buffer.failed) return null;
    }
    return null;
}

/// Applies the lookup of number `index` at `at`, from within a lookup.
/// Whether it applied.
pub fn nested(apply: *Apply, index: u32, at: u32) bool {
    if (apply.depth + 1 >= _match.nesting_limit) return false;
    if (!apply.spend()) return false;
    const lookup = find(apply, index) orelse return false;
    const flags = apply.flags;
    const mark_set = apply.mark_set;
    apply.flags = lookup.flags;
    apply.mark_set = lookup.mark_set;
    apply.depth += 1;
    const applied = applyAt(apply, lookup, at) != null;
    apply.depth -= 1;
    apply.flags = flags;
    apply.mark_set = mark_set;
    return applied;
}

/// The glyphs a lookup's subtables may apply at (since 1.15): from the
/// least to the most of the glyphs their first coverages list. Every
/// kind of subtable asks the coverage it starts from about the glyph it
/// is applied at before it does or counts anything - that of the first
/// glyph of a context's sequence, the subtable's own for the others -
/// and does nothing where the glyph is not there; a glyph outside the
/// reach is in none of them. Each entry of a coverage is read, not only
/// its ends, as a list out of order is still searched.
///
/// Read for a lookup of `reach_least` subtables or more, and only while
/// there is less to read than looking at each subtable for each of
/// `glyphs` glyphs would be; else every glyph is within reach. Noto Sans
/// CJK's `ccmp` has 268 subtables, each of one glyph that no kana or
/// kanji is.
const Reach = struct {
    least: u32 = 0,
    most: u32 = 0xFFFF_FFFF,

    fn has(reach: Reach, glyph: u32) bool {
        return glyph >= reach.least and glyph <= reach.most;
    }

    fn of(apply: *const Apply, lookup: Lookup, glyphs: u32) Reach {
        if (lookup.subtables < reach_least) return .{};
        var room = @as(u64, lookup.subtables) * glyphs;
        var reach: Reach = .{ .least = 0xFFFF_FFFF, .most = 0 };
        for (0..lookup.subtables) |index| {
            const sub = subtable(apply, lookup, @intCast(index));
            if (sub.table.empty()) continue;
            const listed = firstCoverage(apply, sub);
            switch (listed.word(0)) {
                1 => {
                    const count = listed.count(2, 4, 2);
                    if (count >= room) return .{};
                    room -= count + 1;
                    for (0..count) |entry| reach.widen(listed.word(4 + @as(u32, @intCast(entry)) * 2), null);
                },
                2 => {
                    const count = listed.count(2, 4, 6);
                    if (count >= room) return .{};
                    room -= count + 1;
                    for (0..count) |entry| {
                        const range = 4 + @as(u32, @intCast(entry)) * 6;
                        reach.widen(listed.word(range), listed.word(range + 2));
                    }
                },
                // A coverage of no format it reads lists no glyph.
                else => {},
            }
        }
        return reach;
    }

    /// The reach grown to `first`, and to `last` where given.
    fn widen(reach: *Reach, first: u32, last: ?u32) void {
        reach.least = @min(reach.least, first);
        reach.most = @max(reach.most, last orelse first);
    }
};

/// How many subtables a lookup has at least for its reach to be read.
const reach_least = 8;

/// The coverage a subtable asks first about the glyph it is applied at.
/// Nothing for a format no subtable of its kind reads.
fn firstCoverage(apply: *const Apply, sub: Subtable) Table {
    const contextual: u32 = if (apply.kind == .substitute) GSUB_CONTEXT else GPOS_CONTEXT;
    const chained: u32 = if (apply.kind == .substitute) GSUB_CHAINED else GPOS_CHAINED;
    const table = sub.table;
    if (sub.kind == contextual) return switch (table.word(0)) {
        1, 2 => table.partAt(2),
        3 => table.partAt(6),
        else => Table.none,
    };
    if (sub.kind == chained) return switch (table.word(0)) {
        1, 2 => table.partAt(2),
        // Behind the coverages of what stands before.
        3 => table.partAt(6 + table.word(2) * 2),
        else => Table.none,
    };
    return table.partAt(2);
}

/// Whether `lookup` goes through the run from its end.
fn reverses(apply: *const Apply, lookup: Lookup) bool {
    if (apply.kind != .substitute or lookup.subtables == 0) return false;
    return subtable(apply, lookup, 0).kind == GSUB_REVERSE;
}

/// Applies the lookup of number `index` to the whole run: at every glyph
/// that has one of the bits `mask` and that the lookup sees. `value` is
/// the feature's.
pub fn run(apply: *Apply, index: u32, mask: u32, value: u32) void {
    const lookup = find(apply, index) orelse return;
    const buffer = apply.buffer;
    apply.flags = lookup.flags;
    apply.mark_set = lookup.mark_set;
    apply.mask = mask;
    apply.value = value;
    apply.depth = 0;
    apply.reversing = reverses(apply, lookup);
    if (apply.reversing) {
        var at = buffer.len;
        while (at > 0) {
            at -= 1;
            if (!apply.spend()) return;
            const item = &buffer.items[at];
            if (item.mask & mask == 0 and item.forms & apply.forms == 0) continue;
            if (apply.skips(item)) continue;
            apply.startAt(item);
            _ = applyAt(apply, lookup, at);
        }
        return;
    }
    var reach: ?Reach = null;
    var at: u32 = 0;
    while (at < buffer.len and !buffer.failed) {
        if (!apply.spend()) return;
        const item = &buffer.items[at];
        if ((item.mask & mask != 0 or item.forms & apply.forms != 0) and !apply.skips(item)) {
            const length = buffer.len;
            apply.startAt(item);
            // A glyph none of the subtables lists first: none applies,
            // and what looking at each costs is spent (since 1.15).
            if (reach == null) reach = Reach.of(apply, lookup, buffer.len - at);
            if (!reach.?.has(item.glyph)) {
                apply.work -= @min(apply.work, lookup.subtables);
                at += 1;
                continue;
            }
            if (applyAt(apply, lookup, at)) |next| {
                // The place it names, as long as that gets the run on:
                // further along, or the same place in a shorter run.
                at = if (next > at or buffer.len < length) next else at + 1;
                continue;
            }
        }
        at += 1;
    }
}
