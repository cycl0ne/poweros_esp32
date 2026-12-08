# Network

How the machine talks to a network: the TCP/IP stack a program uses, the
interfaces it runs on, the devices that carry its frames, and what it takes
to write one. The calls are in the reference:
[bsdsocket](../autodocs/bsdsocket.md), [tls](../autodocs/tls.md),
[http](../autodocs/http.md), [filter](../autodocs/filter.md) and
[wpa](../autodocs/wpa.md); the
device requests are described in `sdk/devices/network.zig`,
`sdk/devices/wireless.zig`, `sdk/devices/slip.zig`,
`sdk/devices/telnet.zig` and `sdk/devices/ssh.zig`.

- [The layers](#the-layers)
- [Using sockets](#using-sockets)
- [Groups: multicast](#groups-multicast)
- [Waiting: WaitSelect and signals](#waiting-waitselect-and-signals)
- [Names and addresses](#names-and-addresses)
- [TLS: a secure connection](#tls-a-secure-connection)
- [HTTP: http.library](#http-httplibrary) - a client and its kept
  connections, requests and their answers, bodies sent, redirects,
  unpacking
- [Interfaces](#interfaces)
- [Configuration files](#configuration-files)
- [The network device API](#the-network-device-api)
- [Ethernet: emac.device](#ethernet-emacdevice)
- [Ethernet on PCI: intelnet.device](#ethernet-on-pci-intelnetdevice)
- [Ethernet on PCI: realnet.device](#ethernet-on-pci-realnetdevice)
- [Wireless devices](#wireless-devices)
- [A serial line: slip.device](#a-serial-line-slipdevice)
- [Writing a network driver](#writing-a-network-driver)
- [A connection as a device: telnet.device](#a-connection-as-a-device-telnetdevice)
- [SSH: ssh.device](#ssh-sshdevice) - the server, its files over sftp
  and scp, the client (`C:net/SSH`), copying (`C:net/SCP`), the device
- [A share as a volume: smb-handler](#a-share-as-a-volume-smb-handler) -
  `C:net/MountShare`, share files, the logon, signing and encryption,
  writing, record locks and notification, staying connected, names
- [Git: C:net/Git](#git-cnetgit) - the verbs, remotes over HTTP and
  SSH, credentials and keys, the configuration, the work tree on a dos
  volume, what a push refuses and what it sends
- [A packet filter](#a-packet-filter) - its rules, `C:net/Filter`, and
  the packet hooks it is built on
- [Commands](#commands)

## The layers

```
 program           Socket, Connect, Send, Recv, WaitSelect, GetAddrInfo ...
    |
 bsdsocket.library the stack: TCP, UDP, IPv4, IPv6, ICMP, ARP, neighbour
    |              discovery, IGMP, MLD, DHCP, DHCPv6, routes, names - interfaces
    |              eth0, wlan0, lo0
    |  IOSana2Req (CMD_READ, CMD_WRITE, S2_ONEVENT ...)
 network device    DEVS:networks/emac.device, DEVS:networks/intelnet.device,
    |              DEVS:networks/realnet.device, DEVS:networks/openeth.device,
    |              DEVS:networks/esp32s3wifi.device, DEVS:networks/slip.device
    |
 hardware          a MAC's rings and interrupts, a radio's libraries
```

`LIBS:bsdsocket.library` is the stack. Every network device answers the
same requests (the network device API), so the stack does not know
Ethernet cable from radio, and any other program - a packet tracer, a
test - can open a device beside it.

## Using sockets

The library is opened like any other, and **the base it answers is the
opener's own**: its descriptor table, its error number and its signals.
Two tasks that both use sockets each open the library.

```zig
const bsd = sdk.bsdsocket;
const lib = sys.OpenLibrary(bsd.SOCKETNAME, 1) orelse return;
defer sys.CloseLibrary(lib);
const sb: *sdk.interface.bsdsocket.SocketBase = @ptrCast(lib);

const fd = sb.Socket(bsd.AF_INET, bsd.SOCK_STREAM, 0);
if (fd < 0) return; // sb.Errno() says why
defer _ = sb.CloseSocket(fd);

var to = bsd.sockaddr_in{
    .sin_family = bsd.AF_INET,
    .sin_port = bsd.htons(80),
    .sin_addr = .{ .s_addr = bsd.htonl(0x0A00_0202) }, // 10.0.2.2
};
if (sb.Connect(fd, @ptrCast(&to), @sizeOf(bsd.sockaddr_in)) < 0) return;
_ = sb.Send(fd, "GET / HTTP/1.0\r\n\r\n", 18, 0);
var reply: [512]u8 = undefined;
const got = sb.Recv(fd, &reply, reply.len, 0);
```

- **Families and types:** `AF_INET` and `AF_INET6` with `SOCK_STREAM`
  (TCP), `SOCK_DGRAM` (UDP) or `SOCK_RAW` (ICMP, ICMPv6); `AF_PACKET`
  for whole frames of one interface, which is how `C:net/PacketCapture`
  records what goes by.
- **The calls** are the BSD ones: `Socket`, `Bind`, `Listen`, `Accept`,
  `Connect`, `Send`/`SendTo`, `Recv`/`RecvFrom` (`MSG_PEEK`,
  `MSG_DONTWAIT`, `MSG_OOB`), `RecvMsg` (several buffers, and control
  messages: `IPV6_RECVHOPLIMIT` gives each IPv6 datagram's hop limit,
  walked with `cmsgFirst`/`cmsgNext`/`cmsgData`), `RecvMMsg` (the
  datagrams waiting, several in one call: each read of one waits for the
  stack's lock, which on a busy gigabit link costs more than the read -
  PacketCapture keeps up only this way), `Shutdown`, `CloseSocket`, `GetSockName`,
  `GetPeerName`, `SetSockOpt`/`GetSockOpt`, `IoctlSocket` (`FIONBIO`,
  `SIOCATMARK`).
- **Errors:** a call that fails answers -1; `Errno()` gives the reason, and
  `SetErrnoPtr` has the library keep it in a variable of the program's as
  well. `sdk.bsdsocket.errnoText(sb, errno)` gives it in words, as the
  library has them (`SBTC_ERRNOSTRPTR`, and `SBTC_HERRNOSTRPTR` for a name
  lookup's h_errno): the network commands print
  `Connect failed: Network is unreachable - no route to it (errno 51)`.
- **Byte order:** addresses and ports inside a `sockaddr_in` are in
  network order; `htons`, `htonl`, `ntohs`, `ntohl` turn the chip's order
  into it and back. `Inet_PtoN` and `Inet_NtoP` turn text into addresses
  and back, IPv4 and IPv6.
- **Options:** `SO_REUSEADDR`, `SO_KEEPALIVE`, `SO_BROADCAST`,
  `SO_LINGER`, `SO_SNDBUF`, `SO_RCVBUF`, `SO_SNDTIMEO`, `SO_RCVTIMEO`,
  `SO_ERROR`, `SO_TYPE`, `SO_BINDTODEVICE`, `TCP_NODELAY`, the `IP_*`
  ones for multicast groups, and the `IPV6_*` ones for hop limits,
  multicast groups and `IPV6_V6ONLY`. `SO_REUSEADDR` shares a port
  between sockets that both set it - a TCP port only with connections,
  which have their listener's: a server listens again where its last
  connections wait out TIME_WAIT, but never beside another listener.
  `SO_SNDBUF` and `SO_RCVBUF` are a TCP connection's ring sizes, which
  change only while the ring is empty, so they are set before the
  connection carries data: before `Connect`, or on the listener after
  `Listen` - every connection it takes has its sizes.

Every call runs on the caller's own task; a call that waits (a `Recv` with
nothing there, an `Accept` with no connection) waits there too.

## Groups: multicast

A datagram socket joins a group to get what is sent to it - mDNS's
`224.0.0.251` and `ff02::fb`, SSDP's `239.255.255.250`:

```zig
var here: bsd.sockaddr_in = .{ .sin_port = bsd.htons(5353) };
_ = sb.Bind(fd, @ptrCast(&here), @sizeOf(bsd.sockaddr_in));
const request: bsd.ip_mreq = .{
    .imr_multiaddr = .{ .s_addr = sb.Inet_Addr("224.0.0.251") },
    .imr_interface = .{ .s_addr = bsd.INADDR_ANY }, // the route's interface
};
_ = sb.SetSockOpt(fd, bsd.IPPROTO_IP, bsd.IP_ADD_MEMBERSHIP, &request, @sizeOf(bsd.ip_mreq));
```

`IPV6_JOIN_GROUP` with an `ipv6_mreq` does the same for an IPv6 group, on
an interface named by its index (`If_NameToIndex`). The first socket in a
group joins it on the interface's device and tells the link's routers -
and the switches that listen - with IGMP (IPv4) or MLD (IPv6), and answers
their queries for as long as it stays; the last one out says it left.
`IP_DROP_MEMBERSHIP` and `IPV6_LEAVE_GROUP` leave, and so does
`CloseSocket`. A socket is in up to 4 groups, an interface in up to 8 of
each family that sockets joined.

What comes to a group goes to every socket in it that is bound to its
port, each a copy of its own. Sent to a group, a datagram stays on the
link (a time to live, or hop limit, of 1) unless `IP_MULTICAST_TTL` or
`IPV6_MULTICAST_HOPS` says otherwise; goes out of the interface
`IP_MULTICAST_IF` or `IPV6_MULTICAST_IF` names, or the route's; and
reaches this machine's own members too, unless `IP_MULTICAST_LOOP` or
`IPV6_MULTICAST_LOOP` is 0. A `PF_INET6` socket that speaks IPv4 takes
both families' options, and the two of each pair are one setting.
`C:net/NetStatus COUNTS` shows the IGMP and MLD reports sent.

## Waiting: WaitSelect and signals

A program that serves several sockets, or sockets and a window, waits
with `WaitSelect`: the descriptor sets to watch, a timeout, and a mask of
exec signals to wait for as well. It answers when a socket is ready, a
signal came (and says which in the mask), or the time passed.

```zig
var reads = bsd.fd_set{};
reads.set(fd);
var signals: u32 = window_signal | exec.SIGBREAKF_CTRL_C;
const ready = sb.WaitSelect(fd + 1, &reads, null, null, null, &signals);
if (signals & exec.SIGBREAKF_CTRL_C != 0) return;
if (ready > 0 and reads.isSet(fd)) handle(fd);
```

For a program built around `Wait`, a socket can raise a signal instead:
`SocketBaseTagList` with `SBTC_SIGEVENTMASK` names the signal, `SetSockOpt`
with `SO_EVENTMASK` says which events (`FD_READ`, `FD_WRITE`,
`FD_ACCEPT`, `FD_CONNECT`, `FD_CLOSE`, `FD_OOB`, `FD_ERROR`), and
`GetSocketEvents` says, when the signal comes, which socket had what.

A socket is handed to another task with `ReleaseSocket(fd, id)` and taken
there with `ObtainSocket(id, ...)`; that is how a server gives each
connection to a task, or to a device (below).

## Names and addresses

`GetAddrInfo(name, service, hints, &result)` answers every address of a
name, IPv6 and IPv4, as a list freed with `FreeAddrInfo`; `GetNameInfo`
goes the other way. A name is looked for in order:

1. `ENVARC:Sys/net/hosts`: an address, then its names.
2. The name servers: those DHCP gave, those in an interface file, those a
   router's advertisement or DHCPv6 named, or, with none of those,
   `ENVARC:Sys/net/nameservers`.

`GetHostByName`, `GetHostByAddr`, `Inet_Addr` and `Inet_NtoA` remain for
IPv4-only code. `GetHostName` and `SetHostName` hold the machine's name:
the one in `ENVARC:Sys/net/hostname`, read the first time an interface is
added or the name is asked for, unless `SetHostName` came first. Every
DHCP request carries it (option 12), so a router can show the machine by
name. `C:net/HostName` shows it, sets it, and with `SAVE` writes the
file.

## TLS: a secure connection

`LIBS:tls.library` puts TLS - 1.3, and 1.2 for a server that speaks nothing
newer - over a stream socket a program has connected - the program's own
socket, in its own bsdsocket base, which it keeps: it waits on it, and it
closes it after the session.

```zig
const tls = sdk.tls;
const TLSBase = sdk.interface.tls.TLSBase;

const tls_lib = sys.OpenLibrary(tls.TLSNAME, 1) orelse return;
defer sys.CloseLibrary(tls_lib);
const tb: *TLSBase = @ptrCast(tls_lib);

// socket: connected to example.com, port 443.
var err: i32 = 0;
var verdict: u32 = 0;
const session = tb.OpenSession(sb, socket, &[_]utility.TagItem{
    .{ .tag = tls.TLS_Host, .data = @intFromPtr("example.com") },
    .{ .tag = tls.TLS_Protocol, .data = @intFromPtr("http/1.1") },
    .{ .tag = tls.TLS_GetVerdict, .data = @intFromPtr(&verdict) },
    .{},
}, &err) orelse return; // err: TLSERR_*, verdict: TLSV_* when it was the certificate
defer tb.CloseSession(session);

_ = tb.WriteSession(session, request.ptr, @intCast(request.len));
var buffer: [4096]u8 = undefined;
while (true) {
    const got = tb.ReadSession(session, &buffer, buffer.len);
    if (got <= 0) break; // 0: the server closed; below 0: a TLSERR_*
    // ... use buffer[0..got]
}
```

`OpenSession` does the whole handshake before it returns, and one
ClientHello offers both versions:

- **TLS 1.3**: an X25519 key share (P-256 or P-384 when the server asks
  for one), AES-128-GCM or AES-256-GCM, the server's signature by ECDSA,
  RSA-PSS or Ed25519.
- **TLS 1.2**, with a server that answers nothing newer: ECDHE on the
  same curves with AES-GCM, the server signing its key exchange with
  ECDSA or RSA (PKCS #1 or PSS); the extended master secret when the
  server agrees, and no renegotiation. A server that could have spoken
  1.3 and still answers 1.2 is refused - its random gives it away, and
  the newer version was taken off the connection on the way.

TLS 1.1 and older, CBC, RC4 and RSA key exchange are never offered. All
of it runs on crypto.library: the hashes and AES on the chip's engines,
AES, GCM's hash, SHA-1 and SHA-256 on an x86-64 core's own instructions
(AES-NI, PCLMULQDQ and the SHA extensions), which keep up with a
1 Gbit/s link; the curves and RSA in 64-bit limbs on a 64-bit chip.
`GetSessionAttr(TLS_Version)` and `TLS_Suite` say what a session came to.

**The server's certificates** are checked as the session opens: a chain
from the server's certificate to a trusted root, each signature, each
certificate's dates, and the host - `TLS_Host` against the names (or
addresses) the certificate lists. The trusted roots are
`SYS:Certificates/Roots`, the build's trust store made from Mozilla's
roots (`scripts/fetch-certs.sh`), and any PEM file in
`ENVARC:Sys/net/certificates/` - the place for a home server's own CA.
Both are read by the first session and kept. `TLS_GetVerdict` says what
was wrong when the check fails; `TLS_Verify` false skips it, for a test
server of one's own and nothing else. Certificates are not checked for
revocation.

**The clock** must be right for any date to be checked, so a session
refuses to open (`TLSERR_CLOCK`) while the clock is still where a cold
boot leaves it: `C:net/TimeSync`, which the boot runs, sets it, and
saves it (`C:SetClock SAVE`) to the clock battclock.resource keeps -
a board's clock chip, the JH7110's RTC or the ESP32s' RTC timer, the
last two over a reset - so the boot after starts with the date; and to
`ENVARC:Sys/clock`, where the boot starts the clock (`SetClock LOAD`)
when that clock lost it: behind, then, but never in 1978. The clock
keeps local time; the session works the UTC out by the zone the clock
keeps (utility.library's `DateToUtc`).

**Waiting.** A record is decrypted whole, and what a read does not take
waits in the session, where `WaitSelect` does not see it: ask
`SessionPending` before waiting on the socket.

A session takes some 75 KiB, from the memory a program's own data goes
to. It belongs to the task that opened it.

**Trying it**: `C:net/HTTPGet https://example.com/` (TLS 1.3),
`https://tls-v1-2.badssl.com:1012/` (TLS 1.2), and badssl.com's broken
ones - `expired.`, `wrong.host.`, `self-signed.`, `untrusted-root.`,
`incomplete-chain.badssl.com` - each refused for its own reason.

## HTTP: http.library

`LIBS:http.library` makes HTTP/1.1 requests, over a plain connection or
over TLS. A program makes a **client** with its own bsdsocket base, and
its requests through it; a request to the same scheme, host and port as
one before it goes over the connection that one left open, so many
requests to one server cost one connection and one TLS handshake.

```zig
const http = sdk.http;
const HttpBase = sdk.interface.http.HttpBase;

const http_lib = sys.OpenLibrary(http.HTTPNAME, 1) orelse return;
defer sys.CloseLibrary(http_lib);
const hb: *HttpBase = @ptrCast(http_lib);

const client = hb.CreateClient(sb, &[_]utility.TagItem{
    .{ .tag = http.HTTP_Timeout, .data = 30 },
    .{},
}) orelse return;
defer hb.DeleteClient(client);

var err: i32 = 0;
const request = hb.OpenRequest(client, "GET", "https://example.com/", &[_]utility.TagItem{
    .{ .tag = http.HTTP_Header, .data = @intFromPtr("Accept: text/html") },
    .{ .tag = http.HTTP_Unzip, .data = 1 },
    .{},
}, &err) orelse return; // err: HTTPERR_*
defer hb.CloseRequest(request);

if (hb.GetRequestAttr(request, http.HTTP_Status) != 200) return;
var buffer: [4096]u8 = undefined;
while (true) {
    const got = hb.ReadRequest(request, &buffer, buffer.len);
    if (got <= 0) break; // 0: the body's end; below 0: an HTTPERR_*
    // ... use buffer[0..got]
}
```

**A request** is sent by `OpenRequest`, which returns once the head of
its answer has been read - whatever its status: a 404 is an answer, and
`HTTP_Status` says so. `GetRequestAttr` answers the status, the status
line, the body's length and the URL that answered; `GetHeader` any
header by its name. The body is `ReadRequest`'s, a piece at a time,
decoded from its chunks; with `HTTP_Unzip` the server may pack it with
gzip or deflate, and it is unpacked on the way by compression.library.
The body ends where its length says, at its last chunk, or where the
server closes; the answer to `HEAD`, a 204 and a 304 have none. A
Shoutcast server answers a stream's request with `ICY 200 OK`, which is
read as an HTTP/1.0 answer: its `icy-` headers are `GetHeader`'s, and
its body is the stream, to the connection's end. Asked with the header
`Icy-MetaData: 1`, the server puts a block of text in every
`icy-metaint` bytes; `sdk.http.icy.Strip` takes the blocks out of the
pieces as `ReadRequest` hands them over and keeps the last whole one, and
`streamTitle` finds the song's title in it.

**A body to send** that is in memory goes with the head: `HTTP_Body` and
`HTTP_BodyLength`. One not at hand in one piece - a file - is the
program's to write: `HTTP_BodyLength` alone for a length it knows,
`HTTP_Chunked` for one it does not. `WriteRequest` sends it a piece at a
time; a `WriteRequest` of 0 bytes ends it, reads the head of the answer
and answers its status.

```zig
const request = hb.OpenRequest(client, "PUT", url, &[_]utility.TagItem{
    .{ .tag = http.HTTP_BodyLength, .data = size },
    .{},
}, &err) orelse return;
defer hb.CloseRequest(request);
while (nextPiece(&piece)) {
    if (hb.WriteRequest(request, piece.ptr, @intCast(piece.len)) < 0) return;
}
const status = hb.WriteRequest(request, null, 0);
```

**Redirects** - 301, 302, 303, 307 and 308 with a Location - are
followed, five at the most unless `HTTP_Redirects` says otherwise; 0
makes the redirect the answer. 303 asks again with GET, and 301 and 302
do so for a POST, without the body; 307 and 308 send the method and the
body again. A redirect to another scheme, host or port goes without
`HTTP_User`'s authorization and without the program's own Authorization
and Cookie headers. A body the program writes is sent only once, so a
redirect to it is the answer.

**Authorization**: `HTTP_User` and `HTTP_Password` go as Basic, and a
token - a forge's access token - goes as the password. Any other kind is
a header of the program's: `HTTP_Header` with `Authorization: Bearer
...`.

**Connections.** A client keeps up to four idle connections, and closes
the one idle longest to make room for a fifth. `CloseRequest` gives a
request's connection back when its answer was read to the end and the
server keeps the connection; any other is closed. A server may close an
idle connection at any time, and a request finds out only by trying it:
a request on a kept connection that fails before any of its answer has
come is sent again on a new one. A body the program writes goes over a
new connection from the start, since it cannot be sent twice.

`https://` goes over tls.library as above, the server's certificate
checked unless the client was made with `HTTP_Verify` false; a request
that fails with `HTTPERR_TLS` says why through `HTTP_GetTLSError`,
`HTTP_GetVerdict` and `HTTP_GetAlert`. A wait ends after `HTTP_Timeout`
seconds of quiet, or with Ctrl-C: `HTTPERR_IO`, and bsdsocket's `Errno`
says which (`EWOULDBLOCK`, `EINTR`). A server that takes the request and
closes before it answers gives `HTTPERR_CLOSED`.

**A failure in words.** `Fault` puts what an `HTTPERR_*` means into a
buffer, in the user's language (`sys/http.catalog`), with a header before
it as dos.library's `Fault` has one. The client keeps its last failure -
of `OpenRequest`, `ReadRequest` or `WriteRequest` - and for that code the
words say what it kept: why the certificate was not trusted, the host
that has no address, bsdsocket's words for the `Errno`, that Ctrl-C
stopped the wait or that `HTTP_Timeout` ran out, the library that is not
there.

```zig
const request = hb.OpenRequest(client, "GET", url, null, &err) orelse {
    var why: [256]u8 = undefined;
    _ = hb.Fault(client, err, "Fetch", &why, why.len);
    _ = dos.stdio.Printf(dl, "%s\n", .{@as([*:0]const u8, @ptrCast(&why))});
    // Fetch: the server's certificate is not trusted: it has expired
    return;
};
```

A client and its requests belong to the task whose socket base they use.
A request takes some 14 KiB, and 8 KiB more while it unpacks; the head
of an answer is read into 8 KiB of it, or into a buffer made larger for
one that does not fit - 32, 128, at most 256 KiB, as browsers take (since
1.6). `C:net/HTTPGet` is written on it.

## JSON: json.library

`LIBS:json.library` reads JSON text (RFC 8259) into a tree of values,
finds its way about in it, builds and changes a tree, and writes one out
again. It is what a program reads a web service's answer with, and what
it keeps its own settings in.

**A document** holds one tree - its outermost value, `root` - and all
its values, from one memory pool given back by `DisposeJSONDocument`.
`ParseJSON` reads text in memory, `ReadJSONFile` a file. Every call that
looks something up takes null and answers null or false for it, so
lookups go one into the next without a check between them:

```zig
const json = sdk.json;
const JSONBase = sdk.interface.json.JSONBase;

const json_lib = sys.OpenLibrary(json.JSONNAME, 1) orelse return;
defer sys.CloseLibrary(json_lib);
const jb: *JSONBase = @ptrCast(json_lib);

var report = json.Error{};
const document = jb.ParseJSON(answer.ptr, answer.len, 0, &report) orelse {
    // report.code is JSONERR_*, at report.line and report.column
    return;
};
defer jb.DisposeJSONDocument(document);

var celsius: f64 = 0;
_ = jb.GetJSONNumber(jb.FindJSONMember(jb.FindJSONMember(document.root, "current"), "temperature_2m"), &celsius);
// or by a JSON Pointer (RFC 6901): "/daily/temperature_2m_max/0"
const days = jb.FindJSONPointer(document.root, "/daily/time");
var at: u32 = 0;
while (jb.GetJSONString(jb.GetJSONItem(days, at), null)) |date| : (at += 1) {
    // "2026-11-20", ...
}
```

A value is one of six kinds (`JSON_NULL`, `JSON_BOOLEAN`, `JSON_NUMBER`,
`JSON_STRING`, `JSON_ARRAY`, `JSON_OBJECT`), and its fields can be read
straight from `json.Value` as well: an array's and an object's values
are a list from `first` to `last`, in the text's order. A string is
UTF-8 with its escapes undone, its length beside it and a NUL after it.
A number is read to the double nearest its text, and a whole one that
fits 64 bits is kept exactly too (`GetJSONInteger`). `FindJSONMember`
finds the last member of a name, as JSON readers do; `JSONF_COMMENTS`
lets `//` and `/* */` comments through.

**Building** starts from `CreateJSONDocument`: values are made in it
(`CreateJSONValue` for an array or an object, `CreateJSONNumber`,
`CreateJSONString` and the others), put into an object by name with
`SetJSONMember` - which replaces a member of that name - or into an
array at an index with `InsertJSONItem`, taken out again with
`RemoveJSONValue`, and copied from another document with
`CopyJSONValue`. `FormatJSON` writes a value into memory - asked with no
buffer it says how long the text is - and `WriteJSONFile` into a file;
`JSONF_PRETTY` indents it by two spaces a level, `JSONF_ASCII` writes
everything past ASCII as `\u` escapes. A number is written in the
fewest digits that read back as the same double.

```zig
const document = jb.CreateJSONDocument() orelse return;
defer jb.DisposeJSONDocument(document);
const root = jb.CreateJSONValue(document, json.JSON_OBJECT) orelse return;
_ = jb.SetJSONRoot(document, root);
_ = jb.SetJSONMember(root, "units", jb.CreateJSONString(document, "celsius", json.JSON_TERMINATED) orelse return);
_ = jb.WriteJSONFile(root, "ENVARC:Weather.json", json.JSONF_PRETTY);
```

Nothing in it recurses: a tree nested thousands deep is read, copied
and written in the memory of its values alone. `SYS:Programs/Weather`
is written on it and http.library.

## Interfaces

An interface is a network device's unit under a name - `eth0`, `wlan0` -
with its addresses; `lo0` is the loopback, always there. A program rarely
makes one itself: `C:net/AddNetInterface` does it from a file. The calls
behind it are:

| Call | Does |
|---|---|
| `AddInterfaceTagList(name, tags)` | opens the device and brings the interface up: `IFA_Device`, `IFA_Unit`, `IFA_Configure` (`IFCONFIGURE_DHCP` or fixed with `IFA_Address`, `IFA_NetMask`, `IFA_Gateway`), `IFA_NameServer`, `IFA_Domain`, `IFA_MTU`, `IFA_Reads`/`IFA_Writes`, `IFA_TCPSendSpace`/`IFA_TCPRecvSpace`, and for IPv6 `IFA_IPv6`, `IFA_InterfaceID`, `IFA_PrivacyAddresses`, `IFA_Address6`, `IFA_Prefix6`, `IFA_Gateway6`, `IFA_NameServer6` |
| `ConfigureInterfaceTagList` | changes what it runs with - its IPv6 address too (`IFA_Address6`) - `IFA_PrivacyAddresses` on or off, or `IFA_State` online and offline |
| `QueryInterfaceTagList` | reads it back: `IFQ_Address`, `IFQ_NetMask`, `IFQ_Gateway`, `IFQ_MTU`, `IFQ_State`, `IFQ_HardwareAddress`, `IFQ_Speed`, the packet and byte counts, the device and unit, and a time server DHCP named |
| `ObtainInterfaceList` / `ReleaseInterfaceList` | the names of all of them |
| `RemoveInterface` | takes one down and closes its device |
| `AddRouteTagList` / `DeleteRouteTagList` | routes: `RTA_Destination`, `RTA_NetMask`, `RTA_Gateway`, `RTA_DefaultGateway`; IPv6 ones with `RTA_Destination6`, `RTA_PrefixLength6`, `RTA_Gateway6`, `RTA_DefaultGateway6`, `RTA_Interface` |
| `AddDomainNameServer` / `RemoveDomainNameServer` | name servers, stack-wide |
| `GetNetworkStatistics` | what the stack holds, by kind: `NETSTATUS_COUNTS` (its packet counts), `ROUTES`, `SOCKETS`, `ARP`, `ADDRESSES6`, `ROUTES6`, `NEIGHBORS`, `NAMESERVERS` |

With DHCP, `AddInterfaceTagList` answers at once and the address comes
when the server answers; `IFQ_State` and `IFQ_Address` show when it has.
`IFQ_State`'s `IFSTATE_UP` follows the link: an interface whose device
is off its link - no cable, no USB adapter plugged in - is down, and
DHCP starts when the link comes. A link that comes back has its
device's address asked again: a USB adapter brings its own, which the
interface takes from then on, and IPv6 makes its link-local address
again from it. `IFSTATE_POINTTOPOINT` marks a line between two ends,
which has no hardware address at all.
IPv6 takes a link-local address at once, and addresses from routers'
prefixes as they are advertised. A router whose advertisement sets the M
flag hands out addresses by DHCPv6: the stack asks for them, renews and
gives them back, each one alone (`/128`, NetStatus marks it `dhcp`); one
that sets only the O flag has its name servers and search domain there,
which the stack asks for and asks again after the server's refresh time.
How many reads and writes the stack keeps with the device grows with the
link's speed unless the file says. A burst longer than the reads waiting
for its type is lost in the device, which the stack's Dropped count never
sees: `C:net/NetStatus` shows, under each interface, what the device
dropped - frames it had no room for, damaged ones, packets that came with
no read of their type waiting (the stack tracks IPv4, ARP and IPv6 on the
unit with S2_TRACKTYPE), and packets of types nobody reads.
Each interface counts the bytes it hands to its link and takes from it
(`IFQ_BytesSent`, `IFQ_BytesReceived`), the IP and ARP packets without
the link's header, alike whatever the device is; `SYS:System/NetLoad`
shows them as rates, an interface at a time, with a chart of the last
minutes.

## Configuration files

| File | Holds |
|---|---|
| `DEVS:NetInterfaces/<NAME>` | one interface: `AddNetInterface NAME` brings it up as `<name>` in lower case |
| `ENVARC:Sys/net/hostname` | the machine's name, sent to DHCP servers; "poweros" without it; a new name in it is in force at once while the network runs |
| `ENVARC:Sys/net/hosts` | names known without asking: an address, then its names |
| `ENVARC:Sys/net/nameservers` | name servers to ask when the network names none |
| `ENVARC:Sys/net/timeserver` | where `C:net/TimeSync` asks the time, when DHCP names no server |
| `ENVARC:Sys/net/networks/<network>` | a Wi-Fi network's passphrase, its first line |
| `ENVARC:Sys/net/syslog` | a syslog server: `S:Network-Startup` starts `C:Log SYSLOG` to it |
| `ENVARC:Sys/net/shellserver` | `C:net/ShellServer`'s password, its first line (Telnet and SSH); the file is also what `S:Network-Startup` reads to decide whether to start a shell server at all, so a machine without one listens on nothing |
| `ENVARC:Sys/net/authorized_keys` | the ssh-ed25519 keys that may log in over SSH, OpenSSH's lines |
| `ENVARC:Sys/net/ssh_host_key` | the SSH host key, made at the first start; `.pub` beside it |
| `ENVARC:Sys/net/id_ed25519` | the key `C:net/SSH` and `C:net/SCP` log in with, made by `SSH KEYGEN`; `.pub` beside it |
| `ENVARC:Sys/net/known_hosts` | the host keys `C:net/SSH` and `C:net/SCP` have seen, OpenSSH's lines |
| `ENVARC:Sys/net/filter` | the packet filter's rules: `S:Network-Startup` loads them before any interface comes up |
| `ENVARC:Sys/clock` | the date `SetClock SAVE` last kept, in seconds since 1 January 1978: `SetClock LOAD` in the startup sequence starts the clock there when the clock that keeps the date has none, or an earlier one |
| `ENVARC:Sys/timezone` | the local time, as a POSIX TZ rule, copied to `ENV:Sys/timezone` at boot; `SetClock ZONE` in the startup sequence keeps it in battmem.resource, where utility.library's `ZoneOffset`, `DateToUtc` and `UtcToDate` read it for every program and file system. Prefs' Region page writes both and runs `SetClock ZONE`; after changing the file by hand, copy it to ENV: and run that too |
| `S:Network-Startup` | run by the Startup-Sequence in a shell of its own, once the desktop is up: `AddNetInterface ALL QUIET`, then `TimeSync REDATE` - the files the start wrote on SYS: and RAM: before the clock was right move with it - and, when a server answered, `SetClock SAVE`, then `MountShare ALL` for the shares in `DEVS:Shares/`, then `Log SYSLOG` when `Sys/net/syslog` names a server |

An interface file is keywords, one to a line, and `/* */` comments.
`SYS:System/Network` sets the addresses in a window - DHCP or a fixed
address, the name servers and the domain, IPv6 - changing only those
keywords and leaving the rest of the file as written, and starts the
interface again with them when asked (`SYS:System/Docs/Network.md`):

```
Device     = networks/openeth.device
Unit       = 0
Configure  = DHCP
```

| Keyword | Sets |
|---|---|
| `Device`, `Unit` | the network device in `DEVS:` and its unit |
| `Configure` | `DHCP`, or `FIXED` (the default) with `Address`, `NetMask`, `Gateway` |
| `NameServer` | a name server, IPv4 or IPv6; up to four of each, a line each |
| `Domain` | where a name without dots is looked for |
| `MTU` | less than the link takes |
| `ReadRequests`, `WriteRequests` | how many requests the stack keeps with the device |
| `TCPSendSpace`, `TCPRecvSpace` | the ring sizes of every TCP connection |
| `Network` | the Wi-Fi network to join as the interface comes up |
| `Band` | the bands its access point may be on: `2.4`, `5`, `6`, a list of them such as `5,6`, or `ALL` (the default) |
| `IPv6` | `AUTO` (the default), `FIXED` (link-local and `Address6` only) or `OFF` |
| `InterfaceID` | `STABLE` (the default, from `ENVARC:Sys/net/ipv6-secret`) or `EUI64` |
| `Address6`, `Prefix6`, `Gateway6` | a fixed IPv6 address, its prefix length, and an IPv6 router |
| `PrivacyAddresses` | `YES`: temporary addresses (below); `NO`, the default |
| `SerialDevice`, `SerialUnit`, `Baud` | the serial line under `slip.device` (below) |
| `Start` | `BOOT` (the default): `AddNetInterface ALL` brings it up; `DEVICE`: its device does, when its hardware first comes |

**Privacy addresses** (RFC 8981): an address made from a router's prefix
ends the same on that network at every boot, so whatever the machine
connects to can tell it is the same machine. With `PrivacyAddresses = YES`
the interface has, beside each such address, a temporary one in the same
prefix whose last 64 bits are random. Connections going out are made from
it; what comes in is answered from the address it came to. A temporary
address stays preferred for about a day - each for a random part less, so
the machines on a link do not all change at once - and is valid for two;
a few seconds before it stops being preferred a new one is made, and the
old one lasts for the connections it still has. `C:net/NetStatus` marks
them `temporary`.

A keyword not in the table is an error, reported with its line and
column. A board without the file's device skips the interface, with its
`Network` not joined, and the device is looked for once; with
`QUIET`, as `S:Network-Startup` runs it, it says nothing, so one set of
files serves every board (without, it names the interface it could not
add and ends with `WARN`). With DHCP, `AddNetInterface` waits for the
link, then for the address up to `TIMEOUT` seconds, but not for an
interface whose link stays down for fifteen seconds - no cable; a
gigabit link takes seconds to agree on its speed, five or six on the
VisionFive 2. Every interface it is given - every file, with `ALL` - is
added first and they are waited for together, so the wait is the
slowest one's, not theirs added up; and once one of them has an address
the network is reached by (DHCP's, not link-local, or a fixed one's on
a link that is up), one without a link is not waited for at all: an
empty second socket or a radio with no network chosen costs the boot
nothing, and DHCP starts on it when its link comes. An interface joining a Wi-Fi `Network` whose link has not
come by then ends with `WARN`, as one without an address does. With
`IPv6 = AUTO` it then waits for a router's prefix - a preferred address
that is not link-local - until twelve seconds after the link came, the
span of the stack's three router solicitations, so that what runs next
can reach a server that has only an IPv6 address on the network; on a
network without a router that costs what is left of the twelve. A file that says `Start = DEVICE` is left out of `ALL`: its
device brings it up by name when its hardware first comes, as
usb/ecm.device does `USB0` when an Ethernet adapter is plugged in.

## The network device API

A network device is in `DEVS:networks/`. Every request is an
`IOSana2Req` (`sdk/devices/network.zig`): the request, a wire error, a
packet type, source and destination addresses, a length, the opener's
buffer handle, and where statistics go.

**Opening:** `OpenDevice("networks/openeth.device", unit, req, flags)`
with `SANA2OPF_MINE` for the unit alone and `SANA2OPF_PROM` for every
frame on the link. `ios2_BufferManagement` holds a tag list with
`S2_CopyToBuff` and `S2_CopyFromBuff` (both required) and
`S2_PacketFilter` (optional). **Buffers stay the opener's:** the device
copies a received packet straight from its receive ring into the opener's
buffer with the first, and a packet to send out of it with the second, so
`ios2_Data` is the opener's own handle and never has to be a plain byte
array. The copy calls run only on the device's task, never in an
interrupt.

| Request | Does |
|---|---|
| `CMD_READ` | a packet of `ios2_PacketType` (an EtherType), queued until one comes; `SANA2IOF_RAW` for the whole frame |
| `CMD_WRITE` | `ios2_DataLength` bytes of `ios2_PacketType` to `ios2_DstAddr` |
| `S2_MULTICAST`, `S2_BROADCAST` | a write to a group, or to every station |
| `CMD_FLUSH` | aborts every queued request of this opener |
| `S2_DEVICEQUERY` | the address size, MTU, speed and link type |
| `S2_GETSTATIONADDRESS` | the address the unit runs with, and the hardware's own |
| `S2_CONFIGINTERFACE` | runs the unit with an address and takes it online; once |
| `S2_ADDMULTICASTADDRESS` / `S2_DELMULTICASTADDRESS` | joins and leaves a group; counted |
| `S2_ONLINE` / `S2_OFFLINE` | puts a configured unit on and off its link |
| `S2_ONEVENT` | answered when one of the `S2EVENT_*` in `ios2_WireError` happens - at once if it already holds |
| `S2_READORPHAN` | a read for packets no opener has a read of its type for |
| `S2_TRACKTYPE`, `S2_UNTRACKTYPE`, `S2_GETTYPESTATS`, `S2_GETGLOBALSTATS`, `S2_GETSPECIALSTATS` | counts |

**Where a packet goes:** to one queued read of its type of each opener,
so a tracer beside the stack sees what the stack sees; one no read wants
goes to one `S2_READORPHAN` of each opener that has one, and is otherwise
counted and dropped. A request that has to wait needs a reply port.

`C:net/Net` speaks to a device directly - its address, its link, a frame
sent - with no stack in between.

## Ethernet: emac.device

`DEVS:networks/emac.device` is the chip's own Ethernet MAC with the
board's PHY behind it: a unit with Ethernet framing. On the ESP32-P4 it
is the 10/100 MAC on RMII, its station address the one the factory
burned into the chip. On the JH7110 it is GMAC0, gigabit on RGMII, its
station address the one the board keeps in its EEPROM, which U-Boot puts
in the device tree and the kernel takes from there
(`PART_StationAddress`).

The board's system tag list names the PHY - a `PARTKIND_NET` part with
its address on the management bus (`PART_Address`). On `BUS_RMII` it
gives the PHY's reset line and the RMII pads. On `BUS_RGMII` it gives
which MAC (`PART_BusUnit`), the MAC's interrupt (`PART_Irq`), and what
the board's wiring asks of the PHY: the delays it adds (`PART_RxDelay`,
`PART_TxDelay`), the speeds it sends its clock inverted at
(`PART_TxClockInverted`), and how hard it drives its lines
(`PART_RxClockDrive`, `PART_RxDataDrive`).

A board without such a part gets no device, so its `ETH0` is skipped.
The disks of the chips with a MAC of their own have a
`DEVS:NetInterfaces/ETH0` that names this device. The ESP32-S3's names
QEMU's `openeth.device` instead.

The device asks the PHY about its link every second. The unit is on line
only while the cable has a partner, so the interface's DHCP waits for
the link, and a link that drops takes the unit off line until it is
back; each change is in the system log (`C:Log`) with the speed and
duplex the two ends agreed on.

## Ethernet on PCI: intelnet.device

`DEVS:networks/intelnet.device` is an Intel Ethernet controller on PCI
Express: a unit per controller, with Ethernet framing, its station
address the one the controller loads from its own storage. Unit 0 is the
machine's first Ethernet port, in the order pci.library found them, and
a second port is unit 1.

Two generations are driven. The 82576 and the parts built like it go at
a gigabit; the I225 and I226 go at 2.5. They differ in where the first
interrupt register block sits - and in how its four registers are
spaced inside it - and in the third speed the newer parts report, and in
nothing else the device touches: the descriptor rings, the receive
filter, the extended interrupt registers, the advanced descriptors and
the PHY through MDIC are the same. `src/disk/devs/networks/intelnet/family/`
holds that difference, a file per generation with its PCI IDs.

The controllers are found by their PCI IDs under Intel's vendor, so a
machine needs no board part for them: a card in a slot is driven wherever
the machine has PCI. Each is claimed (`ClaimPCIDevice`), reset, given a
ring of 128 receive and 64 send descriptors with a buffer of its own for
every one, and asked for one interrupt vector; where the machine has no
vectors to give, its interrupt line is used instead, and a controller
that gets neither is left alone - nothing here polls.

The link is the controller's own work. It is told once to bring its side
up and the PHY is told to negotiate, and what the two ends agreed is
read from the status register; the controller raises a cause when that
changes, so a cable going in or out takes the unit on and off line with
nothing polled. Each change is a line on the console with the speed and
duplex.

The controller works out a packet's checksums both ways, so the sums
over every byte fall to it rather than to the opener. It reports
`S2OFFLOADF_RX_CHECKSUMS`, `S2OFFLOADF_RX_CHECKSUMS_IPV6` and
`S2OFFLOADF_TX_CHECKSUMS`.

On the way in, a read of a packet whose checksums were all there and all
right is answered with `SANA2IOF_CHECKSUM`, which lets the opener skip
its own sums: the sockets library does, and checks for itself anything
that arrives without the flag. The controller abstains where there was
nothing to check - a frame that is not an IP packet, and a packet whose
transport part is neither TCP nor UDP - and so does the device.

On the way out, a write marked `SANA2IOF_CHECKSUM` has its transport
checksum finished by the controller, which is told where the headers end
by a context descriptor in front of the frame. What the controller works
out is seeded from the checksum field it finds, so the device puts the
pseudo-header's own sum there first and fills in the IP header's checksum
at the same time - a dozen bytes and twenty against a payload of fifteen
hundred. A write of anything else it cannot finish, such as a fragment,
goes out whole with the checksums it came with.

A machine with no such controller gets no device, so its `ETH0` is
skipped. The x86-64 disk's `DEVS:NetInterfaces/ETH0` names this device.

## Ethernet on PCI: realnet.device

`DEVS:networks/realnet.device` is Realtek's 2.5 gigabit Ethernet
controllers on PCI Express: a unit per controller, with Ethernet framing,
its station address the one the controller loads from its own storage.
Unit 0 is the machine's first port of this kind. It is the Ethernet a
mini PC usually has, where a server board has the Intel card above.

Four parts are driven - the RTL8125 in its three revisions and the
RTL8126 - and they share one PCI device ID between them, so which one a
function is comes from the revision field of its send configuration
register, the one register that says. They differ in two settings and in
the speeds they reach, and `mac.Part` holds the difference; a revision
that is not among them is named in the system log and the function is
left alone.

Most of what these parts have is not reached by address. A small block of
registers is, and behind it sit three more spaces, each an address written
to a register, a busy bit to wait on, and sixteen bits of data: the MAC's
own extended registers, the PHY's, and the function's PCI Express
configuration space reached from inside. The bring-up is mostly writes to
the first two
(`src/disk/devs/networks/realnet/setup.zig`).

**No microcode is loaded.** These controllers have an on-chip processor
whose patch area a driver may fill with a block the maker supplies. This
device clears that area and loads nothing, so the part runs the code it
came up with: what a patch is for is errata and power saving, not the
paths a frame takes.

The rings are 128 receive and 64 send descriptors, 32 bytes each, with a
buffer of its own for every descriptor. Neither ring has a register
saying where it ends - the last descriptor carries a mark, and the
controller starts again at it - so both are walked by the ownership bit
alone, which goes in last with a barrier in front of it. A frame arrives
with its frame check sequence behind it, which the device takes off.

The link is the PHY's work: it is told what to offer - ten, a hundred, a
gigabit and 2.5, with flow control - and to negotiate, and one register
says what came of it. The controller raises a cause when that changes, so
a cable going in or out takes the unit on and off line with nothing
polled.

The controller checks an arriving packet's checksums and says in the
descriptor what it found, so a read of a packet that came through with
every one of them right is answered with `SANA2IOF_CHECKSUM`; it
abstains where there was nothing to check. Nothing is asked of it on the
way out, so the device reports `S2OFFLOADF_RX_CHECKSUMS` and
`S2OFFLOADF_RX_CHECKSUMS_IPV6` alone.

**One interrupt for a pass of the rings.** The part has a moderation
timer per cause and every one of them is written to zero; what keeps the
interrupts down instead is that the controller's causes are turned off
as its interrupt is taken and back on when the device's task has emptied
both rings. A line carrying frames back to back therefore raises one
interrupt for each pass the task makes and not one for each frame, which
costs the part nothing and holds no frame back: a cause is a level, so
one still standing when the causes go back on raises its interrupt
again.

**A controller that stops is started again.** This part can stop
working, and nothing above it would hear of it by itself: what says a
send is done is the controller's own interrupt, so one that has stopped
is silent rather than wrong. Two things are watched for it. The cause by
which it reports that its own working went wrong starts it again at
once. And a write offered to a controller that has held writes for three
seconds with none of them finishing starts it again before that write
goes into a ring it would never leave - the write path is where
something is known to be wanted of the controller, so it is where this
is noticed, and no timer of its own is needed for it. Starting again is
the rings and the receiver: the writes it was holding are answered as
failed, the PHY is not touched, and the unit stays on line with the
openers' reads still theirs, because the link is not what went wrong.

A machine with no such controller gets no device, so its `ETH1` is
skipped. The x86-64 disk's `DEVS:NetInterfaces/ETH1` names this device,
beside `ETH0` for the Intel card.

## USB Ethernet: ecm.device

`DEVS:usb/ecm.device` is a USB Ethernet adapter of the communications
class (CDC-ECM) as a unit with Ethernet framing, its station address the
adapter's. usb.library hands it the adapters as they are plugged in, the
first to unit 0. The first adapter in a unit has the device bring up
its interface, `DEVS:NetInterfaces/USB0` for unit 0 (`Start = DEVICE`),
as `usb0`; it stays from then on, down while no adapter is plugged in.
The unit is on line while an adapter is plugged in and says it has a
link. The adapters
and the bus are described in `sdk/docs/guides/usb.md`. In QEMU's virt
machines it is the network: their display steps plug QEMU's `usb-net`
in, on its user network.

## Wireless devices

A radio's unit takes the network device API with Ethernet framing, and the
wireless requests of `sdk/devices/wireless.zig` beside it. Information
goes both ways as tag lists of `S2INFO_*`; what the device hands back it
builds in an exec memory pool the caller gives in `ios2_Data`, freed all at
once by deleting the pool.

| Request | Does |
|---|---|
| `S2_GETNETWORKS` | scans; answers an array of tag lists, one per network: `S2INFO_SSID`, `S2INFO_BSSID`, `S2INFO_Channel`, `S2INFO_Bands` (the one band its access point is on - a channel's number alone does not tell 5 GHz from 6 GHz), `S2INFO_Signal` (dBm), `S2INFO_Encryption`, `S2INFO_AuthMode` |
| `S2_SETOPTIONS` | `S2INFO_SSID` and `S2INFO_Passphrase` join a network (the device does the key handshake), `S2INFO_BSSID` picks one access point, `S2INFO_Bands` the bands it may be on (`S2BANDF_2GHZ`, `S2BANDF_5GHZ`, `S2BANDF_6GHZ`; every one when not given or 0), `S2INFO_Disassociate` leaves; `S2INFO_Bands` alone changes the bands of the network asked for, and a station on another band joins it again on one of them; bands that hold none of the radio's are refused |
| `S2_GETNETWORKINFO` | the network joined, as a tag list, its band in `S2INFO_Bands` |
| `S2_GETRADIOBANDS` | the bands the radio has: a tag list with `S2INFO_Bands` |
| `S2_GETSIGNALQUALITY` | the signal and noise now |
| `S2_GETCRYPTTYPES` | the ciphers the device can use |

`S2_SETOPTIONS` answers at once; whether the join worked comes as
`S2EVENT_ONLINE` on `S2_ONEVENT` - the unit is online only while it has
a carrier, so a program (and the stack) waits for the event rather than
for the request. `C:net/Wireless` scans, joins and leaves by hand, and
its `BAND` picks the bands; a network in an interface file's `Network`
keyword is joined at every boot, its passphrase read from
`ENVARC:Sys/net/networks/<network>`, on the bands its `Band` names.
`SYS:System/WiFi` does all of that in a window: the networks in range, a
join with the passphrase asked for and kept once it worked, a leave, a
network forgotten, the `Network` the radio joins at start, and the band
it joins on - all, 2.4 GHz or 5 GHz, and 6 GHz or 5 and 6 GHz on a
radio with 6 GHz, for a radio that has more than one
(`SYS:System/Docs/WiFi.md`). It finds a radio whose interface is not up
too - a device that lists `DEVIF_WIRELESS` among what it speaks, which
`ShowConfig SPEAKS=wireless` shows - and brings its interface up as it
joins, writing it a file that asks DHCP when it has none.

`DEVS:networks/esp32s3wifi.device` is the ESP32-S3's radio as such a
unit; its build and inside are described in `docs/esp32s3wifi.md`.
`DEVS:networks/cyw43455.device` is the radio of the Raspberry Pi CM5
and 4 Model B, a CYW43455 on SDIO, as one: it loads the chip's firmware
from `DEVS:networks/firmware/cyw43455/` (`scripts/fetch-cyw43455.sh`
fetches it for a build), takes WPA2-Personal from wpa.library as below,
picks a network's access point as `mt7922.device` does (below), and its
interface is `DEVS:NetInterfaces/WLAN0`. `DEVS:networks/mt7922.device`
is a MediaTek MT7922 card on PCI Express, the M.2 card of many x86-64
PCs: it loads the card's firmware from `DEVS:networks/firmware/mt7922/`
(`scripts/fetch-mt7922.sh` fetches it for a build), gives the unit the
station address the firmware reads from the card, and scans: the 2.4 GHz
channels 1 to 13 and the 5 GHz ones, sending probe requests only on 2.4
GHz 1 to 11 and listening on the rest. It keeps the rules of a country:
"00", the world's, from its start, then the one the locale settings
name (Prefs' Region page, as locale.library's default locale has
it) - or, where they name none, the one the strongest access
point heard names in its Country element - taken after each scan pass
while no network is joined and sent to the card from the country tables
in its firmware file, with the power limits of every band. A country whose
rules open 6 GHz opens its channels there to be listened on: after 2.4
and 5 GHz a scan listens on the preferred scanning channels (5, 21, 37
... 229) and on those the access points' neighbour reports name, in a
pass of its own - a 6 GHz channel it probed would be left before an
access point's beacon is sure to have come. A card with 6 GHz has the
band (`S2_GETRADIOBANDS`), and a join asked for on it scans first, which
learns the country that opens its channels. It joins a network by itself - the firmware keeps the
channel, the device authenticates and associates with the access point
(HT, and HE with MCS 0 to 11 on both streams, on 20 MHz, and QoS,
when the network has them - on 6 GHz HE alone, with its 6 GHz band
capabilities, and the power type the access point says it sends at
told to the card with the country's rules; awake, not saving power) and turns the chip's
802.11 frames into Ethernet ones and back - and joins WPA2-Personal
and WPA3-Personal networks with wpa.library, as below, the card
encrypting and decrypting with the keys the handshake hands over (CCMP,
and TKIP for a network's group frames). A network that offers SAE is
joined with it, by hash to element where the access point has that,
with protected management frames: the integrity group key goes into the
card too, the station's leave and its answers to action frames go out
protected, and from the access point only what the card decrypted
counts - a leave to every station not at all, the beacons' loss ending
such a join instead. A passphrase given as the key's 64 hex digits joins
with the pre-shared key alone. A network that offers OWE - an open one
on 6 GHz does - is joined without a passphrase: the two public keys go
in the association, and the key handshake follows as with WPA2. An access point's offer of block acknowledgement is
declined. Of a network's access points on the bands asked for it joins
the strongest, one on 5 or 6 GHz counted 10 dB stronger while it is heard at -70 dBm or better -
the faster bands, and the ones a network on several steers its stations to -
and one that refused it or did not answer is passed over at the next
try while the network has another. A scan stays a beacon interval on
each channel, so that a channel only listened on hears every access
point there; it takes about four seconds, and 0.15 s more for each
6 GHz channel listened on. While joined, the signal
(`S2_GETSIGNALQUALITY`) follows the access point's frames, and the
unit's speed is the link's: HE's or HT's streams on 20 MHz the two
share, or the network's fastest rate without. Leaving, it says how the
access point's frames came - without HT, HT, VHT or HE, and HE's best
MCS and streams.
`DEVS:usb/aic8800.device` is
an AIC8800 USB Wi-Fi stick as one, on the ESP32-P4's high-speed ports
(`docs/aic8800.md`): its interface is `DEVS:NetInterfaces/WLAN1`, brought
up by the device when the stick first comes (`Start = DEVICE`), and a
network named there or joined by hand stays wanted - joined again after a
pause when the station comes off it, and when the stick is plugged in
again. It picks a network's access point as `mt7922.device` does. It
does not answer `S2_GETCRYPTTYPES`.

### WPA2-, WPA3-Personal and OWE for a radio that leaves it to the host: wpa.library

A radio that associates by itself but leaves the keys to the host - the
ESP32-S3's and the AIC8800 do - takes WPA2-Personal from `LIBS:wpa.library`
([autodocs](../autodocs/wpa.md), structures in `sdk.wpa`), and a radio
whose driver also sends and receives authentication frames takes
WPA3-Personal (SAE) from it; one whose driver builds its association
request takes OWE too - an open network that still makes keys, by a
Diffie-Hellman exchange on P-256 inside the association (RFC 8110). A
join, in order:

1. `StationElement`: the elements to associate with, made from the
   access point's RSN element and its RSN extension element (or null),
   and the key managements the driver can carry (`WPA_AKM_PSK`,
   `WPA_AKM_SAE`, `WPA_AKM_OWE`). SAE where the network offers it and the
   driver can, with protected management frames (required where the
   access point requires them, its management cipher BIP-CMAC-128), and
   H2E's extension element after the RSN element where the access point
   has H2E; then OWE, with protected management frames as the access
   point offers or requires them; else the pre-shared key. 0 for a
   network that asks for more than that (802.1X, TKIP alone, protected
   management frames with the pre-shared key alone), so a driver knows
   before it tries.
2. With the pre-shared key, `PassphraseKey`: the network's key from its
   passphrase and name - PBKDF2's 8192 hashes, so a driver keeps it for
   the next join. SAE and OWE make their own key.
3. `CreateHandshake` with both sides' elements, both addresses, a
   utility Hook, and the key - or, for SAE, the passphrase, the network's
   name and, for a passphrase that goes by one, its identifier; for OWE
   nothing more.
4. For SAE, `StartAuthentication`: the hook is asked to send the commit
   (`WPAHM_AUTHENTICATE`, an authentication frame's body from the
   algorithm number on), and every authentication frame from the access
   point goes to `AuthenticationFrame`, which answers with the confirm;
   once the access point's confirm checks, `WPAHM_AUTHENTICATED` says to
   associate. With no answer for a while, `StartAuthentication` again
   sends the frame the exchange is at once more. A refusal gives up
   with `WPAHM_LEAVE`, its `reason` the access point's status. Without
   SAE the radio authenticates with the open system.
5. The radio associates, with the station's elements in its request and
   `AssociationElements`' after them - OWE's public key, nothing for the
   others - and hands the elements of the access point's response to
   `AssociationResponse`, which makes OWE's key from the access point's
   (false: no key, leave); every EAPOL frame from the access point goes
   to `HandshakeFrame`. The
   hook is called with a `HandshakeMessage`: `WPAHM_SEND` a frame to send
   at once, `WPAHM_PAIRWISEKEY` and `WPAHM_GROUPKEY` a key to install
   (with protected management frames, the integrity group key too, number
   4 or 5 with the cipher `WPA_CIPHER_AES_128_CMAC`), `WPAHM_AUTHORIZED`
   the port may open, `WPAHM_LEAVE` the handshake gives up.
6. `HandshakeSent` with each frame's number (the `WPAHM_SEND` message's)
   once it has gone over the air: after message 4's the keys come, then
   the port - message 4 itself has to leave unencrypted, and a late
   confirmation of message 2 lets nothing in.
7. `DeleteHandshake` when the station leaves; it wipes the keys.

The hook runs inside `StartAuthentication`, `AuthenticationFrame`,
`HandshakeFrame` and `HandshakeSent`, on the caller's task: a driver that
must not send a request to its radio from there notes what it is asked
and does it once the call has returned. `ParseSecurity` reads what any
RSN or WPA element offers, for a scan's list.

## A serial line: slip.device

`DEVS:networks/slip.device` carries IP over a serial line (SLIP, RFC
1055) to whatever is at the other end - a PC with `slattach`, another
board. A frame is the packet itself, so the link has no addresses and no
ARP: whatever the routes send out of it goes to the other end. It has no
DHCP either; the address is given:

```
/* DEVS:NetInterfaces/SL0 */
Device       = networks/slip.device
Address      = 192.168.7.2
SerialDevice = serial.device
SerialUnit   = 1
Baud         = 115200
IPv6         = OFF
```

The serial line is any device with serial.device's API - a UART of
serial.device, or usbserial.device's unit 0 - opened when the interface
comes up and given back when it goes; without the three keywords it is
serial.device's unit 1 at 115200 baud. Each of the device's two units is a
line of its own. The MTU is 1006 bytes, RFC 1055's; the other end should
say the same (`slattach -p slip -s 115200 /dev/ttyUSB0`, then
`ip addr add 192.168.7.1 peer 192.168.7.2 dev sl0` and `ip link set sl0
up mtu 1006` on Linux). A program opening the device itself names the
line with the tags of `sdk/devices/slip.zig` in its open's tag list;
AddInterfaceTagList hands them on from `IFA_DeviceTags`.

In QEMU, `-Dslip=tcp::5021,server,nowait` puts the emulator's UART1 -
serial.device's unit 1 - on a TCP port for a program on the host to be the
other end.

## Writing a network driver

A driver is a device in `DEVS:networks/`, built like any module on the
disk (`src/disk/devs/networks/<name>/`, one line in `src/disk/build.zig`).
What every driver shares is done for it by `sdk/devices/network/unit.zig`
and `sdk/devices/network/ethernet.zig`; the driver brings the hardware.

**The unit.** `network.unit.Unit(Link)` is a network unit's whole request
logic: the openers and their queues, which read a received frame goes to,
the events, the multicast groups, the tracked types and the counts. It is
made with the driver's `Link`, which it calls to work the hardware:

| The Link provides | For |
|---|---|
| `bps` | the link's speed, answered by `S2_DEVICEQUERY`: a number where the hardware has one, or `bps(link)` where a link negotiates its own |
| `setStation(link, address)` | the address the hardware answers to |
| `setRunning(link, on)` | frames in and out, or neither |
| `setFilter(link, groups, all)` | the multicast groups to take, and whether every frame |
| `startWrites(link)` | there are writes: send what `unit.nextWrite` hands out |
| `now(link)` | the system time, for the counts |

and the driver tells the unit what the hardware did:

| The driver calls | When |
|---|---|
| `unit.receive(frame)` | a frame came in; the unit copies it to the reads |
| `unit.nextWrite()`, `unit.buildFrame(req, into)`, `unit.written(req, sent)` | a frame to send taken, framed into the hardware's buffer, and answered once it went |
| `unit.setCarrier(up)` | the link came or went (a radio joining or leaving) |
| `unit.damaged()`, `unit.overrun()` | a bad frame, a frame lost for want of room |

The device's own calls hand over: `Open`, `Close` and `AbortIO` go to
the unit's `open`, `close` and `abort`; `BeginIO` does `S2_DEVICEQUERY`
and `S2_GETSTATIONADDRESS` with `query` and `stationAddress` on the
caller's task, and queues everything else to the device's task, where
`unit.perform` does it.

**Rules a driver keeps:**

- **One task does the work.** Every request that copies an opener's
  buffer runs on the device's own task; the openers' copy calls may wait,
  so they never run under a spinlock or in an interrupt.
- **Nothing polls.** A frame received, a frame sent and a change of the
  link are the hardware's interrupts, hooked with exec's `AddIntServer`
  (the numbers from `sdk.hardware.intbits`), or with pci.library's
  `AddPCIVectorServer` or `AddPCIIntServer` for a card on PCI; the
  interrupt code only acknowledges the hardware and signals the task.
  Hardware that cannot interrupt is polled from a timer.device request,
  and only while the unit is online.
- **The link's interrupt is not the rings'.** A unit that is off line
  because its cable is out still has to hear the cable go back in, so
  whatever tells the driver about the link stays on while the unit is
  stopped: it is turned on once, when the device's task is there to take
  it, and `setRunning` leaves it alone. A driver that masks it along with
  the rings goes off line at the first moment the link is down and never
  comes back.
- **`setRunning` does not call `setCarrier`.** The unit calls
  `setRunning` on its way on line, and a driver that answers by reporting
  the carrier from inside is reporting into the middle of that. The
  driver notes what it saw and lets its own interrupt path report it -
  which is where every other change is reported from anyway.
- **The hardware is found, not known.** The driver asks
  expansion.library for its part (`FindBoardPart(null, PARTKIND_NET,
  CHIP_...)`) and reads the
  registers, pins and interrupt from the part's tags; a board without the
  part gets no device, and the interface file for it is skipped.
- **The hardware is found, not known** - and a card on a bus is found on
  the bus. A controller on PCI is walked for by its vendor and device IDs
  or its class (`FindPCIDevice`, `FindPCIClass`), claimed
  (`ClaimPCIDevice`), and read at the address its first base register was
  placed at; no board says anything about it, so a card in a slot is
  driven wherever the machine has PCI.
- **What the hardware reaches is memory it can reach.** A MAC that reads
  and writes its buffers by DMA gets them in one block the init allocates
  with `MEMF_INTERNAL` - and `MEMF_DMA` on a RISC-V 64 machine, whose
  DMA reaches only the RAM below 4 GiB - beside the interrupt server; the base, which
  MakeLibrary puts in external memory, holds only the pointer to it.
  A card on PCI takes `MEMF_DMA` and asks pci.library whether what it
  reads and writes sees the processors' caches (`PCIDevice.dma_coherent`,
  from revision 1 on); where it does not, `CachePreDMA` and `CachePostDMA`
  go around every descriptor and every buffer.
- **A queued request is a message.** A request queued with `AddTail` has
  its node's type set to `.message`, or `WaitIO` on it returns at once.

`src/disk/devs/networks/openeth/` is the worked example: the emulator's
Ethernet MAC in about three files - the device and its task
(`openeth.zig`), its state and the rings (`_openeth.zig`), the MAC's
registers (`ethmac.zig`). The unit's own tests in
`src/disk/devs/networks/tests/` run it on the host over a link of the
test's own - which read a frame goes to, orphans, filters, going offline,
groups, aborts - so a new driver needs to test only its hardware.
`src/disk/devs/networks/intelnet/` is a card on PCI: the device and its
task (`intelnet.zig`, `sana.zig`), a card per controller with its rings
(`_intelnet.zig`), the registers (`mac.zig`), the descriptors
(`ring.zig`), the carrier and the speed (`link.zig`), the bus
(`pci.zig`), and a file per generation of the hardware under `family/`.
`src/disk/devs/networks/realnet/` is the same shape for a card whose
registers are mostly behind an indirect register, with the bring-up
sequence in a file of its own (`setup.zig`).
`src/disk/devs/networks/emac/` is a MAC on a chip: its descriptors and
buffers in whole cache lines, written back (`CachePreDMA`) before the
DMA engine reads them and invalidated (`CachePostDMA`) before the task
reads what it wrote, and a PHY asked about its link, which it reports
with the unit's `setCarrier`.

## A connection as a device: telnet.device

`DEVS:telnet.device` turns a TCP connection into a stream a console can
run on. **A unit is a connection:** a server releases an accepted socket
with `ReleaseSocket(fd, UNIQUE_ID)`, and opening the device with that id
as the unit takes the socket over. `CMD_READ` answers as soon as there is
a byte, the Telnet commands taken out; `CMD_WRITE` sends; an interrupt
from the peer comes as Ctrl-C, and a closed connection as
`IOERR_ENDOFSTREAM`. The client's window size, when it tells it (NAWS,
RFC 1073) - again each time the window changes - is what
serial.device's `SDCMD_TERMSIZE` answers, so the console lists Tab's
names as wide as the window. The unit offers and asks for binary both
ways (RFC 856): the text is UTF-8, and binary is what keeps a client
from taking the eighth bit off its bytes; a client that refuses it gets
the same bytes, and shows what it can of them. `C:net/ShellServer` is
built on it: a shell for each connection to port 23.

## SSH: ssh.device

SSH both ways: `C:net/ShellServer SSH` lets others in to a shell and to
the files on this machine, and `C:net/SSH` takes this machine's console
to a shell on another, `C:net/SCP` copies files to and from it. They are
`DEVS:ssh.device`, one end of it each.

### The server: ShellServer SSH

`C:net/ShellServer SSH` serves SSH on port 22 instead of Telnet on 23:
the connection is encrypted, and nobody gets in without logging in.

- **Logins**: the password in `ENVARC:Sys/net/shellserver`, and the keys in
  `ENVARC:Sys/net/authorized_keys` - OpenSSH's lines, ssh-ed25519 keys (a
  PC's `~/.ssh/id_ed25519.pub` copied in as it is) - read again for each
  connection, so a key added counts for the next login. With neither at
  its start, ShellServer will not start. Six failed tries end a connection, and a
  client has two minutes to log in.
- **The host key** is made at the first start, in
  `ENVARC:Sys/net/ssh_host_key`, with its public half beside it in
  `ssh_host_key.pub`; ShellServer prints its fingerprint, which the client
  shows on its first connection - the two should be the same.
- **What a client may ask for**: a shell (`ssh machine`), with a
  terminal, or one command (`ssh machine list SYS:`), which runs with its
  input and output as they are - piped input reaches it, and the client
  ends with the command's return code - or the files, with `sftp` and
  `scp` (below). No port forwarding.
- **What it speaks**: key exchange mlkem768x25519-sha256 - ML-KEM-768
  and X25519 together, which a quantum computer cannot undo, what OpenSSH
  10 asks for - or curve25519-sha256 for a client without it, each with
  OpenSSH's strict exchange; the host key ssh-ed25519,
  chacha20-poly1305@openssh.com, aes256-gcm or aes128-gcm, no
  compression.
- **Its speed**: the channel's window is 1 MiB (64 KiB on the 32-bit
  chips) in packets of 32 KiB, the connection's TCP rings are as long
  (`SSH_SOCKET_BUFFER`), and its small packets go at once
  (`TCP_NODELAY`), so a copy goes as fast as the link: 107 MiB/s each
  way over gigabit Ethernet on the NucBox, with any of the ciphers.
- **The terminal's size**: what the client's window is, it tells, and
  tells again when the window changes; the console lists Tab's names as
  wide as it is.

### Files: sftp and scp

A client that asks for the `sftp` subsystem - `sftp`, and `scp`, which
speaks SFTP too - gets the files of every mounted volume, in one tree:

```
sftp -P 2222 claus@localhost       ; in QEMU, -Dssh=2222
sftp> ls /                          ; C  DEVS  DH0  ENV  LIBS  RAM  S  SYS ...
sftp> get /SYS/C/List
scp -P 2222 notes.txt claus@localhost:/RAM/
scp -r -P 2222 claus@localhost:/SYS/S saved-s
```

- **Names**: `/` holds the mounted file systems' devices and the
  assigns, each a directory; `/SYS/C/List` is `SYS:C/List`. A session
  starts in `/SYS`, so a name without a leading `/` is from there.
- **What it does**: read and write files anywhere in them, make and
  remove directories, rename, list with `ls -l`'s lines, and set a
  file's time and its read, write and execute bits (`chmod`). A new file
  gets the protection any new file gets, whatever the client's copy
  had, so a program brought from a PC stays runnable.
- **Times** are the clock's local time turned into UTC by the zone the
  clock keeps (utility.library's `DateToUtc` and `UtcToDate`), and back.
- SFTP version 3, as OpenSSH speaks it; up to 16 files and directories
  open at once in a session. No links. A file past 4 GiB (exFAT) is read,
  written, jumped about in and cut anywhere.

### The client: C:net/SSH

`C:net/SSH` is the other end: a shell, or one command, on another
machine - another PowerOS one, a PC, a server.

```
SSH KEYGEN                         ; once: the key for logins
SSH claus@server.example           ; a shell
SSH claus@10.0.0.5 PORT 2222 list SYS:   ; one command
```

- **The host key**: the first connection to a host shows its key's
  fingerprint and asks; `yes` keeps the key in
  `ENVARC:Sys/net/known_hosts`. From then on a host must show the same
  key, or the connection is refused - someone may be in between. When a
  host has been given a new key, take its line out of the file.
- **The login**: the key `ENVARC:Sys/net/id_ed25519` first, when there
  is one, then a password, asked for without its echo. `SSH KEYGEN` makes
  the key and prints its public line, also in `id_ed25519.pub`: the line
  goes into the other machine's `~/.ssh/authorized_keys` (or
  `ENVARC:Sys/net/authorized_keys` on a PowerOS one). The user is
  `user@host`, or `USER`, or the variable `USER`. A banner the server
  shows at the login comes first, without its control characters; the
  password is asked for only when the server takes one.
- **The text is UTF-8** both ways. The session asks for it in the
  variable `LC_CTYPE=C.UTF-8`, which a server takes when it lets the
  client set it (OpenSSH's `AcceptEnv LC_*`); a server that does not, or
  has no such locale, keeps its own.
- **A shell** runs on a terminal of type xterm-256color the size of the
  console, which the console says when asked and keeps saying as its
  window changes; every key goes to the shell, Ctrl-C too, and Return
  as one carriage return, whatever the console gives for it. `~.` at the
  start of a line ends the connection.
- **A command** runs without a terminal: lines typed go to it, Ctrl-\
  ends its input, Ctrl-C the connection; input from a file goes to it as
  it is. The return code is the command's exit status.
- It speaks what ShellServer speaks: mlkem768x25519-sha256, or
  curve25519-sha256 with a server without it; ssh-ed25519 host keys;
  AES-GCM.

### Copying: C:net/SCP

`C:net/SCP FROM TO` copies a file, or with `ALL` a directory and all in
it, between this machine and another, over SFTP as `scp` does - to any
SSH server with the `sftp` subsystem, ShellServer SSH among them.

```
SCP claus@server.example:notes.txt RAM:      ; there to here
SCP SYS:S/Startup-Sequence claus@10.0.0.5:/tmp/
SCP RAM:photos claus@10.0.0.5:backup ALL PORT 2222
```

- **Which side is which**: `user@host:path` is the other machine's, and
  so is `host:path` when no device, volume or assign here is called
  `host`; an IPv6 address goes in brackets (`[fe80::1]:path`). The path
  there is from the home directory unless it starts at `/`; empty, it is
  the home directory. The other name is one here.
- **Where it goes**: to TO, or into TO under its own name when TO is a
  directory. A file there is replaced; each file copied is listed with
  its size, unless `QUIET`.
- **The connection** is as for `C:net/SSH`: the same host keys in
  `known_hosts`, the same key and password for the login, `PORT` and
  `USER` alike.
- Four reads or writes of 32 KiB are in flight at once, so the round
  trips overlap. Ctrl-C stops it; the return code is 10 when something
  could not be copied, 20 when there was no connection.

### The device

`DEVS:ssh.device` is the protocol (`sdk/devices/ssh.zig`), either end of
it. As with telnet.device, a unit is a connection, its number the id the
socket was released under, and the first command decides which end it
is. On the server's end, the first opener's `SSHCMD_ACCEPT` hands it the
host key and the logins and is answered once the client has logged in
and asked for its session - shell, command or subsystem, the user, the
terminal. Then a console opens the same unit and reads and writes the
session, and asks the terminal's size with serial.device's
`SDCMD_TERMSIZE` - or, for a subsystem, the opener speaks it on its own
request; `SSHCMD_EXIT` tells the client the exit status and closes the
channel.

On the client's end the steps are commands, each answered once the
server has answered it: `SSHCMD_CONNECT` (the key exchange; the host key
comes back, for the caller to judge before anything secret is sent),
`SSHCMD_LOGIN` (a key, a password, both, or neither to ask; `SSHERR_LOGIN`
with the ways the server still takes; the server's banner, if it sent
one), `SSHCMD_SESSION` (a shell, a command or a subsystem, with a
terminal or without, and variables for it - `GIT_PROTOCOL=version=2` -
sent as `env` requests that a server may leave out). Then `CMD_READ`
and `CMD_WRITE` carry the session, `SSHCMD_WINDOW` tells a new size,
`SSHCMD_EOF` ends the session's input, and `SSHCMD_STATUS` is answered
with the exit status once it is over.
When the connection goes first, a step's answer is `IOERR_ENDOFSTREAM`
with the reason in `io_Actual`.

A program on the client's end starts with `sdk/devices/ssh/connect.zig`,
as `C:net/SSH` and `C:net/SCP` do: its `Client` makes the connection,
checks the host key against `known_hosts`, asking the first time, and
logs in with the key or a password; the program then asks for its
session. `sdk/devices/ssh/sftp.zig` is SFTP's packets and attributes,
for either end.

In QEMU, `-Dssh=2222` forwards a host port to port 22 (qemu-display does
unless told otherwise): `ssh -p 2222 localhost`. The host is `10.0.2.2`
from inside: `SSH user@10.0.2.2` reaches the PC's own sshd.

## A share as a volume: smb-handler

`HANDLERS:smb-handler` serves a share on an SMB 2 or 3 server - Windows,
Samba, a NAS - as a device: `List`, `Type`, `Copy`, `MakeDir`, `Rename`,
`Delete`, `Protect`, `SetDate`, `CD` and `Info` work on its files as on
a disk's, and so do record locks and notification. `C:net/MountShare`
mounts a share:

```
MountShare NAS SHARE=//nas/public USER=me PASSWORD=secret
MountShare: NAS: is //nas/public, SMB 3.1.1, signed with AES-GMAC
List NAS:
MountShare NAS DISMOUNT
```

| Keyword | Means |
|---|---|
| `NAME/M` | the device, `NAS` or `NAS:`; several at once |
| `ALL/S` | every share in `DEVS:Shares/`, as its file says; with DISMOUNT, every share mounted |
| `SHARE/K` | `//server/share`, slashes either way, or `smb://server/share`: a name or an address, IPv6 in brackets, `:port` when it is not 445 |
| `USER/K`, `PASSWORD/K`, `DOMAIN/K` | the logon; with neither user nor password it is anonymous, which a server may take as a guest |
| `VOLUME/K` | the volume's name; the share's without it |
| `PORT/K/N` | the server's port, as `:port` in SHARE |
| `READONLY/S` | nothing written, whatever the server allows |
| `ENCRYPT/S` | every message encrypted, or no mount |
| `SAVE/S` | once mounted, what it was mounted with written into its share file, and a PASSWORD's NT hash into its password file |
| `QUIET/S` | nothing said when it mounts, or is mounted already |
| `DISMOUNT/S` | logs off and takes the device away; not while a lock, an open file or a watch is on it |
| `LIST/S`, `SERVER/K` | what shares SERVER has, nothing mounted; SERVER is written as SHARE is, with or without a share after it; USER, PASSWORD and DOMAIN say who asks |

MountShare starts the handler at once, and the handler connects, logs on
and connects to the share before MountShare goes on. A share that cannot
be had is not left mounted, and MountShare says why: no address for the
name, no answer or a refused connection, the server speaking neither
SMB 2 nor 3, a wrong user or password (or a disabled, locked or expired
account), no such share or none for this user, encryption that cannot
be had, or an answer whose signature is wrong. A share mounted already
is left as it is.

**What a server has** is its own to say, and LIST asks it: the question
goes to `srvsvc`, the service every SMB server keeps on its `IPC$` pipe
for what is about the server rather than about one of its shares. A
server may answer anyone, or only somebody who has logged on.

```
MountShare LIST SERVER=//nas.lan
MountShare: SMB 3.1.1, signed
Share                            Kind     Comment
public                           Disk     Everyone may read this one
second                           Disk     The second share
ADMIN$                           Disk*    Remote Admin
IPC$                             Pipe     IPC Service (the NAS)
```

Kind is what the server calls the share: `Disk` holds files and is the
one kind MountShare mounts, `Printer` a print queue, `Pipe` a pipe the
server talks over, `Device` something else of the server's. A star means
the server keeps that name for itself - `ADMIN$`, a drive's `C$` - so it
is its own workings rather than files to mount.

**A share file** says once what the command line would say each time:
`DEVS:Shares/<NAME>`, in the keyword format of the interface files, and
`MountShare NAS` mounts the share it describes. What the command line
gives goes over what the file says.

```
/* DEVS:Shares/NAS */
Share   = //nas.lan/public
User    = me
Encrypt = YES
```

| Keyword | Means |
|---|---|
| `Share` | `//server/share`, as SHARE; in quotes when it holds a space |
| `User`, `Domain` | the logon |
| `Volume` | the volume's name; the share's without it |
| `Port` | the server's port, when `Share` does not say it |
| `ReadOnly`, `Encrypt` | `YES` or `NO` (the default), as READONLY and ENCRYPT |

A keyword the file does not know is an error, with its line and column.
**The password** is not in the share file, which anyone reading DEVS:
sees: when PASSWORD is not given it is the first line of
`ENVARC:Sys/net/shares/<NAME>`, and 32 hex digits there are taken as
its NT hash. SAVE writes the hash, never the password, which may open
more than this share:

```
MountShare NAS SHARE=//nas.lan/public USER=me PASSWORD=secret ENCRYPT SAVE
MountShare: NAS: is //nas.lan/public, SMB 3.1.1, signed with AES-GMAC, encrypted with AES-128-GCM
MountShare: NAS: saved in DEVS:Shares/NAS, its password's hash in ENVARC:Sys/net/shares/NAS
```

`S:Network-Startup` runs `MountShare ALL QUIET` once the interfaces are
up and the clock is set, so every share with a file is there after the
boot; one whose server cannot be had then is mounted by hand later.

**In a window**, `SYS:System/Shares` does the same from the screen: a
server typed in and asked what it has, a share picked out of the list and
mounted under a name it suggests, and everything this machine knows in a
list of its own to mount, dismount or forget. A server that wants a user
and a password asks for them in a window of its own, and what is typed
there is kept as the share files and `ENVARC:Sys/net/shares/` keep it, so
a share added in the window is one `MountShare ALL` brings back at the
next start. Its own page is `SYS:System/Docs/Shares.md`.

- **The dialects** 2.0.2, 2.1, 3.0, 3.0.2 and 3.1.1 are offered in one
  negotiation, and the server picks; SMB 1 is not spoken.
- **The logon** is NTLMv2 inside SPNEGO. The password goes no further
  than MountShare: the handler is given its NT hash (MD4 over its
  UTF-16), which is all a logon needs.
- **Signing**: every session with a password is signed - HMAC-SHA256 on
  2.0.2 and 2.1, AES-CMAC on 3.0 and 3.0.2, on 3.1.1 AES-GMAC or AES-CMAC
  as the server picks, with 3.1.1's preauth integrity over the logon and
  3.0's validation of the negotiation. A guest's and an anonymous session
  have no keys, and nothing is signed in them.
- **Encryption**: AES-128-GCM or AES-256-GCM on 3.1.1, when the server,
  the share or ENCRYPT asks for it; a share that asks for it alone is
  encrypted while another on the same server is not. Encryption on 3.0
  and 3.0.2 is AES-128-CCM, which is not here: a server that asks for it
  there is not mounted, nor is a guest whom encryption is asked of.
- **Names** are UTF-8, as every name dos has: a server's name is given
  as it is, `日本語.txt` as `日本語.txt`, and the user, the domain, the
  share and the password go to the server in UTF-16 from what was typed.
  A name dos cannot hold - one longer than 255 bytes in UTF-8, or one the
  server spells with a broken surrogate - is given as a stand-in, as
  fat-handler gives one on exFAT: its characters kept, `_` for a broken
  one, the name cut to make room, and `=` with four hex digits of the
  name's hash before the extension. The stand-in opens the file. ReadArgs
  ends an unquoted argument at `=`, so on a command line a stand-in goes
  in quotes. A name from dos that is no UTF-8 is refused before it
  reaches the server.
- **Writing**: a file opened to be read is opened again with write access
  at its first write, so a file that is only read never asks for more.
  A new file (`MODE_NEWFILE`) is exclusive, and refused while anything
  here has it open or locked; a delete is refused while it is locked, a
  rename while it is locked exclusively. A rename never replaces what is
  at the new name ("object already exists"), and a directory with a file
  open below it is not renamed ("object in use"). A share the user may
  not write to, as the server says when it is connected, is mounted
  read-only, as READONLY mounts it: `Info` says "Read Only", and every
  change is refused with "disk is write-protected".
- **Protection and dates**: a read-only file has neither `w` nor `d`; `a`
  is set while the server's ARCHIVE attribute is clear, as on FAT.
  `Protect` without `w` or without `d` makes the file read-only, with
  both makes it writable again, and `a` sets the ARCHIVE attribute. A
  file's date is its last write, in local time by the time zone, and
  `SetDate` sets it.
- **Record locks and notification** are kept by the handler: a record
  lock keeps out the record locks of other programs on this machine, and
  a program watching a file or a directory hears of what changes through
  this handler - not of another client's changes on the server.
- **Info** answers from the share's size as last read, never from the
  network while it holds the device list. Once the share is written to,
  the size is read again between packets, at most every five seconds.
- **Staying connected**: a connection that is lost - the server
  restarted, the network away for a while - is made again when it is
  next needed: the negotiation, the logon and the share as at the mount.
  The packet that found it lost is served again on the new connection,
  and a `Copy` under way goes on from where it was, reading or writing;
  every open file is opened again by its path and keeps its position. A
  `MakeDir`, a `Delete` or a `Rename` that loses the connection on the
  way answers "not mounted" and is not tried again: the server may have
  done it before the connection went. A file that is no
  longer there answers "object not found" from then on, and a directory
  being listed starts over from the entries it had handed out. While the
  server cannot be had, each packet that needs it answers "not mounted"
  at once, and a new connection is tried at most every five seconds.
  With anything locked or open, the handler sends an ECHO when a minute
  went by without a packet, so a connection that died is found, and made
  again, before a program next asks. A server that stops answering
  without closing the connection is given 30 seconds.

## Git: C:net/Git

`C:net/Git` works with git repositories in git's own format: a
repository it clones or makes is one any git reads and writes, and one
git made - on a disk, on a share - is one it works in. Its first word
is the verb; the rest is read by that verb's own template. `Git ?`
lists the verbs, `Git <verb> ?` shows one's template.

| Verb | Does |
|---|---|
| `clone URL/A,DIR,DEPTH/K/N,BRANCH/K,QUIET/S` | a remote repository copied into DIR (the URL's last name without one) and its branch - BRANCH, or the one the remote's HEAD names - checked out; DEPTH keeps that many commits of history |
| `ls-remote URL/A,HEADS/S,TAGS/S,SYMREF/S` | a remote's refs |
| `fetch REMOTE,DEPTH/K/N,QUIET/S` | what a remote has that is not here, its refs set as its fetch refspecs map them (`refs/remotes/origin/*`); DEPTH deepens a shallow repository |
| `pull REMOTE,QUIET/S` | a fetch, then the current branch moved forward to its upstream |
| `push REMOTE,REFS/M,FORCE/S,TAGS/S,SETUPSTREAM=U/S,QUIET/S` | branches and tags set on a remote, the objects it lacks sent with them; SETUPSTREAM makes each branch follow the one it went to |
| `remote ACTION,NAME,URL,VERBOSE=V/S` | the remotes listed (VERBOSE with their URLs), one added (`add NAME URL`) or taken out (`remove NAME`, with its refs here) |
| `init DIRECTORY` | an empty repository |
| `add PATHS/M,ALL=A/S` | files put in the index as they are now; a directory, or the work tree for ALL, with every file in it |
| `rm PATHS/M/A,CACHED/S,RECURSIVE=R/S,FORCE/S` | files taken out of the index and the work tree; CACHED keeps the files |
| `commit MESSAGE=M/A/K,ALL=A/S` | the index made a commit on the current branch; ALL puts the files the index knows in first |
| `status SHORT=S/S` | what is staged, what has changed, what is untracked |
| `log REVISION,COUNT=N/K/N,ONELINE/S` | the history, newest first |
| `diff CACHED=STAGED/S` | the paths that changed, and how: added, modified, deleted |
| `branch REMOTES=R/S,ALL=A/S` | the branches |
| `checkout NAME/A` | the work tree moved to a branch or a commit |
| `cat-file OBJECT/A,TYPE=T/S,SIZE=S/S` | an object, shown |

**A remote** is `https://host/path` or `http://...`, spoken to over
http.library in git's protocol version 2 where the server speaks it and
version 0 where it does not; or `ssh://[user@]host[:port]/path` or
`user@host:path`, over ssh.device. REMOTE is a remote of `.git/config` -
`origin` for a clone, any that `Git remote add` names - or, for
`push`, such a URL. Without REMOTE, `fetch`, `pull` and `push` take the
current branch's remote, else `origin`.

- **Over HTTP** a server that asks for credentials gets the user and
  token in the URL (`https://user:token@host/path`), else the first
  line of `ENVARC:Sys/net/git-credentials` - a URL a line, the user and
  token in it - for that scheme and host, else what is typed on the
  console, which is then offered to that file. Over HTTPS the server's
  certificate is checked, and the clock must be set (`TimeSync`).
- **Over SSH** the host key is checked against
  `ENVARC:Sys/net/known_hosts` and the login made with the key
  `ENVARC:Sys/net/id_ed25519` (`SSH KEYGEN` makes it) or a password
  typed on the console, as `C:net/SSH` makes them.

**The configuration** is `.git/config`, and `ENVARC:Sys/net/gitconfig`
for what that does not say: `[user]` `name` and `email` sign a commit,
`init.defaultBranch` names a new repository's branch (`main` without
it). A commit's time zone is the one the clock keeps, its offset that
of the moment (utility.library's `ZoneOffset`).

```
[user]
	name = Your Name
	email = you@example.org
```

```
Git clone https://github.com/cycl0ne/poweros_esp32 Work:poweros DEPTH=1
cd Work:poweros
Git pull

Git init RAM:notes
cd RAM:notes
Echo >todo.txt "buy milk"
Git add ALL
Git commit MESSAGE="the first notes"
Git remote add origin https://github.com/me/notes
Git push SETUPSTREAM
```

**The work tree on a dos volume.** A repository made here says in its
config that its files keep no executable bit (`core.filemode` false: a
file the commit has as 100755 may be run, one as 100644 may not, by its
E bit), that a symbolic link is a file holding its target
(`core.symlinks` false), and that case is ignored. A path no dos volume
holds - a name with a `:`, `.git` in any case, one that differs from a
path before it only in case, one longer than a name may be - is not
written: it is named, and kept in the index as not checked out, so it
is not taken for deleted. A submodule is an empty directory; its own
repository is not cloned. Names are UTF-8 in the repository and on the
volume alike; one a repository holds in another encoding - bytes that
are no UTF-8 - is read as Latin-1. A file has changed when its size or date says so, and when
those cannot tell, when its hash does.

**Nothing is lost.** `clone`, `checkout` and `pull` leave a changed file
as it is, or refuse and change nothing, naming the files in the way.
`pull` moves a branch only forward, to an upstream that descends from
it; a branch and an upstream that have gone apart are said to have, and
nothing changes. `push` sets a branch the remote has only to a commit
that descends from the remote's: a remote with commits that are not here
(fetch them first), or a branch moved some other way, is refused -
unless `FORCE`, or a `+` before the ref, says to set it anyway. A tag
the remote has at another object is refused the same way. Which commit
descends from which is found by walking the history newest first by
date, a few commits further than it seems to need: a commit dated before
its parent - made on a clock set wrong - still counts as its descendant.

**What goes over the wire.** A fetch names the commits at hand, so the
server sends only what is new. A push walks the history of both sides
and sends the commits, trees and blobs the remote's commits do not
reach, each one whole: a pack without deltas, which is larger than one
made of them. Objects are named by SHA-1; a repository named by SHA-256
is refused.

## A packet filter

Every program that binds a socket listens on every interface: a shell
on port 23, Modbus on 502. A packet filter lets a port be open on one
interface and shut on another, or open to one subnet only, without a
program learning to check who it talks to. It is a library of its own,
`LIBS:filter.library`, loaded only when there are rules; the stack names
no filter and keeps no rules.

**Rules** are a file, `ENVARC:Sys/net/filter`, a line each, read top
down - the first rule that matches decides:

```
# '#' to the line's end is a comment
default in on wlan0 block
pass   in on wlan0 proto tcp from 192.168.1.0/24 to port 23
pass   in on wlan0 proto tcp from 192.168.1.50 to port 502
pass   in proto icmp type echo
refuse in on eth0 proto udp to port 161
```

- **The action**: `pass`; `block`, dropped and nothing said, so the
  sender waits and gives up; `refuse`, answered at once - a TCP reset,
  or a port unreachable for UDP (anything else is dropped). Then `in`:
  the rules are about what comes in.
- **The matches**, each at most once, in any order: `on <interface>`;
  `inet` or `inet6`; `proto tcp|udp|icmp|icmp6`; `from` and `to`, each
  an address with a prefix length (`10.0.0.0/8`, `fd00::/8`), a single
  address, `any`, or nothing, and maybe `port <n>` or `port <n>-<m>`;
  `type echo`, `type echo-reply` or `type <number>` for ICMP; `flags S`
  for a TCP segment that opens a connection. An IPv4 address matches
  IPv4 packets and an IPv6 one IPv6.
- **`default in on <interface> pass|block|refuse`** is what a packet on
  that interface gets when no rule matched; without `on`, every
  interface no other default names. An interface no default names is
  open, so a filter written for Wi-Fi leaves the cable alone.

**What passes before any rule**: a segment of a TCP connection the
stack has - one this machine opened, or one a rule let in - and an
answer to a UDP datagram or an echo this machine sent: its DNS, its
time server, its ping. A UDP exchange is kept 60 seconds after its last
packet, an echo 10. So `default in on wlan0 block` with a `pass` for
each port that should be reachable is a whole configuration: everything
this machine starts still works. **What always passes**, whatever the
rules say, so that no rule can cut an interface off: lo0, ARP, IGMP,
ICMP's errors (unreachable, time exceeded, parameter problem) and
ICMPv6's, Neighbor Discovery, MLD, and this machine's own DHCP and
DHCPv6.

**C:net/Filter** puts them in force: `Filter LOAD` reads the file (or
`FROM` another) and takes the old rules' place at once; a line it does
not understand loads nothing and is said with its line, column and word.
`Filter SHOW` lists the rules with how many packets each decided,
`Filter FLOWS` the exchanges whose answers pass, `Filter OFF` takes the
rules out. `S:Network-Startup` runs `Filter LOAD QUIET` before it brings
up an interface, when the file is there.

**Seeing it work**: the counts in `Filter SHOW`; `NetStatus COUNTS`, whose
`Hooks` line counts what was dropped and refused; and
`PacketCapture eth0 TO RAM:f.pcap FILTERED`, which keeps only what came
in and was stopped - which shows the rule that bites.

### Packet hooks

The filter is built on two calls of bsdsocket.library a program may use
for a filter or a logger of its own. `AddPacketHook(hook, tags)` puts a
utility.library Hook in a chain - `PH_Direction` `PH_IN` or `PH_OUT`,
`PH_Priority`, `PH_Interface` - and the hook is called with a
`PacketView` for every TCP segment, UDP datagram and ICMP message: the
interface, the family, the addresses (IPv4's mapped), the protocol, the
ports or the ICMP type, the TCP flags, the transport's bytes, and coming
in, what the stack found it is for (`PACKET_BELONGS_CONNECTION`,
`_LISTENER`, `_BOUND`, `_NONE`). It answers `PACKET_PASS`, `PACKET_DROP`
or `PACKET_REFUSE`; the first answer that is not a pass decides.

```zig
fn noTelnetFromWiFi(_: *utility.Hook, object: ?*anyopaque, _: ?*anyopaque) callconv(.c) usize {
    const view: *const bsd.PacketView = @ptrCast(@alignCast(object.?));
    if (view.protocol == bsd.IPPROTO_TCP and view.destination_port == 23) return bsd.PACKET_REFUSE;
    return bsd.PACKET_PASS;
}

var hook: utility.Hook = .{ .entry = &noTelnetFromWiFi };
_ = sb.AddPacketHook(&hook, &[_]utility.TagItem{ .{ .tag = bsd.PH_Interface, .data = @intFromPtr("wlan0") }, .{} });
// ... and before the code goes:
sb.RemPacketHook(&hook);
```

A hook runs under the stack's lock, on whichever task holds it - the
stack's for what comes in, the sender's for what goes out - so it may
not wait, call bsdsocket.library or touch a file, and every packet
waits for it. RemPacketHook returns once it is not running. A hook goes
with the base that added it, unless `PH_Keep` keeps it until a
RemPacketHook from any base: how filter.library, which opens
bsdsocket.library only for the length of a call, keeps its hooks in.

## Commands

| Command | Does |
|---|---|
| `C:net/AddNetInterface NAME/M,ALL/S,QUIET/S,TIMEOUT/K/N,NOWAIT/S` | brings interfaces up from `DEVS:NetInterfaces/` |
| `C:net/RemNetInterface`, `Online`, `Offline` | takes one down, or its device off and on its link |
| `C:net/NetStatus` | interfaces, routes, sockets, the ARP and neighbour tables, the counts |
| `C:net/Wireless` | scans, joins, leaves a Wi-Fi network |
| `C:net/Ping`, `Resolve` | echo requests; the addresses of a name |
| `C:net/HostName` | the machine's name, shown or set; `SAVE` keeps it |
| `C:net/TimeSync` | the clock from a time server |
| `C:net/HTTPGet` | a file over HTTP or HTTPS, through http.library; `NOVERIFY` leaves a test server's certificate unchecked |
| `C:net/Tcp`, `Udp` | a connection or a datagram by hand; `Udp JOIN` joins a group and prints what it hears |
| `C:net/PacketCapture` | an interface's frames into a pcap file; `FILTERED` only what the filter stopped |
| `C:net/Filter` | the packet filter's rules loaded (`LOAD`), shown with their counts (`SHOW`), its exchanges (`FLOWS`), taken out (`OFF`) |
| `C:net/ShellServer` | a shell for each connection to a TCP port: Telnet, or with `SSH` an SSH server, with sftp and scp for the files |
| `C:net/SSH` | a shell or a command on another machine over SSH; `KEYGEN` makes the key for logins |
| `C:net/SCP` | files to and from another machine over SSH (SFTP); `ALL` for a directory |
| `C:net/MountShare` | a share on an SMB 2 or 3 server mounted as a device, from the command line or its file in `DEVS:Shares/`; `ALL` mounts every one, `SAVE` writes the file, `DISMOUNT` takes it away |
| `C:net/Git` | git repositories: clone, fetch, pull and push over HTTPS and SSH; init, add, rm, commit, status, log, diff, branch, checkout, remote |
| `C:net/Net` | a network device spoken to directly |
| `C:test/BsdSockTest` | bsdsocket.library against the BSD socket API |
