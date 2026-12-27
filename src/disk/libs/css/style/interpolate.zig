// SPDX-License-Identifier: MIT
//! Values mixed (css.library 1.17, E52): what an animation and a
//! transition show between two computed values of a property - CSS
//! Values 4's interpolation (§3), as CSS Animations 1 and CSS
//! Transitions 1 use it.
//!
//! A property's computed value is fields of a group (computed.zig's
//! slot), and each field is mixed by its type: a number, a length or a
//! percentage (a length and a percentage as their sum) in a straight
//! line, an integer rounded (a half up); a colour in sRGB where both are sRGB's
//! legacy colours, in Oklab otherwise, premultiplied (CSS Color 4 §12) -
//! two `currentcolor`s the same value, which shows what `color` shows,
//! so two colours made from it alike, and a border's colour shown a
//! colour of its own, never painted as `currentcolor` is (1.29) -;
//! a list item by item where both have as many items - shadows padded
//! with transparent ones, transforms and filters with the functions that
//! do nothing (CSS Transforms 1 §9, Filter Effects 1 §11) -; a struct
//! field by field where its kinds agree. Transforms with a
//! three-dimensional function in them (1.20) as CSS Transforms 2 has
//! them: function by function while the two lists' pair up, the rest of
//! each as one matrix, taken apart and put together again
//! (matrix.zig). Everything else - a keyword, a
//! name, a calculation, items of two kinds - is discrete: the first
//! value up to half way, the second from there (CSS Values 4 §3.1.1);
//! `visibility`, `display` and `content-visibility` show between the two
//! the one that is shown (CSS Display 4 §5, CSS Containment 2 §4.1).
//! `math-depth` is an integer only between two keyframes that give one,
//! and `font-size: math` in a keyframe flips, as Blink has them (1.26).
//! The legacy flex box's `-webkit-box-*` flip between any two keyframes,
//! the number and the integer too, and are never transitioned (1.28).
//!
//! A transition keeps its two values past the cascade's styles: they are
//! copied into its own memory (`copy`), and what is mixed of them is
//! kept again in the cascade's (`keepDeep`). A value with a calculation
//! or a gradient in it is not copied: such a property is not
//! transitioned.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const properties = @import("properties.zig");
const colour = @import("colour.zig");
const memory_module = @import("memory.zig");
const matrix = @import("matrix.zig");
const Builder = computed.Builder;
const Group = computed.Group;
const Error = computed.Error;
const Memory = memory_module.Memory;

/// The most items of a list mixed item by item.
const most_items = 64;

/// What a copy took: each block, to be given back.
pub const Keeper = struct {
    memory: Memory,
    blocks: memory_module.List([]align(8) u8) = .{},

    pub fn alloc(k: *Keeper, comptime T: type, n: usize) Error![]T {
        const bytes = (k.memory.alloc(u64, (n * @sizeOf(T) + 7) / 8) orelse return error.OutOfMemory);
        const raw: []align(8) u8 = std.mem.sliceAsBytes(bytes);
        if (!k.blocks.append(k.memory, raw)) {
            k.memory.free(u64, bytes);
            return error.OutOfMemory;
        }
        const items: [*]T = @ptrCast(@alignCast(raw.ptr));
        return items[0..n];
    }

    pub fn deinit(k: *Keeper) void {
        for (k.blocks.items()) |raw| {
            const words: [*]u64 = @ptrCast(raw.ptr);
            k.memory.free(u64, words[0 .. raw.len / 8]);
        }
        k.blocks.deinit(k.memory);
    }
};

// --- by type ------------------------------------------------------------------------

/// The list a `?[*]const T` field after a count holds: its item's type.
fn listItem(comptime P: type) ?type {
    const info = @typeInfo(P);
    if (info != .optional) return null;
    const child = @typeInfo(info.optional.child);
    if (child != .pointer or child.pointer.size != .many or child.pointer.sentinel_ptr != null) return null;
    return child.pointer.child;
}

/// A struct's fields as they are mixed: one alone, or a count and the
/// list after it.
const Entry = struct {
    name: []const u8,
    list: ?[]const u8 = null,
    /// How many items each the count counts: two for a shape's points,
    /// an x and a y each (since 1.43; one before, which mixed and kept
    /// half of them).
    per: u32 = 1,
};

fn planOf(comptime T: type) []const Entry {
    comptime {
        @setEvalBranchQuota(100_000);
        const fields = @typeInfo(T).@"struct".fields;
        var list: []const Entry = &.{};
        var i = 0;
        while (i < fields.len) : (i += 1) {
            const f = fields[i];
            if (f.type == u32 and i + 1 < fields.len and listItem(fields[i + 1].type) != null) {
                const per: u32 = if (T == css.ShapeOutside and std.mem.eql(u8, f.name, "point_count")) 2 else 1;
                list = list ++ &[_]Entry{.{ .name = f.name, .list = fields[i + 1].name, .per = per }};
                i += 1;
            } else list = list ++ &[_]Entry{.{ .name = f.name }};
        }
        return list;
    }
}

fn isString(comptime P: type) bool {
    const info = @typeInfo(P);
    return info == .pointer and info.pointer.size == .many and info.pointer.child == u8 and info.pointer.sentinel_ptr != null;
}

fn lerp(a: f64, b: f64, p: f64) f64 {
    return a + (b - a) * p;
}

/// Mixing, comparing and copying a value of a type.
fn Ops(comptime T: type) type {
    return struct {
        /// `x` to `y` at `p` into `out`; false where it is discrete.
        fn mix(b: *Builder, out: *T, x: *const T, y: *const T, p: f64) Error!bool {
            if (equal(x, y)) {
                out.* = x.*;
                return true;
            }
            switch (@typeInfo(T)) {
                .float => {
                    out.* = @floatCast(lerp(x.*, y.*, p));
                    return true;
                },
                .int => |info| if (info.signedness == .signed) {
                    // To the nearest, a half towards +infinity, as Blink
                    // rounds `z-index`, `order` and `math-depth`.
                    const v = @floor(lerp(@floatFromInt(x.*), @floatFromInt(y.*), p) + 0.5);
                    out.* = @intFromFloat(std.math.clamp(v, @as(f64, @floatFromInt(std.math.minInt(T))), @as(f64, @floatFromInt(std.math.maxInt(T)))));
                    return true;
                },
                .array => |a| {
                    var all_smooth = true;
                    for (out, x, y) |*o, *xi, *yi| all_smooth = try Ops(a.child).mix(b, o, xi, yi, p) and all_smooth;
                    if (!all_smooth) out.* = if (p < 0.5) x.* else y.*;
                    return all_smooth;
                },
                .@"struct" => |s| if (s.layout != .@"packed") {
                    // `text-fit` flips half way, as Chrome 159 animates
                    // it (1.43).
                    if (T == css.TextFit) {
                        out.* = if (p < 0.5) x.* else y.*;
                        return false;
                    }
                    if (T == css.Colour) return mixColour(out, x, y, p);
                    if (T == css.LengthPercentage) return mixLength(out, x, y, p);
                    if (comptime isIndividual(T)) return mixIndividual(T, out, x, y, p);
                    if (comptime isGapList(T)) return mixGapList(T, b, out, x, y, p);
                    if (T == css.ShapeOutside and x.kind == .path and y.kind == .path) return mixPath(b, out, x, y, p);
                    if (T == css.ShapeOutside and x.kind == y.kind and !givenAlike(x, y)) return mixGivenAlike(b, out, x, y, p);
                    if (@hasField(T, "kind") and x.kind != y.kind) {
                        out.* = if (p < 0.5) x.* else y.*;
                        return false;
                    }
                    var all_smooth = true;
                    var result: T = x.*;
                    @setEvalBranchQuota(100_000);
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            var count: u32 = 0;
                            // Apart: a list's room inlined here grows
                            // a shape's frame past 4 KB.
                            all_smooth = try @call(.never_inline, mixList, .{ @typeInfo(@FieldType(T, l)).optional.child, b, &count, &@field(result, l), @field(x.*, e.name) * e.per, @field(x.*, l), @field(y.*, e.name) * e.per, @field(y.*, l), p }) and all_smooth;
                            @field(result, e.name) = count / e.per;
                        } else {
                            all_smooth = try Ops(@FieldType(T, e.name)).mix(b, &@field(result, e.name), &@field(x.*, e.name), &@field(y.*, e.name), p) and all_smooth;
                        }
                    }
                    out.* = if (all_smooth) result else if (p < 0.5) x.* else y.*;
                    return all_smooth;
                },
                else => {},
            }
            out.* = if (p < 0.5) x.* else y.*;
            return false;
        }

        /// `beneath` added to `out` (`compose`); false, `out` as it was,
        /// where the two do not add up.
        fn add(b: *Builder, out: *T, beneath: *const T, accumulate: bool) Error!bool {
            switch (@typeInfo(T)) {
                .float => {
                    out.* += beneath.*;
                    return true;
                },
                .int => |info| if (info.signedness == .signed) {
                    out.* +|= beneath.*;
                    return true;
                },
                .array => |a| {
                    var sum = out.*;
                    for (&sum, beneath) |*o, *u| if (!try Ops(a.child).add(b, o, u, accumulate)) return false;
                    out.* = sum;
                    return true;
                },
                .@"struct" => |s| if (s.layout != .@"packed") {
                    if (T == css.Colour or T == css.TextFit) return false;
                    if (T == css.LengthPercentage) return addLength(out, beneath);
                    if (comptime isIndividual(T)) return addIndividual(T, out, beneath, accumulate);
                    if (@hasField(T, "kind") and out.kind != beneath.kind) return false;
                    var sum = out.*;
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            if (@field(sum, e.name) != @field(beneath.*, e.name)) return false;
                            if (!sameItems(@typeInfo(@FieldType(T, l)).optional.child, @field(sum, e.name) * e.per, @field(sum, l), @field(beneath.*, l))) return false;
                        } else if (!try Ops(@FieldType(T, e.name)).add(b, &@field(sum, e.name), &@field(beneath.*, e.name), accumulate)) return false;
                    }
                    out.* = sum;
                    return true;
                },
                else => {},
            }
            // A keyword, a name: added only to itself.
            return equal(out, beneath);
        }

        /// Whether the two are mixed, not flipped half way.
        fn mixes(x: *const T, y: *const T) bool {
            if (equal(x, y)) return true;
            switch (@typeInfo(T)) {
                .float => return true,
                .int => |info| return info.signedness == .signed,
                .array => |a| {
                    for (x, y) |*xi, *yi| if (!Ops(a.child).mixes(xi, yi)) return false;
                    return true;
                },
                .@"struct" => |s| {
                    if (s.layout == .@"packed" or T == css.TextFit) return false;
                    if (T == css.Colour) return true;
                    if (T == css.LengthPercentage) return x.kind != .expression and y.kind != .expression;
                    if (comptime isIndividual(T)) {
                        var out: T = undefined;
                        return mixIndividual(T, &out, x, y, 0.5);
                    }
                    if (comptime isGapList(T)) return gapListMixes(T, x, y);
                    if (T == css.ShapeOutside and x.kind == .path and y.kind == .path) return pathsMix(x, y);
                    if (T == css.ShapeOutside and x.kind == y.kind and !givenAlike(x, y)) {
                        var xs = x.*;
                        var ys = y.*;
                        makeGivenAlike(&xs, &ys);
                        return Ops(T).mixes(&xs, &ys);
                    }
                    if (@hasField(T, "kind") and x.kind != y.kind) return false;
                    @setEvalBranchQuota(100_000);
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            if (!smoothList(@typeInfo(@FieldType(T, l)).optional.child, @field(x.*, e.name) * e.per, @field(x.*, l), @field(y.*, e.name) * e.per, @field(y.*, l))) return false;
                        } else if (!Ops(@FieldType(T, e.name)).mixes(&@field(x.*, e.name), &@field(y.*, e.name))) return false;
                    }
                    return true;
                },
                else => return false,
            }
        }

        /// Whether the two are the same value: lists and names by what
        /// they hold.
        fn equal(x: *const T, y: *const T) bool {
            // Two `currentcolor`s are one computed value, whatever colour
            // each came to (1.29): a change of `color` alone starts no
            // transition of a colour that is `currentcolor`, which shows
            // the colour `color` shows, as in Chrome 158.
            if (T == css.Colour and x.current and y.current) return true;
            // So are two colours made from it of one computed value.
            if (T == css.Colour and x.made != 0 and x.made == y.made) return true;
            switch (@typeInfo(T)) {
                .float, .int, .bool, .@"enum" => return x.* == y.*,
                .array => |a| {
                    for (x, y) |*xi, *yi| if (!Ops(a.child).equal(xi, yi)) return false;
                    return true;
                },
                .@"struct" => |s| {
                    if (s.layout == .@"packed") return @as(s.backing_integer.?, @bitCast(x.*)) == @as(s.backing_integer.?, @bitCast(y.*));
                    @setEvalBranchQuota(100_000);
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            const n = @field(x.*, e.name) * e.per;
                            if (n != @field(y.*, e.name) * e.per) return false;
                            const xs = @field(x.*, l);
                            const ys = @field(y.*, l);
                            if (xs != ys) {
                                if (xs == null or ys == null) return false;
                                const Item = @typeInfo(@typeInfo(@FieldType(T, l)).optional.child).pointer.child;
                                for (xs.?[0..n], ys.?[0..n]) |*xi, *yi| if (!Ops(Item).equal(xi, yi)) return false;
                            }
                        } else if (!Ops(@FieldType(T, e.name)).equal(&@field(x.*, e.name), &@field(y.*, e.name))) return false;
                    }
                    return true;
                },
                .pointer => {
                    if (comptime isString(T)) return std.mem.eql(u8, std.mem.span(x.*), std.mem.span(y.*));
                    return x.* == y.*;
                },
                .optional => |o| {
                    if (x.* == null or y.* == null) return x.* == null and y.* == null;
                    if (comptime isString(o.child)) return std.mem.eql(u8, std.mem.span(x.*.?), std.mem.span(y.*.?));
                    return x.* == y.*;
                },
                else => return std.mem.eql(u8, std.mem.asBytes(x), std.mem.asBytes(y)),
            }
        }

        /// The value made the keeper's: its lists and names copied; false
        /// for one with a calculation or another pointer in it.
        fn copy(k: *Keeper, v: *T) Error!bool {
            switch (@typeInfo(T)) {
                .array => |a| {
                    for (v) |*item| if (!try Ops(a.child).copy(k, item)) return false;
                    return true;
                },
                .@"struct" => |s| {
                    if (s.layout == .@"packed") return true;
                    @setEvalBranchQuota(100_000);
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            const Item = @typeInfo(@typeInfo(@FieldType(T, l)).optional.child).pointer.child;
                            if (@field(v.*, l)) |items| {
                                const n = @field(v.*, e.name) * e.per;
                                const copied = try k.alloc(Item, @max(n, 1));
                                @memcpy(copied[0..n], items[0..n]);
                                for (copied[0..n]) |*item| if (!try Ops(Item).copy(k, item)) return false;
                                @field(v.*, l) = copied.ptr;
                            }
                        } else if (!try Ops(@FieldType(T, e.name)).copy(k, &@field(v.*, e.name))) return false;
                    }
                    return true;
                },
                .pointer => {
                    if (comptime isString(T)) {
                        v.* = try copyString(k, std.mem.span(v.*));
                        return true;
                    }
                    return false;
                },
                .optional => |o| {
                    const inner = v.* orelse return true;
                    if (comptime isString(o.child)) {
                        v.* = try copyString(k, std.mem.span(inner));
                        return true;
                    }
                    return false;
                },
                else => return true,
            }
        }

        /// The value's lists and names kept again in the cascade's
        /// memory, as one the cascade made.
        fn keepDeep(b: *Builder, v: *T) Error!void {
            switch (@typeInfo(T)) {
                .array => |a| for (v) |*item| try Ops(a.child).keepDeep(b, item),
                .@"struct" => |s| {
                    if (s.layout == .@"packed") return;
                    @setEvalBranchQuota(100_000);
                    inline for (comptime planOf(T)) |e| {
                        if (e.list) |l| {
                            const Item = @typeInfo(@typeInfo(@FieldType(T, l)).optional.child).pointer.child;
                            try keepList(Item, b, @field(v.*, e.name) * e.per, &@field(v.*, l));
                        } else try Ops(@FieldType(T, e.name)).keepDeep(b, &@field(v.*, e.name));
                    }
                },
                .pointer => if (comptime isString(T)) {
                    v.* = try computed.keep(b, std.mem.span(v.*));
                },
                .optional => |o| if (comptime isString(o.child)) {
                    if (v.*) |text| v.* = try computed.keep(b, std.mem.span(text));
                },
                else => {},
            }
        }
    };
}

/// A path's data (`path()`) read a command at a time: its letter and
/// its numbers - an arc's flags as the digit each is, which may stand
/// without a separator -, the letter again where numbers go on past a
/// command's (a moveto's then lineto's).
const PathReader = struct {
    text: []const u8,
    at: usize = 0,
    letter: u8 = 0,

    const Command = struct { letter: u8, count: usize, numbers: [7]f64 };

    fn countOf(letter: u8) ?usize {
        return switch (std.ascii.toLower(letter)) {
            'z' => 0,
            'h', 'v' => 1,
            'm', 'l', 't' => 2,
            's', 'q' => 4,
            'c' => 6,
            'a' => 7,
            else => null,
        };
    }

    fn skip(r: *PathReader) void {
        while (r.at < r.text.len and (std.ascii.isWhitespace(r.text[r.at]) or r.text[r.at] == ',')) r.at += 1;
    }

    fn number(r: *PathReader, flag: bool) ?f64 {
        r.skip();
        if (r.at >= r.text.len) return null;
        if (flag) {
            const c = r.text[r.at];
            if (c != '0' and c != '1') return null;
            r.at += 1;
            return @floatFromInt(c - '0');
        }
        const start = r.at;
        if (r.text[r.at] == '+' or r.text[r.at] == '-') r.at += 1;
        var dot = false;
        while (r.at < r.text.len) : (r.at += 1) {
            const c = r.text[r.at];
            if (std.ascii.isDigit(c)) continue;
            if (c == '.' and !dot) {
                dot = true;
                continue;
            }
            if ((c == 'e' or c == 'E') and r.at > start) {
                r.at += 1;
                if (r.at < r.text.len and (r.text[r.at] == '+' or r.text[r.at] == '-')) r.at += 1;
                while (r.at < r.text.len and std.ascii.isDigit(r.text[r.at])) r.at += 1;
            }
            break;
        }
        return std.fmt.parseFloat(f64, r.text[start..r.at]) catch null;
    }

    /// The next command; null at the end, or where the data is wrong
    /// (`failed`).
    fn next(r: *PathReader, failed: *bool) ?Command {
        r.skip();
        if (r.at >= r.text.len) return null;
        const c = r.text[r.at];
        if (countOf(c) != null) {
            r.letter = c;
            r.at += 1;
        } else if (r.letter == 0 or r.letter == 'z' or r.letter == 'Z') {
            failed.* = true;
            return null;
        } else if (r.letter == 'M') {
            r.letter = 'L';
        } else if (r.letter == 'm') {
            r.letter = 'l';
        }
        var out = Command{ .letter = r.letter, .count = countOf(r.letter).?, .numbers = undefined };
        for (0..out.count) |i| {
            const flag = (out.letter == 'a' or out.letter == 'A') and (i == 3 or i == 4);
            out.numbers[i] = r.number(flag) orelse {
                failed.* = true;
                return null;
            };
        }
        return out;
    }
};

/// Path data `text` written again with absolute commands, as Blink
/// writes `d`'s computed value (css.library 1.49): each command's
/// letter in upper case, a moveto's further pairs a lineto's, a
/// relative point moved by the current one - a closepath's the
/// subpath's start -, its numbers each after a space (`M 10 5 H 50`
/// for `m 10 5 h 40`); up to the first error.
pub fn absolutePath(w: *std.Io.Writer, text: []const u8) std.Io.Writer.Error!void {
    var r = PathReader{ .text = text };
    var failed = false;
    var current = [2]f64{ 0, 0 };
    var start = current;
    var first = true;
    while (r.next(&failed)) |c| {
        const relative = std.ascii.isLower(c.letter);
        const letter = std.ascii.toUpper(c.letter);
        var n = c.numbers;
        const from = current;
        switch (letter) {
            'Z' => current = start,
            'H' => {
                if (relative) n[0] += from[0];
                current[0] = n[0];
            },
            'V' => {
                if (relative) n[0] += from[1];
                current[1] = n[0];
            },
            'A' => {
                if (relative) {
                    n[5] += from[0];
                    n[6] += from[1];
                }
                current = .{ n[5], n[6] };
            },
            else => {
                var i: usize = 0;
                while (i < c.count) : (i += 2) if (relative) {
                    n[i] += from[0];
                    n[i + 1] += from[1];
                };
                current = .{ n[c.count - 2], n[c.count - 1] };
            },
        }
        if (letter == 'M') start = current;
        if (!first) try w.writeByte(' ');
        first = false;
        try w.writeByte(letter);
        for (n[0..c.count]) |v| try w.print(" {d}", .{@as(f32, @floatCast(v))});
    }
}

/// The most bytes `absolutePath` writes for `length` bytes of path
/// data: a number of one byte at most a command letter, a space and
/// a float's longest form.
pub fn absoluteRoom(length: usize) usize {
    return length * 52 + 16;
}

/// Whether two computed `d`s (absolute, `absolutePath`) mix: their
/// commands of one letter each, as Blink's `SVGPathBlender` blends
/// them (1.49).
fn pathDataMixes(x: ?[*:0]const u8, y: ?[*:0]const u8) bool {
    const xt = x orelse return y == null;
    const yt = y orelse return false;
    return pathTextsMix(std.mem.span(xt), std.mem.span(yt));
}

fn pathTextsMix(xt: []const u8, yt: []const u8) bool {
    var a = PathReader{ .text = xt };
    var c = PathReader{ .text = yt };
    var failed = false;
    while (true) {
        const one = a.next(&failed);
        const two = c.next(&failed);
        if (failed) return false;
        if (one == null or two == null) return one == null and two == null;
        if (one.?.letter != two.?.letter) return false;
    }
}

/// Two computed `d`s mixed number by number where they pair up
/// (`pathDataMixes`), an arc's flags flipped half way, as Chrome 159
/// mixes them (1.49; wpt's d-interpolation-single.svg has them set
/// where either is, which Chrome fails); `none` and two that do not
/// pair flip half way.
fn mixPathData(b: *Builder, out: *?[*:0]const u8, x: ?[*:0]const u8, y: ?[*:0]const u8, p: f64) Error!bool {
    if (x == null or y == null or !pathDataMixes(x, y)) {
        out.* = if (p < 0.5) x else y;
        return x == null and y == null;
    }
    out.* = try mixPathText(b, std.mem.span(x.?), std.mem.span(y.?), p);
    return true;
}

/// Two path texts whose commands pair up mixed number by number, kept
/// in the cascade's memory, an arc's flags flipped half way.
fn mixPathText(b: *Builder, xt: []const u8, yt: []const u8, p: f64) Error![*:0]const u8 {
    // A number written takes at most 32 characters.
    const room = b.context.memory.alloc(u8, (xt.len + yt.len) * 34 + 16) orelse return error.OutOfMemory;
    defer b.context.memory.free(u8, room);
    var w: std.Io.Writer = .fixed(room);
    var a = PathReader{ .text = xt };
    var c = PathReader{ .text = yt };
    var failed = false;
    while (a.next(&failed)) |one| {
        const two = c.next(&failed).?;
        w.writeByte(if (one.letter == 'z') 'Z' else one.letter) catch unreachable;
        for (0..one.count) |i| {
            const flag = (one.letter == 'a' or one.letter == 'A') and (i == 3 or i == 4);
            const v: f32 = if (flag) @floatCast(if (p < 0.5) one.numbers[i] else two.numbers[i]) else @floatCast(lerp(one.numbers[i], two.numbers[i], p));
            w.print(" {d}", .{v}) catch unreachable;
        }
        w.writeByte(' ') catch unreachable;
    }
    return computed.keep(b, std.mem.trimEnd(u8, w.buffered(), " "));
}

/// Whether two `path()`s mix (`mixPath`): of one fill rule, their
/// commands of one letter each.
/// Whether two basic shapes of a kind both name, or both leave out,
/// `inset()`'s rounded corners and a circle's or an ellipse's centre.
fn givenAlike(x: *const css.ShapeOutside, y: *const css.ShapeOutside) bool {
    return x.round_given == y.round_given and x.at_given == y.at_given;
}

/// Two basic shapes of a kind made to both name `inset()`'s rounded
/// corners and a circle's or an ellipse's centre where one does: the
/// other's are the defaults - square corners, the centre of the box -,
/// as Blink mixes `inset(0px)` with `inset(20px round 20px)` (since 1.43;
/// before they were flipped half way).
fn makeGivenAlike(x: *css.ShapeOutside, y: *css.ShapeOutside) void {
    if (x.round_given != y.round_given) {
        const bare = if (x.round_given) y else x;
        bare.round = .{ .{}, .{}, .{}, .{} };
        x.round_given = true;
        y.round_given = true;
    }
    if (x.at_given != y.at_given) {
        const bare = if (x.at_given) y else x;
        bare.at = (css.ShapeOutside{}).at;
        x.at_given = true;
        y.at_given = true;
    }
}

/// Two basic shapes of a kind mixed where one names what the other
/// leaves out (`makeGivenAlike`); apart from `mix`, whose frame its two
/// copies would grow past 4 KB.
noinline fn mixGivenAlike(b: *Builder, out: *css.ShapeOutside, x: *const css.ShapeOutside, y: *const css.ShapeOutside, p: f64) Error!bool {
    var xs = x.*;
    var ys = y.*;
    makeGivenAlike(&xs, &ys);
    const mixed = try Ops(css.ShapeOutside).mix(b, out, &xs, &ys, p);
    if (!mixed) out.* = if (p < 0.5) x.* else y.*;
    return mixed;
}

fn pathsMix(x: *const css.ShapeOutside, y: *const css.ShapeOutside) bool {
    if (x.fill_rule != y.fill_rule) return false;
    return pathTextsMix(std.mem.span(x.path orelse return false), std.mem.span(y.path orelse return false));
}

/// Two `path()`s mixed number by number where their commands pair up
/// (`pathsMix`), an arc's flags flipped half way, as Blink's
/// `SVGPathBlender` blends two of one form (css.library 1.43): written
/// again as path data.
fn mixPath(b: *Builder, out: *css.ShapeOutside, x: *const css.ShapeOutside, y: *const css.ShapeOutside, p: f64) Error!bool {
    if (!pathsMix(x, y)) {
        out.* = if (p < 0.5) x.* else y.*;
        return false;
    }
    var result = x.*;
    result.path = try mixPathText(b, std.mem.span(x.path.?), std.mem.span(y.path.?), p);
    out.* = result;
    return true;
}

/// A list's items kept again in the cascade's memory, each with its
/// own lists and names.
fn keepList(comptime Item: type, b: *Builder, n: u32, items: *?[*]const Item) Error!void {
    const list = items.* orelse return;
    if (n == 0) return;
    // As many on the stack as 2 KB holds (the caller's is 32 KB), a
    // longer list in the cascade's memory while it is copied.
    var room: [@max(1, @min(most_items, 2048 / @max(1, @sizeOf(Item))))]Item = undefined;
    const buffer = if (n <= room.len) room[0..n] else b.context.memory.alloc(Item, n) orelse return error.OutOfMemory;
    defer if (n > room.len) b.context.memory.free(Item, buffer);
    @memcpy(buffer, list[0..n]);
    for (buffer) |*item| try Ops(Item).keepDeep(b, item);
    items.* = try computed.keepSlice(b, Item, buffer);
}

fn copyString(k: *Keeper, text: []const u8) Error![*:0]const u8 {
    const copied = try k.alloc(u8, text.len + 1);
    @memcpy(copied[0..text.len], text);
    copied[text.len] = 0;
    return @ptrCast(copied.ptr);
}

fn mixColour(out: *css.Colour, x: *const css.Colour, y: *const css.Colour, at: f64) bool {
    // An easing's overshoot does not take a colour past its ends.
    const p = std.math.clamp(at, 0, 1);
    const a = computed.toColour(x.*);
    const c = computed.toColour(y.*);
    const method = colour.Method{ .space = if (x.legacy and y.legacy) .srgb else .oklab };
    const shares = [2]?f64{ (1 - p) * 100, p * 100 };
    var mixed = colour.mix(&.{ a, c }, &shares, method);
    // Two legacy colours mixed in sRGB are one too: Chrome 159 writes
    // a transition's or an animation's colour back as `rgb()` (1.43).
    if (method.space == .srgb) mixed.legacy = true;
    out.* = computed.fromColour(mixed);
    return true;
}

fn mixLength(out: *css.LengthPercentage, x: *const css.LengthPercentage, y: *const css.LengthPercentage, p: f64) bool {
    if (x.kind == .expression or y.kind == .expression) {
        out.* = if (p < 0.5) x.* else y.*;
        return false;
    }
    out.* = .{
        .px = @floatCast(lerp(x.px, y.px, p)),
        .percent = @floatCast(lerp(x.percent, y.percent, p)),
        .kind = if (x.kind == y.kind) x.kind else .both,
    };
    // A sum whose length came to nothing a percentage alone, as Chrome
    // 159 gives it - `0px` to `100%` half way `50%`, `calc(0% + 5px)`
    // kept (since 1.43).
    if (out.kind == .both and out.px == 0) out.* = .{ .percent = out.percent, .kind = .percentage };
    return true;
}

/// A list's items in pairs; the shorter one padded where its items
/// have a neutral one.
fn mixList(comptime P: type, b: *Builder, out_count: *u32, out_items: *?P, xn: u32, xs: ?P, yn: u32, ys: ?P, p: f64) Error!bool {
    const Item = @typeInfo(P).pointer.child;
    const n = @max(xn, yn);
    const discrete = struct {
        fn take(oc: *u32, oi: *?P, an: u32, as: ?P, bn: u32, bs: ?P, q: f64) bool {
            oc.* = if (q < 0.5) an else bn;
            oi.* = if (q < 0.5) as else bs;
            return false;
        }
    };
    if (xn == yn and xs == ys) {
        out_count.* = xn;
        out_items.* = xs;
        return true;
    }
    if (comptime Item == css.Transform) {
        if (deep(xn, xs) or deep(yn, ys)) {
            var mixed: [most_items]css.Transform = undefined;
            const count = mixDeep(itemsOf(xn, xs), itemsOf(yn, ys), p, &mixed) orelse return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
            out_count.* = @intCast(count);
            out_items.* = if (count == 0) null else try computed.keepSlice(b, css.Transform, mixed[0..count]);
            return true;
        }
    }
    const pads = Item == css.Shadow or Item == css.Transform or Item == css.Filter;
    if ((xn != yn and !pads) or n > most_items or (xn == 0 and xs == null and yn != 0 and !pads) or (yn == 0 and ys == null and xn != 0 and !pads))
        return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
    // Lists of as many items, none padded: item by item as they are,
    // with no copies of them on the stack (1.42).
    if (comptime !pads) {
        var mixed: [most_items]Item = undefined;
        for (0..n) |i| {
            if (!try Ops(Item).mix(b, &mixed[i], &xs.?[i], &ys.?[i], p)) return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
        }
        out_count.* = @intCast(n);
        out_items.* = if (n == 0) null else try computed.keepSlice(b, Item, mixed[0..n]);
        return true;
    }
    var xi: [most_items]Item = undefined;
    var yi: [most_items]Item = undefined;
    for (0..n) |i| {
        if (i < xn) xi[i] = xs.?[i];
        if (i < yn) yi[i] = ys.?[i];
    }
    for (0..n) |i| {
        if (i >= xn) xi[i] = neutral(Item, yi[i]) orelse return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
        if (i >= yn) yi[i] = neutral(Item, xi[i]) orelse return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
    }
    var mixed: [most_items]Item = undefined;
    for (0..n) |i| {
        if (!try Ops(Item).mix(b, &mixed[i], &xi[i], &yi[i], p)) return discrete.take(out_count, out_items, xn, xs, yn, ys, p);
    }
    out_count.* = @intCast(n);
    out_items.* = if (n == 0) null else try computed.keepSlice(b, Item, mixed[0..n]);
    return true;
}

/// The item that does nothing beside `other`: a transparent shadow, an
/// identity transform - a turn of nothing about `other`'s axis,
/// `perspective(none)` -, a filter that changes nothing.
fn neutral(comptime Item: type, other: Item) ?Item {
    if (Item == css.Shadow) return .{ .colour = .{ .argb = 0, .alpha = 0 }, .inset = other.inset };
    if (Item == css.Transform) {
        var t = css.Transform{ .kind = other.kind };
        switch (other.kind) {
            .matrix => {
                t.values[0] = 1;
                t.values[3] = 1;
            },
            .scale => {
                t.values[0] = 1;
                t.values[1] = 1;
            },
            .matrix3d => for ([_]usize{ 0, 5, 10, 15 }) |i| {
                t.values[i] = 1;
            },
            .scale3d => t.values[0..3].* = .{ 1, 1, 1 },
            .rotate3d => t.values[0..3].* = other.values[0..3].*,
            .perspective => t.values[0] = std.math.inf(f32),
            else => {},
        }
        return t;
    }
    if (Item == css.Filter) {
        var f = css.Filter{ .kind = other.kind };
        switch (other.kind) {
            .url => return null,
            .brightness, .contrast, .opacity, .saturate => f.amount = 1,
            .drop_shadow => f.colour = .{ .argb = 0, .alpha = 0 },
            else => {},
        }
        return f;
    }
    return null;
}

// --- a property --------------------------------------------------------------------

/// A property's value as two builders or copies hold it: for each of its
/// slot's groups, the whole group (only the slot's fields are read).
pub const Value = struct {
    main: *const anyopaque,
    also: ?*const anyopaque = null,
};

/// The property's value in a builder.
pub fn valueOf(b: *const Builder, property: properties.Id) ?Value {
    const slot = computed.slotOf(property) orelse return null;
    return .{ .main = groupOf(b, slot.group), .also = if (slot.also) |a| groupOf(b, a.group) else null };
}

/// The property's value in a style.
pub fn styleValueOf(style: *const css.Style, property: properties.Id) ?Value {
    const slot = computed.slotOf(property) orelse return null;
    return .{ .main = styleGroupOf(style, slot.group), .also = if (slot.also) |a| styleGroupOf(style, a.group) else null };
}

fn styleGroupOf(style: *const css.Style, group: Group) *const anyopaque {
    return switch (group) {
        inline else => |g| @ptrCast(@field(style, @tagName(g))),
    };
}

/// Whether a longhand is animated (CSS Animations 1 §3): not the
/// animations' and transitions' own, nor what the writing mode is made
/// of (CSS Writing Modes 4 §2), nor one without a value of its own.
pub fn animatable(property: properties.Id) bool {
    const slot = computed.slotOf(property) orelse return false;
    if (slot.group == .animations) return false;
    return switch (property) {
        properties.id("direction"), properties.id("unicode-bidi"), properties.id("writing-mode"), properties.id("text-orientation") => false,
        // Not animatable, as their specifications say (CSS Contain 2's
        // §3 and §6, CSS Will Change 1, Scroll-driven Animations 1, CSS
        // View Transitions 1).
        properties.id("contain"), properties.id("container-type"), properties.id("container-name"), properties.id("will-change") => false,
        properties.id("scroll-timeline-name"), properties.id("scroll-timeline-axis"), properties.id("view-timeline-name"), properties.id("view-timeline-axis"), properties.id("view-timeline-inset"), properties.id("timeline-scope") => false,
        else => true,
    };
}

/// Whether a longhand is transitioned: one that animates, but for the
/// legacy flex box's (1.28), which Chrome 158 never transitions - not
/// by `all`, not by name, not with `allow-discrete`.
pub fn transitioned(property: properties.Id) bool {
    return animatable(property) and !legacyBox(property);
}

/// The legacy flex box's properties (1.28): `-webkit-box-orient`,
/// `-direction`, `-pack`, `-align`, `-flex` and `-ordinal-group`, which
/// Blink animates flipped half way between any two keyframes - the
/// number and the integer too -, never puts over the value beneath,
/// and never transitions.
fn legacyBox(property: properties.Id) bool {
    return switch (property) {
        properties.id("-webkit-box-orient"), properties.id("-webkit-box-direction"), properties.id("-webkit-box-pack"), properties.id("-webkit-box-align"), properties.id("-webkit-box-flex"), properties.id("-webkit-box-ordinal-group") => true,
        else => false,
    };
}

/// The property's value in `from` put into `to`, the rest left. A
/// border's colour an animation or a transition shows is a colour of its
/// own, `currentcolor` the colour `from` shows (1.29): Chrome 158 paints
/// it so in `inset`, `outset`, `groove` and `ridge` too, not as #EEEEEE
/// - even between two keyframes of `currentcolor`. A `color` shown so
/// is what the colours made from `currentcolor` are made of then.
pub fn copySlot(to: *Builder, from: *Builder, property: properties.Id) void {
    const slot = computed.slotOf(property) orelse return;
    @memcpy(to.bytes(slot.group)[slot.offset..][0..slot.size], from.bytes(slot.group)[slot.offset..][0..slot.size]);
    if (slot.also) |a| @memcpy(to.bytes(a.group)[a.offset..][0..a.size], from.bytes(a.group)[a.offset..][0..a.size]);
    if (property == color_id) to.recoloured = true;
    for (border_colours, 0..) |id, side| if (property == id) {
        const c = &to.edges.border_color[side];
        computed.resolveCurrent(c, from.text.color);
        c.current = false;
        c.via_current = false;
        c.made = 0;
    };
}

const color_id = properties.id("color");

const border_colours = [4]properties.Id{
    properties.id("border-top-color"),    properties.id("border-right-color"),
    properties.id("border-bottom-color"), properties.id("border-left-color"),
};

fn groupOf(b: *const Builder, group: Group) *const anyopaque {
    return switch (group) {
        inline else => |g| @ptrCast(&@field(b, @tagName(g))),
    };
}

/// `math-depth` (1.26), which Blink mixes as an integer only between two
/// keyframes that each give one (`mixByType`): between computed values -
/// a transition's ends, the value beneath a keyframe - it flips half
/// way, and it is not put over the value beneath (`compose`).
const math_depth = properties.id("math-depth");

/// The property's value `x` to `y` at `p` into the builder; false where
/// it was not interpolated but flipped (or the property has no value).
/// `foreign`: the values are copies a transition keeps, whose lists and
/// names what is mixed is to have in the cascade's memory.
pub fn mix(b: *Builder, property: properties.Id, x: Value, y: Value, p: f64, foreign: bool) Error!bool {
    if (property == math_depth) {
        _ = try mixByType(b, property, x, y, if (p < 0.5) 0 else 1, foreign);
        return false;
    }
    return mixByType(b, property, x, y, p, foreign);
}

/// `mix`, each field mixed by its type even where `mix` flips the
/// property: what two keyframes that give `math-depth` an integer each
/// are mixed by (1.26).
pub fn mixByType(b: *Builder, property: properties.Id, x: Value, y: Value, p_given: f64, foreign: bool) Error!bool {
    const slot = computed.slotOf(property) orelse return false;
    // The legacy flex box's flipped, whatever their type (1.28).
    const flips = legacyBox(property);
    const p: f64 = if (!flips) p_given else if (p_given < 0.5) 0 else 1;
    var smooth_all = try mixRange(slot.group, b, x.main, y.main, slot.offset, slot.size, p, foreign);
    if (slot.also) |a| smooth_all = try mixRange(a.group, b, x.also.?, y.also.?, a.offset, a.size, p, foreign) and smooth_all;
    return smooth_all and !flips;
}

/// Whether the two values are the same.
pub fn same(property: properties.Id, x: Value, y: Value) bool {
    if (x.main == y.main and x.also == y.also) return true;
    const slot = computed.slotOf(property) orelse return true;
    if (!sameRange(slot.group, x.main, y.main, slot.offset, slot.size)) return false;
    if (slot.also) |a| if (!sameRange(a.group, x.also.?, y.also.?, a.offset, a.size)) return false;
    return true;
}

/// Whether the two values are interpolated, not flipped: what a
/// transition of `transition-behavior: normal` needs (CSS Transitions 2
/// §3.1).
pub fn smooth(property: properties.Id, x: Value, y: Value) bool {
    if (property == math_depth or legacyBox(property)) return false;
    const slot = computed.slotOf(property) orelse return false;
    if (!smoothRange(slot.group, x.main, y.main, slot.offset, slot.size)) return false;
    if (slot.also) |a| if (!smoothRange(a.group, x.also.?, y.also.?, a.offset, a.size)) return false;
    return true;
}

fn smoothRange(group: Group, x: *const anyopaque, y: *const anyopaque, offset: usize, size: usize) bool {
    switch (group) {
        inline else => |g| {
            return smoothIn(@FieldType(Builder, @tagName(g)), @ptrCast(@alignCast(x)), @ptrCast(@alignCast(y)), offset, size);
        },
    }
}

fn smoothIn(comptime G: type, xg: *const G, yg: *const G, offset: usize, size: usize) bool {
    @setEvalBranchQuota(100_000);
    inline for (comptime planOf(G)) |e| {
        const at = @offsetOf(G, e.name);
        // An array the slot holds one item of (`margin-left` of four), item by item.
        const F = @FieldType(G, e.name);
        if (comptime nested(F)) {
            // A struct of the group's the slot is in (an axis's rules
            // in the gaps group, 1.42): its fields, as the slot's.
            if (offset < at + @sizeOf(F) and offset + size > at) {
                if (!smoothIn(F, &@field(xg.*, e.name), &@field(yg.*, e.name), offset -| at, size)) return false;
            }
        } else if (comptime e.list == null and @typeInfo(F) == .array) {
            const C = @typeInfo(F).array.child;
            for (0..@typeInfo(F).array.len) |i| {
                const item_at = at + i * @sizeOf(C);
                if (item_at >= offset and item_at < offset + size) {
                    if (!Ops(C).mixes(&@field(xg.*, e.name)[i], &@field(yg.*, e.name)[i])) return false;
                }
            }
        } else if (at >= offset and at < offset + size) {
            if (e.list) |l| {
                if (!smoothList(@typeInfo(@FieldType(G, l)).optional.child, @field(xg.*, e.name), @field(xg.*, l), @field(yg.*, e.name), @field(yg.*, l))) return false;
            } else {
                // `visibility` goes over as shown (CSS Display 4 §5);
                // `display` and `content-visibility` flip.
                if (F == css.Visibility) {
                    // Mixed.
                } else if (comptime G == css.Shape and std.mem.eql(u8, e.name, "d")) {
                    if (!pathDataMixes(xg.d, yg.d)) return false;
                } else if (F == css.ContentVisibility or F == css.Display) {
                    if (!Ops(F).equal(&@field(xg.*, e.name), &@field(yg.*, e.name))) return false;
                } else if (!Ops(F).mixes(&@field(xg.*, e.name), &@field(yg.*, e.name))) return false;
            }
        }
    }
    return true;
}

/// Whether two lists are mixed item by item.
fn smoothList(comptime P: type, xn: u32, xs: ?P, yn: u32, ys: ?P) bool {
    const Item = @typeInfo(P).pointer.child;
    if (xn == yn and xs == ys) return true;
    if (comptime Item == css.Transform) {
        if (deep(xn, xs) or deep(yn, ys)) {
            var mixed: [most_items]css.Transform = undefined;
            return mixDeep(itemsOf(xn, xs), itemsOf(yn, ys), 0.5, &mixed) != null;
        }
    }
    const pads = Item == css.Shadow or Item == css.Transform or Item == css.Filter;
    const n = @max(xn, yn);
    if ((xn != yn and !pads) or n > most_items) return false;
    if ((xs == null and xn != 0) or (ys == null and yn != 0)) return false;
    for (0..n) |i| {
        if (i >= xn) {
            const padded = neutral(Item, ys.?[i]) orelse return false;
            if (!Ops(Item).mixes(&padded, &ys.?[i])) return false;
        } else if (i >= yn) {
            const padded = neutral(Item, xs.?[i]) orelse return false;
            if (!Ops(Item).mixes(&xs.?[i], &padded)) return false;
        } else if (!Ops(Item).mixes(&xs.?[i], &ys.?[i])) return false;
    }
    return true;
}

/// The property's value in `b` copied into `out` (as large as its group,
/// and its `also` group), the copy's lists and names the keeper's;
/// false where it cannot be copied.
pub fn copy(k: *Keeper, property: properties.Id, from: Value, main: []align(8) u8, also: ?[]align(8) u8) Error!bool {
    const slot = computed.slotOf(property) orelse return false;
    if (!try copyRange(slot.group, k, from.main, main, slot.offset, slot.size)) return false;
    if (slot.also) |a| if (!try copyRange(a.group, k, from.also.?, also.?, a.offset, a.size)) return false;
    return true;
}

/// The size of the groups a property's copy takes.
pub fn sizesOf(property: properties.Id) [2]usize {
    const slot = computed.slotOf(property) orelse return .{ 0, 0 };
    return .{ groupSize(slot.group), if (slot.also) |a| groupSize(a.group) else 0 };
}

fn groupSize(group: Group) usize {
    return switch (group) {
        inline else => |g| @sizeOf(@FieldType(Builder, @tagName(g))),
    };
}

/// Whether a field of a group is a struct of fields that properties of
/// their own are slots in, each mixed, compared and copied as its own
/// (an axis's rules in the gaps group, 1.42), not as one value.
fn nested(comptime F: type) bool {
    return F == css.GapRules;
}

/// The fields of a group at `offset`, `size` bytes of them, mixed.
fn mixRange(group: Group, b: *Builder, x: *const anyopaque, y: *const anyopaque, offset: usize, size: usize, p: f64, foreign: bool) Error!bool {
    switch (group) {
        inline else => |g| {
            // Each group's in a frame of its own, not all in one (1.42's
            // review).
            return @call(.never_inline, mixIn, .{ @FieldType(Builder, @tagName(g)), b, &@field(b, @tagName(g)), @as(*const @FieldType(Builder, @tagName(g)), @ptrCast(@alignCast(x))), @as(*const @FieldType(Builder, @tagName(g)), @ptrCast(@alignCast(y))), offset, size, p, foreign });
        },
    }
}

fn mixIn(comptime G: type, b: *Builder, out: *G, xg: *const G, yg: *const G, offset: usize, size: usize, p: f64, foreign: bool) Error!bool {
    var smooth_all = true;
    @setEvalBranchQuota(100_000);
    inline for (comptime planOf(G)) |e| {
        const at = @offsetOf(G, e.name);
        // An array the slot holds one item of (`margin-left` of four), item by item.
        const F = @FieldType(G, e.name);
        if (comptime nested(F)) {
            // A struct of the group's the slot is in (an axis's rules
            // in the gaps group, 1.42): its fields, as the slot's.
            if (offset < at + @sizeOf(F) and offset + size > at) {
                smooth_all = try mixIn(F, b, &@field(out.*, e.name), &@field(xg.*, e.name), &@field(yg.*, e.name), offset -| at, size, p, foreign) and smooth_all;
            }
        } else if (comptime e.list == null and @typeInfo(F) == .array) {
            const C = @typeInfo(F).array.child;
            for (0..@typeInfo(F).array.len) |i| {
                const item_at = at + i * @sizeOf(C);
                if (item_at >= offset and item_at < offset + size) {
                    smooth_all = try mixField(C, b, &@field(out.*, e.name)[i], &@field(xg.*, e.name)[i], &@field(yg.*, e.name)[i], p) and smooth_all;
                    if (comptime snapsWidth(G, e.name)) snapWidth(b, &@field(out.*, e.name)[i]);
                    if (foreign) try Ops(C).keepDeep(b, &@field(out.*, e.name)[i]);
                }
            }
        } else if (at >= offset and at < offset + size) {
            if (e.list) |l| {
                smooth_all = try mixList(@typeInfo(@FieldType(G, l)).optional.child, b, &@field(out.*, e.name), &@field(out.*, l), @field(xg.*, e.name), @field(xg.*, l), @field(yg.*, e.name), @field(yg.*, l), p) and smooth_all;
                if (foreign) try keepList(@typeInfo(@typeInfo(@FieldType(G, l)).optional.child).pointer.child, b, @field(out.*, e.name), &@field(out.*, l));
            } else {
                // `d` command by command (1.49).
                if (comptime G == css.Shape and std.mem.eql(u8, e.name, "d")) {
                    smooth_all = try mixPathData(b, &out.d, xg.d, yg.d, p) and smooth_all;
                } else if (comptime G == css.Shape and (std.mem.eql(u8, e.name, "rx") or std.mem.eql(u8, e.name, "ry"))) {
                    // `auto` and a length flipped half way, as Chrome 159
                    // mixes them (1.49).
                    const auto_name = e.name ++ "_auto";
                    if (@field(xg.*, auto_name) != @field(yg.*, auto_name)) {
                        const from = if (p < 0.5) xg else yg;
                        @field(out.*, e.name) = @field(from.*, e.name);
                        @field(out.*, auto_name) = @field(from.*, auto_name);
                        smooth_all = false;
                    } else smooth_all = try mixField(F, b, &@field(out.*, e.name), &@field(xg.*, e.name), &@field(yg.*, e.name), p) and smooth_all;
                } else smooth_all = try mixField(F, b, &@field(out.*, e.name), &@field(xg.*, e.name), &@field(yg.*, e.name), p) and smooth_all;
                if (comptime snapsWidth(G, e.name)) snapWidth(b, &@field(out.*, e.name));
                if (foreign) try Ops(F).keepDeep(b, &@field(out.*, e.name));
            }
        }
    }
    return smooth_all;
}

/// Whether a group's field is the width of a border, an outline or a
/// rule: a whole number of pixels mixed too.
fn snapsWidth(comptime G: type, comptime name: []const u8) bool {
    return (G == css.Edges and std.mem.eql(u8, name, "border_width")) or
        (G == css.Effects and std.mem.eql(u8, name, "outline_width")) or
        (G == css.Columns and std.mem.eql(u8, name, "rule_width"));
}

/// A width mixed of two, down to a whole number of pixels as it is
/// drawn, zoomed: Chrome 159's 2px half way from 1px to 4px, and 0px
/// from 0px to 1px (1.42's review).
fn snapWidth(b: *const Builder, v: *f32) void {
    const z: f64 = if (b.zoom > 0) b.zoom else 1;
    v.* = @floatCast(@max(0, @floor(@as(f64, v.*) * z + 1e-6)) / z);
}

fn isGapList(comptime T: type) bool {
    return @hasField(T, "count") and @hasField(T, "items") and @hasField(T, "auto_at") and @hasField(T, "auto_count") and @typeInfo(T).@"struct".fields.len == 4;
}

/// Two lists of a gap rule's values (`css.GapList`) mixed as Chrome 159
/// mixes them: lists of no `repeat(auto, ...)` each repeated to as many
/// items as the least both counts divide, item by item; lists that both
/// have one, as many values before it and after it, those pairwise and
/// the two repeats' so repeated; any other two, or a value of two that
/// are not mixed (a style), flipped half way. Widths are whole pixels.
/// How two gap lists are mixed (`mixGapList`): the counts of the mixed
/// list's values before its repeat, in it and after it; null where they
/// flip.
const GapShape = struct {
    lead: usize,
    repeat: usize,
    trail: usize,

    fn of(comptime T: type, x: *const T, y: *const T) ?GapShape {
        if (x.items == null or y.items == null or x.count == 0 or y.count == 0) return null;
        if ((x.auto_count == 0) != (y.auto_count == 0)) return null;
        var shape: GapShape = undefined;
        if (x.auto_count == 0) {
            shape = .{ .lead = std.math.lcm(@as(usize, x.count), @as(usize, y.count)), .repeat = 0, .trail = 0 };
        } else {
            const x_trail = x.count -| x.auto_at -| x.auto_count;
            if (x.auto_at != y.auto_at or x_trail != y.count -| y.auto_at -| y.auto_count) return null;
            shape = .{ .lead = x.auto_at, .repeat = std.math.lcm(@as(usize, x.auto_count), @as(usize, y.auto_count)), .trail = x_trail };
        }
        if (shape.lead + shape.repeat + shape.trail > most_items) return null;
        return shape;
    }

    /// The item of `list` the `i`th mixed value is of.
    fn at(shape: GapShape, comptime T: type, list: *const T, i: usize) usize {
        if (i < shape.lead) return if (list.auto_count == 0) i % list.count else i;
        if (i < shape.lead + shape.repeat) return list.auto_at + (i - shape.lead) % list.auto_count;
        return list.auto_at + list.auto_count + (i - shape.lead - shape.repeat);
    }
};

fn gapListMixes(comptime T: type, x: *const T, y: *const T) bool {
    const Item = @typeInfo(@typeInfo(@FieldType(T, "items")).optional.child).pointer.child;
    const shape = GapShape.of(T, x, y) orelse return false;
    for (0..shape.lead + shape.repeat + shape.trail) |i| {
        if (!Ops(Item).mixes(&x.items.?[shape.at(T, x, i)], &y.items.?[shape.at(T, y, i)])) return false;
    }
    return true;
}

fn mixGapList(comptime T: type, b: *Builder, out: *T, x: *const T, y: *const T, p: f64) Error!bool {
    const Item = @typeInfo(@typeInfo(@FieldType(T, "items")).optional.child).pointer.child;
    flip: {
        const shape = GapShape.of(T, x, y) orelse break :flip;
        const n = shape.lead + shape.repeat + shape.trail;
        var mixed: [most_items]Item = undefined;
        for (0..n) |i| {
            if (!try Ops(Item).mix(b, &mixed[i], &x.items.?[shape.at(T, x, i)], &y.items.?[shape.at(T, y, i)], p)) break :flip;
            if (Item == f32) snapWidth(b, &mixed[i]);
        }
        out.* = .{
            .count = @intCast(n),
            .items = try computed.keepSlice(b, Item, mixed[0..n]),
            .auto_at = if (shape.repeat > 0) @intCast(shape.lead) else 0,
            .auto_count = @intCast(shape.repeat),
        };
        return true;
    }
    out.* = if (p < 0.5) x.* else y.*;
    return false;
}

/// A field, the ones shown between two that are not shown mixed as CSS
/// Display 4 says.
fn mixField(comptime F: type, b: *Builder, out: *F, x: *const F, y: *const F, p: f64) Error!bool {
    if (F == css.Visibility) {
        out.* = if (p <= 0) x.* else if (p >= 1) y.* else if (x.* == .visible or y.* == .visible) .visible else if (p < 0.5) x.* else y.*;
        return x.* == y.*;
    }
    if (F == css.ContentVisibility) {
        out.* = if (p <= 0) x.* else if (p >= 1) y.* else if (x.* == .hidden) y.* else if (y.* == .hidden) x.* else if (p < 0.5) x.* else y.*;
        return x.* == y.*;
    }
    if (F == css.Display) {
        out.* = if (p <= 0) x.* else if (p >= 1) y.* else if (x.box == .none) y.* else if (y.box == .none) x.* else if (p < 0.5) x.* else y.*;
        return Ops(F).equal(x, y);
    }
    return Ops(F).mix(b, out, x, y, p);
}

fn sameRange(group: Group, x: *const anyopaque, y: *const anyopaque, offset: usize, size: usize) bool {
    switch (group) {
        inline else => |g| {
            return sameIn(@FieldType(Builder, @tagName(g)), @ptrCast(@alignCast(x)), @ptrCast(@alignCast(y)), offset, size);
        },
    }
}

fn sameIn(comptime G: type, xg: *const G, yg: *const G, offset: usize, size: usize) bool {
    @setEvalBranchQuota(100_000);
    inline for (comptime planOf(G)) |e| {
        const at = @offsetOf(G, e.name);
        // An array the slot holds one item of (`margin-left` of four), item by item.
        const F = @FieldType(G, e.name);
        if (comptime nested(F)) {
            // A struct of the group's the slot is in (an axis's rules
            // in the gaps group, 1.42): its fields, as the slot's.
            if (offset < at + @sizeOf(F) and offset + size > at) {
                if (!sameIn(F, &@field(xg.*, e.name), &@field(yg.*, e.name), offset -| at, size)) return false;
            }
        } else if (comptime e.list == null and @typeInfo(F) == .array) {
            const C = @typeInfo(F).array.child;
            for (0..@typeInfo(F).array.len) |i| {
                const item_at = at + i * @sizeOf(C);
                if (item_at >= offset and item_at < offset + size) {
                    if (!Ops(C).equal(&@field(xg.*, e.name)[i], &@field(yg.*, e.name)[i])) return false;
                }
            }
        } else if (at >= offset and at < offset + size) {
            if (e.list) |l| {
                const n = @field(xg.*, e.name);
                if (n != @field(yg.*, e.name)) return false;
                const xs = @field(xg.*, l);
                const ys = @field(yg.*, l);
                if (xs != ys) {
                    if (xs == null or ys == null) return false;
                    const Item = @typeInfo(@typeInfo(@FieldType(G, l)).optional.child).pointer.child;
                    for (xs.?[0..n], ys.?[0..n]) |*xi, *yi| if (!Ops(Item).equal(xi, yi)) return false;
                }
            } else if (!Ops(@FieldType(G, e.name)).equal(&@field(xg.*, e.name), &@field(yg.*, e.name))) return false;
        }
    }
    return true;
}

fn copyRange(group: Group, k: *Keeper, from: *const anyopaque, out: []align(8) u8, offset: usize, size: usize) Error!bool {
    switch (group) {
        inline else => |g| {
            const G = @FieldType(Builder, @tagName(g));
            const src: *const G = @ptrCast(@alignCast(from));
            const dst: *G = @ptrCast(@alignCast(out.ptr));
            dst.* = src.*;
            return copyIn(G, k, dst, offset, size);
        },
    }
}

fn copyIn(comptime G: type, k: *Keeper, dst: *G, offset: usize, size: usize) Error!bool {
    @setEvalBranchQuota(100_000);
    inline for (comptime planOf(G)) |e| {
        const at = @offsetOf(G, e.name);
        // An array the slot holds one item of (`margin-left` of four), item by item.
        const F = @FieldType(G, e.name);
        if (comptime nested(F)) {
            // A struct of the group's the slot is in (an axis's rules
            // in the gaps group, 1.42): its fields, as the slot's.
            if (offset < at + @sizeOf(F) and offset + size > at) {
                if (!try copyIn(F, k, &@field(dst.*, e.name), offset -| at, size)) return false;
            }
        } else if (comptime e.list == null and @typeInfo(F) == .array) {
            const C = @typeInfo(F).array.child;
            for (0..@typeInfo(F).array.len) |i| {
                const item_at = at + i * @sizeOf(C);
                if (item_at >= offset and item_at < offset + size) {
                    if (!try Ops(C).copy(k, &@field(dst.*, e.name)[i])) return false;
                }
            }
        } else if (at >= offset and at < offset + size) {
            if (e.list) |l| {
                const Item = @typeInfo(@typeInfo(@FieldType(G, l)).optional.child).pointer.child;
                if (@field(dst.*, l)) |items| {
                    const n = @field(dst.*, e.name);
                    const copied = try k.alloc(Item, @max(n, 1));
                    @memcpy(copied[0..n], items[0..n]);
                    for (copied[0..n]) |*item| if (!try Ops(Item).copy(k, item)) return false;
                    @field(dst.*, l) = copied.ptr;
                }
            } else if (!try Ops(@FieldType(G, e.name)).copy(k, &@field(dst.*, e.name))) return false;
        }
    }
    return true;
}

// --- composed (animation-composition) --------------------------------------------------

/// The property's value in `b` put over `under`, the value beneath it
/// (Web Animations 1 §5.4.4, CSS Values 4 §3.2): `add` - numbers and
/// lengths summed, lists of transforms, shadows and filters one after
/// the other -, or `accumulate` - transforms of the same functions
/// summed function by function, a scale's factors as 1 more than their
/// sum's excess. A value that cannot be put over its underlying value is
/// left as it is, replacing it; so is `math-depth` (1.26), and so are
/// the legacy flex box's properties (1.28).
pub fn compose(b: *Builder, property: properties.Id, under: Value, accumulate: bool) Error!void {
    if (property == math_depth or legacyBox(property)) return;
    const slot = computed.slotOf(property) orelse return;
    try composeRange(slot.group, b, under.main, slot.offset, slot.size, accumulate);
    if (slot.also) |a| try composeRange(a.group, b, under.also.?, a.offset, a.size, accumulate);
}

fn composeRange(group: Group, b: *Builder, under: *const anyopaque, offset: usize, size: usize, accumulate: bool) Error!void {
    switch (group) {
        inline else => |g| {
            return @call(.never_inline, composeIn, .{ @FieldType(Builder, @tagName(g)), b, &@field(b, @tagName(g)), @as(*const @FieldType(Builder, @tagName(g)), @ptrCast(@alignCast(under))), offset, size, accumulate });
        },
    }
}

fn composeIn(comptime G: type, b: *Builder, out: *G, ug: *const G, offset: usize, size: usize, accumulate: bool) Error!void {
    @setEvalBranchQuota(100_000);
    // Each field's adding in a frame of its own, not all of the group's
    // in this one: their copies of the values - two shapes of a box's
    // `border-shape`, lists of 64 items - would make it many kilobytes
    // (programs run on 32 KB stacks).
    inline for (comptime planOf(G)) |e| {
        const at = @offsetOf(G, e.name);
        const F = @FieldType(G, e.name);
        if (comptime nested(F)) {
            // A struct of the group's the slot is in (an axis's rules
            // in the gaps group, 1.42): its fields, as the slot's.
            if (offset < at + @sizeOf(F) and offset + size > at) {
                try @call(.never_inline, composeIn, .{ F, b, &@field(out.*, e.name), &@field(ug.*, e.name), offset -| at, size, accumulate });
            }
        } else if (comptime e.list == null and @typeInfo(F) == .array) {
            const C = @typeInfo(F).array.child;
            for (0..@typeInfo(F).array.len) |i| {
                const item_at = at + i * @sizeOf(C);
                if (item_at >= offset and item_at < offset + size) {
                    _ = try @call(.never_inline, Ops(C).add, .{ b, &@field(out.*, e.name)[i], &@field(ug.*, e.name)[i], accumulate });
                }
            }
        } else if (at >= offset and at < offset + size) {
            if (e.list) |l| {
                try @call(.never_inline, composeList, .{ @typeInfo(@FieldType(G, l)).optional.child, b, &@field(out.*, e.name), &@field(out.*, l), @field(ug.*, e.name), @field(ug.*, l), accumulate });
            } else {
                _ = try @call(.never_inline, Ops(F).add, .{ b, &@field(out.*, e.name), &@field(ug.*, e.name), accumulate });
            }
        }
    }
}

/// A list put over the list beneath: the two one after the other for
/// transforms, shadows and filters added; else item by item where both
/// have as many.
fn composeList(comptime P: type, b: *Builder, count: *u32, items: *?P, un: u32, us: ?P, accumulate: bool) Error!void {
    const Item = @typeInfo(P).pointer.child;
    const n = count.*;
    const joined = Item == css.Transform or Item == css.Shadow or Item == css.Filter;
    if (un == 0 or us == null) return;
    if (n == 0 or items.* == null) {
        // Over nothing of its own (`none`): the list beneath.
        if (joined and !accumulate) {
            count.* = un;
            items.* = us;
        }
        return;
    }
    if (n + (if (joined and !accumulate) un else 0) > most_items) return;
    // Room for the list on the stack for small items, else in the
    // cascade's memory, given back once the list is kept (`keepSlice`
    // copies it): 64 transforms would make the frame 7.5 KB (programs
    // run on 32 KB stacks).
    const small = @sizeOf(Item) * most_items <= 2048;
    var stack_room: [if (small) most_items else 0]Item = undefined;
    const room: []Item = if (small) &stack_room else b.context.memory.alloc(Item, most_items) orelse return error.OutOfMemory;
    defer if (!small) b.context.memory.free(Item, room);
    if (joined and !accumulate) {
        @memcpy(room[0..un], us.?[0..un]);
        @memcpy(room[un..][0..n], items.*.?[0..n]);
        count.* = n + un;
        items.* = try computed.keepSlice(b, Item, room[0 .. n + un]);
        return;
    }
    if (n != un or n > most_items) return;
    @memcpy(room[0..n], items.*.?[0..n]);
    for (room[0..n], us.?[0..n]) |*item, *beneath| {
        if (Item == css.Transform) {
            if (!accumulateTransform(item, beneath)) return;
        } else if (!try Ops(Item).add(b, item, beneath, accumulate)) return;
    }
    items.* = try computed.keepSlice(b, Item, room[0..n]);
}

fn sameItems(comptime P: type, n: u32, xs: ?P, ys: ?P) bool {
    if (xs == ys) return true;
    if (xs == null or ys == null) return false;
    const Item = @typeInfo(P).pointer.child;
    for (xs.?[0..n], ys.?[0..n]) |*x, *y| if (!Ops(Item).equal(x, y)) return false;
    return true;
}

/// A transform function summed with the one beneath of its kind: a
/// translation's lengths, a rotation's and a skew's angles, a scale's
/// factors as `a + b - 1`, a turn's about the same axis; a matrix and a
/// perspective not.
fn accumulateTransform(t: *css.Transform, beneath: *const css.Transform) bool {
    if (t.kind != beneath.kind) return false;
    switch (t.kind) {
        .translate, .translate3d => {
            var x = t.x;
            var y = t.y;
            if (!addLength(&x, &beneath.x) or !addLength(&y, &beneath.y)) return false;
            t.x = x;
            t.y = y;
            if (t.kind == .translate3d) t.values[0] += beneath.values[0];
        },
        .scale, .scale3d => for (0..@as(usize, if (t.kind == .scale) 2 else 3)) |i| {
            t.values[i] = t.values[i] + beneath.values[i] - 1;
        },
        .rotate, .skew => for (0..2) |i| {
            t.values[i] += beneath.values[i];
        },
        .rotate3d => {
            if (!sameAxis(t.values[0..3].*, beneath.values[0..3].*)) return false;
            t.values[3] += beneath.values[3];
        },
        else => return false,
    }
    return true;
}

fn addLength(out: *css.LengthPercentage, beneath: *const css.LengthPercentage) bool {
    if (out.kind == .expression or beneath.kind == .expression) return false;
    const kind: css.LengthKind = if (out.kind == beneath.kind) out.kind else .both;
    out.* = .{ .px = out.px + beneath.px, .percent = out.percent + beneath.percent, .kind = kind };
    return true;
}

// --- translate, rotate, scale -------------------------------------------------

/// The individual transform properties (CSS Transforms 2 §5): `none`
/// mixed as the identity - no move, no turn, a factor of 1 -, not
/// flipped.
fn isIndividual(comptime T: type) bool {
    return T == css.Translate or T == css.Rotate or T == css.Scale;
}

/// `v`, or for `none` the identity of its kind; a turn's about `axis`.
fn identityOr(comptime T: type, v: *const T, axis: [3]f32) T {
    if (!v.none) return v.*;
    return switch (T) {
        css.Translate => .{ .none = false },
        css.Rotate => .{ .none = false, .axis = axis, .angle = 0 },
        css.Scale => .{ .none = false, .factors = .{ 1, 1, 1 } },
        else => unreachable,
    };
}

/// Whether two axes of a turn point the same way.
fn sameAxis(a: [3]f32, b: [3]f32) bool {
    const la = @sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    const lb = @sqrt(b[0] * b[0] + b[1] * b[1] + b[2] * b[2]);
    if (la == 0 or lb == 0) return la == lb;
    for (0..3) |i| if (@abs(a[i] / la - b[i] / lb) > 1e-5) return false;
    return true;
}

/// Two of them mixed at `p`: each `none` the identity; turns about
/// different axes along the arc between them as quaternions (CSS
/// Transforms 2, as Blink turns them), one about no axis flipped half
/// way.
fn mixIndividual(comptime T: type, out: *T, x: *const T, y: *const T, p: f64) bool {
    if (x.none and y.none) {
        out.* = x.*;
        return true;
    }
    const axis_x: [3]f32 = if (T == css.Rotate) (if (x.none) y.axis else x.axis) else .{ 0, 0, 1 };
    const axis_y: [3]f32 = if (T == css.Rotate) (if (y.none) x.axis else y.axis) else .{ 0, 0, 1 };
    const a = identityOr(T, x, axis_x);
    const c = identityOr(T, y, axis_y);
    switch (T) {
        css.Translate => {
            var r = css.Translate{ .none = false };
            _ = mixLength(&r.x, &a.x, &c.x, p);
            _ = mixLength(&r.y, &a.y, &c.y, p);
            r.z = @floatCast(lerp(a.z, c.z, p));
            out.* = r;
        },
        css.Rotate => {
            if (!sameAxis(a.axis, c.axis) and a.angle != 0 and c.angle != 0) {
                const turned = slerpTurn(a.axis, a.angle, c.axis, c.angle, p) orelse {
                    out.* = if (p < 0.5) x.* else y.*;
                    return false;
                };
                out.* = .{ .none = false, .axis = turned.axis, .angle = turned.angle };
                return true;
            }
            out.* = .{ .none = false, .axis = if (a.angle != 0) a.axis else c.axis, .angle = @floatCast(lerp(a.angle, c.angle, p)) };
        },
        css.Scale => {
            var r = css.Scale{ .none = false };
            for (0..3) |i| r.factors[i] = @floatCast(lerp(a.factors[i], c.factors[i], p));
            out.* = r;
        },
        else => unreachable,
    }
    return true;
}

/// `beneath` added to `out`: moves summed, turns about the same axis
/// summed, factors multiplied - or for `accumulate` summed as their
/// excess over 1 (Web Animations 1 §5.4.4, CSS Transforms 2 §5).
fn addIndividual(comptime T: type, out: *T, beneath: *const T, accumulate: bool) bool {
    if (beneath.none) return true;
    if (out.none) {
        out.* = beneath.*;
        return true;
    }
    switch (T) {
        css.Translate => {
            var r = out.*;
            if (!addLength(&r.x, &beneath.x) or !addLength(&r.y, &beneath.y)) return false;
            r.z += beneath.z;
            out.* = r;
        },
        css.Rotate => {
            if (!sameAxis(out.axis, beneath.axis)) return false;
            out.angle += beneath.angle;
        },
        css.Scale => for (0..3) |i| {
            out.factors[i] = if (accumulate) out.factors[i] + beneath.factors[i] - 1 else out.factors[i] * beneath.factors[i];
        },
        else => unreachable,
    }
    return true;
}

/// Two turns at `p` along the arc between their quaternions, as an axis
/// of length 1 and an angle; null where either is about no axis.
fn slerpTurn(axis_a: [3]f32, angle_a: f32, axis_b: [3]f32, angle_b: f32, p: f64) ?struct { axis: [3]f32, angle: f32 } {
    const qa = matrix.quaternionOf(.{ axis_a[0], axis_a[1], axis_a[2] }, angle_a) orelse return null;
    const qb = matrix.quaternionOf(.{ axis_b[0], axis_b[1], axis_b[2] }, angle_b) orelse return null;
    const turn = matrix.axisAngleOf(matrix.slerp(qa, qb, p));
    return .{ .axis = .{ @floatCast(turn.axis[0]), @floatCast(turn.axis[1]), @floatCast(turn.axis[2]) }, .angle = @floatCast(turn.angle) };
}

// --- transforms in three dimensions (1.20) ----------------------------------------------

/// Whether a list of transform functions has a three-dimensional one -
/// or one of a kind this revision does not know -, which CSS
/// Transforms 2's rules mix (`mixDeep`). Lists of two-dimensional ones
/// alone are mixed as they always were: item by item where their kinds
/// pair up, else flipped.
fn deep(n: u32, items: ?[*]const css.Transform) bool {
    const list = items orelse return false;
    for (list[0..n]) |t| switch (t.kind) {
        .matrix, .translate, .scale, .rotate, .skew => {},
        else => return true,
    };
    return false;
}

fn itemsOf(n: u32, items: ?[*]const css.Transform) []const css.Transform {
    const list = items orelse return &.{};
    return list[0..n];
}

/// Two lists of transform functions at `p` (CSS Transforms 2's
/// interpolation of transforms), into `out`: the shorter one padded with
/// functions that do nothing, then the two function by function while
/// each pair has a primitive in common, and from the first that has not
/// the rest of each as one matrix, the two matrices mixed. Their length,
/// or null where they are flipped: a translation by a percentage in what
/// is made a matrix, which only the layout could make one, or a matrix
/// that cannot be taken apart.
fn mixDeep(xs: []const css.Transform, ys: []const css.Transform, p: f64, out: *[most_items]css.Transform) ?usize {
    const n = @max(xs.len, ys.len);
    if (n > most_items) return null;
    var a: [most_items]css.Transform = undefined;
    var c: [most_items]css.Transform = undefined;
    for (0..n) |i| {
        a[i] = if (i < xs.len) xs[i] else neutral(css.Transform, ys[i]).?;
        c[i] = if (i < ys.len) ys[i] else neutral(css.Transform, xs[i]).?;
    }
    for (0..n) |i| {
        switch (mixPair(a[i], c[i], p)) {
            .mixed => |t| out[i] = t,
            .flipped => return null,
            .apart => {
                const from = matrix.ofList(a[i..n]) orelse return null;
                const to = matrix.ofList(c[i..n]) orelse return null;
                out[i] = transformOf(matrix.mix(from, to, p) orelse return null);
                return i + 1;
            },
        }
    }
    return n;
}

/// What two functions come to: mixed, flipped, or with no primitive in
/// common (`apart`).
const Pair = union(enum) { mixed: css.Transform, flipped, apart };

/// The primitive a function is a form of (CSS Transforms 2 §"Interpolation
/// of primitives and derived transform functions"): `translate3d`'s,
/// `scale3d`'s, `rotate3d`'s, a matrix's; a skew and a perspective their
/// own.
const Primitive = enum { translate, scale, rotate, skew, matrix, perspective, unknown };

fn primitiveOf(kind: css.TransformKind) Primitive {
    return switch (kind) {
        .translate, .translate3d => .translate,
        .scale, .scale3d => .scale,
        .rotate, .rotate3d => .rotate,
        .skew => .skew,
        .matrix, .matrix3d => .matrix,
        .perspective => .perspective,
        _ => .unknown,
    };
}

/// A turn's axis as written - a two-dimensional one's z's - and its angle.
fn turnOf(t: css.Transform) struct { axis: [3]f32, angle: f32 } {
    if (t.kind == .rotate) return .{ .axis = .{ 0, 0, 1 }, .angle = t.values[0] };
    return .{ .axis = t.values[0..3].*, .angle = t.values[3] };
}

/// How far a perspective's eye is as the matrix has it, `1 / d` of a
/// pixel at least; 0 for `none`.
fn nearness(t: css.Transform) f64 {
    if (!std.math.isFinite(t.values[0])) return 0;
    return 1 / @max(@as(f64, t.values[0]), 1);
}

/// Two functions at `p`, as CSS Transforms 2 mixes a pair: of one kind
/// as that kind, of two forms of one primitive as the primitive - a
/// two-dimensional translation, scale or turn the three-dimensional one
/// with z's 0, 1 or axis -, turns about the same axis by their angles
/// and about two along the arc between them, perspectives by how near
/// their eyes are (the matrices' way), matrices taken apart.
fn mixPair(x: css.Transform, y: css.Transform, p: f64) Pair {
    if (std.meta.eql(x, y)) return .{ .mixed = x };
    const primitive = primitiveOf(x.kind);
    if (primitive != primitiveOf(y.kind) or primitive == .unknown) return .apart;
    const one_kind = x.kind == y.kind;
    var t = css.Transform{ .kind = x.kind };
    switch (primitive) {
        .translate => {
            if (!one_kind) t.kind = .translate3d;
            if (!mixLength(&t.x, &x.x, &y.x, p) or !mixLength(&t.y, &x.y, &y.y, p)) return .flipped;
            if (t.kind == .translate3d) {
                const zx: f64 = if (x.kind == .translate3d) x.values[0] else 0;
                const zy: f64 = if (y.kind == .translate3d) y.values[0] else 0;
                t.values[0] = @floatCast(lerp(zx, zy, p));
            }
        },
        .scale => {
            if (!one_kind) t.kind = .scale3d;
            for (0..@as(usize, if (t.kind == .scale) 2 else 3)) |i| {
                const fx: f64 = if (i == 2 and x.kind == .scale) 1 else x.values[i];
                const fy: f64 = if (i == 2 and y.kind == .scale) 1 else y.values[i];
                t.values[i] = @floatCast(lerp(fx, fy, p));
            }
        },
        .skew => for (0..2) |i| {
            t.values[i] = @floatCast(lerp(x.values[i], y.values[i], p));
        },
        .rotate => {
            if (one_kind and x.kind == .rotate) {
                t.values[0] = @floatCast(lerp(x.values[0], y.values[0], p));
                return .{ .mixed = t };
            }
            t.kind = .rotate3d;
            const a = turnOf(x);
            const c = turnOf(y);
            if (a.angle == 0 or c.angle == 0 or sameAxis(a.axis, c.axis)) {
                t.values[0..3].* = if (a.angle != 0) a.axis else if (c.angle != 0) c.axis else .{ 0, 0, 1 };
                t.values[3] = @floatCast(lerp(a.angle, c.angle, p));
            } else {
                const turned = slerpTurn(a.axis, a.angle, c.axis, c.angle, p) orelse return .apart;
                t.values[0..3].* = turned.axis;
                t.values[3] = turned.angle;
            }
        },
        .perspective => {
            const near = lerp(nearness(x), nearness(y), p);
            t.values[0] = if (near > 0 and std.math.isNormal(near)) @floatCast(1 / near) else std.math.inf(f32);
        },
        .matrix => return .{ .mixed = transformOf(matrix.mix(matrix.ofFunction(x).?, matrix.ofFunction(y).?, p) orelse return .flipped) },
        .unknown => unreachable,
    }
    return .{ .mixed = t };
}

/// A matrix as a function: `matrix()` where it is two-dimensional, else
/// `matrix3d()`.
fn transformOf(m: matrix.Matrix) css.Transform {
    if (matrix.is2d(m)) {
        var t = css.Transform{ .kind = .matrix };
        for ([_]usize{ 0, 1, 4, 5, 12, 13 }, 0..) |from, i| t.values[i] = @floatCast(m[from]);
        return t;
    }
    var t = css.Transform{ .kind = .matrix3d };
    for (&t.values, m) |*v, n| v.* = @floatCast(n);
    return t;
}
