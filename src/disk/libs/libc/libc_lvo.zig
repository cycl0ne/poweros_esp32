// SPDX-License-Identifier: MIT
//! libc.library's jump table: the calls in slot order, and the checks
//! that hold the table to the SDK's contract - the signatures and the
//! documented LVOs at compile time, the slots in the test at the end.
//!
//! A call here is its own vector: each is written with the C calling
//! convention and the opener's base in front, as the SDK's interface
//! calls it, so the table needs no wrappers. `vectors` is made from the
//! SDK's list of LVOs, which the `.fd` orders: a call added there and
//! not in `calls` stops the build.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vec = exec.vec;
const libc_init = @import("libc_init.zig");

/// libc.library's interface, as the SDK generates it from
/// sdk/fd/libc_lib.fd.
const interface = sdk.interface.libc;
const LVO = interface.LVO;

/// Every call, by its name in the `.fd`.
pub const calls = struct {
    pub const libc_errno = @import("context/libc_errno.zig").libc_errno;
    pub const libc_stream = @import("context/libc_stream.zig").libc_stream;
    pub const libc_arguments = @import("context/libc_arguments.zig").libc_arguments;
    pub const malloc = @import("memory/malloc.zig").malloc;
    pub const calloc = @import("memory/calloc.zig").calloc;
    pub const realloc = @import("memory/realloc.zig").realloc;
    pub const free = @import("memory/free.zig").free;
    pub const memchr = @import("string/memchr.zig").memchr;
    pub const memcmp = @import("string/memcmp.zig").memcmp;
    pub const strlen = @import("string/strlen.zig").strlen;
    pub const strnlen = @import("string/strnlen.zig").strnlen;
    pub const strcpy = @import("string/strcpy.zig").strcpy;
    pub const strncpy = @import("string/strncpy.zig").strncpy;
    pub const strcat = @import("string/strcat.zig").strcat;
    pub const strncat = @import("string/strncat.zig").strncat;
    pub const strcmp = @import("string/strcmp.zig").strcmp;
    pub const strncmp = @import("string/strncmp.zig").strncmp;
    pub const strchr = @import("string/strchr.zig").strchr;
    pub const strrchr = @import("string/strrchr.zig").strrchr;
    pub const strstr = @import("string/strstr.zig").strstr;
    pub const strspn = @import("string/strspn.zig").strspn;
    pub const strcspn = @import("string/strcspn.zig").strcspn;
    pub const strpbrk = @import("string/strpbrk.zig").strpbrk;
    pub const strtok_r = @import("string/strtok_r.zig").strtok_r;
    pub const strdup = @import("string/strdup.zig").strdup;
    pub const strerror = @import("string/strerror.zig").strerror;
    pub const strtol = @import("stdlib/strtol.zig").strtol;
    pub const strtoul = @import("stdlib/strtoul.zig").strtoul;
    pub const strtod = @import("stdlib/strtod.zig").strtod;
    pub const qsort = @import("stdlib/qsort.zig").qsort;
    pub const bsearch = @import("stdlib/bsearch.zig").bsearch;
    pub const rand = @import("stdlib/rand.zig").rand;
    pub const srand = @import("stdlib/srand.zig").srand;
    pub const getenv = @import("stdlib/getenv.zig").getenv;
    pub const fopen = @import("stdio/fopen.zig").fopen;
    pub const fclose = @import("stdio/fclose.zig").fclose;
    pub const fflush = @import("stdio/fflush.zig").fflush;
    pub const fread = @import("stdio/fread.zig").fread;
    pub const fwrite = @import("stdio/fwrite.zig").fwrite;
    pub const fgetc = @import("stdio/fgetc.zig").fgetc;
    pub const fgets = @import("stdio/fgets.zig").fgets;
    pub const fputc = @import("stdio/fputc.zig").fputc;
    pub const fputs = @import("stdio/fputs.zig").fputs;
    pub const ungetc = @import("stdio/ungetc.zig").ungetc;
    pub const fseek = @import("stdio/fseek.zig").fseek;
    pub const ftell = @import("stdio/ftell.zig").ftell;
    pub const feof = @import("stdio/feof.zig").feof;
    pub const ferror = @import("stdio/ferror.zig").ferror;
    pub const clearerr = @import("stdio/clearerr.zig").clearerr;
    pub const setvbuf = @import("stdio/setvbuf.zig").setvbuf;
    pub const remove = @import("stdio/remove.zig").remove;
    pub const rename = @import("stdio/rename.zig").rename;
    pub const libc_print_stream = @import("stdio/libc_print_stream.zig").libc_print_stream;
    pub const libc_print_buffer = @import("stdio/libc_print_buffer.zig").libc_print_buffer;
    pub const isalnum = @import("ctype/isalnum.zig").isalnum;
    pub const isalpha = @import("ctype/isalpha.zig").isalpha;
    pub const isblank = @import("ctype/isblank.zig").isblank;
    pub const iscntrl = @import("ctype/iscntrl.zig").iscntrl;
    pub const isdigit = @import("ctype/isdigit.zig").isdigit;
    pub const isgraph = @import("ctype/isgraph.zig").isgraph;
    pub const islower = @import("ctype/islower.zig").islower;
    pub const isprint = @import("ctype/isprint.zig").isprint;
    pub const ispunct = @import("ctype/ispunct.zig").ispunct;
    pub const isspace = @import("ctype/isspace.zig").isspace;
    pub const isupper = @import("ctype/isupper.zig").isupper;
    pub const isxdigit = @import("ctype/isxdigit.zig").isxdigit;
    pub const tolower = @import("ctype/tolower.zig").tolower;
    pub const toupper = @import("ctype/toupper.zig").toupper;
    pub const abs = @import("stdlib/abs.zig").abs;
    pub const labs = @import("stdlib/labs.zig").labs;
    pub const div = @import("stdlib/div.zig").div;
    pub const ldiv = @import("stdlib/ldiv.zig").ldiv;
    pub const atoi = @import("stdlib/atoi.zig").atoi;
    pub const atol = @import("stdlib/atol.zig").atol;
    pub const atof = @import("stdlib/atof.zig").atof;
    pub const strtof = @import("stdlib/strtof.zig").strtof;
    pub const strtold = @import("stdlib/strtold.zig").strtold;
    pub const strtok = @import("string/strtok.zig").strtok;
    pub const strxfrm = @import("string/strxfrm.zig").strxfrm;
    pub const puts = @import("stdio/puts.zig").puts;
    pub const putchar = @import("stdio/putchar.zig").putchar;
    pub const getchar = @import("stdio/getchar.zig").getchar;
    pub const rewind = @import("stdio/rewind.zig").rewind;
    pub const perror = @import("stdio/perror.zig").perror;
    pub const atexit = @import("context/atexit.zig").atexit;
    pub const libc_exit_handlers = @import("context/libc_exit_handlers.zig").libc_exit_handlers;
    pub const libc_complain = @import("context/libc_complain.zig").libc_complain;
    pub const libc_assertion = @import("context/libc_assertion.zig").libc_assertion;
};

/// The files whose call carries its contract, above `pub fn <name>`.
const contract_files = [_][]const u8{
    @embedFile("context/libc_errno.zig"),
    @embedFile("context/libc_stream.zig"),
    @embedFile("context/libc_arguments.zig"),
    @embedFile("memory/malloc.zig"),
    @embedFile("memory/calloc.zig"),
    @embedFile("memory/realloc.zig"),
    @embedFile("memory/free.zig"),
    @embedFile("string/memchr.zig"),
    @embedFile("string/memcmp.zig"),
    @embedFile("string/strlen.zig"),
    @embedFile("string/strnlen.zig"),
    @embedFile("string/strcpy.zig"),
    @embedFile("string/strncpy.zig"),
    @embedFile("string/strcat.zig"),
    @embedFile("string/strncat.zig"),
    @embedFile("string/strcmp.zig"),
    @embedFile("string/strncmp.zig"),
    @embedFile("string/strchr.zig"),
    @embedFile("string/strrchr.zig"),
    @embedFile("string/strstr.zig"),
    @embedFile("string/strspn.zig"),
    @embedFile("string/strcspn.zig"),
    @embedFile("string/strpbrk.zig"),
    @embedFile("string/strtok_r.zig"),
    @embedFile("string/strdup.zig"),
    @embedFile("string/strerror.zig"),
    @embedFile("stdlib/strtol.zig"),
    @embedFile("stdlib/strtoul.zig"),
    @embedFile("stdlib/strtod.zig"),
    @embedFile("stdlib/qsort.zig"),
    @embedFile("stdlib/bsearch.zig"),
    @embedFile("stdlib/rand.zig"),
    @embedFile("stdlib/srand.zig"),
    @embedFile("stdlib/getenv.zig"),
    @embedFile("stdio/fopen.zig"),
    @embedFile("stdio/fclose.zig"),
    @embedFile("stdio/fflush.zig"),
    @embedFile("stdio/fread.zig"),
    @embedFile("stdio/fwrite.zig"),
    @embedFile("stdio/fgetc.zig"),
    @embedFile("stdio/fgets.zig"),
    @embedFile("stdio/fputc.zig"),
    @embedFile("stdio/fputs.zig"),
    @embedFile("stdio/ungetc.zig"),
    @embedFile("stdio/fseek.zig"),
    @embedFile("stdio/ftell.zig"),
    @embedFile("stdio/feof.zig"),
    @embedFile("stdio/ferror.zig"),
    @embedFile("stdio/clearerr.zig"),
    @embedFile("stdio/setvbuf.zig"),
    @embedFile("stdio/remove.zig"),
    @embedFile("stdio/rename.zig"),
    @embedFile("stdio/libc_print_stream.zig"),
    @embedFile("stdio/libc_print_buffer.zig"),
    @embedFile("ctype/isalnum.zig"),
    @embedFile("ctype/isalpha.zig"),
    @embedFile("ctype/isblank.zig"),
    @embedFile("ctype/iscntrl.zig"),
    @embedFile("ctype/isdigit.zig"),
    @embedFile("ctype/isgraph.zig"),
    @embedFile("ctype/islower.zig"),
    @embedFile("ctype/isprint.zig"),
    @embedFile("ctype/ispunct.zig"),
    @embedFile("ctype/isspace.zig"),
    @embedFile("ctype/isupper.zig"),
    @embedFile("ctype/isxdigit.zig"),
    @embedFile("ctype/tolower.zig"),
    @embedFile("ctype/toupper.zig"),
    @embedFile("stdlib/abs.zig"),
    @embedFile("stdlib/labs.zig"),
    @embedFile("stdlib/div.zig"),
    @embedFile("stdlib/ldiv.zig"),
    @embedFile("stdlib/atoi.zig"),
    @embedFile("stdlib/atol.zig"),
    @embedFile("stdlib/atof.zig"),
    @embedFile("stdlib/strtof.zig"),
    @embedFile("stdlib/strtold.zig"),
    @embedFile("string/strtok.zig"),
    @embedFile("string/strxfrm.zig"),
    @embedFile("stdio/puts.zig"),
    @embedFile("stdio/putchar.zig"),
    @embedFile("stdio/getchar.zig"),
    @embedFile("stdio/rewind.zig"),
    @embedFile("stdio/perror.zig"),
    @embedFile("context/atexit.zig"),
    @embedFile("context/libc_exit_handlers.zig"),
    @embedFile("context/libc_complain.zig"),
    @embedFile("context/libc_assertion.zig"),
};

const call_names = @typeInfo(LVO).@"struct".decls;

comptime {
    for (call_names) |d| {
        const f = @field(calls, d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("libc.library: " ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(40_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "libc.library", "pub fn ");
}

/// The jump table, in slot order: Open, Close, Expunge and ExtFunc, then
/// one call for each `.fd` line.
pub const vectors = blk: {
    var table: [4 + call_names.len]*const anyopaque = undefined;
    table[0] = vec(libc_init.openVector);
    table[1] = vec(libc_init.closeVector);
    table[2] = vec(libc_init.expungeVector);
    table[3] = vec(exec.libExtFunc);
    var filled: [call_names.len]bool = @splat(false);
    for (call_names) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        table[index] = vec(@field(calls, d.name));
        filled[index - 4] = true;
    }
    for (filled) |one| if (!one) @compileError("libc.library: a slot of the .fd has no call");
    break :blk table;
};

// --- tests (host: ./zig build test-libc) --------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then one call for each line of the .fd" {
    try testing.expectEqual(@as(usize, 4 + call_names.len), vectors.len);
    inline for (call_names) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(calls, d.name)), vectors[index]);
    }
}
