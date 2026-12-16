// SPDX-License-Identifier: MIT
//! Counter styles (CSS Counter Styles 3, since 1.41): the styles a page's
//! `@counter-style` rules define, the predefined ones, and the anonymous
//! ones of `symbols()`, worked out by name for `CounterStyle`.
//!
//! **The predefined styles** are rules of the library's own, as Blink
//! writes them (its `ua_counter_style_map.cc`): CSS Counter Styles 3 §6
//! and §7, `square`'s U+25A0, the Japanese styles `additive` over their
//! ideographs, the Chinese and Korean longhand styles and Ethiopic
//! numbering by an algorithm of their own (`css.CounterSystem`), and the
//! styles Blink keeps beyond the standard (`ethiopic-halehame*`,
//! `hangul`, `hangul-consonant`, `urdu`). Each is read only when a page
//! asks for it, as Blink reads them. `hebrew` and the Armenian styles
//! are Blink's algorithms too (`css.CounterSystem.hebrew`,
//! `.lower_armenian`, `.upper_armenian`): to 999999 and 99999999, where
//! the standard's additive tables end at 10999 and 9999. The symbols
//! Blink paints as shapes - `disc`, `circle`, `square`, the two
//! disclosure triangles and a rule that extends a triangle - are
//! `symbol_marker`.
//!
//! **A page's rules** count where they hold - at the top of a sheet or in
//! `@media`, `@supports` and `@layer` whose conditions hold - in the
//! cascade's sheets but a shadow tree's. Of the rules of a name the one in
//! the strongest layer wins, of those the last, as Blink lets a rule
//! replace another (`CounterStyleShouldOverride`); a rule its system
//! cannot do with (`symbols` too few, `additive-symbols` none, `extends`
//! with either) is none. Its name is a `<custom-ident>`, not `none`, nor
//! one of the six styles a page may not define again (`decimal`, `disc`,
//! `square`, `circle`, `disclosure-open`, `disclosure-closed`); a
//! predefined name is matched ASCII case-insensitively, others as
//! written. A descriptor that does not read is as if it were not written;
//! of two the later counts; one with `!important` is none.
//!
//! **`extends`** takes the extended style's system and symbols, and its
//! descriptors the rule does not write. A name nothing defines is
//! `decimal`; styles whose `extends` go round in a loop all extend
//! `decimal`. **`fallback`** is worked out for each style asked on its
//! own: the chain of fallbacks it starts, a style met again ending it in
//! null - `decimal` -, as Blink falls back to decimal once a fallback
//! comes round to a style it left.
//!
//! What is worked out is kept in blocks of the cascade's memory until the
//! sheets are put in order again (`clear`).

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const properties = @import("properties.zig");
const calc = @import("calc.zig");

pub const Error = error{OutOfMemory};

/// A predefined style: its name, and its rule's descriptors.
const Predefined = struct { []const u8, []const u8 };

/// The predefined styles, as Blink defines them (CSS Counter Styles 3
/// §6-7). `-internal-` systems are read in these rules alone.
pub const predefined = [_]Predefined{
    // §6.1 numeric.
    .{ "decimal", "system: numeric; symbols: '0' '1' '2' '3' '4' '5' '6' '7' '8' '9';" },
    .{ "decimal-leading-zero", "system: extends decimal; pad: 2 '0';" },
    .{ "arabic-indic", "system: numeric; symbols: '\\660' '\\661' '\\662' '\\663' '\\664' '\\665' '\\666' '\\667' '\\668' '\\669';" },
    .{ "armenian", "system: -internal-upper-armenian;" },
    .{ "upper-armenian", "system: -internal-upper-armenian;" },
    .{ "lower-armenian", "system: -internal-lower-armenian;" },
    .{ "bengali", "system: numeric; symbols: '\\9E6' '\\9E7' '\\9E8' '\\9E9' '\\9EA' '\\9EB' '\\9EC' '\\9ED' '\\9EE' '\\9EF';" },
    .{ "cambodian", "system: numeric; symbols: '\\17E0' '\\17E1' '\\17E2' '\\17E3' '\\17E4' '\\17E5' '\\17E6' '\\17E7' '\\17E8' '\\17E9';" },
    .{ "khmer", "system: extends cambodian;" },
    .{ "cjk-decimal", "system: numeric; range: 0 infinite; symbols: '\\3007' '\\4E00' '\\4E8C' '\\4E09' '\\56DB' '\\4E94' '\\516D' '\\4E03' '\\516B' '\\4E5D'; suffix: '\\3001';" },
    .{ "devanagari", "system: numeric; symbols: '\\966' '\\967' '\\968' '\\969' '\\96A' '\\96B' '\\96C' '\\96D' '\\96E' '\\96F';" },
    .{ "georgian", "system: additive; range: 1 19999; additive-symbols: 10000 '\\10F5', 9000 '\\10F0', 8000 '\\10EF', 7000 '\\10F4', 6000 '\\10EE', 5000 '\\10ED', 4000 '\\10EC', 3000 '\\10EB', 2000 '\\10EA', 1000 '\\10E9', 900 '\\10E8', 800 '\\10E7', 700 '\\10E6', 600 '\\10E5', 500 '\\10E4', 400 '\\10F3', 300 '\\10E2', 200 '\\10E1', 100 '\\10E0', 90 '\\10DF', 80 '\\10DE', 70 '\\10DD', 60 '\\10F2', 50 '\\10DC', 40 '\\10DB', 30 '\\10DA', 20 '\\10D9', 10 '\\10D8', 9 '\\10D7', 8 '\\10F1', 7 '\\10D6', 6 '\\10D5', 5 '\\10D4', 4 '\\10D3', 3 '\\10D2', 2 '\\10D1', 1 '\\10D0';" },
    .{ "gujarati", "system: numeric; symbols: '\\AE6' '\\AE7' '\\AE8' '\\AE9' '\\AEA' '\\AEB' '\\AEC' '\\AED' '\\AEE' '\\AEF';" },
    .{ "gurmukhi", "system: numeric; symbols: '\\A66' '\\A67' '\\A68' '\\A69' '\\A6A' '\\A6B' '\\A6C' '\\A6D' '\\A6E' '\\A6F';" },
    .{ "hebrew", "system: -internal-hebrew;" },
    .{ "kannada", "system: numeric; symbols: '\\CE6' '\\CE7' '\\CE8' '\\CE9' '\\CEA' '\\CEB' '\\CEC' '\\CED' '\\CEE' '\\CEF';" },
    .{ "lao", "system: numeric; symbols: '\\ED0' '\\ED1' '\\ED2' '\\ED3' '\\ED4' '\\ED5' '\\ED6' '\\ED7' '\\ED8' '\\ED9';" },
    .{ "malayalam", "system: numeric; symbols: '\\D66' '\\D67' '\\D68' '\\D69' '\\D6A' '\\D6B' '\\D6C' '\\D6D' '\\D6E' '\\D6F';" },
    .{ "mongolian", "system: numeric; symbols: '\\1810' '\\1811' '\\1812' '\\1813' '\\1814' '\\1815' '\\1816' '\\1817' '\\1818' '\\1819';" },
    .{ "myanmar", "system: numeric; symbols: '\\1040' '\\1041' '\\1042' '\\1043' '\\1044' '\\1045' '\\1046' '\\1047' '\\1048' '\\1049';" },
    .{ "oriya", "system: numeric; symbols: '\\B66' '\\B67' '\\B68' '\\B69' '\\B6A' '\\B6B' '\\B6C' '\\B6D' '\\B6E' '\\B6F';" },
    .{ "persian", "system: numeric; symbols: '\\6F0' '\\6F1' '\\6F2' '\\6F3' '\\6F4' '\\6F5' '\\6F6' '\\6F7' '\\6F8' '\\6F9';" },
    .{ "lower-roman", "system: additive; range: 1 3999; additive-symbols: 1000 m, 900 cm, 500 d, 400 cd, 100 c, 90 xc, 50 l, 40 xl, 10 x, 9 ix, 5 v, 4 iv, 1 i;" },
    .{ "upper-roman", "system: additive; range: 1 3999; additive-symbols: 1000 M, 900 CM, 500 D, 400 CD, 100 C, 90 XC, 50 L, 40 XL, 10 X, 9 IX, 5 V, 4 IV, 1 I;" },
    .{ "tamil", "system: numeric; symbols: '\\BE6' '\\BE7' '\\BE8' '\\BE9' '\\BEA' '\\BEB' '\\BEC' '\\BED' '\\BEE' '\\BEF';" },
    .{ "telugu", "system: numeric; symbols: '\\C66' '\\C67' '\\C68' '\\C69' '\\C6A' '\\C6B' '\\C6C' '\\C6D' '\\C6E' '\\C6F';" },
    .{ "thai", "system: numeric; symbols: '\\E50' '\\E51' '\\E52' '\\E53' '\\E54' '\\E55' '\\E56' '\\E57' '\\E58' '\\E59';" },
    .{ "tibetan", "system: numeric; symbols: '\\F20' '\\F21' '\\F22' '\\F23' '\\F24' '\\F25' '\\F26' '\\F27' '\\F28' '\\F29';" },
    // §6.2 alphabetic.
    .{ "lower-alpha", "system: alphabetic; symbols: a b c d e f g h i j k l m n o p q r s t u v w x y z;" },
    .{ "lower-latin", "system: extends lower-alpha;" },
    .{ "upper-alpha", "system: alphabetic; symbols: A B C D E F G H I J K L M N O P Q R S T U V W X Y Z;" },
    .{ "upper-latin", "system: extends upper-alpha;" },
    .{ "lower-greek", "system: alphabetic; symbols: '\\3B1' '\\3B2' '\\3B3' '\\3B4' '\\3B5' '\\3B6' '\\3B7' '\\3B8' '\\3B9' '\\3BA' '\\3BB' '\\3BC' '\\3BD' '\\3BE' '\\3BF' '\\3C0' '\\3C1' '\\3C3' '\\3C4' '\\3C5' '\\3C6' '\\3C7' '\\3C8' '\\3C9';" },
    .{ "hiragana", "system: alphabetic; symbols: '\\3042' '\\3044' '\\3046' '\\3048' '\\304A' '\\304B' '\\304D' '\\304F' '\\3051' '\\3053' '\\3055' '\\3057' '\\3059' '\\305B' '\\305D' '\\305F' '\\3061' '\\3064' '\\3066' '\\3068' '\\306A' '\\306B' '\\306C' '\\306D' '\\306E' '\\306F' '\\3072' '\\3075' '\\3078' '\\307B' '\\307E' '\\307F' '\\3080' '\\3081' '\\3082' '\\3084' '\\3086' '\\3088' '\\3089' '\\308A' '\\308B' '\\308C' '\\308D' '\\308F' '\\3090' '\\3091' '\\3092' '\\3093'; suffix: '\\3001';" },
    .{ "hiragana-iroha", "system: alphabetic; symbols: '\\3044' '\\308D' '\\306F' '\\306B' '\\307B' '\\3078' '\\3068' '\\3061' '\\308A' '\\306C' '\\308B' '\\3092' '\\308F' '\\304B' '\\3088' '\\305F' '\\308C' '\\305D' '\\3064' '\\306D' '\\306A' '\\3089' '\\3080' '\\3046' '\\3090' '\\306E' '\\304A' '\\304F' '\\3084' '\\307E' '\\3051' '\\3075' '\\3053' '\\3048' '\\3066' '\\3042' '\\3055' '\\304D' '\\3086' '\\3081' '\\307F' '\\3057' '\\3091' '\\3072' '\\3082' '\\305B' '\\3059'; suffix: '\\3001';" },
    .{ "katakana", "system: alphabetic; symbols: '\\30A2' '\\30A4' '\\30A6' '\\30A8' '\\30AA' '\\30AB' '\\30AD' '\\30AF' '\\30B1' '\\30B3' '\\30B5' '\\30B7' '\\30B9' '\\30BB' '\\30BD' '\\30BF' '\\30C1' '\\30C4' '\\30C6' '\\30C8' '\\30CA' '\\30CB' '\\30CC' '\\30CD' '\\30CE' '\\30CF' '\\30D2' '\\30D5' '\\30D8' '\\30DB' '\\30DE' '\\30DF' '\\30E0' '\\30E1' '\\30E2' '\\30E4' '\\30E6' '\\30E8' '\\30E9' '\\30EA' '\\30EB' '\\30EC' '\\30ED' '\\30EF' '\\30F0' '\\30F1' '\\30F2' '\\30F3'; suffix: '\\3001';" },
    .{ "katakana-iroha", "system: alphabetic; symbols: '\\30A4' '\\30ED' '\\30CF' '\\30CB' '\\30DB' '\\30D8' '\\30C8' '\\30C1' '\\30EA' '\\30CC' '\\30EB' '\\30F2' '\\30EF' '\\30AB' '\\30E8' '\\30BF' '\\30EC' '\\30BD' '\\30C4' '\\30CD' '\\30CA' '\\30E9' '\\30E0' '\\30A6' '\\30F0' '\\30CE' '\\30AA' '\\30AF' '\\30E4' '\\30DE' '\\30B1' '\\30D5' '\\30B3' '\\30A8' '\\30C6' '\\30A2' '\\30B5' '\\30AD' '\\30E6' '\\30E1' '\\30DF' '\\30B7' '\\30F1' '\\30D2' '\\30E2' '\\30BB' '\\30B9'; suffix: '\\3001';" },
    // §6.3 symbolic: Blink's square is U+25A0. Their markers are
    // painted as shapes (`symbolMarker`).
    .{ "disc", "system: cyclic; symbols: '\\2022'; suffix: ' ';" },
    .{ "circle", "system: cyclic; symbols: '\\25E6'; suffix: ' ';" },
    .{ "square", "system: cyclic; symbols: '\\25A0'; suffix: ' ';" },
    .{ "disclosure-open", "system: cyclic; symbols: '\\25BE'; suffix: ' ';" },
    .{ "disclosure-closed", "system: cyclic; symbols: '\\25B8'; suffix: ' ';" },
    // §6.4 fixed.
    .{ "cjk-earthly-branch", "system: fixed; symbols: '\\5B50' '\\4E11' '\\5BC5' '\\536F' '\\8FB0' '\\5DF3' '\\5348' '\\672A' '\\7533' '\\9149' '\\620C' '\\4EA5'; suffix: '\\3001'; fallback: cjk-decimal;" },
    .{ "cjk-heavenly-stem", "system: fixed; symbols: '\\7532' '\\4E59' '\\4E19' '\\4E01' '\\620A' '\\5DF1' '\\5E9A' '\\8F9B' '\\58EC' '\\7678'; suffix: '\\3001'; fallback: cjk-decimal;" },
    // §7.1.1 Japanese, additive.
    .{ "japanese-informal", "system: additive; range: -9999 9999; additive-symbols: 9000 '\\4E5D\\5343', 8000 '\\516B\\5343', 7000 '\\4E03\\5343', 6000 '\\516D\\5343', 5000 '\\4E94\\5343', 4000 '\\56DB\\5343', 3000 '\\4E09\\5343', 2000 '\\4E8C\\5343', 1000 '\\5343', 900 '\\4E5D\\767E', 800 '\\516B\\767E', 700 '\\4E03\\767E', 600 '\\516D\\767E', 500 '\\4E94\\767E', 400 '\\56DB\\767E', 300 '\\4E09\\767E', 200 '\\4E8C\\767E', 100 '\\767E', 90 '\\4E5D\\5341', 80 '\\516B\\5341', 70 '\\4E03\\5341', 60 '\\516D\\5341', 50 '\\4E94\\5341', 40 '\\56DB\\5341', 30 '\\4E09\\5341', 20 '\\4E8C\\5341', 10 '\\5341', 9 '\\4E5D', 8 '\\516B', 7 '\\4E03', 6 '\\516D', 5 '\\4E94', 4 '\\56DB', 3 '\\4E09', 2 '\\4E8C', 1 '\\4E00', 0 '\\3007'; suffix: '\\3001'; negative: '\\30DE\\30A4\\30CA\\30B9'; fallback: cjk-decimal;" },
    .{ "japanese-formal", "system: additive; range: -9999 9999; additive-symbols: 9000 '\\4E5D\\9621', 8000 '\\516B\\9621', 7000 '\\4E03\\9621', 6000 '\\516D\\9621', 5000 '\\4F0D\\9621', 4000 '\\56DB\\9621', 3000 '\\53C2\\9621', 2000 '\\5F10\\9621', 1000 '\\58F1\\9621', 900 '\\4E5D\\767E', 800 '\\516B\\767E', 700 '\\4E03\\767E', 600 '\\516D\\767E', 500 '\\4F0D\\767E', 400 '\\56DB\\767E', 300 '\\53C2\\767E', 200 '\\5F10\\767E', 100 '\\58F1\\767E', 90 '\\4E5D\\62FE', 80 '\\516B\\62FE', 70 '\\4E03\\62FE', 60 '\\516D\\62FE', 50 '\\4F0D\\62FE', 40 '\\56DB\\62FE', 30 '\\53C2\\62FE', 20 '\\5F10\\62FE', 10 '\\58F1\\62FE', 9 '\\4E5D', 8 '\\516B', 7 '\\4E03', 6 '\\516D', 5 '\\4F0D', 4 '\\56DB', 3 '\\53C2', 2 '\\5F10', 1 '\\58F1', 0 '\\96F6'; suffix: '\\3001'; negative: '\\30DE\\30A4\\30CA\\30B9'; fallback: cjk-decimal;" },
    // §7.1.2 Korean and §7.1.3 Chinese: their algorithms, every value.
    .{ "korean-hangul-formal", "system: -internal-korean-hangul-formal; suffix: ', '; negative: '\\B9C8\\C774\\B108\\C2A4  '; fallback: cjk-decimal;" },
    .{ "korean-hanja-informal", "system: -internal-korean-hanja-informal; suffix: ', '; negative: '\\B9C8\\C774\\B108\\C2A4  '; fallback: cjk-decimal;" },
    .{ "korean-hanja-formal", "system: -internal-korean-hanja-formal; suffix: ', '; negative: '\\B9C8\\C774\\B108\\C2A4  '; fallback: cjk-decimal;" },
    .{ "simp-chinese-informal", "system: -internal-simp-chinese-informal; suffix: '\\3001'; negative: '\\8D1F'; fallback: cjk-decimal;" },
    .{ "simp-chinese-formal", "system: -internal-simp-chinese-formal; suffix: '\\3001'; negative: '\\8D1F'; fallback: cjk-decimal;" },
    .{ "trad-chinese-informal", "system: -internal-trad-chinese-informal; suffix: '\\3001'; negative: '\\8CA0'; fallback: cjk-decimal;" },
    .{ "trad-chinese-formal", "system: -internal-trad-chinese-formal; suffix: '\\3001'; negative: '\\8CA0'; fallback: cjk-decimal;" },
    .{ "cjk-ideographic", "system: extends trad-chinese-informal;" },
    // §7.2 Ethiopic.
    .{ "ethiopic-numeric", "system: -internal-ethiopic-numeric; range: 1 infinite; suffix: '/ ';" },
    // Blink's beyond the standard.
    .{ "ethiopic-halehame", "system: alphabetic; symbols: '\\1200' '\\1208' '\\1210' '\\1218' '\\1220' '\\1228' '\\1230' '\\1240' '\\1260' '\\1270' '\\1280' '\\1290' '\\12A0' '\\12A8' '\\12C8' '\\12D0' '\\12D8' '\\12E8' '\\12F0' '\\1308' '\\1320' '\\1330' '\\1338' '\\1340' '\\1348' '\\1350'; suffix: '\\1366 ';" },
    .{ "ethiopic-halehame-am", "system: alphabetic; symbols: '\\1200' '\\1208' '\\1210' '\\1218' '\\1220' '\\1228' '\\1230' '\\1238' '\\1240' '\\1260' '\\1270' '\\1278' '\\1280' '\\1290' '\\1298' '\\12A0' '\\12A8' '\\12B8' '\\12C8' '\\12D0' '\\12D8' '\\12E0' '\\12E8' '\\12F0' '\\1300' '\\1308' '\\1320' '\\1328' '\\1330' '\\1338' '\\1340' '\\1348' '\\1350'; suffix: '\\1366 ';" },
    .{ "ethiopic-halehame-ti-er", "system: alphabetic; symbols: '\\1200' '\\1208' '\\1210' '\\1218' '\\1228' '\\1230' '\\1238' '\\1240' '\\1250' '\\1260' '\\1270' '\\1278' '\\1290' '\\1298' '\\12A0' '\\12A8' '\\12B8' '\\12C8' '\\12D0' '\\12D8' '\\12E0' '\\12E8' '\\12F0' '\\1300' '\\1308' '\\1320' '\\1328' '\\1330' '\\1338' '\\1348' '\\1350'; suffix: '\\1366 ';" },
    .{ "ethiopic-halehame-ti-et", "system: alphabetic; symbols: '\\1200' '\\1208' '\\1210' '\\1218' '\\1220' '\\1228' '\\1230' '\\1238' '\\1240' '\\1250' '\\1260' '\\1270' '\\1278' '\\1280' '\\1290' '\\1298' '\\12A0' '\\12A8' '\\12B8' '\\12C8' '\\12D0' '\\12D8' '\\12E0' '\\12E8' '\\12F0' '\\1300' '\\1308' '\\1320' '\\1328' '\\1330' '\\1338' '\\1340' '\\1348' '\\1350'; suffix: '\\1366 ';" },
    .{ "hangul", "system: alphabetic; symbols: '\\AC00' '\\B098' '\\B2E4' '\\B77C' '\\B9C8' '\\BC14' '\\C0AC' '\\C544' '\\C790' '\\CC28' '\\CE74' '\\D0C0' '\\D30C' '\\D558';" },
    .{ "hangul-consonant", "system: alphabetic; symbols: '\\3131' '\\3134' '\\3137' '\\3139' '\\3141' '\\3142' '\\3145' '\\3147' '\\3148' '\\314A' '\\314B' '\\314C' '\\314D' '\\314E';" },
    .{ "urdu", "system: extends persian;" },
};

/// The systems of the predefined styles alone (Blink's `-internal-`
/// keywords).
const internal_systems = [_]struct { []const u8, css.CounterSystem }{
    .{ "-internal-korean-hangul-formal", .korean_hangul_formal },
    .{ "-internal-korean-hanja-informal", .korean_hanja_informal },
    .{ "-internal-korean-hanja-formal", .korean_hanja_formal },
    .{ "-internal-simp-chinese-informal", .simp_chinese_informal },
    .{ "-internal-simp-chinese-formal", .simp_chinese_formal },
    .{ "-internal-trad-chinese-informal", .trad_chinese_informal },
    .{ "-internal-trad-chinese-formal", .trad_chinese_formal },
    .{ "-internal-ethiopic-numeric", .ethiopic_numeric },
    .{ "-internal-hebrew", .hebrew },
    .{ "-internal-lower-armenian", .lower_armenian },
    .{ "-internal-upper-armenian", .upper_armenian },
};

/// A predefined style's name as the library keeps it - in lower case -
/// for a name that matches one ASCII case-insensitively; null for any
/// other.
pub fn predefinedName(name: []const u8) ?[]const u8 {
    for (predefined) |p| {
        if (std.ascii.eqlIgnoreCase(name, p[0])) return p[0];
    }
    return null;
}

/// A name as styles are looked up by: a predefined one in lower case,
/// another as written.
pub fn canonical(name: []const u8) []const u8 {
    return predefinedName(name) orelse name;
}

/// The names a page's `@counter-style` may not take: `none`, and the six
/// styles CSS Counter Styles 3 §3 keeps (besides what a
/// `<custom-ident>` may not be).
fn reserved(name: []const u8) bool {
    for ([_][]const u8{ "none", "decimal", "disc", "square", "circle", "disclosure-open", "disclosure-closed" }) |word| {
        if (std.ascii.eqlIgnoreCase(name, word)) return true;
    }
    return !grammar.isCustomIdent(name, &.{});
}

/// A `@counter-style` rule's prelude: the name it defines, as styles are
/// looked up by; null where it defines none.
pub fn ruleName(values: *const syntax.Values, prelude: syntax.Range) ?[]const u8 {
    var cursor = syntax.Cursor.of(values, prelude);
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return null;
    const name = values.string(cursor.value().value);
    cursor.skip();
    cursor.skipWhitespace();
    if (!cursor.done() or reserved(name)) return null;
    return canonical(name);
}

/// Whether `name` is a `symbols()` function, as `ListStyleType.name`
/// holds one.
pub fn isSymbolsFunction(name: []const u8) bool {
    return name.len > 8 and std.ascii.startsWithIgnoreCase(name, "symbols(");
}

// --- the memory -------------------------------------------------------------------

/// Blocks of the cascade's memory what is worked out is made in, all
/// given back at once.
const Pool = struct {
    backing: Memory,
    blocks: List([]align(8) u8) = .{},
    /// How much of the last block is taken.
    used: usize = 0,

    const block_size = 2048;

    fn take(p: *Pool, bytes: usize) Error![*]align(8) u8 {
        const size = std.mem.alignForward(usize, @max(bytes, 1), 8);
        if (p.blocks.len > 0) {
            const last = p.blocks.items()[p.blocks.len - 1];
            if (p.used + size <= last.len) {
                const at: [*]align(8) u8 = @alignCast(last.ptr + p.used);
                p.used += size;
                return at;
            }
        }
        const room = @max(size, block_size);
        const block = p.backing.alloc(u64, room / 8 + 1) orelse return error.OutOfMemory;
        const bytes_of: []align(8) u8 = std.mem.sliceAsBytes(block);
        if (!p.blocks.append(p.backing, bytes_of)) {
            p.backing.free(u64, block);
            return error.OutOfMemory;
        }
        p.used = size;
        return bytes_of.ptr;
    }

    fn alloc(p: *Pool, comptime T: type, n: usize) Error![]T {
        if (n == 0) return &.{};
        const block = try p.take(n * @sizeOf(T));
        const items: [*]T = @ptrCast(block);
        return items[0..n];
    }

    fn create(p: *Pool, comptime T: type) Error!*T {
        return &(try p.alloc(T, 1))[0];
    }

    fn text(p: *Pool, bytes: []const u8) Error![*:0]const u8 {
        const room = try p.alloc(u8, bytes.len + 1);
        @memcpy(room[0..bytes.len], bytes);
        room[bytes.len] = 0;
        return room[0..bytes.len :0];
    }

    fn clear(p: *Pool) void {
        for (p.blocks.items()) |block| {
            const words: [*]u64 = @ptrCast(block.ptr);
            p.backing.free(u64, words[0 .. block.len / 8]);
        }
        p.blocks.deinit(p.backing);
        p.blocks = .{};
        p.used = 0;
    }
};

// --- the rules ----------------------------------------------------------------------

/// A page's `@counter-style` rule that holds: its name, where its block
/// is, and how strong it is - its origin and its layer's rank, the later
/// of two as strong winning.
pub const Author = struct {
    name: []const u8,
    values: *const syntax.Values,
    block: syntax.Range,
    rank: u32,
};

/// A style worked out but for its fallback: what `extends` gives it, and
/// its fallback's name.
const Base = struct {
    name: []const u8,
    style: css.CounterStyle,
    fallback: []const u8 = "decimal",
    resolving: bool = true,
    /// A disclosure triangle's style, or one that extends it: its
    /// markers painted as the triangle, and those of a rule that extends
    /// it so too.
    triangle: bool = false,
};

/// Whether `name`'s markers are a symbol Blink paints as a shape: a
/// bullet, or a disclosure triangle (`.triangle`). A page may not define
/// these names again (`reserved`).
fn symbolMarker(name: []const u8) ?enum { bullet, triangle } {
    for ([_][]const u8{ "disc", "circle", "square" }) |n| {
        if (std.mem.eql(u8, name, n)) return .bullet;
    }
    if (std.mem.eql(u8, name, "disclosure-open") or std.mem.eql(u8, name, "disclosure-closed")) return .triangle;
    return null;
}

/// A style answered, its fallbacks worked out.
const Answer = struct {
    name: []const u8,
    style: ?*const css.CounterStyle,
};

/// The counter styles of a cascade: its sheets' rules, gathered once
/// they are asked about, and what was worked out of them.
pub const Rules = struct {
    pool: Pool,
    authors: List(Author) = .{},
    gathered: bool = false,
    bases: List(*Base) = .{},
    answers: List(Answer) = .{},

    pub fn init(backing: Memory) Rules {
        return .{ .pool = .{ .backing = backing } };
    }

    fn memory(r: *Rules) Memory {
        return r.pool.backing;
    }

    /// Everything given back: the sheets are put in order again.
    pub fn clear(r: *Rules) void {
        const m = r.memory();
        r.authors.deinit(m);
        r.bases.deinit(m);
        r.answers.deinit(m);
        r.authors = .{};
        r.bases = .{};
        r.answers = .{};
        r.gathered = false;
        r.pool.clear();
    }

    /// A rule of the page that holds, in the order of the cascade's
    /// sheets; one that defines no name is passed over.
    pub fn add(r: *Rules, values: *const syntax.Values, prelude: syntax.Range, block: syntax.Range, rank: u32) Error!void {
        const name = ruleName(values, prelude) orelse return;
        if (!r.authors.append(r.memory(), .{ .name = name, .values = values, .block = block, .rank = rank })) return error.OutOfMemory;
    }

    /// The style `name` names - a page's, a predefined one, or a
    /// `symbols()` function -, its fallbacks worked out; null for a name
    /// nothing defines.
    pub fn style(r: *Rules, name_given: []const u8) Error!?*const css.CounterStyle {
        const name = if (isSymbolsFunction(name_given)) name_given else canonical(name_given);
        for (r.answers.items()) |a| {
            if (std.mem.eql(u8, a.name, name)) return a.style;
        }
        const answer: ?*const css.CounterStyle = if (isSymbolsFunction(name))
            try r.anonymous(name)
        else switch (try r.resolve(name)) {
            .base => |b| try r.chain(b),
            .unknown, .cycle => null,
        };
        const kept = try r.pool.text(name);
        if (!r.answers.append(r.memory(), .{ .name = std.mem.span(kept), .style = answer })) return error.OutOfMemory;
        return answer;
    }

    /// `base` with its chain of fallbacks, each a copy of its own: a
    /// style met before in it, or `decimal`, ends it in null.
    fn chain(r: *Rules, base: *const Base) Error!*const css.CounterStyle {
        var seen: [32]*const Base = undefined;
        var n: usize = 0;
        const first = try r.pool.create(css.CounterStyle);
        var made = first;
        var at = base;
        while (true) {
            made.* = at.style;
            made.fallback = null;
            seen[n] = at;
            n += 1;
            if (std.mem.eql(u8, at.fallback, "decimal") or n == seen.len) break;
            const next = switch (try r.resolve(at.fallback)) {
                .base => |b| b,
                .unknown, .cycle => break,
            };
            if (std.mem.indexOfScalar(*const Base, seen[0..n], next) != null) break;
            const after = try r.pool.create(css.CounterStyle);
            made.fallback = after;
            made = after;
            at = next;
        }
        return first;
    }

    const Outcome = union(enum) {
        base: *Base,
        unknown,
        /// Met while it was worked out: a loop of `extends` that begins
        /// at it.
        cycle: *Base,
    };

    /// The style of a name but its fallback, `extends` worked out.
    fn resolve(r: *Rules, name: []const u8) Error!Outcome {
        for (r.bases.items()) |b| {
            if (!std.mem.eql(u8, b.name, name)) continue;
            return if (b.resolving) .{ .cycle = b } else .{ .base = b };
        }
        var read = try r.descriptorsOf(name) orelse return .unknown;
        defer read.deinit(r.memory());
        const d = &read.d;
        const base = try r.pool.create(Base);
        base.* = .{ .name = std.mem.span(try r.pool.text(name)), .style = .{} };
        base.style.name = base.name.ptr[0..base.name.len :0];
        if (!r.bases.append(r.memory(), base)) return error.OutOfMemory;
        var cycle: ?*Base = null;
        if (d.extends) |target| {
            const extended: *const Base = switch (try r.resolve(target)) {
                .base => |b| b,
                .unknown => try r.decimal(),
                .cycle => |start| blk: {
                    cycle = start;
                    break :blk try r.decimal();
                },
            };
            const e = extended.style;
            base.style.system = e.system;
            base.style.first_value = e.first_value;
            base.style.symbol_count = e.symbol_count;
            base.style.symbols = e.symbols;
            base.style.additive_count = e.additive_count;
            base.style.additive_symbols = e.additive_symbols;
            base.style.negative_before = e.negative_before;
            base.style.negative_after = e.negative_after;
            base.style.prefix = e.prefix;
            base.style.suffix = e.suffix;
            base.style.range_count = e.range_count;
            base.style.ranges = e.ranges;
            base.style.pad_length = e.pad_length;
            base.style.pad_symbol = e.pad_symbol;
            base.style.speak_as = e.speak_as;
            // Chrome 159 paints the markers of a rule that extends a
            // triangle as the triangle, those of one that extends a
            // bullet as text.
            base.style.symbol_marker = extended.triangle;
            base.triangle = extended.triangle;
            base.fallback = extended.fallback;
        } else {
            base.style.system = d.system orelse .symbolic;
            base.style.first_value = d.first_value;
            if (d.symbols) |list| {
                base.style.symbol_count = @intCast(list.len);
                base.style.symbols = list.ptr;
            }
            if (d.additive) |list| {
                base.style.additive_count = @intCast(list.len);
                base.style.additive_symbols = list.ptr;
            }
        }
        if (d.negative) |n| {
            base.style.negative_before = n[0];
            base.style.negative_after = n[1];
        }
        if (d.prefix) |p| base.style.prefix = p;
        if (d.suffix) |s| base.style.suffix = s;
        if (d.range) |list| {
            base.style.range_count = @intCast(list.len);
            base.style.ranges = if (list.len == 0) null else list.ptr;
        }
        if (d.pad) |p| {
            base.style.pad_length = p.length;
            base.style.pad_symbol = p.symbol;
        }
        if (d.speak_as) |s| base.style.speak_as = s;
        if (symbolMarker(name)) |kind| {
            base.style.symbol_marker = true;
            base.triangle = kind == .triangle;
        }
        if (d.fallback) |f| base.fallback = std.mem.span(try r.pool.text(f));
        base.resolving = false;
        if (cycle) |start| if (start != base) return .{ .cycle = start };
        return .{ .base = base };
    }

    fn decimal(r: *Rules) Error!*const Base {
        return switch (try r.resolve("decimal")) {
            .base => |b| b,
            // The library's own rule reads.
            .unknown, .cycle => unreachable,
        };
    }

    const Read = struct {
        d: Descriptors,
        /// The values of a predefined rule's text, read for it.
        own: ?syntax.Values = null,

        fn deinit(read: *Read, m: Memory) void {
            if (read.own) |*v| v.deinit(m);
        }
    };

    /// The descriptors of the rule that defines `name`: the strongest of
    /// the page's that its system can do with, else the predefined one;
    /// null where none does.
    fn descriptorsOf(r: *Rules, name: []const u8) Error!?Read {
        const m = r.memory();
        var tried: List(usize) = .{};
        defer tried.deinit(m);
        while (true) {
            var best: ?usize = null;
            var i = r.authors.len;
            while (i > 0) {
                i -= 1;
                const a = r.authors.items()[i];
                if (!std.mem.eql(u8, a.name, name)) continue;
                if (std.mem.indexOfScalar(usize, tried.items(), i) != null) continue;
                if (best == null or a.rank > r.authors.items()[best.?].rank) best = i;
            }
            const at = best orelse break;
            if (!tried.append(m, at)) return error.OutOfMemory;
            const a = r.authors.items()[at];
            if (try r.readDescriptors(a.values, a.block, false)) |d| return .{ .d = d };
        }
        for (predefined) |p| {
            if (!std.mem.eql(u8, p[0], name)) continue;
            var values = try syntax.read(m, p[1], .{});
            errdefer values.deinit(m);
            const d = try r.readDescriptors(&values, values.all(), true) orelse {
                values.deinit(m);
                return null;
            };
            return .{ .d = d, .own = values };
        }
        return null;
    }

    /// The descriptors of a rule's block, those it does not write null;
    /// null where its system cannot do with its symbols (Blink's
    /// `HasValidSymbols`).
    fn readDescriptors(r: *Rules, values: *const syntax.Values, block: syntax.Range, user_agent: bool) Error!?Descriptors {
        const m = r.memory();
        var items: List(syntax.Item) = .{};
        defer items.deinit(m);
        try syntax.blockContents(m, values, block, &items);
        var reader = Reader{ .r = r, .values = values };
        defer reader.store.deinit(m);
        var d = Descriptors{};
        var buffer: [24]u8 = undefined;
        for (items.items()) |item| {
            if (item.kind != .declaration or item.important) continue;
            const descriptor = std.meta.stringToEnum(Descriptor, lowerName(values.string(item.name), &buffer)) orelse continue;
            try reader.descriptor(&d, descriptor, item.prelude, user_agent);
        }
        const symbols: usize = if (d.symbols) |s| s.len else 0;
        const sound = if (d.extends != null)
            d.symbols == null and d.additive == null
        else switch (d.system orelse .symbolic) {
            .cyclic, .fixed, .symbolic => symbols >= 1,
            .numeric, .alphabetic => symbols >= 2,
            .additive => if (d.additive) |a| a.len >= 1 else false,
            else => true,
        };
        return if (sound) d else null;
    }

    /// The anonymous style of a `symbols()` function (§6.1): its system -
    /// `symbolic` where it names none -, its symbols, no prefix, a space
    /// after, `fixed` from 1, the fallback decimal. Null for one that does
    /// not read as Chrome 159 reads it: strings alone, two at least for
    /// `numeric` and `alphabetic`.
    fn anonymous(r: *Rules, name: []const u8) Error!?*const css.CounterStyle {
        const m = r.memory();
        var values = try syntax.read(m, name, .{});
        defer values.deinit(m);
        var cursor = syntax.Cursor.of(&values, values.all());
        if (cursor.kind() != .function) return null;
        const function = cursor.at;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return null;
        var inside = syntax.Cursor.of(&values, syntax.inside(&values, function));
        inside.skipWhitespace();
        var system: css.CounterSystem = .symbolic;
        if (inside.kind() == .ident) {
            const word = values.string(inside.value().value);
            system = for ([_]css.CounterSystem{ .cyclic, .numeric, .alphabetic, .symbolic, .fixed }) |s| {
                if (std.ascii.eqlIgnoreCase(word, @tagName(s))) break s;
            } else return null;
            inside.skip();
        }
        var symbols: List([*:0]const u8) = .{};
        defer symbols.deinit(m);
        while (true) {
            inside.skipWhitespace();
            if (inside.done()) break;
            if (inside.kind() != .string) return null;
            if (!symbols.append(m, try r.pool.text(values.string(inside.value().value)))) return error.OutOfMemory;
            inside.skip();
        }
        const least: usize = if (system == .numeric or system == .alphabetic) 2 else 1;
        if (symbols.len < least) return null;
        const list = try r.pool.alloc([*:0]const u8, symbols.len);
        @memcpy(list, symbols.items());
        const made = try r.pool.create(css.CounterStyle);
        made.* = .{
            .name = try r.pool.text(name),
            .system = system,
            .symbol_count = @intCast(list.len),
            .symbols = list.ptr,
            .suffix = " ",
        };
        return made;
    }
};

/// The descriptors of `@counter-style` (§3), as Blink reads them.
const Descriptor = enum { system, symbols, @"additive-symbols", negative, prefix, suffix, range, pad, fallback, @"speak-as" };

/// A name in lower case, in `buffer`; one too long for it as it is (no
/// descriptor is that long).
fn lowerName(name: []const u8, buffer: []u8) []const u8 {
    if (name.len > buffer.len) return name;
    return std.ascii.lowerString(buffer[0..name.len], name);
}

/// A rule's descriptors as written; null where not, or where they did
/// not read.
const Descriptors = struct {
    system: ?css.CounterSystem = null,
    /// `system: extends`'s style, as styles are looked up by.
    extends: ?[]const u8 = null,
    first_value: i32 = 1,
    symbols: ?[]const [*:0]const u8 = null,
    additive: ?[]const css.AdditiveSymbol = null,
    negative: ?[2][*:0]const u8 = null,
    prefix: ?[*:0]const u8 = null,
    suffix: ?[*:0]const u8 = null,
    /// `auto` is an empty list.
    range: ?[]const [2]i32 = null,
    pad: ?struct { length: u32, symbol: [*:0]const u8 } = null,
    fallback: ?[]const u8 = null,
    speak_as: ?css.SpeakAs = null,
};

const system_grammar = grammar.compile("cyclic | numeric | alphabetic | symbolic | additive | fixed <integer>? | extends <custom-ident !none>");
const symbols_grammar = grammar.compile("[ <string> | <custom-ident> ]+");
const additive_grammar = grammar.compile("[ <integer [0,∞]> && [ <string> | <custom-ident> ] ]#");
const negative_grammar = grammar.compile("[ <string> | <custom-ident> ] [ <string> | <custom-ident> ]?");
const symbol_grammar = grammar.compile("<string> | <custom-ident>");
const range_grammar = grammar.compile("auto | [ [ <integer> | infinite ]{2} ]#");
const pad_grammar = grammar.compile("<integer [0,∞]> && [ <string> | <custom-ident> ]");
const fallback_grammar = grammar.compile("<custom-ident !none>");
const speak_as_grammar = grammar.compile("auto | bullets | numbers | words | spell-out | <custom-ident !none>");

const Reader = struct {
    r: *Rules,
    values: *const syntax.Values,
    store: grammar.Store = .{},

    /// The matches of `range` against `node`; null when it does not
    /// match. They stay until the next call.
    fn match(reader: *Reader, node: *const grammar.Node, range: syntax.Range) Error!?[]const Match {
        const trimmed = syntax.trim(reader.values, range);
        if (trimmed.isEmpty()) return null;
        reader.store.matches.len = 0;
        var matcher = grammar.Matcher{ .values = reader.values, .store = &reader.store, .memory = reader.r.memory(), .lookup = properties.grammars };
        if (!try matcher.matchAll(node, trimmed)) return null;
        return reader.store.matches.items();
    }

    fn leaves(matches: []const Match, out: []Match) []Match {
        var n: usize = 0;
        for (matches) |m| {
            if (m.role != .leaf or n == out.len) continue;
            out[n] = m;
            n += 1;
        }
        return out[0..n];
    }

    /// A leaf's text: a string's, an identifier's.
    fn textOf(reader: *Reader, m: Match) []const u8 {
        return reader.values.string(reader.values.items()[m.start].value);
    }

    fn symbolOf(reader: *Reader, m: Match) Error![*:0]const u8 {
        return reader.r.pool.text(reader.textOf(m));
    }

    fn isWord(m: Match, word: []const u8) bool {
        return m.node.kind == .keyword and std.ascii.eqlIgnoreCase(m.node.text, word);
    }

    /// An `<integer>`, a math function's rounded, held within an i32.
    fn integerOf(reader: *Reader, m: Match) Error!i32 {
        var n: f64 = reader.values.items()[m.start].number;
        if (m.is_calc) {
            const env = calc.Environment{};
            var scratch: calc.Tree = .{};
            defer scratch.deinit(reader.r.memory());
            const root = calc.simplify(&reader.store.tree, m.payload, &scratch, reader.r.memory(), .{ .environment = &env }) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Complex => return 0,
            };
            const numeric = calc.numeric(&scratch, root) orelse return 0;
            n = if (std.math.isNan(numeric.number)) 0 else @round(numeric.number);
        }
        return @intFromFloat(@max(@as(f64, std.math.minInt(i32)), @min(@as(f64, std.math.maxInt(i32)), n)));
    }

    fn descriptor(reader: *Reader, d: *Descriptors, which: Descriptor, value: syntax.Range, user_agent: bool) Error!void {
        const pool = &reader.r.pool;
        var room: [4]Match = undefined;
        switch (which) {
            .system => {
                if (user_agent) {
                    var cursor = syntax.Cursor.of(reader.values, syntax.trim(reader.values, value));
                    if (cursor.kind() == .ident) {
                        const word = reader.values.string(cursor.value().value);
                        for (internal_systems) |s| if (std.mem.eql(u8, word, s[0])) {
                            d.system = s[1];
                            d.extends = null;
                            return;
                        };
                    }
                }
                const matches = try reader.match(&system_grammar, value) orelse return;
                const l = leaves(matches, &room);
                const word = l[0].node.text;
                d.extends = null;
                d.first_value = 1;
                if (std.ascii.eqlIgnoreCase(word, "extends")) {
                    d.system = null;
                    d.extends = std.mem.span(try pool.text(canonical(reader.textOf(l[1]))));
                    return;
                }
                d.system = for ([_]css.CounterSystem{ .cyclic, .numeric, .alphabetic, .symbolic, .additive, .fixed }) |s| {
                    if (std.ascii.eqlIgnoreCase(word, @tagName(s))) break s;
                } else return;
                if (d.system == .fixed and l.len > 1) d.first_value = try reader.integerOf(l[1]);
            },
            .symbols => {
                const matches = try reader.match(&symbols_grammar, value) orelse return;
                var n: usize = 0;
                for (matches) |m| n += @intFromBool(m.role == .leaf);
                const list = try pool.alloc([*:0]const u8, n);
                n = 0;
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    list[n] = try reader.symbolOf(m);
                    n += 1;
                }
                d.symbols = list;
            },
            .@"additive-symbols" => {
                const matches = try reader.match(&additive_grammar, value) orelse return;
                var n: usize = 0;
                for (matches) |m| n += @intFromBool(m.role == .leaf and m.node.kind == .basic and m.node.basic == .integer);
                const list = try pool.alloc(css.AdditiveSymbol, n);
                n = 0;
                var weight: ?u32 = null;
                var symbol: ?[*:0]const u8 = null;
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    if (m.node.kind == .basic and m.node.basic == .integer) {
                        weight = @intCast(@max(0, try reader.integerOf(m)));
                    } else symbol = try reader.symbolOf(m);
                    if (weight != null and symbol != null) {
                        // The weights fall, each below the one before.
                        if (n > 0 and weight.? >= list[n - 1].weight) return;
                        list[n] = .{ .weight = weight.?, .symbol = symbol.? };
                        n += 1;
                        weight = null;
                        symbol = null;
                    }
                }
                d.additive = list[0..n];
            },
            .negative => {
                const matches = try reader.match(&negative_grammar, value) orelse return;
                const l = leaves(matches, &room);
                d.negative = .{ try reader.symbolOf(l[0]), if (l.len > 1) try reader.symbolOf(l[1]) else "" };
            },
            .prefix, .suffix => {
                const matches = try reader.match(&symbol_grammar, value) orelse return;
                const text = try reader.symbolOf(leaves(matches, &room)[0]);
                if (which == .prefix) d.prefix = text else d.suffix = text;
            },
            .range => {
                const matches = try reader.match(&range_grammar, value) orelse return;
                var n: usize = 0;
                for (matches) |m| n += @intFromBool(m.role == .leaf);
                if (n == 1) {
                    d.range = &.{};
                    return;
                }
                const list = try pool.alloc([2]i32, n / 2);
                var k: usize = 0;
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    const v: i32 = if (isWord(m, "infinite"))
                        (if (k % 2 == 0) std.math.minInt(i32) else std.math.maxInt(i32))
                    else
                        try reader.integerOf(m);
                    list[k / 2][k % 2] = v;
                    k += 1;
                }
                for (list) |bounds| if (bounds[0] > bounds[1]) return;
                d.range = list;
            },
            .pad => {
                const matches = try reader.match(&pad_grammar, value) orelse return;
                var length: u32 = 0;
                var symbol: [*:0]const u8 = "";
                for (leaves(matches, &room)) |m| {
                    if (m.node.kind == .basic and m.node.basic == .integer) {
                        length = @intCast(@max(0, try reader.integerOf(m)));
                    } else symbol = try reader.symbolOf(m);
                }
                d.pad = .{ .length = length, .symbol = symbol };
            },
            .fallback => {
                const matches = try reader.match(&fallback_grammar, value) orelse return;
                d.fallback = canonical(reader.textOf(leaves(matches, &room)[0]));
            },
            .@"speak-as" => {
                const matches = try reader.match(&speak_as_grammar, value) orelse return;
                const m = leaves(matches, &room)[0];
                d.speak_as = if (m.node.kind != .keyword) .auto else for ([_]css.SpeakAs{ .auto, .bullets, .numbers, .words }) |s| {
                    if (std.ascii.eqlIgnoreCase(m.node.text, @tagName(s))) break s;
                } else .spell_out;
            },
        }
    }
};

test "a predefined name in lower case, another as written" {
    const t = std.testing;
    try t.expectEqualStrings("lower-roman", canonical("Lower-ROMAN"));
    try t.expectEqualStrings("Custom-Style", canonical("Custom-Style"));
    try t.expect(predefinedName("Ethiopic-Halehame-TI-ER") != null);
    try t.expect(isSymbolsFunction("symbols(\"*\")"));
    try t.expect(!isSymbolsFunction("symbols"));
}
