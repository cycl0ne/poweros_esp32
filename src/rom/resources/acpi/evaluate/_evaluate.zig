// SPDX-License-Identifier: MPL-2.0
//! What EvaluateAcpi answers, and what it is given: the interpreter's
//! values as AcpiValues, and AcpiValues as what a method is given.
//!
//! **An answer is one block**: a word that says how many bytes it is,
//! the value, the values of its packages after it, and the bytes of its
//! strings and buffers last. FreeAcpiValue gives it back by that word.
//! It is made in two passes over the value, as a template's entries are
//! (template/decode.zig): the first counts the values and the bytes, the
//! second writes them into the block made for that many. An answer that
//! is a reference other than to a name is what it refers to, read once
//! before the passes (`resolved`), which read nothing themselves: an
//! element of a package that still keeps a name (interpreter/
//! resolve.zig) is looked up then - what the name holds where that is
//! data, the name where it is anything else, a field among them, none
//! where there is no such name -, and one that refers to data is that
//! data; any other is none. A package nested
//! deeper than MOST_DEPTH is cut there: its elements are none.
//!
//! **An argument** is what the bytecode gives a method: an integer, cut
//! to the tables' width, a string, a buffer, a package of such, or a
//! reference to a name. A value of no kind of data is refused.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const Run = interpreter.Run;
const Error = interpreter.Error;
const store = @import("../interpreter/store.zig");
const sync = @import("../interpreter/sync.zig");

/// The deepest packages are answered to.
pub const MOST_DEPTH = 8;

/// Before the value: how many bytes the block is.
pub const Header = extern struct {
    size: usize,
};

/// The bytes before the value: the header, padded to the value's
/// alignment.
pub const VALUE_AT = alignUp(@sizeOf(Header), @alignOf(acpi.AcpiValue));

fn alignUp(value: usize, alignment: usize) usize {
    return (value + alignment - 1) & ~(alignment - 1);
}

/// Where a pass puts what the values point at: nowhere, while it counts.
const Writer = struct {
    values: ?[*]acpi.AcpiValue = null,
    bytes: ?[*]u8 = null,
    count: u32 = 0,
    used: usize = 0,

    /// Room for `count` values after those taken; null while counting.
    fn takeValues(writer: *Writer, count: u32) ?[*]acpi.AcpiValue {
        const at = writer.count;
        writer.count += count;
        const values = writer.values orelse return null;
        return values + at;
    }

    /// `from` copied after the bytes taken, and a NUL after it where
    /// `terminated`; nowhere while counting.
    fn copy(writer: *Writer, from: []const u8, terminated: bool) [*]const u8 {
        const at = writer.used;
        writer.used += from.len + @intFromBool(terminated);
        const bytes = writer.bytes orelse return "";
        @memcpy(bytes[at .. at + from.len], from);
        if (terminated) bytes[at + from.len] = 0;
        return bytes + at;
    }
};

/// `item`, the caller's, with a reference other than to a name followed
/// to what it refers to - read as an operand is, a field from where it
/// is -, and `item` let go of; anything else as it is.
pub fn resolved(ab: *AcpiBase, item: Item) Error!Item {
    const held = switch (item) {
        .object => |held| held,
        else => return item,
    };
    const reference = switch (held.value) {
        .reference => |reference| reference,
        else => return item,
    };
    if (reference == .node) return item;
    defer interpreter.release(ab, item);
    var run: Run = .{ .ab = ab };
    defer run.deinit();
    defer sync.releaseAll(&run);
    return store.endValue(&run, try store.endOf(held));
}

/// `item` as one block of AcpiValues: null without memory.
pub fn answerOf(ab: *AcpiBase, item: Item) ?*acpi.AcpiValue {
    var run: Run = .{ .ab = ab };
    defer run.deinit();
    var counting: Writer = .{};
    var scratch: acpi.AcpiValue = .{};
    put(&run, item, &scratch, &counting, 0);
    const values_at = VALUE_AT + @sizeOf(acpi.AcpiValue);
    const bytes_at = values_at + @as(usize, counting.count) * @sizeOf(acpi.AcpiValue);
    const size = bytes_at + counting.used;
    const block = machine.allocBytes(ab, size) orelse return null;
    const header: *Header = @ptrCast(@alignCast(block));
    header.size = size;
    const value: *acpi.AcpiValue = @ptrCast(@alignCast(block + VALUE_AT));
    var writing: Writer = .{ .values = @ptrCast(@alignCast(block + values_at)), .bytes = block + bytes_at };
    put(&run, item, value, &writing, 0);
    return value;
}

/// The block `value` is the value of given back.
pub fn freeAnswer(ab: *AcpiBase, value: *acpi.AcpiValue) void {
    const block: [*]u8 = @as([*]u8, @ptrCast(value)) - VALUE_AT;
    const header: *Header = @ptrCast(@alignCast(block));
    machine.freeBytes(ab, block, header.size);
}

/// An answer of what is no data: `node`, and what kind of object it
/// holds.
pub fn otherOf(ab: *AcpiBase, node: *Node, kind: object.Kind) ?*acpi.AcpiValue {
    const value = single(ab) orelse return null;
    value.* = .{ .kind = acpi.ACPI_VALUE_OTHER, .integer = @intFromEnum(kind), .to = .{ .node = @ptrCast(node) } };
    return value;
}

/// An answer of nothing: a name that holds nothing.
pub fn noneOf(ab: *AcpiBase) ?*acpi.AcpiValue {
    const value = single(ab) orelse return null;
    value.* = .{};
    return value;
}

/// A block of one value and nothing it points at.
fn single(ab: *AcpiBase) ?*acpi.AcpiValue {
    const size = VALUE_AT + @sizeOf(acpi.AcpiValue);
    const block = machine.allocBytes(ab, size) orelse return null;
    const header: *Header = @ptrCast(@alignCast(block));
    header.size = size;
    return @ptrCast(@alignCast(block + VALUE_AT));
}

fn put(run: *Run, item: Item, into: *acpi.AcpiValue, writer: *Writer, depth: u32) void {
    switch (item) {
        .integer => |value| into.* = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = value },
        .object => |held| putObject(run, held, into, writer, depth),
        else => into.* = .{},
    }
}

/// `held` as the value `into`, none where it is no data.
fn putObject(run: *Run, held: *Object, into: *acpi.AcpiValue, writer: *Writer, depth: u32) void {
    into.* = .{};
    switch (held.value) {
        .integer => |value| into.* = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = value },
        .string => |text| {
            const bytes = text.slice();
            into.* = .{ .kind = acpi.ACPI_VALUE_STRING, .count = @intCast(bytes.len), .to = .{ .text = @ptrCast(writer.copy(bytes, true)) } };
        },
        .buffer => |buffer| {
            const bytes = buffer.slice();
            into.* = .{ .kind = acpi.ACPI_VALUE_BUFFER, .count = @intCast(bytes.len), .to = .{ .bytes = writer.copy(bytes, false) } };
        },
        .package => |package| {
            if (depth == MOST_DEPTH) {
                into.* = .{ .kind = acpi.ACPI_VALUE_PACKAGE };
                return;
            }
            const elements = writer.takeValues(package.count);
            for (package.elements[0..package.count], 0..) |element, index| {
                var scratch: acpi.AcpiValue = .{};
                const slot = if (elements) |list| &list[index] else &scratch;
                if (element) |inside| {
                    putObject(run, inside, slot, writer, depth + 1);
                } else {
                    slot.* = .{};
                }
            }
            into.* = .{ .kind = acpi.ACPI_VALUE_PACKAGE, .count = package.count, .to = if (elements) |list| .{ .elements = list } else .{ .none = null } };
        },
        .name => |name| {
            const node = namespace.target(store.nameOf(run, name) catch return);
            if (node.object) |inner| switch (inner.value) {
                .integer, .string, .buffer, .package => return putObject(run, inner, into, writer, depth),
                else => {},
            };
            into.* = .{ .kind = acpi.ACPI_VALUE_REFERENCE, .to = .{ .node = @ptrCast(node) } };
        },
        .reference => |reference| switch (reference) {
            .node => |node| into.* = .{ .kind = acpi.ACPI_VALUE_REFERENCE, .to = .{ .node = @ptrCast(node) } },
            else => {
                if (depth == MOST_DEPTH) return;
                const end = store.endOf(held) catch return;
                const inner = (store.endObject(end) catch return) orelse return;
                switch (inner.value) {
                    .integer, .string, .buffer, .package => putObject(run, inner, into, writer, depth + 1),
                    else => {},
                }
            },
        },
        else => {},
    }
}

/// Why an argument could not be given.
pub const Refused = error{ BadArgs, NoMemory };

/// `value` as what a method is given, held by the caller.
pub fn itemOf(ab: *AcpiBase, value: *const acpi.AcpiValue) Refused!Item {
    return switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => .{ .integer = object.clip(ab, value.integer) },
        else => .{ .object = try objectOf(ab, value, 0) },
    };
}

fn objectOf(ab: *AcpiBase, value: *const acpi.AcpiValue, depth: u32) Refused!*Object {
    switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => return object.makeInteger(ab, object.clip(ab, value.integer)) orelse error.NoMemory,
        acpi.ACPI_VALUE_STRING => return object.makeString(ab, value.to.text[0..value.count]) orelse error.NoMemory,
        acpi.ACPI_VALUE_BUFFER => {
            const made = object.makeBytes(ab, value.count) orelse return error.NoMemory;
            @memcpy(made.bytes[0..value.count], value.to.bytes[0..value.count]);
            return object.make(ab, .{ .buffer = made }) orelse {
                object.freeBytes(ab, made);
                return error.NoMemory;
            };
        },
        acpi.ACPI_VALUE_PACKAGE => {
            if (depth == MOST_DEPTH) return error.BadArgs;
            const made = object.makePackage(ab, value.count) orelse return error.NoMemory;
            errdefer object.release(ab, made);
            for (value.to.elements[0..value.count], 0..) |*element, index| {
                made.value.package.elements[index] = try objectOf(ab, element, depth + 1);
            }
            return made;
        },
        acpi.ACPI_VALUE_REFERENCE => {
            const node: *Node = @ptrCast(@alignCast(value.to.node));
            const made = object.make(ab, .{ .reference = .{ .node = node } }) orelse return error.NoMemory;
            _ = namespace.hold(node);
            return made;
        },
        else => return error.BadArgs,
    }
}
