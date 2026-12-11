// SPDX-License-Identifier: MIT
//! mbrtowc: the next multibyte character made a wide one in `to`, gone on
//! from `state`; the bytes it took, 0 for the NUL, (size_t)-2 when `most`
//! bytes end inside it, (size_t)-1 with errno EILSEQ for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes the next multibyte character a wide one, also when its bytes
/// come in pieces.
///
/// SYNOPSIS:
/// ```zig
/// fn mbrtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1284.
///
/// INPUTS:
/// - `to`: told the character once it is whole; null when it is not
///   wanted.
/// - `text`: the bytes; null stands for the empty string, and `to` is
///   then not written.
/// - `most`: how many bytes may be looked at.
/// - `state`: what was read of the character before, and what is kept of
///   it; null for a state of the opener's base that is this call's own.
///
/// RESULT:
/// - The bytes this call took to end the character, 1 to 4, and the
///   character in `to`; the state stands between two characters again.
/// - 0 when the character is the NUL one, which is stored.
/// - `(size_t)-2` when all `most` bytes were taken and the character
///   wants more: the state holds them, and the next call goes on with the
///   bytes that follow. `most` 0 answers this too.
/// - `(size_t)-1` with errno EILSEQ when a byte cannot stand where it
///   does; the state then stands between two characters, and `to` is as
///   it was.
///
/// BEHAVIOR:
/// The bytes are read as UTF-8, one after the other, from where `state`
/// says the character has come to: a character of three bytes may be
/// handed over as one byte, then two. Only well-formed UTF-8 is a
/// character - the shortest form of each, none of U+D800 to U+DFFF,
/// nothing above U+10FFFF - and the byte that breaks it is the error, at
/// once: the bytes before it are not looked at again.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe with a state of the caller's own; the state it
///   keeps when handed none is the opener's, and has no lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// A state is to be all zeros before its first use: `mbstate_t state =
/// {0};`.
///
/// SEE ALSO:
/// `mbrlen`, `wcrtomb`, `mbsrtowcs`, `mbsinit`, `mbtowc`
pub fn mbrtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) callconv(.c) usize {
    return _wide.next(base, to, text, most, state orelse &base.more.wide.mbrtowc);
}
