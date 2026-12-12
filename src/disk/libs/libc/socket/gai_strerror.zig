// SPDX-License-Identifier: MIT
//! gai_strerror: what an EAI_* code means, in words.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers the text for a code of `getaddrinfo`'s or `getnameinfo`'s.
///
/// SYNOPSIS:
/// ```zig
/// fn gai_strerror(base: *LibCBase, code: c_int) [*:0]const u8
/// ```
///
/// SINCE: 1.3. LVO -1796.
///
/// INPUTS:
/// - `code`: an EAI_* code, or 0.
///
/// RESULT:
/// The text, in English; "Unknown error" for a number that is no
/// code.
///
/// BEHAVIOR:
/// A table of the library's own: the call needs no network.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The text is the library's, never freed and never changed.
///
/// SEE ALSO:
/// `getaddrinfo`, `getnameinfo`, `strerror`
pub fn gai_strerror(base: *LibCBase, code: c_int) callconv(.c) [*:0]const u8 {
    _ = base;
    return switch (code) {
        0 => "No error",
        libc.EAI_AGAIN => "The name servers did not answer; try again",
        libc.EAI_BADFLAGS => "Flags that are none",
        libc.EAI_FAIL => "No name server to ask, or an answer that made no sense",
        libc.EAI_FAMILY => "Address family not supported",
        libc.EAI_MEMORY => "Out of memory",
        libc.EAI_NONAME => "Host or service not known",
        libc.EAI_SERVICE => "Service not known for the socket type",
        libc.EAI_SOCKTYPE => "Socket type not supported",
        libc.EAI_SYSTEM => "System error: see errno",
        libc.EAI_OVERFLOW => "A buffer too small",
        else => "Unknown error",
    };
}
