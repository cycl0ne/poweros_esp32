// SPDX-License-Identifier: MPL-2.0
//! EvaluateAcpi: what a name holds, or what its method answers.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const _evaluate = @import("_evaluate.zig");

/// The most arguments a method takes: Arg0 to Arg6.
const MOST_ARGS = 7;

/// What a name holds, or what its method answers.
///
/// SYNOPSIS:
/// ```zig
/// fn EvaluateAcpi(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: ?[*:0]const u8, args: ?[*]const acpi.AcpiValue, count: u32, err: ?*u32) ?*acpi.AcpiValue
/// ```
///
/// SINCE: 1.3. LVO -24.
///
/// INPUTS:
/// - `scope` - where `path` starts; null for the root.
/// - `path` - the name, as FindAcpiNode takes it ("\\_SB.PCI0._STA",
///   "_HID" from a device); null or empty for `scope` itself.
/// - `args` - the values a method is given, Arg0 first; null for none.
/// - `count` - how many there are at `args`, at most seven.
/// - `err` - where the reason for no answer is put (ACPIERR_*), and
///   ACPIERR_OK where there is one; null where it is not wanted.
///
/// RESULT:
/// The value, in one block the caller gives back with FreeAcpiValue;
/// null where there is none: ACPIERR_NOT_FOUND where there is no such
/// name, ACPIERR_BAD_ARGS where an argument is no kind of data or there
/// are more than seven, ACPIERR_FAILED where the method or the read
/// ended with an error, ACPIERR_NO_MEMORY.
///
/// BEHAVIOR:
/// A method is run with the arguments, and its answer is the value -
/// ACPI_VALUE_NONE where it answered nothing. Any other name is read
/// as the bytecode reads one: an integer, a string, a buffer or a
/// package as it holds it, a field or a buffer's field read from where
/// it is - its region reached, under `\_GL` where its lock rule says.
/// A name that holds no data - a device, a mutex, a region - is
/// ACPI_VALUE_OTHER: the name, and what kind of object it holds; one
/// that holds nothing is ACPI_VALUE_NONE. Arguments are not given to
/// what is not a method.
///
/// A package's values follow it in the block, each element a value of
/// its own. An element that names an integer, a string, a buffer or a
/// package is what the name holds. One that names a field is the value
/// read as the method ran, where a method made the package, and the
/// field's name in a table's own package (ACPI_VALUE_REFERENCE), as one
/// that names a device, a method or another kind only a name holds is.
/// A method that answers a reference to a package's element or to a
/// local is answered what it refers to.
/// Strings and buffers are copied into the block; nothing in it changes
/// when the namespace does.
///
/// CONTEXT:
/// - Waits: for the namespace; for the method, which may sleep or wait
///   for the machine.
/// - Interrupts: no.
/// - Locks: takes the namespace for itself, given up while a method
///   sleeps.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The answer is the caller's, given back with FreeAcpiValue; the nodes
/// it names are the resource's. `path` and `args` are the caller's, read
/// during the call.
///
/// NOTES:
/// What a method does is the firmware's: one may change the machine -
/// `\_PTS` prepares it to go off. Before StartAcpi the namespace holds
/// the names it starts with alone.
///
/// Packages are answered eight deep; one inside the eighth is a
/// package of no values.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FreeAcpiValue`, `FindAcpiNode`, `StartAcpi`
///
/// EXAMPLES:
/// ```zig
/// var err: u32 = 0;
/// if (ab.EvaluateAcpi(device, "_STA", null, 0, &err)) |value| {
///     defer ab.FreeAcpiValue(value);
///     if (value.kind == acpi.ACPI_VALUE_INTEGER and value.integer & acpi.ACPI_STA_PRESENT != 0) {
///         // the device is there
///     }
/// }
/// ```
pub fn EvaluateAcpi(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: ?[*:0]const u8, args: ?[*]const acpi.AcpiValue, count: u32, err: ?*u32) ?*acpi.AcpiValue {
    var reason: u32 = acpi.ACPIERR_OK;
    defer if (err) |into| {
        into.* = reason;
    };
    if (count > MOST_ARGS or (count != 0 and args == null)) {
        reason = acpi.ACPIERR_BAD_ARGS;
        return null;
    }
    var text: namespace.TextPath = undefined;
    const named = if (path) |given| given[0] != 0 else false;
    if (named and !namespace.parseText(path.?, &text)) {
        reason = acpi.ACPIERR_NOT_FOUND;
        return null;
    }
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const root = ab.root orelse {
        reason = acpi.ACPIERR_NOT_FOUND;
        return null;
    };
    const from: *Node = if (scope) |given| @ptrCast(@alignCast(given)) else root;
    const found = if (named) namespace.find(ab, from, text.path, .exact) else from;
    const node = namespace.target(found orelse {
        reason = acpi.ACPIERR_NOT_FOUND;
        return null;
    });
    if (node.object) |held| {
        switch (held.value) {
            .integer, .string, .buffer, .package, .field_unit, .buffer_field, .method, .reference => {},
            else => return _evaluate.otherOf(ab, node, held.kind()) orelse {
                reason = acpi.ACPIERR_NO_MEMORY;
                return null;
            },
        }
    } else {
        return _evaluate.noneOf(ab) orelse {
            reason = acpi.ACPIERR_NO_MEMORY;
            return null;
        };
    }
    var items: [MOST_ARGS]Item = undefined;
    var given: u32 = 0;
    defer for (items[0..given]) |item| interpreter.release(ab, item);
    if (args) |values| {
        while (given < count) : (given += 1) {
            items[given] = _evaluate.itemOf(ab, &values[given]) catch |refused| {
                reason = if (refused == error.NoMemory) acpi.ACPIERR_NO_MEMORY else acpi.ACPIERR_BAD_ARGS;
                return null;
            };
        }
    }
    const evaluated = interpreter.evaluate(ab, node, items[0..given]) catch |failed| {
        reason = if (failed == error.NoMemory) acpi.ACPIERR_NO_MEMORY else acpi.ACPIERR_FAILED;
        return null;
    };
    const answer = _evaluate.resolved(ab, evaluated) catch |failed| {
        reason = if (failed == error.NoMemory) acpi.ACPIERR_NO_MEMORY else acpi.ACPIERR_FAILED;
        return null;
    };
    defer interpreter.release(ab, answer);
    return _evaluate.answerOf(ab, answer) orelse {
        reason = acpi.ACPIERR_NO_MEMORY;
        return null;
    };
}
