// SPDX-License-Identifier: MIT
//! mbsrtowcs: a multibyte string made a wide one, `count` wide characters
//! at most, gone on from `state`, and `from` told where it stopped; how
//! many were stored, or (size_t)-1 with errno EILSEQ.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes a multibyte string a wide one, and says where it stopped.
///
/// SYNOPSIS:
/// ```zig
/// fn mbsrtowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: *?[*:0]const u8, count: usize, state: ?*libc.mbstate_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1292.
///
/// INPUTS:
/// - `to`: where the wide characters go: room for `count`. Null to have
///   them counted only; `from` is then left as it is.
/// - `from`: where the string is, and - when `to` is not null - told
///   where the conversion stopped: null after the NUL, which was stored;
///   else the byte behind the last character stored, or the first byte of
///   what is no character.
/// - `count`: the most wide characters stored; not looked at when `to` is
///   null.
/// - `state`: what was read of a character before; null for a state of
///   the opener's base that is this call's own.
///
/// RESULT:
/// How many wide characters were stored, the NUL not counted; with a null
/// `to`, how many the string makes. `(size_t)-1` with errno EILSEQ for
/// bytes that are no character.
///
/// BEHAVIOR:
/// `mbstowcs` that can be gone on with: a long string is converted a
/// buffer at a time, each call beginning where `from` was left. The state
/// is the one between two characters after the NUL, and after every whole
/// character.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe with a state of the caller's own; the state it
///   keeps when handed none is the opener's, and has no lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbstowcs`, `wcsrtombs`, `mbrtowc`
pub fn mbsrtowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: *?[*:0]const u8, count: usize, state: ?*libc.mbstate_t) callconv(.c) usize {
    return _wide.toWide(base, to, from, count, state orelse &base.more.wide.mbsrtowcs);
}
