// SPDX-License-Identifier: MPL-2.0
//! `foldgen props <unicode-dir> <out.zig>`: the sets unicode.library
//! hands out (src/rom/libs/unicode/sets/_set_table.zig), from the files
//! scripts/fetch-unicode.sh fetches into `<unicode-dir>`.
//!
//! - **General categories**: every code point's, from UnicodeData.txt (a
//!   range's First and Last lines taken for every code point between,
//!   `Cn` for one it leaves out), as the places it changes; and the
//!   masks PropertyValueAliases.txt's `gc` values stand for - one
//!   category, or a group (`L`, `LC`, `M`, `N`, `P`, `S`, `Z`, `C`), whose
//!   members its comment lists.
//! - **Scripts**: Scripts.txt's Script, by the order of
//!   PropertyValueAliases.txt's `sc` lines, `Zzzz` for a code point it
//!   leaves out; and Script_Extensions - ScriptExtensions.txt's list, or
//!   the code point's script alone - as the places the list changes and
//!   the lists.
//! - **Binary properties**: the 50 that PropList.txt,
//!   DerivedCoreProperties.txt, DerivedBinaryProperties.txt,
//!   DerivedNormalizationProps.txt and emoji-data.txt list among those a
//!   regular expression may name; `Any`, `ASCII` and `Assigned` are
//!   worked out by the library. Each is the code points where it starts
//!   and stops holding, sorted, as unsigned LEB128 differences from the
//!   one before (from 0), in one byte array; and every 32nd of those
//!   places with the offset of the difference after it, for a look-up.
//! - **Strings**: the properties of emoji sequences in
//!   emoji-sequences.txt and emoji-zwj-sequences.txt: the characters
//!   that are a member alone as a property is, the sequences of two or
//!   more each in UTF-8 ended by a NUL; `RGI_Emoji` is all six.
//! - **Names**: every name and alias PropertyAliases.txt and
//!   PropertyValueAliases.txt give the properties and values above.
//! - **Case**: the simple case folding (CaseFolding.txt's C and S) and
//!   the upper case a match that ignores case without Unicode's folding
//!   takes - UnicodeData.txt's simple upper case where SpecialCasing.txt's
//!   full one is that one character too, never from above ASCII into it -
//!   as runs; and the full folding where it is more than one character
//!   (CaseFolding.txt's F).
//!
//! It stops where a file is not what this is written for: a binary
//! property missing, a script or category it does not know, a code point
//! out of range.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;
const foldgen = @import("foldgen.zig");

const fatal = foldgen.fatal;
const Mapping = foldgen.Mapping;

/// The general categories, numbered in this order: `Cn` first, for the
/// code points UnicodeData.txt leaves out.
const categories = [_][]const u8{
    "Cn", "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd",
    "Nl", "No", "Pc", "Pd", "Ps", "Pe", "Pi", "Pf", "Po", "Sm",
    "Sc", "Sk", "So", "Zs", "Zl", "Zp", "Cc", "Cf", "Cs", "Co",
};

/// The binary properties a regular expression may name, by their long
/// names, numbered in this order; the library's own three follow them.
const binaries = [_][]const u8{
    "ASCII_Hex_Digit",         "Alphabetic",                   "Bidi_Control",            "Bidi_Mirrored",
    "Case_Ignorable",          "Cased",                        "Changes_When_Casefolded", "Changes_When_Casemapped",
    "Changes_When_Lowercased", "Changes_When_NFKC_Casefolded", "Changes_When_Titlecased", "Changes_When_Uppercased",
    "Dash",                    "Default_Ignorable_Code_Point", "Deprecated",              "Diacritic",
    "Emoji",                   "Emoji_Component",              "Emoji_Modifier",          "Emoji_Modifier_Base",
    "Emoji_Presentation",      "Extended_Pictographic",        "Extender",                "Grapheme_Base",
    "Grapheme_Extend",         "Hex_Digit",                    "IDS_Binary_Operator",     "IDS_Trinary_Operator",
    "ID_Continue",             "ID_Start",                     "Ideographic",             "Join_Control",
    "Logical_Order_Exception", "Lowercase",                    "Math",                    "Noncharacter_Code_Point",
    "Pattern_Syntax",          "Pattern_White_Space",          "Quotation_Mark",          "Radical",
    "Regional_Indicator",      "Sentence_Terminal",            "Soft_Dotted",             "Terminal_Punctuation",
    "Unified_Ideograph",       "Uppercase",                    "Variation_Selector",      "White_Space",
    "XID_Continue",            "XID_Start",
};

/// The library's own binary properties, numbered after `binaries`.
const own_binaries = [_][]const u8{ "Any", "ASCII", "Assigned" };

/// The files the binary properties are listed in.
const binary_files = [_][]const u8{
    "PropList.txt",                  "DerivedCoreProperties.txt", "DerivedBinaryProperties.txt",
    "DerivedNormalizationProps.txt", "emoji-data.txt",
};

/// The properties of strings, numbered in this order; `RGI_Emoji`, all
/// of them, follows.
const sequences = [_][]const u8{
    "Basic_Emoji",             "Emoji_Keycap_Sequence",  "RGI_Emoji_Modifier_Sequence",
    "RGI_Emoji_Flag_Sequence", "RGI_Emoji_Tag_Sequence", "RGI_Emoji_ZWJ_Sequence",
};

/// The properties with values, numbered in this order.
const valued = [_][]const []const u8{
    &.{ "General_Category", "gc" },
    &.{ "Script", "sc" },
    &.{ "Script_Extensions", "scx" },
};

/// How far apart the places a look-up starts from are.
const index_step = 32;

const Name = struct { text: []const u8, kind: []const u8, number: usize };

pub fn write(arena: mem.Allocator, io: Io, dir: []const u8, out_path: []const u8) !void {
    const data = try read(arena, io, dir, "UnicodeData.txt");
    const value_aliases = try read(arena, io, dir, "PropertyValueAliases.txt");
    const aliases = try read(arena, io, dir, "PropertyAliases.txt");
    const script_text = try read(arena, io, dir, "Scripts.txt");
    const extension_text = try read(arena, io, dir, "ScriptExtensions.txt");
    const prop_list = try read(arena, io, dir, "PropList.txt");
    const version = try foldgen.versionNamed(prop_list, "# PropList-", "PropList.txt");

    var names: std.ArrayList(Name) = .empty;

    // The general categories and the masks their names stand for.
    const category_of = try categoriesOf(arena, data);
    var masks: std.ArrayList(u32) = .empty;
    for (categories, 0..) |_, number| try masks.append(arena, @as(u32, 1) << @intCast(number));
    {
        var lines = mem.splitScalar(u8, value_aliases, '\n');
        while (lines.next()) |raw| {
            const fields = try aliasFields(arena, raw, "gc") orelse continue;
            const mask_number: usize = if (categoryNumber(fields.names[0])) |number| number else blk: {
                var mask: u32 = 0;
                var members = mem.tokenizeAny(u8, fields.comment, " |");
                while (members.next()) |member| {
                    mask |= @as(u32, 1) << @intCast(categoryNumber(member) orelse fatal("gc {s}: no category {s}", .{ fields.names[0], member }));
                }
                if (mask == 0) fatal("gc {s}: no members", .{fields.names[0]});
                try masks.append(arena, mask);
                break :blk masks.items.len - 1;
            };
            for (fields.names) |text| try names.append(arena, .{ .text = text, .kind = "category", .number = mask_number });
        }
    }

    // The scripts, by the order of their aliases.
    var script_names: std.ArrayList([]const u8) = .empty;
    {
        var lines = mem.splitScalar(u8, value_aliases, '\n');
        while (lines.next()) |raw| {
            const fields = try aliasFields(arena, raw, "sc") orelse continue;
            for (fields.names) |text| try names.append(arena, .{ .text = text, .kind = "script", .number = script_names.items.len / 2 });
            try script_names.append(arena, fields.names[0]);
            try script_names.append(arena, fields.names[1]);
        }
    }
    const script_count = script_names.items.len / 2;
    if (script_count > 255) fatal("{d} scripts", .{script_count});
    const unknown = scriptNumber(script_names.items, "Zzzz") orelse fatal("no script Zzzz", .{});
    const script_of = try arena.alloc(u16, 0x110000);
    @memset(script_of, @intCast(unknown));
    {
        var listing: foldgen.Listing = .of(script_text);
        while (try listing.next()) |line| {
            const number = scriptNumber(script_names.items, line.fields[0]) orelse fatal("Scripts.txt: no script {s}", .{line.fields[0]});
            @memset(script_of[line.first .. @as(usize, line.last) + 1], @intCast(number));
        }
    }

    // Script_Extensions: a list for every code point, numbered.
    var lists: std.ArrayList([]const u8) = .empty;
    for (0..script_count) |number| {
        const one = try arena.alloc(u8, 1);
        one[0] = @intCast(number);
        try lists.append(arena, one);
    }
    const list_of = try arena.alloc(u16, 0x110000);
    for (list_of, script_of) |*list, script| list.* = script;
    {
        var listing: foldgen.Listing = .of(extension_text);
        while (try listing.next()) |line| {
            var members: std.ArrayList(u8) = .empty;
            var words = mem.tokenizeScalar(u8, line.fields[0], ' ');
            while (words.next()) |word| {
                try members.append(arena, @intCast(scriptNumber(script_names.items, word) orelse fatal("ScriptExtensions.txt: no script {s}", .{word})));
            }
            mem.sort(u8, members.items, {}, std.sort.asc(u8));
            const number = for (lists.items, 0..) |known, at| {
                if (mem.eql(u8, known, members.items)) break at;
            } else blk: {
                try lists.append(arena, members.items);
                break :blk lists.items.len - 1;
            };
            @memset(list_of[line.first .. @as(usize, line.last) + 1], @intCast(number));
        }
    }
    if (lists.items.len >= 1 << 11) fatal("{d} script extension lists", .{lists.items.len});

    // The binary properties.
    var ranges_of: std.StringHashMapUnmanaged(std.ArrayList(Range)) = .empty;
    for (binary_files) |file| {
        const text = try read(arena, io, dir, file);
        var listing: foldgen.Listing = .of(text);
        while (try listing.next()) |line| {
            if (line.fields[1].len != 0) continue;
            const entry = try ranges_of.getOrPut(arena, line.fields[0]);
            if (!entry.found_existing) entry.value_ptr.* = .empty;
            try entry.value_ptr.append(arena, .{ .first = line.first, .last = line.last });
        }
    }
    var deltas: std.ArrayList(u8) = .empty;
    var index: std.ArrayList([2]u32) = .empty;
    var properties: std.ArrayList(Property) = .empty;
    for (binaries) |long| {
        const listed = ranges_of.get(long) orelse fatal("no binary property {s}", .{long});
        try properties.append(arena, try encoded(arena, &deltas, &index, try mergedRanges(arena, listed.items)));
    }
    {
        var lines = mem.splitScalar(u8, aliases, '\n');
        while (lines.next()) |raw| {
            const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
            if (line.len == 0) continue;
            var fields: std.ArrayList([]const u8) = .empty;
            var parts = mem.splitScalar(u8, line, ';');
            while (parts.next()) |part| try fields.append(arena, mem.trim(u8, part, " "));
            if (fields.items.len < 2) continue;
            const number = for (binaries, 0..) |long, at| {
                if (mem.eql(u8, long, fields.items[1])) break at;
            } else continue;
            for (fields.items) |text| {
                if (!alreadyNamed(names.items, text, "binary", number)) try names.append(arena, .{ .text = text, .kind = "binary", .number = number });
            }
        }
    }
    for (binaries, 0..) |long, number| {
        if (!alreadyNamed(names.items, long, "binary", number)) fatal("PropertyAliases.txt: no {s}", .{long});
    }
    for (own_binaries, binaries.len..) |text, number| try names.append(arena, .{ .text = text, .kind = "binary", .number = number });

    // The strings.
    var string_texts: [sequences.len]std.ArrayList(u8) = @splat(.empty);
    var string_counts: [sequences.len]usize = @splat(0);
    // The characters that are a member alone; the last for RGI_Emoji.
    var single_ranges: [sequences.len + 1]std.ArrayList(Range) = @splat(.empty);
    var strings_bytes: usize = 0;
    for ([_][]const u8{ "emoji-sequences.txt", "emoji-zwj-sequences.txt" }) |file| {
        const text = try read(arena, io, dir, file);
        var lines = mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw| {
            const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
            if (line.len == 0) continue;
            var fields = mem.splitScalar(u8, line, ';');
            const points = mem.trim(u8, fields.next() orelse continue, " ");
            const kind = mem.trim(u8, fields.next() orelse continue, " ");
            const number = for (sequences, 0..) |name, at| {
                if (mem.eql(u8, name, kind)) break at;
            } else fatal("{s}: no property {s}", .{ file, kind });
            const into = &string_texts[number];
            var codes: std.ArrayList(u21) = .empty;
            var words = mem.tokenizeScalar(u8, points, ' ');
            while (words.next()) |word| {
                if (mem.indexOf(u8, word, "..")) |dots| {
                    const range: Range = .{
                        .first = try std.fmt.parseInt(u21, word[0..dots], 16),
                        .last = try std.fmt.parseInt(u21, word[dots + 2 ..], 16),
                    };
                    if (codes.items.len != 0 or words.peek() != null) fatal("{s}: a range in a sequence", .{file});
                    try single_ranges[number].append(arena, range);
                    try single_ranges[sequences.len].append(arena, range);
                    break;
                }
                try codes.append(arena, try std.fmt.parseInt(u21, word, 16));
            }
            if (codes.items.len == 1) {
                const range: Range = .{ .first = codes.items[0], .last = codes.items[0] };
                try single_ranges[number].append(arena, range);
                try single_ranges[sequences.len].append(arena, range);
            } else if (codes.items.len > 1) {
                try appendLiteral(arena, into, codes.items);
                string_counts[number] += 1;
                for (codes.items) |code| strings_bytes += try std.unicode.utf8CodepointSequenceLength(code);
                strings_bytes += 1;
            }
        }
    }
    var singles: std.ArrayList(Property) = .empty;
    for (sequences, 0..) |name, number| {
        if (string_counts[number] == 0 and single_ranges[number].items.len == 0) fatal("nothing for {s}", .{name});
        try names.append(arena, .{ .text = name, .kind = "strings", .number = number });
    }
    for (&single_ranges) |*listed| try singles.append(arena, try encoded(arena, &deltas, &index, try mergedRanges(arena, listed.items)));
    try names.append(arena, .{ .text = "RGI_Emoji", .kind = "strings", .number = sequences.len });
    for (valued, 0..) |property_names, number| {
        for (property_names) |text| try names.append(arena, .{ .text = text, .kind = "property", .number = number });
    }

    // The case runs and the full folding.
    const folding = try read(arena, io, dir, "CaseFolding.txt");
    const special = try read(arena, io, dir, "SpecialCasing.txt");
    const fold_runs = try foldgen.runsOf(arena, try foldgen.foldings(arena, folding));
    const upper_runs = try foldgen.runsOf(arena, try canonicalUppers(arena, data, special));
    const full_folds = try fullFolds(arena, folding);

    // The file.
    const category_starts = try startsOf(arena, category_of, 8);
    const script_starts = try startsOf(arena, script_of, 8);
    const extension_starts = try startsOf(arena, list_of, 11);
    var strings_total: usize = 0;
    for (string_counts) |count| strings_total += count;

    var out: std.ArrayList(u8) = .empty;
    try out.print(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! The sets unicode.library hands out, from Unicode {s}: the
        \\//! general categories, the scripts and their extensions, the binary
        \\//! properties, the emoji sequences, their names, the case runs a set
        \\//! is folded by, and the full case folding. Written by tools/foldgen
        \\//! (`foldgen props`) from the files scripts/fetch-unicode.sh fetches;
        \\//! never edited by hand.
        \\//!
        \\//! {d} places a general category starts at, {d} masks; {d} scripts,
        \\//! {d} places one starts at; {d} lists of script extensions, {d} places
        \\//! one starts at; {d} binary properties in {d} bytes, {d} places to
        \\//! look up from; {d} strings in {d} bytes; {d} names; {d} folding runs,
        \\//! {d} upper case runs, {d} full foldings.
        \\
        \\/// The Unicode version the tables are from.
        \\pub const unicode_version = "{s}";
        \\
        \\/// How many general categories there are; category 0 is `Cn`.
        \\pub const categories = {d};
        \\
        \\/// How many scripts there are.
        \\pub const scripts = {d};
        \\
        \\/// The script of the code points Scripts.txt leaves out (`Zzzz`).
        \\pub const unknown_script = {d};
        \\
        \\/// How far apart the places a binary property's look-up starts from
        \\/// are, counted in the places it starts or stops holding.
        \\pub const index_step = {d};
        \\
        \\
    , .{
        version,           category_starts.len, masks.items.len,      script_count,
        script_starts.len, lists.items.len,     extension_starts.len, binaries.len,
        deltas.items.len,  index.items.len,     strings_total,        strings_bytes,
        names.items.len,   fold_runs.len,       upper_runs.len,       full_folds.len,
        version,           categories.len,      script_count,         unknown,
        index_step,
    });
    try writeU32s(arena, &out, "category_masks", "The categories a category's name stands for: bit n for category n.", masks.items);
    try writeU32s(arena, &out, "category_starts", "Where the general category changes: `code << 8 | category`, from 0 on.", category_starts);
    try writeU32s(arena, &out, "script_starts", "Where the script changes: `code << 8 | script`, from 0 on.", script_starts);
    try writeU32s(arena, &out, "extension_starts", "Where the script extensions change: `code << 11 | list`, from 0 on.", extension_starts);
    try out.appendSlice(arena, "/// The lists of script extensions, each sorted; list n < `scripts` is\n/// script n alone.\npub const extension_lists = [_][]const u8{\n");
    for (lists.items) |list| {
        if (list.len == 1) {
            try out.print(arena, "    &.{{{d}}},\n", .{list[0]});
            continue;
        }
        try out.appendSlice(arena, "    &.{");
        for (list, 0..) |script, at| try out.print(arena, "{s} {d}", .{ if (at == 0) "" else ",", script });
        try out.appendSlice(arena, " },\n");
    }
    try out.appendSlice(arena, "};\n\n");

    try out.appendSlice(arena, "/// The binary properties, numbered.\npub const Binary = enum(u8) {\n");
    for (binaries) |long| try out.print(arena, "    {s},\n", .{try snake(arena, long)});
    for (own_binaries) |text| try out.print(arena, "    {s},\n", .{try snake(arena, text)});
    try out.appendSlice(arena,
        \\};
        \\
        \\/// A binary property: its `boundaries` code points - where it starts
        \\/// holding, where it stops, in turn - from `deltas[first_delta]` on,
        \\/// each the LEB128 difference from the one before (from 0); and from
        \\/// `index[first_index]` on, every `index_step`th of them with the
        \\/// offset in `deltas` of the difference after it.
        \\pub const Property = struct {
        \\    first_delta: u32,
        \\    first_index: u32,
        \\    boundaries: u32,
        \\};
        \\
        \\/// The binary properties of `Binary` that have tables, by their numbers.
        \\pub const properties = [_]Property{
        \\
    );
    for (properties.items) |property| {
        try out.print(arena, "    .{{ .first_delta = {d}, .first_index = {d}, .boundaries = {d} }},\n", .{ property.first_delta, property.first_index, property.boundaries });
    }
    try out.appendSlice(arena, "};\n\n/// The single characters of each property of strings, numbered as\n/// `names` has them: those that are a member alone.\npub const single_strings = [_]Property{\n");
    for (singles.items) |property| {
        try out.print(arena, "    .{{ .first_delta = {d}, .first_index = {d}, .boundaries = {d} }},\n", .{ property.first_delta, property.first_index, property.boundaries });
    }
    try out.appendSlice(arena, "};\n\n");
    try writeBytes(arena, &out, "deltas", "The differences of every binary property, one after another.", deltas.items);
    try out.appendSlice(arena, "/// The places a look-up starts from: a code point where a property\n/// starts or stops holding, and the offset of the difference after it.\npub const index = [_][2]u32{\n");
    for (index.items) |entry| try out.print(arena, "    .{{ 0x{X:0>6}, {d} }},\n", .{ entry[0], entry[1] });
    try out.appendSlice(arena, "};\n\n");

    try out.appendSlice(arena, "/// The strings of two characters or more of each property of strings,\n/// numbered as `names` has them (`RGI_Emoji` is all of them): each in\n/// UTF-8, ended by a NUL.\npub const strings = [_][]const u8{\n");
    for (string_texts) |text| {
        if (text.items.len == 0) {
            try out.appendSlice(arena, "    \"\",\n");
            continue;
        }
        try out.print(arena, "    {s},\n", .{text.items});
    }
    try out.appendSlice(arena, "};\n\n");

    try out.appendSlice(arena,
        \\/// What a name stands for: a property with values (0 the general
        \\/// category, 1 the script, 2 the script extensions), a category's
        \\/// mask, a script, a binary property, or a property of strings (the
        \\/// last of them all the others).
        \\pub const Kind = enum(u8) { property, category, script, binary, strings };
        \\
        \\pub const Name = struct { text: []const u8, kind: Kind, number: u8 };
        \\
        \\/// Every name, long, short and alias.
        \\pub const names = [_]Name{
        \\
    );
    for (names.items) |name| {
        if (name.number > 255) fatal("{s}: number {d}", .{ name.text, name.number });
        try out.print(arena, "    .{{ .text = \"{s}\", .kind = .{s}, .number = {d} }},\n", .{ name.text, name.kind, name.number });
    }
    try out.appendSlice(arena, "};\n\n/// Code points `first`, `first + stride`, ... (`count` of them) each\n/// map to themselves plus `delta`.\n");
    try foldgen.writeRunType(arena, &out);
    try out.appendSlice(arena, "\n/// What a character folds to (simple folding).\n");
    try foldgen.writeRuns(arena, &out, "fold_runs", fold_runs);
    try out.appendSlice(arena, "\n/// The upper case a match that ignores case without Unicode's folding\n/// takes: the simple upper case where the full one is that character too,\n/// never from above ASCII into it.\n");
    try foldgen.writeRuns(arena, &out, "upper_runs", upper_runs);
    try out.appendSlice(arena,
        \\
        \\/// A character whose full folding is more than one character.
        \\pub const FullFold = struct { char: u21, length: u8, to: [3]u21 };
        \\
        \\/// The full foldings of more than one character, sorted.
        \\pub const full_folds = [_]FullFold{
        \\
    );
    for (full_folds) |entry| {
        try out.print(arena, "    .{{ .char = 0x{X:0>4}, .length = {d}, .to = .{{ 0x{X:0>4}, 0x{X:0>4}, 0x{X:0>4} }} }},\n", .{ entry.char, entry.length, entry.to[0], entry.to[1], entry.to[2] });
    }
    try out.appendSlice(arena, "};\n");
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = out_path, .data = out.items });
}

const Range = struct { first: u21, last: u21 };

const Property = struct { first_delta: usize, first_index: usize, boundaries: usize };

const FullFold = struct { char: u21, length: u8, to: [3]u21 };

fn read(arena: mem.Allocator, io: Io, dir: []const u8, name: []const u8) ![]const u8 {
    const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ dir, name });
    return Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(16 * 1024 * 1024));
}

fn categoryNumber(short: []const u8) ?usize {
    for (categories, 0..) |known, number| {
        if (mem.eql(u8, known, short)) return number;
    }
    return null;
}

/// A script's number by its short or long name; `pairs` holds both of
/// each, in turn.
fn scriptNumber(pairs: []const []const u8, name: []const u8) ?usize {
    for (pairs, 0..) |known, at| {
        if (mem.eql(u8, known, name)) return at / 2;
    }
    return null;
}

/// A PropertyValueAliases.txt line of `property`: its names (the short
/// one first), and the comment behind them.
fn aliasFields(arena: mem.Allocator, raw: []const u8, comptime property: []const u8) !?struct { names: []const []const u8, comment: []const u8 } {
    const hash = mem.indexOfScalar(u8, raw, '#');
    const line = mem.trim(u8, raw[0 .. hash orelse raw.len], " \t\r");
    if (line.len == 0) return null;
    var parts = mem.splitScalar(u8, line, ';');
    if (!mem.eql(u8, mem.trim(u8, parts.next().?, " "), property)) return null;
    var texts: std.ArrayList([]const u8) = .empty;
    while (parts.next()) |part| {
        const text = mem.trim(u8, part, " ");
        if (text.len != 0) try texts.append(arena, text);
    }
    if (texts.items.len < 2) fatal("PropertyValueAliases.txt: {s}", .{line});
    return .{ .names = texts.items, .comment = if (hash) |at| raw[at + 1 ..] else "" };
}

fn alreadyNamed(names: []const Name, text: []const u8, kind: []const u8, number: usize) bool {
    for (names) |name| {
        if (mem.eql(u8, name.text, text) and mem.eql(u8, name.kind, kind) and name.number == number) return true;
    }
    return false;
}

/// Every code point's general category, as `categories` numbers it.
fn categoriesOf(arena: mem.Allocator, data: []const u8) ![]u16 {
    const of = try arena.alloc(u16, 0x110000);
    @memset(of, 0);
    var lines = mem.splitScalar(u8, data, '\n');
    var first: ?u21 = null;
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next().?, 16);
        const name = fields.next() orelse continue;
        const short = fields.next() orelse continue;
        const number: u16 = @intCast(categoryNumber(short) orelse fatal("UnicodeData.txt: no category {s}", .{short}));
        if (mem.endsWith(u8, name, ", First>")) {
            first = code;
        } else if (mem.endsWith(u8, name, ", Last>")) {
            @memset(of[(first orelse fatal("{X}: a Last with no First", .{code})) .. @as(usize, code) + 1], number);
            first = null;
        } else {
            of[code] = number;
        }
    }
    return of;
}

/// Where the value changes, from code point 0 on: `code << shift | value`.
fn startsOf(arena: mem.Allocator, values: []const u16, comptime shift: u5) ![]u32 {
    var starts: std.ArrayList(u32) = .empty;
    for (values, 0..) |value, code| {
        if (value >= @as(u32, 1) << shift) fatal("{X}: value {d} too wide", .{ code, value });
        if (code == 0 or value != values[code - 1]) try starts.append(arena, @as(u32, @intCast(code)) << shift | value);
    }
    return starts.items;
}

/// Ranges sorted, the overlapping and adjacent ones made one.
fn mergedRanges(arena: mem.Allocator, listed: []const Range) ![]Range {
    const sorted = try arena.dupe(Range, listed);
    mem.sort(Range, sorted, {}, struct {
        fn lessThan(_: void, a: Range, b: Range) bool {
            return a.first < b.first;
        }
    }.lessThan);
    var merged: std.ArrayList(Range) = .empty;
    for (sorted) |range| {
        if (merged.items.len != 0 and @as(u32, range.first) <= @as(u32, merged.items[merged.items.len - 1].last) + 1) {
            const last = &merged.items[merged.items.len - 1].last;
            last.* = @max(last.*, range.last);
        } else {
            try merged.append(arena, range);
        }
    }
    return merged.items;
}

/// The ranges as a property: the places it starts and stops holding,
/// in `deltas`, and every `index_step`th of them in `index`.
fn encoded(arena: mem.Allocator, deltas: *std.ArrayList(u8), index: *std.ArrayList([2]u32), merged: []const Range) !Property {
    const property: Property = .{
        .first_delta = deltas.items.len,
        .first_index = index.items.len,
        .boundaries = merged.len * 2,
    };
    var previous: u32 = 0;
    var boundary: usize = 0;
    for (merged) |range| {
        for ([2]u32{ range.first, @as(u32, range.last) + 1 }) |place| {
            if (boundary % index_step == 0) try index.append(arena, .{ place, @intCast(deltas.items.len + leb128Length(place - previous)) });
            try appendLeb128(arena, deltas, place - previous);
            previous = place;
            boundary += 1;
        }
    }
    return property;
}

fn leb128Length(value: u32) usize {
    var length: usize = 1;
    var rest = value >> 7;
    while (rest != 0) : (rest >>= 7) length += 1;
    return length;
}

fn appendLeb128(arena: mem.Allocator, into: *std.ArrayList(u8), value: u32) !void {
    var rest = value;
    while (rest >= 0x80) : (rest >>= 7) try into.append(arena, @as(u8, @truncate(rest)) | 0x80);
    try into.append(arena, @intCast(rest));
}

/// A string literal's line for the code points, ended by a NUL: `"..."`,
/// joined to the next by `++`.
fn appendLiteral(arena: mem.Allocator, into: *std.ArrayList(u8), codes: []const u21) !void {
    if (into.items.len != 0) try into.appendSlice(arena, " ++\n        ");
    try into.append(arena, '"');
    for (codes) |code| try into.print(arena, "\\u{{{X}}}", .{code});
    try into.appendSlice(arena, "\\x00\"");
}

/// The upper case a match that ignores case without Unicode's folding
/// takes, where it is another character: the full upper case
/// (SpecialCasing.txt's unconditional mappings, else UnicodeData.txt's
/// simple one) when it is one character, and not from above ASCII into
/// it. Sorted.
fn canonicalUppers(arena: mem.Allocator, data: []const u8, special: []const u8) ![]Mapping {
    var full_length = try arena.alloc(u8, 0x110000);
    @memset(full_length, 0);
    var full_first = try arena.alloc(u21, 0x110000);
    var lines = mem.splitScalar(u8, special, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields: std.ArrayList([]const u8) = .empty;
        var parts = mem.splitScalar(u8, line, ';');
        while (parts.next()) |part| try fields.append(arena, mem.trim(u8, part, " "));
        if (fields.items.len < 4) continue;
        if (fields.items.len > 4 and fields.items[4].len != 0) continue; // a condition
        const code = try std.fmt.parseInt(u21, fields.items[0], 16);
        var words = mem.tokenizeScalar(u8, fields.items[3], ' ');
        var count: u8 = 0;
        while (words.next()) |word| : (count += 1) {
            if (count == 0) full_first[code] = try std.fmt.parseInt(u21, word, 16);
        }
        full_length[code] = count;
    }
    var mappings: std.ArrayList(Mapping) = .empty;
    var data_lines = mem.splitScalar(u8, data, '\n');
    var seen = try arena.alloc(bool, 0x110000);
    @memset(seen, false);
    while (data_lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next().?, 16);
        var field: usize = 1;
        var upper_text: []const u8 = "";
        while (fields.next()) |text| : (field += 1) {
            if (field == 12) upper_text = text;
        }
        seen[code] = true;
        var to: u21 = code;
        if (full_length[code] != 0) {
            if (full_length[code] != 1) continue;
            to = full_first[code];
        } else if (upper_text.len != 0) {
            to = try std.fmt.parseInt(u21, upper_text, 16);
        }
        if (to == code) continue;
        if (code >= 0x80 and to < 0x80) continue;
        try mappings.append(arena, .{ .from = code, .to = to });
    }
    for (full_length, 0..) |length, code| {
        if (length != 0 and !seen[code]) fatal("SpecialCasing.txt: {X} is not in UnicodeData.txt", .{code});
    }
    return mappings.items;
}

/// CaseFolding.txt's full foldings (F), sorted.
fn fullFolds(arena: mem.Allocator, folding: []const u8) ![]FullFold {
    var all: std.ArrayList(FullFold) = .empty;
    var lines = mem.splitScalar(u8, folding, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, mem.trim(u8, fields.next().?, " "), 16);
        const status = mem.trim(u8, fields.next() orelse continue, " ");
        if (!mem.eql(u8, status, "F")) continue;
        var entry: FullFold = .{ .char = code, .length = 0, .to = .{ 0, 0, 0 } };
        var words = mem.tokenizeScalar(u8, fields.next() orelse continue, ' ');
        while (words.next()) |word| : (entry.length += 1) {
            if (entry.length == 3) fatal("{X} folds to more than three", .{code});
            entry.to[entry.length] = try std.fmt.parseInt(u21, word, 16);
        }
        try all.append(arena, entry);
    }
    mem.sort(FullFold, all.items, {}, struct {
        fn lessThan(_: void, a: FullFold, b: FullFold) bool {
            return a.char < b.char;
        }
    }.lessThan);
    return all.items;
}

/// `Changes_When_Casefolded` as `changes_when_casefolded`.
fn snake(arena: mem.Allocator, long: []const u8) ![]const u8 {
    const text = try arena.alloc(u8, long.len);
    for (long, text) |from, *to| to.* = std.ascii.toLower(from);
    return text;
}

fn writeU32s(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, doc: []const u8, values: []const u32) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_]u32{{\n", .{ doc, name });
    for (values, 0..) |value, at| {
        if (at % 8 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>8},", .{value});
        if (at % 8 == 7 or at + 1 == values.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n");
}

fn writeBytes(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, doc: []const u8, values: []const u8) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_]u8{{\n", .{ doc, name });
    for (values, 0..) |value, at| {
        if (at % 16 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>2},", .{value});
        if (at % 16 == 15 or at + 1 == values.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n");
}
