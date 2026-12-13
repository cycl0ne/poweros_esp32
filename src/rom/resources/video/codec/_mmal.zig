// SPDX-License-Identifier: MPL-2.0
//! What the two sessions on the VideoCore's firmware share - the H.264
//! decoder's (`decoder/_mmal.zig`) and the encoder's
//! (`encoder/_mmal.zig`): which buffers the firmware gives back bring
//! bytes after them, and what its answers' statuses mean.
//!
//! **A buffer's bytes follow its message, in the order the messages
//! came.** The firmware follows every buffer it gives back that holds
//! bytes by a bulk of them: an output buffer it wrote, an input buffer
//! it hands back with a length, and an empty buffer that ends the stream
//! (eight bytes all the same). A buffer of up to 128 bytes may carry them
//! in its message instead, and then no bulk follows. The firmware pairs
//! its bulks with the ARM's in the order both were put out, so a session
//! takes them in the order the messages came: one whose bytes cannot be
//! taken yet - no frame or packet free for them - holds every later one
//! that brings bytes behind it. One that brings none is dealt with at
//! once. A bulk left untaken holds the firmware up for good: it sends
//! nothing more on the service, and its component is not freed.
//!
//! **An event** (EVENT_TO_HOST) carries up to 256 bytes in its message,
//! and a longer one is to bring the rest in a bulk after it. The one
//! such event seen - a packet the encoder's firmware gave back as an
//! event (`encoder/_mmal.zig`) - had no bulk among the buffers' after
//! it: theirs paired as before. No bulk is taken for an event here.

const sdk = @import("sdk");
const mmal = sdk.hardware.mmal;

/// The bytes that follow `message` - a buffer the firmware gave back - as
/// a bulk: a whole number of words; 0 when none do.
pub fn bulkOf(message: *const mmal.BufferMessage) u32 {
    if (message.is_zero_copy != 0 or message.payload_in_message != 0) return 0;
    if (message.buffer.length != 0) return mmal.bulkBytes(message.buffer.length);
    return if (message.buffer.flags & mmal.BUFFER_FLAG_EOS != 0) 8 else 0;
}

/// What an answer's status says, for the log.
pub fn statusName(status: u32) [*:0]const u8 {
    return switch (status) {
        mmal.STATUS_SUCCESS => "done",
        mmal.STATUS_ENOMEM => "out of its memory",
        mmal.STATUS_ENOSPC => "out of room",
        mmal.STATUS_EINVAL => "not valid",
        mmal.STATUS_ENOSYS => "not done by it",
        mmal.STATUS_ENOENT => "not found",
        mmal.STATUS_ENXIO => "no such device",
        mmal.STATUS_EIO => "no answer",
        mmal.STATUS_ESPIPE => "not seekable",
        mmal.STATUS_ECORRUPT => "corrupt",
        mmal.STATUS_ENOTREADY => "not ready",
        mmal.STATUS_ECONFIG => "not configured",
        mmal.STATUS_EISCONN => "already connected",
        mmal.STATUS_ENOTCONN => "not connected",
        mmal.STATUS_EAGAIN => "busy",
        mmal.STATUS_EFAULT => "a bad address",
        else => "unknown",
    };
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "the bytes after a buffer given back: its length to whole words, eight for an empty end, none in the message" {
    var message: mmal.BufferMessage = .{ .h = .{ .type = mmal.MSG_BUFFER_TO_HOST } };
    try testing.expectEqual(@as(u32, 0), bulkOf(&message));
    message.buffer.length = 13;
    try testing.expectEqual(@as(u32, 16), bulkOf(&message));
    message.payload_in_message = 13;
    try testing.expectEqual(@as(u32, 0), bulkOf(&message));
    message.payload_in_message = 0;
    message.buffer.length = 0;
    message.buffer.flags = mmal.BUFFER_FLAG_EOS;
    try testing.expectEqual(@as(u32, 8), bulkOf(&message));
    message.is_zero_copy = 1;
    try testing.expectEqual(@as(u32, 0), bulkOf(&message));
    try testing.expectEqualStrings("out of its memory", @import("std").mem.span(statusName(mmal.STATUS_ENOMEM)));
}
