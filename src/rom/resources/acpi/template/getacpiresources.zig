// SPDX-License-Identifier: MPL-2.0
//! GetAcpiResources: what a device uses, read from its resource template
//! - the template found (the device's `_CRS`, or the name given), its
//! method run under the namespace's lock, and its descriptors decoded
//! into one block (decode.zig).

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const machine = @import("../machine/_machine.zig");
const decode = @import("decode.zig");

/// The resources of `node`'s template, decoded.
///
/// SYNOPSIS:
/// ```zig
/// fn GetAcpiResources(ab: *AcpiBase, node: ?*acpi.AcpiNode, err: ?*u32) ?*acpi.AcpiResources
/// ```
///
/// SINCE: 1.2. LVO -12.
///
/// INPUTS:
/// - `node` - a device, a processor or a thermal zone, whose `_CRS` is
///   read; or the name of a template itself - a `_PRS`, an `_AEI`, a
///   name that holds a buffer, a method that answers one. Null is taken
///   as a node without a template.
/// - `err` - where the reason goes when the answer is null (ACPIERR_*),
///   and ACPIERR_OK when it is not; null where the caller does not ask.
///
/// RESULT:
/// The resources, `count` of them at `items` in the template's order;
/// null where there are none to read: no template (ACPIERR_NO_TEMPLATE),
/// a method that ended with an error (ACPIERR_FAILED), bytes that are no
/// template (ACPIERR_BROKEN), no memory (ACPIERR_NO_MEMORY). A template
/// with nothing but its end tag answers no resources, not null.
///
/// BEHAVIOR:
/// A method is run with no arguments, as often as the call is made: a
/// device's `_CRS` answers what it uses now, which its `_SRS` or the
/// firmware's own state may change. Each descriptor becomes one entry
/// (`AcpiResource`), of the kind that says what it is rather than which
/// descriptor it was: a fixed 32-bit memory range and a QWord memory
/// space are both ACPI_RES_MEMORY, an IRQ and an extended interrupt both
/// ACPI_RES_INTERRUPT; `descriptor` keeps which it was. The start and the
/// end of dependent functions in a `_PRS` are entries too
/// (ACPI_RES_CHOICE, ACPI_RES_CHOICES_END). A descriptor of a kind not
/// known is kept as ACPI_RES_UNKNOWN with its bytes; one of a known kind
/// that goes past the template, or whose length is not that kind's, ends
/// the call with ACPIERR_BROKEN, and the log says where. Bytes after the
/// end tag are not read; its checksum is not checked.
///
/// CONTEXT:
/// - Waits: yes: for the namespace, and for as long as the firmware's
///   method takes - it may sleep, wait for a mutex, or reach hardware.
/// - Interrupts: no.
/// - Locks: takes the namespace for itself while the method runs, given
///   up while the method sleeps.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the caller's until FreeAcpiResources gives it back: the
/// entries, and every array and name they point at, are in it, and none
/// of it changes.
///
/// NOTES:
/// The numbers of an IRQ descriptor are the ISA bus's (ACPI_RESF_ISA);
/// those of an extended interrupt are global system interrupts. The
/// MADT's interrupt source overrides, which may move an ISA interrupt to
/// another GSI and change its trigger and polarity, are not applied.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FreeAcpiResources`, `FindAcpiNode`, `NextAcpiDevice`
///
/// EXAMPLES:
/// ```zig
/// const hpet = ab.NextAcpiDevice(null, "PNP0103") orelse return;
/// var err: u32 = acpi.ACPIERR_OK;
/// const resources = ab.GetAcpiResources(hpet, &err) orelse return;
/// defer ab.FreeAcpiResources(resources);
/// var base: u64 = 0;
/// for (resources.items[0..resources.count]) |resource| {
///     if (resource.kind == acpi.ACPI_RES_MEMORY) base = resource.data.range.minimum;
/// }
/// ```
pub fn GetAcpiResources(ab: *AcpiBase, node: ?*acpi.AcpiNode, err: ?*u32) ?*acpi.AcpiResources {
    var reason: u32 = acpi.ACPIERR_OK;
    defer if (err) |into| {
        into.* = reason;
    };
    const given: *Node = @ptrCast(@alignCast(node orelse {
        reason = acpi.ACPIERR_NO_TEMPLATE;
        return null;
    }));
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    return resourcesOf(ab, given, &reason);
}

/// The resources `given` describes - a device's `_CRS`, a method that
/// answers a template, or a template itself - as one block, the caller
/// holding the namespace: GetAcpiResources' work, and what the embedded
/// controller's ports are read from (`ec/_ec.zig`). Null with the reason
/// where there are none.
pub fn resourcesOf(ab: *AcpiBase, given: *Node, reason: *u32) ?*acpi.AcpiResources {
    const template = templateOf(ab, given, reason) orelse return null;
    defer object.release(ab, template.held);
    const bytes = template.held.value.buffer.slice();
    var counting: decode.Writer = .{};
    if (decode.read(bytes, &counting)) |at| {
        var where: [namespace.PATH_ROOM]u8 = undefined;
        _ = namespace.pathOf(template.node, &where);
        machine.log(ab, exec.LOG_WARNING, "%s: the resource template is broken at byte %u\n", .{
            @as([*:0]const u8, @ptrCast(&where)), at,
        });
        reason.* = acpi.ACPIERR_BROKEN;
        return null;
    }
    const items_at = alignUp(@sizeOf(acpi.AcpiResources), @alignOf(acpi.AcpiResource));
    const tail_at = items_at + @as(usize, counting.count) * @sizeOf(acpi.AcpiResource);
    const size = tail_at + counting.used;
    if (size > 0xFFFF_FFFF) {
        reason.* = acpi.ACPIERR_NO_MEMORY;
        return null;
    }
    const block = machine.allocBytes(ab, size) orelse {
        reason.* = acpi.ACPIERR_NO_MEMORY;
        return null;
    };
    const items: [*]acpi.AcpiResource = @ptrCast(@alignCast(block + items_at));
    var writing: decode.Writer = .{ .items = items, .tail = block + tail_at };
    // The same bytes, the same walk: it holds again, as far as the count.
    _ = decode.read(bytes, &writing);
    const resources: *acpi.AcpiResources = @ptrCast(@alignCast(block));
    resources.* = .{ .items = items, .count = writing.count, .size = @intCast(size) };
    return resources;
}

fn alignUp(value: usize, alignment: usize) usize {
    return (value + alignment - 1) & ~(alignment - 1);
}

/// A template's buffer, held, and the name it was read from.
const Template = struct {
    held: *Object,
    node: *Node,
};

/// The buffer `given` is or answers - a device's `_CRS` first - held;
/// null with the reason where there is none.
fn templateOf(ab: *AcpiBase, given: *Node, reason: *u32) ?Template {
    var node = namespace.target(given);
    switch (node.kind()) {
        .device, .processor, .thermal_zone, .uninitialized => {
            const crs = namespace.child(node, namespace.nameOf("_CRS")) orelse {
                reason.* = acpi.ACPIERR_NO_TEMPLATE;
                return null;
            };
            node = namespace.target(crs);
        },
        else => {},
    }
    const held: *Object = switch (node.kind()) {
        .method => held: {
            const result = interpreter.call(ab, node, &.{}) catch {
                reason.* = acpi.ACPIERR_FAILED;
                return null;
            };
            switch (result) {
                .object => |answered| break :held answered,
                else => {
                    interpreter.release(ab, result);
                    reason.* = acpi.ACPIERR_NO_TEMPLATE;
                    return null;
                },
            }
        },
        .buffer => object.retain(node.object.?),
        else => {
            reason.* = acpi.ACPIERR_NO_TEMPLATE;
            return null;
        },
    };
    if (held.kind() != .buffer) {
        object.release(ab, held);
        reason.* = acpi.ACPIERR_NO_TEMPLATE;
        return null;
    }
    return .{ .held = held, .node = node };
}
