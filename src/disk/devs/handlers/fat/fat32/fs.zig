// SPDX-License-Identifier: MIT
//! The FAT32 file system: the packets, the locks and the files, over the
//! table (`table.zig`) and the directories (`dir.zig`). `FileSystem(Media)`
//! is generic over the medium, so all of it is tested on the host.
//!
//! The packets, their arguments and their answers are RAM:'s and the
//! flash disk's - a program cannot tell the three apart - and so are the
//! lock rules and the error codes. What is particular to this format:
//!
//! - **A key per object.** Every lock and every open file on the same
//!   object shares one key: where its entry is on the medium, its first
//!   cluster, its size and its attributes. So a file written through one
//!   handle has its new size seen through every other, and whether an
//!   object is locked at all is whether it has a key. The root directory
//!   has no entry; its key is made at mount and kept.
//! - **A lock keeps its place in the chain.** Besides its position a lock
//!   remembers which cluster that position is in, so reading on from where
//!   it stopped does not walk the chain again from the start.
//! - **A file's bytes go around the block cache**, straight between the
//!   caller's buffer and the medium, and whole sectors in a row that lie
//!   in clusters next to each other go as one command. Only a sector that
//!   is partly written goes through the cache - read first if it holds
//!   any of the file, and back on the medium at once - so that the next
//!   small write to it finds it there instead of reading it again.
//! - **What a packet changed is on the medium before it is answered**: the
//!   file's bytes, the table, the free count and the directory entries -
//!   but for a file's size while it is written. A write that only moves
//!   the size leaves it in the key, so that small writes cost the card
//!   their own sectors and nothing more; the entry gets it when the chain
//!   takes a cluster, at a FLUSH, and with its date and archive bit when
//!   the file is closed. A card pulled in between has the file shorter by
//!   at most the clusters' worth, and the volume marked dirty. What a
//!   change takes goes down before what names it - the file's bytes, the
//!   table, then the entry - and what it gives back the other way round
//!   (`fat.zig` says why). Clusters a write puts on the end of a file are
//!   linked on last, after their own entries.
//! - **The volume is marked dirty on the medium** before the first change:
//!   entry 1 of the table has its clean flag cleared in every copy. It is
//!   marked clean again once a packet leaves nothing half done: no file
//!   open that has been written to. A volume that was dirty when it was
//!   mounted is left dirty: it was not this handler that left it so.
//! - **Names** are `names.zig`'s: a long name dos can hold, otherwise the
//!   short one; a lookup matches either.
//! - **No comments, no owner.** The format has nowhere to put either, so
//!   SET_COMMENT and SET_OWNER answer ERROR_ACTION_NOT_KNOWN.
//! - **A watch holds its object's key** (notification): the key a lock
//!   would have, kept while it is watched without making the object in
//!   use. With nothing in memory for an object nobody holds, a watch
//!   waiting for its name looks for it again by its path when an entry
//!   is made or renamed under that name, and when a volume is mounted.
//! - **A card that comes back** takes its keys up again. A key stale
//!   because its card went remembers the volume's serial number; when a
//!   volume with that serial is mounted, every such key whose entry is
//!   still where it was and still its object is good again, with its
//!   locks and open files where they were (`revive`). A volume put away
//!   (unmounted, inhibited) gives its keys up for good.
//! - **A file is at most 4 GiB less a byte**, the size field's width.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const fat = dos.fat;
const notify = dos.notify;
const _fat = @import("../_fat.zig");
const cache_area = @import("../cache.zig");
const layout = @import("layout.zig");
const table_area = @import("table.zig");
const dir_area = @import("dir.zig");
const names = @import("names.zig");
const Error = _fat.Error;
const Answer = _fat.Answer;
const Geometry = layout.Geometry;
const Found = dir_area.Found;
const Cursor = dir_area.Cursor;
const Spot = dir_area.Spot;
const FileLock = dos.FileLock;
const FileHandle = dos.FileHandle;
const FileInfoBlock = dos.FileInfoBlock;
const DosPacket = dos.DosPacket;
const MsgPort = exec.MsgPort;
const UtilityBase = sdk.interface.utility.UtilityBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

/// The largest a file can be.
const max_size: u64 = 0xFFFF_FFFF;

/// One object on the volume, however many locks are on it.
const Key = struct {
    next: ?*Key = null,
    /// Locks and open files using it, and watches on it. A watch keeps
    /// the key but does not make the object in use.
    locks: u32 = 0,
    watched: u32 = 0,
    is_root: bool = false,
    /// Its directory's first cluster and its number there, and where its
    /// entry lies - meaningless for the root.
    dir: u32 = 0,
    index: u32 = 0,
    spot: Spot = .{ .block = 0, .at = 0 },
    /// Its first cluster (0: a file with nothing in it) and its size.
    first: u32 = 0,
    size: u32 = 0,
    attr: u8 = 0,
    /// The first cluster or the size is not yet in the entry.
    changed: bool = false,
    /// The medium changed under it: nothing it says is true any more.
    stale: bool = false,
    /// It went stale because its card went, not because its volume was
    /// put away: the card coming back may take it up again.
    may_return: bool = false,
    /// The serial number of the volume it is on.
    serial: u32 = 0,

    fn isDir(key: *const Key) bool {
        return key.is_root or key.attr & _fat.ATTR_DIRECTORY != 0;
    }
};

/// Where a lock is in its file's chain: the cluster `ordinal` steps from
/// the start. A cluster of 0 is nowhere yet.
const Place = struct { ordinal: u32 = 0, cluster: u32 = 0 };

/// A lock: the FileLock first, then what an open file needs.
const FatLock = extern struct {
    lock: FileLock,
    pos: u32 = 0,
    ordinal: u32 = 0,
    cluster: u32 = 0,
    modified: bool = false,

    fn key(lock: *const FatLock) *Key {
        return @ptrFromInt(lock.lock.key);
    }

    fn nextLock(lock: *const FatLock) ?*FatLock {
        const n = lock.lock.link orelse return null;
        return @alignCast(@fieldParentPtr("lock", n));
    }

    fn place(lock: *FatLock) Place {
        return .{ .ordinal = lock.ordinal, .cluster = lock.cluster };
    }

    fn setPlace(lock: *FatLock, where: Place) void {
        lock.ordinal = where.ordinal;
        lock.cluster = where.cluster;
    }
};

/// Something a path names: the root, or an entry and the directory it
/// is in.
const Object = struct {
    is_root: bool = false,
    dir: u32 = 0,
    found: Found = .{},
};

/// Where a path ends: the directory, and its last part (empty: the
/// directory itself).
const PathEnd = struct { dir: u32, name: []const u8 };

fn yes() Answer {
    return _fat.yes();
}

fn no(err: Error) Answer {
    return _fat.no(_fat.codeOf(err));
}

/// For READ and WRITE, which answer -1 on failure.
fn minusOne(err: Error) Answer {
    return .{ .res1 = -1, .res2 = _fat.codeOf(err) };
}

fn ptrArg(value: isize) usize {
    return @bitCast(value);
}

fn lockValue(lock: ?*FileLock) isize {
    return @bitCast(@intFromPtr(lock));
}

pub fn FileSystem(comptime Media: type) type {
    return struct {
        const Fs = @This();
        const Cache = cache_area.BlockCache(Media);
        const Table = table_area.Table(Media);
        const Dir = dir_area.Directory(Media);

        media: *Media,
        ub: *UtilityBase,
        /// unicode.library, by whose folding names are compared.
        unicode_base: *UnicodeBase,
        /// The handler's port (fl_Task of its locks).
        port: ?*MsgPort = null,
        /// The volume's DosList node (fl_Volume of its locks).
        volume_node: ?*dos.DosList = null,
        /// Who watches what (notification), when the handler has given
        /// it watchers, and the device's name, which a watch may be
        /// named on as well as the volume's.
        watchers: ?*notify.Watchers = null,
        device_name: []const u8 = "",
        /// The record locks, when the handler has given it a table: one
        /// for both bodies, kept with the handler.
        records: ?*dos.record.Records = null,

        geo: Geometry = undefined,
        cache: Cache = undefined,
        /// Blocks the cache holds: the table sectors and directory blocks a
        /// packet goes back to. The handler sets it (`setBuffers`).
        buffers: u32 = cache_area.default_blocks,
        table: Table = undefined,
        dirs: Dir = undefined,
        /// One sector, for the part of a sector a read or write does not
        /// cover.
        sector: []u8 = &.{},
        root_key: ?*Key = null,
        keys: ?*Key = null,
        locks: ?*FatLock = null,
        mounted: bool = false,
        /// Whether this handler marked the volume dirty, and whether it
        /// was so already when mounted.
        dirty: bool = false,
        found_dirty: bool = false,
        /// A chain a write is making longer. `link_to` is the first
        /// cluster it took; while it is set, the clusters after it are
        /// linked on as they are taken. `link_from` is where the chain
        /// ended on the medium, linked to `link_to` only by `linkOn`, and
        /// zero for a chain no entry names yet. `link_apart`: a cluster
        /// taken has its entry in another sector of the table than
        /// `link_from`.
        link_from: u32 = 0,
        link_to: u32 = 0,
        link_apart: bool = false,
        /// The medium's change count when the volume was read.
        change_num: u32 = 0,
        /// The volume a change of medium let go of last, and whether the
        /// one mounted is that volume back: the same card again.
        parted: ?_fat.Parted = null,
        back: bool = false,
        /// The volume's name, as the device list shows it.
        name_buf: [fat.ent_name_bytes * 3]u8 = @splat(0),
        name_len: usize = 0,

        pub fn init(media: *Media, ub: *UtilityBase, unicode_base: *UnicodeBase, port: ?*MsgPort) Fs {
            return .{ .media = media, .ub = ub, .unicode_base = unicode_base, .port = port };
        }

        pub fn deinit(fs: *Fs) void {
            fs.unmount();
            var remaining = fs.locks;
            while (remaining) |lock| {
                const following = lock.nextLock();
                fs.free(lock);
                remaining = following;
            }
            fs.locks = null;
            var key = fs.keys;
            while (key) |other| {
                const following = other.next;
                fs.free(other);
                key = following;
            }
            fs.keys = null;
        }

        // --- memory ---------------------------------------------------------

        fn alloc(fs: *Fs, comptime T: type) ?*T {
            const block = fs.media.alloc(@sizeOf(T)) orelse return null;
            return @ptrCast(@alignCast(block.ptr));
        }

        fn free(fs: *Fs, p: anytype) void {
            const bytes: [*]u8 = @ptrCast(p);
            fs.media.free(bytes[0..@sizeOf(@TypeOf(p.*))]);
        }

        // --- mounting ---------------------------------------------------------

        /// The volume where the drive's DosType says it is: the medium
        /// itself, or the first partition of its table worth mounting
        /// (`_fat.findVolume`), when that is a FAT32 one. Every key there
        /// was is stale from here on - but for the keys of this very
        /// volume that its card going left, which it takes up again
        /// (`revive`).
        pub fn mount(fs: *Fs) Error!void {
            fs.unmount();
            fs.change_num = fs.media.changeNum();
            if (!fs.media.present()) return error.MediumFailed;
            // Asking is what makes a device that has not looked yet
            // identify its card, and count it: the count is the one after.
            fs.change_num = fs.media.changeNum();
            const block_bytes = fs.media.blockSize();
            const buffer = fs.media.alloc(block_bytes) orelse return error.NoMemory;
            fs.sector = buffer;
            errdefer {
                fs.media.free(fs.sector);
                fs.sector = &.{};
            }

            const volume = try _fat.findVolume(fs.media, fs.sector);
            if (volume.format != .fat32) return error.NotImplemented;
            const first = volume.first;
            if (!fs.media.read(first, 1, fs.sector)) return error.MediumFailed;
            fs.geo = try Geometry.of(fs.sector, first, fs.media.blocks(), block_bytes);
            // A size set while no card was in is tried only now; when its
            // memory is not there, the cache is made the default size.
            fs.cache = Cache.init(fs.media, fs.buffers) catch fallback: {
                fs.buffers = cache_area.default_blocks;
                break :fallback Cache.init(fs.media, fs.buffers) catch return error.NoMemory;
            };
            errdefer fs.cache.deinit();
            fs.table = Table.init(&fs.cache, &fs.geo);
            fs.dirs = .{ .cache = &fs.cache, .table = &fs.table, .geo = &fs.geo, .ub = fs.ub, .unicode_base = fs.unicode_base };
            try fs.table.loadHints();
            fs.found_dirty = !try fs.table.clean();
            fs.dirty = false;

            fs.root_key = fs.returningRoot() orelse fresh: {
                const root = fs.alloc(Key) orelse return error.NoMemory;
                root.* = .{ .is_root = true, .first = fs.geo.root_cluster, .attr = _fat.ATTR_DIRECTORY, .serial = fs.geo.volume_id };
                break :fresh root;
            };
            fs.mounted = true;
            fs.comeBack();
            fs.nameVolume() catch {};
            fs.arrive("", true);
        }

        /// Whether the volume just mounted is the one the last change let
        /// go of, and if it is, the dirty mark on it this handler's again
        /// where it had made it and the card still has it. Its keys are
        /// taken up again by their own serial numbers either way, which is
        /// also a card that went before the last one.
        fn comeBack(fs: *Fs) void {
            const gone = fs.parted;
            fs.parted = null;
            fs.back = if (gone) |volume| volume.serial == fs.geo.volume_id else false;
            if (fs.back and gone.?.dirty and fs.found_dirty) {
                fs.dirty = true;
                fs.found_dirty = false;
            }
            fs.revive();
        }

        /// The root key a lock kept when this volume's card went: taken off
        /// the keys and good again. Null for a volume with none.
        fn returningRoot(fs: *Fs) ?*Key {
            var link: *?*Key = &fs.keys;
            while (link.*) |key| : (link = &key.next) {
                if (!key.is_root or !key.may_return or key.serial != fs.geo.volume_id) continue;
                link.* = key.next;
                key.next = null;
                key.stale = false;
                key.may_return = false;
                return key;
            }
            return null;
        }

        /// The keys this volume had when its card went, taken up again:
        /// each one whose entry is still where it was and still its object
        /// (`stillThere`). One that is not stays stale - the card was
        /// changed elsewhere - and its locks can only be given back.
        fn revive(fs: *Fs) void {
            var it = fs.keys;
            while (it) |key| : (it = key.next) {
                if (!key.may_return or key.serial != fs.geo.volume_id) continue;
                if (!fs.stillThere(key)) continue;
                key.stale = false;
                key.may_return = false;
            }
        }

        /// Whether a key's entry is still at its place and still its
        /// object: a directory still a directory, the same first cluster,
        /// and the same size - or, while the key holds a size its entry has
        /// not got yet, a smaller one in as many clusters, which is all a
        /// write that took none leaves behind. A card that went in the
        /// middle of a write that took clusters fails this.
        fn stillThere(fs: *Fs, key: *const Key) bool {
            var found: Found = .{};
            const there = fs.dirs.at(key.dir, key.index, &found) catch return false;
            if (!there or found.spot.block != key.spot.block or found.spot.at != key.spot.at) return false;
            if (found.isDir() != key.isDir() or found.cluster != key.first) return false;
            if (key.isDir() or found.size == key.size) return true;
            const bytes = fs.geo.cluster_bytes;
            return key.changed and found.size < key.size and
                _fat.clustersFor(found.size, bytes) == _fat.clustersFor(key.size, bytes);
        }

        /// The cache made `count` blocks: at once on a mounted volume, and
        /// at every mount after. When a mounted volume's cache cannot be
        /// made that size it stays as it was, and so does the count.
        pub fn setBuffers(fs: *Fs, count: u32) Error!void {
            if (fs.mounted) fs.cache.resize(count) catch |e| return switch (e) {
                error.NoMemory => error.NoMemory,
                error.ReadFailed, error.WriteFailed => error.MediumFailed,
            };
            fs.buffers = count;
        }

        /// Everything the volume held in memory written back and given up;
        /// every key left is stale.
        pub fn unmount(fs: *Fs) void {
            fs.release(true);
        }

        /// The same, and with `write_back` false nothing is written: for a
        /// medium that has changed, where whatever is held belongs to a
        /// card that is no longer there and would damage the one that is.
        /// Its keys may then come back with it (`may_return`, `parted`).
        fn release(fs: *Fs, write_back: bool) void {
            fs.forsakeAll();
            if (fs.mounted) {
                if (write_back) {
                    fs.syncKeys() catch {};
                    fs.table.flush() catch {};
                    _ = fs.media.update();
                    fs.clearDirty();
                } else {
                    fs.cache.invalidate();
                    fs.parted = .{ .serial = fs.geo.volume_id, .dirty = fs.dirty };
                }
                fs.cache.deinit();
                fs.mounted = false;
            }
            if (fs.sector.len != 0) {
                fs.media.free(fs.sector);
                fs.sector = &.{};
            }
            if (fs.root_key) |root| {
                root.stale = true;
                root.may_return = !write_back;
                // The root key goes with the volume unless a lock holds
                // it, in which case the lock's freeing takes it.
                if (root.locks == 0) fs.free(root) else {
                    root.next = fs.keys;
                    fs.keys = root;
                }
                fs.root_key = null;
            }
            var key = fs.keys;
            while (key) |other| : (key = other.next) {
                if (!other.stale) other.may_return = !write_back;
                other.stale = true;
            }
        }

        /// Whether the medium is still the one mounted. If not, what was
        /// held is dropped without being written - it belongs to a card
        /// that is no longer there - and the new one is mounted: the same
        /// card back takes its keys up again (`back`). True if anything
        /// changed, so the caller renews the volume node.
        pub fn checkMedium(fs: *Fs) bool {
            // With nothing mounted, asking whether a card is in is what
            // makes the device look for one put in since.
            if (!fs.mounted) _ = fs.media.present();
            if (fs.media.changeNum() == fs.change_num) return false;
            fs.release(false);
            fs.mount() catch {};
            return true;
        }

        /// The volume's name: the root directory's label, the boot
        /// sector's if that says something, else its serial number as a
        /// PC shows it - a volume needs a name, and two cards without a
        /// label should not have the same one. A label is read as code
        /// page 437.
        fn nameVolume(fs: *Fs) Error!void {
            var label: [fat.ent_name_bytes]u8 = undefined;
            var text = try fs.dirs.label(&label);
            if (text.len == 0) {
                var len: usize = fat.ent_name_bytes;
                while (len > 0 and fs.geo.label[len - 1] == ' ') len -= 1;
                const boot = fs.geo.label[0..len];
                const unnamed = "NO NAME";
                var is_unnamed = boot.len == unnamed.len;
                if (is_unnamed) for (boot, unnamed) |raw, b| {
                    is_unnamed = is_unnamed and raw == b;
                };
                if (!is_unnamed) text = boot;
            }
            if (text.len != 0) {
                fs.name_len = _fat.oemText(text, &fs.name_buf).len;
                return;
            }
            const digits = "0123456789ABCDEF";
            var at: usize = 0;
            var shift: u5 = 28;
            while (true) : (shift -= 4) {
                if (at == 4) {
                    fs.name_buf[at] = '-';
                    at += 1;
                }
                fs.name_buf[at] = digits[(fs.geo.volume_id >> shift) & 0xF];
                at += 1;
                if (shift == 0) break;
            }
            fs.name_len = at;
        }

        pub fn volumeName(fs: *const Fs) []const u8 {
            return fs.name_buf[0..fs.name_len];
        }

        /// ACTION_RENAME_DISK: the label in the root directory's label
        /// entry and in the boot sector, as eleven characters in upper
        /// case with spaces after them - what a PC reads. A name with a
        /// character a label cannot hold, or longer than eleven, is
        /// refused.
        fn relabel(fs: *Fs, name: []const u8) Error!void {
            if (name.len == 0 or name.len > fat.ent_name_bytes or !dos.volumename.valid(name)) return error.InvalidName;
            var short: [fat.ent_name_bytes]u8 = @splat(' ');
            for (name, 0..) |char, at| {
                switch (char) {
                    '"', '*', '+', ',', '.', ';', '<', '=', '>', '?', '[', '\\', ']', '|' => return error.InvalidName,
                    else => {},
                }
                if (char > 0x7E) return error.InvalidName;
                short[at] = if (char >= 'a' and char <= 'z') char - 32 else char;
            }
            if (!fs.media.writable()) return error.WriteProtected;
            try fs.changing();
            try fs.dirs.setLabel(&short);
            const boot = fs.cache.getForWrite(fs.geo.first) catch return error.MediumFailed;
            @memcpy(boot[fat.bpb_volume_label..][0..fat.bpb_volume_label_bytes], &short);
            fs.geo.label = short;
            try fs.nameVolume();
        }

        // --- keys and locks -----------------------------------------------------

        fn rootKey(fs: *Fs) Error!*Key {
            return fs.root_key orelse error.MediumFailed;
        }

        /// The key of an object, the one already there if it has one.
        fn keyOf(fs: *Fs, object: *const Object) Error!*Key {
            if (object.is_root) return fs.rootKey();
            if (fs.keyAt(object.dir, object.found.index)) |other| return other;
            const key = fs.alloc(Key) orelse return error.NoMemory;
            key.* = .{
                .next = fs.keys,
                .dir = object.dir,
                .index = object.found.index,
                .spot = object.found.spot,
                .first = object.found.cluster,
                .size = if (object.found.isDir()) 0 else object.found.size,
                .attr = object.found.attr,
                .serial = fs.geo.volume_id,
            };
            fs.keys = key;
            return key;
        }

        /// The key of an object if it has one: whether it is locked or
        /// watched.
        fn keyAt(fs: *Fs, dir: u32, index: u32) ?*Key {
            var it = fs.keys;
            while (it) |other| : (it = other.next) {
                if (!other.stale and other.dir == dir and other.index == index) return other;
            }
            return null;
        }

        /// A key nothing locks or watches any more freed; the root's stays
        /// with the volume.
        fn letGo(fs: *Fs, key: *Key) void {
            if (key.locks == 0 and key.watched == 0) fs.dropKey(key);
        }

        fn dropKey(fs: *Fs, key: *Key) void {
            if (key == fs.root_key) return;
            if (fs.keys == key) {
                fs.keys = key.next;
            } else {
                var it = fs.keys;
                while (it) |other| : (it = other.next) {
                    if (other.next == key) {
                        other.next = key.next;
                        break;
                    }
                }
            }
            fs.free(key);
        }

        /// How many of this body's locks and open files point at `node` as
        /// their volume: the handler keeps a volume node it has taken off
        /// the device list until none does.
        pub fn locksOn(fs: *Fs, node: *dos.DosList) u32 {
            var count: u32 = 0;
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) {
                if (other.lock.volume == node) count += 1;
            }
            return count;
        }

        /// Whether a lock or an open file of this body is out at all:
        /// what makes a drive in use when it is asked to end.
        pub fn anyLock(fs: *const Fs) bool {
            return fs.locks != null;
        }

        /// Whether a file on the volume is open and has been written to,
        /// or opened to be written: what ACTION_INHIBIT is refused for,
        /// since that file's writes would have nowhere to go.
        pub fn writing(fs: *Fs) bool {
            var it = fs.locks;
            while (it) |lock| : (it = lock.nextLock()) if (lock.modified and !lock.key().stale) return true;
            return false;
        }

        /// Whether a lock - a FileLock's address, or a file handle's key -
        /// is one this body made: for the handler, which keeps a body per
        /// format, to hand a packet about a lock to the one it belongs to.
        pub fn holdsLock(fs: *Fs, address: usize) bool {
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) if (@intFromPtr(other) == address) return true;
            return false;
        }

        fn owns(fs: *Fs, lock: *FatLock) bool {
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) if (other == lock) return true;
            return false;
        }

        /// A lock from a packet: one of ours, or null for the root. A lock
        /// from a card that has gone is no longer any good.
        fn lockArg(fs: *Fs, value: isize) Error!?*FatLock {
            if (value == 0) return null;
            const lock: *FatLock = @ptrFromInt(ptrArg(value));
            if (!fs.owns(lock)) return error.InvalidLock;
            if (lock.key().stale) return error.InvalidLock;
            return lock;
        }

        /// The key a lock from a packet stands for (null: the root).
        fn keyArg(fs: *Fs, value: isize) Error!*Key {
            const lock = try fs.lockArg(value) orelse return fs.rootKey();
            return lock.key();
        }

        /// A new lock on a key: shared locks go together, an exclusive one
        /// wants the object to itself.
        fn getLock(fs: *Fs, key: *Key, access: i32) Error!*FatLock {
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) {
                if (other.key() == key and (access == dos.EXCLUSIVE_LOCK or other.lock.access == dos.EXCLUSIVE_LOCK)) return error.InUse;
            }
            const lock = fs.alloc(FatLock) orelse return error.NoMemory;
            lock.* = .{ .lock = .{
                .link = if (fs.locks) |head| &head.lock else null,
                .key = @intFromPtr(key),
                .access = if (access == dos.EXCLUSIVE_LOCK) dos.EXCLUSIVE_LOCK else dos.SHARED_LOCK,
                .task = fs.port,
                .volume = fs.volume_node,
            } };
            fs.locks = lock;
            key.locks += 1;
            return lock;
        }

        fn freeLock(fs: *Fs, lock: *FatLock) void {
            // A file's lock goes when its handle is closed, and its
            // record locks with it.
            if (fs.records) |records| records.release(lock);
            if (fs.locks == lock) {
                fs.locks = lock.nextLock();
            } else {
                var it = fs.locks;
                while (it) |other| : (it = other.nextLock()) {
                    if (other.lock.link == &lock.lock) {
                        other.lock.link = lock.lock.link;
                        break;
                    }
                }
            }
            const key = lock.key();
            fs.free(lock);
            key.locks -= 1;
            fs.letGo(key);
        }

        /// Whether a lock but `l` is on the key (with `exclusive_only`, an
        /// exclusive one).
        fn otherLock(fs: *Fs, key: *Key, lock: ?*FatLock, exclusive_only: bool) bool {
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) {
                if (other == lock or other.key() != key) continue;
                if (!exclusive_only or other.lock.access == dos.EXCLUSIVE_LOCK) return true;
            }
            return false;
        }

        // --- notification -----------------------------------------------------

        /// An object changed: its watchers told.
        fn tell(fs: *Fs, key: *Key) void {
            if (key.watched == 0) return;
            if (fs.watchers) |watchers| watchers.changed(key);
        }

        /// A directory, by its first cluster, changed: its watchers told.
        /// A watched directory has a key to find.
        fn tellDir(fs: *Fs, cluster: u32) void {
            if (cluster == fs.geo.root_cluster) {
                if (fs.root_key) |root| fs.tell(root);
                return;
            }
            var it = fs.keys;
            while (it) |key| : (it = key.next) {
                if (!key.stale and key.isDir() and key.first == cluster) fs.tell(key);
            }
        }

        /// An object gone from where it was - deleted, renamed away: its
        /// watches wait for its name again, and its key is let go of.
        fn forsake(fs: *Fs, key: *Key) void {
            if (key.watched == 0) return;
            if (fs.watchers) |watchers| watchers.orphan(key);
            key.watched = 0;
            fs.letGo(key);
        }

        /// The volume gone: every watch on it waits for its name, on the
        /// card that comes next.
        fn forsakeAll(fs: *Fs) void {
            if (fs.root_key) |root| fs.forsake(root);
            var it = fs.keys;
            while (it) |key| {
                it = key.next;
                fs.forsake(key);
            }
        }

        /// Something came to be under `name` - made, or renamed there - or,
        /// with "", a volume was mounted: the watches waiting for such a
        /// name look for it again, and with `tell_them` those that find it
        /// are told.
        fn arrive(fs: *Fs, name: []const u8, tell_them: bool) void {
            const watchers = fs.watchers orelse return;
            watchers.settle(Arrival{ .fs = fs, .name = name }, Arrival.find, tell_them);
        }

        const Arrival = struct {
            fs: *Fs,
            name: []const u8,

            fn find(arrival: Arrival, request: *notify.NotifyRequest) ?*anyopaque {
                const fs = arrival.fs;
                if (!_fat.endsIn(fs.unicode_base, notify.Watchers.pathOf(request), arrival.name)) return null;
                return fs.watchKey(request);
            }
        };

        /// The key of the object a request names, held for its watch; null
        /// when it is not there, or the request names another volume.
        fn watchKey(fs: *Fs, request: *notify.NotifyRequest) ?*Key {
            if (!fs.mounted) return null;
            if (!_fat.watchedHere(fs.unicode_base, request, fs.volumeName(), fs.device_name)) return null;
            const full = request.full_name orelse return null;
            var object: Object = .{};
            fs.locate(0, full, &object) catch return null;
            const key = fs.keyOf(&object) catch return null;
            key.watched += 1;
            return key;
        }

        /// ADD_NOTIFY: the request watched on the object its name names,
        /// or on its name until one does.
        fn addNotify(fs: *Fs, request: *notify.NotifyRequest) Error!void {
            const watchers = fs.watchers orelse return error.NoMemory;
            const key = fs.watchKey(request);
            if (watchers.add(request, key)) return;
            if (key) |held| {
                held.watched -= 1;
                fs.letGo(held);
            }
            return error.NoMemory;
        }

        /// REMOVE_NOTIFY: the request's watch dropped, and its key let go.
        fn removeNotify(fs: *Fs, request: *notify.NotifyRequest) void {
            const watchers = fs.watchers orelse return;
            const held: ?*Key = @ptrCast(@alignCast(watchers.keyOf(request)));
            if (!watchers.remove(request)) return;
            if (held) |key| {
                key.watched -= 1;
                fs.letGo(key);
            }
        }

        // --- names ----------------------------------------------------------------

        /// A directory key's first cluster.
        fn dirCluster(fs: *Fs, key: *const Key) Error!u32 {
            if (!key.isDir()) return error.WrongType;
            if (key.is_root) return fs.geo.root_cluster;
            return if (key.first == 0) fs.geo.root_cluster else key.first;
        }

        /// A directory's first cluster from an entry that names one; a
        /// directory entry with no cluster is how the format names the root.
        fn clusterOfDir(fs: *Fs, found: *const Found) u32 {
            return if (found.cluster == 0) fs.geo.root_cluster else found.cluster;
        }

        /// Drop the device, walk the directories from
        /// `start` ("" goes up), and leave the last part.
        fn findDir(fs: *Fs, start: *Key, path: [*:0]const u8) Error!PathEnd {
            var s = path[0..fs.ub.Strlen(path)];
            for (s, 0..) |char, at| if (char == ':') {
                s = s[at + 1 ..];
                break;
            };
            var dir = try fs.dirCluster(start);
            var found: Found = .{};
            while (true) {
                var slash: ?usize = null;
                for (s, 0..) |char, at| if (char == '/') {
                    slash = at;
                    break;
                };
                const cut = slash orelse return .{ .dir = dir, .name = s };
                const part = s[0..cut];
                s = s[cut + 1 ..];
                if (part.len == 0) {
                    if (dir == fs.geo.root_cluster) return error.NotFound;
                    dir = try fs.dirs.parentOf(dir);
                    continue;
                }
                if (part.len > fat.name_max) return error.InvalidName;
                if (!try fs.dirs.find(dir, part, &found)) return error.NotFound;
                if (!found.isDir()) return error.WrongType;
                dir = fs.clusterOfDir(&found);
            }
        }

        /// The object a directory is: the root, or its entry in its parent.
        fn directoryObject(fs: *Fs, cluster: u32, object: *Object) Error!void {
            if (cluster == fs.geo.root_cluster) {
                object.* = .{ .is_root = true };
                return;
            }
            const parent = try fs.dirs.parentOf(cluster);
            if (!try fs.dirs.findCluster(parent, cluster, &object.found)) return error.MediumFailed;
            object.is_root = false;
            object.dir = parent;
        }

        /// The object a key stands for, its entry read again.
        fn keyObject(fs: *Fs, key: *const Key, object: *Object) Error!void {
            if (key.is_root) {
                object.* = .{ .is_root = true };
                return;
            }
            if (!try fs.dirs.at(key.dir, key.index, &object.found)) return error.MediumFailed;
            object.is_root = false;
            object.dir = key.dir;
        }

        /// The object a path names, from the key a lock stands for.
        fn locate(fs: *Fs, dir_arg: isize, path: [*:0]const u8, object: *Object) Error!void {
            const start = try fs.keyArg(dir_arg);
            if (path[0] == 0) return fs.keyObject(start, object);
            const spot = try fs.findDir(start, path);
            if (spot.name.len == 0) return fs.directoryObject(spot.dir, object);
            if (spot.name.len > fat.name_max) return error.InvalidName;
            if (!try fs.dirs.find(spot.dir, spot.name, &object.found)) return error.NotFound;
            object.is_root = false;
            object.dir = spot.dir;
        }

        // --- changing entries -----------------------------------------------------

        fn now(fs: *Fs) _fat.Stamp {
            return _fat.stampOf(fs.ub, fs.media.now());
        }

        fn writable(fs: *Fs) Error!void {
            if (!fs.media.writable()) return error.WriteProtected;
        }

        /// Every block changed so far on the medium now, before anything
        /// that counts on it is changed: what puts the writes in order.
        fn writeBack(fs: *Fs) Error!void {
            _ = fs.cache.flush() catch return error.MediumFailed;
        }

        /// About to change the volume: it is marked dirty first, and the
        /// mark is on the medium itself before the change is, so a card
        /// pulled half way through is known to need checking.
        fn changing(fs: *Fs) Error!void {
            if (fs.dirty or fs.found_dirty) return;
            try fs.table.setClean(false);
            try fs.writeBack();
            if (!fs.media.update()) return error.MediumFailed;
            fs.dirty = true;
        }

        /// Clean again, if this handler made it dirty and nothing is left
        /// half done: no open file on this card has been written to. What
        /// went before is on the medium itself first. A mark that does not
        /// get there is taken back, or it could go down later, in the
        /// middle of the next change.
        fn clearDirty(fs: *Fs) void {
            if (!fs.dirty) return;
            var it = fs.locks;
            while (it) |lock| : (it = lock.nextLock()) if (lock.modified and !lock.key().stale) return;
            if (!fs.media.update()) return;
            fs.table.setClean(true) catch return;
            fs.writeBack() catch {
                fs.table.setClean(false) catch {};
                return;
            };
            fs.dirty = false;
        }

        /// A key's first cluster and size into its entry, and with a date
        /// its date and archive bit too.
        fn syncKey(fs: *Fs, key: *Key, when: ?_fat.Stamp) Error!void {
            if (key.is_root or key.stale) return;
            if (!key.changed and when == null) return;
            const entry = try fs.dirs.entryForWrite(key.spot);
            fat.setEntryCluster(entry, key.first);
            if (!key.isDir()) fat.putU32(entry, fat.ent_size, key.size);
            if (when) |stamp| {
                dir_area.stamp(entry, stamp, false);
                key.attr |= _fat.ATTR_ARCHIVE;
            }
            entry[fat.ent_attr] = key.attr;
            key.changed = false;
        }

        /// Every key whose entry a write left behind its size, caught up:
        /// at a FLUSH, and before the volume is let go.
        fn syncKeys(fs: *Fs) Error!void {
            var it = fs.keys;
            while (it) |key| : (it = key.next) try fs.syncKey(key, null);
        }

        /// A new file or directory, written down and locked.
        fn create(fs: *Fs, dir_arg: isize, path: [*:0]const u8, directory: bool, access: i32) Error!*FatLock {
            try fs.writable();
            const start = try fs.keyArg(dir_arg);
            const spot = try fs.findDir(start, path);
            try _fat.validLong(spot.name);
            var object: Object = .{ .dir = spot.dir };
            if (try fs.dirs.find(spot.dir, spot.name, &object.found)) return error.Exists;

            const stamp = fs.now();
            try fs.changing();
            var cluster: u32 = 0;
            if (directory) {
                cluster = try fs.table.allocate(null);
                errdefer fs.table.freeChain(cluster) catch {};
                try fs.dirs.initDirectory(cluster, spot.dir, stamp);
                // Whole on the medium before an entry names it.
                try fs.writeBack();
            }
            const attr: u8 = if (directory) _fat.ATTR_DIRECTORY else _fat.ATTR_ARCHIVE;
            try fs.dirs.create(spot.dir, spot.name, .{ .attr = attr, .cluster = cluster, .stamp = stamp }, &object.found);
            const key = try fs.keyOf(&object);
            const lock = try fs.getLock(key, access);
            if (!directory) lock.modified = true;
            // A file is told of when it is closed, and its directory with
            // it; a directory now.
            fs.arrive(spot.name, directory);
            if (directory) fs.tellDir(spot.dir);
            return lock;
        }

        fn delete(fs: *Fs, dir_arg: isize, path: [*:0]const u8) Error!void {
            try fs.writable();
            var object: Object = .{};
            try fs.locate(dir_arg, path, &object);
            if (object.is_root) return error.WrongType;
            const found = &object.found;
            const key = fs.keyAt(object.dir, found.index);
            if (key) |held| if (held.locks != 0) return error.InUse;
            if (_fat.protectionOf(found.attr) & dos.FIBF_DELETE != 0) return error.DeleteProtected;
            if (found.isDir() and !try fs.dirs.empty(fs.clusterOfDir(found))) return error.NotEmpty;
            try fs.changing();
            try fs.dirs.erase(object.dir, found);
            // Told it went, then let go: its watches wait for its name.
            if (key) |gone| {
                fs.tell(gone);
                fs.forsake(gone);
            }
            fs.tellDir(object.dir);
            // Gone from the medium before its clusters are given back.
            if (fs.geo.usable(found.cluster)) {
                try fs.writeBack();
                try fs.table.freeChain(found.cluster);
            }
        }

        // --- files ------------------------------------------------------------------

        fn fileOf(fs: *Fs, fh: ?*FileHandle) Error!*FatLock {
            const handle = fh orelse return error.InvalidLock;
            const lock: *FatLock = @ptrCast(@alignCast(handle.key orelse return error.InvalidLock));
            if (!fs.owns(lock)) return error.InvalidLock;
            if (lock.key().stale) return error.InvalidLock;
            return lock;
        }

        /// A file emptied: its entry says so on the medium, and then its
        /// chain is given back. Every lock on it moves to its start.
        fn empty(fs: *Fs, key: *Key) Error!void {
            const chain = key.first;
            key.first = 0;
            key.size = 0;
            key.changed = true;
            fs.forgetPlaces(key, 0);
            try fs.syncKey(key, null);
            if (fs.geo.usable(chain)) {
                try fs.writeBack();
                try fs.table.freeChain(chain);
            }
        }

        /// Every lock on a key whose place in the chain may be gone starts
        /// again from the beginning, its position kept inside `size`.
        fn forgetPlaces(fs: *Fs, key: *Key, size: u32) void {
            var it = fs.locks;
            while (it) |other| : (it = other.nextLock()) {
                if (other.key() != key) continue;
                other.setPlace(.{});
                if (other.pos > size) other.pos = size;
            }
        }

        /// FINDINPUT (an existing file, shared), FINDOUTPUT (a new or
        /// emptied file, exclusive), FINDUPDATE (an existing or new file,
        /// shared), as RAM: has them.
        fn open(fs: *Fs, args: dos.FindArgs, action: dos.ActionCode) Error!void {
            const fh = args.fh orelse return error.InvalidLock;
            const dir_arg = lockValue(args.lock);
            const path = args.name orelse return error.InvalidName;
            var object: Object = .{};
            const lock: *FatLock = switch (action) {
                .findinput => blk: {
                    try fs.locate(dir_arg, path, &object);
                    if (object.is_root or object.found.isDir()) return error.WrongType;
                    break :blk try fs.getLock(try fs.keyOf(&object), dos.SHARED_LOCK);
                },
                .findoutput => if (fs.locate(dir_arg, path, &object)) |_| blk: {
                    if (object.is_root or object.found.isDir()) return error.WrongType;
                    try fs.writable();
                    if (_fat.protectionOf(object.found.attr) & dos.FIBF_WRITE != 0) return error.WriteProtected;
                    const key = try fs.keyOf(&object);
                    const lock = try fs.getLock(key, dos.EXCLUSIVE_LOCK);
                    errdefer fs.freeLock(lock);
                    try fs.changing();
                    try fs.empty(key);
                    lock.modified = true;
                    break :blk lock;
                } else |err| blk: {
                    if (err != error.NotFound) return err;
                    break :blk try fs.create(dir_arg, path, false, dos.EXCLUSIVE_LOCK);
                },
                else => if (fs.locate(dir_arg, path, &object)) |_| blk: {
                    if (object.is_root or object.found.isDir()) return error.WrongType;
                    break :blk try fs.getLock(try fs.keyOf(&object), dos.SHARED_LOCK);
                } else |err| blk: {
                    if (err != error.NotFound) return err;
                    break :blk try fs.create(dir_arg, path, false, dos.SHARED_LOCK);
                },
            };
            fh.key = lock;
            fh.interactive = false;
        }

        /// The cluster `ordinal` steps into a key's chain, walked from the
        /// place given if that is not past it. The place is moved there.
        fn clusterAt(fs: *Fs, key: *const Key, place: *Place, ordinal: u32) Error!u32 {
            if (!fs.geo.usable(key.first)) return error.MediumFailed;
            if (place.cluster == 0 or place.ordinal > ordinal) place.* = .{ .cluster = key.first };
            while (place.ordinal < ordinal) {
                place.cluster = try fs.table.next(place.cluster) orelse return error.MediumFailed;
                place.ordinal += 1;
            }
            return place.cluster;
        }

        /// The same, taking clusters where the chain runs out: what writing
        /// past the end of a file needs.
        fn clusterFor(fs: *Fs, key: *Key, place: *Place, ordinal: u32) Error!u32 {
            if (key.first == 0) {
                key.first = try fs.table.allocate(null);
                key.changed = true;
                fs.link_to = key.first;
                place.* = .{ .cluster = key.first };
            }
            if (place.cluster == 0 or place.ordinal > ordinal) place.* = .{ .cluster = key.first };
            while (place.ordinal < ordinal) {
                place.cluster = try fs.table.next(place.cluster) orelse try fs.lengthen(place.cluster);
                place.ordinal += 1;
            }
            return place.cluster;
        }

        /// A cluster taken to follow `last`, where a chain ends. The
        /// first one after the end of a chain the medium holds is not
        /// linked on yet (`linkOn` does it); those after it are linked
        /// to it.
        fn lengthen(fs: *Fs, last: u32) Error!u32 {
            if (fs.link_to == 0) {
                const cluster = try fs.table.allocate(null);
                fs.link_from = last;
                fs.link_to = cluster;
                fs.link_apart = !fs.table.sameSector(last, cluster);
                return cluster;
            }
            if (last == fs.link_from) return fs.link_to;
            const cluster = try fs.table.allocate(last);
            if (fs.link_from != 0 and !fs.table.sameSector(fs.link_from, cluster)) fs.link_apart = true;
            return cluster;
        }

        /// The clusters a write took linked on to the chain the medium
        /// holds, the link made last: what the table says of them on the
        /// medium before the link that makes them part of the file. Made
        /// first, a cut between the two would leave the chain running
        /// into clusters the table calls free, which the next file is
        /// given too. In one sector of the table one write carries both.
        fn linkOn(fs: *Fs) Error!void {
            const from = fs.link_from;
            const to = fs.link_to;
            const apart = fs.link_apart;
            fs.link_from = 0;
            fs.link_to = 0;
            fs.link_apart = false;
            if (from == 0) return;
            if (apart) try fs.writeBack();
            try fs.table.setEntry(from, to);
        }

        fn read(fs: *Fs, args: dos.IOArgs) Error!usize {
            const lock = try fs.fileOf(args.fh);
            const key = lock.key();
            const buffer = args.buffer orelse return 0;
            const len: usize = if (args.length > 0) @intCast(args.length) else 0;
            var place = lock.place();
            defer lock.setPlace(place);
            const sector_bytes = fs.geo.sector_bytes;
            const cluster_bytes = fs.geo.cluster_bytes;
            var done: usize = 0;
            while (done < len and lock.pos < key.size) {
                const want: u32 = @intCast(@min(@as(u64, len - done), key.size - lock.pos));
                const cluster = try fs.clusterAt(key, &place, lock.pos / cluster_bytes);
                const in_cluster = lock.pos % cluster_bytes;
                const sector = in_cluster / sector_bytes;
                const in_sector = in_cluster % sector_bytes;
                const block = fs.geo.clusterBlock(cluster) + sector;
                var count: u32 = undefined;
                if (in_sector == 0 and want >= sector_bytes) {
                    // Whole sectors: the rest of this cluster, and on into
                    // the clusters after it while they lie next to it.
                    const wanted_sectors = want / sector_bytes;
                    var sectors = @min(wanted_sectors, fs.geo.sectors_per_cluster - sector);
                    var ahead = place;
                    while (sectors < wanted_sectors) {
                        const following = try fs.table.next(ahead.cluster) orelse break;
                        if (following != ahead.cluster + 1) break;
                        ahead = .{ .ordinal = ahead.ordinal + 1, .cluster = following };
                        sectors += @min(wanted_sectors - sectors, fs.geo.sectors_per_cluster);
                    }
                    count = sectors * sector_bytes;
                    fs.cache.readRun(block, sectors, buffer[done..][0..count]) catch return error.MediumFailed;
                    place = ahead;
                } else {
                    count = @min(want, sector_bytes - in_sector);
                    fs.cache.readRun(block, 1, fs.sector) catch return error.MediumFailed;
                    @memcpy(buffer[done..][0..count], fs.sector[in_sector..][0..count]);
                }
                done += count;
                lock.pos += count;
            }
            return done;
        }

        /// `len` bytes at `pos` of a key's file: from `from`, or zeroes
        /// when it is null. The chain grows as it has to and the size with
        /// it; `place` is where in the chain the writing got to. Whether
        /// the chain took clusters.
        fn put(fs: *Fs, key: *Key, place: *Place, pos: u32, from: ?[*]const u8, len: u32) Error!bool {
            fs.putRun(key, place, pos, from, len) catch |err| {
                fs.linkOn() catch {};
                return err;
            };
            const grew = fs.link_to != 0;
            try fs.linkOn();
            return grew;
        }

        /// `put` but for the link onto the chain the medium holds.
        fn putRun(fs: *Fs, key: *Key, place: *Place, pos: u32, from: ?[*]const u8, len: u32) Error!void {
            const sector_bytes = fs.geo.sector_bytes;
            const cluster_bytes = fs.geo.cluster_bytes;
            var at = pos;
            var done: u32 = 0;
            while (done < len) {
                const cluster = try fs.clusterFor(key, place, at / cluster_bytes);
                const in_cluster = at % cluster_bytes;
                const sector = in_cluster / sector_bytes;
                const in_sector = in_cluster % sector_bytes;
                const block = fs.geo.clusterBlock(cluster) + sector;
                const left = len - done;
                var count: u32 = undefined;
                if (in_sector == 0 and left >= sector_bytes) {
                    if (from) |bytes| {
                        // Whole sectors: the rest of this cluster, and on
                        // into the clusters after it while they lie next
                        // to it - one request for the run, as `read` makes
                        // one. A request a cluster costs a card a command
                        // and its programming time each, which on a volume
                        // of 512-byte clusters is most of the time a big
                        // file takes. Clusters past the end of the chain
                        // are taken as the run reaches them; one taken
                        // apart from the run starts the next.
                        const wanted_sectors = left / sector_bytes;
                        var sectors = @min(wanted_sectors, fs.geo.sectors_per_cluster - sector);
                        while (sectors < wanted_sectors) {
                            var ahead = place.*;
                            const following = try fs.clusterFor(key, &ahead, place.ordinal + 1);
                            if (following != place.cluster + 1) break;
                            place.* = ahead;
                            sectors += @min(wanted_sectors - sectors, fs.geo.sectors_per_cluster);
                        }
                        count = sectors * sector_bytes;
                        fs.cache.writeRun(block, sectors, bytes[done..][0..count]) catch return error.MediumFailed;
                    } else {
                        // A sector of zeroes, through the one-sector buffer.
                        count = sector_bytes;
                        @memset(fs.sector, 0);
                        fs.cache.writeRun(block, 1, fs.sector) catch return error.MediumFailed;
                    }
                } else {
                    // Part of a sector: in the cache, what is already there
                    // read first if the sector holds any of the file, and
                    // the rest zeroes otherwise; back on the medium at once.
                    count = @min(left, sector_bytes - in_sector);
                    const sector_start = at - in_sector;
                    const held = if (sector_start < key.size)
                        fs.cache.getForWrite(block) catch return error.MediumFailed
                    else
                        fs.cache.fresh(block) catch return error.MediumFailed;
                    if (from) |bytes| {
                        @memcpy(held[in_sector..][0..count], bytes[done..][0..count]);
                    } else {
                        @memset(held[in_sector..][0..count], 0);
                    }
                    fs.cache.writeBackBlock(block) catch return error.MediumFailed;
                }
                done += count;
                at += count;
                if (at > key.size) {
                    key.size = at;
                    key.changed = true;
                }
            }
        }

        fn write(fs: *Fs, args: dos.IOArgs) Error!usize {
            const lock = try fs.fileOf(args.fh);
            try fs.writable();
            const key = lock.key();
            const buffer = args.buffer orelse return 0;
            if (args.length <= 0) return 0;
            if (@as(u64, lock.pos) + @as(u64, @intCast(args.length)) > max_size) return error.DiskFull;
            const len: u32 = @intCast(args.length);
            var place = lock.place();
            defer lock.setPlace(place);
            try fs.changing();
            lock.modified = true;
            const grew = try fs.put(key, &place, lock.pos, buffer, len);
            lock.pos += len;
            // The bytes went to the medium. When the chain took clusters
            // the table follows them there, and then the entry that
            // counts on both; a size alone waits in the key (`syncKeys`).
            if (grew) {
                try fs.writeBack();
                try fs.syncKey(key, null);
            }
            return len;
        }

        /// To a position from the beginning, the current position or the
        /// end; the old position. Not before the start or past the end.
        fn seek(fs: *Fs, args: dos.SeekArgs) Error!u32 {
            const lock = try fs.fileOf(args.fh);
            const size: i64 = lock.key().size;
            const from: i64 = switch (args.mode) {
                dos.OFFSET_BEGINNING => 0,
                dos.OFFSET_CURRENT => lock.pos,
                dos.OFFSET_END => size,
                else => return error.SeekError,
            };
            const sum = @addWithOverflow(from, args.position);
            if (sum[1] != 0) return error.SeekError;
            const target = sum[0];
            if (target < 0 or target > size) return error.SeekError;
            const old = lock.pos;
            lock.pos = @intCast(target);
            return old;
        }

        /// END: the file dated and marked for archiving if it was written
        /// to, and its lock freed.
        fn close(fs: *Fs, args: dos.FileHandleArgs) Error!void {
            const lock = try fs.fileOf(args.fh);
            const key = lock.key();
            if (lock.modified and fs.media.writable()) try fs.syncKey(key, fs.now());
            if (lock.modified) {
                fs.tell(key);
                fs.tellDir(key.dir);
            }
            fs.freeLock(lock);
            args.fh.?.key = null;
        }

        /// SET_FILE_SIZE: the file cut or grown, grown with zeroes; handles
        /// past the new end move back to it. The new size.
        fn setFileSize(fs: *Fs, args: dos.SeekArgs) Error!u32 {
            const lock = try fs.fileOf(args.fh);
            try fs.writable();
            const key = lock.key();
            const from: i64 = switch (args.mode) {
                dos.OFFSET_BEGINNING => 0,
                dos.OFFSET_CURRENT => lock.pos,
                dos.OFFSET_END => key.size,
                else => return error.SeekError,
            };
            const sum = @addWithOverflow(from, args.position);
            if (sum[1] != 0) return error.SeekError;
            const target = sum[0];
            if (target < 0) return error.SeekError;
            if (target > max_size) return error.DiskFull;
            const size: u32 = @intCast(target);
            try fs.changing();
            if (size < key.size) {
                const keep = (size + fs.geo.cluster_bytes - 1) / fs.geo.cluster_bytes;
                if (keep == 0) {
                    try fs.empty(key);
                } else {
                    // The entry's new size on the medium before the
                    // clusters past it are given back.
                    var place: Place = .{};
                    const last = try fs.clusterAt(key, &place, keep - 1);
                    key.size = size;
                    key.changed = true;
                    fs.forgetPlaces(key, size);
                    try fs.syncKey(key, null);
                    try fs.writeBack();
                    try fs.table.cutAfter(last);
                }
            } else if (size > key.size) {
                var place: Place = .{};
                _ = try fs.put(key, &place, key.size, null, size - key.size);
                try fs.writeBack();
            }
            lock.modified = true;
            try fs.syncKey(key, null);
            return size;
        }

        /// FH_FROM_LOCK: the lock on a file becomes the handle's.
        fn fhFromLock(fs: *Fs, args: dos.FhFromLockArgs) Error!void {
            const fh = args.fh orelse return error.InvalidLock;
            const lock = try fs.lockArg(lockValue(args.lock)) orelse return error.InvalidLock;
            if (lock.key().isDir()) return error.WrongType;
            lock.pos = 0;
            lock.setPlace(.{});
            fh.key = lock;
            fh.interactive = false;
        }

        /// CHANGE_MODE, as RAM:'s.
        fn changeMode(fs: *Fs, args: dos.ChangeModeArgs) Error!void {
            var lock: *FatLock = undefined;
            var exclusive = false;
            switch (args.kind) {
                dos.CHANGE_LOCK => {
                    lock = try fs.lockArg(@bitCast(@intFromPtr(args.object))) orelse return error.InvalidLock;
                    exclusive = args.mode == dos.EXCLUSIVE_LOCK;
                },
                dos.CHANGE_FH => {
                    lock = try fs.fileOf(@ptrCast(@alignCast(args.object)));
                    exclusive = args.mode == dos.MODE_NEWFILE;
                },
                else => return error.WrongType,
            }
            if (exclusive and fs.otherLock(lock.key(), lock, false)) return error.InUse;
            lock.lock.access = if (exclusive) dos.EXCLUSIVE_LOCK else dos.SHARED_LOCK;
        }

        // --- examine ------------------------------------------------------------------

        /// A FileInfoBlock for an entry, `next` the entry to go on from.
        fn fillFound(fs: *Fs, fib: *FileInfoBlock, found: *const Found, size: u32, next: u32) void {
            const kind: i32 = if (found.isDir()) dos.ST_USERDIR else dos.ST_FILE;
            const shown: u32 = if (found.isDir()) 0 else size;
            fib.* = .{
                .disk_key = next,
                .dir_entry_type = kind,
                .entry_type = kind,
                .protection = _fat.protectionOf(found.attr),
                .size = shown,
                .num_blocks = (@as(u64, shown) + fs.geo.cluster_bytes - 1) / fs.geo.cluster_bytes,
                .date = _fat.dateOf(fs.ub, found.write),
            };
            const name = found.name();
            @memcpy(fib.file_name[0..name.len], name);
        }

        fn fillRoot(fs: *Fs, fib: *FileInfoBlock) void {
            fib.* = .{
                .disk_key = 0,
                .dir_entry_type = dos.ST_ROOT,
                .entry_type = dos.ST_ROOT,
                .date = .{ .days = _fat.dos_epoch_days, .minute = 0, .tick = 0 },
            };
            const name = fs.volumeName();
            @memcpy(fib.file_name[0..name.len], name);
        }

        /// A FileInfoBlock for what a key stands for; its size is the
        /// key's, which may be ahead of what the entry says.
        fn fillKey(fs: *Fs, fib: *FileInfoBlock, key: *Key) Error!void {
            if (key.is_root) return fs.fillRoot(fib);
            var object: Object = .{};
            try fs.keyObject(key, &object);
            fs.fillFound(fib, &object.found, key.size, 0);
            fib.protection = _fat.protectionOf(key.attr);
        }

        /// EXAMINE_FH: the open file's own entry.
        fn examineFile(fs: *Fs, args: dos.ExamineFHArgs) Error!void {
            const lock = try fs.fileOf(args.fh);
            try fs.fillKey(args.fib orelse return error.InvalidLock, lock.key());
        }

        /// EXAMINE_OBJECT (`next` false) and EXAMINE_NEXT. fib_DiskKey is
        /// the number of the entry to look at next: EXAMINE_OBJECT sets it
        /// to the start, and every EXAMINE_NEXT leaves it past what it
        /// gave. Entries never move, so the walk goes on correctly however
        /// much is deleted between two calls.
        fn examine(fs: *Fs, args: dos.ExamineArgs, next: bool) Error!void {
            const key = try fs.keyArg(lockValue(args.lock));
            const fib = args.fib orelse return error.InvalidLock;
            if (!next) return fs.fillKey(fib, key);
            if (!key.isDir()) return error.NoMoreEntries;
            const dir = try fs.dirCluster(key);
            var cursor = Cursor.at(dir);
            var index: u32 = @truncate(fib.disk_key);
            var found: Found = .{};
            if (!try fs.dirs.next(&cursor, &index, &found)) return error.NoMoreEntries;
            // An object that is open reports the size it has now.
            const size = if (fs.keyAt(dir, found.index)) |open_key| open_key.size else found.size;
            fs.fillFound(fib, &found, size, index);
        }

        // --- changing -------------------------------------------------------------------

        /// Whether `inner` is `outer` or inside it: a directory must not be
        /// moved into itself.
        fn within(fs: *Fs, inner: u32, outer: u32) Error!bool {
            var dir = inner;
            var steps: u32 = 0;
            while (true) : (steps += 1) {
                if (dir == outer) return true;
                if (dir == fs.geo.root_cluster) return false;
                if (steps > fs.geo.cluster_count) return error.MediumFailed;
                dir = try fs.dirs.parentOf(dir);
            }
        }

        /// RENAME_OBJECT: the entry written again under its new name in its
        /// new directory, dates and all, and the old one erased.
        fn rename(fs: *Fs, args: dos.RenameArgs) Error!void {
            try fs.writable();
            var from: Object = .{};
            try fs.locate(lockValue(args.from_lock), args.from_name orelse return error.InvalidName, &from);
            if (from.is_root) return error.WrongType;
            const target = try fs.findDir(try fs.keyArg(lockValue(args.to_lock)), args.to_name orelse return error.InvalidName);
            try _fat.validLong(target.name);

            var there: Found = .{};
            if (try fs.dirs.find(target.dir, target.name, &there)) {
                // Only the object itself may already have the name: a
                // rename that changes nothing but the case.
                if (target.dir != from.dir or there.index != from.found.index) return error.Exists;
            }
            if (from.found.isDir() and try fs.within(target.dir, fs.clusterOfDir(&from.found))) return error.InUse;
            const key = fs.keyAt(from.dir, from.found.index);
            if (key) |other| if (fs.otherLock(other, null, true)) return error.InUse;

            // The entry's bytes past its name - attributes, dates, cluster,
            // size - kept to go into the new one.
            var old: [fat.entry_bytes]u8 = undefined;
            @memcpy(&old, try fs.dirs.entryAt(from.found.spot));
            try fs.changing();

            var made: Found = .{};
            try fs.dirs.create(target.dir, target.name, .{
                .attr = from.found.attr,
                .cluster = from.found.cluster,
                .size = from.found.size,
                .stamp = from.found.write,
            }, &made);
            const entry = try fs.dirs.entryForWrite(made.spot);
            @memcpy(entry[fat.ent_create_tenth..], old[fat.ent_create_tenth..]);
            // The new entry on the medium before the old one goes: power
            // cut between the two leaves the object under both names,
            // never under none.
            try fs.writeBack();
            try fs.dirs.erase(from.dir, &from.found);
            if (from.found.isDir() and target.dir != from.dir) try fs.dirs.setParent(fs.clusterOfDir(&from.found), target.dir);

            // Its locks follow it to where it is now; its watches are told
            // it went, and wait for its old name.
            if (key) |other| {
                other.dir = target.dir;
                other.index = made.index;
                other.spot = made.spot;
                fs.tell(other);
                fs.forsake(other);
            }
            fs.tellDir(from.dir);
            if (target.dir != from.dir) fs.tellDir(target.dir);
            fs.arrive(target.name, true);
        }

        /// SET_PROTECT and SET_DATE on (lock, name). The format keeps no
        /// comment and no owner, so those two are not known.
        fn setProperty(fs: *Fs, args: dos.PropertyArgs, action: dos.ActionCode) Error!void {
            if (action == .set_comment or action == .set_owner) return error.NotImplemented;
            try fs.writable();
            var object: Object = .{};
            try fs.locate(lockValue(args.lock), args.name orelse return error.InvalidName, &object);
            if (object.is_root) return error.WrongType;
            try fs.changing();
            const entry = try fs.dirs.entryForWrite(object.found.spot);
            const key = fs.keyAt(object.dir, object.found.index);
            defer if (key) |changed| fs.tell(changed);
            switch (action) {
                .set_protect => {
                    const attr = _fat.attributeOf(@truncate(ptrArg(args.value)), entry[fat.ent_attr]);
                    entry[fat.ent_attr] = attr;
                    if (key) |other| other.attr = attr;
                },
                else => {
                    const date: ?*const dos.DateStamp = @ptrFromInt(ptrArg(args.value));
                    const stamp = if (date) |into| _fat.stampOf(fs.ub, into.*) else fs.now();
                    dir_area.stamp(entry, stamp, false);
                },
            }
        }

        /// INFO and DISK_INFO: the volume in clusters, how many are in use.
        fn info(fs: *Fs, data: ?*dos.InfoData) Error!void {
            const into = data orelse return error.InvalidLock;
            const unused = try fs.table.freeClusters();
            into.* = .{
                .num_soft_errors = 0,
                .unit_number = 0,
                .disk_state = if (fs.media.writable()) dos.ID_VALIDATED else dos.ID_WRITE_PROTECTED,
                .num_blocks = fs.geo.cluster_count,
                .num_blocks_used = fs.geo.cluster_count - unused,
                .bytes_per_block = fs.geo.cluster_bytes,
                .disk_type = dos.ID_MSDOS_DISK,
                .volume_node = fs.volume_node,
                .in_use = if (fs.locks != null) -1 else 0,
            };
        }

        // --- packets --------------------------------------------------------------------

        /// The answer to one packet (all but STARTUP, which the process
        /// takes). What a packet changed is on the medium before it is
        /// answered - after END and FLUSH on the medium itself, past any
        /// cache the device keeps - and the volume is marked clean again
        /// if that leaves nothing half done.
        pub fn answer(fs: *Fs, pkt: *DosPacket) Answer {
            const result = fs.respond(pkt);
            const action = pkt.getAction();
            switch (action) {
                .create_dir,
                .delete_object,
                .rename_object,
                .rename_disk,
                .set_protect,
                .set_date,
                .set_file_size,
                .findoutput,
                .findupdate,
                .write,
                .end,
                .flush,
                => if (fs.mounted) {
                    // A packet that did its work is not answered as done
                    // if the work did not reach the medium.
                    const done = result.res1 != dos.DOSFALSE and result.res1 != -1;
                    fs.table.flush() catch |err| return if (done) no(err) else result;
                    if ((action == .end or action == .flush) and !fs.media.update()) {
                        return if (done) no(error.MediumFailed) else result;
                    }
                    fs.clearDirty();
                },
                else => {},
            }
            return result;
        }

        fn respond(fs: *Fs, pkt: *DosPacket) Answer {
            const raw = pkt.args.raw;
            switch (pkt.getAction()) {
                .locate_object => {
                    var object: Object = .{};
                    fs.locate(raw[0], @ptrFromInt(ptrArg(raw[1])), &object) catch |err| return no(err);
                    const key = fs.keyOf(&object) catch |err| return no(err);
                    const lock = fs.getLock(key, @truncate(raw[2])) catch |err| {
                        fs.letGo(key);
                        return no(err);
                    };
                    return .{ .res1 = @bitCast(@intFromPtr(lock)), .res2 = 0 };
                },
                .free_lock => {
                    const lock = fs.lockArg(raw[0]) catch |err| {
                        // A lock from a card that has gone is still freed.
                        if (err == error.InvalidLock and raw[0] != 0) {
                            const stale: *FatLock = @ptrFromInt(ptrArg(raw[0]));
                            if (fs.owns(stale)) {
                                fs.freeLock(stale);
                                return yes();
                            }
                        }
                        return no(err);
                    };
                    if (lock) |it| fs.freeLock(it);
                    return yes();
                },
                .copy_dir, .parent => {
                    const key = fs.keyArg(raw[0]) catch |err| return no(err);
                    return fs.lockParentOrSelf(key, pkt.getAction() == .parent);
                },
                .same_lock => {
                    const one = fs.keyArg(raw[0]) catch |err| return no(err);
                    const two = fs.keyArg(raw[1]) catch |err| return no(err);
                    return .{ .res1 = if (one == two) dos.DOSTRUE else dos.DOSFALSE, .res2 = 0 };
                },
                .create_dir => {
                    const lock = fs.create(raw[0], @ptrFromInt(ptrArg(raw[1])), true, dos.EXCLUSIVE_LOCK) catch |err| return no(err);
                    return .{ .res1 = @bitCast(@intFromPtr(lock)), .res2 = 0 };
                },
                .delete_object => {
                    fs.delete(raw[0], @ptrFromInt(ptrArg(raw[1]))) catch |err| return no(err);
                    return yes();
                },
                .findinput, .findoutput, .findupdate => {
                    fs.open(pkt.args.find, pkt.getAction()) catch |err| return no(err);
                    return yes();
                },
                .read => {
                    const count = fs.read(pkt.args.io) catch |err| return minusOne(err);
                    return .{ .res1 = @intCast(count), .res2 = 0 };
                },
                .write => {
                    const count = fs.write(pkt.args.io) catch |err| return minusOne(err);
                    return .{ .res1 = @intCast(count), .res2 = 0 };
                },
                .seek => {
                    pkt.args.seek.answer = fs.seek(pkt.args.seek) catch |err| return no(err);
                    return yes();
                },
                .lock_record => {
                    const lock = fs.fileOf(pkt.args.lock_record.fh) catch |err| return no(err);
                    const records = fs.records orelse return no(error.NoMemory);
                    return switch (records.lock(pkt, lock.key(), lock)) {
                        .granted => yes(),
                        .refused => |code| _fat.no(code),
                        .waiting => .{ .res1 = 0, .res2 = 0, .held = true },
                    };
                },
                .free_record => {
                    const lock = fs.fileOf(pkt.args.free_record.fh) catch |err| return no(err);
                    const records = fs.records orelse return _fat.no(dos.ERROR_RECORD_NOT_LOCKED);
                    if (!records.unlock(pkt, lock.key(), lock)) return _fat.no(dos.ERROR_RECORD_NOT_LOCKED);
                    return yes();
                },
                .end => {
                    fs.close(pkt.args.file) catch |err| {
                        // A file on a card that has gone is still closed:
                        // its lock is ours to free, whatever it is good for.
                        if (err == error.InvalidLock) if (pkt.args.file.fh) |fh| if (fh.key) |held| {
                            const stale: *FatLock = @ptrCast(@alignCast(held));
                            if (fs.owns(stale)) {
                                fs.freeLock(stale);
                                fh.key = null;
                                return yes();
                            }
                        };
                        return no(err);
                    };
                    return yes();
                },
                .examine_object, .examine_next => {
                    fs.examine(pkt.args.examine, pkt.getAction() == .examine_next) catch |err| return no(err);
                    return yes();
                },
                .examine_fh => {
                    fs.examineFile(pkt.args.examine_fh) catch |err| return no(err);
                    return yes();
                },
                .rename_object => {
                    fs.rename(pkt.args.rename) catch |err| return no(err);
                    return yes();
                },
                .rename_disk => {
                    const given: ?[*:0]const u8 = @ptrFromInt(ptrArg(raw[0]));
                    const name = given orelse return no(error.InvalidName);
                    var len: usize = 0;
                    while (name[len] != 0) len += 1;
                    fs.relabel(name[0..len]) catch |err| return no(err);
                    return yes();
                },
                .set_protect, .set_comment, .set_date, .set_owner => {
                    fs.setProperty(pkt.args.property, pkt.getAction()) catch |err| return no(err);
                    return yes();
                },
                .set_file_size => {
                    pkt.args.seek.answer = fs.setFileSize(pkt.args.seek) catch |err| return no(err);
                    return yes();
                },
                .parent_fh, .copy_dir_fh => {
                    const lock = fs.fileOf(pkt.args.file.fh) catch |err| return no(err);
                    return fs.lockParentOrSelf(lock.key(), pkt.getAction() == .parent_fh);
                },
                .fh_from_lock => {
                    fs.fhFromLock(pkt.args.fh_from_lock) catch |err| return no(err);
                    return yes();
                },
                .change_mode => {
                    fs.changeMode(pkt.args.change_mode) catch |err| return no(err);
                    return yes();
                },
                .info => {
                    _ = fs.lockArg(lockValue(pkt.args.info.lock)) catch |err| return no(err);
                    fs.info(pkt.args.info.info) catch |err| return no(err);
                    return yes();
                },
                .disk_info => {
                    fs.info(@ptrFromInt(ptrArg(raw[0]))) catch |err| return no(err);
                    return yes();
                },
                .flush => {
                    fs.syncKeys() catch |err| return no(err);
                    return yes();
                },
                .add_notify => {
                    const request: ?*notify.NotifyRequest = @ptrFromInt(ptrArg(raw[0]));
                    fs.addNotify(request orelse return no(error.NotFound)) catch |err| return no(err);
                    return yes();
                },
                .remove_notify => {
                    const request: ?*notify.NotifyRequest = @ptrFromInt(ptrArg(raw[0]));
                    if (request) |watched| fs.removeNotify(watched);
                    return yes();
                },
                .is_filesystem => return yes(),
                else => return .{ .res1 = dos.DOSFALSE, .res2 = dos.ERROR_ACTION_NOT_KNOWN },
            }
        }

        /// A shared lock on a key's object itself, or on the directory it
        /// is in; the root has no parent and answers 0.
        fn lockParentOrSelf(fs: *Fs, key: *Key, parent: bool) Answer {
            var target = key;
            if (parent) {
                if (key.is_root) return .{ .res1 = 0, .res2 = 0 };
                var object: Object = .{};
                fs.directoryObject(key.dir, &object) catch |err| return no(err);
                target = fs.keyOf(&object) catch |err| return no(err);
            }
            const lock = fs.getLock(target, dos.SHARED_LOCK) catch |err| {
                fs.letGo(target);
                return no(err);
            };
            return .{ .res1 = @bitCast(@intFromPtr(lock)), .res2 = 0 };
        }
    };
}
