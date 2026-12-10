// SPDX-License-Identifier: MIT
//! Host tests of regexp.library's compiler: the library made from its
//! ROM tag on the ROM's exec, with unicode.library, and opened, every
//! call made through its jump table - patterns compiled, their groups
//! counted and named; each error found at its byte; the programs of a
//! set of patterns held byte for byte against those of the engine the
//! compiler follows; Fault's words; and compiling with too little memory
//! at every point failing cleanly. Nothing is left behind.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const RegExpBase = sdk.interface.regexp.RegExpBase;
const regexp_init = @import("../regexp_init.zig");
const _program = @import("../program/_program.zig");

const testing = std.testing;

test {
    _ = @import("../regexp_lvo.zig");
}

/// exec with unicode.library, regexp.library made and opened, and the
/// memory free before it was.
pub const Rig = struct {
    sys: *ExecBase,
    rb: *RegExpBase,
    library: *exec.Library,
    free: usize,

    pub fn init() !Rig {
        _ = try host_rom.unicode.setUpForTests();
        const sys = kexec.SysBase.iface();
        const free = sys.AvailMem(exec.MEMF_ANY);
        const made = kexec.InitResident(kexec.SysBase, &regexp_init.regexp_library_tag, null) orelse return error.NoLibrary;
        const rb: *RegExpBase = @ptrCast(sys.OpenLibrary(regexp.REGEXPNAME, 1) orelse return error.NoBase);
        return .{ .sys = sys, .rb = rb, .library = @ptrCast(@alignCast(made)), .free = free };
    }

    /// The library closed and expunged, nothing left behind, exec gone.
    pub fn deinit(rig: *Rig) !void {
        defer kexec.deinit();
        rig.sys.CloseLibrary(rig.rb.lib());
        _ = rig.sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, regexp.REGEXPNAME) == null);
        try testing.expectEqual(rig.free, rig.sys.AvailMem(exec.MEMF_ANY));
    }

    pub fn compile(rig: *Rig, pattern: []const u8, flags: u32, report: ?*regexp.Error) ?*regexp.RegExp {
        return rig.rb.CompileRegExp(pattern.ptr, pattern.len, flags, report);
    }
};

/// The flags by their letters.
pub fn flagsOf(comptime letters: []const u8) u32 {
    var flags: u32 = 0;
    for (letters) |letter| flags |= switch (letter) {
        'i' => regexp.REGEXPF_IGNORECASE,
        'm' => regexp.REGEXPF_MULTILINE,
        's' => regexp.REGEXPF_DOTALL,
        'u' => regexp.REGEXPF_UNICODE,
        'v' => regexp.REGEXPF_UNICODESETS,
        'y' => regexp.REGEXPF_STICKY,
        else => unreachable,
    };
    return flags;
}

fn nameOf(rig: *Rig, re: *const regexp.RegExp, index: u32) ?[]const u8 {
    const name = rig.rb.GetRegExpGroupName(re, index) orelse return null;
    return std.mem.span(name);
}

test "patterns compile, their groups counted and named" {
    var rig = try Rig.init();
    {
        const Case = struct { pattern: []const u8, flags: u32 = 0, groups: u32, names: []const ?[]const u8 = &.{} };
        const cases = [_]Case{
            .{ .pattern = "a", .groups = 1 },
            .{ .pattern = "", .groups = 1 },
            .{ .pattern = "(a)(b(c))", .groups = 4 },
            .{ .pattern = "(?:a)(?=b)(?!c)(?<=d)(?<!e)", .groups = 1 },
            .{ .pattern = "(?<year>\\d{4})-(?<month>\\d{2})", .flags = flagsOf("u"), .groups = 3, .names = &.{ "year", "month" } },
            .{ .pattern = "(x)(?<b>y)", .groups = 3, .names = &.{ null, "b" } },
            .{ .pattern = "(?<a>x)|(?<a>y)", .groups = 3, .names = &.{ "a", "a" } },
            .{ .pattern = "(?<\\u0041b>x)(?<$\u{e9}_>y)", .flags = flagsOf("u"), .groups = 3, .names = &.{ "Ab", "$\u{e9}_" } },
            .{ .pattern = "\\k<a>(?<a>x)", .groups = 2, .names = &.{"a"} },
            .{ .pattern = "[(](\\()", .groups = 2 },
            .{ .pattern = "(?i:a(b))(?-i:c)(?m-s:^.)", .groups = 2 },
            .{ .pattern = "[\\p{L}--[a-z]--\\q{ch}]\\d", .flags = flagsOf("v"), .groups = 1 },
        };
        for (cases) |case| {
            var report = regexp.Error{};
            const re = rig.compile(case.pattern, case.flags, &report) orelse {
                std.debug.print("{s}: error {d} at {d}\n", .{ case.pattern, report.code, report.offset });
                return error.NotCompiled;
            };
            defer rig.rb.FreeRegExp(re);
            try testing.expectEqual(regexp.REGEXPERR_OK, report.code);
            try testing.expectEqual(case.groups, rig.rb.CountRegExpGroups(re));
            try testing.expect(rig.rb.GetRegExpGroupName(re, 0) == null);
            try testing.expect(rig.rb.GetRegExpGroupName(re, case.groups) == null);
            for (case.names, 1..) |name, index| {
                const got = nameOf(&rig, re, @intCast(index));
                if (name) |wanted| {
                    try testing.expectEqualStrings(wanted, got orelse return error.NoName);
                } else try testing.expect(got == null);
            }
        }
        rig.rb.FreeRegExp(null);
    }
    try rig.deinit();
}

test "each error at its byte" {
    var rig = try Rig.init();
    {
        const Case = struct { pattern: []const u8, flags: u32 = 0, code: i32, offset: u32 };
        const cases = [_]Case{
            .{ .pattern = "a\\", .code = regexp.REGEXPERR_END, .offset = 2 },
            .{ .pattern = "[a", .code = regexp.REGEXPERR_END, .offset = 2 },
            .{ .pattern = "\\a", .flags = flagsOf("u"), .code = regexp.REGEXPERR_ESCAPE, .offset = 0 },
            .{ .pattern = "\\-", .flags = flagsOf("u"), .code = regexp.REGEXPERR_ESCAPE, .offset = 0 },
            .{ .pattern = "\\c1", .flags = flagsOf("u"), .code = regexp.REGEXPERR_ESCAPE, .offset = 0 },
            .{ .pattern = "[a&&&b]", .flags = flagsOf("v"), .code = regexp.REGEXPERR_CLASS, .offset = 2 },
            .{ .pattern = "[(]", .flags = flagsOf("v"), .code = regexp.REGEXPERR_CLASS, .offset = 1 },
            .{ .pattern = "[a&&b--c]", .flags = flagsOf("v"), .code = regexp.REGEXPERR_CLASS, .offset = 5 },
            .{ .pattern = "[z-a]", .code = regexp.REGEXPERR_RANGE, .offset = 1 },
            .{ .pattern = "[\\d-z]", .flags = flagsOf("u"), .code = regexp.REGEXPERR_RANGE, .offset = 1 },
            .{ .pattern = "[^\\q{ab}]", .flags = flagsOf("v"), .code = regexp.REGEXPERR_STRINGS, .offset = 0 },
            .{ .pattern = "\\P{RGI_Emoji}", .flags = flagsOf("v"), .code = regexp.REGEXPERR_STRINGS, .offset = 2 },
            .{ .pattern = "\\p{Klingon}", .flags = flagsOf("u"), .code = regexp.REGEXPERR_PROPERTY, .offset = 2 },
            .{ .pattern = "\\p{Script=Klingon}", .flags = flagsOf("u"), .code = regexp.REGEXPERR_PROPERTY, .offset = 2 },
            .{ .pattern = "\\p{RGI_Emoji}", .flags = flagsOf("u"), .code = regexp.REGEXPERR_PROPERTY, .offset = 2 },
            .{ .pattern = "a**", .code = regexp.REGEXPERR_REPEAT, .offset = 2 },
            .{ .pattern = "^*", .code = regexp.REGEXPERR_REPEAT, .offset = 1 },
            .{ .pattern = "(?=a)*", .flags = flagsOf("u"), .code = regexp.REGEXPERR_REPEAT, .offset = 5 },
            .{ .pattern = "a{2,1}", .code = regexp.REGEXPERR_COUNT, .offset = 1 },
            .{ .pattern = "a{2", .flags = flagsOf("u"), .code = regexp.REGEXPERR_COUNT, .offset = 1 },
            .{ .pattern = "a]", .flags = flagsOf("u"), .code = regexp.REGEXPERR_SYNTAX, .offset = 1 },
            .{ .pattern = "(?x)", .code = regexp.REGEXPERR_GROUP, .offset = 0 },
            .{ .pattern = "(?ii:a)", .code = regexp.REGEXPERR_MODIFIER, .offset = 3 },
            .{ .pattern = "(?i-i:a)", .code = regexp.REGEXPERR_MODIFIER, .offset = 0 },
            .{ .pattern = "(?-:a)", .code = regexp.REGEXPERR_MODIFIER, .offset = 0 },
            .{ .pattern = "(?<1a>x)", .code = regexp.REGEXPERR_NAME, .offset = 3 },
            .{ .pattern = "(?<a>x)(?<a>y)", .code = regexp.REGEXPERR_NAME, .offset = 10 },
            .{ .pattern = "\\k<b>(?<a>x)", .code = regexp.REGEXPERR_NAME, .offset = 0 },
            .{ .pattern = "\\k", .flags = flagsOf("u"), .code = regexp.REGEXPERR_NAME, .offset = 0 },
            .{ .pattern = "(a)\\2", .flags = flagsOf("u"), .code = regexp.REGEXPERR_BACKREF, .offset = 3 },
            .{ .pattern = "\\01", .flags = flagsOf("u"), .code = regexp.REGEXPERR_BACKREF, .offset = 0 },
            .{ .pattern = "(a", .code = regexp.REGEXPERR_PAREN, .offset = 2 },
            .{ .pattern = "a)", .code = regexp.REGEXPERR_PAREN, .offset = 1 },
            .{ .pattern = "a\\q{b}", .flags = flagsOf("v"), .code = regexp.REGEXPERR_ESCAPE, .offset = 1 },
            .{ .pattern = "\\p", .flags = flagsOf("u"), .code = regexp.REGEXPERR_BRACE, .offset = 2 },
            .{ .pattern = "\\p{L", .flags = flagsOf("u"), .code = regexp.REGEXPERR_BRACE, .offset = 4 },
            .{ .pattern = "[\\q]", .flags = flagsOf("v"), .code = regexp.REGEXPERR_BRACE, .offset = 3 },
        };
        for (cases) |case| {
            var report = regexp.Error{};
            if (rig.compile(case.pattern, case.flags, &report)) |re| {
                rig.rb.FreeRegExp(re);
                std.debug.print("{s}: compiled\n", .{case.pattern});
                return error.Compiled;
            }
            testing.expectEqual(case.code, report.code) catch |failure| {
                std.debug.print("{s}: error {d} at {d}\n", .{ case.pattern, report.code, report.offset });
                return failure;
            };
            testing.expectEqual(case.offset, report.offset) catch |failure| {
                std.debug.print("{s}: at {d}\n", .{ case.pattern, report.offset });
                return failure;
            };
        }
    }
    try rig.deinit();
}

test "more than 255 groups, and nesting deeper than the stack allows" {
    var rig = try Rig.init();
    {
        var many: [256 * 2]u8 = undefined;
        for (0..256) |index| {
            many[index * 2] = '(';
            many[index * 2 + 1] = ')';
        }
        var report = regexp.Error{};
        try testing.expect(rig.compile(&many, 0, &report) == null);
        try testing.expectEqual(regexp.REGEXPERR_GROUPS, report.code);
        // 254 groups and the whole match: as many as there may be.
        const most = rig.compile(many[0 .. 254 * 2], 0, &report) orelse return error.NotCompiled;
        try testing.expectEqual(@as(u32, 255), rig.rb.CountRegExpGroups(most));
        rig.rb.FreeRegExp(most);

        const depth = 20_000;
        const deep = try testing.allocator.alloc(u8, depth * 4);
        defer testing.allocator.free(deep);
        for (0..depth) |index| {
            deep[index * 3 ..][0..3].* = "(?:".*;
        }
        @memset(deep[depth * 3 ..], ')');
        try testing.expect(rig.compile(deep, 0, &report) == null);
        try testing.expectEqual(regexp.REGEXPERR_NESTING, report.code);
        @memset(deep[0..depth], '[');
        try testing.expect(rig.compile(deep[0..depth], flagsOf("v"), &report) == null);
        try testing.expectEqual(regexp.REGEXPERR_NESTING, report.code);
    }
    try rig.deinit();
}

test "Fault says each error in words" {
    var rig = try Rig.init();
    {
        var why: [96]u8 = undefined;
        var len = rig.rb.Fault(regexp.REGEXPERR_REPEAT, "Search", &why, why.len);
        try testing.expectEqualStrings("Search: a quantifier with nothing to repeat", why[0..@intCast(len)]);
        len = rig.rb.Fault(-regexp.REGEXPERR_BREAK, null, &why, why.len);
        try testing.expectEqualStrings("stopped", why[0..@intCast(len)]);
        len = rig.rb.Fault(99, null, &why, why.len);
        try testing.expectEqualStrings("the pattern failed (99)", why[0..@intCast(len)]);
        try testing.expectEqual(@as(i32, 0), rig.rb.Fault(regexp.REGEXPERR_OK, "Search", &why, why.len));
        // Cut to the buffer, a NUL at its end.
        len = rig.rb.Fault(regexp.REGEXPERR_NOMEM, "Search", &why, 12);
        try testing.expectEqualStrings("Search: no ", why[0..@intCast(len)]);
        try testing.expectEqual(@as(u8, 0), why[11]);
        // Before a character, not inside it.
        len = rig.rb.Fault(regexp.REGEXPERR_NOMEM, "S\u{fc}che", &why, 3);
        try testing.expectEqualStrings("S:", why[0..@intCast(len)]);
        var code: i32 = regexp.REGEXPERR_NOMEM;
        while (code <= regexp.REGEXPERR_SIZE) : (code += 1) {
            len = rig.rb.Fault(code, null, &why, why.len);
            try testing.expect(len > 4 and !std.mem.startsWith(u8, why[0..@intCast(len)], "the pattern failed"));
        }
    }
    try rig.deinit();
}

test "compiling with too little memory fails cleanly wherever it runs out" {
    var rig = try Rig.init();
    const sys = rig.sys;
    // The jumps a class's strings, its ranges, an alternative and a
    // lookahead fill in once what they jump over is written: long enough
    // for the program to grow while each is written.
    const patterns = [_][]const u8{
        "(?<a>[\\p{L}\\d]+|x{2,5}?)(?<=\\k<a>)\\s*(?i:[a-z\\q{ab|cd}])",
        "[\\q{abcdefghijklmnop|qrstuvwxyz|0123456789|ABCDEFGHIJ|KLMNOPQRSTUV}x-z0-9]+",
        "abcdefghij|klmnopqrst|uvwxyz0123|456789ABCD|EFGHIJKLMN|OPQRSTUVWX",
        "x(?=abcdefghij|klmnopqrst|uvwxyz0123)(?!456789ABCD|EFGHIJKLMN)y",
    };
    for (patterns) |pattern| {
        // Memory taken until only a hole of `left` bytes is free, then the
        // pattern compiled: either it compiles or it is out of memory.
        var left: usize = 16;
        var compiled = false;
        while (left < 64 * 1024 and !compiled) : (left += 16) {
            const fillers = squeeze(sys, left);
            defer release(sys, fillers);
            var report = regexp.Error{};
            if (rig.compile(pattern, flagsOf("v"), &report)) |re| {
                rig.rb.FreeRegExp(re);
                compiled = true;
            } else {
                try testing.expectEqual(regexp.REGEXPERR_NOMEM, report.code);
            }
        }
        try testing.expect(compiled);
    }
    try rig.deinit();
}

/// Every free byte taken but a hole of `left`: the hole is allocated
/// first, everything else after it, and the hole given back. The blocks
/// taken are chained through their first word, for `release`.
fn squeeze(sys: *ExecBase, left: usize) ?*anyopaque {
    const hole = sys.AllocVec(left, exec.MEMF_ANY);
    var chain: ?*anyopaque = null;
    while (true) {
        const largest = sys.AvailMem(exec.MEMF_LARGEST);
        if (largest < 64) break;
        const block = sys.AllocVec(largest - 32, exec.MEMF_ANY) orelse break;
        @as(*?*anyopaque, @ptrCast(@alignCast(block))).* = chain;
        chain = block;
    }
    sys.FreeVec(hole);
    return chain;
}

/// What `squeeze` took, given back.
fn release(sys: *ExecBase, fillers: ?*anyopaque) void {
    var chain = fillers;
    while (chain) |block| {
        chain = @as(*?*anyopaque, @ptrCast(@alignCast(block))).*;
        sys.FreeVec(block);
    }
}

/// The program after the header, as text.
fn programText(re: *const regexp.RegExp, into: []u8) []const u8 {
    const bytes: [*]const u8 = @ptrCast(re);
    const length = @as(usize, bytes[4]) | @as(usize, bytes[5]) << 8 | @as(usize, bytes[6]) << 16 | @as(usize, bytes[7]) << 24;
    const digits = "0123456789abcdef";
    for (bytes[_program.header_size..][0..length], 0..) |byte, index| {
        into[index * 2] = digits[byte >> 4];
        into[index * 2 + 1] = digits[byte & 15];
    }
    return into[0 .. length * 2];
}

test "the programs are the engine's, byte for byte" {
    var rig = try Rig.init();
    {
        for (golden) |case| {
            var report = regexp.Error{};
            const re = rig.compile(case.pattern, case.flags, &report) orelse {
                std.debug.print("{s}: error {d} at {d}\n", .{ case.pattern, report.code, report.offset });
                return error.NotCompiled;
            };
            defer rig.rb.FreeRegExp(re);
            var text: [4096]u8 = undefined;
            const bytes: [*]const u8 = @ptrCast(re);
            testing.expectEqualStrings(case.program, programText(re, &text)) catch |failure| {
                std.debug.print("pattern {s}\n", .{case.pattern});
                return failure;
            };
            try testing.expectEqual(case.groups, bytes[_program.header_groups]);
            try testing.expectEqual(case.registers, bytes[_program.header_registers]);
        }
    }
    try rig.deinit();
}

const Golden = struct { pattern: []const u8, flags: u32, groups: u8, registers: u8, program: []const u8 };

/// Patterns and the programs the engine the compiler follows makes of
/// them, taken from it on the host.
const golden = [_]Golden{
    .{ .pattern = "a", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300016100140010" },
    .{ .pattern = "abc", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300016100016200016300140010" },
    .{ .pattern = "a|b", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f080000000161000d03000000016200140010" },
    .{ .pattern = "a|b|c", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f150000000f080000000161000d030000000162000d03000000016300140010" },
    .{ .pattern = "a*", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f080000000161000df3ffffff140010" },
    .{ .pattern = "a+", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000161000ef8ffffff140010" },
    .{ .pattern = "a?", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f03000000016100140010" },
    .{ .pattern = "a*?", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000e080000000161000df3ffffff140010" },
    .{ .pattern = "a+?", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000161000ff8ffffff140010" },
    .{ .pattern = "a??", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000e03000000016100140010" },
    .{ .pattern = "a{2}", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13001b00020000000161001600f7ffffff140010" },
    .{ .pattern = "a{2,}", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13001b00ffffff7f0161001700fdffff7ff3ffffff140010" },
    .{ .pattern = "a{2,5}", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13001b0005000000016100170003000000f3ffffff140010" },
    .{ .pattern = "a{0,5}?", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13000e130000001b0005000000016100180005000000f3ffffff140010" },
    .{ .pattern = "a{0}", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300140010" },
    .{ .pattern = "(a)*", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff13001501010f0c000000130101610014010defffffff140010" },
    .{ .pattern = "(a|b)+c", .flags = flagsOf(""), .groups = 2, .registers = 2, .program = "0e06000000060df5ffffff13001b00ffffff7f2a0115010113010f080000000161000d0300000001620014011900feffff7fddffffff016300140010" },
    .{ .pattern = "(?:ab)*", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f0b0000000161000162000df0ffffff140010" },
    .{ .pattern = "^a$", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300090161000b140010" },
    .{ .pattern = "^a$", .flags = flagsOf("m"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000a0161000c140010" },
    .{ .pattern = ".", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130005140010" },
    .{ .pattern = ".", .flags = flagsOf("s"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130006140010" },
    .{ .pattern = "\\d\\w\\s\\D\\W\\S", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300240100300039002404003000390041005a005f005f0061007a000724020000002f003a00ffff24050000002f003a0040005b005e00600060007b00ffff08140010" },
    .{ .pattern = "[a-z]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130024010061007a00140010" },
    .{ .pattern = "[^a-z]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300240200000060007b00ffff140010" },
    .{ .pattern = "[a-z0-9_]", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002503003000390041005a005f005f00140010" },
    .{ .pattern = "[\\u{10000}-\\u{10FFFF}]", .flags = flagsOf("u"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130026010000000100ffff1000140010" },
    .{ .pattern = "\\bfoo\\B", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13001c016600016f00016f001e140010" },
    .{ .pattern = "\\bk", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13001d026b00140010" },
    .{ .pattern = "(a)\\1", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff130013010161001401200101140010" },
    .{ .pattern = "(a)\\1", .flags = flagsOf("i"), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff130013010241001401210101140010" },
    .{ .pattern = "(?<n>a)\\k<n>", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff130013010161001401200101140010" },
    .{ .pattern = "\\k<n>(?<n>a)", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff130020010113010161001401140010" },
    .{ .pattern = "(?=a)b", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300280400000001610011016200140010" },
    .{ .pattern = "(?!a)b", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300290400000001610012016200140010" },
    .{ .pattern = "(?<=ab)c", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300280b0000002c0162002c2c0161002c11016300140010" },
    .{ .pattern = "(?<!a)b", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130029060000002c0161002c12016200140010" },
    .{ .pattern = "(?<=(a)\\1)b", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff1300280d00000022010114012c0161002c130111016200140010" },
    .{ .pattern = "(a*)*", .flags = flagsOf(""), .groups = 2, .registers = 1, .program = "0e06000000060df5ffffff13000f1d0000002a0015010113010f080000000161000df3ffffff14012b000ddeffffff140010" },
    .{ .pattern = "(a*)+b", .flags = flagsOf(""), .groups = 2, .registers = 2, .program = "0e06000000060df5ffffff13001b00ffffff7f2a0115010113010f080000000161000df3ffffff14011900feffff7fe0ffffff016200140010" },
    .{ .pattern = "(?:a|)*", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13000f160000002a000f080000000161000d000000002b000de5ffffff140010" },
    .{ .pattern = "x{3}?", .flags = flagsOf(""), .groups = 1, .registers = 1, .program = "0e06000000060df5ffffff13001b00030000000178001600f7ffffff140010" },
    .{ .pattern = "[\\s\\S]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002401000000ffff140010" },
    .{ .pattern = "\\u0041\\x41\\101", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300014100014100014100140010" },
    .{ .pattern = "A", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300024100140010" },
    .{ .pattern = "a", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300024100140010" },
    .{ .pattern = "\u{e9}", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130002c900140010" },
    .{ .pattern = "\u{17f}", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300027300140010" },
    .{ .pattern = "\u{17f}", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300027f01140010" },
    .{ .pattern = "[k]", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002501006b006b00140010" },
    .{ .pattern = "[K]", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002501004b004b00140010" },
    .{ .pattern = "(?i:a)b", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300024100016200140010" },
    .{ .pattern = "(?-i:a)b", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300016100024200140010" },
    .{ .pattern = "a(?m:^)", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000161000a140010" },
    .{ .pattern = "[\\q{abc|d|}]", .flags = flagsOf("v"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000f0e0000000161000162000163000d0c0000000f0700000024010064006400140010" },
    .{ .pattern = "[[a-z]--[aeiou]]", .flags = flagsOf("v"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130024050062006400660068006a006e007000740076007a00140010" },
    .{ .pattern = "[[a-z]&&[a-c]]", .flags = flagsOf("v"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130024010061006300140010" },
    .{ .pattern = "a{,5}", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300016100017b00012c00013500017d00140010" },
    .{ .pattern = "\\c", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300015c00016300140010" },
    .{ .pattern = "\\8", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300013800140010" },
    .{ .pattern = "]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300015d00140010" },
    .{ .pattern = "a{", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300016100017b00140010" },
    .{ .pattern = "{", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300017b00140010" },
    .{ .pattern = "\\cA\\c_", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300010100015c00016300015f00140010" },
    .{ .pattern = "[\\c_]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002401001f001f00140010" },
    .{ .pattern = "\u{1f600}", .flags = flagsOf("u"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13000300f60100140010" },
    .{ .pattern = "[\u{1f600}-\u{1f64f}]", .flags = flagsOf("u"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130026010000f601004ff60100140010" },
    .{ .pattern = "(a)(b)(c)(?<x>d)", .flags = flagsOf(""), .groups = 5, .registers = 0, .program = "0e06000000060df5ffffff130013010161001401130201620014021303016300140313040164001404140010" },
    .{ .pattern = "(?<a>x)|(?<a>y)", .flags = flagsOf(""), .groups = 3, .registers = 0, .program = "0e06000000060df5ffffff13000f0c000000130101780014010d0700000013020179001402140010" },
    .{ .pattern = "a|(b)*|c", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff13000f260000000f080000000161000d140000001501010f0c000000130101620014010defffffff0d03000000016300140010" },
    .{ .pattern = "((a)|b)+", .flags = flagsOf(""), .groups = 3, .registers = 2, .program = "0e06000000060df5ffffff13001b00ffffff7f2a0115010213010f0c000000130201610014020d0300000001620014011900feffff7fd9ffffff140010" },
    .{ .pattern = "(?:(a)|b){2,3}", .flags = flagsOf(""), .groups = 2, .registers = 2, .program = "0e06000000060df5ffffff13001b00030000002a011501010f0c000000130101610014010d03000000016200190001000000ddffffff140010" },
    .{ .pattern = "(?:a{2,3}){4}", .flags = flagsOf(""), .groups = 1, .registers = 2, .program = "0e06000000060df5ffffff13001b00040000001b0103000000016100170101000000f3ffffff1600e7ffffff140010" },
    .{ .pattern = "\\0", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300010000140010" },
    .{ .pattern = "\\07", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300010700140010" },
    .{ .pattern = "\\377", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130001ff00140010" },
    .{ .pattern = "[\\d-z]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002403002d002d00300039007a007a00140010" },
    .{ .pattern = "[a-\\d]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002403002d002d003000390061006100140010" },
    .{ .pattern = "[\\w&&\\d]", .flags = flagsOf("v"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130024010030003900140010" },
    .{ .pattern = "\\s", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130007140010" },
    .{ .pattern = "[\\s]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300240a0009000d0020002000a000a0008016801600200a20282029202f202f205f205f2000300030fffefffe140010" },
    .{ .pattern = "\\S+", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300080efaffffff140010" },
    .{ .pattern = "[a-zA-Z]", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130025010041005a00140010" },
    .{ .pattern = "[\u{c0}-\u{ff}]", .flags = flagsOf("i"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300250300c000df00f700f70078017801140010" },
    .{ .pattern = "[\u{c0}-\u{ff}]", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300250200d700d700df00ff00140010" },
    .{ .pattern = "[^\\W]", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002504003000390041005a005f005f0061007a00140010" },
    .{ .pattern = "\\W", .flags = flagsOf("iu"), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130025050000002f003a0040005b005e00600060007b00ffff140010" },
    .{ .pattern = "(?<=\\b)x", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130028020000001c11017800140010" },
    .{ .pattern = "x*y+z?", .flags = flagsOf("y"), .groups = 1, .registers = 0, .program = "13000f080000000178000df3ffffff0179000ef8ffffff0f03000000017a00140010" },
    .{ .pattern = "[]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff130003ffffffff140010" },
    .{ .pattern = "[^]", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff13002401000000ffff140010" },
    .{ .pattern = "(?:)", .flags = flagsOf(""), .groups = 1, .registers = 0, .program = "0e06000000060df5ffffff1300140010" },
    .{ .pattern = "a(?=b(c))\\1", .flags = flagsOf(""), .groups = 2, .registers = 0, .program = "0e06000000060df5ffffff1300016100280b0000000162001301016300140111200101140010" },
};
