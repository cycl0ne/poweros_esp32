// SPDX-License-Identifier: MPL-2.0
//! What the calls that take characters apart and put them together
//! share: the tables of _normal_table.zig - the combining classes, the
//! canonical and compatibility decompositions, the pairs put together,
//! the quick checks - and the walk that brings a text to a normal form.
//!
//! The walk reads a character at a time and takes it apart at once,
//! step by step (Hangul by its arithmetic). What comes out is kept as a
//! run: a starter (combining class 0) and the marks after it. When the
//! next starter comes, the marks are sorted by their classes - a stable
//! sort, so marks of one class keep their order -, and for a composed
//! form each mark the starter may take is put together with it, then the
//! new starter with the starter before when nothing stands between.
//! Then the run goes out. A run is 32 characters on the stack; a longer
//! one, past what any text holds, is moved into memory of its own.
//!
//! Only the 64-bit machines link it (`property_tables`).

const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;
const utf8 = sdk.utility.utf8;
const ExecBase = sdk.interface.exec.ExecBase;
const table = @import("_normal_table.zig");

/// A character's combining class, 0 to 254.
pub fn combiningClass(char: u32) u32 {
    if (char < 0x300 or char > 0x10FFFF) return 0;
    return startsValue(&table.class_starts, char);
}

/// The quick checks' bits of a character (`table.NFD_NO`, ...).
fn checkBits(char: u32) u8 {
    if (char < 0xA0 or char > 0x10FFFF) return 0;
    return @intCast(startsValue(&table.check_starts, char));
}

/// The value of the entry at or below `char` in a `code << 8 | value`
/// list, found by halves.
fn startsValue(starts: []const u32, char: u32) u32 {
    var low: usize = 0;
    var high: usize = starts.len;
    while (high - low > 1) {
        const middle = (low + high) / 2;
        if (starts[middle] >> 8 <= char) low = middle else high = middle;
    }
    return starts[low] & 0xFF;
}

// Hangul's syllables, counted out.
const s_base: u32 = 0xAC00;
const l_base: u32 = 0x1100;
const v_base: u32 = 0x1161;
const t_base: u32 = 0x11A7;
const l_count: u32 = 19;
const v_count: u32 = 21;
const t_count: u32 = 28;
const n_count: u32 = v_count * t_count;
const s_count: u32 = l_count * n_count;

/// The one or two characters a character is canonically, a step.
fn canonicalParts(char: u32) ?[2]u32 {
    const parts = &table.parts;
    var low: usize = 0;
    var high: usize = parts.len;
    while (low < high) {
        const middle = (low + high) / 2;
        const key: u32 = @intCast(parts[middle] >> 42);
        if (key < char) {
            low = middle + 1;
        } else if (key > char) {
            high = middle;
        } else {
            return .{ @intCast((parts[middle] >> 21) & 0x1F_FFFF), @intCast(parts[middle] & 0x1F_FFFF) };
        }
    }
    return null;
}

/// The one or two characters `char` is canonically, a step, into
/// `into`: a syllable of Hangul by its arithmetic - one of three jamo
/// into the syllable of two and the last -, any other by the table. How
/// many, 0 for a character that is no others.
pub fn partsOf(char: u32, into: *[2]u32) u32 {
    if (char >= s_base and char < s_base + s_count) {
        const index = char - s_base;
        const trailing = index % t_count;
        into.* = if (trailing != 0)
            .{ char - trailing, t_base + trailing }
        else
            .{ l_base + index / n_count, v_base + (index % n_count) / t_count };
        return 2;
    }
    if (char < 0xC0) return 0;
    const parts = canonicalParts(char) orelse return 0;
    into.* = parts;
    return if (parts[1] == 0) 1 else 2;
}

/// The characters a character is for compatibility, a step, in UTF-8.
fn compatBytes(char: u32) ?[]const u8 {
    const index = &table.compat_index;
    var low: usize = 0;
    var high: usize = index.len;
    while (low < high) {
        const middle = (low + high) / 2;
        const key: u32 = @intCast(index[middle] >> 32);
        if (key < char) {
            low = middle + 1;
        } else if (key > char) {
            high = middle;
        } else {
            const offset: usize = @intCast((index[middle] >> 8) & 0xFF_FFFF);
            const size: usize = @intCast(index[middle] & 0xFF);
            return table.compat_bytes[offset..][0..size];
        }
    }
    return null;
}

/// The character two are put together as, Hangul's among them.
pub fn composed(first: u32, second: u32) ?u32 {
    if (first >= l_base and first < l_base + l_count and second >= v_base and second < v_base + v_count) {
        return s_base + ((first - l_base) * v_count + (second - v_base)) * t_count;
    }
    if (first >= s_base and first < s_base + s_count and (first - s_base) % t_count == 0 and second > t_base and second < t_base + t_count) {
        return first + (second - t_base);
    }
    const key: u64 = @as(u64, first) << 21 | second;
    const parts = &table.parts;
    const joined = &table.joined;
    var low: usize = 0;
    var high: usize = joined.len;
    while (low < high) {
        const middle = (low + high) / 2;
        const part = parts[joined[middle]];
        const pair = part & 0x3FF_FFFF_FFFF;
        if (pair < key) {
            low = middle + 1;
        } else if (pair > key) {
            high = middle;
        } else {
            return @intCast(part >> 42);
        }
    }
    return null;
}

/// Where the characters of a normal form go: into the caller's bytes,
/// whole characters as far as they reach, or compared with a text.
pub const Output = struct {
    into: ?[*]u8 = null,
    size: usize = 0,
    /// The bytes the form takes so far.
    needed: usize = 0,
    /// Set when a character did not fit: none after it is written.
    full: bool = false,
    /// A text the form is compared with instead.
    compare: ?[]const u8 = null,
    differs: bool = false,

    fn put(self: *Output, char: u32) void {
        var bytes: [4]u8 = undefined;
        const length = utf8.encode(char, &bytes);
        if (self.compare) |text| {
            if (self.needed + length > text.len) {
                self.differs = true;
            } else {
                for (bytes[0..length], text[self.needed..][0..length]) |one, other| {
                    if (one != other) self.differs = true;
                }
            }
        } else if (self.into) |into| {
            if (!self.full and self.needed + length <= self.size) {
                for (bytes[0..length], 0..) |byte, at| into[self.needed + at] = byte;
            } else {
                self.full = true;
            }
        }
        self.needed += length;
    }
};

const Mark = struct { char: u32, class: u8 };

const run_room = 32;

/// The walk: a text's characters in, a normal form out.
pub const Normalizer = struct {
    sys: *ExecBase,
    out: *Output,
    compose: bool,
    compat: bool,
    kept: [run_room]Mark = undefined,
    run: []Mark = &.{},
    /// The memory of a run longer than `run_room`, when there is one.
    block: ?[*]Mark = null,
    count: usize = 0,
    /// Set when a long run found no memory.
    failed: bool = false,

    /// A walk to the normal form `form` (`UNICODE_NFC`, ...); null for a
    /// form that is none of the four.
    pub fn init(sys: *ExecBase, out: *Output, form: u32) ?Normalizer {
        return switch (form) {
            unicode.UNICODE_NFC => .{ .sys = sys, .out = out, .compose = true, .compat = false },
            unicode.UNICODE_NFD => .{ .sys = sys, .out = out, .compose = false, .compat = false },
            unicode.UNICODE_NFKC => .{ .sys = sys, .out = out, .compose = true, .compat = true },
            unicode.UNICODE_NFKD => .{ .sys = sys, .out = out, .compose = false, .compat = true },
            else => null,
        };
    }

    /// The whole text, then the last run out and the memory given back.
    pub fn walk(self: *Normalizer, text: []const u8) void {
        self.run = &self.kept;
        var at: usize = 0;
        while (at < text.len) {
            const byte = text[at];
            if (byte < 0x80) {
                at += 1;
                self.add(byte);
                continue;
            }
            self.takeApart(utf8.next(text, &at));
        }
        self.settle();
        self.emit();
        if (self.block) |block| self.sys.FreeVec(block);
    }

    /// A character taken apart, each part added.
    fn takeApart(self: *Normalizer, char: u32) void {
        if (char >= s_base and char < s_base + s_count) {
            const index = char - s_base;
            self.add(l_base + index / n_count);
            self.add(v_base + (index % n_count) / t_count);
            if (index % t_count != 0) self.add(t_base + index % t_count);
            return;
        }
        if (canonicalParts(char)) |parts| {
            self.takeApart(parts[0]);
            if (parts[1] != 0) self.takeApart(parts[1]);
            return;
        }
        if (self.compat) {
            if (compatBytes(char)) |bytes| {
                var at: usize = 0;
                while (at < bytes.len) self.takeApart(utf8.next(bytes, &at));
                return;
            }
        }
        self.add(char);
    }

    /// A character taken apart as far as it goes, into the run.
    fn add(self: *Normalizer, char: u32) void {
        const class: u8 = @intCast(combiningClass(char));
        if (class == 0) {
            self.settle();
            if (self.compose and self.count == 1 and self.run[0].class == 0) {
                if (composed(self.run[0].char, char)) |both| {
                    self.run[0].char = both;
                    return;
                }
            }
            self.emit();
        } else if (self.count == self.run.len and !self.grow()) {
            // No memory for the run: its marks go out as they are.
            self.settle();
            self.emit();
        }
        self.run[self.count] = .{ .char = char, .class = class };
        self.count += 1;
    }

    /// The run twice as long, in memory of its own.
    fn grow(self: *Normalizer) bool {
        const longer = self.run.len * 2;
        const block: [*]Mark = @ptrCast(@alignCast(self.sys.AllocVec(longer * @sizeOf(Mark), exec.MEMF_ANY) orelse {
            self.failed = true;
            return false;
        }));
        for (self.run, 0..) |mark, at| block[at] = mark;
        if (self.block) |old| self.sys.FreeVec(old);
        self.block = block;
        self.run = block[0..longer];
        return true;
    }

    /// The marks of the run in the order of their classes, and in a
    /// composed form put together with the starter where they may be.
    fn settle(self: *Normalizer) void {
        if (self.count < 2) return;
        const run = self.run[0..self.count];
        const first: usize = if (run[0].class == 0) 1 else 0;
        var at = first + 1;
        while (at < run.len) : (at += 1) {
            const mark = run[at];
            var place = at;
            while (place > first and run[place - 1].class > mark.class) : (place -= 1) run[place] = run[place - 1];
            run[place] = mark;
        }
        if (!self.compose or first == 0) return;
        var starter = run[0].char;
        var kept: usize = 1;
        for (run[1..]) |mark| {
            const blocked = kept > 1 and run[kept - 1].class >= mark.class;
            if (!blocked) {
                if (composed(starter, mark.char)) |both| {
                    starter = both;
                    continue;
                }
            }
            run[kept] = mark;
            kept += 1;
        }
        run[0].char = starter;
        self.count = kept;
    }

    fn emit(self: *Normalizer) void {
        for (self.run[0..self.count]) |mark| self.out.put(mark.char);
        self.count = 0;
    }
};

/// What a text's quick check answers: in the form, not in it, or maybe.
const Check = enum { yes, no, maybe };

/// Unicode's quick check of a text against a form: a mark out of order,
/// a character the form never holds, or one it may not.
pub fn quickCheck(text: []const u8, form: u32) Check {
    const no: u8, const maybe: u8 = switch (form) {
        unicode.UNICODE_NFD => .{ table.NFD_NO, 0 },
        unicode.UNICODE_NFC => .{ table.NFC_NO, table.NFC_MAYBE },
        unicode.UNICODE_NFKD => .{ table.NFKD_NO, 0 },
        else => .{ table.NFKC_NO, table.NFKC_MAYBE },
    };
    var answer: Check = .yes;
    var last_class: u32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        if (text[at] < 0x80) {
            at += 1;
            last_class = 0;
            continue;
        }
        const step = utf8.decode(text[at..]);
        if (step.kind != .char) return .no;
        at += step.length;
        const class = combiningClass(step.char);
        if (class != 0 and last_class > class) return .no;
        const bits = checkBits(step.char);
        if (bits & no != 0) return .no;
        if (bits & maybe != 0) answer = .maybe;
        last_class = class;
    }
    return answer;
}
