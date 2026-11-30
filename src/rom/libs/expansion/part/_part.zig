// SPDX-License-Identifier: MPL-2.0
//! The parts a reader adds while the system runs, and who is told of
//! them coming and going.
//!
//! **The chain.** Each part AddBoardPart adds is an entry of the
//! library's own: the BoardPart it hands out first, then the next entry
//! and whether the part was taken away. The entries follow the board's
//! own parts in the order they came, and nothing is ever taken out of
//! the chain: RemBoardPart marks an entry gone and leaves it where it is.
//! So FindBoardPart walks it without a lock - an entry is filled in
//! before it is linked, and each link is read once as it is followed -
//! from an interrupt as well, and a walk from a part taken away goes on
//! from where that part was. An entry's memory is the library's for as
//! long as the machine runs, as the part's tag list is its reader's: a
//! driver may hold a part that was taken away. A part added and taken
//! away again and again costs an entry each time.
//!
//! **Who is told.** A record per AddPartNotify on the base's list, with
//! the kind it asks about and the signals it wants: a part of that kind
//! added or taken away sends them to its task, which then looks with
//! FindBoardPart. A signal says something changed, not what: two changes
//! before the task looks are one.
//!
//! Who adds or takes away a part, and who asks to be told or stops,
//! holds `added_lock`.

const sdk = @import("sdk");
const exec = sdk.exec;
const st = sdk.expansion.systemtags;
const BoardPart = sdk.expansion.BoardPart;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;

/// One part AddBoardPart added: the part first, so that the part's
/// address is the entry's; `gone` 1 once RemBoardPart took it away.
pub const Added = extern struct {
    part: BoardPart = .{},
    next: ?*Added = null,
    gone: u32 = 0,
};

/// One AddPartNotify.
pub const Record = struct {
    node: exec.Node = .{},
    kind: u32,
    task: *exec.Task,
    signals: u32,
};

/// The chain's first entry, as a reader finds it.
pub fn first(eb: *const ExpansionBase) ?*Added {
    return @atomicLoad(?*Added, &eb.added, .acquire);
}

/// The entry after `entry`, as a reader finds it.
pub fn after(entry: *const Added) ?*Added {
    return @atomicLoad(?*Added, &entry.next, .acquire);
}

/// Whether `entry`'s part was taken away.
pub fn isGone(entry: *const Added) bool {
    return @atomicLoad(u32, &entry.gone, .acquire) != 0;
}

/// The entry that is `part`, where `part` is one of the chain's.
pub fn entryOf(eb: *const ExpansionBase, part: *const BoardPart) ?*Added {
    var at = first(eb);
    while (at) |entry| : (at = after(entry)) {
        if (&entry.part == part) return entry;
    }
    return null;
}

/// The lowest unit no part of `kind` there is has: the board's own are
/// numbered from 0 in its order, and a unit a part taken away had is
/// the next one's. The lock is held.
pub fn freeUnit(eb: *const ExpansionBase, kind: u32) u32 {
    const board: []const BoardPart = if (eb.parts) |parts| parts[0..eb.part_count] else &.{};
    var unit: u32 = 0;
    while (true) : (unit += 1) {
        if (!taken(eb, board, kind, unit)) return unit;
    }
}

fn taken(eb: *const ExpansionBase, board: []const BoardPart, kind: u32, unit: u32) bool {
    for (board) |part| {
        if (part.kind == kind and part.unit == unit) return true;
    }
    var at = first(eb);
    while (at) |entry| : (at = after(entry)) {
        if (!isGone(entry) and entry.part.kind == kind and entry.part.unit == unit) return true;
    }
    return false;
}

/// Every record that asks about `kind` told. The lock is held.
pub fn changed(eb: *ExpansionBase, kind: u32) void {
    const sys = eb.sys_base;
    var it = eb.part_notify.iterator();
    while (it.next()) |node| {
        const record: *Record = @alignCast(@fieldParentPtr("node", node));
        if (record.kind == st.PARTKIND_ANY or record.kind == kind) sys.Signal(record.task, record.signals);
    }
}
