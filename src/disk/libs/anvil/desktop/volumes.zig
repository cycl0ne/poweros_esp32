// SPDX-License-Identifier: MIT
//! The disks on the desktop: an icon for each mounted volume, coming and
//! going with the volumes.
//!
//! The dos list is read under its lock and only copied - the names and
//! the nodes - and the icons are made after it is let go, since reading
//! an icon asks the volume's handler, which may itself want the list. A
//! volume is known again by its node and its name together: a node
//! freed and made again for another disk has that disk's name, and a
//! volume renamed (Relabel) keeps its node and gets a new icon with its
//! new name.
//!
//! A volume's icon lies where its `Disk.info` says, unless it says
//! nothing or the desktop was started to clean up; then it goes in the
//! first free cell down the desktop's right edge.
//!
//! The desktop made another size - its screen put in another mode, or
//! moved to another monitor - keeps every icon on it with the edge it is
//! nearer (`keepEdges`): the disks down the right edge stay at that
//! edge, and what lies near the top left stays where it is.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const icon = sdk.icon;
const graphics = sdk.graphics;
const Rect = graphics.Rect;
const icons = @import("../icons/_icons.zig");
const Icon = icons.Icon;
const Desktop = @import("_desktop.zig").Desktop;
const leaveout = @import("leaveout.zig");

/// The most volumes shown.
pub const max_volumes = 32;

/// A mounted volume, as the list said.
pub const Seen = struct {
    node: *dos.DosList,
    name: [icons.label_max + 1]u8,
    len: u16,

    fn name_(seen: *const Seen) []const u8 {
        return seen.name[0..seen.len];
    }
};

/// The room the desktop keeps clear round its edges.
const margin = 8;

fn same(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| if (x != y) return false;
    return true;
}

/// The dos list read and the icons brought in line with it.
pub fn scan(d: *Desktop) void {
    const count = read(d);
    // A volume gone takes its left-out files with it, which may be any
    // icons of the list: the walk starts again after each.
    gone: while (true) {
        var it = d.volumes.iterator();
        while (it.next()) |node| {
            const ic: *Icon = @alignCast(@fieldParentPtr("node", node));
            if (ic.path != null or ic.app != null) continue;
            const still = for (d.seen[0..count]) |*seen| {
                if (ic.key == @as(*anyopaque, @ptrCast(seen.node)) and same(ic.name(), seen.name_())) break true;
            } else false;
            if (still) continue;
            var name: [icons.label_max]u8 = undefined;
            const length = ic.label_len;
            @memcpy(name[0..length], ic.name());
            remove(d, ic);
            leaveout.forgetVolume(d, name[0..length]);
            continue :gone;
        }
        break;
    }
    for (d.seen[0..count]) |*seen| {
        var shown = d.volumes.iterator();
        const has = while (shown.next()) |node| {
            const ic: *Icon = @alignCast(@fieldParentPtr("node", node));
            if (ic.key == @as(*anyopaque, @ptrCast(seen.node)) and same(ic.name(), seen.name_())) break true;
        } else false;
        if (!has) add(d, seen);
    }
}

/// The mounted volumes copied into `d.seen`; how many.
fn read(d: *Desktop) usize {
    const flags = dos.LDF_VOLUMES | dos.LDF_READ;
    const first = d.dl.LockDosList(flags) orelse return 0;
    defer d.dl.UnLockDosList(flags);
    var count: usize = 0;
    var node = first;
    while (d.dl.NextDosEntry(node, dos.LDF_VOLUMES)) |entry| : (node = entry) {
        // A volume whose disk has gone stays on the list while locks point
        // at it, with no handler behind it: not shown.
        if (entry.task == null) continue;
        if (count == max_volumes) break;
        const seen = &d.seen[count];
        var length: usize = 0;
        while (entry.name[length] != 0 and length < icons.label_max) : (length += 1) seen.name[length] = entry.name[length];
        seen.len = @intCast(length);
        seen.node = entry;
        count += 1;
    }
    return count;
}

/// An icon for a volume: its `Disk.info`, or the default disk icon,
/// placed and shown.
fn add(d: *Desktop, seen: *const Seen) void {
    var path: [icons.label_max + 2:0]u8 = @splat(0);
    @memcpy(path[0..seen.len], seen.name_());
    path[seen.len] = ':';
    const object = d.icon_base.GetDiskObjectNew(&path) orelse return;
    const ic = icons.make(d.sys, d.icon_base, object, seen.name_(), &d.look) orelse {
        d.icon_base.FreeDiskObject(object);
        return;
    };
    ic.key = seen.node;
    ic.measure(d.gb, d.measure_rp.?, &d.look);
    if (!d.clean_up and object.current_x != icon.NO_ICON_POSITION and object.current_y != icon.NO_ICON_POSITION) {
        ic.x = object.current_x;
        ic.y = object.current_y;
        ic.placed_by_file = true;
    } else {
        place(d, ic);
    }
    putOn(d, ic);
    leaveout.readVolume(d, seen.name_());
}

/// A new icon, placed, put on the ground and shown there.
pub fn putOn(d: *Desktop, ic: *Icon) void {
    d.change();
    d.sys.AddTail(&d.volumes, &ic.node);
    d.changed();
    d.drawArea(ic.reach(&d.look));
}

/// An icon put in the first cell down the right edge that no other icon
/// overlaps.
pub fn place(d: *Desktop, ic: *Icon) void {
    var taken: [max_volumes]Rect = undefined;
    var count: usize = 0;
    var it = d.volumes.iterator();
    while (it.next()) |node| {
        const other: *Icon = @alignCast(@fieldParentPtr("node", node));
        if (count == taken.len) break;
        taken[count] = other.box(&d.look);
        count += 1;
    }
    const area = Rect{ .min_x = margin, .min_y = margin, .max_x = d.width - margin, .max_y = d.height - margin };
    const at = icons.place.firstFree(area, d.look.cell, taken[0..count], .columns_from_right);
    ic.putInCell(&d.look, at.x, at.y);
}

/// The desktop's icons kept with its edges when its window took another
/// size, `old_width` by `old_height` before: an icon nearer the right
/// edge than the left keeps its distance from the right edge, one nearer
/// the bottom its distance from the bottom, and the others stay where
/// they are. One the desktop shrank under is moved in until all of it
/// is on the desktop, as far as it fits. Whether any moved. Where they
/// lie is no place Snapshot would keep: it follows the desktop's size.
pub fn keepEdges(d: *Desktop, old_width: i32, old_height: i32) bool {
    if (d.width == old_width and d.height == old_height) return false;
    var moved = false;
    d.change();
    var it = d.volumes.iterator();
    while (it.next()) |node| {
        if (keepWithEdges(@alignCast(@fieldParentPtr("node", node)), &d.look, old_width, old_height, d.width, d.height)) moved = true;
    }
    d.changed();
    return moved;
}

/// One icon of `keepEdges`, on a ground `old_width` by `old_height` that
/// is `new_width` by `new_height` now. Whether it moved.
pub fn keepWithEdges(ic: *Icon, look: *const icons.Look, old_width: i32, old_height: i32, new_width: i32, new_height: i32) bool {
    const was = icons.Origin{ .x = ic.x, .y = ic.y };
    if (2 * ic.x + ic.width() > old_width) ic.x += new_width - old_width;
    if (2 * ic.y + ic.height() > old_height) ic.y += new_height - old_height;
    const whole = ic.box(look);
    if (whole.max_x > new_width) ic.x -= @min(whole.max_x - new_width, @max(whole.min_x, 0));
    if (whole.max_y > new_height) ic.y -= @min(whole.max_y - new_height, @max(whole.min_y, 0));
    return ic.x != was.x or ic.y != was.y;
}

/// An icon moved on the desktop put in the free cell nearest where it was
/// let go, of the grid down the right edge `place` puts disks on: Snap
/// to Grid.
pub fn snap(d: *Desktop, ic: *Icon) void {
    var taken: [max_volumes]Rect = undefined;
    var count: usize = 0;
    var it = d.volumes.iterator();
    while (it.next()) |node| {
        const other: *Icon = @alignCast(@fieldParentPtr("node", node));
        if (other == ic or count == taken.len) continue;
        taken[count] = other.box(&d.look);
        count += 1;
    }
    const area = Rect{ .min_x = margin, .min_y = margin, .max_x = d.width - margin, .max_y = d.height - margin };
    const at = icons.place.nearestFree(area, d.look.cell, taken[0..count], ic.cellOrigin(&d.look), .columns_from_right);
    ic.putInCell(&d.look, at.x, at.y);
}

/// An icon taken off the desktop: the ground painted where it was, and
/// what else lay there drawn again.
pub fn remove(d: *Desktop, ic: *Icon) void {
    d.change();
    d.sys.Remove(&ic.node);
    d.changed();
    const was = ic.reach(&d.look);
    icons.free(d.sys, d.icon_base, ic);
    d.drawArea(was);
}

/// Every volume's icon let go of, nothing drawn: before the desktop
/// makes them anew, or as it ends. Taken off the ground first, and freed
/// once the hook can no longer be reading them.
pub fn forgetAll(d: *Desktop) void {
    var gone: exec.List = .{};
    gone.init(.unknown);
    d.change();
    while (d.sys.RemHead(&d.volumes)) |node| d.sys.AddTail(&gone, node);
    d.changed();
    while (d.sys.RemHead(&gone)) |node| icons.free(d.sys, d.icon_base, @alignCast(@fieldParentPtr("node", node)));
}
