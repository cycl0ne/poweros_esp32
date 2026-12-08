// SPDX-License-Identifier: MPL-2.0
//! foldgen: the system's character tables from the Unicode Character
//! Database, which scripts/fetch-unicode.sh fetches into
//! toolchain/unicode/<version>. Run by hand; the tables it writes are
//! committed, and the build never runs it.
//!
//!   foldgen posfs <CaseFolding.txt> <out.zig>
//!   foldgen case <CaseFolding.txt> <UnicodeData.txt> <out.zig>
//!   foldgen base <CaseFolding.txt> <UnicodeData.txt> <out.zig>
//!   foldgen width <UnicodeData.txt> <EastAsianWidth.txt> <out.zig>
//!   foldgen class <CaseFolding.txt> <UnicodeData.txt> <class.zig> <out.zig>
//!   foldgen script <Scripts.txt> <PropertyValueAliases.txt> <out.zig>
//!   foldgen compose <UnicodeData.txt> <CompositionExclusions.txt> <out.zig>
//!   foldgen cluster <GraphemeBreakProperty.txt> <emoji-data.txt> <DerivedCoreProperties.txt> <out.zig>
//!   foldgen emoji <emoji-data.txt> <emoji-variation-sequences.txt> <emoji.zig> <out.zig>
//!   foldgen collate <allkeys.txt> <out.zig>
//!   foldgen kana <allkeys.txt> <out.zig>
//!   foldgen joining <ArabicShaping.txt> <UnicodeData.txt> <types.zig> <forms.zig>
//!   foldgen bidi <DerivedBidiClass.txt> <BidiBrackets.txt> <out.zig>
//!   foldgen mirror <BidiMirroring.txt> <out.zig>
//!   foldgen linebreak <LineBreak.txt> <UnicodeData.txt> <EastAsianWidth.txt> <emoji-data.txt> <line_class.zig> <out.zig>
//!   foldgen word <WordBreakProperty.txt> <emoji-data.txt> <word_property.zig> <out.zig>
//!   foldgen props <unicode-dir> <out.zig>
//!   foldgen forms <unicode-dir> <out.zig>
//!
//! `posfs` writes posfs's case fold table (sdk/libs/dos/posfs/fold1.zig):
//! simple case folding, the file's C and S lines, one code point to one,
//! without the full (F) and the Turkic (T) ones. It is part of posfs's
//! format - a name's hash is the hash of its folded form - so a table once
//! written is never written again: a later Unicode version becomes a table
//! of its own (`fold2.zig`), and a directory says which it was made with.
//!
//! `case` writes the system's case tables
//! (src/rom/libs/unicode/tables/case_table.zig), which
//! unicode.library's case calls and every name compare use: the same
//! simple folding, and the simple upper and lower case -
//! UnicodeData.txt's thirteenth and fourteenth fields. These follow the
//! Unicode version the system is at, and are written again for a new
//! one.
//!
//! `base` writes the base letters
//! (src/rom/libs/unicode/tables/base_table.zig): for each Latin, Greek
//! and Cyrillic letter of the BMP that is another letter with marks,
//! that letter - `Ā` is `A`, `ἀ` is `α` - which a font that lacks the
//! one draws instead. The base is the first code point of a canonical
//! decomposition; a letter with none whose name is another letter's
//! name followed by " WITH ..." (`Ħ`, `ł`, `Ґ`) has that letter. One
//! step only: `Ǻ` is `Å`, whose base is `A`. The version is
//! CaseFolding.txt's, as `case` takes it.
//!
//! `width` writes how many cells of a console a character takes
//! (src/rom/libs/unicode/tables/width_table.zig): none for the marks
//! written on the character before (general categories Mn and Me), the
//! format characters (Cf) but the soft hyphen, and the Hangul vowels
//! and finals that join the syllable before them (U+1160 to U+11FF,
//! U+D7B0 to U+D7FF); two for what EastAsianWidth.txt calls wide (W) or
//! full width (F), emoji among them; one for the rest. Both lists are
//! ranges, sorted, a character of no width taken out of the wide ones.
//! The version is EastAsianWidth.txt's.
//!
//! `class` writes what each character is
//! (src/rom/libs/unicode/tables/class_table.zig, the classes in
//! sdk/libs/unicode/class.zig), by its general category in
//! UnicodeData.txt, a range's First and Last lines taken for every code
//! point between: a letter of either case or neither, a digit, a mark,
//! a number, punctuation - opening, a dash, or other -, a symbol, a
//! space, a line or paragraph separator, a control, a format character,
//! one for private use, or none at all. The table is where the class
//! changes, each entry a code point and the class from it on - a
//! stretch of capitals each followed by its small letter (`Ā ā Ă ă
//! ...`) one entry of its own kind. The version is CaseFolding.txt's,
//! as `case` takes it.
//!
//! `script` writes the script each character is written in
//! (src/rom/libs/unicode/chars/_script_table.zig), which unicode.library's
//! `CharScript` answers and truetypeshaping.library splits a text by:
//! Scripts.txt's Script property, each script named by the four letters
//! of ISO 15924 that PropertyValueAliases.txt's `sc` lines give it. The
//! scripts are numbered in the order of those letters, behind `Zyyy`
//! (what every script uses), `Zinh` (the marks that take their letter's
//! script) and `Zzzz` (none known). The table is where the script
//! changes, as `class`'s is. A code point Scripts.txt leaves out - the
//! private use areas among them - is `Zzzz`. The version is
//! Scripts.txt's.
//!
//! `compose` writes the pairs graphics.library puts together when no
//! font draws them apart
//! (src/rom/libs/unicode/tables/compose_table.zig), which
//! unicode.library's `ComposeChars` answers on the ESP32s: the pairs
//! two characters are put together by, from UnicodeData.txt's canonical
//! decompositions - a pair is left out where CompositionExclusions.txt
//! names its character, or where the character or the first of its two
//! has a combining class, so that putting together never changes the
//! order a text's marks are read in - cut to those whose two characters
//! and the one they make are all in the BMP: a letter and a mark as the
//! letter with the mark, a kana and its voicing mark. Two columns,
//! sorted by the pair. It stops where the data are not what the code is
//! written for: a character with a combining class that is no mark, a
//! decomposition of more than two, or a character that is more than
//! four once every part is taken apart. The version is
//! CompositionExclusions.txt's.
//!
//! `cluster` writes what each character is to the clusters of a text
//! (src/rom/libs/unicode/tables/cluster_table.zig), which
//! unicode.library's `ClusterEnd` cuts a text by - a letter with its
//! marks, a syllable of Hangul, a conjunct, an emoji of several
//! characters. A character has one part: its Grapheme_Cluster_Break in
//! GraphemeBreakProperty.txt; a character with none that emoji-data.txt
//! lists as Extended_Pictographic is a pictograph; and
//! DerivedCoreProperties.txt's Indic_Conjunct_Break makes a character
//! with none a consonant, a mark the linker of a conjunct, a letter
//! with none a linker that stands on its own, or a mark one that may
//! stand inside a conjunct - which nearly every mark may. The table is
//! where the part changes, as `class`'s is, the Hangul syllables - one
//! of a lead and a vowel, then 27 with a trail - an entry of their own
//! kind. It stops where the three files are not what the rules are
//! written for: a pictograph or a consonant with a break property, a
//! linker that is neither a mark nor a letter with none. The version is
//! GraphemeBreakProperty.txt's.
//!
//! `emoji` writes how each character stands to the emoji
//! (src/rom/libs/unicode/tables/emoji_table.zig, the kinds in
//! sdk/libs/unicode/emoji.zig), which unicode.library's `CharEmoji`
//! answers: none of them, one drawn as text until a selector asks for
//! its picture (emoji-data.txt's Emoji without Emoji_Presentation), one
//! drawn as a picture (Emoji_Presentation), either of the two that
//! takes a skin tone behind it (Emoji_Modifier_Base), or a skin tone
//! (Emoji_Modifier) - and whether a selector may stand behind it, which
//! is so for the characters emoji-variation-sequences.txt lists. The
//! table is where either changes, as `class`'s is. It stops where a
//! skin tone, or a character that takes one, is no emoji, where a
//! character with a selector is none, and where an emoji drawn as text
//! takes no selector, which would leave its picture unreachable. The
//! version is the emoji version the first file says it is used with.
//!
//! `collate` writes the order locale.library sorts the Devanagari block
//! in (src/disk/libs/locale/compare/_devanagari.zig), from the Default
//! Unicode Collation Element Table, allkeys.txt: each character of
//! U+0900 to U+097F whose first collation element has a primary weight
//! gets the place of that weight among the block's, from 1, characters
//! of one weight - a letter and the same letter with a nukta - one
//! place. A character has none where the weight is 0 (the nukta, the
//! accents, the candrabindu, the anusvara and the visarga, which the
//! table tells apart only among what is otherwise the same), where the
//! element is a variable one (punctuation), and where the weight is a
//! digit's - one of U+0030 to U+0039 has it too. It stops where a
//! character's later elements have a primary weight, or where a line
//! starting in the block is more than one character. The version is
//! allkeys.txt's.
//!
//! `kana` writes the order locale.library sorts the kana in
//! (src/disk/libs/locale/compare/_kana.zig), from the same table and in
//! the same way, for U+3040 to U+30FF - hiragana and katakana - and
//! U+FF66 to U+FF9F, the halfwidth katakana, as one set of places: the
//! hiragana, the katakana and the halfwidth katakana of one sound have
//! one weight, the small letter and the voiced one their letter's. A
//! character of two letters (`ゟ`, `ヿ`) has its first letter's place.
//!
//! `joining` writes how each character joins its neighbours
//! (src/rom/libs/unicode/chars/_joining_table.zig), which
//! unicode.library's `CharJoining` answers and truetypeshaping.library
//! gives the letters of Arabic and the other scripts whose letters join
//! their forms by: ArabicShaping.txt's
//! Joining_Type - joining on both sides, on the right (to the
//! character before it), on the left (to the one after), causing the
//! characters round it to join, transparent, or none - and the two
//! Joining_Groups of Syriac whose letters take forms of their own,
//! Alaph and Dalath Rish, each a type of its own. A character the
//! file leaves out is transparent where UnicodeData.txt gives it the
//! general category Mn, Me or Cf, and joins none otherwise. The table is
//! where the type changes, as `class`'s is. The version is
//! ArabicShaping.txt's.
//!
//! A second file (src/disk/libs/truetypeshaping/shape/_forms_table.zig)
//! gets the forms Unicode encodes Arabic's letters in
//! where they join, by which the shaping draws a text in a font that has
//! glyphs for those characters and no joining forms of its own: from
//! UnicodeData.txt's decompositions tagged `<initial>`, `<medial>`,
//! `<final>` and `<isolated>`, the character of each form of a letter,
//! and of the ligatures of those forms the ones named in
//! `chosen_ligatures` - three of them at code points of the private use
//! area, which UnicodeData.txt has no line for and `private_ligatures`
//! writes as it would. A ligature is written as the forms it is made
//! of: the first letter in its initial form, or its medial one in a
//! final ligature; the last in its final form, or its medial one in an
//! initial ligature; any between in its medial one. A ligature of two
//! marks (written in visual order, after a space) is the marks
//! themselves, in the order they are read.
//!
//! `bidi` writes what the bidirectional algorithm reads
//! (src/rom/libs/unicode/chars/_bidi_table.zig), which unicode.library's
//! `CharBidi` and `BracketPair` answer: each
//! character's Bidi_Class from DerivedBidiClass.txt - its @missing
//! lines first, in their order, for the code points no line names, then
//! its lines - where the class changes, as `class`'s table is; the
//! paired brackets of BidiBrackets.txt, each opening one with its
//! closing one. The version is DerivedBidiClass.txt's, and
//! BidiBrackets.txt must be of it.
//!
//! `mirror` writes the character each mirrored one is drawn as in a
//! text read from right to left
//! (src/rom/libs/unicode/tables/mirror_table.zig), BidiMirroring.txt's
//! pairs, which unicode.library's `MirrorChar` answers - asked by
//! truetypeshaping.library's shaping and by graphics.library for a font
//! that shapes nothing.
//!
//! `vertical` writes how each character is set in a column of vertical
//! text (src/rom/libs/unicode/chars/_orientation_table.zig), which
//! unicode.library's `CharOrientation` answers (UAX #50):
//! VerticalOrientation.txt's Vertical_Orientation - turned with the line
//! (R), upright (U), or the font's form for columns where it has one,
//! else turned or upright (Tr, Tu) - its @missing lines first, in their
//! order, for the code points no line names, then its lines. The table
//! is where the value changes, as `class`'s is. The version is
//! VerticalOrientation.txt's.
//!
//! `linebreak` writes what each character is to the breaking of lines
//! (src/rom/libs/unicode/tables/linebreak_table.zig, the classes in
//! sdk/libs/unicode/line_class.zig), which unicode.library's
//! `NextLineBreak` finds the places a line may break at by (UAX #14):
//! LineBreak.txt's Line_Break, each code point it lists no line for
//! `XX`; and what the rules read besides. A character of a South East
//! Asian script that UnicodeData.txt makes a mark (Mn, Mc) is a
//! combining mark, as the rules' LB1 resolves it; a quotation mark is
//! an initial or a final one where its general category is Pi or Pf, a
//! class of its own each; EastAsianWidth.txt's wide, full width and
//! half width (F, W, H) are a bit beside the class, and so is a
//! pictograph of emoji-data.txt where UnicodeData.txt has no character
//! yet. The table is where that value changes, as `class`'s is, the
//! Hangul syllables - one `H2`, then 27 `H3` - an entry of their own
//! kind. It stops where the files are not what the rules are written
//! for: a reserved pictograph that is neither an ideograph nor
//! unlisted, a syllable out of its order. The version is
//! LineBreak.txt's, and EastAsianWidth.txt must be of it.
//!
//! `props` writes the sets unicode.library hands out
//! (src/rom/libs/unicode/sets/_set_table.zig), and `forms` what it takes
//! characters apart and puts them together by
//! (src/rom/libs/unicode/normal/_normal_table.zig), each from the
//! directory of the files: props.zig and forms.zig say what they read.
//!
//! A case table is runs: code points one or two apart that all move by the same
//! amount (A-Z by +32; Ā, Ă, Ą... by +1 every second one), each run packed
//! into a u64 and found by a binary search - 219 runs for Unicode 18's 1533
//! foldings.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;
const props = @import("props.zig");
const normal_forms = @import("forms.zig");

pub const Mapping = struct { from: u21, to: u21 };
pub const Run = struct { first: u21, count: u8, stride: u2, delta: i32 };

pub fn fatal(comptime fmt: []const u8, args: anytype) noreturn {
    std.debug.print("foldgen: " ++ fmt ++ "\n", args);
    std.process.exit(1);
}

const usage = "usage: foldgen joining <ArabicShaping.txt> <UnicodeData.txt> <types.zig> <forms.zig> | foldgen bidi <DerivedBidiClass.txt> <BidiBrackets.txt> <out.zig> | foldgen mirror <BidiMirroring.txt> <out.zig> | foldgen vertical <VerticalOrientation.txt> <out.zig> | foldgen linebreak <LineBreak.txt> <UnicodeData.txt> <EastAsianWidth.txt> <emoji-data.txt> <line_class.zig> <out.zig> | foldgen posfs <CaseFolding.txt> <out.zig> | foldgen base <CaseFolding.txt> <UnicodeData.txt> <out.zig> | foldgen case <CaseFolding.txt> <UnicodeData.txt> <SpecialCasing.txt> <DerivedCoreProperties.txt> <out.zig> | foldgen width <UnicodeData.txt> <EastAsianWidth.txt> <out.zig> | foldgen word <WordBreakProperty.txt> <emoji-data.txt> <word_property.zig> <out.zig> | foldgen class <CaseFolding.txt> <UnicodeData.txt> <class.zig> <out.zig> | foldgen script <Scripts.txt> <PropertyValueAliases.txt> <out.zig> | foldgen compose <UnicodeData.txt> <CompositionExclusions.txt> <out.zig> | foldgen cluster <GraphemeBreakProperty.txt> <emoji-data.txt> <DerivedCoreProperties.txt> <out.zig> | foldgen emoji <emoji-data.txt> <emoji-variation-sequences.txt> <emoji.zig> <out.zig> | foldgen collate|kana <allkeys.txt> <out.zig> | foldgen props <unicode-dir> <out.zig> | foldgen forms <unicode-dir> <out.zig>";

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2) fatal(usage, .{});
    const cwd = Io.Dir.cwd();
    const limit: Io.Limit = .limited(8 * 1024 * 1024);
    var out: std.ArrayList(u8) = .empty;

    if (mem.eql(u8, args[1], "forms")) {
        if (args.len != 4) fatal(usage, .{});
        return normal_forms.write(arena, io, args[2], args[3]);
    }

    if (mem.eql(u8, args[1], "props")) {
        if (args.len != 4) fatal(usage, .{});
        return props.write(arena, io, args[2], args[3]);
    }

    if (mem.eql(u8, args[1], "posfs")) {
        if (args.len != 4) fatal(usage, .{});
        const folding = try cwd.readFileAlloc(io, args[2], arena, limit);
        const version = try versionOf(folding, args[2]);
        const mappings = try foldings(arena, folding);
        const runs = try runsOf(arena, mappings);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! posfs's case fold 1: Unicode {s} simple case folding (the C and S
            \\//! lines of CaseFolding.txt), as runs of code points that fold by the
            \\//! same amount. Written by tools/foldgen and frozen: it is part of the
            \\//! format, and a later table is a file of its own.
            \\//!
            \\//! {d} mappings in {d} runs, sorted by their first code point.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// Code points `first`, `first + stride`, ... (`count` of them) each
            \\/// fold to themselves plus `delta`.
            \\
        , .{ version, mappings.len, runs.len, version });
        try writeRunType(arena, &out);
        try out.appendSlice(arena, "\n");
        try writeRuns(arena, &out, "runs", runs);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "case")) {
        if (args.len != 7) fatal(usage, .{});
        const folding = try cwd.readFileAlloc(io, args[2], arena, limit);
        const data = try cwd.readFileAlloc(io, args[3], arena, limit);
        const special_text = try cwd.readFileAlloc(io, args[4], arena, limit);
        const derived = try cwd.readFileAlloc(io, args[5], arena, limit);
        const version = try versionOf(folding, args[2]);
        const special_version = try versionNamed(special_text, "# SpecialCasing-", args[4]);
        if (!mem.eql(u8, version, special_version)) fatal("CaseFolding.txt is of Unicode {s}, SpecialCasing.txt of {s}", .{ version, special_version });
        const fold = try foldings(arena, folding);
        const upper = try caseMappings(arena, data, 12);
        const lower = try caseMappings(arena, data, 13);
        const title = try titleMappings(arena, data);
        const special = try specialCasings(arena, special_text);
        const cased = try propertyRanges(arena, derived, "Cased");
        const ignorable = try propertyRanges(arena, derived, "Case_Ignorable");
        const fold_runs = try runsOf(arena, fold);
        const upper_runs = try runsOf(arena, upper);
        const lower_runs = try runsOf(arena, lower);
        const title_runs = try runsOf(arena, title);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The system's case tables, from Unicode {s}: simple case folding (the
            \\//! C and S lines of CaseFolding.txt) and simple upper and lower case
            \\//! (UnicodeData.txt's thirteenth and fourteenth fields), each as runs
            \\//! of code points that move by the same amount, sorted by their first
            \\//! code point; the title case where it is not the upper case (the
            \\//! fifteenth field), as runs too. Then the full case: the mappings of
            \\//! SpecialCasing.txt that hold whatever the language and the text
            \\//! round a character - one character to as many as three -, sorted,
            \\//! and the one sigma its Final_Sigma lowers at the end of a word; and
            \\//! what decides that end, the characters that are cased and those
            \\//! passed over between them (DerivedCoreProperties.txt's Cased and
            \\//! Case_Ignorable), each as sorted ranges. Written by tools/foldgen
            \\//! (`foldgen case`) from the files scripts/fetch-unicode.sh fetches;
            \\//! never edited by hand.
            \\//!
            \\//! Folding: {d} mappings in {d} runs. Upper case: {d} in {d}. Lower
            \\//! case: {d} in {d}. Title case: {d} in {d}. Full mappings: {d}.
            \\//! Cased: {d} ranges; case-ignorable: {d}.
            \\
            \\/// The Unicode version the tables are from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// Code points `first`, `first + stride`, ... (`count` of them) each
            \\/// map to themselves plus `delta`.
            \\
        , .{ version, fold.len, fold_runs.len, upper.len, upper_runs.len, lower.len, lower_runs.len, title.len, title_runs.len, special.full.len, cased.len, ignorable.len, version });
        try writeRunType(arena, &out);
        try out.appendSlice(arena, "\n/// What a character folds to, for comparing without regard to case.\n");
        try writeRuns(arena, &out, "fold", fold_runs);
        try out.appendSlice(arena, "\n/// A character's upper case.\n");
        try writeRuns(arena, &out, "upper", upper_runs);
        try out.appendSlice(arena, "\n/// A character's lower case.\n");
        try writeRuns(arena, &out, "lower", lower_runs);
        try out.appendSlice(arena, "\n/// A character's title case, where it is not its upper case: a letter\n/// that is two letters (`ǅ`), a Georgian one that keeps its small form.\n");
        try writeRuns(arena, &out, "title", title_runs);
        try out.appendSlice(arena,
            \\
            \\/// What a character maps to in full: one to three characters, the
            \\/// places behind the last 0.
            \\pub const Full = packed struct(u64) {
            \\    first: u21,
            \\    second: u21 = 0,
            \\    third: u21 = 0,
            \\    reserved: u1 = 0,
            \\};
            \\
            \\/// A character's full lower, title and upper case.
            \\pub const Special = struct {
            \\    char: u21,
            \\    lower: Full,
            \\    title: Full,
            \\    upper: Full,
            \\};
            \\
            \\/// The full mappings that hold in every language, by `char`.
            \\pub const special = [_]Special{
            \\
        );
        for (special.full) |entry| {
            try out.print(arena, "    .{{ .char = 0x{X:0>4}, .lower = ", .{entry.char});
            try writeFull(arena, &out, entry.lower);
            try out.appendSlice(arena, ", .title = ");
            try writeFull(arena, &out, entry.title);
            try out.appendSlice(arena, ", .upper = ");
            try writeFull(arena, &out, entry.upper);
            try out.print(arena, " }}, // {s}\n", .{entry.name});
        }
        try out.print(arena,
            \\}};
            \\
            \\/// The capital sigma, and the small final sigma it is lowered to at the
            \\/// end of a word (Final_Sigma).
            \\pub const final_sigma = [2]u21{{ 0x{X:0>4}, 0x{X:0>4} }};
            \\
            \\
        , .{ special.final_sigma.from, special.final_sigma.to });
        try writeRanges(arena, &out, "The characters that are cased: of upper, lower or title case.", "cased", cased);
        try out.appendSlice(arena, "\n");
        try writeRanges(arena, &out, "The characters passed over between cased ones: marks, format\n/// characters, modifiers, the apostrophe and the full stop.", "case_ignorable", ignorable);
        try cwd.writeFile(io, .{ .sub_path = args[6], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "base")) {
        if (args.len != 5) fatal(usage, .{});
        const folding = try cwd.readFileAlloc(io, args[2], arena, limit);
        const data = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionOf(folding, args[2]);
        const bases = try baseLetters(arena, data);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The base letters, from Unicode {s}: each Latin, Greek and Cyrillic
            \\//! letter of the BMP that is another letter with marks, and that
            \\//! letter - the first code point of its canonical decomposition, or for
            \\//! a letter with none, the letter its name is followed by " WITH ...".
            \\//! One step: a letter with two marks has the letter with the first.
            \\//! Written by tools/foldgen (`foldgen base`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! {d} letters, sorted; `bases[i]` is the base of `letters[i]`.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\
        , .{ version, bases.len, version });
        try writeColumn(arena, &out, "The letters with marks, sorted.", "letters", bases, .from);
        try out.appendSlice(arena, "\n");
        try writeColumn(arena, &out, "The letter each is written on.", "bases", bases, .to);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "width")) {
        if (args.len != 5) fatal(usage, .{});
        const data = try cwd.readFileAlloc(io, args[2], arena, limit);
        const widths = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(widths, "# EastAsianWidth-", args[3]);
        const zero = try zeroWidth(arena, data);
        const wide = try doubleWidth(arena, widths, zero);
        const full = try fullWidthMappings(arena, data);
        const full_runs = try runsOf(arena, full);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The cells of a console a character takes, from Unicode {s}: none for
            \\//! the marks written on the character before (Mn, Me), the format
            \\//! characters (Cf) but the soft hyphen, and the Hangul vowels and
            \\//! finals that join the syllable before them; two for what
            \\//! EastAsianWidth.txt calls wide or full width, emoji among them; one
            \\//! for the rest. And a character's full-width form, as CSS's
            \\//! `text-transform: full-width` takes it from UnicodeData.txt's
            \\//! decompositions: the character whose `<wide>` decomposition it is,
            \\//! or what its own `<narrow>` one names. Written by tools/foldgen
            \\//! (`foldgen width`) from the files scripts/fetch-unicode.sh fetches;
            \\//! never edited by hand.
            \\//!
            \\//! {d} ranges of no width, {d} of two cells, each `.{{ first, last }}`,
            \\//! sorted. Full-width forms: {d} in {d} runs.
            \\
            \\/// The Unicode version the tables are from.
            \\pub const unicode_version = "{s}";
            \\
            \\
        , .{ version, zero.len, wide.len, full.len, full_runs.len, version });
        try writeRanges(arena, &out, "The characters that take no cell.", "zero", zero);
        try out.appendSlice(arena, "\n");
        try writeRanges(arena, &out, "The characters that take two cells.", "wide", wide);
        try out.appendSlice(arena, "\n/// Code points `first`, `first + stride`, ... (`count` of them) each\n/// map to themselves plus `delta`.\n");
        try writeRunType(arena, &out);
        try out.appendSlice(arena, "\n/// A character's full-width form.\n");
        try writeRuns(arena, &out, "full_width", full_runs);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "class")) {
        if (args.len != 6) fatal(usage, .{});
        const folding = try cwd.readFileAlloc(io, args[2], arena, limit);
        const data = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionOf(folding, args[2]);
        const classes = try classesOf(arena, data);
        const starts = try startsOf(arena, classes);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What a character is to unicode.library's `CharClass`, from Unicode
            \\//! {s}: its general category in UnicodeData.txt, as one of the
            \\//! classes below. Written by tools/foldgen (`foldgen class`) from the
            \\//! files scripts/fetch-unicode.sh fetches; never edited by hand.
            \\
            \\/// What a character is, by its general category.
            \\pub const Class = enum(u8) {{
            \\    /// No character (Cn), or half of a UTF-16 pair (Cs).
            \\    unassigned = 0,
            \\    /// A control (Cc): 0 to 31, 127 and 128 to 159.
            \\    control = 1,
            \\    /// A format character (Cf): the soft hyphen, the joiners, the marks
            \\    /// of writing direction.
            \\    format = 2,
            \\    /// For private use (Co).
            \\    private = 3,
            \\    /// A capital letter (Lu).
            \\    upper = 4,
            \\    /// A small letter (Ll).
            \\    lower = 5,
            \\    /// A capital followed by a small letter in one character (Lt): `ǅ`.
            \\    title = 6,
            \\    /// A letter of neither case (Lm, Lo): `ª`, the kana, the CJK
            \\    /// ideographs.
            \\    letter = 7,
            \\    /// A mark written on the character before (Mn, Mc, Me).
            \\    mark = 8,
            \\    /// A decimal digit of any script (Nd).
            \\    digit = 9,
            \\    /// Any other number (Nl, No): `²`, `½`, `Ⅻ`.
            \\    number = 10,
            \\    /// Punctuation but the opening ones and the dashes (Pc, Pe, Pi,
            \\    /// Pf, Po): `.`, `)`, `»`.
            \\    punctuation = 11,
            \\    /// A symbol (Sm, Sc, Sk, So): `+`, `€`, `©`, the emoji.
            \\    symbol = 12,
            \\    /// A space (Zs), the one that does not break among them.
            \\    space = 13,
            \\    /// A line or paragraph separator (Zl, Zp).
            \\    separator = 14,
            \\    /// A dash (Pd): `-`, `–`, `〜`.
            \\    dash = 16,
            \\    /// An opening punctuation (Ps): `(`, `[`, `„`, `「`.
            \\    open = 17,
            \\}};
            \\
        , .{version});
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        out.clearRetainingCapacity();
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What each character is, from Unicode {s}: its general category in
            \\//! UnicodeData.txt, as one of the classes of `sdk.unicode.Class`.
            \\//! Written by tools/foldgen (`foldgen class`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the class changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, its class in the low byte, the
            \\//! class good up to the next entry's code point. An entry of class
            \\//! `pairs` starts a stretch of capitals each followed by its small
            \\//! letter: from its code point on, every second character a capital,
            \\//! the ones between small letters. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The class of an entry that starts capitals and small letters by
            \\/// turns.
            \\pub const pairs: u8 = 15;
            \\
            \\
        , .{ version, starts.len, version });
        try writeStarts(arena, &out, "Where the class changes: `code << 8 | class`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[5], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "cluster")) {
        if (args.len != 6) fatal(usage, .{});
        const breaks = try cwd.readFileAlloc(io, args[2], arena, limit);
        const emoji = try cwd.readFileAlloc(io, args[3], arena, limit);
        const derived = try cwd.readFileAlloc(io, args[4], arena, limit);
        const version = try versionNamed(breaks, "# GraphemeBreakProperty-", args[2]);
        const parts = try clusterParts(arena, breaks, emoji, derived);
        const starts = try partStarts(arena, parts);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What each character is to the clusters of a text, from Unicode
            \\//! {s}: its Grapheme_Cluster_Break, with the pictographs of
            \\//! emoji-data.txt and the consonants, linkers and marks of
            \\//! DerivedCoreProperties.txt's Indic_Conjunct_Break as parts of their
            \\//! own. Written by tools/foldgen (`foldgen cluster`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the part changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, its part in the low byte, the
            \\//! part good up to the next entry's code point. An entry of part
            \\//! `syllables` starts the Hangul syllables: from its code point on,
            \\//! every 28th character a syllable of a lead and a vowel, the 27
            \\//! behind each with a trail as well. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// What a character is in a cluster.
            \\pub const Part = enum(u8) {{
            \\    /// A character that starts a cluster and takes what joins it.
            \\    other = 0,
            \\    /// The carriage return, one cluster with a line feed behind it.
            \\    cr = 1,
            \\    /// The line feed.
            \\    lf = 2,
            \\    /// A control, a separator of lines or paragraphs, a format
            \\    /// character that joins nothing: a cluster by itself.
            \\    control = 3,
            \\    /// A character that goes on the cluster before and may not
            \\    /// stand inside a conjunct: the zero width non-joiner.
            \\    extend = 4,
            \\    /// A mark on the character before, and whatever else goes on
            \\    /// a cluster - a variation selector, an emoji's skin tone, a
            \\    /// tag. A conjunct may hold it: a nukta.
            \\    conjunct_extend = 5,
            \\    /// The mark that joins two consonants to a conjunct: a virama.
            \\    linker = 6,
            \\    /// The zero width joiner.
            \\    joiner = 7,
            \\    /// A regional indicator: two of them are a flag.
            \\    regional = 8,
            \\    /// A sign that goes before the character behind it.
            \\    prepend = 9,
            \\    /// A mark that takes room of its own behind its letter: a
            \\    /// vowel sign.
            \\    spacing = 10,
            \\    /// A Hangul lead.
            \\    lead = 11,
            \\    /// A Hangul vowel.
            \\    vowel = 12,
            \\    /// A Hangul trail.
            \\    trail = 13,
            \\    /// A Hangul syllable of a lead and a vowel.
            \\    syllable = 14,
            \\    /// A Hangul syllable of a lead, a vowel and a trail.
            \\    syllable_trail = 15,
            \\    /// A pictograph: an emoji, or a place kept for one.
            \\    pictographic = 16,
            \\    /// A consonant that a linker joins to the next.
            \\    consonant = 17,
            \\    /// A letter that joins the consonant after it to a conjunct, as a
            \\    /// linker does, and stands on its own before: a Vedic sign
            \\    /// written before a consonant.
            \\    linking_letter = 18,
            \\}};
            \\
            \\/// The part of the entry that starts the Hangul syllables.
            \\pub const syllables: u8 = 19;
            \\
            \\
        , .{ version, starts.len, version });
        try writeStarts(arena, &out, "Where the part changes: `code << 8 | part`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[5], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "word")) {
        if (args.len != 6) fatal(usage, .{});
        const breaks = try cwd.readFileAlloc(io, args[2], arena, limit);
        const emoji = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(breaks, "# WordBreakProperty-", args[2]);
        const values = try wordValues(arena, breaks, emoji);
        const starts = try valueStarts(arena, values);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What a character is to the words of a text, from Unicode {s}: its
            \\//! Word_Break (WordBreakProperty.txt, UAX #29) - what a `WordBreaker`
            \\//! keeps of the characters it has read. Written by tools/foldgen
            \\//! (`foldgen word`) from the files scripts/fetch-unicode.sh fetches;
            \\//! never edited by hand.
            \\
            \\/// A character's Word_Break.
            \\pub const WordProperty = enum(u5) {{
            \\
        , .{version});
        for (word_properties, 0..) |property, number| try out.print(arena, "    /// {s}\n    {s} = {d},\n", .{ property.doc, property.ident, number });
        try out.appendSlice(arena, "};\n");
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        out.clearRetainingCapacity();
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What each character is to the words of a text, from Unicode {s}:
            \\//! its Word_Break (WordBreakProperty.txt, UAX #29), and whether
            \\//! emoji-data.txt makes it a pictograph, which a zero width joiner
            \\//! keeps with the one before. Written by tools/foldgen
            \\//! (`foldgen word`) from the files scripts/fetch-unicode.sh fetches;
            \\//! never edited by hand.
            \\//!
            \\//! `starts` is where the value changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, the value in the low byte -
            \\//! the property (`sdk.unicode.WordProperty`) in its low five bits,
            \\//! `pictographic` the top one -, the value good up to the next entry's
            \\//! code point. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The bit of a value that says the character is a pictograph
            \\/// (Extended_Pictographic).
            \\pub const pictographic: u8 = 0x{X:0>2};
            \\
            \\
        , .{ version, starts.len, version, word_pictographic });
        try writeStarts(arena, &out, "Where the value changes: `code << 8 | value`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[5], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "emoji")) {
        if (args.len != 6) fatal(usage, .{});
        const emoji = try cwd.readFileAlloc(io, args[2], arena, limit);
        const selectors = try cwd.readFileAlloc(io, args[3], arena, limit);
        const named = try emojiVersion(emoji, args[2]);
        const version = named[0 .. mem.indexOfScalar(u8, named, ' ') orelse named.len];
        const kinds = try emojiKinds(arena, emoji, selectors);
        const starts = try kindStarts(arena, kinds);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! How a character stands to the emoji, as unicode.library's
            \\//! `CharEmoji` answers, from emoji-data.txt as it is used with Emoji
            \\//! {s}. Written by tools/foldgen (`foldgen emoji`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\
            \\/// How a character stands to the emoji.
            \\pub const Emoji = enum(u8) {{
            \\    /// No emoji.
            \\    none = 0,
            \\    /// An emoji drawn as text - a heart, a digit, which a keycap is
            \\    /// made of - until U+FE0F behind it asks for its picture.
            \\    text = 1,
            \\    /// An emoji drawn as a picture, until U+FE0E behind it asks for
            \\    /// its text form.
            \\    picture = 2,
            \\    /// As `text`, and a skin tone may stand behind it.
            \\    toned_text = 3,
            \\    /// As `picture`, and a skin tone may stand behind it.
            \\    toned_picture = 4,
            \\    /// A skin tone: by itself a picture, behind a character that
            \\    /// takes one a part of that one's.
            \\    tone = 5,
            \\}};
            \\
        , .{version});
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        out.clearRetainingCapacity();
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! How each character stands to the emoji, from emoji-data.txt as it
            \\//! is used with Emoji {s}: its Emoji, Emoji_Presentation,
            \\//! Emoji_Modifier_Base and Emoji_Modifier, and from
            \\//! emoji-variation-sequences.txt whether a selector may stand behind
            \\//! it. Written by tools/foldgen (`foldgen emoji`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the kind changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, in the low byte its kind
            \\//! (`sdk.unicode.Emoji`) and, added to it, `selected` for a character
            \\//! a selector may stand behind; both good up to the next entry's code
            \\//! point. {d} entries.
            \\
            \\/// The emoji version the table is from.
            \\pub const emoji_version = "{s}";
            \\
            \\/// In an entry's low byte beside the kind: U+FE0E, which asks for the
            \\/// text, or U+FE0F, which asks for the picture, may stand behind the
            \\/// character. Behind any other a selector changes nothing.
            \\pub const selected = 0x{X};
            \\
            \\
        , .{ version, starts.len, version, emoji_selected });
        try writeStarts(arena, &out, "Where the kind or `selected` changes: `code << 8 | kind | selected`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[5], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "collate")) {
        if (args.len != 4) fatal(usage, .{});
        const keys = try cwd.readFileAlloc(io, args[2], arena, limit);
        const version = try versionNamed(keys, "# allkeys-", args[2]);
        const order = try blockOrder(keys, &.{.{ .first = collate_first, .last = collate_last }}, false);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The order of the Devanagari block, U+{X:0>4} to U+{X:0>4}, from the
            \\//! Default Unicode Collation Element Table of Unicode {s}: the place
            \\//! of each character's primary weight among the block's. Written by
            \\//! tools/foldgen (`foldgen collate`) from allkeys.txt, and written
            \\//! again for a new version of Unicode.
            \\//!
            \\//! A character without a place is one the table gives no primary
            \\//! weight - the nukta, the accents, the candrabindu, the anusvara,
            \\//! the visarga - a digit, or punctuation. A letter and the same
            \\//! letter with a nukta have one place.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The first character of the block.
            \\pub const first: u32 = 0x{X:0>4};
            \\
            \\/// How many places there are.
            \\pub const count: u8 = {d};
            \\
            \\/// The place of each character from `first` on, from 1; 0 for one
            \\/// that has none.
            \\pub const places = [_]u8{{
            \\
        , .{ collate_first, collate_last, version, version, collate_first, order.count });
        try writePlaces(arena, &out, order.places[0 .. collate_last - collate_first + 1]);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "kana")) {
        if (args.len != 4) fatal(usage, .{});
        const keys = try cwd.readFileAlloc(io, args[2], arena, limit);
        const version = try versionNamed(keys, "# allkeys-", args[2]);
        const order = try blockOrder(keys, &kana_ranges, true);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The order of the kana - hiragana and katakana, U+{X:0>4} to
            \\//! U+{X:0>4}, and the halfwidth katakana, U+{X:0>4} to U+{X:0>4} -
            \\//! from the Default Unicode Collation Element Table of Unicode
            \\//! {s}: the place of each character's primary weight among
            \\//! theirs. Written by tools/foldgen (`foldgen kana`) from
            \\//! allkeys.txt, and written again for a new version of Unicode.
            \\//!
            \\//! The hiragana, the katakana and the halfwidth katakana of one
            \\//! sound have one place, and so have a small letter and a voiced
            \\//! one with their letter; a character of two letters has its
            \\//! first one's. A character without a place is one the table
            \\//! gives no primary weight - the voiced marks - or punctuation.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The first character of hiragana and katakana.
            \\pub const first: u32 = 0x{X:0>4};
            \\
            \\/// The first character of the halfwidth katakana.
            \\pub const half_first: u32 = 0x{X:0>4};
            \\
            \\/// How many places there are.
            \\pub const count: u8 = {d};
            \\
            \\/// The place of each character from `first` on, from 1; 0 for one
            \\/// that has none.
            \\pub const places = [_]u8{{
            \\
        , .{ kana_ranges[0].first, kana_ranges[0].last, kana_ranges[1].first, kana_ranges[1].last, version, version, kana_ranges[0].first, kana_ranges[1].first, order.count });
        const full = kana_ranges[0].last - kana_ranges[0].first + 1;
        const half = kana_ranges[1].last - kana_ranges[1].first + 1;
        try writePlaces(arena, &out, order.places[0..full]);
        try out.appendSlice(arena,
            \\
            \\/// The place of each character from `half_first` on, as `places`.
            \\pub const half_places = [_]u8{
            \\
        );
        try writePlaces(arena, &out, order.places[full .. full + half]);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "joining")) {
        if (args.len != 6) fatal(usage, .{});
        const shaping = try cwd.readFileAlloc(io, args[2], arena, limit);
        const data = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(shaping, "# ArabicShaping-", args[2]);
        const types = try joiningOf(arena, shaping, data);
        const starts = try kindStarts(arena, types);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! How each character joins its neighbours, from Unicode {s}: the
            \\//! Joining_Type of ArabicShaping.txt, a character it leaves out
            \\//! transparent where UnicodeData.txt makes it a mark (Mn, Me) or a
            \\//! format character (Cf), and joining none otherwise. Written by
            \\//! tools/foldgen (`foldgen joining`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the type changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, the type in the low byte, the
            \\//! type good up to the next entry's code point. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The types: joining none; joining the character before it (on the
            \\/// right, in the scripts read from right to left); joining the one
            \\/// after it; joining both; making the ones round it join, without
            \\/// forms of its own; and passed over, a mark on a letter.
            \\pub const none: u8 = {d};
            \\pub const right: u8 = {d};
            \\pub const left: u8 = {d};
            \\pub const dual: u8 = {d};
            \\pub const causing: u8 = {d};
            \\pub const transparent: u8 = {d};
            \\
            \\/// Syriac's letters that join on the right and take forms of their
            \\/// own by what comes before them: Alaph, and Dalath and Rish.
            \\pub const alaph: u8 = {d};
            \\pub const dalath_rish: u8 = {d};
            \\
            \\
        , .{ version, starts.len, version, join_none, join_right, join_left, join_dual, join_causing, join_transparent, join_alaph, join_dalath_rish });
        try writeStarts(arena, &out, "Where the type changes: `code << 8 | type`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        out.clearRetainingCapacity();
        const presentation = try presentationOf(arena, data);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The forms Unicode encodes Arabic's letters in where they join, and
            \\//! the ligatures of them a text is drawn with, from Unicode {s}'s
            \\//! UnicodeData.txt and the ones fonts made of presentation forms
            \\//! have in the private use area: what the shaping draws a text with
            \\//! in a font that has no joining forms of its own. Written by
            \\//! tools/foldgen (`foldgen joining`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The forms Unicode encodes Arabic's letters in where they join
            \\/// (UnicodeData.txt's presentation forms): for each letter from
            \\/// `forms_first` on, the character of its initial, medial, final and
            \\/// isolated form, 0 for a form it has none of.
            \\pub const forms_first: u32 = 0x{X:0>4};
            \\pub const forms = [_][4]u16{{
            \\
        , .{ version, version, presentation.first });
        for (presentation.forms, 0..) |row, at| {
            if (at % 2 == 0) try out.appendSlice(arena, "   ");
            try out.print(arena, " .{{ 0x{X:0>4}, 0x{X:0>4}, 0x{X:0>4}, 0x{X:0>4} }},", .{ row[0], row[1], row[2], row[3] });
            if (at % 2 == 1 or at + 1 == presentation.forms.len) try out.appendSlice(arena, "\n");
        }
        try out.appendSlice(arena,
            \\};
            \\
            \\/// A ligature of presentation forms: the characters it is made of,
            \\/// in the order they are read, 0 behind the last; and its own.
            \\pub const Ligature = struct { parts: [3]u16, ligature: u16 };
            \\
            \\
        );
        try writeLigatures(arena, &out, "of_three", "The ligatures of three letters' forms, by their first part.", presentation.of_three);
        try writeLigatures(arena, &out, "of_two", "The ligatures of two letters' forms, by their first part.", presentation.of_two);
        try writeLigatures(arena, &out, "of_marks", "The ligatures of two marks, by their first.", presentation.of_marks);
        try cwd.writeFile(io, .{ .sub_path = args[5], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "linebreak")) {
        if (args.len != 8) fatal(usage, .{});
        const breaks = try cwd.readFileAlloc(io, args[2], arena, limit);
        const data = try cwd.readFileAlloc(io, args[3], arena, limit);
        const widths = try cwd.readFileAlloc(io, args[4], arena, limit);
        const emoji = try cwd.readFileAlloc(io, args[5], arena, limit);
        const version = try versionNamed(breaks, "# LineBreak-", args[2]);
        const width_version = try versionNamed(widths, "# EastAsianWidth-", args[4]);
        if (!mem.eql(u8, version, width_version)) fatal("LineBreak.txt is of Unicode {s}, EastAsianWidth.txt of {s}", .{ version, width_version });
        const values = try lineValues(arena, breaks, data, widths, emoji);
        const starts = try lineStarts(arena, values);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What a character is to the breaking of lines, from Unicode {s}:
            \\//! its Line_Break (LineBreak.txt, UAX #14) by the short names the rules
            \\//! write, a quotation mark split by its general category - what a
            \\//! `LineBreaker` keeps of the characters it has read. Written by
            \\//! tools/foldgen (`foldgen linebreak`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\
            \\/// A character's class for breaking lines: Line_Break's values by
            \\/// their short names, a quotation mark split by its general category.
            \\pub const LineClass = enum(u6) {{
            \\
        , .{version});
        for (line_classes, 0..) |class, number| try out.print(arena, "    /// {s}\n    {s} = {d},\n", .{ class.doc, class.name, number });
        try out.appendSlice(arena, "};\n");
        try cwd.writeFile(io, .{ .sub_path = args[6], .data = out.items });
        out.clearRetainingCapacity();
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What each character is to the breaking of lines, from Unicode
            \\//! {s}: its Line_Break (LineBreak.txt, UAX #14), and what the rules
            \\//! read besides - a mark of a South East Asian script (general
            \\//! category Mn or Mc) a combining mark, as the rules' LB1 resolves
            \\//! it; a quotation mark an initial or a final one by its general
            \\//! category (Pi, Pf); whether EastAsianWidth.txt makes it wide, full
            \\//! width or half width; whether it is a pictograph emoji-data.txt
            \\//! keeps a place for that UnicodeData.txt has no character at yet.
            \\//! Written by tools/foldgen (`foldgen linebreak`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the value changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, the value in the low byte -
            \\//! the class (`sdk.unicode.LineClass`) in its low six bits,
            \\//! `east_asian` and `reserved_pictograph` above them -, the value good
            \\//! up to the next entry's code point. An entry of class `syllables`
            \\//! starts the Hangul syllables: from its code point on, every 28th
            \\//! character `h2`, the 27 behind each `h3`. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The bit of a value that says the character is wide, full width or
            \\/// half width (East_Asian_Width F, W or H).
            \\pub const east_asian: u8 = 0x{X:0>2};
            \\/// The bit of a value that says the code point is a pictograph's
            \\/// place with no character yet (Extended_Pictographic and Cn).
            \\pub const reserved_pictograph: u8 = 0x{X:0>2};
            \\/// The class of the entry that starts the Hangul syllables.
            \\pub const syllables: u8 = {d};
            \\
            \\
        , .{ version, starts.len, version, line_east_asian, line_reserved_pictograph, line_syllables });
        try writeStarts(arena, &out, "Where the value changes: `code << 8 | value`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[7], .data = out.items });
        return;
    }

    if (mem.eql(u8, args[1], "bidi")) {
        if (args.len != 5) fatal(usage, .{});
        const derived = try cwd.readFileAlloc(io, args[2], arena, limit);
        const bracket_lines = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(derived, "# DerivedBidiClass-", args[2]);
        const bracket_version = try versionNamed(bracket_lines, "# BidiBrackets-", args[3]);
        if (!mem.eql(u8, version, bracket_version)) {
            fatal("the two files are of Unicode {s} and {s}", .{ version, bracket_version });
        }
        const classes = try bidiClassesOf(arena, derived);
        const starts = try kindStarts(arena, classes);
        const brackets = try pairsOf(arena, bracket_lines, true);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! What the bidirectional algorithm reads, from Unicode {s}: each
            \\//! character's Bidi_Class (DerivedBidiClass.txt) and the paired
            \\//! brackets (BidiBrackets.txt). The character each mirrored one is
            \\//! drawn as is `MirrorChar`'s. Written by
            \\//! tools/foldgen (`foldgen bidi`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the class changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, the class in the low byte, the
            \\//! class good up to the next entry's code point. {d} entries.
            \\//!
            \\//! `brackets` is each opening bracket shifted up by 21 with its
            \\//! closing one in the low bits, sorted. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The classes, by the short names Unicode gives them.
            \\
        , .{ version, starts.len, brackets.len, version });
        for (bidi_classes, 0..) |class, number| try out.print(arena, "pub const {s}: u8 = {d};\n", .{ class.short, number });
        try out.appendSlice(arena, "\n");
        try writeStarts(arena, &out, "Where the class changes: `code << 8 | class`, sorted.", starts);
        try writePairs(arena, &out, "The paired brackets: `opening << 21 | closing`, sorted.", "brackets", brackets);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "mirror")) {
        if (args.len != 4) fatal(usage, .{});
        const mirror_lines = try cwd.readFileAlloc(io, args[2], arena, limit);
        const version = try versionNamed(mirror_lines, "# BidiMirroring-", args[2]);
        const mirrors = try pairsOf(arena, mirror_lines, false);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The character each mirrored one is drawn as in a text read from
            \\//! right to left, from Unicode {s}'s BidiMirroring.txt: a bracket as
            \\//! the one that faces the other way, `<` as `>`, `«` as `»`. Written
            \\//! by tools/foldgen (`foldgen mirror`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `mirrors` is each mirrored character shifted up by 21 with the one
            \\//! it is drawn as in the low bits, sorted. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
        , .{ version, mirrors.len, version });
        try writePairs(arena, &out, "The mirrored characters: `char << 21 | mirror`, sorted.", "mirrors", mirrors);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "vertical")) {
        if (args.len != 4) fatal(usage, .{});
        const listing = try cwd.readFileAlloc(io, args[2], arena, limit);
        const version = try versionNamed(listing, "# VerticalOrientation-", args[2]);
        const orientations = try orientationsOf(arena, listing);
        const starts = try kindStarts(arena, orientations);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! How each character is set in a column of vertical text, from
            \\//! Unicode {s}'s VerticalOrientation.txt (UAX #50): turned a quarter
            \\//! with the line, upright, or in the font's form for columns where it
            \\//! has one, else turned or upright. Written by tools/foldgen
            \\//! (`foldgen vertical`) from the files scripts/fetch-unicode.sh
            \\//! fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the orientation changes, sorted: each entry the
            \\//! code point it starts at shifted up by 8, in the low byte the
            \\//! orientation - `rotated` 0, `upright` 1, `transformed_rotated` 2,
            \\//! `transformed_upright` 3, as `sdk.unicode.VerticalOrientation` numbers
            \\//! them -, good up to the next entry's code point. {d} entries.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\
        , .{ version, starts.len, version });
        try writeStarts(arena, &out, "Where the orientation changes: `code << 8 | orientation`, sorted.", starts);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "script")) {
        if (args.len != 5) fatal(usage, .{});
        const listing = try cwd.readFileAlloc(io, args[2], arena, limit);
        const aliases = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(listing, "# Scripts-", args[2]);
        const scripts = try scriptsOf(arena, listing, aliases);
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The script each character is written in, from Unicode {s}: the
            \\//! Script property of Scripts.txt, each script named by the four
            \\//! letters of ISO 15924 that PropertyValueAliases.txt gives it.
            \\//! Written by tools/foldgen (`foldgen script`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! `starts` is where the script changes, sorted: each entry the code
            \\//! point it starts at shifted up by 8, the script's number in the low
            \\//! byte, the script good up to the next entry's code point. A code
            \\//! point Unicode gives no script - the private use areas, and what
            \\//! is not assigned yet - is `Zzzz`. {d} entries.
            \\//!
            \\//! `codes` is the scripts' four letters, a script's at its number,
            \\//! {d} of them. The first three are no writing system's: `Zyyy` is
            \\//! what every script uses (digits, punctuation, spaces), `Zinh` the
            \\//! marks that take the script of the letter they sit on, `Zzzz` a
            \\//! code point of no script known.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The number of what every script uses, of the marks that take
            \\/// their letter's script, and of a code point of none known.
            \\pub const common: u8 = 0;
            \\pub const inherited: u8 = 1;
            \\pub const unknown: u8 = 2;
            \\
            \\
        , .{ version, scripts.starts.len, scripts.codes.len, version });
        try writeCodes(arena, &out, scripts.codes);
        try out.appendSlice(arena, "\n");
        try writeStarts(arena, &out, "Where the script changes: `code << 8 | number`, sorted.", scripts.starts);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "compose")) {
        if (args.len != 5) fatal(usage, .{});
        const data = try cwd.readFileAlloc(io, args[2], arena, limit);
        const exclusions = try cwd.readFileAlloc(io, args[3], arena, limit);
        const version = try versionNamed(exclusions, "# CompositionExclusions-", args[3]);
        const normal = try normalOf(arena, data, exclusions);
        // `joined` is sorted by the two already; the ones past the BMP
        // are passed over.
        var pairs: std.ArrayList(u32) = .empty;
        var wholes: std.ArrayList(u16) = .empty;
        for (normal.joined) |place| {
            const part = normal.parts[place];
            const whole = std.math.cast(u16, part >> 42) orelse continue;
            const first = std.math.cast(u16, (part >> 21) & 0x1F_FFFF) orelse continue;
            const second = std.math.cast(u16, part & 0x1F_FFFF) orelse continue;
            try pairs.append(arena, @as(u32, first) << 16 | second);
            try wholes.append(arena, whole);
        }
        try out.print(arena,
            \\// SPDX-License-Identifier: MIT
            \\//! The characters two others are put together as, from Unicode
            \\//! {s}: the canonical decompositions of UnicodeData.txt into two
            \\//! characters that CompositionExclusions.txt does not keep from being
            \\//! put together, where the two and the one they make are in the BMP.
            \\//! Written by tools/foldgen (`foldgen compose`) from the files
            \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
            \\//!
            \\//! {d} pairs, sorted; `wholes[i]` is what `pairs[i]` makes.
            \\
            \\/// The Unicode version the table is from.
            \\pub const unicode_version = "{s}";
            \\
            \\/// The pairs, `first << 16 | second`, sorted.
            \\pub const pairs = [_]u32{{
            \\
        , .{ version, pairs.items.len, version });
        for (pairs.items, 0..) |pair, at| {
            if (at % 8 == 0) try out.appendSlice(arena, "   ");
            try out.print(arena, " 0x{X:0>8},", .{pair});
            if (at % 8 == 7 or at + 1 == pairs.items.len) try out.appendSlice(arena, "\n");
        }
        try out.appendSlice(arena, "};\n\n/// What each pair makes.\npub const wholes = [_]u16{\n");
        for (wholes.items, 0..) |whole, at| {
            if (at % 12 == 0) try out.appendSlice(arena, "   ");
            try out.print(arena, " 0x{X:0>4},", .{whole});
            if (at % 12 == 11 or at + 1 == wholes.items.len) try out.appendSlice(arena, "\n");
        }
        try out.appendSlice(arena, "};\n");
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }
    fatal(usage, .{});
}

/// The classes `linebreak` writes, in their order: Line_Break's values
/// by their short names, then the two quotation marks of a general
/// category of their own.
const line_classes = [_]struct { short: []const u8, name: []const u8, doc: []const u8 }{
    .{ .short = "BK", .name = "bk", .doc = "A break after it whatever follows: the form feed, the vertical tab,\n    /// the line and paragraph separators." },
    .{ .short = "CR", .name = "cr", .doc = "The carriage return." },
    .{ .short = "LF", .name = "lf", .doc = "The line feed." },
    .{ .short = "NL", .name = "nl", .doc = "The next line, U+0085." },
    .{ .short = "CM", .name = "cm", .doc = "A mark, or a control, that goes with the character before it." },
    .{ .short = "ZWJ", .name = "zwj", .doc = "The zero width joiner." },
    .{ .short = "SP", .name = "sp", .doc = "The space." },
    .{ .short = "ZW", .name = "zw", .doc = "The zero width space: a line may break after it." },
    .{ .short = "WJ", .name = "wj", .doc = "The word joiner and the zero width no-break space: no break on\n    /// either side." },
    .{ .short = "GL", .name = "gl", .doc = "Glue - the no-break spaces, the non-breaking hyphen: no break on\n    /// either side." },
    .{ .short = "AI", .name = "ai", .doc = "Of a width that depends on the text: alphabetic unless it is East\n    /// Asian." },
    .{ .short = "AK", .name = "ak", .doc = "A letter of a Brahmic script that is broken between syllables." },
    .{ .short = "AL", .name = "al", .doc = "A letter, or a symbol of no other class." },
    .{ .short = "AP", .name = "ap", .doc = "A sign written before the letter of a syllable." },
    .{ .short = "AS", .name = "as", .doc = "A letter that starts a syllable on its own." },
    .{ .short = "B2", .name = "b2", .doc = "The em dash: no break between two." },
    .{ .short = "BA", .name = "ba", .doc = "A line may break after it: a space of a set width, a dash, a mark\n    /// between words." },
    .{ .short = "BB", .name = "bb", .doc = "A line may break before it: an accent written apart, a dictionary's\n    /// mark." },
    .{ .short = "CB", .name = "cb", .doc = "Breaks by what stands round it: the object replacement character." },
    .{ .short = "CJ", .name = "cj", .doc = "A small kana, the prolonged sound mark: kept off the start of a line\n    /// when breaking strictly, an ideograph otherwise." },
    .{ .short = "CL", .name = "cl", .doc = "A closing punctuation: `}`, `」`." },
    .{ .short = "CP", .name = "cp", .doc = "A closing parenthesis: `)`, `]`." },
    .{ .short = "EB", .name = "eb", .doc = "An emoji that takes a skin tone." },
    .{ .short = "EM", .name = "em", .doc = "A skin tone." },
    .{ .short = "EX", .name = "ex", .doc = "An exclamation or a question mark." },
    .{ .short = "H2", .name = "h2", .doc = "A Hangul syllable of a lead and a vowel." },
    .{ .short = "H3", .name = "h3", .doc = "A Hangul syllable of a lead, a vowel and a trail." },
    .{ .short = "HH", .name = "hh", .doc = "A hyphen that is never a minus: a line may break after it, and a\n    /// word that starts with it keeps it - the hyphen, the soft hyphen, the\n    /// maqaf, a script's own hyphen." },
    .{ .short = "HL", .name = "hl", .doc = "A Hebrew letter." },
    .{ .short = "HY", .name = "hy", .doc = "The hyphen-minus." },
    .{ .short = "ID", .name = "id", .doc = "An ideograph, a kana, an emoji: a line may break before and after\n    /// each." },
    .{ .short = "IN", .name = "in", .doc = "The leaders and the ellipsis: no break between them." },
    .{ .short = "IS", .name = "is", .doc = "A separator between digits: `.`, `,`, `:`." },
    .{ .short = "JL", .name = "jl", .doc = "A Hangul lead." },
    .{ .short = "JT", .name = "jt", .doc = "A Hangul trail." },
    .{ .short = "JV", .name = "jv", .doc = "A Hangul vowel." },
    .{ .short = "NS", .name = "ns", .doc = "Kept off the start of a line: iteration marks, the small kana of\n    /// some scripts." },
    .{ .short = "NU", .name = "nu", .doc = "A digit." },
    .{ .short = "OP", .name = "op", .doc = "An opening punctuation: `(`, `[`, `{`." },
    .{ .short = "PO", .name = "po", .doc = "Written after a number: `%`, `°`, `¢`." },
    .{ .short = "PR", .name = "pr", .doc = "Written before a number: `$`, `£`, `+`." },
    .{ .short = "QU", .name = "qu", .doc = "A quotation mark neither initial nor final: `\"`, `'`." },
    .{ .short = "RI", .name = "ri", .doc = "A regional indicator: two of them are a flag." },
    .{ .short = "SA", .name = "sa", .doc = "A letter of a South East Asian script - Thai, Lao, Khmer, Myanmar -,\n    /// broken between the words a dictionary finds." },
    .{ .short = "SG", .name = "sg", .doc = "A surrogate." },
    .{ .short = "SY", .name = "sy", .doc = "The solidus: a line may break after it, not before." },
    .{ .short = "VF", .name = "vf", .doc = "A virama that ends a syllable." },
    .{ .short = "VI", .name = "vi", .doc = "A virama that joins two letters." },
    .{ .short = "XX", .name = "xx", .doc = "No character, or one for private use." },
    .{ .short = "QU_Pi", .name = "qu_pi", .doc = "An initial quotation mark: `“`, `‘`, `«`." },
    .{ .short = "QU_Pf", .name = "qu_pf", .doc = "A final quotation mark: `”`, `’`, `»`." },
};

/// The bits of a value beside its class, and the class of the entry that
/// starts the Hangul syllables.
const line_class_mask: u8 = 0x3F;
const line_east_asian: u8 = 0x40;
const line_reserved_pictograph: u8 = 0x80;
const line_syllables: u8 = 63;

fn lineClassNumber(short: []const u8) u8 {
    for (line_classes, 0..) |class, number| {
        if (mem.eql(u8, class.short, short)) return @intCast(number);
    }
    fatal("unknown Line_Break {s}", .{short});
}

/// What `lineValues` needs of a general category.
const Category = enum(u8) { unassigned, mark, initial_quote, final_quote, other };

/// Every code point's general category as `lineValues` needs it, a
/// range's First and Last lines filling the code points between them;
/// `unassigned` for those UnicodeData.txt leaves out.
fn categoriesOf(arena: mem.Allocator, data: []const u8) ![]Category {
    const categories = try arena.alloc(Category, 0x110000);
    @memset(categories, .unassigned);
    var first: ?u21 = null;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        const name = fields.next() orelse continue;
        const general = fields.next() orelse continue;
        const category: Category = if (mem.eql(u8, general, "Mn") or mem.eql(u8, general, "Mc"))
            .mark
        else if (mem.eql(u8, general, "Pi"))
            .initial_quote
        else if (mem.eql(u8, general, "Pf"))
            .final_quote
        else
            .other;
        if (mem.endsWith(u8, name, ", First>")) {
            first = code;
            continue;
        }
        if (mem.endsWith(u8, name, ", Last>")) {
            const from = first orelse fatal("a Last line without its First: {X}", .{code});
            @memset(categories[from .. @as(usize, code) + 1], category);
            first = null;
            continue;
        }
        categories[code] = category;
    }
    return categories;
}

/// Every code point's value for breaking lines: its class, with the bits
/// `line_east_asian` and `line_reserved_pictograph`.
fn lineValues(arena: mem.Allocator, breaks: []const u8, data: []const u8, widths: []const u8, emoji: []const u8) ![]u8 {
    const values = try arena.alloc(u8, 0x110000);
    @memset(values, lineClassNumber("XX"));
    var listing: Listing = .of(breaks);
    while (try listing.next()) |line| {
        @memset(values[line.first .. @as(usize, line.last) + 1], lineClassNumber(line.fields[0]));
    }
    const categories = try categoriesOf(arena, data);
    const sa = lineClassNumber("SA");
    const qu = lineClassNumber("QU");
    for (values, categories) |*value, category| {
        if (value.* == sa and category == .mark) value.* = lineClassNumber("CM");
        if (value.* == qu and category == .initial_quote) value.* = lineClassNumber("QU_Pi");
        if (value.* == qu and category == .final_quote) value.* = lineClassNumber("QU_Pf");
    }
    listing = .of(widths);
    while (try listing.next()) |line| {
        const width = line.fields[0];
        if (!mem.eql(u8, width, "F") and !mem.eql(u8, width, "W") and !mem.eql(u8, width, "H")) continue;
        for (values[line.first .. @as(usize, line.last) + 1]) |*value| value.* |= line_east_asian;
    }
    listing = .of(emoji);
    const id = lineClassNumber("ID");
    const xx = lineClassNumber("XX");
    while (try listing.next()) |line| {
        if (!mem.eql(u8, line.fields[0], "Extended_Pictographic")) continue;
        for (values[line.first .. @as(usize, line.last) + 1], line.first..) |*value, code| {
            if (categories[code] != .unassigned) continue;
            const class = value.* & line_class_mask;
            if (class != id and class != xx) fatal("the reserved pictograph {X} is of a class", .{code});
            value.* |= line_reserved_pictograph;
        }
    }
    return values;
}

/// Where the value changes, as `code << 8 | value`: the Hangul syllables,
/// one `H2` and then 27 `H3`, over and over, one `line_syllables` entry.
fn lineStarts(arena: mem.Allocator, values: []const u8) ![]u32 {
    const lv = lineClassNumber("H2") | line_east_asian;
    const lvt = lineClassNumber("H3") | line_east_asian;
    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < values.len) {
        const here = values[code];
        if (here == lv) {
            try starts.append(arena, @as(u32, @intCast(code)) << 8 | line_syllables | line_east_asian);
            while (code < values.len and values[code] == lv) {
                for (values[code + 1 ..][0..27], code + 1..) |value, behind| {
                    if (value != lvt) fatal("the Hangul syllable {X} is no H3", .{behind});
                }
                code += 28;
            }
            continue;
        }
        if (here & line_class_mask == lvt & line_class_mask) fatal("the H3 {X} follows no H2", .{code});
        if (here & line_class_mask == lv & line_class_mask) fatal("the H2 {X} is not wide", .{code});
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < values.len and values[code] == here) code += 1;
    }
    return starts.items;
}

/// What `normal` writes.
pub const Normal = struct {
    starts: []u32,
    parts: []u64,
    joined: []u16,
};

const class_mark: u8 = 8;

/// How many characters `code` is once every part is taken apart.
fn fullLength(parts: []const u64, code: u32) usize {
    for (parts) |part| {
        if (part >> 42 != code) continue;
        const first: u32 = @intCast((part >> 21) & 0x1F_FFFF);
        const second: u32 = @intCast(part & 0x1F_FFFF);
        return fullLength(parts, first) + if (second != 0) fullLength(parts, second) else 0;
    }
    return 1;
}

/// The three lists of `normal`, from UnicodeData.txt in `data` and
/// CompositionExclusions.txt in `exclusions`.
pub fn normalOf(arena: mem.Allocator, data: []const u8, exclusions: []const u8) !Normal {
    const classes = try classesOf(arena, data);
    const combining = try arena.alloc(u8, 0x110000);
    @memset(combining, 0);
    var parts: std.ArrayList(u64) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        _ = fields.next() orelse continue;
        _ = fields.next() orelse continue;
        const class = try std.fmt.parseInt(u8, fields.next() orelse continue, 10);
        _ = fields.next() orelse continue;
        const mapping = fields.next() orelse continue;
        if (class != 0) {
            if (classes[code] != class_mark) fatal("{X} has the combining class {d} and is no mark", .{ code, class });
            combining[code] = class;
        }
        if (mapping.len == 0 or mapping[0] == '<') continue;
        var others = mem.tokenizeScalar(u8, mapping, ' ');
        const first = try std.fmt.parseInt(u21, others.next() orelse continue, 16);
        const second = if (others.next()) |text| try std.fmt.parseInt(u21, text, 16) else 0;
        if (others.next() != null) fatal("{X} is more than two characters", .{code});
        if (first == 0) fatal("{X}: a decomposition that does not read", .{code});
        try parts.append(arena, @as(u64, code) << 42 | @as(u64, first) << 21 | second);
    }
    std.mem.sort(u64, parts.items, {}, std.sort.asc(u64));
    for (parts.items) |part| {
        const code: u32 = @intCast(part >> 42);
        const length = fullLength(parts.items, code);
        if (length > 4) fatal("{X} is {d} characters once taken apart", .{ code, length });
    }

    const excluded = try arena.alloc(bool, 0x110000);
    @memset(excluded, false);
    lines = mem.splitScalar(u8, exclusions, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        excluded[try std.fmt.parseInt(u21, line, 16)] = true;
    }
    var joined: std.ArrayList(u16) = .empty;
    for (parts.items, 0..) |part, place| {
        const code: u32 = @intCast(part >> 42);
        const first: u32 = @intCast((part >> 21) & 0x1F_FFFF);
        if (part & 0x1F_FFFF == 0 or excluded[code] or combining[code] != 0 or combining[first] != 0) continue;
        try joined.append(arena, std.math.cast(u16, place) orelse fatal("more decompositions than a u16 counts", .{}));
    }
    std.mem.sort(u16, joined.items, parts.items, struct {
        fn lessThan(all: []u64, a: u16, b: u16) bool {
            return all[a] & 0x3FF_FFFF_FFFF < all[b] & 0x3FF_FFFF_FFFF;
        }
    }.lessThan);

    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < combining.len) {
        const here = combining[code];
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < combining.len and combining[code] == here) code += 1;
    }
    return .{ .starts = starts.items, .parts = parts.items, .joined = joined.items };
}

/// The numbers `Class` in the table gives the classes, and the one for
/// capitals and small letters by turns.
const class_numbers = [_]struct { category: []const u8, number: u8 }{
    .{ .category = "Cn", .number = 0 },  .{ .category = "Cs", .number = 0 },
    .{ .category = "Cc", .number = 1 },  .{ .category = "Cf", .number = 2 },
    .{ .category = "Co", .number = 3 },  .{ .category = "Lu", .number = 4 },
    .{ .category = "Ll", .number = 5 },  .{ .category = "Lt", .number = 6 },
    .{ .category = "Lm", .number = 7 },  .{ .category = "Lo", .number = 7 },
    .{ .category = "Mn", .number = 8 },  .{ .category = "Mc", .number = 8 },
    .{ .category = "Me", .number = 8 },  .{ .category = "Nd", .number = 9 },
    .{ .category = "Nl", .number = 10 }, .{ .category = "No", .number = 10 },
    .{ .category = "Pc", .number = 11 }, .{ .category = "Pd", .number = 16 },
    .{ .category = "Ps", .number = 17 }, .{ .category = "Pe", .number = 11 },
    .{ .category = "Pi", .number = 11 }, .{ .category = "Pf", .number = 11 },
    .{ .category = "Po", .number = 11 }, .{ .category = "Sm", .number = 12 },
    .{ .category = "Sc", .number = 12 }, .{ .category = "Sk", .number = 12 },
    .{ .category = "So", .number = 12 }, .{ .category = "Zs", .number = 13 },
    .{ .category = "Zl", .number = 14 }, .{ .category = "Zp", .number = 14 },
};
const class_upper: u8 = 4;
const class_lower: u8 = 5;
const class_pairs: u8 = 15;

fn classNumber(category: []const u8) u8 {
    for (class_numbers) |entry| {
        if (mem.eql(u8, entry.category, category)) return entry.number;
    }
    fatal("unknown general category {s}", .{category});
}

/// Every code point's class, a range's First and Last lines filling the
/// code points between them; 0 for those UnicodeData.txt leaves out.
fn classesOf(arena: mem.Allocator, data: []const u8) ![]u8 {
    const classes = try arena.alloc(u8, 0x110000);
    @memset(classes, 0);
    var first: ?u21 = null;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        const name = fields.next() orelse continue;
        const number = classNumber(fields.next() orelse continue);
        if (mem.endsWith(u8, name, ", First>")) {
            first = code;
            continue;
        }
        if (mem.endsWith(u8, name, ", Last>")) {
            const from = first orelse fatal("a Last line without its First: {X}", .{code});
            @memset(classes[from .. @as(usize, code) + 1], number);
            first = null;
            continue;
        }
        classes[code] = number;
    }
    return classes;
}

/// Where the class changes, as `code << 8 | class`: a stretch of two
/// capitals each followed by its small letter or more one `pairs` entry.
fn startsOf(arena: mem.Allocator, classes: []const u8) ![]u32 {
    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < classes.len) {
        const here = classes[code];
        if (here == class_upper and code + 3 < classes.len and classes[code + 1] == class_lower and
            classes[code + 2] == class_upper and classes[code + 3] == class_lower)
        {
            try starts.append(arena, @as(u32, @intCast(code)) << 8 | class_pairs);
            while (code + 1 < classes.len and classes[code] == class_upper and classes[code + 1] == class_lower) code += 2;
            continue;
        }
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < classes.len and classes[code] == here) code += 1;
    }
    return starts.items;
}

/// `starts` as a `u32` array under the doc comment `doc`, eight to a line.
fn writeStarts(arena: mem.Allocator, out: *std.ArrayList(u8), doc: []const u8, starts: []const u32) !void {
    try out.print(arena, "/// {s}\npub const starts = [_]u32{{\n", .{doc});
    for (starts, 0..) |start, at| {
        if (at % 8 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>8},", .{start});
        if (at % 8 == 7 or at + 1 == starts.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

const Scripts = struct {
    /// The scripts' four letters, a script's at its number.
    codes: []const [4]u8,
    /// Where the script changes: `code << 8 | number`.
    starts: []const u32,
};

/// The scripts of Scripts.txt, named by the four letters
/// PropertyValueAliases.txt's `sc` lines give them and numbered in the
/// order of those letters behind `Zyyy` and `Zinh`; and where the script
/// changes. A code point Scripts.txt leaves out has the script of the
/// code points on both its sides when that is one script, `Zyyy`
/// otherwise.
const part_numbers = [_]struct { name: []const u8, number: u8 }{
    .{ .name = "CR", .number = 1 },                    .{ .name = "LF", .number = 2 },
    .{ .name = "Control", .number = 3 },               .{ .name = "Extend", .number = part_extend },
    .{ .name = "ZWJ", .number = part_joiner },         .{ .name = "Regional_Indicator", .number = 8 },
    .{ .name = "Prepend", .number = 9 },               .{ .name = "SpacingMark", .number = 10 },
    .{ .name = "L", .number = 11 },                    .{ .name = "V", .number = 12 },
    .{ .name = "T", .number = 13 },                    .{ .name = "LV", .number = part_syllable },
    .{ .name = "LVT", .number = part_syllable_trail },
};
const part_other: u8 = 0;
const part_extend: u8 = 4;
const part_conjunct_extend: u8 = 5;
const part_linker: u8 = 6;
const part_joiner: u8 = 7;
const part_syllable: u8 = 14;
const part_syllable_trail: u8 = 15;
const part_pictographic: u8 = 16;
const part_consonant: u8 = 17;
const part_linking_letter: u8 = 18;
const part_syllables: u8 = 19;

/// The block `collate` writes the order of: Devanagari.
const collate_first: u21 = 0x0900;
const collate_last: u21 = 0x097F;

/// The runs `kana` writes the order of: hiragana and katakana, and the
/// halfwidth katakana.
const kana_ranges = [_]Range{ .{ .first = 0x3040, .last = 0x30FF }, .{ .first = 0xFF66, .last = 0xFF9F } };

/// What `collate` and `kana` write: each character's place, the runs'
/// characters one after the other, and how many places.
const BlockOrder = struct { places: [256]u8, count: u8 };

/// Where `char` is among the characters of `ranges`, one run after the
/// other; null for one in none of them.
fn slotOf(ranges: []const Range, char: u21) ?usize {
    var before: usize = 0;
    for (ranges) |range| {
        if (char >= range.first and char <= range.last) return before + (char - range.first);
        before += range.last - range.first + 1;
    }
    return null;
}

/// The places as a table's lines, sixteen to a line, and its end.
fn writePlaces(arena: mem.Allocator, out: *std.ArrayList(u8), places: []const u8) !void {
    for (places, 0..) |place, at| {
        if (at % 16 == 0) try out.appendSlice(arena, "   ");
        // Two digits each: entries of one width are what zig fmt
        // leaves as they are.
        try out.print(arena, " 0x{X:0>2},", .{place});
        if (at % 16 == 15 or at == places.len - 1) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

/// A line of allkeys.txt: the characters it is for, the primary weight
/// of its first element and whether that is a variable one, and whether
/// a later element has a primary weight too.
const KeyLine = struct { first: u21, single: bool, primary: u16, variable: bool, more: bool };

/// `raw` as a line of allkeys.txt; null for a comment, a blank line or
/// an `@` line.
fn keyLine(raw: []const u8) !?KeyLine {
    const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
    if (line.len == 0 or line[0] == '@') return null;
    const cut = mem.indexOfScalar(u8, line, ';') orelse return null;
    var chars = mem.tokenizeScalar(u8, line[0..cut], ' ');
    const first = try std.fmt.parseInt(u21, chars.next() orelse return null, 16);
    var found: KeyLine = .{ .first = first, .single = chars.next() == null, .primary = 0, .variable = false, .more = false };
    var elements = mem.tokenizeAny(u8, line[cut + 1 ..], " []");
    var at: usize = 0;
    while (elements.next()) |element| : (at += 1) {
        // `.PPPP.SSSS.TTTT`, or `*PPPP...` for a variable element.
        if (element.len < 5) fatal("{X}: a collation element {s}", .{ first, element });
        const primary = try std.fmt.parseInt(u16, element[1..5], 16);
        if (at == 0) {
            found.primary = primary;
            found.variable = element[0] == '*';
        } else if (primary != 0) found.more = true;
    }
    return found;
}

/// The places of the characters of `ranges` in allkeys.txt's order, at
/// most 256 of them. With `digraphs`, a character whose later elements
/// have a primary weight too has its first one's place; without, there
/// must be none.
fn blockOrder(keys: []const u8, ranges: []const Range, digraphs: bool) !BlockOrder {
    var weights: [256]u16 = @splat(0);
    var digits: [10]u16 = @splat(0);
    var lines = mem.splitScalar(u8, keys, '\n');
    while (lines.next()) |raw| {
        const line = try keyLine(raw) orelse continue;
        if (line.single and line.first >= '0' and line.first <= '9') digits[line.first - '0'] = line.primary;
        const slot = slotOf(ranges, line.first) orelse continue;
        if (!line.single) fatal("{X} starts a line of several characters", .{line.first});
        if (line.variable or line.primary == 0) continue;
        if (line.more and !digraphs) fatal("{X} has two primary weights", .{line.first});
        weights[slot] = line.primary;
    }
    for (digits) |digit| {
        if (digit == 0) fatal("no weight of a digit", .{});
        for (&weights) |*weight| {
            if (weight.* == digit) weight.* = 0;
        }
    }
    var order: BlockOrder = .{ .places = @splat(0), .count = 0 };
    var below: u16 = 0;
    while (true) {
        // The lowest weight above the last one placed.
        var lowest: u16 = 0;
        for (weights) |weight| {
            if (weight > below and (lowest == 0 or weight < lowest)) lowest = weight;
        }
        if (lowest == 0) break;
        order.count += 1;
        for (weights, &order.places) |weight, *place| {
            if (weight == lowest) place.* = order.count;
        }
        below = lowest;
    }
    return order;
}

/// The lines of a property file: code points, and the fields behind
/// them.
pub const Listing = struct {
    lines: mem.SplitIterator(u8, .scalar),

    const Line = struct { first: u21, last: u21, fields: [2][]const u8 };

    pub fn of(text: []const u8) Listing {
        return .{ .lines = mem.splitScalar(u8, text, '\n') };
    }

    pub fn next(self: *Listing) !?Line {
        while (self.lines.next()) |raw| {
            const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
            if (line.len == 0) continue;
            var fields = mem.splitScalar(u8, line, ';');
            const span = mem.trim(u8, fields.next() orelse continue, " ");
            const dots = mem.indexOf(u8, span, "..");
            var found: Line = .{
                .first = try std.fmt.parseInt(u21, span[0 .. dots orelse span.len], 16),
                .last = undefined,
                .fields = .{ "", "" },
            };
            found.last = if (dots) |at| try std.fmt.parseInt(u21, span[at + 2 ..], 16) else found.first;
            for (&found.fields) |*field| field.* = mem.trim(u8, fields.next() orelse break, " ");
            return found;
        }
        return null;
    }
};

/// Every code point's part in a cluster: 0 for one none of the three
/// files names.
fn clusterParts(arena: mem.Allocator, breaks: []const u8, emoji: []const u8, derived: []const u8) ![]u8 {
    const parts = try arena.alloc(u8, 0x110000);
    @memset(parts, part_other);
    var listing: Listing = .of(breaks);
    while (try listing.next()) |line| {
        const number = for (part_numbers) |known| {
            if (mem.eql(u8, known.name, line.fields[0])) break known.number;
        } else fatal("unknown Grapheme_Cluster_Break {s}", .{line.fields[0]});
        @memset(parts[line.first .. @as(usize, line.last) + 1], number);
    }
    listing = .of(emoji);
    while (try listing.next()) |line| {
        if (!mem.eql(u8, line.fields[0], "Extended_Pictographic")) continue;
        for (parts[line.first .. @as(usize, line.last) + 1], line.first..) |*part, code| {
            if (part.* != part_other) fatal("the pictograph {X} has a break property", .{code});
            part.* = part_pictographic;
        }
    }
    listing = .of(derived);
    while (try listing.next()) |line| {
        if (!mem.eql(u8, line.fields[0], "InCB")) continue;
        const kind = line.fields[1];
        for (parts[line.first .. @as(usize, line.last) + 1], line.first..) |*part, code| {
            if (mem.eql(u8, kind, "Consonant")) {
                if (part.* != part_other) fatal("the consonant {X} has a break property", .{code});
                part.* = part_consonant;
            } else if (mem.eql(u8, kind, "Linker")) {
                part.* = switch (part.*) {
                    part_extend => part_linker,
                    part_other => part_linking_letter,
                    else => fatal("the linker {X} is neither a mark nor a letter", .{code}),
                };
            } else if (mem.eql(u8, kind, "Extend")) {
                if (part.* == part_joiner) continue;
                if (part.* != part_extend) fatal("{X} may stand inside a conjunct and is no mark", .{code});
                part.* = part_conjunct_extend;
            } else fatal("unknown Indic_Conjunct_Break {s}", .{kind});
        }
    }
    return parts;
}

/// Word_Break's values, numbered in this order: `Other` for a character
/// WordBreakProperty.txt leaves out.
const word_properties = [_]struct { name: []const u8, ident: []const u8, doc: []const u8 }{
    .{ .name = "Other", .ident = "other", .doc = "Any other character: a word of its own." },
    .{ .name = "CR", .ident = "cr", .doc = "The carriage return." },
    .{ .name = "LF", .ident = "lf", .doc = "The line feed." },
    .{ .name = "Newline", .ident = "newline", .doc = "Another end of a line: the vertical tab, the form feed, U+0085 and\n    /// the separators of lines and paragraphs." },
    .{ .name = "Extend", .ident = "extend", .doc = "A mark, or another character that goes with the one before." },
    .{ .name = "ZWJ", .ident = "zwj", .doc = "The zero width joiner." },
    .{ .name = "Regional_Indicator", .ident = "regional_indicator", .doc = "A regional indicator: two of them are a flag." },
    .{ .name = "Format", .ident = "format", .doc = "A format character: the soft hyphen, the marks of direction." },
    .{ .name = "Katakana", .ident = "katakana", .doc = "Katakana, and the marks that lengthen and repeat it." },
    .{ .name = "Hebrew_Letter", .ident = "hebrew_letter", .doc = "A Hebrew letter." },
    .{ .name = "ALetter", .ident = "aletter", .doc = "A letter of a script that writes its words apart - Latin, Greek,\n    /// Arabic, Hangul -, but a Hebrew one." },
    .{ .name = "Single_Quote", .ident = "single_quote", .doc = "The apostrophe `'`." },
    .{ .name = "Double_Quote", .ident = "double_quote", .doc = "The quotation mark `\"`." },
    .{ .name = "MidNumLet", .ident = "mid_num_letter", .doc = "Inside a word or a number: the full stop, `’`." },
    .{ .name = "MidLetter", .ident = "mid_letter", .doc = "Inside a word: the colon, the middle dot." },
    .{ .name = "MidNum", .ident = "mid_num", .doc = "Inside a number: the comma, the semicolon." },
    .{ .name = "Numeric", .ident = "numeric", .doc = "A digit." },
    .{ .name = "ExtendNumLet", .ident = "extend_num_letter", .doc = "Joins the words and numbers on its sides: the low line `_`." },
    .{ .name = "WSegSpace", .ident = "space", .doc = "A space between words: the space, U+3000 and their like." },
};

/// The bit of a word value that says the character is a pictograph.
const word_pictographic: u8 = 0x80;

/// Every code point's value for the words: its Word_Break's number, and
/// `word_pictographic` for an Extended_Pictographic.
fn wordValues(arena: mem.Allocator, breaks: []const u8, emoji: []const u8) ![]u8 {
    const values = try arena.alloc(u8, 0x110000);
    @memset(values, 0);
    var listing: Listing = .of(breaks);
    while (try listing.next()) |line| {
        const number = for (word_properties, 0..) |known, index| {
            if (mem.eql(u8, known.name, line.fields[0])) break index;
        } else fatal("unknown Word_Break {s}", .{line.fields[0]});
        if (number == 0) fatal("WordBreakProperty.txt names Other", .{});
        @memset(values[line.first .. @as(usize, line.last) + 1], @intCast(number));
    }
    listing = .of(emoji);
    while (try listing.next()) |line| {
        if (!mem.eql(u8, line.fields[0], "Extended_Pictographic")) continue;
        for (values[line.first .. @as(usize, line.last) + 1]) |*value| value.* |= word_pictographic;
    }
    return values;
}

/// Where the value changes, as `code << 8 | value`.
fn valueStarts(arena: mem.Allocator, values: []const u8) ![]u32 {
    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < values.len) {
        const here = values[code];
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < values.len and values[code] == here) code += 1;
    }
    return starts.items;
}

const emoji_none = 0;
const emoji_text = 1;
const emoji_picture = 2;
const emoji_toned_text = 3;
const emoji_toned_picture = 4;
const emoji_tone = 5;
/// Beside a kind: a selector may stand behind the character.
const emoji_selected = 0x80;

/// Every code point's standing to the emoji: 0 for one emoji-data.txt
/// does not list as Emoji, `emoji_selected` added for one
/// emoji-variation-sequences.txt has with a selector behind it.
fn emojiKinds(arena: mem.Allocator, emoji: []const u8, selectors: []const u8) ![]u8 {
    const kinds = try arena.alloc(u8, 0x110000);
    @memset(kinds, emoji_none);
    // The file lists a property at a time, Emoji first; the others are
    // read over it in the order they change a kind, whatever order the
    // file has them in.
    for ([_][]const u8{ "Emoji", "Emoji_Presentation", "Emoji_Modifier_Base", "Emoji_Modifier" }) |property| {
        var listing: Listing = .of(emoji);
        while (try listing.next()) |line| {
            if (!mem.eql(u8, line.fields[0], property)) continue;
            for (kinds[line.first .. @as(usize, line.last) + 1], line.first..) |*kind, code| {
                if (mem.eql(u8, property, "Emoji")) {
                    kind.* = emoji_text;
                    continue;
                }
                if (kind.* == emoji_none) fatal("{X} has {s} and is no emoji", .{ code, property });
                if (mem.eql(u8, property, "Emoji_Presentation")) {
                    kind.* = emoji_picture;
                } else if (mem.eql(u8, property, "Emoji_Modifier_Base")) {
                    kind.* = if (kind.* == emoji_picture) emoji_toned_picture else emoji_toned_text;
                } else {
                    if (kind.* != emoji_picture) fatal("the skin tone {X} is no picture or takes a skin tone", .{code});
                    kind.* = emoji_tone;
                }
            }
        }
    }
    // "0023 FE0F  ; emoji style; # ...": the character and its selector.
    var lines = mem.splitScalar(u8, selectors, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var chars = mem.tokenizeScalar(u8, line[0 .. mem.indexOfScalar(u8, line, ';') orelse line.len], ' ');
        const code = try std.fmt.parseInt(u21, chars.next() orelse continue, 16);
        const selector = try std.fmt.parseInt(u21, chars.next() orelse fatal("{X} is listed with no selector", .{code}), 16);
        if (selector != 0xFE0E and selector != 0xFE0F) fatal("{X} is listed with {X}, which is no selector", .{ code, selector });
        const kind = kinds[code] & ~@as(u8, emoji_selected);
        if (kind == emoji_none or kind == emoji_tone) fatal("{X} takes a selector and is no emoji, or is a skin tone", .{code});
        kinds[code] = kind | emoji_selected;
    }
    for (kinds, 0..) |kind, code| {
        if (kind == emoji_text or kind == emoji_toned_text) fatal("{X} is drawn as text and takes no selector", .{code});
    }
    return kinds;
}

/// Where the kind changes, as `code << 8 | kind`.
fn kindStarts(arena: mem.Allocator, kinds: []const u8) ![]u32 {
    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < kinds.len) {
        const here = kinds[code];
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < kinds.len and kinds[code] == here) code += 1;
    }
    return starts.items;
}

/// Where the part changes, as `code << 8 | part`: the Hangul syllables,
/// one of a lead and a vowel and then 27 with a trail, over and over,
/// one `syllables` entry.
fn partStarts(arena: mem.Allocator, parts: []const u8) ![]u32 {
    var starts: std.ArrayList(u32) = .empty;
    var code: usize = 0;
    while (code < parts.len) {
        const here = parts[code];
        if (here == part_syllable) {
            try starts.append(arena, @as(u32, @intCast(code)) << 8 | part_syllables);
            while (code < parts.len and parts[code] == part_syllable) {
                for (parts[code + 1 ..][0..27], code + 1..) |part, behind| {
                    if (part != part_syllable_trail) fatal("the Hangul syllable {X} has no trail", .{behind});
                }
                code += 28;
            }
            continue;
        }
        if (here == part_syllable_trail) fatal("the Hangul syllable {X} follows none without a trail", .{code});
        try starts.append(arena, @as(u32, @intCast(code)) << 8 | here);
        while (code < parts.len and parts[code] == here) code += 1;
    }
    return starts.items;
}

const join_none: u8 = 0;
const join_right: u8 = 1;
const join_left: u8 = 2;
const join_dual: u8 = 3;
const join_causing: u8 = 4;
const join_transparent: u8 = 5;
const join_alaph: u8 = 6;
const join_dalath_rish: u8 = 7;

/// Every code point's joining type: ArabicShaping.txt's; for one it
/// leaves out, transparent where UnicodeData.txt makes it a mark (Mn,
/// Me) or a format character (Cf), none otherwise.
fn joiningOf(arena: mem.Allocator, shaping: []const u8, data: []const u8) ![]u8 {
    const types = try arena.alloc(u8, 0x110000);
    @memset(types, join_none);
    var first: ?u21 = null;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        const name = fields.next() orelse continue;
        const category = fields.next() orelse continue;
        const passed = mem.eql(u8, category, "Mn") or mem.eql(u8, category, "Me") or mem.eql(u8, category, "Cf");
        const kind = if (passed) join_transparent else join_none;
        if (mem.endsWith(u8, name, ", First>")) {
            first = code;
            continue;
        }
        if (mem.endsWith(u8, name, ", Last>")) {
            const from = first orelse fatal("a Last line without its First: {X}", .{code});
            @memset(types[from .. @as(usize, code) + 1], kind);
            first = null;
            continue;
        }
        types[code] = kind;
    }
    lines = mem.splitScalar(u8, shaping, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, mem.trim(u8, fields.next() orelse continue, " "), 16);
        _ = fields.next() orelse continue;
        const letter = mem.trim(u8, fields.next() orelse continue, " ");
        const group = mem.trim(u8, fields.next() orelse "", " ");
        if (mem.eql(u8, group, "ALAPH") or mem.eql(u8, group, "DALATH RISH")) {
            if (!mem.eql(u8, letter, "R")) fatal("the Syriac letter {X} joins as {s}, not on the right", .{ code, letter });
            types[code] = if (mem.eql(u8, group, "ALAPH")) join_alaph else join_dalath_rish;
            continue;
        }
        types[code] = if (mem.eql(u8, letter, "U")) join_none else if (mem.eql(u8, letter, "R")) join_right else if (mem.eql(u8, letter, "L")) join_left else if (mem.eql(u8, letter, "D")) join_dual else if (mem.eql(u8, letter, "C")) join_causing else if (mem.eql(u8, letter, "T")) join_transparent else fatal("joining type {s} of {X}", .{ letter, code });
    }
    return types;
}

/// A ligature of presentation forms: what it is made of, 0 behind the
/// last part, and its character.
const FormLigature = struct { parts: [3]u21, ligature: u21 };

const Presentation = struct {
    first: u21,
    /// From `first` on, a letter's initial, medial, final and isolated
    /// form.
    forms: []const [4]u21,
    of_three: []const FormLigature,
    of_two: []const FormLigature,
    of_marks: []const FormLigature,
};

/// The ligatures of presentation forms a text is drawn with: those the
/// fonts made of presentation forms commonly have - lam with alef, and
/// the letters before meem, jeem, hah, khah, reh, noon and yeh that are
/// written as one - and not the hundreds of others, which would make an
/// ordinary text look out of the way.
const chosen_ligatures = [_]u21{
    0xF201, 0xF211, 0xF2EE, 0xFC08, 0xFC0E, 0xFC12, 0xFC32, 0xFC3F, 0xFC40, 0xFC41, 0xFC42, 0xFC43,
    0xFC44, 0xFC4E, 0xFC5E, 0xFC60, 0xFC61, 0xFC62, 0xFC6A, 0xFC6D, 0xFC6F, 0xFC70, 0xFC73, 0xFC75,
    0xFC86, 0xFC8F, 0xFC91, 0xFC94, 0xFC9C, 0xFC9D, 0xFC9E, 0xFC9F, 0xFCA1, 0xFCA2, 0xFCA3, 0xFCA4,
    0xFCA8, 0xFCAA, 0xFCAC, 0xFCB0, 0xFCC9, 0xFCCA, 0xFCCB, 0xFCCC, 0xFCCD, 0xFCCE, 0xFCCF, 0xFCD0,
    0xFCD1, 0xFCD2, 0xFCD3, 0xFCD5, 0xFCDA, 0xFCDB, 0xFCDC, 0xFCDD, 0xFD30, 0xFD88, 0xFEF5, 0xFEF6,
    0xFEF7, 0xFEF8, 0xFEF9, 0xFEFA, 0xFEFB, 0xFEFC,
};

/// The three ligatures fonts draw at code points of the private use
/// area - lam lam heh, lam meem jeem, shadda with fathatan - as
/// UnicodeData.txt would write them.
const private_ligatures =
    \\F201;PUA ARABIC LIGATURE LELLAH ISOLATED FORM;Lo;0;AL;<isolated> 0644 0644 0647;;;;N;;;;;
    \\F211;PUA ARABIC LIGATURE LAM WITH MEEM WITH JEEM INITIAL FORM;Lo;0;AL;<initial> 0644 0645 062C;;;;N;;;;;
    \\F2EE;PUA ARABIC LIGATURE SHADDA WITH FATHATAN ISOLATED FORM;Lo;0;AL;<isolated> 0020 064B 0651;;;;N;;;;;
;

const shape_initial = 0;
const shape_medial = 1;
const shape_final = 2;
const shape_isolated = 3;

/// The presentation forms of UnicodeData.txt, and the chosen ligatures
/// of them.
fn presentationOf(arena: mem.Allocator, data: []const u8) !Presentation {
    const forms = try arena.alloc([4]u21, 0x10000);
    @memset(forms, .{ 0, 0, 0, 0 });
    var low: u21 = 0xFFFF;
    var high: u21 = 0;
    const Pending = struct { code: u21, shape: ?u8, items: [3]u21, count: usize };
    var pending: std.ArrayList(Pending) = .empty;
    for ([2][]const u8{ data, private_ligatures }) |source| {
        var lines = mem.splitScalar(u8, source, '\n');
        while (lines.next()) |raw| {
            const line = mem.trim(u8, raw, " \t\r");
            if (line.len == 0) continue;
            var fields = mem.splitScalar(u8, line, ';');
            const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
            for (0..4) |_| _ = fields.next() orelse continue;
            const decomposition = fields.next() orelse continue;
            if (decomposition.len == 0 or decomposition[0] != '<') continue;
            const close = mem.indexOfScalar(u8, decomposition, '>') orelse continue;
            const tag = decomposition[1..close];
            var shape: ?u8 = if (mem.eql(u8, tag, "initial")) shape_initial else if (mem.eql(u8, tag, "medial")) shape_medial else if (mem.eql(u8, tag, "final")) shape_final else if (mem.eql(u8, tag, "isolated")) shape_isolated else continue;
            var items: [32]u21 = undefined;
            var count: usize = 0;
            var parts = mem.tokenizeScalar(u8, decomposition[close + 1 ..], ' ');
            while (parts.next()) |part| {
                if (count == items.len) fatal("the presentation form {X} has more than {d} parts", .{ code, items.len });
                items[count] = try std.fmt.parseInt(u21, part, 16);
                count += 1;
            }
            if (count == 1) {
                const letter = items[0];
                if (letter > 0xFFFF) fatal("the presentation form {X} is of {X}", .{ code, letter });
                if (forms[letter][shape.?] != 0) fatal("{X} has two forms of one shape: {X} and {X}", .{ letter, forms[letter][shape.?], code });
                forms[letter][shape.?] = code;
                low = @min(low, letter);
                high = @max(high, letter);
                continue;
            }
            if (mem.indexOfScalar(u21, &chosen_ligatures, code) == null) continue;
            // A ligature of marks is written in visual order, after a
            // space.
            if (items[0] == 0x20) {
                if (count != 3) fatal("the ligature of marks {X} has {d} parts", .{ code, count - 1 });
                items[0] = items[2];
                count = 2;
                shape = null;
            }
            if (count > 3) fatal("the ligature {X} has {d} parts", .{ code, count });
            try pending.append(arena, .{ .code = code, .shape = shape, .items = items[0..3].*, .count = count });
        }
    }
    var of_three: std.ArrayList(FormLigature) = .empty;
    var of_two: std.ArrayList(FormLigature) = .empty;
    var of_marks: std.ArrayList(FormLigature) = .empty;
    for (pending.items) |ligature| {
        var made: FormLigature = .{ .parts = .{ 0, 0, 0 }, .ligature = ligature.code };
        const shape = ligature.shape orelse {
            made.parts = .{ ligature.items[0], ligature.items[1], 0 };
            try of_marks.append(arena, made);
            continue;
        };
        const last = ligature.count - 1;
        for (0..ligature.count) |at| {
            const wanted: u8 = if (at == 0)
                (if (shape == shape_final) shape_medial else if (shape == shape_initial or shape == shape_isolated) shape_initial else fatal("the ligature {X} is medial", .{ligature.code}))
            else if (at == last)
                (if (shape == shape_initial) shape_medial else shape_final)
            else
                shape_medial;
            made.parts[at] = forms[ligature.items[at]][wanted];
            if (made.parts[at] == 0) fatal("the ligature {X} needs a form {d} of {X}", .{ ligature.code, wanted, ligature.items[at] });
        }
        try (if (ligature.count == 3) &of_three else &of_two).append(arena, made);
    }
    if (of_three.items.len + of_two.items.len + of_marks.items.len != chosen_ligatures.len) {
        fatal("{d} of the {d} chosen ligatures found", .{ of_three.items.len + of_two.items.len + of_marks.items.len, chosen_ligatures.len });
    }
    for ([_]*std.ArrayList(FormLigature){ &of_three, &of_two, &of_marks }) |list| {
        mem.sort(FormLigature, list.items, {}, struct {
            fn before(_: void, left: FormLigature, right: FormLigature) bool {
                if (left.parts[0] != right.parts[0]) return left.parts[0] < right.parts[0];
                return left.ligature < right.ligature;
            }
        }.before);
    }
    return .{
        .first = low,
        .forms = forms[low .. @as(usize, high) + 1],
        .of_three = of_three.items,
        .of_two = of_two.items,
        .of_marks = of_marks.items,
    };
}

fn writeLigatures(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, doc: []const u8, ligatures: []const FormLigature) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_]Ligature{{\n", .{ doc, name });
    for (ligatures) |ligature| {
        try out.print(arena, "    .{{ .parts = .{{ 0x{X:0>4}, 0x{X:0>4}, 0x{X:0>4} }}, .ligature = 0x{X:0>4} }},\n", .{ ligature.parts[0], ligature.parts[1], ligature.parts[2], ligature.ligature });
    }
    try out.appendSlice(arena, "};\n");
}

/// The bidirectional classes, numbered in this order, by their short and
/// long names.
const bidi_classes = [_]struct { short: []const u8, long: []const u8 }{
    .{ .short = "L", .long = "Left_To_Right" },             .{ .short = "R", .long = "Right_To_Left" },
    .{ .short = "AL", .long = "Arabic_Letter" },            .{ .short = "EN", .long = "European_Number" },
    .{ .short = "ES", .long = "European_Separator" },       .{ .short = "ET", .long = "European_Terminator" },
    .{ .short = "AN", .long = "Arabic_Number" },            .{ .short = "CS", .long = "Common_Separator" },
    .{ .short = "NSM", .long = "Nonspacing_Mark" },         .{ .short = "BN", .long = "Boundary_Neutral" },
    .{ .short = "B", .long = "Paragraph_Separator" },       .{ .short = "S", .long = "Segment_Separator" },
    .{ .short = "WS", .long = "White_Space" },              .{ .short = "ON", .long = "Other_Neutral" },
    .{ .short = "LRE", .long = "Left_To_Right_Embedding" }, .{ .short = "LRO", .long = "Left_To_Right_Override" },
    .{ .short = "RLE", .long = "Right_To_Left_Embedding" }, .{ .short = "RLO", .long = "Right_To_Left_Override" },
    .{ .short = "PDF", .long = "Pop_Directional_Format" },  .{ .short = "LRI", .long = "Left_To_Right_Isolate" },
    .{ .short = "RLI", .long = "Right_To_Left_Isolate" },   .{ .short = "FSI", .long = "First_Strong_Isolate" },
    .{ .short = "PDI", .long = "Pop_Directional_Isolate" },
};

fn bidiClassNumber(name: []const u8) u8 {
    for (bidi_classes, 0..) |class, number| {
        if (mem.eql(u8, class.short, name) or mem.eql(u8, class.long, name)) return @intCast(number);
    }
    fatal("unknown bidirectional class {s}", .{name});
}

/// A span `XXXX..YYYY` or `XXXX`.
fn spanOf(text: []const u8) !Range {
    const span = mem.trim(u8, text, " ");
    const dots = mem.indexOf(u8, span, "..");
    const first = try std.fmt.parseInt(u21, span[0 .. dots orelse span.len], 16);
    const last = if (dots) |at| try std.fmt.parseInt(u21, span[at + 2 ..], 16) else first;
    return .{ .first = first, .last = last };
}

/// Every code point's bidirectional class: the @missing lines, in their
/// order, then the lines.
fn bidiClassesOf(arena: mem.Allocator, derived: []const u8) ![]u8 {
    const classes = try arena.alloc(u8, 0x110000);
    @memset(classes, 0);
    const missing = "# @missing:";
    var lines = mem.splitScalar(u8, derived, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (!mem.startsWith(u8, line, missing)) continue;
        var fields = mem.splitScalar(u8, line[missing.len..], ';');
        const span = try spanOf(fields.next() orelse continue);
        const number = bidiClassNumber(mem.trim(u8, fields.next() orelse continue, " "));
        @memset(classes[span.first .. @as(usize, span.last) + 1], number);
    }
    lines = mem.splitScalar(u8, derived, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const span = try spanOf(fields.next() orelse continue);
        const number = bidiClassNumber(mem.trim(u8, fields.next() orelse continue, " "));
        @memset(classes[span.first .. @as(usize, span.last) + 1], number);
    }
    return classes;
}

/// The number `sdk.unicode.VerticalOrientation` gives a value of
/// VerticalOrientation.txt.
fn orientationNumber(name: []const u8) u8 {
    const names = [_][]const u8{ "R", "U", "Tr", "Tu" };
    for (names, 0..) |known, number| {
        if (mem.eql(u8, name, known)) return @intCast(number);
    }
    fatal("VerticalOrientation.txt: no orientation {s}", .{name});
}

/// Every code point's Vertical_Orientation: the @missing lines, in their
/// order, then the lines.
fn orientationsOf(arena: mem.Allocator, listing: []const u8) ![]u8 {
    const orientations = try arena.alloc(u8, 0x110000);
    @memset(orientations, 0xFF);
    const missing = "# @missing:";
    var lines = mem.splitScalar(u8, listing, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (!mem.startsWith(u8, line, missing)) continue;
        var fields = mem.splitScalar(u8, line[missing.len..], ';');
        const span = try spanOf(fields.next() orelse continue);
        const number = orientationNumber(mem.trim(u8, fields.next() orelse continue, " "));
        @memset(orientations[span.first .. @as(usize, span.last) + 1], number);
    }
    lines = mem.splitScalar(u8, listing, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const span = try spanOf(fields.next() orelse continue);
        const number = orientationNumber(mem.trim(u8, fields.next() orelse continue, " "));
        @memset(orientations[span.first .. @as(usize, span.last) + 1], number);
    }
    for (orientations, 0..) |number, code| {
        if (number == 0xFF) fatal("VerticalOrientation.txt: no value for {X}", .{code});
    }
    return orientations;
}

/// The pairs of a file of `XXXX; YYYY` lines - with `opening`, only
/// those whose third field is `o` - as `first << 21 | second`, sorted.
fn pairsOf(arena: mem.Allocator, text: []const u8, opening: bool) ![]u64 {
    var pairs: std.ArrayList(u64) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const first = try std.fmt.parseInt(u21, mem.trim(u8, fields.next() orelse continue, " "), 16);
        const second = try std.fmt.parseInt(u21, mem.trim(u8, fields.next() orelse continue, " "), 16);
        if (opening and !mem.eql(u8, mem.trim(u8, fields.next() orelse continue, " "), "o")) continue;
        try pairs.append(arena, @as(u64, first) << 21 | second);
    }
    mem.sort(u64, pairs.items, {}, std.sort.asc(u64));
    return pairs.items;
}

fn writePairs(arena: mem.Allocator, out: *std.ArrayList(u8), doc: []const u8, name: []const u8, pairs: []const u64) !void {
    try out.print(arena, "\n/// {s}\npub const {s} = [_]u64{{\n", .{ doc, name });
    for (pairs, 0..) |pair, at| {
        if (at % 4 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>16},", .{pair});
        if (at % 4 == 3 or at + 1 == pairs.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

fn scriptsOf(arena: mem.Allocator, listing: []const u8, aliases: []const u8) !Scripts {
    const Alias = struct { code: [4]u8, name: []const u8 };
    var known: std.ArrayList(Alias) = .empty;
    var lines = mem.splitScalar(u8, aliases, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        var fields = mem.splitScalar(u8, line, ';');
        if (!mem.eql(u8, mem.trim(u8, fields.next() orelse continue, " "), "sc")) continue;
        const code = mem.trim(u8, fields.next() orelse continue, " ");
        const name = mem.trim(u8, fields.next() orelse continue, " ");
        if (code.len != 4) fatal("a script named {s}, not by four letters", .{code});
        try known.append(arena, .{ .code = code[0..4].*, .name = name });
    }

    // Every code point's script as its place in `known`; `none` for those
    // Scripts.txt leaves out.
    const none = 0xFFFF;
    const places = try arena.alloc(u16, 0x110000);
    @memset(places, none);
    const used = try arena.alloc(bool, known.items.len);
    @memset(used, false);
    lines = mem.splitScalar(u8, listing, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const span = mem.trim(u8, fields.next() orelse continue, " ");
        const name = mem.trim(u8, fields.next() orelse continue, " ");
        const dots = mem.indexOf(u8, span, "..");
        const first = try std.fmt.parseInt(u21, span[0 .. dots orelse span.len], 16);
        const last = if (dots) |at| try std.fmt.parseInt(u21, span[at + 2 ..], 16) else first;
        const place = for (known.items, 0..) |alias, at| {
            if (mem.eql(u8, alias.name, name)) break at;
        } else fatal("Scripts.txt names {s}, which has no four letters", .{name});
        used[place] = true;
        @memset(places[first .. @as(usize, last) + 1], @intCast(place));
    }

    // The numbers: `Zyyy`, `Zinh`, `Zzzz`, then the others in use by
    // their letters.
    var codes: std.ArrayList([4]u8) = .empty;
    try codes.append(arena, "Zyyy".*);
    try codes.append(arena, "Zinh".*);
    try codes.append(arena, "Zzzz".*);
    var others: std.ArrayList([4]u8) = .empty;
    for (known.items, used) |alias, in_use| {
        if (!in_use or mem.eql(u8, &alias.code, "Zyyy") or mem.eql(u8, &alias.code, "Zinh") or mem.eql(u8, &alias.code, "Zzzz")) continue;
        try others.append(arena, alias.code);
    }
    mem.sort([4]u8, others.items, {}, struct {
        fn lessThan(_: void, a: [4]u8, b: [4]u8) bool {
            return mem.order(u8, &a, &b) == .lt;
        }
    }.lessThan);
    try codes.appendSlice(arena, others.items);
    if (codes.items.len > 256) fatal("{d} scripts, more than a byte numbers", .{codes.items.len});
    const numbers = try arena.alloc(u8, known.items.len);
    for (known.items, numbers) |alias, *number| {
        // One not in use keeps 0: no code point reads it.
        number.* = for (codes.items, 0..) |code, at| {
            if (mem.eql(u8, &code, &alias.code)) break @intCast(at);
        } else 0;
    }

    // The code points left out are `Zzzz`.
    const unknown: u16 = for (known.items, 0..) |alias, at| {
        if (mem.eql(u8, &alias.code, "Zzzz")) break @intCast(at);
    } else fatal("no script Zzzz", .{});
    for (places) |*place| {
        if (place.* == none) place.* = unknown;
    }

    var starts: std.ArrayList(u32) = .empty;
    var current: u16 = none;
    for (places, 0..) |place, at| {
        if (place == current) continue;
        try starts.append(arena, @as(u32, @intCast(at)) << 8 | numbers[place]);
        current = place;
    }
    return .{ .codes = codes.items, .starts = starts.items };
}

/// `codes` as an array of four letters each, eight to a line.
fn writeCodes(arena: mem.Allocator, out: *std.ArrayList(u8), codes: []const [4]u8) !void {
    try out.appendSlice(arena, "/// The scripts' four letters, a script's at its number.\npub const codes = [_][4]u8{\n");
    for (codes, 0..) |*code, at| {
        if (at % 8 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " \"{s}\".*,", .{code});
        if (at % 8 == 7 or at + 1 == codes.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

const Range = struct { first: u21, last: u21 };

/// The characters of no width UnicodeData.txt names, as sorted ranges.
fn zeroWidth(arena: mem.Allocator, data: []const u8) ![]Range {
    var codes: std.ArrayList(u21) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        _ = fields.next(); // the name
        const category = fields.next() orelse continue;
        const none = mem.eql(u8, category, "Mn") or mem.eql(u8, category, "Me") or
            (mem.eql(u8, category, "Cf") and code != 0x00AD);
        if (none) try codes.append(arena, code);
    }
    // The Hangul vowels and finals, which join the syllable before them.
    var code: u21 = 0x1160;
    while (code <= 0x11FF) : (code += 1) try codes.append(arena, code);
    code = 0xD7B0;
    while (code <= 0xD7FF) : (code += 1) try codes.append(arena, code);
    mem.sort(u21, codes.items, {}, std.sort.asc(u21));
    return rangesOf(arena, codes.items);
}

/// Each character's full-width form, sorted: a `<wide>` decomposition
/// read backwards - its one character to the character it decomposes -
/// and a `<narrow>` one forwards.
fn fullWidthMappings(arena: mem.Allocator, data: []const u8) ![]Mapping {
    var mappings: std.ArrayList(Mapping) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        for (0..4) |_| _ = fields.next(); // the name, category, combining and bidirectional classes
        const decomposition = fields.next() orelse continue;
        const wide = mem.startsWith(u8, decomposition, "<wide> ");
        const narrow = mem.startsWith(u8, decomposition, "<narrow> ");
        if (!wide and !narrow) continue;
        const rest = decomposition[mem.indexOfScalar(u8, decomposition, ' ').? + 1 ..];
        if (mem.indexOfScalar(u8, rest, ' ') != null) fatal("{X}: a width decomposition of more than one character", .{code});
        const other = try std.fmt.parseInt(u21, rest, 16);
        try mappings.append(arena, if (wide) .{ .from = other, .to = code } else .{ .from = code, .to = other });
    }
    sortMappings(mappings.items);
    for (mappings.items[1..], 1..) |mapping, at| {
        if (mapping.from == mappings.items[at - 1].from) fatal("{X} has two full-width forms", .{mapping.from});
    }
    return mappings.items;
}

/// The wide and full-width characters of EastAsianWidth.txt, without
/// those in `zero`, as sorted ranges.
fn doubleWidth(arena: mem.Allocator, widths: []const u8, zero: []const Range) ![]Range {
    var codes: std.ArrayList(u21) = .empty;
    var lines = mem.splitScalar(u8, widths, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw[0 .. mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const span = mem.trim(u8, fields.next() orelse continue, " ");
        const kind = mem.trim(u8, fields.next() orelse continue, " ");
        if (!mem.eql(u8, kind, "W") and !mem.eql(u8, kind, "F")) continue;
        const dots = mem.indexOf(u8, span, "..");
        const first = try std.fmt.parseInt(u21, span[0 .. dots orelse span.len], 16);
        const last = if (dots) |at| try std.fmt.parseInt(u21, span[at + 2 ..], 16) else first;
        var code = first;
        while (true) : (code += 1) {
            if (!within(zero, code)) try codes.append(arena, code);
            if (code == last) break;
        }
    }
    mem.sort(u21, codes.items, {}, std.sort.asc(u21));
    return rangesOf(arena, codes.items);
}

fn within(ranges: []const Range, code: u21) bool {
    for (ranges) |range| {
        if (code >= range.first and code <= range.last) return true;
    }
    return false;
}

/// Sorted code points, each once, as the runs of neighbours they make.
fn rangesOf(arena: mem.Allocator, codes: []const u21) ![]Range {
    var ranges: std.ArrayList(Range) = .empty;
    for (codes) |code| {
        if (ranges.items.len != 0) {
            const last = &ranges.items[ranges.items.len - 1];
            if (code == last.last) continue;
            if (code == last.last + 1) {
                last.last = code;
                continue;
            }
        }
        try ranges.append(arena, .{ .first = code, .last = code });
    }
    return ranges.items;
}

/// `ranges` as an array of `.{ first, last }` named `name`, four to a line.
fn writeRanges(arena: mem.Allocator, out: *std.ArrayList(u8), doc: []const u8, name: []const u8, ranges: []const Range) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_][2]u32{{\n", .{ doc, name });
    for (ranges, 0..) |range, at| {
        if (at % 4 == 0) try out.appendSlice(arena, "   ");
        // Five digits each, which every code point in the tables has room
        // in: entries of one width are what zig fmt leaves as they are.
        try out.print(arena, " .{{ 0x{X:0>5}, 0x{X:0>5} }},", .{ range.first, range.last });
        if (at % 4 == 3 or at + 1 == ranges.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

/// Every Latin, Greek and Cyrillic letter of the BMP that is another
/// letter with marks, and that letter, sorted.
fn baseLetters(arena: mem.Allocator, data: []const u8) ![]Mapping {
    const Entry = struct { code: u21, name: []const u8, category: []const u8, decomposition: []const u8 };
    var entries: std.ArrayList(Entry) = .empty;
    var by_name: std.StringHashMapUnmanaged(usize) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next() orelse continue, 16);
        const name = fields.next() orelse continue;
        const category = fields.next() orelse continue;
        _ = fields.next(); // the combining class
        _ = fields.next(); // the bidirectional class
        const decomposition = fields.next() orelse continue;
        try by_name.put(arena, name, entries.items.len);
        try entries.append(arena, .{ .code = code, .name = name, .category = category, .decomposition = decomposition });
    }
    var codes: std.AutoHashMapUnmanaged(u21, usize) = .empty;
    for (entries.items, 0..) |entry, index| try codes.put(arena, entry.code, index);
    const isLetter = struct {
        fn of(all: []const Entry, at: ?usize) bool {
            const index = at orelse return false;
            return all[index].category.len != 0 and all[index].category[0] == 'L';
        }
    }.of;

    var mappings: std.ArrayList(Mapping) = .empty;
    for (entries.items, 0..) |entry, index| {
        if (entry.code > 0xFFFF or !isLetter(entries.items, index)) continue;
        if (!mem.startsWith(u8, entry.name, "LATIN ") and !mem.startsWith(u8, entry.name, "GREEK ") and
            !mem.startsWith(u8, entry.name, "CYRILLIC ")) continue;
        var base: ?u21 = null;
        if (entry.decomposition.len != 0) {
            // A tagged decomposition is a compatibility one: no base.
            if (entry.decomposition[0] != '<') {
                const first_text = entry.decomposition[0 .. mem.indexOfScalar(u8, entry.decomposition, ' ') orelse entry.decomposition.len];
                const first = try std.fmt.parseInt(u21, first_text, 16);
                if (isLetter(entries.items, codes.get(first))) base = first;
            }
        } else if (mem.indexOf(u8, entry.name, " WITH ")) |with| {
            const stem = by_name.get(entry.name[0..with]);
            if (isLetter(entries.items, stem)) base = entries.items[stem.?].code;
        }
        if (base) |letter| try mappings.append(arena, .{ .from = entry.code, .to = letter });
    }
    sortMappings(mappings.items);
    return mappings.items;
}

/// One side of `mappings` as a `u16` array named `name`, twelve to a line.
fn writeColumn(arena: mem.Allocator, out: *std.ArrayList(u8), doc: []const u8, name: []const u8, mappings: []const Mapping, comptime side: enum { from, to }) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_]u16{{\n", .{ doc, name });
    for (mappings, 0..) |mapping, at| {
        const value = if (side == .from) mapping.from else mapping.to;
        if (at % 12 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>4},", .{value});
        if (at % 12 == 11 or at + 1 == mappings.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
}

/// The version CaseFolding.txt's first line names.
fn versionOf(folding: []const u8, path: []const u8) ![]const u8 {
    return versionNamed(folding, "# CaseFolding-", path);
}

/// The version a file's line starting with `prefix` names.
pub fn versionNamed(text: []const u8, comptime prefix: []const u8, path: []const u8) ![]const u8 {
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (mem.startsWith(u8, line, prefix)) return mem.trim(u8, line[prefix.len..], " .txt");
    }
    fatal("{s}: no version line", .{path});
}

/// The Emoji version emoji-data.txt names: "# Used with Emoji Version
/// 16.0 and ..." up to 16.0, "# Version: 17.0" since.
fn emojiVersion(text: []const u8, path: []const u8) ![]const u8 {
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        inline for (.{ "# Used with Emoji Version ", "# Version: " }) |prefix| {
            if (mem.startsWith(u8, line, prefix)) return mem.trim(u8, line[prefix.len..], " ");
        }
    }
    fatal("{s}: no version line", .{path});
}

/// CaseFolding.txt's C and S lines, sorted.
pub fn foldings(arena: mem.Allocator, folding: []const u8) ![]Mapping {
    var mappings: std.ArrayList(Mapping) = .empty;
    var lines = mem.splitScalar(u8, folding, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        const data = mem.trim(u8, line[0 .. mem.indexOfScalar(u8, line, '#') orelse line.len], " \t");
        if (data.len == 0) continue;
        var fields = mem.splitScalar(u8, data, ';');
        const from = mem.trim(u8, fields.next() orelse continue, " ");
        const status = mem.trim(u8, fields.next() orelse continue, " ");
        const to = mem.trim(u8, fields.next() orelse continue, " ");
        if (!mem.eql(u8, status, "C") and !mem.eql(u8, status, "S")) continue;
        try mappings.append(arena, .{
            .from = try std.fmt.parseInt(u21, from, 16),
            .to = try std.fmt.parseInt(u21, to, 16),
        });
    }
    sortMappings(mappings.items);
    return mappings.items;
}

/// UnicodeData.txt's simple case mapping in field `field` (12 upper case,
/// 13 lower case), for every character that has one, sorted.
fn caseMappings(arena: mem.Allocator, data: []const u8, field: usize) ![]Mapping {
    var mappings: std.ArrayList(Mapping) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const from = fields.next() orelse continue;
        var index: usize = 1;
        var value: []const u8 = "";
        while (fields.next()) |each| : (index += 1) {
            if (index == field) {
                value = each;
                break;
            }
        }
        if (value.len == 0) continue;
        try mappings.append(arena, .{
            .from = try std.fmt.parseInt(u21, from, 16),
            .to = try std.fmt.parseInt(u21, value, 16),
        });
    }
    sortMappings(mappings.items);
    return mappings.items;
}

/// UnicodeData.txt's simple title case (its fifteenth field) for every
/// character whose title case is not its upper case (its thirteenth),
/// sorted. A character with neither has none.
fn titleMappings(arena: mem.Allocator, data: []const u8) ![]Mapping {
    var mappings: std.ArrayList(Mapping) = .empty;
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields: [15][]const u8 = undefined;
        var split = mem.splitScalar(u8, line, ';');
        for (&fields) |*field| field.* = split.next() orelse fatal("UnicodeData.txt: a short line: {s}", .{line});
        const code = try std.fmt.parseInt(u21, fields[0], 16);
        const upper = if (fields[12].len != 0) try std.fmt.parseInt(u21, fields[12], 16) else code;
        // An empty title case field is the upper case.
        const title = if (fields[14].len != 0) try std.fmt.parseInt(u21, fields[14], 16) else upper;
        if (title != upper) try mappings.append(arena, .{ .from = code, .to = title });
    }
    sortMappings(mappings.items);
    return mappings.items;
}

/// One of SpecialCasing.txt's full mappings.
const SpecialEntry = struct {
    char: u21,
    lower: [3]u21,
    title: [3]u21,
    upper: [3]u21,
    name: []const u8,
};

/// What `specialCasings` reads.
const Specials = struct {
    full: []SpecialEntry,
    final_sigma: Mapping,
};

/// SpecialCasing.txt's lines without a condition, sorted, and the lower
/// case of its Final_Sigma line. The lines of a language are left out.
fn specialCasings(arena: mem.Allocator, text: []const u8) !Specials {
    var entries: std.ArrayList(SpecialEntry) = .empty;
    var final_sigma: ?Mapping = null;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const hash = mem.indexOfScalar(u8, raw, '#');
        const line = mem.trim(u8, raw[0 .. hash orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        var parts: [5][]const u8 = .{ "", "", "", "", "" };
        for (&parts) |*part| part.* = mem.trim(u8, fields.next() orelse break, " ");
        const code = try std.fmt.parseInt(u21, parts[0], 16);
        // A language's lines - which may map a character to nothing - are
        // not read.
        if (parts[4].len != 0 and !mem.eql(u8, parts[4], "Final_Sigma")) continue;
        const entry = SpecialEntry{
            .char = code,
            .lower = try fullOf(parts[1]),
            .title = try fullOf(parts[2]),
            .upper = try fullOf(parts[3]),
            .name = if (hash) |at| mem.trim(u8, raw[at + 1 ..], " \t\r") else "",
        };
        if (parts[4].len != 0) {
            if (final_sigma != null) fatal("SpecialCasing.txt: two Final_Sigma lines", .{});
            if (entry.lower[1] != 0) fatal("SpecialCasing.txt: a final sigma of more than one character", .{});
            final_sigma = .{ .from = code, .to = entry.lower[0] };
            continue;
        }
        try entries.append(arena, entry);
    }
    mem.sort(SpecialEntry, entries.items, {}, struct {
        fn lessThan(_: void, a: SpecialEntry, b: SpecialEntry) bool {
            return a.char < b.char;
        }
    }.lessThan);
    return .{ .full = entries.items, .final_sigma = final_sigma orelse fatal("SpecialCasing.txt: no Final_Sigma line", .{}) };
}

/// A mapping's code points, as many as three, the places behind 0.
fn fullOf(text: []const u8) ![3]u21 {
    var full: [3]u21 = .{ 0, 0, 0 };
    var count: usize = 0;
    var codes = mem.tokenizeScalar(u8, text, ' ');
    while (codes.next()) |code| : (count += 1) {
        if (count == 3) fatal("SpecialCasing.txt: a mapping of more than three characters: {s}", .{text});
        full[count] = try std.fmt.parseInt(u21, code, 16);
    }
    if (count == 0) fatal("SpecialCasing.txt: an empty mapping", .{});
    return full;
}

fn writeFull(arena: mem.Allocator, out: *std.ArrayList(u8), full: [3]u21) !void {
    try out.print(arena, ".{{ .first = 0x{X:0>4}", .{full[0]});
    if (full[1] != 0) try out.print(arena, ", .second = 0x{X:0>4}", .{full[1]});
    if (full[2] != 0) try out.print(arena, ", .third = 0x{X:0>4}", .{full[2]});
    try out.appendSlice(arena, " }");
}

/// The code points a derived property file gives the property `name`, as
/// sorted ranges.
fn propertyRanges(arena: mem.Allocator, text: []const u8, name: []const u8) ![]Range {
    var codes: std.ArrayList(u21) = .empty;
    var listing: Listing = .of(text);
    while (try listing.next()) |line| {
        if (!mem.eql(u8, line.fields[0], name)) continue;
        var code = line.first;
        while (true) : (code += 1) {
            try codes.append(arena, code);
            if (code == line.last) break;
        }
    }
    if (codes.items.len == 0) fatal("no code point has the property {s}", .{name});
    mem.sort(u21, codes.items, {}, std.sort.asc(u21));
    return rangesOf(arena, codes.items);
}

fn sortMappings(mappings: []Mapping) void {
    std.mem.sort(Mapping, mappings, {}, struct {
        fn lessThan(_: void, a: Mapping, b: Mapping) bool {
            return a.from < b.from;
        }
    }.lessThan);
}

/// The mappings as runs.
pub fn runsOf(arena: mem.Allocator, all: []const Mapping) ![]Run {
    var runs: std.ArrayList(Run) = .empty;
    var at: usize = 0;
    while (at < all.len) {
        const delta: i32 = @as(i32, all[at].to) - @as(i32, all[at].from);
        var count: usize = 1;
        var stride: u21 = 1;
        if (at + 1 < all.len) {
            const step = all[at + 1].from - all[at].from;
            const next_delta: i32 = @as(i32, all[at + 1].to) - @as(i32, all[at + 1].from);
            if ((step == 1 or step == 2) and next_delta == delta) {
                stride = step;
                count = 2;
                while (at + count < all.len and count < 255) : (count += 1) {
                    const here = all[at + count];
                    if (here.from - all[at + count - 1].from != stride) break;
                    if (@as(i32, here.to) - @as(i32, here.from) != delta) break;
                }
            }
        }
        try runs.append(arena, .{ .first = all[at].from, .count = @intCast(count), .stride = @intCast(stride), .delta = delta });
        at += count;
    }
    return runs.items;
}

pub fn writeRunType(arena: mem.Allocator, out: *std.ArrayList(u8)) !void {
    try out.appendSlice(arena,
        \\pub const Run = packed struct(u64) {
        \\    first: u21,
        \\    count: u8,
        \\    stride: u2,
        \\    delta: i32,
        \\    reserved: u1 = 0,
        \\};
        \\
    );
}

pub fn writeRuns(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, runs: []const Run) !void {
    try out.print(arena, "pub const {s} = [_]Run{{\n", .{name});
    for (runs) |run| {
        try out.print(arena, "    .{{ .first = 0x{X:0>4}, .count = {d}, .stride = {d}, .delta = {d} }},\n", .{ run.first, run.count, run.stride, run.delta });
    }
    try out.appendSlice(arena, "};\n");
}
