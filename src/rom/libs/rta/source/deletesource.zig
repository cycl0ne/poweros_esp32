// SPDX-License-Identifier: MPL-2.0
//! DeleteSource: Give a source back.

const sdk = @import("sdk");
const exec = sdk.exec;
const rta = sdk.rta;
const RtaBase = @import("../rta.zig").RtaBase;
const err = rta.errors;
const _source = @import("_source.zig");

/// Gives a source back.
///
/// SYNOPSIS:
/// ```zig
/// fn DeleteSource(rb: *RtaBase, source: ?*rta.AudioSource) void
/// ```
///
/// SINCE: 1.3. LVO -132.
///
/// INPUTS:
/// - `source` - the source. Null does nothing.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The source leaves the list, the driver's `destroy` is called, and the
/// source is freed. Since 1.6, one that is started - something records
/// from it - leaves the list at once and is marked `AUDIOSRCF_GONE`, and
/// the task that started it is signalled with the signal it gave
/// `StartSource`; the rest happens when that task stops it
/// (`StopSource`). Until then the driver's operations are still called.
/// Before 1.6 a started source was refused, `RTAERR_IN_USE`.
///
/// CONTEXT:
/// - Waits: yes, while another task holds the list, and if the driver
///   does.
/// - Interrupts: no.
/// - Locks: no spinlock may be held: it waits for a lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The source is the caller's no more: it may not be used after, though
/// one that was started stays allocated until it is stopped. Its driver,
/// and the line it named, are one handle less once it is freed.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateSourceTagList`, `StopSource`
///
/// EXAMPLES:
/// ```zig
/// rb.DeleteSource(source);
/// ```
pub fn DeleteSource(rb: *RtaBase, source: ?*rta.AudioSource) void {
    const gone = source orelse return;
    const sys = rb.sys_base;
    if (gone.flags & rta.sources.AUDIOSRCF_GONE == 0) {
        sys.ObtainSemaphore(&rb.sink_lock);
        sys.Remove(&gone.node);
        sys.ReleaseSemaphore(&rb.sink_lock);
    }
    if (_source.running(gone)) {
        // Recorded from: it goes once its recorder stops it, and the
        // recorder is told.
        _ = @atomicRmw(u32, &gone.flags, .Or, rta.sources.AUDIOSRCF_GONE, .acq_rel);
        const private = _source.privateOf(gone);
        if (private.task) |task| sys.Signal(task, private.signal_mask);
        return;
    }
    if (gone.ops) |ops| {
        if (ops.destroy) |destroy| destroy(gone);
    }

    if (gone.transport) |io| {
        if (io.open_cnt != 0) io.open_cnt -= 1;
    }
    if (gone.driver) |driver| {
        if (driver.open_cnt != 0) driver.open_cnt -= 1;
    }
    if (gone.instance) |instance| sys.FreeVec(instance);
    sys.FreeVec(_source.privateOf(gone));
}
