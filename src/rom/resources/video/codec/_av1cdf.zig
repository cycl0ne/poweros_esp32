// SPDX-License-Identifier: MIT
//
// Copyright Advanced Micro Devices, Inc.
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files (the "Software"),
// to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense,
// and/or sell copies of the Software, and to permit persons to whom the
// Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL
// THE COPYRIGHT HOLDER(S) OR AUTHOR(S) BE LIABLE FOR ANY CLAIM, DAMAGES OR
// OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
// ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
// OTHER DEALINGS IN THE SOFTWARE.
//
//! The default CDF table an AMD graphics device's video encoder starts an
//! AV1 frame from - a key frame, an error resilient one - in the form its
//! firmware reads: four blocks of 20480 bytes, each 19552 bytes of
//! probabilities and then padding, alike but for their first 12900 - the
//! coefficients', of which the standard has four sets, chosen by
//! base_q_idx. The firmware is handed it whole, in
//! the device's memory, with every AV1 picture (`codec/_vcnenc.zig`'s
//! CDF package). `av1_cdf.bin` holds it as it is.

/// The table, 81920 bytes.
pub const table: *const [81920]u8 = @embedFile("av1_cdf.bin");

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");

test "the default CDF table: its size, and its bytes as they were taken" {
    try std.testing.expectEqual(@as(usize, 81920), table.len);
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(table, &digest, .{});
    const want = [32]u8{
        0x61, 0x4a, 0x08, 0x06, 0xfe, 0x85, 0x33, 0xc5, 0xe1, 0x20, 0xab, 0x06, 0xbe, 0x91, 0xec, 0x8a,
        0x43, 0xd1, 0xe7, 0x11, 0xd1, 0x7d, 0xaa, 0xf5, 0x61, 0x8c, 0x04, 0x3f, 0x74, 0x35, 0x30, 0xe5,
    };
    try std.testing.expectEqualSlices(u8, &want, &digest);
}
