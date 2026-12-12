// SPDX-License-Identifier: MIT
//! Socket options: the one place where C's layout and the stack's
//! differ. SO_RCVTIMEO and SO_SNDTIMEO are a `struct timeval` to a C
//! program - two 64-bit numbers - and a TimeVal of two 32-bit ones to
//! the stack. Every other option goes through as it is: an `int`, a
//! `struct linger`, an `ip_mreq`.

const sdk = @import("sdk");
const libc = sdk.libc;
const bsd = sdk.bsdsocket;

/// Whether an option's value is a time.
pub fn isTime(level: c_int, option: c_int) bool {
    return level == bsd.SOL_SOCKET and (option == bsd.SO_RCVTIMEO or option == bsd.SO_SNDTIMEO);
}

/// C's time as the stack's. Null for one that is negative, not whole,
/// or longer than the stack counts.
pub fn toStack(time: libc.timeval) ?bsd.timeval {
    if (time.tv_sec < 0 or time.tv_sec > 0xFFFF_FFFF) return null;
    if (time.tv_usec < 0 or time.tv_usec >= 1_000_000) return null;
    return .{ .secs = @intCast(time.tv_sec), .micro = @intCast(time.tv_usec) };
}

/// The stack's time as C's.
pub fn fromStack(time: bsd.timeval) libc.timeval {
    return .{ .tv_sec = time.secs, .tv_usec = time.micro };
}
