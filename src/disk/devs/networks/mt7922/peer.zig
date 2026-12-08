// SPDX-License-Identifier: MIT
//! What the firmware is told of the access point the station joins: its
//! entry in the chip's station table, the network the station's
//! interface is on, the channel asked for while it joins.
//!
//! **The access point's entry** (`WCID_AP`) is made before the station
//! authenticates - its address, the rates its network has - so that the
//! station's frames to it have an entry to go by; it is made again once
//! the station is associated, with its number in the network, HT, HE
//! and QoS, and the signal it was heard at; and it is ended when the
//! station leaves. With HE the firmware is given the access point's HE
//! capabilities twice, as the firmware's own bits and as the element's
//! bytes, with the MCS it takes on up to 80 MHz. On 6 GHz, where there is
//! no HT, its HE 6 GHz band capabilities stand for HT's: a record of their
//! own beside HE's, and the table entry's HT and VHT parts - the
//! aggregate's length and spacing - made from them. Every entry is a station record: a header, then records of
//! their own (TLVs, each a tag and a length that counts its header), the
//! last of them the chip's table entry with records of its own inside.
//! Its table entry has data frames' headers made Ethernet ones both ways.
//!
//! **The network** is told the firmware once the station is associated:
//! the access point's address, how often it beacons, its band's modes
//! (6 GHz's are 5 GHz's and a bit of their own), QoS, with HE the
//! padding after a triggered frame, the duration above which RTS goes
//! first, the station's MCS and the network's BSS colour, the channel -
//! and that the firmware is to watch its beacons, drop every other
//! network's, and say when they stop, and that the station stays awake:
//! it does not save power, so the access point's frames come at once
//! rather than after its next beacon. The station's own entry
//! (`WCID_STATION`), which the network's group frames go by, is given the
//! access point's address.
//!
//! **The keys** a protected network's handshake hands over go into the
//! entries: the pairwise key into the access point's, which the chip
//! then encrypts the station's frames to it with and decrypts its frames
//! with; the group key into the station's own, for the network's group
//! frames. A TKIP key's two MIC halves are the other way round in the
//! chip. With protected management frames the integrity group key
//! (BIP-CMAC-128) goes into the station's own entry too, in a record of
//! two keys whose first is the group key again (`installIntegrityKey`).
//! The group keys are taken out again when the station leaves; the
//! access point's goes with its entry.
//!
//! **The channel** is the firmware's to manage: while the station joins,
//! it asks for the network's (`requestChannel`) and is told when it has
//! it; once the network is told the firmware, it keeps it there.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const _mt = @import("_mt7922.zig");
const mcu = @import("mcu.zig");
const station = @import("station.zig");
const scan = @import("scan.zig");
const frames = @import("frames.zig");
const Work = _mt.Work;

pub const Error = station.Error;

/// The access point's entry in the chip's station table.
pub const WCID_AP: u16 = 1;
pub const WCID_STATION: u16 = station.WCID_STATION;

/// What the records say of the access point.
pub const Facts = struct {
    bssid: [6]u8 = @splat(0),
    channel: u8 = 0,
    /// Its band (scan.BAND_*).
    band: u8 = scan.BAND_2G4,
    /// The station's number in the network: 0 until it is associated.
    aid: u16 = 0,
    qos: bool = false,
    /// Its rates as bits over its band's; the ones every station must
    /// have.
    rates: u16 = 0,
    basic: u16 = 0,
    /// HT as the station uses it with the access point.
    ht: bool = false,
    ht_info: u16 = 0,
    /// The largest aggregate it takes and the space it needs between
    /// frames in one, as its HT capabilities give them.
    ampdu: u8 = 0,
    /// The MCS it takes, as bits.
    mcs: [10]u8 = @splat(0),
    /// HE as the station uses it with the access point: its HE MAC and
    /// PHY capabilities, the MCS it takes on up to 80 MHz (two bits a
    /// stream), and from its HE operation the padding after a triggered
    /// frame, the duration above which it wants RTS first (units of 32
    /// us) and its BSS colour.
    he: bool = false,
    he_mac: [6]u8 = @splat(0),
    he_phy: [11]u8 = @splat(0),
    he_mcs: u16 = 0xffff,
    he_pe: u8 = 0,
    he_rts: u16 = 0,
    color: u8 = 0,
    color_on: bool = false,
    /// On 6 GHz, its HE 6 GHz band capabilities, which stand for HT's
    /// there: the aggregate's spacing and length, its streams' power save.
    six_cap: u16 = 0,
    beacon_interval: u16 = 100,
    dtim: u8 = 1,
    /// The signal it was heard at, as the chip counts it: half a dB a
    /// step from -110 dBm.
    rcpi: u8 = 220,
};

/// The facts a network heard gives; its HT ones as far as the station
/// does them, and HE where it has HT and QoS too - on 6 GHz, which has
/// no HT, QoS alone.
pub fn factsOf(target: *const scan.Network, streams: u8) Facts {
    var facts = Facts{
        .bssid = target.bssid,
        .channel = target.channel,
        .band = target.band,
        .qos = target.wmm,
        .rates = frames.rateBits(target, false),
        .basic = frames.rateBits(target, true),
        .beacon_interval = if (target.beacon_interval == 0) 100 else target.beacon_interval,
        .dtim = @max(target.dtim, 1),
    };
    if (target.ht and target.wmm) {
        facts.ht = true;
        facts.ht_info = frames.sharedHt(mcu.get16(&target.ht_cap, 0));
        facts.ampdu = target.ht_cap[2] & 0x1f;
        for (0..@min(streams, 4)) |stream| facts.mcs[stream] = target.ht_cap[3 + stream];
    }
    const six = target.band == scan.BAND_6G;
    if ((facts.ht or (six and target.wmm)) and target.doesHe()) {
        facts.he = true;
        if (six) facts.six_cap = target.six_cap;
        @memcpy(&facts.he_mac, target.he_cap[0..6]);
        @memcpy(&facts.he_phy, target.he_cap[6..17]);
        facts.he_mcs = mcu.get16(&target.he_cap, 17);
        const parameters = mcu.get32(&target.he_oper, 0);
        facts.he_pe = @intCast(parameters & HE_OPER_PE_DURATION);
        facts.he_rts = @intCast((parameters & HE_OPER_RTS_THRESHOLD) >> 4);
        facts.color = @intCast((parameters & HE_OPER_BSS_COLOR) >> 24);
        facts.color_on = parameters & HE_OPER_BSS_COLOR_DISABLED == 0;
    }
    return facts;
}

/// The HE operation's parameters, as a 32-bit word with the BSS colour's
/// byte on top.
const HE_OPER_PE_DURATION: u32 = 0x0000_0007;
const HE_OPER_RTS_THRESHOLD: u32 = 0x0000_3ff0;
const HE_OPER_BSS_COLOR: u32 = 0x3f00_0000;
const HE_OPER_BSS_COLOR_DISABLED: u32 = 0x8000_0000;

/// A signal in dBm as the chip counts it.
pub fn rcpiOf(signal: i8) u8 {
    const value: i32 = 2 * @as(i32, signal) + 220;
    return @intCast(@max(0, @min(255, value)));
}

// --- records ------------------------------------------------------------------------

const STA_REC_BASIC = 0;
const STA_REC_RA = 1;
const STA_REC_STATE = 7;
const STA_REC_HT = 9;
const STA_REC_WTBL = 13;
const STA_REC_HE = 14;
const STA_REC_PHY = 0x15;
const STA_REC_HE_6G = 0x17;
const STA_REC_HE_V2 = 0x19;
const WTBL_GENERIC = 0;
const WTBL_RX = 1;
const WTBL_HT = 2;
const WTBL_VHT = 3;
const WTBL_HDR_TRANS = 6;
const WTBL_SMPS = 13;
const WTBL_RESET_AND_SET = 1;

const CONNECTION_INFRA_STA: u32 = 0x00010001;
const CONNECTION_INFRA_AP: u32 = 0x00010002;
const CONN_STATE_DISCONNECT = 0;
const CONN_STATE_PORT_SECURE = 2;
const EXTRA_INFO_VER: u16 = 1 << 0;
const EXTRA_INFO_NEW: u16 = 1 << 1;
const STATE_NONE = 0;
const STATE_ASSOC = 2;
/// Where an entry's own address is matched: the interface's, or none in
/// particular.
const MUAR_OWN = 0;
const MUAR_ANY = 0x0e;

const STA_REC_KEY_V2: u16 = 17;
const KEY_SET = 0;
const KEY_REMOVE = 1;
const KEY_CIPHER_TKIP = 4;
const KEY_CIPHER_CCMP = 5;
const KEY_CIPHER_BIP_CMAC_128 = 10;
/// A key record's header, and each key in it.
const key_header_bytes = 8;
const key_bytes = 36;

const PHY_TYPE_HR_DSSS: u8 = 1 << 0;
const PHY_TYPE_ERP: u8 = 1 << 1;
const PHY_TYPE_OFDM: u8 = 1 << 3;
const PHY_TYPE_HT: u8 = 1 << 4;
const PHY_TYPE_VHT: u8 = 1 << 5;
const PHY_TYPE_HE: u8 = 1 << 6;

/// The HE 6 GHz band capabilities' fields: the least spacing between an
/// aggregate's frames, the largest aggregate's exponent, the streams'
/// power save (1: dynamic).
const SIX_MIN_SPACING: u16 = 0x0007;
const SIX_AMPDU_EXPONENT: u16 = 0x0038;
const SIX_SM_POWER_SAVE: u16 = 0x0600;
const SIX_SM_DYNAMIC: u16 = 0x0200;

/// A station record being made in the worker's scratch.
const Record = struct {
    bytes: []u8,
    length: usize,
    /// Where the table entry's record is, once it is begun.
    entry_at: usize = 0,

    fn begin(work: *Work, wcid: u16, muar: u8) Record {
        const bytes = work.scratch[0..];
        @memset(bytes[0..8], 0);
        bytes[1] = @truncate(wcid);
        bytes[4] = 1; // its records follow
        bytes[5] = muar;
        bytes[6] = @truncate(wcid >> 8);
        return .{ .bytes = bytes, .length = 8 };
    }

    fn add(record: *Record, tag: u16, length: u16) []u8 {
        const at = record.length;
        const body = record.bytes[at..][0..length];
        @memset(body, 0);
        mcu.put16(body.ptr, 0, tag);
        mcu.put16(body.ptr, 2, length);
        record.length += length;
        mcu.put16(record.bytes.ptr, 2, mcu.get16(record.bytes, 2) + 1);
        return body;
    }

    /// The table entry's record, with its own header.
    fn beginEntry(record: *Record, wcid: u16) void {
        const at = record.length;
        _ = record.add(STA_REC_WTBL, 4 + 8);
        const header = record.bytes[at + 4 ..][0..8];
        header[0] = @truncate(wcid);
        header[1] = WTBL_RESET_AND_SET;
        header[4] = @truncate(wcid >> 8);
        record.entry_at = at;
    }

    fn addInEntry(record: *Record, tag: u16, length: u16) []u8 {
        const at = record.length;
        const body = record.bytes[at..][0..length];
        @memset(body, 0);
        mcu.put16(body.ptr, 0, tag);
        mcu.put16(body.ptr, 2, length);
        record.length += length;
        const entry = record.entry_at;
        mcu.put16(record.bytes.ptr, entry + 2, mcu.get16(record.bytes, entry + 2) + length);
        mcu.put16(record.bytes.ptr, entry + 4 + 2, mcu.get16(record.bytes, entry + 4 + 2) + 1);
        return body;
    }

    fn send(record: *const Record, work: *Work) Error!void {
        try station.uni(work, mcu.UNI_STA_REC_UPDATE, record.bytes[0..record.length]);
    }
};

/// The access point's entry made, before the station authenticates.
pub fn addAccessPoint(work: *Work, facts: *const Facts) Error!void {
    station.clearCounts(work, WCID_AP);
    try accessPointRecord(work, facts, STATE_NONE);
}

/// The station associated: the network told the firmware, the access
/// point's entry made again, the station's own entry given the network,
/// and the network's beacons watched.
pub fn associated(work: *Work, facts: *const Facts) Error!void {
    try network(work, facts, true);
    station.clearCounts(work, WCID_AP);
    try accessPointRecord(work, facts, STATE_ASSOC);

    var own = Record.begin(work, WCID_STATION, MUAR_ANY);
    own.beginEntry(WCID_STATION);
    const generic = own.addInEntry(WTBL_GENERIC, 20);
    @memcpy(generic[4..10], &facts.bssid);
    generic[10] = MUAR_ANY;
    const rx = own.addInEntry(WTBL_RX, 12);
    rx[5] = 1;
    rx[6] = 1;
    rx[7] = 1;
    translation(&own);
    try own.send(work);

    var watch: [4 + 8]u8 = @splat(0);
    mcu.put16(&watch, 4, BSS_INFO_BCNFT);
    mcu.put16(&watch, 6, 8);
    mcu.put16(&watch, 8, facts.beacon_interval);
    watch[10] = facts.dtim;
    try station.uni(work, mcu.UNI_BSS_INFO_UPDATE, &watch);
    try otherBeacons(work, false);

    var awake: [4 + 8]u8 = @splat(0);
    mcu.put16(&awake, 4, BSS_INFO_PS);
    mcu.put16(&awake, 6, 8);
    awake[8] = PS_AWAKE;
    try station.uni(work, mcu.UNI_BSS_INFO_UPDATE, &awake);
}

/// The station off the network: the firmware told, the access point's
/// entry ended. `told` is whether the network was told the firmware.
pub fn left(work: *Work, facts: *const Facts, told: bool) void {
    if (told) {
        _ = mcu.send(work, mcu.ce(mcu.CE_SET_BSS_ABORT), &[_]u8{ 0, 0, 0, 0 }, false) catch {};
        otherBeacons(work, true) catch {};
    }
    var record = Record.begin(work, WCID_AP, MUAR_OWN);
    const basic = record.add(STA_REC_BASIC, 20);
    mcu.put32(basic.ptr, 4, CONNECTION_INFRA_AP);
    basic[8] = CONN_STATE_DISCONNECT;
    mcu.put16(basic.ptr, 10, facts.aid);
    @memcpy(basic[12..18], &facts.bssid);
    mcu.put16(basic.ptr, 18, EXTRA_INFO_VER);
    record.beginEntry(WCID_AP);
    record.send(work) catch {};
    station.clearCounts(work, WCID_AP);
    if (told) network(work, facts, false) catch {};
}

/// The chip's number for a cipher wpa.library names (a WPA_CIPHER_*
/// bit); null for one the station does not install.
pub fn cipherId(cipher: u32) ?u8 {
    return switch (cipher) {
        wpa.WPA_CIPHER_CCMP => KEY_CIPHER_CCMP,
        wpa.WPA_CIPHER_TKIP => KEY_CIPHER_TKIP,
        else => null,
    };
}

/// A key put in: the pairwise one into the access point's entry, the
/// group's key number `index` into the station's own.
pub fn installKey(work: *Work, pairwise: bool, cipher: u8, index: u8, key: []const u8) Error!void {
    var record = if (pairwise) Record.begin(work, WCID_AP, MUAR_OWN) else Record.begin(work, WCID_STATION, MUAR_ANY);
    const body = record.add(STA_REC_KEY_V2, key_header_bytes + key_bytes);
    body[4] = KEY_SET;
    body[5] = 1;
    const entry = body[key_header_bytes..];
    entry[0] = cipher;
    entry[1] = key_bytes;
    entry[2] = index;
    entry[3] = @intCast(key.len);
    @memcpy(entry[4..][0..key.len], key);
    if (cipher == KEY_CIPHER_TKIP and key.len == 32) {
        @memcpy(entry[4 + 16 ..][0..8], key[24..32]);
        @memcpy(entry[4 + 24 ..][0..8], key[16..24]);
    }
    defer {
        const secret: [*]volatile u8 = @ptrCast(entry.ptr);
        @memset(secret[0..key_bytes], 0);
    }
    try record.send(work);
}

/// The integrity group key put into the station's own entry, beside the
/// group key `group` (a CCMP key, number `group_index`) the record
/// carries first, as the firmware takes the two together.
pub fn installIntegrityKey(work: *Work, group_index: u8, group: []const u8, integrity: []const u8) Error!void {
    var record = Record.begin(work, WCID_STATION, MUAR_ANY);
    const body = record.add(STA_REC_KEY_V2, key_header_bytes + 2 * key_bytes);
    body[4] = KEY_SET;
    body[5] = 2;
    const first = body[key_header_bytes..][0..key_bytes];
    first[0] = KEY_CIPHER_CCMP;
    first[1] = key_bytes;
    first[2] = group_index;
    first[3] = @intCast(group.len);
    @memcpy(first[4..][0..group.len], group);
    const second = body[key_header_bytes + key_bytes ..][0..key_bytes];
    second[0] = KEY_CIPHER_BIP_CMAC_128;
    second[1] = key_bytes;
    second[3] = @intCast(integrity.len);
    @memcpy(second[4..][0..integrity.len], integrity);
    defer {
        const secret: [*]volatile u8 = @ptrCast(first.ptr);
        @memset(secret[0 .. 2 * key_bytes], 0);
    }
    try record.send(work);
}

/// The group key taken out of the station's own entry.
pub fn removeGroupKey(work: *Work) void {
    var record = Record.begin(work, WCID_STATION, MUAR_ANY);
    const body = record.add(STA_REC_KEY_V2, key_header_bytes);
    body[4] = KEY_REMOVE;
    record.send(work) catch {};
}

fn accessPointRecord(work: *Work, facts: *const Facts, state: u8) Error!void {
    var record = Record.begin(work, WCID_AP, MUAR_OWN);
    const basic = record.add(STA_REC_BASIC, 20);
    mcu.put32(basic.ptr, 4, CONNECTION_INFRA_AP);
    basic[8] = CONN_STATE_PORT_SECURE;
    basic[9] = @intFromBool(facts.qos);
    mcu.put16(basic.ptr, 10, facts.aid);
    @memcpy(basic[12..18], &facts.bssid);
    mcu.put16(basic.ptr, 18, EXTRA_INFO_VER | if (state == STATE_NONE) EXTRA_INFO_NEW else 0);
    const ht = facts.ht and state == STATE_ASSOC;
    if (ht) {
        const capabilities = record.add(STA_REC_HT, 8);
        mcu.put16(capabilities.ptr, 4, facts.ht_info);
    }
    const he = facts.he and state == STATE_ASSOC;
    if (he) heRecords(&record, facts);
    const six = he and facts.band == scan.BAND_6G;
    if (six) {
        const capabilities = record.add(STA_REC_HE_6G, 8);
        mcu.put16(capabilities.ptr, 4, facts.six_cap);
    }
    const two = facts.band == scan.BAND_2G4;
    const phy = record.add(STA_REC_PHY, 12);
    mcu.put16(phy.ptr, 4, facts.basic);
    phy[6] = (if (two) PHY_TYPE_HR_DSSS | PHY_TYPE_ERP else PHY_TYPE_OFDM) | (if (ht) PHY_TYPE_HT else 0) | if (he) PHY_TYPE_HE else 0;
    if (ht) phy[7] = facts.ampdu;
    phy[9] = facts.rcpi;
    const rates = record.add(STA_REC_RA, 16);
    const legacy: u16 = if (two) (facts.rates & 0xf) | (facts.rates >> 4) << 6 else facts.rates << 6;
    mcu.put16(rates.ptr, 4, legacy);
    if (ht) @memcpy(rates[6..16], &facts.mcs);
    const status = record.add(STA_REC_STATE, 12);
    status[8] = state;

    record.beginEntry(WCID_AP);
    const generic = record.addInEntry(WTBL_GENERIC, 20);
    @memcpy(generic[4..10], &facts.bssid);
    generic[10] = MUAR_OWN;
    generic[13] = @intFromBool(facts.qos);
    mcu.put16(generic.ptr, 16, facts.aid);
    const rx = record.addInEntry(WTBL_RX, 12);
    rx[5] = 1;
    rx[6] = 1;
    rx[7] = 1;
    translation(&record);
    if (ht) {
        const entry_ht = record.addInEntry(WTBL_HT, 12);
        entry_ht[4] = 1;
        entry_ht[5] = @intFromBool(facts.ht_info & 0x0001 != 0);
        entry_ht[6] = facts.ampdu & 0x03;
        entry_ht[7] = (facts.ampdu >> 2) & 0x07;
    }
    if (six) {
        // HT's part from the 6 GHz band capabilities, and VHT's on.
        const entry_ht = record.addInEntry(WTBL_HT, 12);
        entry_ht[4] = 1;
        entry_ht[6] = @intCast((facts.six_cap & SIX_AMPDU_EXPONENT) >> 3);
        entry_ht[7] = @intCast(facts.six_cap & SIX_MIN_SPACING);
        const entry_vht = record.addInEntry(WTBL_VHT, 12);
        entry_vht[6] = 1;
    }
    const smps = record.addInEntry(WTBL_SMPS, 8);
    const dynamic = if (six) facts.six_cap & SIX_SM_POWER_SAVE == SIX_SM_DYNAMIC else ht and frames.dynamicPowerSave(facts.ht_info);
    smps[4] = @intFromBool(dynamic);
    try record.send(work);
}

/// The firmware's own bits for the HE capabilities it is told of.
const HE_CAP_HTC: u32 = 1 << 0;
const HE_CAP_BQR: u32 = 1 << 1;
const HE_CAP_BSR: u32 = 1 << 2;
const HE_CAP_OM: u32 = 1 << 3;
const HE_CAP_AMSDU_IN_AMPDU: u32 = 1 << 4;
const HE_CAP_LDPC: u32 = 1 << 6;
const HE_CAP_TRIG_CQI_FK: u32 = 1 << 7;
const HE_CAP_PARTIAL_BW_EXT_RANGE: u32 = 1 << 8;
const HE_CAP_LE_EQ_80M_TX_STBC: u32 = 1 << 9;
const HE_CAP_LE_EQ_80M_RX_STBC: u32 = 1 << 10;
const HE_CAP_GT_80M_TX_STBC: u32 = 1 << 11;
const HE_CAP_GT_80M_RX_STBC: u32 = 1 << 12;
const HE_CAP_SU_PPDU_1LTF_8US_GI: u32 = 1 << 13;
const HE_CAP_SU_MU_PPDU_4LTF_8US_GI: u32 = 1 << 14;
const HE_CAP_ER_SU_PPDU_1LTF_8US_GI: u32 = 1 << 15;
const HE_CAP_ER_SU_PPDU_4LTF_8US_GI: u32 = 1 << 16;
const HE_CAP_NDP_4LTF_3DOT2MS_GI: u32 = 1 << 17;
const HE_CAP_BW20_RU242_SUPPORT: u32 = 1 << 18;
const HE_CAP_TX_1024QAM_UNDER_RU242: u32 = 1 << 19;
const HE_CAP_RX_1024QAM_UNDER_RU242: u32 = 1 << 20;
/// The padding after a frame the firmware is given: 16 us.
const HE_PACKET_EXTENSION_16US = 2;

/// Which of the access point's HE capabilities (`mac`, `phy`: the
/// element's bytes) set which of the firmware's bits: a byte, a mask, the
/// bit.
const he_bits = [_]struct { mac: bool, byte: u8, mask: u8, bit: u32 }{
    .{ .mac = true, .byte = 0, .mask = 0x01, .bit = HE_CAP_HTC },
    .{ .mac = true, .byte = 2, .mask = 0x08, .bit = HE_CAP_BSR },
    .{ .mac = true, .byte = 3, .mask = 0x02, .bit = HE_CAP_OM },
    .{ .mac = true, .byte = 4, .mask = 0x40, .bit = HE_CAP_AMSDU_IN_AMPDU },
    .{ .mac = true, .byte = 4, .mask = 0x04, .bit = HE_CAP_BQR },
    .{ .mac = false, .byte = 0, .mask = 0x60, .bit = HE_CAP_BW20_RU242_SUPPORT },
    .{ .mac = false, .byte = 1, .mask = 0x20, .bit = HE_CAP_LDPC },
    .{ .mac = false, .byte = 1, .mask = 0x40, .bit = HE_CAP_SU_PPDU_1LTF_8US_GI },
    .{ .mac = false, .byte = 2, .mask = 0x02, .bit = HE_CAP_NDP_4LTF_3DOT2MS_GI },
    .{ .mac = false, .byte = 2, .mask = 0x04, .bit = HE_CAP_LE_EQ_80M_TX_STBC },
    .{ .mac = false, .byte = 2, .mask = 0x08, .bit = HE_CAP_LE_EQ_80M_RX_STBC },
    .{ .mac = false, .byte = 6, .mask = 0x20, .bit = HE_CAP_PARTIAL_BW_EXT_RANGE },
    .{ .mac = false, .byte = 7, .mask = 0x04, .bit = HE_CAP_SU_MU_PPDU_4LTF_8US_GI },
    .{ .mac = false, .byte = 7, .mask = 0x40, .bit = HE_CAP_GT_80M_TX_STBC },
    .{ .mac = false, .byte = 7, .mask = 0x80, .bit = HE_CAP_GT_80M_RX_STBC },
    .{ .mac = false, .byte = 8, .mask = 0x01, .bit = HE_CAP_ER_SU_PPDU_4LTF_8US_GI },
    .{ .mac = false, .byte = 8, .mask = 0x10, .bit = HE_CAP_ER_SU_PPDU_1LTF_8US_GI },
    .{ .mac = false, .byte = 9, .mask = 0x02, .bit = HE_CAP_TRIG_CQI_FK },
    .{ .mac = false, .byte = 9, .mask = 0x04, .bit = HE_CAP_TX_1024QAM_UNDER_RU242 },
    .{ .mac = false, .byte = 9, .mask = 0x08, .bit = HE_CAP_RX_1024QAM_UNDER_RU242 },
};

/// The access point's HE capabilities, twice: the firmware's bits and
/// fields taken out of them, then the element's bytes; each with the MCS
/// it takes on up to 80 MHz.
fn heRecords(record: *Record, facts: *const Facts) void {
    const mac = &facts.he_mac;
    const phy = &facts.he_phy;
    var bits: u32 = 0;
    for (he_bits) |rule| {
        const byte = if (rule.mac) mac[rule.byte] else phy[rule.byte];
        if (byte & rule.mask != 0) bits |= rule.bit;
    }
    const first = record.add(STA_REC_HE, 28);
    mcu.put32(first.ptr, 4, bits);
    first[8] = (mac[1] & 0x0c) >> 2; // padding after a trigger frame
    first[9] = (mac[3] & 0x18) >> 3; // the longest aggregate's exponent
    first[10] = (phy[0] & 0xfe) >> 1; // the channel widths
    first[11] = (phy[1] & 0x10) >> 4; // device class A
    first[12] = phy[3] & 0x03; // DCM sent: its constellation
    first[13] = (phy[3] & 0x04) >> 2; // and two streams
    first[14] = (phy[3] & 0x18) >> 3; // DCM received
    first[15] = (phy[3] & 0x20) >> 5;
    first[16] = (phy[8] & 0xc0) >> 6; // the largest part of the channel for DCM
    first[17] = phy[1] & 0x0f; // punctured preambles received
    first[18] = HE_PACKET_EXTENSION_16US;
    mcu.put16(first.ptr, 20, facts.he_mcs);

    const second = record.add(STA_REC_HE_V2, 28);
    @memcpy(second[4..10], mac);
    @memcpy(second[10..21], phy);
    second[21] = HE_PACKET_EXTENSION_16US;
    mcu.put16(second.ptr, 22, facts.he_mcs);
}

/// Frames to the network sent as Ethernet ones, the network's received
/// as Ethernet ones.
fn translation(record: *Record) void {
    const body = record.addInEntry(WTBL_HDR_TRANS, 8);
    body[4] = 1; // to the network
}

// --- the network ------------------------------------------------------------------

const BSS_INFO_BASIC = 0;
const BSS_INFO_RLM = 2;
const BSS_INFO_BSS_COLOR = 4;
const BSS_INFO_HE_BASIC = 5;
/// What an HE network is given when its operation says none: the padding
/// after a triggered frame (in 4 us), the duration above which RTS goes
/// first (in 32 us).
const HE_PE_DURATION_DEFAULT = 4;
const HE_RTS_THRESHOLD_DEFAULT = 1023;
const BSS_INFO_QBSS = 15;
const BSS_INFO_PS = 21;
/// The station's power save as the firmware is told it: none, awake.
const PS_AWAKE = 0;
const BSS_INFO_BCNFT = 22;
/// The modes the band's radio has, and the kinds of transmission it
/// knows outside HT, as the firmware numbers them: 6 GHz's modes are 5
/// GHz's and the extension's 6 GHz bit, and it has neither HT nor VHT.
const PHY_MODE_2G4: u8 = 0x4e;
const PHY_MODE_5G: u8 = 0xb1;
const PHY_MODE_EXT_6G: u8 = 0x01;
const NONHT_2G4: u16 = PHY_TYPE_HR_DSSS | PHY_TYPE_ERP | PHY_TYPE_HT | PHY_TYPE_HE;
const NONHT_5G: u16 = PHY_TYPE_OFDM | PHY_TYPE_HT | PHY_TYPE_VHT | PHY_TYPE_HE;
const NONHT_6G: u16 = PHY_TYPE_OFDM | PHY_TYPE_HE;

/// The band as the network's channel record numbers it: 2.4 GHz 0, 5 GHz
/// 1, 6 GHz 3.
fn channelBand(band: u8) u8 {
    return switch (band) {
        scan.BAND_6G => 3,
        scan.BAND_5G => 1,
        else => 0,
    };
}

/// The network told the firmware, or that the station is off it; then
/// the channel it is on.
fn network(work: *Work, facts: *const Facts, on: bool) Error!void {
    var basic: [4 + 32 + 8]u8 = @splat(0);
    mcu.put16(&basic, 4, BSS_INFO_BASIC);
    mcu.put16(&basic, 6, 32);
    basic[8] = 1; // active
    mcu.put32(&basic, 12, CONNECTION_INFRA_STA);
    basic[16] = @intFromBool(!on);
    @memcpy(basic[18..24], &facts.bssid);
    mcu.put16(&basic, 24, WCID_STATION);
    mcu.put16(&basic, 26, facts.beacon_interval);
    basic[28] = facts.dtim;
    basic[29] = if (facts.band == scan.BAND_2G4) PHY_MODE_2G4 else PHY_MODE_5G;
    mcu.put16(&basic, 30, WCID_STATION);
    mcu.put16(&basic, 32, switch (facts.band) {
        scan.BAND_6G => NONHT_6G,
        scan.BAND_5G => NONHT_5G,
        else => NONHT_2G4,
    });
    if (facts.band == scan.BAND_6G) basic[34] = PHY_MODE_EXT_6G;
    mcu.put16(&basic, 36, BSS_INFO_QBSS);
    mcu.put16(&basic, 38, 8);
    basic[40] = @intFromBool(facts.qos);
    try station.uni(work, mcu.UNI_BSS_INFO_UPDATE, &basic);

    if (facts.he) {
        // HE's: the padding, the RTS duration, the MCS the station sends
        // with on up to 80 MHz and on 160 as the firmware's own driver
        // gives them; the BSS colour while the station is on it.
        var he: [4 + 16 + 8]u8 = @splat(0);
        mcu.put16(&he, 4, BSS_INFO_HE_BASIC);
        mcu.put16(&he, 6, 16);
        mcu.put16(&he, 8, if (facts.he_rts == 0) HE_RTS_THRESHOLD_DEFAULT else facts.he_rts);
        he[10] = if (facts.he_pe == 0) HE_PE_DURATION_DEFAULT else facts.he_pe;
        const map = frames.heMcsMap(work.streams);
        mcu.put16(&he, 12, map);
        mcu.put16(&he, 14, map);
        mcu.put16(&he, 20, BSS_INFO_BSS_COLOR);
        mcu.put16(&he, 22, 8);
        if (on) {
            he[24] = @intFromBool(facts.color_on);
            he[25] = facts.color;
        }
        try station.uni(work, mcu.UNI_BSS_INFO_UPDATE, &he);
    }

    var channel: [4 + 16]u8 = @splat(0);
    mcu.put16(&channel, 4, BSS_INFO_RLM);
    mcu.put16(&channel, 6, 16);
    channel[8] = facts.channel;
    channel[9] = facts.channel;
    channel[12] = @popCount(station.chainMask(work));
    channel[13] = station.chainMask(work);
    channel[14] = 1; // short slot
    channel[17] = channelBand(facts.band);
    try station.uni(work, mcu.UNI_BSS_INFO_UPDATE, &channel);
}

const RFCR_DROP_OTHER_BEACON: u32 = 1 << 11;
const FILTER_BIT_SET = 1;
const FILTER_BIT_CLEAR = 2;

/// Other networks' beacons dropped by the chip, or taken again.
fn otherBeacons(work: *Work, take: bool) Error!void {
    var payload: [68]u8 = @splat(0);
    payload[4] = 2; // one bit of the filter
    mcu.put32(&payload, 12, RFCR_DROP_OTHER_BEACON);
    payload[16] = if (take) FILTER_BIT_CLEAR else FILTER_BIT_SET;
    _ = try mcu.send(work, mcu.ce(mcu.CE_SET_RX_FILTER), &payload, false);
}

// --- the channel ---------------------------------------------------------------------

const ROC_ACQUIRE = 0;
const ROC_ABORT = 1;
const ROC_JOIN = 0;
/// Whichever of the radio's bands the firmware picks.
const DBDC_AUTO = 0xff;

/// The network's channel asked for, for `ms` milliseconds: the firmware
/// says when the radio is on it (`radio.zig`'s event), under `token`.
pub fn requestChannel(work: *Work, facts: *const Facts, token: u8, ms: u32) Error!void {
    var payload: [4 + 24]u8 = @splat(0);
    mcu.put16(&payload, 4, ROC_ACQUIRE);
    mcu.put16(&payload, 6, 24);
    payload[9] = token;
    payload[10] = facts.channel;
    // The channel request numbers the bands as the scan does.
    payload[12] = facts.band;
    payload[14] = facts.channel;
    payload[17] = facts.channel;
    payload[19] = ROC_JOIN;
    mcu.put32(&payload, 20, ms);
    payload[24] = DBDC_AUTO;
    _ = try mcu.send(work, mcu.uni(mcu.UNI_ROC), &payload, false);
}

/// The channel asked for under `token` given back.
pub fn releaseChannel(work: *Work, token: u8) void {
    var payload: [4 + 12]u8 = @splat(0);
    mcu.put16(&payload, 4, ROC_ABORT);
    mcu.put16(&payload, 6, 12);
    payload[9] = token;
    payload[10] = DBDC_AUTO;
    _ = mcu.send(work, mcu.uni(mcu.UNI_ROC), &payload, false) catch {};
}

/// The token of a grant event, if `bytes` is one: the channel is the
/// radio's.
pub fn grantOf(bytes: []const u8) ?u8 {
    // The grant's record follows the event's header and four bytes.
    const at = 40;
    if (bytes.len < at + 8) return null;
    if (mcu.get16(bytes, at) != 0) return null;
    return bytes[at + 5];
}

// --- tests ----------------------------------------------------------------------

const testing = @import("std").testing;

test "the firmware's grant of the channel, by its token" {
    var event: [64]u8 = @splat(0);
    event[45] = 9;
    try testing.expectEqual(@as(?u8, 9), grantOf(&event));
    // Another record, or one too short, is no grant.
    event[40] = 1;
    try testing.expectEqual(@as(?u8, null), grantOf(&event));
    try testing.expectEqual(@as(?u8, null), grantOf(event[0..44]));
}

test "the ciphers the card is given" {
    try testing.expectEqual(@as(?u8, KEY_CIPHER_CCMP), cipherId(wpa.WPA_CIPHER_CCMP));
    try testing.expectEqual(@as(?u8, KEY_CIPHER_TKIP), cipherId(wpa.WPA_CIPHER_TKIP));
    try testing.expectEqual(@as(?u8, null), cipherId(wpa.WPA_CIPHER_GCMP));
}

test "the access point's facts: HT only with QoS, its MCS per stream" {
    var target = scan.Network{ .band = scan.BAND_5G, .channel = 36, .ht = true, .wmm = true };
    target.ht_cap[2] = 0x17;
    @memset(target.ht_cap[3..5], 0xff);
    const facts = factsOf(&target, 2);
    try testing.expect(facts.band == scan.BAND_5G and facts.ht and facts.qos);
    try testing.expectEqual(@as(u8, 0x17), facts.ampdu);
    try testing.expectEqualSlices(u8, &.{ 0xff, 0xff, 0 }, facts.mcs[0..3]);
    target.wmm = false;
    try testing.expect(!factsOf(&target, 2).ht);
    try testing.expectEqual(@as(u8, 220 - 80), rcpiOf(-40));
}

test "the access point's HE: with HT and QoS, its operation's padding, RTS and colour" {
    var target = scan.Network{ .channel = 11, .ht = true, .wmm = true };
    target.he_cap_len = 6 + 11 + 4;
    target.he_cap[0] = 0x01;
    target.he_cap[6] = 0x22;
    target.he_cap[7] = 0x20;
    mcu.put16(&target.he_cap, 17, 0xfffa);
    target.he_oper = .{ 0x44, 0x01, 0x00, 0x2a, 0xfc, 0xff };
    try testing.expect(!factsOf(&target, 2).he);
    target.he_oper_seen = true;
    const facts = factsOf(&target, 2);
    try testing.expect(facts.he);
    try testing.expectEqual(@as(u16, 0xfffa), facts.he_mcs);
    try testing.expectEqual(@as(u8, 4), facts.he_pe);
    try testing.expectEqual(@as(u16, 0x14), facts.he_rts);
    try testing.expectEqual(@as(u8, 0x2a), facts.color);
    try testing.expect(facts.color_on);
    // Not without QoS, on either band.
    target.wmm = false;
    try testing.expect(!factsOf(&target, 2).he);
    target.band = scan.BAND_5G;
    target.channel = 36;
    try testing.expect(!factsOf(&target, 2).he);
    target.wmm = true;
    try testing.expect(factsOf(&target, 2).he);

    // The records: the firmware's bits and fields, the element's bytes.
    var scratch: [64]u8 = @splat(0);
    var record = Record{ .bytes = &scratch, .length = 8 };
    heRecords(&record, &facts);
    try testing.expectEqual(@as(usize, 8 + 28 + 28), record.length);
    try testing.expectEqual(@as(u16, STA_REC_HE), mcu.get16(&scratch, 8));
    try testing.expectEqual(HE_CAP_HTC | HE_CAP_BW20_RU242_SUPPORT | HE_CAP_LDPC, mcu.get32(&scratch, 12));
    try testing.expectEqual(@as(u8, 0x11), scratch[8 + 10]);
    try testing.expectEqual(@as(u16, 0xfffa), mcu.get16(&scratch, 8 + 20));
    try testing.expectEqual(@as(u16, STA_REC_HE_V2), mcu.get16(&scratch, 36));
    try testing.expectEqual(@as(u8, 0x22), scratch[36 + 10]);
    try testing.expectEqual(@as(u8, HE_PACKET_EXTENSION_16US), scratch[36 + 21]);
    try testing.expectEqual(@as(u16, 0xfffa), mcu.get16(&scratch, 36 + 22));
}

test "the access point's facts on 6 GHz: HE with QoS and no HT, its 6 GHz band capabilities" {
    var target = scan.Network{ .band = scan.BAND_6G, .channel = 37, .wmm = true, .six_cap = 0x3618 };
    target.he_cap_len = 6 + 11 + 4;
    target.he_oper_seen = true;
    const facts = factsOf(&target, 2);
    try testing.expect(facts.he and !facts.ht);
    try testing.expectEqual(scan.BAND_6G, facts.band);
    try testing.expectEqual(@as(u16, 0x3618), facts.six_cap);
    target.wmm = false;
    try testing.expect(!factsOf(&target, 2).he);
    try testing.expectEqual(@as(u8, 3), channelBand(scan.BAND_6G));
    try testing.expectEqual(@as(u8, 1), channelBand(scan.BAND_5G));
    try testing.expectEqual(@as(u8, 0), channelBand(scan.BAND_2G4));
}
