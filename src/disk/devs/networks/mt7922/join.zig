// SPDX-License-Identifier: MIT
//! Joining a network, being on it and leaving it: the wireless requests
//! S2_SETOPTIONS, S2_GETNETWORKINFO, S2_GETSIGNALQUALITY and
//! S2_GETRADIOBANDS, and the frames to and from the access point.
//!
//! **A join** (S2_SETOPTIONS) is answered at once and made after, on the
//! worker, from start to end: a scan for the network, its best access
//! point on the bands asked for taken (or the one asked for; see
//! scan.zig's `Heard`), one that
//! refused or did not answer the last try passed over if the network has
//! another, its entry made in the chip's table (peer.zig); then its
//! channel asked for, the station authenticated - with the open system,
//! or with SAE - the channel given back and asked for again, and the
//! station associated - each frame sent up to three times, an answer
//! waited for after each.
//! Once the access point has the station, the firmware is told the
//! network, and the access point's entry made again with what the
//! association settled.
//!
//! **An open network** is then joined: the channel given back, the unit
//! has its carrier. **A WPA2-Personal network** is joined with
//! wpa.library: the network's key made from the passphrase (and kept for
//! the next join of the same network), the station's RSN element made
//! from the access point's and put into the association request, and a
//! key handshake made before the station authenticates. The access
//! point's EAPOL frames go to it - one that comes before the firmware has
//! been told the network is kept for it until then - and the frames it
//! answers with go out as the station's own; when the chip is through
//! with one, the handshake is told it has gone (`HandshakeSent`). The
//! channel is kept for the handshake until the time the firmware granted
//! it is up. The keys it hands over go into the chip (peer.zig), the
//! pairwise one first: from then on the station's frames to the access
//! point are encrypted. Once the handshake says both are in, the channel
//! is given back and the unit has its carrier. A new group key the access
//! point hands over later goes in the same way.
//!
//! **A WPA3-Personal network** - one whose RSN element offers SAE, alone
//! or beside the pre-shared key - is joined with SAE, wpa.library making
//! the station's elements (with H2E's RSN extension element where the
//! access point has H2E) and the handshake from the passphrase itself;
//! a passphrase given as the key's 64 hex digits can only make the
//! pre-shared key, and joins such a network with that where it offers
//! it. The station authenticates with SAE instead of the open system: the
//! handshake's commit goes out, its frames from the access point go back
//! into it, and its confirm goes out the same way; each is sent again
//! after a wait with no answer, up to three times, and the exchange is
//! through when the access point's confirm checks. The key handshake then
//! runs as above, from the PMK the exchange made.
//!
//! **An OWE network** (Enhanced Open) - one whose RSN element offers OWE,
//! as an open network on 6 GHz does - needs no passphrase: the station
//! authenticates with the open system, its association request carries
//! the public key wpa.library made, and the access point's answer carries
//! its own, from which wpa.library makes the network's key; the key
//! handshake then runs as above, with protected management frames as the
//! access point offers or requires them. An answer without a key the
//! station can take ends the join as a refusal.
//!
//! **On 6 GHz** the firmware is told the access point's power type before
//! the station authenticates (country.zig), and the channel is asked for
//! on 6 GHz's band; the access point's entry and the network go by its
//! HE 6 GHz band capabilities where the other bands have HT (peer.zig).
//!
//! **Protected management frames**, which SAE brings: the integrity group
//! key goes into the chip beside the group key, and is wanted before the
//! port opens. Once the pairwise key is in, the station's leave and its
//! answers to action frames go out protected, the access point's
//! security association query is answered, and a leave or an action
//! frame from the access point counts only as the chip decrypted it - a
//! leave to every station not at all, its integrity check not being
//! made: the beacons' loss ends such a join instead.
//!
//! **What the frames' handlers find** - an answer, a key, a leave - is
//! noted and done by `due` once the worker is back in its loop, as the
//! handlers run inside the worker's waits for the firmware.
//!
//! **The bands** a join may use (S2INFO_Bands) stay with the network
//! asked for, every join after it made on them; changed alone, they move a
//! station on an access point of another band to one of them, joining the
//! network again with what it was asked with.
//!
//! **A network asked for stays wanted** until it is left
//! (S2INFO_Disassociate). Coming off it for any reason but its own leave -
//! put off by the access point, refused, not found, not joined in time,
//! the handshake given up, its beacons gone - the station tries again
//! after a pause: a second, twice as long each time, up to a minute;
//! joining resets it.
//!
//! **While joined**, the signal is the access point's frames' as they
//! come, each a quarter of it, and the link's speed what the two share:
//! HE's or HT's streams on 20 MHz, or the network's fastest rate
//! without. The access point's data frames are counted by how they were
//! sent - without HT, HT, VHT, HE, and HE's best MCS - and the count is
//! said when the station leaves.

const sdk = @import("sdk");
const exec = sdk.exec;
const net = sdk.devices.network;
const ethernet = net.ethernet;
const wireless = sdk.devices.wireless;
const wpa = sdk.wpa;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const _mt = @import("_mt7922.zig");
const mcu = @import("mcu.zig");
const rxd = @import("rxd.zig");
const scan = @import("scan.zig");
const frames = @import("frames.zig");
const peer = @import("peer.zig");
const tx = @import("tx.zig");
const radio = @import("radio.zig");
const country = @import("country.zig");
const Work = _mt.Work;
const say = _mt.say;

/// How long a join may take, from its start to the network joined.
const join_ms = 15_000;
/// The first pause before joining again, and the longest, in seconds.
const pause_first_s = 1;
const pause_most_s = 60;
/// How often a frame of the join is sent, and how long its answer is
/// waited for; how long the firmware may take to grant the channel, and
/// how long it is asked for.
const tries = 3;
const answer_ms = 300;
const grant_ms = 1000;
const channel_ms = 1000;
/// How long the station's leave may take to go out.
const leave_ms = 100;
/// The reasons the station gives when it leaves: it is leaving; it was
/// not let on in time.
const REASON_LEAVING = 3;
const REASON_UNSPECIFIED = 1;

const ETHERTYPE_EAPOL: u16 = 0x888E;
/// The RSN capabilities' bit for protected management frames offered.
const CAPABILITY_MFPC: u32 = 0x0080;
const eapol_max = 512;

/// Where the station stands with a network: being joined; associated,
/// its key handshake under way; joined.
pub const State = enum(u8) { idle, joining, keying, joined };

/// A key the handshake handed over.
const Key = struct {
    bytes: [32]u8 = @splat(0),
    length: u8 = 0,
    index: u8 = 0,
    cipher: u32 = 0,
    due: bool = false,
};

pub const Join = struct {
    state: State = .idle,
    /// The network asked for, and whether a join is to be made.
    wanted: bool = false,
    join_due: bool = false,
    want_ssid: [scan.ssid_max]u8 = @splat(0),
    want_len: usize = 0,
    want_bssid: ?[6]u8 = null,
    /// The bands its access point may be on (S2BANDF_*); 0 for any.
    want_bands: u32 = 0,
    /// The access point that refused the last join, or did not answer.
    refused_by: ?[6]u8 = null,
    want_pass: [wpa.WPA_PASSPHRASE_MAX + 1]u8 = @splat(0),
    /// The pause before the next join, and when it ends.
    pause_s: u32 = pause_first_s,
    retry_waiting: bool = false,
    retry_at: u32 = 0,
    /// When the join under way gives up.
    deadline: u32 = 0,

    /// The access point joined, what the firmware was told of it, the
    /// rate the station's management frames go at; whether its entry is
    /// made and whether the network was told the firmware.
    target: scan.Network = .{},
    facts: peer.Facts = .{},
    rate: u16 = 0,
    entry: bool = false,
    told: bool = false,
    /// The channel: the number it was last asked for under, whether the
    /// firmware granted it, whether it is held and until when.
    token: u8 = 0,
    granted: bool = false,
    holding: bool = false,
    channel_ends: u32 = 0,
    /// The access point's answers.
    auth_answered: bool = false,
    auth_status: u16 = 0,
    assoc_answered: bool = false,
    assoc_status: u16 = 0,
    assoc_aid: u16 = 0,
    /// The signals of its answers, summed, for the firmware's rates.
    signal_sum: i32 = 0,
    signal_count: u8 = 0,
    /// The access point's data frames since the join by how they were
    /// sent - without HT, HT, VHT, HE - and the best HE rate among them.
    sent_as: [4]u32 = @splat(0),
    he_best_mcs: u8 = 0,
    he_best_streams: u8 = 0,

    /// A protected network: its key, and the name and passphrase it was
    /// made from; the station's RSN element; the handshake and its hook.
    protected: bool = false,
    /// It is joined with SAE, or with OWE; its management frames are
    /// protected.
    sae: bool = false,
    owe: bool = false,
    pmf: bool = false,
    /// OWE's key was made from the access point's association answer.
    owe_keyed: bool = false,
    /// What SAE's exchange told through the hook: a frame of it went out,
    /// it is through, the access point refused it with a status.
    sae_moved: bool = false,
    sae_done: bool = false,
    sae_refused: ?u16 = null,
    key: [wpa.WPA_KEY_BYTES]u8 = @splat(0),
    key_ssid: [scan.ssid_max]u8 = @splat(0),
    key_ssid_len: usize = 0,
    key_pass: [wpa.WPA_PASSPHRASE_MAX + 1]u8 = @splat(0),
    key_made: bool = false,
    own_element: [wpa.WPA_ELEMENT_MAX]u8 = @splat(0),
    own_len: usize = 0,
    handshake: ?*wpa.Handshake = null,
    hook: utility.Hook = .{},
    /// An EAPOL frame that came before the handshake could take it.
    eapol: [eapol_max]u8 = @splat(0),
    eapol_len: usize = 0,
    /// Whether the pairwise key, a group key and the integrity group key
    /// are in the chip.
    pairwise_in: bool = false,
    group_in: bool = false,
    integrity_in: bool = false,
    /// The last group key put in, which the integrity key's record
    /// carries again.
    group_kept: Key = .{},

    /// What the handlers noted for `due`: a frame of the handshake's
    /// gone, keys handed over, the handshake done, a leave of the
    /// station's own, the access point's putting it off, its beacons
    /// gone.
    sent_due: bool = false,
    sent_number: u32 = 0,
    pairwise_key: Key = .{},
    group_key: Key = .{},
    integrity_key: Key = .{},
    authorized_due: bool = false,
    leave_due: ?u16 = null,
    thrown_due: ?u16 = null,
    lost_due: bool = false,

    /// A data frame the chip left as an 802.11 one, made an Ethernet one.
    frame: [ethernet.frame_max]u8 = @splat(0),
};

/// The handshake's hook made ready when the worker starts.
pub fn setUp(work: *Work) void {
    work.join.hook = .{ .entry = &handshakeHook, .data = work };
}

/// Whether the unit's frames go out: the station is on a network and the
/// unit is online.
pub fn carrying(work: *const Work) bool {
    return work.join.state == .joined and work.running;
}

/// A stream of HE on 20 MHz with the 0.8 us guard interval, in bit/s:
/// 234 data tones a 13.6 us symbol, at MCS 7, 9 or 11 - the highest of
/// each of the MCS map's sets.
const he_per_stream = [3]u64{ 86_029_411, 114_705_882, 143_382_352 };

/// The fastest the link carries, in bit/s: on HE, 20 MHz with each
/// stream the access point takes at the highest MCS it takes there, the
/// 0.8 us guard interval; on HT, 20 MHz with every stream the station
/// and the access point share, the short guard interval where it has it;
/// without, the network's fastest rate. Before a network is joined, what
/// the card does on 20 MHz: HE's MCS 11 on each stream.
pub fn linkBps(work: *const Work) u64 {
    const join = &work.join;
    const short_guard: u64 = 72_200_000;
    const long_guard: u64 = 65_000_000;
    if (join.state != .joined) return he_per_stream[2] * @max(work.streams, 1);
    const facts = &join.facts;
    if (facts.he) {
        var total: u64 = 0;
        for (0..@min(work.streams, 8)) |stream| {
            const highest = (facts.he_mcs >> @intCast(2 * stream)) & 0x3;
            if (highest == 3) continue;
            total += he_per_stream[highest];
        }
        if (total != 0) return total;
    }
    if (facts.ht) {
        var streams: u64 = 0;
        for (facts.mcs[0..@min(work.streams, 4)]) |bits| {
            if (bits != 0) streams += 1;
        }
        const per_stream = if (facts.ht_info & frames.HT_SGI_20 != 0) short_guard else long_guard;
        return per_stream * @max(streams, 1);
    }
    var fastest: u64 = 0;
    for (join.target.rateList()) |rate| fastest = @max(fastest, rate & 0x7f);
    return fastest * 500_000;
}

/// What a data frame to the access point asks of the chip.
pub fn dataTo(work: *const Work, tid: u8) tx.Data {
    return .{ .wcid = peer.WCID_AP, .tid = tid, .qos = work.join.facts.qos, .protect = work.join.pairwise_in };
}

// --- the requests ---------------------------------------------------------------

/// A wireless request answered: false if it is not one of these.
pub fn request(work: *Work, req: *net.IOSana2Req) bool {
    const sys = work.sys;
    switch (req.req.command) {
        wireless.S2_SETOPTIONS => req.req.err = setOptions(work, req),
        wireless.S2_GETNETWORKINFO => req.req.err = networkInfo(work, req),
        wireless.S2_GETRADIOBANDS => req.req.err = radioBands(work, req),
        wireless.S2_GETSIGNALQUALITY => {
            const quality: ?*wireless.Sana2SignalQuality = @ptrCast(@alignCast(req.stat_data));
            if (quality == null) {
                req.req.err = net.S2ERR_BAD_ARGUMENT;
            } else if (work.join.state != .joined) {
                req.req.err = net.S2ERR_OUTOFSERVICE;
                req.wire_error = net.S2WERR_UNIT_OFFLINE;
            } else {
                quality.?.* = .{ .signal_level = work.join.target.signal, .noise_level = -95 };
            }
        },
        else => return false,
    }
    if (req.req.err == net.S2ERR_OUTOFSERVICE and req.wire_error == 0) req.wire_error = net.S2WERR_UNIT_OFFLINE;
    sys.ReplyMsg(&req.req.message);
    return true;
}

fn copyString(into: []u8, text: [*:0]const u8) ?usize {
    var length: usize = 0;
    while (text[length] != 0) : (length += 1) {
        if (length == into.len) return null;
        into[length] = text[length];
    }
    return length;
}

/// S2_SETOPTIONS: the network to join, or none. The join itself comes
/// after the answer.
fn setOptions(work: *Work, req: *net.IOSana2Req) i8 {
    const join = &work.join;
    const ub = work.base.utility.?;
    const list: [*]const TagItem = @ptrCast(@alignCast(req.data orelse return net.S2ERR_BAD_ARGUMENT));
    if (ub.FindTagItem(wireless.S2INFO_Disassociate, list) != null) {
        join.wanted = false;
        join.join_due = false;
        join.retry_waiting = false;
        if (join.state != .idle) join.leave_due = REASON_LEAVING;
        return 0;
    }
    const bands = bandsAsked(work, list) orelse return net.S2ERR_BAD_ARGUMENT;
    const ssid: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(wireless.S2INFO_SSID, 0, list));
    const name = ssid orelse {
        if (ub.FindTagItem(wireless.S2INFO_Bands, list) == null) return net.S2ERR_BAD_ARGUMENT;
        return changeBands(work, bands);
    };
    var wanted: [scan.ssid_max]u8 = @splat(0);
    const length = copyString(&wanted, name) orelse return net.S2ERR_BAD_ARGUMENT;
    if (length == 0) return net.S2ERR_BAD_ARGUMENT;
    var passphrase: [wpa.WPA_PASSPHRASE_MAX + 1]u8 = @splat(0);
    const given: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(wireless.S2INFO_Passphrase, 0, list));
    if (given) |text| {
        const passphrase_length = copyString(passphrase[0..wpa.WPA_PASSPHRASE_MAX], text) orelse return net.S2ERR_BAD_ARGUMENT;
        if (passphrase_length < wpa.WPA_PASSPHRASE_MIN) return net.S2ERR_BAD_ARGUMENT;
    }
    join.want_ssid = wanted;
    join.want_len = length;
    join.want_pass = passphrase;
    const bssid: ?[*]const u8 = @ptrFromInt(ub.GetTagData(wireless.S2INFO_BSSID, 0, list));
    join.want_bssid = if (bssid) |address| address[0..6].* else null;
    join.want_bands = bands;
    join.wanted = true;
    join.join_due = true;
    join.retry_waiting = false;
    join.pause_s = pause_first_s;
    join.refused_by = null;
    return 0;
}

/// The bands the radio has (S2BANDF_*): 6 GHz where the card has it.
/// Which of its channels are open there is the country's to say, and a
/// join's own scan learns the country before it listens on 6 GHz.
fn bandsOfRadio(work: *const Work) u32 {
    var bands = wireless.S2BANDF_2GHZ;
    if (work.has_5g) bands |= wireless.S2BANDF_5GHZ;
    if (work.has_6g) bands |= wireless.S2BANDF_6GHZ;
    return bands;
}

/// The bands a request's S2INFO_Bands asks for, as far as the radio has
/// them: 0 for any - not given, given as 0, or every one the radio has -
/// and null when it names none of the radio's.
fn bandsAsked(work: *const Work, list: [*]const TagItem) ?u32 {
    const tag = work.base.utility.?.FindTagItem(wireless.S2INFO_Bands, list) orelse return 0;
    const asked: u32 = @truncate(tag.data);
    if (asked == 0) return 0;
    const usable = asked & bandsOfRadio(work);
    if (usable == 0) return null;
    return if (usable == bandsOfRadio(work)) 0 else usable;
}

/// S2INFO_Bands alone: the bands of the network asked for changed. A
/// station on an access point of another band, or joining one, joins the
/// network again; one waiting to join again joins on them when its pause
/// is over.
fn changeBands(work: *Work, bands: u32) i8 {
    const join = &work.join;
    join.want_bands = bands;
    if (!join.wanted or join.state == .idle or join.target.onBands(bands)) return 0;
    join.join_due = true;
    join.retry_waiting = false;
    join.pause_s = pause_first_s;
    join.refused_by = null;
    return 0;
}

/// S2_GETRADIOBANDS: the bands the radio has, as a tag list in the
/// caller's pool.
fn radioBands(work: *Work, req: *net.IOSana2Req) i8 {
    const memory = work.sys.AllocPooled(req.data, 2 * @sizeOf(TagItem)) orelse return net.S2ERR_NO_RESOURCES;
    const tags: [*]TagItem = @ptrCast(@alignCast(memory));
    tags[0] = .{ .tag = wireless.S2INFO_Bands, .data = bandsOfRadio(work) };
    tags[1] = .{};
    req.stat_data = @ptrCast(tags);
    return 0;
}

/// S2_GETNETWORKINFO: the network joined, as one tag list.
fn networkInfo(work: *Work, req: *net.IOSana2Req) i8 {
    const join = &work.join;
    if (join.state != .joined) return net.S2ERR_OUTOFSERVICE;
    const target = &join.target;
    const tag_count = 7;
    const memory: [*]u8 = @ptrCast(work.sys.AllocPooled(req.data, tag_count * @sizeOf(TagItem) + scan.ssid_max + 1 + 6) orelse return net.S2ERR_NO_RESOURCES);
    const tags: [*]TagItem = @ptrCast(@alignCast(memory));
    const name = memory + tag_count * @sizeOf(TagItem);
    @memcpy(name[0..target.ssid_len], target.name());
    name[target.ssid_len] = 0;
    const address = name + scan.ssid_max + 1;
    @memcpy(address[0..6], &target.bssid);
    tags[0] = .{ .tag = wireless.S2INFO_SSID, .data = @intFromPtr(name) };
    tags[1] = .{ .tag = wireless.S2INFO_BSSID, .data = @intFromPtr(address) };
    tags[2] = .{ .tag = wireless.S2INFO_Channel, .data = target.channel };
    tags[3] = .{ .tag = wireless.S2INFO_Signal, .data = @bitCast(@as(isize, target.signal)) };
    tags[4] = .{ .tag = wireless.S2INFO_AuthMode, .data = target.authMode(radio.wpaBase(work)) };
    tags[5] = .{ .tag = wireless.S2INFO_Bands, .data = target.bandFlag() };
    tags[6] = .{};
    req.stat_data = @ptrCast(tags);
    return 0;
}

// --- what is due ---------------------------------------------------------------------

/// What a handler, a request or the clock left to be done, done: true if
/// anything was, as that may leave more.
pub fn due(work: *Work) bool {
    const join = &work.join;
    if (join.leave_due) |reason| {
        join.leave_due = null;
        leave(work, reason, true);
        // The station's own leave wants it no longer; any other comes
        // back after the pause.
        cameOff(work);
        return true;
    }
    if (join.thrown_due) |reason| {
        join.thrown_due = null;
        if (join.state == .idle) return true;
        say(work.sys, "the access point put the station off the network: reason %u", .{@as(u32, reason)});
        leave(work, reason, false);
        cameOff(work);
        return true;
    }
    if (join.lost_due) {
        join.lost_due = false;
        if (join.state == .idle) return true;
        say(work.sys, "the access point's beacons are gone", .{});
        leave(work, REASON_UNSPECIFIED, true);
        cameOff(work);
        return true;
    }
    if (join.sent_due) {
        join.sent_due = false;
        if (join.handshake) |handshake| radio.wpaBase(work).?.HandshakeSent(handshake, join.sent_number);
        return true;
    }
    if (join.pairwise_key.due) {
        if (install(work, &join.pairwise_key, true)) join.pairwise_in = true;
        return true;
    }
    if (join.group_key.due) {
        if (join.pmf and join.group_key.cipher == wpa.WPA_CIPHER_CCMP) {
            join.group_kept = join.group_key;
            join.group_kept.due = false;
        }
        if (install(work, &join.group_key, false)) join.group_in = true;
        return true;
    }
    if (join.integrity_key.due) {
        if (installIntegrity(work)) join.integrity_in = true;
        return true;
    }
    if (join.authorized_due) {
        join.authorized_due = false;
        if (join.state != .keying) return true;
        if (!join.pairwise_in or !join.group_in or (join.pmf and !join.integrity_in)) {
            join.leave_due = REASON_UNSPECIFIED;
            return true;
        }
        giveChannelBack(work);
        joined(work);
        return true;
    }
    if (join.join_due) {
        join.join_due = false;
        run(work);
        return true;
    }
    return false;
}

/// The clock: the join's deadline, the channel's time, the pause before
/// joining again. True while it is still wanted.
pub fn tick(work: *Work) bool {
    const join = &work.join;
    const now = radio.elapsed(work);
    if (join.holding and passed(now, join.channel_ends)) {
        join.holding = false;
        peer.releaseChannel(work, join.token);
    }
    if ((join.state == .joining or join.state == .keying) and passed(now, join.deadline)) {
        say(work.sys, "the network was not joined in time", .{});
        join.leave_due = REASON_UNSPECIFIED;
    }
    if (join.retry_waiting and passed(now, join.retry_at)) {
        join.retry_waiting = false;
        if (join.wanted and join.state == .idle) join.join_due = true;
    }
    return join.holding or join.retry_waiting or join.state == .joining or join.state == .keying;
}

fn passed(now: u32, at: u32) bool {
    const left: i32 = @bitCast(at -% now);
    return left <= 0;
}

/// Off the network without having left it: joined again after the
/// pause, which doubles.
fn cameOff(work: *Work) void {
    const join = &work.join;
    if (!join.wanted) return;
    join.retry_waiting = true;
    join.retry_at = radio.elapsed(work) +% join.pause_s * 1000;
    join.pause_s = @min(join.pause_s * 2, pause_most_s);
    radio.keepTime(work);
}

/// The device is going: the network left.
pub fn stop(work: *Work) void {
    const join = &work.join;
    join.wanted = false;
    join.retry_waiting = false;
    if (join.state != .idle) leave(work, REASON_LEAVING, true);
    dropHandshake(work);
}

// --- joining --------------------------------------------------------------------------

const Failure = error{ Refused, NoChannel, NoAnswer, NoRoom } || peer.Error;

/// The network asked for joined, from the scan for it to its association.
fn run(work: *Work) void {
    const join = &work.join;
    if (join.state != .idle) leave(work, REASON_LEAVING, true);
    const name = join.want_ssid[0..join.want_len];
    radio.scanFor(work, name);
    const wanted_bssid: ?*const [6]u8 = if (join.want_bssid) |*address| address else null;
    const avoided: ?*const [6]u8 = if (join.refused_by) |*address| address else null;
    const found = work.heard.strongest(name, join.want_bands, wanted_bssid, avoided) orelse {
        say(work.sys, "the network asked for was not found", .{});
        return cameOff(work);
    };
    join.target = found.*;
    dropHandshake(work);
    join.protected = found.rsn_len != 0 or found.privacy;
    join.own_len = 0;
    join.sae = false;
    join.owe = false;
    join.pmf = false;
    if (join.protected) join.own_len = prepareKeys(work) orelse return;
    join.facts = peer.factsOf(&join.target, work.streams);
    join.rate = frames.managementRate(&join.target);
    join.signal_sum = 0;
    join.signal_count = 0;
    join.sent_as = @splat(0);
    join.he_best_mcs = 0;
    join.he_best_streams = 0;
    join.eapol_len = 0;
    country.powerFor(work, &join.target);
    join.state = .joining;
    join.deadline = radio.elapsed(work) +% join_ms;
    radio.keepTime(work);
    const of_six: [*:0]const u8 = if (join.target.band == scan.BAND_6G) " of 6 GHz" else "";
    const with_he: [*:0]const u8 = if (join.facts.he) " with HE" else "";
    say(work.sys, "joining on channel %u%s%s, at %d dBm, the best of %u access points heard", .{ @as(u32, join.target.channel), of_six, with_he, @as(i32, join.target.signal), work.heard.countOf(name, join.want_bands) });
    associate(work) catch |failure| {
        say(work.sys, "the network is not joined: %s", .{@as([*:0]const u8, @errorName(failure))});
        if (failure == error.Refused or failure == error.NoAnswer) join.refused_by = join.target.bssid;
        leave(work, REASON_LEAVING, false);
        return cameOff(work);
    };
}

fn associate(work: *Work) Failure!void {
    const join = &work.join;
    try peer.addAccessPoint(work, &join.facts);
    join.entry = true;

    try holdChannel(work);
    if (join.sae) try authenticateSae(work) else try authenticateOpen(work);
    giveChannelBack(work);

    try holdChannel(work);
    join.assoc_answered = false;
    // The RSN element, what wpa.library put after it, and what the key
    // management adds - OWE's public key.
    const rsn_length = if (join.own_len != 0) rsnLengthOf(&join.own_element) else 0;
    var more: [wpa.WPA_ASSOCIATION_MAX]u8 = undefined;
    var more_length: usize = 0;
    if (join.handshake) |handshake| more_length = radio.wpaBase(work).?.AssociationElements(handshake, &more, more.len);
    join.owe_keyed = false;
    const asked = frames.Asked{
        .element = join.own_element[0..rsn_length],
        .extension = join.own_element[rsn_length..join.own_len],
        .more = more[0..more_length],
        .ht = join.facts.ht,
        .streams = work.streams,
        .qos = join.facts.qos,
        .he = join.facts.he,
    };
    for (0..tries) |_| {
        const buffer = tx.frameBuffer(work) orelse return error.NoRoom;
        const length = frames.associationRequest(buffer, &join.target, &work.station, asked);
        if (length == 0) return error.NoRoom;
        tx.sendManagement(work, length, peer.WCID_AP, join.rate);
        if (waitFor(work, &join.assoc_answered, answer_ms)) break;
    }
    if (!join.assoc_answered) return error.NoAnswer;
    if (join.assoc_status != 0) {
        say(work.sys, "the access point refuses the association: status %u", .{@as(u32, join.assoc_status)});
        return error.Refused;
    }
    if (join.owe and !join.owe_keyed) {
        say(work.sys, "the access point's answer has no key OWE can take", .{});
        return error.Refused;
    }

    // What the association settled, from the access point's answer.
    join.facts = peer.factsOf(&join.target, work.streams);
    join.facts.aid = join.assoc_aid;
    if (join.signal_count != 0) {
        join.facts.rcpi = peer.rcpiOf(@intCast(@divTrunc(join.signal_sum, join.signal_count)));
    }
    try peer.associated(work, &join.facts);
    join.told = true;

    if (join.protected) {
        join.state = .keying;
        say(work.sys, "associated, number %u; the key handshake follows", .{@as(u32, join.facts.aid)});
        if (join.eapol_len != 0) {
            const length = join.eapol_len;
            join.eapol_len = 0;
            toHandshake(work, join.eapol[0..length]);
        }
        return;
    }
    giveChannelBack(work);
    joined(work);
}

/// The open system's authentication: its first frame, sent until the
/// access point answers, and its answer.
fn authenticateOpen(work: *Work) Failure!void {
    const join = &work.join;
    join.auth_answered = false;
    for (0..tries) |_| {
        const buffer = tx.frameBuffer(work) orelse return error.NoRoom;
        tx.sendManagement(work, frames.authentication(buffer, &join.target.bssid, &work.station), peer.WCID_AP, join.rate);
        if (waitFor(work, &join.auth_answered, answer_ms)) break;
    }
    if (!join.auth_answered) return error.NoAnswer;
    if (join.auth_status != 0) {
        say(work.sys, "the access point refuses the authentication: status %u", .{@as(u32, join.auth_status)});
        return error.Refused;
    }
}

/// SAE's authentication: the commit sent, then each frame the exchange
/// is at sent again while no answer comes - up to three times each - and
/// waited for afresh whenever an answer moves it on, until the access
/// point's confirm checks, the access point refuses, or the join's time
/// is up.
fn authenticateSae(work: *Work) Failure!void {
    const join = &work.join;
    const wb = radio.wpaBase(work) orelse return error.Refused;
    const handshake = join.handshake orelse return error.Refused;
    join.sae_done = false;
    join.sae_refused = null;
    var sent: u32 = 0;
    var send = true;
    while (true) {
        if (passed(radio.elapsed(work), join.deadline)) return error.NoAnswer;
        if (send) {
            if (sent == tries) return error.NoAnswer;
            sent += 1;
            try keepChannel(work);
            if (!wb.StartAuthentication(handshake)) return error.Refused;
        }
        join.sae_moved = false;
        if (!waitFor(work, &join.sae_moved, answer_ms)) {
            send = true;
            continue;
        }
        if (join.sae_refused) |status| {
            say(work.sys, "the access point refuses SAE's authentication: status %u", .{@as(u32, status)});
            return error.Refused;
        }
        if (join.sae_done) return;
        // An answer moved the exchange on, and its next frame went out
        // with it: that one's answer waited for.
        sent = 1;
        send = false;
    }
}

/// The channel held for another answer's wait: asked for again when its
/// time would run out first.
fn keepChannel(work: *Work) Failure!void {
    const join = &work.join;
    const left: i32 = @bitCast(join.channel_ends -% radio.elapsed(work));
    if (join.holding and left > answer_ms) return;
    giveChannelBack(work);
    try holdChannel(work);
}

/// The network joined: the unit has its carrier.
fn joined(work: *Work) void {
    const join = &work.join;
    join.state = .joined;
    join.pause_s = pause_first_s;
    join.refused_by = null;
    say(work.sys, "joined the network", .{});
    work.base.net.setCarrier(true);
    tx.startWrites(work);
}

/// The network's channel asked for and granted.
fn holdChannel(work: *Work) Failure!void {
    const join = &work.join;
    join.token +%= 1;
    if (join.token == 0) join.token = 1;
    join.granted = false;
    try peer.requestChannel(work, &join.facts, join.token, channel_ms);
    if (!waitFor(work, &join.granted, grant_ms)) {
        peer.releaseChannel(work, join.token);
        return error.NoChannel;
    }
    join.holding = true;
    join.channel_ends = radio.elapsed(work) +% channel_ms;
}

fn giveChannelBack(work: *Work) void {
    const join = &work.join;
    if (!join.holding) return;
    join.holding = false;
    peer.releaseChannel(work, join.token);
}

/// Until `flag` is set by what comes in, or `ms` milliseconds have gone:
/// whether it was.
fn waitFor(work: *Work, flag: *const bool, ms: u32) bool {
    const ends = radio.elapsed(work) +% ms;
    while (true) {
        _ = mcu.takeEvents(work, 0);
        if (flag.*) return true;
        if (passed(radio.elapsed(work), ends)) return false;
        work.pause(1000);
    }
}

/// The network left, or the join given up: the access point told if
/// `tell`, the firmware's records ended, the unit without a carrier.
fn leave(work: *Work, reason: u16, tell: bool) void {
    const join = &work.join;
    if (tell and join.entry) {
        if (tx.frameBuffer(work)) |buffer| {
            const protect = join.pmf and join.pairwise_in;
            tx.sendManagement(work, frames.deauthentication(buffer, &join.target.bssid, &work.station, reason, protect), peer.WCID_AP, join.rate);
            // The entry it goes by is kept until it has gone.
            work.pause(leave_ms * 1000);
            _ = mcu.takeEvents(work, 0);
        }
    }
    giveChannelBack(work);
    if (join.group_in) peer.removeGroupKey(work);
    join.pairwise_in = false;
    join.group_in = false;
    join.integrity_in = false;
    if (join.entry) peer.left(work, &join.facts, join.told);
    join.entry = false;
    join.told = false;
    dropHandshake(work);
    country.powerFor(work, null);
    const was = join.state;
    join.state = .idle;
    if (was == .joined) {
        work.base.net.setCarrier(false);
        const sent = &join.sent_as;
        if (sent[3] != 0) {
            say(work.sys, "the access point's frames: %u without HT, %u HT, %u VHT, %u HE (up to MCS %u, %u streams)", .{ sent[0], sent[1], sent[2], sent[3], @as(u32, join.he_best_mcs), @as(u32, join.he_best_streams) });
        } else if (sent[0] | sent[1] | sent[2] != 0) {
            say(work.sys, "the access point's frames: %u without HT, %u HT, %u VHT", .{ sent[0], sent[1], sent[2] });
        }
    }
}

// --- what comes in ---------------------------------------------------------------------

/// A frame the chip received while the station is joining or on a
/// network.
pub fn frame(work: *Work, received: rxd.Received) void {
    const join = &work.join;
    if (join.state == .idle) return;
    if (join.state == .joined and received.wcid == peer.WCID_AP and received.signal != -128) {
        // The signal now: each frame from the access point a quarter of it.
        const before: i32 = join.target.signal;
        join.target.signal = @intCast(@divTrunc(3 * before + received.signal, 4));
    }
    const bytes = received.frame;
    if (received.translated) {
        if (received.wcid == peer.WCID_AP) {
            countSent(join, received);
            dataIn(work, bytes);
        }
        return;
    }
    if (bytes.len < frames.header_bytes) return;
    switch (bytes[0] & 0x0c) {
        // Data the chip left as it was.
        0x08 => {
            if (received.wcid != peer.WCID_AP) return;
            countSent(join, received);
            const length = frames.ethernetOf(&join.frame, bytes, received.decrypted);
            if (length != 0) dataIn(work, join.frame[0..length]);
        },
        0x00 => management(work, received),
        else => {},
    }
}

/// A data frame from the access point counted by how it was sent.
fn countSent(join: *Join, received: rxd.Received) void {
    if (join.state != .joined) return;
    const kind: usize = switch (received.mode) {
        .none => return,
        .cck, .ofdm => 0,
        .ht, .ht_greenfield => 1,
        .vht => 2,
        else => if (received.mode.isHe()) 3 else return,
    };
    join.sent_as[kind] +|= 1;
    if (kind == 3) {
        join.he_best_mcs = @max(join.he_best_mcs, received.mcs);
        join.he_best_streams = @max(join.he_best_streams, received.streams);
    }
}

fn management(work: *Work, received: rxd.Received) void {
    const join = &work.join;
    const bytes = received.frame;
    const bssid = &join.target.bssid;
    const own = &work.station;
    if (frames.authenticationAnswer(bytes, bssid, own)) |status| {
        if (join.state != .joining or join.auth_answered) return;
        join.auth_status = status;
        join.auth_answered = true;
        heardAt(work, received.signal);
        return;
    }
    if (frames.associationAnswer(bytes, bssid, own)) |answer| {
        if (join.state != .joining or join.assoc_answered) return;
        join.assoc_status = answer.status;
        join.assoc_aid = answer.aid;
        join.assoc_answered = true;
        heardAt(work, received.signal);
        if (answer.status == 0) {
            // OWE's key, from the access point's public key in it.
            if (join.owe) {
                if (join.handshake) |handshake| join.owe_keyed = radio.wpaBase(work).?.AssociationResponse(handshake, answer.elements.ptr, @intCast(answer.elements.len));
            }
            // Its rates, HT and QoS as the answer gives them.
            join.target.rates_len = 0;
            join.target.ht = false;
            join.target.wmm = false;
            _ = scan.readElements(&join.target, answer.elements);
        }
        return;
    }
    if (frames.saeFrame(bytes, bssid, own)) |body| {
        if (join.state != .joining or !join.sae) return;
        const handshake = join.handshake orelse return;
        heardAt(work, received.signal);
        radio.wpaBase(work).?.AuthenticationFrame(handshake, body.ptr, @intCast(body.len));
        return;
    }
    // Under protected management frames, once the keys are in, only what
    // the chip decrypted counts.
    const guarded = join.pmf and join.pairwise_in;
    if (frames.leaveReason(bytes, bssid, own)) |reason| {
        if (guarded and !frames.trusted(bytes, received.decrypted)) return;
        join.thrown_due = reason;
        return;
    }
    if (join.state == .joining or bytes[0] != frames.FC_ACTION) return;
    if (bytes[1] & frames.FC1_PROTECTED != 0 and !received.decrypted) return;
    if (guarded and !frames.trusted(bytes, received.decrypted)) return;
    const buffer = tx.frameBuffer(work) orelse return;
    var length = frames.declineBlockAck(buffer, bytes, bssid, own, guarded);
    if (length == 0 and guarded) length = frames.answerQuery(buffer, bytes, bssid, own);
    if (length != 0) tx.sendManagement(work, length, peer.WCID_AP, join.rate);
}

fn heardAt(work: *Work, signal: i8) void {
    const join = &work.join;
    if (signal == -128) return;
    join.signal_sum += signal;
    join.signal_count += 1;
}

/// An Ethernet frame from the network: an EAPOL one to the handshake,
/// every other to the unit once the network is joined.
fn dataIn(work: *Work, packet: []const u8) void {
    const join = &work.join;
    if (packet.len < ethernet.header_bytes) return;
    if (mcu.getBe16(packet, 12) == ETHERTYPE_EAPOL) {
        const eapol = packet[ethernet.header_bytes..];
        if (join.state == .joining) {
            // Kept until the firmware has been told the network.
            if (eapol.len > join.eapol.len) return;
            @memcpy(join.eapol[0..eapol.len], eapol);
            join.eapol_len = eapol.len;
            return;
        }
        return toHandshake(work, eapol);
    }
    if (join.state == .joined and work.running) work.base.net.receive(packet);
}

fn toHandshake(work: *Work, eapol: []const u8) void {
    const handshake = work.join.handshake orelse return;
    radio.wpaBase(work).?.HandshakeFrame(handshake, eapol.ptr, @intCast(eapol.len));
}

/// The firmware has the channel asked for under `token`.
pub fn granted(work: *Work, token: u8) void {
    if (token == work.join.token) work.join.granted = true;
}

/// The firmware no longer hears the network's beacons.
pub fn beaconsLost(work: *Work) void {
    if (work.join.state != .idle) work.join.lost_due = true;
}

/// A frame of the handshake's is through the chip.
pub fn frameGone(work: *Work, number: u32) void {
    const join = &work.join;
    if (join.handshake == null) return;
    join.sent_number = number;
    join.sent_due = true;
}

// --- the handshake -------------------------------------------------------------------

/// What the handshake asks, from inside StartAuthentication,
/// AuthenticationFrame, HandshakeFrame and HandshakeSent: a frame sent at
/// once, everything else noted - for `due`, or for SAE's wait.
fn handshakeHook(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = object;
    const work: *Work = @ptrCast(@alignCast(hook.data.?));
    const join = &work.join;
    const asked: *const wpa.HandshakeMessage = @ptrCast(@alignCast(message orelse return 0));
    switch (asked.kind) {
        wpa.WPAHM_SEND => {
            const sent = (asked.data orelse return 0)[0..asked.length];
            const buffer = tx.frameBuffer(work) orelse return 0;
            if (sent.len > ethernet.frame_max) return 0;
            @memcpy(buffer[0..sent.len], sent);
            var data = dataTo(work, tx.TID_VOICE);
            data.number = asked.number;
            tx.sendData(work, sent.len, data);
        },
        wpa.WPAHM_AUTHENTICATE => {
            const body = (asked.data orelse return 0)[0..asked.length];
            const buffer = tx.frameBuffer(work) orelse return 0;
            const length = frames.authenticationWith(buffer, &join.target.bssid, &work.station, body);
            if (length == 0) return 0;
            tx.sendManagement(work, length, peer.WCID_AP, join.rate);
            join.sae_moved = true;
        },
        wpa.WPAHM_AUTHENTICATED => {
            join.sae_done = true;
            join.sae_moved = true;
        },
        wpa.WPAHM_PAIRWISEKEY, wpa.WPAHM_GROUPKEY => {
            const key = if (asked.kind == wpa.WPAHM_PAIRWISEKEY)
                &join.pairwise_key
            else if (asked.cipher == wpa.WPA_CIPHER_AES_128_CMAC)
                &join.integrity_key
            else
                &join.group_key;
            const length = @min(asked.length, key.bytes.len);
            @memcpy(key.bytes[0..length], (asked.data orelse return 0)[0..length]);
            key.length = @intCast(length);
            key.index = @truncate(asked.index);
            key.cipher = asked.cipher;
            key.due = true;
        },
        wpa.WPAHM_AUTHORIZED => join.authorized_due = true,
        wpa.WPAHM_LEAVE => {
            // SAE's exchange given up is its authentication refused; any
            // other leave is the handshake's.
            if (join.state == .joining and join.sae and !join.sae_done) {
                join.sae_refused = @truncate(asked.reason);
                join.sae_moved = true;
            } else join.leave_due = @truncate(asked.reason);
        },
        else => {},
    }
    return 0;
}

/// A protected network's side made ready: wpa.library opened, the
/// station's elements made from the access point's - SAE where the
/// network offers it, then OWE, else the pre-shared key - the network's
/// key made (or the one kept) for the pre-shared key, and the handshake
/// made. The station elements' length; null, said in the log, when the
/// network can't be joined.
fn prepareKeys(work: *Work) ?usize {
    const join = &work.join;
    const sys = work.sys;
    const found = &join.target;
    const wb = radio.wpaBase(work) orelse {
        say(sys, "a protected network needs LIBS:wpa.library", .{});
        return null;
    };
    if (found.rsn_len == 0) {
        say(sys, "the network is WEP or WPA: only WPA2 and WPA3 are joined", .{});
        return null;
    }
    const offered = found.security(wb) orelse wpa.Security{};
    const passphrase: [*:0]const u8 = @ptrCast(&join.want_pass);
    const pass_length = lengthOf(passphrase);
    if (pass_length == 0 and offered.managements & wpa.WPA_AKM_OWE == 0) {
        say(sys, "the network is protected, and no passphrase was given", .{});
        return null;
    }
    // OWE needs no passphrase. SAE takes one as it is: the key's 64 hex
    // digits make only the pre-shared key.
    var managements: u32 = wpa.WPA_AKM_OWE;
    if (pass_length != 0) managements |= if (pass_length < wpa.WPA_PASSPHRASE_MAX) wpa.WPA_AKM_PSK | wpa.WPA_AKM_SAE else wpa.WPA_AKM_PSK;
    const extension: ?[*]const u8 = if (found.rsnxe_len != 0) &found.rsnxe else null;
    const own_length = wb.StationElement(&found.rsn, extension, managements, &join.own_element, join.own_element.len);
    if (own_length == 0) {
        say(sys, "the network asks for a security this station can't do (WPA2- or WPA3-Personal or OWE, with CCMP, is)", .{});
        return null;
    }
    var chosen: wpa.Security = .{};
    if (!wb.ParseSecurity(&join.own_element, &chosen)) return null;
    join.sae = chosen.managements == wpa.WPA_AKM_SAE;
    join.owe = chosen.managements == wpa.WPA_AKM_OWE;
    join.pmf = chosen.capabilities & CAPABILITY_MFPC != 0 and offered.capabilities & CAPABILITY_MFPC != 0;
    const name = found.name();
    var tags: [12]TagItem = @splat(.{});
    var count: usize = 0;
    if (join.sae) {
        say(sys, "the network is joined with WPA3-Personal (SAE%s)", .{@as([*:0]const u8, if (own_length > rsnLengthOf(&join.own_element)) ", hash to element" else "")});
        tags[count] = .{ .tag = wpa.WPAH_Password, .data = @intFromPtr(passphrase) };
        tags[count + 1] = .{ .tag = wpa.WPAH_Ssid, .data = @intFromPtr(name.ptr) };
        tags[count + 2] = .{ .tag = wpa.WPAH_SsidLength, .data = name.len };
        count += 3;
    } else if (join.owe) {
        say(sys, "the network is joined with OWE (Enhanced Open)", .{});
    } else {
        const kept = join.key_made and join.key_ssid_len == name.len and
            scan.sameBytes(join.key_ssid[0..name.len], name) and scan.sameBytes(&join.key_pass, &join.want_pass);
        if (!kept) {
            join.key_made = false;
            if (!wb.PassphraseKey(passphrase, name.ptr, @intCast(name.len), &join.key)) {
                say(sys, "the passphrase makes no key: 8 to 63 characters, or 64 hex digits", .{});
                return null;
            }
            @memcpy(join.key_ssid[0..name.len], name);
            join.key_ssid_len = name.len;
            join.key_pass = join.want_pass;
            join.key_made = true;
        }
        tags[count] = .{ .tag = wpa.WPAH_Key, .data = @intFromPtr(&join.key) };
        count += 1;
    }
    if (extension) |element| {
        tags[count] = .{ .tag = wpa.WPAH_NetworkExtension, .data = @intFromPtr(element) };
        count += 1;
    }
    const rest = [_]TagItem{
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&found.bssid) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&work.station) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&join.own_element) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&found.rsn) },
        .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&join.hook) },
    };
    @memcpy(tags[count..][0..rest.len], &rest);
    join.handshake = wb.CreateHandshake(&tags) orelse {
        say(sys, "the key handshake could not be made", .{});
        return null;
    };
    return own_length;
}

/// The length of an RSN element, from its length byte.
fn rsnLengthOf(element: []const u8) usize {
    return @as(usize, element[1]) + 2;
}

/// The length of a string, up to its zero.
fn lengthOf(text: [*:0]const u8) usize {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return length;
}

/// The handshake given up, and what it left undone with it.
fn dropHandshake(work: *Work) void {
    const join = &work.join;
    if (join.handshake) |handshake| radio.wpaBase(work).?.DeleteHandshake(handshake);
    join.handshake = null;
    join.sent_due = false;
    join.authorized_due = false;
    join.eapol_len = 0;
    join.sae_moved = false;
    join.sae_done = false;
    join.sae_refused = null;
    join.owe_keyed = false;
    wipe(&join.pairwise_key);
    wipe(&join.group_key);
    wipe(&join.integrity_key);
    wipe(&join.group_kept);
}

/// A key the handshake handed over put into the chip, and wiped: whether
/// it went in. One that does not leaves the network.
fn install(work: *Work, key: *Key, pairwise: bool) bool {
    defer wipe(key);
    const cipher = peer.cipherId(key.cipher) orelse {
        say(work.sys, "the network's key is of a cipher the card is not given", .{});
        work.join.leave_due = REASON_UNSPECIFIED;
        return false;
    };
    peer.installKey(work, pairwise, cipher, key.index, key.bytes[0..key.length]) catch |failure| {
        say(work.sys, "the card does not take the key: %s", .{@as([*:0]const u8, @errorName(failure))});
        work.join.leave_due = REASON_UNSPECIFIED;
        return false;
    };
    return true;
}

/// The integrity group key put into the chip with the group key kept,
/// and wiped: whether it went in. One that does not leaves the network.
fn installIntegrity(work: *Work) bool {
    const join = &work.join;
    defer wipe(&join.integrity_key);
    const group = &join.group_kept;
    const integrity = &join.integrity_key;
    peer.installIntegrityKey(work, group.index, group.bytes[0..group.length], integrity.bytes[0..integrity.length]) catch |failure| {
        say(work.sys, "the card does not take the integrity key: %s", .{@as([*:0]const u8, @errorName(failure))});
        join.leave_due = REASON_UNSPECIFIED;
        return false;
    };
    return true;
}

fn wipe(key: *Key) void {
    const bytes: [*]volatile u8 = @ptrCast(&key.bytes);
    @memset(bytes[0..key.bytes.len], 0);
    key.* = .{};
}
