// SPDX-License-Identifier: MPL-2.0
//! The tools of the build that run on the host, and the steps that are
//! nothing but one of them.

const std = @import("std");
const poweros_sdk = @import("poweros_sdk");
const build_fetched = @import("fetched.zig");
const build_kernel = @import("kernel.zig");

const fontsDir = build_fetched.fontsDir;
const hasFontSources = build_fetched.hasFontSources;
const hasFontFile = build_fetched.hasFontFile;
const liberation_dir = build_fetched.liberation_dir;
const disk_fonts = build_fetched.disk_fonts;
const addUnicodeTables = build_kernel.addUnicodeTables;

/// What `addHostTools` takes from the build so far.
pub const HostToolsWith = struct {
    disk_dep: *std.Build.Dependency,
    sdk_dep: *std.Build.Dependency,
    sdk: *std.Build.Module,
};

/// What `addHostTools` hands on to the rest of the build.
pub const MadeHostTools = struct {
    mkfs: *std.Build.Step.Compile,
    mkicon: *std.Build.Step.Compile,
    mkstick: *std.Build.Step.Compile,
    posfsck: *std.Build.Step.Compile,
    acpicheck: *std.Build.Step.Compile,
    svgcompare: *std.Build.Step.Compile,
    regexpsuite: *std.Build.Step.Compile,
};

/// The tools that run on the host and their steps: mkfs and posfsck, the
/// icon maker, the stick maker, acpicheck, the benches of audio.device
/// and graphics.library, svgcompare and htmlcompare.
/// Where scripts/fetch-svg-suite.sh puts resvg's test suite: `tests/`,
/// `resources/` and `fonts/` as the suite keeps them, and `commit`, the
/// one it is.
const svg_suite_dir = "toolchain/svg-suite";

/// The `svg-suite` step: a `svgcompare --suite` for each folder of the
/// suite's tests, two deep as the suite keeps them, so that they run side
/// by side - each a step that runs again when svgcompare or the suite
/// changes - and a `--summary` of their reports against the files that
/// are not close today. Without the suite the step says how to fetch it.
fn addSvgSuite(b: *std.Build, step: *std.Build.Step, svgcompare: *std.Build.Step.Compile) void {
    const io = b.graph.io;
    var tests = b.build_root.handle.openDir(io, svg_suite_dir ++ "/tests", .{ .iterate = true }) catch {
        step.dependOn(&b.addFail("svg-suite: there is no " ++ svg_suite_dir ++ "/tests - scripts/fetch-svg-suite.sh fetches it").step);
        return;
    };
    defer tests.close(io);
    var folders: std.ArrayList([]const u8) = .empty;
    var tops = tests.iterate();
    while (tops.next(io) catch null) |top| {
        if (top.kind != .directory) continue;
        var inner = tests.openDir(io, top.name, .{ .iterate = true }) catch continue;
        defer inner.close(io);
        var subs = inner.iterate();
        while (subs.next(io) catch null) |sub| {
            if (sub.kind == .directory) folders.append(b.allocator, b.fmt("{s}/{s}", .{ top.name, sub.name })) catch @panic("OOM");
        }
    }
    std.mem.sort([]const u8, folders.items, {}, earlierPath);

    const summary = b.addRunArtifact(svgcompare);
    summary.setName("svgcompare --summary");
    summary.addArg("--summary");
    summary.addFileArg(b.path("tools/svgcompare/suite-far.txt"));
    summary.has_side_effects = true;
    summary.stdio = .inherit;
    // The reports in one directory, a file a folder, which is what the
    // summary is handed.
    const reports = b.addWriteFiles();
    for (folders.items) |folder| {
        const run = b.addRunArtifact(svgcompare);
        run.setName(b.fmt("svgcompare --suite {s}", .{folder}));
        run.addArgs(&.{ "--fonts", b.pathFromRoot(svg_suite_dir ++ "/fonts"), "--suite", b.pathFromRoot(svg_suite_dir ++ "/tests"), "--report" });
        const report = run.addOutputFileArg("report");
        run.addArg(folder);
        // The suite's files are no inputs the build follows; the commit
        // they are of is.
        run.addFileInput(b.path(svg_suite_dir ++ "/commit"));
        _ = reports.addCopyFile(report, b.fmt("{s}.txt", .{folder}));
    }
    summary.addDirectoryArg(reports.getDirectory());
    step.dependOn(&summary.step);
}

/// Where scripts/fetch-wpt.sh puts web-platform-tests.
const wpt_dir = "toolchain/wpt";

/// The directories of reftests the plan's rows 4 to 22 check against
/// (docs/html-css-plan.md §4), each run as a step of its own.
const reftest_folders = [_][]const u8{
    "css/CSS2/normal-flow",       "css/CSS2/margin-padding-clear", "css/CSS2/linebox",
    "css/CSS2/text",              "css/CSS2/fonts",                "css/CSS2/lists",
    "css/CSS2/generated-content", "css/css-display",               "css/css-sizing",
    "css/css-box",                "css/css-inline",                "css/css-text",
    "css/css-text-decor",         "css/css-fonts",                 "css/css-lists",
    "css/css-counter-styles",     "css/css-pseudo",                "css/css-logical",
    "css/CSS2/tables",            "css/css-tables",                "css/CSS2/floats",
    "css/CSS2/floats-clear",      "css/CSS2/positioning",          "css/CSS2/abspos",
    "css/CSS2/zindex",            "css/css-shapes",                "css/css-position",
    "css/css-overflow",           "css/css-scrollbars",            "css/css-flexbox",
    "css/CSS2/bidi-text",         "css/css-backgrounds",           "css/css-borders",
    "css/css-images",             "css/css-transforms",            "css/css-masking",
    "css/filter-effects",         "css/compositing",               "css/css-ui",
    "css/motion",                 "css/css-grid",                  "html/rendering",
    "html/semantics",             "css/css-scroll-snap",           "css/css-contain",
    "css/css-conditional",        "css/css-multicol",              "css/css-break",
    "css/css-animations",         "css/css-transitions",           "css/css-writing-modes",
    "css/css-ruby",               "css/css-shadow",                "shadow-dom",
    "mathml",                     "webvtt/rendering",              "svg/extensibility",
    "svg/render",                 "css/css-viewport",              "css/css-anchor-position",
    "css/css-gaps",               "css/css-align",                 "css/css-will-change",
    "css/CSS1",                   "css/css-style-attr",            "css/css-namespaces",
    "css/css-motion-path",        "css/css-forms",                 "quirks",
    "svg/geometry",               "svg/path",
};

/// The `wpt-reftests` step: an `htmlcompare --report` for each folder of
/// `reftest_folders`, side by side, and a `--summary` of their reports
/// against the tests that pass today. Without web-platform-tests the step
/// says how to fetch them.
fn addReftests(b: *std.Build, step: *std.Build.Step, htmlcompare: *std.Build.Step.Compile, fonts: ?[]const u8, fallbacks: []const []const u8, named: []const []const u8, math: ?[]const u8, hyphenation: ?[]const u8) void {
    const io = b.graph.io;
    b.build_root.handle.access(io, wpt_dir ++ "/fonts/Ahem.ttf", .{}) catch {
        step.dependOn(&b.addFail("wpt-reftests: there is no " ++ wpt_dir ++ "/fonts - scripts/fetch-wpt.sh fetches web-platform-tests").step);
        return;
    };
    const summary = b.addRunArtifact(htmlcompare);
    summary.setName("htmlcompare --summary");
    summary.addArg("--summary");
    summary.addFileArg(b.path("tools/htmlcompare/wpt-pass.txt"));
    // The tests Chrome itself fails, counted apart.
    summary.addArg("--chrome");
    summary.addFileArg(b.path("tools/htmlcompare/wpt-chrome-fail.txt"));
    summary.has_side_effects = true;
    summary.stdio = .inherit;
    const reports = b.addWriteFiles();
    for (reftest_folders) |folder| {
        const run = b.addRunArtifact(htmlcompare);
        run.setName(b.fmt("htmlcompare --report {s}", .{folder}));
        run.addArgs(&.{ "--wpt", b.pathFromRoot(wpt_dir) });
        if (fonts) |dir| run.addArgs(&.{ "--fonts", dir });
        for (fallbacks) |family| run.addArgs(&.{ "--fallback", family });
        for (named) |file| run.addArgs(&.{ "--named", file });
        if (math) |file| run.addArgs(&.{ "--math", file });
        if (hyphenation) |dir| run.addArgs(&.{ "--hyphenation", dir });
        run.addArg("--report");
        const report = run.addOutputFileArg("report");
        run.addArg(folder);
        run.addFileInput(b.path(wpt_dir ++ "/commit"));
        const name = b.dupe(folder);
        std.mem.replaceScalar(u8, name, '/', '-');
        _ = reports.addCopyFile(report, b.fmt("{s}.txt", .{name}));
    }
    summary.addDirectoryArg(reports.getDirectory());
    // `-- --write`: the list written again from what passes now.
    if (b.args) |args| summary.addArgs(args);
    step.dependOn(&summary.step);
}

/// The font.prefs the disks are made with, whose FALLBACK the fonts a
/// text falls back to on the machine are read from.
const font_prefs = "src/disk/prefs/env-archive/Sys/font.prefs";

/// The families a text falls back to on the 64-bit disks, as
/// `htmlcompare --fallback` takes them, in the order font.prefs'
/// FALLBACK names them: each family's faces - the family and the ones
/// diskfont.library finds beside it, its `-bold`, `-italic` and
/// `-bolditalic` (`disk_fonts`) -, their files from toolchain/fonts by
/// commas, a font of a collection `#N` after its file. A face whose
/// file was not fetched is left out, as the disks are made without it,
/// and so is a family of none; with no fonts, or no font.prefs, none.
fn fallbackFamilies(b: *std.Build) []const []const u8 {
    const dir = fontsDir(b) orelse return &.{};
    const text = b.build_root.handle.readFileAlloc(b.graph.io, font_prefs, b.allocator, .limited(1 << 16)) catch return &.{};
    // The first line that is not a comment, as diskfont reads it.
    var lines = std.mem.splitScalar(u8, text, '\n');
    const line = while (lines.next()) |one| {
        const trimmed = std.mem.trim(u8, one, " \t\r");
        if (trimmed.len != 0 and trimmed[0] != '#') break trimmed;
    } else return &.{};
    var words = std.mem.tokenizeAny(u8, line, " \t");
    const names = while (words.next()) |word| {
        if (std.ascii.startsWithIgnoreCase(word, "FALLBACK=")) break word["FALLBACK=".len..];
    } else return &.{};
    var families: std.ArrayList([]const u8) = .empty;
    var each = std.mem.tokenizeScalar(u8, names, ',');
    while (each.next()) |name| {
        const family = if (std.ascii.endsWithIgnoreCase(name, ".font")) name[0 .. name.len - ".font".len] else name;
        var files: std.ArrayList(u8) = .empty;
        for ([_][]const u8{ "", "-bold", "-italic", "-bolditalic" }) |suffix| {
            for (disk_fonts) |font| {
                if (font.outlines.len == 0 and font.in == null) continue;
                if (!std.ascii.eqlIgnoreCase(font.name, b.fmt("{s}{s}", .{ family, suffix }))) continue;
                const source = font.sources[0];
                if (!hasFontFile(b, dir, source)) continue;
                if (files.items.len != 0) files.append(b.allocator, ',') catch @panic("OOM");
                files.appendSlice(b.allocator, b.pathJoin(&.{ dir, source })) catch @panic("OOM");
                // A font of a collection after the first: `--face N`.
                for (font.options, 0..) |option, i| {
                    if (std.mem.eql(u8, option, "--face") and i + 1 < font.options.len) {
                        files.appendSlice(b.allocator, b.fmt("#{s}", .{font.options[i + 1]})) catch @panic("OOM");
                    }
                }
            }
        }
        if (files.items.len != 0) families.append(b.allocator, files.items) catch @panic("OOM");
    }
    return families.items;
}

/// The fonts a page names by family alone on the 64-bit disks, which no
/// text falls back to, as `htmlcompare --named` takes them: each file
/// of Noto Serif CJK (`cjk-serif-jp`'s, its regions' fonts), which
/// html.library 1.68 draws a page's `serif` in Japanese, Korean and
/// Chinese in, where it was fetched.
fn namedFonts(b: *std.Build) []const []const u8 {
    const dir = fontsDir(b) orelse return &.{};
    var files: std.ArrayList([]const u8) = .empty;
    for (disk_fonts) |font| {
        if (font.set != .cjk_serif or font.outlines.len == 0) continue;
        const source = font.sources[0];
        if (!hasFontFile(b, dir, source)) continue;
        files.append(b.allocator, b.pathJoin(&.{ dir, source })) catch @panic("OOM");
    }
    return files.items;
}

fn earlierPath(_: void, one: []const u8, other: []const u8) bool {
    return std.mem.lessThan(u8, one, other);
}

pub fn addHostTools(b: *std.Build, with: HostToolsWith) MadeHostTools {
    const disk_dep = with.disk_dep;
    const sdk = with.sdk;

    // The disk image: the same file system code the handler runs
    // (src/rom/handler/flashfs as a module of its own), driven on the host
    // over a block of memory. Its numbers must be the ones flash.device
    // reports: the disk area of src/layout.zig, 4 KiB sectors, 256-byte
    // pages.
    const fs_mod = b.createModule(.{
        .root_source_file = b.path("src/rom/handler/flashfs/disk.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    fs_mod.addImport("sdk", sdk);
    // Names compared folded, as unicode.library compares them: by its
    // tables, built in (flashfs's medium of the tests, mkfs's image).
    const unicode_tables = addUnicodeTables(b, sdk);
    fs_mod.addImport("unicode_tables", unicode_tables);
    const mkfs = b.addExecutable(.{
        .name = "mkfs",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/mkfs/mkfs.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    mkfs.root_module.addImport("sdk", sdk);
    mkfs.root_module.addImport("fs", fs_mod);
    mkfs.root_module.addImport("unicode_tables", unicode_tables);
    // tools/posfsck, the handler's check of a posfs volume run on an
    // image: `zig build posfsck -- [--data] <image>`, or without the
    // arguments installed as zig-out/bin/posfsck. The check is the
    // handler's own code (src/disk/devs/handlers/posfs as a module of its
    // own).
    const posfs_mod = b.createModule(.{
        .root_source_file = b.path("src/disk/devs/handlers/posfs/fs.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    posfs_mod.addImport("sdk", sdk);
    // mkfs writes posfs with the same code, on a disk with a GPT.
    mkfs.root_module.addImport("posfs", posfs_mod);
    const posfsck = b.addExecutable(.{
        .name = "posfsck",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/posfsck/posfsck.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    posfsck.root_module.addImport("sdk", sdk);
    posfsck.root_module.addImport("posfs", posfs_mod);
    const posfsck_step = b.step("posfsck", "Check the posfs volumes of an image (zig build posfsck -- [--data] <image>)");
    if (b.args) |given| {
        const run_posfsck = b.addRunArtifact(posfsck);
        run_posfsck.addArgs(given);
        posfsck_step.dependOn(&run_posfsck.step);
    } else posfsck_step.dependOn(&b.addInstallArtifact(posfsck, .{}).step);

    // tools/acpicheck, acpi.resource's interpreter run on the host over a
    // folder of saved tables: `zig build acpicheck -- [--namespace]
    // [--acpiexec | --run | --resources] <folder>`, or without the
    // arguments installed as zig-out/bin/acpicheck. The interpreter is the
    // resource's own code (src/rom/resources/acpi as a module of its own).
    const acpi_mod = b.createModule(.{
        .root_source_file = b.path("src/rom/resources/acpi/acpi.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    acpi_mod.addImport("sdk", sdk);
    const acpicheck = b.addExecutable(.{
        .name = "acpicheck",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/acpicheck/acpicheck.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    acpicheck.root_module.addImport("sdk", sdk);
    acpicheck.root_module.addImport("acpi", acpi_mod);
    const acpicheck_step = b.step("acpicheck", "Load a folder of saved ACPI tables with acpi.resource's interpreter, run their methods, read their devices' resources (zig build acpicheck -- [--namespace] [--acpiexec | --run | --resources] <folder>)");
    if (b.args) |given| {
        const run_acpicheck = b.addRunArtifact(acpicheck);
        run_acpicheck.addArgs(given);
        acpicheck_step.dependOn(&run_acpicheck.step);
    } else acpicheck_step.dependOn(&b.addInstallArtifact(acpicheck, .{}).step);

    // tools/mkstick makes the medium a machine whose firmware is UEFI
    // starts from. The FAT32 volume on it is laid down by the file
    // system's own format, through the door that handler keeps for a tool
    // on the host, so there is one implementation of the format and what
    // the tool writes is what the handler mounts.
    const fat32_mod = b.createModule(.{
        .root_source_file = b.path("src/disk/devs/handlers/fat/host.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    fat32_mod.addImport("sdk", sdk);
    const mkstick = b.addExecutable(.{
        .name = "mkstick",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/mkstick/mkstick.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    mkstick.root_module.addImport("sdk", sdk);
    mkstick.root_module.addImport("fat32", fat32_mod);

    // audio.device's mixer on the host: `audio-golden` writes the golden
    // mix's reference file again (src/rom/devs/audio/golden.zig, whose
    // test holds the mixer to it), and `audio-bench` says how fast the
    // mixer is - on stderr, which a test may not write to.
    const golden_mod = b.createModule(.{
        .root_source_file = b.path("src/rom/devs/audio/golden.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    const audiogolden = b.addExecutable(.{
        .name = "audiogolden",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/audio/audiogolden.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    audiogolden.root_module.addImport("golden", golden_mod);
    const write_golden = b.addRunArtifact(audiogolden);
    write_golden.addArg(b.pathFromRoot("src/rom/devs/audio/golden.pcm"));
    write_golden.has_side_effects = true;
    b.step("audio-golden", "Write audio.device's golden mix again (src/rom/devs/audio/golden.pcm)").dependOn(&write_golden.step);
    const audiobench = b.addExecutable(.{
        .name = "audiobench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/audio/audiobench.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    audiobench.root_module.addImport("golden", golden_mod);
    const run_bench = b.addRunArtifact(audiobench);
    run_bench.has_side_effects = true;
    b.step("audio-bench", "Time audio.device's mixer on the host for 1, 4, 8 and 16 voices").dependOn(&run_bench.step);

    // graphics.library's software drawing on the host, as the tests stand
    // it up: `gfx-bench` says what each kind of call costs, to compare one
    // change of the drawing loops with the one before. A test binary,
    // since exec stands on the host only in one, run as a program so that
    // it may print.
    const gfxbench_mod = b.createModule(.{
        .root_source_file = b.path("src/gfxbench.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    gfxbench_mod.addImport("sdk", sdk);
    const gfxbench = b.addTest(.{ .name = "gfxbench", .root_module = gfxbench_mod, .filters = &.{"gfx-bench"} });
    const run_gfxbench = std.Build.Step.Run.create(b, "run gfxbench");
    run_gfxbench.addArtifactArg(gfxbench);
    run_gfxbench.has_side_effects = true;
    b.step("gfx-bench", "Time graphics.library's software drawing on the host, in RGB565 and BGRA32").dependOn(&run_gfxbench.step);

    // tools/svgcompare: SVG files drawn on the host with svg.datatype's
    // code and vector.library's module, against another renderer's
    // pictures of them (scripts/svg-compare.sh, rsvg-convert's).
    const svgcompare_vector = b.createModule(.{ .root_source_file = disk_dep.path("libs/vector/draw/draw.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_vector.addImport("sdk", sdk);
    // numeral.library's calls on numeral's own code, as svg.datatype's,
    // css.library's and html.library's code makes them.
    const tools_numeral = b.createModule(.{ .root_source_file = disk_dep.path("libs/numeral/numbers.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    tools_numeral.addImport("sdk", sdk);
    const svgcompare_svg = b.createModule(.{ .root_source_file = disk_dep.path("classes/datatypes/svg/draw.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_svg.addImport("sdk", sdk);
    svgcompare_svg.addImport("numeral", tools_numeral);
    // css.library's module, which styles the files since svg.datatype 1.9.
    const svgcompare_css = b.createModule(.{ .root_source_file = disk_dep.path("libs/css/style/style.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_css.addImport("sdk", sdk);
    svgcompare_css.addImport("numeral", tools_numeral);
    const svgcompare_truetype = b.createModule(.{ .root_source_file = disk_dep.path("libs/truetype/outlines.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_truetype.addImport("sdk", sdk);
    const svgcompare_shaping = b.createModule(.{ .root_source_file = disk_dep.path("libs/truetypeshaping/shaping.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_shaping.addImport("sdk", sdk);
    // The disk's GIF, JPEG and WebP readers, for the pictures a file names.
    const svgcompare_gif = b.createModule(.{ .root_source_file = disk_dep.path("classes/datatypes/gif/decode.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    const svgcompare_lzw = b.createModule(.{ .root_source_file = disk_dep.path("classes/datatypes/gif/lzw.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    const svgcompare_jpeg = b.createModule(.{ .root_source_file = disk_dep.path("classes/datatypes/jpeg/decode.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    const svgcompare_vp8 = b.createModule(.{ .root_source_file = disk_dep.path("libs/codecs/vp8/core.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    const svgcompare_webp = b.createModule(.{ .root_source_file = disk_dep.path("classes/datatypes/webp/decode.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgcompare_webp.addImport("vp8core", svgcompare_vp8);
    const svgcompare = b.addExecutable(.{
        .name = "svgcompare",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/svgcompare/svgcompare.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    svgcompare.root_module.addImport("sdk", sdk);
    svgcompare.root_module.addImport("vector", svgcompare_vector);
    svgcompare.root_module.addImport("svg", svgcompare_svg);
    svgcompare.root_module.addImport("css", svgcompare_css);
    svgcompare.root_module.addImport("truetype", svgcompare_truetype);
    svgcompare.root_module.addImport("shaping", svgcompare_shaping);
    // The ROM's exec and unicode.library, which the shaping of a text
    // asks; shared with htmlcompare, whose page's layout calls it too.
    const tools_rom = b.createModule(.{ .root_source_file = b.path("src/host_rom.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    tools_rom.addImport("sdk", sdk);
    tools_rom.addImport("unicode_tables", unicode_tables);
    svgcompare.root_module.addImport("host_rom", tools_rom);
    // vector.library's calls by their names onto its module, for code
    // handed the library as `vb`; shared with htmlcompare.
    const vectordirect = b.createModule(.{ .root_source_file = b.path("tools/vectordirect/direct.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    vectordirect.addImport("sdk", sdk);
    vectordirect.addImport("vector", svgcompare_vector);
    svgcompare.root_module.addImport("vectordirect", vectordirect);
    // The readers of the pictures a drawing names, and the PNGs the
    // tools write, shared with htmlcompare.
    const pictures = b.createModule(.{ .root_source_file = b.path("tools/pictures/pictures.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    pictures.addImport("sdk", sdk);
    pictures.addImport("gif", svgcompare_gif);
    pictures.addImport("lzw", svgcompare_lzw);
    pictures.addImport("jpeg", svgcompare_jpeg);
    pictures.addImport("webp", svgcompare_webp);
    svgcompare.root_module.addImport("pictures", pictures);
    // svg.datatype's drawing on the host, shared with htmlcompare.
    const svgdraw = b.createModule(.{ .root_source_file = b.path("tools/svgdraw/svgdraw.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    svgdraw.addImport("sdk", sdk);
    svgdraw.addImport("vector", svgcompare_vector);
    svgdraw.addImport("svg", svgcompare_svg);
    svgdraw.addImport("css", svgcompare_css);
    svgdraw.addImport("truetype", svgcompare_truetype);
    svgdraw.addImport("shaping", svgcompare_shaping);
    svgdraw.addImport("pictures", pictures);
    svgdraw.addImport("vectordirect", vectordirect);
    svgcompare.root_module.addImport("svgdraw", svgdraw);
    const run_svgcompare = b.addRunArtifact(svgcompare);
    // Text in the disk's Liberation fonts, when scripts/fetch-fonts.sh
    // fetched them.
    if (fontsDir(b)) |dir| {
        if (hasFontSources(b, dir, liberation_dir)) run_svgcompare.addArgs(&.{ "--fonts", b.pathJoin(&.{ dir, liberation_dir }) });
    }
    if (b.args) |args| run_svgcompare.addArgs(args);
    b.step("svgcompare", "Draw SVG files as svg.datatype does and compare them with PNGs of them: svgcompare [--size N] [--out DIR] <file.svg> <drawn.png> ...").dependOn(&run_svgcompare.step);
    addSvgSuite(b, b.step("svg-suite", "Draw resvg's test suite (scripts/fetch-svg-suite.sh) as svg.datatype does; fails on a file further from resvg's picture than tools/svgcompare/suite-far.txt allows"), svgcompare);

    // tools/htmlcompare: web-platform-tests' reftests laid out and drawn
    // on the host with html.library's module, styled by css.library's,
    // their text in the disk's Liberation fonts and WPT's Ahem, read by
    // truetype.library's code, drawn by vector.library's.
    const htmlcompare_html = b.createModule(.{ .root_source_file = disk_dep.path("libs/html/engine/engine.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare_html.addImport("sdk", sdk);
    htmlcompare_html.addImport("css", svgcompare_css);
    htmlcompare_html.addImport("numeral", tools_numeral);
    const htmlcompare = b.addExecutable(.{
        .name = "htmlcompare",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/htmlcompare/htmlcompare.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    htmlcompare.root_module.addImport("sdk", sdk);
    htmlcompare.root_module.addImport("html", htmlcompare_html);
    htmlcompare.root_module.addImport("host_rom", tools_rom);
    htmlcompare.root_module.addImport("unicode_tables", unicode_tables);
    htmlcompare.root_module.addImport("css", svgcompare_css);
    htmlcompare.root_module.addImport("vector", svgcompare_vector);
    htmlcompare.root_module.addImport("vectordirect", vectordirect);
    htmlcompare.root_module.addImport("truetype", svgcompare_truetype);
    htmlcompare.root_module.addImport("pictures", pictures);
    // The VP8 decoder WebP's lossy pictures are, for the first picture
    // of a film a page names (tools/htmlcompare/film.zig).
    htmlcompare.root_module.addImport("webp", svgcompare_webp);
    htmlcompare.root_module.addImport("svgdraw", svgdraw);
    // truetypeshaping's code, html.library's levels and its shaping.
    htmlcompare.root_module.addImport("shaping", svgcompare_shaping);
    // graphics.library's cut of a text in a column into the stretches
    // that stand upright and those turned comes with `host_rom`
    // (`graphics_column`), so that a column is cut on the host as the
    // machine cuts it (tools/htmlcompare/column.zig).
    // A page's own fonts as html.library 1.7 has them: its look of a
    // font, its colour glyphs; WOFF and WOFF2 unpacked by diskfont's and
    // compression.library's code.
    const htmlcompare_look = b.createModule(.{ .root_source_file = disk_dep.path("libs/html/page/_look.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare_look.addImport("sdk", sdk);
    htmlcompare.root_module.addImport("look", htmlcompare_look);
    const htmlcompare_colour = b.createModule(.{ .root_source_file = disk_dep.path("libs/html/page/colourglyph.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare_colour.addImport("sdk", sdk);
    htmlcompare_colour.addImport("html", htmlcompare_html);
    htmlcompare.root_module.addImport("colourglyph", htmlcompare_colour);
    const htmlcompare_fontfiles = b.createModule(.{ .root_source_file = disk_dep.path("libs/diskfont/data/fontfiles.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare_fontfiles.addImport("sdk", sdk);
    htmlcompare.root_module.addImport("fontfiles", htmlcompare_fontfiles);
    // A bold made as Chrome makes one, by diskfont.library's code.
    const htmlcompare_embolden = b.createModule(.{ .root_source_file = disk_dep.path("libs/diskfont/font/_embolden.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare.root_module.addImport("embolden", htmlcompare_embolden);
    const htmlcompare_brotli = b.createModule(.{ .root_source_file = disk_dep.path("libs/compression/brotli/_brotli.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    htmlcompare_brotli.addImport("sdk", sdk);
    htmlcompare.root_module.addImport("brotli", htmlcompare_brotli);
    const liberation: ?[]const u8 = if (fontsDir(b)) |dir| (if (hasFontSources(b, dir, liberation_dir)) b.pathJoin(&.{ dir, liberation_dir }) else null) else null;
    // The families a character the asked-for face lacks is looked for
    // in, as font.prefs' FALLBACK names them on the machine: Noto Sans
    // Devanagari, Noto Sans Arabic, Noto Sans Armenian, Noto Sans CJK's
    // Japanese, Noto Color Emoji.
    const fallbacks = fallbackFamilies(b);
    // The families a page names alone: Noto Serif CJK.
    const named = namedFonts(b);
    // The generic family `math`, as the 64-bit disks' font.prefs names
    // `math.font`: STIX Two Math, with the fonts where they are had.
    const math_path = "stix-two-math/STIXTwoMath-Regular.ttf";
    const math: ?[]const u8 = if (liberation != null) (if (fontsDir(b)) |dir| (if (hasFontFile(b, dir, math_path)) b.pathJoin(&.{ dir, math_path }) else null) else null) else null;
    // The patterns text is hyphenated by (`hyphens: auto`), as the
    // 64-bit disks' LOCALE:Hyphenation has them.
    const hyphenation = build_fetched.hyphenationDir(b);
    const run_htmlcompare = b.addRunArtifact(htmlcompare);
    run_htmlcompare.addArgs(&.{ "--wpt", b.pathFromRoot(wpt_dir) });
    if (liberation) |dir| run_htmlcompare.addArgs(&.{ "--fonts", dir });
    for (fallbacks) |family| run_htmlcompare.addArgs(&.{ "--fallback", family });
    for (named) |file| run_htmlcompare.addArgs(&.{ "--named", file });
    if (math) |file| run_htmlcompare.addArgs(&.{ "--math", file });
    if (hyphenation) |dir| run_htmlcompare.addArgs(&.{ "--hyphenation", dir });
    if (b.args) |args| run_htmlcompare.addArgs(args);
    b.step("htmlcompare", "Draw web-platform-tests' reftests as html.library does: htmlcompare --out DIR <test> ...").dependOn(&run_htmlcompare.step);
    // The corpus of real pages against Chrome's boxes of them.
    const run_corpus = b.addRunArtifact(htmlcompare);
    if (liberation) |dir| run_corpus.addArgs(&.{ "--fonts", dir });
    for (fallbacks) |family| run_corpus.addArgs(&.{ "--fallback", family });
    for (named) |file| run_corpus.addArgs(&.{ "--named", file });
    if (math) |file| run_corpus.addArgs(&.{ "--math", file });
    if (hyphenation) |dir| run_corpus.addArgs(&.{ "--hyphenation", dir });
    run_corpus.addArgs(&.{ "--corpus", b.pathFromRoot("toolchain/html-corpus") });
    run_corpus.has_side_effects = true;
    run_corpus.stdio = .inherit;
    if (b.args) |args| run_corpus.addArgs(args);
    b.step("html-corpus", "Lay out the corpus of real pages (scripts/fetch-html-corpus.py) as html.library does and hold their elements' boxes against Chrome's: how many are within a pixel; -- --detail names the first that are not").dependOn(&run_corpus.step);
    // tools/regexpsuite: test262's generated tests of regular
    // expressions against regexp.library, made from its ROM tag on the
    // ROM's exec with unicode.library. A test binary, since exec stands
    // on the host only in one, run as a program so that it may print,
    // from the build's root, where the suite and its list are.
    const regexp_library = b.createModule(.{ .root_source_file = disk_dep.path("libs/regexp/regexp_init.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    regexp_library.addImport("sdk", sdk);
    regexp_library.addImport("regexp_strings", poweros_sdk.addStrings(b, with.sdk_dep, disk_dep.path("libs/regexp/regexp.cd"), "sys/regexp.catalog"));
    const regexpsuite_mod = b.createModule(.{ .root_source_file = b.path("tools/regexpsuite/regexpsuite.zig"), .target = b.graph.host, .optimize = .ReleaseSafe });
    regexpsuite_mod.addImport("sdk", sdk);
    regexpsuite_mod.addImport("host_rom", tools_rom);
    regexpsuite_mod.addImport("regexp_init", regexp_library);
    const regexpsuite = b.addTest(.{ .name = "regexpsuite", .root_module = regexpsuite_mod, .filters = &.{"regexp-suite"} });
    const run_regexpsuite = std.Build.Step.Run.create(b, "run regexpsuite");
    run_regexpsuite.addArtifactArg(regexpsuite);
    run_regexpsuite.setCwd(b.path("."));
    run_regexpsuite.has_side_effects = true;
    b.step("regexp-suite", "Match test262's generated tests of regular expressions (scripts/fetch-test262.sh) with regexp.library; fails on a case that fails and is not in tools/regexpsuite/suite-fail.txt").dependOn(&run_regexpsuite.step);
    addReftests(b, b.step("wpt-reftests", "Draw web-platform-tests' reftests of rows 4 to 8 (scripts/fetch-wpt.sh) as html.library does; pass rates by directory, failing on a test of tools/htmlcompare/wpt-pass.txt that no longer passes"), htmlcompare, liberation, fallbacks, named, math, hyphenation);

    // tools/mkicon, which makes the disk's icons from pictures.
    const mkicon = b.addExecutable(.{
        .name = "mkicon",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/mkicon/mkicon.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    mkicon.root_module.addImport("sdk", sdk);
    return .{
        .mkfs = mkfs,
        .mkicon = mkicon,
        .mkstick = mkstick,
        .posfsck = posfsck,
        .acpicheck = acpicheck,
        .svgcompare = svgcompare,
        .regexpsuite = regexpsuite,
    };
}
