// SPDX-License-Identifier: MIT
//! A font sent as WOFF2 (since 1.19), the W3C's second format of fonts
//! for the web, unpacked to the TrueType or OpenType file - or the
//! collection - it was made of.
//!
//! **The file** is a header of 48 bytes, a directory of the tables - a
//! byte of flags with the tag's number among the 63 known ones or the
//! tag after it, the length unpacked and, for a table transformed, the
//! length it has in the stream, both as up to five bytes of seven bits
//! (`UIntBase128`) -, for a collection a directory of its fonts, and
//! one stream packed with Brotli that holds every table one after the
//! other. The stream is unpacked whole by compression.library
//! (`FORMAT_BROTLI`), and the file put together around its tables
//! (`_sfnt.zig`). The metadata and the private block are not read.
//!
//! **A `glyf` table may be transformed** (its version 0), and the `loca`
//! of its font with it, of no length in the stream: the glyphs are seven
//! streams -
//! how many contours each has, how many points each contour has, a flag
//! a point, the points' steps as triplets, the glyphs made of others,
//! the boxes, the instructions - and are written out again as TrueType
//! glyphs, each point's step in the fewest bytes, a run of equal flags
//! repeated, each glyph on four bytes, and `loca` made of where they
//! start in the format the table names. A glyph's box is the one the
//! stream has, or the one its points make; a glyph made of others has
//! its own always.
//!
//! **An `hmtx` table may be transformed** (its version 1): the advances
//! as they are, and of the side bearings either list left out where
//! every one is its glyph's left edge - read back from the glyphs as
//! written.
//!
//! A file is read as far as it holds: a length past its end, a stream
//! too short, a glyph whose points leave what TrueType can write, a
//! transform of a table that has none, is a file not sound, and no font.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const compression = sdk.compression;
const _sfnt = @import("_sfnt.zig");

/// The file's first four bytes.
pub const signature: u32 = 0x774F_4632; // 'wOF2'

/// The most tables a file may have, and fonts a collection.
pub const most_tables = 1024;
const most_fonts = 256;

/// The tables the flags name by number, in the order of their numbers.
const known = blk: {
    const names = "cmap head hhea hmtx maxp name OS/2 post cvt  fpgm glyf loca prep CFF  VORG EBDT EBLC gasp hdmx kern LTSH PCLT VDMX vhea vmtx BASE GDEF GPOS GSUB EBSC JSTF MATH CBDT CBLC COLR CPAL SVG  sbix acnt avar bdat bloc bsln cvar fdsc feat fmtx fvar gvar hsty just lcar mort morx opbd prop trak Zapf Silf Glat Gloc Feat Sill";
    var tags: [63]u32 = undefined;
    for (&tags, 0..) |*tag, index| tag.* = tagOf(names[index * 5 ..][0..4]);
    break :blk tags;
};

fn tagOf(name: *const [4]u8) u32 {
    return std.mem.readInt(u32, name, .big);
}

const glyf_tag = tagOf("glyf");
const loca_tag = tagOf("loca");
const hmtx_tag = tagOf("hmtx");
const head_tag = tagOf("head");
const hhea_tag = tagOf("hhea");
const maxp_tag = tagOf("maxp");
const collection_flavor = tagOf("ttcf");

const Error = error{ NotSound, NoMemory };

/// The file `data` unpacked, in memory of `flags` the caller frees with
/// FreeVec: the bytes and their length. Null when it is not a sound
/// WOFF2 file, the stream does not unpack to its length, the file would
/// be longer than `most`, or there is not the memory.
///
/// `sys` is exec.library's base, or anything with its `AllocVec` and
/// `FreeVec`; `cb` compression.library's, or anything with its
/// `Uncompress` for Brotli - the host's tools hand their own
/// (`fontfiles.zig`).
pub fn unpack(sys: anytype, cb: anytype, data: []const u8, flags: u32, most: u32) ?[]u8 {
    return unpacked(sys, cb, data, flags, most) catch null;
}

/// One table of the directory: its tag, its transform, and where in the
/// stream it is and how long.
const Entry = struct {
    tag: u32,
    transformed: bool,
    from: u32 = 0,
    length: u32,
};

/// The tables of one font a transform reads, by their numbers.
const Parts = struct {
    glyf: ?u16 = null,
    loca: ?u16 = null,
    hmtx: ?u16 = null,
    head: ?u16 = null,
    hhea: ?u16 = null,
    maxp: ?u16 = null,

    fn of(entries: []const Entry, numbers: []const u16) Parts {
        var parts: Parts = .{};
        for (numbers) |number| {
            const tag = entries[number].tag;
            if (tag == glyf_tag) parts.glyf = number;
            if (tag == loca_tag) parts.loca = number;
            if (tag == hmtx_tag) parts.hmtx = number;
            if (tag == head_tag) parts.head = number;
            if (tag == hhea_tag) parts.hhea = number;
            if (tag == maxp_tag) parts.maxp = number;
        }
        return parts;
    }
};

fn unpacked(sys: anytype, cb: anytype, data: []const u8, flags: u32, most: u32) Error![]u8 {
    var reader: Reader = .{ .bytes = data };
    if (try reader.long() != signature) return error.NotSound;
    const flavor = try reader.long();
    _ = try reader.long(); // the file's length
    const count = try reader.word();
    _ = try reader.word();
    _ = try reader.long(); // the unpacked file's length, a hint
    const packed_length = try reader.long();
    _ = try reader.take(24); // the version, the metadata, the private block
    if (count == 0 or count > most_tables) return error.NotSound;

    // The directory, and the tables of the file put together.
    const lists = sys.AllocVec(count * (@sizeOf(Entry) + @sizeOf(_sfnt.Table)), exec.MEMF_ANY) orelse return error.NoMemory;
    defer sys.FreeVec(lists);
    const entries: []Entry = @as([*]Entry, @ptrCast(@alignCast(lists)))[0..count];
    const tables: []_sfnt.Table = @as([*]_sfnt.Table, @ptrCast(@alignCast(entries.ptr + count)))[0..count];
    var stream_length: u64 = 0;
    for (entries) |*entry| {
        const bits = try reader.byte();
        const tag = if (bits & 63 == 63) try reader.long() else known[bits & 63];
        const version = bits >> 6;
        const length = try reader.base128();
        // glyf and loca are transformed by version 0 and stored by 3;
        // hmtx transformed by 1; every other table stored by 0.
        const outlines = tag == glyf_tag or tag == loca_tag;
        const transformed = if (outlines) version == 0 else version != 0;
        if (outlines and version != 0 and version != 3) return error.NotSound;
        if (!outlines and transformed and !(tag == hmtx_tag and version == 1)) return error.NotSound;
        entry.* = .{ .tag = tag, .transformed = transformed, .length = if (transformed) try reader.base128() else length };
        if (tag == loca_tag and transformed and entry.length != 0) return error.NotSound;
        entry.from = @intCast(@min(stream_length, std.math.maxInt(u32)));
        stream_length += entry.length;
        if (stream_length > most) return error.NotSound;
    }
    // The fonts: a collection's directory, counted and then read; else
    // one font of every table.
    var version: u32 = _sfnt.single;
    var font_count: u32 = 1;
    var numbers_count: u32 = count;
    const fonts_at = reader;
    if (flavor == collection_flavor) {
        version = try reader.long();
        font_count = try reader.small();
        if (font_count == 0 or font_count > most_fonts) return error.NotSound;
        numbers_count = 0;
        for (0..font_count) |_| {
            const tables_of = try reader.small();
            _ = try reader.long();
            for (0..tables_of) |_| {
                if (try reader.small() >= count) return error.NotSound;
            }
            numbers_count += tables_of;
            if (numbers_count > 16 * most_tables) return error.NotSound;
        }
    }
    const font_memory = sys.AllocVec(font_count * @sizeOf(_sfnt.Font) + numbers_count * 2 + 2, exec.MEMF_ANY) orelse return error.NoMemory;
    defer sys.FreeVec(font_memory);
    const fonts: []_sfnt.Font = @as([*]_sfnt.Font, @ptrCast(@alignCast(font_memory)))[0..font_count];
    const numbers: [*]u16 = @ptrCast(@alignCast(fonts.ptr + font_count));
    if (flavor == collection_flavor) {
        var again = fonts_at;
        _ = try again.long();
        _ = try again.small();
        var at: usize = 0;
        for (fonts) |*font| {
            const tables_of = try again.small();
            font.flavor = try again.long();
            for (numbers[at..][0..tables_of]) |*number| number.* = try again.small();
            font.tables = numbers[at..][0..tables_of];
            at += tables_of;
        }
    } else {
        for (numbers[0..count], 0..) |*number, index| number.* = @intCast(index);
        fonts[0] = .{ .flavor = flavor, .tables = numbers[0..count] };
    }

    // The stream, unpacked whole.
    const packed_bytes = try reader.take(packed_length);
    // `most` holds the length below 4 GiB: a size on every chip.
    const stream_memory = sys.AllocVec(@intCast(@max(1, stream_length)), exec.MEMF_ANY) orelse return error.NoMemory;
    defer sys.FreeVec(stream_memory);
    const stream: []u8 = @as([*]u8, @ptrCast(stream_memory))[0..@intCast(stream_length)];
    var unpacking: compression.Stream = .{ .next_in = packed_bytes.ptr, .avail_in = @intCast(packed_bytes.len), .next_out = stream.ptr, .avail_out = @intCast(stream.len) };
    if (cb.Uncompress(&unpacking, compression.FORMAT_BROTLI) != compression.COMPRESS_OK or unpacking.total_out != stream.len) return error.NotSound;

    // How long each table is written: as it is, or as its transform
    // makes it.
    for (entries, tables) |entry, *table| table.* = .{ .tag = entry.tag, .length = entry.length };
    for (entries, tables, 0..) |entry, *table, index| {
        if (!entry.transformed) continue;
        if (entry.tag == glyf_tag) {
            const made = try rebuild(stream[entry.from..][0..entry.length], null, null);
            table.length = made.glyf;
            tables[try locaOf(entries, fonts, @intCast(index))].length = made.loca;
        } else if (entry.tag == hmtx_tag) {
            const parts = partsOf(entries, fonts, @intCast(index)) orelse return error.NotSound;
            const glyphs = wordOf(stream, entries, parts.maxp orelse return error.NotSound, 4);
            const metrics = wordOf(stream, entries, parts.hhea orelse return error.NotSound, 34);
            if (metrics == 0 or metrics > glyphs) return error.NotSound;
            table.length = 4 * @as(u32, metrics) + 2 * @as(u32, glyphs - metrics);
        }
    }
    // A transformed loca is one a transformed glyf set.
    for (entries, tables) |entry, *table| {
        if (entry.tag == loca_tag and entry.transformed and table.length == 0) return error.NotSound;
    }

    const size = _sfnt.layout(version, fonts, tables, most) orelse return error.NotSound;
    const memory = sys.AllocVec(size, flags | exec.MEMF_CLEAR) orelse return error.NoMemory;
    errdefer sys.FreeVec(memory);
    const out: []u8 = @as([*]u8, @ptrCast(memory))[0..size];
    // Every table but a transformed hmtx, which reads the glyphs.
    for (entries, tables, 0..) |entry, table, index| {
        const from = stream[entry.from..][0..entry.length];
        if (!entry.transformed) {
            @memcpy(out[table.at..][0..table.length], from);
        } else if (entry.tag == glyf_tag) {
            const loca = tables[try locaOf(entries, fonts, @intCast(index))];
            _ = try rebuild(from, out[table.at..][0..table.length], out[loca.at..][0..loca.length]);
        }
    }
    // The glyphs' places are in the format head says they are - read
    // once every table is written, head coming after glyf in the
    // directory's order.
    for (entries, 0..) |entry, index| {
        if (!entry.transformed or entry.tag != glyf_tag) continue;
        const long = (try Glyf.of(stream[entry.from..][0..entry.length])).long;
        for (fonts) |font| {
            const parts = Parts.of(entries, font.tables);
            if (parts.glyf == null or parts.glyf.? != index) continue;
            const head = tables[parts.head orelse return error.NotSound];
            if (head.length < 54) return error.NotSound;
            if (std.mem.readInt(u16, out[head.at + 50 ..][0..2], .big) != @intFromBool(long)) return error.NotSound;
        }
    }
    for (entries, tables, 0..) |entry, table, index| {
        if (!entry.transformed or entry.tag != hmtx_tag) continue;
        const parts = partsOf(entries, fonts, @intCast(index)).?;
        try rebuildHmtx(stream[entry.from..][0..entry.length], out, tables, parts, out[table.at..][0..table.length]);
    }
    _sfnt.headers(out, version, fonts, tables);
    return out;
}

/// The `loca` of the transformed `glyf` table `number`: the one of a
/// font that has it, transformed too.
fn locaOf(entries: []const Entry, fonts: []const _sfnt.Font, number: u16) Error!u16 {
    const parts = partsOf(entries, fonts, number) orelse return error.NotSound;
    const loca = parts.loca orelse return error.NotSound;
    if (!entries[loca].transformed) return error.NotSound;
    return loca;
}

/// The parts of the font that has the table `number`.
fn partsOf(entries: []const Entry, fonts: []const _sfnt.Font, number: u16) ?Parts {
    for (fonts) |font| {
        if (std.mem.indexOfScalar(u16, font.tables, number) != null) return Parts.of(entries, font.tables);
    }
    return null;
}

/// The two bytes `at` into the stored table `number`, 0 past its end.
fn wordOf(stream: []const u8, entries: []const Entry, number: u16, at: u32) u16 {
    const entry = entries[number];
    if (entry.transformed or entry.length < at + 2) return 0;
    return std.mem.readInt(u16, stream[entry.from + at ..][0..2], .big);
}

// --- glyf -------------------------------------------------------------------------

/// The streams of a transformed `glyf` table, by their place.
const contour_stream = 0;
const point_stream = 1;
const flag_stream = 2;
const glyph_stream = 3;
const composite_stream = 4;
const box_stream = 5;
const instruction_stream = 6;

/// A transformed `glyf` table read: its glyphs' count, the format of
/// its `loca`, its streams, and which glyphs have a box of their own
/// and which overlap.
const Glyf = struct {
    count: u32,
    long: bool,
    streams: [7]Reader,
    boxes: []const u8,
    overlaps: ?[]const u8 = null,

    fn of(table: []const u8) Error!Glyf {
        var reader: Reader = .{ .bytes = table };
        _ = try reader.word();
        const options = try reader.word();
        const count = try reader.word();
        const format = try reader.word();
        if (format > 1) return error.NotSound;
        var lengths: [7]u32 = undefined;
        for (&lengths) |*length| length.* = try reader.long();
        var glyf: Glyf = .{ .count = count, .long = format == 1, .streams = undefined, .boxes = undefined };
        for (&glyf.streams, lengths) |*stream, length| stream.* = .{ .bytes = try reader.take(length) };
        // The boxes' bitmap is on longwords, the overlaps' on bytes.
        glyf.boxes = try glyf.streams[box_stream].take(4 * ((@as(usize, count) + 31) / 32));
        if (options & 1 != 0) glyf.overlaps = try reader.take((@as(usize, count) + 7) / 8);
        return glyf;
    }
};

/// The glyphs of the transformed `glyf` table `table` written into
/// `glyf_out` and where they start into `loca_out` - or, with both
/// null, only measured: how long the two tables are, and whether `loca`
/// holds longwords.
fn rebuild(table: []const u8, glyf_out: ?[]u8, loca_out: ?[]u8) Error!struct { glyf: u32, loca: u32, long: bool } {
    var glyf = try Glyf.of(table);
    var out: Writer = .{ .out = glyf_out };
    var places: Writer = .{ .out = loca_out };
    for (0..glyf.count + 1) |index| {
        // Where the glyph starts; the last, where the table ends. A
        // short loca holds half the offset in 16 bits.
        if (!glyf.long and out.at > 0x1_FFFE) return error.NotSound;
        if (glyf.long) places.long(@intCast(out.at)) else places.word(@intCast(out.at / 2));
        if (index == glyf.count) break;
        const contours = try glyf.streams[contour_stream].signed();
        if (contours == 0) {
            if (bit(glyf.boxes, index)) return error.NotSound;
        } else if (contours > 0) {
            try simple(&glyf, index, @intCast(contours), &out);
        } else if (contours == -1) {
            try composite(&glyf, index, &out);
        } else return error.NotSound;
        out.pad();
        if (out.at > std.math.maxInt(u32) / 2) return error.NotSound;
    }
    return .{ .glyf = @intCast(out.at), .loca = @intCast(places.at), .long = glyf.long };
}

/// Whether bit `index` of a bitmap is set, the first glyph the highest
/// bit of the first byte.
fn bit(bitmap: []const u8, index: usize) bool {
    return bitmap[index >> 3] & (@as(u8, 0x80) >> @intCast(index & 7)) != 0;
}

/// A glyph's box.
const Box = struct {
    x_min: i32 = std.math.maxInt(i32),
    y_min: i32 = std.math.maxInt(i32),
    x_max: i32 = std.math.minInt(i32),
    y_max: i32 = std.math.minInt(i32),

    fn add(box: *Box, x: i32, y: i32) void {
        box.x_min = @min(box.x_min, x);
        box.y_min = @min(box.y_min, y);
        box.x_max = @max(box.x_max, x);
        box.y_max = @max(box.y_max, y);
    }

    fn read(reader: *Reader) Error!Box {
        return .{ .x_min = try reader.signed(), .y_min = try reader.signed(), .x_max = try reader.signed(), .y_max = try reader.signed() };
    }

    fn write(box: Box, out: *Writer) void {
        for ([_]i32{ box.x_min, box.y_min, box.x_max, box.y_max }) |value| out.word(@bitCast(@as(i16, @intCast(value))));
    }
};

/// Glyph `index`, of `contours` contours, written as a TrueType glyph:
/// its box, the ends of its contours, its instructions, its flags and
/// its points' steps.
fn simple(glyf: *Glyf, index: usize, contours: u32, out: *Writer) Error!void {
    // How many points each contour has: read for the total here, and
    // again as their ends are written.
    const counts = glyf.streams[point_stream];
    var total: u32 = 0;
    for (0..contours) |_| {
        const points = try glyf.streams[point_stream].small();
        if (points == 0) return error.NotSound;
        total += points;
        if (total > 0xFFFF) return error.NotSound;
    }
    // The points walked once to measure, and again as they are written.
    const flags_from = glyf.streams[flag_stream];
    const steps_from = glyf.streams[glyph_stream];
    const overlap = if (glyf.overlaps) |bitmap| bit(bitmap, index) else false;
    var box: Box = .{};
    var flags: Writer = .{ .out = null };
    var xs: Writer = .{ .out = null };
    var ys: Writer = .{ .out = null };
    try walk(&glyf.streams[flag_stream], &glyf.streams[glyph_stream], total, overlap, &box, &flags, &xs, &ys);
    const code_length = try glyf.streams[glyph_stream].small();
    const code = try glyf.streams[instruction_stream].take(code_length);
    if (bit(glyf.boxes, index)) box = try Box.read(&glyf.streams[box_stream]);

    out.word(@intCast(contours));
    box.write(out);
    var again = counts;
    var end: u32 = 0;
    for (0..contours) |_| {
        end += try again.small();
        out.word(@intCast(end - 1));
    }
    out.word(code_length);
    out.bytes(code);
    if (out.out != null) {
        var flags_out: Writer = .{ .out = out.out, .at = out.at };
        var xs_out: Writer = .{ .out = out.out, .at = out.at + flags.at };
        var ys_out: Writer = .{ .out = out.out, .at = out.at + flags.at + xs.at };
        var flag_reader = flags_from;
        var step_reader = steps_from;
        try walk(&flag_reader, &step_reader, total, overlap, null, &flags_out, &xs_out, &ys_out);
    }
    out.at += flags.at + xs.at + ys.at;
}

/// A glyph's `total` points read from their flags and triplets, each
/// step written into `xs` and `ys` in the fewest bytes and its flag
/// into `flags`, a run of equal ones repeated; the box they make into
/// `box`.
fn walk(flag_reader: *Reader, step_reader: *Reader, total: u32, overlap: bool, box: ?*Box, flags: *Writer, xs: *Writer, ys: *Writer) Error!void {
    var x: i32 = 0;
    var y: i32 = 0;
    var run: Run = .{};
    for (0..total) |point| {
        const step = try stepOf(try flag_reader.byte(), step_reader);
        // TrueType writes a point in 16 bits, and its step too.
        if (step.dx < -32768 or step.dx > 32767 or step.dy < -32768 or step.dy > 32767) return error.NotSound;
        x += step.dx;
        y += step.dy;
        if (x < -32768 or x > 32767 or y < -32768 or y > 32767) return error.NotSound;
        if (box) |measured| measured.add(x, y);
        var flag: u8 = if (step.on) 0x01 else 0;
        if (point == 0 and overlap) flag |= 0x40;
        flag |= coordinate(step.dx, xs, 0x02, 0x10);
        flag |= coordinate(step.dy, ys, 0x04, 0x20);
        run.add(flag, flags);
    }
    run.end(flags);
    if (box) |measured| {
        if (total == 0) measured.* = .{ .x_min = 0, .y_min = 0, .x_max = 0, .y_max = 0 };
    }
}

/// A step written as TrueType writes it: none for 0, a byte and its
/// sign in the flag for up to 255, else 16 bits. The flag's bits for it.
fn coordinate(delta: i32, out: *Writer, short: u8, same: u8) u8 {
    if (delta == 0) return same;
    if (delta >= -255 and delta <= 255) {
        out.byte(@intCast(@abs(delta)));
        return short | (if (delta > 0) same else 0);
    }
    out.word(@bitCast(@as(i16, @intCast(delta))));
    return 0;
}

/// Equal flags one after the other, written as the first with the
/// repeat bit and how many more.
const Run = struct {
    flag: u8 = 0,
    more: u8 = 0,
    open: bool = false,

    fn add(run: *Run, flag: u8, out: *Writer) void {
        if (run.open and run.flag == flag and run.more < 255) {
            run.more += 1;
            return;
        }
        run.end(out);
        run.* = .{ .flag = flag, .open = true };
    }

    fn end(run: *Run, out: *Writer) void {
        if (!run.open) return;
        if (run.more != 0) {
            out.byte(run.flag | 0x08);
            out.byte(run.more);
        } else out.byte(run.flag);
        run.open = false;
    }
};

/// One point's step and whether it is on the curve, from its flag and
/// the triplet's bytes after it, as WOFF2's table of 128 encodings has
/// them.
fn stepOf(flag_byte: u8, reader: *Reader) Error!struct { dx: i32, dy: i32, on: bool } {
    const on = flag_byte & 0x80 == 0;
    const flag: u32 = flag_byte & 0x7F;
    if (flag < 10) {
        const low: u32 = try reader.byte();
        return .{ .dx = 0, .dy = signOf(flag, ((flag & 14) << 7) + low), .on = on };
    }
    if (flag < 20) {
        const low: u32 = try reader.byte();
        return .{ .dx = signOf(flag, (((flag - 10) & 14) << 7) + low), .dy = 0, .on = on };
    }
    if (flag < 84) {
        const high = flag - 20;
        const low: u32 = try reader.byte();
        return .{ .dx = signOf(flag, 1 + (high & 0x30) + (low >> 4)), .dy = signOf(flag >> 1, 1 + ((high & 0x0C) << 2) + (low & 0x0F)), .on = on };
    }
    if (flag < 120) {
        const high = flag - 84;
        const x_low: u32 = try reader.byte();
        const y_low: u32 = try reader.byte();
        return .{ .dx = signOf(flag, 1 + ((high / 12) << 8) + x_low), .dy = signOf(flag >> 1, 1 + (((high % 12) >> 2) << 8) + y_low), .on = on };
    }
    if (flag < 124) {
        const first: u32 = try reader.byte();
        const middle: u32 = try reader.byte();
        const last: u32 = try reader.byte();
        return .{ .dx = signOf(flag, (first << 4) + (middle >> 4)), .dy = signOf(flag >> 1, ((middle & 0x0F) << 8) + last), .on = on };
    }
    const four = try reader.take(4);
    return .{
        .dx = signOf(flag, (@as(u32, four[0]) << 8) + four[1]),
        .dy = signOf(flag >> 1, (@as(u32, four[2]) << 8) + four[3]),
        .on = on,
    };
}

/// `value` positive where the flag's lowest bit is set, negative where not.
fn signOf(flag: u32, value: u32) i32 {
    const magnitude: i32 = @intCast(value);
    return if (flag & 1 != 0) magnitude else -magnitude;
}

/// Glyph `index`, made of others: its box, its components as the
/// stream has them, and its instructions where a component says it has
/// some.
fn composite(glyf: *Glyf, index: usize, out: *Writer) Error!void {
    if (!bit(glyf.boxes, index)) return error.NotSound;
    const box = try Box.read(&glyf.streams[box_stream]);
    const components = &glyf.streams[composite_stream];
    const start = components.at;
    var instructions = false;
    while (true) {
        const flags = try components.word();
        _ = try components.word(); // the glyph
        var length: usize = if (flags & 0x0001 != 0) 4 else 2;
        if (flags & 0x0008 != 0) {
            length += 2;
        } else if (flags & 0x0040 != 0) {
            length += 4;
        } else if (flags & 0x0080 != 0) length += 8;
        _ = try components.take(length);
        if (flags & 0x0100 != 0) instructions = true;
        if (flags & 0x0020 == 0) break;
    }
    out.word(0xFFFF);
    box.write(out);
    out.bytes(components.bytes[start..components.at]);
    if (instructions) {
        const code_length = try glyf.streams[glyph_stream].small();
        out.word(code_length);
        out.bytes(try glyf.streams[instruction_stream].take(code_length));
    }
}

// --- hmtx -------------------------------------------------------------------------

/// The transformed `hmtx` table `table` written into `into`: the
/// advances, and the side bearings it has or, for a list it left out,
/// each glyph's left edge as its glyph was written - 0 for a glyph of
/// no outline.
fn rebuildHmtx(table: []const u8, out: []const u8, tables: []const _sfnt.Table, parts: Parts, into: []u8) Error!void {
    var reader: Reader = .{ .bytes = table };
    const flags = try reader.byte();
    if (flags & 0xFC != 0) return error.NotSound;
    const head = tables[parts.head orelse return error.NotSound];
    const glyf = tables[parts.glyf orelse return error.NotSound];
    const loca = tables[parts.loca orelse return error.NotSound];
    const glyphs: u32 = std.mem.readInt(u16, out[tables[parts.maxp.?].at + 4 ..][0..2], .big);
    const metrics: u32 = std.mem.readInt(u16, out[tables[parts.hhea.?].at + 34 ..][0..2], .big);
    if (head.length < 54) return error.NotSound;
    const long = std.mem.readInt(u16, out[head.at + 50 ..][0..2], .big) != 0;
    if (loca.length < (glyphs + 1) * @as(u32, if (long) 4 else 2)) return error.NotSound;
    const advances = try reader.take(2 * metrics);
    const bearings = if (flags & 1 == 0) try reader.take(2 * metrics) else null;
    const rest = if (flags & 2 == 0) try reader.take(2 * (glyphs - metrics)) else null;
    var written: Writer = .{ .out = into };
    for (0..glyphs) |glyph| {
        if (glyph < metrics) written.bytes(advances[2 * glyph ..][0..2]);
        const given = if (glyph < metrics) bearings else rest;
        const at = if (glyph < metrics) glyph else glyph - metrics;
        if (given) |list| {
            written.bytes(list[2 * at ..][0..2]);
        } else {
            written.word(leftOf(out, glyf, loca, long, glyph));
        }
    }
}

/// The left edge of glyph `glyph` as written, 0 for one of no outline
/// or past the table.
fn leftOf(out: []const u8, glyf: _sfnt.Table, loca: _sfnt.Table, long: bool, glyph: usize) u16 {
    const places = out[loca.at..][0..loca.length];
    const start: u32 = if (long) std.mem.readInt(u32, places[4 * glyph ..][0..4], .big) else @as(u32, std.mem.readInt(u16, places[2 * glyph ..][0..2], .big)) * 2;
    const end: u32 = if (long) std.mem.readInt(u32, places[4 * glyph + 4 ..][0..4], .big) else @as(u32, std.mem.readInt(u16, places[2 * glyph + 2 ..][0..2], .big)) * 2;
    if (end <= start or end > glyf.length or end - start < 10) return 0;
    return std.mem.readInt(u16, out[glyf.at + start + 2 ..][0..2], .big);
}

// --- reading and writing ----------------------------------------------------------

/// Bytes read from the front, every read inside them.
const Reader = struct {
    bytes: []const u8,
    at: usize = 0,

    fn take(reader: *Reader, length: usize) Error![]const u8 {
        if (length > reader.bytes.len - reader.at) return error.NotSound;
        defer reader.at += length;
        return reader.bytes[reader.at..][0..length];
    }

    fn byte(reader: *Reader) Error!u8 {
        return (try reader.take(1))[0];
    }

    fn word(reader: *Reader) Error!u16 {
        return std.mem.readInt(u16, (try reader.take(2))[0..2], .big);
    }

    fn signed(reader: *Reader) Error!i16 {
        return @bitCast(try reader.word());
    }

    fn long(reader: *Reader) Error!u32 {
        return std.mem.readInt(u32, (try reader.take(4))[0..4], .big);
    }

    /// A `255UInt16`: a byte below 253 as it is; 253 and a word; 255
    /// and a byte above 253; 254 and a byte above 506.
    fn small(reader: *Reader) Error!u16 {
        const code = try reader.byte();
        return switch (code) {
            253 => try reader.word(),
            254 => @as(u16, try reader.byte()) + 506,
            255 => @as(u16, try reader.byte()) + 253,
            else => code,
        };
    }

    /// A `UIntBase128`: up to five bytes of seven bits, the highest
    /// first, the top bit set on all but the last; no leading zeros, and
    /// nothing past 32 bits.
    fn base128(reader: *Reader) Error!u32 {
        var value: u32 = 0;
        for (0..5) |index| {
            const next = try reader.byte();
            if (index == 0 and next == 0x80) return error.NotSound;
            if (value & 0xFE00_0000 != 0) return error.NotSound;
            value = (value << 7) | (next & 0x7F);
            if (next & 0x80 == 0) return value;
        }
        return error.NotSound;
    }
};

/// Bytes written from the front, or only counted where there is no
/// room: a table measured before it is written.
const Writer = struct {
    out: ?[]u8,
    at: usize = 0,

    fn byte(writer: *Writer, value: u8) void {
        if (writer.out) |out| {
            if (writer.at < out.len) out[writer.at] = value;
        }
        writer.at += 1;
    }

    fn word(writer: *Writer, value: u16) void {
        writer.byte(@intCast(value >> 8));
        writer.byte(@truncate(value));
    }

    fn long(writer: *Writer, value: u32) void {
        writer.word(@intCast(value >> 16));
        writer.word(@truncate(value));
    }

    fn bytes(writer: *Writer, values: []const u8) void {
        for (values) |value| writer.byte(value);
    }

    /// Zeros to the next four bytes.
    fn pad(writer: *Writer) void {
        while (writer.at % 4 != 0) writer.byte(0);
    }
};
