// SPDX-License-Identifier: MIT
//! Host tests of the Recorder's arithmetic and words: a source of sound
//! kept in step with the pictures' clock (keeper.zig) - its place found
//! from reads answered late, a clock that runs fast or slow put right a
//! frame at a time, a stall caught up at once - Recorder.prefs' line
//! read and written back, a recording's file name (settings.zig), and
//! how a film ends (recording.zig).

const std = @import("std");
const sdk = @import("sdk");
const UtilityBase = sdk.interface.utility.UtilityBase;
const kexec = @import("host_rom").exec;
const utility_library = @import("host_rom").utility;
const keeper_file = @import("../keeper.zig");
const settings_file = @import("../settings.zig");
const recording_file = @import("../recording.zig");
const Keeper = keeper_file.Keeper;

const testing = std.testing;

/// A source handing over `chunk` frames a read on a clock `ppm` parts in
/// a million fast (negative: slow) against the system's, its reads
/// answered `late_us` after their last frame - and every `jitter`th one
/// 3 ms later still - for `seconds` of film. What `go` answers is how far
/// the frame the keeper takes for the last read's last moment is from
/// the one that was, less the lateness every read had - which no keeper
/// can tell from a clock that runs late itself: in frames.
const Run = struct {
    keeper: Keeper = .{},

    fn go(run: *Run, ppm: i64, chunk: u64, late_us: u64, jitter: u64, seconds: u64) i64 {
        const start_us: u64 = 1_000_000;
        // The source started half a second before the film.
        const source_start_us: u64 = start_us - 500_000;
        var frame: u64 = 0;
        var read: u64 = 0;
        var last_error: i64 = 0;
        while (true) : (read += 1) {
            frame += chunk;
            // The system time at which the source's frame `frame - 1` came.
            const source_us = @divTrunc(@as(i64, @intCast(frame)) * 1_000_000, @as(i64, @intCast(keeper_file.rate)));
            const system_us: u64 = source_start_us + @as(u64, @intCast(@divTrunc(source_us * 1_000_000, 1_000_000 + ppm)));
            if (system_us > start_us + seconds * 1_000_000) break;
            const extra: u64 = if (jitter != 0 and read % jitter == 0) 3_000 else 0;
            const heard = system_us + late_us + extra;
            const started: ?u64 = if (heard >= start_us) start_us else null;
            run.keeper.came(chunk, heard, started);
            if (run.keeper.settled) {
                const film = Keeper.filmFrame(system_us, start_us);
                if (film >= 0) last_error = (run.keeper.frameOf(@intCast(film)).?) - @as(i64, @intCast(frame - 1));
            }
        }
        const late_frames: i64 = @intCast(late_us * keeper_file.rate / 1_000_000);
        return last_error + late_frames;
    }
};

test "a source on the system's clock: its place found from reads answered late, nothing put right" {
    var run: Run = .{};
    const off = run.go(0, 256, 2_000, 7, 20);
    // Within a millisecond of the truth, nothing put right.
    try testing.expect(@abs(off) <= 48);
    try testing.expect(run.keeper.settled);
    try testing.expect(run.keeper.dropped + run.keeper.repeated <= 2);
}

test "a source 100 ppm fast is followed: frames dropped one at a time, never far" {
    var run: Run = .{};
    const off = run.go(100, 256, 1_000, 5, 60);
    // 60 s at 100 ppm is 288 frames; the keeper drops about as many and
    // keeps the source within a millisecond.
    try testing.expect(@abs(off) <= 48);
    try testing.expect(run.keeper.dropped >= 200);
    try testing.expect(run.keeper.dropped <= 360);
    try testing.expect(run.keeper.repeated <= 4);
}

test "a source 300 ppm slow is followed: frames repeated" {
    var run: Run = .{};
    const off = run.go(-300, 512, 1_500, 0, 40);
    try testing.expect(@abs(off) <= 48);
    try testing.expect(run.keeper.repeated >= 400);
    try testing.expect(run.keeper.dropped <= 4);
}

test "a source that stalls a fifth of a second is caught up once two seconds say so" {
    var keeper: Keeper = .{};
    const start: u64 = 1_000_000;
    // Reads of 256 frames, each answered half a millisecond after its last
    // frame came; `lost` frames of the clock's never came.
    const Source = struct {
        frame: u64 = 0,
        lost: u64 = 0,

        fn readFor(source: *@This(), into: *Keeper, start_us: u64, seconds: u64) void {
            const until = source.frame + seconds * keeper_file.rate;
            while (source.frame < until) {
                source.frame += 256;
                const came_us = start_us + (source.frame + source.lost) * 1_000_000 / keeper_file.rate;
                into.came(256, came_us + 500, start_us);
            }
        }
    };
    var source: Source = .{};
    source.readFor(&keeper, start, 2);
    const shift_before = keeper.shift;
    // 200 ms lost: the next frames come as if nothing happened, 9600
    // fewer than the clock says.
    source.lost = 9_600;
    source.readFor(&keeper, start, 3);
    try testing.expect(keeper.shift - shift_before <= -9000);
    // Put right in one step, not a frame at a time.
    try testing.expect(keeper.jumped >= 9000);
    try testing.expect(keeper.repeated <= 48);
    // From then on it stays where it is.
    const shift_after = keeper.shift;
    source.readFor(&keeper, start, 3);
    try testing.expect(@abs(keeper.shift - shift_after) <= 2);
}

test "a second of reads answered late moves nothing" {
    var keeper: Keeper = .{};
    const start: u64 = 1_000_000;
    var frame: u64 = 0;
    // Answered half a millisecond after the last frame came, but for a
    // second and a half in which every answer is seen 40 ms late - an
    // output that fell behind and caught up again.
    while (frame < 8 * keeper_file.rate) {
        frame += 256;
        const came_us = start + frame * 1_000_000 / keeper_file.rate;
        const late_us: u64 = if (frame > 3 * keeper_file.rate and frame < 9 * keeper_file.rate / 2) 40_000 else 500;
        keeper.came(256, came_us + late_us, start);
    }
    try testing.expectEqual(@as(u64, 0), keeper.jumped);
    try testing.expect(@abs(keeper.shift) <= 96);
}

test "the film's frame by the clock" {
    try testing.expectEqual(@as(i64, 0), Keeper.filmFrame(5_000_000, 5_000_000));
    try testing.expectEqual(@as(i64, 48_000), Keeper.filmFrame(6_000_000, 5_000_000));
    try testing.expectEqual(@as(i64, -48), Keeper.filmFrame(4_999_000, 5_000_000));
}

test "a film's end: a picture at the stop a picture's time after the last, else the last stands for the rest" {
    const period: i64 = 1_000_000 / 30;
    // 9 ms after the last picture: none, the last is the end.
    try testing.expectEqual(recording_file.Ending{ .picture = false, .time = 33_733_000 }, recording_file.ending(33_733_000, 33_742_000, period));
    // A moment short of a picture's time: none.
    try testing.expectEqual(recording_file.Ending{ .picture = false, .time = 1_000_000 }, recording_file.ending(1_000_000, 1_000_000 + period - 1, period));
    // A picture's time after it, or more: one at the stop.
    try testing.expectEqual(recording_file.Ending{ .picture = true, .time = 1_000_000 + period }, recording_file.ending(1_000_000, 1_000_000 + period, period));
    try testing.expectEqual(recording_file.Ending{ .picture = true, .time = 5_000_000 }, recording_file.ending(1_000_000, 5_000_000, period));
    // A stop at the last picture's own time: none.
    try testing.expectEqual(recording_file.Ending{ .picture = false, .time = 0 }, recording_file.ending(0, 0, period));
}

fn utilityUp() !*UtilityBase {
    return @ptrCast(try utility_library.setUp());
}

fn utilityDown(ub: *UtilityBase) !void {
    try utility_library.tearDown(@ptrCast(@alignCast(ub)));
    try kexec.expectNoLeaks();
}

test "Recorder.prefs: the line read, what it leaves out kept, written back as it was read" {
    const ub = try utilityUp();
    defer kexec.deinit();

    const fresh = settings_file.Settings{};
    try testing.expect(fresh.box == null);
    try testing.expectEqual(settings_file.What.display, fresh.what);
    try testing.expectEqual(settings_file.Kind.mp4, fresh.kind);
    try testing.expectEqual(settings_file.Codec.h264, fresh.codec);
    try testing.expectEqualStrings("ctrl alt r", fresh.hotkeyText().?);
    try testing.expect(fresh.drawerName() == null);

    const line = "WINDOW=40,30,420,380 WHAT=WINDOW KIND=WEBM CODEC=AV1 QUALITY=55 FPS=25 POINTER=NO SOUND=YES FLAT=YES MIC=YES MICLEVEL=150 HOTKEY=\"ctrl shift f9\" DRAWER=\"Work:Recordings\"";
    var settings = settings_file.Settings{};
    try testing.expect(settings_file.parse(ub, line, &settings) == null);
    try testing.expectEqual(settings_file.Box{ .left = 40, .top = 30, .width = 420, .height = 380 }, settings.box.?);
    try testing.expectEqual(settings_file.What.window, settings.what);
    try testing.expectEqual(settings_file.Kind.webm, settings.kind);
    try testing.expectEqual(settings_file.Codec.av1, settings.codec);
    try testing.expectEqual(@as(u32, 55), settings.quality);
    try testing.expectEqual(@as(u32, 25), settings.fps);
    try testing.expect(!settings.pointer);
    try testing.expect(settings.sound);
    try testing.expect(settings.flat);
    try testing.expect(settings.mic);
    try testing.expectEqual(@as(u32, 150), settings.mic_level);
    try testing.expectEqualStrings("ctrl shift f9", settings.hotkeyText().?);
    try testing.expectEqualStrings("Work:Recordings", settings.drawerName().?);

    var written: [settings_file.line_max]u8 = undefined;
    const length = settings_file.write(&settings, &written);
    try testing.expectEqualStrings(line, written[0..length]);

    // A word left out keeps what was there; words in any case.
    try testing.expect(settings_file.parse(ub, "fps=60 what=part", &settings) == null);
    try testing.expectEqual(@as(u32, 60), settings.fps);
    try testing.expectEqual(settings_file.What.part, settings.what);
    try testing.expectEqual(@as(u32, 55), settings.quality);

    // What is out of reach is refused, and leaves the value.
    try testing.expect(settings_file.parse(ub, "FPS=61", &settings) != null);
    try testing.expect(settings_file.parse(ub, "QUALITY=0", &settings) != null);
    try testing.expect(settings_file.parse(ub, "MICLEVEL=401", &settings) != null);
    try testing.expect(settings_file.parse(ub, "KIND=AVI", &settings) != null);
    try testing.expect(settings_file.parse(ub, "COLOUR=RED", &settings) != null);
    try testing.expectEqual(@as(u32, 60), settings.fps);
    try testing.expectEqual(settings_file.Kind.webm, settings.kind);

    try utilityDown(ub);
}

test "a recording's file name: the word, the date and time, the kind's end" {
    var name: [settings_file.file_name_max + 1]u8 = undefined;
    const clock: sdk.utility.ClockData = .{ .year = 2026, .month = 12, .mday = 12, .hour = 14, .min = 3, .sec = 25 };
    try testing.expectEqualStrings("Recording 2026-12-12 14.03.25.mp4", settings_file.fileName(&name, "Recording", clock, .mp4));
    try testing.expectEqualStrings("Aufnahme 2026-12-12 14.03.25.webm", settings_file.fileName(&name, "Aufnahme", clock, .webm));
    // A word too long is cut, the date and the end kept.
    const long = "x" ** 200;
    const made = settings_file.fileName(&name, long, clock, .mkv);
    try testing.expect(made.len <= settings_file.file_name_max);
    try testing.expect(std.mem.endsWith(u8, made, " 2026-12-12 14.03.25.mkv"));

    try testing.expectEqual(settings_file.Kind.mkv, settings_file.kindOfName("RAM:film.MKV").?);
    try testing.expectEqual(settings_file.Kind.webm, settings_file.kindOfName("a.webm").?);
    try testing.expectEqual(settings_file.Kind.mp4, settings_file.kindOfName("a.mp4").?);
    try testing.expect(settings_file.kindOfName("a.mov") == null);
    try testing.expect(settings_file.kindOfName(".mp4") == null);
}
