// SPDX-License-Identifier: MIT
//! SetSockOpt: one of a socket's options set.

const sdk = @import("sdk");
const bsd = sdk.bsdsocket;
const timer = sdk.devices.timer;
const _base = @import("../bsdsocket_base.zig");
const SocketBase = _base.SocketBase;
const _socket = @import("_socket.zig");
const _lock = @import("../lock/_lock.zig");
const _netif = @import("../netif/_netif.zig");
const Interface = _netif.Interface;
const _tcp = @import("../tcp/_tcp.zig");
const _inet = @import("../inet/_inet.zig");
const _igmp = @import("../igmp/_igmp.zig");
const Address = @import("../ip6/address.zig").Address;

/// The most a datagram socket may hold waiting: SO_RCVBUF and SO_SNDBUF
/// are held to it. A stream's rings go to `_tcp.ring_max`.
const buffer_max: u32 = 256 * 1024;

/// One of the socket's options set.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSockOpt(base: *SocketBase, socket: i32, level: i32, option: i32, value: *const anyopaque, value_length: u32) i32
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `socket` - a descriptor from Socket.
/// - `level` - `SOL_SOCKET`, `IPPROTO_TCP`, `IPPROTO_IP` or
///   `IPPROTO_IPV6`.
/// - `option` - `SO_REUSEADDR`, `SO_BROADCAST` (an i32, not 0 for on),
///   `SO_RCVBUF`, `SO_SNDBUF` (an i32 of bytes), `SO_RCVTIMEO`,
///   `SO_SNDTIMEO` (a timeval; zero waits for ever), `SO_EVENTMASK` (an
///   i32 of FD_* events to be told of with the event signal),
///   `SO_KEEPALIVE` (an i32, a stream socket only), `SO_LINGER` (a
///   `linger`), `SO_BINDTODEVICE` (an interface's name, a capture socket
///   only); at level `IPPROTO_TCP`, `TCP_NODELAY` (an i32); at level
///   `IPPROTO_IP`, on a socket that speaks IPv4,
///   `IP_ADD_MEMBERSHIP`/`IP_DROP_MEMBERSHIP` (an `ip_mreq`: a group, on
///   the interface of an address or on the route's with `INADDR_ANY`),
///   `IP_MULTICAST_IF` (an `in_addr`, an interface's address or
///   `INADDR_ANY` for the route's), `IP_MULTICAST_TTL` (a u8 or an i32,
///   -1 for 1) and `IP_MULTICAST_LOOP` (a u8 or an i32, 0 to keep this
///   machine's own members from getting a copy); at level
///   `IPPROTO_IPV6`, on a `PF_INET6` socket, `IPV6_V6ONLY` (an i32, not 0
///   for IPv6 only; before Bind), `IPV6_UNICAST_HOPS` (an i32, the hop
///   limit its packets go with, -1 for the interface's),
///   `IPV6_JOIN_GROUP`/`IPV6_LEAVE_GROUP` (an `ipv6_mreq`: a group, on an
///   interface by index or on the route's with 0), `IPV6_MULTICAST_IF` (a
///   u32 index, 0 for the route's), `IPV6_MULTICAST_HOPS` (an i32, -1 for
///   1) and `IPV6_MULTICAST_LOOP` (an i32, 0 to keep this machine's own
///   members from getting a copy), `IPV6_RECVHOPLIMIT` (an i32, not 0 for
///   RecvMsg to say each datagram's hop limit).
/// - `value` - the option's value.
/// - `value_length` - its size.
///
/// RESULT:
/// 0, or -1 with Errno(): `EBADF`, `ENOPROTOOPT` (another level or an
/// option there is not, or one that can only be read), `EINVAL` (a value
/// of the wrong size, a hop limit out of range, IPV6_V6ONLY once bound, a
/// group that is no group), `ENXIO` (no interface of that index),
/// `EADDRINUSE` (in the group already), `EADDRNOTAVAIL` (not in the group
/// to leave, no route to it, or no interface with that address), `ETOOMANYREFS` (the socket is in as many
/// groups as it can be), `ENOBUFS` (so is the interface).
///
/// BEHAVIOR:
/// `SO_RCVBUF` is how much datagrams may hold waiting on the socket
/// before the next is dropped (64 KiB to start with), counted as the
/// memory of the frames they are in - about 1.6 KiB each, whatever their
/// size - so small datagrams cannot fill the stack's frames; an empty
/// queue takes one datagram whatever the limit. It is held to between 1
/// byte and 256 KiB. On a
/// stream socket it and `SO_SNDBUF` are the sizes of its rings, from 1 KiB
/// to 64 KiB - to 1 MiB on the 64-bit boards, whose windows are scaled -
/// and change only while the ring is empty (`EINVAL` else). A connection
/// a listener takes starts with the listener's sizes; set on a socket
/// that listens already, they are only that, its own rings left as they
/// are, so a server sets them after Listen.
/// `SO_REUSEADDR` must be set before Bind to count; it shares a port
/// between sockets that both set it, but a TCP port only with
/// connections, never with a listener. `SO_SNDTIMEO` is kept
/// and changes nothing for a datagram socket, which never waits to send.
/// `SO_EVENTMASK` with `FD_WRITE` tells of it at once, since a datagram
/// socket can always send. `SO_BINDTODEVICE` holds a capture socket to
/// one interface, or with an empty name to every one again; a name there
/// is no interface of is `ENXIO`.
///
/// A group joined on an interface is joined on its device and reported to
/// the link's routers (IGMP for IPv4, MLD for IPv6) by the first socket in
/// it, and left by the last; CloseSocket leaves every group the socket is
/// in. IP_MULTICAST_TTL and IPV6_MULTICAST_HOPS are one setting, and so
/// are the two loops and the two multicast interfaces: an `PF_INET6`
/// socket that speaks both families sends to groups of either with it.
///
/// CONTEXT:
/// - Waits: only for the stack's lock.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `value` is read and not kept.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetSockOpt`, `IoctlSocket`
///
/// EXAMPLES:
/// ```zig
/// const on: i32 = 1;
/// _ = sb.SetSockOpt(socket, bsd.SOL_SOCKET, bsd.SO_BROADCAST, &on, @sizeOf(i32));
/// ```
pub fn SetSockOpt(sb: *SocketBase, descriptor: i32, level: i32, option: i32, value: *const anyopaque, value_length: u32) i32 {
    const held = _lock.take(sb.stack);
    defer _lock.give(sb.stack, held);
    const socket = _socket.lookup(sb, descriptor) orelse return _socket.fail(sb, bsd.EBADF, "SetSockOpt");
    if (level == bsd.IPPROTO_TCP and socket.socket_type == bsd.SOCK_STREAM and option == bsd.TCP_NODELAY) {
        if (value_length < @sizeOf(i32)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
        const tcb = _tcp.of(socket);
        if (@as(*align(1) const i32, @ptrCast(value)).* != 0) tcb.flags |= _tcp.no_delay else tcb.flags &= ~_tcp.no_delay;
        return 0;
    }
    if (level == bsd.IPPROTO_IP and (socket.family == bsd.AF_INET or socket.v6only == 0)) {
        const refused = ipOption(sb, socket, option, value, value_length);
        if (refused != 0) return _socket.fail(sb, refused, "SetSockOpt");
        return 0;
    }
    if (level == bsd.IPPROTO_IPV6 and socket.family == bsd.AF_INET6 and (option == bsd.IPV6_JOIN_GROUP or option == bsd.IPV6_LEAVE_GROUP)) {
        if (value_length < @sizeOf(bsd.ipv6_mreq)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
        const request = @as(*align(1) const bsd.ipv6_mreq, @ptrCast(value)).*;
        const refused = membership(sb, socket, option == bsd.IPV6_JOIN_GROUP, request);
        if (refused != 0) return _socket.fail(sb, refused, "SetSockOpt");
        return 0;
    }
    if (level == bsd.IPPROTO_IPV6 and socket.family == bsd.AF_INET6) {
        if (value_length < @sizeOf(i32)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
        const number = @as(*align(1) const i32, @ptrCast(value)).*;
        switch (option) {
            bsd.IPV6_MULTICAST_IF => {
                const index: u32 = @bitCast(number);
                socket.multicast_interface = if (index == 0) null else (_netif.byIndex(sb.stack, index) orelse return _socket.fail(sb, bsd.ENXIO, "SetSockOpt"));
            },
            bsd.IPV6_MULTICAST_HOPS => {
                if (number < -1 or number > 255) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
                // 0 is kept as "1", the default; a hop limit of 0 sends
                // to nobody but this machine, which the loop still does.
                socket.multicast_hops = if (number <= 0) 0 else @intCast(number);
            },
            bsd.IPV6_MULTICAST_LOOP => socket.multicast_no_loop = @intFromBool(number == 0),
            bsd.IPV6_RECVHOPLIMIT => socket.receive_hop_limit = @intFromBool(number != 0),
            bsd.IPV6_V6ONLY => {
                if (socket.flags & _socket.bound != 0) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
                socket.v6only = @intFromBool(number != 0);
            },
            bsd.IPV6_UNICAST_HOPS => {
                if (number < -1 or number > 255) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
                socket.hop_limit = if (number <= 0) 0 else @intCast(number);
            },
            else => return _socket.fail(sb, bsd.ENOPROTOOPT, "SetSockOpt"),
        }
        return 0;
    }
    if (level != bsd.SOL_SOCKET) return _socket.fail(sb, bsd.ENOPROTOOPT, "SetSockOpt");
    switch (option) {
        bsd.SO_LINGER => {
            if (value_length < @sizeOf(bsd.linger)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
            socket.linger = @as(*align(1) const bsd.linger, @ptrCast(value)).*;
        },
        bsd.SO_KEEPALIVE => {
            if (value_length < @sizeOf(i32)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
            if (socket.socket_type != bsd.SOCK_STREAM) return _socket.fail(sb, bsd.ENOPROTOOPT, "SetSockOpt");
            const tcb = _tcp.of(socket);
            const timers = @import("../tcp/timers.zig");
            const _timer = @import("../timer/_timer.zig");
            if (@as(*align(1) const i32, @ptrCast(value)).* != 0) {
                tcb.flags |= _tcp.keep_alive;
                timers.keepalive(sb.stack, tcb, _timer.clock(sb.stack));
            } else {
                tcb.flags &= ~_tcp.keep_alive;
                if (tcb.state != .time_wait) _timer.cancel(sb.stack, &tcb.timer_long);
            }
        },
        bsd.SO_BINDTODEVICE => {
            if (socket.flags & _socket.capture == 0) return _socket.fail(sb, bsd.ENOPROTOOPT, "SetSockOpt");
            const text: [*]const u8 = @ptrCast(value);
            var name: [bsd.IFNAMSIZ:0]u8 = @splat(0);
            var length: usize = 0;
            while (length < value_length and length < bsd.IFNAMSIZ - 1 and text[length] != 0) : (length += 1) name[length] = text[length];
            socket.flags &= ~_socket.capture_detached;
            if (length == 0) {
                socket.capture_interface = null;
            } else {
                socket.capture_interface = @import("../netif/_netif.zig").named(sb.stack, &name) orelse return _socket.fail(sb, bsd.ENXIO, "SetSockOpt");
            }
        },
        bsd.SO_EVENTMASK => {
            if (value_length < @sizeOf(i32)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
            socket.event_mask = @bitCast(@as(*align(1) const i32, @ptrCast(value)).*);
            socket.events &= socket.event_mask;
            if (_socket.writable(socket)) _socket.wake(socket, bsd.FD_WRITE);
        },
        bsd.SO_REUSEADDR, bsd.SO_BROADCAST, bsd.SO_RCVBUF, bsd.SO_SNDBUF => {
            if (value_length < @sizeOf(i32)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
            const number = @as(*align(1) const i32, @ptrCast(value)).*;
            switch (option) {
                bsd.SO_REUSEADDR => setFlag(socket, _socket.reuse_address, number != 0),
                bsd.SO_BROADCAST => setFlag(socket, _socket.broadcast_allowed, number != 0),
                bsd.SO_RCVBUF, bsd.SO_SNDBUF => {
                    const bytes = bytesOf(number, if (socket.socket_type == bsd.SOCK_STREAM) _tcp.ring_max else buffer_max);
                    if (socket.socket_type == bsd.SOCK_STREAM) {
                        // A stream's buffer is its ring, made anew while
                        // it is empty - but a listener's rings carry
                        // nothing: its size is its connections'.
                        const tcb = _tcp.of(socket);
                        const ring = if (option == bsd.SO_RCVBUF) &tcb.receive else &tcb.send;
                        if (tcb.state != .listen and !_tcp.resize(sb.stack, ring, bytes)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
                    }
                    if (option == bsd.SO_RCVBUF) socket.receive_limit = bytes else socket.send_limit = bytes;
                },
                else => {},
            }
        },
        bsd.SO_RCVTIMEO, bsd.SO_SNDTIMEO => {
            if (value_length < @sizeOf(timer.TimeVal)) return _socket.fail(sb, bsd.EINVAL, "SetSockOpt");
            const time = @as(*align(1) const timer.TimeVal, @ptrCast(value)).*;
            if (option == bsd.SO_RCVTIMEO) socket.receive_timeout = time else socket.send_timeout = time;
        },
        else => return _socket.fail(sb, bsd.ENOPROTOOPT, "SetSockOpt"),
    }
    return 0;
}

fn setFlag(socket: *_socket.Socket, flag: u32, on: bool) void {
    if (on) socket.flags |= flag else socket.flags &= ~flag;
}

fn bytesOf(number: i32, most: u32) u32 {
    if (number < 1) return 1;
    const bytes: u32 = @intCast(number);
    return @min(bytes, most);
}

/// A group joined or left, as an ipv6_mreq asks: 0, or the errno.
fn membership(sb: *SocketBase, socket: *_socket.Socket, join: bool, request: bsd.ipv6_mreq) i32 {
    const stack = sb.stack;
    const group: Address = .{ .bytes = request.ipv6mr_multiaddr.s6_addr };
    if (!group.isMulticast()) return bsd.EINVAL;
    const interface = if (request.ipv6mr_interface != 0)
        (_netif.byIndex(stack, request.ipv6mr_interface) orelse return bsd.ENXIO)
    else
        ((_inet.route(stack, group, null) orelse return bsd.EADDRNOTAVAIL).interface);
    return joinOrLeave(stack, socket, join, group, interface);
}

/// `socket` in `group` on `interface`, or out of it: 0, or the errno.
fn joinOrLeave(stack: *_base.StackBase, socket: *_socket.Socket, join: bool, group: Address, interface: *Interface) i32 {
    if (!join) {
        for (&socket.groups) |*member| {
            if (member.interface == interface and member.group.eql(group)) {
                _socket.leaveGroup(stack, interface, group);
                member.* = .{};
                return 0;
            }
        }
        return bsd.EADDRNOTAVAIL;
    }
    if (_socket.isMember(socket, group, interface)) return bsd.EADDRINUSE;
    for (&socket.groups) |*member| {
        if (member.interface != null) continue;
        if (!_socket.joinGroup(stack, interface, group)) return bsd.ENOBUFS;
        member.* = .{ .group = group, .interface = interface };
        return 0;
    }
    return bsd.ETOOMANYREFS;
}

/// One of IPPROTO_IP's options set: 0, or the errno.
fn ipOption(sb: *SocketBase, socket: *_socket.Socket, option: i32, value: *const anyopaque, value_length: u32) i32 {
    const stack = sb.stack;
    switch (option) {
        bsd.IP_ADD_MEMBERSHIP, bsd.IP_DROP_MEMBERSHIP => {
            if (value_length < @sizeOf(bsd.ip_mreq)) return bsd.EINVAL;
            const request = @as(*align(1) const bsd.ip_mreq, @ptrCast(value)).*;
            const group = bsd.ntohl(request.imr_multiaddr.s_addr);
            if (!_igmp.isGroup(group)) return bsd.EINVAL;
            const interface = interfaceAt(stack, bsd.ntohl(request.imr_interface.s_addr), group) orelse return bsd.EADDRNOTAVAIL;
            return joinOrLeave(stack, socket, option == bsd.IP_ADD_MEMBERSHIP, Address.fromV4(group), interface);
        },
        bsd.IP_MULTICAST_IF => {
            if (value_length < @sizeOf(bsd.in_addr)) return bsd.EINVAL;
            const address = bsd.ntohl(@as(*align(1) const bsd.in_addr, @ptrCast(value)).s_addr);
            socket.multicast_interface = if (address == bsd.INADDR_ANY) null else (_netif.owning(stack, address) orelse return bsd.EADDRNOTAVAIL);
        },
        bsd.IP_MULTICAST_TTL, bsd.IP_MULTICAST_LOOP => {
            // A u8, as BSD has them, or an i32.
            const number: i32 = if (value_length >= @sizeOf(i32))
                @as(*align(1) const i32, @ptrCast(value)).*
            else if (value_length == 1)
                @as(*const u8, @ptrCast(value)).*
            else
                return bsd.EINVAL;
            if (option == bsd.IP_MULTICAST_LOOP) {
                socket.multicast_no_loop = @intFromBool(number == 0);
                return 0;
            }
            if (number < -1 or number > 255) return bsd.EINVAL;
            socket.multicast_hops = if (number <= 0) 0 else @intCast(number);
        },
        else => return bsd.ENOPROTOOPT,
    }
    return 0;
}

/// The interface whose address is `address`, or for INADDR_ANY the one a
/// packet to `group` goes out of.
fn interfaceAt(stack: *_base.StackBase, address: u32, group: u32) ?*Interface {
    if (address != bsd.INADDR_ANY) return _netif.owning(stack, address);
    return (_inet.route(stack, Address.fromV4(group), null) orelse return null).interface;
}
