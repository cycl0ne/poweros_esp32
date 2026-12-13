// SPDX-License-Identifier: MIT
//! getnameinfo: an address turned into a host's name and a service's.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Finds the name of the host an address belongs to and of the service
/// at its port, or writes both as numbers.
///
/// SYNOPSIS:
/// ```zig
/// fn getnameinfo(base: *LibCBase, address: *const libc.sockaddr, length: libc.socklen_t,
///     host: ?[*]u8, host_size: libc.socklen_t, service: ?[*]u8, service_size: libc.socklen_t, flags: c_int) c_int
/// ```
///
/// SINCE: 1.3. LVO -1800.
///
/// INPUTS:
/// - `address`, `length`: a `sockaddr_in` or `sockaddr_in6`.
/// - `host`, `host_size`: room for the host's name, or null and 0:
///   NI_MAXHOST holds any.
/// - `service`, `service_size`: room for the service's, or null and
///   0: NI_MAXSERV holds any.
/// - `flags`: NI_NUMERICHOST (the address as text, nobody asked),
///   NI_NUMERICSERV (the port as a number), NI_NAMEREQD (fail without
///   a name), NI_NOFQDN, NI_DGRAM, or'ed.
///
/// RESULT:
/// 0. Otherwise an EAI_* code: EAI_FAMILY, EAI_NONAME, EAI_AGAIN,
/// EAI_OVERFLOW for a buffer too small, and EAI_SYSTEM with errno
/// ENETDOWN when bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// The stack's `GetNameInfo`. Without NI_NUMERICHOST the name is
/// looked for in the hosts file and asked of the name servers; when
/// there is none, the address as text is the answer, unless
/// NI_NAMEREQD forbids it.
///
/// CONTEXT:
/// - Waits: yes, for the name servers, unless NI_NUMERICHOST.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process, for a name; a Task will do with
///   NI_NUMERICHOST.
///
/// SEE ALSO:
/// `getaddrinfo`, `inet_ntop`, `gai_strerror`, bsdsocket.library's
/// `GetNameInfo`
pub fn getnameinfo(base: *LibCBase, address: *const libc.sockaddr, length: libc.socklen_t, host: ?[*]u8, host_size: libc.socklen_t, service: ?[*]u8, service_size: libc.socklen_t, flags: c_int) callconv(.c) c_int {
    const sb = _socket.stack(base) orelse return libc.EAI_SYSTEM;
    return sb.GetNameInfo(address, length, host, host_size, service, service_size, flags);
}
