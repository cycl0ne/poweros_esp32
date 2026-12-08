// SPDX-License-Identifier: MIT
//! wpa.library's structures and constants: the security a network's
//! element offers, the station's key handshake and what it asks of its
//! driver, the tags it is made with. The calls are in `sdk.interface.wpa`.
//!
//! **What it is for.** A Wi-Fi driver whose radio leaves WPA2-Personal,
//! WPA3-Personal or OWE (an open network that still makes keys, RFC 8110)
//! to the host: the radio sends and receives the frames, and the host
//! runs SAE's authentication (WPA3) or OWE's key exchange, derives the
//! keys, answers the access point's EAPOL-Key frames and hands the keys
//! back to the radio. The library does the host's part; the driver
//! carries frames and installs keys.
//!
//! **A join, in order:**
//!
//! 1. `StationElement`: the elements the station associates with, made
//!    from the access point's - CCMP for its traffic, the access point's
//!    cipher for the group's, and SAE where the network offers it and the
//!    driver says it can carry it (with protected management frames, and
//!    H2E's RSN extension element where the access point has H2E), then
//!    OWE, else the pre-shared key.
//! 2. With the pre-shared key, `PassphraseKey`: the network's key, from
//!    its passphrase and name. PBKDF2's rounds take a while; a driver
//!    keeps the key and makes it again only for another network or
//!    passphrase. SAE makes its own key from the passphrase.
//! 3. `CreateHandshake`, with both sides' elements, both addresses, the
//!    key (or, for SAE, the passphrase and the network's name; for OWE
//!    nothing) and the driver's hook.
//! 4. The radio authenticates. For SAE, `StartAuthentication` sends the
//!    commit through the hook (WPAHM_AUTHENTICATE), every authentication
//!    frame from the access point goes to `AuthenticationFrame`, and once
//!    the exchange is through the hook is told (WPAHM_AUTHENTICATED); a
//!    driver with no answer for a while calls `StartAuthentication` again,
//!    which sends the frame the exchange is at once more. Without SAE the
//!    radio authenticates with the open system on its own.
//! 5. The radio associates, with the station's elements and
//!    `AssociationElements`' after them (OWE's public key), and hands the
//!    response's elements to `AssociationResponse` (OWE's key is made
//!    from the access point's); every EAPOL frame from the access point
//!    goes to `HandshakeFrame`. The hook is asked to send the replies.
//! 6. `HandshakeSent` with each reply's number once it has gone over the
//!    air. After message 4's the hook is handed the pairwise key, the
//!    group key - and, with protected management frames, the integrity
//!    group key - and told the port may open (`WPAHM_AUTHORIZED`).
//! 7. A group rekey later comes the same way: a frame in, the group keys
//!    out through the hook, a reply sent.
//! 8. `DeleteHandshake` when the station leaves.

const utility = @import("../utility/utility.zig");

/// The library's name, for OpenLibrary.
pub const WPANAME = "wpa.library";

/// The network's key - the pairwise master key - in bytes.
pub const WPA_KEY_BYTES = 32;
/// A passphrase: 8 to 63 characters, or the key itself in 64 hex digits.
pub const WPA_PASSPHRASE_MIN = 8;
pub const WPA_PASSPHRASE_MAX = 64;
/// The most StationElement makes: the RSN element and the RSN extension
/// element after it.
pub const WPA_ELEMENT_MAX = 25;
/// The longest passphrase identifier SAE takes (WPAH_PasswordId).
pub const WPA_IDENTIFIER_MAX = 32;
/// The most AssociationElements makes: OWE's Diffie-Hellman parameter
/// element on group 19 (since 1.3).
pub const WPA_ASSOCIATION_MAX = 37;

/// A key handshake: what CreateHandshake makes. Only wpa.library knows
/// what is in it.
pub const Handshake = opaque {};

// --- what an element offers ---------------------------------------------------

/// The element's protocol: RSN (WPA2, WPA3) or the older WPA.
pub const WPA_PROTO_WPA: u32 = 1 << 0;
pub const WPA_PROTO_RSN: u32 = 1 << 1;

/// Ciphers, as bits.
pub const WPA_CIPHER_NONE: u32 = 1 << 0;
pub const WPA_CIPHER_TKIP: u32 = 1 << 1;
pub const WPA_CIPHER_CCMP: u32 = 1 << 3;
pub const WPA_CIPHER_AES_128_CMAC: u32 = 1 << 5;
pub const WPA_CIPHER_WEP40: u32 = 1 << 7;
pub const WPA_CIPHER_WEP104: u32 = 1 << 8;
pub const WPA_CIPHER_GCMP: u32 = 1 << 11;
pub const WPA_CIPHER_GCMP_256: u32 = 1 << 12;
pub const WPA_CIPHER_BIP_GMAC_128: u32 = 1 << 13;
pub const WPA_CIPHER_BIP_GMAC_256: u32 = 1 << 14;
pub const WPA_CIPHER_GTK_NOT_USED: u32 = 1 << 15;

/// Key managements - how a station proves it may join - as bits.
pub const WPA_AKM_IEEE8021X: u32 = 1 << 0;
pub const WPA_AKM_PSK: u32 = 1 << 1;
pub const WPA_AKM_WPA_NONE: u32 = 1 << 4;
pub const WPA_AKM_FT_IEEE8021X: u32 = 1 << 5;
pub const WPA_AKM_FT_PSK: u32 = 1 << 6;
pub const WPA_AKM_IEEE8021X_SHA256: u32 = 1 << 7;
pub const WPA_AKM_PSK_SHA256: u32 = 1 << 8;
pub const WPA_AKM_SAE: u32 = 1 << 10;
pub const WPA_AKM_FT_SAE: u32 = 1 << 11;
pub const WPA_AKM_CCKM: u32 = 1 << 14;
pub const WPA_AKM_SUITE_B: u32 = 1 << 16;
pub const WPA_AKM_SUITE_B_192: u32 = 1 << 17;
pub const WPA_AKM_OWE: u32 = 1 << 22;
pub const WPA_AKM_DPP: u32 = 1 << 23;
pub const WPA_AKM_FT_IEEE8021X_SHA384: u32 = 1 << 24;
pub const WPA_AKM_SAE_EXT_KEY: u32 = 1 << 26;

/// What an RSN or WPA element offers, as ParseSecurity reads it.
pub const Security = extern struct {
    /// WPA_PROTO_*.
    protocol: u32 = 0,
    /// The ciphers for the station's own traffic, WPA_CIPHER_* bits.
    pairwise: u32 = 0,
    /// The cipher for the group's traffic, one WPA_CIPHER_* bit.
    group: u32 = 0,
    /// WPA_AKM_* bits.
    managements: u32 = 0,
    /// The element's RSN capabilities word.
    capabilities: u32 = 0,
    /// The cipher for protected management frames' group traffic, one
    /// WPA_CIPHER_* bit (an RSN element's default, AES-128-CMAC, when it
    /// names none; 0 for a WPA element).
    group_management: u32 = 0,
};

// --- the handshake's hook -----------------------------------------------------

/// What the handshake asks of its driver, in a HandshakeMessage's `kind`.
///
/// - WPAHM_SEND: send the Ethernet frame in `data` (`length` bytes) to the
///   access point, unencrypted unless a pairwise key is in, and call
///   HandshakeSent with its `number` once it has gone over the air.
/// - WPAHM_PAIRWISEKEY: install `data` (`length` bytes, `cipher`) as the
///   key for the station's own traffic with the access point.
/// - WPAHM_GROUPKEY: install `data` (`length` bytes, `cipher`) as the
///   group's key number `index`, its receive counter starting at `rsc`.
/// - WPAHM_AUTHORIZED: the keys are in: open the port for the station's
///   traffic.
/// - WPAHM_LEAVE: the handshake gives up: leave the network, with
///   `reason` - or, while SAE's exchange runs, give the join up, `reason`
///   being the status the exchange failed with.
/// - WPAHM_AUTHENTICATE: send an authentication frame to the access point
///   whose body - from the authentication algorithm number on - is `data`
///   (`length` bytes). SAE's commit and confirm (since 1.2).
/// - WPAHM_AUTHENTICATED: SAE's exchange is through: associate now (since
///   1.2).
pub const WPAHM_SEND: u32 = 1;
pub const WPAHM_PAIRWISEKEY: u32 = 2;
pub const WPAHM_GROUPKEY: u32 = 3;
pub const WPAHM_AUTHORIZED: u32 = 4;
pub const WPAHM_LEAVE: u32 = 5;
pub const WPAHM_AUTHENTICATE: u32 = 6;
pub const WPAHM_AUTHENTICATED: u32 = 7;

/// The message the handshake's hook is called with; the object is the
/// Handshake. Valid only during the call: a driver copies what it keeps.
pub const HandshakeMessage = extern struct {
    /// WPAHM_*.
    kind: u32 = 0,
    /// The frame or the key.
    data: ?[*]const u8 = null,
    length: u32 = 0,
    /// The group key's number: 1 to 3 for the group's traffic, 4 or 5 for
    /// the integrity group key of protected management frames.
    index: u32 = 0,
    /// The key's cipher: WPA_CIPHER_CCMP, WPA_CIPHER_TKIP for a group key
    /// of 32 bytes, or WPA_CIPHER_AES_128_CMAC for the integrity group key
    /// (BIP-CMAC-128).
    cipher: u32 = 0,
    /// The group key's receive sequence counter - the integrity group
    /// key's packet number - low byte first: six bytes, the rest zero.
    rsc: [8]u8 = @splat(0),
    /// The access point marked the group key to send with as well. A
    /// station with a pairwise key sends with that, never with this.
    transmit: u32 = 0,
    /// WPAHM_LEAVE's reason code: 1 unspecified, 17 the access point's
    /// element in message 3 differs from its beacon's.
    reason: u32 = 0,
    /// WPAHM_SEND: the frame's number, counted from 1 for the handshake's
    /// life, which HandshakeSent is given once the frame has gone.
    number: u32 = 0,
};

/// What HandshakeStatus answers.
pub const WPAHS_WAITING: u32 = 0;
/// Message 1 answered: the pairwise key is made, the port still closed.
pub const WPAHS_RUNNING: u32 = 1;
/// The keys are handed over and the port may open.
pub const WPAHS_DONE: u32 = 2;

// --- tags ---------------------------------------------------------------------

pub const WPAH_Dummy = utility.TAG_USER + 0x60700;
/// `*const [WPA_KEY_BYTES]u8`: the network's key (PassphraseKey).
/// Required for the pre-shared key.
pub const WPAH_Key = WPAH_Dummy + 0x01;
/// `*const [6]u8`: the access point's address. Required.
pub const WPAH_Authenticator = WPAH_Dummy + 0x02;
/// `*const [6]u8`: the station's own address. Required.
pub const WPAH_Supplicant = WPAH_Dummy + 0x03;
/// `[*]const u8`: the elements the station associates with, as
/// StationElement made them: the RSN element from its id on, and the RSN
/// extension element straight after it where there is one. Required.
pub const WPAH_StationElement = WPAH_Dummy + 0x04;
/// `[*]const u8`: the access point's element, from its beacon or probe
/// response, from its id on. Message 3 must repeat it. Required.
pub const WPAH_NetworkElement = WPAH_Dummy + 0x05;
/// `*utility.Hook`: what the handshake asks its driver through
/// (WPAHM_*). Required.
pub const WPAH_Hook = WPAH_Dummy + 0x06;
/// `[*:0]const u8`: the passphrase, as the user gave it. Required for
/// SAE (since 1.2).
pub const WPAH_Password = WPAH_Dummy + 0x07;
/// `[*]const u8` and `u32`: the network's name and its length. Required
/// for SAE (since 1.2).
pub const WPAH_Ssid = WPAH_Dummy + 0x08;
pub const WPAH_SsidLength = WPAH_Dummy + 0x09;
/// `[*:0]const u8`: the identifier the passphrase goes by, for a network
/// with several, up to WPA_IDENTIFIER_MAX bytes. SAE only; none by
/// default (since 1.2).
pub const WPAH_PasswordId = WPAH_Dummy + 0x0A;
/// `[*]const u8`: the access point's RSN extension element (244), from
/// its beacon or probe response, from its id on. Message 3 must repeat
/// it. None by default (since 1.2).
pub const WPAH_NetworkExtension = WPAH_Dummy + 0x0B;
