// SPDX-License-Identifier: MIT
//! Temperature: the machine's temperatures and fans, as thermal.resource
//! reads them. Built against the SDK only.
//!
//!   Temperature [WATCH/S]
//!
//!   Temperature         each sensor's reading, and its hot and critical
//!                       temperatures, each where it has one; then each
//!                       fan's speed, or how hard it is driven
//!   Temperature WATCH   the same again whenever a sensor passes one of
//!                       them, until Ctrl-C
//!
//! The sensors are the board's and the thermal zones the firmware's code
//! describes, named by their path; the fans the same. On a machine
//! without a sensor it says so, and returns WARN, so a script can ask
//! `If WARN`.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const thermal = sdk.resources.thermal;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const ThermalBase = sdk.interface.thermal.ThermalBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Temperature";
const VERSION_STRING = "\x00$VER: Temperature 1.2 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "WATCH/S";
const arg_watch = 0;

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    // A resource is never closed: OpenResource only finds it.
    const tb: *ThermalBase = @ptrCast(@alignCast(sys.OpenResource(thermal.THERMALNAME) orelse {
        _ = Printf(dl, "No %s\n", .{thermal.THERMALNAME});
        return dos.RETURN_WARN;
    }));
    if (!isUnit(tb, 0)) {
        _ = Printf(dl, "This machine has no temperature sensor\n", .{});
        showFans(dl, tb, widthOf(tb));
        return dos.RETURN_WARN;
    }
    if (argv[arg_watch] == 0) {
        showAll(dl, tb);
        return dos.RETURN_OK;
    }

    const bit = sys.AllocSignal(-1);
    if (bit < 0) return dos.RETURN_FAIL;
    defer sys.FreeSignal(bit);
    const changed = @as(u32, 1) << @intCast(bit);
    const notify = tb.AddThermalNotify(sys.FindTask(null).?, changed) orelse return dos.RETURN_FAIL;
    defer tb.RemThermalNotify(notify);
    showAll(dl, tb);
    while (true) {
        const got = sys.Wait(changed | exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) break;
        showAll(dl, tb);
    }
    return dos.RETURN_OK;
}

/// The longest name a column of names is as wide as: a longer one has
/// the column moved on for its line alone.
const max_width = 31;
/// What a column of names is filled out with.
const spaces = " " ** max_width;

/// A line a sensor, unit 0 on, until the resource has no more; then a
/// line a fan.
fn showAll(dl: *DosBase, tb: *ThermalBase) void {
    const width = widthOf(tb);
    var unit: u32 = 0;
    while (true) : (unit += 1) {
        var state: thermal.ThermalState = .{};
        const measured = tb.ReadTemperature(unit, &state);
        if (!measured and isEmpty(&state)) break;
        show(dl, &state, measured, width);
    }
    showFans(dl, tb, width);
}

/// A line a fan, unit 0 on, until the resource has no more: its speed,
/// or how hard it is driven.
fn showFans(dl: *DosBase, tb: *ThermalBase, width: u32) void {
    var unit: u32 = 0;
    while (true) : (unit += 1) {
        var state: thermal.FanState = .{};
        const read = tb.ReadFan(unit, &state);
        const name = state.name orelse break;
        printName(dl, name, width);
        if (!read) {
            _ = Printf(dl, "no reading\n", .{});
        } else if (state.flags & thermal.FANF_SPEED != 0) {
            _ = Printf(dl, "%lu rpm\n", .{@as(u64, state.rpm)});
        } else {
            _ = Printf(dl, "driven at %lu %%\n", .{@as(u64, state.percent)});
        }
    }
}

/// Whether the resource has a sensor at `unit`.
fn isUnit(tb: *ThermalBase, unit: u32) bool {
    var state: thermal.ThermalState = .{};
    return tb.ReadTemperature(unit, &state) or !isEmpty(&state);
}

/// Whether a sensor's state is what one past the last is: no name and
/// no limits.
fn isEmpty(state: *const thermal.ThermalState) bool {
    return state.name == null and state.hot_millicelsius == 0 and state.critical_millicelsius == 0;
}

/// The width of the names' column: the longest name of a sensor or a
/// fan and two spaces, at least 12, at most `max_width`.
fn widthOf(tb: *ThermalBase) u32 {
    var width: u32 = 12;
    var unit: u32 = 0;
    while (true) : (unit += 1) {
        var state: thermal.ThermalState = .{};
        const measured = tb.ReadTemperature(unit, &state);
        if (!measured and isEmpty(&state)) break;
        width = @max(width, lengthOf(state.name orelse sensor_name) + 2);
    }
    unit = 0;
    while (true) : (unit += 1) {
        var state: thermal.FanState = .{};
        _ = tb.ReadFan(unit, &state);
        width = @max(width, lengthOf(state.name orelse break) + 2);
    }
    return @min(width, max_width);
}

fn lengthOf(text: [*:0]const u8) u32 {
    var length: u32 = 0;
    while (text[length] != 0) length += 1;
    return length;
}

/// `name`, filled out to `width`.
fn printName(dl: *DosBase, name: [*:0]const u8, width: u32) void {
    const length = lengthOf(name);
    const fill = if (length < width) width - length else 1;
    _ = Printf(dl, "%s%s", .{ name, spaces[max_width - @min(fill, max_width) ..].ptr });
}

/// What a sensor without a name is called.
const sensor_name = "Sensor";

/// One line: the sensor's name, its reading and how it stands to its
/// limits.
fn show(dl: *DosBase, state: *const thermal.ThermalState, measured: bool, width: u32) void {
    printName(dl, state.name orelse sensor_name, width);
    if (!measured) {
        _ = Printf(dl, "no reading", .{});
    } else {
        printDegrees(dl, state.millicelsius);
        if (state.flags & thermal.THERMF_CRITICAL != 0) {
            _ = Printf(dl, "  CRITICAL", .{});
        } else if (state.flags & thermal.THERMF_HOT != 0) {
            _ = Printf(dl, "  hot", .{});
        }
    }
    const hot = state.hot_millicelsius != 0;
    const critical = state.critical_millicelsius != 0;
    if (hot or critical) {
        _ = Printf(dl, "   (", .{});
        if (hot) {
            _ = Printf(dl, "hot at ", .{});
            printDegrees(dl, state.hot_millicelsius);
        }
        if (hot and critical) _ = Printf(dl, ", ", .{});
        if (critical) {
            _ = Printf(dl, "critical at ", .{});
            printDegrees(dl, state.critical_millicelsius);
        }
        _ = Printf(dl, ")", .{});
    }
    _ = Printf(dl, "\n", .{});
}

/// Thousandths of a degree as degrees with one decimal, rounded.
fn printDegrees(dl: *DosBase, millicelsius: i32) void {
    const negative = millicelsius < 0;
    const tenths: u32 = (@abs(millicelsius) + 50) / 100;
    const sign: [*:0]const u8 = if (negative and tenths != 0) "-" else "";
    _ = Printf(dl, "%s%lu.%lu °C", .{ sign, @as(u64, tenths / 10), @as(u64, tenths % 10) });
}
