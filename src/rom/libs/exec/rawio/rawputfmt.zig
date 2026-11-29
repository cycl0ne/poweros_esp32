// SPDX-License-Identifier: MPL-2.0
//! RawPutFmt: formatted text out on the raw serial port and into the
//! system log, a whole line at a time.

const _rawio = @import("_rawio.zig");

const ExecBase = @import("../exec.zig").ExecBase;

/// Formats text as RawDoFmt does and writes it to exec's own console and
/// the system log, each line whole.
///
/// SYNOPSIS:
/// ```zig
/// fn RawPutFmt(_: *ExecBase, format_string: [*:0]const u8, data_stream: ?*const anyopaque) void
/// ```
///
/// SINCE: 1.48. LVO -624.
///
/// INPUTS:
/// - `format_string` - a RawDoFmt format.
/// - `data_stream` - the values, packed as RawDoFmt reads them
///   (`sdk.exec.fmtStream`); null gives 0 and null for each.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The text is held until a line of it is complete, then kept in the log
/// in one piece, the time since the boot and the writer in front of it -
/// `[  12.345678 exec] ` -, so two writers' lines never mix there,
/// whichever cores they run on. A task sends its lines to the port in its
/// turn, which it waits for while another task's line goes out, so the
/// port shows them in the log's order; an interrupt's go out at once.
/// A line longer than the call holds at once goes out in parts, in the
/// same turn. A newline goes out as carriage return and newline.
///
/// A line that starts with `LOG_MARK` and a level's digit is at that
/// level (`klog`): one below the level the log keeps goes nowhere, and
/// one that is not information has its level's letter after the front
/// (`W: `). What the call leaves open - text after its last newline -
/// goes out at once, and the writer's next call goes on with that line;
/// another writer's line closes it first.
///
/// CONTEXT:
/// - Waits: no, but it spins on the transmitter, and a task spins for its
///   turn while another task's line goes out - taking the turn over from
///   one that is not running: one that sent last from the caller's core,
///   or has sent nothing for 20 ms. A task that holds a spinlock or is
///   between Disable and Enable waits for no turn.
/// - Interrupts: safe; an interrupt's line does not wait for a turn, and
///   may go out in the middle of a task's on the port, though never in
///   the log - as does the line of a task that waits for none.
/// - Locks: none needed. It may be called holding any lock.
/// - Process: a Task will do. It works with no task at all.
///
/// OWNERSHIP:
/// Nothing is allocated. `format_string` and `data_stream` are the
/// caller's, read during the call.
///
/// NOTES:
/// This is the kernel's output, not a program's: it always goes to the
/// raw port and the log, whatever else the machine is doing.
/// `sdk.exec.kprintf` and `klog` call it with their values.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RawDoFmt`, `RawPutChar`, `ReadLog`, `LogControl`
///
/// EXAMPLES:
/// ```zig
/// const stream = sdk.exec.fmtStream(.{ @as(u32, 3), "sd0" });
/// sys.RawPutFmt("%u blocks on %s\n", &stream);
/// ```
pub fn RawPutFmt(_: *ExecBase, format_string: [*:0]const u8, data_stream: ?*const anyopaque) void {
    _rawio.putFormat(format_string, data_stream);
}
