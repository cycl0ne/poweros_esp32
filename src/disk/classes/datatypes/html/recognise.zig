// SPDX-License-Identifier: MIT
//! Whether bytes without a name are a page: what they start with, as
//! html.datatype 1.4 has always looked at them. A page fetched from the
//! network comes without a name; a file is a page by its name, which the
//! descriptor (`DEVS:DataTypes/HTML`) matches before this is asked.

/// Whether `bytes` start as a page does: a doctype of `html`, a
/// comment, or one of the elements a page is begun with, after a byte
/// order mark, white space and XML declarations. An XML document of
/// another kind (`<svg ...>`) and text are not.
pub fn looksLikePage(bytes: []const u8) bool {
    var at: usize = 0;
    if (bytes.len >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF) at = 3;
    while (true) {
        while (at < bytes.len and isSpace(bytes[at])) at += 1;
        if (at + 2 > bytes.len or bytes[at] != '<' or bytes[at + 1] != '?') break;
        // An XML declaration, up to its `?>`.
        while (at + 2 <= bytes.len and !(bytes[at] == '?' and bytes[at + 1] == '>')) at += 1;
        if (at + 2 > bytes.len) return false;
        at += 2;
    }
    const rest = bytes[at..];
    if (rest.len < 2 or rest[0] != '<') return false;
    if (rest.len >= 4 and rest[1] == '!' and rest[2] == '-' and rest[3] == '-') return true;
    if (rest.len >= 9 and sameName(rest[1..9], "!doctype")) {
        var name: usize = 9;
        while (name < rest.len and isSpace(rest[name])) name += 1;
        return rest.len >= name + 4 and sameName(rest[name..][0..4], "html");
    }
    const starts = [_][]const u8{ "html", "head", "body", "title", "meta", "link", "style", "script", "iframe", "h1", "div", "font", "table", "p", "a", "b", "br" };
    for (starts) |start_name| {
        if (rest.len < start_name.len + 2) continue;
        if (!sameName(rest[1..][0..start_name.len], start_name)) continue;
        const after = rest[1 + start_name.len];
        if (after == '>' or after == '/' or isSpace(after)) return true;
    }
    return false;
}

/// HTML's white space.
fn isSpace(char: u8) bool {
    return char == ' ' or char == '\t' or char == '\n' or char == '\r' or char == 0x0C;
}

/// Whether `name` is `lower`, in any case of ASCII letters.
fn sameName(name: []const u8, lower: []const u8) bool {
    if (name.len != lower.len) return false;
    for (name, lower) |char, want| {
        const folded = if (char >= 'A' and char <= 'Z') char + 32 else char;
        if (folded != want) return false;
    }
    return true;
}

test "bytes without a name are a page by what they start with, as they were to 1.4" {
    const testing = @import("std").testing;
    const pages = [_][]const u8{
        "<!DOCTYPE html><html>",
        "\xEF\xBB\xBF \n<html lang=en>",
        "<?xml version=\"1.0\"?>\n<!doctype HTML PUBLIC \"-//W3C//DTD XHTML 1.0//EN\">",
        "<!-- made by hand --><p>",
        "<a href=x>",
        "<BODY>",
        "<br/>",
    };
    for (pages) |page| try testing.expect(looksLikePage(page));
    const others = [_][]const u8{ "# Title", "<svg xmlns=\"x\">", "<abbr>", "{\"v\": 1}", "<!DOCTYPE svg>", "<?xml version=\"1.0\"?>", "" };
    for (others) |other| try testing.expect(!looksLikePage(other));
}
