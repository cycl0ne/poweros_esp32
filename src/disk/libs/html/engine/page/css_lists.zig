// SPDX-License-Identifier: MPL-2.0
//! A style's lists as the css.library that made them lays them out
//! (since 1.79): a css.library before 1.49 ends `css.Filter` before its
//! `base`, its filters 64 bytes apart - read here as the 72-byte ones
//! of a later one, their `base` null (the document's address).

const std = @import("std");
const css = @import("sdk").css;

/// How far apart an older css.library's filters are: up to `base`.
pub const old_filter_size = @offsetOf(css.Filter, "base");

/// The filter `i` of the list at `list`, `wide` where css.library's
/// filters are of this struct - 1.49 and later -; an older one's with
/// no `base`.
pub fn filterAt(list: [*]const css.Filter, i: usize, wide: bool) css.Filter {
    if (wide) return list[i];
    const bytes: [*]const u8 = @ptrCast(list);
    var f = css.Filter{ .kind = .url };
    @memcpy(std.mem.asBytes(&f)[0..old_filter_size], bytes[i * old_filter_size ..][0..old_filter_size]);
    f.base = null;
    return f;
}

/// A style's list of filters, read item by item (`filterAt`).
pub const Filters = struct {
    list: ?[*]const css.Filter = null,
    len: usize = 0,
    wide: bool = true,

    pub fn of(given: ?[*]const css.Filter, count: u32, wide: bool) Filters {
        return .{ .list = given, .len = if (given == null) 0 else count, .wide = wide };
    }

    pub fn at(fs: Filters, i: usize) css.Filter {
        return filterAt(fs.list.?, i, fs.wide);
    }
};

test "an older css.library's filters, 64 bytes apart, read with no base" {
    try std.testing.expectEqual(@as(usize, 64), old_filter_size);
    var old: [2 * old_filter_size]u8 align(8) = @splat(0);
    const a = css.Filter{ .kind = .blur, .amount = 3 };
    const b = css.Filter{ .kind = .opacity, .amount = 0.5 };
    @memcpy(old[0..old_filter_size], std.mem.asBytes(&a)[0..old_filter_size]);
    @memcpy(old[old_filter_size..], std.mem.asBytes(&b)[0..old_filter_size]);
    const fs = Filters.of(@ptrCast(@alignCast(&old)), 2, false);
    try std.testing.expectEqual(@as(usize, 2), fs.len);
    try std.testing.expectEqual(css.FilterKind.opacity, fs.at(1).kind);
    try std.testing.expectEqual(@as(f32, 0.5), fs.at(1).amount);
    try std.testing.expect(fs.at(1).base == null);
    const wide = [_]css.Filter{ a, b };
    const ws = Filters.of(&wide, 2, true);
    try std.testing.expectEqual(@as(f32, 3), ws.at(0).amount);
}
