// SPDX-License-Identifier: MPL-2.0
//! What the set calls share: finding a name, writing ranges up to the
//! caller's capacity, and reading the tables of _set_table.zig - the
//! general categories, the scripts and their extensions as the places
//! they change, a binary property as the places it starts and stops
//! holding (LEB128 differences, an index every `index_step` places).
//!
//! Only the 64-bit machines link it (`property_tables`).

const table = @import("_set_table.zig");

pub const Kind = table.Kind;
pub const Binary = table.Binary;

/// The last code point.
pub const last_char: u32 = 0x10FFFF;

/// The properties with values, as the names of kind `.property` number
/// them.
pub const general_category: u8 = 0;
pub const script: u8 = 1;
pub const script_extensions: u8 = 2;

/// The property of strings that is all the others.
pub const rgi_emoji: u8 = table.strings.len;

/// The binary properties the library works out, by their numbers.
pub const any: u8 = @intFromEnum(Binary.any);
pub const ascii: u8 = @intFromEnum(Binary.ascii);
pub const assigned: u8 = @intFromEnum(Binary.assigned);

/// The name of one of `kinds`, as `asked`, when there is one: the first
/// in the table's order. `loose` compares as Unicode's loose matching
/// does - case, spaces, `_` and `-` passed over, then once more without
/// an `is` in front.
pub fn find(asked: [*:0]const u8, loose: bool, kinds: []const Kind) ?table.Name {
    for (table.names) |name| {
        if (!kindIn(name.kind, kinds)) continue;
        if (if (loose) looseEqual(name.text, asked, false) else exactEqual(name.text, asked)) return name;
    }
    if (!loose) return null;
    for (table.names) |name| {
        if (!kindIn(name.kind, kinds)) continue;
        if (looseEqual(name.text, asked, true)) return name;
    }
    return null;
}

fn kindIn(kind: Kind, kinds: []const Kind) bool {
    for (kinds) |one| {
        if (one == kind) return true;
    }
    return false;
}

fn exactEqual(text: []const u8, asked: [*:0]const u8) bool {
    for (text, 0..) |byte, at| {
        if (asked[at] != byte) return false;
    }
    return asked[text.len] == 0;
}

/// Whether `text` and `asked` are one name to the loose matching;
/// `without_is` passes over an `is` in front of `asked`.
fn looseEqual(text: []const u8, asked: [*:0]const u8, without_is: bool) bool {
    var at: usize = 0;
    var asked_at: usize = 0;
    if (without_is) {
        asked_at = nextSignificant(asked, 0) orelse return false;
        if (lowered(asked[asked_at]) != 'i') return false;
        asked_at = nextSignificant(asked, asked_at + 1) orelse return false;
        if (lowered(asked[asked_at]) != 's') return false;
        asked_at += 1;
    }
    while (true) {
        while (at < text.len and ignored(text[at])) at += 1;
        const next = nextSignificant(asked, asked_at);
        if (at == text.len) return next == null;
        const found = next orelse return false;
        if (lowered(text[at]) != lowered(asked[found])) return false;
        at += 1;
        asked_at = found + 1;
    }
}

/// The place of the next byte from `from` on that the loose matching
/// does not pass over; null at the end.
fn nextSignificant(asked: [*:0]const u8, from: usize) ?usize {
    var at = from;
    while (asked[at] != 0) : (at += 1) {
        if (!ignored(asked[at])) return at;
    }
    return null;
}

fn ignored(byte: u8) bool {
    return byte == ' ' or byte == '\t' or byte == '_' or byte == '-';
}

fn lowered(byte: u8) u8 {
    return if (byte >= 'A' and byte <= 'Z') byte + 32 else byte;
}

/// Ranges written to the caller's array as far as it reaches, and
/// counted to the end. They come sorted by their first character; one
/// that overlaps or touches the one before is made one with it.
pub const Ranges = struct {
    into: ?[*][2]u32,
    capacity: u32,
    count: u32 = 0,
    pending: bool = false,
    first: u32 = 0,
    last: u32 = 0,

    pub fn add(self: *Ranges, first: u32, last: u32) void {
        if (self.pending and first <= self.last +| 1) {
            if (last > self.last) self.last = last;
            return;
        }
        self.flush();
        self.pending = true;
        self.first = first;
        self.last = last;
    }

    fn flush(self: *Ranges) void {
        if (!self.pending) return;
        if (self.into) |into| {
            if (self.count < self.capacity) into[self.count] = .{ self.first, self.last };
        }
        self.count += 1;
        self.pending = false;
    }

    /// How many ranges there are, every one written that fit.
    pub fn end(self: *Ranges) u32 {
        self.flush();
        return self.count;
    }
};

/// The characters of the general categories `mask` holds (bit n for
/// category n).
pub fn addCategories(ranges: *Ranges, mask: u32) void {
    const starts = &table.category_starts;
    for (starts, 0..) |start, at| {
        if (mask >> @intCast(start & 0xFF) & 1 == 0) continue;
        ranges.add(start >> 8, if (at + 1 < starts.len) (starts[at + 1] >> 8) - 1 else last_char);
    }
}

/// The characters of the general category named by mask number
/// `number` (a category, or a group of them).
pub fn categoryMask(number: u8) u32 {
    return table.category_masks[number];
}

/// The characters of script `number`.
pub fn addScript(ranges: *Ranges, number: u8) void {
    const starts = &table.script_starts;
    for (starts, 0..) |start, at| {
        if (start & 0xFF != number) continue;
        ranges.add(start >> 8, if (at + 1 < starts.len) (starts[at + 1] >> 8) - 1 else last_char);
    }
}

/// The characters whose script extensions hold script `number`.
pub fn addExtensions(ranges: *Ranges, number: u8) void {
    const starts = &table.extension_starts;
    for (starts, 0..) |start, at| {
        const list = table.extension_lists[start & 0x7FF];
        for (list) |member| {
            if (member == number) break;
        } else continue;
        ranges.add(start >> 11, if (at + 1 < starts.len) (starts[at + 1] >> 11) - 1 else last_char);
    }
}

/// The characters of binary property `number`, the library's own three
/// among them.
pub fn addBinary(ranges: *Ranges, number: u8) void {
    switch (number) {
        any => ranges.add(0, last_char),
        ascii => ranges.add(0, 0x7F),
        assigned => addCategories(ranges, ~@as(u32, 1)),
        else => addProperty(ranges, table.properties[number]),
    }
}

/// The characters that are a member alone of property of strings
/// `number`.
pub fn addSingleStrings(ranges: *Ranges, number: u8) void {
    addProperty(ranges, table.single_strings[number]);
}

/// The strings of two characters or more of property of strings
/// `number` but `RGI_Emoji`.
pub fn strings(number: u8) []const u8 {
    return table.strings[number];
}

fn addProperty(ranges: *Ranges, property: table.Property) void {
    var place: u32 = 0;
    var at: usize = property.first_delta;
    var boundary: u32 = 0;
    while (boundary < property.boundaries) : (boundary += 2) {
        place += leb128(&at);
        const first = place;
        place += leb128(&at);
        ranges.add(first, place - 1);
    }
}

/// Whether binary property `number` holds for `char`; the library's own
/// three among them.
pub fn holds(number: u8, char: u32) bool {
    switch (number) {
        any => return char <= last_char,
        ascii => return char < 0x80,
        assigned => return char <= last_char and categoryOf(char) != 0,
        else => {},
    }
    const property = table.properties[number];
    if (property.boundaries == 0) return false;
    // The last place in the index at or below `char`.
    const entries = (property.boundaries + table.index_step - 1) / table.index_step;
    const index = table.index[property.first_index..][0..entries];
    if (char < index[0][0]) return false;
    var low: usize = 0;
    var high: usize = entries;
    while (high - low > 1) {
        const middle = (low + high) / 2;
        if (index[middle][0] <= char) low = middle else high = middle;
    }
    // Counted from there: the property holds after an odd number of
    // places at or below `char`.
    var passed: u32 = @intCast(low * table.index_step + 1);
    var place = index[low][0];
    var at: usize = index[low][1];
    while (passed < property.boundaries and passed % table.index_step != 0) {
        place += leb128(&at);
        if (place > char) break;
        passed += 1;
    }
    return passed % 2 == 1;
}

/// The general category of `char`, as _set_table.zig numbers them.
fn categoryOf(char: u32) u32 {
    const starts = &table.category_starts;
    var low: usize = 0;
    var high: usize = starts.len;
    while (high - low > 1) {
        const middle = (low + high) / 2;
        if (starts[middle] >> 8 <= char) low = middle else high = middle;
    }
    return starts[low] & 0xFF;
}

fn leb128(at: *usize) u32 {
    var value: u32 = 0;
    var shift: u5 = 0;
    while (true) {
        const byte = table.deltas[at.*];
        at.* += 1;
        value |= @as(u32, byte & 0x7F) << shift;
        if (byte < 0x80) return value;
        shift += 7;
    }
}

/// The full case folding of `char` where it is more than one character.
pub fn fullFold(char: u32) ?*const table.FullFold {
    const all = &table.full_folds;
    var low: usize = 0;
    var high: usize = all.len;
    while (low < high) {
        const middle = (low + high) / 2;
        if (all[middle].char < char) {
            low = middle + 1;
        } else if (all[middle].char > char) {
            high = middle;
        } else {
            return &all[middle];
        }
    }
    return null;
}

/// The case runs `FoldCharSet` maps by.
pub const Run = table.Run;
pub const fold_runs: []const Run = &table.fold_runs;
pub const upper_runs: []const Run = &table.upper_runs;

/// Whether `char` is in `set`, sorted ranges.
pub fn inSet(set: []const [2]u32, char: u32) bool {
    var low: usize = 0;
    var high: usize = set.len;
    while (low < high) {
        const middle = (low + high) / 2;
        if (set[middle][1] < char) {
            low = middle + 1;
        } else if (set[middle][0] > char) {
            high = middle;
        } else {
            return true;
        }
    }
    return false;
}

/// `values` sorted, smallest first (heapsort: no memory, no recursion).
pub fn sort(values: []u32) void {
    if (values.len < 2) return;
    var start = values.len / 2;
    while (start > 0) {
        start -= 1;
        siftDown(values, start, values.len);
    }
    var end = values.len;
    while (end > 1) {
        end -= 1;
        const top = values[0];
        values[0] = values[end];
        values[end] = top;
        siftDown(values, 0, end);
    }
}

fn siftDown(values: []u32, from: usize, end: usize) void {
    var root = from;
    while (2 * root + 1 < end) {
        var child = 2 * root + 1;
        if (child + 1 < end and values[child] < values[child + 1]) child += 1;
        if (values[root] >= values[child]) return;
        const kept = values[root];
        values[root] = values[child];
        values[child] = kept;
        root = child;
    }
}

comptime {
    // The names number at most 255 of each kind.
    if (table.category_masks.len > 256 or table.scripts > 255) @compileError("unicode sets: too many names");
}
