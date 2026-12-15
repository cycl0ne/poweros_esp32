// SPDX-License-Identifier: MIT
//! The SDK as a Zig package: what a program, a library or a device for the
//! system builds against, and the tools that turn one into a load file.
//!
//! A package that depends on it (`zig fetch --save`, or a `.path` in its
//! build.zig.zon) takes the `sdk` module for its imports and builds each
//! program with `addProgram`, which knows the rest: the chip, the linker
//! script, the relocations kept and the load file made from them.
//!
//!   const poweros = @import("poweros_sdk");
//!   const dep = b.dependency("poweros_sdk", .{});
//!   const seg = poweros.addProgram(b, dep, .{ .name = "hello", .root = b.path("hello.zig") });
//!   b.getInstallStep().dependOn(&b.addInstallBinFile(seg, "hello.seg").step);
//!
//! Its own steps: `fd` writes the libraries' interfaces (`interface/`)
//! from their `.fd` files, and `test` fails when one of them is not up to
//! date.

const std = @import("std");

/// The ESP32-S3: what its programs are built for.
pub const target_query: std.Target.Query = .{
    .cpu_arch = .xtensa,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.xtensa.cpu.esp32s3 },
};

/// The chips code is built for. `a64v80` is AArch64 as `a64psci` is -
/// the same kernel, the same hardware layer - for the cores of ARMv8.0
/// alone (`a64v80_target_query`), with a disk image of its own.
pub const Chip = enum { esp32s3, esp32p4, rv64sbi, a64psci, x64uefi, a64v80 };

/// The ESP32-P4's HP cores: RV32IMAFC with the CSR and fence.i
/// instructions, and none of the chip's own extensions (PIE, hardware
/// loops), whose state no task carries yet.
pub const p4_target_query: std.Target.Query = .{
    .cpu_arch = .riscv32,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.riscv.cpu.generic_rv32 },
    .cpu_features_add = std.Target.riscv.featureSet(&.{ .m, .a, .f, .c, .zicsr, .zifencei }),
};

/// A RISC-V 64 machine in supervisor mode under SBI firmware (OpenSBI):
/// QEMU's virt and the StarFive JH7110's U74 cores. RV64GC, so the LP64D
/// ABI: a task carries the D extension's FPU registers. Scheduled for the
/// U74: the instructions are RV64GC's alone, so QEMU runs the same code,
/// but LLVM knows the in-order core's latencies and fills them - without
/// it, a chain of FPU operations waits out every one.
pub const rv64_target_query: std.Target.Query = .{
    .cpu_arch = .riscv64,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.riscv.cpu.sifive_u74 },
    .cpu_features_add = std.Target.riscv.featureSet(&.{ .m, .a, .f, .d, .c, .zicsr, .zifencei }),
};

/// An AArch64 machine at EL1 under PSCI firmware: QEMU's virt with a
/// Cortex-A76, and the Raspberry Pi CM5's BCM2712, whose cores are A76s.
/// ARMv8.2-A with the LSE atomics, NEON and the AES and SHA instructions
/// (the BCM2712 has the crypto extension): a task carries the 32 vector
/// registers.
pub const a64_target_query: std.Target.Query = .{
    .cpu_arch = .aarch64,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.aarch64.cpu.cortex_a76 },
};

/// An AArch64 machine of ARMv8.0-A cores: the Raspberry Pi CM4's BCM2711,
/// whose cores are Cortex-A72s - no LSE atomics, so exclusive loads and
/// stores instead, and no crypto extension; CRC32 they have. Everything
/// else as `a64_target_query`: the same kernel at EL1, the same 32 vector
/// registers in a task. A chip of its own, so the A76 machines keep what
/// their cores have.
pub const a64v80_target_query: std.Target.Query = .{
    .cpu_arch = .aarch64,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.aarch64.cpu.cortex_a72 },
    // LLVM's A72 has the crypto extension; the BCM2711's cores were made
    // without it.
    .cpu_features_sub = std.Target.aarch64.featureSet(&.{ .aes, .sha2 }),
};

/// An x86-64 machine started by UEFI firmware: QEMU's q35, and a PC. The
/// baseline of the architecture's second generation (x86-64-v2: SSE up to
/// 4.2, CMPXCHG16B, POPCNT), which every machine made since 2009 has and
/// the emulator's default core does - not v3, whose AVX would put another
/// 512 bytes of vector state in every task's frame for no gain here. A
/// task carries the SSE registers.
///
/// **Without the red zone.** The ABI lets a leaf function use the 128
/// bytes below the stack pointer without moving it, and an interrupt on
/// this architecture pushes its frame at that same stack pointer: the two
/// cannot both hold. Every piece of the system is built with it off - the
/// kernel (`build.zig`), the programs (`programTargetQuery`) - so that
/// nothing in the system keeps anything below its stack pointer.
pub const x64_target_query: std.Target.Query = .{
    .cpu_arch = .x86_64,
    .os_tag = .freestanding,
    .abi = .none,
    .cpu_model = .{ .explicit = &std.Target.x86.cpu.x86_64_v2 },
};

/// What a program for `chip` is built for. On the P4 without the linker's
/// relaxation: it may turn a PC-relative sequence into one that holds an
/// address, which would not survive the move to where the loader puts it.
pub fn programTargetQuery(chip: Chip) std.Target.Query {
    return switch (chip) {
        .esp32s3 => target_query,
        .esp32p4 => blk: {
            var query = p4_target_query;
            query.cpu_features_sub = std.Target.riscv.featureSet(&.{.relax});
            break :blk query;
        },
        .rv64sbi => blk: {
            var query = rv64_target_query;
            query.cpu_features_sub = std.Target.riscv.featureSet(&.{.relax});
            break :blk query;
        },
        .a64psci => a64_target_query,
        .a64v80 => a64v80_target_query,
        .x64uefi => x64_target_query,
    };
}

/// The libraries with an `.fd` file, each made into `interface/<name>.zig`.
const interfaces = [_][]const u8{ "exec", "utility", "unicode", "timer", "watchdog", "dma", "platform", "expander", "expansion", "gpio", "jpeg", "video", "vchiq", "dos", "rtg", "rtgdriver", "rta", "graphics", "layers", "intuition", "input", "keymap", "console", "colorwheel", "bsdsocket", "crypto", "diskfont", "truetype", "truetypeshaping", "asl", "iffparse", "commodities", "datatypes", "motion", "rdb", "tls", "modbus", "filter", "icon", "anvil", "usb", "usbclass", "battery", "usbport", "battclock", "battmem", "thermal", "power", "amdgpu", "audiocodec", "media", "videoparse", "videocodec", "vcodec", "acodec", "mcontainer", "ramlib", "wpa", "pci", "facet", "compression", "http", "locale", "update", "vector", "css", "html", "paintio", "paintfx", "json", "bluetooth", "hid", "btprofile", "acpi", "libc", "regexp", "numeral", "videoencode", "sqlite" };

pub fn build(b: *std.Build) void {
    const sdk = b.addModule("sdk", .{ .root_source_file = b.path("sdk.zig") });

    // A linked program into a load file for dos's LoadSeg.
    const elf2seg = b.addExecutable(.{
        .name = "elf2seg",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/elf2seg/elf2seg.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    elf2seg.root_module.addImport("sdk", sdk);
    b.installArtifact(elf2seg);

    // A program's linker script with the chip ROM's addresses added, for
    // one that links a vendor archive.
    const romld = b.addExecutable(.{
        .name = "romld",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/romld/romld.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    b.installArtifact(romld);
    const romld_tests = b.addTest(.{ .root_module = romld.root_module });

    // A foreign archive's in-place addends folded into its relocations,
    // so that LLD links it as the GNU linker would.
    const addends = b.addExecutable(.{
        .name = "addends",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/addends/addends.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    b.installArtifact(addends);
    const addends_tests = b.addTest(.{ .root_module = addends.root_module });

    // A library's .fd file into its interface.
    const fd2zig = b.addExecutable(.{
        .name = "fd2zig",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/fd2zig/fd2zig.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    b.installArtifact(fd2zig);

    // A program's strings into the module it is built with, and a
    // translation of them into a catalog file.
    const catcomp = b.addExecutable(.{
        .name = "catcomp",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/catcomp/catcomp.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    b.installArtifact(catcomp);
    const catcomp_tests = b.addTest(.{ .root_module = catcomp.root_module });

    const fd_step = b.step("fd", "Generate the interfaces (interface/) from fd/");
    const test_step = b.step("test", "Check that every interface is up to date with its .fd file, and test the tools");
    test_step.dependOn(&b.addRunArtifact(addends_tests).step);
    test_step.dependOn(&b.addRunArtifact(romld_tests).step);
    test_step.dependOn(&b.addRunArtifact(catcomp_tests).step);

    // elf2seg refuses what a loaded RISC-V, AArch64 or x86-64 program
    // could not survive: absolute addresses in its code, and a direct call
    // to a fixed address.
    const refused = [_]struct {
        name: []const u8,
        root: []const u8,
        chip: Chip,
        code_model: std.builtin.CodeModel,
        /// Whether the code is built to be placed anywhere, which is what
        /// an x86-64 program wants; null where the code model settles it.
        pic: ?bool = null,
        says: []const u8,
    }{
        .{ .name = "absolute", .root = "tools/elf2seg/tests/absolute.zig", .chip = .esp32p4, .code_model = .medlow, .says = "an absolute address in the code" },
        .{ .name = "romcall", .root = "tools/elf2seg/tests/romcall.zig", .chip = .esp32p4, .code_model = .medany, .says = "a fixed address, PC-relatively" },
        .{ .name = "absolute_a64", .root = "tools/elf2seg/tests/absolute.zig", .chip = .a64psci, .code_model = .large, .says = "an absolute address in the code" },
        .{ .name = "romcall_a64", .root = "tools/elf2seg/tests/romcall.zig", .chip = .a64psci, .code_model = .small, .says = "a fixed address, PC-relatively" },
        .{ .name = "absolute_x64", .root = "tools/elf2seg/tests/absolute.zig", .chip = .x64uefi, .code_model = .small, .pic = false, .says = "an absolute address in the code" },
        .{ .name = "romcall_x64", .root = "tools/elf2seg/tests/romcall.zig", .chip = .x64uefi, .code_model = .small, .pic = true, .says = "a fixed address, PC-relatively" },
    };
    for (refused) |case| {
        const exe = b.addExecutable(.{ .name = case.name, .root_module = b.createModule(.{
            .root_source_file = b.path(case.root),
            .target = b.resolveTargetQuery(programTargetQuery(case.chip)),
            .optimize = .ReleaseSmall,
            .strip = false,
            .single_threaded = true,
            .unwind_tables = .none,
            .code_model = case.code_model,
            .pic = case.pic,
        }) });
        exe.entry = .{ .symbol_name = "_program_entry" };
        exe.link_emit_relocs = true;
        exe.setLinkerScript(b.path(switch (case.chip) {
            .a64psci, .a64v80 => "program_a64psci.ld",
            .x64uefi => "program_x64uefi.ld",
            else => "program_esp32p4.ld",
        }));
        const convert = b.addRunArtifact(elf2seg);
        convert.addArtifactArg(exe);
        _ = convert.addOutputFileArg(b.fmt("{s}.seg", .{case.name}));
        convert.expectExitCode(1);
        convert.expectStdErrMatch(case.says);
        test_step.dependOn(&convert.step);
    }
    for (interfaces) |name| {
        const fd = b.path(b.fmt("fd/{s}_lib.fd", .{name}));
        const interface = b.fmt("interface/{s}.zig", .{name});
        const generate = b.addRunArtifact(fd2zig);
        generate.addFileArg(fd);
        generate.addArg(b.pathFromRoot(interface));
        generate.has_side_effects = true;
        fd_step.dependOn(&generate.step);

        const check = b.addRunArtifact(fd2zig);
        check.addArg("--check");
        check.addFileArg(fd);
        check.addFileArg(b.path(interface));
        test_step.dependOn(&check.step);
    }

    // poweros-cc, the C compiler a Makefile is handed (tools/cc), and
    // what it finds beside itself: the headers, elf2seg, and for each
    // chip the SDK's start and the C names as an archive, with the
    // chip's linker script.
    const cc_step = b.step("cc", "Install poweros-cc, the C compiler for Makefiles, with its headers and each chip's start");
    for ([_][]const u8{ "poweros-cc", "poweros-rv64-cc", "poweros-a64-cc", "poweros-a64v80-cc", "poweros-x64-cc", "poweros-ar", "poweros-ranlib" }) |name| {
        cc_step.dependOn(&b.addInstallBinFile(b.path("tools/cc/poweros-cc"), name).step);
    }
    cc_step.dependOn(&b.addInstallArtifact(elf2seg, .{}).step);
    cc_step.dependOn(&b.addInstallDirectory(.{ .source_dir = b.path("include"), .install_dir = .prefix, .install_subdir = "include" }).step);
    // The Zig that built the archives is the one that links with them.
    cc_step.dependOn(&b.addInstallFileWithDir(b.addWriteFiles().add("zig", b.graph.zig_exe), .{ .custom = "lib/poweros" }, "zig").step);
    for ([_]Chip{ .rv64sbi, .a64psci, .a64v80, .x64uefi }) |chip| {
        const folder: std.Build.InstallDir = .{ .custom = b.fmt("lib/poweros/{s}", .{@tagName(chip)}) };
        cc_step.dependOn(&b.addInstallArtifact(addCStart(b, sdk, chip), .{ .dest_dir = .{ .override = folder } }).step);
        cc_step.dependOn(&b.addInstallFileWithDir(b.path(switch (chip) {
            .rv64sbi => "program_rv64sbi.ld",
            .a64psci, .a64v80 => "program_a64psci.ld",
            .x64uefi => "program_x64uefi.ld",
            else => unreachable,
        }), folder, "program.ld").step);
    }
}

/// A program's strings, from its catalog descriptor (`.cd`), as the module
/// it imports (tools/catcomp): their numbers, the strings built in, and the
/// catalog's name and version for sdk.locale's `Strings`. `catalog_name` is
/// the name locale.library looks the catalog up by - the program's place
/// on the disk and `.catalog` (`c/test/locale.catalog`).
pub fn addStrings(b: *std.Build, dep: *std.Build.Dependency, descriptor: std.Build.LazyPath, catalog_name: []const u8) *std.Build.Module {
    const run = b.addRunArtifact(dep.artifact("catcomp"));
    run.addArg("strings");
    run.addFileArg(descriptor);
    run.addArg(catalog_name);
    const module = run.addOutputFileArg("strings.zig");
    return b.createModule(.{ .root_source_file = module });
}

/// A translation (`.ct`) of a program's strings as the catalog file that
/// goes on the disk at `LOCALE:Catalogs/<language>/<catalog_name>`
/// (tools/catcomp), checked against the descriptor.
pub fn addCatalog(b: *std.Build, dep: *std.Build.Dependency, descriptor: std.Build.LazyPath, translation: std.Build.LazyPath, catalog_name: []const u8) std.Build.LazyPath {
    const run = b.addRunArtifact(dep.artifact("catcomp"));
    run.addArg("catalog");
    run.addFileArg(descriptor);
    run.addFileArg(translation);
    run.addArg(catalog_name);
    return run.addOutputFileArg(std.fs.path.basename(catalog_name));
}

/// A kernel for the AMD graphics block's compute engine, built from
/// `root` by the build's own compiler for the block on the NucBox - gfx1103,
/// the graphics block 11.0.1 that amdgpu.resource knows - and linked into
/// a code object (`<name>.co`): an ELF shared object of the vendor's kind,
/// which amdgpu.resource's LoadGPUCode loads and FindGPUKernel finds the
/// kernels of. A program takes it in with `@embedFile` of the import it
/// is handed as. Built optimized for speed: a kernel has no panic handler
/// to go to, so its checks would have nowhere to fail to.
pub fn addGPUCode(b: *std.Build, root: std.Build.LazyPath, name: []const u8) std.Build.LazyPath {
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .amdgcn,
        .os_tag = .amdhsa,
        .cpu_model = .{ .explicit = &std.Target.amdgcn.cpu.gfx1103 },
    });
    const object = b.addObject(.{
        .name = b.fmt("{s}_gpu", .{name}),
        .root_module = b.createModule(.{ .root_source_file = root, .target = target, .optimize = .ReleaseFast }),
    });
    const link = b.addSystemCommand(&.{ b.graph.zig_exe, "ld.lld", "-shared", "-o" });
    const code = link.addOutputFileArg(b.fmt("{s}.co", .{name}));
    link.addFileArg(object.getEmittedBin());
    return code;
}

/// What `addProgram` builds.
pub const Program = struct {
    /// The name of the compile artifact, and of the load file (`<name>.seg`).
    /// A name with a dot or a dash in it - `hid.library` - is kept for
    /// the load file; the artifact gets underscores instead.
    name: []const u8,
    /// Its root source file.
    root: std.Build.LazyPath,
    optimize: std.builtin.OptimizeMode = .ReleaseSafe,
    /// The chip it runs on.
    chip: Chip = .esp32s3,
    /// Foreign archives linked in (`.a`): code built by GCC for the same
    /// chip and the windowed ABI, such as the radio's vendor libraries.
    /// Each goes through tools/addends first; only what the program
    /// reaches is kept.
    archives: []const std.Build.LazyPath = &.{},
    /// Linker scripts that name the chip ROM's functions and data, for
    /// archives that call into mask ROM; their addresses are added to
    /// `program.ld` (tools/romld) and left alone by elf2seg.
    rom_scripts: []const std.Build.LazyPath = &.{},
    /// Modules compiled into it beside the SDK, by the names it imports
    /// them by: code of the disk's own that a program shares with another
    /// rather than loading it.
    imports: []const std.Build.Module.Import = &.{},
    /// C sources compiled into it beside its root, against the headers
    /// of `include/`: a C program's own files (`addCProgram`), or C code
    /// a library of Zig's carries. With them come `libc/variadic.c` (the
    /// `printf` family) and, for the root to import, the module `crt`
    /// (`libc/crt.zig`): the C names of libc.library's calls, each a jump
    /// through its table, `setjmp`, and the small calls that stay in the
    /// program. A C program's root is the SDK's start, which opens the
    /// library and hands its base to those; a library of Zig's does that
    /// itself in its init - `@import("crt").stubs.use(base)`.
    c_sources: []const std.Build.LazyPath = &.{},
    /// What the C compiler is told beside what the chip asks for:
    /// `-DNAME`, `-std=c99`, `-Wno-...`.
    c_flags: []const []const u8 = &.{},
    /// Folders of headers the C sources include from, after the SDK's.
    c_includes: []const std.Build.LazyPath = &.{},
};

/// A program in C: its sources, linked with the SDK's start
/// (`libc/start.zig`), which opens libc.library, makes `argc` and `argv`
/// from the argument line and calls `main`. For the 64-bit machines
/// alone, as libc.library is.
pub const CProgram = struct {
    /// The load file's name.
    name: []const u8,
    /// Its C sources.
    sources: []const std.Build.LazyPath,
    /// What the C compiler is told beside what the chip asks for.
    flags: []const []const u8 = &.{},
    /// Folders of headers of its own.
    includes: []const std.Build.LazyPath = &.{},
    optimize: std.builtin.OptimizeMode = .ReleaseSafe,
    /// The chip it runs on: one of the 64-bit ones.
    chip: Chip = .rv64sbi,
};

/// Whether C code is built for `chip`: libc.library is on the 64-bit
/// machines alone.
pub fn hasC(chip: Chip) bool {
    return switch (chip) {
        .esp32s3, .esp32p4 => false,
        .rv64sbi, .a64psci, .a64v80, .x64uefi => true,
    };
}

/// A C program built for the chip and made into a load file, as
/// `addProgram` makes one of Zig's.
pub fn addCProgram(b: *std.Build, dep: *std.Build.Dependency, program: CProgram) std.Build.LazyPath {
    if (!hasC(program.chip)) @panic("addCProgram: C programs are built for the 64-bit machines alone");
    return addLoadFile(b, dep, .{
        .name = program.name,
        .root = dep.path("libc/start.zig"),
        .optimize = program.optimize,
        .chip = program.chip,
        .c_sources = program.sources,
        .c_flags = program.flags,
        .c_includes = program.includes,
    }, true);
}

/// What the C compiler is told for `chip` before a program's own flags.
///
/// On x86-64 every name is hidden, declarations of other files' names
/// among them: a program is linked whole, nothing in it is ever looked
/// up at run time, and code built to be placed anywhere (`-fPIC`) would
/// otherwise reach each name of another file - `stdout`, `errno`'s
/// pointer, a function whose address it takes - through an entry of the
/// global offset table, a word the load file cannot name to the loader
/// (elf2seg refuses it). Hidden, the reach is an offset from the
/// instruction, as it is on the other chips without being asked.
fn cFlags(chip: Chip) []const []const u8 {
    return switch (chip) {
        .x64uefi => &.{ "-fvisibility=hidden", "-Xclang", "-fapply-global-visibility-to-externs" },
        else => &.{},
    };
}

/// A program, library, device or handler built for the chip and made into
/// a load file: the `.seg` dos's LoadSeg reads. What goes on the disk.
///
/// It is linked with the SDK's `program.ld` (`program_esp32p4.ld` on the
/// P4 and `program_rv64sbi.ld` on RV64, where the code is PC-relative,
/// -mcmodel=medany; `program_a64psci.ld` on AArch64, where it is too, by
/// ADRP pairs - the small code model - and the loader keeps its 4 KiB
/// pages where they were; `program_x64uefi.ld` on x86-64, where every
/// instruction is RIP-relative) and with the
/// linker's relocations kept (`--emit-relocs`); `elf2seg` keeps the ones
/// that hold an address and makes the load file from them. The entry is
/// `_program_entry`, which a command exports; a module's ROM tag is what
/// ramlib or dos finds in it instead.
pub fn addProgram(b: *std.Build, dep: *std.Build.Dependency, program: Program) std.Build.LazyPath {
    return addLoadFile(b, dep, program, false);
}

/// `addProgram`; for a C program (`c_start`) with the part of the SDK's
/// start that is written in C.
fn addLoadFile(b: *std.Build, dep: *std.Build.Dependency, program: Program, c_start: bool) std.Build.LazyPath {
    const target = b.resolveTargetQuery(programTargetQuery(program.chip));
    const code_model: std.builtin.CodeModel = switch (program.chip) {
        .esp32s3 => .default,
        .esp32p4, .rv64sbi => .medany,
        .a64psci, .a64v80, .x64uefi => .small,
    };
    // The 128 bytes an x86-64 leaf function may keep below its stack
    // pointer, where an interrupt pushes its frame: see `x64_target_query`.
    const red_zone: ?bool = if (program.chip == .x64uefi) false else null;
    // x86-64 reaches its data absolutely unless the code is built to be
    // placed anywhere: a loaded program is, so every reach is made
    // relative to the instruction pointer. The other chips' code models
    // (medany, small) are PC-relative already.
    const pic: ?bool = if (program.chip == .x64uefi) true else null;
    const own = b.createModule(.{
        .root_source_file = program.root,
        .target = target,
        .optimize = program.optimize,
        .single_threaded = true,
        .unwind_tables = .none,
        .code_model = code_model,
        .red_zone = red_zone,
        .pic = pic,
    });
    own.addImport("sdk", dep.module("sdk"));
    for (program.imports) |import| own.addImport(import.name, import.module);
    // The root is the SDK's program.zig, which takes the program's own
    // root in and gives it the SDK's panic handler.
    const module = b.createModule(.{
        .root_source_file = dep.path("program.zig"),
        .target = target,
        .optimize = program.optimize,
        .single_threaded = true,
        .unwind_tables = .none,
        .code_model = code_model,
        .red_zone = red_zone,
        .pic = pic,
    });
    module.addImport("sdk", dep.module("sdk"));
    module.addImport("program", own);
    if (program.c_sources.len != 0) {
        // C that is not ours is not held to what the compiler can prove
        // undefined: a trap in the middle of somebody's hash function
        // says nothing a Guru would not.
        module.sanitize_c = .off;
        module.stack_protector = false;
        module.addIncludePath(dep.path("include"));
        for (program.c_includes) |folder| module.addIncludePath(folder);
        const chip_flags = cFlags(program.chip);
        // `__FILE__`, which a failed `assert` prints, names a source by
        // its place in the package that builds it, not by where that
        // package lies on the machine it was built on.
        const file_names: []const []const u8 = &.{b.fmt("-fmacro-prefix-map={s}/=", .{b.build_root.path orelse "."})};
        const flags = std.mem.concat(b.allocator, []const u8, &.{ chip_flags, file_names, program.c_flags }) catch @panic("OOM");
        for (program.c_sources) |source| module.addCSourceFile(.{ .file = source, .flags = flags });
        // The SDK's own C: the printf family, which only a C compiler
        // can write, and for a C program what its start says in C. Not
        // held to the program's flags.
        const sdk_flags = std.mem.concat(b.allocator, []const u8, &.{ chip_flags, &.{ "-std=c11", "-Wall", "-Wextra" } }) catch @panic("OOM");
        module.addCSourceFile(.{ .file = dep.path("libc/variadic.c"), .flags = sdk_flags });
        if (c_start) {
            module.addCSourceFile(.{ .file = dep.path("libc/start.c"), .flags = sdk_flags });
            // sqlite3.h's calls of `...`: a C program's, beside the stubs
            // of sqlite.library's names (libc/sqlite3.zig).
            module.addCSourceFile(.{ .file = dep.path("libc/sqlite3.c"), .flags = sdk_flags });
        }
        // What the root reaches the C library's names through.
        const crt = b.createModule(.{
            .root_source_file = dep.path("libc/crt.zig"),
            .target = target,
            .optimize = program.optimize,
            .single_threaded = true,
            .unwind_tables = .none,
            .code_model = code_model,
            .red_zone = red_zone,
            .pic = pic,
        });
        crt.addImport("sdk", dep.module("sdk"));
        own.addImport("crt", crt);
    }
    const artifact_name = b.dupe(program.name);
    for (artifact_name) |*char| if (char.* == '.' or char.* == '-') {
        char.* = '_';
    };
    const exe = b.addExecutable(.{ .name = artifact_name, .root_module = module });
    const script_name = switch (program.chip) {
        .esp32s3 => "program.ld",
        .esp32p4 => "program_esp32p4.ld",
        .rv64sbi => "program_rv64sbi.ld",
        .a64psci, .a64v80 => "program_a64psci.ld",
        .x64uefi => "program_x64uefi.ld",
    };
    if (program.rom_scripts.len == 0) {
        exe.setLinkerScript(dep.path(script_name));
    } else {
        const merge = b.addRunArtifact(dep.artifact("romld"));
        merge.addFileArg(dep.path(script_name));
        const script = merge.addOutputFileArg(b.fmt("{s}.ld", .{program.name}));
        for (program.rom_scripts) |rom| merge.addFileArg(rom);
        exe.setLinkerScript(script);
    }
    for (program.archives, 0..) |archive, index| {
        const fold = b.addRunArtifact(dep.artifact("addends"));
        fold.addFileArg(archive);
        module.addObjectFile(fold.addOutputFileArg(b.fmt("{s}-{d}.a", .{ program.name, index })));
    }
    exe.entry = .{ .symbol_name = "_program_entry" };
    exe.link_emit_relocs = true;
    // A section per function, so each function's literal pool lies just
    // before its code (program.ld): an l32r reaches 256 KiB back, and a
    // program larger than that with one pool for all its code fails to
    // link.
    exe.link_function_sections = true;

    const convert = b.addRunArtifact(dep.artifact("elf2seg"));
    convert.addArtifactArg(exe);
    return convert.addOutputFileArg(b.fmt("{s}.seg", .{program.name}));
}

/// What `poweros-cc` links every C program with (`libpoweros_c.a`): the
/// SDK's start and the C names of libc.library, built for `chip` as
/// `addLoadFile` builds them into a C program of the tree's - the same
/// roots, the same code model, the same C of the SDK's own. Keep the two
/// alike.
fn addCStart(b: *std.Build, sdk: *std.Build.Module, chip: Chip) *std.Build.Step.Compile {
    const target = b.resolveTargetQuery(programTargetQuery(chip));
    const optimize: std.builtin.OptimizeMode = .ReleaseSafe;
    const code_model: std.builtin.CodeModel = switch (chip) {
        .rv64sbi => .medany,
        else => .small,
    };
    const red_zone: ?bool = if (chip == .x64uefi) false else null;
    const pic: ?bool = if (chip == .x64uefi) true else null;
    const own = b.createModule(.{
        .root_source_file = b.path("libc/start.zig"),
        .target = target,
        .optimize = optimize,
        .single_threaded = true,
        .unwind_tables = .none,
        .code_model = code_model,
        .red_zone = red_zone,
        .pic = pic,
    });
    own.addImport("sdk", sdk);
    const module = b.createModule(.{
        .root_source_file = b.path("program.zig"),
        .target = target,
        .optimize = optimize,
        .single_threaded = true,
        .unwind_tables = .none,
        .code_model = code_model,
        .red_zone = red_zone,
        .pic = pic,
    });
    module.addImport("sdk", sdk);
    module.addImport("program", own);
    module.sanitize_c = .off;
    module.stack_protector = false;
    module.addIncludePath(b.path("include"));
    const sdk_flags = std.mem.concat(b.allocator, []const u8, &.{ cFlags(chip), &.{ "-std=c11", "-Wall", "-Wextra" } }) catch @panic("OOM");
    module.addCSourceFile(.{ .file = b.path("libc/variadic.c"), .flags = sdk_flags });
    module.addCSourceFile(.{ .file = b.path("libc/start.c"), .flags = sdk_flags });
    module.addCSourceFile(.{ .file = b.path("libc/sqlite3.c"), .flags = sdk_flags });
    const crt = b.createModule(.{
        .root_source_file = b.path("libc/crt.zig"),
        .target = target,
        .optimize = optimize,
        .single_threaded = true,
        .unwind_tables = .none,
        .code_model = code_model,
        .red_zone = red_zone,
        .pic = pic,
    });
    crt.addImport("sdk", sdk);
    own.addImport("crt", crt);
    const library = b.addLibrary(.{ .linkage = .static, .name = "poweros_c", .root_module = module });
    // A section for each function, so the linker keeps of the C names
    // only the ones a program calls.
    library.link_function_sections = true;
    return library;
}
