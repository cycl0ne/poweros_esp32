// SPDX-License-Identifier: MPL-2.0
//! AddBoardPart: a part a reader found while the system runs, added to
//! the board's.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const st = sdk.expansion.systemtags;
const BoardPart = sdk.expansion.BoardPart;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;
const _part = @import("_part.zig");
const kindName = @import("../expansion_init.zig").kindName;

/// A part a reader found while the system runs, added to the board's.
///
/// SYNOPSIS:
/// ```zig
/// fn AddBoardPart(eb: *ExpansionBase, tags: [*]const utility.TagItem) ?*const BoardPart
/// ```
///
/// SINCE: 1.7. LVO -72.
///
/// INPUTS:
/// - `tags` - the part's tag list, as a board writes one for a
///   SYSTAG_Part: PART_Kind and every other fact about the part.
///
/// RESULT:
/// The part, as FindBoardPart answers it from now on; null without
/// memory, or for a list without PART_Kind.
///
/// BEHAVIOR:
/// The part is made as the library makes each of the board's at its
/// start: named by its PART_ChipName, or by its kind where it has none,
/// with its kind and its chip. Its unit is the lowest no part of its
/// kind has - after the board's own, which are numbered in the board's
/// order, and a unit a part taken away had is free again. FindBoardPart
/// answers it after the board's parts, in the order the parts were
/// added, at once and from every task. Every request AddPartNotify made
/// for its kind, or for every kind, is signalled.
///
/// CONTEXT:
/// - Waits: for memory, and for the library's lock on the parts added,
///   which is held only while one is added or taken away.
/// - Interrupts: no.
/// - Locks: none held on return.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `tags`, and whatever its items point at, stay the caller's, and are
/// kept for as long as the machine runs: a driver that holds the part
/// reads them, after RemBoardPart as well. The part is the library's,
/// for as long as the machine runs.
///
/// NOTES:
/// A reader's call, not a driver's: the board describes the machine, a
/// reader adds what the firmware describes only while it runs - the
/// devices its code names after its start -, and a driver asks
/// (FindBoardPart), and hears of a part of its kind arriving
/// (AddPartNotify).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RemBoardPart`, `FindBoardPart`, `AddPartNotify`
///
/// EXAMPLES:
/// ```zig
/// // The reader's own, for as long as the machine runs.
/// bridge.tags = .{
///     .{ .tag = st.PART_Kind, .data = st.PARTKIND_PCI },
///     .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
///     .{ .tag = st.PART_Label, .data = @intFromPtr(path) },
///     .{ .tag = utility.TAG_DONE, .data = 0 },
/// };
/// bridge.part = eb.AddBoardPart(&bridge.tags) orelse return;
/// ```
pub fn AddBoardPart(eb: *ExpansionBase, tags: [*]const utility.TagItem) ?*const BoardPart {
    const sys = eb.sys_base;
    const ub = eb.utility_base;
    const kind_item = ub.FindTagItem(st.PART_Kind, tags) orelse return null;
    const kind: u32 = @truncate(kind_item.data);
    const memory = sys.AllocMem(@sizeOf(_part.Added), exec.MEMF_CLEAR) orelse return null;
    const entry: *_part.Added = @ptrCast(@alignCast(memory));
    const name: [*:0]const u8 = @ptrFromInt(ub.GetTagData(st.PART_ChipName, @intFromPtr(kindName(kind)), tags));
    sys.ObtainSemaphore(&eb.added_lock);
    defer sys.ReleaseSemaphore(&eb.added_lock);
    entry.* = .{ .part = .{
        .node = .{ .type = .board, .name = name },
        .kind = kind,
        .chip = @truncate(ub.GetTagData(st.PART_Chip, st.CHIP_NONE, tags)),
        .unit = _part.freeUnit(eb, kind),
        .tags = tags,
    } };
    // Filled in first, linked after: a reader that finds the link finds
    // the part whole.
    if (eb.added_tail) |tail| {
        @atomicStore(?*_part.Added, &tail.next, entry, .release);
    } else {
        @atomicStore(?*_part.Added, &eb.added, entry, .release);
    }
    eb.added_tail = entry;
    _part.changed(eb, kind);
    return &entry.part;
}
