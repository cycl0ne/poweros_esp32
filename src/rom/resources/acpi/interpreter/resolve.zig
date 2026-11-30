// SPDX-License-Identifier: MPL-2.0
//! The names among a package's elements resolved. A name of an integer,
//! a string, a buffer or a package stands for the name's object from
//! then on, shared with the name: what is stored into the name later is
//! what the element holds as well, and a store into the element replaces
//! the element and leaves the name as it was. A method's package has the
//! fields it names read as well. Any other name - a device, a method, a
//! mutex and the other kinds only a name holds, a field of a table's own
//! package, a name not there - stays the name, looked up when the element
//! is read (store.zig's `valueOf`): a device and the other kinds as a
//! reference to the name, a field from where it is.
//!
//! **When.** A method's package as it is made (define.zig's `fill`): a
//! name the method made for itself is gone once it returns, and the
//! package may outlive it. A table's own packages once the firmware's
//! tables are loaded, and again each time Load or LoadTable has loaded
//! one (tables/_tables.zig, aml/load.zig): every package the namespace
//! holds is walked, since a name a package refers to may come after it,
//! in its table or in another, and a name nearer the package's scope is
//! the one it means, whichever table defines it. Fields are not read
//! then, before the machine's spaces are connected.
//!
//! **A ring.** A name that would have a package hold itself, through the
//! packages inside it, stays the name: a ring of packages would never be
//! given back.

const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const Reader = @import("../aml/_aml.zig").Reader;
const interpreter = @import("_interpreter.zig");
const Run = interpreter.Run;
const Error = interpreter.Error;
const store = @import("store.zig");

/// How deep packages inside packages are followed.
const MOST_DEPTH = 8;

/// The names among the elements of `package`, which a method has just
/// made, resolved, the fields they name read. A field that could not be
/// read stays the name, as a reading of it would fail later.
pub fn made(run: *Run, package: *Object) Error!void {
    const elements = package.value.package;
    for (elements.elements[0..elements.count]) |*slot| {
        const element = slot.* orelse continue;
        const node = nodeOf(run.ab, element) orelse continue;
        const resolved = dataOf(node) orelse (try fieldOf(run, node)) orelse continue;
        slot.* = resolved;
        object.release(run.ab, element);
    }
}

/// The names among the elements of every package the namespace holds,
/// and of the packages inside them, resolved: a table's own, once the
/// tables are loaded.
pub fn loaded(ab: *AcpiBase) void {
    const root = ab.root orelse return;
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        const held = node.object orelse continue;
        if (held.value == .package) inPackage(ab, held, 0);
    }
}

fn inPackage(ab: *AcpiBase, package: *Object, depth: u32) void {
    if (depth == MOST_DEPTH) return;
    const elements = package.value.package;
    for (elements.elements[0..elements.count]) |*slot| {
        const element = slot.* orelse continue;
        if (element.value == .package) {
            inPackage(ab, element, depth + 1);
            continue;
        }
        const node = nodeOf(ab, element) orelse continue;
        const resolved = dataOf(node) orelse continue;
        if (holds(resolved, package, 0)) {
            object.release(ab, resolved);
            continue;
        }
        slot.* = resolved;
        object.release(ab, element);
    }
}

/// Whether `container` is `wanted`, or a package inside it is - as far
/// as MOST_DEPTH, and true where it goes deeper.
fn holds(container: *Object, wanted: *Object, depth: u32) bool {
    if (container == wanted) return true;
    const elements = switch (container.value) {
        .package => |elements| elements,
        else => return false,
    };
    if (depth == MOST_DEPTH) return true;
    for (elements.elements[0..elements.count]) |slot| {
        const element = slot orelse continue;
        if (element.value == .package and holds(element, wanted, depth + 1)) return true;
    }
    return false;
}

/// The node an element keeps the name of; null where it keeps none, or
/// no such name is there.
fn nodeOf(ab: *AcpiBase, element: *Object) ?*Node {
    const name = switch (element.value) {
        .name => |name| name,
        else => return null,
    };
    var reader = Reader.of(name.path[0..name.length], 0);
    const path = reader.name() orelse return null;
    return namespace.find(ab, name.scope, path, .search);
}

/// The object of data `node` holds, held once more; null where it holds
/// anything else.
fn dataOf(node: *Node) ?*Object {
    const held = namespace.target(node).object orelse return null;
    return switch (held.value) {
        .integer, .string, .buffer, .package => object.retain(held),
        else => null,
    };
}

/// The value of the field, or the field of a buffer, `node` is, read
/// from where it is; null where it is neither, or could not be read.
fn fieldOf(run: *Run, node: *Node) Error!?*Object {
    const at = namespace.target(node);
    const held = at.object orelse return null;
    switch (held.value) {
        .field_unit, .buffer_field => {},
        else => return null,
    }
    const value = store.readNode(run, at) catch |err| {
        if (err == error.NoMemory) return err;
        run.has_detail = false;
        return null;
    };
    return switch (value) {
        .object => |read| read,
        .integer => |integer| object.makeInteger(run.ab, integer) orelse error.NoMemory,
        else => {
            interpreter.release(run.ab, value);
            return null;
        },
    };
}
