// SPDX-License-Identifier: MPL-2.0
//! RemPartNotify: a request AddPartNotify made, ended.

const sdk = @import("sdk");
const expansion = sdk.expansion;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;
const _part = @import("_part.zig");

/// A request AddPartNotify made, ended and freed.
///
/// SYNOPSIS:
/// ```zig
/// fn RemPartNotify(eb: *ExpansionBase, notify: ?*expansion.PartNotify) void
/// ```
///
/// SINCE: 1.7. LVO -84.
///
/// INPUTS:
/// - `notify` - the request, as AddPartNotify answered it; null does
///   nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The request's task is sent nothing from now on, and the request is
/// freed. A signal sent before the call may still be pending.
///
/// CONTEXT:
/// - Waits: for the library's lock on the parts added, which is held
///   only while one is added or taken away.
/// - Interrupts: no.
/// - Locks: none held on return.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `notify` is gone on return.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddPartNotify`
///
/// EXAMPLES:
/// ```zig
/// eb.RemPartNotify(notify);
/// ```
pub fn RemPartNotify(eb: *ExpansionBase, notify: ?*expansion.PartNotify) void {
    const sys = eb.sys_base;
    const record: *_part.Record = @ptrCast(@alignCast(notify orelse return));
    sys.ObtainSemaphore(&eb.added_lock);
    sys.Remove(&record.node);
    sys.ReleaseSemaphore(&eb.added_lock);
    sys.FreeMem(record, @sizeOf(_part.Record));
}
