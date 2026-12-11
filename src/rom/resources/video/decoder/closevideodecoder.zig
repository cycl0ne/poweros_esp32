// SPDX-License-Identifier: MPL-2.0
//! CloseVideoDecoder: a decoder ended, its frames with it.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const Decoder = @import("_decoder.zig").Decoder;
const Session = @import("../video_init.zig").Session;
const engine = @import("../video_init.zig").engine;
const sessions = @import("../video_init.zig").sessions;

/// Closes a decoder OpenVideoDecoder made.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseVideoDecoder(vb: *VideoBase, decoder: ?*VideoDecoder) void
/// ```
///
/// SINCE: 1.0. LVO -12.
///
/// INPUTS:
/// - `decoder` - the decoder; null is left alone.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// A picture the chip is still decoding for it is waited for, what is
/// queued dropped, its instance ended on the chip, and its memory freed -
/// the stream's ring, the work buffer and every frame. The chip itself
/// keeps running, for the next decoder.
///
/// CONTEXT:
/// - Waits: yes, for the chip. - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: a Task will do.
///
/// OWNERSHIP:
/// The decoder is gone, and so are the frames it handed out, given back
/// or not: nothing may read them afterwards.
///
/// NOTES:
/// When the chip will not end the instance, its memory is kept, as the
/// chip may still write into it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoDecoder`
///
/// EXAMPLES:
/// ```zig
/// defer vb.CloseVideoDecoder(decoder);
/// ```
pub fn CloseVideoDecoder(vb: *VideoBase, decoder: ?*types.VideoDecoder) void {
    const handle = decoder orelse return;
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    if (comptime sessions) {
        const s = Session.of(handle);
        s.end();
        vb.decoders[s.slot] = null;
        sys.FreeMem(@ptrCast(s), @sizeOf(Session));
        return;
    }
    const d = Decoder.of(handle);
    d.end();
    sys.Disable();
    vb.decoders[d.instance.id] = null;
    sys.Enable();
    sys.FreeMem(@ptrCast(d), @sizeOf(Decoder));
}
