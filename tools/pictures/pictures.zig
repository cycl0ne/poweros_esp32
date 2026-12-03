// SPDX-License-Identifier: MIT
//! Pictures for the host tools that compare drawings - svgcompare's and
//! htmlcompare's: a PNG, a GIF, a JPEG or a WebP read as the disk's
//! datatypes read them, with their own code (classes/datatypes/), into
//! bytes of red, green, blue and coverage, stood up as its Exif says
//! the camera was held, as picture.datatype 1.2 stands it up; and a PNG
//! written of such bytes, to be looked at.

const std = @import("std");
const sdk = @import("sdk");
const decode = sdk.datatypes.png.decode;
const gif = @import("gif");
const lzw = @import("lzw");
const jpeg = @import("jpeg");
const webp = @import("webp");
const Io = std.Io;

/// A picture as bytes of red, green, blue and coverage.
pub const Picture = struct {
    width: u32,
    height: u32,
    rgba: []u8,
    /// How its pixels were turned from the file's: Exif's orientation,
    /// 1 where they are as the file has them (`PDTA_Orientation`).
    orientation: u32 = 1,
};

/// The picture `bytes` are, whichever of the four they are, stood up as
/// its Exif says; null for none of them.
pub fn read(gpa: std.mem.Allocator, bytes: []const u8) ?Picture {
    var picture = readPng(gpa, bytes) catch readGif(gpa, bytes) catch readJpeg(gpa, bytes) catch readWebp(gpa, bytes) catch return null;
    const orientation = orientationOf(bytes);
    if (orientation > 1) {
        if (turned(gpa, picture, orientation)) |up| {
            gpa.free(picture.rgba);
            picture = up;
            picture.orientation = orientation;
        }
    }
    return picture;
}

/// Exif's orientation in a JPEG's `APP1`, a PNG's `eXIf` or a WebP's
/// `EXIF`, as the datatypes read it; 1 for none.
pub fn orientationOf(bytes: []const u8) u32 {
    if (jpeg.exifOf(bytes)) |tiff| return sdk.datatypes.exif.orientation(tiff);
    if (webp.exifOf(bytes)) |tiff| return sdk.datatypes.exif.orientation(tiff);
    // A PNG's before its pixels alone, an `eXIf` before a text chunk's
    // raw profile (png.datatype 1.6's).
    var walk = decode.Walk.start(bytes) catch return 1;
    var profile: ?u32 = null;
    while (walk.next() catch return 1) |chunk| switch (chunk.id) {
        decode.ID_EXIF => return sdk.datatypes.exif.orientation(chunk.data),
        decode.ID_TEXT, decode.ID_ZTXT, decode.ID_ITXT => if (profile == null) {
            profile = profileOrientation(chunk);
        },
        decode.ID_IDAT, decode.ID_IEND => break,
        else => {},
    };
    return profile orelse 1;
}

/// The orientation in a PNG text chunk's Exif raw profile, its start
/// unpacked with std's inflate; null for a chunk that holds none.
fn profileOrientation(chunk: decode.Chunk) ?u32 {
    const text = decode.textOf(chunk) orelse return null;
    if (!decode.isExifProfile(text.keyword)) return null;
    var unpacked: [768]u8 = undefined;
    var words: []const u8 = text.words;
    if (text.zlib) {
        var reader: Io.Reader = .fixed(text.words);
        var window: [std.compress.flate.max_window_len]u8 = undefined;
        var unpacker: std.compress.flate.Decompress = .init(&reader, .zlib, &window);
        const got = unpacker.reader.readSliceShort(&unpacked) catch 0;
        words = unpacked[0..got];
    }
    var bytes: [320]u8 = undefined;
    return sdk.datatypes.exif.orientation(decode.rawProfile(words, &bytes));
}

/// A copy of `picture` turned as Exif's `orientation` turns a photo to
/// stand up (picture.datatype's `turnedFrom`): from 5 on, its width and
/// height change places. Null without the memory.
pub fn turned(gpa: std.mem.Allocator, picture: Picture, orientation: u32) ?Picture {
    const w = picture.width;
    const h = picture.height;
    const across = if (orientation >= 5) h else w;
    const down = if (orientation >= 5) w else h;
    const rgba = gpa.alloc(u8, @as(usize, across) * down * 4) catch return null;
    for (0..down) |y| {
        for (0..across) |x| {
            const at = turnedFrom(orientation, w, h, @intCast(x), @intCast(y));
            const from = (@as(usize, at[1]) * w + at[0]) * 4;
            @memcpy(rgba[(y * across + x) * 4 ..][0..4], picture.rgba[from..][0..4]);
        }
    }
    return .{ .width = across, .height = down, .rgba = rgba, .orientation = picture.orientation };
}

/// Where in a picture `width` by `height` the pixel at (`x`, `y`) of it
/// turned by `orientation` comes from (picture.datatype's `turnedFrom`).
fn turnedFrom(orientation: u32, width: u32, height: u32, x: u32, y: u32) [2]u32 {
    return switch (orientation) {
        2 => .{ width - 1 - x, y },
        3 => .{ width - 1 - x, height - 1 - y },
        4 => .{ x, height - 1 - y },
        5 => .{ y, x },
        6 => .{ y, height - 1 - x },
        7 => .{ width - 1 - y, height - 1 - x },
        8 => .{ width - 1 - y, x },
        else => .{ x, y },
    };
}

/// The orientation that turns a picture turned by `orientation` back:
/// a quarter turn's the other way, the rest their own.
pub fn undoing(orientation: u32) u32 {
    return switch (orientation) {
        6 => 8,
        8 => 6,
        else => orientation,
    };
}

/// A GIF's first picture on its screen, what it leaves clear clear.
pub fn readGif(gpa: std.mem.Allocator, file: []const u8) !Picture {
    const screen = try gif.readScreen(file);
    const picture = (try gif.readFirst(file, screen)) orelse return error.NoPicture;
    const compressed = try gpa.alloc(u8, try gif.blockBytes(file, picture.data_at));
    defer gpa.free(compressed);
    const got = gif.gatherBlocks(file, picture.data_at, compressed);
    const indices = try gpa.alloc(u8, @as(usize, picture.width) * picture.height);
    defer gpa.free(indices);
    @memset(indices, 0);
    const work = try gpa.create(lzw.Work);
    defer gpa.destroy(work);
    work.* = .{};
    const written = lzw.decode(work, picture.min_code_size, compressed[0..got], indices) catch indices.len;
    const rgba = try gpa.alloc(u8, @as(usize, screen.width) * screen.height * 4);
    @memset(rgba, 0);
    var row: u32 = 0;
    while (row < written / picture.width) : (row += 1) {
        const y = picture.top + gif.rowOf(picture, row);
        if (y >= screen.height) continue;
        for (0..picture.width) |column| {
            const x = picture.left + column;
            if (x >= screen.width) continue;
            const index = indices[row * picture.width + column];
            if (picture.transparent == index or @as(usize, index) * 3 + 2 >= picture.palette.len) continue;
            const at = rgba[(@as(usize, y) * screen.width + x) * 4 ..][0..4];
            at.* = .{ picture.palette[@as(usize, index) * 3], picture.palette[@as(usize, index) * 3 + 1], picture.palette[@as(usize, index) * 3 + 2], 0xFF };
        }
    }
    return .{ .width = screen.width, .height = screen.height, .rgba = rgba };
}

/// A JPEG as the disk's jpeg.datatype reads one, each pixel's colour
/// from the nearest sample of each plane.
pub fn readJpeg(gpa: std.mem.Allocator, file: []const u8) !Picture {
    const work = try gpa.create(jpeg.Work);
    defer gpa.destroy(work);
    work.* = .{};
    try jpeg.readHeaders(file, work);
    var planes: [4]?[]u8 = @splat(null);
    defer for (planes) |plane| if (plane) |held| gpa.free(held);
    var gathered: [4]?[]i16 = @splat(null);
    defer for (gathered) |numbers| if (numbers) |held| gpa.free(held);
    for (work.component[0..work.count], 0..) |*component, index| {
        component.stride = jpeg.planeStride(work, component);
        component.lines = jpeg.planeLines(work, component);
        const plane = try gpa.alloc(u8, @as(usize, component.stride) * component.lines);
        @memset(plane, 0);
        planes[index] = plane;
        component.plane = plane.ptr;
        if (work.in_passes) {
            const numbers = try gpa.alloc(i16, jpeg.coefficientBytes(work, component) / 2);
            @memset(numbers, 0);
            gathered[index] = numbers;
            component.coefficients = numbers.ptr;
        }
    }
    try jpeg.readScan(file, work);
    const rgba = try gpa.alloc(u8, @as(usize, work.width) * work.height * 4);
    for (0..work.height) |y| {
        for (0..work.width) |x| {
            var sample: [3]u8 = undefined;
            for (work.component[0..@min(work.count, 3)], 0..) |*component, index| {
                const across = @min(x * component.across / work.max_across, component.stride - 1);
                const down = @min(y * component.down / work.max_down, component.lines - 1);
                sample[index] = component.plane[down * component.stride + across];
            }
            const at = rgba[(y * work.width + x) * 4 ..][0..4];
            if (work.count < 3) {
                at.* = .{ sample[0], sample[0], sample[0], 0xFF };
            } else {
                jpeg.toRGB(sample[0], sample[1], sample[2], at[0..3]);
                at[3] = 0xFF;
            }
        }
    }
    return .{ .width = work.width, .height = work.height, .rgba = rgba };
}

/// A WebP as the disk's webp.datatype reads one: the picture, or an
/// animation's first frame on its canvas.
pub fn readWebp(gpa: std.mem.Allocator, file: []const u8) !Picture {
    const info = try webp.readInfo(file);
    const total = @as(usize, info.width) * info.height;
    const words = try gpa.alloc(u32, total);
    defer gpa.free(words);
    @memset(words, 0);
    if (info.image) |image| {
        try webp.decodeImage(webp_env, image, info.width, info.height, words);
    } else {
        const frame = try webp.readFrame(file, &info, info.frames_at) orelse return error.NoFrame;
        const frame_words = try gpa.alloc(u32, @as(usize, frame.width) * frame.height);
        defer gpa.free(frame_words);
        try webp.decodeImage(webp_env, frame.image, frame.width, frame.height, frame_words);
        var canvas = webp.Canvas{ .pixels = words, .width = info.width, .height = info.height };
        canvas.add(&frame, frame_words);
    }
    const rgba = try gpa.alloc(u8, total * 4);
    for (words, 0..) |word, i| rgba[i * 4 ..][0..4].* = .{ @truncate(word >> 16), @truncate(word >> 8), @truncate(word), @truncate(word >> 24) };
    return .{ .width = info.width, .height = info.height, .rgba = rgba };
}

/// The WebP decoder's memory, from the host's, on 16 bytes.
const webp_env = webp.Env{ .ctx = undefined, .alloc = webpAlloc, .free = webpFree };

fn webpAlloc(_: *anyopaque, length: usize, clear: bool) ?[*]u8 {
    const block = std.heap.page_allocator.alignedAlloc(u8, .@"16", length) catch return null;
    if (clear) @memset(block, 0);
    return block.ptr;
}

fn webpFree(_: *anyopaque, block: [*]u8, length: usize) void {
    const aligned: [*]align(16) u8 = @alignCast(block);
    std.heap.page_allocator.free(aligned[0..length]);
}

/// A PNG of one pass - what rsvg-convert writes - as RGBA.
pub fn readPng(gpa: std.mem.Allocator, file: []const u8) !Picture {
    const info = try decode.readInfo(file);
    var joined: std.ArrayList(u8) = .empty;
    defer joined.deinit(gpa);
    var plte: []const u8 = &.{};
    var trns: []const u8 = &.{};
    var walk = try decode.Walk.start(file);
    while (try walk.next()) |chunk| switch (chunk.id) {
        decode.ID_PLTE => plte = chunk.data,
        decode.ID_TRNS => trns = chunk.data,
        decode.ID_IDAT => try joined.appendSlice(gpa, chunk.data),
        decode.ID_IEND => break,
        else => {},
    };
    var palette = decode.Palette{};
    try decode.readPalette(info, &palette, plte, trns);
    var reader: Io.Reader = .fixed(joined.items);
    var raw: Io.Writer.Allocating = .init(gpa);
    defer raw.deinit();
    var unpacker: std.compress.flate.Decompress = .init(&reader, .zlib, &.{});
    _ = try unpacker.reader.streamRemaining(&raw.writer);
    const rows = raw.written();
    const zero = try gpa.alloc(u8, info.rowBytes(info.width));
    defer gpa.free(zero);
    @memset(zero, 0);
    const rgba = try gpa.alloc(u8, @as(usize, info.width) * info.height * 4);
    errdefer gpa.free(rgba);
    if (info.interlace == 0) {
        const stride = info.rowBytes(info.width);
        if (rows.len < @as(usize, info.height) * (stride + 1)) return error.Truncated;
        for (0..info.height) |y| {
            const row = rows[y * (stride + 1) ..][0 .. stride + 1];
            const above = if (y == 0) zero else rows[(y - 1) * (stride + 1) + 1 ..][0..stride];
            try decode.unfilter(row[0], row[1..], above, info.pixelBytes());
            decode.expand(info, &palette, row[1..], info.width, rgba[y * info.width * 4 ..][0 .. info.width * 4]);
        }
        return .{ .width = info.width, .height = info.height, .rgba = rgba };
    }
    // Adam7: seven passes, each a smaller picture of its own rows, its
    // pixels put where the pass says (png.datatype's).
    const colour = try gpa.alloc(u8, @as(usize, info.width) * 4);
    defer gpa.free(colour);
    var at: usize = 0;
    for (0..7) |pass| {
        const size = decode.passSize(info, pass);
        if (size.width == 0 or size.height == 0) continue;
        const stride = info.rowBytes(size.width);
        if (rows.len < at + @as(usize, size.height) * (stride + 1)) return error.Truncated;
        const start_x = decode.passes[pass][0];
        const start_y = decode.passes[pass][1];
        const step_x = decode.passes[pass][2];
        const step_y = decode.passes[pass][3];
        for (0..size.height) |y| {
            const row = rows[at + y * (stride + 1) ..][0 .. stride + 1];
            const above = if (y == 0) zero[0..stride] else rows[at + (y - 1) * (stride + 1) + 1 ..][0..stride];
            try decode.unfilter(row[0], row[1..], above, info.pixelBytes());
            decode.expand(info, &palette, row[1..], size.width, colour[0 .. size.width * 4]);
            const into_y = start_y + y * step_y;
            for (0..size.width) |x| {
                const into_x = start_x + x * step_x;
                @memcpy(rgba[(into_y * info.width + into_x) * 4 ..][0..4], colour[x * 4 ..][0..4]);
            }
        }
        at += @as(usize, size.height) * (stride + 1);
    }
    return .{ .width = info.width, .height = info.height, .rgba = rgba };
}

/// A PNG of RGBA, its rows kept as they are (filter 0) and stored, not
/// compressed: for looking at, not for keeping.
pub fn writePng(gpa: std.mem.Allocator, io: Io, path: []const u8, width: u32, height: u32, rgba: []const u8) !void {
    var raw: std.ArrayList(u8) = .empty;
    defer raw.deinit(gpa);
    for (0..height) |y| {
        try raw.append(gpa, 0);
        try raw.appendSlice(gpa, rgba[y * width * 4 ..][0 .. width * 4]);
    }
    var z: std.ArrayList(u8) = .empty;
    defer z.deinit(gpa);
    try z.appendSlice(gpa, &.{ 0x78, 0x01 });
    var at: usize = 0;
    while (true) {
        const n: u16 = @intCast(@min(raw.items.len - at, 65535));
        const last = at + n == raw.items.len;
        try z.append(gpa, if (last) 1 else 0);
        try z.appendSlice(gpa, &std.mem.toBytes(std.mem.nativeToLittle(u16, n)));
        try z.appendSlice(gpa, &std.mem.toBytes(std.mem.nativeToLittle(u16, ~n)));
        try z.appendSlice(gpa, raw.items[at..][0..n]);
        at += n;
        if (last) break;
    }
    try z.appendSlice(gpa, &std.mem.toBytes(std.mem.nativeToBig(u32, std.hash.Adler32.hash(raw.items))));

    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    try out.appendSlice(gpa, &decode.signature);
    var header: [13]u8 = undefined;
    std.mem.writeInt(u32, header[0..4], width, .big);
    std.mem.writeInt(u32, header[4..8], height, .big);
    header[8..13].* = .{ 8, 6, 0, 0, 0 };
    try putChunk(gpa, &out, "IHDR", &header);
    try putChunk(gpa, &out, "IDAT", z.items);
    try putChunk(gpa, &out, "IEND", &.{});
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = out.items });
}

fn putChunk(gpa: std.mem.Allocator, out: *std.ArrayList(u8), id: *const [4]u8, data: []const u8) !void {
    var length: [4]u8 = undefined;
    std.mem.writeInt(u32, &length, @intCast(data.len), .big);
    try out.appendSlice(gpa, &length);
    try out.appendSlice(gpa, id);
    try out.appendSlice(gpa, data);
    var crc = std.hash.Crc32.init();
    crc.update(id);
    crc.update(data);
    var sum: [4]u8 = undefined;
    std.mem.writeInt(u32, &sum, crc.final(), .big);
    try out.appendSlice(gpa, &sum);
}
