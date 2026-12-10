// SPDX-License-Identifier: MIT
//! Host tests of `exfat/fs.zig`, through the packets dos sends: on a fresh
//! volume laid down by `exfat/testvolume.zig` - by default the 64 GB card
//! the 7B was tested with - and on the volume the Linux kernel wrote
//! (`exfat/testfixture.zig`). They bring up exec and utility.library from
//! the ROM, which a file the handler is built from may not name, so they
//! are here, where only the test build looks.
//!
//! One test writes the volume it made to the file `EXFAT_IMAGE` names, if
//! it names one, for `fsck.exfat -n` to judge.

const std = @import("std");
const sdk = @import("sdk");
const subject = @import("../exfat/fs.zig");
const Answer = @import("../_fat.zig").Answer;
const _fat = @import("../_fat.zig");
const DosPacket = sdk.dos.DosPacket;
const FileHandle = sdk.dos.FileHandle;
const FileInfoBlock = sdk.dos.FileInfoBlock;
const FileLock = sdk.dos.FileLock;
const UtilityBase = sdk.interface.utility.UtilityBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const dos = sdk.dos;
const fat = dos.fat;

const testing = std.testing;

/// What a SEEK or SET_FILE_SIZE came back with: dp_Res1 and dp_Res2, and
/// the handler's answer in the packet.
const Moved = struct { reply: Answer, answer: i64 };

/// A SEEK or SET_FILE_SIZE answered DOSTRUE with `answer`.
fn answered(answer: i64) Moved {
    return .{ .reply = .{ .res1 = dos.DOSTRUE, .res2 = 0 }, .answer = answer };
}
const notify_course = @import("_notify.zig");
const records_course = @import("_records.zig");
const cut_course = @import("_cut.zig");
const TestMedia = @import("../testmedia.zig").TestMedia;
const testvolume = @import("../exfat/testvolume.zig");
const fixture = @import("../exfat/testfixture.zig");
const names = @import("../exfat/names.zig");
const exfat_dir = @import("../exfat/dir.zig");
const Chain = @import("../exfat/table.zig").Chain;
const utility_library = @import("host_rom").utility;
const kexec = @import("host_rom").exec;
const unicode_library = @import("host_rom").unicode;
const TestFs = subject.FileSystem(TestMedia);

fn lockValue(held: ?*FileLock) isize {
    return @bitCast(@intFromPtr(held));
}

/// A medium and the file system mounted on it. Made in place: the file
/// system holds pointers into itself once it is mounted.
const Rig = struct {
    volume: ?*testvolume.Volume = null,
    /// The kernel's volume, when the rig is on that one.
    own_media: TestMedia = undefined,
    media: *TestMedia,
    ub: *UtilityBase,
    unicode_base: *UnicodeBase,
    fs: TestFs,

    pub fn init(rig: *Rig, options: testvolume.Options) !void {
        const utility = try utility_library.setUp();
        rig.ub = utility.iface();
        rig.unicode_base = try unicode_library.makeForTests();
        const volume = try testvolume.Volume.init(options);
        rig.volume = volume;
        rig.media = &volume.media;
        rig.fs = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
        try rig.fs.mount();
    }

    /// On the volume the kernel wrote, which has no partition table.
    fn initKernel(rig: *Rig) !void {
        const utility = try utility_library.setUp();
        rig.ub = utility.iface();
        rig.unicode_base = try unicode_library.makeForTests();
        rig.volume = null;
        rig.own_media = TestMedia.init(512, fixture.blocks());
        try fixture.load(&rig.own_media, 0);
        rig.media = &rig.own_media;
        rig.fs = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
        try rig.fs.mount();
    }

    fn remount(rig: *Rig) !void {
        rig.fs.deinit();
        rig.fs = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
        try rig.fs.mount();
    }

    /// Everything given back: the file system freed all it took.
    pub fn deinit(rig: *Rig) void {
        rig.fs.deinit();
        const left = rig.media.live;
        if (rig.volume) |volume| volume.deinit() else rig.own_media.deinit();
        kexec.deinit();
        testing.expectEqual(@as(usize, 0), left) catch @panic("the file system did not give back all it took");
    }

    pub fn send(rig: *Rig, action: dos.ActionCode, args: [4]isize) Answer {
        var pkt = DosPacket.init(action, .{ .raw = args ++ [3]isize{ 0, 0, 0 } });
        return rig.fs.answer(&pkt);
    }

    pub fn sendArgs(rig: *Rig, action: dos.ActionCode, args: dos.PacketArgs) Answer {
        var pkt = DosPacket.init(action, args);
        return rig.fs.answer(&pkt);
    }

    fn lock(rig: *Rig, name: [*:0]const u8, access: i32) ?*FileLock {
        const got = rig.send(.locate_object, .{ 0, @bitCast(@intFromPtr(name)), access, 0 });
        return @ptrFromInt(@as(usize, @bitCast(got.res1)));
    }

    fn unlock(rig: *Rig, held: ?*FileLock) void {
        _ = rig.send(.free_lock, .{ lockValue(held), 0, 0, 0 });
    }

    pub fn mkdir(rig: *Rig, name: [*:0]const u8) !void {
        const made = rig.send(.create_dir, .{ 0, @bitCast(@intFromPtr(name)), dos.EXCLUSIVE_LOCK, 0 });
        try testing.expect(made.res1 != 0);
        _ = rig.send(.free_lock, .{ made.res1, 0, 0, 0 });
    }

    pub fn open(rig: *Rig, fh: *FileHandle, action: dos.ActionCode, name: [*:0]const u8) Answer {
        fh.* = .{};
        return rig.sendArgs(action, .{ .find = .{ .fh = fh, .lock = null, .name = name } });
    }

    fn write(rig: *Rig, fh: *FileHandle, bytes: []const u8) isize {
        return rig.sendArgs(.write, .{ .io = .{ .fh = fh, .buffer = @constCast(bytes.ptr), .length = @intCast(bytes.len) } }).res1;
    }

    pub fn read(rig: *Rig, fh: *FileHandle, into: []u8) isize {
        return rig.sendArgs(.read, .{ .io = .{ .fh = fh, .buffer = into.ptr, .length = @intCast(into.len) } }).res1;
    }

    /// SEEK or SET_FILE_SIZE through the packet's SeekArgs.
    fn sendSeek(rig: *Rig, action: dos.ActionCode, fh: *FileHandle, position: i64, mode: i32) Moved {
        var pkt = DosPacket.init(action, .{ .seek = .{ .fh = fh, .position = position, .mode = mode } });
        const reply = rig.fs.answer(&pkt);
        return .{ .reply = reply, .answer = pkt.args.seek.answer };
    }

    pub fn seek(rig: *Rig, fh: *FileHandle, position: i64, mode: i32) Moved {
        return rig.sendSeek(.seek, fh, position, mode);
    }

    pub fn setSize(rig: *Rig, fh: *FileHandle, size: i64) Moved {
        return rig.sendSeek(.set_file_size, fh, size, dos.OFFSET_BEGINNING);
    }

    pub fn close(rig: *Rig, fh: *FileHandle) !void {
        try testing.expectEqual(dos.DOSTRUE, rig.sendArgs(.end, .{ .file = .{ .fh = fh } }).res1);
    }

    pub fn writeFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
        var fh: FileHandle = undefined;
        try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, name).res1);
        try testing.expectEqual(@as(isize, @intCast(bytes.len)), rig.write(&fh, bytes));
        try rig.close(&fh);
    }

    fn readFile(rig: *Rig, name: [*:0]const u8, into: []u8) !usize {
        var fh: FileHandle = undefined;
        try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findinput, name).res1);
        const count = rig.read(&fh, into);
        try rig.close(&fh);
        if (count < 0) return error.ReadFailed;
        return @intCast(count);
    }

    /// The size `name`'s entry has on the medium itself, as another mount
    /// of it reads it: what a card pulled now would show.
    fn sizeOnMedium(rig: *Rig, name: [*:0]const u8) !u64 {
        var other = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
        defer other.deinit();
        try other.mount();
        var locate = DosPacket.init(.locate_object, .{ .raw = .{ 0, @bitCast(@intFromPtr(name)), dos.SHARED_LOCK, 0, 0, 0, 0 } });
        const held = other.answer(&locate).res1;
        try testing.expect(held != 0);
        defer {
            var free = DosPacket.init(.free_lock, .{ .raw = .{ held, 0, 0, 0, 0, 0, 0 } });
            _ = other.answer(&free);
        }
        var fib: FileInfoBlock = undefined;
        var asked = DosPacket.init(.examine_object, .{ .raw = .{ held, @bitCast(@intFromPtr(&fib)), 0, 0, 0, 0, 0 } });
        try testing.expectEqual(dos.DOSTRUE, other.answer(&asked).res1);
        return fib.size;
    }

    fn examine(rig: *Rig, held: ?*FileLock, fib: *FileInfoBlock) Answer {
        return rig.sendArgs(.examine_object, .{ .examine = .{ .lock = held, .fib = fib } });
    }

    fn examineNext(rig: *Rig, held: ?*FileLock, fib: *FileInfoBlock) Answer {
        return rig.sendArgs(.examine_next, .{ .examine = .{ .lock = held, .fib = fib } });
    }

    fn freeClusters(rig: *Rig) !u64 {
        var data: dos.InfoData = .{};
        try testing.expectEqual(dos.DOSTRUE, rig.send(.disk_info, .{ @bitCast(@intFromPtr(&data)), 0, 0, 0 }).res1);
        return data.num_blocks - data.num_blocks_used;
    }

    pub fn rename(rig: *Rig, from: [*:0]const u8, to: [*:0]const u8) Answer {
        return rig.sendArgs(.rename_object, .{ .rename = .{ .from_lock = null, .from_name = from, .to_lock = null, .to_name = to } });
    }

    pub fn delete(rig: *Rig, name: [*:0]const u8) Answer {
        return rig.send(.delete_object, .{ 0, @bitCast(@intFromPtr(name)), 0, 0 });
    }

    /// Every name in a directory, as dos is given them, in order.
    fn list(rig: *Rig, held: ?*FileLock, into: [][]const u8, store: []u8) !usize {
        var fib: FileInfoBlock = undefined;
        try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
        var count: usize = 0;
        var used: usize = 0;
        while (rig.examineNext(held, &fib).res1 == dos.DOSTRUE) {
            const name = fibName(&fib);
            @memcpy(store[used..][0..name.len], name);
            into[count] = store[used..][0..name.len];
            used += name.len;
            count += 1;
        }
        return count;
    }

    /// The boot sector's VolumeFlags as they are on the medium now.
    fn flagsOnMedium(rig: *Rig) !u16 {
        var boot: [512]u8 = undefined;
        try testing.expect(rig.media.read(rig.fs.geo.first, 1, &boot));
        return fat.u16At(&boot, fat.exfat_volume_flags);
    }

    // --- what the power-cut tests ask of it (`_cut.zig`) ---------------

    /// Three entries a file of a short name, and a cluster of one sector
    /// holds sixteen.
    pub const full_dir_files = 5;

    pub fn testMedia(rig: *Rig) *TestMedia {
        return rig.media;
    }

    /// Every free cluster's sectors filled with bytes that are not the
    /// pattern. The bitmap - one run - is read from the medium, so the
    /// cache holds what it held.
    pub fn fillFree(rig: *Rig) !void {
        const junk: [512]u8 = @splat('A');
        const geo = &rig.fs.geo;
        const bitmap_first = geo.clusterBlock(rig.fs.bitmap.chain.first);
        var bits: [512]u8 = undefined;
        var bits_block: ?u64 = null;
        var cluster: u32 = fat.exfat_first_cluster;
        while (cluster < fat.exfat_first_cluster + geo.cluster_count) : (cluster += 1) {
            const bit = cluster - fat.exfat_first_cluster;
            const block = bitmap_first + bit / (8 * 512);
            if (bits_block == null or bits_block.? != block) {
                try testing.expect(rig.media.read(block, 1, &bits));
                bits_block = block;
            }
            if (bits[bit / 8 % 512] & (@as(u8, 1) << @intCast(bit % 8)) != 0) continue;
            const sectors = @as(u32, 1) << geo.cluster_shift;
            for (0..sectors) |sector| try rig.media.place(geo.clusterBlock(cluster) + sector, &junk);
        }
    }

    /// The next cluster taken from the bitmap's second block, which
    /// nothing has needed yet.
    pub fn startAllocationFar(rig: *Rig) void {
        rig.fs.bitmap.next_free = 4100;
    }

    pub fn cleanOnMedium(rig: *Rig) !bool {
        return try rig.flagsOnMedium() & fat.exfat_volume_dirty == 0;
    }

    /// The card gone with whatever the file system still held, and the
    /// volume mounted again from what reached it.
    pub fn restartAfterCut(rig: *Rig) !void {
        rig.media.budget = 0;
        rig.fs.deinit();
        rig.media.budget = null;
        rig.fs = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
        try rig.fs.mount();
    }

    /// The whole tree, as a checker would judge it, short of clusters
    /// marked in use that nothing names: every entry's clusters are in
    /// use in the bitmap, each named by that entry alone, as many as its
    /// size needs. With `named_twice` a chain may be named by two
    /// entries, as a rename cut short leaves it.
    pub fn checkTree(rig: *Rig, named_twice: bool) !void {
        var taken = std.AutoHashMap(u32, void).init(testing.allocator);
        defer taken.deinit();
        const root = rig.fs.root_key.?.dir();
        try rig.checkChain(&taken, root.chain, root.length);
        try rig.checkDir(&taken, root, named_twice);
    }

    fn checkDir(rig: *Rig, taken: *std.AutoHashMap(u32, void), dir: exfat_dir.Dir, named_twice: bool) !void {
        var index: u32 = 0;
        var found: exfat_dir.Found = .{};
        while (try rig.fs.dirs.next(dir, &index, &found)) {
            const chain = found.chain();
            if (chain.first == 0) {
                try testing.expectEqual(@as(u64, 0), found.size);
                continue;
            }
            if (named_twice and taken.contains(chain.first)) continue;
            try rig.checkChain(taken, chain, found.size);
            if (found.isDir()) try rig.checkDir(taken, .{ .chain = chain, .length = found.size }, named_twice);
        }
    }

    fn checkChain(rig: *Rig, taken: *std.AutoHashMap(u32, void), chain: Chain, bytes: u64) !void {
        const count = rig.fs.geo.clustersFor(bytes);
        var cluster = chain.first;
        var ordinal: u64 = 0;
        while (ordinal < count) : (ordinal += 1) {
            if (ordinal > 0) {
                cluster = if (chain.contiguous) cluster + 1 else try rig.fs.table.next(cluster) orelse return error.TestUnexpectedResult;
            }
            try testing.expect(rig.fs.geo.usable(cluster));
            try testing.expect(try rig.fs.bitmap.used(cluster));
            try testing.expect(!(try taken.getOrPut(cluster)).found_existing);
        }
    }
};

fn fibName(fib: *const FileInfoBlock) []const u8 {
    var len: usize = 0;
    while (fib.file_name[len] != 0) len += 1;
    return fib.file_name[0..len];
}

/// Bytes that say where they are, so a piece read from the wrong place
/// shows.
fn pattern(into: []u8, seed: u8) void {
    for (into, 0..) |*byte, at| byte.* = @truncate(at * 7 + seed + at / 509);
}

// --- a fresh volume ----------------------------------------------------------

test "the volume is found behind its partition table and named" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try testing.expectEqual(@as(u64, 32768), rig.fs.geo.first);
    try testing.expectEqualStrings("1234-ABCD", rig.fs.volumeName());
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.examine(null, &fib).res1);
    try testing.expectEqual(dos.ST_ROOT, fib.dir_entry_type);
    try testing.expectEqual(dos.DOSFALSE, rig.examineNext(null, &fib).res1);
    try testing.expectEqual(dos.ERROR_NO_MORE_ENTRIES, rig.examineNext(null, &fib).res2);
    // The whole card less its three first clusters.
    try testing.expectEqual(@as(u64, 488_016 - 3), try rig.freeClusters());
}

test "a label names the volume" {
    var rig: Rig = undefined;
    try rig.init(.{ .label = "HOLIDAY" });
    defer rig.deinit();
    try testing.expectEqualStrings("HOLIDAY", rig.fs.volumeName());
}

test "a volume renamed: its label entry made, then written over, kept when mounted again" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try testing.expectEqual(dos.DOSTRUE, rig.send(.rename_disk, .{ @bitCast(@intFromPtr("Photos")), 0, 0, 0 }).res1);
    try testing.expectEqualStrings("Photos", rig.fs.volumeName());
    try rig.remount();
    try testing.expectEqualStrings("Photos", rig.fs.volumeName());
    try testing.expectEqual(dos.DOSTRUE, rig.send(.rename_disk, .{ @bitCast(@intFromPtr("Holiday")), 0, 0, 0 }).res1);
    try rig.remount();
    try testing.expectEqualStrings("Holiday", rig.fs.volumeName());
    try testing.expectEqual(dos.ERROR_INVALID_COMPONENT_NAME, rig.send(.rename_disk, .{ @bitCast(@intFromPtr("Twelve chars")), 0, 0, 0 }).res2);
}

test "files and directories come back after mounting again" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.mkdir("Pictures");
    try rig.writeFile("Pictures/A long file name, longer than fifteen.txt", "one two three");
    try rig.writeFile("readme.txt", "hello");
    try rig.remount();

    var into: [64]u8 = undefined;
    const got = try rig.readFile("pictures/A LONG FILE NAME, LONGER THAN FIFTEEN.TXT", &into);
    try testing.expectEqualStrings("one two three", into[0..got]);
    const got2 = try rig.readFile("README.TXT", &into);
    try testing.expectEqualStrings("hello", into[0..got2]);

    var listed: [8][]const u8 = undefined;
    var store: [256]u8 = undefined;
    try testing.expectEqual(@as(usize, 2), try rig.list(null, &listed, &store));
    try testing.expectEqualStrings("Pictures", listed[0]);
    try testing.expectEqualStrings("readme.txt", listed[1]);
}

test "a large file in odd pieces, across clusters, read back in others" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    const size = 3 * 131072 + 4321;
    const data = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(data);
    pattern(data, 11);
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "big.bin").res1);
    var at: usize = 0;
    var piece: usize = 1;
    while (at < size) : (piece = piece * 3 + 17) {
        const n = @min(piece % 70000 + 1, size - at);
        try testing.expectEqual(@as(isize, @intCast(n)), rig.write(&fh, data[at..][0..n]));
        at += n;
    }
    try rig.close(&fh);
    try rig.remount();

    const back = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(back);
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findinput, "big.bin").res1);
    at = 0;
    piece = 5;
    while (at < size) : (piece = piece * 5 + 3) {
        const n = @min(piece % 90000 + 1, size - at);
        try testing.expectEqual(@as(isize, @intCast(n)), rig.read(&fh, back[at..][0..n]));
        at += n;
    }
    try testing.expectEqual(@as(isize, 0), rig.read(&fh, back[0..10]));
    try rig.close(&fh);
    try testing.expectEqualSlices(u8, data, back);
}

test "writing over the middle of a file, and past its end" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("f.txt", "0123456789");
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "f.txt").res1);
    _ = rig.seek(&fh, 4, dos.OFFSET_BEGINNING);
    try testing.expectEqual(@as(isize, 3), rig.write(&fh, "abc"));
    _ = rig.seek(&fh, 0, dos.OFFSET_END);
    try testing.expectEqual(@as(isize, 2), rig.write(&fh, "XY"));
    try rig.close(&fh);
    var into: [32]u8 = undefined;
    const got = try rig.readFile("f.txt", &into);
    try testing.expectEqualStrings("0123abc789XY", into[0..got]);
}

test "a file cut short gives clusters back, and grown reads as zeroes" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    const free = try rig.freeClusters();
    var data: [300_000]u8 = undefined;
    pattern(&data, 3);
    try rig.writeFile("cut.bin", &data);
    try testing.expectEqual(free - 3, try rig.freeClusters());

    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "cut.bin").res1);
    try testing.expectEqual(answered(1000), rig.setSize(&fh, 1000));
    try testing.expectEqual(free - 1, try rig.freeClusters());
    // Grown: the size moves, the clusters are taken, and what was not
    // written reads as zeroes - also where the old bytes still lie.
    try testing.expectEqual(answered(200_000), rig.setSize(&fh, 200_000));
    try testing.expectEqual(free - 2, try rig.freeClusters());
    try rig.close(&fh);

    const back = try testing.allocator.alloc(u8, 200_000);
    defer testing.allocator.free(back);
    try testing.expectEqual(@as(usize, 200_000), try rig.readFile("cut.bin", back));
    try testing.expectEqualSlices(u8, data[0..1000], back[0..1000]);
    for (back[1000..]) |byte| try testing.expectEqual(@as(u8, 0), byte);

    // Writing past what was written fills the gap with zeroes first.
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "cut.bin").res1);
    _ = rig.seek(&fh, 150_000, dos.OFFSET_BEGINNING);
    try testing.expectEqual(@as(isize, 4), rig.write(&fh, "tail"));
    try rig.close(&fh);
    try rig.remount();
    try testing.expectEqual(@as(usize, 200_000), try rig.readFile("cut.bin", back));
    try testing.expectEqualStrings("tail", back[150_000..150_004]);
    for (back[1000..150_000]) |byte| try testing.expectEqual(@as(u8, 0), byte);
}

test "a file written whole goes to the medium in few commands, though its clusters are single sectors" {
    var rig: Rig = undefined;
    try rig.init(.{ .clusters = 4096, .cluster_shift = 0 });
    defer rig.deinit();
    const size = 64 * 1024; // 128 clusters
    const out = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(out);
    pattern(out, 5);

    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "runs").res1);
    const writes_before = rig.media.writes;
    const blocks_before = rig.media.blocks_written;
    try testing.expectEqual(@as(isize, size), rig.write(&fh, out));
    try testing.expect(rig.media.blocks_written - blocks_before >= size / 512);
    try testing.expect(rig.media.writes - writes_before <= 10);
    try rig.close(&fh);
    try rig.remount();

    const back = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(back);
    try testing.expectEqual(@as(usize, size), try rig.readFile("runs", back));
    try testing.expectEqualSlices(u8, out, back);
}

test "a file written in pieces around another's clusters reads back whole" {
    var rig: Rig = undefined;
    try rig.init(.{ .clusters = 4096, .cluster_shift = 0 });
    defer rig.deinit();
    const size = 20 * 1024;
    const one = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(one);
    const other = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(other);
    pattern(one, 6);
    pattern(other, 7);

    var a: FileHandle = undefined;
    var b: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&a, .findoutput, "one").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.open(&b, .findoutput, "other").res1);
    var done: usize = 0;
    var piece: usize = 700;
    while (done < size) : (piece = piece * 7 % 3001 + 512) {
        const count = @min(piece, size - done);
        try testing.expectEqual(@as(isize, @intCast(count)), rig.write(&a, one[done..][0..count]));
        try testing.expectEqual(@as(isize, @intCast(count)), rig.write(&b, other[done..][0..count]));
        done += count;
    }
    try rig.close(&a);
    try rig.close(&b);
    try rig.remount();

    const back = try testing.allocator.alloc(u8, size);
    defer testing.allocator.free(back);
    try testing.expectEqual(@as(usize, size), try rig.readFile("one", back));
    try testing.expectEqualSlices(u8, one, back);
    try testing.expectEqual(@as(usize, size), try rig.readFile("other", back));
    try testing.expectEqualSlices(u8, other, back);
}

test "a run becomes a chain when the cluster after it is taken" {
    var rig: Rig = undefined;
    try rig.init(.{ .clusters = 2048, .cluster_shift = 3 });
    defer rig.deinit();
    var one: [4096]u8 = undefined;
    pattern(&one, 1);
    try rig.writeFile("a.bin", &one);
    try rig.writeFile("b.bin", "spacer");
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "a.bin").res1);
    _ = rig.seek(&fh, 0, dos.OFFSET_END);
    var more: [9000]u8 = undefined;
    pattern(&more, 2);
    try testing.expectEqual(@as(isize, 9000), rig.write(&fh, &more));
    try rig.close(&fh);
    try rig.remount();

    var back: [13096]u8 = undefined;
    try testing.expectEqual(@as(usize, 13096), try rig.readFile("a.bin", &back));
    try testing.expectEqualSlices(u8, &one, back[0..4096]);
    try testing.expectEqualSlices(u8, &more, back[4096..]);
    var small: [16]u8 = undefined;
    try testing.expectEqualStrings("spacer", small[0..try rig.readFile("b.bin", &small)]);
}

test "a directory grows past its first cluster" {
    var rig: Rig = undefined;
    try rig.init(.{ .clusters = 2048, .cluster_shift = 3 });
    defer rig.deinit();
    try rig.mkdir("Many");
    var name_buf: [64]u8 = undefined;
    for (0..80) |at| {
        const name = try std.fmt.bufPrintZ(&name_buf, "Many/a file with a name of some length {d}.txt", .{at});
        try rig.writeFile(name, name);
    }
    // And the root, which is linked through the table.
    for (0..50) |at| {
        const name = try std.fmt.bufPrintZ(&name_buf, "root file number {d}", .{at});
        try rig.writeFile(name, "r");
    }
    try rig.remount();
    const many = rig.lock("Many", dos.SHARED_LOCK);
    defer rig.unlock(many);
    var listed: [100][]const u8 = undefined;
    var store: [8192]u8 = undefined;
    try testing.expectEqual(@as(usize, 80), try rig.list(many, &listed, &store));
    try testing.expectEqual(@as(usize, 51), try rig.list(null, &listed, &store));
    var into: [64]u8 = undefined;
    const got = try rig.readFile("Many/A FILE WITH A NAME OF SOME LENGTH 79.TXT", &into);
    try testing.expectEqualStrings("Many/a file with a name of some length 79.txt", into[0..got]);
}

test "deleting: a file, an empty directory, and what may not be deleted" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    const free = try rig.freeClusters();
    try rig.mkdir("Dir");
    try rig.writeFile("Dir/inside", "x");
    try rig.writeFile("file", "y" ** 200_000);
    try testing.expectEqual(dos.ERROR_DIRECTORY_NOT_EMPTY, rig.delete("Dir").res2);
    try testing.expectEqual(dos.DOSTRUE, rig.delete("Dir/inside").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.delete("Dir").res1);
    const held = rig.lock("file", dos.SHARED_LOCK);
    try testing.expectEqual(dos.ERROR_OBJECT_IN_USE, rig.delete("file").res2);
    rig.unlock(held);
    try testing.expectEqual(dos.DOSTRUE, rig.send(.set_protect, .{ 0, @bitCast(@intFromPtr("file")), dos.FIBF_DELETE, 0 }).res1);
    try testing.expectEqual(dos.ERROR_DELETE_PROTECTED, rig.delete("file").res2);
    try testing.expectEqual(dos.DOSTRUE, rig.send(.set_protect, .{ 0, @bitCast(@intFromPtr("file")), 0, 0 }).res1);
    try testing.expectEqual(dos.DOSTRUE, rig.delete("file").res1);
    try testing.expectEqual(free, try rig.freeClusters());
    try testing.expectEqual(dos.ERROR_OBJECT_NOT_FOUND, rig.delete("file").res2);
}

test "a file locked in a directory is in use, from wherever it is named" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.mkdir("Dir");
    try rig.mkdir("Dir/Sub");
    try rig.writeFile("Dir/Sub/inside", "x");
    const held = rig.lock("Dir/Sub/inside", dos.SHARED_LOCK);
    try testing.expectEqual(dos.ERROR_OBJECT_IN_USE, rig.delete("Dir/Sub/inside").res2);
    rig.unlock(held);
    try testing.expectEqual(dos.DOSTRUE, rig.delete("Dir/Sub/inside").res1);
}

test "renaming in place, to a long name, and into another directory" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.mkdir("From");
    try rig.mkdir("To");
    try rig.writeFile("From/note", "moved");
    const held = rig.lock("From/note", dos.SHARED_LOCK);
    try testing.expectEqual(dos.DOSTRUE, rig.rename("From/note", "From/NOTE").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.rename("From/NOTE", "From/A much longer name than the one before.txt").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.rename("From/A much longer name than the one before.txt", "To/Here now").res1);
    // The lock followed the file.
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
    try testing.expectEqualStrings("Here now", fibName(&fib));
    const up = rig.send(.parent, .{ lockValue(held), 0, 0, 0 });
    try testing.expect(up.res1 != 0);
    const up_lock: ?*FileLock = @ptrFromInt(@as(usize, @bitCast(up.res1)));
    try testing.expectEqual(dos.DOSTRUE, rig.examine(up_lock, &fib).res1);
    try testing.expectEqualStrings("To", fibName(&fib));
    rig.unlock(up_lock);
    rig.unlock(held);

    var into: [16]u8 = undefined;
    try testing.expectEqualStrings("moved", into[0..try rig.readFile("To/here NOW", &into)]);
    try testing.expectEqual(@as(?*FileLock, null), rig.lock("From/note", dos.SHARED_LOCK));
    // A directory is not moved into itself.
    try rig.mkdir("From/Inner");
    try testing.expectEqual(dos.ERROR_OBJECT_IN_USE, rig.rename("From", "From/Inner/From").res2);
    try testing.expectEqual(dos.ERROR_OBJECT_EXISTS, rig.rename("From", "To").res2);
    try rig.remount();
    try testing.expectEqualStrings("moved", into[0..try rig.readFile("To/Here now", &into)]);
}

test "paths go up with a leading slash, and PARENT climbs keys" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.mkdir("A");
    try rig.mkdir("A/B");
    try rig.writeFile("A/top.txt", "top");
    const b = rig.lock("A/B", dos.SHARED_LOCK);
    defer rig.unlock(b);
    var fh: FileHandle = .{};
    try testing.expectEqual(dos.DOSTRUE, rig.sendArgs(.findinput, .{ .find = .{ .fh = &fh, .lock = b, .name = "/top.txt" } }).res1);
    var into: [8]u8 = undefined;
    try testing.expectEqual(@as(isize, 3), rig.read(&fh, &into));
    try rig.close(&fh);
    // Up past the root is nowhere.
    try testing.expectEqual(dos.DOSFALSE, rig.sendArgs(.findinput, .{ .find = .{ .fh = &fh, .lock = b, .name = "///x" } }).res1);
    const root_parent = rig.send(.parent, .{ 0, 0, 0, 0 });
    try testing.expectEqual(@as(isize, 0), root_parent.res1);
}

test "locks: shared ones go together, an exclusive one wants it alone" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("f", "x");
    const one = rig.lock("f", dos.SHARED_LOCK);
    const two = rig.lock("f", dos.SHARED_LOCK);
    try testing.expect(one != null and two != null);
    try testing.expectEqual(@as(?*FileLock, null), rig.lock("f", dos.EXCLUSIVE_LOCK));
    rig.unlock(one);
    rig.unlock(two);
    const alone = rig.lock("f", dos.EXCLUSIVE_LOCK);
    try testing.expect(alone != null);
    try testing.expectEqual(@as(?*FileLock, null), rig.lock("f", dos.SHARED_LOCK));
    rig.unlock(alone);
    // Nothing is left over once every lock is gone.
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.keys)));
}

test "a listing goes on correctly across a delete" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    for ([_][*:0]const u8{ "a", "b", "c", "d" }) |name| try rig.writeFile(name, "1");
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.examine(null, &fib).res1);
    try testing.expectEqual(dos.DOSTRUE, rig.examineNext(null, &fib).res1);
    try testing.expectEqualStrings("a", fibName(&fib));
    try testing.expectEqual(dos.DOSTRUE, rig.delete("b").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.examineNext(null, &fib).res1);
    try testing.expectEqualStrings("c", fibName(&fib));
    try testing.expectEqual(dos.DOSTRUE, rig.examineNext(null, &fib).res1);
    try testing.expectEqualStrings("d", fibName(&fib));
    try testing.expectEqual(dos.DOSFALSE, rig.examineNext(null, &fib).res1);
}

test "a card that will not be written is read and not written" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("kept", "still here");
    rig.media.read_only = true;
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.ERROR_DISK_WRITE_PROTECTED, rig.open(&fh, .findoutput, "new").res2);
    try testing.expectEqual(dos.ERROR_DISK_WRITE_PROTECTED, rig.delete("kept").res2);
    var into: [16]u8 = undefined;
    try testing.expectEqualStrings("still here", into[0..try rig.readFile("kept", &into)]);
}

test "another card under a lock leaves the lock no good, and mounts the new one" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("old", "1");
    const held = rig.lock("old", dos.SHARED_LOCK);
    // A card laid out as the first, with a serial number of its own.
    try rig.volume.?.relay(.{ .serial = 0x5678_0001 });
    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expect(rig.fs.mounted);
    try testing.expect(!rig.fs.back);
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.ERROR_INVALID_LOCK, rig.examine(held, &fib).res2);
    rig.unlock(held);
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.keys)));
    try testing.expectEqual(@as(?*FileLock, null), rig.lock("old", dos.SHARED_LOCK));
}

test "the same card taken out and put back: its locks and open files go on where they were" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.mkdir("d");
    try rig.writeFile("d/f", "hello, world");
    const dir = rig.lock("d", dos.SHARED_LOCK);
    const root = rig.lock("", dos.SHARED_LOCK);
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findinput, "d/f").res1);
    var part: [5]u8 = undefined;
    try testing.expectEqual(@as(isize, 5), rig.read(&fh, &part));

    rig.media.in = false;
    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expect(!rig.fs.mounted);
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.ERROR_INVALID_LOCK, rig.examine(dir, &fib).res2);

    rig.media.in = true;
    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expect(rig.fs.back);
    try testing.expectEqual(dos.DOSTRUE, rig.examine(dir, &fib).res1);
    try testing.expectEqualStrings("d", fibName(&fib));
    try testing.expectEqual(dos.DOSTRUE, rig.examine(root, &fib).res1);
    try testing.expectEqual(dos.ST_ROOT, fib.dir_entry_type);
    var rest: [16]u8 = undefined;
    try testing.expectEqualStrings(", world", rest[0..@intCast(rig.read(&fh, &rest))]);
    try rig.close(&fh);
    rig.unlock(dir);
    rig.unlock(root);
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.locks)));
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.keys)));
}

test "the same card back while a file was being written: it is written on, its size comes out right, the volume clean after" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "w").res1);
    // The first write takes a cluster, and the entry set follows it; the
    // second only moves the lengths, which wait in the key.
    try testing.expectEqual(@as(isize, 3), rig.write(&fh, "abc"));
    try testing.expectEqual(@as(isize, 3), rig.write(&fh, "def"));
    try testing.expectEqual(@as(u64, 3), try rig.sizeOnMedium("w"));
    try testing.expect(!try rig.cleanOnMedium());

    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expect(rig.fs.back);
    try testing.expectEqual(@as(isize, 3), rig.write(&fh, "ghi"));
    try rig.close(&fh);
    try testing.expectEqual(@as(u64, 9), try rig.sizeOnMedium("w"));
    try testing.expect(try rig.cleanOnMedium());
    var buffer: [16]u8 = undefined;
    try testing.expectEqualStrings("abcdefghi", buffer[0..try rig.readFile("w", &buffer)]);
}

test "the same card back, changed elsewhere: a lock on what is gone stays no good, one on what is still there works" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("kept", "1");
    try rig.writeFile("gone", "2");
    const kept = rig.lock("kept", dos.SHARED_LOCK);
    const gone = rig.lock("gone", dos.SHARED_LOCK);

    rig.media.in = false;
    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    // Another machine has the card meanwhile, and deletes one of them.
    rig.media.in = true;
    var other = TestFs.init(rig.media, rig.ub, rig.unicode_base, null);
    try other.mount();
    var pkt = DosPacket.init(.delete_object, .{ .raw = .{ 0, @bitCast(@intFromPtr("gone")), 0, 0, 0, 0, 0 } });
    try testing.expectEqual(dos.DOSTRUE, other.answer(&pkt).res1);
    other.deinit();

    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expect(rig.fs.back);
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.examine(kept, &fib).res1);
    try testing.expectEqualStrings("kept", fibName(&fib));
    try testing.expectEqual(dos.ERROR_INVALID_LOCK, rig.examine(gone, &fib).res2);
    rig.unlock(kept);
    rig.unlock(gone);
}

test "a volume put away gives its locks up for good, though the same card is mounted again" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("f", "x");
    const held = rig.lock("f", dos.SHARED_LOCK);
    rig.fs.unmount();
    try rig.fs.mount();
    try testing.expect(!rig.fs.back);
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.ERROR_INVALID_LOCK, rig.examine(held, &fib).res2);
    rig.unlock(held);
}

test "a file open when another card goes in is still closed, and nothing is left behind" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "open.txt").res1);
    _ = rig.write(&fh, "some");
    try rig.volume.?.relay(.{ .serial = 0x5678_0001 });
    rig.media.changes += 1;
    try testing.expect(rig.fs.checkMedium());
    try testing.expectEqual(dos.DOSTRUE, rig.sendArgs(.end, .{ .file = .{ .fh = &fh } }).res1);
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.locks)));
    try testing.expectEqual(@as(?*anyopaque, null), @as(?*anyopaque, @ptrCast(rig.fs.keys)));
}

test "the volume is marked dirty while a file is being written, clean after" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try testing.expectEqual(@as(u16, 0), try rig.flagsOnMedium() & fat.exfat_volume_dirty);
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "open.txt").res1);
    _ = rig.write(&fh, "some");
    try testing.expect(try rig.flagsOnMedium() & fat.exfat_volume_dirty != 0);
    try rig.close(&fh);
    try testing.expectEqual(@as(u16, 0), try rig.flagsOnMedium() & fat.exfat_volume_dirty);
    // A change that is whole in one packet leaves it clean at once.
    try rig.mkdir("D");
    try testing.expectEqual(@as(u16, 0), try rig.flagsOnMedium() & fat.exfat_volume_dirty);
}

/// A small volume of one-sector clusters, so every block of a step is a
/// place a cut can fall, with more clusters than one block of the bitmap
/// holds, so the second block is one the cache has not read.
const cut_volume: testvolume.Options = .{ .clusters = 4200, .cluster_shift = 0 };

test "a power cut at any block of a file written leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .write);
}

test "a power cut at any block of a delete leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .delete);
}

test "a power cut at any block of a file opened over and rewritten leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .empty);
}

test "a power cut at any block of a file cut short leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .shorten);
}

test "a power cut at any block of a file made longer leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .extend);
}

test "a power cut at any block of a rename leaves the file under one name or both" {
    try cut_course.everywhere(Rig, cut_volume, .rename);
}

test "a power cut at any block of a directory growing leaves the directory whole" {
    try cut_course.everywhere(Rig, cut_volume, .grow);
}

test "a power cut at any block of a directory made leaves the volume whole" {
    try cut_course.everywhere(Rig, cut_volume, .mkdir);
}

test "a file past 4 GiB: its true size, and read at the far end" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try rig.writeFile("film.mp4", "start");
    // Grown to 5 GiB through its entry, with the last bytes on the medium,
    // as a camera would have written it - writing 5 GiB through the test
    // medium would hold all of it in memory.
    const five: u64 = 5 << 30;
    var object_fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&object_fh, .findupdate, "film.mp4").res1);
    try rig.close(&object_fh);
    {
        var set: @import("../exfat/dir.zig").Set = .{};
        const root = rig.fs.root_key.?.dir();
        var found: @import("../exfat/dir.zig").Found = .{};
        var wanted: names.Wanted = undefined;
        wanted.init("film.mp4", &rig.fs.upcase);
        try testing.expect(try rig.fs.dirs.find(root, &wanted, &found));
        try testing.expect(try rig.fs.dirs.readSet(root, found.index, &set));
        // One run from where the file starts, long enough for 5 GiB.
        const clusters = rig.fs.geo.clustersFor(five);
        var at: u64 = 1;
        while (at < clusters) : (at += 1) try rig.fs.bitmap.mark(@intCast(found.first + at), true);
        set.setStream(.{ .first = found.first, .contiguous = true }, five, five);
        try rig.fs.dirs.writeSet(root, found.index, &set);
        _ = try rig.fs.cache.flush();
        const last_block = rig.fs.geo.clusterBlock(found.first) + (five / 512) - 1;
        var block: [512]u8 = @splat(0);
        @memcpy(block[512 - 4 ..], "END!");
        try testing.expect(rig.media.write(last_block, 1, &block));
    }
    try rig.remount();
    var fib: FileInfoBlock = undefined;
    const held = rig.lock("film.mp4", dos.SHARED_LOCK);
    try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
    try testing.expectEqual(five, fib.size);
    rig.unlock(held);
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findinput, "film.mp4").res1);
    // To 100 bytes before the end, from the start.
    try testing.expectEqual(answered(0), rig.seek(&fh, -100, dos.OFFSET_END));
    var tail: [100]u8 = undefined;
    try testing.expectEqual(@as(isize, 100), rig.read(&fh, &tail));
    try testing.expectEqualStrings("END!", tail[96..]);
    // From there, the old position is five GiB, which the packet's 64-bit
    // answer holds on every machine; and five GiB less four bytes goes in
    // as a position.
    try testing.expectEqual(answered(@intCast(five)), rig.seek(&fh, 0, dos.OFFSET_BEGINNING));
    try testing.expectEqual(answered(0), rig.seek(&fh, @intCast(five - 4), dos.OFFSET_BEGINNING));
    try testing.expectEqual(@as(isize, 4), rig.read(&fh, tail[0..4]));
    try testing.expectEqualStrings("END!", tail[0..4]);
    try rig.close(&fh);
}

// --- the kernel's volume -------------------------------------------------------

test "the kernel's volume: its files listed and read" {
    var rig: Rig = undefined;
    try rig.initKernel();
    defer rig.deinit();
    try testing.expectEqualStrings("POWEROS", rig.fs.volumeName());

    var into: [32]u8 = undefined;
    try testing.expectEqualStrings("Hello, PowerOS!\n", into[0..try rig.readFile("hello.txt", &into)]);
    try testing.expectEqualStrings("deep note\n", into[0..try rig.readFile("Sub Dir/Deeper/Note.txt", &into)]);

    const big = try testing.allocator.alloc(u8, 20000);
    defer testing.allocator.free(big);
    try testing.expectEqual(@as(usize, 20000), try rig.readFile("big.bin", big));
    for (big, 0..) |byte, at| try testing.expectEqual(@as(u8, @truncate(at * 7 + 3)), byte);

    // Broken up: its chain is in the table.
    var frag: [8292]u8 = undefined;
    try testing.expectEqual(@as(usize, 8292), try rig.readFile("frag.bin", &frag));
    for (frag[0..4096]) |byte| try testing.expectEqual(@as(u8, 0xA1), byte);
    for (frag[4096..8192]) |byte| try testing.expectEqual(@as(u8, 0xA2), byte);
    for (frag[8192..]) |byte| try testing.expectEqual(@as(u8, 0xA3), byte);

    const many = rig.lock("Many", dos.SHARED_LOCK);
    defer rig.unlock(many);
    var listed: [100][]const u8 = undefined;
    var store: [4096]u8 = undefined;
    try testing.expectEqual(@as(usize, 60), try rig.list(many, &listed, &store));
}

test "the kernel's names are listed in UTF-8 and open what they name" {
    var rig: Rig = undefined;
    try rig.initKernel();
    defer rig.deinit();
    var listed: [20][]const u8 = undefined;
    var store: [2048]u8 = undefined;
    const count = try rig.list(null, &listed, &store);
    try testing.expectEqual(@as(usize, 12), count);
    var stand_ins: u32 = 0;
    var past_latin1: u32 = 0;
    for (listed[0..count]) |name| {
        // Every name listed opens the file it came from.
        var z: [_fat.fib_name_max + 1]u8 = undefined;
        @memcpy(z[0..name.len], name);
        z[name.len] = 0;
        const held = rig.lock(@ptrCast(&z), dos.SHARED_LOCK);
        try testing.expect(held != null);
        rig.unlock(held);
        if (names.tagOf(name) != null) stand_ins += 1;
        if (std.mem.eql(u8, name, "日本.txt") or std.mem.eql(u8, name, "€ Rechnung.pdf")) past_latin1 += 1;
    }
    // Every one is given whole, the 158-character name too.
    try testing.expectEqual(@as(u32, 0), stand_ins);
    try testing.expectEqual(@as(u32, 2), past_latin1);
}

test "the kernel's volume takes a new file, and its old ones are untouched" {
    var rig: Rig = undefined;
    try rig.initKernel();
    defer rig.deinit();
    try rig.writeFile("Sub Dir/from PowerOS.txt", "written here");
    try rig.remount();
    var into: [32]u8 = undefined;
    try testing.expectEqualStrings("written here", into[0..try rig.readFile("sub dir/FROM POWEROS.TXT", &into)]);
    try testing.expectEqualStrings("inner\n", into[0..try rig.readFile("Sub Dir/inner.txt", &into)]);
}

// --- time zones ---------------------------------------------------------------

/// The DateStamp of a calendar moment.
fn dateOfClock(ub: *UtilityBase, year: u16, month: u8, day: u8, hour: u8, minute: u8, second: u8) dos.DateStamp {
    const clock: sdk.utility.ClockData = .{ .sec = second, .min = minute, .hour = hour, .mday = day, .month = month, .year = year };
    const seconds = ub.Date2Amiga(&clock);
    return .{ .days = @intCast(seconds / 86400), .minute = @intCast(seconds % 86400 / 60), .tick = @intCast(seconds % 60 * 50) };
}

test "a moment the kernel stored in UTC is shown in the system's zone" {
    var rig: Rig = undefined;
    try rig.initKernel();
    defer rig.deinit();
    var fib: FileInfoBlock = undefined;

    // No rule: the system keeps UTC, and so the stored 05:08:10 is it.
    var held = rig.lock("hello.txt", dos.SHARED_LOCK);
    try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
    try testing.expectEqual(dateOfClock(rig.ub, 2020, 5, 6, 5, 8, 10), fib.date);
    rig.unlock(held);

    // Central Europe, in May: summer time, two hours east. The zone is
    // asked each time, so it counts without the volume read again.
    rig.own_media.time_zone = dos.timezone.parse("CET-1CEST,M3.5.0,M10.5.0/3").?;
    held = rig.lock("hello.txt", dos.SHARED_LOCK);
    try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
    try testing.expectEqual(dateOfClock(rig.ub, 2020, 5, 6, 7, 8, 10), fib.date);
    rig.unlock(held);
}

test "a moment written carries the system's offset, and reads back as written" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    rig.media.time_zone = dos.timezone.parse("CET-1CEST,M3.5.0,M10.5.0/3").?;
    try rig.remount();
    try rig.writeFile("stamped", "x");
    // The test medium's clock is in January: standard time, an hour east,
    // four quarter hours.
    var found: @import("../exfat/dir.zig").Found = .{};
    var wanted: names.Wanted = undefined;
    wanted.init("stamped", &rig.fs.upcase);
    try testing.expect(try rig.fs.dirs.find(rig.fs.root_key.?.dir(), &wanted, &found));
    try testing.expectEqual(@as(u8, fat.exfat_utc_valid | 4), found.modified_zone);
    // And what was written is what is listed. The test medium's clock
    // stands in 1978, before any date the medium holds, so what is written
    // is its first moment, 1 January 1980 - and that comes back, the zone
    // taken off and put on again.
    const held = rig.lock("stamped", dos.SHARED_LOCK);
    defer rig.unlock(held);
    var fib: FileInfoBlock = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.examine(held, &fib).res1);
    try testing.expectEqual(dateOfClock(rig.ub, 1980, 1, 1, 0, 0, 0), fib.date);
}

// --- for fsck.exfat -------------------------------------------------------------

test "a volume this made, written out for fsck.exfat if asked" {
    const path = std.testing.environ.getPosix("EXFAT_IMAGE") orelse return;
    var rig: Rig = undefined;
    try rig.init(.{ .clusters = 2048, .cluster_shift = 3, .first = 64, .label = "FSCK" });
    defer rig.deinit();
    // A bit of everything: directories, a long name, a grown directory, a
    // run turned chain, a file cut, a file deleted, a rename across.
    try rig.mkdir("Dir");
    try rig.mkdir("Dir/Inner");
    var name_buf: [64]u8 = undefined;
    for (0..40) |at| {
        const name = try std.fmt.bufPrintZ(&name_buf, "Dir/a file with a name of some length {d}.txt", .{at});
        try rig.writeFile(name, name);
    }
    var one: [4096]u8 = undefined;
    pattern(&one, 9);
    try rig.writeFile("run.bin", &one);
    try rig.writeFile("spacer", "s");
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "run.bin").res1);
    _ = rig.seek(&fh, 0, dos.OFFSET_END);
    try testing.expectEqual(@as(isize, 4096), rig.write(&fh, &one));
    try rig.close(&fh);
    var big: [50_000]u8 = undefined;
    pattern(&big, 4);
    try rig.writeFile("cut.bin", &big);
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findupdate, "cut.bin").res1);
    try testing.expectEqual(answered(9000), rig.setSize(&fh, 9000));
    try rig.close(&fh);
    try rig.writeFile("gone", "x");
    try testing.expectEqual(dos.DOSTRUE, rig.delete("gone").res1);
    try testing.expectEqual(dos.DOSTRUE, rig.rename("spacer", "Dir/Inner/A spacer, moved and renamed").res1);
    rig.fs.unmount();

    // The volume's blocks, from its first on.
    const volume = rig.volume.?;
    const blocks: usize = @intCast(volume.media.blocks() - volume.first);
    const image = try testing.allocator.alloc(u8, blocks * 512);
    defer testing.allocator.free(image);
    for (0..blocks) |at| {
        try testing.expect(volume.media.read(volume.first + at, 1, image[at * 512 ..][0..512]));
    }
    try std.Io.Dir.cwd().writeFile(std.testing.io, .{ .sub_path = path, .data = image });
}

test "notification: names watched before they are there, told of each change, through a card taken out and back" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try notify_course.course(&rig, &rig.media.changes);
}

test "record locks: kept apart, shared, given back exactly and at the close" {
    var rig: Rig = undefined;
    try rig.init(.{});
    defer rig.deinit();
    try records_course.course(&rig);
}

test "a write that only moves the size writes its sector alone, read no more; the entry follows at a new cluster, a FLUSH or the close" {
    var rig: Rig = undefined;
    // Clusters of 32 KiB, so the large write below takes one.
    try rig.init(.{ .cluster_shift = 6 });
    defer rig.deinit();
    const media = rig.media;
    var piece: [100]u8 = undefined;
    pattern(&piece, 7);
    var fh: FileHandle = undefined;
    try testing.expectEqual(dos.DOSTRUE, rig.open(&fh, .findoutput, "f").res1);
    // The first write takes the file's first cluster: the entry goes down
    // with it.
    try testing.expectEqual(@as(isize, 100), rig.write(&fh, &piece));
    try testing.expectEqual(@as(u64, 100), try rig.sizeOnMedium("f"));

    // The next moves the size only: its sector, held from the first, is
    // written and not read again, and the entry waits.
    const written = media.blocks_written;
    const read = media.blocks_read;
    try testing.expectEqual(@as(isize, 100), rig.write(&fh, &piece));
    try testing.expectEqual(written + 1, media.blocks_written);
    try testing.expectEqual(read, media.blocks_read);
    try testing.expectEqual(@as(u64, 100), try rig.sizeOnMedium("f"));
    // Examined, it has its size all the same.
    var fib: FileInfoBlock = undefined;
    var asked = DosPacket.init(.examine_fh, .{ .raw = .{ @bitCast(@intFromPtr(&fh)), @bitCast(@intFromPtr(&fib)), 0, 0, 0, 0, 0 } });
    try testing.expectEqual(dos.DOSTRUE, rig.fs.answer(&asked).res1);
    try testing.expectEqual(@as(u64, 200), fib.size);

    // A FLUSH catches the entry up.
    try testing.expectEqual(dos.DOSTRUE, rig.send(.flush, .{ 0, 0, 0, 0 }).res1);
    try testing.expectEqual(@as(u64, 200), try rig.sizeOnMedium("f"));
    // So does a write that takes a cluster.
    var cluster: [64 * 512]u8 = undefined;
    pattern(&cluster, 3);
    try testing.expectEqual(@as(isize, cluster.len), rig.write(&fh, &cluster));
    try testing.expectEqual(@as(u64, 200 + cluster.len), try rig.sizeOnMedium("f"));
    // And the close.
    try testing.expectEqual(@as(isize, 100), rig.write(&fh, &piece));
    try rig.close(&fh);
    try testing.expectEqual(@as(u64, 300 + cluster.len), try rig.sizeOnMedium("f"));
    var back: [300 + 64 * 512]u8 = undefined;
    try testing.expectEqual(back.len, try rig.readFile("f", &back));
    try testing.expectEqualSlices(u8, &piece, back[0..100]);
    try testing.expectEqualSlices(u8, &piece, back[100..200]);
    try testing.expectEqualSlices(u8, &cluster, back[200..][0..cluster.len]);
    try testing.expectEqualSlices(u8, &piece, back[200 + cluster.len ..]);
}
