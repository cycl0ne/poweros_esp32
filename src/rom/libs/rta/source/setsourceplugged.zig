// SPDX-License-Identifier: MPL-2.0
//! SetSourcePlugged: Say whether something is plugged into a source's jack.

const sdk = @import("sdk");
const rta = sdk.rta;
const RtaBase = @import("../rta.zig").RtaBase;

/// Says whether something is plugged into the jack a source is on.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSourcePlugged(rb: *RtaBase, source: *rta.AudioSource, plugged: bool) bool
/// ```
///
/// SINCE: 1.7. LVO -172.
///
/// INPUTS:
/// - `source` - the source.
/// - `plugged` - whether something is plugged in.
///
/// RESULT:
/// Whether something was plugged in before: `AUDIOSRCF_UNPLUGGED` was
/// clear.
///
/// BEHAVIOR:
/// `AUDIOSRCF_UNPLUGGED` is cleared for `plugged` and set for its
/// opposite, the rest of the flags left as they are. A source starts
/// plugged in - a part with no jack, a microphone built into the
/// machine, a USB microphone, always is - and its driver says otherwise
/// where its part can tell. Nothing else changes: a source with nothing
/// plugged in can still be started, and records silence; where it stands
/// on the list is its priority's (`SetSourcePri`).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: any.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. `source` must still be one, as for
/// `SetSourcePri`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetSourcePri`, `NextSource`
///
/// EXAMPLES:
/// ```zig
/// const was = rb.SetSourcePlugged(source, false);
/// ```
pub fn SetSourcePlugged(_: *RtaBase, source: *rta.AudioSource, plugged: bool) bool {
    const flag = rta.sources.AUDIOSRCF_UNPLUGGED;
    const before = if (plugged)
        @atomicRmw(u32, &source.flags, .And, ~flag, .acq_rel)
    else
        @atomicRmw(u32, &source.flags, .Or, flag, .acq_rel);
    return before & flag == 0;
}
