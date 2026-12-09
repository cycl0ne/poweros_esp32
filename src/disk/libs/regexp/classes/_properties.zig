// SPDX-License-Identifier: MIT
//! `\p{...}` and `\P{...}`: the characters - and with `v` the strings -
//! a Unicode property names, from unicode.library. `name=value` asks for
//! a general category or a script (`General_Category`, `gc`, `Script`,
//! `sc`, `Script_Extensions`, `scx`); a name alone for a general category
//! or a group of them, a binary property, or - with `v`, and never
//! inverted - a property of strings, whose single characters are runs
//! and whose longer sequences are strings. Names are compared as they
//! are written. Without care for case the set is mapped through the
//! case and inverted - with `v` mapped first, without `v` inverted
//! first, as the engines do it.

const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _class = @import("_class.zig");
const Class = _class.Class;

/// Why a property is not had.
pub const Error = error{
    NoMemory,
    /// No property of that name - or one of strings without `v`.
    UnknownName,
    /// A property of strings inverted.
    InvertedStrings,
    /// The property has no such value.
    UnknownValue,
    /// The ROM has no sets.
    NoSets,
};

/// What the pattern asks for besides the name.
pub const Options = struct {
    /// `\P`: every character the property does not have.
    inverted: bool = false,
    /// The `v` flag: properties of strings, and the case mapped before
    /// the set is inverted.
    sets: bool = false,
    /// The `i` flag.
    ignore_case: bool = false,
};

/// The properties a value is given to.
const valued = [_][:0]const u8{ "General_Category", "gc", "Script", "sc", "Script_Extensions", "scx" };

/// Whether two names are the same, byte for byte.
fn sameName(name: [*:0]const u8, wanted: [:0]const u8) bool {
    for (wanted, 0..) |char, index| {
        if (name[index] != char) return false;
    }
    return name[wanted.len] == 0;
}

/// The property's members into `class`, which is empty. A property is
/// matched by Unicode's rule, so a set without care for case is mapped
/// by the simple case folding.
pub fn property(class: *Class, sys: *ExecBase, ub: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, options: Options) Error!void {
    if (value) |given| {
        for (valued) |one| {
            if (sameName(name, one)) break;
        } else return error.UnknownName;
        try addSet(class, sys, ub, name, given, error.UnknownValue);
    } else {
        const strings_size = ub.GetCharStrings(name, 0, null, 0);
        const of_strings = strings_size < unicode.CHARSET_NOMEMORY;
        if (of_strings and !options.sets) return error.UnknownName;
        if (of_strings and options.inverted) return error.InvertedStrings;
        try addSet(class, sys, ub, name, null, error.UnknownName);
        if (of_strings) try addStrings(class, sys, ub, name, strings_size);
    }
    if (options.ignore_case and options.sets) try class.mapCase(sys, ub, true);
    if (options.inverted) try class.ranges.invert(sys);
    if (options.ignore_case and !options.sets) try class.mapCase(sys, ub, true);
}

/// The set's characters as runs; `unknown` where unicode.library has no
/// such name or value.
fn addSet(class: *Class, sys: *ExecBase, ub: *UnicodeBase, name: [*:0]const u8, value: ?[*:0]const u8, unknown: Error) Error!void {
    const count = ub.GetCharSet(name, value, 0, null, 0);
    if (count == unicode.CHARSET_ABSENT) return error.NoSets;
    if (count >= unicode.CHARSET_NOMEMORY) return unknown;
    if (count == 0) return;
    const pairs: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(@as(usize, count) * @sizeOf([2]u32), exec.MEMF_ANY) orelse return error.NoMemory));
    defer sys.FreeVec(pairs);
    _ = ub.GetCharSet(name, value, 0, pairs, count);
    try class.ranges.addPairs(sys, pairs[0..count]);
}

/// The property's sequences, `size` bytes of them, as strings.
fn addStrings(class: *Class, sys: *ExecBase, ub: *UnicodeBase, name: [*:0]const u8, size: u32) Error!void {
    if (size == 0) return;
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(size, exec.MEMF_ANY) orelse return error.NoMemory);
    defer sys.FreeVec(bytes);
    if (ub.GetCharStrings(name, 0, bytes, size) != size) return error.NoMemory;
    // Each string ends with a NUL, and an empty one ends them all.
    var chars: [max_sequence]u32 = undefined;
    var at: usize = 0;
    while (at < size and bytes[at] != 0) {
        var len: usize = 0;
        while (bytes[at] != 0) : (len += 1) {
            // Longer than any sequence Unicode has.
            if (len == chars.len) return error.NoMemory;
            chars[len] = decode(bytes, &at);
        }
        at += 1;
        try class.add(sys, chars[0..len]);
    }
}

/// The longest sequence of a property of strings, in characters, with
/// room to spare: the host tests measure the longest there is.
pub const max_sequence = 32;

/// The character of the UTF-8 sequence at `at`, which goes past it.
/// unicode.library writes whole sequences only.
fn decode(bytes: [*]const u8, at: *usize) u32 {
    const lead = bytes[at.*];
    const len: usize = if (lead < 0x80) 1 else if (lead < 0xE0) 2 else if (lead < 0xF0) 3 else 4;
    var char: u32 = switch (len) {
        1 => lead,
        2 => lead & 0x1F,
        3 => lead & 0x0F,
        else => lead & 0x07,
    };
    for (1..len) |offset| char = char << 6 | (bytes[at.* + offset] & 0x3F);
    at.* += len;
    return char;
}
