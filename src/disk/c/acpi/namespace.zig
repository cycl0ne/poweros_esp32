// SPDX-License-Identifier: MIT
//! DEVICES and EVAL: what the firmware's names say, through
//! acpi.resource - every device that is there with what identifies it,
//! and a name's value or what its method answers.
//!
//! **DEVICES** is a line for each device acpi.resource goes through
//! (NextAcpiDevice): those `_STA` says are present, in the namespace's
//! order - its path, what its `_STA` answers, its identity (`_HID`), its
//! address on its bus (`_ADR`), the identities it is compatible with
//! (`_CID`) and its unit (`_UID`), which can be a line of text and so
//! comes last; a dash for each it does not have. An identity the
//! firmware gives as a number is shown as the seven characters it stands
//! for ("PNP0A08"). Before the firmware's code is started the namespace
//! has only the two scopes every machine has, `\_SB` and `\_TZ`, and
//! the list says so.
//!
//! **EVAL** reads a name, or runs its method with the arguments after
//! ARGS - a number (decimal, or hexadecimal after "0x" or "$") as an
//! integer, anything else as a string - and shows what it answered: an
//! integer in hexadecimal and in decimal - an identity's (`_HID`, `_CID`)
//! as its seven characters instead -, a string in quotes, a buffer's
//! bytes, a package's values below it, a name by its path, and what is
//! no data by its kind and path.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const acpi = sdk.resources.acpi;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const Printf = dos.stdio.Printf;
const resourceOf = @import("start.zig").resourceOf;

/// Room for a path, as acpi.resource writes one.
const PATH_ROOM = 160;

/// The most arguments a method takes.
const MOST_ARGS = 7;

// --- DEVICES ---------------------------------------------------------------------------

/// Every device that is there, a line each.
pub fn devices(sys: *ExecBase, dl: *DosBase) i32 {
    const ab = resourceOf(sys) orelse return noResource(dl);
    _ = dl.PutStr("device                          status  identity    address     compatible        unit\n");
    var listed: u32 = 0;
    var at: ?*acpi.AcpiNode = null;
    while (ab.NextAcpiDevice(at, null)) |device| : (at = device) {
        if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
            _ = dl.PrintFault(dos.ERROR_BREAK, null);
            return dos.RETURN_WARN;
        }
        showDevice(dl, ab, device);
        listed += 1;
    }
    _ = Printf(dl, "%u devices\n", .{listed});
    if (!ab.IsAcpiStarted()) _ = dl.PutStr("the firmware's code is not started (Acpi START): these are the scopes every machine has\n");
    return dos.RETURN_OK;
}

fn showDevice(dl: *DosBase, ab: *AcpiBase, device: *acpi.AcpiNode) void {
    var path: [PATH_ROOM]u8 = undefined;
    _ = ab.GetAcpiPath(device, &path, path.len);
    var status: [12]u8 = undefined;
    var identity: [24]u8 = undefined;
    var address: [20]u8 = undefined;
    var unit: [24]u8 = undefined;
    var compatible: [96]u8 = undefined;
    numberText(ab, device, "_STA", &status);
    idText(ab, device, "_HID", &identity);
    numberText(ab, device, "_ADR", &address);
    idText(ab, device, "_CID", &compatible);
    unitText(ab, device, &unit);
    _ = Printf(dl, "%-31s %-7s %-11s %-11s %-17s %s\n", .{
        @as([*:0]const u8, @ptrCast(&path)),       @as([*:0]const u8, @ptrCast(&status)),
        @as([*:0]const u8, @ptrCast(&identity)),   @as([*:0]const u8, @ptrCast(&address)),
        @as([*:0]const u8, @ptrCast(&compatible)), @as([*:0]const u8, @ptrCast(&unit)),
    });
}

/// What `name` of `device` answers as a number, in hexadecimal; a dash
/// where it has none, a question mark where it is no number.
fn numberText(ab: *AcpiBase, device: *acpi.AcpiNode, name: [*:0]const u8, into: []u8) void {
    var text: Text = .{ .into = into };
    defer text.finish();
    const value = ab.EvaluateAcpi(device, name, null, 0, null) orelse return text.put("-");
    defer ab.FreeAcpiValue(value);
    if (value.kind != acpi.ACPI_VALUE_INTEGER) return text.put("?");
    text.hex(value.integer);
}

/// What `_UID` answers: a number in decimal, or its text.
fn unitText(ab: *AcpiBase, device: *acpi.AcpiNode, into: []u8) void {
    var text: Text = .{ .into = into };
    defer text.finish();
    const value = ab.EvaluateAcpi(device, "_UID", null, 0, null) orelse return text.put("-");
    defer ab.FreeAcpiValue(value);
    switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => text.decimal(value.integer),
        acpi.ACPI_VALUE_STRING => text.put(value.to.text[0..value.count]),
        else => text.put("?"),
    }
}

/// What `name` of `device` answers as identities - a number as its EISA
/// text, a string as it is, a package's each, a space between them; a
/// dash where it has none.
fn idText(ab: *AcpiBase, device: *acpi.AcpiNode, name: [*:0]const u8, into: []u8) void {
    var text: Text = .{ .into = into };
    defer text.finish();
    const value = ab.EvaluateAcpi(device, name, null, 0, null) orelse return text.put("-");
    defer ab.FreeAcpiValue(value);
    if (value.kind != acpi.ACPI_VALUE_PACKAGE) return putId(&text, value);
    for (value.to.elements[0..value.count], 0..) |*element, index| {
        if (index > 0) text.put(" ");
        putId(&text, element);
    }
}

fn putId(text: *Text, value: *const acpi.AcpiValue) void {
    switch (value.kind) {
        acpi.ACPI_VALUE_STRING => text.put(value.to.text[0..value.count]),
        acpi.ACPI_VALUE_INTEGER => {
            var eisa: [7]u8 = undefined;
            if (eisaText(value.integer, &eisa)) text.put(&eisa) else text.hex(value.integer);
        },
        else => text.put("?"),
    }
}

/// An EISA identity, as the number `_HID` and `_CID` give it, as its
/// seven characters: three letters of five bits each in its first two
/// bytes, the first byte highest, and the four hexadecimal digits of the
/// next two. False where the number is not one.
pub fn eisaText(value: u64, into: *[7]u8) bool {
    if (value > 0xFFFF_FFFF) return false;
    const maker: u16 = @as(u16, @as(u8, @truncate(value))) << 8 | @as(u8, @truncate(value >> 8));
    if (maker & 0x8000 != 0) return false;
    for (0..3) |index| {
        const letter: u8 = @truncate((maker >> @intCast(10 - 5 * index)) & 0x1F);
        if (letter < 1 or letter > 26) return false;
        into[index] = '@' + letter;
    }
    const digits = "0123456789ABCDEF";
    const product = [2]u8{ @truncate(value >> 16), @truncate(value >> 24) };
    into[3] = digits[product[0] >> 4];
    into[4] = digits[product[0] & 0x0F];
    into[5] = digits[product[1] >> 4];
    into[6] = digits[product[1] & 0x0F];
    return true;
}

/// Text put together into a buffer, cut where it is full, a NUL after.
const Text = struct {
    into: []u8,
    used: usize = 0,

    fn put(text: *Text, chars: []const u8) void {
        for (chars) |char| {
            if (text.used + 1 >= text.into.len) return;
            text.into[text.used] = if (char >= 0x20 and char < 0x7F) char else '?';
            text.used += 1;
        }
    }

    fn hex(text: *Text, value: u64) void {
        var digits: [18]u8 = undefined;
        var at: usize = digits.len;
        var rest = value;
        while (true) {
            at -= 1;
            digits[at] = "0123456789ABCDEF"[@intCast(rest & 0x0F)];
            rest >>= 4;
            if (rest == 0) break;
        }
        text.put("0x");
        text.put(digits[at..]);
    }

    fn decimal(text: *Text, value: u64) void {
        var digits: [20]u8 = undefined;
        var at: usize = digits.len;
        var rest = value;
        while (true) {
            at -= 1;
            digits[at] = '0' + @as(u8, @intCast(rest % 10));
            rest /= 10;
            if (rest == 0) break;
        }
        text.put(digits[at..]);
    }

    fn finish(text: *Text) void {
        if (text.into.len != 0) text.into[@min(text.used, text.into.len - 1)] = 0;
    }
};

// --- EVAL ------------------------------------------------------------------------------

/// The name at `path` read, or its method run with `words` as its
/// arguments, and what it answered shown.
pub fn evaluate(sys: *ExecBase, dl: *DosBase, path: [*:0]const u8, words: []const [*:0]const u8) i32 {
    const ab = resourceOf(sys) orelse return noResource(dl);
    if (words.len > MOST_ARGS) {
        _ = Printf(dl, "a method takes at most %u arguments\n", .{@as(u32, MOST_ARGS)});
        return dos.RETURN_FAIL;
    }
    var args: [MOST_ARGS]acpi.AcpiValue = undefined;
    for (words, 0..) |word, index| args[index] = argumentOf(word);
    var err: u32 = 0;
    const value = ab.EvaluateAcpi(null, path, &args, @intCast(words.len), &err) orelse {
        switch (err) {
            acpi.ACPIERR_NOT_FOUND => _ = Printf(dl, "%s: no such name\n", .{path}),
            acpi.ACPIERR_FAILED => _ = Printf(dl, "%s ended with an error: C:Log says which\n", .{path}),
            acpi.ACPIERR_BAD_ARGS => _ = Printf(dl, "%s: the arguments were refused\n", .{path}),
            acpi.ACPIERR_NO_MEMORY => _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, path),
            else => _ = Printf(dl, "%s: not evaluated (%u)\n", .{ path, err }),
        }
        return dos.RETURN_ERROR;
    };
    defer ab.FreeAcpiValue(value);
    show(dl, ab, value, 0, isIdentity(path));
    return dos.RETURN_OK;
}

/// Whether the name `path` ends in is an identity's, `_HID` or `_CID`,
/// as FindAcpiNode matches names: either case.
fn isIdentity(path: [*:0]const u8) bool {
    var length: usize = 0;
    while (path[length] != 0) length += 1;
    if (length < 4) return false;
    if (length > 4) {
        const before = path[length - 5];
        if (before != '.' and before != '\\' and before != '^') return false;
    }
    var name: [4]u8 = undefined;
    for (path[length - 4 .. length], 0..) |char, index| name[index] = if (char >= 'a' and char <= 'z') char - 32 else char;
    return eql(&name, "_HID") or eql(&name, "_CID");
}

fn eql(one: *const [4]u8, other: *const [4]u8) bool {
    for (one, other) |a, b| {
        if (a != b) return false;
    }
    return true;
}

/// An argument as typed: a number as an integer, anything else as a
/// string, which stays the command line's.
fn argumentOf(word: [*:0]const u8) acpi.AcpiValue {
    if (numberOf(word)) |number| return .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = number };
    var length: u32 = 0;
    while (word[length] != 0) length += 1;
    return .{ .kind = acpi.ACPI_VALUE_STRING, .count = length, .to = .{ .text = word } };
}

/// A number as typed: hexadecimal after "0x" or "$", decimal otherwise;
/// null where it is none or does not fit 64 bits.
fn numberOf(text: [*:0]const u8) ?u64 {
    var at: usize = 0;
    var base: u64 = 10;
    if (text[0] == '0' and (text[1] == 'x' or text[1] == 'X')) {
        base = 16;
        at = 2;
    } else if (text[0] == '$') {
        base = 16;
        at = 1;
    }
    if (text[at] == 0) return null;
    var value: u64 = 0;
    while (text[at] != 0) : (at += 1) {
        const char = text[at];
        const digit: u64 = switch (char) {
            '0'...'9' => char - '0',
            'a'...'f' => char - 'a' + 10,
            'A'...'F' => char - 'A' + 10,
            else => return null,
        };
        if (digit >= base) return null;
        const scaled = @mulWithOverflow(value, base);
        if (scaled[1] != 0) return null;
        const sum = @addWithOverflow(scaled[0], digit);
        if (sum[1] != 0) return null;
        value = sum[0];
    }
    return value;
}

/// A value, set in by `depth`, and what is inside it below it; an
/// integer as an EISA identity where it is an `identity`'s and is one.
fn show(dl: *DosBase, ab: *AcpiBase, value: *const acpi.AcpiValue, depth: u32, identity: bool) void {
    indent(dl, depth);
    switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => {
            var eisa: [8]u8 = @splat(0);
            if (identity and eisaText(value.integer, eisa[0..7])) {
                _ = Printf(dl, "%s (0x%lx)\n", .{ @as([*:0]const u8, @ptrCast(&eisa)), value.integer });
            } else {
                _ = Printf(dl, "0x%lx (%lu)\n", .{ value.integer, value.integer });
            }
        },
        acpi.ACPI_VALUE_STRING => _ = Printf(dl, "\"%s\"\n", .{value.to.text}),
        acpi.ACPI_VALUE_BUFFER => {
            _ = Printf(dl, "a buffer of %u bytes\n", .{value.count});
            showBytes(dl, value.to.bytes[0..value.count], depth + 1);
        },
        acpi.ACPI_VALUE_PACKAGE => {
            _ = Printf(dl, "a package of %u\n", .{value.count});
            for (value.to.elements[0..value.count]) |*element| {
                if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) return;
                show(dl, ab, element, depth + 1, identity);
            }
        },
        acpi.ACPI_VALUE_REFERENCE => {
            var path: [PATH_ROOM]u8 = undefined;
            _ = ab.GetAcpiPath(value.to.node, &path, path.len);
            _ = Printf(dl, "the name %s\n", .{@as([*:0]const u8, @ptrCast(&path))});
        },
        acpi.ACPI_VALUE_OTHER => {
            var path: [PATH_ROOM]u8 = undefined;
            _ = ab.GetAcpiPath(value.to.node, &path, path.len);
            _ = Printf(dl, "%s %s\n", .{ kindName(value.integer), @as([*:0]const u8, @ptrCast(&path)) });
        },
        else => _ = dl.PutStr("nothing\n"),
    }
}

/// A buffer's bytes in hexadecimal, sixteen a line, each line set in by
/// `depth` and starting with its offset.
fn showBytes(dl: *DosBase, bytes: []const u8, depth: u32) void {
    const digits = "0123456789ABCDEF";
    var offset: usize = 0;
    while (offset < bytes.len) : (offset += 16) {
        if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) return;
        indent(dl, depth);
        var line: [16 * 3 + 1]u8 = undefined;
        var used: usize = 0;
        for (bytes[offset..@min(offset + 16, bytes.len)]) |byte| {
            line[used] = digits[byte >> 4];
            line[used + 1] = digits[byte & 0x0F];
            line[used + 2] = ' ';
            used += 3;
        }
        line[used - 1] = 0;
        _ = Printf(dl, "%04lx  %s\n", .{ @as(u64, offset), @as([*:0]const u8, @ptrCast(&line)) });
    }
}

fn indent(dl: *DosBase, depth: u32) void {
    var at: u32 = 0;
    while (at < depth) : (at += 1) _ = dl.PutStr("  ");
}

/// What a name that holds no data holds, by the number EvaluateAcpi
/// gives it.
fn kindName(kind: u64) [*:0]const u8 {
    return switch (kind) {
        acpi.ACPI_TYPE_FIELD_UNIT => "a field",
        acpi.ACPI_TYPE_DEVICE => "a device",
        acpi.ACPI_TYPE_EVENT => "an event",
        acpi.ACPI_TYPE_METHOD => "a method",
        acpi.ACPI_TYPE_MUTEX => "a mutex",
        acpi.ACPI_TYPE_REGION => "a region",
        acpi.ACPI_TYPE_POWER => "a power resource",
        acpi.ACPI_TYPE_PROCESSOR => "a processor",
        acpi.ACPI_TYPE_THERMAL => "a thermal zone",
        acpi.ACPI_TYPE_BUFFER_FIELD => "a buffer's field",
        acpi.ACPI_TYPE_DDB_HANDLE => "a table's handle",
        acpi.ACPI_TYPE_DEBUG => "the debug object",
        else => "a name",
    };
}

fn noResource(dl: *DosBase) i32 {
    _ = dl.PutStr("no acpi.resource: the firmware's names are not read on this machine\n");
    return dos.RETURN_WARN;
}
