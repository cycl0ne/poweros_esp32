// SPDX-License-Identifier: MPL-2.0
//! DropArgStr: the argument line taken out of a handle it was lent to.

const sdk = @import("sdk");
const dos = sdk.dos;
const DosBase = @import("../dos_base.zig").DosBase;
const buffered = @import("../file/_file.zig");

/// Takes the argument line RunCommand lent a handle out of it.
///
/// SYNOPSIS:
/// ```zig
/// fn DropArgStr(db: *DosBase, file: ?*dos.FileHandle) bool
/// ```
///
/// SINCE: 1.30. LVO -652.
///
/// INPUTS:
/// - `file` - the handle: the command's `Input()`. Null answers false.
///
/// RESULT:
/// True when the handle held a lent argument line, which it holds no
/// more. False when it held none: nothing of it changed.
///
/// BEHAVIOR:
/// RunCommand hands a command its arguments twice: as the line the
/// command is called with, which is GetArgStr's too, and as what
/// `Input()` has read ahead, where ReadArgs finds them. A command that
/// takes its arguments from the line itself would meet them again as the
/// first bytes it reads from its input, in front of what was typed or
/// redirected to it. This call takes them out: what is left of the line
/// is dropped unread, with whatever UnGetC pushed back onto it, and the
/// next read asks the file or the console.
///
/// Nothing is read and nothing written, and the file's position does not
/// move. GetArgStr's line stays. A line that was read to its end is gone
/// already, and the answer is false. After the command RunCommand puts
/// the handle's buffer back as it was, dropped line or not.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none; a handle is its user's alone.
/// - Process: a plain task may call it.
///
/// OWNERSHIP:
/// The line stays RunCommand's, which frees it when the command returns.
///
/// NOTES:
/// A command that calls ReadArgs must not call this first: ReadArgs
/// would then wait for a line from the console.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RunCommand`, `GetArgStr`, `ReadArgs`
///
/// EXAMPLES:
/// ```zig
/// // The arguments were cut from `args`: what Input() gives is input.
/// _ = dos_lib.DropArgStr(dos_lib.Input());
/// ```
pub fn DropArgStr(db: *DosBase, file: ?*dos.FileHandle) bool {
    _ = db;
    const fh = file orelse return false;
    return buffered.dropLent(fh);
}
