// SPDX-License-Identifier: MIT
//! The Tables page: the firmware's description tables, read where the
//! firmware left them, which the system keeps and maps where they are -
//! the root, its list, each table the list names in its order, and below
//! the fixed description the code and the control structure it points
//! at - each with its four letters, what it is, its revision, its maker
//! and the maker's name for it, its length, its address, and whether its
//! checksum holds. They are there before the firmware's code is started,
//! and stay as they are.

const sdk = @import("sdk");
const hw = sdk.hardware.acpi;
const st_expansion = sdk.expansion;
const st = st_expansion.systemtags;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const lb = sdk.gadgets.listbrowser;
const line_file = @import("line.zig");
const Line = line_file.Line;
const Rows = line_file.Rows;
const Text = line_file.Text;
const Id = line_file.Id;

/// The list's columns.
pub const column_count = 8;
pub const column_titles = [column_count]Id{
    .MSG_COLUMN_TABLE,       .MSG_COLUMN_TABLE_KIND, .MSG_COLUMN_REVISION, .MSG_COLUMN_MAKER,
    .MSG_COLUMN_MAKERS_NAME, .MSG_COLUMN_LENGTH,     .MSG_COLUMN_ADDRESS,  .MSG_COLUMN_CHECKSUM,
};
pub const column_weights = [column_count]u16{ 12, 30, 9, 9, 13, 8, 14, 9 };
pub const column_flags = [column_count]u16{ 0, 0, lb.COLUMN_NUMBER, 0, 0, lb.COLUMN_NUMBER | lb.COLUMN_RIGHT, 0, 0 };

/// What a table is, by its four letters.
const Kind = struct { letters: *const [4]u8, word: Id };
const kinds = [_]Kind{
    .{ .letters = "XSDT", .word = .MSG_TABLE_LIST },      .{ .letters = "RSDT", .word = .MSG_TABLE_LIST },
    .{ .letters = "FACP", .word = .MSG_TABLE_FIXED },     .{ .letters = "DSDT", .word = .MSG_TABLE_CODE },
    .{ .letters = "SSDT", .word = .MSG_TABLE_MORE_CODE }, .{ .letters = "PSDT", .word = .MSG_TABLE_MORE_CODE },
    .{ .letters = "FACS", .word = .MSG_TABLE_CONTROL },   .{ .letters = "APIC", .word = .MSG_TABLE_INTERRUPTS },
    .{ .letters = "MCFG", .word = .MSG_TABLE_PCI },       .{ .letters = "HPET", .word = .MSG_TABLE_TIMER },
    .{ .letters = "ECDT", .word = .MSG_TABLE_EC },        .{ .letters = "BGRT", .word = .MSG_TABLE_PICTURE },
    .{ .letters = "FPDT", .word = .MSG_TABLE_TIMES },     .{ .letters = "TPM2", .word = .MSG_TABLE_TPM },
    .{ .letters = "TCPA", .word = .MSG_TABLE_TPM },       .{ .letters = "WSMT", .word = .MSG_TABLE_PROTECTIONS },
    .{ .letters = "IVRS", .word = .MSG_TABLE_IOMMU },     .{ .letters = "DMAR", .word = .MSG_TABLE_IOMMU },
    .{ .letters = "CRAT", .word = .MSG_TABLE_TOPOLOGY },  .{ .letters = "SRAT", .word = .MSG_TABLE_TOPOLOGY },
    .{ .letters = "CDIT", .word = .MSG_TABLE_DISTANCES }, .{ .letters = "SLIT", .word = .MSG_TABLE_DISTANCES },
    .{ .letters = "VFCT", .word = .MSG_TABLE_VIDEO },     .{ .letters = "BERT", .word = .MSG_TABLE_ERRORS },
    .{ .letters = "HEST", .word = .MSG_TABLE_ERRORS },    .{ .letters = "ERST", .word = .MSG_TABLE_ERRORS },
    .{ .letters = "EINJ", .word = .MSG_TABLE_ERRORS },    .{ .letters = "SPCR", .word = .MSG_TABLE_CONSOLE },
    .{ .letters = "DBG2", .word = .MSG_TABLE_DEBUG },     .{ .letters = "DBGP", .word = .MSG_TABLE_DEBUG },
    .{ .letters = "WDAT", .word = .MSG_TABLE_WATCHDOG },  .{ .letters = "WDRT", .word = .MSG_TABLE_WATCHDOG },
    .{ .letters = "LPIT", .word = .MSG_TABLE_IDLE },      .{ .letters = "UEFI", .word = .MSG_TABLE_UEFI },
    .{ .letters = "FIDT", .word = .MSG_TABLE_IDENTITY },  .{ .letters = "WAET", .word = .MSG_TABLE_EMULATED },
    .{ .letters = "PPTT", .word = .MSG_TABLE_TOPOLOGY },
};

/// The root's address, as the board's firmware part names it; null on a
/// board without one.
pub fn rootOfBoard(sys: *ExecBase) ?usize {
    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return null;
    defer sys.CloseLibrary(utility_lib);
    const utility: *UtilityBase = @ptrCast(utility_lib);
    const expansion_lib = sys.OpenLibrary(st_expansion.EXPANSIONNAME, 1) orelse return null;
    defer sys.CloseLibrary(expansion_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    const part = eb.FindBoardPart(null, st.PARTKIND_FIRMWARE, st.CHIP_ACPI) orelse return null;
    const address = utility.GetTagData(st.PART_Address, 0, part.tags);
    return if (address != 0) address else null;
}

/// The firmware's maker, as the root's list names it, into `into`: its
/// six letters, the spaces at their end left off.
pub fn makerOf(root: *const hw.Root, into: *Line) void {
    into.clear();
    putPrintable(into, &hw.headerOf(root.list).oem);
}

/// The rows: the root, its list, each table the list names, and below
/// the fixed description the two it points at - the only tables one
/// table names that the list does not.
pub fn read(sys: *ExecBase, words: *const Text, root: *const hw.Root, rows: *Rows, cells: []Line) void {
    rows.begin(sys);
    var place: usize = 0;
    addRoot(sys, words, root, rows, cells, place);
    place += 1;
    addTable(sys, words, rows, cells, root.list, 0, place);
    place += 1;
    var index: u32 = 0;
    while (index < root.count) : (index += 1) {
        const table = root.table(index);
        if (table == 0) {
            for (cells) |*cell| cell.clear();
            cells[0].put("-");
            cells[1].say(words, .MSG_TABLE_EMPTY, .{index});
            _ = rows.add(sys, cells, 0, place, 0);
            place += 1;
            continue;
        }
        addTable(sys, words, rows, cells, table, 0, place);
        place += 1;
        if (!isFixed(table)) continue;
        const dsdt = hw.dsdtOf(table);
        if (dsdt != 0) {
            addTable(sys, words, rows, cells, dsdt, 1, place);
            place += 1;
        }
        const facs = hw.facsOf(table);
        if (facs != 0) {
            addFacs(sys, words, rows, cells, facs, place);
            place += 1;
        }
    }
}

/// The root's row: its revision, how many of its bytes hold, and where it
/// is - found and checked, or there would be no tables to list.
fn addRoot(sys: *ExecBase, words: *const Text, root: *const hw.Root, rows: *Rows, cells: []Line, place: usize) void {
    for (cells) |*cell| cell.clear();
    cells[0].put("RSD PTR");
    cells[1].word(words, .MSG_TABLE_ROOT);
    cells[2].add(sys, "%u", .{@as(u32, root.revision)});
    cells[5].add(sys, "%u", .{root.length});
    cells[6].add(sys, "0x%lx", .{@as(u64, root.at)});
    cells[7].word(words, .MSG_SUM_HOLDS);
    _ = rows.add(sys, cells, 0, place, 0);
}

/// One table's row, `depth` deep: one the fixed description points at is
/// below it.
fn addTable(sys: *ExecBase, words: *const Text, rows: *Rows, cells: []Line, table: usize, depth: u16, place: usize) void {
    for (cells) |*cell| cell.clear();
    const header = hw.headerOf(table);
    putPrintable(&cells[0], &header.signature);
    if (kindOf(header.signature)) |word| cells[1].word(words, word);
    cells[2].add(sys, "%u", .{@as(u32, header.revision)});
    putPrintable(&cells[3], &header.oem);
    putPrintable(&cells[4], &header.oem_table);
    cells[5].add(sys, "%u", .{header.length});
    cells[6].add(sys, "0x%lx", .{@as(u64, table)});
    cells[7].word(words, if (header.sound) .MSG_SUM_HOLDS else .MSG_SUM_BROKEN);
    _ = rows.add(sys, cells, depth, place, 0);
}

/// The control structure's row: its version and its length, for it has no
/// maker, no name and no checksum.
fn addFacs(sys: *ExecBase, words: *const Text, rows: *Rows, cells: []Line, facs: usize, place: usize) void {
    for (cells) |*cell| cell.clear();
    cells[0].put("FACS");
    const length = hw.facsLength(facs);
    if (length == 0) {
        cells[1].say(words, .MSG_TABLE_FACS_MISSING, .{@as(u64, facs)});
        _ = rows.add(sys, cells, 1, place, 0);
        return;
    }
    cells[1].word(words, .MSG_TABLE_CONTROL);
    cells[2].add(sys, "%u", .{@as(u32, hw.facsVersion(facs))});
    cells[5].add(sys, "%u", .{length});
    cells[6].add(sys, "0x%lx", .{@as(u64, facs)});
    cells[7].put("-");
    _ = rows.add(sys, cells, 1, place, 0);
}

/// Whether the table at `table` is the fixed description and holds.
fn isFixed(table: usize) bool {
    const header = hw.headerOf(table);
    return header.sound and sameLetters(header.signature, "FACP");
}

fn kindOf(letters: [4]u8) ?Id {
    for (kinds) |kind| {
        if (sameLetters(letters, kind.letters)) return kind.word;
    }
    return null;
}

fn sameLetters(letters: [4]u8, other: *const [4]u8) bool {
    for (letters, other) |a, b| {
        if (a != b) return false;
    }
    return true;
}

/// `bytes` as text, the spaces and NULs at its end left off: a byte that
/// is not a printable character shown as "?".
fn putPrintable(into: *Line, bytes: []const u8) void {
    var length = bytes.len;
    while (length > 0 and (bytes[length - 1] == 0 or bytes[length - 1] == ' ')) length -= 1;
    var shown: [16]u8 = undefined;
    const count = @min(length, shown.len);
    for (bytes[0..count], 0..) |char, at| shown[at] = if (char >= 0x20 and char < 0x7F) char else '?';
    into.put(shown[0..count]);
}
