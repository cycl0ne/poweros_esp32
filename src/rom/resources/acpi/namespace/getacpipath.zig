// SPDX-License-Identifier: MPL-2.0
//! GetAcpiPath: a name's path, as text.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _namespace = @import("_namespace.zig");
const Node = _namespace.Node;

/// A name's path from the root, as text.
///
/// SYNOPSIS:
/// ```zig
/// fn GetAcpiPath(ab: *AcpiBase, node: ?*acpi.AcpiNode, buffer: [*]u8, size: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -32.
///
/// INPUTS:
/// - `node` - the name; null answers 0 and writes nothing.
/// - `buffer` - where the path goes.
/// - `size` - how many bytes `buffer` has, the NUL among them; 0 writes
///   nothing.
///
/// RESULT:
/// The length of the path written, without its NUL.
///
/// BEHAVIOR:
/// The path is the one FindAcpiNode finds the name by from the root:
/// `\`, then each name from the root's child down, with a `.` between
/// them and each without the `_` that fill it out to four characters -
/// "\_SB.PCI0.GPP0", "\_PR.C000". The root itself is "\". A path longer
/// than `buffer` is cut, and still ends with its NUL.
///
/// CONTEXT:
/// - Waits: for the namespace, while a method changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace, shared with other readers.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `buffer` is the caller's; the node is the resource's.
///
/// NOTES:
/// A name is a path of at most 64 names below the root.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FindAcpiNode`, `NextAcpiDevice`
///
/// EXAMPLES:
/// ```zig
/// var path: [160]u8 = undefined;
/// _ = ab.GetAcpiPath(device, &path, path.len);
/// ```
pub fn GetAcpiPath(ab: *AcpiBase, node: ?*acpi.AcpiNode, buffer: [*]u8, size: u32) u32 {
    const given: *const Node = @ptrCast(@alignCast(node orelse return 0));
    if (size == 0) return 0;
    ab.machine.lock(ab, true);
    defer ab.machine.unlock(ab);
    return @intCast(_namespace.pathOf(given, buffer[0..size]));
}
