// SPDX-License-Identifier: MIT
//! mbrlen: how many bytes the next multibyte character takes, gone on
//! from `state`; 0 for the NUL, (size_t)-2 when `most` bytes end inside
//! it, (size_t)-1 with errno EILSEQ for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Says how many bytes the next multibyte character takes, gone on from a
/// state.
///
/// SYNOPSIS:
/// ```zig
/// fn mbrlen(base: *LibCBase, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1280.
///
/// INPUTS:
/// - `text`: the bytes; null stands for the empty string.
/// - `most`: how many bytes may be looked at.
/// - `state`: what was read of the character before, and what is kept of
///   it; null for a state of the opener's base that is this call's own.
///
/// RESULT:
/// As `mbrtowc`: the bytes this call took to end the character, 0 for the
/// NUL character, `(size_t)-2` when the bytes are a character's beginning
/// and no more, `(size_t)-1` with errno EILSEQ when they are no
/// character.
///
/// BEHAVIOR:
/// `mbrtowc` without a place to store the character, and with a state of
/// its own for a null `state`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe with a state of the caller's own; the state it
///   keeps when handed none is the opener's, and has no lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbrtowc`, `mblen`, `mbsinit`
pub fn mbrlen(base: *LibCBase, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) callconv(.c) usize {
    return _wide.next(base, null, text, most, state orelse &base.more.wide.mbrlen);
}
