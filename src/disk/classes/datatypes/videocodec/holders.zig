// SPDX-License-Identifier: MIT
//! The picture that is up, held by those drawing it (`Data.readers`): a
//! page draws its tiles on several cores at once, each holding it, and
//! the player's process - waiting to put the next picture in its place
//! (`Data.wake_on_free`) - is woken by the last to let go, and by it
//! alone. The count is kept under `Data.lock`; these are the steps taken
//! while it is held.

/// One holder let go: true when it is the last and the process waits, so
/// that this holder - and no other - wakes it.
pub fn release(readers: *u8, wake_on_free: *bool) bool {
    readers.* -= 1;
    const tell = readers.* == 0 and wake_on_free.*;
    if (tell) wake_on_free.* = false;
    return tell;
}

const testing = @import("std").testing;

test "three cores drawing the picture: the process is woken by the last to let go, once" {
    var readers: u8 = 3;
    var waits = true;
    try testing.expect(!release(&readers, &waits));
    try testing.expect(waits);
    try testing.expect(!release(&readers, &waits));
    try testing.expect(waits);
    try testing.expect(release(&readers, &waits));
    try testing.expect(!waits);
    try testing.expectEqual(@as(u8, 0), readers);
}

test "a holder letting go while the process does not wait wakes nothing" {
    var readers: u8 = 1;
    var waits = false;
    try testing.expect(!release(&readers, &waits));
    try testing.expectEqual(@as(u8, 0), readers);
}
