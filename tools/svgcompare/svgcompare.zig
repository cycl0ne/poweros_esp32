// SPDX-License-Identifier: MIT
//! svgcompare: SVG files drawn on the host as svg.datatype draws them,
//! and compared with what another renderer drew - rsvg-convert's, which
//! is what the disk's icons are made with.
//!
//!   svgcompare [--size N|WxH] [--detail] [--hash] [--fonts DIR] [--out DIR [--zoom Z]] <file.svg> <drawn.png> ...
//!   svgcompare [--fonts DIR] --suite DIR --report FILE <folder>
//!   svgcompare --summary LIST <directory of reports>
//!
//! Each SVG file is drawn N by N pixels (48 if not given), or W by H,
//! stretched to that as `rsvg-convert -w N -h N` stretches it, with svg.datatype's
//! own reading and drawing (`classes/datatypes/svg/`) and vector.library's
//! module, styled by css.library's (`css`): the same code as on the
//! machine, the libraries' jump tables left out - its media queries see
//! the size drawn, on a light screen. The PNG beside it is the other
//! renderer's picture.
//!
//! Text is drawn in the fonts of --fonts, a directory of font files -
//! resvg's tests' - each a family by the name it gives itself, and a
//! face of it chosen for a span as diskfont.library chooses one: the
//! generic families are resvg's tests' (Noto Serif, Noto Sans, Noto
//! Mono, Yellowtail, Sedgwick Ave Display), and the disk's `sans`,
//! `serif` and `mono` Noto's. The fonts are read by truetype.library's
//! own code and shaped by truetypeshaping.library's, and without
//! --fonts text is left out. A
//! picture of a `data:` address, or of a file an address names from the
//! SVG file's directory, is drawn when it is a PNG, a GIF, a JPEG or a
//! WebP the disk's datatypes read - an animated WebP as its first frame -
//! or an SVG document.
//!
//! The two are compared premultiplied - a channel times its coverage -
//! so that the colour of what is nearly clear does not count for more
//! than it shows. A line a file says how far apart they are: the mean of
//! every channel's difference and the largest, both as a share of full,
//! and how many pixels are more than a quarter apart somewhere. A file
//! is close enough when its mean is under 1 % and no pixel is more than
//! a quarter apart; the others are listed again at the end.
//!
//! --detail says where a file's largest difference is, and the two
//! colours there. --hash prints the pens of each drawing hashed as
//! `C:test/DTTime` hashes a picture's (FNV-1a, 64 bits, over the pens as
//! little-endian words), so a picture made on a machine can be held
//! against this drawing to the bit. With --out, every file's comparison is written there as a PNG, the
//! three side by side: this drawing, the other one, and the difference
//! four times over, each pixel Z by Z (1 if not given) to be seen.
//!
//! scripts/svg-compare.sh draws the Tango release's files with
//! rsvg-convert and runs this over them.
//!
//! **A suite of files.** --suite draws every SVG file under DIR/folder
//! that has a PNG of its name beside it, at that PNG's size, and writes a
//! line a file into FILE: `close`, `far`, or `unread` for a file this
//! reader or the PNG's cannot read, then the mean, the largest difference
//! and the pixels a quarter apart, then the file's path from DIR.
//! --summary reads every report in a directory, counts them by their
//! first folder, and
//! holds them against LIST, the files that are not close today, a path
//! from DIR a line (`#` begins a comment): a file not close and not on it
//! has come further away - it is named, and the run fails - and one on
//! it that came close is named to be taken off it. `zig build svg-suite`
//! runs a --suite a folder of resvg's suite (scripts/fetch-svg-suite.sh),
//! side by side, and a --summary of them against
//! tools/svgcompare/suite-far.txt.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const module = @import("vector");
const svg = @import("svg");
const style_ = @import("css");
const css = sdk.css;
const utility = sdk.utility;
const tt = @import("truetype");
const shaping = @import("shaping");
const truetype = sdk.truetype;
const tts = sdk.truetypeshaping;
const diskfont = sdk.diskfont;
const graphics = sdk.graphics;
const document = svg.document;
const pictures = @import("pictures");
const svgdraw = @import("svgdraw");
const host_rom = @import("host_rom");
const Io = std.Io;

/// The drawing, svg.datatype's on the host (`tools/svgdraw`).
const Sources = svgdraw.Sources;
const drawSvg = svgdraw.drawSvg;
const Picture = svgdraw.Picture;

fn fatal(comptime fmt: []const u8, args: anytype) noreturn {
    std.debug.print("svgcompare: " ++ fmt ++ "\n", args);
    std.process.exit(1);
}

/// FNV-1a, 64 bits, over the pens - 0xAARRGGBB - as little-endian
/// words: `C:test/DTTime`'s hash of a picture.
fn pensHash(rgba: []const u8) u64 {
    var h: u64 = 0xcbf29ce484222325;
    var i: usize = 0;
    while (i < rgba.len) : (i += 4) {
        for ([4]u8{ rgba[i + 2], rgba[i + 1], rgba[i], rgba[i + 3] }) |byte| {
            h ^= byte;
            h *%= 0x100000001b3;
        }
    }
    return h;
}

/// How far apart two pictures of one size are.
const Difference = struct {
    mean: f64,
    largest: u32,
    far: u32,
    /// Where the largest is.
    at: usize = 0,

    fn closeEnough(d: Difference) bool {
        return d.mean < 1.0 and d.largest <= 64;
    }
};

fn premultiplied(rgba: []const u8, i: usize, channel: usize) u32 {
    const a: u32 = rgba[i * 4 + 3];
    if (channel == 3) return a;
    return (@as(u32, rgba[i * 4 + channel]) * a + 127) / 255;
}

fn compare(ours: Picture, theirs: Picture, side: ?[]u8) Difference {
    var sum: u64 = 0;
    var largest: u32 = 0;
    var far: u32 = 0;
    var at: usize = 0;
    const pixels = @as(usize, ours.width) * ours.height;
    for (0..pixels) |i| {
        var most: u32 = 0;
        for (0..4) |c| {
            const a = premultiplied(ours.rgba, i, c);
            const b = premultiplied(theirs.rgba, i, c);
            const d = if (a > b) a - b else b - a;
            sum += d;
            most = @max(most, d);
        }
        if (most > largest) {
            largest = most;
            at = i;
        }
        if (most > 64) far += 1;
        if (side) |out| {
            // The three side by side, the difference four times over.
            const w = ours.width;
            const x = i % w;
            const y = i / w;
            const row = out[y * w * 3 * 4 ..];
            @memcpy(row[x * 4 ..][0..4], ours.rgba[i * 4 ..][0..4]);
            @memcpy(row[(w + x) * 4 ..][0..4], theirs.rgba[i * 4 ..][0..4]);
            const shown: u8 = @intCast(@min(most * 4, 255));
            row[(2 * w + x) * 4 ..][0..4].* = .{ shown, shown, shown, 255 };
        }
    }
    return .{
        .mean = @as(f64, @floatFromInt(sum)) * 100 / (@as(f64, @floatFromInt(pixels)) * 4 * 255),
        .largest = largest,
        .far = far,
        .at = at,
    };
}

/// Each pixel `zoom` by `zoom`; the same block for a zoom of 1.
fn zoomed(gpa: std.mem.Allocator, rgba: []u8, width: u32, height: u32, zoom: u32) ![]u8 {
    if (zoom == 1) return rgba;
    const out = try gpa.alloc(u8, @as(usize, width) * height * zoom * zoom * 4);
    const w = width * zoom;
    for (0..height * zoom) |y| {
        for (0..w) |x| {
            const from = ((y / zoom) * width + x / zoom) * 4;
            @memcpy(out[(y * w + x) * 4 ..][0..4], rgba[from..][0..4]);
        }
    }
    return out;
}

/// --suite: every SVG file under `root`/`folder` with a PNG of its name
/// beside it, drawn at that PNG's size and compared, a line a file into
/// the report at `report_path`.
fn runSuite(io: Io, arena: std.mem.Allocator, sources: *Sources, root: []const u8, folder: []const u8, report_path: []const u8) !void {
    const gpa = std.heap.page_allocator;
    const cwd = Io.Dir.cwd();
    const start = try std.fs.path.join(arena, &.{ root, folder });
    var dir = cwd.openDir(io, start, .{ .iterate = true }) catch |e| fatal("{s}: {t}", .{ start, e });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.basename, ".svg")) continue;
        try names.append(arena, try arena.dupe(u8, entry.path));
    }
    std.mem.sort([]const u8, names.items, {}, earlierName);

    var report: std.ArrayList(u8) = .empty;
    for (names.items) |name| {
        const svg_path = try std.fs.path.join(arena, &.{ start, name });
        const png_path = try std.mem.concat(arena, u8, &.{ svg_path[0 .. svg_path.len - ".svg".len], ".png" });
        const relative = try std.fs.path.join(arena, &.{ folder, name });
        // A file without a picture beside it is one a test names, not a
        // test.
        const reference = cwd.readFileAlloc(io, png_path, gpa, .limited(64 << 20)) catch continue;
        defer gpa.free(reference);
        const theirs = pictures.readPng(gpa, reference) catch {
            try report.print(arena, "unread 0 0 0 {s}\n", .{relative});
            continue;
        };
        defer gpa.free(theirs.rgba);
        if (theirs.width == 0 or theirs.width > 4096 or theirs.height == 0 or theirs.height > 4096) {
            try report.print(arena, "unread 0 0 0 {s}\n", .{relative});
            continue;
        }
        sources.directory = std.fs.path.dirname(svg_path) orelse ".";
        const text = cwd.readFileAlloc(io, svg_path, gpa, .limited(16 << 20)) catch |e| fatal("{s}: {t}", .{ svg_path, e });
        defer gpa.free(text);
        const ours = (try drawSvg(gpa, sources, text, theirs.width, theirs.height)) orelse {
            try report.print(arena, "unread 0 0 0 {s}\n", .{relative});
            continue;
        };
        defer gpa.free(ours.rgba);
        const d = compare(ours, theirs, null);
        try report.print(arena, "{s} {d:.2} {d:.1} {d} {s}\n", .{
            if (d.closeEnough()) "close" else "far",
            d.mean,
            @as(f64, @floatFromInt(d.largest)) * 100 / 255,
            d.far,
            relative,
        });
    }
    cwd.writeFile(io, .{ .sub_path = report_path, .data = report.items }) catch |e| fatal("{s}: {t}", .{ report_path, e });
}

fn earlierName(_: void, one: []const u8, other: []const u8) bool {
    return std.mem.lessThan(u8, one, other);
}

/// A folder's count in a --summary.
const FolderCount = struct { name: []const u8, close: u32 = 0, total: u32 = 0 };

/// --summary: the reports in `reports_path` counted by their first folder
/// and held against the list at `list_path`; the run fails when a file has
/// come further away.
fn summarize(io: Io, arena: std.mem.Allocator, list_path: []const u8, reports_path: []const u8) !void {
    const cwd = Io.Dir.cwd();
    const list = cwd.readFileAlloc(io, list_path, arena, .limited(1 << 20)) catch |e| fatal("{s}: {t}", .{ list_path, e });
    var known: std.StringHashMapUnmanaged(bool) = .empty;
    var lines = std.mem.tokenizeAny(u8, list, "\r\n");
    while (lines.next()) |line| {
        const path = std.mem.trim(u8, line, " \t");
        if (path.len == 0 or path[0] == '#') continue;
        try known.put(arena, path, false);
    }

    var folders: std.ArrayList(FolderCount) = .empty;
    var worse: std.ArrayList([]const u8) = .empty;
    var better: std.ArrayList([]const u8) = .empty;
    var close: u32 = 0;
    var total: u32 = 0;
    var reports = cwd.openDir(io, reports_path, .{ .iterate = true }) catch |e| fatal("{s}: {t}", .{ reports_path, e });
    defer reports.close(io);
    var walker = try reports.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const report = reports.readFileAlloc(io, entry.path, arena, .limited(16 << 20)) catch |e| fatal("{s}: {t}", .{ entry.path, e });
        var report_lines = std.mem.tokenizeScalar(u8, report, '\n');
        while (report_lines.next()) |line| {
            var fields = std.mem.splitScalar(u8, line, ' ');
            const verdict = fields.first();
            for (0..3) |_| _ = fields.next();
            const path = fields.rest();
            const is_close = std.mem.eql(u8, verdict, "close");
            const first = path[0 .. std.mem.indexOfScalar(u8, path, '/') orelse path.len];
            const count = for (folders.items) |*folder| {
                if (std.mem.eql(u8, folder.name, first)) break folder;
            } else blk: {
                try folders.append(arena, .{ .name = first });
                break :blk &folders.items[folders.items.len - 1];
            };
            count.total += 1;
            total += 1;
            if (is_close) {
                count.close += 1;
                close += 1;
            }
            if (known.getPtr(path)) |seen| {
                seen.* = true;
                if (is_close) try better.append(arena, path);
            } else if (!is_close) {
                try worse.append(arena, line);
            }
        }
    }
    std.mem.sort(FolderCount, folders.items, {}, earlierFolder);
    std.debug.print("{d} of {d} close\n", .{ close, total });
    for (folders.items) |folder| std.debug.print("  {s:<16} {d:>4} of {d}\n", .{ folder.name, folder.close, folder.total });
    if (better.items.len != 0) {
        std.debug.print("close now, to be taken off {s}:\n", .{list_path});
        for (better.items) |path| std.debug.print("  {s}\n", .{path});
    }
    var stale = known.iterator();
    var named_stale = false;
    while (stale.next()) |entry| {
        if (entry.value_ptr.*) continue;
        if (!named_stale) std.debug.print("on {s} and in no report:\n", .{list_path});
        named_stale = true;
        std.debug.print("  {s}\n", .{entry.key_ptr.*});
    }
    if (worse.items.len != 0) {
        std.debug.print("further away than {s} allows - verdict, mean %, largest %, pixels a quarter apart, file:\n", .{list_path});
        for (worse.items) |line| std.debug.print("  {s}\n", .{line});
        std.process.exit(1);
    }
}

fn earlierFolder(_: void, one: FolderCount, other: FolderCount) bool {
    return std.mem.lessThan(u8, one.name, other.name);
}

/// unicode.library as the system has it, laid out by hand on the host
/// (exec stands on the host only in a test): what each character is,
/// for a text's shaping and a page's layout.
fn unicodeOnHost() !*sdk.interface.unicode.UnicodeBase {
    const block = try std.heap.page_allocator.alignedAlloc(u8, .@"8", host_rom.unicode.host_size);
    return host_rom.unicode.makeOnHost(block[0..host_rom.unicode.host_size]);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const gpa = std.heap.page_allocator;
    const args = try init.minimal.args.toSlice(arena);
    var width: u32 = 48;
    var height: u32 = 48;
    var out_dir: ?[]const u8 = null;
    var zoom: u32 = 1;
    var detail = false;
    var hash = false;
    var fonts: ?[]const u8 = null;
    var suite: ?[]const u8 = null;
    var report: ?[]const u8 = null;
    var summary: ?[]const u8 = null;
    var files: std.ArrayList([]const u8) = .empty;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--size") and i + 1 < args.len) {
            i += 1;
            // N by N, or W by H: a picture of another shape at the size
            // `C:test/DTTime WIDTH W HEIGHT H` makes it.
            var sides = std.mem.splitScalar(u8, args[i], 'x');
            width = std.fmt.parseInt(u32, sides.first(), 10) catch fatal("{s}: not a size", .{args[i]});
            height = if (sides.next()) |h| std.fmt.parseInt(u32, h, 10) catch fatal("{s}: not a size", .{args[i]}) else width;
        } else if (std.mem.eql(u8, args[i], "--detail")) {
            detail = true;
        } else if (std.mem.eql(u8, args[i], "--hash")) {
            hash = true;
        } else if (std.mem.eql(u8, args[i], "--fonts") and i + 1 < args.len) {
            i += 1;
            fonts = args[i];
        } else if (std.mem.eql(u8, args[i], "--zoom") and i + 1 < args.len) {
            i += 1;
            zoom = std.fmt.parseInt(u32, args[i], 10) catch fatal("{s}: not a zoom", .{args[i]});
            if (zoom == 0 or zoom > 16) fatal("{s}: a zoom of 1 to 16", .{args[i]});
        } else if (std.mem.eql(u8, args[i], "--out") and i + 1 < args.len) {
            i += 1;
            out_dir = args[i];
        } else if (std.mem.eql(u8, args[i], "--suite") and i + 1 < args.len) {
            i += 1;
            suite = args[i];
        } else if (std.mem.eql(u8, args[i], "--report") and i + 1 < args.len) {
            i += 1;
            report = args[i];
        } else if (std.mem.eql(u8, args[i], "--summary") and i + 1 < args.len) {
            i += 1;
            summary = args[i];
        } else try files.append(arena, args[i]);
    }
    if (summary) |list| {
        if (files.items.len != 1) fatal("usage: svgcompare --summary LIST <directory of reports>", .{});
        return summarize(io, arena, list, files.items[0]);
    }
    if (suite) |root| {
        if (files.items.len != 1 or report == null) fatal("usage: svgcompare [--fonts DIR] --suite DIR --report FILE <folder>", .{});
        var suite_sources = Sources{ .io = io, .unicode_base = try unicodeOnHost(), .fonts = fonts };
        return runSuite(io, arena, &suite_sources, root, files.items[0], report.?);
    }
    if (files.items.len == 0 or files.items.len % 2 != 0 or width == 0 or width > 4096 or height == 0 or height > 4096) {
        fatal("usage: svgcompare [--size N|WxH] [--out DIR] <file.svg> <drawn.png> ...", .{});
    }
    const cwd = Io.Dir.cwd();
    var sources = Sources{ .io = io, .unicode_base = try unicodeOnHost(), .fonts = fonts };
    var close: u32 = 0;
    var failed: std.ArrayList([]const u8) = .empty;
    var mean_sum: f64 = 0;
    var pair: usize = 0;
    while (pair < files.items.len) : (pair += 2) {
        const svg_path = files.items[pair];
        const png_path = files.items[pair + 1];
        const name = std.fs.path.stem(svg_path);
        sources.directory = std.fs.path.dirname(svg_path) orelse ".";
        const text = cwd.readFileAlloc(io, svg_path, gpa, .limited(16 << 20)) catch |e| fatal("{s}: {t}", .{ svg_path, e });
        defer gpa.free(text);
        const ours = (try drawSvg(gpa, &sources, text, width, height)) orelse {
            std.debug.print("{s:<40} not SVG to this reader\n", .{name});
            try failed.append(arena, name);
            continue;
        };
        defer gpa.free(ours.rgba);
        const reference = cwd.readFileAlloc(io, png_path, gpa, .limited(64 << 20)) catch |e| fatal("{s}: {t}", .{ png_path, e });
        defer gpa.free(reference);
        const theirs = pictures.readPng(gpa, reference) catch |e| fatal("{s}: {t}", .{ png_path, e });
        defer gpa.free(theirs.rgba);
        if (theirs.width != width or theirs.height != height) fatal("{s}: {d}x{d}, not {d}x{d}", .{ png_path, theirs.width, theirs.height, width, height });
        var side: ?[]u8 = null;
        if (out_dir != null) {
            side = try gpa.alloc(u8, @as(usize, width) * height * 3 * 4);
        }
        defer if (side) |s| gpa.free(s);
        const d = compare(ours, theirs, side);
        mean_sum += d.mean;
        const ok = d.closeEnough();
        if (ok) close += 1 else try failed.append(arena, name);
        std.debug.print("{s:<40} mean {d:>5.2} %  largest {d:>5.1} %  {d:>5} pixels a quarter apart  {s}\n", .{
            name,
            d.mean,
            @as(f64, @floatFromInt(d.largest)) * 100 / 255,
            d.far,
            if (ok) "close" else "FAR",
        });
        if (hash) std.debug.print("    pens {x:0>16}\n", .{pensHash(ours.rgba)});
        if (detail and d.largest > 64) {
            const x = d.at % width;
            const y = d.at / width;
            std.debug.print("    largest at {d},{d}: ours {x:0>2}{x:0>2}{x:0>2}/{x:0>2}, theirs {x:0>2}{x:0>2}{x:0>2}/{x:0>2}\n", .{
                x,                         y,
                ours.rgba[d.at * 4],       ours.rgba[d.at * 4 + 1],
                ours.rgba[d.at * 4 + 2],   ours.rgba[d.at * 4 + 3],
                theirs.rgba[d.at * 4],     theirs.rgba[d.at * 4 + 1],
                theirs.rgba[d.at * 4 + 2], theirs.rgba[d.at * 4 + 3],
            });
        }
        if (out_dir) |dir| {
            const path = try std.fmt.allocPrint(arena, "{s}/{s}.png", .{ dir, name });
            const shown = try zoomed(gpa, side.?, width * 3, height, zoom);
            defer if (zoom != 1) gpa.free(shown);
            try pictures.writePng(gpa, io, path, width * 3 * zoom, height * zoom, shown);
        }
    }
    const count = files.items.len / 2;
    std.debug.print("\n{d} of {d} close enough, mean of the means {d:.2} %\n", .{ close, count, mean_sum / @as(f64, @floatFromInt(count)) });
    if (failed.items.len != 0) {
        std.debug.print("not close enough:", .{});
        for (failed.items) |name| std.debug.print(" {s}", .{name});
        std.debug.print("\n", .{});
    }
}
