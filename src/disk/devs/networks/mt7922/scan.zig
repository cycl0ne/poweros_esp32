// SPDX-License-Identifier: MIT
//! A scan: the channels the radio may use, the request that has the
//! firmware go over them, and the networks the frames it hears are.
//!
//! **The channels** are the ones every country allows to be listened
//! on: 2.4 GHz 1 to 13 and the 5 GHz ones from 36 to 165. The device
//! sends only where every country lets a station send unasked - 2.4 GHz
//! 1 to 11 - and the firmware only listens on the rest (`NO_IR`) and
//! keeps off those that radar has a claim on until a network is heard
//! there (`RADAR`). **6 GHz's** 59 channels of 20 MHz - 1 to 233, every
//! fourth, a bit each in a `u64` by their place - are the radio's once
//! the country's rules open them (country.zig), and are only listened
//! on too. A scan listens on the preferred ones there (`six_psc`, every
//! fourth: 5, 21, 37 ... 229) and on those that the 2.4 and 5 GHz
//! access points' reduced neighbour reports name (`six_named`): every
//! 6 GHz access point beacons on one of the first or is named in the
//! second.
//!
//! **The request** (`request`) names the channels - 2.4 and 5 GHz's
//! (`firstChannels`) or 6 GHz's (`sixChannels`), never both - and asks
//! for any network, or for the one named, which finds a network that
//! keeps its name out of its beacons. The firmware goes from channel to
//! channel by itself, sends its probe requests where it may - the
//! station's rates in them - and says with its scan-done event when it
//! has been everywhere. A request for 6 GHz channels only listens, for
//! any network: a channel probed there is left after `min_dwell_ms`
//! with nothing heard, before an access point's beacon is sure to have
//! come, and one listened on is kept for `dwell_ms`.
//!
//! **How long on a channel**: up to `dwell_ms`, a beacon interval
//! (102.4 ms) and the time the channel change takes, so that a channel
//! only listened on hears every access point's beacon at least once; a
//! channel probed with nothing heard after `min_dwell_ms` is left early.
//! The firmware's own times listen on a channel for about 70 ms, which
//! misses an access point there in about every third scan.
//!
//! **What it hears** comes in on the data ring like any frame: a beacon
//! or a probe response is a network (`network`) - its name, its access
//! point, its band and channel (the one the access point names, since a
//! 2.4 GHz frame is heard on the channels beside its own too; a 6 GHz
//! one names it in its HE operation), how strong, the country it says
//! it is in, the 6 GHz channels its neighbour report names, and
//! the RSN element whole, which says how it is protected and which
//! joining it needs - and what a join asks of it: its rates, its HT
//! capabilities, its HE capabilities and operation, on 6 GHz its HE 6 GHz
//! band capabilities and the power its operation says it sends at,
//! whether it does QoS, how often it beacons. `Heard` keeps each access
//! point once, at the strongest it was heard, and picks a network's best
//! for a join among those on the bands asked for: the strongest, one on
//! 5 or 6 GHz counted `fast_bonus_db` stronger while it is heard well -
//! they are the faster bands, and the ones a network on several steers
//! its stations to.

const sdk = @import("sdk");
const wireless = sdk.devices.wireless;
const wpa = sdk.wpa;
const WPABase = sdk.interface.wpa.WPABase;
const mcu = @import("mcu.zig");
const rxd = @import("rxd.zig");

/// The bands, as the firmware's channel lists number them.
pub const BAND_2G4: u8 = 1;
pub const BAND_5G: u8 = 2;
pub const BAND_6G: u8 = 3;

/// A channel's restrictions, as the firmware's channel domain takes them.
pub const NO_IR: u32 = 1 << 1;
pub const RADAR: u32 = 1 << 3;

pub const Channel = struct { band: u8, number: u8, flags: u32 };

pub const channels = blk: {
    var list: [13 + 25]Channel = undefined;
    var count: usize = 0;
    for (1..14) |number| {
        list[count] = .{ .band = BAND_2G4, .number = number, .flags = if (number > 11) NO_IR else 0 };
        count += 1;
    }
    for ([_]u8{ 36, 40, 44, 48 }) |number| {
        list[count] = .{ .band = BAND_5G, .number = number, .flags = NO_IR };
        count += 1;
    }
    for ([_]u8{ 52, 56, 60, 64, 100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140, 144 }) |number| {
        list[count] = .{ .band = BAND_5G, .number = number, .flags = NO_IR | RADAR };
        count += 1;
    }
    for ([_]u8{ 149, 153, 157, 161, 165 }) |number| {
        list[count] = .{ .band = BAND_5G, .number = number, .flags = NO_IR };
        count += 1;
    }
    break :blk list;
};

/// How many of `channels` are on 2.4 GHz.
pub const channels_2g4 = 13;

/// 6 GHz's channels of 20 MHz: 1 to 233, every fourth.
pub const six_count = 59;

/// The 6 GHz channel at `index`.
pub fn sixChannel(index: usize) u8 {
    return @intCast(1 + 4 * index);
}

/// The place of the 6 GHz channel `number`; null for a number that is
/// not one of 20 MHz.
pub fn sixIndex(number: u8) ?u6 {
    if (number == 0 or number > 233 or (number - 1) % 4 != 0) return null;
    return @intCast((number - 1) / 4);
}

/// The preferred scanning channels: 5, 21, 37 ... 229.
pub const six_psc: u64 = blk: {
    var bits: u64 = 0;
    var index = 1;
    while (index < six_count) : (index += 4) bits |= 1 << index;
    break :blk bits;
};

/// The most channels a request names.
pub const scan_max = 2 * listed_max;

/// A scan's first pass: 2.4 GHz's channels, and 5 GHz's on a card that
/// has them.
pub fn firstChannels(has_5g: bool) []const Channel {
    return channels[0..if (has_5g) channels.len else channels_2g4];
}

/// The 6 GHz channels of `six`, in `into`.
pub fn sixChannels(into: *[six_count]Channel, six: u64) []const Channel {
    var count: usize = 0;
    for (0..six_count) |index| {
        if (six & (@as(u64, 1) << @intCast(index)) == 0) continue;
        into[count] = .{ .band = BAND_6G, .number = sixChannel(index), .flags = NO_IR };
        count += 1;
    }
    return into[0..count];
}

/// START_HW_SCAN's request.
pub const request_bytes = 1186;
const REQ_SEQ = 0;
const REQ_SCAN_TYPE = 2;
const REQ_SSID_TYPE = 3;
const REQ_SSIDS_NUM = 4;
const REQ_PROBE_REQ_NUM = 5;
const REQ_SCAN_FUNC = 6;
const REQ_VERSION = 7;
const REQ_SSIDS = 8;
const REQ_DWELL = 154;
const REQ_TIMEOUT = 156;
const REQ_CHANNEL_TYPE = 158;
const REQ_CHANNELS_NUM = 159;
const REQ_CHANNELS = 160;
const REQ_IES_LEN = 224;
const REQ_IES = 226;
const REQ_EXT_CHANNELS_NUM = 826;
const REQ_MIN_DWELL = 828;
const REQ_EXT_CHANNELS = 830;
const REQ_BSSID = 1110;
const REQ_SSID_TYPE_EXT = 1185;

const SCAN_PASSIVE = 0;
const SCAN_ACTIVE = 1;
const SSID_WILDCARD = 1 << 0;
const SSID_SPECIFIED = 1 << 2;
const SCAN_FUNC_SPLIT = 1 << 5;
const CHANNELS_LISTED = 4;
const listed_max = 32;

/// The longest and the shortest time on a channel, in milliseconds.
const dwell_ms = 110;
const min_dwell_ms = 40;

/// What the probe requests carry after the name: the rates the station
/// speaks, the first eight, then the rest.
const probe_elements = [_]u8{ 1, 8, 0x02, 0x04, 0x0b, 0x16, 0x0c, 0x12, 0x18, 0x24, 50, 4, 0x30, 0x48, 0x60, 0x6c };

/// The request for a scan numbered `seq` of the channels `list` (at
/// most `scan_max`, 2.4 and 5 GHz's or 6 GHz's), for any network, or
/// for the one called `ssid` too; 6 GHz's only listened on, for any.
pub fn request(into: *[request_bytes]u8, seq: u8, list: []const Channel, ssid: []const u8) void {
    @memset(into, 0);
    const listen = list.len != 0 and list[0].band == BAND_6G;
    into[REQ_SEQ] = seq & 0x7f;
    into[REQ_SCAN_TYPE] = if (listen) SCAN_PASSIVE else SCAN_ACTIVE;
    into[REQ_PROBE_REQ_NUM] = if (listen) 0 else 2;
    into[REQ_SCAN_FUNC] = SCAN_FUNC_SPLIT;
    into[REQ_VERSION] = 1;
    if (ssid.len != 0 and !listen) {
        into[REQ_SSID_TYPE] = SSID_SPECIFIED;
        into[REQ_SSIDS_NUM] = 1;
        mcu.put32(into, REQ_SSIDS, @intCast(ssid.len));
        @memcpy(into[REQ_SSIDS + 4 ..][0..ssid.len], ssid);
    } else {
        into[REQ_SSID_TYPE] = SSID_WILDCARD;
    }
    const count = list.len;
    into[REQ_CHANNEL_TYPE] = CHANNELS_LISTED;
    into[REQ_CHANNELS_NUM] = @intCast(@min(count, listed_max));
    into[REQ_EXT_CHANNELS_NUM] = @intCast(count -| listed_max);
    for (list, 0..) |channel, index| {
        const at = if (index < listed_max) REQ_CHANNELS + index * 2 else REQ_EXT_CHANNELS + (index - listed_max) * 2;
        into[at] = channel.band;
        into[at + 1] = channel.number;
    }
    mcu.put16(into, REQ_DWELL, dwell_ms);
    mcu.put16(into, REQ_MIN_DWELL, min_dwell_ms);
    mcu.put16(into, REQ_TIMEOUT, @intCast(count * dwell_ms));
    mcu.put16(into, REQ_IES_LEN, probe_elements.len);
    @memcpy(into[REQ_IES..][0..probe_elements.len], &probe_elements);
    @memset(into[REQ_BSSID..][0..6], 0xff);
}

pub const ssid_max = 32;
pub const rsn_max = 64;
pub const rsnxe_max = 16;
pub const rates_max = 16;
pub const ht_cap_bytes = 26;
/// An HE capabilities element's body after its extension number, as far
/// as it is kept: the MAC and PHY capabilities and the MCS maps for up to
/// 80, 160 and 80+80 MHz. The PPE thresholds after them are not kept.
pub const he_cap_max = 6 + 11 + 12;
/// The HE operation element's start: its parameters (with the BSS colour
/// in their fourth byte) and the HE MCS every station must have.
pub const he_oper_bytes = 6;

/// A network a scan heard.
pub const Network = struct {
    ssid: [ssid_max]u8 = @splat(0),
    ssid_len: u8 = 0,
    bssid: [6]u8 = @splat(0),
    band: u8 = BAND_2G4,
    channel: u8 = 0,
    signal: i8 = 0,
    /// The country its Country element names, and how the country uses
    /// its radio there ('I' indoors, 'O' outdoors, else either); zero for
    /// none.
    country: [2]u8 = @splat(0),
    country_env: u8 = 0,
    /// The 6 GHz channels its reduced neighbour report names access
    /// points on, a bit each.
    six_named: u64 = 0,
    /// The capability's privacy bit: it is protected somehow.
    privacy: bool = false,
    /// A WPA element (the older, vendor's one) beside the RSN one.
    wpa: bool = false,
    /// Its RSN element, whole (id and length too); empty for none.
    rsn: [rsn_max]u8 = @splat(0),
    rsn_len: u8 = 0,
    /// Its RSN extension element, whole; empty for none. Its H2E bit says
    /// how SAE's password element is made.
    rsnxe: [rsnxe_max]u8 = @splat(0),
    rsnxe_len: u8 = 0,
    /// Its capability field, how often it beacons (in units of 1024 us)
    /// and every how many beacons it sends what it kept for sleepers (0
    /// until a beacon says).
    capability: u16 = 0,
    beacon_interval: u16 = 0,
    dtim: u8 = 0,
    /// Its rates, as its elements give them: 500 kbit/s steps, the top bit
    /// set on those every station must have.
    rates: [rates_max]u8 = @splat(0),
    rates_len: u8 = 0,
    /// Its HT capabilities element's body, if it does HT.
    ht_cap: [ht_cap_bytes]u8 = @splat(0),
    ht: bool = false,
    /// It does QoS (a WMM element).
    wmm: bool = false,
    /// Its HE capabilities element's body after the extension number;
    /// empty for none.
    he_cap: [he_cap_max]u8 = @splat(0),
    he_cap_len: u8 = 0,
    /// The start of its HE operation element's body, if it sends one.
    he_oper: [he_oper_bytes]u8 = @splat(0),
    he_oper_seen: bool = false,
    /// Its HE 6 GHz band capabilities, on 6 GHz, where it sends no HT
    /// capabilities: the spacing and the largest aggregate it takes, its
    /// streams' power save; 0 for none.
    six_cap: u16 = 0,
    /// How its 6 GHz operation says it may send - the regulatory info: 0
    /// low power indoors, 1 standard power, 2 very low power, ... - null
    /// where it says nothing.
    six_power: ?u8 = null,

    pub fn name(heard: *const Network) []const u8 {
        return heard.ssid[0..heard.ssid_len];
    }

    /// Whether it is on 2.4 GHz: DSSS's rates beside OFDM's, the short
    /// preamble and slot. On 5 and 6 GHz, OFDM's rates alone.
    pub fn onTwo(heard: *const Network) bool {
        return heard.band == BAND_2G4;
    }

    /// Whether it does HE: both its HE elements were heard.
    pub fn doesHe(heard: *const Network) bool {
        return heard.he_cap_len != 0 and heard.he_oper_seen;
    }

    /// Whether it is on one of `bands` (S2BANDF_*; 0 for any).
    pub fn onBands(heard: *const Network, bands: u32) bool {
        return bands == 0 or bands & heard.bandFlag() != 0;
    }

    /// Its band as S2INFO_Bands gives it: one S2BANDF_* bit.
    pub fn bandFlag(heard: *const Network) u32 {
        return switch (heard.band) {
            BAND_6G => wireless.S2BANDF_6GHZ,
            BAND_5G => wireless.S2BANDF_5GHZ,
            else => wireless.S2BANDF_2GHZ,
        };
    }

    pub fn rateList(heard: *const Network) []const u8 {
        return heard.rates[0..heard.rates_len];
    }

    /// What its RSN element offers, as wpa.library reads it; null for a
    /// network without one, or without the library.
    pub fn security(heard: *const Network, wb: ?*WPABase) ?wpa.Security {
        const library = wb orelse return null;
        if (heard.rsn_len == 0) return null;
        var offered: wpa.Security = .{};
        if (!library.ParseSecurity(&heard.rsn, &offered)) return null;
        return offered;
    }

    /// How a station proves it may join (`wireless.S2AUTH_*`).
    pub fn authMode(heard: *const Network, wb: ?*WPABase) u32 {
        const offered = heard.security(wb) orelse {
            if (heard.rsn_len != 0) return wireless.S2AUTH_OTHER;
            if (heard.wpa) return wireless.S2AUTH_WPA_PSK;
            return if (heard.privacy) wireless.S2AUTH_WEP else wireless.S2AUTH_OPEN;
        };
        const psk = offered.managements & (wpa.WPA_AKM_PSK | wpa.WPA_AKM_PSK_SHA256 | wpa.WPA_AKM_FT_PSK) != 0;
        const sae = offered.managements & (wpa.WPA_AKM_SAE | wpa.WPA_AKM_FT_SAE) != 0;
        if (psk and sae) return wireless.S2AUTH_WPA2_WPA3_PSK;
        if (sae) return wireless.S2AUTH_WPA3_PSK;
        if (psk) return if (heard.wpa) wireless.S2AUTH_WPA_WPA2_PSK else wireless.S2AUTH_WPA2_PSK;
        if (offered.managements & wpa.WPA_AKM_OWE != 0) return wireless.S2AUTH_OWE;
        if (offered.managements & (wpa.WPA_AKM_IEEE8021X | wpa.WPA_AKM_IEEE8021X_SHA256 | wpa.WPA_AKM_FT_IEEE8021X) != 0) return wireless.S2AUTH_ENTERPRISE;
        return wireless.S2AUTH_OTHER;
    }

    /// The cipher for its traffic (`wireless.S2ENC_*`).
    pub fn encryption(heard: *const Network, wb: ?*WPABase) u32 {
        if (heard.security(wb)) |offered| {
            if (offered.pairwise & wpa.WPA_CIPHER_CCMP != 0) return wireless.S2ENC_CCMP;
            if (offered.pairwise & wpa.WPA_CIPHER_TKIP != 0) return wireless.S2ENC_TKIP;
        }
        if (heard.rsn_len != 0) return wireless.S2ENC_CCMP;
        if (heard.wpa) return wireless.S2ENC_TKIP;
        return if (heard.privacy) wireless.S2ENC_WEP else wireless.S2ENC_NONE;
    }
};

/// The frame's kinds a network is read from.
const FC_BEACON = 0x80;
const FC_PROBE_RESPONSE = 0x50;
const header_bytes = 24;
const BSSID = 16;
const BEACON_INTERVAL = 32;
const CAPABILITY = 34;
const ELEMENTS = 36;
const CAPABILITY_PRIVACY: u16 = 0x0010;

const EID_SSID = 0;
const EID_RATES = 1;
const EID_DS_PARAMETERS = 3;
const EID_TIM = 5;
const EID_COUNTRY = 7;
const EID_HT_CAPABILITIES = 45;
const EID_RSN = 48;
const EID_EXTENDED_RATES = 50;
const EID_HT_OPERATION = 61;
const EID_RNR = 201;
const EID_VENDOR = 221;
const EID_RSNXE = 244;
/// An element whose first byte numbers it among the extension elements.
const EID_EXTENSION = 255;
const EXT_HE_CAPABILITIES = 35;
const EXT_HE_OPERATION = 36;
const EXT_HE_6GHZ_CAPABILITIES = 59;
/// The regulatory info in a 6 GHz operation's control byte.
const SIX_CONTROL_REGULATORY: u8 = 0x78;
/// The shortest HE capabilities body: MAC and PHY capabilities and the
/// MCS maps for up to 80 MHz.
const he_cap_least = 6 + 11 + 4;
/// The HE operation's parameters: what follows its start - the VHT
/// operation, the co-hosted BSS, the 6 GHz operation (its primary
/// channel first).
const HE_OPER_VHT_INFO: u32 = 1 << 14;
const HE_OPER_CO_HOSTED: u32 = 1 << 15;
const HE_OPER_6GHZ_INFO: u32 = 1 << 17;
/// The operating classes of 6 GHz, in a reduced neighbour report.
const class_6ghz_first = 131;
const class_6ghz_last = 137;

/// The fastest rate there is without HT, in 500 kbit/s steps: a larger
/// value in a rates element is no rate but a feature the network asks for.
const rate_highest = 108;

/// The network a received frame is: null when it is not a beacon or a
/// probe response.
pub fn network(received: rxd.Received) ?Network {
    if (received.translated) return null;
    const frame = received.frame;
    if (frame.len < ELEMENTS) return null;
    if (frame[0] != FC_BEACON and frame[0] != FC_PROBE_RESPONSE) return null;
    var found = Network{
        .band = if (received.six_ghz) BAND_6G else if (received.channel > 14) BAND_5G else BAND_2G4,
        .channel = received.channel,
        .signal = received.signal,
    };
    @memcpy(&found.bssid, frame[BSSID..][0..6]);
    found.beacon_interval = mcu.get16(frame, BEACON_INTERVAL);
    found.capability = mcu.get16(frame, CAPABILITY);
    found.privacy = found.capability & CAPABILITY_PRIVACY != 0;
    const named_channel = readElements(&found, frame[ELEMENTS..]);
    if (named_channel != 0) found.channel = named_channel;
    return found;
}

/// A frame's elements read into `found`: its name, rates, HT, HE and
/// QoS, how it is protected (the RSN element and its extension), its
/// country, the 6 GHz channels it names. The channel the elements name,
/// 0 for none. Rates are added to those `found` holds.
pub fn readElements(found: *Network, elements: []const u8) u8 {
    var named_channel: u8 = 0;
    var at: usize = 0;
    while (at + 2 <= elements.len) {
        const element = elements[at];
        const size = elements[at + 1];
        if (at + 2 + size > elements.len) break;
        const body = elements[at + 2 ..][0..size];
        switch (element) {
            EID_SSID => if (size <= ssid_max) {
                @memcpy(found.ssid[0..size], body);
                found.ssid_len = size;
            },
            EID_RATES, EID_EXTENDED_RATES => for (body) |rate| {
                if (rate & 0x7f > rate_highest or found.rates_len == rates_max) continue;
                found.rates[found.rates_len] = rate;
                found.rates_len += 1;
            },
            EID_DS_PARAMETERS => if (size == 1) {
                named_channel = body[0];
            },
            EID_TIM => if (size >= 2) {
                found.dtim = body[1];
            },
            EID_COUNTRY => if (size >= 3) {
                found.country = body[0..2].*;
                found.country_env = body[2];
            },
            EID_RNR => found.six_named |= sixNamed(body),
            EID_HT_CAPABILITIES => if (size >= ht_cap_bytes) {
                @memcpy(&found.ht_cap, body[0..ht_cap_bytes]);
                found.ht = true;
            },
            EID_HT_OPERATION => if (size >= 1 and named_channel == 0) {
                named_channel = body[0];
            },
            EID_RSN => if (size + 2 <= rsn_max) {
                @memcpy(found.rsn[0 .. size + 2], elements[at..][0 .. size + 2]);
                found.rsn_len = size + 2;
            },
            EID_RSNXE => if (size + 2 <= rsnxe_max) {
                @memcpy(found.rsnxe[0 .. size + 2], elements[at..][0 .. size + 2]);
                found.rsnxe_len = size + 2;
            },
            EID_EXTENSION => if (size >= 1) switch (body[0]) {
                EXT_HE_CAPABILITIES => if (size - 1 >= he_cap_least) {
                    const kept = @min(size - 1, he_cap_max);
                    @memcpy(found.he_cap[0..kept], body[1..][0..kept]);
                    found.he_cap_len = @intCast(kept);
                },
                EXT_HE_OPERATION => if (size - 1 >= he_oper_bytes) {
                    @memcpy(&found.he_oper, body[1..][0..he_oper_bytes]);
                    found.he_oper_seen = true;
                    if (sixOperation(body[1..])) |six| {
                        if (named_channel == 0) named_channel = six[0];
                        found.six_power = (six[1] & SIX_CONTROL_REGULATORY) >> 3;
                    }
                },
                EXT_HE_6GHZ_CAPABILITIES => if (size - 1 >= 2) {
                    found.six_cap = mcu.get16(body, 1);
                },
                else => {},
            },
            EID_VENDOR => if (size >= 4 and body[0] == 0x00 and body[1] == 0x50 and body[2] == 0xF2) {
                switch (body[3]) {
                    1 => found.wpa = true,
                    2 => found.wmm = true,
                    else => {},
                }
            },
            else => {},
        }
        at += 2 + size;
    }
    return named_channel;
}

/// The 6 GHz operation information of an access point's HE operation
/// `oper` (after its extension number): its primary channel, its control
/// byte, its channel's centre segments and its least rate; null when it
/// has none.
fn sixOperation(oper: []const u8) ?*const [5]u8 {
    const params = @as(u32, oper[0]) | @as(u32, oper[1]) << 8 | @as(u32, oper[2]) << 16;
    if (params & HE_OPER_6GHZ_INFO == 0) return null;
    var at: usize = he_oper_bytes;
    if (params & HE_OPER_VHT_INFO != 0) at += 3;
    if (params & HE_OPER_CO_HOSTED != 0) at += 1;
    if (at + 5 > oper.len) return null;
    return oper[at..][0..5];
}

/// The 6 GHz channels a reduced neighbour report names access points on,
/// a bit each: each of its neighbour fields says how many access points
/// it holds and how long each one's information is, then the operating
/// class and the channel they share.
fn sixNamed(body: []const u8) u64 {
    var named: u64 = 0;
    var at: usize = 0;
    while (at + 4 <= body.len) {
        const header = mcu.get16(body, at);
        const class = body[at + 2];
        const number = body[at + 3];
        at += 4 + (@as(usize, (header >> 4) & 0xf) + 1) * @as(usize, header >> 8);
        if (class < class_6ghz_first or class > class_6ghz_last) continue;
        if (sixIndex(number)) |index| named |= @as(u64, 1) << index;
    }
    return named;
}

/// The networks a scan heard, each access point once - at the strongest
/// it was heard - and the 6 GHz channels their neighbour reports name.
pub const Heard = struct {
    pub const max = 64;
    networks: [max]Network = undefined,
    count: usize = 0,
    six_named: u64 = 0,

    pub fn add(heard: *Heard, found: Network) void {
        heard.six_named |= found.six_named;
        for (heard.networks[0..heard.count]) |*known| {
            if (!sameBytes(&known.bssid, &found.bssid)) continue;
            if (found.signal > known.signal or known.ssid_len == 0) {
                const before = known.*;
                known.* = found;
                // A probe response names a network its beacons keep quiet,
                // and only a beacon says its DTIM.
                if (found.ssid_len == 0) {
                    known.ssid = before.ssid;
                    known.ssid_len = before.ssid_len;
                }
                if (found.dtim == 0) known.dtim = before.dtim;
            } else if (known.dtim == 0) {
                known.dtim = found.dtim;
            }
            return;
        }
        if (heard.count == max) return;
        heard.networks[heard.count] = found;
        heard.count += 1;
    }

    pub fn list(heard: *const Heard) []const Network {
        return heard.networks[0..heard.count];
    }

    /// The strongest access point that names its country; null when none
    /// does.
    pub fn countryNamer(heard: *const Heard) ?*const Network {
        var best: ?*const Network = null;
        for (heard.list()) |*known| {
            if (!isLetter(known.country[0]) or !isLetter(known.country[1])) continue;
            if (best == null or known.signal > best.?.signal) best = known;
        }
        return best;
    }

    /// The access point of the network `name` to join, on one of `bands`
    /// (S2BANDF_*; 0 for any): the one `bssid` names, if it is that
    /// network's; else the best heard, `avoid` only when it is the
    /// network's one access point there.
    pub fn strongest(heard: *const Heard, name: []const u8, bands: u32, bssid: ?*const [6]u8, avoid: ?*const [6]u8) ?*const Network {
        var best: ?*const Network = null;
        var avoided: ?*const Network = null;
        for (heard.list()) |*known| {
            if (!sameBytes(known.name(), name) or !known.onBands(bands)) continue;
            if (bssid) |wanted| {
                if (sameBytes(&known.bssid, wanted)) return known;
                continue;
            }
            if (avoid) |shunned| {
                if (sameBytes(&known.bssid, shunned)) {
                    avoided = known;
                    continue;
                }
            }
            if (best == null or rank(known) > rank(best.?)) best = known;
        }
        return best orelse avoided;
    }

    /// How many access points of the network `name` were heard on
    /// `bands` (0 for any).
    pub fn countOf(heard: *const Heard, name: []const u8, bands: u32) u32 {
        var count: u32 = 0;
        for (heard.list()) |*known| {
            if (sameBytes(known.name(), name) and known.onBands(bands)) count += 1;
        }
        return count;
    }

    fn rank(known: *const Network) i32 {
        const bonus: i32 = if (!known.onTwo() and known.signal >= fast_well_dbm) fast_bonus_db else 0;
        return @as(i32, known.signal) + bonus;
    }
};

/// How much stronger a 5 or 6 GHz access point counts, while it is heard
/// at least this well.
const fast_bonus_db = 10;
const fast_well_dbm = -70;

fn isLetter(char: u8) bool {
    return char >= 'A' and char <= 'Z';
}

pub fn sameBytes(one: []const u8, other: []const u8) bool {
    if (one.len != other.len) return false;
    for (one, other) |byte, against| {
        if (byte != against) return false;
    }
    return true;
}

// --- tests ----------------------------------------------------------------------

const testing = @import("std").testing;

test "a beacon's elements: name, rates, channel, DTIM, HT, HE, RSN and its extension, WPA and WMM" {
    const ht = comptime ht: {
        var bytes: [2 + ht_cap_bytes]u8 = @splat(0);
        bytes[0] = EID_HT_CAPABILITIES;
        bytes[1] = ht_cap_bytes;
        bytes[2] = 0x6f;
        break :ht bytes;
    };
    const elements = [_]u8{ EID_SSID, 3, 'n', 'e', 't' } ++
        [_]u8{ EID_RATES, 3, 0x82, 0x84, 0xff } ++
        [_]u8{ EID_DS_PARAMETERS, 1, 6 } ++
        [_]u8{ EID_TIM, 4, 0, 3, 0, 0 } ++ ht ++
        [_]u8{ EID_RSN, 2, 1, 0 } ++
        [_]u8{ EID_EXTENDED_RATES, 1, 0x6c } ++
        [_]u8{ EID_VENDOR, 4, 0x00, 0x50, 0xF2, 1 } ++
        [_]u8{ EID_VENDOR, 4, 0x00, 0x50, 0xF2, 2 } ++
        [_]u8{ EID_RSNXE, 1, 0x20 } ++
        [_]u8{ EID_HT_OPERATION, 1, 11 };
    var found = Network{};
    try testing.expectEqual(@as(u8, 6), readElements(&found, &elements));
    try testing.expect(!found.doesHe());
    // HE: the capabilities kept up to the MCS maps, the operation's start.
    const he_cap = [_]u8{ EID_EXTENSION, 1 + 6 + 11 + 4 + 3, EXT_HE_CAPABILITIES, 0x01 } ++ [_]u8{0} ** 16 ++ [_]u8{ 0xfa, 0xff, 0xfa, 0xff } ++ [_]u8{ 1, 2, 3 };
    const he_oper = [_]u8{ EID_EXTENSION, 1 + 6, EXT_HE_OPERATION, 0x04, 0x00, 0x00, 0x2a, 0xfc, 0xff };
    _ = readElements(&found, &(he_cap ++ he_oper));
    try testing.expect(found.doesHe());
    try testing.expectEqual(@as(u8, 6 + 11 + 7), found.he_cap_len);
    try testing.expectEqual(@as(u8, 0x01), found.he_cap[0]);
    try testing.expectEqual(@as(u16, 0xfffa), mcu.get16(&found.he_cap, 17));
    try testing.expectEqualSlices(u8, &.{ 0x04, 0x00, 0x00, 0x2a, 0xfc, 0xff }, &found.he_oper);
    try testing.expectEqualSlices(u8, "net", found.name());
    // 0xff is a selector, not a rate.
    try testing.expectEqualSlices(u8, &.{ 0x82, 0x84, 0x6c }, found.rateList());
    try testing.expectEqual(@as(u8, 3), found.dtim);
    try testing.expect(found.ht);
    try testing.expectEqual(@as(u8, 0x6f), found.ht_cap[0]);
    try testing.expectEqualSlices(u8, &.{ EID_RSN, 2, 1, 0 }, found.rsn[0..found.rsn_len]);
    try testing.expectEqualSlices(u8, &.{ EID_RSNXE, 1, 0x20 }, found.rsnxe[0..found.rsnxe_len]);
    try testing.expect(found.wpa and found.wmm);
}

test "a scan's request: the channels listed, a beacon interval on each, the name asked for; 6 GHz's listened on" {
    var into: [request_bytes]u8 = undefined;
    const first = firstChannels(true);
    try testing.expectEqual(channels.len, first.len);
    request(&into, 0x85, first, "net");
    try testing.expectEqual(@as(u8, 5), into[REQ_SEQ]);
    try testing.expectEqual(@as(u8, SCAN_ACTIVE), into[REQ_SCAN_TYPE]);
    try testing.expectEqual(@as(u8, SSID_SPECIFIED), into[REQ_SSID_TYPE]);
    try testing.expectEqual(@as(u32, 3), mcu.get32(&into, REQ_SSIDS));
    try testing.expectEqualSlices(u8, "net", into[REQ_SSIDS + 4 ..][0..3]);
    try testing.expectEqual(@as(u8, listed_max), into[REQ_CHANNELS_NUM]);
    try testing.expectEqual(@as(u8, @intCast(first.len - listed_max)), into[REQ_EXT_CHANNELS_NUM]);
    try testing.expectEqualSlices(u8, &.{ BAND_5G, 36 }, into[REQ_CHANNELS + channels_2g4 * 2 ..][0..2]);
    try testing.expectEqualSlices(u8, &.{ BAND_5G, 165 }, into[REQ_EXT_CHANNELS + (first.len - listed_max - 1) * 2 ..][0..2]);
    try testing.expect(mcu.get16(&into, REQ_DWELL) > 1024 / 10);
    try testing.expectEqual(@as(u16, @intCast(first.len * dwell_ms)), mcu.get16(&into, REQ_TIMEOUT));
    request(&into, 1, firstChannels(false), "");
    try testing.expectEqual(@as(u8, SSID_WILDCARD), into[REQ_SSID_TYPE]);
    try testing.expectEqual(@as(u8, channels_2g4), into[REQ_CHANNELS_NUM]);
    try testing.expectEqual(@as(u8, 0), into[REQ_EXT_CHANNELS_NUM]);
    // 6 GHz's preferred channels: listened on, for any network.
    var list: [six_count]Channel = undefined;
    const preferred = sixChannels(&list, six_psc);
    request(&into, 2, preferred, "net");
    try testing.expectEqual(@as(u8, SCAN_PASSIVE), into[REQ_SCAN_TYPE]);
    try testing.expectEqual(@as(u8, 0), into[REQ_PROBE_REQ_NUM]);
    try testing.expectEqual(@as(u8, SSID_WILDCARD), into[REQ_SSID_TYPE]);
    try testing.expectEqual(@as(u8, 15), into[REQ_CHANNELS_NUM]);
    try testing.expectEqualSlices(u8, &.{ BAND_6G, 5 }, into[REQ_CHANNELS..][0..2]);
    try testing.expectEqualSlices(u8, &.{ BAND_6G, 229 }, into[REQ_CHANNELS + 14 * 2 ..][0..2]);
    // Every one, past the first list.
    const every = sixChannels(&list, (@as(u64, 1) << six_count) - 1);
    try testing.expectEqual(@as(usize, six_count), every.len);
    try testing.expectEqual(@as(u8, 233), every[every.len - 1].number);
    request(&into, 3, every, "");
    try testing.expectEqual(@as(u8, six_count - listed_max), into[REQ_EXT_CHANNELS_NUM]);
    try testing.expectEqualSlices(u8, &.{ BAND_6G, 233 }, into[REQ_EXT_CHANNELS + (six_count - listed_max - 1) * 2 ..][0..2]);
}

test "6 GHz's channels: their places, the preferred ones" {
    try testing.expectEqual(@as(?u6, 0), sixIndex(1));
    try testing.expectEqual(@as(?u6, 58), sixIndex(233));
    try testing.expectEqual(@as(?u6, null), sixIndex(2));
    try testing.expectEqual(@as(?u6, null), sixIndex(237));
    try testing.expectEqual(@as(u8, 37), sixChannel(sixIndex(37).?));
    try testing.expectEqual(@as(u7, 15), @popCount(six_psc));
    try testing.expect(six_psc & (@as(u64, 1) << sixIndex(21).?) != 0);
    try testing.expect(six_psc & (@as(u64, 1) << sixIndex(25).?) == 0);
}

test "a 6 GHz beacon's elements: its country, its channel from the HE operation; a neighbour report's 6 GHz channels" {
    // HE operation: the 6 GHz information present, primary channel 37.
    const he_oper = [_]u8{ EID_EXTENSION, 1 + 6 + 5, EXT_HE_OPERATION, 0xf4, 0x3f, 0x02, 0x32, 0xfc, 0xff, 37, 0x03, 39, 47, 1 };
    const country = [_]u8{ EID_COUNTRY, 6, 'D', 'E', 0x04, 201, 131, 0 };
    var found = Network{};
    try testing.expectEqual(@as(u8, 37), readElements(&found, &(country ++ he_oper)));
    try testing.expectEqualSlices(u8, "DE", &found.country);
    try testing.expectEqual(@as(u8, 0x04), found.country_env);
    // With the VHT operation and the co-hosted BSS before it.
    // Its power: low power indoors (0) in the control byte 0x03.
    try testing.expectEqual(@as(?u8, 0), found.six_power);
    // With the VHT operation and the co-hosted BSS before it, standard
    // power; the HE 6 GHz band capabilities after it.
    const he_oper_more = [_]u8{ EID_EXTENSION, 1 + 6 + 3 + 1 + 5, EXT_HE_OPERATION, 0x00, 0xc0, 0x02, 0, 0, 0, 1, 2, 3, 9, 21, 0x08, 0, 0, 0 };
    const six_cap = [_]u8{ EID_EXTENSION, 3, EXT_HE_6GHZ_CAPABILITIES, 0x18, 0x36 };
    var other = Network{};
    try testing.expectEqual(@as(u8, 21), readElements(&other, &(he_oper_more ++ six_cap)));
    try testing.expectEqual(@as(?u8, 1), other.six_power);
    try testing.expectEqual(@as(u16, 0x3618), other.six_cap);
    // A 5 GHz HE operation says no power.
    var plain = Network{};
    _ = readElements(&plain, &[_]u8{ EID_EXTENSION, 1 + 6, EXT_HE_OPERATION, 0, 0, 0, 0, 0, 0 });
    try testing.expectEqual(@as(?u8, null), plain.six_power);
    // A 5 GHz access point's report: two on 5 GHz (class 128), one on
    // 6 GHz channel 37 (class 131) and three on 69 (class 134).
    const rnr = [_]u8{ EID_RNR, 4 + 2 * 13 + 4 + 13 + 4 + 3 * 13 } ++
        [_]u8{ 0x10, 13, 128, 36 } ++ [_]u8{0} ** (2 * 13) ++
        [_]u8{ 0x00, 13, 131, 37 } ++ [_]u8{0} ** 13 ++
        [_]u8{ 0x20, 13, 134, 69 } ++ [_]u8{0} ** (3 * 13);
    var five = Network{};
    _ = readElements(&five, &rnr);
    try testing.expectEqual((@as(u64, 1) << sixIndex(37).?) | (@as(u64, 1) << sixIndex(69).?), five.six_named);
    // Heard: the named channels gathered; the country of the strongest
    // that names one.
    var heard = Heard{};
    five.bssid = .{ 1, 0, 0, 0, 0, 0 };
    five.signal = -30;
    heard.add(five);
    found.bssid = .{ 2, 0, 0, 0, 0, 0 };
    found.signal = -50;
    heard.add(found);
    var weaker = found;
    weaker.bssid = .{ 3, 0, 0, 0, 0, 0 };
    weaker.signal = -70;
    weaker.country = "US".*;
    heard.add(weaker);
    try testing.expectEqual(five.six_named, heard.six_named);
    try testing.expectEqualSlices(u8, "DE", &heard.countryNamer().?.country);
    // A 6 GHz access point: on 6 GHz's band, and on any.
    found.band = BAND_6G;
    try testing.expect(found.onBands(0) and found.onBands(wireless.S2BANDF_6GHZ));
    try testing.expect(!found.onBands(wireless.S2BANDF_2GHZ | wireless.S2BANDF_5GHZ));
}

test "the strongest access point of a network, or the one asked for" {
    var heard = Heard{};
    for ([_]i8{ -70, -40, -55 }, 0..) |signal, index| {
        var found = Network{ .signal = signal };
        found.bssid[5] = @intCast(index);
        @memcpy(found.ssid[0..3], "net");
        found.ssid_len = 3;
        heard.add(found);
    }
    // The same access point heard again, weaker: kept as it was.
    var again = heard.networks[1];
    again.signal = -90;
    heard.add(again);
    try testing.expectEqual(@as(usize, 3), heard.count);
    try testing.expectEqual(@as(i8, -40), heard.strongest("net", 0, null, null).?.signal);
    const wanted = [6]u8{ 0, 0, 0, 0, 0, 2 };
    try testing.expectEqual(@as(i8, -55), heard.strongest("net", 0, &wanted, null).?.signal);
    try testing.expect(heard.strongest("other", 0, null, null) == null);
    // One that refused is passed over, unless it is the only one.
    const refused = [6]u8{ 0, 0, 0, 0, 0, 1 };
    try testing.expectEqual(@as(i8, -55), heard.strongest("net", 0, null, &refused).?.signal);
    var alone = Heard{};
    alone.add(heard.networks[1]);
    try testing.expectEqual(@as(i8, -40), alone.strongest("net", 0, null, &refused).?.signal);
}

test "a 5 GHz access point counts stronger while it is heard well" {
    var heard = Heard{};
    for ([_]i8{ -50, -58 }, [_]u8{ 6, 36 }, 0..) |signal, channel, index| {
        var found = Network{ .signal = signal, .band = if (channel > 14) BAND_5G else BAND_2G4, .channel = channel };
        found.bssid[5] = @intCast(index);
        @memcpy(found.ssid[0..3], "net");
        found.ssid_len = 3;
        heard.add(found);
    }
    try testing.expectEqual(@as(u8, 36), heard.strongest("net", 0, null, null).?.channel);
    heard.networks[0].signal = -35;
    try testing.expectEqual(@as(u8, 6), heard.strongest("net", 0, null, null).?.channel);
    heard.networks[0].signal = -70;
    heard.networks[1].signal = -75;
    try testing.expectEqual(@as(u8, 6), heard.strongest("net", 0, null, null).?.channel);
}

test "an access point only on the bands asked for" {
    var heard = Heard{};
    for ([_]i8{ -40, -75 }, [_]u8{ 6, 36 }, 0..) |signal, channel, index| {
        var found = Network{ .signal = signal, .band = if (channel > 14) BAND_5G else BAND_2G4, .channel = channel };
        found.bssid[5] = @intCast(index);
        @memcpy(found.ssid[0..3], "net");
        found.ssid_len = 3;
        heard.add(found);
    }
    try testing.expectEqual(@as(u8, 6), heard.strongest("net", 0, null, null).?.channel);
    try testing.expectEqual(@as(u8, 36), heard.strongest("net", wireless.S2BANDF_5GHZ, null, null).?.channel);
    try testing.expectEqual(@as(u8, 6), heard.strongest("net", wireless.S2BANDF_2GHZ, null, null).?.channel);
    try testing.expectEqual(@as(u32, 1), heard.countOf("net", wireless.S2BANDF_5GHZ));
    try testing.expectEqual(@as(u32, 2), heard.countOf("net", wireless.S2BANDF_2GHZ | wireless.S2BANDF_5GHZ));
    // The one asked for, only when it is on them; the one that refused,
    // when it is the band's only one.
    const wanted = [6]u8{ 0, 0, 0, 0, 0, 0 };
    try testing.expect(heard.strongest("net", wireless.S2BANDF_5GHZ, &wanted, null) == null);
    const refused = [6]u8{ 0, 0, 0, 0, 0, 1 };
    try testing.expectEqual(@as(u8, 36), heard.strongest("net", wireless.S2BANDF_5GHZ, null, &refused).?.channel);
}

test "a 6 GHz access point: joined on its band or any, counted stronger as a 5 GHz one is" {
    var heard = Heard{};
    for ([_]i8{ -50, -58 }, [_]u8{ BAND_2G4, BAND_6G }, 0..) |signal, band, index| {
        var found = Network{ .signal = signal, .band = band, .channel = 5 };
        found.bssid[5] = @intCast(index);
        @memcpy(found.ssid[0..3], "net");
        found.ssid_len = 3;
        heard.add(found);
    }
    try testing.expectEqual(BAND_6G, heard.strongest("net", 0, null, null).?.band);
    try testing.expectEqual(BAND_6G, heard.strongest("net", wireless.S2BANDF_6GHZ, null, null).?.band);
    try testing.expectEqual(BAND_2G4, heard.strongest("net", wireless.S2BANDF_2GHZ | wireless.S2BANDF_5GHZ, null, null).?.band);
    try testing.expect(heard.strongest("net", wireless.S2BANDF_5GHZ, null, null) == null);
}
