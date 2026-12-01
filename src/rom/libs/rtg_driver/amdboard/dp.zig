//! DisplayPort's main link from a DIG back end: the sink's link settings
//! read over its AUX channel, the link trained, and the stream on it
//! blanked and sent again - as a link is taken down and brought up
//! (link_set_dpms_off, link_set_dpms_on), for 8b/10b links.
//!
//! **The sink** (`readSink`): its capabilities and those of repeaters on
//! its cable (`aux.readCapabilities`) - the training patterns it takes,
//! how long it wants between a pattern and the read of its status - the
//! rate, lanes and down-spread it was last trained at (DPCD 100h, 101h,
//! 107h), which the back end's lanes must agree with, and what the source
//! told it of itself (300h-30Bh), told it again before a training, as a
//! sink may forget it asleep. Repeaters on its cable (LTTPR) are in
//! transparent mode, as that read leaves them, and the link is trained
//! with the sink through them.
//!
//! **The PHY on** (`phyOn`): the back end told its lanes and to advance
//! its scrambler, the video BIOS's transmitter table run - by the display
//! controller - to switch the PHY on for DisplayPort at the link's symbol
//! clock (the rate times 27 MHz), the sink told to wake (D0), and its
//! panel mode put back to the default where it was set (10Ah) - the back
//! end's is, as the PHY goes off. **Off** (`phyOff`): the sink told to
//! sleep (D3) - the two go together, as a sink that loses its lock awake
//! asks the source to look - the PHY switched off where the back end is
//! on, and the back end's training pattern, its training's end and its
//! panel mode cleared.
//!
//! **A training** (`train`): the PHY on, the sink taken out of training
//! (102h to 0), repeaters on the cable put in transparent mode again
//! (F0003h) - whatever trained the link last may have left them in the
//! other - the sink told 8b/10b (108h) and the link's down-spread, lanes
//! - with enhanced framing - and rate. Then **clock recovery**: the back
//! end sends the first training pattern, and each round the lanes' drive
//! is set by the transmitter table - once a lane, as the table is asked -
//! and told the sink (the pattern with its scrambling off and each lane's
//! drive, in one write at first, the drive alone after), the sink's wait
//! let pass and its lanes' status and adjust requests read (202h-207h; a
//! read that does not go through leaves the last), until every lane has
//! its clock - or the swing is at its most, or the sink asked for the
//! swing it has five rounds running, or a hundred rounds have gone. The
//! drive is what the sink asks for, the most any lane asks for on all of
//! them, with no more pre-emphasis than the swing leaves room for: the
//! two add up to 3 levels at the most. Then **equalization**: the highest
//! of the second, third and fourth patterns the source and the sink both
//! take, six rounds at the most, until every lane is equalized with its
//! symbols locked and the lanes are aligned - a lane that loses its clock
//! ends it. The sink taken out of training again; where it trained - and
//! at RBR whether or not - the back end sends the stream's idle pattern -
//! its training done, its framing and scrambler as a stream has them -
//! and 5 ms after a training the sink's status is read again, every lane
//! still locked. A training that fails is said on the log - what it
//! ended in, its rounds, the drive and the sink's status - and has the
//! PHY switched off and the same settings tried again 100, 150 and 200
//! ms later, four times in all; the last leaves the PHY on.
//!
//! **The stream** on the front end's DisplayPort block (`blank`,
//! `unblank`): stopped at the next vertical blank and waited for, its
//! steering FIFO held in reset, and 60 ms let pass, sent or not - some
//! sinks need the time to see it gone. Sent again: one pixel a clock,
//! its M and N - N 0x8000, M the pixel clock to the link's symbol clock
//! as N, measured on by the hardware from there - written, the stream
//! waited for to be off, its steering FIFO reset, and the stream
//! switched on, which the hardware does at the next frame; the front
//! end's FIFO is started after it, by the caller.
//!
//! **The link's size** for a mode (`largest`, `pick`): the largest a
//! link to the sink can be - the fastest rate and the most lanes the
//! sink names (DPCD 001h, 002h), each rounded down to one a link has, at
//! no more than the connector is wired for as the BIOS says it
//! (GPUConnector): HBR3 where it says nothing or 8100 Mbit/s a lane,
//! HBR2 where it says 5400, HBR where it says less; on no more lanes
//! than the socket leaves DisplayPort - two on a USB-C socket that USB
//! shares; and where repeaters are on the cable, through them: on no
//! more lanes than they name, at no faster a rate than their fastest of
//! 8b/10b - unless they take one of 128b/132b's, all faster - each where
//! their capabilities are of DPCD 1.4 or later, which say them. Within
//! it, the smallest that carries the mode's pixels at 24 bits each, the
//! link carrying 8 bits a symbol: from one lane at RBR, the lanes
//! doubled before the rate is raised.
//!
//! **The stream's attributes** (MSA, `tellTiming`): the line's and the
//! frame's lengths, where the picture starts from the syncs, the syncs'
//! widths and polarities - set where a pulse goes low - and the
//! picture's size; MISC0 8 bits a colour, RGB, its range - limited
//! (CEA) or full - as it was, which `tellRange` sets; MISC1 neither
//! colorimetry in a VSC packet nor Y-only; the secondary data packets
//! not split. The encoder packs the pixels as MISC0 says - RGB at 8 bits
//! a colour, the frames' own - whatever it sent them at before: a
//! firmware may light a monitor at 10 bits, and a sink told one depth
//! and sent another shows nothing.
//!
//! **A lost link** (`linkLost`): the sink's status read (200h-207h), and
//! the link lost where a lane it is sent on has lost its clock, its
//! equalization or its symbols' lock, or the lanes are no longer aligned,
//! while the sink is awake (600h D0) - as a sink plugged in again reads -
//! as the vendor checks a link for its loss
//! (hpd_rx_irq_check_link_loss_status). A link trained for a sink no one
//! trained before says 0.5 % down-spread, as every link the firmware
//! trains does.
//!
//! Not done: a sink that asks to adjust the drive after its training
//! (POST_LT_ADJ_REQ) is not granted it; FEC; 128b/132b links; repeaters
//! trained one by one (non-transparent mode), which a video BIOS may ask
//! for.

const sdk = @import("sdk");
const exec = sdk.exec;
const reg = sdk.hardware.mmio.reg;
const tags = sdk.rtg.tags;
const err = sdk.rtg.errors;
const dcn = @import("dcn.zig");
const dmub = @import("dmub.zig");
const aux = @import("aux.zig");
const mode = @import("mode.zig");

// --- the sink's registers (its DPCD) --------------------------------------------------

const dpcd_link_rate = 0x100;
const dpcd_lane_count = 0x101;
const dpcd_pattern = 0x102;
const dpcd_lane0_drive = 0x103;
const dpcd_spread = 0x107;
const dpcd_coding = 0x108;
const dpcd_edp_config = 0x10a;
const dpcd_sink_count = 0x200;
const dpcd_lane_status = 0x202;
const dpcd_source = 0x300;
const dpcd_power = 0x600;

/// In the receiver's capabilities: its DPCD revision, its fastest rate,
/// its most lanes with what it takes of training, its down-spread with
/// the fourth pattern, and how long it wants between a pattern and its
/// status read.
const caps_revision = 0;
const caps_rate = 1;
const caps_lanes = 2;
const caps_spread = 3;
const caps_interval = 0xe;
const lanes_mask: u8 = 0x1f;
const takes_tps3: u8 = 1 << 6;
const takes_tps4: u8 = 1 << 7;
const interval_mask: u8 = 0x7f;
const revision_12: u8 = 0x12;

/// LANE_COUNT_SET's enhanced framing; the coding 8b/10b; the panel mode
/// bit of the eDP configuration; the power states, and their field.
const enhanced_framing: u8 = 1 << 7;
const coding_8b10b: u8 = 1;
const edp_panel_mode: u8 = 1 << 0;
const power_d0: u8 = 1;
const power_d3: u8 = 2;
const power_mask: u8 = 0x7;

/// A training pattern's value in 102h: its number, the fourth's 7, and
/// scrambling off - with the first three, not the fourth.
const pattern_scrambling_off: u8 = 1 << 5;
const pattern_values = [4]u8{ 1, 2, 3, 7 };

/// A lane's status nibble: its clock recovered, equalized, its symbols
/// locked; the lanes' alignment; a lane's drive in 103h: the swing, its
/// most reached, the pre-emphasis, its most reached; an adjust request's
/// swing and pre-emphasis.
const lane_clock: u8 = 1 << 0;
const lane_equalized: u8 = 1 << 1;
const lane_locked: u8 = 1 << 2;
const lanes_aligned: u8 = 1 << 0;
const swing_most_reached: u8 = 1 << 2;
const emphasis_shift = 3;
const emphasis_most_reached: u8 = 1 << 5;
const most_level: u8 = 3;

/// How many bytes of the source's own the sink holds at 300h; of the
/// status read from 200h and from 202h.
pub const source_bytes = 12;
const status_bytes = 8;
const lane_status_bytes = 6;

// --- the engine's registers, in 32-bit words from its third address ----------------

/// A DisplayPort block, a link's stride apart: the link's control, the
/// stream's pixel format, the lanes, the stream's control and its
/// steering FIFO, the alternate scrambler reset, the stream's M/N timing
/// and its N and M, the link's framing, the PHY's control, its training
/// pattern, its PRBS and its scrambler.
const dp_link_control = 0x2108;
const dp_pixel_format = 0x2109;
const dp_config = 0x210b;
const dp_stream = 0x210c;
const dp_steer = 0x210d;
const dp_internal = 0x210f;
const dp_vid_timing = 0x2110;
const dp_vid_n = 0x2111;
const dp_vid_m = 0x2112;
const dp_framing = 0x2113;
/// The stream's attributes: MISC0 (in the colorimetry register's top
/// byte), MISC1, the timing in four words, and the splitting of the
/// secondary data packets.
const dp_msa_colorimetry = 0x210a;
const dp_msa_misc = 0x210e;
const dp_msa_timing_totals = 0x214c;
const dp_msa_timing_starts = 0x214d;
const dp_msa_timing_syncs = 0x214e;
const dp_msa_timing_size = 0x214f;
const dp_sec_framing4 = 0x2130;
const dp_phy_control = 0x2117;
const dp_training_pattern = 0x2118;
const dp_prbs = 0x211d;
const dp_scrambler = 0x211e;
/// The back end's enable, a link's stride apart.
const dig_back_enable = 0x20b2;
const link_stride = 0x100;

const training_complete: u32 = 1 << 4;
const two_pixels_a_clock: u32 = 1 << 30;
const lanes_field: u32 = 0x3;
const stream_enable: u32 = 1 << 0;
const stream_defer_mask: u32 = 0x3 << 8;
const stream_defer_blank: u32 = 2 << 8;
const stream_status: u32 = 1 << 16;
const steer_reset: u32 = 1 << 0;
const m_n_generate: u32 = 1 << 8;
const n_multiply_mask: u32 = 0x3 << 10;
const m_n_mask: u32 = 0x00ff_ffff;
const idle_interval_mask: u32 = 0x3_ffff;
const idle_interval: u32 = 0x2000;
const vbid_off: u32 = 1 << 24;
const enhanced_frames: u32 = 1 << 28;
const phy_bypass: u32 = 1 << 16;
const prbs_enable: u32 = 1 << 0;
const scrambler_advance: u32 = 1 << 4;
const scrambler_count_mask: u32 = 0x3ff << 8;
const scrambler_count: u32 = 0x1ff << 8;
const back_enable: u32 = 1 << 0;
/// MISC0's: 8 bits a colour, and the CEA range (limited); MISC1's:
/// colorimetry in a VSC packet, Y-only; in the syncs' word, a pulse that
/// goes low, the horizontal's 16 bits above the vertical's; the high
/// half of a timing word; the secondary data packets split.
const misc0_8_bits: u32 = 1 << 5 << 24;
const misc0_limited: u32 = 1 << 3 << 24;
/// The pixel format's encoding - RGB is 0 - and its component depth, in
/// steps of 6, 8, 10, 12 and 16 bits a colour from 0: what MISC0 says.
const pixel_encoding_mask: u32 = 0x7;
const component_depth_mask: u32 = 0x7 << 24;
const component_depth_8_bits: u32 = 1 << 24;
const misc1_vsc: u32 = 1 << 6;
const misc1_y_only: u32 = 1 << 7;
const sync_goes_low: u32 = 1 << 15;
const msa_high_shift = 16;
const sdp_splitting: u32 = 1 << 0;

/// The first M/N's N, as the stream is sent.
const n_vid: u32 = 0x8000;

/// The slowest rate, RBR: a link at it sends the idle pattern after a
/// training that failed too.
const rate_rbr: u8 = 0x06;

/// DOWNSPREAD_CTRL's 0.5 % down-spread at 30 kHz (107h): what a link
/// trained for a sink no one trained before says, as the firmware's own
/// links do (dp_decide_lt_settings).
pub const half_percent_spread: u8 = 0x10;

// --- the transmitter table's parameters -----------------------------------------------

/// The transmitter's actions; DisplayPort as the table numbers links;
/// its revision whose last bytes are reserved; the later revisions'
/// byte for an HPO encoder, none - for DisplayPort, and for the drive,
/// whose call names no link.
const transmitter_off: u8 = 0;
const transmitter_on: u8 = 1;
const transmitter_drive: u8 = 11;
const table_mode_dp: u8 = 0;
const transmitter_revision_short = 6;
const no_dp_hpo: u8 = 0xf4;
const no_hpo: u8 = 0xf6;

/// The PHY as the transmitter table is asked about it: its number, the
/// hot-plug line as the tables number it (from 1, 0 for none), the
/// connector's object number, and the table's revision.
pub const Transmitter = struct {
    phy: u32 = 0,
    hpd_select: u8 = 0,
    connector_object: u8 = 0,
    revision: u32 = 0,
};

// --- the waits ----------------------------------------------------------------------

/// How long the stream is waited for to stop when blanked, and when sent
/// again; how long a blanked sink is given; the training's attempts, the
/// first wait after a failed one and how it grows; its rounds; the wait
/// before the status is read again after it.
const blank_wait_us: u64 = 102_000;
const unblank_wait_us: u64 = 50_000;
const blank_settle_us: u64 = 60_000;
const attempts = 4;
const retry_wait_us: u64 = 100_000;
const retry_wait_step_us: u64 = 50_000;
const clock_rounds_most = 100;
const same_swing_most = 5;
const equalize_rounds_most = 6;
const idle_settle_us: u64 = 5_000;

// --- the link ------------------------------------------------------------------------

/// The link as the sink was last trained at, read before it goes down:
/// the AUX line, the sink's capabilities and those of the repeaters on
/// its cable - all 0 where there are none - its rate (LINK_BW_SET: 0.27
/// Gbit/s a lane), lanes and down-spread control, and what the source
/// told it of itself.
pub const Link = struct {
    line: u32 = 0,
    caps: [aux.receiver_caps_bytes]u8 = @splat(0),
    repeaters: [aux.repeater_caps_bytes]u8 = @splat(0),
    rate: u8 = 0,
    lanes: u8 = 0,
    spread: u8 = 0,
    source: [source_bytes]u8 = @splat(0),
};

/// A lane's drive: its voltage swing and pre-emphasis levels, 0 to 3.
pub const Drive = struct {
    swing: u8 = 0,
    emphasis: u8 = 0,
};

fn at(engine: dcn.Engine, link: u32, offset: u32) *volatile u32 {
    return reg(engine.registers + (@as(usize, engine.block) + offset + link * link_stride) * 4);
}

/// Wait until `register` holds `wanted` under `mask`, for `limit_us` at
/// the most: whether it did.
fn until(engine: dcn.Engine, register: *volatile u32, mask: u32, wanted: u32, limit_us: u64) bool {
    const deadline = engine.sys.UptimeUs() + limit_us;
    while (register.* & mask != wanted) {
        if (engine.sys.UptimeUs() > deadline) return false;
        dcn.pause(engine.sys, 10);
    }
    return true;
}

/// Whether `rate` (LINK_BW_SET) is an 8b/10b rate taken here: RBR, HBR,
/// HBR2 or HBR3.
pub fn takesRate(rate: u8) bool {
    return rate == 0x06 or rate == 0x0a or rate == 0x14 or rate == 0x1e;
}

/// Whether `lanes` is a lane count a link has: 1, 2 or 4.
pub fn takesLanes(lanes: u8) bool {
    return lanes == 1 or lanes == 2 or lanes == 4;
}

/// The link's symbol clock for `rate` in kHz: the rate times 27 MHz.
pub fn symbolKhz(rate: u8) u32 {
    return @as(u32, rate) * 27_000;
}

// --- the link's size -----------------------------------------------------------------

/// A link's size: its rate (LINK_BW_SET) and its lanes.
pub const Size = struct {
    rate: u8 = 0,
    lanes: u8 = 0,
};

/// The 8b/10b rates, slowest first - RBR, HBR, HBR2, HBR3 - and the lane
/// counts; the speeds a connector's lanes are wired for, in Mbit/s, that
/// HBR2 and HBR3 want.
const rates = [_]u8{ rate_rbr, 0x0a, 0x14, 0x1e };
const lane_counts = [_]u8{ 1, 2, 4 };
const hbr2_mbps = 5400;
const hbr3_mbps = 8100;

/// The bits a pixel is sent in: 8 a colour, RGB.
const pixel_bits = 24;

/// The repeaters' capabilities from which they say their rate and lanes:
/// DPCD 1.4's.
const revision_14: u8 = 0x14;

/// The largest link to a sink with capabilities `caps` through repeaters
/// with capabilities `repeaters` (all 0 for none), on a connector whose
/// lanes are wired for `most_mbps` (its GPUConnector, 0 where the BIOS
/// says nothing) and whose socket leaves DisplayPort `most_lanes`, as
/// the file's header says: null where no rate or lane count a link has
/// is left.
pub fn largest(caps: *const [aux.receiver_caps_bytes]u8, repeaters: *const [aux.repeater_caps_bytes]u8, most_mbps: u32, most_lanes: u8) ?Size {
    const wired: u8 = if (most_mbps == 0 or most_mbps >= hbr3_mbps) rates[3] else if (most_mbps >= hbr2_mbps) rates[2] else rates[1];
    var rate_most = @min(caps[caps_rate], wired);
    var lanes_most = @min(caps[caps_lanes] & lanes_mask, most_lanes);
    if (aux.repeaters(repeaters) != 0 and repeaters[aux.repeater_revision_at] >= revision_14) {
        if (repeaters[aux.repeater_uhbr_at] & aux.repeater_uhbr_mask == 0) rate_most = @min(rate_most, repeaters[aux.repeater_rate_at]);
        lanes_most = @min(lanes_most, repeaters[aux.repeater_lanes_at]);
    }
    var size: Size = .{};
    for (rates) |rate| {
        if (rate <= rate_most) size.rate = rate;
    }
    for (lane_counts) |lanes| {
        if (lanes <= lanes_most) size.lanes = lanes;
    }
    if (size.rate == 0 or size.lanes == 0) return null;
    return size;
}

/// What a link of `size` carries, in kbit/s: its symbol clock times the
/// 8 bits a symbol carries, on each lane.
pub fn carriesKbps(size: Size) u64 {
    return @as(u64, symbolKhz(size.rate)) * 8 * size.lanes;
}

/// The smallest link no larger than `most` that carries a stream at
/// `pixel_hz`, as the file's header says: null where none does.
pub fn pick(most: Size, pixel_hz: u32) ?Size {
    const wanted: u64 = @as(u64, pixel_hz / 1000) * pixel_bits;
    for (rates) |rate| {
        if (rate > most.rate) break;
        for (lane_counts) |lanes| {
            if (lanes > most.lanes) break;
            const size: Size = .{ .rate = rate, .lanes = lanes };
            if (carriesKbps(size) >= wanted) return size;
        }
    }
    return null;
}

/// The sink on AUX line `line` read into `into`: RTGERR_OK;
/// RTGERR_IO where the sink's capabilities, link settings or source's
/// bytes did not read.
pub fn readSink(engine: dcn.Engine, line: u32, into: *Link) i32 {
    into.* = .{ .line = line };
    var caps: aux.Capabilities = .{};
    aux.readCapabilities(engine, line, &caps);
    if (!aux.went(caps.reply)) return err.RTGERR_IO;
    into.caps = caps.receiver;
    into.repeaters = caps.repeaters;
    var settings: [2]u8 = @splat(0);
    if (!aux.went(aux.native(engine, line, aux.dpcd_read, dpcd_link_rate, &settings))) return err.RTGERR_IO;
    var spread: [1]u8 = @splat(0);
    if (!aux.went(aux.native(engine, line, aux.dpcd_read, dpcd_spread, &spread))) return err.RTGERR_IO;
    if (!aux.went(aux.native(engine, line, aux.dpcd_read, dpcd_source, &into.source))) return err.RTGERR_IO;
    into.rate = settings[0];
    into.lanes = settings[1] & lanes_mask;
    into.spread = spread[0];
    return err.RTGERR_OK;
}

/// Whether the link `link` from back end `back` can be trained again as
/// it was: its rate and lanes ones a link has, and the back end sending
/// its lanes.
pub fn trainedAsIs(engine: dcn.Engine, back: u32, link: *const Link) bool {
    if (!takesRate(link.rate) or !takesLanes(link.lanes)) return false;
    return lanesSent(engine, back) == link.lanes;
}

/// How many lanes back end `back` sends.
pub fn lanesSent(engine: dcn.Engine, back: u32) u8 {
    return @intCast((at(engine, back, dp_config).* & lanes_field) + 1);
}

/// Whether the sink on AUX line `line` has lost a link of `lanes`, as the
/// file's header says: false where it does not answer.
pub fn linkLost(engine: dcn.Engine, line: u32, lanes: u8) bool {
    var status: [status_bytes]u8 = @splat(0);
    if (!aux.went(aux.native(engine, line, aux.dpcd_read, dpcd_sink_count, &status))) return false;
    if (stillLocked(&status, lanes)) return false;
    var power: [1]u8 = @splat(0);
    if (!aux.went(aux.native(engine, line, aux.dpcd_read, dpcd_power, &power))) return false;
    return power[0] & power_mask == power_d0;
}

// --- the transmitter table ----------------------------------------------------------

/// The transmitter table's parameters for DisplayPort: the PHY switched
/// on with `lanes` at `rate`'s symbol clock, or off.
pub fn switchParameters(transmitter: Transmitter, on: bool, lanes: u8, rate: u8) [dmub.table_bytes_most]u8 {
    var parameters: [dmub.table_bytes_most]u8 = @splat(0);
    parameters[0] = @intCast(transmitter.phy);
    parameters[1] = if (on) transmitter_on else transmitter_off;
    parameters[2] = table_mode_dp;
    parameters[3] = if (on) lanes else 0;
    putWord(&parameters, 4, if (on) symbolKhz(rate) / 10 else 0);
    parameters[8] = transmitter.hpd_select;
    parameters[10] = if (on) 0 else transmitter.connector_object;
    if (transmitter.revision != transmitter_revision_short) parameters[11] = no_dp_hpo;
    return parameters;
}

/// The transmitter table's parameters for a lane's drive `drive` on a
/// link of `lanes` at `rate`: the swing and pre-emphasis as DPCD 103h
/// has them, without the reached-its-most bits.
pub fn driveParameters(transmitter: Transmitter, drive: Drive, lanes: u8, rate: u8) [dmub.table_bytes_most]u8 {
    var parameters: [dmub.table_bytes_most]u8 = @splat(0);
    parameters[0] = @intCast(transmitter.phy);
    parameters[1] = transmitter_drive;
    parameters[2] = drive.swing | drive.emphasis << emphasis_shift;
    parameters[3] = lanes;
    putWord(&parameters, 4, symbolKhz(rate) / 10);
    parameters[8] = transmitter.hpd_select;
    parameters[10] = transmitter.connector_object;
    if (transmitter.revision != transmitter_revision_short) parameters[11] = no_hpo;
    return parameters;
}

fn putWord(bytes: []u8, offset: usize, word: u32) void {
    for (0..4) |index| bytes[offset + index] = @truncate(word >> @intCast(index * 8));
}

// --- the training's rules -------------------------------------------------------------

/// A lane's drive as DPCD 103h-106h has it: the swing, the pre-emphasis,
/// and each's bit for its most reached.
pub fn driveByte(drive: Drive) u8 {
    var byte = drive.swing | drive.emphasis << emphasis_shift;
    if (drive.swing == most_level) byte |= swing_most_reached;
    if (drive.emphasis == most_level) byte |= emphasis_most_reached;
    return byte;
}

/// Lane `lane`'s nibble from `bytes`, two lanes a byte, the first low.
fn nibble(bytes: []const u8, lane: usize) u8 {
    return bytes[lane / 2] >> @intCast(4 * (lane % 2)) & 0xf;
}

/// The drive the sink asks for in `adjust` (206h-207h) for a link of
/// `lanes`: the most swing and the most pre-emphasis any lane asks for,
/// the pre-emphasis held to what the swing leaves room for.
pub fn asked(adjust: []const u8, lanes: u8) Drive {
    var most: Drive = .{};
    for (0..lanes) |lane| {
        const request = nibble(adjust, lane);
        most.swing = @max(most.swing, request & 0x3);
        most.emphasis = @max(most.emphasis, request >> 2 & 0x3);
    }
    most.emphasis = @min(most.emphasis, most_level - most.swing);
    return most;
}

/// Whether every one of `lanes` has `bits` in the lanes' status
/// `status` (202h-203h).
fn everyLane(status: []const u8, lanes: u8, bits: u8) bool {
    for (0..lanes) |lane| {
        if (nibble(status, lane) & bits != bits) return false;
    }
    return true;
}

/// Whether every lane recovered its clock, from the status read at 202h.
pub fn clocksRecovered(status: *const [lane_status_bytes]u8, lanes: u8) bool {
    return everyLane(status[0..2], lanes, lane_clock);
}

/// Whether every lane is equalized with its symbols locked and the lanes
/// are aligned, from the status read at 202h.
pub fn equalized(status: *const [lane_status_bytes]u8, lanes: u8) bool {
    return everyLane(status[0..2], lanes, lane_equalized | lane_locked) and status[2] & lanes_aligned != 0;
}

/// Whether every lane is still locked - its clock, equalized, its symbols
/// - and the lanes aligned, from the status read at 200h.
pub fn stillLocked(status: *const [status_bytes]u8, lanes: u8) bool {
    return everyLane(status[2..4], lanes, lane_clock | lane_equalized | lane_locked) and status[4] & lanes_aligned != 0;
}

/// The wait between a training round and the status read a sink with
/// capabilities `caps` names (00Eh, from DPCD 1.2); behind repeaters
/// (`repeated`), an older sink's is the 16 ms (4) repeaters must name
/// there, as they may answer for it; 0 where neither names one.
fn readInterval(caps: *const [aux.receiver_caps_bytes]u8, repeated: bool) u8 {
    if (caps[caps_revision] >= revision_12) return caps[caps_interval];
    return if (repeated) repeater_interval else 0;
}

/// The wait repeaters name for a sink of before DPCD 1.2: 16 ms.
const repeater_interval: u8 = 4;

/// How long the sink is given between a clock recovery round and its
/// status read, in microseconds, from its capabilities - behind
/// repeaters where `repeated` (`readInterval`): 100, or where a wait is
/// named, 400 or 4 ms a step named.
pub fn clockWaitUs(caps: *const [aux.receiver_caps_bytes]u8, repeated: bool) u64 {
    const interval = readInterval(caps, repeated);
    if (interval == 0) return 100;
    if (interval & interval_mask != 0) return @as(u64, interval & interval_mask) * 4000;
    return 400;
}

/// How long the sink is given between an equalization round and its
/// status read, in microseconds, as `clockWaitUs`: 400, or the wait
/// named - 4, 8, 12, 16, 32 or 64 ms.
pub fn equalizeWaitUs(caps: *const [aux.receiver_caps_bytes]u8, repeated: bool) u64 {
    return switch (readInterval(caps, repeated) & interval_mask) {
        1 => 4_000,
        2 => 8_000,
        3 => 12_000,
        4 => 16_000,
        5 => 32_000,
        6 => 64_000,
        else => 400,
    };
}

/// The pattern equalization sends, numbered from 1: the fourth where the
/// sink takes it, else the third where it takes that, else the second.
/// The back end sends all three.
pub fn equalizePattern(caps: *const [aux.receiver_caps_bytes]u8) u8 {
    if (caps[caps_spread] & takes_tps4 != 0) return 4;
    if (caps[caps_lanes] & takes_tps3 != 0) return 3;
    return 2;
}

/// Pattern `pattern`'s value in 102h: scrambling off for the first three.
pub fn patternByte(pattern: u8) u8 {
    const value = pattern_values[pattern - 1];
    return if (pattern < 4) value | pattern_scrambling_off else value;
}

/// The stream's M for a pixel clock of `pixel_hz` on a link at `rate`,
/// N being 0x8000: the pixel clock to the symbol clock, as N.
pub fn streamM(pixel_hz: u32, rate: u8) u32 {
    const pixel_khz: u64 = pixel_hz / 100 / 10;
    return @intCast(@as(u64, n_vid) * pixel_khz / symbolKhz(rate));
}

// --- the back end's PHY --------------------------------------------------------------

/// The back end sends training pattern `pattern` (1 to 4): its training
/// not done, the PHY not bypassed, no PRBS.
fn sendPattern(engine: dcn.Engine, back: u32, pattern: u8) void {
    at(engine, back, dp_training_pattern).* = pattern - 1;
    at(engine, back, dp_link_control).* &= ~training_complete;
    at(engine, back, dp_phy_control).* &= ~phy_bypass;
    at(engine, back, dp_prbs).* &= ~prbs_enable;
}

/// The back end sends the stream's idle pattern, then the stream: the
/// default panel mode, the idle pattern's interval, the stream's ID
/// sent, enhanced framing, the scrambler's count, its training done.
fn sendIdle(engine: dcn.Engine, back: u32) void {
    at(engine, back, dp_internal).* = 0;
    const framing = at(engine, back, dp_framing);
    framing.* = (framing.* & ~(idle_interval_mask | vbid_off)) | idle_interval | enhanced_frames;
    const scrambler = at(engine, back, dp_scrambler);
    scrambler.* = (scrambler.* & ~scrambler_count_mask) | scrambler_count;
    at(engine, back, dp_link_control).* |= training_complete;
    at(engine, back, dp_phy_control).* &= ~phy_bypass;
    at(engine, back, dp_prbs).* &= ~prbs_enable;
}

/// A DPCD write of `bytes` at `address` on the link's line: whether it
/// went through, counted in `failures` where not.
fn write(engine: dcn.Engine, link: *const Link, address: u32, bytes: []u8, failures: *u32) bool {
    if (aux.went(aux.native(engine, link.line, aux.dpcd_write, address, bytes))) return true;
    failures.* += 1;
    return false;
}

/// A DPCD read into `bytes` from `address`, as `write`: `bytes` kept as
/// they were where it did not go through.
fn read(engine: dcn.Engine, link: *const Link, address: u32, bytes: []u8, failures: *u32) bool {
    var fresh: [aux.most_bytes]u8 = undefined;
    const into = fresh[0..bytes.len];
    if (aux.went(aux.native(engine, link.line, aux.dpcd_read, address, into))) {
        @memcpy(bytes, into);
        return true;
    }
    failures.* += 1;
    return false;
}

/// The PHY switched on as the file's header says, for the link `link`
/// from back end `back`: whether the controller took the table.
pub fn phyOn(engine: dcn.Engine, controller: *dmub.Controller, transmitter: Transmitter, back: u32, link: *const Link, failures: *u32) bool {
    at(engine, back, dp_config).* = link.lanes - 1;
    at(engine, back, dp_scrambler).* |= scrambler_advance;
    const parameters = switchParameters(transmitter, true, link.lanes, link.rate);
    if (!dmub.runTable(engine, controller, dmub.table_transmitter, &parameters)) return false;
    var awake = [1]u8{power_d0};
    _ = write(engine, link, dpcd_power, &awake, failures);
    var config: [1]u8 = @splat(0);
    if (read(engine, link, dpcd_edp_config, &config, failures) and config[0] & edp_panel_mode != 0) {
        config[0] &= ~edp_panel_mode;
        _ = write(engine, link, dpcd_edp_config, &config, failures);
    }
    return true;
}

/// The PHY switched off as the file's header says: whether the
/// controller took the table. A back end that is not on is left as it is.
pub fn phyOff(engine: dcn.Engine, controller: *dmub.Controller, transmitter: Transmitter, back: u32, link: *const Link, failures: *u32) bool {
    var asleep = [1]u8{power_d3};
    _ = write(engine, link, dpcd_power, &asleep, failures);
    if (at(engine, back, dig_back_enable).* & back_enable == 0) return true;
    const parameters = switchParameters(transmitter, false, 0, 0);
    if (!dmub.runTable(engine, controller, dmub.table_transmitter, &parameters)) return false;
    at(engine, back, dp_training_pattern).* = 0;
    at(engine, back, dp_link_control).* &= ~training_complete;
    at(engine, back, dp_internal).* = 0;
    return true;
}

/// The lanes' drive `drive` set by the transmitter table, once a lane:
/// whether the controller took every one.
fn setDrive(engine: dcn.Engine, controller: *dmub.Controller, transmitter: Transmitter, link: *const Link, drive: Drive) bool {
    const parameters = driveParameters(transmitter, drive, link.lanes, link.rate);
    for (0..link.lanes) |_| {
        if (!dmub.runTable(engine, controller, dmub.table_transmitter, &parameters)) return false;
    }
    return true;
}

/// The sink told pattern `pattern`, with every lane's drive (`first`),
/// or the drive alone.
fn tellDrive(engine: dcn.Engine, link: *const Link, pattern: u8, drive: Drive, first: bool, failures: *u32) void {
    var bytes: [5]u8 = @splat(driveByte(drive));
    bytes[0] = patternByte(pattern);
    if (first) {
        _ = write(engine, link, dpcd_pattern, bytes[0 .. 1 + link.lanes], failures);
    } else {
        _ = write(engine, link, dpcd_lane0_drive, bytes[1 .. 1 + link.lanes], failures);
    }
}

/// What a training ended in.
const Outcome = enum { trained, clock, equalize, lost, table };

/// One attempt at the training, the PHY on: as the file's header says.
fn attempt(engine: dcn.Engine, controller: *dmub.Controller, transmitter: Transmitter, back: u32, link: *const Link, report: *tags.RtgAmdTraining) Outcome {
    var off = [1]u8{0};
    _ = write(engine, link, dpcd_pattern, &off, &report.aux_failures);
    const repeated = aux.repeaters(&link.repeaters) != 0;
    if (repeated) {
        var transparent = [1]u8{aux.repeater_transparent};
        _ = write(engine, link, aux.dpcd_repeater_mode, &transparent, &report.aux_failures);
    }
    var coding = [1]u8{coding_8b10b};
    _ = write(engine, link, dpcd_coding, &coding, &report.aux_failures);
    var spread = [1]u8{link.spread};
    _ = write(engine, link, dpcd_spread, &spread, &report.aux_failures);
    var lanes = [1]u8{link.lanes | enhanced_framing};
    _ = write(engine, link, dpcd_lane_count, &lanes, &report.aux_failures);
    var rate = [1]u8{link.rate};
    _ = write(engine, link, dpcd_link_rate, &rate, &report.aux_failures);

    var drive: Drive = .{};
    var status: [lane_status_bytes]u8 = @splat(0);
    report.clock_rounds = 0;
    report.equalize_rounds = 0;
    const recovered = recovered: {
        sendPattern(engine, back, 1);
        var same: u32 = 0;
        while (same < same_swing_most and report.clock_rounds < clock_rounds_most) {
            if (!setDrive(engine, controller, transmitter, link, drive)) return .table;
            tellDrive(engine, link, 1, drive, report.clock_rounds == 0, &report.aux_failures);
            dcn.pause(engine.sys, clockWaitUs(&link.caps, repeated));
            _ = read(engine, link, dpcd_lane_status, &status, &report.aux_failures);
            report.clock_rounds += 1;
            if (clocksRecovered(&status, link.lanes)) break :recovered true;
            if (drive.swing == most_level) break :recovered false;
            same = if (drive.swing == nibble(status[4..6], 0) & 0x3) same + 1 else 0;
            drive = asked(status[4..6], link.lanes);
        }
        break :recovered false;
    };
    report.drive = driveByte(drive);
    var outcome: Outcome = .clock;
    if (recovered) {
        const pattern = equalizePattern(&link.caps);
        report.pattern = pattern;
        sendPattern(engine, back, pattern);
        outcome = .equalize;
        status = @splat(0);
        while (report.equalize_rounds < equalize_rounds_most) {
            if (!setDrive(engine, controller, transmitter, link, drive)) return .table;
            tellDrive(engine, link, pattern, drive, report.equalize_rounds == 0, &report.aux_failures);
            dcn.pause(engine.sys, equalizeWaitUs(&link.caps, repeated));
            _ = read(engine, link, dpcd_lane_status, &status, &report.aux_failures);
            report.equalize_rounds += 1;
            report.drive = driveByte(drive);
            if (!clocksRecovered(&status, link.lanes)) break;
            if (equalized(&status, link.lanes)) {
                outcome = .trained;
                break;
            }
            drive = asked(status[4..6], link.lanes);
        }
    }
    _ = write(engine, link, dpcd_pattern, &off, &report.aux_failures);
    if (outcome != .trained and link.rate != rate_rbr) return outcome;
    sendIdle(engine, back);
    if (outcome != .trained) return outcome;
    dcn.pause(engine.sys, idle_settle_us);
    var after: [status_bytes]u8 = @splat(0);
    _ = read(engine, link, dpcd_sink_count, &after, &report.aux_failures);
    if (!stillLocked(&after, link.lanes)) return .lost;
    return .trained;
}

/// The link `link` from back end `back` trained as the file's header
/// says, `report` filled in - its count of AUX failures going on from
/// where it was - and `stage` moved on - the PHY on, then trained:
/// RTGERR_OK; RTGERR_IO where it did not train, the PHY left on;
/// RTGERR_TIMEOUT where the controller did not take a table.
pub fn train(engine: dcn.Engine, controller: *dmub.Controller, transmitter: Transmitter, back: u32, link: *const Link, report: *tags.RtgAmdTraining, stage: *u32) i32 {
    report.* = .{ .rate = link.rate, .lanes = link.lanes, .spread = link.spread, .repeaters = aux.repeaters(&link.repeaters), .aux_failures = report.aux_failures };
    const start = engine.sys.UptimeUs();
    defer report.us = @intCast(@min(engine.sys.UptimeUs() - start, 0xffff_ffff));
    var wait = retry_wait_us;
    var outcome: Outcome = .clock;
    while (report.attempts < attempts) {
        if (!phyOn(engine, controller, transmitter, back, link, &report.aux_failures)) return err.RTGERR_TIMEOUT;
        stage.* = tags.RTG_AMD_PIPE_PHY_ON;
        report.attempts += 1;
        outcome = attempt(engine, controller, transmitter, back, link, report);
        if (outcome == .table) return err.RTGERR_TIMEOUT;
        if (outcome != .trained) sayFailed(engine, link, report, outcome);
        if (outcome == .trained or report.attempts == attempts) break;
        if (!phyOff(engine, controller, transmitter, back, link, &report.aux_failures)) return err.RTGERR_TIMEOUT;
        dcn.pause(engine.sys, wait);
        wait += retry_wait_step_us;
    }
    var status: [status_bytes]u8 = @splat(0);
    _ = read(engine, link, dpcd_sink_count, &status, &report.aux_failures);
    report.status = status;
    report.result = switch (outcome) {
        .trained => tags.RTG_AMD_TRAINING_OK,
        .clock, .table => tags.RTG_AMD_TRAINING_CLOCK,
        .equalize => tags.RTG_AMD_TRAINING_EQUALIZE,
        .lost => tags.RTG_AMD_TRAINING_LOST,
    };
    if (outcome != .trained) return err.RTGERR_IO;
    stage.* = tags.RTG_AMD_PIPE_TRAINED;
    return err.RTGERR_OK;
}

/// A training attempt that ended in `outcome`, not trained, said on the
/// log: the attempt, the link, what it ended in, its rounds and the drive
/// from `report`, and the sink's status (200h-207h) as it is read now.
fn sayFailed(engine: dcn.Engine, link: *const Link, report: *tags.RtgAmdTraining, outcome: Outcome) void {
    var status: [status_bytes]u8 = @splat(0);
    _ = read(engine, link, dpcd_sink_count, &status, &report.aux_failures);
    const ended: [*:0]const u8 = switch (outcome) {
        .clock => "clock recovery failed",
        .equalize => "equalization failed",
        .lost => "the lanes were lost after it",
        .trained, .table => "",
    };
    exec.kprintf(engine.sys, "%s: the link's training, attempt %d of %d at %d Mbit/s a lane on %d lanes: %s, after %d rounds of clock recovery and %d of equalization, drive %02x; the sink's status %02x %02x %02x %02x %02x %02x %02x %02x\n", .{
        dcn.owner,            report.attempts,     @as(u32, attempts),  @as(u32, link.rate) * 270,
        @as(u32, link.lanes), ended,               report.clock_rounds, report.equalize_rounds,
        report.drive,         @as(u32, status[0]), @as(u32, status[1]), @as(u32, status[2]),
        @as(u32, status[3]),  @as(u32, status[4]), @as(u32, status[5]), @as(u32, status[6]),
        @as(u32, status[7]),
    });
}

/// What the source told the sink of itself, told it again.
pub fn tellSource(engine: dcn.Engine, link: *const Link, failures: *u32) void {
    var source = link.source;
    _ = write(engine, link, dpcd_source, &source, failures);
}

// --- the stream ----------------------------------------------------------------------

/// The stream on front end `front` blanked as the file's header says:
/// RTGERR_OK, RTGERR_TIMEOUT where it did not stop.
pub fn blank(engine: dcn.Engine, front: u32) i32 {
    const stream = at(engine, front, dp_stream);
    var stopped = true;
    if (stream.* & stream_enable != 0) {
        stream.* = (stream.* & ~stream_defer_mask) | stream_defer_blank;
        stream.* &= ~stream_enable;
        stopped = until(engine, stream, stream_status, 0, blank_wait_us);
        at(engine, front, dp_steer).* |= steer_reset;
    }
    dcn.pause(engine.sys, blank_settle_us);
    return if (stopped) err.RTGERR_OK else err.RTGERR_TIMEOUT;
}

/// The stream on front end `front` sent again on a link at `rate` for a
/// pixel clock of `pixel_hz`, as the file's header says: RTGERR_OK,
/// RTGERR_TIMEOUT where it did not stop first.
pub fn unblank(engine: dcn.Engine, front: u32, pixel_hz: u32, rate: u8) i32 {
    const format = at(engine, front, dp_pixel_format);
    format.* &= ~two_pixels_a_clock;
    const timing = at(engine, front, dp_vid_timing);
    timing.* &= ~m_n_generate;
    const n = at(engine, front, dp_vid_n);
    n.* = (n.* & ~m_n_mask) | n_vid;
    const m = at(engine, front, dp_vid_m);
    m.* = (m.* & ~m_n_mask) | streamM(pixel_hz, rate);
    timing.* = (timing.* & ~n_multiply_mask) | m_n_generate;
    format.* &= ~two_pixels_a_clock;
    const stream = at(engine, front, dp_stream);
    stream.* &= ~stream_enable;
    const stopped = until(engine, stream, stream_status, 0, unblank_wait_us);
    const steer = at(engine, front, dp_steer);
    steer.* |= steer_reset;
    dcn.pause(engine.sys, 10);
    steer.* &= ~steer_reset;
    dcn.pause(engine.sys, 100);
    stream.* |= stream_enable;
    return if (stopped) err.RTGERR_OK else err.RTGERR_TIMEOUT;
}

/// The stream's attributes on front end `front` for a mode of
/// `attributes`, as the file's header says: the sink reads them each
/// frame, once the stream is sent.
pub fn tellTiming(engine: dcn.Engine, front: u32, attributes: mode.Attributes) void {
    const format = at(engine, front, dp_pixel_format);
    format.* = packedRgb8(format.*);
    const colorimetry = at(engine, front, dp_msa_colorimetry);
    colorimetry.* = (colorimetry.* & misc0_limited) | misc0_8_bits;
    at(engine, front, dp_msa_misc).* &= ~(misc1_vsc | misc1_y_only);
    at(engine, front, dp_msa_timing_totals).* = attributes.h_total << msa_high_shift | attributes.v_total;
    at(engine, front, dp_msa_timing_starts).* = attributes.h_start << msa_high_shift | attributes.v_start;
    const h_low: u32 = if (attributes.h_sync_low) sync_goes_low else 0;
    const v_low: u32 = if (attributes.v_sync_low) sync_goes_low else 0;
    at(engine, front, dp_msa_timing_syncs).* = (h_low | attributes.h_sync) << msa_high_shift | v_low | attributes.v_sync;
    at(engine, front, dp_msa_timing_size).* = attributes.width << msa_high_shift | attributes.height;
    at(engine, front, dp_sec_framing4).* &= ~sdp_splitting;
}

/// The encoder's pixel format `word` with the pixels packed as RGB at 8
/// bits a colour, its other fields kept.
fn packedRgb8(word: u32) u32 {
    return (word & ~(pixel_encoding_mask | component_depth_mask)) | component_depth_8_bits;
}

/// The stream on front end `front` said to be in the limited (CEA) range,
/// or the full, in its attributes' MISC0, from the next frame on.
pub fn tellRange(engine: dcn.Engine, front: u32, limited: bool) void {
    const colorimetry = at(engine, front, dp_msa_colorimetry);
    colorimetry.* = (colorimetry.* & ~misc0_limited) | (if (limited) misc0_limited else 0);
}

/// The link's control and its stream's, for RtgAmdPipe's registers: the
/// back end's DisplayPort block's, and the front end's.
pub fn registers(engine: dcn.Engine, front: u32, back: u32) [2]u32 {
    return .{ at(engine, back, dp_link_control).*, at(engine, front, dp_stream).* };
}

const testing = @import("std").testing;

test "a lane's drive as the sink is told it, and as the transmitter table is" {
    // The firmware's link on a DisplayPort monitor: swing at its most, no
    // pre-emphasis - 07h in 103h-106h.
    try testing.expectEqual(@as(u8, 0x07), driveByte(.{ .swing = 3 }));
    try testing.expectEqual(@as(u8, 0x00), driveByte(.{}));
    try testing.expectEqual(@as(u8, 0x39), driveByte(.{ .swing = 1, .emphasis = 3 }));
    try testing.expectEqual(@as(u8, 0x0a), driveByte(.{ .swing = 2, .emphasis = 1 }));
    const transmitter: Transmitter = .{ .phy = 0, .hpd_select = 1, .connector_object = 0x13, .revision = 7 };
    const drive = driveParameters(transmitter, .{ .swing = 2, .emphasis = 1 }, 4, 0x14);
    try testing.expectEqual(@as(u8, 11), drive[1]);
    try testing.expectEqual(@as(u8, 0x0a), drive[2]);
    try testing.expectEqual(@as(u8, 4), drive[3]);
    // HBR2's 540 MHz in 10 kHz: 54000 = 0xd2f0.
    try testing.expectEqual(@as(u8, 0xf0), drive[4]);
    try testing.expectEqual(@as(u8, 0xd2), drive[5]);
    try testing.expectEqual(@as(u8, 1), drive[8]);
    try testing.expectEqual(@as(u8, 0x13), drive[10]);
    try testing.expectEqual(no_hpo, drive[11]);
}

test "the PHY switched on and off for DisplayPort" {
    const transmitter: Transmitter = .{ .phy = 1, .hpd_select = 2, .connector_object = 0x13, .revision = 7 };
    const on = switchParameters(transmitter, true, 4, 0x14);
    try testing.expectEqualSlices(u8, &.{ 1, 1, 0, 4, 0xf0, 0xd2, 0, 0, 2, 0, 0, no_dp_hpo }, on[0..12]);
    const off = switchParameters(transmitter, false, 0, 0);
    try testing.expectEqualSlices(u8, &.{ 1, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0x13, no_dp_hpo }, off[0..12]);
    const short = switchParameters(.{ .revision = transmitter_revision_short }, true, 2, 0x0a);
    try testing.expectEqual(@as(u8, 0), short[11]);
}

test "the drive the sink asks for: the most of any lane, pre-emphasis held to the swing" {
    // Every lane asks for swing 3, no pre-emphasis.
    try testing.expectEqual(Drive{ .swing = 3 }, asked(&.{ 0x33, 0x33 }, 4));
    // Lane 0 asks for swing 1 with pre-emphasis 2, lane 1 for swing 2 with
    // 1: swing 2, and pre-emphasis 1 - room for no more.
    try testing.expectEqual(Drive{ .swing = 2, .emphasis = 1 }, asked(&.{ 0x69, 0x00 }, 2));
    // A lane past the link's lanes is not asked.
    try testing.expectEqual(Drive{ .swing = 1 }, asked(&.{ 0x01, 0x0f }, 1));
}

test "the lanes' status: clocks recovered, equalized and aligned, still locked" {
    // The monitor's status once trained: 77h 77h, aligned.
    const trained = [lane_status_bytes]u8{ 0x77, 0x77, 0x01, 0x00, 0x33, 0x33 };
    try testing.expect(clocksRecovered(&trained, 4));
    try testing.expect(equalized(&trained, 4));
    // Lane 3 without its clock: not for four lanes, yet for two.
    const short = [lane_status_bytes]u8{ 0x11, 0x01, 0x00, 0x00, 0x00, 0x00 };
    try testing.expect(!clocksRecovered(&short, 4));
    try testing.expect(clocksRecovered(&short, 2));
    // Equalized and locked but not aligned.
    const unaligned = [lane_status_bytes]u8{ 0x77, 0x77, 0x00, 0x00, 0x00, 0x00 };
    try testing.expect(!equalized(&unaligned, 4));
    const later = [status_bytes]u8{ 0x41, 0x00, 0x77, 0x77, 0x01, 0x01, 0x33, 0x33 };
    try testing.expect(stillLocked(&later, 4));
    const lost = [status_bytes]u8{ 0x41, 0x00, 0x77, 0x37, 0x01, 0x01, 0x33, 0x33 };
    try testing.expect(!stillLocked(&lost, 4));
    try testing.expect(stillLocked(&lost, 2));
    // The box's USB-C screen plugged in again: nothing locked, the link
    // status updated.
    const plugged = [status_bytes]u8{ 0x41, 0x00, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00 };
    try testing.expect(!stillLocked(&plugged, 4));
    try testing.expect(!stillLocked(&plugged, 1));
}

test "the sink's waits, its equalization pattern, the pattern's value" {
    // The monitor's capabilities: DPCD 1.2, HBR2, four lanes with
    // enhanced framing and the third pattern, no wait named.
    const monitor = [aux.receiver_caps_bytes]u8{ 0x12, 0x14, 0xc4, 0x01, 0x01, 0x01, 0x01, 0x81, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00 };
    try testing.expectEqual(@as(u64, 100), clockWaitUs(&monitor, false));
    try testing.expectEqual(@as(u64, 400), equalizeWaitUs(&monitor, false));
    try testing.expectEqual(@as(u8, 3), equalizePattern(&monitor));
    // Repeaters change nothing for a sink that names its own wait.
    try testing.expectEqual(@as(u64, 100), clockWaitUs(&monitor, true));
    try testing.expectEqual(@as(u64, 400), equalizeWaitUs(&monitor, true));
    var named = monitor;
    named[caps_interval] = 0x02;
    try testing.expectEqual(@as(u64, 8000), clockWaitUs(&named, false));
    try testing.expectEqual(@as(u64, 8000), equalizeWaitUs(&named, false));
    named[caps_interval] = 0x80;
    try testing.expectEqual(@as(u64, 400), clockWaitUs(&named, false));
    try testing.expectEqual(@as(u64, 400), equalizeWaitUs(&named, false));
    var older = monitor;
    older[caps_revision] = 0x11;
    older[caps_interval] = 0x03;
    try testing.expectEqual(@as(u64, 100), clockWaitUs(&older, false));
    try testing.expectEqual(@as(u64, 400), equalizeWaitUs(&older, false));
    // An older sink behind repeaters: their 16 ms for both.
    try testing.expectEqual(@as(u64, 16_000), clockWaitUs(&older, true));
    try testing.expectEqual(@as(u64, 16_000), equalizeWaitUs(&older, true));
    var fourth = monitor;
    fourth[caps_spread] |= takes_tps4;
    try testing.expectEqual(@as(u8, 4), equalizePattern(&fourth));
    var second = monitor;
    second[caps_lanes] &= ~takes_tps3;
    try testing.expectEqual(@as(u8, 2), equalizePattern(&second));
    try testing.expectEqual(@as(u8, 0x21), patternByte(1));
    try testing.expectEqual(@as(u8, 0x23), patternByte(3));
    try testing.expectEqual(@as(u8, 0x07), patternByte(4));
}

test "the pixels packed at the depth the stream's attributes say" {
    // The firmware's stream on the box's USB-C screen: 10 bits a colour.
    try testing.expectEqual(@as(u32, 0x0100_0000), packedRgb8(0x0200_0000));
    // Two pixels a clock kept, YCbCr made RGB.
    try testing.expectEqual(@as(u32, 0x4100_0000), packedRgb8(0x4300_0002));
    // MISC0's depth (its bits 7:5) and the encoder's in the same steps.
    try testing.expectEqual(component_depth_8_bits >> 24, misc0_8_bits >> 24 >> 5);
}

test "the stream's M, the rates and lanes taken" {
    // 2560x1440 at 241.5 MHz on HBR2: 0x8000 * 241500 / 540000.
    try testing.expectEqual(@as(u32, 14654), streamM(241_500_000, 0x14));
    try testing.expectEqual(@as(u32, 540_000), symbolKhz(0x14));
    try testing.expect(takesRate(0x06) and takesRate(0x0a) and takesRate(0x14) and takesRate(0x1e));
    try testing.expect(!takesRate(0x00) and !takesRate(0x01));
    try testing.expect(takesLanes(4) and !takesLanes(3) and !takesLanes(0));
}

test "the largest link: the sink's rate and lanes rounded down, no faster than the connector" {
    // The box's DELL U2715H: HBR2 on four lanes.
    const monitor = [aux.receiver_caps_bytes]u8{ 0x12, 0x14, 0xc4, 0x01, 0x01, 0x01, 0x01, 0x81, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00 };
    const none: [aux.repeater_caps_bytes]u8 = @splat(0);
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 4 }, largest(&monitor, &none, 0, 4).?);
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 4 }, largest(&monitor, &none, 8100, 4).?);
    try testing.expectEqual(Size{ .rate = 0x0a, .lanes = 4 }, largest(&monitor, &none, 2700, 4).?);
    var faster = monitor;
    faster[caps_rate] = 0x1e;
    try testing.expectEqual(Size{ .rate = 0x1e, .lanes = 4 }, largest(&faster, &none, 0, 4).?);
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 4 }, largest(&faster, &none, 5400, 4).?);
    // A rate between the link's, and three lanes, rounded down.
    var odd = monitor;
    odd[caps_rate] = 0x0c;
    odd[caps_lanes] = 0xc3;
    try testing.expectEqual(Size{ .rate = 0x0a, .lanes = 2 }, largest(&odd, &none, 0, 4).?);
    var slow = monitor;
    slow[caps_rate] = 0x05;
    try testing.expectEqual(@as(?Size, null), largest(&slow, &none, 0, 4));
    // A USB-C socket that USB shares: two lanes.
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 2 }, largest(&monitor, &none, 0, 2).?);
}

test "the largest link through repeaters: their rate and lanes, from DPCD 1.4" {
    // The box's BOE screen on its USB-C socket, as read there: DPCD 1.2,
    // HBR on four lanes, a 16 ms wait named; the repeater on the
    // machine's side: 2.0, HBR3, one of them (80h), transparent, four
    // lanes, 8b/10b, UHBR10, 20 and 13.5.
    const screen = [aux.receiver_caps_bytes]u8{ 0x12, 0x0a, 0x84, 0x01, 0x01, 0x00, 0x01, 0x80, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x04, 0x00 };
    const repeater = [aux.repeater_caps_bytes]u8{ 0x20, 0x1e, 0x80, 0x55, 0x04, 0x00, 0x01, 0x07, 0x00, 0x00 };
    try testing.expectEqual(Size{ .rate = 0x0a, .lanes = 4 }, largest(&screen, &repeater, 0, 4).?);
    try testing.expectEqual(@as(u64, 16_000), clockWaitUs(&screen, true));
    try testing.expectEqual(@as(u64, 16_000), equalizeWaitUs(&screen, true));
    // A repeater of HBR2 on two lanes holds a faster sink to them...
    var fast = screen;
    fast[caps_rate] = 0x1e;
    var narrow = repeater;
    narrow[aux.repeater_rate_at] = 0x14;
    narrow[aux.repeater_lanes_at] = 2;
    narrow[aux.repeater_uhbr_at] = 0;
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 2 }, largest(&fast, &narrow, 0, 4).?);
    // ... its rate not where it takes a 128b/132b rate, all faster ...
    narrow[aux.repeater_uhbr_at] = 0x01;
    try testing.expectEqual(Size{ .rate = 0x1e, .lanes = 2 }, largest(&fast, &narrow, 0, 4).?);
    // ... and neither where its capabilities are older than DPCD 1.4.
    narrow[aux.repeater_revision_at] = 0x13;
    narrow[aux.repeater_uhbr_at] = 0;
    try testing.expectEqual(Size{ .rate = 0x1e, .lanes = 4 }, largest(&fast, &narrow, 0, 4).?);
    // Capabilities that name no repeater limit nothing.
    var counted = repeater;
    counted[2] = 0;
    counted[aux.repeater_rate_at] = 0x06;
    counted[aux.repeater_uhbr_at] = 0;
    try testing.expectEqual(Size{ .rate = 0x1e, .lanes = 4 }, largest(&fast, &counted, 0, 4).?);
}

test "the smallest link that carries a mode: lanes before rate" {
    const most: Size = .{ .rate = 0x14, .lanes = 4 };
    try testing.expectEqual(@as(u64, 17_280_000), carriesKbps(most));
    // 2560x1440 at 241.5 MHz wants 5796 Mbit/s: more than RBR's four
    // lanes, less than HBR's.
    try testing.expectEqual(Size{ .rate = 0x0a, .lanes = 4 }, pick(most, 241_500_000).?);
    try testing.expectEqual(Size{ .rate = 0x06, .lanes = 4 }, pick(most, 148_500_000).?);
    try testing.expectEqual(Size{ .rate = 0x06, .lanes = 1 }, pick(most, 25_175_000).?);
    try testing.expectEqual(Size{ .rate = 0x14, .lanes = 4 }, pick(most, 594_000_000).?);
    try testing.expectEqual(@as(?Size, null), pick(most, 938_250_000));
    // Within two lanes at HBR, 1920x1080 at 148.5 MHz goes faster.
    try testing.expectEqual(Size{ .rate = 0x0a, .lanes = 2 }, pick(.{ .rate = 0x0a, .lanes = 2 }, 148_500_000).?);
}
