// SPDX-License-Identifier: MPL-2.0
//! expansion.library as a library: its base, and the Expunge vector that
//! keeps it in memory.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const BoardPart = sdk.expansion.BoardPart;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const Added = @import("part/_part.zig").Added;

/// The base: the system tag list it was started with, one BoardPart per
/// part on it, in the board's order, the parts readers added since, and
/// the disks' device nodes kept until dos.library is up.
pub const ExpansionBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    utility_base: *UtilityBase,
    /// The system tag list's root. Never null: a board without one gets
    /// `empty_list`.
    system: [*]const utility.TagItem,
    /// The parts, in one allocation of `part_count`.
    parts: ?[*]BoardPart = null,
    part_count: u32 = 0,
    /// The parts AddBoardPart added, in the order they came: the chain's
    /// first entry and its last (part/_part.zig). An entry stays on it
    /// for as long as the machine runs.
    added: ?*Added = null,
    added_tail: ?*Added = null,
    /// The AddPartNotify requests.
    part_notify: exec.List = .{},
    /// Held by who adds or takes away a part, and by who asks to be told
    /// of them or stops: a semaphore, so that FindBoardPart, which takes
    /// nothing, is never held up by it.
    added_lock: exec.SignalSemaphore = .{},
    /// The BootNodes AddBootNode kept, by boot priority, until
    /// EnterBootNodes hands them to dos. Under `boot_lock`, a semaphore:
    /// who holds it opens dos.library and adds to its list.
    boot_nodes: exec.List = .{},
    boot_lock: exec.SignalSemaphore = .{},
    /// The drive NoteBootDrive kept - the system's, on the disk the
    /// firmware started from - its boot priority, and whether there is
    /// one. Under `boot_lock`.
    boot_drive: [32:0]u8 = @splat(0),
    boot_drive_pri: i32 = 0,
    boot_drive_known: bool = false,
};

/// What SystemTags answers on a machine whose ROM carries no system tag
/// list: a list with nothing in it, so a caller never has to test for
/// null.
pub const empty_list = [_]utility.TagItem{.{ .tag = utility.TAG_DONE, .data = 0 }};

/// LibExpunge: a module in the ROM stays, and what it hands out is kept
/// by everything that asked.
pub fn expunge(_: *exec.Library) callconv(.c) ?*anyopaque {
    return null;
}
