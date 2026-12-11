// SPDX-License-Identifier: MIT
//! VideoLevelName: a stream's level said as its codec names it.

const sdk = @import("sdk");
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;

/// Says a stream's level as its codec names it, from the number the
/// stream carries.
///
/// SYNOPSIS:
/// ```zig
/// fn VideoLevelName(base: *VideoCodecBase, codec: u32, level: u32) [*:0]const u8
/// ```
///
/// SINCE: 1.17. LVO -100.
///
/// INPUTS:
/// - `codec`: the stream's codec, VCODEC_*.
/// - `level`: its level as the stream numbers it - H.264's and VP9's
///   level_idc (ten to a level, 9 for 1b), H.265's general_level_idc
///   (thirty to a level), AV1's seq_level_idx (four to a major level
///   from 2.0) - as `VideoWriterInfo`, `VEncInfo` and the stream's
///   information give it.
///
/// RESULT:
/// The level's name: "4.1", "1b", "5.2"; "any" for AV1's index 31, which
/// sets no limits; "unknown" for a number the codec has no level for, 0
/// among them where the codec counts from 1, and for a codec without
/// levels.
///
/// BEHAVIOR:
/// A table of the levels the standards define: H.264's 1 to 6.2 with
/// 1b, H.265's 1 to 6.2, VP9's 1 to 6.2, AV1's 2.0 to 7.3.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The text is the library's, and does not change.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetVideoWriterInfo`, `GetVideoStreamInfo`
///
/// EXAMPLES:
/// ```zig
/// _ = Printf(dl, "level %s\n", .{vcb.VideoLevelName(info.codec, info.level)});
/// ```
pub fn VideoLevelName(_: *VideoCodecBase, codec: u32, level: u32) [*:0]const u8 {
    return switch (codec) {
        vc.VCODEC_H264 => if (level == 9) "1b" else tenths(level),
        vc.VCODEC_VP9 => tenths(level),
        vc.VCODEC_H265 => switch (level) {
            30 => "1",
            60 => "2",
            63 => "2.1",
            90 => "3",
            93 => "3.1",
            120 => "4",
            123 => "4.1",
            150 => "5",
            153 => "5.1",
            156 => "5.2",
            180 => "6",
            183 => "6.1",
            186 => "6.2",
            else => "unknown",
        },
        vc.VCODEC_AV1 => if (level == 31) "any" else if (level < av1_names.len) av1_names[level] else "unknown",
        else => "unknown",
    };
}

/// A level counted in tenths - H.264's and VP9's numbering.
fn tenths(level: u32) [*:0]const u8 {
    return switch (level) {
        10 => "1",
        11 => "1.1",
        12 => "1.2",
        13 => "1.3",
        20 => "2",
        21 => "2.1",
        22 => "2.2",
        30 => "3",
        31 => "3.1",
        32 => "3.2",
        40 => "4",
        41 => "4.1",
        42 => "4.2",
        50 => "5",
        51 => "5.1",
        52 => "5.2",
        60 => "6",
        61 => "6.1",
        62 => "6.2",
        else => "unknown",
    };
}

/// AV1's levels by their index: four to a major level, from 2.0.
const av1_names = [_][*:0]const u8{
    "2.0", "2.1", "2.2", "2.3", "3.0", "3.1", "3.2", "3.3",
    "4.0", "4.1", "4.2", "4.3", "5.0", "5.1", "5.2", "5.3",
    "6.0", "6.1", "6.2", "6.3", "7.0", "7.1", "7.2", "7.3",
};
