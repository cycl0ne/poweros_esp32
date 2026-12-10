// SPDX-License-Identifier: MIT
//! What the chip says about a frame it received: the receive descriptor
//! in front of it.
//!
//! **The descriptor** is six words, then the groups the second word says
//! follow, in this order: the frame's header words (group 4, four words),
//! its security (group 1, four), its time (group 2, two), its rate and
//! signal (group 3, two) and, inside that, the long rate report (group 5,
//! eighteen), which this device turns off. The frame starts after them,
//! moved on by the pad the third word counts in two-byte steps.
//!
//! **The sender** is named by the entry of the chip's station table its
//! address matched, in the second word. **The channel** the radio was on
//! is in the fourth word: up to 14 a
//! 2.4 GHz channel, up to 180 a 5 GHz one, above that 6 GHz in steps of
//! four from 181. **The signal** is the channels' RCPI in group 3, half a
//! dB per step from -110 dBm, the chains the card has combined: the
//! stronger one, raised as the weaker comes near it. **The rate** it came
//! at is group 3's first word: the kind of transmission (`Mode`), the
//! MCS (with HE, its low four bits) and the streams - space-time coded
//! frames count each stream twice there.

const mcu = @import("mcu.zig");

const descriptor_words = 6;

const RXD0_LENGTH: u32 = 0xffff;
const RXD1_WLAN_IDX: u32 = 0x3ff;
const RXD1_GROUP_1: u32 = 1 << 11;
const RXD1_GROUP_2: u32 = 1 << 12;
const RXD1_GROUP_3: u32 = 1 << 13;
const RXD1_GROUP_4: u32 = 1 << 14;
const RXD1_GROUP_5: u32 = 1 << 15;
const RXD1_SEC_MODE_SHIFT: u5 = 16;
const RXD1_CM: u32 = 1 << 23;
const RXD1_CLM: u32 = 1 << 24;
const RXD1_ICV_ERR: u32 = 1 << 25;
const RXD1_FCS_ERR: u32 = 1 << 27;
const RXD1_BAND_IDX: u32 = 1 << 28;
const RXD2_HDR_TRANS: u32 = 1 << 13;
const RXD2_HDR_OFFSET_SHIFT: u5 = 14;
const RXD2_AMSDU_ERR: u32 = 1 << 23;
const RXD2_MAX_LEN_ERROR: u32 = 1 << 24;
const PRXV_RATE: u32 = 0x7f;
const PRXV_NSTS_SHIFT: u5 = 7;
const PRXV_STBC_SHIFT: u5 = 22;
const PRXV_MODE_SHIFT: u5 = 24;

/// How a frame was sent, as the chip names it: without HT (CCK, OFDM),
/// HT, VHT, HE (single user, extended range, triggered, multi-user).
pub const Mode = enum(u8) {
    cck = 0,
    ofdm = 1,
    ht = 2,
    ht_greenfield = 3,
    vht = 4,
    he_su = 8,
    he_ext_su = 9,
    he_tb = 10,
    he_mu = 11,
    /// The descriptor says nothing of the rate.
    none = 0xff,
    _,

    pub fn isHe(mode: Mode) bool {
        return switch (mode) {
            .he_su, .he_ext_su, .he_tb, .he_mu => true,
            else => false,
        };
    }
};
const RXD3_CH_FREQ_SHIFT: u5 = 8;

/// A frame the chip received, and what its descriptor says of it.
pub const Received = struct {
    /// The frame: an 802.11 one, or an Ethernet one when the chip
    /// translated its header.
    frame: []const u8,
    translated: bool,
    /// Decrypted by the chip, its security header and check taken off.
    decrypted: bool,
    /// The channel the radio was on, and whether it is a 6 GHz one.
    channel: u8,
    six_ghz: bool = false,
    /// dBm; -128 when the descriptor has no signal.
    signal: i8,
    /// The entry of the chip's station table its sender matched.
    wcid: u16,
    /// The rate it came at: how it was sent, its MCS, its streams.
    mode: Mode = .none,
    mcs: u8 = 0,
    streams: u8 = 0,
};

/// The frame in `bytes` - a buffer of the data ring - and what its
/// descriptor says; null for one the chip marks as broken, or cut short.
/// `chains` are the card's receiving chains, a bit each.
pub fn read(bytes: []const u8, chains: u8) ?Received {
    if (bytes.len < descriptor_words * 4) return null;
    const rxd0 = mcu.get32(bytes, 0);
    const rxd1 = mcu.get32(bytes, 4);
    const rxd2 = mcu.get32(bytes, 8);
    const rxd3 = mcu.get32(bytes, 12);
    if (rxd1 & (RXD1_BAND_IDX | RXD1_FCS_ERR | RXD1_ICV_ERR) != 0) return null;
    if (rxd2 & (RXD2_AMSDU_ERR | RXD2_MAX_LEN_ERROR) != 0) return null;
    const translated = rxd2 & RXD2_HDR_TRANS != 0;
    if (translated and rxd1 & RXD1_CM != 0) return null;
    const length = @min(@as(usize, rxd0 & RXD0_LENGTH), bytes.len);

    var words: usize = descriptor_words;
    if (rxd1 & RXD1_GROUP_4 != 0) words += 4;
    if (rxd1 & RXD1_GROUP_1 != 0) words += 4;
    if (rxd1 & RXD1_GROUP_2 != 0) words += 2;
    var signal: i8 = -128;
    var rate: u32 = 0;
    var rated = false;
    if (rxd1 & RXD1_GROUP_3 != 0) {
        const vector = words;
        words += 2;
        var rcpi_word = vector + 1;
        if (rxd1 & RXD1_GROUP_5 != 0) {
            rcpi_word = words + 6;
            words += 18;
        }
        if (rcpi_word * 4 + 4 > length) return null;
        signal = combined(mcu.get32(bytes, rcpi_word * 4), chains);
        rate = mcu.get32(bytes, vector * 4);
        rated = true;
    }
    const start = words * 4 + 2 * @as(usize, (rxd2 >> RXD2_HDR_OFFSET_SHIFT) & 0x3);
    if (start >= length) return null;
    const sec_mode = (rxd1 >> RXD1_SEC_MODE_SHIFT) & 0x1f;
    const frequency: u8 = @truncate(rxd3 >> RXD3_CH_FREQ_SHIFT);
    return .{
        .frame = bytes[start..length],
        .translated = translated,
        .decrypted = sec_mode != 0 and rxd1 & (RXD1_CLM | RXD1_CM) == 0,
        .channel = channelOf(frequency),
        .six_ghz = frequency > 180,
        .signal = signal,
        .wcid = @intCast(rxd1 & RXD1_WLAN_IDX),
        .mode = if (rated) @enumFromInt(@as(u8, @truncate(rate >> PRXV_MODE_SHIFT)) & 0x0f) else .none,
        .mcs = if (rated) rateMcs(rate) else 0,
        .streams = if (rated) rateStreams(rate) else 0,
    };
}

/// The MCS of a rate word: with HE its low four bits, the rest flags.
fn rateMcs(rate: u32) u8 {
    const mode: Mode = @enumFromInt(@as(u8, @truncate(rate >> PRXV_MODE_SHIFT)) & 0x0f);
    const index: u8 = @truncate(rate & PRXV_RATE);
    return if (mode.isHe()) index & 0x0f else index;
}

/// The streams of a rate word, a space-time coded frame's halved.
fn rateStreams(rate: u32) u8 {
    var streams: u8 = @as(u8, @truncate((rate >> PRXV_NSTS_SHIFT) & 0x7)) + 1;
    if ((rate >> PRXV_STBC_SHIFT) & 0x3 != 0 and streams > 1) streams >>= 1;
    return streams;
}

/// The channel the descriptor's channel field names.
fn channelOf(value: u8) u8 {
    if (value <= 180) return value;
    return @truncate((@as(u16, value) - 181) * 4 + 1);
}

/// The chains' RCPI combined into one signal, in dBm.
fn combined(rcpi: u32, chains: u8) i8 {
    var signal: i32 = -128;
    for (0..4) |chain| {
        if (chains & (@as(u8, 1) << @intCast(chain)) == 0) continue;
        const value: i32 = @intCast((rcpi >> @intCast(chain * 8)) & 0xff);
        var current = @divTrunc(value - 220, 2);
        if (current > 0) continue;
        if (current > signal) {
            const stronger = current;
            current = signal;
            signal = stronger;
        }
        const below = signal - current;
        if (below == 0) {
            signal += 3;
        } else if (below <= 2) {
            signal += 2;
        } else if (below <= 6) {
            signal += 1;
        }
    }
    return @intCast(@max(-128, @min(127, signal)));
}

// --- tests ----------------------------------------------------------------------

const testing = @import("std").testing;

test "a frame's rate: HE's MCS in four bits, streams, space-time coding halved" {
    // HE single user, MCS 11 with the DCM bit's neighbour set, two streams.
    const he: u32 = 8 << PRXV_MODE_SHIFT | 1 << PRXV_NSTS_SHIFT | 0x2b;
    try testing.expectEqual(@as(u8, 11), rateMcs(he));
    try testing.expectEqual(@as(u8, 2), rateStreams(he));
    // HT MCS 15 on two streams, and one stream sent space-time coded.
    const ht: u32 = 2 << PRXV_MODE_SHIFT | 1 << PRXV_NSTS_SHIFT | 15;
    try testing.expectEqual(@as(u8, 15), rateMcs(ht));
    try testing.expectEqual(@as(u8, 1), rateStreams(ht | 1 << PRXV_STBC_SHIFT));
    try testing.expect(Mode.he_mu.isHe() and !Mode.vht.isHe());
}
