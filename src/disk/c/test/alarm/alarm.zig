// SPDX-License-Identifier: MIT
//! alarm: the machine set to be woken some seconds from now, as
//! `Shutdown WAKE` sets it, and left running - a test of the wake on a
//! machine a test reaches over the network, which nobody is there to
//! switch on again. The clock's alarm comes while the machine runs, and
//! where the firmware's code serves it acpi.resource says so in the log
//! and `Acpi EVENTS` counts it: the clock, the alarm's event and the
//! machine's waking on it as an off would have them. The wake is taken
//! away as this ends.
//!
//!   alarm SECONDS/N/A
//!
//!   alarm 60          the alarm in a minute, waited for, then taken away
//!
//! Built against the SDK only.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const power = sdk.resources.power;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const PowerBase = sdk.interface.power.PowerBase;
const rdargs = dos.rdargs;
const Printf = dos.stdio.Printf;

const NAME = "alarm";
const VERSION_STRING = "\x00$VER: alarm 1.0 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "SECONDS/N/A";

/// How long past the alarm this waits before it takes the wake away: the
/// log's line comes from acpi.resource's task, a moment after the alarm.
const AFTER_SECONDS = 5;
const ticks_per_second = 50;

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
    const seconds = rdargs.number(argv[0]) orelse 0;
    if (seconds <= 0) {
        _ = Printf(dl, "%s: the alarm has to be ahead\n", .{NAME});
        return dos.RETURN_ERROR;
    }

    // A resource is never closed: OpenResource only finds it.
    const pb: *PowerBase = @ptrCast(sys.OpenResource(power.POWERNAME) orelse {
        _ = Printf(dl, "no %s on this machine\n", .{power.POWERNAME});
        return dos.RETURN_WARN;
    });
    if (pb.PowerAbilities() & power.POWERF_WAKE == 0) {
        _ = Printf(dl, "%s: this machine cannot be woken at a time\n", .{NAME});
        return dos.RETURN_WARN;
    }
    const ahead: u32 = @intCast(seconds);
    switch (pb.SetPowerWake(ahead)) {
        power.POWERERR_OK => {},
        power.POWERERR_TOO_FAR => {
            _ = Printf(dl, "%s: %u s is further ahead than the clock's alarm reaches\n", .{ NAME, ahead });
            return dos.RETURN_WARN;
        },
        else => {
            _ = Printf(dl, "%s: the clock did not take the alarm\n", .{NAME});
            return dos.RETURN_FAIL;
        },
    }
    defer _ = pb.SetPowerWake(0);
    _ = Printf(dl, "the clock's alarm in %u s, the machine left running - Ctrl-C takes it away\n", .{ahead});
    exec.klog(sys, exec.LOG_INFO, "alarm: the clock's alarm in %u s\n", .{ahead});

    var left: u32 = ahead + AFTER_SECONDS;
    while (left > 0) : (left -= 1) {
        if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
            _ = dl.PrintFault(dos.ERROR_BREAK, null);
            return dos.RETURN_WARN;
        }
        dl.Delay(ticks_per_second);
    }
    _ = dl.PutStr("the alarm's time is past, and the wake is taken away\n");
    return dos.RETURN_OK;
}
