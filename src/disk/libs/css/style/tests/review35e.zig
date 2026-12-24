// SPDX-License-Identifier: MIT
//! Round r35's fifth review (css.library 1.43): `border-shape` mixed by
//! transitions and animations as Chrome 159 mixes it - shape by shape,
//! as `clip-path`'s basic shapes are, where the two values have as many
//! shapes of the same kinds on the same boxes; else flipped half way.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const properties = @import("../properties.zig");
const computed_text = @import("computed_text.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
;

test "border-shape mixed as Chrome 159 mixes it (1.43's review)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\@keyframes k0 { from { border-shape: circle(10%) } to { border-shape: circle(50%) } }
        \\@keyframes k1 { from { border-shape: inset(0px) } to { border-shape: inset(20px round 20px) } }
        \\@keyframes k2 { from { border-shape: polygon(0 0, 100% 0, 100% 100%) } to { border-shape: polygon(0 0, 0 100%, 100% 100%) } }
        \\@keyframes k3 { from { border-shape: circle(10%) } to { border-shape: inset(10px) } }
        \\@keyframes k4 { from { border-shape: circle(10%) border-box } to { border-shape: circle(50%) content-box } }
        \\@keyframes k5 { from { border-shape: circle(10%) border-box circle(10%) padding-box } to { border-shape: circle(50%) border-box circle(30%) padding-box } }
        \\@keyframes k6 { from { border-shape: circle(10%) } to { border-shape: circle(10%) border-box circle(30%) } }
        \\@keyframes k7 { from { border-shape: none } to { border-shape: circle(50%) } }
        \\@keyframes k8 { from { border-shape: ellipse(10px 20px at 10% 20%) } to { border-shape: ellipse(30px 40px at 30% 40%) } }
        \\@keyframes k9 { from { border-shape: circle(10%) } to { border-shape: circle(50%) half-border-box } }
        \\@keyframes ka { from { border-shape: circle(10%) } to { border-shape: circle(50% at 20% 20%) } }
        \\@keyframes kb { from { border-shape: inset(10px round 10px) } to { border-shape: inset(20px) } }
        \\@keyframes kc { from { border-shape: ellipse(10px 20px) } to { border-shape: ellipse(30px 40px at 0 0) } }
        \\@keyframes kd { from { clip-path: inset(0px) } to { clip-path: inset(20px round 20px) } }
        \\@keyframes ke { from { clip-path: inset(0px) } to { clip-path: inset(100%) } }
        \\@keyframes kf { from { clip-path: inset(10px) } to { clip-path: inset(0%) } }
        \\.ke { animation: ke 10s linear paused }
        \\.kf { animation: kf 10s linear paused }
        \\.ka { animation: ka 10s linear paused }
        \\.kb { animation: kb 10s linear paused }
        \\.kc { animation: kc 10s linear paused }
        \\.kd { animation: kd 10s linear paused }
        \\.k0 { animation: k0 10s linear paused }
        \\.k1 { animation: k1 10s linear paused }
        \\.k2 { animation: k2 10s linear paused }
        \\.k3 { animation: k3 10s linear paused }
        \\.k4 { animation: k4 10s linear paused }
        \\.k5 { animation: k5 10s linear paused }
        \\.k6 { animation: k6 10s linear paused }
        \\.k7 { animation: k7 10s linear paused }
        \\.k8 { animation: k8 10s linear paused }
        \\.k9 { animation: k9 10s linear paused }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const Case = struct { class: [*:0]const u8, time: f64, text: []const u8, property: []const u8 = "border-shape" };
    // Chrome 159's getComputedStyle at those times.
    const cases = [_]Case{
        .{ .class = "k0", .time = 5, .text = "circle(30%)" },
        .{ .class = "k1", .time = 5, .text = "inset(10px round 10px)" },
        .{ .class = "k2", .time = 5, .text = "polygon(0px 0px, 50% 50%, 100% 100%)" },
        .{ .class = "k3", .time = 4, .text = "circle(10%)" },
        .{ .class = "k3", .time = 6, .text = "inset(10px)" },
        .{ .class = "k4", .time = 4, .text = "circle(10%) border-box" },
        .{ .class = "k4", .time = 6, .text = "circle(50%) content-box" },
        .{ .class = "k5", .time = 5, .text = "circle(30%) circle(20%)" },
        .{ .class = "k6", .time = 4, .text = "circle(10%)" },
        .{ .class = "k7", .time = 4, .text = "none" },
        .{ .class = "k7", .time = 6, .text = "circle(50%)" },
        .{ .class = "k8", .time = 5, .text = "ellipse(20px 30px at 20% 30%)" },
        .{ .class = "k9", .time = 5, .text = "circle(30%)" },
        // A centre or rounded corners on one side alone: the other's
        // defaults mixed with them (before 1.43 flipped half way), as
        // clip-path's.
        .{ .class = "ka", .time = 5, .text = "circle(30% at 35% 35%)" },
        .{ .class = "kb", .time = 5, .text = "inset(15px round 5px)" },
        .{ .class = "kc", .time = 5, .text = "ellipse(20px 30px at 25% 25%)" },
        .{ .class = "kd", .time = 5, .text = "inset(10px round 10px)", .property = "clip-path" },
        // A length and a percentage mixed: `calc()` where the length is
        // something, the percentage alone where it came to nothing.
        .{ .class = "ke", .time = 5, .text = "inset(50%)", .property = "clip-path" },
        .{ .class = "kf", .time = 5, .text = "inset(calc(0% + 5px))", .property = "clip-path" },
    };
    for (cases) |k| {
        cascade.restart();
        var times = [_]f64{k.time};
        const classes = [_][*:0]const u8{k.class};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
        const s = (try cascade.enter(&e)).?;
        defer cascade.leave();
        var buffer: [256]u8 = undefined;
        var writer = std.Io.Writer.fixed(&buffer);
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, s, null, properties.lookup(k.property).?));
        testing.expectEqualStrings(k.text, writer.buffered()) catch |err| {
            std.debug.print("case {s} at {d}\n", .{ k.class, k.time });
            return err;
        };
    }
}
