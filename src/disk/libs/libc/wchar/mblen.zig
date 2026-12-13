// SPDX-License-Identifier: MIT
//! mblen: how many bytes the multibyte character at `text` takes, `most`
//! looked at; 0 for the NUL, -1 with errno EILSEQ for none. Null asks
//! whether the encoding has states: 0.

const LibCBase = @import("../libc_base.zig").LibCBase;
const mbtowc = @import("mbtowc.zig").mbtowc;

/// Says how many bytes the multibyte character at `text` takes.
///
/// SYNOPSIS:
/// ```zig
/// fn mblen(base: *LibCBase, text: ?[*]const u8, most: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -1248.
///
/// INPUTS:
/// - `text`: the bytes; null to ask whether the encoding has shift
///   states.
/// - `most`: how many bytes may be looked at.
///
/// RESULT:
/// The bytes the character takes, 1 to 4; 0 when it is the NUL character.
/// -1 with errno EILSEQ when the bytes are no character, or are the
/// beginning of one that `most` cuts short - `most` 0 among them. For a
/// null `text`: 0, UTF-8 has no shift states.
///
/// BEHAVIOR:
/// `mbtowc` without a place to store the character. The encoding is
/// UTF-8, in every locale, and only its well-formed sequences are
/// characters: no longer form of a character that has a shorter one, no
/// half of a UTF-16 pair, nothing above U+10FFFF. Each call begins
/// between two characters: nothing is kept from the call before.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbtowc`, `mbrlen`
pub fn mblen(base: *LibCBase, text: ?[*]const u8, most: usize) callconv(.c) c_int {
    return mbtowc(base, null, text, most);
}
