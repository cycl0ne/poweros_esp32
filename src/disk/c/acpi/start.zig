// SPDX-License-Identifier: MIT
//! START and RETRY: the firmware's own code started by acpi.resource
//! (StartAcpi), behind a file that says a start is under way.
//!
//! ENVARC:Sys/acpi.trying is written before the start and deleted once
//! the start has come back, whatever it answered, so a file found there
//! is a start that never came back - a method that stopped the machine.
//! START then says so and starts nothing, and the machine comes up as it
//! does without the firmware's code; RETRY deletes the file and starts
//! again. The file's handler is asked to put it on the medium before the
//! start begins (ACTION_FLUSH): a file system may keep a change back for
//! a moment, and a start that stopped the machine within it would leave
//! no file. Where the file cannot be written the start goes on, and says
//! that a start that does not come back is tried again at the next. A
//! machine without acpi.resource has nothing to start, and nothing is
//! written; nor is anything where the code is started already
//! (IsAcpiStarted): START and RETRY say so, and leave the file as it is.
//!
//! Those two - a start not tried, a file not written - are put in the
//! system log as well, marked "Acpi:": the startup-sequence runs START
//! with its output on NIL:, and C:Log is where a machine reached over
//! the network is read. What the start itself did, the resource says
//! there.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const acpi = sdk.resources.acpi;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const Printf = dos.stdio.Printf;

/// The file a start under way leaves.
pub const TRYING_FILE = "ENVARC:Sys/acpi.trying";

/// acpi.resource's base; null on a machine without it. A resource is
/// never closed: OpenResource only finds it.
pub fn resourceOf(sys: *ExecBase) ?*AcpiBase {
    return @ptrCast(sys.OpenResource(acpi.ACPINAME) orelse return null);
}

/// START, or RETRY where `again`: the command's return code.
pub fn start(sys: *ExecBase, dl: *DosBase, again: bool) i32 {
    const ab = resourceOf(sys) orelse {
        _ = dl.PutStr("no acpi.resource: there is no firmware code to start on this machine\n");
        return dos.RETURN_WARN;
    };
    if (ab.IsAcpiStarted()) {
        _ = dl.PutStr("the firmware's code is started already: C:Log says what its start did\n");
        return dos.RETURN_OK;
    }
    if (again) {
        _ = dl.DeleteFile(TRYING_FILE);
    } else if (exists(dl)) {
        said(sys, dl, "the last start of the firmware's code did not come back (%s): not tried again - Acpi RETRY tries it\n", .{@as([*:0]const u8, TRYING_FILE)});
        return dos.RETURN_WARN;
    }
    const marked = mark(dl);
    if (!marked) said(sys, dl, "%s could not be written: a start that does not come back is tried again at the next\n", .{@as([*:0]const u8, TRYING_FILE)});
    const err = ab.StartAcpi();
    if (marked) _ = dl.DeleteFile(TRYING_FILE);
    switch (err) {
        acpi.ACPIERR_OK => {
            _ = dl.PutStr("the firmware's code is started: C:Log says what it did\n");
            return dos.RETURN_OK;
        },
        acpi.ACPIERR_NO_TABLES => {
            _ = dl.PutStr("the firmware has no tables of code: nothing to start\n");
            return dos.RETURN_WARN;
        },
        acpi.ACPIERR_NO_MODE => {
            _ = dl.PutStr("the machine would not go into ACPI mode, and nothing of the firmware's was run: C:Log says why\n");
            return dos.RETURN_ERROR;
        },
        acpi.ACPIERR_NO_MEMORY => {
            _ = dl.PutStr("acpi.resource had no memory for the firmware's names\n");
            return dos.RETURN_FAIL;
        },
        else => {
            _ = Printf(dl, "acpi.resource did not start the firmware's code (%u)\n", .{err});
            return dos.RETURN_FAIL;
        },
    }
}

/// `format` said on the console, and in the system log as a warning.
fn said(sys: *ExecBase, dl: *DosBase, comptime format: [:0]const u8, args: anytype) void {
    _ = Printf(dl, format, args);
    exec.klog(sys, exec.LOG_WARNING, "Acpi: " ++ format, args);
}

/// Whether the file a start under way leaves is there.
fn exists(dl: *DosBase) bool {
    const file = dl.Open(TRYING_FILE, dos.MODE_OLDFILE) orelse return false;
    _ = dl.Close(file);
    return true;
}

/// The file written, before the start, and its handler asked to put it
/// on the medium once it is closed; false where it could not be written.
fn mark(dl: *DosBase) bool {
    const file = dl.Open(TRYING_FILE, dos.MODE_NEWFILE) orelse return false;
    const handler = file.task;
    const line = "acpi.resource's start\n";
    const written = dl.Write(file, line, line.len);
    const closed = dl.Close(file);
    if (handler) |port| _ = dl.DoPkt(port, @intFromEnum(dos.ActionCode.flush), 0, 0, 0, 0, 0);
    return written == line.len and closed;
}
