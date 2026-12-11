// SPDX-License-Identifier: MIT
//! mbtowc: the multibyte character at `text` made a wide one in `to`,
//! `most` bytes looked at; the bytes it took, 0 for the NUL, -1 with
//! errno EILSEQ for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");
const _errno = @import("../context/_errno.zig");

/// Makes the multibyte character at `text` a wide one.
///
/// SYNOPSIS:
/// ```zig
/// fn mbtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -1252.
///
/// INPUTS:
/// - `to`: told the character; null when only its length is wanted.
/// - `text`: the bytes; null to ask whether the encoding has shift
///   states.
/// - `most`: how many bytes may be looked at.
///
/// RESULT:
/// The bytes the character took, 1 to 4; 0 when it is the NUL character,
/// which is stored too. -1 with errno EILSEQ when the bytes are no
/// character or `most` cuts one short; `to` is then left as it was. For a
/// null `text`: 0.
///
/// BEHAVIOR:
/// The character's UTF-8 is read and its code point stored: `é` is the
/// two bytes C3 A9 and the wide character U+00E9. Only well-formed UTF-8
/// is a character (`mblen` says what that leaves out). Each call begins
/// between two characters; `mbrtowc` reads one that comes in pieces.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mblen`, `wctomb`, `mbrtowc`, `mbstowcs`
pub fn mbtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize) callconv(.c) c_int {
    const bytes = text orelse return 0;
    var state: libc.mbstate_t = .{};
    var character: libc.wchar_t = 0;
    const took = _wide.next(base, &character, bytes, most, &state);
    if (took == _wide.invalid) return -1;
    if (took == _wide.incomplete) {
        _errno.set(base, libc.EILSEQ);
        return -1;
    }
    if (to) |place| place.* = character;
    return @intCast(took);
}
