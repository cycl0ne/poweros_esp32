// SPDX-License-Identifier: MPL-2.0
//! A thermal zone the firmware's code describes, read through
//! acpi.resource: its temperature (`_TMP`), its hot and critical
//! temperatures (`_HOT`, `_CRT`), and how often it wants to be read
//! (`_TZP`).
//!
//! **Its units.** The firmware answers temperatures in tenths of a
//! kelvin, counted from 273.0, 273.1 or 273.2 kelvin as its writer chose,
//! and which its critical temperature shows: one that ends in 0 or 5
//! tenths was written from 273.0, one in 1 or 6 from 273.1, any other
//! from 273.2 - the last too where the zone has none. A critical or hot
//! temperature at or below zero degrees is none. A period is in tenths
//! of a second; none, or 0, is a zone that says when its temperature
//! changes, and is read then.
//!
//! **The order it is first asked in**: its limits - `_CRT`, `_HOT`,
//! `_PSV` and `_AC0` to `_AC9` - before its temperature, since some
//! firmware answers a temperature right only once those were asked, and
//! some turns the machine off on a `_TMP` asked before them.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = acpi.AcpiBase;

/// Tenths of a kelvin zero degrees is at the most, which a critical or a
/// hot temperature has to be above; and the most a temperature is taken
/// to be (10 000 kelvin), beyond which an answer is none.
const ZERO_DEGREES: u64 = 2732;
const HIGHEST: u64 = 100_000;

/// The limits a zone was first asked for before its temperature, beside
/// its critical and its hot one.
const asked_first = [_][*:0]const u8{ "_PSV", "_AC0", "_AC1", "_AC2", "_AC3", "_AC4", "_AC5", "_AC6", "_AC7", "_AC8", "_AC9" };

/// A zone's limits in thousandths of a degree (0: none), and what its
/// tenths of a kelvin are counted from, in thousandths of a degree.
pub const Limits = struct { hot: i32 = 0, critical: i32 = 0, offset: i32 = 273_200 };

/// The zone's limits, asked in the order some firmware needs.
pub fn limits(ab: *AcpiBase, zone: *acpi.AcpiNode) Limits {
    const critical = integerOf(ab, zone, "_CRT");
    const hot = integerOf(ab, zone, "_HOT");
    for (asked_first) |name| _ = integerOf(ab, zone, name);
    const offset = offsetOf(critical orelse 0);
    return .{ .hot = limitOf(hot, offset), .critical = limitOf(critical, offset), .offset = offset };
}

/// The zone's temperature in thousandths of a degree, counted from
/// `offset`; null where it answers none.
pub fn read(ab: *AcpiBase, zone: *acpi.AcpiNode, offset: i32) ?i32 {
    return millicelsiusOf(integerOf(ab, zone, "_TMP") orelse return null, offset);
}

/// How many rounds of `round_ms` lie between two readings the zone asks
/// for (`_TZP`): 0 for one read when it says its temperature changed.
pub fn period(ab: *AcpiBase, zone: *acpi.AcpiNode, round_ms: u32) u32 {
    return periodOf(integerOf(ab, zone, "_TZP"), round_ms);
}

/// What a critical temperature of `critical` tenths of a kelvin (0: none)
/// says the firmware counts from, in thousandths of a degree.
pub fn offsetOf(critical: u64) i32 {
    if (critical == 0) return 273_200;
    return switch (critical % 5) {
        0 => 273_000,
        1 => 273_100,
        else => 273_200,
    };
}

/// `tenths` of a kelvin in thousandths of a degree, counted from
/// `offset`; null for an answer that is no temperature.
pub fn millicelsiusOf(tenths: u64, offset: i32) ?i32 {
    if (tenths > HIGHEST) return null;
    return @as(i32, @intCast(tenths * 100)) - offset;
}

/// A limit of `tenths` of a kelvin (null: none given) in thousandths of a
/// degree, counted from `offset`: 0 for none, and for one at or below
/// zero degrees.
pub fn limitOf(tenths: ?u64, offset: i32) i32 {
    const given = tenths orelse return 0;
    if (given <= ZERO_DEGREES) return 0;
    return millicelsiusOf(given, offset) orelse 0;
}

/// Rounds of `round_ms` in a period of `tenths` of a second (null: none
/// given), a part of one counted whole: 0 for none.
pub fn periodOf(tenths: ?u64, round_ms: u32) u32 {
    const given = tenths orelse return 0;
    if (given == 0 or round_ms == 0) return 0;
    // @min answers the narrowest type that holds it: widened again
    // before the sum.
    const capped: u64 = @min(given, 1 << 32);
    const rounds: u64 = (capped * 100 + round_ms - 1) / round_ms;
    return @intCast(@min(rounds, 1 << 16));
}

/// The zone's integer `name`, or null where it has none or answers no
/// integer.
fn integerOf(ab: *AcpiBase, zone: *acpi.AcpiNode, name: [*:0]const u8) ?u64 {
    const value = ab.EvaluateAcpi(zone, name, null, 0, null) orelse return null;
    defer ab.FreeAcpiValue(value);
    if (value.kind != acpi.ACPI_VALUE_INTEGER) return null;
    return value.integer;
}
