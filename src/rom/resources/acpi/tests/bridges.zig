// SPDX-License-Identifier: MPL-2.0
//! The host bridges, the start's last step before it says it is done:
//! each PCI Express or PCI host bridge there handed over as a PCI part,
//! labelled with its path, its configuration space the first segment's
//! moved on to its first bus; one of another segment without it; one not
//! there, and a device of another kind, passed over.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const utility = sdk.utility;
const TagItem = utility.TagItem;
const acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
const namespace = @import("../namespace/_namespace.zig");
const _start = @import("../start/_start.zig");
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const name = aml.name;
const text = aml.text;
const byte = aml.byte;
const dword = aml.dword;
const nameOf = aml.nameOf;
const ZERO = aml.ZERO;
const ONE = aml.ONE;

/// PNP0A08 and PNP0A03, as EISAID () compresses them.
const EXPRESS = dword(0x080A_D041);
const CONVENTIONAL = dword(0x030A_D041);

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

const bridges = aml.table("DSDT", 2, code(.{
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        // A PCI Express bridge that is a PCI one as well, at bus 0.
        device("PCI0", code(.{ nameOf("_HID", EXPRESS), nameOf("_CID", CONVENTIONAL) })),
        // A PCI one by its name, whose first bus a method answers.
        device("PCI1", code(.{
            nameOf("_HID", text("PNP0A03")),
            aml.method("_BBN", 0, code(.{ aml.RETURN, byte(0x80) })),
        })),
        // One of another segment.
        device("PCI2", code(.{ nameOf("_HID", EXPRESS), nameOf("_SEG", ONE) })),
        // Not there.
        device("PCI3", code(.{ nameOf("_HID", EXPRESS), aml.method("_STA", 0, code(.{ aml.RETURN, ZERO })) })),
        // Not a bridge.
        device("PWRB", code(.{nameOf("_HID", text("PNP0C0C"))})),
    })),
}));

/// What the first item of `tag` in `tags` holds; null where it has none.
fn dataOf(tags: [*]const TagItem, tag: utility.Tag) ?usize {
    var at: usize = 0;
    while (tags[at].tag != utility.TAG_DONE) : (at += 1) {
        if (tags[at].tag == tag) return tags[at].data;
    }
    return null;
}

fn labelOf(tags: [*]const TagItem) []const u8 {
    const label: [*:0]const u8 = @ptrFromInt(dataOf(tags, st.PART_Label) orelse return "");
    return std.mem.span(label);
}

test "each host bridge there handed over as a PCI part, its configuration space where its first bus is" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    ab.pci_config = 0xE000_0000;
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    try testing.expectEqual(@as(u32, 3), test_machine.part_count);
    for (test_machine.parts[0..3]) |tags| {
        try testing.expectEqual(@as(?usize, st.PARTKIND_PCI), dataOf(tags, st.PART_Kind));
        try testing.expectEqual(@as(?usize, st.CHIP_PCI_ECAM), dataOf(tags, st.PART_Chip));
        try testing.expectEqual(@as(?usize, st.BUS_MEMORY), dataOf(tags, st.PART_Bus));
    }
    const first = test_machine.parts[0];
    try testing.expectEqualStrings("\\_SB.PCI0", labelOf(first));
    try testing.expectEqual(@as(?usize, 0xE000_0000), dataOf(first, st.PART_PciConfig));
    const second = test_machine.parts[1];
    try testing.expectEqualStrings("\\_SB.PCI1", labelOf(second));
    try testing.expectEqual(@as(?usize, 0xE000_0000 + (0x80 << 20)), dataOf(second, st.PART_PciConfig));
    // The board's part names the first segment's alone.
    const third = test_machine.parts[2];
    try testing.expectEqualStrings("\\_SB.PCI2", labelOf(third));
    try testing.expectEqual(@as(?usize, null), dataOf(third, st.PART_PciConfig));
}

test "a bridge whose part could not be added is said, and nothing of it kept" {
    var test_machine: TestMachine = .{ .parts_fail = true };
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u32, 0), test_machine.part_count);
    try testing.expect(ab.bridges == null);
}

test "without a configuration space for the board, the parts are handed over without one" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u32, 3), test_machine.part_count);
    for (test_machine.parts[0..3]) |tags| {
        try testing.expectEqual(@as(?usize, null), dataOf(tags, st.PART_PciConfig));
    }
}
