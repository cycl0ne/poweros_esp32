// SPDX-License-Identifier: MIT
//! The order a list of names is shown in: the default locale's, where
//! locale.library is there, and Unicode's folding without it.
//!
//! A program that sorts names for a reader - a directory's, a list's
//! rows, a sheet's column - opens an `Order` for the sort and asks it
//! which of two texts comes first. With locale.library that is the
//! language's order of letters, case and accents deciding only between
//! texts that are otherwise the same (`SC_COLLATE2`): `Äpfel` beside
//! `Apfel` in German, `å` after `z` in Swedish. Without the library, or
//! without a default locale, it is the order of the folded code points
//! (unicode.library's `CompareFolded`, which the `Order` opens too),
//! which is what the ROM's own lists use.
//!
//! The locale is the default one at the moment the `Order` is opened, so
//! a program that runs on opens one for each sort and follows a change of
//! the settings with the next.

const exec = @import("../exec/exec.zig");
const locale = @import("locale.zig");
const unicode = @import("../unicode/unicode.zig");
const utf8 = @import("../utility/utf8.zig");
const ExecBase = @import("../../interface/exec.zig").ExecBase;
const LocaleBase = @import("../../interface/locale.zig").LocaleBase;
const UnicodeBase = @import("../../interface/unicode.zig").UnicodeBase;

/// The most bytes of a text given by its length that are compared in the
/// locale's order: a name of a file system fits.
pub const room = 256;

pub const Order = struct {
    lb: ?*LocaleBase = null,
    loc: ?*locale.Locale = null,
    /// unicode.library, by whose folding texts are compared without a
    /// locale, and where the locale's order finds two the same.
    unicode_base: ?*UnicodeBase = null,

    /// The default locale's order, or folding's when there is no
    /// locale.library to open or no default locale.
    pub fn open(sys: *ExecBase) Order {
        var order: Order = .{ .unicode_base = @ptrCast(sys.OpenLibrary(unicode.UNICODENAME, 1)) };
        const library = sys.OpenLibrary(locale.LOCALENAME, 0) orelse return order;
        const lb: *LocaleBase = @ptrCast(@alignCast(library));
        const loc = lb.OpenLocale(null) orelse {
            sys.CloseLibrary(library);
            return order;
        };
        order.lb = lb;
        order.loc = loc;
        return order;
    }

    /// The locale and the libraries given back; the order is that of
    /// the bytes from then on.
    pub fn close(order: *Order, sys: *ExecBase) void {
        if (order.lb) |lb| {
            lb.CloseLocale(order.loc);
            sys.CloseLibrary(lb.lib());
        }
        if (order.unicode_base) |unicode_base| sys.CloseLibrary(unicode_base.lib());
        order.* = .{};
    }

    /// Below 0 when `a` comes before `b`, above when after, 0 when they
    /// are the same text.
    pub fn compareZ(order: *const Order, a: [*:0]const u8, b: [*:0]const u8) i32 {
        const lb = order.lb orelse return order.folded(span(a), span(b));
        return lb.StrnCmp(order.loc.?, a, b, -1, locale.SC_COLLATE2);
    }

    /// Two texts by their folded characters; by their bytes when
    /// unicode.library could not be opened.
    fn folded(order: *const Order, a: []const u8, b: []const u8) i32 {
        const unicode_base = order.unicode_base orelse return bytesOrder(a, b);
        return unicode_base.CompareFolded(a.ptr, a.len, b.ptr, b.len);
    }

    /// The same for two texts given by their lengths. Texts of `room`
    /// bytes or more are compared by what of each fits, cut after a
    /// whole character, and by folding when that is the same.
    pub fn compare(order: *const Order, a: []const u8, b: []const u8) i32 {
        if (order.lb == null) return order.folded(a, b);
        var one: [room]u8 = undefined;
        var two: [room]u8 = undefined;
        const whole_one = ended(&one, a);
        const whole_two = ended(&two, b);
        const whole = whole_one and whole_two;
        const found = order.compareZ(@ptrCast(&one), @ptrCast(&two));
        if (found != 0 or whole) return found;
        return order.folded(a, b);
    }
};

/// `text` in `into` with a NUL after it: true when all of it fitted.
fn ended(into: *[room]u8, text: []const u8) bool {
    const most: usize = room - 1;
    const length: usize = if (text.len > most) utf8.cut(text, most) else text.len;
    @memcpy(into[0..length], text[0..length]);
    into[length] = 0;
    return length == text.len;
}

/// Two texts by their bytes, the shorter first where one starts the
/// other.
fn bytesOrder(a: []const u8, b: []const u8) i32 {
    const common = @min(a.len, b.len);
    for (a[0..common], b[0..common]) |one, other| {
        if (one != other) return if (one < other) -1 else 1;
    }
    return if (a.len < b.len) -1 else if (a.len > b.len) 1 else 0;
}

fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}
