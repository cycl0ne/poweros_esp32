// SPDX-License-Identifier: MIT
//! The country whose rules the radio keeps: its tables read from the
//! firmware file, the firmware told them, and the country found from the
//! locale settings or from what the access points say.
//!
//! **The tables** are the RAM firmware file's region that is not
//! downloaded and holds the country tables (firmware.zig): entries back
//! to back, each a 16-byte header - its length, what it is, its version,
//! its type - and rules after it, each a country's two letters, the
//! rule's own type, its length and its data. The power tables come in
//! two types, for two makes of card: the one of the card's own type (the
//! low bit of its fuse byte 0x55b) is kept, from the first start for as
//! long as the device is there. A file without them leaves the firmware
//! to its own rules.
//!
//! **A country told to the firmware** (`tell`): every rule of that
//! country sent as it is, with how the country uses its radio - indoors,
//! outdoors, either - and the rules of "00", the world's, where the
//! tables have none for it. A chip whose capabilities say so answers
//! with the parts of 6 GHz the country opens (UNII-5 to UNII-8); one that
//! does not leaves them all taken as open. Then the channels the radio
//! may use (station.zig), 6 GHz's open ones among them, listened on
//! only, and the power limits of every band, both under the country's
//! code.
//!
//! **Which country**: "00" from the start, which opens no 6 GHz channel;
//! then, after each scan pass while no network is joined, the one the
//! locale settings name (Prefs' Region page: the code of locale.library's
//! default locale) - or, where they name none, the one the strongest
//! access point heard names in its Country element. The firmware is told
//! only when that is another. The settings are read at the pass's end,
//! not as the card starts: the first scan's own pass over 6 GHz comes
//! after it, so the channels they open are listened on from the first
//! scan, and a change to them holds from the next.
//!
//! **The 6 GHz power type** goes with the rules: the one the access point
//! joined on 6 GHz says in its HE operation - low power indoors, standard
//! power, very low power - set before the station authenticates, and
//! unset again once it has left (`powerFor`); the rules are sent again
//! whenever it changes.

const sdk = @import("sdk");
const exec = sdk.exec;
const locale = sdk.locale;
const LocaleBase = sdk.interface.locale.LocaleBase;
const _mt = @import("_mt7922.zig");
const mcu = @import("mcu.zig");
const scan = @import("scan.zig");
const station = @import("station.zig");
const firmware = @import("firmware.zig");
const Work = _mt.Work;
const say = _mt.say;

/// The chip's capability bit (GET_NIC_CAPAB): it answers SET_CLC.
pub const CHIP_CAP_CLC_EVENT: u64 = 1 << 0;

/// How the country uses its radio, as the firmware takes it.
const ENV_ANY = 0;
const ENV_INDOOR = 1;
const ENV_OUTDOOR = 2;

/// The world's rules.
pub const world = "00".*;
/// The 6 GHz power types the firmware takes: unset, low power indoors,
/// standard power, very low power.
const POWER_UNSET = 0;
const POWER_LPI = 2;
const POWER_SP = 3;
const POWER_VLP = 4;

const entry_header = 16;
const rule_header = 6;
/// A table entry's kind: the power tables.
const CLC_POWER = 0;
/// SET_CLC's header in front of a rule's data.
const set_clc_header = 76;
/// The fuse byte whose low bit is the card's type, read in blocks of 16.
const EE_HW_TYPE = 0x55b;
const ee_block = 16;

/// The power tables of the card's type kept, read from the RAM file at
/// the first start; nothing kept from a file without them.
pub fn load(work: *Work) void {
    if (work.clc != null) return;
    const sys = work.sys;
    const kind = cardType(work);
    var length: usize = 0;
    const bytes = work.dl.ReadFile(firmware.name_ram, ~@as(usize, 0), exec.MEMF_ANY, &length) orelse return;
    defer sys.FreeVec(bytes);
    const rules = firmware.countryTables(bytes[0..length]) orelse {
        say(sys, "the firmware file has no country tables: the firmware's own rules hold", .{});
        return;
    };
    const kept = powerRules(rules, kind) orelse {
        say(sys, "the firmware file has no power tables for this card: the firmware's own rules hold", .{});
        return;
    };
    const block = sys.AllocVec(kept.len, exec.MEMF_SYSTEM) orelse return;
    const copy: [*]u8 = @ptrCast(block);
    @memcpy(copy[0..kept.len], kept);
    work.clc = copy[0..kept.len];
}

/// The card's type, the low bit of its fuse byte 0x55b: 0 when the
/// fuses do not say.
fn cardType(work: *Work) u8 {
    var request: [8 + ee_block]u8 = @splat(0);
    mcu.put32(&request, 0, EE_HW_TYPE & ~@as(u32, ee_block - 1));
    const answer = (mcu.send(work, mcu.extQuery(mcu.EXT_EFUSE_ACCESS), &request, true) catch return 0) orelse return 0;
    const body = answer.payload();
    if (body.len < 8 + ee_block or mcu.get32(body, 4) == 0) return 0;
    return body[8 + EE_HW_TYPE % ee_block] & 1;
}

/// The rules of the first power table entry of type `kind` in the
/// country tables `tables`; null for none, or for tables that do not
/// hold together.
pub fn powerRules(tables: []const u8, kind: u8) ?[]const u8 {
    var at: usize = 0;
    while (tables.len - at >= entry_header) {
        const length = mcu.get32(tables, at);
        if (length < entry_header or length > tables.len - at) return null;
        const entry = tables[at..][0..length];
        at += length;
        if (entry[4] == CLC_POWER and entry[7] & 1 == kind) return entry[entry_header..];
    }
    return null;
}

/// The rules of the country `code` in `rules`, one after the other.
pub const Rules = struct {
    rules: []const u8,
    code: [2]u8,
    at: usize = 0,

    /// The next rule of the country, whole: its letters, its type, its
    /// length, its data.
    pub fn next(walk: *Rules) ?[]const u8 {
        while (walk.rules.len - walk.at > entry_header) {
            const whole = rule_header + @as(usize, mcu.get16(walk.rules, walk.at + 4));
            if (walk.rules.len - walk.at < whole) return null;
            const rule = walk.rules[walk.at..][0..whole];
            walk.at += whole;
            if (rule[0] == walk.code[0] and rule[1] == walk.code[1]) return rule;
        }
        return null;
    }
};

/// The country's rules, the channels it opens and its power limits,
/// told to the firmware.
pub fn tell(work: *Work) station.Error!void {
    try sendRules(work);
    try station.channelDomain(work);
    try station.txPowers(work);
}

/// The country's rules sent to the firmware - the world's where the
/// tables have none for it - and the 6 GHz channels they open kept.
pub fn sendRules(work: *Work) mcu.Error!void {
    var parts: u8 = 0xff;
    const own = work.country[0..2].*;
    if (try sendCountry(work, own, work.country_env, &parts) == 0 and !same(own, world)) {
        _ = try sendCountry(work, world, ENV_INDOOR, &parts);
    }
    work.six_open = if (work.has_6g and !same(own, world)) sixOpen(parts) else 0;
}

/// Every rule of the country `code` sent; how many there were. With a
/// chip that answers, `parts` is what the last answer says of 6 GHz.
fn sendCountry(work: *Work, code: [2]u8, env: u8, parts: *u8) mcu.Error!usize {
    const rules = work.clc orelse return 0;
    const answered = work.chip_cap & CHIP_CAP_CLC_EVENT != 0;
    var walk = Rules{ .rules = rules, .code = code };
    var sent: usize = 0;
    while (walk.next()) |rule| {
        const data = rule[rule_header..];
        const total = set_clc_header + data.len;
        if (total > work.scratch.len) {
            say(work.sys, "a country rule of %u bytes is too long to send", .{@as(u32, @intCast(data.len))});
            continue;
        }
        const payload = work.scratch[0..total];
        @memset(payload[0..set_clc_header], 0);
        payload[0] = 1;
        mcu.put16(payload.ptr, 2, @intCast(total));
        payload[4] = CLC_POWER;
        payload[5] = env;
        payload[7] = if (answered) 1 else 0;
        @memcpy(payload[8..12], rule[0..4]);
        payload[12] = work.power_type;
        // No machine's own country list: the firmware's for 6 GHz.
        payload[13] = 0xff;
        @memcpy(payload[set_clc_header..], data);
        const answer = try mcu.send(work, mcu.ce(mcu.CE_SET_CLC), payload, answered);
        if (answer) |reply| {
            const body = reply.payload();
            if (body.len >= 9) parts.* = body[8];
        }
        sent += 1;
    }
    return sent;
}

/// The power type of a 6 GHz operation's regulatory info: low power
/// indoors (also where an indoor one enabled it), standard power (also an
/// indoor one's), very low power; unset for any other, and for none.
pub fn powerOf(regulatory: ?u8) u8 {
    return switch (regulatory orelse return POWER_UNSET) {
        0, 3 => POWER_LPI,
        1, 4, 8 => POWER_SP,
        2 => POWER_VLP,
        else => POWER_UNSET,
    };
}

/// The 6 GHz power type set for the access point `target` the station
/// joins (unset for one on another band, and with null once it has
/// left), and the country's rules sent again where it changed.
pub fn powerFor(work: *Work, target: ?*const scan.Network) void {
    var wanted: u8 = POWER_UNSET;
    if (target) |joined| {
        if (joined.band == scan.BAND_6G) wanted = powerOf(joined.six_power);
    }
    if (wanted == work.power_type) return;
    work.power_type = wanted;
    tell(work) catch say(work.sys, "the country's rules could not be sent again", .{});
}

/// The parts of 6 GHz the firmware's answer opens (a bit each, UNII-5 in
/// bit 1 to UNII-8 in bit 4), as the 6 GHz channels open, a bit each: a
/// channel in a part that is shut is shut.
pub fn sixOpen(parts: u8) u64 {
    const ranges = [_]struct { bit: u3, low: u32, high: u32 }{
        .{ .bit = 1, .low = 5925, .high = 6425 },
        .{ .bit = 2, .low = 6425, .high = 6525 },
        .{ .bit = 3, .low = 6525, .high = 6875 },
        .{ .bit = 4, .low = 6875, .high = 7125 },
    };
    var open: u64 = 0;
    for (0..scan.six_count) |index| {
        const mhz = 5950 + 5 * @as(u32, scan.sixChannel(index));
        const shut = for (ranges) |range| {
            if (parts & (@as(u8, 1) << range.bit) == 0 and mhz >= range.low and mhz <= range.high) break true;
        } else false;
        if (!shut) open |= @as(u64, 1) << @intCast(index);
    }
    return open;
}

/// After a scan pass: the country the locale settings name, else the one
/// the strongest access point heard names, told to the firmware when it is
/// another - unless a network is joined, whose rules hold until it is
/// left.
pub fn learn(work: *Work) void {
    if (work.join.state != .idle) return;
    if (settingCountry(work)) |code| return choose(work, code, ENV_ANY, "the locale settings say");
    const named = work.heard.countryNamer() orelse return;
    const env: u8 = switch (named.country_env) {
        'I' => ENV_INDOOR,
        'O' => ENV_OUTDOOR,
        else => ENV_ANY,
    };
    choose(work, named.country, env, "the access points say");
}

/// The country `code`, used as `env` says, told to the firmware when it
/// is another than the one the radio keeps, and said with `source`.
fn choose(work: *Work, code: [2]u8, env: u8, source: [*:0]const u8) void {
    if (same(code, work.country[0..2].*) and env == work.country_env) return;
    work.country[0] = code[0];
    work.country[1] = code[1];
    work.country_env = env;
    tell(work) catch |failure| {
        say(work.sys, "the country %s cannot be told to the firmware: %s", .{ @as([*:0]const u8, &work.country), @as([*:0]const u8, @errorName(failure)) });
        return;
    };
    const first = @ctz(work.six_open);
    if (work.six_open == 0) {
        say(work.sys, "the country is %s, as %s: no 6 GHz channel open", .{ @as([*:0]const u8, &work.country), source });
    } else {
        const last = 63 - @clz(work.six_open);
        say(work.sys, "the country is %s, as %s: 6 GHz channels %u to %u open", .{ @as([*:0]const u8, &work.country), source, @as(u32, scan.sixChannel(first)), @as(u32, scan.sixChannel(last)) });
    }
}

/// The country the locale settings name: the code of locale.library's
/// default locale, which `C:SetPrefs` makes from the Region page's
/// country. Null where they name none - the library's own locale,
/// `default`, stands then - or where the code is not two letters, or
/// locale.library is not there.
fn settingCountry(work: *Work) ?[2]u8 {
    const sys = work.sys;
    const library: *LocaleBase = @ptrCast(sys.OpenLibrary(locale.LOCALENAME, 1) orelse return null);
    defer sys.CloseLibrary(library.lib());
    const loc = library.OpenLocale(null) orelse return null;
    defer library.CloseLocale(loc);
    return countryCode(loc.locale_name, loc.country_code);
}

/// A locale's country as its name and code give it: the code's two
/// letters in capitals; null for the library's own locale, or a code that
/// is not two letters.
fn countryCode(name: [*:0]const u8, code: [*:0]const u8) ?[2]u8 {
    const own = "default";
    var at: usize = 0;
    while (at < own.len and name[at] == own[at]) : (at += 1) {}
    if (at == own.len and name[at] == 0) return null;
    if (code[0] == 0 or code[1] == 0 or code[2] != 0) return null;
    return .{ letter(code[0]) orelse return null, letter(code[1]) orelse return null };
}

fn letter(char: u8) ?u8 {
    if (char >= 'A' and char <= 'Z') return char;
    if (char >= 'a' and char <= 'z') return char - 0x20;
    return null;
}

fn same(one: [2]u8, other: [2]u8) bool {
    return one[0] == other[0] and one[1] == other[1];
}

// --- tests ----------------------------------------------------------------------

const testing = @import("std").testing;

test "the power tables of the card's type, and a country's rules among them" {
    const rules = [_]u8{ 'U', 'S', '-', '0', 2, 0, 0xaa, 0xbb } ++
        [_]u8{ 'D', 'E', '-', '0', 1, 0, 0x11 } ++
        [_]u8{ 'D', 'E', '0', '0', 2, 0, 0x22, 0x33 } ++
        [_]u8{0} ** 17;
    const header_type0 = [_]u8{ entry_header + 4, 0, 0, 0, CLC_POWER, 1, 255, 0 } ++ [_]u8{0} ** 8;
    const header_regd = [_]u8{ entry_header, 0, 0, 0, 3, 1, 0, 1 } ++ [_]u8{0} ** 8;
    const header_type1 = [_]u8{ entry_header + rules.len, 0, 0, 0, CLC_POWER, 1, 255, 1 } ++ [_]u8{0} ** 8;
    const tables = header_type0 ++ [_]u8{ 1, 2, 3, 4 } ++ header_regd ++ header_type1 ++ rules;
    try testing.expectEqualSlices(u8, &.{ 1, 2, 3, 4 }, powerRules(&tables, 0).?);
    const kept = powerRules(&tables, 1).?;
    try testing.expectEqual(rules.len, kept.len);
    var walk = Rules{ .rules = kept, .code = "DE".* };
    try testing.expectEqualSlices(u8, &.{ 'D', 'E', '-', '0', 1, 0, 0x11 }, walk.next().?);
    try testing.expectEqualSlices(u8, &.{ 'D', 'E', '0', '0', 2, 0, 0x22, 0x33 }, walk.next().?);
    try testing.expect(walk.next() == null);
    var none = Rules{ .rules = kept, .code = "FR".* };
    try testing.expect(none.next() == null);
    // An entry longer than what is left: the tables do not hold together.
    try testing.expect(powerRules(&header_type1, 1) == null);
}

test "the 6 GHz channels the parts open" {
    try testing.expectEqual(@as(u64, 0), sixOpen(0));
    try testing.expectEqual((@as(u64, 1) << scan.six_count) - 1, sixOpen(0xff));
    // UNII-5 alone: 1 to 93 (5955 to 6415 MHz).
    const five = sixOpen(1 << 1);
    try testing.expectEqual(@as(u7, 24), @popCount(five));
    try testing.expectEqual(@as(u8, 93), scan.sixChannel(63 - @clz(five)));
    // UNII-7 and 8 shut: 185 (6875 MHz) sits on their border and is shut.
    const low = sixOpen(0b111);
    try testing.expectEqual(@as(u8, 113), scan.sixChannel(63 - @clz(low)));
}

test "the 6 GHz power type of an access point's regulatory info" {
    try testing.expectEqual(@as(u8, POWER_LPI), powerOf(0));
    try testing.expectEqual(@as(u8, POWER_LPI), powerOf(3));
    try testing.expectEqual(@as(u8, POWER_SP), powerOf(1));
    try testing.expectEqual(@as(u8, POWER_SP), powerOf(8));
    try testing.expectEqual(@as(u8, POWER_VLP), powerOf(2));
    try testing.expectEqual(@as(u8, POWER_UNSET), powerOf(7));
    try testing.expectEqual(@as(u8, POWER_UNSET), powerOf(null));
}

test "the country the locale settings name: none for the library's own locale, two letters in capitals" {
    try testing.expectEqual(@as(?[2]u8, "DE".*), countryCode("deutschland", "DE"));
    try testing.expectEqual(@as(?[2]u8, "CH".*), countryCode("schweiz", "ch"));
    try testing.expectEqual(@as(?[2]u8, null), countryCode("default", "US"));
    try testing.expectEqual(@as(?[2]u8, "US".*), countryCode("defaults", "US"));
    try testing.expectEqual(@as(?[2]u8, null), countryCode("deutschland", ""));
    try testing.expectEqual(@as(?[2]u8, null), countryCode("deutschland", "DEU"));
    try testing.expectEqual(@as(?[2]u8, null), countryCode("deutschland", "D1"));
}
