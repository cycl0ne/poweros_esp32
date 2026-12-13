// SPDX-License-Identifier: MIT
//! system: a command line run by a shell, and waited for; its return
//! code, -1 with errno when no shell could be started. Null asks whether
//! there is a shell: not 0.

const sdk = @import("sdk");
const dos = sdk.dos;
const LibCBase = @import("../libc_base.zig").LibCBase;
const utility = sdk.utility;
const _stream = @import("../stdio/_stream.zig");
const _errno = @import("../context/_errno.zig");

/// Runs a command line in a shell and waits for it.
///
/// SYNOPSIS:
/// ```zig
/// fn system(base: *LibCBase, command: ?[*:0]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -352.
///
/// INPUTS:
/// - `command`: the line, as it would be typed at the shell: a command
///   with its arguments, redirections and all. Null to ask whether a
///   shell is there.
///
/// RESULT:
/// For null: 1, a shell is always there. Otherwise the return code of the
/// last command the line ran - 0, or dos's 5 (a warning), 10 (an error)
/// and 20 (a failure), or whatever the command answered; a command the
/// shell does not find answers the shell's own code for that. -1 with
/// errno when no shell could be started at all: ENOMEM, or what dos
/// failed with.
///
/// BEHAVIOR:
/// Everything the opener's streams hold is written out first, so that
/// what the program wrote stands before what the command writes. Then
/// dos's `SystemTagList` runs the line in a shell of its own, on a
/// process of its own, and the call waits for it. The shell is handed
/// copies of the calling process's local variables - what `setenv` set
/// among them -, its current directory and its path, and it reads and
/// writes the opener's standard input and output: the process's own, or
/// the file `freopen` put in their place.
///
/// CONTEXT:
/// - Waits: yes: for the command to end.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it.
/// - Process: a Process.
///
/// NOTES:
/// The answer is the command's return code itself, not a status to be
/// taken apart: there are no `WEXITSTATUS` and its like here. What the
/// command changes of its own variables or directory is gone with its
/// shell.
///
/// SEE ALSO:
/// `getenv`, `setenv`
pub fn system(base: *LibCBase, command: ?[*:0]const u8) callconv(.c) c_int {
    if (command == null) return 1;
    _ = _stream.flushAll(base);
    // The command reads and writes what the program does: the handles
    // `freopen` put under stdin and stdout, when it did.
    var tags: [3]utility.TagItem = @splat(.{ .tag = utility.TAG_DONE, .data = 0 });
    var count: usize = 0;
    const input = base.streams.standard[0].handle;
    const output = base.streams.standard[1].handle;
    if (input != null and input != base.dos.Input()) {
        tags[count] = .{ .tag = dos.SYS_Input, .data = @intFromPtr(input) };
        count += 1;
    }
    if (output != null and output != base.dos.Output()) {
        tags[count] = .{ .tag = dos.SYS_Output, .data = @intFromPtr(output) };
        count += 1;
    }
    const code = base.dos.SystemTagList(command, &tags);
    if (code == -1) {
        _errno.set(base, _stream.dosError(base));
        return -1;
    }
    return code;
}
