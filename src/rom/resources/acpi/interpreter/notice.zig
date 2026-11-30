// SPDX-License-Identifier: MPL-2.0
//! The notifications the bytecode sends with Notify: the last
//! MOST_NOTICES of them kept in the base, each the device, processor or
//! thermal zone it is about, held, and its value, numbered as they are
//! sent. Whoever asked to be told of one is signalled as it is sent
//! (`notify/_notify.zig`). The start sends one of its own as it ends,
//! about the root (ACPI_NOTIFY_STARTED).
//!
//! **A reader keeps its own place**: the number of the next notification
//! it takes. Reading takes nothing away - every reader sees every
//! notification, each at its own pace -, and the oldest is written over
//! as the next is sent, so a reader that falls more than MOST_NOTICES
//! behind is told how many it missed.

const sdk = @import("sdk");
const exec = sdk.exec;
const base = @import("../acpi_base.zig");
const AcpiBase = base.AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("_interpreter.zig");
const Run = interpreter.Run;
const Place = interpreter.Place;
const Error = interpreter.Error;
const _notify = @import("../notify/_notify.zig");

/// A notification read: what it is about, its value, and how many before
/// it the reader missed.
pub const Notice = struct {
    node: *Node,
    value: u32,
    missed: u32 = 0,
};

/// Notify: `value` about what `place` names, kept, and whoever asked to
/// be told of it signalled.
pub fn queue(run: *Run, place: Place, value: u64) Error!void {
    const node: *Node = switch (place) {
        .node => |node| namespace.target(node),
        .reference => |held| switch (held.value.reference) {
            .node => |node| namespace.target(node),
            else => return error.Type,
        },
        else => return error.Type,
    };
    switch (node.kind()) {
        .device, .processor, .thermal_zone => {},
        else => return error.Type,
    }
    const ab = run.ab;
    var text: [namespace.PATH_ROOM]u8 = undefined;
    _ = namespace.pathOf(node, &text);
    machine.log(ab, exec.LOG_DEBUG, "Notify (%s, 0x%lx)\n", .{ @as([*:0]const u8, @ptrCast(&text)), value });
    keep(ab, node, @truncate(value));
}

/// `value` about `node` kept, written over the oldest, and whoever asked
/// to be told of it signalled: Notify's work, and the start's word that it
/// is done. Under the namespace's lock, held for itself.
pub fn keep(ab: *AcpiBase, node: *Node, value: u32) void {
    const notices = &ab.notices;
    const at = notices.sent % base.MOST_NOTICES;
    if (notices.nodes[at]) |old| namespace.unhold(ab, old);
    notices.nodes[at] = namespace.hold(node);
    notices.values[at] = value;
    notices.sent +%= 1;
    _notify.tell(ab, node);
}

/// The next notification after `place` that is about `about` - any where
/// it is null -, `place` moved past it; null where none is, with `place`
/// at the end. Under the namespace's lock, shared will do.
pub fn next(ab: *AcpiBase, place: *u32, about: ?*Node) ?Notice {
    const notices = &ab.notices;
    var missed: u32 = 0;
    if (notices.sent -% place.* > base.MOST_NOTICES) {
        missed = notices.sent -% place.* - base.MOST_NOTICES;
        place.* = notices.sent -% base.MOST_NOTICES;
    }
    while (place.* != notices.sent) {
        const at = place.* % base.MOST_NOTICES;
        place.* +%= 1;
        const node = notices.nodes[at] orelse continue;
        if (about) |wanted| {
            if (node != wanted) continue;
        }
        return .{ .node = node, .value = notices.values[at], .missed = missed };
    }
    return null;
}

/// Every notification kept let go of.
pub fn forget(ab: *AcpiBase) void {
    for (&ab.notices.nodes) |*kept| {
        const node = kept.* orelse continue;
        namespace.unhold(ab, node);
        kept.* = null;
    }
}
