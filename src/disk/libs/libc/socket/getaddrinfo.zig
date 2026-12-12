// SPDX-License-Identifier: MIT
//! getaddrinfo: a name and a service turned into addresses.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Finds the addresses of a host and the port of a service, ready for
/// `connect` or `bind`.
///
/// SYNOPSIS:
/// ```zig
/// fn getaddrinfo(base: *LibCBase, node: ?[*:0]const u8, service: ?[*:0]const u8,
///     hints: ?*const libc.addrinfo, result: *?*libc.addrinfo) c_int
/// ```
///
/// SINCE: 1.3. LVO -1788.
///
/// INPUTS:
/// - `node`: a host's name, or an address as text; null for this
///   machine (the loopback address, or every address with AI_PASSIVE).
/// - `service`: a port as a number in text, or a service's name the
///   stack knows; null for port 0.
/// - `hints`: what is wanted, or null for anything: `ai_family`
///   (AF_UNSPEC, AF_INET, AF_INET6), `ai_socktype`, `ai_protocol` and
///   `ai_flags` (AI_PASSIVE, AI_CANONNAME, AI_NUMERICHOST,
///   AI_NUMERICSERV, AI_V4MAPPED, AI_ALL, AI_ADDRCONFIG). The rest of
///   it is zero.
/// - `result`: where the list's first entry goes.
///
/// RESULT:
/// 0 with the list in `*result`. Otherwise an EAI_* code, which
/// `gai_strerror` puts into words, and `*result` null: EAI_NONAME,
/// EAI_AGAIN (no name server answered), EAI_FAIL, EAI_FAMILY,
/// EAI_SOCKTYPE, EAI_SERVICE, EAI_BADFLAGS, EAI_MEMORY, and EAI_SYSTEM
/// with errno ENETDOWN when bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// The stack's `GetAddrInfo`. A name is looked for in the hosts file
/// (`ENVARC:Sys/net/hosts`), then asked of the name servers, each
/// three times for two seconds: a name nobody answers for takes that
/// long. An address as text is its own answer and asks nobody. Each
/// entry has an address of its family with the port in it,
/// `ai_addrlen` long, for a `socket` of its `ai_family`,
/// `ai_socktype` and `ai_protocol`.
///
/// CONTEXT:
/// - Waits: yes: for bsdsocket.library to load, and for the name
///   servers.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process, for a name: the hosts file is read. A Task
///   will do for an address as text.
///
/// OWNERSHIP:
/// The list is the stack's memory, the caller's to give back whole
/// with `freeaddrinfo`.
///
/// NOTES:
/// `struct addrinfo` has its fields in BSD's order - `ai_canonname`
/// before `ai_addr` - which a program that names them never notices.
///
/// SEE ALSO:
/// `freeaddrinfo`, `gai_strerror`, `getnameinfo`, `gethostbyname`,
/// bsdsocket.library's `GetAddrInfo`
pub fn getaddrinfo(base: *LibCBase, node: ?[*:0]const u8, service: ?[*:0]const u8, hints: ?*const libc.addrinfo, result: *?*libc.addrinfo) callconv(.c) c_int {
    result.* = null;
    const sb = _socket.stack(base) orelse return libc.EAI_SYSTEM;
    return sb.GetAddrInfo(node, service, hints, result);
}
