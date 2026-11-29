// SPDX-License-Identifier: MIT
//! powerbutton: each press of the power button said, the machine left
//! running. power.resource does no more than tell while a program asks
//! to be told (AddPowerNotify), so a press neither stops the drives nor
//! turns the machine off for as long as this runs: for a machine a test
//! reaches over the network, whose button may be pressed - or said
//! pressed by its firmware - with nobody in front of it.
//!
//!   powerbutton              each press said, until Ctrl-C
//!
//! Each press is said on the output and in the system log, so that one
//! started with `Run >NIL:` says it too. Built against the SDK only.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const power = sdk.resources.power;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const PowerBase = sdk.interface.power.PowerBase;
const Printf = dos.stdio.Printf;

const NAME = "powerbutton";
const VERSION_STRING = "\x00$VER: powerbutton 1.0 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "";

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    // A resource is never closed: OpenResource only finds it.
    const pb: *PowerBase = @ptrCast(sys.OpenResource(power.POWERNAME) orelse {
        _ = Printf(dl, "no %s: this machine has no power button to hear\n", .{power.POWERNAME});
        return dos.RETURN_WARN;
    });
    const bit = sys.AllocSignal(-1);
    if (bit < 0) {
        _ = dl.PutStr("no signal free to be told with\n");
        return dos.RETURN_FAIL;
    }
    defer sys.FreeSignal(bit);
    const pressed_signal = @as(u32, 1) << @intCast(bit);
    const request = pb.AddPowerNotify(sys.FindTask(null).?, pressed_signal) orelse {
        _ = dl.PutStr("power.resource hears no button on this machine\n");
        return dos.RETURN_WARN;
    };
    defer pb.RemPowerNotify(request);
    _ = dl.PutStr("the power button's presses, the machine left running - Ctrl-C ends it\n");
    var presses: u32 = 0;
    while (true) {
        const got = sys.Wait(pressed_signal | exec.SIGBREAKF_CTRL_C);
        if (got & pressed_signal != 0) {
            presses += 1;
            _ = Printf(dl, "the power button was pressed (%u)\n", .{presses});
            exec.klog(sys, exec.LOG_INFO, "powerbutton: the power button was pressed (%u)\n", .{presses});
        }
        if (got & exec.SIGBREAKF_CTRL_C != 0) break;
    }
    _ = dl.PrintFault(dos.ERROR_BREAK, null);
    return dos.RETURN_OK;
}
