// SPDX-License-Identifier: MIT
//! What the two file systems in this handler share: the medium they work
//! over, the errors a caller is given, and the three conversions that sit
//! between what is on the medium and what dos expects.
//!
//! **The area.** `fat-handler` serves one device node and reads whichever
//! volume is on it. The two formats are separate bodies of code -
//! `fat32/` and `exfat/` - because they share a name and very little
//! else: different directory entries, a bitmap instead of a table scan
//! for free space, an up-case table on the medium instead of fixed case
//! rules, and a flag that lets a file have no chain at all. What they do
//! share is everything below them, and that is here and in `cache.zig`.
//!
//! **The medium** is duck-typed, as the other handler's is, so both file
//! systems are tested on the host against `testmedia.zig` and given
//! sdcard.device on the machine. It is the drive's area, not the device:
//! block 0 is the area's first, and `blocks` how many it has. It must
//! offer
//!
//!     blockSize() u32          blocks() u64
//!     read(lba: u64, count: u32, into: []u8) bool
//!     write(lba: u64, count: u32, from: []const u8) bool
//!     writable() bool          present() bool      changeNum() u32
//!     partitioned() bool
//!     alloc(u32) ?[]u8         free([]u8)          now() DateStamp
//!
//! `partitioned` is what the drive's DosType says the area holds: a
//! partition table (`MSH`), or the volume itself (`MSD`). There is no
//! `erase`: a card needs none. There is no `bytes`: a card cannot be read
//! as memory.
//!
//! **Two of the three conversions invert, in opposite senses**, which is
//! the kind of thing that is wrong for months before anyone notices. See
//! `protectionOf` and `dateOf`.
//!
//! **Names are UTF-8 in dos and UTF-16 on the medium** - a FAT32 long
//! name, an exFAT name and label - or bytes of code page 437, which is
//! what a PC writes a short name and a FAT32 label in. `unitsOf` makes a
//! name from dos UTF-16, `utf8Of` makes a stored one UTF-8, and `oemText`
//! reads code page 437.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const fat = dos.fat;
const UtilityBase = sdk.interface.utility.UtilityBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const ClockData = sdk.utility.ClockData;
const utf8 = sdk.utility.utf8;

/// What a packet is answered with.
pub const Answer = struct {
    /// Pointer-wide: a lock goes back in it.
    res1: isize,
    res2: i32,
    /// Kept to be answered later - a record lock that waits - and not
    /// answered now.
    held: bool = false,
};

pub fn yes() Answer {
    return .{ .res1 = dos.DOSTRUE, .res2 = 0 };
}

/// The volume a change of medium let go of last, as a body remembers it:
/// a card that comes back with its serial number is that volume, and the
/// dirty mark on it is this handler's if `dirty` says so.
pub const Parted = struct {
    serial: u32,
    dirty: bool,
};

/// How many clusters `size` bytes take, in clusters of `cluster_bytes`.
pub fn clustersFor(size: u64, cluster_bytes: u64) u64 {
    return (size + cluster_bytes - 1) / cluster_bytes;
}

pub fn no(code: i32) Answer {
    return .{ .res1 = dos.DOSFALSE, .res2 = code };
}

pub const Error = error{
    NotFound,
    WrongType,
    InvalidName,
    InUse,
    Exists,
    NotEmpty,
    DeleteProtected,
    WriteProtected,
    NoMemory,
    DiskFull,
    SeekError,
    InvalidLock,
    NoMoreEntries,
    NotImplemented,
    /// The medium said no, or what is on it does not make sense.
    MediumFailed,
    /// A format asked for that the area cannot have: too small for it,
    /// too large, or no format at all.
    Unsuitable,
};

/// The dos error a file system error answers with.
pub fn codeOf(e: Error) i32 {
    return switch (e) {
        error.NotFound => dos.ERROR_OBJECT_NOT_FOUND,
        error.WrongType => dos.ERROR_OBJECT_WRONG_TYPE,
        error.InvalidName => dos.ERROR_INVALID_COMPONENT_NAME,
        error.InUse => dos.ERROR_OBJECT_IN_USE,
        error.Exists => dos.ERROR_OBJECT_EXISTS,
        error.NotEmpty => dos.ERROR_DIRECTORY_NOT_EMPTY,
        error.DeleteProtected => dos.ERROR_DELETE_PROTECTED,
        error.WriteProtected => dos.ERROR_DISK_WRITE_PROTECTED,
        error.NoMemory => dos.ERROR_NO_FREE_STORE,
        error.DiskFull => dos.ERROR_DISK_FULL,
        error.SeekError => dos.ERROR_SEEK_ERROR,
        error.InvalidLock => dos.ERROR_INVALID_LOCK,
        error.NoMoreEntries => dos.ERROR_NO_MORE_ENTRIES,
        error.NotImplemented => dos.ERROR_ACTION_NOT_KNOWN,
        error.MediumFailed => dos.ERROR_NOT_A_DOS_DISK,
        error.Unsuitable => dos.ERROR_INVALID_ARGUMENT,
    };
}

// --- finding the volume --------------------------------------------------------

/// Where a medium's volume starts, and which format it is.
pub const Volume = struct { first: u64, format: fat.Format };

/// The volume where the drive's DosType says it is: the area itself, or,
/// when the area is `partitioned`, the first partition of the table in
/// its first block that is of a type worth mounting and whose first block
/// is a boot sector of either format. Nothing is guessed: an area said to
/// be a volume that holds a table, or one said to hold a table that is a
/// volume, is not a volume. `sector` is one block of scratch; the medium
/// is duck-typed as the file systems' is.
pub fn findVolume(media: anytype, sector: []u8) Error!Volume {
    if (!media.read(0, 1, sector)) return error.MediumFailed;
    if (!media.partitioned()) return switch (fat.formatOf(sector)) {
        .unknown => error.MediumFailed,
        else => |format| .{ .first = 0, .format = format },
    };
    if (!fat.signed(sector)) return error.MediumFailed;
    var partitions: [fat.partition_count]fat.Partition = undefined;
    for (&partitions, 0..) |*partition, which| partition.* = fat.partitionOf(sector, which);
    for (partitions) |partition| {
        if (!partition.real() or !fat.mountable(partition.kind)) continue;
        if (!media.read(partition.first, 1, sector)) return error.MediumFailed;
        switch (fat.formatOf(sector)) {
            .unknown => {},
            else => |format| return .{ .first = partition.first, .format = format },
        }
    }
    return error.MediumFailed;
}

/// The partition table a format writes in an area's first block: one
/// partition of type `kind` from block `first`, `count` blocks long, and
/// the other three entries empty. The disk's signature, which a PC tells
/// its disks apart by, is `signature`. `block` is one block of scratch,
/// which is written whole. Its start and end are given as cylinder, head
/// and sector too, for a reader that still goes by them; past what those
/// can hold they are the marks that say so.
pub fn writeTable(media: anytype, first: u32, count: u32, kind: u8, signature: u32, block: []u8) Error!void {
    @memset(block, 0);
    fat.putU32(block, disk_signature_at, signature);
    const at = fat.partition_table_at;
    putChs(block[at + 1 ..][0..3], first);
    block[at + 4] = kind;
    putChs(block[at + 5 ..][0..3], first + count - 1);
    fat.putU32(block, at + 8, first);
    fat.putU32(block, at + 12, count);
    fat.putU16(block, fat.signature_at, fat.signature);
    if (!media.write(0, 1, block)) return error.MediumFailed;
}

/// Where a partition table keeps its disk's signature.
const disk_signature_at: usize = 440;

/// The heads and the sectors in a track that cylinder, head and sector
/// are counted in, and the most cylinders the three bytes can hold.
const chs_heads: u32 = 255;
const chs_sectors: u32 = 63;
const chs_cylinders: u32 = 1024;

/// A block's number as cylinder, head and sector, in the three bytes a
/// partition entry keeps them in: the head, then the sector with the
/// cylinder's two high bits above it, then the cylinder's low eight. A
/// block past the last cylinder is the last there is.
fn putChs(into: *[3]u8, block: u32) void {
    var cylinder = block / (chs_heads * chs_sectors);
    var head = (block / chs_sectors) % chs_heads;
    var sector = block % chs_sectors + 1;
    if (cylinder >= chs_cylinders) {
        cylinder = chs_cylinders - 1;
        head = chs_heads - 1;
        sector = chs_sectors;
    }
    into[0] = @intCast(head);
    into[1] = @intCast(sector | ((cylinder >> 2) & 0xC0));
    into[2] = @truncate(cylinder);
}

/// A name as a FAT volume label: eleven characters in upper case with
/// spaces after them, which is what a PC reads. A name of more than
/// eleven, or with a character a label cannot hold, is refused.
pub fn shortLabel(name: []const u8) Error![fat.bpb_volume_label_bytes]u8 {
    if (name.len == 0 or name.len > fat.bpb_volume_label_bytes or !dos.volumename.valid(name)) return error.InvalidName;
    var short: [fat.bpb_volume_label_bytes]u8 = @splat(' ');
    for (name, 0..) |char, at| {
        switch (char) {
            '"', '*', '+', ',', '.', ';', '<', '=', '>', '?', '[', '\\', ']', '|' => return error.InvalidName,
            else => {},
        }
        if (char > 0x7E) return error.InvalidName;
        short[at] = upper(char);
    }
    return short;
}

// --- the attribute byte ------------------------------------------------------

/// The attribute bits a directory entry carries. Both formats use the
/// same byte for the first six, which is the one thing about their
/// directory entries that is alike.
pub const ATTR_READ_ONLY: u8 = 1 << 0;
pub const ATTR_HIDDEN: u8 = 1 << 1;
pub const ATTR_SYSTEM: u8 = 1 << 2;
pub const ATTR_VOLUME_LABEL: u8 = 1 << 3;
pub const ATTR_DIRECTORY: u8 = 1 << 4;
pub const ATTR_ARCHIVE: u8 = 1 << 5;
/// An entry with all four of the first bits set is not a file at all: it
/// is one piece of a long name. Every scan must know this, because such
/// an entry would otherwise read as a volume label.
pub const ATTR_LONG_NAME: u8 = ATTR_READ_ONLY | ATTR_HIDDEN | ATTR_SYSTEM | ATTR_VOLUME_LABEL;

/// The protection bits for an attribute byte.
///
/// **Two inversions meet here, in opposite directions.**
///
/// The first: a protection bit that is *set* means the operation is
/// *denied*, so a read-only file comes back with write and delete set.
/// Read and execute are never set, because nothing in the attribute byte
/// forbids either.
///
/// The second: the archive bits mean opposite things. The attribute bit
/// means "this file is waiting to be archived"; the protection bit means
/// "this file has been archived". So the protection bit starts set and is
/// cleared when the attribute bit is present.
pub fn protectionOf(attr: u8) u32 {
    var bits: u32 = dos.FIBF_ARCHIVE;
    if (attr & ATTR_READ_ONLY != 0) bits |= dos.FIBF_WRITE | dos.FIBF_DELETE;
    if (attr & ATTR_ARCHIVE != 0) bits &= ~dos.FIBF_ARCHIVE;
    return bits;
}

/// The attribute byte for a set of protection bits, keeping everything in
/// `was` that the protection bits say nothing about - hidden, system, and
/// whether the entry is a directory. Writing a whole fresh byte here is
/// what loses a file's hidden bit the first time anything touches it.
pub fn attributeOf(bits: u32, was: u8) u8 {
    var attr = was;
    if (bits & (dos.FIBF_WRITE | dos.FIBF_DELETE) != 0) {
        attr |= ATTR_READ_ONLY;
    } else {
        attr &= ~ATTR_READ_ONLY;
    }
    if (bits & dos.FIBF_ARCHIVE != 0) {
        attr &= ~ATTR_ARCHIVE;
    } else {
        attr |= ATTR_ARCHIVE;
    }
    return attr;
}

// --- the date ----------------------------------------------------------------

/// Ticks in a second, as a DateStamp counts them.
pub const ticks_per_second: u32 = 50;
/// Seconds in a day, which is what utility.library's calendar counts in.
pub const secs_per_day: u32 = 24 * 60 * 60;

/// The day number of 1 January 1980, where a date on this medium starts
/// counting: two years of 365 days after the day a DateStamp counts
/// from. It is what a stamp that is not a date comes back as.
pub const dos_epoch_days: i32 = 365 * 2;

/// The first and last years a date on the medium can hold: the field is
/// seven bits counted from 1980.
pub const year_first: u32 = 1980;
pub const year_last: u32 = year_first + 127;

/// The date and time words a medium stores, unpacked.
pub const Stamp = struct {
    time: u16,
    date: u16,
};

/// A DateStamp for the date and time words on the medium.
///
/// Both words are handed to the calendar at once, because one entry's
/// date and time are one moment and `ClockData` holds both.
///
/// **A stamp of all zeroes is not a date.** A great many tools write one
/// when they have no clock, and it unpacks to month 0 and day 0.
/// `CheckDate` converts a date there and back and compares, so it
/// answers 0 for that one and for the 31st of February alike, and the
/// moment comes back as the start of 1980 rather than as arithmetic on
/// nonsense.
pub fn dateOf(ub: *UtilityBase, stamp: Stamp) dos.DateStamp {
    // Clamped before the calendar sees them: they come off a medium, and
    // an hour of 30 would otherwise be refused along with the date. Each
    // one is bound to a u32 of its own rather than clamped where it is
    // used, because @min answers the narrowest type that holds its
    // result and the arithmetic after it would not fit.
    const two_seconds: u32 = @min(@as(u32, stamp.time & 0x1F), 29);
    const minutes: u32 = @min(@as(u32, (stamp.time >> 5) & 0x3F), 59);
    const hours: u32 = @min(@as(u32, (stamp.time >> 11) & 0x1F), 23);
    const clock: ClockData = .{
        .sec = @intCast(two_seconds * 2),
        .min = @intCast(minutes),
        .hour = @intCast(hours),
        .mday = @intCast(stamp.date & 0x1F),
        .month = @intCast((stamp.date >> 5) & 0x0F),
        .year = @intCast(year_first + ((stamp.date >> 9) & 0x7F)),
    };
    // The count starts in 1978 and this medium's dates start in 1980, so
    // nothing real here ever comes to 0 seconds: a 0 is a refusal.
    const seconds = ub.CheckDate(&clock);
    if (seconds == 0) return .{ .days = dos_epoch_days, .minute = 0, .tick = 0 };
    return .{
        .days = @intCast(seconds / secs_per_day),
        .minute = @intCast(seconds % secs_per_day / 60),
        .tick = @intCast(seconds % 60 * ticks_per_second),
    };
}

/// The date and time words for a DateStamp. A moment the medium cannot
/// hold - before 1980, or past the 127 years its seven bits reach - is
/// clamped rather than wrapped, because a wrapped year reads as a real
/// date and a clamped one reads as a wrong one.
pub fn stampOf(ub: *UtilityBase, when: dos.DateStamp) Stamp {
    const days: u32 = @intCast(@max(when.days, 0));
    const minute: u32 = @intCast(@max(@min(when.minute, 24 * 60 - 1), 0));
    const tick: u32 = @intCast(@max(when.tick, 0));
    // Past this the seconds do not fit in the 32 bits the calendar takes,
    // and the year is far past what the medium holds anyway.
    if (days > 0xFFFF_FFFF / secs_per_day) return lastStamp();

    var clock: ClockData = .{};
    ub.Amiga2Date(days * secs_per_day + minute * 60 + tick / ticks_per_second, &clock);
    if (clock.year < year_first) return firstStamp();
    if (clock.year > year_last) return lastStamp();
    return .{
        .time = @intCast((@as(u32, clock.hour) << 11) | (@as(u32, clock.min) << 5) | (clock.sec / 2)),
        .date = @intCast(((@as(u32, clock.year) - year_first) << 9) | (@as(u32, clock.month) << 5) | clock.mday),
    };
}

/// The earliest moment the medium holds: the start of 1980.
pub fn firstStamp() Stamp {
    return .{ .time = 0, .date = (1 << 5) | 1 };
}

/// The latest: the end of the last year its seven bits reach.
pub fn lastStamp() Stamp {
    return .{
        .time = (23 << 11) | (59 << 5) | 29,
        .date = (127 << 9) | (12 << 5) | 31,
    };
}

// --- names -------------------------------------------------------------------

/// The longest name a FileInfoBlock holds, its NUL aside, in bytes of
/// UTF-8 - dos's limit. A stored name of up to as many UTF-16 units can
/// take up to three times as many bytes, so a name that does not fit is
/// given as something shorter: its short name on FAT32, a stand-in on
/// exFAT.
pub const fib_name_max: usize = dos.name_max;

/// Whether two names are the same name: compared without regard to case,
/// a character at a time by Unicode's simple folding - the compare every
/// file system and utility.library's `Stricmp` make (unicode.library's
/// `CompareFolded`), so a name is cased here exactly as everywhere else.
pub fn same(unicode_base: *UnicodeBase, one: []const u8, other: []const u8) bool {
    return unicode_base.CompareFolded(one.ptr, one.len, other.ptr, other.len) == 0;
}

/// Whether a watch's request is for this volume: the volume part of its
/// name is the volume's or the device's, or there is none. A watch named
/// on another card's volume waits for that card.
pub fn watchedHere(unicode_base: *UnicodeBase, request: *const dos.notify.NotifyRequest, volume: []const u8, device: []const u8) bool {
    const named = dos.notify.Watchers.volumeOf(request);
    return named.len == 0 or same(unicode_base, named, volume) or same(unicode_base, named, device);
}

/// Whether a path's last part is `name`, case aside; "" stands for any.
pub fn endsIn(unicode_base: *UnicodeBase, path: []const u8, name: []const u8) bool {
    if (name.len == 0) return true;
    var end = path.len;
    while (end > 0 and path[end - 1] == '/') end -= 1;
    var start = end;
    while (start > 0 and path[start - 1] != '/') start -= 1;
    return same(unicode_base, path[start..end], name);
}

/// Whether a name may be given to a new entry at all: UTF-8, a length
/// both formats hold, no control characters, none of the
/// characters a PC reserves, and not ending in a dot or a space - a PC
/// drops those, and the file would then have a name nothing here can
/// find. All of these are ASCII, so the bytes are checked as they are.
pub fn validLong(name: []const u8) Error!void {
    if (name.len == 0 or name.len > fat.name_max or !utf8.valid(name)) return error.InvalidName;
    // "." and "..": the entries every FAT32 directory but the root starts
    // with, and names nothing may take on either format.
    if (name[0] == '.' and (name.len == 1 or (name.len == 2 and name[1] == '.'))) return error.InvalidName;
    for (name) |char| switch (char) {
        0...0x1F, 0x7F, '"', '*', '/', ':', '<', '>', '?', '\\', '|' => return error.InvalidName,
        else => {},
    };
    const last = name[name.len - 1];
    if (last == '.' or last == ' ') return error.InvalidName;
}

/// A name stored as UTF-16 units, in UTF-8 - or null if it is empty, has
/// a surrogate that is not one of a pair, or is longer than `into`. It
/// ends at the first 0 unit, if there is one.
pub fn utf8Of(units: []const u16, into: []u8) ?[]const u8 {
    var len: usize = 0;
    var at: usize = 0;
    while (at < units.len and units[at] != 0) {
        var char: u32 = units[at];
        at += 1;
        if (char >= 0xDC00 and char <= 0xDFFF) return null;
        if (char >= 0xD800 and char <= 0xDBFF) {
            if (at == units.len or units[at] < 0xDC00 or units[at] > 0xDFFF) return null;
            char = 0x10000 + ((char - 0xD800) << 10) + (units[at] - 0xDC00);
            at += 1;
        }
        var bytes: [4]u8 = undefined;
        const taken = utf8.encode(char, &bytes);
        if (len + taken > into.len) return null;
        @memcpy(into[len..][0..taken], bytes[0..taken]);
        len += taken;
    }
    if (len == 0) return null;
    return into[0..len];
}

/// A name from dos as UTF-16: its characters as text reads them (UTF-8,
/// a byte that is no UTF-8 as U+FFFD), a character past U+FFFF as its
/// surrogate pair. Never more units than the name has bytes.
pub fn unitsOf(name: []const u8, into: *[fat.name_max]u16) []const u16 {
    var at: usize = 0;
    var len: usize = 0;
    while (at < name.len and len < into.len) {
        const char = utf8.next(name, &at);
        if (char > 0xFFFF and len + 1 < into.len) {
            const above = char - 0x10000;
            into[len] = @intCast(0xD800 + (above >> 10));
            into[len + 1] = @intCast(0xDC00 + (above & 0x3FF));
            len += 2;
        } else {
            into[len] = if (char > 0xFFFF) 0xFFFD else @intCast(char);
            len += 1;
        }
    }
    return into[0..len];
}

/// The characters of code page 437's upper half, 0x80 to 0xFF: what a PC
/// writes a short name's and a FAT32 label's bytes past ASCII in.
const oem_upper = [128]u16{
    0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
    0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
    0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
    0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192,
    0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
    0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
    0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
    0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
    0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
    0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
    0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
    0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
    0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4,
    0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229,
    0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248,
    0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0,
};

/// A byte of code page 437 as its character.
pub fn oemChar(byte: u8) u32 {
    return if (byte < 0x80) byte else oem_upper[byte - 0x80];
}

/// Bytes of code page 437 in UTF-8, into `into`, which has room for three
/// bytes each.
pub fn oemText(bytes: []const u8, into: []u8) []const u8 {
    var len: usize = 0;
    for (bytes) |byte| {
        var one: [4]u8 = undefined;
        const taken = utf8.encode(oemChar(byte), &one);
        @memcpy(into[len..][0..taken], one[0..taken]);
        len += taken;
    }
    return into[0..len];
}

/// The byte that marks a directory entry as erased.
pub const entry_erased: u8 = 0xE5;
/// The byte that marks the end of a directory: nothing past it is in use.
pub const entry_end: u8 = 0x00;
/// What a name whose first character really is `entry_erased` is stored
/// as, so that it is not read as an erased entry.
pub const entry_escaped: u8 = 0x05;

/// The first byte of a stored name, as it should be read: the escape put
/// back.
pub fn firstStored(byte: u8) u8 {
    return if (byte == entry_escaped) entry_erased else byte;
}

/// The first byte of a name, as it should be stored: a name that really
/// begins with the erase marker is escaped, or the entry would read as a
/// deleted one and the file would vanish.
pub fn firstToStore(byte: u8) u8 {
    return if (byte == entry_erased) entry_escaped else byte;
}

/// A character of a short name upper-cased, for the case rules of a name:
/// ASCII's letters, the only ones a short name's case flags cover.
pub fn upper(char: u8) u8 {
    return if (char >= 'a' and char <= 'z') char - ('a' - 'A') else char;
}

/// A character of a short name lower-cased, as its case flags ask.
pub fn lower(char: u8) u8 {
    return if (char >= 'A' and char <= 'Z') char + ('a' - 'A') else char;
}
