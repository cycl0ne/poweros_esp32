// SPDX-License-Identifier: MIT
//! fwide: a stream's orientation asked for, and set when it has none:
//! above 0 wide, below 0 bytes, 0 none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Asks for a stream's orientation, and sets it when it has none.
///
/// SYNOPSIS:
/// ```zig
/// fn fwide(base: *LibCBase, stream: *libc.FILE, mode: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1428.
///
/// INPUTS:
/// - `stream`: the stream.
/// - `mode`: above 0 to make it a wide stream, below 0 one of bytes, 0
///   only to ask.
///
/// RESULT:
/// Above 0 for a wide stream, below 0 for one of bytes, 0 for one that
/// has no orientation, after the call.
///
/// BEHAVIOR:
/// An orientation once set stays until the stream is closed or `freopen`
/// has it opened anew. The calls that read and write wide characters set
/// "wide" on a stream that has none.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe on a stream no other task uses.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// The calls that read and write bytes set no orientation: a stream only
/// they have used answers 0, and can still be made a wide one. Nothing is
/// refused by an orientation either - wide characters are UTF-8 on every
/// stream, so the two kinds of call may be mixed, where C leaves that
/// undefined.
///
/// SEE ALSO:
/// `fgetwc`, `fputwc`, `freopen`
pub fn fwide(_: *LibCBase, stream: *libc.FILE, mode: c_int) callconv(.c) c_int {
    const one = _stream.of(stream);
    if (one.flags & (_wstream.F_WIDE | _wstream.F_BYTES) == 0) {
        if (mode > 0) one.flags |= _wstream.F_WIDE;
        if (mode < 0) one.flags |= _wstream.F_BYTES;
    }
    if (one.flags & _wstream.F_WIDE != 0) return 1;
    if (one.flags & _wstream.F_BYTES != 0) return -1;
    return 0;
}
