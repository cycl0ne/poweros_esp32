// SPDX-License-Identifier: MIT
//! Counter styles in list markers and `counter()` (html.library 1.71,
//! css.library 1.41's `CounterStyle`), against Chrome 159.0.8154.58
//! headless: the marker of every predefined style at 0, 1, 7, 12, 99,
//! 1234, -5, 10000, 12345 and 101 as its accessibility tree names it;
//! and the inside markers of the ASCII styles and of `@counter-style`
//! rules and `symbols()` - prefix, suffix, pad, negative, range,
//! fallback, `extends` in a loop, a rule in `@media` - with their widths
//! in Ahem at 20px, where every character is an em as `seam.Fixed`'s at
//! a share of 64 is. `hebrew` past 10999 and the Armenian styles past
//! 9999 by Blink's algorithms (css.library 1.41's
//! `css.CounterSystem.hebrew`, `.lower_armenian`, `.upper_armenian`).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const counters = @import("../page/counters.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{ .share = 64 },

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(4000, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }
};

/// A list of `style` with an item of each value, in a page's markup.
fn list(w: *std.Io.Writer, style: []const u8, values: []const i32) !void {
    try w.print("<ol style='list-style-type:{s}'>", .{style});
    for (values) |v| try w.print("<li value={d}>x", .{v});
    try w.writeAll("</ol>");
}

const predefined_values = [_]i32{ 0, 1, 7, 12, 99, 1234, -5, 10000, 12345, 101 };

/// Chrome 159's markers of each predefined style at `predefined_values`.
const predefined = [_]struct { []const u8, [predefined_values.len][]const u8 }{
    .{ "decimal", .{ "0. ", "1. ", "7. ", "12. ", "99. ", "1234. ", "-5. ", "10000. ", "12345. ", "101. " } },
    .{ "decimal-leading-zero", .{ "00. ", "01. ", "07. ", "12. ", "99. ", "1234. ", "-5. ", "10000. ", "12345. ", "101. " } },
    .{ "arabic-indic", .{ "٠. ", "١. ", "٧. ", "١٢. ", "٩٩. ", "١٢٣٤. ", "-٥. ", "١٠٠٠٠. ", "١٢٣٤٥. ", "١٠١. " } },
    .{ "armenian", .{ "0. ", "Ա. ", "Է. ", "ԺԲ. ", "ՂԹ. ", "ՌՄԼԴ. ", "-5. ", "Ա̂. ", "Ա̂ՍՅԽԵ. ", "ՃԱ. " } },
    .{ "upper-armenian", .{ "0. ", "Ա. ", "Է. ", "ԺԲ. ", "ՂԹ. ", "ՌՄԼԴ. ", "-5. ", "Ա̂. ", "Ա̂ՍՅԽԵ. ", "ՃԱ. " } },
    .{ "lower-armenian", .{ "0. ", "ա. ", "է. ", "ժբ. ", "ղթ. ", "ռմլդ. ", "-5. ", "ա̂. ", "ա̂սյխե. ", "ճա. " } },
    .{ "bengali", .{ "০. ", "১. ", "৭. ", "১২. ", "৯৯. ", "১২৩৪. ", "-৫. ", "১০০০০. ", "১২৩৪৫. ", "১০১. " } },
    .{ "cambodian", .{ "០. ", "១. ", "៧. ", "១២. ", "៩៩. ", "១២៣៤. ", "-៥. ", "១០០០០. ", "១២៣៤៥. ", "១០១. " } },
    .{ "khmer", .{ "០. ", "១. ", "៧. ", "១២. ", "៩៩. ", "១២៣៤. ", "-៥. ", "១០០០០. ", "១២៣៤៥. ", "១០១. " } },
    .{ "cjk-decimal", .{ "〇、", "一、", "七、", "一二、", "九九、", "一二三四、", "-5、", "一〇〇〇〇、", "一二三四五、", "一〇一、" } },
    .{ "devanagari", .{ "०. ", "१. ", "७. ", "१२. ", "९९. ", "१२३४. ", "-५. ", "१००००. ", "१२३४५. ", "१०१. " } },
    .{ "georgian", .{ "0. ", "ა. ", "ზ. ", "იბ. ", "ჟთ. ", "ჩსლდ. ", "-5. ", "ჵ. ", "ჵცტმე. ", "რა. " } },
    .{ "gujarati", .{ "૦. ", "૧. ", "૭. ", "૧૨. ", "૯૯. ", "૧૨૩૪. ", "-૫. ", "૧૦૦૦૦. ", "૧૨૩૪૫. ", "૧૦૧. " } },
    .{ "gurmukhi", .{ "੦. ", "੧. ", "੭. ", "੧੨. ", "੯੯. ", "੧੨੩੪. ", "-੫. ", "੧੦੦੦੦. ", "੧੨੩੪੫. ", "੧੦੧. " } },
    .{ "hebrew", .{ "אפס. ", "א. ", "ז. ", "יב. ", "צט. ", "א׳רלד. ", "-5. ", "י׳. ", "יב׳שמה. ", "קא. " } },
    .{ "kannada", .{ "೦. ", "೧. ", "೭. ", "೧೨. ", "೯೯. ", "೧೨೩೪. ", "-೫. ", "೧೦೦೦೦. ", "೧೨೩೪೫. ", "೧೦೧. " } },
    .{ "lao", .{ "໐. ", "໑. ", "໗. ", "໑໒. ", "໙໙. ", "໑໒໓໔. ", "-໕. ", "໑໐໐໐໐. ", "໑໒໓໔໕. ", "໑໐໑. " } },
    .{ "malayalam", .{ "൦. ", "൧. ", "൭. ", "൧൨. ", "൯൯. ", "൧൨൩൪. ", "-൫. ", "൧൦൦൦൦. ", "൧൨൩൪൫. ", "൧൦൧. " } },
    .{ "mongolian", .{ "᠐. ", "᠑. ", "᠗. ", "᠑᠒. ", "᠙᠙. ", "᠑᠒᠓᠔. ", "-᠕. ", "᠑᠐᠐᠐᠐. ", "᠑᠒᠓᠔᠕. ", "᠑᠐᠑. " } },
    .{ "myanmar", .{ "၀. ", "၁. ", "၇. ", "၁၂. ", "၉၉. ", "၁၂၃၄. ", "-၅. ", "၁၀၀၀၀. ", "၁၂၃၄၅. ", "၁၀၁. " } },
    .{ "oriya", .{ "୦. ", "୧. ", "୭. ", "୧୨. ", "୯୯. ", "୧୨୩୪. ", "-୫. ", "୧୦୦୦୦. ", "୧୨୩୪୫. ", "୧୦୧. " } },
    .{ "persian", .{ "۰. ", "۱. ", "۷. ", "۱۲. ", "۹۹. ", "۱۲۳۴. ", "-۵. ", "۱۰۰۰۰. ", "۱۲۳۴۵. ", "۱۰۱. " } },
    .{ "lower-roman", .{ "0. ", "i. ", "vii. ", "xii. ", "xcix. ", "mccxxxiv. ", "-5. ", "10000. ", "12345. ", "ci. " } },
    .{ "upper-roman", .{ "0. ", "I. ", "VII. ", "XII. ", "XCIX. ", "MCCXXXIV. ", "-5. ", "10000. ", "12345. ", "CI. " } },
    .{ "tamil", .{ "௦. ", "௧. ", "௭. ", "௧௨. ", "௯௯. ", "௧௨௩௪. ", "-௫. ", "௧௦௦௦௦. ", "௧௨௩௪௫. ", "௧௦௧. " } },
    .{ "telugu", .{ "౦. ", "౧. ", "౭. ", "౧౨. ", "౯౯. ", "౧౨౩౪. ", "-౫. ", "౧౦౦౦౦. ", "౧౨౩౪౫. ", "౧౦౧. " } },
    .{ "thai", .{ "๐. ", "๑. ", "๗. ", "๑๒. ", "๙๙. ", "๑๒๓๔. ", "-๕. ", "๑๐๐๐๐. ", "๑๒๓๔๕. ", "๑๐๑. " } },
    .{ "tibetan", .{ "༠. ", "༡. ", "༧. ", "༡༢. ", "༩༩. ", "༡༢༣༤. ", "-༥. ", "༡༠༠༠༠. ", "༡༢༣༤༥. ", "༡༠༡. " } },
    .{ "lower-alpha", .{ "0. ", "a. ", "g. ", "l. ", "cu. ", "aul. ", "-5. ", "ntp. ", "rfu. ", "cw. " } },
    .{ "lower-latin", .{ "0. ", "a. ", "g. ", "l. ", "cu. ", "aul. ", "-5. ", "ntp. ", "rfu. ", "cw. " } },
    .{ "upper-alpha", .{ "0. ", "A. ", "G. ", "L. ", "CU. ", "AUL. ", "-5. ", "NTP. ", "RFU. ", "CW. " } },
    .{ "upper-latin", .{ "0. ", "A. ", "G. ", "L. ", "CU. ", "AUL. ", "-5. ", "NTP. ", "RFU. ", "CW. " } },
    .{ "lower-greek", .{ "0. ", "α. ", "η. ", "μ. ", "δγ. ", "βγκ. ", "-5. ", "ρθπ. ", "φκι. ", "δε. " } },
    .{ "hiragana", .{ "0、", "あ、", "き、", "し、", "いう、", "のめ、", "-5、", "えたた、", "おちけ、", "いお、" } },
    .{ "hiragana-iroha", .{ "0、", "い、", "と、", "を、", "ろほ、", "のを、", "-5、", "にうあ、", "ほおけ、", "ろと、" } },
    .{ "katakana", .{ "0、", "ア、", "キ、", "シ、", "イウ、", "ノメ、", "-5、", "エタタ、", "オチケ、", "イオ、" } },
    .{ "katakana-iroha", .{ "0、", "イ、", "ト、", "ヲ、", "ロホ、", "ノヲ、", "-5、", "ニウア、", "ホオケ、", "ロト、" } },
    .{ "disc", .{ "• ", "• ", "• ", "• ", "• ", "• ", "• ", "• ", "• ", "• " } },
    .{ "circle", .{ "◦ ", "◦ ", "◦ ", "◦ ", "◦ ", "◦ ", "◦ ", "◦ ", "◦ ", "◦ " } },
    .{ "square", .{ "■ ", "■ ", "■ ", "■ ", "■ ", "■ ", "■ ", "■ ", "■ ", "■ " } },
    .{ "disclosure-open", .{ "▾ ", "▾ ", "▾ ", "▾ ", "▾ ", "▾ ", "▾ ", "▾ ", "▾ ", "▾ " } },
    .{ "disclosure-closed", .{ "▸ ", "▸ ", "▸ ", "▸ ", "▸ ", "▸ ", "▸ ", "▸ ", "▸ ", "▸ " } },
    .{ "cjk-earthly-branch", .{ "〇、", "子、", "午、", "亥、", "九九、", "一二三四、", "-5、", "一〇〇〇〇、", "一二三四五、", "一〇一、" } },
    .{ "cjk-heavenly-stem", .{ "〇、", "甲、", "庚、", "一二、", "九九、", "一二三四、", "-5、", "一〇〇〇〇、", "一二三四五、", "一〇一、" } },
    .{ "japanese-informal", .{ "〇、", "一、", "七、", "十二、", "九十九、", "千二百三十四、", "マイナス五、", "一〇〇〇〇、", "一二三四五、", "百一、" } },
    .{ "japanese-formal", .{ "零、", "壱、", "七、", "壱拾弐、", "九拾九、", "壱阡弐百参拾四、", "マイナス伍、", "一〇〇〇〇、", "一二三四五、", "壱百壱、" } },
    .{ "korean-hangul-formal", .{ "영, ", "일, ", "칠, ", "일십이, ", "구십구, ", "일천이백삼십사, ", "마이너스 오, ", "일만, ", "일만 이천삼백사십오, ", "일백일, " } },
    .{ "korean-hanja-informal", .{ "零, ", "一, ", "七, ", "十二, ", "九十九, ", "千二百三十四, ", "마이너스 五, ", "萬, ", "萬 二千三百四十五, ", "百一, " } },
    .{ "korean-hanja-formal", .{ "零, ", "壹, ", "七, ", "壹拾貳, ", "九拾九, ", "壹仟貳百參拾四, ", "마이너스 五, ", "壹萬, ", "壹萬 貳仟參百四拾五, ", "壹百壹, " } },
    .{ "simp-chinese-informal", .{ "零、", "一、", "七、", "十二、", "九十九、", "一千二百三十四、", "负五、", "一万、", "一万二千三百四十五、", "一百零一、" } },
    .{ "simp-chinese-formal", .{ "零、", "壹、", "柒、", "壹拾贰、", "玖拾玖、", "壹仟贰佰叁拾肆、", "负伍、", "壹万、", "壹万贰仟叁佰肆拾伍、", "壹佰零壹、" } },
    .{ "trad-chinese-informal", .{ "零、", "一、", "七、", "十二、", "九十九、", "一千二百三十四、", "負五、", "一萬、", "一萬二千三百四十五、", "一百零一、" } },
    .{ "trad-chinese-formal", .{ "零、", "壹、", "柒、", "壹拾貳、", "玖拾玖、", "壹仟貳佰參拾肆、", "負伍、", "壹萬、", "壹萬貳仟參佰肆拾伍、", "壹佰零壹、" } },
    .{ "cjk-ideographic", .{ "零、", "一、", "七、", "十二、", "九十九、", "一千二百三十四、", "負五、", "一萬、", "一萬二千三百四十五、", "一百零一、" } },
    .{ "ethiopic-numeric", .{ "0/ ", "፩/ ", "፯/ ", "፲፪/ ", "፺፱/ ", "፲፪፻፴፬/ ", "-5/ ", "፼/ ", "፼፳፫፻፵፭/ ", "፻፩/ " } },
    .{ "ethiopic-halehame", .{ "0፦", "ሀ፦", "ሰ፦", "ነ፦", "ሐጠ፦", "ሀጠነ፦", "-5፦", "ከገዐ፦", "የረጠ፦", "ሐጸ፦" } },
    .{ "ethiopic-halehame-am", .{ "0፦", "ሀ፦", "ሰ፦", "ቸ፦", "ለፐ፦", "ሀመኀ፦", "-5፦", "ቀረሀ፦", "ተተሐ፦", "ሐለ፦" } },
    .{ "ethiopic-halehame-ti-er", .{ "0፦", "ሀ፦", "ሸ፦", "ቸ፦", "ሐሰ፦", "ሀቀገ፦", "-5፦", "በቸወ፦", "ቸጠሸ፦", "ሐቀ፦" } },
    .{ "ethiopic-halehame-ti-et", .{ "0፦", "ሀ፦", "ሰ፦", "ተ፦", "ለጸ፦", "ሀለቐ፦", "-5፦", "ሸዘመ፦", "ቐዠሐ፦", "ለፈ፦" } },
    .{ "hangul", .{ "0. ", "가. ", "사. ", "타. ", "사가. ", "바라나. ", "-5. ", "다아하라. ", "라바파카. ", "사다. " } },
    .{ "hangul-consonant", .{ "0. ", "ㄱ. ", "ㅅ. ", "ㅌ. ", "ㅅㄱ. ", "ㅂㄹㄴ. ", "-5. ", "ㄷㅇㅎㄹ. ", "ㄹㅂㅍㅋ. ", "ㅅㄷ. " } },
    .{ "urdu", .{ "۰. ", "۱. ", "۷. ", "۱۲. ", "۹۹. ", "۱۲۳۴. ", "-۵. ", "۱۰۰۰۰. ", "۱۲۳۴۵. ", "۱۰۱. " } },
};

test "every predefined counter style's markers as Chrome 159 writes them (1.71)" {
    var room: [96 * 1024]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    try w.writeAll("<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x }</style>");
    for (predefined) |p| try list(&w, p[0], &predefined_values);
    var laid: Laid = undefined;
    try laid.init(w.buffered());
    defer laid.deinit();
    var n: usize = 0;
    // A disc, a circle, a square and a disclosure triangle are painted
    // as Blink paints a symbol marker - a shape, then the space after it
    // as text (1.71).
    var shape = false;
    for (laid.page.display.items()) |item| {
        if (item.box.pseudo == .marker and item.kind != .text) shape = true;
        if (item.kind != .text or item.box.pseudo != .marker) continue;
        const p = predefined[n / predefined_values.len];
        var want = p[1][n % predefined_values.len];
        const symbol = for ([_][]const u8{ "disc", "circle", "square", "disclosure-open", "disclosure-closed" }) |name| {
            if (std.mem.eql(u8, name, p[0])) break true;
        } else false;
        if (symbol) {
            try testing.expect(shape);
            want = want[std.unicode.utf8ByteSequenceLength(want[0]) catch 1 ..];
        }
        shape = false;
        if (!std.mem.eql(u8, want, item.text)) {
            std.debug.print("{s} at {d}: \"{s}\", Chrome \"{s}\"\n", .{ p[0], predefined_values[n % predefined_values.len], item.text, want });
            return error.TestExpectedEqual;
        }
        n += 1;
    }
    try testing.expectEqual(predefined.len * predefined_values.len, n);
}

const rules =
    \\@counter-style pad3 { system: numeric; symbols: "0" "1" "2" "3" "4" "5" "6" "7" "8" "9"; pad: 3 "0"; prefix: "("; suffix: ") "; }
    \\@counter-style neg { system: extends decimal; negative: "(" ")"; }
    \\@counter-style rng { system: extends lower-alpha; range: 1 5, 10 12; fallback: upper-roman; }
    \\@counter-style fix { system: fixed 3; symbols: A B C; suffix: ": "; }
    \\@counter-style cyc { system: cyclic; symbols: X Y Z; suffix: " "; }
    \\@counter-style sym { system: symbolic; symbols: "*" "+"; }
    \\@counter-style add { system: additive; additive-symbols: 10 X, 5 V, 1 I; }
    \\@counter-style loopA { system: extends loopB; suffix: "> "; }
    \\@counter-style loopB { system: extends loopA; }
    \\@counter-style fbA { system: fixed; symbols: a; fallback: fbB; }
    \\@counter-style fbB { system: fixed; symbols: b; fallback: fbA; suffix: "] "; }
    \\@media (min-width: 1px) { @counter-style med { system: cyclic; symbols: M; } }
    \\@media (max-width: 1px) { @counter-style med2 { system: cyclic; symbols: N; } }
;

const rule_values = [_]i32{ 0, 1, 7, 12, 99, 1234, -5 };

/// Chrome 159's inside markers, and how far each puts its item's text
/// in, in pixels (Ahem at 20px); a marker of 50 stars or more, which
/// wraps, is not compared.
const ruled = [_]struct { []const u8, [rule_values.len]?struct { []const u8, i32 } }{
    .{ "decimal", .{ .{ "0. ", 60 }, .{ "1. ", 60 }, .{ "7. ", 60 }, .{ "12. ", 80 }, .{ "99. ", 80 }, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "decimal-leading-zero", .{ .{ "00. ", 80 }, .{ "01. ", 80 }, .{ "07. ", 80 }, .{ "12. ", 80 }, .{ "99. ", 80 }, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "lower-roman", .{ .{ "0. ", 60 }, .{ "i. ", 60 }, .{ "vii. ", 100 }, .{ "xii. ", 100 }, .{ "xcix. ", 120 }, .{ "mccxxxiv. ", 200 }, .{ "-5. ", 80 } } },
    .{ "upper-roman", .{ .{ "0. ", 60 }, .{ "I. ", 60 }, .{ "VII. ", 100 }, .{ "XII. ", 100 }, .{ "XCIX. ", 120 }, .{ "MCCXXXIV. ", 200 }, .{ "-5. ", 80 } } },
    .{ "lower-alpha", .{ .{ "0. ", 60 }, .{ "a. ", 60 }, .{ "g. ", 60 }, .{ "l. ", 60 }, .{ "cu. ", 80 }, .{ "aul. ", 100 }, .{ "-5. ", 80 } } },
    .{ "upper-alpha", .{ .{ "0. ", 60 }, .{ "A. ", 60 }, .{ "G. ", 60 }, .{ "L. ", 60 }, .{ "CU. ", 80 }, .{ "AUL. ", 100 }, .{ "-5. ", 80 } } },
    .{ "lower-latin", .{ .{ "0. ", 60 }, .{ "a. ", 60 }, .{ "g. ", 60 }, .{ "l. ", 60 }, .{ "cu. ", 80 }, .{ "aul. ", 100 }, .{ "-5. ", 80 } } },
    .{ "upper-latin", .{ .{ "0. ", 60 }, .{ "A. ", 60 }, .{ "G. ", 60 }, .{ "L. ", 60 }, .{ "CU. ", 80 }, .{ "AUL. ", 100 }, .{ "-5. ", 80 } } },
    .{ "pad3", .{ .{ "(000) ", 120 }, .{ "(001) ", 120 }, .{ "(007) ", 120 }, .{ "(012) ", 120 }, .{ "(099) ", 120 }, .{ "(1234) ", 140 }, .{ "(-05) ", 120 } } },
    .{ "neg", .{ .{ "0. ", 60 }, .{ "1. ", 60 }, .{ "7. ", 60 }, .{ "12. ", 80 }, .{ "99. ", 80 }, .{ "1234. ", 120 }, .{ "(5). ", 100 } } },
    .{ "rng", .{ .{ "0. ", 60 }, .{ "a. ", 60 }, .{ "VII. ", 100 }, .{ "l. ", 60 }, .{ "XCIX. ", 120 }, .{ "MCCXXXIV. ", 200 }, .{ "-5. ", 80 } } },
    .{ "fix", .{ .{ "0: ", 60 }, .{ "1: ", 60 }, .{ "7: ", 60 }, .{ "12: ", 80 }, .{ "99: ", 80 }, .{ "1234: ", 120 }, .{ "-5: ", 80 } } },
    .{ "cyc", .{ .{ "Z ", 40 }, .{ "X ", 40 }, .{ "X ", 40 }, .{ "Z ", 40 }, .{ "Z ", 40 }, .{ "X ", 40 }, .{ "X ", 40 } } },
    .{ "sym", .{ .{ "0. ", 60 }, .{ "*. ", 60 }, .{ "****. ", 120 }, .{ "++++++. ", 160 }, null, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "add", .{ .{ "0. ", 60 }, .{ "I. ", 60 }, .{ "VII. ", 100 }, .{ "XII. ", 100 }, .{ "XXXXXXXXXVIIII. ", 320 }, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "loopA", .{ .{ "0> ", 60 }, .{ "1> ", 60 }, .{ "7> ", 60 }, .{ "12> ", 80 }, .{ "99> ", 80 }, .{ "1234> ", 120 }, .{ "-5> ", 80 } } },
    .{ "fbA", .{ .{ "0. ", 60 }, .{ "a. ", 60 }, .{ "7. ", 60 }, .{ "12. ", 80 }, .{ "99. ", 80 }, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "med", .{ .{ "M. ", 60 }, .{ "M. ", 60 }, .{ "M. ", 60 }, .{ "M. ", 60 }, .{ "M. ", 60 }, .{ "M. ", 60 }, .{ "M. ", 60 } } },
    .{ "med2", .{ .{ "0. ", 60 }, .{ "1. ", 60 }, .{ "7. ", 60 }, .{ "12. ", 80 }, .{ "99. ", 80 }, .{ "1234. ", 120 }, .{ "-5. ", 80 } } },
    .{ "symbols(cyclic \"*\" \"+\")", .{ .{ "+ ", 40 }, .{ "* ", 40 }, .{ "* ", 40 }, .{ "+ ", 40 }, .{ "* ", 40 }, .{ "+ ", 40 }, .{ "* ", 40 } } },
    .{ "symbols(\"*\")", .{ .{ "0 ", 40 }, .{ "* ", 40 }, .{ "******* ", 160 }, .{ "************ ", 260 }, null, .{ "1234 ", 100 }, .{ "-5 ", 60 } } },
    .{ "symbols(numeric \"0\" \"1\")", .{ .{ "0 ", 40 }, .{ "1 ", 40 }, .{ "111 ", 80 }, .{ "1100 ", 100 }, .{ "1100011 ", 160 }, .{ "10011010010 ", 240 }, .{ "-101 ", 100 } } },
    .{ "symbols(alphabetic \"a\" \"b\")", .{ .{ "0 ", 40 }, .{ "a ", 40 }, .{ "aaa ", 80 }, .{ "bab ", 80 }, .{ "baabaa ", 140 }, .{ "aabbabaabb ", 220 }, .{ "-5 ", 60 } } },
    .{ "symbols(fixed \"a\" \"b\")", .{ .{ "0 ", 40 }, .{ "a ", 40 }, .{ "7 ", 40 }, .{ "12 ", 60 }, .{ "99 ", 60 }, .{ "1234 ", 100 }, .{ "-5 ", 60 } } },
    .{ "Upper-Roman", .{ .{ "0. ", 60 }, .{ "I. ", 60 }, .{ "VII. ", 100 }, .{ "XII. ", 100 }, .{ "XCIX. ", 120 }, .{ "MCCXXXIV. ", 200 }, .{ "-5. ", 80 } } },
    .{ "LOWER-alpha", .{ .{ "0. ", 60 }, .{ "a. ", 60 }, .{ "g. ", 60 }, .{ "l. ", 60 }, .{ "cu. ", 80 }, .{ "aul. ", 100 }, .{ "-5. ", 80 } } },
};

test "@counter-style rules and symbols() in inside markers as Chrome 159 writes and sets them (1.71): prefix, suffix, pad, negative, range, fallback, extends in a loop, @media" {
    var room: [16 * 1024]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    try w.writeAll("<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ol { margin: 0; padding: 0; list-style-position: inside }\n");
    try w.writeAll(rules);
    try w.writeAll("</style>");
    for (ruled) |r| try list(&w, r[0], &rule_values);
    var laid: Laid = undefined;
    try laid.init(w.buffered());
    defer laid.deinit();
    var n: usize = 0;
    var marker_x: i32 = 0;
    var marker_text: []const u8 = "";
    for (laid.page.display.items()) |item| {
        if (item.kind != .text) continue;
        if (item.box.pseudo == .marker or (item.box.parent != null and item.box.parent.?.pseudo == .marker)) {
            marker_x = item.x;
            marker_text = item.text;
            continue;
        }
        if (!std.mem.eql(u8, item.text, "x")) continue;
        const r = ruled[n / rule_values.len];
        defer n += 1;
        const want = r[1][n % rule_values.len] orelse continue;
        const width = @divTrunc(item.x - marker_x, unit);
        if (!std.mem.eql(u8, want[0], marker_text) or width != want[1]) {
            std.debug.print("{s} at {d}: \"{s}\" {d}px, Chrome \"{s}\" {d}px\n", .{ r[0], rule_values[n % rule_values.len], marker_text, width, want[0], want[1] });
            return error.TestExpectedEqual;
        }
    }
    try testing.expectEqual(ruled.len * rule_values.len, n);
}

test "counter() and counters() in a style's representation alone, without its prefix and suffix; none writes nothing (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>
        \\@counter-style p { system: cyclic; symbols: A B; prefix: "<"; suffix: ">"; }
        \\body { counter-reset: c 3 } div::before { content: "[" counter(c, p) "|" counter(c, upper-roman) "|" counter(c, symbols(cyclic "*")) "|" counter(c, none) "]" }
        \\i { counter-reset: c 12 } i::before { content: counters(c, ".", lower-alpha) }
        \\</style><div></div><p><i></i></p>
    );
    defer laid.deinit();
    var texts: [4][]const u8 = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and item.box.pseudo == .before and n < texts.len) {
            texts[n] = item.text;
            n += 1;
        }
    }
    try testing.expectEqual(@as(usize, 2), n);
    try testing.expectEqualStrings("[A|III|*|]", texts[0]);
    try testing.expectEqualStrings("c.l", texts[1]);
}

test "the Chinese, Korean and Ethiopic algorithms past what the table above asks, as Chrome 159 writes them (1.71)" {
    const cases = [_]struct { @import("sdk").css.CounterSystem, i32, []const u8 }{
        .{ .simp_chinese_informal, 10, "十" },
        .{ .simp_chinese_informal, 110, "一百一十" },
        .{ .simp_chinese_informal, 100001, "十万零一" },
        .{ .simp_chinese_formal, 2147483647, "贰拾壹亿肆仟柒佰肆拾捌万叁仟陆佰肆拾柒" },
        .{ .trad_chinese_formal, 20000, "貳萬" },
        .{ .korean_hangul_formal, 100000000, "일억" },
        .{ .korean_hangul_formal, 2147483647, "이십일억 사천칠백사십팔만 삼천육백사십칠" },
        .{ .korean_hanja_informal, 11, "十一" },
        .{ .korean_hanja_informal, 10011, "萬 十一" },
        .{ .ethiopic_numeric, 100, "፻" },
        .{ .ethiopic_numeric, 200, "፪፻" },
        .{ .ethiopic_numeric, 10000, "፼" },
        .{ .ethiopic_numeric, 1000000, "፻፼" },
    };
    for (cases) |c| {
        const style = @import("sdk").css.CounterStyle{ .system = c[0] };
        var room: [64]u8 = undefined;
        var out = counters.Writer{ .buffer = &room };
        counters.represent(&style, c[1], &out);
        try testing.expectEqualStrings(c[2], out.written());
    }
}
