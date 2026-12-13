// SPDX-License-Identifier: MPL-2.0
//! SetSourcePri: Move a source to where a priority places it on the list.

const sdk = @import("sdk");
const rta = sdk.rta;
const RtaBase = @import("../rta.zig").RtaBase;

/// Gives a source another priority, and with it another place on the
/// list.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSourcePri(rb: *RtaBase, source: *rta.AudioSource, pri: i8) i8
/// ```
///
/// SINCE: 1.7. LVO -168.
///
/// INPUTS:
/// - `source` - the source.
/// - `pri` - its priority from now on, as `RTAA_Priority` gives one at
///   `CreateSourceTagList`.
///
/// RESULT:
/// The priority it had.
///
/// BEHAVIOR:
/// The source is taken off the list and put back where `pri` places it:
/// before every source of a lower priority, after those of the same
/// one, as a source just made is. So `NextSource` walks it in its new
/// place from then on, and the first source - the way in audio.device
/// records from - may be another. A source deleted while it is started,
/// already off the list (`AUDIOSRCF_GONE`), only has its priority
/// changed.
///
/// A source that is started goes on as it was: what records from it is
/// not told, and records from it until it stops it.
///
/// CONTEXT:
/// - Waits: yes, while another task holds the list.
/// - Interrupts: no.
/// - Locks: no spinlock may be held: it waits for a lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. `source` must still be one, which the caller
/// agrees on with any task that may delete it - its driver, which made
/// it, is the one that calls this.
///
/// NOTES:
/// For a driver whose part can tell what is plugged into it: a
/// microphone plugged into a jack after the start rises above the
/// microphone built into the machine, and falls below it again once it
/// is pulled out (`SetSourcePlugged` says which it is).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextSource`, `SetSourcePlugged`, `CreateSourceTagList`
///
/// EXAMPLES:
/// ```zig
/// _ = rb.SetSourcePri(source, if (plugged) 30 else -10);
/// ```
pub fn SetSourcePri(rb: *RtaBase, source: *rta.AudioSource, pri: i8) i8 {
    const sys = rb.sys_base;
    sys.ObtainSemaphore(&rb.sink_lock);
    defer sys.ReleaseSemaphore(&rb.sink_lock);
    const was = source.node.pri;
    if (@atomicLoad(u32, &source.flags, .acquire) & rta.sources.AUDIOSRCF_GONE != 0) {
        source.node.pri = pri;
        return was;
    }
    sys.Remove(&source.node);
    source.node.pri = pri;
    sys.Enqueue(&rb.sources, &source.node);
    return was;
}
