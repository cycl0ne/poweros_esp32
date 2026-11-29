// SPDX-License-Identifier: MPL-2.0
//! FindBoardPart: a part of the board, by kind and chip.

const sdk = @import("sdk");
const st = sdk.expansion.systemtags;
const BoardPart = sdk.expansion.BoardPart;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;
const _part = @import("_part.zig");

/// The next part of the board after `old` whose kind and chip match.
///
/// SYNOPSIS:
/// ```zig
/// fn FindBoardPart(eb: *ExpansionBase, old: ?*const BoardPart, kind: u32, chip: u32) ?*const BoardPart
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `old` - the part to go on from, as this call gave it - one taken away
///   since as well; null starts at the board's first part.
/// - `kind` - PARTKIND_*, or PARTKIND_ANY for every kind.
/// - `chip` - CHIP_*, or CHIP_ANY for every chip.
///
/// RESULT:
/// The part, or null when there is no further one.
///
/// BEHAVIOR:
/// The board's parts come first, in the order the board lists them, so
/// the first I2C bus found is unit 0; then the parts AddBoardPart added,
/// in the order they came, without those RemBoardPart took away. Passing
/// each answer back as `old` walks every match; a walk that goes on from
/// a part taken away meanwhile goes on from where that part was.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: yes; nothing is locked.
/// - Locks: none needed: the board's parts are made once, at the library's
///   init, and never change; a part added is whole before it can be found,
///   and one taken away stays where it was.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The library's, for as long as the machine runs - one taken away as
/// well. The caller reads it and never changes it.
///
/// NOTES:
/// A part's facts are in its tags: `ub.GetTagData(PART_Address, 0,
/// part.tags)`. A part that is added after the caller looked is not among
/// what it found: a driver whose part can come later asks to be told
/// (AddPartNotify).
///
/// BUGS:
/// An `old` that is not one of the library's parts starts at the first.
///
/// SEE ALSO:
/// `SystemTags`, `AddBoardPart`, `AddPartNotify`,
/// sdk/libs/expansion/systemtags.zig
///
/// EXAMPLES:
/// ```zig
/// const slot = eb.FindBoardPart(null, st.PARTKIND_SDSLOT, st.CHIP_ANY) orelse return null;
/// const clock = BoardPin.of(ub.GetTagData(st.PART_PinClock, 0, slot.tags));
/// ```
pub fn FindBoardPart(eb: *ExpansionBase, old: ?*const BoardPart, kind: u32, chip: u32) ?*const BoardPart {
    const board: []const BoardPart = if (eb.parts) |parts| parts[0..eb.part_count] else &.{};
    var index: usize = 0;
    var added = _part.first(eb);
    if (old) |previous| {
        if (indexOf(board, previous)) |at| {
            index = at + 1;
        } else if (_part.entryOf(eb, previous)) |entry| {
            index = board.len;
            added = _part.after(entry);
        }
    }
    while (index < board.len) : (index += 1) {
        if (matches(&board[index], kind, chip)) return &board[index];
    }
    while (added) |entry| : (added = _part.after(entry)) {
        if (!_part.isGone(entry) and matches(&entry.part, kind, chip)) return &entry.part;
    }
    return null;
}

/// Where `part` is among the board's own parts; null where it is none of
/// them.
fn indexOf(board: []const BoardPart, part: *const BoardPart) ?usize {
    for (board, 0..) |*mine, at| {
        if (mine == part) return at;
    }
    return null;
}

fn matches(part: *const BoardPart, kind: u32, chip: u32) bool {
    if (kind != st.PARTKIND_ANY and part.kind != kind) return false;
    return chip == st.CHIP_ANY or part.chip == chip;
}
