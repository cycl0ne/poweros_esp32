# bsdsocket.library

bsdsocket.library's functions: the TCP/IP stack's sockets. The base is
the opener's own, from OpenLibrary("bsdsocket.library", 1): its sockets,
its error number and its signals are its own and go with it when it
closes the library. A call that fails answers -1 and sets Errno().

Generated from the source by `./zig build autodoc`.

## Index

- [Accept](#accept) - The next connection a listener took, as a socket of the caller's own, and the address it came from.
- [AddDomainNameServer](#adddomainnameserver) - A name server added to the ones the resolver asks.
- [AddInterfaceTagList](#addinterfacetaglist) - An interface on a network device, up and with its routes.
- [AddPacketHook](#addpackethook) - Puts `hook` in front of the stack: it is shown every packet coming in (or going out) and answers what becomes of it.
- [AddRouteTagList](#addroutetaglist) - A route added: to a net or a host through a gateway, or the default route; IPv4 or IPv6.
- [Bind](#bind) - The local address and port a socket takes datagrams on and sends from.
- [CloseSocket](#closesocket) - The socket closed and its descriptor free for the next Socket.
- [ConfigureInterfaceTagList](#configureinterfacetaglist) - A running interface changed: its address, its net, the default route through it, its MTU, its IPv6 address, its privacy addresses, whether its device is on its link.
- [Connect](#connect) - A connection opened to the peer, for a stream socket; for a datagram socket, the peer it sends to by default and the only one it takes datagrams from.
- [DeleteRouteTagList](#deleteroutetaglist) - A route taken away: the one to a net or host, or the default route; IPv4 or IPv6.
- [Errno](#errno) - The error number of the opener's last call that failed.
- [FreeAddrInfo](#freeaddrinfo) - A list GetAddrInfo made, given back whole.
- [GetAddrInfo](#getaddrinfo) - The addresses of `node` for `service`, as a list of `addrinfo` ready for Socket and Connect (or Bind).
- [GetDTableSize](#getdtablesize) - How many sockets the opener may have open at once.
- [GetHostByAddr](#gethostbyaddr) - The name an address has.
- [GetHostByName](#gethostbyname) - The addresses a name has.
- [GetHostName](#gethostname) - The machine's name, into the caller's buffer.
- [GetNameInfo](#getnameinfo) - A sockaddr's address as a host name and its port as a service's, the reverse of GetAddrInfo.
- [GetNetworkStatistics](#getnetworkstatistics) - The stack's counters, its routes, its sockets or its ARP cache, as they are now.
- [GetPeerName](#getpeername) - The address and port the socket is connected to.
- [GetSockName](#getsockname) - The address and port the socket is bound to.
- [GetSockOpt](#getsockopt) - One of the socket's options read into `value`.
- [GetSocketEvents](#getsocketevents) - The next of the opener's sockets that has events to tell of, and which.
- [If_IndexToName](#if_indextoname) - The name of the interface at `index`, into `name`.
- [If_NameToIndex](#if_nametoindex) - The index of the interface called `name`: what `sin6_scope_id` names it by.
- [Inet_Addr](#inet_addr) - Dotted text, "10.0.2.2", as an IPv4 address.
- [Inet_NtoA](#inet_ntoa) - An IPv4 address as dotted text, "10.0.2.15".
- [Inet_NtoP](#inet_ntop) - An address as text: IPv4's dotted quad, or IPv6's as RFC 5952 writes it.
- [Inet_PtoN](#inet_pton) - Text as an address: IPv4's dotted quad, or IPv6 in any form RFC 4291 allows.
- [IoctlSocket](#ioctlsocket) - A socket's control requests.
- [Listen](#listen) - A stream socket made a listener: connections to its port are taken and wait for Accept.
- [ObtainInterfaceList](#obtaininterfacelist) - A list of every interface's name, the caller's to walk.
- [ObtainSocket](#obtainsocket) - The socket handed over under `id`, taken into the opener's table.
- [QueryInterfaceTagList](#queryinterfacetaglist) - What an interface is, each answer where its tag points.
- [Recv](#recv) - The next datagram waiting on the socket, into `buffer`.
- [RecvFrom](#recvfrom) - The next datagram waiting on the socket, into `buffer`, and the address it came from; for a stream socket, what has come on its connection.
- [RecvMMsg](#recvmmsg) - Up to `count` datagrams, each into its own message as RecvMsg reads one: it waits for the first, as RecvMsg does, then takes only those already there.
- [RecvMsg](#recvmsg) - The next datagram waiting on the socket, spread over `message`'s buffers in turn, the address it came from, and control messages about it; for a stream socket, what has come on its connection.
- [ReleaseInterfaceList](#releaseinterfacelist) - A list of interface names freed.
- [ReleaseSocket](#releasesocket) - The socket taken out of the opener's table and left with the stack, under an id, for ObtainSocket.
- [RemPacketHook](#rempackethook) - Takes `hook` out of the chain AddPacketHook put it in.
- [RemoveDomainNameServer](#removedomainnameserver) - A name server taken off the ones the resolver asks.
- [RemoveInterface](#removeinterface) - The interface called `name` taken down: off the routes, its device closed, its slot free.
- [Send](#send) - A datagram of `length` bytes to the peer the socket is connected to.
- [SendTo](#sendto) - A datagram of `length` bytes sent to `to`, or to the peer the socket is connected to; for a stream socket, `length` bytes written to its connection.
- [SetErrnoPtr](#seterrnoptr) - A variable of the program's that gets the error number of every call that fails, besides Errno().
- [SetHostName](#sethostname) - The machine's name set.
- [SetSockOpt](#setsockopt) - One of the socket's options set.
- [Shutdown](#shutdown) - No more receiving, no more sending, or neither, on a connection that otherwise stays.
- [Socket](#socket) - A new socket, and the descriptor the other calls know it by.
- [SocketBaseTagList](#socketbasetaglist) - The opener's settings, read and changed by a tag list.
- [WaitSelect](#waitselect) - Until a socket in the sets is ready, one of the caller's own signals comes, or the timeout passes.

## Accept

The next connection a listener took, as a socket of the caller's own, and the address it came from.

**SYNOPSIS**

```zig
fn Accept(base: *SocketBase, socket: i32, address: ?*sockaddr, address_length: ?*u32) i32
```

**SINCE**

1.0. LVO -124.

**INPUTS**

- `socket` - a listener (Listen).
- `address` - where the peer's `sockaddr_in` goes, or null.
- `address_length` - in, the room at `address`; out, the address's
  size. Null when `address` is.

**RESULT**

The new connection's descriptor, or -1 with Errno(): `EBADF`,
`EINVAL` (not a listener), `EMFILE` (the table is full; the
connection keeps waiting), `EWOULDBLOCK` (none waits, and the socket
does not wait), `EINTR`.

**BEHAVIOR**

With no connection waiting, the call waits for one, for a break
signal, or for `SO_RCVTIMEO`. The new socket is connected, bound to
the listener's port, waits in its calls as the listener does, and has
the listener's `SO_SNDBUF` and `SO_RCVBUF` and `TCP_NODELAY`; the
listener goes on listening.

**CONTEXT**

- Waits: yes, unless the listener does not wait.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; the one that opened the base.

**OWNERSHIP**

The connection is the caller's, to CloseSocket.

**NOTES**

To serve it on another task, hand it over with ReleaseSocket.

**BUGS**

None known.

**SEE ALSO**

`Listen`, `ReleaseSocket`, `WaitSelect`

**EXAMPLES**

```zig
var peer: bsd.sockaddr_in = .{};
var size: u32 = @sizeOf(bsd.sockaddr_in);
const connection = sb.Accept(server, peer.any(), &size);
```

## AddDomainNameServer

A name server added to the ones the resolver asks.

**SYNOPSIS**

```zig
fn AddDomainNameServer(base: *SocketBase, address: u32) i32
```

**SINCE**

1.0. LVO -156.

**INPUTS**

- `address` - the server, in network order.

**RESULT**

0, or -1 with Errno(): `EINVAL` (0.0.0.0), `ENOBUFS` (there are
`NAMESERVERS_MAX` already).

**BEHAVIOR**

The servers are asked in the order they were added; one that is on
the list already stays where it is.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

DHCP and the interface files' `NameServer` add theirs the same way.

**BUGS**

None known.

**SEE ALSO**

`RemoveDomainNameServer`, `GetHostByName`

**EXAMPLES**

```zig
_ = sb.AddDomainNameServer(sb.Inet_Addr("10.0.2.3"));
```

## AddInterfaceTagList

An interface on a network device, up and with its routes.

**SYNOPSIS**

```zig
fn AddInterfaceTagList(base: *SocketBase, name: [*:0]const u8, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `name` - what the interface is called, "eth0": up to 15 characters,
  not a name another interface has.
- `tags` - `IFA_Device` (required) and `IFA_Unit`: the network device
  in DEVS:; `IFA_Address` (required unless `IFA_Configure` is
  `IFCONFIGURE_DHCP`), `IFA_NetMask`, `IFA_Gateway`: the interface's
  address on its net, the net's mask (255.255.255.0 unless given) and
  a gateway made the default route; `IFA_MTU`: less than the link
  takes; `IFA_Reads`, `IFA_Writes`: how many requests the stack keeps
  with the device; `IFA_IPv6` (`IFIPV6_AUTO` unless given, or
  `IFIPV6_OFF`), `IFA_InterfaceID` (`IFID_STABLE` unless given, or
  `IFID_EUI64`) and `IFA_StableSecret`: whether the interface speaks
  IPv6, and how its addresses end; `IFA_PrivacyAddresses`: a temporary
  address beside each from a router's prefix; `IFA_Address6`, `IFA_Prefix6` and
  `IFA_Gateway6`: an IPv6 address of its own, its prefix on the link
  and a router for the default route (`IFIPV6_FIXED` takes no address
  from a router's prefix). Stack-wide: `IFA_NameServer` (any number),
  `IFA_NameServer6` (the same, IPv6), `IFA_Domain`, `IFA_TCPSendSpace`,
  `IFA_TCPRecvSpace`. `IFA_DeviceTags`: a tag list the device is
  opened with beside the stack's own (slip.device's serial line).

**RESULT**

0, or -1 with Errno(): `EINVAL` (a tag missing or a name too long),
`EADDRINUSE` (the name is taken, or the device's unit has an
interface already), `ENOBUFS` (no interface free),
`ENXIO` (the device would not open, or would not go on line),
`EPFNOSUPPORT` (the device's link is neither Ethernet nor SLIP),
`EINVAL` also for DHCP on a SLIP line, `ENOMEM`.

**BEHAVIOR**

The device is opened with the stack's copy calls, asked what its link
is, and put on line with the address it came with, unless it is on
line already. The first interface on a device starts the stack task,
which keeps reads outstanding on it from then on - of each eight one
for ARP, three for IPv6 when the interface speaks it, the rest for
IPv4 - as many as the link's speed calls for unless the tags say: 8,
24 from 10 Mbit/s, 32 from 100 Mbit/s. A frame that finds no read of
its type waiting is lost, so a burst - a TCP window, a packet's
fragments - needs that many. An
interface that speaks IPv6 is given its link-local address; a stable
identifier needs crypto.library, which is opened for it, and without
which the link's EUI-64 is taken. Without `IFA_StableSecret` the
secret is random, and the addresses change at the next boot. A route
to the interface's own net is added, and the default route through the
gateway if there is one, and every station on the net is told where
the address is (a gratuitous ARP).

**CONTEXT**

- Waits: yes: the device is opened and asked, and the task started.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process, to load the device from DEVS:.

**OWNERSHIP**

The interface is the stack's until RemoveInterface; while it is there
the library stays in memory. The tags are read and not kept.

**NOTES**

Ethernet links and SLIP lines (sdk/devices/slip.zig). A line has no
addresses and no ARP: whatever the routes send out of it goes to the
other end.

**BUGS**

None known.

**SEE ALSO**

`RemoveInterface`, sdk/devices/network.zig

**EXAMPLES**

```zig
const tags = [_]TagItem{
    .{ .tag = bsd.IFA_Device, .data = @intFromPtr("networks/openeth.device") },
    .{ .tag = bsd.IFA_Address, .data = sb.Inet_Addr("10.0.2.15") },
    .{ .tag = bsd.IFA_Gateway, .data = sb.Inet_Addr("10.0.2.2") },
    .{},
};
if (sb.AddInterfaceTagList("eth0", &tags) < 0) return sb.Errno();
```

## AddPacketHook

Puts `hook` in front of the stack: it is shown every packet coming in (or going out) and answers what becomes of it.

**SYNOPSIS**

```zig
fn AddPacketHook(base: *SocketBase, hook: *Hook, tags: ?[*]const TagItem) i32
```

**SINCE**

1.4. LVO -216.

**INPUTS**

- `hook` - a utility.library Hook. Its `h_Entry` is called with the
  hook, a `*const PacketView` as the object and no message, and answers
  `PACKET_PASS`, `PACKET_DROP` or `PACKET_REFUSE`.
- `tags` - `PH_Direction` (`PH_IN`, the default, or `PH_OUT`),
  `PH_Priority` (-128..127, 0 when not given), `PH_Interface` (a name;
  every interface when not given), `PH_Keep` (TRUE: the hook stays
  when this base is closed).

**RESULT**

0; -1 with Errno() `ENOMEM` when there is no memory for it, `EINVAL`
for a hook already in a chain, a direction there is not, or an
interface name longer than IFNAMSIZ - 1.

**BEHAVIOR**

Coming in, a TCP segment, a UDP datagram, or an ICMP or ICMPv6 message
is shown after its checksum is checked and the stack has looked up what
it is for (`belongs`), before it is delivered or answered. Going out,
it is shown before its IP header goes on. The hooks of a chain are
asked from the highest priority down, those of one priority in the
order they came; the first answer that is not `PACKET_PASS` decides,
and another answer counts as a pass. `PACKET_DROP` drops the packet
and says nothing. `PACKET_REFUSE` answers a TCP segment with a reset
and a UDP datagram with a port unreachable (ICMP's rate limit holds),
and drops anything else. Going out it is a drop: a datagram's send
fails with `EPERM`, and a TCP segment is lost as the network might lose
it, so a connection that cannot send times out. What was stopped is
counted in `NetCounts`
(`hook_dropped`, `hook_refused`), and a packet coming in is copied to
every capture socket marked `CAPTURE_FILTERED`.

Never shown: anything on a loopback interface, IGMP, ICMPv4's errors
(types 3, 11, 12), ICMPv6's errors (1-4), Neighbor Discovery and MLD,
and the messages of this machine's DHCP and DHCPv6 client - so that no
hook can cut an interface off.

**CONTEXT**

- Waits: for the stack's lock.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

The hook itself runs under the stack's lock, on whichever task holds
it - the stack's for a packet coming in, the sender's for one going
out: it may not wait, call bsdsocket.library or touch a file, and
should be quick, since every packet waits for it.

**OWNERSHIP**

`hook` stays the caller's and must stay where it is until
RemPacketHook, or until this base is closed, which takes it out too -
unless `PH_Keep` keeps it, and then only RemPacketHook does.
`tags` is read during the call only. The PacketView and the bytes it
points to are the stack's and valid only while the hook runs.

**NOTES**

A firewall is a module of its own built on this: the stack names no
firewall and keeps no rules.

**BUGS**

None known.

**SEE ALSO**

`RemPacketHook`, `sdk.bsdsocket.PacketView`, `GetNetworkStatistics`

**EXAMPLES**

```zig
fn noTelnet(_: *utility.Hook, object: ?*anyopaque, _: ?*anyopaque) callconv(.c) usize {
    const view: *const bsd.PacketView = @ptrCast(@alignCast(object.?));
    if (view.protocol == bsd.IPPROTO_TCP and view.destination_port == 23) return bsd.PACKET_REFUSE;
    return bsd.PACKET_PASS;
}
var hook: utility.Hook = .{ .entry = &noTelnet };
_ = sb.AddPacketHook(&hook, &[_]utility.TagItem{ .{ .tag = bsd.PH_Interface, .data = @intFromPtr("wlan0") }, .{} });
```

## AddRouteTagList

A route added: to a net or a host through a gateway, or the default route; IPv4 or IPv6.

**SYNOPSIS**

```zig
fn AddRouteTagList(base: *SocketBase, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -148.

**INPUTS**

- `tags` - IPv4: `RTA_DefaultGateway` alone; or `RTA_Destination`,
  `RTA_NetMask` (a host unless given) and `RTA_Gateway`, addresses in
  network order. IPv6: `RTA_DefaultGateway6`; or `RTA_Destination6`,
  `RTA_PrefixLength6` (128 unless given) and `RTA_Gateway6` (none for
  a prefix on the link); and `RTA_Interface` with either - each address
  a pointer to an `in6_addr`.

**RESULT**

0, or -1 with Errno(): `EINVAL` (no destination or no gateway, a
prefix longer than 128, a group as the gateway, an interface that does
not speak IPv6, or an IPv6 prefix on the link without its interface),
`ENETUNREACH` (the gateway is on no interface's net or link), `ENXIO`
(no interface of that name), `ENOBUFS` (the route list is full).

**BEHAVIOR**

A route goes out of the interface whose net holds its gateway. A
default route replaces the one there was. Of the routes that hold an
address, the one with the longest netmask is taken.

An IPv6 route goes out of `RTA_Interface`, or of the interface its
router is on the link of - for a link-local router the first interface
that speaks IPv6. It stays until DeleteRouteTagList or until its
interface goes; a default route is one more beside those routers
advertise, and is taken as they are (`NETSTATUS_ROUTES6` shows them
all).

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The tags are read and not kept.

**NOTES**

The routes to an interface's own net come and go with it.

**BUGS**

None known.

**SEE ALSO**

`DeleteRouteTagList`, `AddInterfaceTagList`

**EXAMPLES**

```zig
const tags = [_]TagItem{ .{ .tag = bsd.RTA_DefaultGateway, .data = sb.Inet_Addr("10.0.2.2") }, .{} };
_ = sb.AddRouteTagList(&tags);

var router: bsd.in6_addr = .{};
_ = sb.Inet_PtoN(bsd.AF_INET6, "fe80::1", &router);
const tags6 = [_]TagItem{
    .{ .tag = bsd.RTA_DefaultGateway6, .data = @intFromPtr(&router) },
    .{ .tag = bsd.RTA_Interface, .data = @intFromPtr("eth0") },
    .{},
};
_ = sb.AddRouteTagList(&tags6);
```

## Bind

The local address and port a socket takes datagrams on and sends from.

**SYNOPSIS**

```zig
fn Bind(base: *SocketBase, socket: i32, address: *const sockaddr, address_length: u32) i32
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `socket` - a descriptor from Socket.
- `address` - a `sockaddr_in`: an address of this machine, or
  `INADDR_ANY` for all of them; a port, or 0 for one nobody has.
- `address_length` - its size, `@sizeOf(sockaddr_in)`.

**RESULT**

0, or -1 with Errno(): `EBADF`, `EINVAL` (already bound, or a short
address), `EAFNOSUPPORT`, `EADDRNOTAVAIL` (not an address of this
machine), `EADDRINUSE` (the port is taken on that address),
`EOPNOTSUPP` (a capture socket).

**BEHAVIOR**

A port is taken when another socket of the same type is bound to it on
the same address, or either of them is bound to `INADDR_ANY` - unless
both set `SO_REUSEADDR`. A TCP port a socket listens on is taken even
then: the option lets a server listen again where its last
connections - which have the listener's `SO_REUSEADDR` - are still in
TIME_WAIT, not two listeners share a port (Listen refuses the second
likewise). Port 0 picks the next free one from 49152 up.
A socket bound to one address takes only datagrams sent to it; one
bound to `INADDR_ANY` takes those to any of the machine's addresses and
its broadcasts.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`address` is read and not kept.

**NOTES**

GetSockName tells which port 0 picked.

**BUGS**

None known.

**SEE ALSO**

`Socket`, `Connect`, `GetSockName`, `SetSockOpt`

**EXAMPLES**

```zig
var here: bsd.sockaddr_in = .{ .sin_port = bsd.htons(7) };
if (sb.Bind(socket, here.anyConst(), @sizeOf(bsd.sockaddr_in)) < 0) return sb.Errno();
```

## CloseSocket

The socket closed and its descriptor free for the next Socket.

**SYNOPSIS**

```zig
fn CloseSocket(base: *SocketBase, socket: i32) i32
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `socket` - a descriptor from Socket.

**RESULT**

0, or -1 with Errno() `EBADF`.

**BEHAVIOR**

The datagrams still waiting on it are dropped, and its port is free
again. A stream socket's connection is not cut: what was written is
still sent, then FIN, and the connection finishes on its own - TIME_WAIT
included - while the library stays in memory for it. With `SO_LINGER`
on and a time of 0 it is reset instead; with a time, the call first
waits up to that many seconds for everything, FIN included, to be
acknowledged. A listener resets the connections it had not had
accepted. A call of another task waiting on the socket finds it gone
and answers `EBADF`.

**CONTEXT**

- Waits: only for the stack's lock, unless SO_LINGER has a time.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The socket is gone; the descriptor may name a new one after the next
Socket.

**NOTES**

Closing the library closes every socket still open.

**BUGS**

None known.

**SEE ALSO**

`Socket`

**EXAMPLES**

```zig
defer _ = sb.CloseSocket(socket);
```

## ConfigureInterfaceTagList

A running interface changed: its address, its net, the default route through it, its MTU, its IPv6 address, its privacy addresses, whether its device is on its link.

**SYNOPSIS**

```zig
fn ConfigureInterfaceTagList(base: *SocketBase, name: [*:0]const u8, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -132.

**INPUTS**

- `name` - the interface, as it was added.
- `tags` - `IFA_Address`, `IFA_NetMask` (network order), `IFA_Gateway`
  (made the default route), `IFA_MTU`, `IFA_Address6` with
  `IFA_Prefix6` (64 unless given), `IFA_PrivacyAddresses` (not 0 for
  on), `IFA_State` (`IFSTATE_UP` set or clear). What is not given
  stays.

**RESULT**

0, or -1 with Errno(): `ENXIO` (no such interface), `EINVAL` (lo0, a
gateway on no interface's net, an IPv6 address on an interface that
does not speak IPv6, or one that is a group), `ENOBUFS` (the interface
holds as many IPv6 addresses as it can), `EIO` (the device would not go
on or off its link), `ENOMEM`.

**BEHAVIOR**

A new address or netmask replaces the route to the interface's own
net, and a new address is announced to the net (a gratuitous ARP). The
MTU cannot go above what the link takes. Sockets bound to the old
address stay, and send from an address the interface no longer has.

`IFA_State` without `IFSTATE_UP` sends the device S2_OFFLINE: the
interface is down, nothing goes out of it and nothing comes in, and
it keeps its address and routes. With `IFSTATE_UP` the device gets
S2_ONLINE and the interface is up again; if its address is DHCP's,
the lease is renewed at once, since the link may be another one now.
A device already in the state asked for is left as it is.

`IFA_Address6` replaces the IPv6 address given by hand - by it, or
by AddInterfaceTagList's - and the route to its prefix on the link
(none for a prefix of 128); the new one is checked for a duplicate
before it is used. `::` takes the address away. The link-local address
and those from routers' prefixes and from DHCPv6 stay.

`IFA_PrivacyAddresses` turned on makes a temporary address for each
prefix at once; turned off, every temporary address goes, and with it
what was connected from it.

**CONTEXT**

- Waits: for the stack's lock, and for the device with `IFA_State`.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; `IFA_State` makes a message port.

**OWNERSHIP**

The tags are read and not kept.

**NOTES**

What DHCP does to an interface it has an address for, a program can do
with this by hand.

**BUGS**

None known.

**SEE ALSO**

`AddInterfaceTagList`, `QueryInterfaceTagList`, `AddRouteTagList`

**EXAMPLES**

```zig
const tags = [_]TagItem{ .{ .tag = bsd.IFA_Address, .data = sb.Inet_Addr("10.0.2.16") }, .{} };
_ = sb.ConfigureInterfaceTagList("eth0", &tags);
```

## Connect

A connection opened to the peer, for a stream socket; for a datagram socket, the peer it sends to by default and the only one it takes datagrams from.

**SYNOPSIS**

```zig
fn Connect(base: *SocketBase, socket: i32, address: *const sockaddr, address_length: u32) i32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `socket` - a descriptor from Socket.
- `address` - the peer, a `sockaddr_in`; one whose family is
  `AF_UNSPEC` undoes the connection.
- `address_length` - its size.

**RESULT**

0, or -1 with Errno(): `EBADF`, `EINVAL`, `EAFNOSUPPORT`, `EOPNOTSUPP`
(a capture socket),
`EADDRNOTAVAIL` (no port of its own could be had, or an address that
is none or for many); for a stream socket also `EINPROGRESS` (it does
not wait, and the connection is on its way), `EALREADY`, `EISCONN`,
`ENETUNREACH`, `ECONNREFUSED` (the peer reset it), `ETIMEDOUT`,
`EINTR`.

**BEHAVIOR**

A stream socket sends its SYN, bound first to a port of its own and
to the address of the interface the route picks, and waits until the
connection stands or is refused, or `SO_SNDTIMEO` passes. One that does
not wait answers `EINPROGRESS` at once; WaitSelect then says it is
writable when the connection stands, and `SO_ERROR` why it failed if
it did.

A datagram socket sends nothing: it only remembers the peer. From then
on Send needs no address, SendTo refuses one (`EISCONN`), and
datagrams from anyone else are left to other sockets or dropped. A
socket not yet bound is bound to a port of its own. Connecting again
replaces the peer.

**CONTEXT**

- Waits: for a stream socket, yes, unless it does not wait.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`address` is read and not kept.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`Send`, `Recv`, `GetPeerName`, `Bind`

**EXAMPLES**

```zig
var peer: bsd.sockaddr_in = .{ .sin_port = bsd.htons(7), .sin_addr = .{ .s_addr = sb.Inet_Addr("10.0.2.2") } };
if (sb.Connect(socket, peer.anyConst(), @sizeOf(bsd.sockaddr_in)) < 0) return sb.Errno();
```

## DeleteRouteTagList

A route taken away: the one to a net or host, or the default route; IPv4 or IPv6.

**SYNOPSIS**

```zig
fn DeleteRouteTagList(base: *SocketBase, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -152.

**INPUTS**

- `tags` - IPv4: `RTA_Destination` and `RTA_NetMask` (a host unless
  given); or `RTA_DefaultGateway`, with any value, for the default
  route. IPv6: `RTA_Destination6` and `RTA_PrefixLength6` (128 unless
  given), with `RTA_Gateway6` and `RTA_Interface` if only the route
  through that router or on that interface is meant; or
  `RTA_DefaultGateway6`, a router's address for the default route
  through it, 0 for every default route.

**RESULT**

0, or -1 with Errno(): `EINVAL` (no destination, a prefix longer than
128), `ENXIO` (there is no such route, or no interface of that name).

**BEHAVIOR**

The route is found by its destination and netmask, as it was added.
IPv6 routes are found by their prefix - and router and interface when
they are given - and every one that fits goes, whether it was added
by hand or a router advertised it; an advertised one comes back with
the router's next advertisement.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The tags are read and not kept.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AddRouteTagList`

**EXAMPLES**

```zig
const tags = [_]TagItem{ .{ .tag = bsd.RTA_DefaultGateway, .data = 0 }, .{} };
_ = sb.DeleteRouteTagList(&tags);
```

## Errno

The error number of the opener's last call that failed.

**SYNOPSIS**

```zig
fn Errno(base: *SocketBase) i32
```

**SINCE**

1.0. LVO -80.

**INPUTS**

None.

**RESULT**

An `E*` value of sdk.bsdsocket, or 0 if no call has failed yet.

**BEHAVIOR**

A call that succeeds leaves it as it was.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

SetErrnoPtr has it written to a variable of the program's as well.

**BUGS**

None known.

**SEE ALSO**

`SetErrnoPtr`, `SocketBaseTagList`

**EXAMPLES**

```zig
if (sb.Socket(bsd.PF_INET, bsd.SOCK_DGRAM, 0) < 0 and sb.Errno() == bsd.EMFILE) return;
```

## FreeAddrInfo

A list GetAddrInfo made, given back whole.

**SYNOPSIS**

```zig
fn FreeAddrInfo(base: *SocketBase, list: *addrinfo) void
```

**SINCE**

1.1. LVO -204.

**INPUTS**

- `list` - the first entry, as GetAddrInfo answered it.

**RESULT**

None.

**BEHAVIOR**

The list is one block, which goes with its first entry; every entry
and what they point at are gone after it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The list is the library's again.

**NOTES**

An entry further down the list is not a list of its own: only the
first may be given.

**BUGS**

None known.

**SEE ALSO**

`GetAddrInfo`

**EXAMPLES**

```zig
var list: ?*bsd.addrinfo = null;
if (sb.GetAddrInfo("example.org", "80", null, &list) == 0) sb.FreeAddrInfo(list.?);
```

## GetAddrInfo

The addresses of `node` for `service`, as a list of `addrinfo` ready for Socket and Connect (or Bind).

**SYNOPSIS**

```zig
fn GetAddrInfo(base: *SocketBase, node: ?[*:0]const u8, service: ?[*:0]const u8, hints: ?*const addrinfo, result: *?*addrinfo) i32
```

**SINCE**

1.1. LVO -200.

**INPUTS**

- `node` - a name, a dotted IPv4 address, or IPv6 text - a link-local
  one may carry its interface, `fe80::1%eth0`; null for this machine.
- `service` - a port number, or one of the names `ftp`, `ssh`,
  `telnet`, `smtp`, `domain`, `http`, `ntp`, `https`; null for port 0.
- `hints` - null, or an `addrinfo` whose `ai_family` (AF_UNSPEC,
  AF_INET, AF_INET6), `ai_socktype` (0, SOCK_STREAM, SOCK_DGRAM),
  `ai_protocol` and `ai_flags` (AI_*) narrow what is wanted; every
  other field 0.
- `result` - where the list goes.

**RESULT**

0 with the list in `*result`, or an EAI_* code with `*result` null:
`EAI_NONAME` (no such host, or neither node nor service), `EAI_AGAIN`
(no name server answered), `EAI_FAIL` (no name server to ask, or an
answer that made no sense), `EAI_FAMILY`, `EAI_SOCKTYPE`,
`EAI_SERVICE` (a service with no port for it), `EAI_BADFLAGS`,
`EAI_MEMORY`.

**BEHAVIOR**

A name is looked up as GetHostByName looks it up - hosts file, cache,
DNS - for AAAA and A records as the family asks; IPv4 addresses come
as `sockaddr_in`, IPv6 ones as `sockaddr_in6`, and for AF_INET6 with
AI_V4MAPPED the IPv4 ones mapped when there are no IPv6 ones (with
AI_ALL too, as well as them). Without AI_PASSIVE a null node is the
loopback, with it the address that means all of the machine's. With
no socket type there is an entry for each of TCP and UDP per address.
The addresses come in the order RFC 6724 has for them: the ones there
is a route to first, then by scope, the policy table's precedence
and the longest prefix shared with the source that would be used.
AI_ADDRCONFIG leaves out a family no interface but lo0 has an address
of - an IPv6 link-local address does not count.

**CONTEXT**

- Waits: yes: for the name servers, as GetHostByName.
- Interrupts: no.
- Locks: none needed.
- Process: a process, to read the hosts file; a Task will do for an
  address given as text.

**OWNERSHIP**

The list is the caller's, one block, given back whole with
FreeAddrInfo on its first entry.

**NOTES**

The canonical name is the name the lookup found the addresses under -
in the stack's domain, for a name without dots that was found there.

**BUGS**

No services database: a service is a number or one of the names above.

**SEE ALSO**

`FreeAddrInfo`, `GetHostByName`, `Inet_PtoN`

**EXAMPLES**

```zig
const hints: bsd.addrinfo = .{ .ai_socktype = bsd.SOCK_STREAM };
var list: ?*bsd.addrinfo = null;
if (sb.GetAddrInfo("example.org", "80", &hints, &list) != 0) return;
defer sb.FreeAddrInfo(list.?);
var entry = list;
while (entry) |each| : (entry = each.ai_next) {
    const socket = sb.Socket(each.ai_family, each.ai_socktype, each.ai_protocol);
    if (socket >= 0 and sb.Connect(socket, each.ai_addr.?, each.ai_addrlen) == 0) break;
}
```

## GetDTableSize

How many sockets the opener may have open at once.

**SYNOPSIS**

```zig
fn GetDTableSize(base: *SocketBase) i32
```

**SINCE**

1.0. LVO -76.

**INPUTS**

None.

**RESULT**

The size of the descriptor table: 64, unless SocketBaseTagList's
`SBTC_DTABLESIZE` changed it.

**BEHAVIOR**

Descriptors run from 0 to one less than this.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`SocketBaseTagList`, `Socket`

**EXAMPLES**

```zig
const most = sb.GetDTableSize();
```

## GetHostByAddr

The name an address has.

**SYNOPSIS**

```zig
fn GetHostByAddr(base: *SocketBase, address: *const anyopaque, length: u32, address_type: i32) ?*hostent
```

**SINCE**

1.0. LVO -168.

**INPUTS**

- `address` - an IPv4 address, four bytes in network order as
  `in_addr` holds it, or an IPv6 one, sixteen as `in6_addr` does.
- `length` - 4 for `AF_INET`, 16 for `AF_INET6`.
- `address_type` - `AF_INET` or `AF_INET6`.

**RESULT**

A `hostent` of that family with the name and the address, or null
with `SBTC_HERRNO` saying why, as GetHostByName: also `NO_RECOVERY` for
another length or family.

**BEHAVIOR**

The hosts file first, `localhost` for a loopback address, then a PTR
question to the name servers, as GetHostByName asks them: for
`d.c.b.a.in-addr.arpa`, or for an IPv6 address its 32 nibbles in
reverse under `ip6.arpa` (RFC 3596). An IPv4 address mapped into IPv6
is looked up as IPv4. Reverse answers are not cached.

**CONTEXT**

- Waits: yes, for the name servers.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process, to read the hosts file.

**OWNERSHIP**

As GetHostByName.

**NOTES**

GetNameInfo answers the same for a sockaddr, and a port's service too.

**BUGS**

None known.

**SEE ALSO**

`GetHostByName`, `GetNameInfo`

**EXAMPLES**

```zig
const address = sb.Inet_Addr("10.0.2.2");
if (sb.GetHostByAddr(&address, 4, bsd.AF_INET)) |host| _ = Printf(dl, "%s\n", .{host.h_name.?});
```

## GetHostByName

The addresses a name has.

**SYNOPSIS**

```zig
fn GetHostByName(base: *SocketBase, name: [*:0]const u8) ?*hostent
```

**SINCE**

1.0. LVO -164.

**INPUTS**

- `name` - a host's name, "www.example.org", or an address as dotted
  text.

**RESULT**

A `hostent` - its name as the answer spelled it, and up to eight
addresses in network order - or null, with SocketBaseTagList's
`SBTC_HERRNO` saying why: `HOST_NOT_FOUND`, `NO_DATA` (a name without
addresses), `TRY_AGAIN` (no server answered, or a break signal came),
`NO_RECOVERY` (no name server to ask).

**BEHAVIOR**

Looked for in turn: dotted text, which is its own answer; the hosts
file, `ENVARC:Sys/net/hosts`; `localhost`; the cache of earlier
answers; and DNS - the name servers DHCP, the interface files and
AddDomainNameServer gave, each asked three times, two seconds each. A
name without dots is asked for in the stack's domain first. What DNS
answers is cached for its time to live, between 30 s and an hour.

**CONTEXT**

- Waits: yes, for the name servers; the break signals end it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process, to read the hosts file; a task goes without it.

**OWNERSHIP**

The hostent is in the opener's base: the next GetHostByName or
GetHostByAddr overwrites it.

**NOTES**

An answer counts only if it comes from the server asked, from port
53, with the random id asked with; every length in it is checked
against the packet before it is read.

**BUGS**

None known.

**SEE ALSO**

`GetHostByAddr`, `AddDomainNameServer`, `SocketBaseTagList`

**EXAMPLES**

```zig
const host = sb.GetHostByName("example.org") orelse return;
var to: bsd.sockaddr_in = .{ .sin_port = bsd.htons(80) };
to.sin_addr.s_addr = @as(*align(1) const u32, @ptrCast(host.h_addr_list.?[0].?)).*;
```

## GetHostName

The machine's name, into the caller's buffer.

**SYNOPSIS**

```zig
fn GetHostName(base: *SocketBase, name: [*]u8, length: u32) i32
```

**SINCE**

1.0. LVO -172.

**INPUTS**

- `name` - where it goes.
- `length` - the room there, its NUL included.

**RESULT**

0, or -1 with Errno() `EINVAL` when it does not fit.

**BEHAVIOR**

The name in `ENVARC:Sys/net/hostname`, read the first time an
interface is added or the name is asked for, or "poweros" without one;
SetHostName's once it has been called.

**CONTEXT**

- Waits: for the stack's lock, and the first time for the file.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`SetHostName`

**EXAMPLES**

```zig
var name: [64]u8 = undefined;
_ = sb.GetHostName(&name, name.len);
```

## GetNameInfo

A sockaddr's address as a host name and its port as a service's, the reverse of GetAddrInfo.

**SYNOPSIS**

```zig
fn GetNameInfo(base: *SocketBase, address: *const sockaddr, address_length: u32, host: ?[*]u8, host_length: u32, service: ?[*]u8, service_length: u32, flags: i32) i32
```

**SINCE**

1.1. LVO -208.

**INPUTS**

- `address`, `address_length` - a `sockaddr_in` or a `sockaddr_in6`.
- `host`, `host_length` - where the host goes, NUL-terminated; null
  for none. `NI_MAXHOST` bytes always do.
- `service`, `service_length` - where the service goes; null for none.
  `NI_MAXSERV` bytes always do.
- `flags` - `NI_*`.

**RESULT**

0, or an EAI_* code: `EAI_FAMILY` (another family, or a sockaddr too
short for its own), `EAI_NONAME` (no name, with `NI_NAMEREQD`, or
neither host nor service asked for), `EAI_AGAIN` (no name server
answered, with `NI_NAMEREQD`), `EAI_OVERFLOW` (a buffer too small).

**BEHAVIOR**

The host is the name GetHostByAddr finds - the hosts file, `localhost`,
a PTR question - or, with `NI_NUMERICHOST` or when there is none, the
address as Inet_NtoP writes it: an IPv4 one mapped into IPv6 as its
dotted quad, a link-local one followed by `%` and its interface. With
`NI_NOFQDN` a name ending in the stack's domain loses it. The service is
the port's name if GetAddrInfo knows one, else its number.

**CONTEXT**

- Waits: yes, for the name servers, unless `NI_NUMERICHOST`.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a process, to read the hosts file.

**OWNERSHIP**

The buffers are the caller's; nothing is kept.

**NOTES**

None.

**BUGS**

No services database: a port has a name only among GetAddrInfo's.

**SEE ALSO**

`GetAddrInfo`, `GetHostByAddr`, `Inet_NtoP`

**EXAMPLES**

```zig
var host: [bsd.NI_MAXHOST]u8 = undefined;
var service: [bsd.NI_MAXSERV]u8 = undefined;
if (sb.GetNameInfo(from.any(), from_length, &host, host.len, &service, service.len, 0) == 0) {
    _ = Printf(dl, "%s port %s\n", .{ @as([*:0]const u8, @ptrCast(&host)), @as([*:0]const u8, @ptrCast(&service)) });
}
```

## GetNetworkStatistics

The stack's counters, its routes, its sockets or its ARP cache, as they are now.

**SYNOPSIS**

```zig
fn GetNetworkStatistics(base: *SocketBase, kind: u32, buffer: ?*anyopaque, size: u32) i32
```

**SINCE**

1.0. LVO -180.

**INPUTS**

- `kind` - `NETSTATUS_COUNTS` (a `NetCounts`), `NETSTATUS_ROUTES` (a
  `RouteInfo` per route), `NETSTATUS_SOCKETS` (a `SocketInfo` per
  socket), `NETSTATUS_ARP` (an `ArpInfo` per entry),
  `NETSTATUS_ADDRESSES6` (an `Address6Info` per IPv6 address),
  `NETSTATUS_ROUTES6` (a `Route6Info` per IPv6 route) or
  `NETSTATUS_NEIGHBORS` (a `NeighborInfo` per entry) or
  `NETSTATUS_NAMESERVERS` (a `NameServerInfo` per name server).
- `buffer` - where they go; may be null when `size` is 0.
- `size` - the bytes `buffer` holds.

**RESULT**

How many there are - 1 for the counters - even when `buffer` held
fewer; or -1 with Errno() `EINVAL` for a kind there is not.

**BEHAVIOR**

As many whole entries as fit in `size` are written, in the stack's
order: routes as they were added, sockets newest first, the ARP
entries in use. Everything is copied under the stack's lock, so the
entries belong together; what changes afterwards does not change
them.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's; nothing is allocated.

**NOTES**

A caller that wants every entry asks with a size of 0 first, or with a
buffer large enough for what it expects and again when the answer is
larger.

**BUGS**

None known.

**SEE ALSO**

`QueryInterfaceTagList`, `ObtainInterfaceList`

**EXAMPLES**

```zig
var routes: [16]bsd.RouteInfo = undefined;
const count = sb.GetNetworkStatistics(bsd.NETSTATUS_ROUTES, &routes, @sizeOf(@TypeOf(routes)));
```

## GetPeerName

The address and port the socket is connected to.

**SYNOPSIS**

```zig
fn GetPeerName(base: *SocketBase, socket: i32, address: *sockaddr, address_length: *u32) i32
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `socket` - a descriptor from Socket.
- `address` - where the `sockaddr_in` goes.
- `address_length` - in, the room at `address`; out,
  `@sizeOf(sockaddr_in)`.

**RESULT**

0, or -1 with Errno(): `EBADF`, `ENOTCONN` (the socket is not
connected).

**BEHAVIOR**

As much of the address is written as there is room for.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetSockName`, `Connect`

**EXAMPLES**

```zig
var peer: bsd.sockaddr_in = .{};
var size: u32 = @sizeOf(bsd.sockaddr_in);
if (sb.GetPeerName(socket, peer.any(), &size) < 0) return sb.Errno();
```

## GetSockName

The address and port the socket is bound to.

**SYNOPSIS**

```zig
fn GetSockName(base: *SocketBase, socket: i32, address: *sockaddr, address_length: *u32) i32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `socket` - a descriptor from Socket.
- `address` - where the `sockaddr_in` goes.
- `address_length` - in, the room at `address`; out,
  `@sizeOf(sockaddr_in)`.

**RESULT**

0, or -1 with Errno() `EBADF`.

**BEHAVIOR**

A socket not bound yet answers `INADDR_ANY` and port 0. As much of the
address is written as there is room for.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

How to learn the port Bind picked for port 0.

**BUGS**

None known.

**SEE ALSO**

`GetPeerName`, `Bind`

**EXAMPLES**

```zig
var here: bsd.sockaddr_in = .{};
var size: u32 = @sizeOf(bsd.sockaddr_in);
_ = sb.GetSockName(socket, here.any(), &size);
const port = bsd.ntohs(here.sin_port);
```

## GetSockOpt

One of the socket's options read into `value`.

**SYNOPSIS**

```zig
fn GetSockOpt(base: *SocketBase, socket: i32, level: i32, option: i32, value: *anyopaque, value_length: *u32) i32
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `socket` - a descriptor from Socket.
- `level` - `SOL_SOCKET`, `IPPROTO_TCP`, `IPPROTO_IP` or
  `IPPROTO_IPV6`.
- `option` - any SetSockOpt takes but the memberships, and `SO_ERROR`
  (the socket's pending error, which reading clears) and `SO_TYPE` (its
  SOCK_*), each an i32.
- `value` - where the value goes.
- `value_length` - in, the room at `value`; out, the value's size.

**RESULT**

0, or -1 with Errno(): `EBADF`, `ENOPROTOOPT`, `EINVAL` (too little
room).

**BEHAVIOR**

The flags answer 1 or 0. `IP_MULTICAST_TTL` and `IP_MULTICAST_LOOP`
answer a u8 when `value_length` says there is room for no more, an
i32 else; `IP_MULTICAST_IF` the interface's address as an `in_addr`,
`INADDR_ANY` when none was named.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`SetSockOpt`

**EXAMPLES**

```zig
var pending: i32 = 0;
var size: u32 = @sizeOf(i32);
_ = sb.GetSockOpt(socket, bsd.SOL_SOCKET, bsd.SO_ERROR, &pending, &size);
```

## GetSocketEvents

The next of the opener's sockets that has events to tell of, and which.

**SYNOPSIS**

```zig
fn GetSocketEvents(base: *SocketBase, events: *u32) i32
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `events` - gets the socket's events, FD_*.

**RESULT**

The socket's descriptor, or -1 when no socket has any.

**BEHAVIOR**

A socket tells of the events its `SO_EVENTMASK` names - `FD_READ` when
something comes to read, `FD_WRITE` when it can send, `FD_ERROR` when
the network reports an error for it - by raising the signal
`SBTC_SIGEVENTMASK` set, and keeps them until they are taken here. The
sockets are looked at in turn, starting after the one answered last,
so none is left waiting behind a busy one. A program serves any number
of sockets from its own Wait this way, beside its windows, without
WaitSelect.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; the events are taken.

**NOTES**

Call it until it answers -1 each time the event signal comes: one
signal may stand for events on many sockets.

**BUGS**

None known.

**SEE ALSO**

`SetSockOpt`, `SocketBaseTagList`, `WaitSelect`

**EXAMPLES**

```zig
var events: u32 = 0;
var socket = sb.GetSocketEvents(&events);
while (socket >= 0) : (socket = sb.GetSocketEvents(&events)) handle(socket, events);
```

## If_IndexToName

The name of the interface at `index`, into `name`.

**SYNOPSIS**

```zig
fn If_IndexToName(base: *SocketBase, index: u32, name: [*]u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -196.

**INPUTS**

- `index` - an interface's index, as If_NameToIndex or a
  `sin6_scope_id` has it.
- `name` - room for `IFNAMSIZ` bytes.

**RESULT**

`name`, holding the interface's name, or null with errno ENXIO when no
interface has that index.

**BEHAVIOR**

The name is copied with its NUL.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`name` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`If_NameToIndex`

**EXAMPLES**

```zig
var name: [bsd.IFNAMSIZ]u8 = undefined;
const text = sb.If_IndexToName(from.sin6_scope_id, &name) orelse return;
```

## If_NameToIndex

The index of the interface called `name`: what `sin6_scope_id` names it by.

**SYNOPSIS**

```zig
fn If_NameToIndex(base: *SocketBase, name: [*:0]const u8) u32
```

**SINCE**

1.1. LVO -192.

**INPUTS**

- `name` - the interface's name, "eth0".

**RESULT**

Its index, 1 or more, or 0 with errno ENXIO when there is no such
interface.

**BEHAVIOR**

lo0 is 1, and the others count up in the order of the stack's
interface slots; an index stays the interface's until it is removed,
and the next interface added may take it then.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is kept.

**NOTES**

A link-local address means something only with its interface:
`fe80::1%eth0` is `fe80::1` with this index in `sin6_scope_id`.

**BUGS**

None known.

**SEE ALSO**

`If_IndexToName`, `Inet_PtoN`

**EXAMPLES**

```zig
var to: bsd.sockaddr_in6 = .{ .sin6_scope_id = sb.If_NameToIndex("eth0") };
_ = sb.Inet_PtoN(bsd.AF_INET6, "fe80::2", &to.sin6_addr);
```

## Inet_Addr

Dotted text, "10.0.2.2", as an IPv4 address.

**SYNOPSIS**

```zig
fn Inet_Addr(base: *SocketBase, text: [*:0]const u8) u32
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `text` - four numbers from 0 to 255 with dots between.

**RESULT**

The address in network order, as `in_addr.s_addr` holds it, or
`INADDR_NONE` when the text is no address.

**BEHAVIOR**

Only the four-part decimal form is taken.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

"255.255.255.255" is a real address and answers the same as text that
is none.

**BUGS**

None known.

**SEE ALSO**

`Inet_NtoA`

**EXAMPLES**

```zig
var to: bsd.sockaddr_in = .{ .sin_port = bsd.htons(7), .sin_addr = .{ .s_addr = sb.Inet_Addr("10.0.2.2") } };
```

## Inet_NtoA

An IPv4 address as dotted text, "10.0.2.15".

**SYNOPSIS**

```zig
fn Inet_NtoA(base: *SocketBase, address: u32) [*:0]const u8
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `address` - in network order, as `in_addr.s_addr` holds it.

**RESULT**

The text, in a buffer of the opener's base.

**BEHAVIOR**

Four numbers from 0 to 255, with dots between.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the base's: the next Inet_NtoA overwrites it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`Inet_Addr`

**EXAMPLES**

```zig
_ = Printf(dl, "from %s\n", .{sb.Inet_NtoA(from.sin_addr.s_addr)});
```

## Inet_NtoP

An address as text: IPv4's dotted quad, or IPv6's as RFC 5952 writes it.

**SYNOPSIS**

```zig
fn Inet_NtoP(base: *SocketBase, family: i32, source: *const anyopaque, destination: [*]u8, size: u32) ?[*:0]u8
```

**SINCE**

1.1. LVO -184.

**INPUTS**

- `family` - AF_INET or AF_INET6.
- `source` - an `in_addr` for AF_INET, an `in6_addr` for AF_INET6.
- `destination` - where the text goes, NUL-terminated.
- `size` - its bytes: INET_ADDRSTRLEN and INET6_ADDRSTRLEN always do.

**RESULT**

`destination`, or null with the errno set: EAFNOSUPPORT for another
family, ENOSPC when the text and its NUL do not fit.

**BEHAVIOR**

IPv4 as four decimal numbers with dots between. IPv6 in lower case,
each group without its leading zeros, the longest run of two or more
zero groups as `::` (the first of runs equally long), and an IPv4
address mapped into IPv6 (`::ffff:0:0/96`) with its last 32 bits
dotted: `::ffff:10.0.2.15`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The text is the caller's, in the caller's buffer.

**NOTES**

A zone (`%eth0`) is not part of an address and is not written.

**BUGS**

None known.

**SEE ALSO**

`Inet_PtoN`, `Inet_NtoA`

**EXAMPLES**

```zig
var text: [bsd.INET6_ADDRSTRLEN]u8 = undefined;
_ = sb.Inet_NtoP(bsd.AF_INET6, &from.sin6_addr, &text, text.len);
```

## Inet_PtoN

Text as an address: IPv4's dotted quad, or IPv6 in any form RFC 4291 allows.

**SYNOPSIS**

```zig
fn Inet_PtoN(base: *SocketBase, family: i32, text: [*:0]const u8, destination: *anyopaque) i32
```

**SINCE**

1.1. LVO -188.

**INPUTS**

- `family` - AF_INET or AF_INET6.
- `text` - the address, NUL-terminated.
- `destination` - an `in_addr` for AF_INET, an `in6_addr` for AF_INET6.

**RESULT**

1 with the address in `destination`; 0 when the text is no address of
the family, `destination` untouched; -1 with errno EAFNOSUPPORT for
another family.

**BEHAVIOR**

AF_INET takes exactly four decimal numbers from 0 to 255 with dots
between, none with a leading zero but a lone 0 - not the shorter or
octal forms Inet_Addr also reads. AF_INET6 takes eight groups of one
to four hex digits, one run of them written `::`, and the last two as a
dotted IPv4 address if the text likes.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is kept.

**NOTES**

A zone (`fe80::1%eth0`) is not an address and answers 0; its
interface belongs in `sin6_scope_id`.

**BUGS**

None known.

**SEE ALSO**

`Inet_NtoP`, `Inet_Addr`

**EXAMPLES**

```zig
var to: bsd.sockaddr_in6 = .{ .sin6_port = bsd.htons(80) };
if (sb.Inet_PtoN(bsd.AF_INET6, "fec0::2", &to.sin6_addr) != 1) return;
```

## IoctlSocket

A socket's control requests.

**SYNOPSIS**

```zig
fn IoctlSocket(base: *SocketBase, socket: i32, request: u32, argument: *anyopaque) i32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `socket` - a descriptor from Socket.
- `request` - `FIONBIO`: `argument` is an i32, not 0 for a socket
  whose calls never wait, 0 for one that does; `FIONREAD`: `argument`
  is an u32 that gets the bytes of the next datagram, 0 if none - on a
  stream socket, every byte there is to read; `SIOCATMARK`: `argument`
  is an i32 that gets 1 when a stream socket's next byte is the one
  after its urgent byte (reads stop there), else 0.
- `argument` - as the request says.

**RESULT**

0, or -1 with Errno(): `EBADF`, `EINVAL` (a request there is not).

**BEHAVIOR**

A socket that does not wait answers `EWOULDBLOCK` where it would have
waited.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

FIONREAD counts the next datagram, which is what one RecvFrom takes.

**BUGS**

None known.

**SEE ALSO**

`SetSockOpt`, `RecvFrom`, `WaitSelect`

**EXAMPLES**

```zig
var never: i32 = 1;
_ = sb.IoctlSocket(socket, bsd.FIONBIO, &never);
```

## Listen

A stream socket made a listener: connections to its port are taken and wait for Accept.

**SYNOPSIS**

```zig
fn Listen(base: *SocketBase, socket: i32, backlog: i32) i32
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `socket` - a stream socket, not connected.
- `backlog` - how many connections may wait for Accept, from 1 to
  `SOMAXCONN` (8); more is taken as 8.

**RESULT**

0, or -1 with Errno(): `EBADF`, `EOPNOTSUPP` (not a stream socket),
`EINVAL` (connecting or connected), `EADDRNOTAVAIL`, `EADDRINUSE`
(another socket listens on its port and address already: two bound
with `SO_REUSEADDR`, the first listening).

**BEHAVIOR**

A socket not bound yet is bound to a port nobody has, which
GetSockName tells. A SYN to the port makes a connection at once and
answers it; the connection waits, once it stands, until Accept takes
it. When `backlog` connections wait already, further SYNs are left
unanswered, and their senders try again. Calling Listen again changes
the backlog.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

WaitSelect says a listener is ready to read when a connection waits.

**BUGS**

None known.

**SEE ALSO**

`Accept`, `Bind`, `Socket`

**EXAMPLES**

```zig
var here: bsd.sockaddr_in = .{ .sin_port = bsd.htons(23) };
_ = sb.Bind(server, here.anyConst(), @sizeOf(bsd.sockaddr_in));
if (sb.Listen(server, 4) < 0) return sb.Errno();
```

## ObtainInterfaceList

A list of every interface's name, the caller's to walk.

**SYNOPSIS**

```zig
fn ObtainInterfaceList(base: *SocketBase) ?*List
```

**SINCE**

1.0. LVO -140.

**INPUTS**

None.

**RESULT**

A list of `InterfaceNode`s - lo0 first, then the others in the order
they were added - or null with Errno() `ENOMEM`.

**BEHAVIOR**

The list is a copy made at the call: interfaces added or taken away
afterwards do not change it. Each node's `ln_Name` points at its
`name`.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The caller's, until ReleaseInterfaceList frees it.

**NOTES**

QueryInterfaceTagList tells about each name.

**BUGS**

None known.

**SEE ALSO**

`ReleaseInterfaceList`, `QueryInterfaceTagList`

**EXAMPLES**

```zig
const list = sb.ObtainInterfaceList() orelse return;
defer sb.ReleaseInterfaceList(list);
var it = list.iterator();
while (it.next()) |node| _ = Printf(dl, "%s\n", .{node.name.?});
```

## ObtainSocket

The socket handed over under `id`, taken into the opener's table.

**SYNOPSIS**

```zig
fn ObtainSocket(base: *SocketBase, id: i32, domain: i32, socket_type: i32, protocol: i32) i32
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `id` - what ReleaseSocket answered.
- `domain` - the socket's family, `PF_INET` or `PF_INET6`, as a
  check; or `PF_UNSPEC` for either, when the taker does not know it.
- `socket_type` - the socket's type, as a check.
- `protocol` - its protocol, or 0.

**RESULT**

Its descriptor in the opener's table, or -1 with Errno(): `EINVAL`
(nothing waits under that id, or not of that family or type),
`EMFILE`.

**BEHAVIOR**

The socket is the opener's from now on: its readiness raises the
opener's signal, and closing the library closes it.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The socket becomes the opener's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ReleaseSocket`

**EXAMPLES**

```zig
const socket = sb.ObtainSocket(id, bsd.PF_INET, bsd.SOCK_DGRAM, 0);
```

## QueryInterfaceTagList

What an interface is, each answer where its tag points.

**SYNOPSIS**

```zig
fn QueryInterfaceTagList(base: *SocketBase, name: [*:0]const u8, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -136.

**INPUTS**

- `name` - the interface: "lo0", or as it was added.
- `tags` - each an `IFQ_*` tag with a pointer to where its answer
  goes: `IFQ_Address`, `IFQ_NetMask`, `IFQ_Broadcast`, `IFQ_Gateway`
  (u32, network order), `IFQ_MTU`, `IFQ_State` (IFSTATE_*),
  `IFQ_DeviceUnit`, `IFQ_PacketsDropped` (u32), `IFQ_PacketsSent`,
  `IFQ_PacketsReceived`, `IFQ_BytesSent` and `IFQ_BytesReceived`
  (since 1.14), `IFQ_Speed` (u64), `IFQ_HardwareAddress` ([6]u8),
  `IFQ_DeviceName` ([*:0]const u8, or null for lo0),
  `IFQ_TimeServer`, `IFQ_TimeServer2` (u32, network order: the time
  servers DHCP named, or 0).

**RESULT**

0, or -1 with Errno(): `ENXIO` (no such interface), `EINVAL` (a tag
there is not, or one with no pointer).

**BEHAVIOR**

The answers are taken together, under the stack's lock, so they
belong to one moment. The counts run from the interface's start: the
packets as the stack sent and took them, the bytes as they were
handed to the link and taken from it - an IP packet's whole length,
an ARP packet's, without the link's header. lo0 counts what it sends
both ways. The difference of two readings is what went in between,
which is how a program shows a rate.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`IFQ_DeviceName`'s string is the interface's, good while it is there.

**NOTES**

How AddNetInterface learns the address DHCP got.

**BUGS**

None known.

**SEE ALSO**

`ObtainInterfaceList`, `ConfigureInterfaceTagList`

**EXAMPLES**

```zig
var address: u32 = 0;
const tags = [_]TagItem{ .{ .tag = bsd.IFQ_Address, .data = @intFromPtr(&address) }, .{} };
if (sb.QueryInterfaceTagList("eth0", &tags) == 0) _ = Printf(dl, "%s\n", .{sb.Inet_NtoA(address)});
```

## Recv

The next datagram waiting on the socket, into `buffer`.

**SYNOPSIS**

```zig
fn Recv(base: *SocketBase, socket: i32, buffer: *anyopaque, length: u32, flags: u32) i32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `socket` - a datagram socket.
- `buffer` - where the data goes.
- `length` - its size.
- `flags` - as RecvFrom takes them.

**RESULT**

The bytes put in `buffer`, or -1 with Errno(), as RecvFrom.

**BEHAVIOR**

RecvFrom without the sender's address.

**CONTEXT**

- Waits: yes, unless the socket does not wait.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; the one that opened the base.

**OWNERSHIP**

As RecvFrom.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`RecvFrom`, `Send`, `Connect`

**EXAMPLES**

```zig
var buffer: [512]u8 = undefined;
const got = sb.Recv(socket, &buffer, buffer.len, 0);
```

## RecvFrom

The next datagram waiting on the socket, into `buffer`, and the address it came from; for a stream socket, what has come on its connection.

**SYNOPSIS**

```zig
fn RecvFrom(base: *SocketBase, socket: i32, buffer: *anyopaque, length: u32, flags: u32,
    from: ?*sockaddr, from_length: ?*u32) i32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `socket` - a datagram socket.
- `buffer` - where the data goes.
- `length` - its size.
- `flags` - `MSG_PEEK` leaves the datagram to be read again;
  `MSG_DONTWAIT` does not wait for this one call; `MSG_OOB` reads a
  stream socket's urgent byte instead, and never waits.
- `from` - where the sender's `sockaddr_in` goes, or null.
- `from_length` - in, the room at `from`; out, the address's size. Null
  when `from` is.

**RESULT**

The bytes put in `buffer` - 0 at the end of a stream, once the peer
has closed and everything before it is read - or -1 with Errno(): `EBADF`, `ENOTCONN` (a stream socket
that never connected, or a listener), `EINVAL` (`MSG_OOB` with no urgent byte, or one
read already), `EOPNOTSUPP` (`MSG_OOB` on a socket that is no stream
socket), `EWOULDBLOCK`
(nothing waiting and the socket does not wait, or `SO_RCVTIMEO`
passed), `EINTR` (a break signal came), or an error the network
reported for the socket.

**BEHAVIOR**

A datagram is read whole or not at all: what does not fit in `buffer`
is lost. A stream gives as much as there is, up to `length`; reading
opens the window again, and the peer is told at once when it had shut
or opens by a segment or more. With nothing waiting, the call waits - without holding the
stack - until a datagram comes, one of the opener's break signals
(SIGBREAKF_CTRL_C unless SocketBaseTagList changed them) comes, or
`SO_RCVTIMEO` passes. A break signal is taken.

**CONTEXT**

- Waits: yes, unless the socket does not wait.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; it must be the one that opened the base,
  whose signals the wait is on.

**OWNERSHIP**

The datagram is copied into `buffer` and its frame given back.

**NOTES**

FIONREAD tells the size of the next datagram before it is read.

**BUGS**

None known.

**SEE ALSO**

`Recv`, `RecvMsg`, `SendTo`, `WaitSelect`, `IoctlSocket`

**EXAMPLES**

```zig
var buffer: [512]u8 = undefined;
var from: bsd.sockaddr_in = .{};
var from_length: u32 = @sizeOf(bsd.sockaddr_in);
const got = sb.RecvFrom(socket, &buffer, buffer.len, 0, from.any(), &from_length);
```

## RecvMMsg

Up to `count` datagrams, each into its own message as RecvMsg reads one: it waits for the first, as RecvMsg does, then takes only those already there.

**SYNOPSIS**

```zig
fn RecvMMsg(base: *SocketBase, socket: i32, messages: [*]mmsghdr, count: u32, flags: u32) i32
```

**SINCE**

1.20. LVO -224.

**INPUTS**

- `socket` - a descriptor from Socket.
- `messages` - `count` mmsghdrs: each one's `msg_hdr` as RecvMsg's
  `message` - its buffers, room for the sender and for control
  messages.
- `count` - how many there are room for.
- `flags` - 0, or `MSG_DONTWAIT`: not even the first is waited for.

**RESULT**

How many messages were filled - 0 when `count` is 0 - or -1 with
Errno() when the first could not be: as RecvMsg's, and `EINVAL` for
`MSG_PEEK` or `MSG_OOB`. Each filled one has its bytes in `msg_len`
and its `msg_hdr` as RecvMsg leaves it.

**BEHAVIOR**

Past the first it stops at the first message nothing is waiting for,
and at an error, which the next call tells. A stream socket fills each
message with what has come, as RecvMsg does, and stops when nothing
more has; its end is a message of 0 bytes, the first of a call.

**CONTEXT**

- Waits: for the first datagram, unless the socket does not wait.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; it must be the one that opened the base,
  whose signals the wait is on.

**OWNERSHIP**

Each datagram is copied into its message's buffers and its frame given
back; `messages` and what they point to stay the caller's.

**NOTES**

Linux's recvmmsg, without its timeout: SO_RCVTIMEO bounds the wait
for the first, as it does RecvMsg's.

**SEE ALSO**

`RecvMsg`, `WaitSelect`

**EXAMPLES**

```zig
var data: [8][2048]u8 = undefined;
var vectors: [8]bsd.iovec = undefined;
var messages: [8]bsd.mmsghdr = undefined;
for (&data, &vectors, &messages) |*each, *vector, *message| {
    vector.* = .{ .iov_base = each, .iov_len = each.len };
    message.* = .{ .msg_hdr = .{ .msg_iov = @ptrCast(vector), .msg_iovlen = 1 } };
}
const got = sb.RecvMMsg(socket, &messages, messages.len, 0);
for (messages[0..@intCast(@max(got, 0))]) |message| {
    _ = message.msg_len; // the bytes in its buffer
}
```

## RecvMsg

The next datagram waiting on the socket, spread over `message`'s buffers in turn, the address it came from, and control messages about it; for a stream socket, what has come on its connection.

**SYNOPSIS**

```zig
fn RecvMsg(base: *SocketBase, socket: i32, message: *msghdr, flags: u32) i32
```

**SINCE**

1.3. LVO -212.

**INPUTS**

- `socket` - a descriptor from Socket.
- `message` - `msg_iov` and `msg_iovlen`, the buffers; `msg_name` and
  `msg_namelen`, where the sender's address goes and its room (null
  and 0 for none); `msg_control` and `msg_controllen`, room for control
  messages (null and 0 for none).
- `flags` - as RecvFrom's: `MSG_PEEK`, `MSG_DONTWAIT`, `MSG_OOB`.

**RESULT**

The bytes put in the buffers - 0 at the end of a stream - or -1 with
Errno(), as RecvFrom; `EINVAL` as well for buffers whose sizes add up
past 2 GiB. `msg_namelen` is the address's size, `msg_controllen` the
bytes of control messages written, and `msg_flags` holds `MSG_TRUNC`
when a datagram was longer than the buffers and `MSG_CTRUNC` when a
control message did not fit.

**BEHAVIOR**

A datagram fills the first buffer, then the next, and what is left
when they are full is lost. With `IPV6_RECVHOPLIMIT` set on the
socket, an IPv6 datagram - UDP, or ICMPv6 on a raw socket - comes with
a control message of level `IPPROTO_IPV6` and type `IPV6_HOPLIMIT`:
the hop limit it arrived with, an i32. Waiting is as RecvFrom's.

**CONTEXT**

- Waits: yes, unless the socket does not wait.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; it must be the one that opened the base,
  whose signals the wait is on.

**OWNERSHIP**

The datagram is copied into the buffers and its frame given back;
`message` and what it points to stay the caller's.

**NOTES**

`sdk.bsdsocket.cmsgFirst`, `cmsgNext` and `cmsgData` walk the control
messages; `cmsgSpace` says how much room one takes.

**BUGS**

A stream socket read with `MSG_PEEK` fills only the first buffer.

**SEE ALSO**

`RecvFrom`, `RecvMMsg`, `SetSockOpt`, `WaitSelect`

**EXAMPLES**

```zig
var data: [512]u8 = undefined;
var vector = [_]bsd.iovec{.{ .iov_base = &data, .iov_len = data.len }};
var control: [64]u8 align(4) = undefined;
var message: bsd.msghdr = .{ .msg_iov = &vector, .msg_iovlen = 1, .msg_control = &control, .msg_controllen = control.len };
const got = sb.RecvMsg(socket, &message, 0);
var next = bsd.cmsgFirst(&message);
while (next) |cmsg| : (next = bsd.cmsgNext(&message, cmsg)) {
    if (cmsg.cmsg_level == bsd.IPPROTO_IPV6 and cmsg.cmsg_type == bsd.IPV6_HOPLIMIT) {
        const hops = @as(*align(1) const i32, @ptrCast(bsd.cmsgData(cmsg))).*;
        _ = hops;
    }
}
```

## ReleaseInterfaceList

A list of interface names freed.

**SYNOPSIS**

```zig
fn ReleaseInterfaceList(base: *SocketBase, list: ?*List) void
```

**SINCE**

1.0. LVO -144.

**INPUTS**

- `list` - what ObtainInterfaceList answered, or null.

**RESULT**

Nothing.

**BEHAVIOR**

The list and its nodes are one block, freed at once.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The list is gone; its names with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ObtainInterfaceList`

**EXAMPLES**

```zig
sb.ReleaseInterfaceList(list);
```

## ReleaseSocket

The socket taken out of the opener's table and left with the stack, under an id, for ObtainSocket.

**SYNOPSIS**

```zig
fn ReleaseSocket(base: *SocketBase, socket: i32, id: i32) i32
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `socket` - a descriptor from Socket.
- `id` - the id to hand it over by, or `UNIQUE_ID` for one the stack
  makes up.

**RESULT**

The id, or -1 with Errno(): `EBADF`, `EINVAL` (another socket waits
under that id already).

**BEHAVIOR**

The descriptor is free at once. The socket stays as it was - bound,
connected, with its queue - and keeps taking datagrams, but belongs to
nobody and tells nobody of them until a task takes it with
ObtainSocket. This is how a server hands a connection to a task of its
own, each with its own base.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The socket is the stack's until ObtainSocket; one that is never taken
goes when the library does.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ObtainSocket`

**EXAMPLES**

```zig
const id = sb.ReleaseSocket(socket, bsd.UNIQUE_ID);
// ... hand `id` to the task that will serve it
```

## RemPacketHook

Takes `hook` out of the chain AddPacketHook put it in.

**SYNOPSIS**

```zig
fn RemPacketHook(base: *SocketBase, hook: *Hook) void
```

**SINCE**

1.4. LVO -220.

**INPUTS**

- `hook` - a hook AddPacketHook took; one in no chain is left alone.

**RESULT**

None.

**BEHAVIOR**

The hook is taken out under the stack's lock, which every packet is
handled under: when the call returns, the hook is not running and is
not called again, so its code may go.

**CONTEXT**

- Waits: for the stack's lock.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

`hook` is the caller's again. Any base may take out a hook, not only
the one that added it.

**NOTES**

Closing the base that added a hook takes it out as well.

**BUGS**

None known.

**SEE ALSO**

`AddPacketHook`

**EXAMPLES**

```zig
sb.RemPacketHook(&hook);
```

## RemoveDomainNameServer

A name server taken off the ones the resolver asks.

**SYNOPSIS**

```zig
fn RemoveDomainNameServer(base: *SocketBase, address: u32) i32
```

**SINCE**

1.0. LVO -160.

**INPUTS**

- `address` - the server, in network order.

**RESULT**

0, or -1 with Errno() `ENXIO`: it was not on the list.

**BEHAVIOR**

The servers after it move up.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AddDomainNameServer`

**EXAMPLES**

```zig
_ = sb.RemoveDomainNameServer(sb.Inet_Addr("10.0.2.3"));
```

## RemoveInterface

The interface called `name` taken down: off the routes, its device closed, its slot free.

**SYNOPSIS**

```zig
fn RemoveInterface(base: *SocketBase, name: [*:0]const u8) i32
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `name` - an interface AddInterfaceTagList added.

**RESULT**

0, or -1 with Errno() `ENXIO`: there is no such interface, or it is
`lo0`, which cannot go.

**BEHAVIOR**

The stack task does the work, since only it can wait for the device to
give back its requests: the routes through the interface and its ARP
entries go at once, then every request is taken back from the device,
what waited to be sent is dropped, and the device is closed. When it
was the last interface on a device, the task ends as well.

**CONTEXT**

- Waits: yes, until the task has done it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The interface no longer holds the library in memory.

**NOTES**

Sockets bound to the interface's address stay; what they send from
then on has no route and fails with `ENETUNREACH`.

**BUGS**

None known.

**SEE ALSO**

`AddInterfaceTagList`

**EXAMPLES**

```zig
_ = sb.RemoveInterface("eth0");
```

## Send

A datagram of `length` bytes to the peer the socket is connected to.

**SYNOPSIS**

```zig
fn Send(base: *SocketBase, socket: i32, message: *const anyopaque, length: u32, flags: u32) i32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `socket` - a connected datagram socket.
- `message` - the data.
- `length` - its bytes.
- `flags` - as SendTo takes them.

**RESULT**

`length`, or -1 with Errno(): as SendTo, and `EDESTADDRREQ` when the
socket is not connected.

**BEHAVIOR**

SendTo without an address.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`message` is copied.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`SendTo`, `Connect`, `Recv`

**EXAMPLES**

```zig
_ = sb.Send(socket, "ping", 4, 0);
```

## SendTo

A datagram of `length` bytes sent to `to`, or to the peer the socket is connected to; for a stream socket, `length` bytes written to its connection.

**SYNOPSIS**

```zig
fn SendTo(base: *SocketBase, socket: i32, message: *const anyopaque, length: u32, flags: u32,
    to: ?*const sockaddr, to_length: u32) i32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `socket` - a datagram socket, a raw ICMP socket, or a connected
  stream socket.
- `message` - the data; for a raw socket, the whole ICMP message.
- `length` - its bytes; 0 sends an empty datagram.
- `flags` - 0, or `MSG_DONTWAIT`: a stream socket takes what fits
  now and does not wait for the rest. A datagram is sent or refused at
  once either way. `MSG_OOB` on a stream socket sends the bytes as
  urgent data.
- `to` - a `sockaddr_in`, or null on a connected socket; null on a
  stream socket.
- `to_length` - its size.

**RESULT**

`length` - for a stream socket that does not wait, what fitted in its
ring - or -1 with Errno(): `EPIPE` (the stream was shut for writing or
has ended), `ENOTCONN` (not connected), `EWOULDBLOCK` (no room, and it
does not wait), `EINTR`, `EBADF`, `EDESTADDRREQ` (no address and
not connected), `EISCONN` (an address on a connected socket),
`EAFNOSUPPORT`, `EINVAL`, `EOPNOTSUPP` (a capture socket, or
`MSG_OOB` on one that is no stream socket), `EMSGSIZE`
(more than the interface takes),
`ENETUNREACH` (no route), `EACCES` (a broadcast without
`SO_BROADCAST`), `ENOBUFS` (no frame free), or an error the network
reported for an earlier datagram of this socket.

**BEHAVIOR**

The datagram is copied into a frame, given its UDP and IPv4 headers,
and handed to the interface the route for its address picks, all
before the call returns: a datagram to the machine itself is already
in its receiver's queue by then. A socket that is not bound is bound
to a port of its own first. Nothing is fragmented: a datagram larger
than the interface's MTU less 28 bytes of headers is refused.

A stream socket copies the bytes into its send ring - waiting for room
while the peer's window is shut, unless it does not wait - and sends
them as the window and the peer's MSS allow; they may still be on
their way when this returns.

**CONTEXT**

- Waits: for a stream socket, while its ring is full.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`message` is copied; it is the caller's again when this returns.

**NOTES**

"Sent" means handed to the interface. UDP has no acknowledgement, and
a datagram may still be lost on the way.

**BUGS**

None known.

**SEE ALSO**

`Send`, `RecvFrom`, `Connect`, `SetSockOpt`

**EXAMPLES**

```zig
var to: bsd.sockaddr_in = .{ .sin_port = bsd.htons(7), .sin_addr = .{ .s_addr = sb.Inet_Addr("127.0.0.1") } };
const text = "hello";
_ = sb.SendTo(socket, text, text.len, 0, to.anyConst(), @sizeOf(bsd.sockaddr_in));
```

## SetErrnoPtr

A variable of the program's that gets the error number of every call that fails, besides Errno().

**SYNOPSIS**

```zig
fn SetErrnoPtr(base: *SocketBase, errno_pointer: ?*anyopaque, size: u32) void
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `errno_pointer` - the variable, or null for none.
- `size` - its bytes: 1, 2 or 4.

**RESULT**

Nothing.

**BEHAVIOR**

Another size, or null, stops the writing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The variable must stay while the base is open, or until it is changed.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`Errno`, `SocketBaseTagList`

**EXAMPLES**

```zig
var errno: i32 = 0;
sb.SetErrnoPtr(&errno, @sizeOf(i32));
```

## SetHostName

The machine's name set.

**SYNOPSIS**

```zig
fn SetHostName(base: *SocketBase, name: [*:0]const u8) i32
```

**SINCE**

1.0. LVO -176.

**INPUTS**

- `name` - 1 to 63 letters, digits and hyphens, not beginning or
  ending with a hyphen.

**RESULT**

0, or -1 with Errno() `EINVAL` for a name that is not such a name.

**BEHAVIOR**

It holds for the whole stack, every opener, until set again, and a
DHCP request after it carries it. Set before any interface is added,
it takes the place of `ENVARC:Sys/net/hostname`; C:net/HostName SAVE
writes that file, for the name to hold from the next boot.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The name is copied.

**NOTES**

What a later mDNS answers to, as `<name>.local`.

**BUGS**

None known.

**SEE ALSO**

`GetHostName`

**EXAMPLES**

```zig
_ = sb.SetHostName("workbench");
```

## SetSockOpt

One of the socket's options set.

**SYNOPSIS**

```zig
fn SetSockOpt(base: *SocketBase, socket: i32, level: i32, option: i32, value: *const anyopaque, value_length: u32) i32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `socket` - a descriptor from Socket.
- `level` - `SOL_SOCKET`, `IPPROTO_TCP`, `IPPROTO_IP` or
  `IPPROTO_IPV6`.
- `option` - `SO_REUSEADDR`, `SO_BROADCAST` (an i32, not 0 for on),
  `SO_RCVBUF`, `SO_SNDBUF` (an i32 of bytes), `SO_RCVTIMEO`,
  `SO_SNDTIMEO` (a timeval; zero waits for ever), `SO_EVENTMASK` (an
  i32 of FD_* events to be told of with the event signal),
  `SO_KEEPALIVE` (an i32, a stream socket only), `SO_LINGER` (a
  `linger`), `SO_BINDTODEVICE` (an interface's name, a capture socket
  only); at level `IPPROTO_TCP`, `TCP_NODELAY` (an i32); at level
  `IPPROTO_IP`, on a socket that speaks IPv4,
  `IP_ADD_MEMBERSHIP`/`IP_DROP_MEMBERSHIP` (an `ip_mreq`: a group, on
  the interface of an address or on the route's with `INADDR_ANY`),
  `IP_MULTICAST_IF` (an `in_addr`, an interface's address or
  `INADDR_ANY` for the route's), `IP_MULTICAST_TTL` (a u8 or an i32,
  -1 for 1) and `IP_MULTICAST_LOOP` (a u8 or an i32, 0 to keep this
  machine's own members from getting a copy); at level
  `IPPROTO_IPV6`, on a `PF_INET6` socket, `IPV6_V6ONLY` (an i32, not 0
  for IPv6 only; before Bind), `IPV6_UNICAST_HOPS` (an i32, the hop
  limit its packets go with, -1 for the interface's),
  `IPV6_JOIN_GROUP`/`IPV6_LEAVE_GROUP` (an `ipv6_mreq`: a group, on an
  interface by index or on the route's with 0), `IPV6_MULTICAST_IF` (a
  u32 index, 0 for the route's), `IPV6_MULTICAST_HOPS` (an i32, -1 for
  1) and `IPV6_MULTICAST_LOOP` (an i32, 0 to keep this machine's own
  members from getting a copy), `IPV6_RECVHOPLIMIT` (an i32, not 0 for
  RecvMsg to say each datagram's hop limit).
- `value` - the option's value.
- `value_length` - its size.

**RESULT**

0, or -1 with Errno(): `EBADF`, `ENOPROTOOPT` (another level or an
option there is not, or one that can only be read), `EINVAL` (a value
of the wrong size, a hop limit out of range, IPV6_V6ONLY once bound, a
group that is no group), `ENXIO` (no interface of that index),
`EADDRINUSE` (in the group already), `EADDRNOTAVAIL` (not in the group
to leave, no route to it, or no interface with that address), `ETOOMANYREFS` (the socket is in as many
groups as it can be), `ENOBUFS` (so is the interface).

**BEHAVIOR**

`SO_RCVBUF` is how much datagrams may hold waiting on the socket
before the next is dropped (64 KiB to start with), counted as the
memory of the frames they are in - about 1.6 KiB each, whatever their
size - so small datagrams cannot fill the stack's frames; an empty
queue takes one datagram whatever the limit. It is held to between 1
byte and 256 KiB. On a
stream socket it and `SO_SNDBUF` are the sizes of its rings, from 1 KiB
to 64 KiB - to 1 MiB on the 64-bit boards, whose windows are scaled -
and change only while the ring is empty (`EINVAL` else). A connection
a listener takes starts with the listener's sizes; set on a socket
that listens already, they are only that, its own rings left as they
are, so a server sets them after Listen.
`SO_REUSEADDR` must be set before Bind to count; it shares a port
between sockets that both set it, but a TCP port only with
connections, never with a listener. `SO_SNDTIMEO` is kept
and changes nothing for a datagram socket, which never waits to send.
`SO_EVENTMASK` with `FD_WRITE` tells of it at once, since a datagram
socket can always send. `SO_BINDTODEVICE` holds a capture socket to
one interface, or with an empty name to every one again; a name there
is no interface of is `ENXIO`.

A group joined on an interface is joined on its device and reported to
the link's routers (IGMP for IPv4, MLD for IPv6) by the first socket in
it, and left by the last; CloseSocket leaves every group the socket is
in. IP_MULTICAST_TTL and IPV6_MULTICAST_HOPS are one setting, and so
are the two loops and the two multicast interfaces: an `PF_INET6`
socket that speaks both families sends to groups of either with it.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

`value` is read and not kept.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetSockOpt`, `IoctlSocket`

**EXAMPLES**

```zig
const on: i32 = 1;
_ = sb.SetSockOpt(socket, bsd.SOL_SOCKET, bsd.SO_BROADCAST, &on, @sizeOf(i32));
```

## Shutdown

No more receiving, no more sending, or neither, on a connection that otherwise stays.

**SYNOPSIS**

```zig
fn Shutdown(base: *SocketBase, socket: i32, how: i32) i32
```

**SINCE**

1.0. LVO -128.

**INPUTS**

- `socket` - a connected stream socket.
- `how` - `SHUT_RD`, `SHUT_WR` or `SHUT_RDWR`.

**RESULT**

0, or -1 with Errno(): `EBADF`, `EINVAL` (another `how`), `ENOTCONN`
(not connected), `EOPNOTSUPP` (not a stream socket).

**BEHAVIOR**

`SHUT_WR` sends FIN after what is still to be sent: the peer reads to
the end of the stream, and can still send. `SHUT_RD` drops what waits
to be read, and what comes later is taken and dropped; a receive
answers 0. The socket stays open until CloseSocket.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

How a program says "that is all" and still reads the answer.

**BUGS**

None known.

**SEE ALSO**

`CloseSocket`, `SendTo`, `RecvFrom`

**EXAMPLES**

```zig
_ = sb.Send(connection, request, request_length, 0);
_ = sb.Shutdown(connection, bsd.SHUT_WR);
```

## Socket

A new socket, and the descriptor the other calls know it by.

**SYNOPSIS**

```zig
fn Socket(base: *SocketBase, domain: i32, socket_type: i32, protocol: i32) i32
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `domain` - `PF_INET` (IPv4, `sockaddr_in`), `PF_INET6` (IPv6, and
  IPv4 through mapped addresses, `sockaddr_in6`); or `PF_PACKET` for a
  capture socket.
- `socket_type` - `SOCK_STREAM`: a connection, TCP; `SOCK_DGRAM`:
  datagrams, UDP; `SOCK_RAW`: ICMP or ICMPv6 messages as they are, for
  a program such as Ping, or with `PF_PACKET` the frames an interface
  sends and takes.
- `protocol` - 0, or `IPPROTO_TCP` for a stream socket, `IPPROTO_UDP`
  for a datagram socket; `IPPROTO_ICMP` for a raw `PF_INET` one,
  `IPPROTO_ICMPV6` for a raw `PF_INET6` one; 0 for a capture socket.

**RESULT**

The descriptor, from 0 up, or -1 with Errno(): `EAFNOSUPPORT` for
another domain, `ESOCKTNOSUPPORT` for another type, `EPROTONOSUPPORT`
for another protocol, `EMFILE` when the descriptor table is full,
`ENOMEM`.

**BEHAVIOR**

The socket takes the lowest free descriptor. It is bound to nothing
and connected to nothing; the first datagram it sends binds it to a
port of its own, or Bind chooses one first. It waits in its calls
unless FIONBIO says otherwise.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; it must be the one that opened the base.

**OWNERSHIP**

The socket is the opener's until CloseSocket, or until it closes the
library, which closes every socket still open.

**NOTES**

A raw ICMP socket receives a copy of every ICMP message that comes
in, its IPv4 header first; what it sends is the ICMP message, header
and checksum made by the program, and the stack puts the IPv4 header
in front. A raw ICMPv6 socket receives every ICMPv6 message without
its IPv6 header, and the stack makes the checksum of what it sends
(RFC 3542, 3.1). A `PF_INET6` socket takes IPv4 as well until
IPV6_V6ONLY is set; its IPv4 peers are `::ffff:a.b.c.d`. A stream socket has two rings of 8 KiB, one each way, which
SO_SNDBUF and SO_RCVBUF resize, and its first one starts the stack
task, which runs its timers.

A capture socket receives a copy of every frame that goes out or
comes in on its interface (SO_BINDTODEVICE; every interface until
then), each as a datagram starting with a `CaptureHeader`, then the
frame with its link header; it holds 16 frames at the most, and the
next header counts the ones it had no room for. It sends nothing, and
Bind and Connect refuse it with `EOPNOTSUPP`. RecvFrom's `from` says
nothing of a frame.

**BUGS**

None known.

**SEE ALSO**

`CloseSocket`, `Bind`, `SendTo`, `RecvFrom`

**EXAMPLES**

```zig
const sb: *SocketBase = @ptrCast(sys.OpenLibrary(bsd.SOCKETNAME, 1) orelse return);
defer sys.CloseLibrary(sb.lib());
const socket = sb.Socket(bsd.PF_INET, bsd.SOCK_DGRAM, 0);
if (socket < 0) return sb.Errno();
```

## SocketBaseTagList

The opener's settings, read and changed by a tag list.

**SYNOPSIS**

```zig
fn SocketBaseTagList(base: *SocketBase, tags: ?[*]const TagItem) i32
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `tags` - each tag `SBTM_SETVAL(code)` with the value in ti_Data, or
  `SBTM_GETREF(code)` with a pointer to an u32 in ti_Data that gets the
  value. The codes:
  - `SBTC_BREAKMASK` - the signals that break a wait with `EINTR`;
  - `SBTC_SIGEVENTMASK` - the signal socket events are told with;
  - `SBTC_ERRNO` - the error number;
  - `SBTC_HERRNO` - why the last name lookup failed (HOST_NOT_FOUND,
    TRY_AGAIN, NO_RECOVERY, NO_DATA);
  - `SBTC_DTABLESIZE` - the size of the descriptor table, from 1 to
    `FD_SETSIZE`; set only while no socket is open;
  - `SBTC_LOGSTAT` - not 0 to have every call that fails logged, with
    its errno, on the serial line;
  - `SBTC_ERRNOSTRPTR`, `SBTC_HERRNOSTRPTR` - GETREF only, ti_Data
    pointing to a `usize`: an errno (or h_errno) going in, the address
    of its text coming out - `[*:0]const u8`, the library's, for as long
    as it is open. A number there is no text for gets "Unknown error".

**RESULT**

0 when every tag was taken, else the position of the first that was
not, from 1; the tags before it were taken.

**BEHAVIOR**

The tags are taken in order, through utility.library, so TAG_MORE and
the other system tags work as anywhere.

**CONTEXT**

- Waits: only for the stack's lock.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The tag list is read and not kept.

**NOTES**

`sdk.bsdsocket.errnoText(sb, errno)` asks for an errno's text in one
call.

**BUGS**

None known.

**SEE ALSO**

`Errno`, `WaitSelect`, `GetDTableSize`

**EXAMPLES**

```zig
const tags = [_]TagItem{
    .{ .tag = bsd.SBTM_SETVAL(bsd.SBTC_BREAKMASK), .data = exec.SIGBREAKF_CTRL_C | exec.SIGBREAKF_CTRL_D },
    .{},
};
_ = sb.SocketBaseTagList(&tags);
```

## WaitSelect

Until a socket in the sets is ready, one of the caller's own signals comes, or the timeout passes.

**SYNOPSIS**

```zig
fn WaitSelect(base: *SocketBase, count: i32, read: ?*fd_set, write: ?*fd_set, except: ?*fd_set,
    timeout: ?*TimeVal, signals: ?*u32) i32
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `count` - one more than the highest descriptor in any set.
- `read` - the sockets to wait for until a receive would not wait, or
  null.
- `write` - until a send would not wait, or null.
- `except` - until something exceptional comes, or null.
- `timeout` - how long to wait at most; zero only looks; null waits
  for ever.
- `signals` - in, the caller's own signals that end the wait too; out,
  the ones of them that came. Null for none.

**RESULT**

How many sockets are ready - the sets then hold only those - or 0
when the timeout passed or one of `signals` came - the sets are then
empty - or -1 with Errno(): `EBADF` (a descriptor in a set that is no
socket), `EINVAL` (`count` below 0 or past the table), `EINTR` (a break
signal came, and was taken).

**BEHAVIOR**

A datagram socket is always ready to send, and ready to receive once a
datagram or an error waits on it. A stream socket is ready to receive
with data, the end of the stream, or its connection gone; a listener
with a connection to accept; one that never had a connection is ready
for neither. A stream socket is exceptional while urgent data
is announced and its byte not read (Recv with `MSG_OOB`); nothing is
exceptional for a datagram socket. The wait is on
the opener's readiness signal, the break signals, the timer and
`*signals` together, and the sets are looked at afresh after each: the
program waits on its sockets and on its windows' ports in one call.

**CONTEXT**

- Waits: yes, unless something is ready or the timeout is zero.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do; the one that opened the base.

**OWNERSHIP**

The sets are the caller's; they are overwritten with the answer.

**NOTES**

The signals in `*signals` that came are taken, as Wait takes them.

**BUGS**

None known.

**SEE ALSO**

`RecvFrom`, `IoctlSocket`, exec's `Wait`

**EXAMPLES**

```zig
var read: bsd.fd_set = .{};
read.set(socket);
var signals: u32 = window_port.sigMask();
var patience: bsd.timeval = .{ .secs = 2 };
const ready = sb.WaitSelect(socket + 1, &read, null, null, &patience, &signals);
```
