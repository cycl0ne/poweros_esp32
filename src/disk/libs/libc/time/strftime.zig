// SPDX-License-Identifier: MIT
//! strftime: a `tm` written as a format says.

const std = @import("std");
const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Writes a date and time as text, each `%` conversion of the format
/// replaced by a part of them.
///
/// SYNOPSIS:
/// ```zig
/// fn strftime(base: *LibCBase, text: [*]u8, size: usize, format: [*:0]const u8, fields: *const libc.tm) usize
/// ```
///
/// SINCE: 1.1. LVO -1192.
///
/// INPUTS:
/// - `text`: where the text goes.
/// - `size`: how many bytes there are, the NUL's among them.
/// - `format`: what to write: every byte as it is, but for the
///   conversions.
/// - `fields`: the date and time, as they stand: nothing is put right
///   or worked out, so `tm_wday` and `tm_yday` have to be true for the
///   conversions that read them - `mktime` makes them so.
///
/// RESULT:
/// How many bytes were written, the NUL not counted. 0 when the text
/// and its NUL do not fit in `size` bytes; what `text` holds then is not
/// to be read. 0 is also the length of an empty text.
///
/// BEHAVIOR:
/// Every conversion of C99, as the "C" locale writes it:
/// - `%a`, `%A`: the weekday's name, three letters or whole (Sun,
///   Sunday). `%b`, `%h`, `%B`: the month's (Jan, January).
/// - `%d`: the day of the month, two digits (01-31). `%e`: the same
///   with a space for the first digit. `%j`: the day of the year, three
///   digits (001-366).
/// - `%m`: the month (01-12). `%y`: the year's last two digits. `%Y`:
///   the year, four digits or more. `%C`: the century, the year divided
///   by 100 (20).
/// - `%H`: the hour (00-23). `%I`: the hour of twelve (01-12). `%p`: AM
///   or PM. `%M`: the minute. `%S`: the second (00-60).
/// - `%u`: the weekday from Monday, 1 to 7. `%w`: the weekday from
///   Sunday, 0 to 6.
/// - `%U`: the week of the year, the first Sunday starting week 01 and
///   the days before it week 00. `%W`: the same with Monday.
/// - `%V`, `%G`, `%g`: the week of ISO 8601 (01-53), which starts on
///   Monday and belongs to the year its Thursday is in, that year with
///   four digits, and its last two. Around the new year `%G` is not
///   `%Y`.
/// - `%D`: `%m/%d/%y`. `%F`: `%Y-%m-%d`. `%R`: `%H:%M`. `%T`:
///   `%H:%M:%S`. `%r`: `%I:%M:%S %p`.
/// - `%c`: `%a %b %e %H:%M:%S %Y`. `%x`: `%m/%d/%y`. `%X`: `%H:%M:%S`.
/// - `%z`: the zone as hours and minutes east of UTC (+0100, -0330),
///   from `tm_gmtoff`. `%Z`: the zone's name: "UTC" for a `tm` that
///   `gmtime` filled, else the opener's name for standard or summer
///   time, as `tm_isdst` says. Both write nothing when `tm_isdst` is
///   below 0.
/// - `%n`: a newline. `%t`: a tab. `%%`: a percent sign.
///
/// An `E` or an `O` between the `%` and the letter asks for a locale's
/// other way of writing and changes nothing here. A `%` followed by
/// anything else is written as it stands, both characters.
///
/// A field that is out of its range is written as the number it is; a
/// weekday or month that has no name, as "?". Nothing is read outside
/// the `tm`.
///
/// CONTEXT:
/// - Waits: for `%Z`, at the opener's first call that needs the zone;
///   no otherwise.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do; `%Z` reads the zone as `localtime_r`
///   does.
///
/// NOTES:
/// `%Y` pads the year to four digits with zeros (0099), so that `%F` is
/// ISO 8601's date for every year from 0000 to 9999.
///
/// There is no flag and no width between the `%` and the letter, as
/// POSIX has them (`%-d`, `%10Y`): C does not.
///
/// SEE ALSO:
/// `localtime_r`, `gmtime_r`, `mktime`, `asctime`
pub fn strftime(base: *LibCBase, text: [*]u8, size: usize, format: [*:0]const u8, fields: *const libc.tm) callconv(.c) usize {
    if (size == 0) return 0;
    var out: _time.Out = .{ .buffer = text[0 .. size - 1] };
    write(base, &out, std.mem.span(format), fields);
    if (out.full) return 0;
    text[out.at] = 0;
    return out.at;
}

fn write(base: *LibCBase, out: *_time.Out, format: []const u8, fields: *const libc.tm) void {
    var at: usize = 0;
    while (at < format.len) : (at += 1) {
        if (format[at] != '%' or at + 1 == format.len) {
            out.byte(format[at]);
            continue;
        }
        at += 1;
        var modifier: u8 = 0;
        if ((format[at] == 'E' or format[at] == 'O') and at + 1 < format.len) {
            modifier = format[at];
            at += 1;
        }
        if (!convert(base, out, format[at], fields)) {
            out.byte('%');
            if (modifier != 0) out.byte(modifier);
            out.byte(format[at]);
        }
    }
}

/// One conversion written; false for a letter that is none.
fn convert(base: *LibCBase, out: *_time.Out, letter: u8, fields: *const libc.tm) bool {
    // In 64 bits, so that no sum of fields, whatever they hold, is too
    // large.
    const year = @as(i64, fields.tm_year) + 1900;
    const hour: i64 = fields.tm_hour;
    const weekday: i64 = fields.tm_wday;
    const year_day: i64 = fields.tm_yday;
    switch (letter) {
        'a' => out.text(_time.dayName(fields.tm_wday, true)),
        'A' => out.text(_time.dayName(fields.tm_wday, false)),
        'b', 'h' => out.text(_time.monthName(fields.tm_mon, true)),
        'B' => out.text(_time.monthName(fields.tm_mon, false)),
        'c' => write(base, out, "%a %b %e %H:%M:%S %Y", fields),
        'C' => out.number(@divFloor(year, 100), 2, '0'),
        'd' => out.number(fields.tm_mday, 2, '0'),
        'D', 'x' => write(base, out, "%m/%d/%y", fields),
        'e' => out.number(fields.tm_mday, 2, ' '),
        'F' => write(base, out, "%Y-%m-%d", fields),
        'g' => out.number(@mod(isoWeek(fields).year, 100), 2, '0'),
        'G' => out.number(isoWeek(fields).year, 4, '0'),
        'H' => out.number(hour, 2, '0'),
        'I' => out.number(if (@mod(hour, 12) == 0) 12 else @mod(hour, 12), 2, '0'),
        'j' => out.number(year_day + 1, 3, '0'),
        'm' => out.number(@as(i64, fields.tm_mon) + 1, 2, '0'),
        'M' => out.number(fields.tm_min, 2, '0'),
        'n' => out.byte('\n'),
        'p' => out.text(if (hour >= 12) "PM" else "AM"),
        'r' => write(base, out, "%I:%M:%S %p", fields),
        'R' => write(base, out, "%H:%M", fields),
        'S' => out.number(fields.tm_sec, 2, '0'),
        't' => out.byte('\t'),
        'T', 'X' => write(base, out, "%H:%M:%S", fields),
        'u' => out.number(if (weekday == 0) 7 else weekday, 1, '0'),
        'U' => out.number(@divFloor(year_day + 7 - weekday, 7), 2, '0'),
        'V' => out.number(isoWeek(fields).week, 2, '0'),
        'w' => out.number(weekday, 1, '0'),
        'W' => out.number(@divFloor(year_day + 7 - @mod(weekday + 6, 7), 7), 2, '0'),
        'y' => out.number(@mod(year, 100), 2, '0'),
        'Y' => out.number(year, 4, '0'),
        'z' => if (fields.tm_isdst >= 0) {
            const minutes = @abs(@as(i64, fields.tm_gmtoff)) / 60;
            out.byte(if (fields.tm_gmtoff < 0) '-' else '+');
            out.number(@intCast(minutes / 60), 2, '0');
            out.number(@intCast(minutes % 60), 2, '0');
        },
        'Z' => if (fields.tm_isdst >= 0) {
            if (fields.tm_zone == _time.utc_name) {
                out.text(std.mem.span(_time.utc_name));
            } else {
                const name: [*:0]const u8 = @ptrCast(&_time.zone(base).names[@intFromBool(fields.tm_isdst > 0)]);
                out.text(std.mem.span(name));
            }
        },
        '%' => out.byte('%'),
        else => return false,
    }
    return true;
}

/// The week of ISO 8601 a `tm`'s day is in, and the year that week
/// belongs to: weeks start on Monday, and week 1 is the one with the
/// year's first Thursday.
fn isoWeek(fields: *const libc.tm) struct { year: i64, week: i64 } {
    const year = @as(i64, fields.tm_year) + 1900;
    // The weekday counted from Monday.
    const weekday = @mod(@as(i64, fields.tm_wday) + 6, 7);
    const week = @divFloor(@as(i64, fields.tm_yday) - weekday + 10, 7);
    if (week < 1) return .{ .year = year - 1, .week = weeks(year - 1) };
    if (week > weeks(year)) return .{ .year = year + 1, .week = 1 };
    return .{ .year = year, .week = week };
}

/// How many ISO weeks a year has: 53 when it ends on a Thursday or the
/// one before it ended on a Wednesday, else 52.
fn weeks(year: i64) i64 {
    const last = struct {
        /// The weekday of a year's 31 December, Sunday 0.
        fn day(of: i64) i64 {
            return @mod(of + @divFloor(of, 4) - @divFloor(of, 100) + @divFloor(of, 400), 7);
        }
    };
    return if (last.day(year) == 4 or last.day(year - 1) == 3) 53 else 52;
}
