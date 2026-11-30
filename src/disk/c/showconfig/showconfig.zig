// SPDX-License-Identifier: MIT
//! ShowConfig: the board this machine is, and every part soldered on it,
//! as expansion.library hands them out. Built against the SDK only.
//!
//!   ShowConfig DEVICES/S,SPEAKS/K
//!
//! First the board's own facts - its name, the machine as its firmware
//! names it where it does (its maker and model, its kind, its board, the
//! firmware's version and day, the memory modules fitted: a PC's SMBIOS
//! tables; a maker named once where the name after it starts with it),
//! its flash and PSRAM, where its console is, and where the
//! firmware says it started the system from on a board whose firmware
//! says - then a line per part: which one of its kind, the kind, the
//! chip, the bus it is reached over with the bus's unit and the address on
//! it - a PCI function's as its bus, device and function -, and every
//! line the part has, each as the pad or expander pin it is wired to. What is printed is the board's description, read the way any
//! module reads it, so what a driver will find is what is shown here.
//!
//! Last, a table of every pad the chip has and who holds it, as
//! gpio.resource keeps the list - the system's own and each driver's that
//! has come up - with `<not used>` for a free one.
//!
//! DEVICES lists the devices instead, by what they speak, as
//! expansion.library's ObtainDeviceUnits finds them - the ROM's and those
//! in DEVS:, none opened or loaded: a line per unit, with the name to
//! open, the unit, the version, where the device is, the command sets it
//! speaks, and what the board calls the unit. SPEAKS=serial (or stream,
//! sana2, block, ... - `devifName`'s names) lists only the devices that
//! speak that, and implies DEVICES.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const utility = sdk.utility;
const expansion = sdk.expansion;
const st = expansion.systemtags;
const pins = expansion.boardpin;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "ShowConfig";
const VERSION_STRING = "\x00$VER: ShowConfig 1.17 (30.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "DEVICES/S,SPEAKS/K";
const arg_devices = 0;
const arg_speaks = 1;

const MSG_NOLIBRARY = "%s: no %s\n";

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, sdk.interface.utility.NAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(utility_lib);
    const ub: *UtilityBase = @ptrCast(utility_lib);
    const expansion_lib = sys.OpenLibrary(expansion.EXPANSIONNAME, 1) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, expansion.EXPANSIONNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(expansion_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    if (argv[arg_devices] != 0 or argv[arg_speaks] != 0) {
        const speaks: ?[*:0]const u8 = if (argv[arg_speaks] != 0) @ptrFromInt(argv[arg_speaks]) else null;
        return printDevices(dl, eb, speaks);
    }

    const root = eb.SystemTags();
    const name: [*:0]const u8 = @ptrFromInt(ub.GetTagData(st.SYSTAG_Name, @intFromPtr("(no name)"), root));
    _ = Printf(dl, "board    %s\n", .{name});
    const machine: ?*const st.Machine = @ptrFromInt(ub.GetTagData(st.SYSTAG_Machine, 0, root));
    if (machine) |named| printMachine(dl, ub, named);
    _ = Printf(dl, "flash    %d MiB, the disk from %d KiB\n", .{
        @as(u32, @truncate(ub.GetTagData(st.SYSTAG_FlashSize, 0, root) >> 20)),
        @as(u32, @truncate(ub.GetTagData(st.SYSTAG_DiskOffset, 0, root) >> 10)),
    });
    const psram: u32 = @truncate(ub.GetTagData(st.SYSTAG_PsramSize, 0, root) >> 20);
    if (psram != 0) {
        _ = Printf(dl, "psram    %d MiB, %s\n", .{ psram, psramMode(ub.GetTagData(st.SYSTAG_PsramMode, st.PSRAM_NONE, root)) });
    } else {
        _ = dl.PutStr("psram    none\n");
    }
    _ = Printf(dl, "console  %s\n", .{console(ub.GetTagData(st.SYSTAG_Console, st.CONSOLE_UART0, root))});
    const start: ?*const st.BootStart = @ptrFromInt(ub.GetTagData(st.SYSTAG_BootStart, 0, root));
    if (start) |from| {
        if (from.partition != 0) {
            _ = Printf(dl, "started  from partition %d%s\n", .{ from.partition, @as([*:0]const u8, if (from.tried != 0) ", for a try" else "") });
        } else {
            _ = dl.PutStr("started  from a partition the firmware did not name\n");
        }
    }

    _ = dl.PutStr("\nunit  kind       chip          bus        address     lines\n");
    var part = eb.FindBoardPart(null, st.PARTKIND_ANY, st.CHIP_ANY);
    while (part) |it| : (part = eb.FindBoardPart(it, st.PARTKIND_ANY, st.CHIP_ANY)) {
        const tags = it.tags;
        const bus: u32 = @truncate(ub.GetTagData(st.PART_Bus, st.BUS_NONE, tags));
        _ = Printf(dl, "%-4d  %-9s  %-12s  ", .{ it.unit, kindName(it.kind), it.node.name orelse "-" });
        if (bus == st.BUS_NONE) {
            _ = dl.PutStr("-          ");
        } else {
            _ = Printf(dl, "%-6s %-2d  ", .{ busName(bus), @as(u32, @truncate(ub.GetTagData(st.PART_BusUnit, 0, tags))) });
        }
        if (ub.FindTagItem(st.PART_Address, tags)) |address| {
            _ = Printf(dl, "0x%-8zx  ", .{address.data});
        } else if (ub.FindTagItem(st.PART_PciAddress, tags)) |function| {
            printFunction(dl, @truncate(function.data));
        } else {
            _ = dl.PutStr("-           ");
        }
        printLines(dl, ub, tags);
        const label = ub.GetTagData(st.PART_Label, 0, tags);
        if (label != 0) _ = Printf(dl, "  \"%s\"", .{@as([*:0]const u8, @ptrFromInt(label))});
        _ = dl.PutStr("\n");
    }
    printHolders(sys, dl);
    return dos.RETURN_OK;
}

/// The machine as its firmware names it: who made it and what it is, its
/// board, its firmware and its memory modules, each line where there is
/// something to say. The version has no "version" of ours before it where
/// the firmware's text starts with the word ("Version 1.0").
fn printMachine(dl: *DosBase, ub: *UtilityBase, machine: *const st.Machine) void {
    if (machine.maker[0] != 0 or machine.model[0] != 0) {
        _ = dl.PutStr("machine  ");
        printNames(dl, ub, &machine.maker, &machine.model);
        if (machine.version[0] != 0) {
            if (startsWithWord(ub, textOf(&machine.version), "version")) {
                _ = Printf(dl, ", %s", .{textOf(&machine.version)});
            } else {
                _ = Printf(dl, ", version %s", .{textOf(&machine.version)});
            }
        }
        if (machineKind(machine.kind)) |kind| _ = Printf(dl, ", %s", .{kind});
        _ = dl.PutStr("\n");
    }
    if (machine.board_maker[0] != 0 or machine.board_model[0] != 0) {
        _ = dl.PutStr("         on a board ");
        printNames(dl, ub, &machine.board_maker, &machine.board_model);
        _ = dl.PutStr("\n");
    }
    if (machine.firmware_vendor[0] != 0 or machine.firmware_version[0] != 0) {
        _ = Printf(dl, "firmware %s%s%s", .{ textOf(&machine.firmware_vendor), spaceBetween(&machine.firmware_vendor, &machine.firmware_version), textOf(&machine.firmware_version) });
        if (machine.firmware_year != 0) {
            _ = Printf(dl, " of %02u.%02u.%u", .{ @as(u32, machine.firmware_day), @as(u32, machine.firmware_month), @as(u32, machine.firmware_year) });
        }
        _ = dl.PutStr("\n");
    }
    if (machine.memory_modules != 0) {
        _ = Printf(dl, "memory   %u module%s", .{ machine.memory_modules, @as([*:0]const u8, if (machine.memory_modules == 1) "" else "s") });
        const mebibytes = machine.memory_bytes >> 20;
        if (mebibytes >= 1024) {
            const tenths = machine.memory_bytes * 10 >> 30;
            if (tenths % 10 == 0) {
                _ = Printf(dl, ", %lu GB", .{tenths / 10});
            } else {
                _ = Printf(dl, ", %lu.%lu GB", .{ tenths / 10, tenths % 10 });
            }
        } else if (mebibytes != 0) {
            _ = Printf(dl, ", %lu MB", .{mebibytes});
        }
        if (machine.memory_kind[0] != 0) _ = Printf(dl, " %s", .{@as([*:0]const u8, @ptrCast(&machine.memory_kind))});
        if (machine.memory_speed != 0) _ = Printf(dl, " at %u MT/s", .{machine.memory_speed});
        _ = dl.PutStr("\n");
    }
}

fn textOf(field: *const [st.MACHINE_TEXT]u8) [*:0]const u8 {
    return @ptrCast(field);
}

/// A maker and a name, a space between them where both say something -
/// or the name alone where it names the maker again, as all of it or as
/// its first word ("GMKtec" and "GMKtec", "HP" and "HP ProDesk 400").
fn printNames(dl: *DosBase, ub: *UtilityBase, maker: *const [st.MACHINE_TEXT]u8, name: *const [st.MACHINE_TEXT]u8) void {
    if (startsWithWord(ub, textOf(name), textOf(maker))) {
        _ = dl.PutStr(textOf(name));
    } else {
        _ = Printf(dl, "%s%s%s", .{ textOf(maker), spaceBetween(maker, name), textOf(name) });
    }
}

/// Whether `text` starts with `word` as a word of its own - all of it,
/// or it and a space after it - letters' case aside; never for an empty
/// word.
fn startsWithWord(ub: *UtilityBase, text: [*:0]const u8, word: [*:0]const u8) bool {
    var length: usize = 0;
    while (word[length] != 0) length += 1;
    if (length == 0 or ub.Strnicmp(text, word, @intCast(length)) != 0) return false;
    return text[length] == 0 or text[length] == ' ';
}

/// A space between two texts where both have something to say.
fn spaceBetween(first: *const [st.MACHINE_TEXT]u8, second: *const [st.MACHINE_TEXT]u8) [*:0]const u8 {
    return if (first[0] != 0 and second[0] != 0) " " else "";
}

/// What a machine's kind is called, where it says one.
fn machineKind(kind: u32) ?[*:0]const u8 {
    return switch (kind) {
        st.MACHINE_DESKTOP => "a desktop",
        st.MACHINE_LAPTOP => "a laptop",
        st.MACHINE_MINI => "a mini PC",
        st.MACHINE_ALL_IN_ONE => "an all-in-one",
        st.MACHINE_TABLET => "a tablet",
        st.MACHINE_SERVER => "a server",
        st.MACHINE_EMBEDDED => "built into another",
        else => null,
    };
}

/// A PCI function's address in the address column: its bus, device and
/// function, after its segment where that is not the first, padded to the
/// column's width.
fn printFunction(dl: *DosBase, function: u32) void {
    const segment = function >> 16;
    var written: i32 = 0;
    if (segment != 0) written = Printf(dl, "%u:", .{segment});
    written += Printf(dl, "%u.%u.%u", .{ function >> 8 & 0xFF, function >> 3 & 0x1F, function & 7 });
    while (written < 10) : (written += 1) _ = dl.PutStr(" ");
    _ = dl.PutStr("  ");
}

/// Every unit of every device that speaks `speaks` - a command set's
/// name, or null for every device that says what it speaks - a line each.
fn printDevices(dl: *DosBase, eb: *ExpansionBase, speaks: ?[*:0]const u8) i32 {
    const devices = expansion.devices;
    var wanted: u32 = 0;
    if (speaks) |name| {
        var length: usize = 0;
        while (name[length] != 0) length += 1;
        wanted = devices.devifByName(name[0..length]);
        if (wanted == 0) {
            _ = Printf(dl, "%s: SPEAKS is one of", .{COMMAND_NAME});
            var set: u32 = 1;
            while (devices.devifName(set)) |known| : (set += 1) _ = Printf(dl, " %s", .{known});
            _ = dl.PutStr("\n");
            return dos.RETURN_ERROR;
        }
    }
    const list = eb.ObtainDeviceUnits(wanted, null) orelse {
        _ = Printf(dl, "%s: not enough memory\n", .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer eb.ReleaseDeviceUnits(list);
    if (list.isEmpty()) {
        _ = dl.PutStr("no device\n");
        return dos.RETURN_WARN;
    }
    _ = dl.PutStr("device                   unit  version  where  speaks                    unit is\n");
    var it = list.iterator();
    while (it.next()) |node| {
        const unit: *const devices.DeviceUnit = @ptrCast(@alignCast(node));
        var sets: [48:0]u8 = @splat(0);
        var at: usize = 0;
        var index: usize = 0;
        while (unit.speaks[index] != 0) : (index += 1) {
            const name = devices.devifName(unit.speaks[index]) orelse "?";
            if (index != 0 and at + 1 < sets.len) {
                sets[at] = ',';
                at += 1;
            }
            var char: usize = 0;
            while (name[char] != 0 and at + 1 < sets.len) : (char += 1) {
                sets[at] = name[char];
                at += 1;
            }
        }
        const where: [*:0]const u8 = if (unit.flags & devices.DUF_ROM != 0) "ROM" else "DEVS:";
        _ = Printf(dl, "%-24s %4u  %3u.%-3u  %-5s  %-24s  %s\n", .{
            unit.node.name.?,
            unit.unit,
            @as(u32, unit.version),
            @as(u32, unit.revision),
            where,
            @as([*:0]const u8, &sets),
            unit.label orelse "-",
        });
    }
    return dos.RETURN_OK;
}

/// Every pad that is held, and by whom. Nothing on a machine without
/// gpio.resource, or a chip without pads.
fn printHolders(sys: *ExecBase, dl: *DosBase) void {
    const gpio = sdk.resources.gpio;
    if (comptime gpio.GPIO_PADS == 0) return;
    const found = sys.OpenResource(gpio.GPIONAME) orelse return;
    const gb: *gpio.GpioBase = @ptrCast(@alignCast(found));

    // The pads the chip has, in order, read down the columns.
    var pads: [gpio.GPIO_PADS]u8 = undefined;
    var count: u32 = 0;
    var pad: u32 = 0;
    while (pad < gpio.GPIO_PADS) : (pad += 1) {
        if (!gpio.padExists(pad)) continue;
        pads[count] = @intCast(pad);
        count += 1;
    }
    const rows = (count + pad_columns - 1) / pad_columns;

    _ = dl.PutStr("\nThe chip's GPIO pins (GPIO0-GPIO48) and which driver has taken\n");
    _ = dl.PutStr("each one.\n\n");
    for (0..pad_columns) |column| {
        if (column != 0) _ = dl.PutStr("  ");
        _ = dl.PutStr("pin held by       ");
    }
    _ = dl.PutStr("\n");
    var row: u32 = 0;
    while (row < rows) : (row += 1) {
        var column: u32 = 0;
        while (column < pad_columns) : (column += 1) {
            const at = column * rows + row;
            if (at >= count) break;
            if (column != 0) _ = dl.PutStr("  ");
            const holder = gb.GPIOOwner(pads[at]) orelse "<not used>";
            _ = Printf(dl, "%3d %-14s", .{ @as(u32, pads[at]), holder });
        }
        _ = dl.PutStr("\n");
    }
}

/// How many columns the pad table has: three fit a 60-character line.
const pad_columns = 3;

/// Every line a part's tags name, as ROLE=GPIO5, ROLE=EXP1, a trailing
/// "~" for one asserted low.
fn printLines(dl: *DosBase, ub: *UtilityBase, tags: ?[*]const utility.TagItem) void {
    var walk = tags;
    var first = true;
    while (ub.NextTagItem(&walk)) |item| {
        const role = st.lineName(item.tag) orelse continue;
        const pin = expansion.BoardPin.of(item.data);
        if (!pin.wired()) continue;
        if (!first) _ = dl.PutStr(" ");
        first = false;
        const where: [*:0]const u8 = switch (pin.kind) {
            pins.BPIN_GPIO => "GPIO",
            pins.BPIN_EXPANDER => "EXP",
            else => "OWN",
        };
        _ = Printf(dl, "%s=%s%d%s", .{ role, where, @as(u32, pin.number), if (pin.active_low != 0) "~" else "" });
    }
    if (first) _ = dl.PutStr("-");
}

fn kindName(kind: u32) [*:0]const u8 {
    return switch (kind) {
        st.PARTKIND_I2CBUS => "i2c bus",
        st.PARTKIND_SDSLOT => "card slot",
        st.PARTKIND_TOUCH => "touch",
        st.PARTKIND_CODEC => "codec",
        st.PARTKIND_AMPLIFIER => "amplifier",
        st.PARTKIND_EXPANDER => "expander",
        st.PARTKIND_PANEL => "panel",
        st.PARTKIND_LED => "led",
        st.PARTKIND_BATTERY => "battery",
        st.PARTKIND_KEYBOARD => "keyboard",
        st.PARTKIND_MOUSE => "mouse",
        st.PARTKIND_NET => "network",
        st.PARTKIND_CAN => "can bus",
        st.PARTKIND_RS485 => "rs-485",
        st.PARTKIND_BUTTON => "button",
        st.PARTKIND_HEADER => "header",
        st.PARTKIND_USB => "usb",
        st.PARTKIND_UART => "uart",
        st.PARTKIND_RTC => "rtc",
        st.PARTKIND_RNG => "rng",
        st.PARTKIND_PCI => "pci",
        st.PARTKIND_DMA => "dma",
        st.PARTKIND_THERMAL => "thermal",
        st.PARTKIND_CRYPTO => "crypto",
        st.PARTKIND_JPEG => "jpeg",
        st.PARTKIND_VIDEODEC => "video decoder",
        st.PARTKIND_FAN => "fan",
        st.PARTKIND_GPU => "gpu",
        st.PARTKIND_POWER => "power",
        st.PARTKIND_FIRMWARE => "firmware",
        st.PARTKIND_BLUETOOTH => "bluetooth",
        st.PARTKIND_VIDEO_BIOS => "video bios",
        st.PARTKIND_PCI_FUNCTION => "function",
        else => "?",
    };
}

fn busName(bus: u32) [*:0]const u8 {
    return switch (bus) {
        st.BUS_I2C => "i2c",
        st.BUS_SPI => "spi",
        st.BUS_I2S => "i2s",
        st.BUS_SDIO => "sdio",
        st.BUS_RMT => "rmt",
        st.BUS_ADC => "adc",
        st.BUS_LCD => "lcd",
        st.BUS_MEMORY => "memory",
        st.BUS_UART => "uart",
        st.BUS_TWAI => "twai",
        st.BUS_RMII => "rmii",
        st.BUS_MIPI_DSI => "mipi-dsi",
        st.BUS_PCI => "pci",
        st.BUS_RGMII => "rgmii",
        st.BUS_PORT => "port",
        else => "?",
    };
}

fn psramMode(mode: usize) [*:0]const u8 {
    return switch (mode) {
        st.PSRAM_QUAD => "quad",
        st.PSRAM_OCTAL => "octal",
        else => "?",
    };
}

fn console(which: usize) [*:0]const u8 {
    return switch (which) {
        st.CONSOLE_USBJTAG => "the USB port",
        st.CONSOLE_UART0 => "UART0",
        else => "?",
    };
}
