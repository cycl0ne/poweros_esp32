// SPDX-License-Identifier: MIT
//! WebVTT read as its standard reads it (W3C, "WebVTT: The Web Video
//! Text Tracks Format", §6): a file's cues, style sheets and regions
//! (`parseFile`, §6.1 to §6.3), and a cue's text made a tree of nodes
//! (`parseCueText`, §6.4), which a `<track>`'s cues are laid out from.
//!
//! A file is UTF-8, one byte order mark at its start dropped, its NULs
//! made U+FFFD and its line ends LF (`encoding.zig`); its blocks are
//! then read in turn - the header, then cues, `NOTE`s, and before the
//! first cue `STYLE` and `REGION` blocks. A setting not understood is
//! passed over on its own, and a block that is none of these is
//! dropped, as the standard has it. Where Chrome and the standard part,
//! web-platform-tests' webvtt/parsing cases say which is followed; they
//! see no style sheets, so those are found as Chrome finds them
//! (`chromeStyles`), as the webvtt/rendering cases ask.
//!
//! Every string of a track is a part of the file's text, which the
//! track holds; every string of a cue's tree is a copy, which the tree
//! holds. Neither reader recurses: a cue's tags nest as deep as they
//! are written, their nodes linked by index.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const entities = @import("entities.zig");
const encoding = @import("encoding.zig");
const appendCodePoint = @import("tokenizer.zig").appendCodePoint;

/// What reading fails with: memory ran out.
pub const Error = memory_mod.Error;

/// A cue's writing direction (`vertical:`): horizontal, or vertical
/// with its lines going right to left (`rl`) or left to right (`lr`).
pub const Vertical = enum(u8) { horizontal, rl, lr };

/// The edge or middle of a cue's box that its `line:` places
/// (`line:N,start`, `,center`, `,end`).
pub const LineAlign = enum(u8) { start, center, end };

/// The point of a cue's box that its `position:` places; `auto` the one
/// its text alignment gives.
pub const PositionAlign = enum(u8) { line_left, center, line_right, auto };

/// The alignment of a cue's text in its box (`align:`).
pub const Align = enum(u8) { start, center, end, left, right };

/// A cue of a file, its timings and its settings as read (§3.1, §6.3).
pub const Cue = struct {
    /// The line before its timings; empty for none.
    id: []const u8 = "",
    /// When it shows and when it goes, in seconds from the start of the
    /// media. An end before the start is kept as written.
    start: f64,
    end: f64,
    vertical: Vertical = .horizontal,
    /// Whether `line` counts lines (`line:N`) rather than a percentage
    /// of the video (`line:N%`).
    snap_to_lines: bool = true,
    /// Where its box goes across the lines: null for auto; with
    /// `snap_to_lines` a line number - from the top (or the start edge)
    /// counting from 0, from the bottom counting from -1 -, any number
    /// a file may write, fractions too; else a percentage from 0 to 100.
    line: ?f64 = null,
    line_align: LineAlign = .start,
    /// Where its box goes along the lines, a percentage from 0 to 100;
    /// null for auto.
    position: ?f64 = null,
    position_align: PositionAlign = .auto,
    /// Its box's size along the lines, a percentage from 0 to 100.
    size: f64 = 100,
    text_align: Align = .center,
    /// The identifier of the region it is shown in - the last of the
    /// track's `regions` of that identifier (`Track.regionOf`) -; empty
    /// for none: none named, none of the name, or one dropped again by a
    /// later `line:`, a `size:` other than 100% or a `vertical:`.
    region: []const u8 = "",
    /// Its text as written: its lines after the timings, joined by LF.
    /// `parseCueText` makes it a tree.
    text: []const u8,
};

/// A region of a file (`REGION`, §3.4, §6.2): a box cues can be shown
/// in, its lines scrolling up as new ones come. Its numbers are
/// percentages, of its own size for its anchor, of the video's for its
/// width and its anchor in the video.
pub const Region = struct {
    /// Empty where the block names none; cues name regions by it.
    id: []const u8,
    width: f64 = 100,
    /// How many lines high it is.
    lines: u32 = 3,
    /// The point of the region that is put at its viewport anchor.
    anchor_x: f64 = 0,
    anchor_y: f64 = 100,
    /// Where in the video that point goes.
    viewport_x: f64 = 0,
    viewport_y: f64 = 100,
    /// Whether its lines scroll up (`scroll:up`).
    scroll_up: bool = false,
};

/// A file read: its cues, style sheets and regions, in file order.
pub const Track = struct {
    cues: []Cue,
    /// Each `STYLE` block's CSS text, in file order - only those before
    /// the first cue are style blocks.
    styles: []const []const u8,
    regions: []Region,
    /// The block the file's decoded text is in, which every string of
    /// the track is a part of; held for `deinit`. It may run past the
    /// text's end, into room not written.
    text: []u8 = &.{},

    /// The region `cue` is shown in: the last of `regions` of its
    /// identifier; null for none.
    pub fn regionOf(track: *const Track, cue: *const Cue) ?*const Region {
        if (cue.region.len == 0) return null;
        var i = track.regions.len;
        while (i > 0) {
            i -= 1;
            if (mem.eql(u8, track.regions[i].id, cue.region)) return &track.regions[i];
        }
        return null;
    }

    /// The track's cues, sheets and regions given back, and the text
    /// their strings are in.
    pub fn deinit(track: *Track, memory: Memory) void {
        memory.free(Cue, track.cues);
        memory.free([]const u8, @constCast(track.styles));
        memory.free(Region, track.regions);
        memory.free(u8, track.text);
        track.* = .{ .cues = &.{}, .styles = &.{}, .regions = &.{} };
    }
};

/// The track a file's bytes hold (§6.1); null where they are not a
/// WebVTT file - they do not begin with `WEBVTT` and a space, a tab or
/// a line end, or that alone - and the track fails to load.
pub fn parseFile(memory: Memory, bytes: []const u8) Error!?Track {
    // A UTF-16 byte order mark is not one here: UTF-8's decode reads it
    // as two U+FFFD, which no signature begins with.
    if (bytes.len >= 2 and ((bytes[0] == 0xFE and bytes[1] == 0xFF) or (bytes[0] == 0xFF and bytes[1] == 0xFE))) return null;
    var decoded: List(u8) = .{};
    errdefer decoded.deinit(memory);
    try encoding.decode(memory, bytes, .utf_8, &decoded);
    const text = try withoutNuls(memory, &decoded);
    var keep = false;
    defer if (!keep) memory.free(u8, text.block);
    const input = text.block[0..text.len];

    if (input.len < 6 or !mem.eql(u8, input[0..6], "WEBVTT")) return null;
    if (input.len > 6 and input[6] != ' ' and input[6] != '\t' and input[6] != '\n') return null;

    var p: FileParser = .{ .memory = memory, .input = input };
    defer p.deinit();
    // The rest of the signature's line, then the header's block, if the
    // line after it is not blank.
    p.pos = mem.indexOfScalarPos(u8, input, 0, '\n') orelse input.len;
    if (p.pos < input.len) {
        p.pos += 1;
        if (p.pos < input.len) {
            if (input[p.pos] != '\n') _ = try p.collectBlock(true) else p.pos += 1;
            p.skipLineFeeds();
            while (p.pos < input.len) {
                switch (try p.collectBlock(false)) {
                    .none => {},
                    .cue => |cue| try p.cues.append(memory, cue),
                    // Chrome's sheets are taken instead (below).
                    .style => {},
                    .region => |region| try p.regions.append(memory, region),
                }
                p.skipLineFeeds();
            }
        }
    }
    try chromeStyles(memory, input, &p.styles);
    const cues = try exactCopy(Cue, memory, p.cues.items());
    errdefer memory.free(Cue, cues);
    const styles = try exactCopy([]const u8, memory, p.styles.items());
    errdefer memory.free([]const u8, styles);
    const regions = try exactCopy(Region, memory, p.regions.items());
    keep = true;
    return .{ .cues = cues, .styles = styles, .regions = regions, .text = text.block };
}

/// A file's text and how much of the block it is in is used.
const Text = struct { block: []u8, len: usize };

/// The decoded text, its NULs made U+FFFD; the list's block taken over
/// where it has none.
fn withoutNuls(memory: Memory, decoded: *List(u8)) Error!Text {
    const items = decoded.items();
    const nuls = mem.count(u8, items, "\x00");
    if (nuls == 0) {
        const text: Text = .{ .block = decoded.room, .len = decoded.len };
        decoded.* = .{};
        return text;
    }
    const block = memory.alloc(u8, items.len + 2 * nuls) orelse return error.OutOfMemory;
    var at: usize = 0;
    for (items) |c| {
        if (c == 0) {
            @memcpy(block[at..][0..3], "\u{FFFD}");
            at += 3;
        } else {
            block[at] = c;
            at += 1;
        }
    }
    decoded.deinit(memory);
    return .{ .block = block, .len = block.len };
}

/// `items` copied to a block of their own size.
fn exactCopy(comptime T: type, memory: Memory, items: []const T) Error![]T {
    const copy = memory.alloc(T, items.len) orelse return error.OutOfMemory;
    @memcpy(copy, items);
    return copy;
}

/// What a block of a file is (§6.1, "collect a WebVTT block").
const Block = union(enum) {
    none,
    cue: Cue,
    style: []const u8,
    region: Region,
};

/// A file being read (§6.1): its text and the position in it, whether
/// a cue has been seen, and what its blocks have given so far.
const FileParser = struct {
    memory: Memory,
    input: []const u8,
    pos: usize = 0,
    seen_cue: bool = false,
    cues: List(Cue) = .{},
    styles: List([]const u8) = .{},
    regions: List(Region) = .{},

    fn deinit(p: *FileParser) void {
        p.cues.deinit(p.memory);
        p.styles.deinit(p.memory);
        p.regions.deinit(p.memory);
    }

    fn skipLineFeeds(p: *FileParser) void {
        while (p.pos < p.input.len and p.input[p.pos] == '\n') p.pos += 1;
    }

    /// The block at `pos`, read up to its blank line, the end of the
    /// file, or a line with `-->` that does not begin a cue - which then
    /// begins the next block. The lines a block keeps (its "buffer")
    /// follow one another in the text, so they are kept as where they
    /// begin and end.
    fn collectBlock(p: *FileParser, in_header: bool) Error!Block {
        var line_count: usize = 0;
        var previous = p.pos;
        var buffer_start = p.pos;
        var buffer_end = p.pos;
        var buffer_empty = true;
        var seen_arrow = false;
        var cue: ?Cue = null;
        var style = false;
        var region: ?Region = null;
        while (true) {
            const line_start = p.pos;
            const line_end = mem.indexOfScalarPos(u8, p.input, p.pos, '\n') orelse p.input.len;
            const line = p.input[line_start..line_end];
            line_count += 1;
            const seen_eof = line_end >= p.input.len;
            p.pos = if (seen_eof) p.input.len else line_end + 1;
            if (mem.indexOf(u8, line, "-->") != null) {
                if (!in_header and (line_count == 1 or (line_count == 2 and !seen_arrow))) {
                    seen_arrow = true;
                    previous = p.pos;
                    const id = if (buffer_empty) "" else p.input[buffer_start..buffer_end];
                    cue = timingsAndSettings(line, id, p.regions.items());
                    if (cue != null) {
                        buffer_empty = true;
                        p.seen_cue = true;
                    }
                } else {
                    p.pos = previous;
                    break;
                }
            } else if (line.len == 0) {
                break;
            } else {
                if (!in_header and line_count == 2 and !p.seen_cue and !buffer_empty) {
                    const buffer = p.input[buffer_start..buffer_end];
                    if (headedBy(buffer, "STYLE")) {
                        style = true;
                        buffer_empty = true;
                    } else if (headedBy(buffer, "REGION")) {
                        region = .{ .id = "" };
                        buffer_empty = true;
                    }
                }
                if (buffer_empty) {
                    buffer_start = line_start;
                    buffer_empty = false;
                }
                buffer_end = line_end;
                previous = p.pos;
            }
            if (seen_eof) break;
        }
        const buffer = if (buffer_empty) "" else p.input[buffer_start..buffer_end];
        if (cue) |found| {
            var c = found;
            c.text = buffer;
            return .{ .cue = c };
        }
        if (style) return .{ .style = buffer };
        if (region) |found| {
            var r = found;
            regionSettings(&r, buffer);
            return .{ .region = r };
        }
        return .none;
    }
};

/// The `STYLE` blocks of a file as Chrome 158 finds them (Blink's
/// `VTTParser`), into `into`: from the line after the signature's to the
/// first line of timings, a line `STYLE` - spaces or tabs after it -
/// where the line before it that counts holds no `-->` begins one, a
/// blank line or one with `-->` ends it; those with no text left out.
/// The standard asks a block of its own after the header's, which a
/// sheet with no blank line before it - several of web-platform-tests'
/// webvtt/rendering files - is not.
fn chromeStyles(memory: Memory, input: []const u8, into: *List([]const u8)) Error!void {
    var pos = (mem.indexOfScalar(u8, input, '\n') orelse return) + 1;
    // The line before, as Blink keeps it for a cue's identifier: a line
    // after one kept, none.
    var previous: []const u8 = "";
    var in_style = false;
    var start: usize = 0;
    var end: usize = 0;
    while (pos < input.len) {
        const line_end = mem.indexOfScalarPos(u8, input, pos, '\n') orelse input.len;
        const line = input[pos..line_end];
        const line_start = pos;
        pos = @min(line_end + 1, input.len);
        const arrow = mem.indexOf(u8, line, "-->") != null;
        const timings = arrow and timingsAndSettings(line, "", &.{}) != null;
        if (in_style) {
            if (line.len > 0 and !arrow) {
                if (start == end) start = line_start;
                end = line_end;
                continue;
            }
            in_style = false;
            if (end > start) try into.append(memory, input[start..end]);
            if (timings) return;
            continue;
        }
        if (mem.indexOf(u8, previous, "-->") == null and mem.startsWith(u8, line, "STYLE")) {
            const rest = line["STYLE".len..];
            if (mem.indexOfNone(u8, rest, " \t") == null) {
                in_style = true;
                start = 0;
                end = 0;
                continue;
            }
        }
        if (timings) return;
        previous = if (previous.len == 0) line else "";
    }
    if (in_style and end > start) try into.append(memory, input[start..end]);
}

/// Whether `line` is `word` and ASCII whitespace after it.
fn headedBy(line: []const u8, word: []const u8) bool {
    if (!mem.startsWith(u8, line, word)) return false;
    for (line[word.len..]) |c| if (!isSpace(c)) return false;
    return true;
}

/// ASCII whitespace, which settings are split on and timings skip.
const spaces = " \t\n\x0C\r";

fn isSpace(c: u8) bool {
    return mem.indexOfScalar(u8, spaces, c) != null;
}

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

fn isAlnum(c: u8) bool {
    return isDigit(c) or ((c | 0x20) >= 'a' and (c | 0x20) <= 'z');
}

/// A cue of the timings and settings on `line` (§6.3, "collect WebVTT
/// cue timings and settings"); null where its timings are not two
/// timestamps with `-->` between.
fn timingsAndSettings(line: []const u8, id: []const u8, regions: []const Region) ?Cue {
    var pos: usize = 0;
    while (pos < line.len and isSpace(line[pos])) pos += 1;
    const start = collectTimestamp(line, &pos) orelse return null;
    while (pos < line.len and isSpace(line[pos])) pos += 1;
    if (!mem.startsWith(u8, line[pos..], "-->")) return null;
    pos += 3;
    while (pos < line.len and isSpace(line[pos])) pos += 1;
    const end = collectTimestamp(line, &pos) orelse return null;
    var cue: Cue = .{ .id = id, .start = start, .end = end, .text = "" };
    cueSettings(&cue, line[pos..], regions);
    return cue;
}

/// The digits at `text[pos.*..]`, `pos` moved past them: their value -
/// held at the largest - and how many there are.
fn collectDigits(text: []const u8, pos: *usize) struct { value: u64, len: usize } {
    const from = pos.*;
    var value: u64 = 0;
    while (pos.* < text.len and isDigit(text[pos.*])) : (pos.* += 1) {
        value = value *| 10 +| (text[pos.*] - '0');
    }
    return .{ .value = value, .len = pos.* - from };
}

/// The timestamp at `text[pos.*..]` in seconds, `pos` moved past it
/// (§6.3, "collect a WebVTT timestamp"): `mm:ss.ttt`, or `h:mm:ss.ttt`
/// with any number of digits of hours; null for none.
pub fn collectTimestamp(text: []const u8, pos: *usize) ?f64 {
    var hours_first = false;
    if (pos.* >= text.len or !isDigit(text[pos.*])) return null;
    const first = collectDigits(text, pos);
    var v1 = first.value;
    if (first.len != 2 or v1 > 59) hours_first = true;
    if (pos.* >= text.len or text[pos.*] != ':') return null;
    pos.* += 1;
    const second = collectDigits(text, pos);
    if (second.len != 2) return null;
    var v2 = second.value;
    var v3: u64 = undefined;
    if (hours_first or (pos.* < text.len and text[pos.*] == ':')) {
        if (pos.* >= text.len or text[pos.*] != ':') return null;
        pos.* += 1;
        const third = collectDigits(text, pos);
        if (third.len != 2) return null;
        v3 = third.value;
    } else {
        v3 = v2;
        v2 = v1;
        v1 = 0;
    }
    if (pos.* >= text.len or text[pos.*] != '.') return null;
    pos.* += 1;
    const fraction = collectDigits(text, pos);
    if (fraction.len != 3) return null;
    if (v2 > 59 or v3 > 59) return null;
    // In whole milliseconds and divided once, so that a time is the
    // number nearest what is written - 59.999 as a script writes it -,
    // while those fit in an f64 exactly.
    const exact_hours: u64 = (1 << 53) / 3_600_000;
    if (v1 <= exact_hours) {
        const ms = v1 * 3_600_000 + v2 * 60_000 + v3 * 1000 + fraction.value;
        return @as(f64, @floatFromInt(ms)) / 1000;
    }
    return @as(f64, @floatFromInt(v1)) * 3600 + @as(f64, @floatFromInt(v2 * 60 + v3)) + @as(f64, @floatFromInt(fraction.value)) / 1000;
}

/// A number written as the HTML standard's rules for parsing
/// floating-point number values read one whose form is already checked
/// (digits, at most one `.` between digits, a `-` before them): the
/// nearest double, never -0; null past the largest.
fn floatValue(text: []const u8) ?f64 {
    const value = std.fmt.parseFloat(f64, text) catch return null;
    if (std.math.isInf(value) or std.math.isNan(value)) return null;
    return if (value == 0) 0 else value;
}

/// A WebVTT percentage (§6.2, "parse a percentage string"): digits, a
/// `.` and digits after it if any, and `%`, from 0 to 100; null for
/// anything else.
fn percentage(text: []const u8) ?f64 {
    if (text.len < 2 or text[text.len - 1] != '%') return null;
    const number = text[0 .. text.len - 1];
    var i: usize = 0;
    while (i < number.len and isDigit(number[i])) i += 1;
    if (i == 0) return null;
    if (i < number.len) {
        if (number[i] != '.') return null;
        i += 1;
        const fraction = i;
        while (i < number.len and isDigit(number[i])) i += 1;
        if (i == fraction or i != number.len) return null;
    }
    const value = floatValue(number) orelse return null;
    if (value < 0 or value > 100) return null;
    return value;
}

/// `name:value` split at its first colon; null where it has none, or
/// that is its first or its last byte.
fn splitSetting(setting: []const u8) ?struct { name: []const u8, value: []const u8 } {
    const colon = mem.indexOfScalar(u8, setting, ':') orelse return null;
    if (colon == 0 or colon == setting.len - 1) return null;
    return .{ .name = setting[0..colon], .value = setting[colon + 1 ..] };
}

/// `text` split at its first comma: what is before it, and what is
/// after it or null where there is none.
fn splitComma(text: []const u8) struct { []const u8, ?[]const u8 } {
    const comma = mem.indexOfScalar(u8, text, ',') orelse return .{ text, null };
    return .{ text[0..comma], text[comma + 1 ..] };
}

/// A cue's settings read from what follows its end time (§6.3, "parse
/// the WebVTT cue settings"), each in turn: a later one of a name wins,
/// and one whose value is not understood is passed over.
fn cueSettings(cue: *Cue, settings: []const u8, regions: []const Region) void {
    var it = mem.tokenizeAny(u8, settings, spaces);
    while (it.next()) |setting| {
        const s = splitSetting(setting) orelse continue;
        const value = s.value;
        if (mem.eql(u8, s.name, "region")) {
            cue.region = "";
            var i = regions.len;
            while (i > 0) {
                i -= 1;
                if (mem.eql(u8, regions[i].id, value)) {
                    cue.region = regions[i].id;
                    break;
                }
            }
        } else if (mem.eql(u8, s.name, "vertical")) {
            if (mem.eql(u8, value, "rl")) {
                cue.vertical = .rl;
            } else if (mem.eql(u8, value, "lr")) {
                cue.vertical = .lr;
            }
            // There are no vertical regions.
            if (cue.vertical != .horizontal) cue.region = "";
        } else if (mem.eql(u8, s.name, "line")) {
            lineSetting(cue, value);
        } else if (mem.eql(u8, s.name, "position")) {
            const pos_text, const align_text = splitComma(value);
            const number = percentage(pos_text) orelse continue;
            if (align_text) |a| {
                cue.position_align = if (mem.eql(u8, a, "line-left"))
                    .line_left
                else if (mem.eql(u8, a, "center"))
                    .center
                else if (mem.eql(u8, a, "line-right"))
                    .line_right
                else
                    continue;
            }
            cue.position = number;
        } else if (mem.eql(u8, s.name, "size")) {
            const number = percentage(value) orelse continue;
            cue.size = number;
            // Sized, the cue drops out of its region.
            if (number != 100) cue.region = "";
        } else if (mem.eql(u8, s.name, "align")) {
            if (mem.eql(u8, value, "start")) {
                cue.text_align = .start;
            } else if (mem.eql(u8, value, "center")) {
                cue.text_align = .center;
            } else if (mem.eql(u8, value, "end")) {
                cue.text_align = .end;
            } else if (mem.eql(u8, value, "left")) {
                cue.text_align = .left;
            } else if (mem.eql(u8, value, "right")) {
                cue.text_align = .right;
            }
        }
    }
}

/// `line:` - a line number or a percentage, and its alignment after a
/// comma; the whole setting passed over where any of it is not one.
fn lineSetting(cue: *Cue, value: []const u8) void {
    const pos_text, const align_text = splitComma(value);
    if (mem.indexOfAny(u8, pos_text, "0123456789") == null) return;
    const is_percentage = pos_text[pos_text.len - 1] == '%';
    var number: f64 = undefined;
    if (is_percentage) {
        number = percentage(pos_text) orelse return;
    } else {
        for (pos_text, 0..) |c, i| {
            if (c == '-' and i == 0) continue;
            if (c != '.' and !isDigit(c)) return;
        }
        if (mem.count(u8, pos_text, ".") > 1) return;
        if (mem.indexOfScalar(u8, pos_text, '.')) |dot| {
            if (dot == 0 or dot == pos_text.len - 1) return;
            if (!isDigit(pos_text[dot - 1]) or !isDigit(pos_text[dot + 1])) return;
        }
        number = floatValue(pos_text) orelse return;
    }
    if (align_text) |a| {
        cue.line_align = if (mem.eql(u8, a, "start"))
            .start
        else if (mem.eql(u8, a, "center"))
            .center
        else if (mem.eql(u8, a, "end"))
            .end
        else
            return;
    }
    cue.line = number;
    cue.snap_to_lines = !is_percentage;
    // Placed by a line, the cue drops out of its region.
    cue.region = "";
}

/// A `REGION` block's settings (§6.2, "collect WebVTT region
/// settings"), each in turn, as a cue's are.
fn regionSettings(region: *Region, text: []const u8) void {
    var it = mem.tokenizeAny(u8, text, spaces);
    while (it.next()) |setting| {
        const s = splitSetting(setting) orelse continue;
        const value = s.value;
        if (mem.eql(u8, s.name, "id")) {
            region.id = value;
        } else if (mem.eql(u8, s.name, "width")) {
            if (percentage(value)) |width| region.width = width;
        } else if (mem.eql(u8, s.name, "lines")) {
            var pos: usize = 0;
            const digits = collectDigits(value, &pos);
            if (digits.len != value.len) continue;
            region.lines = @intCast(@min(digits.value, std.math.maxInt(u32)));
        } else if (mem.eql(u8, s.name, "regionanchor") or mem.eql(u8, s.name, "viewportanchor")) {
            const x_text, const y_text = splitComma(value);
            const x = percentage(x_text) orelse continue;
            const y = percentage(y_text orelse continue) orelse continue;
            if (s.name[0] == 'r') {
                region.anchor_x = x;
                region.anchor_y = y;
            } else {
                region.viewport_x = x;
                region.viewport_y = y;
            }
        } else if (mem.eql(u8, s.name, "scroll")) {
            if (mem.eql(u8, value, "up")) region.scroll_up = true;
        }
    }
}

// --- cue text ------------------------------------------------------------------

/// What a node of a cue's tree is (§6.4): the root; a span of one of
/// the tags `c`, `i`, `b`, `u`, `ruby`, `rt`, `v` and `lang`; a
/// timestamp written in the text; text.
pub const NodeKind = enum(u8) { root, class, italic, bold, underline, ruby, ruby_text, voice, language, timestamp, text };

/// No node: the root's parent, a node's first child where it has none,
/// the last child's next.
pub const none: u32 = std.math.maxInt(u32);

/// A node of a cue's tree, linked to the others by their index in
/// `CueText.nodes`.
pub const Node = struct {
    kind: NodeKind,
    /// A text node's text, its character references read.
    text: []const u8 = "",
    /// The classes of a tag (`<c.yellow.big>`), none of them empty.
    classes: []const []const u8 = &.{},
    /// The name a `<v Name>` gives, or the language a `<lang en>` does;
    /// empty for other kinds.
    annotation: []const u8 = "",
    /// The language in effect: that of the nearest `<lang>` around the
    /// node, its own for a language span; empty for none.
    lang: []const u8 = "",
    /// A timestamp node's time, in seconds.
    time: f64 = 0,
    parent: u32 = none,
    first: u32 = none,
    next: u32 = none,
};

/// A cue's text made a tree (`parseCueText`).
pub const CueText = struct {
    /// The root first, then each node after its parent and its
    /// siblings before it, in the order of the text.
    nodes: []Node,
    /// The classes of every node, and the bytes of every string; held
    /// for `deinit`.
    class_names: [][]const u8 = &.{},
    bytes: []u8 = &.{},

    /// The tree's nodes given back, and its classes and strings.
    pub fn deinit(text: *CueText, memory: Memory) void {
        memory.free(Node, text.nodes);
        memory.free([]const u8, text.class_names);
        memory.free(u8, text.bytes);
        text.* = .{ .nodes = &.{} };
    }
};

/// Where a string is in the tree's bytes while they are gathered.
const Span = struct { at: usize = 0, len: usize = 0 };

/// A node while the tree is built: its strings as spans, its classes as
/// a run of `TextParser.class_spans`, and its last child, which a new
/// child is linked after.
const Draft = struct {
    kind: NodeKind,
    text: Span = .{},
    classes_at: usize = 0,
    classes_len: usize = 0,
    annotation: Span = .{},
    lang: Span = .{},
    time: f64 = 0,
    parent: u32 = none,
    first: u32 = none,
    next: u32 = none,
    last: u32 = none,
};

/// A token of the cue text tokenizer (§6.4): text, whose bytes are in
/// `strings` already; a start tag, its classes in `token_classes` and
/// its annotation in `annotation`; an end tag; a timestamp tag.
const Token = union(enum) {
    string: Span,
    start: []const u8,
    end: []const u8,
    timestamp: []const u8,
};

/// A cue's text being made a tree: the position in it, the nodes so
/// far and the bytes of their strings, and the tag being read.
const TextParser = struct {
    memory: Memory,
    input: []const u8,
    pos: usize = 0,
    strings: List(u8) = .{},
    drafts: List(Draft) = .{},
    /// The classes of every node, in `strings`.
    class_spans: List(Span) = .{},
    /// The tag being read: its classes, as spans of `input`, and its
    /// annotation as written.
    token_classes: List(Span) = .{},
    annotation: List(u8) = .{},
    /// The language stack: the annotations of the `<lang>`s open.
    langs: List(Span) = .{},

    fn deinit(t: *TextParser) void {
        const m = t.memory;
        t.strings.deinit(m);
        t.drafts.deinit(m);
        t.class_spans.deinit(m);
        t.token_classes.deinit(m);
        t.annotation.deinit(m);
        t.langs.deinit(m);
    }

    /// What a character reference at `pos`, just past its `&`, stands
    /// for appended to `out` and `pos` moved past it; an `&` where there
    /// is none.
    fn reference(t: *TextParser, out: *List(u8)) Error!void {
        if (characterReference(t.input, t.pos)) |r| {
            try appendCodePoint(out, t.memory, r.first);
            if (r.second != 0) try appendCodePoint(out, t.memory, r.second);
            t.pos += r.len;
        } else {
            try out.append(t.memory, '&');
        }
    }

    /// The next token (§6.4, "WebVTT cue text tokenizer"); called with
    /// `pos` before the end of the text.
    fn nextToken(t: *TextParser) Error!Token {
        const m = t.memory;
        const State = enum { data, tag, start_tag, start_tag_class, start_tag_annotation, end_tag, timestamp_tag };
        var state: State = .data;
        const text_at = t.strings.len;
        // The tag's name - `result` - and the class being read, as where
        // they begin in `input`.
        var name_at: usize = t.pos;
        var name_end: usize = t.pos;
        var class_at: usize = t.pos;
        t.token_classes.clear();
        t.annotation.clear();
        while (true) {
            const c: ?u8 = if (t.pos < t.input.len) t.input[t.pos] else null;
            switch (state) {
                .data => {
                    const ch = c orelse return .{ .string = .{ .at = text_at, .len = t.strings.len - text_at } };
                    if (ch == '&') {
                        t.pos += 1;
                        try t.reference(&t.strings);
                        continue;
                    }
                    if (ch == '<') {
                        if (t.strings.len != text_at) return .{ .string = .{ .at = text_at, .len = t.strings.len - text_at } };
                        state = .tag;
                    } else {
                        try t.strings.append(m, ch);
                    }
                },
                .tag => {
                    const ch = c orelse return .{ .start = "" };
                    switch (ch) {
                        '\t', '\n', 0x0C, ' ' => state = .start_tag_annotation,
                        '.' => {
                            state = .start_tag_class;
                            class_at = t.pos + 1;
                        },
                        '/' => {
                            state = .end_tag;
                            name_at = t.pos + 1;
                        },
                        '>' => {
                            t.pos += 1;
                            return .{ .start = "" };
                        },
                        else => {
                            name_at = t.pos;
                            state = if (isDigit(ch)) .timestamp_tag else .start_tag;
                        },
                    }
                },
                .start_tag => {
                    const ch = c orelse return .{ .start = t.input[name_at..t.pos] };
                    switch (ch) {
                        '\t', 0x0C, ' ' => {
                            name_end = t.pos;
                            state = .start_tag_annotation;
                        },
                        '\n' => {
                            name_end = t.pos;
                            try t.annotation.append(m, '\n');
                            state = .start_tag_annotation;
                        },
                        '.' => {
                            name_end = t.pos;
                            class_at = t.pos + 1;
                            state = .start_tag_class;
                        },
                        '>' => {
                            t.pos += 1;
                            return .{ .start = t.input[name_at .. t.pos - 1] };
                        },
                        else => {},
                    }
                },
                .start_tag_class => {
                    if (c == null or c.? == '>') {
                        try t.token_classes.append(m, .{ .at = class_at, .len = t.pos - class_at });
                        if (c != null) t.pos += 1;
                        return .{ .start = t.input[name_at..name_end] };
                    }
                    switch (c.?) {
                        '\t', 0x0C, ' ', '\n' => {
                            try t.token_classes.append(m, .{ .at = class_at, .len = t.pos - class_at });
                            if (c.? == '\n') try t.annotation.append(m, '\n');
                            state = .start_tag_annotation;
                        },
                        '.' => {
                            try t.token_classes.append(m, .{ .at = class_at, .len = t.pos - class_at });
                            class_at = t.pos + 1;
                        },
                        else => {},
                    }
                },
                .start_tag_annotation => {
                    if (c == null or c.? == '>') {
                        if (c != null) t.pos += 1;
                        return .{ .start = t.input[name_at..name_end] };
                    }
                    if (c.? == '&') {
                        t.pos += 1;
                        try t.reference(&t.annotation);
                        continue;
                    }
                    try t.annotation.append(m, c.?);
                },
                .end_tag, .timestamp_tag => {
                    if (c == null or c.? == '>') {
                        const name = t.input[name_at..t.pos];
                        if (c != null) t.pos += 1;
                        return if (state == .end_tag) .{ .end = name } else .{ .timestamp = name };
                    }
                },
            }
            t.pos += 1;
        }
    }

    /// The annotation of the tag just read, its ASCII whitespace trimmed
    /// and each run of it made one space, put in `strings`.
    fn keepAnnotation(t: *TextParser) Error!Span {
        const at = t.strings.len;
        var space = false;
        for (t.annotation.items()) |c| {
            if (isSpace(c)) {
                space = true;
                continue;
            }
            if (space and t.strings.len > at) try t.strings.append(t.memory, ' ');
            space = false;
            try t.strings.append(t.memory, c);
        }
        return .{ .at = at, .len = t.strings.len - at };
    }

    /// A node added as the last child of `parent`; its index.
    fn appendNode(t: *TextParser, parent: u32, node: Draft) Error!u32 {
        const index: u32 = @intCast(t.drafts.len);
        var n = node;
        n.parent = parent;
        try t.drafts.append(t.memory, n);
        const p = &t.drafts.items()[parent];
        if (p.last == none) p.first = index else t.drafts.items()[p.last].next = index;
        p.last = index;
        return index;
    }

    /// A span of the kind a start tag opens attached under `current`
    /// (§6.4, "attach a WebVTT Internal Node Object"): its classes those
    /// of the tag but empty ones, its language the stack's top.
    fn attach(t: *TextParser, current: u32, kind: NodeKind, annotation: Span) Error!u32 {
        const classes_at = t.class_spans.len;
        for (t.token_classes.items()) |span| {
            if (span.len == 0) continue;
            const at = t.strings.len;
            try t.strings.appendSlice(t.memory, t.input[span.at..][0..span.len]);
            try t.class_spans.append(t.memory, .{ .at = at, .len = span.len });
        }
        return t.appendNode(current, .{
            .kind = kind,
            .classes_at = classes_at,
            .classes_len = t.class_spans.len - classes_at,
            .annotation = annotation,
            .lang = t.langs.last() orelse .{},
        });
    }

    /// The tree as the caller gets it: its nodes, classes and strings
    /// copied out to blocks of their own size.
    fn finish(t: *TextParser) Error!CueText {
        const m = t.memory;
        const bytes = try exactCopy(u8, m, t.strings.items());
        errdefer m.free(u8, bytes);
        const class_names = m.alloc([]const u8, t.class_spans.len) orelse return error.OutOfMemory;
        errdefer m.free([]const u8, class_names);
        for (t.class_spans.items(), class_names) |span, *name| name.* = bytes[span.at..][0..span.len];
        const nodes = m.alloc(Node, t.drafts.len) orelse return error.OutOfMemory;
        for (t.drafts.items(), nodes) |d, *n| n.* = .{
            .kind = d.kind,
            .text = bytes[d.text.at..][0..d.text.len],
            .classes = class_names[d.classes_at..][0..d.classes_len],
            .annotation = bytes[d.annotation.at..][0..d.annotation.len],
            .lang = bytes[d.lang.at..][0..d.lang.len],
            .time = d.time,
            .parent = d.parent,
            .first = d.first,
            .next = d.next,
        };
        return .{ .nodes = nodes, .class_names = class_names, .bytes = bytes };
    }
};

/// The kind of span a start tag's name opens; null for a name that is
/// none of them.
fn spanKind(name: []const u8) ?NodeKind {
    const names = [_]struct { []const u8, NodeKind }{
        .{ "c", .class },   .{ "i", .italic },     .{ "b", .bold },  .{ "u", .underline },
        .{ "ruby", .ruby }, .{ "rt", .ruby_text }, .{ "v", .voice }, .{ "lang", .language },
    };
    for (names) |n| if (mem.eql(u8, n[0], name)) return n[1];
    return null;
}

/// A cue's text made a tree (§6.4, "WebVTT cue text parsing rules"):
/// its text, the spans of its tags and the timestamps in it. A tag of
/// another name is passed over, and so is an end tag that does not
/// close the span it is in - but `</ruby>` in an `<rt>` closes both -,
/// and an `<rt>` outside a `<ruby>`; a tag not closed is closed at the
/// end.
pub fn parseCueText(memory: Memory, text: []const u8) Error!CueText {
    var t: TextParser = .{ .memory = memory, .input = text };
    defer t.deinit();
    try t.drafts.append(memory, .{ .kind = .root });
    var current: u32 = 0;
    while (t.pos < t.input.len) {
        switch (try t.nextToken()) {
            .string => |span| _ = try t.appendNode(current, .{
                .kind = .text,
                .text = span,
                .lang = t.drafts.items()[current].lang,
            }),
            .start => |name| {
                const kind = spanKind(name) orelse continue;
                if (kind == .ruby_text and t.drafts.items()[current].kind != .ruby) continue;
                var annotation: Span = .{};
                if (kind == .voice or kind == .language) annotation = try t.keepAnnotation();
                if (kind == .language) try t.langs.append(memory, annotation);
                current = try t.attach(current, kind, annotation);
            },
            .end => |name| {
                const node = t.drafts.items()[current];
                if (spanKind(name) == node.kind) {
                    if (node.kind == .language) _ = t.langs.pop();
                    current = node.parent;
                } else if (node.kind == .ruby_text and mem.eql(u8, name, "ruby")) {
                    current = t.drafts.items()[node.parent].parent;
                }
            },
            .timestamp => |value| {
                var pos: usize = 0;
                const time = collectTimestamp(value, &pos) orelse continue;
                if (pos != value.len) continue;
                _ = try t.appendNode(current, .{
                    .kind = .timestamp,
                    .time = time,
                    .lang = t.drafts.items()[current].lang,
                });
            },
        }
    }
    return t.finish();
}

/// A character reference read: the code points it stands for (`second`
/// 0 for one) and how many bytes it is after its `&`.
const Reference = struct { first: u21, second: u21 = 0, len: usize };

/// What a numeric reference to 0x80 to 0x9F stands for, as browsers
/// have it: windows-1252's characters; 0 for those it keeps (as
/// `tokenizer.zig` has them).
const c1_replacements = [32]u16{
    0x20AC, 0,      0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0,      0x017D, 0,
    0,      0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0,      0x017E, 0x0178,
};

/// The character reference at `text[at..]`, just past its `&` (§6.4,
/// as the HTML standard's tokenizer consumes one outside an attribute):
/// a name of the HTML standard's - the longest the text begins with,
/// its semicolon or not -, or `#` and decimal digits or `#x` and hex
/// ones, a semicolon after them taken too; null where there is none.
fn characterReference(text: []const u8, at: usize) ?Reference {
    if (at >= text.len) return null;
    if (isAlnum(text[at])) {
        const match = entities.longest(text[at..]) orelse return null;
        return .{ .first = match.first, .second = match.second, .len = match.len };
    }
    if (text[at] != '#') return null;
    var i = at + 1;
    const hex = i < text.len and (text[i] | 0x20) == 'x';
    if (hex) i += 1;
    const digits_at = i;
    var code: u32 = 0;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        const digit: u32 = if (isDigit(c))
            c - '0'
        else if (hex and (c | 0x20) >= 'a' and (c | 0x20) <= 'f')
            (c | 0x20) - 'a' + 10
        else
            break;
        // Held past the last code point, so that it cannot wrap.
        code = @min(code * (if (hex) @as(u32, 16) else 10) + digit, 0x110000);
    }
    if (i == digits_at) return null;
    if (i < text.len and text[i] == ';') i += 1;
    if (code == 0 or code > 0x10FFFF or (code >= 0xD800 and code <= 0xDFFF)) {
        code = 0xFFFD;
    } else if (code >= 0x80 and code <= 0x9F and c1_replacements[code - 0x80] != 0) {
        code = c1_replacements[code - 0x80];
    }
    return .{ .first = @intCast(code), .len = i - at };
}
