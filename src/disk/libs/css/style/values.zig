// SPDX-License-Identifier: MIT
//! Numbers and the units CSS measures in (CSS Values 4 and 5): what each
//! unit is of - a length, an angle, a time, a frequency, a resolution or
//! a share of a grid's free room -, how the absolute ones convert to the
//! unit each kind is written back in, and how a number is written back
//! (CSSOM: at most six decimals, no exponent).
//!
//! A math function's type is made of the same kinds (`Type`): `calc(1px
//! * 2px)` is a length squared, `calc(1px / 1em)` a number. Percentages
//! are a kind of their own until they meet what they are a percentage
//! of, which the type's percent hint records.

const std = @import("std");

/// What a dimension is of; `percent` for a percentage.
pub const Base = enum(u3) { length, angle, time, frequency, resolution, flex, percent };

pub const Unit = enum(u8) {
    /// A plain number.
    none,
    percent,
    // Absolute lengths.
    px,
    cm,
    mm,
    q,
    in,
    pt,
    pc,
    // The font's: its size, the heights of an x and of a capital, the
    // advances of a `0` and of `水`, the line's height; each also the
    // root element's.
    em,
    rem,
    ex,
    rex,
    cap,
    rcap,
    ch,
    rch,
    ic,
    ric,
    lh,
    rlh,
    // The viewport's: as it is, small (with everything a browser may
    // show over it shown), large (without) and dynamic.
    vw,
    vh,
    vi,
    vb,
    vmin,
    vmax,
    svw,
    svh,
    svi,
    svb,
    svmin,
    svmax,
    lvw,
    lvh,
    lvi,
    lvb,
    lvmin,
    lvmax,
    dvw,
    dvh,
    dvi,
    dvb,
    dvmin,
    dvmax,
    // A query container's; the small viewport's where there is none.
    cqw,
    cqh,
    cqi,
    cqb,
    cqmin,
    cqmax,
    // Angles.
    deg,
    grad,
    rad,
    turn,
    // Times.
    s,
    ms,
    // Frequencies.
    hz,
    khz,
    // Resolutions.
    dpi,
    dpcm,
    dppx,
    x,
    /// A share of a grid's free room.
    fr,

    /// The unit as CSS writes it back.
    pub fn name(unit: Unit) []const u8 {
        return switch (unit) {
            .none => "",
            .percent => "%",
            .q => "q",
            .hz => "Hz",
            .khz => "kHz",
            else => @tagName(unit),
        };
    }

    pub fn base(unit: Unit) ?Base {
        return switch (@intFromEnum(unit)) {
            @intFromEnum(Unit.none) => null,
            @intFromEnum(Unit.percent) => .percent,
            @intFromEnum(Unit.px)...@intFromEnum(Unit.cqmax) => .length,
            @intFromEnum(Unit.deg)...@intFromEnum(Unit.turn) => .angle,
            @intFromEnum(Unit.s)...@intFromEnum(Unit.ms) => .time,
            @intFromEnum(Unit.hz)...@intFromEnum(Unit.khz) => .frequency,
            @intFromEnum(Unit.dpi)...@intFromEnum(Unit.x) => .resolution,
            else => .flex,
        };
    }

    /// Whether a value in the unit is known without the element: an
    /// absolute length, an angle, a time, a frequency or a resolution.
    pub fn absolute(unit: Unit) bool {
        return canonicalFactor(unit) != null;
    }

    /// The unit a kind of dimension is written back in once converted.
    pub fn canonical(b: Base) Unit {
        return switch (b) {
            .length => .px,
            .angle => .deg,
            .time => .s,
            .frequency => .hz,
            .resolution => .dppx,
            .flex => .fr,
            .percent => .percent,
        };
    }

    /// How many of its kind's canonical unit one of `unit` is; null for
    /// a unit that needs the element or the viewport.
    pub fn canonicalFactor(unit: Unit) ?f64 {
        return switch (unit) {
            .px, .deg, .s, .hz, .dppx, .x, .fr, .percent, .none => 1,
            .cm => 96.0 / 2.54,
            .mm => 96.0 / 25.4,
            .q => 96.0 / 101.6,
            .in => 96,
            .pt => 4.0 / 3.0,
            .pc => 16,
            .grad => 0.9,
            .rad => 180.0 / std.math.pi,
            .turn => 360,
            .ms => 0.001,
            .khz => 1000,
            .dpi => 1.0 / 96.0,
            .dpcm => 2.54 / 96.0,
            else => null,
        };
    }
};

/// A unit by its name, in any case; `%` is not one (a percentage is a
/// token of its own).
pub fn unitOf(name: []const u8) ?Unit {
    var lower: [8]u8 = undefined;
    if (name.len == 0 or name.len > lower.len) return null;
    for (name, 0..) |c, i| lower[i] = std.ascii.toLower(c);
    const unit = std.meta.stringToEnum(Unit, lower[0..name.len]) orelse return null;
    return switch (unit) {
        .none, .percent => null,
        else => unit,
    };
}

/// A math function's type: the power of each kind of dimension in it,
/// and what its percentages are of once they meet a dimension (CSS
/// Typed OM's "type", which CSS Values 4 types math functions with).
pub const Type = struct {
    powers: [7]i8 = @splat(0),
    hint: ?Base = null,

    pub const number: Type = .{};

    pub fn of(unit: Unit) Type {
        var t = Type{};
        if (unit.base()) |b| t.powers[@intFromEnum(b)] = 1;
        return t;
    }

    fn power(t: Type, b: Base) i8 {
        return t.powers[@intFromEnum(b)];
    }

    /// Percentages counted as what they are of.
    fn applyHint(t: *Type, hint: Base) void {
        const percent = @intFromEnum(Base.percent);
        t.powers[@intFromEnum(hint)] += t.powers[percent];
        t.powers[percent] = 0;
        t.hint = hint;
    }

    fn samePowers(a: Type, b: Type) bool {
        return std.mem.eql(i8, &a.powers, &b.powers);
    }

    /// The type of a sum of the two; null when they cannot be added.
    /// A percentage is added to a dimension only of the kind `basis` -
    /// what the context resolves percentages against (a length for
    /// `width`; nothing for `rgb()`, whose percentages are its own).
    pub fn add(one: Type, two: Type, basis: ?Base) ?Type {
        var a = one;
        var b = two;
        if (a.hint != null and b.hint != null and a.hint != b.hint) return null;
        if (a.hint) |hint| {
            if (b.hint == null) b.applyHint(hint);
        } else if (b.hint) |hint| a.applyHint(hint);
        if (samePowers(a, b)) return a;
        const has_percent = a.power(.percent) != 0 or b.power(.percent) != 0;
        if (!has_percent) return null;
        const hint = basis orelse return null;
        if (hint == .percent) return null;
        a.applyHint(hint);
        b.applyHint(hint);
        if (samePowers(a, b)) return a;
        return null;
    }

    /// The type of a product of the two; null when their percentages
    /// are of different kinds.
    pub fn multiply(one: Type, two: Type) ?Type {
        var a = one;
        var b = two;
        if (a.hint != null and b.hint != null and a.hint != b.hint) return null;
        if (a.hint) |hint| {
            if (b.hint == null) b.applyHint(hint);
        } else if (b.hint) |hint| a.applyHint(hint);
        for (&a.powers, b.powers) |*p, q| p.* += q;
        return a;
    }

    /// A percentage's type where the context resolves percentages
    /// against `basis`: that kind of dimension, its percent hint set
    /// (CSS Values 4's type checking); a percentage of its own where
    /// there is no basis or the basis is a percentage.
    pub fn ofPercent(basis: ?Base) Type {
        var t = Type.of(.percent);
        if (basis) |b| if (b != .percent) t.applyHint(b);
        return t;
    }

    /// Whether every power is 0: a number, perhaps one a percentage
    /// went into (`100% / 100px`), as the numeric functions' arguments
    /// that must be numbers may be.
    pub fn isUnitless(t: Type) bool {
        return samePowers(t, .{});
    }

    pub fn invert(t: Type) Type {
        var inverted = t;
        for (&inverted.powers) |*p| p.* = -p.*;
        return inverted;
    }

    /// The one kind of dimension the type is, to the first power; null
    /// for a number or anything else.
    pub fn single(t: Type) ?Base {
        var found: ?Base = null;
        for (t.powers, 0..) |p, i| {
            if (p == 0) continue;
            if (p != 1 or found != null) return null;
            found = @enumFromInt(i);
        }
        return found;
    }

    pub fn isNumber(t: Type) bool {
        return samePowers(t, .{}) and t.hint == null;
    }

    /// Whether a value of the type may stand where `want` is asked for.
    pub fn matches(t: Type, want: Want) bool {
        if (want.base) |b| {
            const kind = t.single() orelse return false;
            if (b == .percent) return kind == .percent and t.hint == null;
            if (kind == .percent) return want.percent and (t.hint == null or t.hint == b);
            if (kind != b) return false;
            return t.hint == null or (want.percent and t.hint == b);
        }
        if (t.isNumber()) return true;
        // A number or a percentage, as an opacity is, but not the two
        // added.
        return want.percent and t.single() == .percent and t.hint == null;
    }
};

/// What a context takes: a kind of dimension or a number (`base` null),
/// and whether percentages too.
pub const Want = struct {
    base: ?Base = null,
    percent: bool = false,
    /// A number written as an integer (CSS rounds a math function to
    /// one).
    integer: bool = false,

    pub const number: Want = .{};
    pub const integer_value: Want = .{ .integer = true };
    pub const length: Want = .{ .base = .length };
    pub const length_percentage: Want = .{ .base = .length, .percent = true };
    pub const angle: Want = .{ .base = .angle };
    pub const angle_percentage: Want = .{ .base = .angle, .percent = true };
    pub const time: Want = .{ .base = .time };
    pub const frequency: Want = .{ .base = .frequency };
    pub const resolution: Want = .{ .base = .resolution };
    pub const flex: Want = .{ .base = .flex };
    pub const percentage: Want = .{ .base = .percent };
};

/// A number as CSSOM writes it: rounded to six decimals, or from 10 up
/// to six significant digits as browsers keep them (`73.3386`); as
/// short as it goes, no exponent, and no sign on a zero.
pub fn writeNumber(out: anytype, value: f64) !void {
    var rounded = @round(value * 1e6) / 1e6;
    // Six significant digits above 1, as browsers write them.
    if (@abs(value) >= 10 and @abs(value) < 1e6) {
        const digits: i32 = @intFromFloat(@floor(std.math.log10(@abs(value)))); // 1 for 10..99
        const scale = std.math.pow(f64, 10, @floatFromInt(5 - digits));
        rounded = @round(value * scale) / scale;
    }
    if (!std.math.isFinite(value)) rounded = value;
    if (rounded == 0) rounded = 0;
    if (rounded == @trunc(rounded) and @abs(rounded) < 1e18) {
        try out.print("{d}", .{@as(i64, @intFromFloat(rounded))});
        return;
    }
    try out.print("{d}", .{rounded});
}

/// A number and its unit written back.
pub fn writeDimension(out: anytype, value: f64, unit: Unit) !void {
    try writeNumber(out, value);
    try out.writeAll(unit.name());
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;

fn expectNumber(value: f64, expected: []const u8) !void {
    var buffer: [64]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeNumber(&writer, value);
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "numbers written as CSSOM writes them" {
    try expectNumber(0.1 + 0.2, "0.3");
    try expectNumber(73.33859777674, "73.3386");
    try expectNumber(0.123456789, "0.123457");
    try expectNumber(-0.0, "0");
    try expectNumber(1.0 / 3.0, "0.333333");
    try expectNumber(-2.5, "-2.5");
    try expectNumber(1e6, "1000000");
    try expectNumber(0.0000004, "0");
}

test "units and their kinds" {
    try testing.expectEqual(Unit.q, unitOf("Q").?);
    try testing.expectEqual(Unit.khz, unitOf("KHZ").?);
    try testing.expectEqual(null, unitOf("percent"));
    try testing.expectEqual(Base.length, Unit.svmin.base().?);
    try testing.expectEqual(Base.resolution, Unit.x.base().?);
    try testing.expectApproxEqAbs(@as(f64, 37.795276), Unit.cm.canonicalFactor().?, 1e-6);
    try testing.expectEqual(null, Unit.em.canonicalFactor());
}

test "types as CSS Typed OM adds and multiplies them" {
    const length = Type.of(.px);
    const percent = Type.of(.percent);
    const sum = Type.add(length, percent, .length).?;
    try testing.expectEqual(null, Type.add(length, percent, null));
    try testing.expect(sum.matches(Want.length_percentage));
    try testing.expect(!sum.matches(Want.length));
    try testing.expectEqual(null, Type.add(length, Type.of(.deg), .length));
    try testing.expectEqual(null, Type.add(length, Type.number, .length));
    const area = Type.multiply(length, length).?;
    try testing.expectEqual(null, area.single());
    try testing.expect(Type.multiply(area, length.invert()).?.matches(Want.length));
    try testing.expect(Type.multiply(length, length.invert()).?.isNumber());
    try testing.expect(percent.matches(Want{ .percent = true }));
    try testing.expect(!percent.matches(Want.number));
}
