// SPDX-License-Identifier: MIT
//! filmsound's clock at a playback rate (videocodec.datatype 1.4's
//! `VDTA_PlaybackRate`): the time heard goes on at the rate between the
//! device's steps, and a change of rate takes it on from where it is.

const std = @import("std");
const Clock = @import("../filmsound.zig").Clock;
const testing = std.testing;

test "at twice the rate the time heard goes on twice as fast between the device's steps" {
    var clock: Clock = .{};
    clock.setRate(0x20000, 0);
    try testing.expectEqual(@as(i64, 0), clock.at(0, 0));
    // A step of 512 frames played at 48 kHz, 10.667 ms, is 21.333 ms of
    // the film at twice the rate.
    try testing.expectEqual(@as(i64, 21_334), clock.at(21_333, 10_667));
    try testing.expectEqual(@as(i64, 31_334), clock.at(21_333, 15_667));
    // No further than a step of the film's time while the position stands.
    try testing.expectEqual(@as(i64, 42_666), clock.at(21_333, 40_000));
}

test "a change of rate goes on from where the time has come to, its step scaled" {
    var clock: Clock = .{};
    _ = clock.at(0, 0);
    try testing.expectEqual(@as(i64, 10_000), clock.at(10_000, 10_000));
    clock.setRate(0x8000, 10_000);
    // Half as fast from 10 ms on; its step half as long in the film.
    try testing.expectEqual(@as(i64, 12_000), clock.at(10_000, 14_000));
    try testing.expectEqual(@as(i64, 15_000), clock.at(10_000, 30_000));
    // At 1 again: as the clock always went.
    clock.setRate(0x10000, 30_000);
    try testing.expectEqual(@as(i64, 15_000), clock.at(15_000, 30_000));
    try testing.expectEqual(@as(i64, 17_000), clock.at(15_000, 32_000));
}
