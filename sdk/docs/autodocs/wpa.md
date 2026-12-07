# wpa.library

wpa.library's functions: a Wi-Fi station's WPA2- and WPA3-Personal
side for a driver whose radio leaves it to the host - the network's
key from its passphrase, the station's RSN element, SAE's
authentication, and the 4-way and group key handshakes. Open it with OpenLibrary("wpa.library", 1); the structures
are in sdk.wpa.

Generated from the source by `./zig build autodoc`.

## Index

- [AuthenticationFrame](#authenticationframe) - Hands SAE's exchange an authentication frame from the access point.
- [CreateHandshake](#createhandshake) - Makes the station's key handshake for a join.
- [DeleteHandshake](#deletehandshake) - Frees a key handshake and the keys it held.
- [HandshakeFrame](#handshakeframe) - Hands the handshake an EAPOL frame from the access point.
- [HandshakeSent](#handshakesent) - Tells the handshake that a frame it asked to send has gone over the air.
- [HandshakeStatus](#handshakestatus) - Answers where a key handshake stands.
- [ParseSecurity](#parsesecurity) - Reads what an RSN or WPA element offers.
- [PassphraseKey](#passphrasekey) - Makes a WPA2-Personal network's key from its passphrase and name.
- [StartAuthentication](#startauthentication) - Begins SAE's authentication with the access point, or sends the frame it is at once more.
- [StationElement](#stationelement) - Makes the elements a station associates with, from the access point's: the RSN element, and for SAE with hash to element the RSN extension element after it.

## AuthenticationFrame

Hands SAE's exchange an authentication frame from the access point.

**SYNOPSIS**

```zig
fn AuthenticationFrame(base: *WPABase, handshake: *wpa.Handshake, body: [*]const u8, length: u32) void
```

**SINCE**

1.2. LVO -56.

**INPUTS**

- `handshake`: from CreateHandshake.
- `body`: the frame's body from the authentication algorithm number
  on, without the management header - `length` bytes.

**RESULT**

None: what the frame leads to comes through the hook.

**BEHAVIOR**

**The access point's commit** is checked - the group (19), a scalar
from 2 to the order less one, an element on the curve, neither the
station's own sent back - and the shared secret, the KCK, the PMK and
the PMKID made from it; the station's confirm goes out
(WPAHM_AUTHENTICATE). The same commit again means the confirm was
lost: it goes again, its counter one up.

**A request for a token** (status 76) makes the commit again with the
token, and sends it.

**The access point's confirm** is checked under the KCK; when it
holds, the PMK becomes the network's key for the 4-way handshake and
the hook is told to associate (WPAHM_AUTHENTICATED). One that does not
hold is dropped: the access point sends it again or gives up.

**A refusal** - a status the exchange cannot go on from, such as 77
for a group the access point does not take, or a commit that does not
check - gives the join up (WPAHM_LEAVE, `reason` the status).

Any other frame - another algorithm, an exchange through or not begun
- is dropped.

**CONTEXT**

- Waits: no, but the hook runs inside, and may.
- Interrupts: no.
- Locks: none taken; the hook is called with whatever the caller
  holds.
- Process: a task will do.

**OWNERSHIP**

The frame stays the caller's; the exchange keeps what it needs of it.

**NOTES**

The access point's commit takes the station three multiplications on
P-256 and an addition: on a Ryzen 7 7840HS well under a millisecond.

**BUGS**

None known.

**SEE ALSO**

`StartAuthentication`, `CreateHandshake`, `HandshakeFrame`

**EXAMPLES**

```zig
if (algorithm == 3) wb.AuthenticationFrame(handshake, frame[24..].ptr, @intCast(frame.len - 24));
```

## CreateHandshake

Makes the station's key handshake for a join.

**SYNOPSIS**

```zig
fn CreateHandshake(base: *WPABase, tags: ?[*]const utility.TagItem) ?*wpa.Handshake
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `tags`:
  - `WPAH_Authenticator`: the access point's address;
  - `WPAH_Supplicant`: the station's own address;
  - `WPAH_StationElement`: the elements the station associates with
    (StationElement), from the RSN element's id on;
  - `WPAH_NetworkElement`: the access point's RSN element, from its
    beacon or probe response;
  - `WPAH_Hook`: the hook the handshake asks its driver through;
  - with the pre-shared key, `WPAH_Key`: the network's key
    (PassphraseKey);
  - with SAE, `WPAH_Password`, `WPAH_Ssid` and `WPAH_SsidLength`: the
    passphrase and the network's name, and `WPAH_PasswordId` for a
    passphrase that goes by an identifier;
  - `WPAH_NetworkExtension`: the access point's RSN extension
    element, where its beacon has one - the one StationElement was
    given.

**RESULT**

The handshake: for SAE, its commit made and waiting for
StartAuthentication; else waiting for message 1. Null when a tag the
key management needs is missing, an element is too long to keep (the
station's past `WPA_ELEMENT_MAX` bytes and a little more, the access
point's past 96, its extension past 16), an identifier is past
`WPA_IDENTIFIER_MAX`, there is no memory, or crypto.library can't be
opened.

**BEHAVIOR**

The key management is the station element's: SAE or the pre-shared
key. For SAE the password element is made here - by hash to element
where the access point's extension element offers it, as
StationElement then did, by hunting and pecking where not - and the
commit with it, so StartAuthentication only sends. Protected management frames are on
where both sides' RSN elements offer them: message 3 must then bring
the integrity group key.

Everything the tags point at is copied: the caller's buffers may go
once this returns. The hook is the one pointer kept, and is called
from StartAuthentication, AuthenticationFrame, HandshakeFrame and
HandshakeSent with the handshake as the object and a
`wpa.HandshakeMessage`:

**WPAHM_AUTHENTICATE**: SAE's commit or confirm, an authentication
frame's body to send to the access point; **WPAHM_AUTHENTICATED**:
SAE's exchange is through, associate.

**WPAHM_SEND**: an Ethernet frame to the access point, to send now -
unencrypted, since no key is in before the last one - followed by
HandshakeSent once it has gone over the air.

**WPAHM_PAIRWISEKEY** and **WPAHM_GROUPKEY**: the keys, after message
4 has gone (pairwise first, then the group's, then the integrity group
key), and the group keys again at every rekey.

**WPAHM_AUTHORIZED**: both keys are in; the port may open.

**WPAHM_LEAVE**: the handshake gives up - SAE's exchange failed, the
access point's elements in message 3 are not its beacon's, or a key
could not be made.

A frame the handshake can't believe - a replay counter not newer than
the last, a MIC that doesn't match - is dropped without a word; the
access point sends it again or gives up, and the radio then says the
station is off the network.

**CONTEXT**

- Waits: yes - for memory, for the SHA and AES engines, and, the
  first time, for crypto.library.
- Interrupts: no.
- Locks: the base's, while the first call opens the libraries; the
  caller holds no spinlock.
- Process: the first call opens crypto.library from LIBS:, which needs
  a process unless crypto.library is already loaded.

**OWNERSHIP**

The handshake is the caller's, freed with DeleteHandshake. The hook
stays the caller's, and must stay until then.

**NOTES**

The handshake holds the network's key, and SAE's secrets;
DeleteHandshake wipes them. SAE's password element takes hunting and
pecking forty rounds of two HMACs and a square root, hash to element
two maps to the curve and a multiplication - each well under a
millisecond on a Ryzen 7 7840HS.

**BUGS**

None known.

**SEE ALSO**

`DeleteHandshake`, `HandshakeFrame`, `HandshakeSent`, `StationElement`,
`PassphraseKey`

**EXAMPLES**

```zig
const tags = [_]sdk.utility.TagItem{
    .{ .tag = sdk.wpa.WPAH_Key, .data = @intFromPtr(&key) },
    .{ .tag = sdk.wpa.WPAH_Authenticator, .data = @intFromPtr(&bssid) },
    .{ .tag = sdk.wpa.WPAH_Supplicant, .data = @intFromPtr(&own_address) },
    .{ .tag = sdk.wpa.WPAH_StationElement, .data = @intFromPtr(&own_element) },
    .{ .tag = sdk.wpa.WPAH_NetworkElement, .data = @intFromPtr(&network_rsn) },
    .{ .tag = sdk.wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
    .{},
};
const handshake = wb.CreateHandshake(&tags) orelse return error.NoHandshake;
```

## DeleteHandshake

Frees a key handshake and the keys it held.

**SYNOPSIS**

```zig
fn DeleteHandshake(base: *WPABase, handshake: ?*wpa.Handshake) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `handshake`: from CreateHandshake, or null.

**RESULT**

None.

**BEHAVIOR**

The network's key and every key derived from it are wiped before the
memory goes back. Null does nothing. The hook is not called.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The handshake is gone; the hook it was given is the caller's again.
The keys the hook installed stay where the driver put them.

**NOTES**

Not from inside the handshake's own hook: the call that called the
hook still uses the handshake.

**BUGS**

None known.

**SEE ALSO**

`CreateHandshake`

**EXAMPLES**

```zig
wb.DeleteHandshake(handshake);
handshake = null;
```

## HandshakeFrame

Hands the handshake an EAPOL frame from the access point.

**SYNOPSIS**

```zig
fn HandshakeFrame(base: *WPABase, handshake: *wpa.Handshake, frame: [*]const u8, length: u32) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `handshake`: from CreateHandshake.
- `frame`: the frame from its 802.1X header on - an Ethernet frame of
  type 0x888E without its 14-byte header - `length` bytes. Bytes past
  the length the 802.1X header gives are left out.

**RESULT**

None: what the frame leads to comes through the hook.

**BEHAVIOR**

**Message 1** makes the pairwise key from the access point's nonce and
a fresh one of the station's, and answers with message 2
(WPAHM_SEND). A message 1 later starts the handshake over.

**Message 3** is checked - its MIC, its replay counter, the access
point's element against its beacon's (WPAHM_LEAVE with reason 17 if
they differ) - its group key unwrapped and kept, and message 4 sent
(WPAHM_SEND). The keys wait for HandshakeSent.

**A group message** (a rekey) is checked the same way, its group key
handed over at once (WPAHM_GROUPKEY) and the reply sent.

Anything else, and any frame that does not check, is dropped.

**CONTEXT**

- Waits: no, but the hook runs inside, and may.
- Interrupts: no.
- Locks: none taken; the hook is called with whatever the caller
  holds.
- Process: a task will do.

**OWNERSHIP**

The frame stays the caller's; the handshake keeps nothing of it past
the call.

**NOTES**

One task at a time per handshake: the hook is called before this
returns, and calling HandshakeFrame or HandshakeSent again from inside
it is not allowed.

**BUGS**

None known.

**SEE ALSO**

`HandshakeSent`, `CreateHandshake`

**EXAMPLES**

```zig
if (ethertype == 0x888E) wb.HandshakeFrame(handshake, frame[14..].ptr, @intCast(frame.len - 14));
```

## HandshakeSent

Tells the handshake that a frame it asked to send has gone over the air.

**SYNOPSIS**

```zig
fn HandshakeSent(base: *WPABase, handshake: *wpa.Handshake, frame: u32) void
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `handshake`: from CreateHandshake.
- `frame`: the `number` of the WPAHM_SEND message that asked for the
  frame.

**RESULT**

None.

**BEHAVIOR**

After message 4 the keys message 3 brought go to the hook - the
pairwise key (WPAHM_PAIRWISEKEY), then the group key (WPAHM_GROUPKEY) -
and the port is opened (WPAHM_AUTHORIZED). Any other frame's number,
an older message 4's among them, does nothing, so a driver calls this
after every frame the hook sent, in whatever order the radio confirms
them.

The keys wait for this rather than going in as message 4 is built:
message 4 has to leave unencrypted, and a radio that had the pairwise
key would encrypt it, which the access point can't read. That is also
why the frame is named: message 2's confirmation, late, must not let
them in.

**CONTEXT**

- Waits: no, but the hook runs inside, and may.
- Interrupts: no.
- Locks: none taken; the hook is called with whatever the caller
  holds.
- Process: a task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

"Gone over the air" is the radio's transmit status for the frame. A
driver whose radio says nothing calls this when the frame has left
the host, and hopes. 1.0 took no `frame`: nothing was built against
it before 1.1.

**BUGS**

None known.

**SEE ALSO**

`HandshakeFrame`, `HandshakeStatus`

**EXAMPLES**

```zig
// The radio's status for the EAPOL frame the hook sent as `number`:
if (handshake) |each| wb.HandshakeSent(each, number);
```

## HandshakeStatus

Answers where a key handshake stands.

**SYNOPSIS**

```zig
fn HandshakeStatus(base: *WPABase, handshake: *wpa.Handshake) u32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `handshake`: from CreateHandshake.

**RESULT**

`WPAHS_WAITING` before message 1; `WPAHS_RUNNING` from message 1
until the keys are handed over; `WPAHS_DONE` after.

**BEHAVIOR**

A radio that drops frames of its own while a handshake runs - roaming,
power save - asks this. Once done, a handshake stays done: a message 1
the access point sends later, for a new pairwise key, is answered with
the port left open.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`HandshakeFrame`, `HandshakeSent`

**EXAMPLES**

```zig
const joined = wb.HandshakeStatus(handshake) == sdk.wpa.WPAHS_DONE;
```

## ParseSecurity

Reads what an RSN or WPA element offers.

**SYNOPSIS**

```zig
fn ParseSecurity(base: *WPABase, element: [*]const u8, security: *wpa.Security) bool
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `element`: the element from its id on - an RSN element (48), or a
  vendor element (221) of 00-50-F2 type 1 - as a beacon or probe
  response carries it; its length is its second byte.
- `security`: where the answer goes.

**RESULT**

True with `security` filled in; false for an element of another kind,
or one whose fields run past its length or make no sense.

**BEHAVIOR**

A field the element leaves out has the default IEEE 802.11 gives it:
for RSN, CCMP for both ciphers, 802.1X, and AES-128-CMAC for protected
management frames; for WPA, TKIP and 802.1X.
The pairwise ciphers and key managements are all those offered, as
bits; the group cipher is one bit.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

`group_management` since 1.1.

**BUGS**

None known.

**SEE ALSO**

`StationElement`

**EXAMPLES**

```zig
var security: sdk.wpa.Security = .{};
const psk = wb.ParseSecurity(rsn.ptr, &security) and security.managements & sdk.wpa.WPA_AKM_PSK != 0;
```

## PassphraseKey

Makes a WPA2-Personal network's key from its passphrase and name.

**SYNOPSIS**

```zig
fn PassphraseKey(base: *WPABase, passphrase: [*:0]const u8, ssid: [*]const u8, ssid_length: u32, key: *[32]u8) bool
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `passphrase`: 8 to 63 characters, or the key itself as 64 hex
  digits (either case).
- `ssid`: the network's name, `ssid_length` bytes (1 to 32), as its
  beacons carry it.
- `key`: where the key goes: `WPA_KEY_BYTES` bytes.

**RESULT**

True with the key in `key`. False - `key` then undefined - for a
passphrase or name out of bounds, 64 characters that are not all hex
digits, or no crypto.library.

**BEHAVIOR**

The key is PBKDF2 with HMAC-SHA1 over the passphrase, salted with the
network's name, 4096 rounds, 32 bytes (IEEE 802.11-2020, J.4). That is
8192 hashes: a driver makes it once for a network and passphrase and
keeps it, rather than for every join.

**CONTEXT**

- Waits: yes - for crypto.library, and the first call opens it.
- Interrupts: no.
- Locks: the base's, while the first call opens the libraries; the
  caller holds no spinlock.
- Process: the first call opens crypto.library from LIBS:, which needs
  a process unless crypto.library is already loaded.

**OWNERSHIP**

Nothing is allocated. The key is the caller's, and a secret: it wipes
it when it is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateHandshake`

**EXAMPLES**

```zig
var key: [sdk.wpa.WPA_KEY_BYTES]u8 = undefined;
if (!wb.PassphraseKey(passphrase, ssid.ptr, @intCast(ssid.len), &key)) return error.BadPassphrase;
defer @memset(&key, 0);
```

## StartAuthentication

Begins SAE's authentication with the access point, or sends the frame it is at once more.

**SYNOPSIS**

```zig
fn StartAuthentication(base: *WPABase, handshake: *wpa.Handshake) bool
```

**SINCE**

1.2. LVO -52.

**INPUTS**

- `handshake`: from CreateHandshake, for a join whose station element
  has SAE.

**RESULT**

True, with a frame handed to the hook (WPAHM_AUTHENTICATE); false for
a handshake whose key management is not SAE, or whose exchange is
through or given up - nothing is sent then.

**BEHAVIOR**

The commit was made by CreateHandshake: the password element, a
random number and mask, the scalar and element they give. The first
call sends it. A later one sends the frame the exchange is at again -
the commit as it was (with the token the access point asked for, if
it did), or the confirm with its counter one up - which is what a
driver does when no answer has come for a while.

**CONTEXT**

- Waits: no, but the hook runs inside, and may.
- Interrupts: no.
- Locks: none taken; the hook is called with whatever the caller
  holds.
- Process: a task will do.

**OWNERSHIP**

The frame handed to the hook is the handshake's, valid during the
call: the driver copies it into the frame it sends.

**NOTES**

The frame's body starts at the authentication algorithm number (3);
the driver puts the management header in front, addressed to the
access point. Every authentication frame that comes back goes to
AuthenticationFrame.

**BUGS**

None known.

**SEE ALSO**

`AuthenticationFrame`, `CreateHandshake`, `StationElement`

**EXAMPLES**

```zig
for (0..3) |_| {
    if (!wb.StartAuthentication(handshake)) break;
    if (waitFor(&authenticated, 300)) break;
}
```

## StationElement

Makes the elements a station associates with, from the access point's: the RSN element, and for SAE with hash to element the RSN extension element after it.

**SYNOPSIS**

```zig
fn StationElement(base: *WPABase, element: [*]const u8, extension: ?[*]const u8, managements: u32, into: [*]u8, size: u32) u32
```

**SINCE**

1.0 (`extension` and `managements` since 1.2). LVO -28.

**INPUTS**

- `element`: the access point's RSN element from its id on, as its
  beacon or probe response carries it.
- `extension`: the access point's RSN extension element (244) from its
  id on, or null for none.
- `managements`: the key managements the driver can join with:
  WPA_AKM_PSK, and WPA_AKM_SAE for a driver that carries SAE's
  authentication frames (WPAHM_AUTHENTICATE) and installs the
  integrity group key of protected management frames.
- `into`: where the elements go, `size` bytes; `WPA_ELEMENT_MAX` is
  always enough.

**RESULT**

The length of what was written, ids and length bytes included; 0
when the network asks for what the library or the driver does not
do, or `size` is too small.

**BEHAVIOR**

The station takes CCMP for its own traffic and the access point's
cipher for the group's. Of the key managements, SAE (WPA3-Personal)
where the network offers it and `managements` has it, else the
pre-shared key (WPA2-Personal); a network in transition, offering
both, is joined with SAE by a driver that can.

With SAE the station offers protected management frames, and requires
them where the access point does; the access point's management group
cipher must then be BIP-CMAC-128. Where the access point's extension
element says hash to element (H2E), the station's says so too and
follows the RSN element: the exchange is then H2E's, else hunting and
pecking's.

With the pre-shared key the station asks for no protected management
frames, and a network that requires them is refused. So is one that
offers only TKIP, 802.1X or a WPA element - a driver knows before it
associates.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

What is written goes into the association request the radio sends,
and to CreateHandshake (WPAH_StationElement), whose message 2 repeats
it and which reads from it which key management, and whether H2E, the
join is made with.

**BUGS**

None known.

**SEE ALSO**

`ParseSecurity`, `CreateHandshake`

**EXAMPLES**

```zig
var own: [sdk.wpa.WPA_ELEMENT_MAX]u8 = undefined;
const own_length = wb.StationElement(network_rsn.ptr, null, sdk.wpa.WPA_AKM_PSK, &own, own.len);
if (own_length == 0) return error.CannotJoin;
```
