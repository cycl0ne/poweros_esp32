// SPDX-License-Identifier: MIT
//! The drives, asked on a process of their own: every started file
//! system on the dos list asked how full it is, so that the window never
//! waits on a handler - a share whose server has gone quiet answers only
//! when it gives up.
//!
//! **A walk** goes through the dos list's devices under its lock, read
//! only, as `C:Info` does: each device that has a handler running
//! (`dol_Task`) is asked for its InfoData (ACTION_DISK_INFO), and one
//! whose DosType is a file system with blocks to count is kept - its
//! device's name, the name of the volume on the same handler, its size
//! and what of it is used. A device whose handler has not started is
//! left as it is: asking it would start it. Requesters are off for the
//! process, so a drive with nothing in it says so to nobody. The drives
//! are shown in the order they came, as the desktop shows them - the dos
//! list holds the newest first -, the machine's own before the shares on
//! other machines (`order`).
//!
//! **The window and the walker** share `lock`: the window asks for a walk
//! (`ask`), the walker walks and signals it, and the window takes the
//! drives found (`take`). The window ends the walker with Ctrl-C and waits
//! for its end message before anything is freed (`free`).

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const TagItem = sdk.utility.TagItem;

/// The most drives shown.
pub const max_drives = 12;
/// The longest name kept, its NUL aside.
pub const name_max = 31;

const process_name = "Dashboard drives";
const process_priority = 0;
const process_stack = 2 * dos.CLI_DEFAULT_STACK;
/// What the window signals the walker with: a walk wanted.
const asked_signal = exec.SIGBREAKF_CTRL_F;

/// One file system as it answered.
pub const Drive = struct {
    /// Its volume's name - "System", "Work" - or, with no volume, its
    /// device's.
    name: [name_max:0]u8 = @splat(0),
    /// Its device's: "DH0", "SD0".
    device: [name_max:0]u8 = @splat(0),
    bytes: u64 = 0,
    used: u64 = 0,
    write_protected: bool = false,
    /// A share: a file system on another machine, reached over the
    /// network.
    share: bool = false,
};

/// The drives of one walk.
pub const Drives = struct {
    list: [max_drives]Drive = @splat(.{}),
    count: u32 = 0,
    /// Walks done; 0 until the first has.
    walks: u32 = 0,

    pub fn shown(drives: *const Drives) []const Drive {
        return drives.list[0..drives.count];
    }
};

pub const Walker = struct {
    sys: *ExecBase,

    // --- the window's ------------------------------------------------------------

    window: *exec.Task,
    news_bit: i8,
    end_port: *exec.MsgPort,
    ended: exec.Message = .{},
    gone: bool = false,
    worker: *exec.Task = undefined,

    // --- between them, under `lock` ------------------------------------------------

    lock: exec.SignalSemaphore = .{},
    found: Drives = .{},
    /// The window told the walker to end.
    halted: u32 = 0,

    // --- the walker's ---------------------------------------------------------------

    walking: Drives = .{},
    /// The handlers' ports of the walk's drives.
    ports: [max_drives]?*exec.MsgPort = @splat(null),

    /// The walker started; null without the memory, a signal or the
    /// process.
    pub fn start(sys: *ExecBase, dl: *DosBase) ?*Walker {
        const memory = sys.AllocVec(@sizeOf(Walker), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
        const end_port = sys.CreateMsgPort();
        const news_bit = sys.AllocSignal(-1);
        if (end_port == null or news_bit < 0) {
            if (news_bit >= 0) sys.FreeSignal(news_bit);
            sys.DeleteMsgPort(end_port);
            sys.FreeVec(memory);
            return null;
        }
        const walker: *Walker = @ptrCast(@alignCast(memory));
        walker.* = .{
            .sys = sys,
            .window = sys.FindTask(null).?,
            .news_bit = news_bit,
            .end_port = end_port.?,
        };
        walker.ended = .{ .reply_port = walker.end_port, .length = @sizeOf(exec.Message) };
        sys.InitSemaphore(&walker.lock);
        const tags = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&walkerEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr(process_name) },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(walker) },
            .{ .tag = dos.NP_StackSize, .data = process_stack },
            .{ .tag = dos.NP_Priority, .data = @bitCast(@as(isize, process_priority)) },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&walker.ended) },
            .{},
        };
        const process = dl.CreateNewProc(&tags) orelse {
            walker.freeParts();
            return null;
        };
        walker.worker = &process.task;
        return walker;
    }

    /// The walker told to end and waited for until it is gone; then the
    /// rest given back.
    pub fn free(walker: *Walker) void {
        const sys = walker.sys;
        @atomicStore(u32, &walker.halted, 1, .seq_cst);
        sys.Signal(walker.worker, exec.SIGBREAKF_CTRL_C);
        while (!walker.gone) {
            while (sys.GetMsg(walker.end_port)) |message| {
                if (message == &walker.ended) walker.gone = true;
            }
            if (!walker.gone) _ = sys.WaitPort(walker.end_port);
        }
        walker.freeParts();
    }

    fn freeParts(walker: *Walker) void {
        const sys = walker.sys;
        sys.FreeSignal(walker.news_bit);
        sys.DeleteMsgPort(walker.end_port);
        sys.FreeVec(walker);
    }

    /// The window's signal for a walk done.
    pub fn signal(walker: *const Walker) u32 {
        return @as(u32, 1) << @intCast(walker.news_bit);
    }

    /// A walk asked for; one asked while another goes on follows it.
    pub fn ask(walker: *Walker) void {
        walker.sys.Signal(walker.worker, asked_signal);
    }

    /// The drives of the last walk, copied into `into`.
    pub fn take(walker: *Walker, into: *Drives) void {
        walker.sys.ObtainSemaphore(&walker.lock);
        into.* = walker.found;
        walker.sys.ReleaseSemaphore(&walker.lock);
    }

    fn isHalted(walker: *const Walker) bool {
        return @atomicLoad(u32, &walker.halted, .seq_cst) != 0;
    }

    // --- the walker's own -------------------------------------------------------------

    fn serve(walker: *Walker) void {
        const sys = walker.sys;
        const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return;
        defer sys.CloseLibrary(dos_lib);
        const dl: *DosBase = @ptrCast(dos_lib);
        // No requester for a drive that has nothing in it.
        const task = sys.FindTask(null).?;
        const process: *dos.Process = @ptrCast(task);
        process.window_ptr = @ptrFromInt(~@as(usize, 0));
        var walks: u32 = 0;
        while (!walker.isHalted()) {
            const got = sys.Wait(asked_signal | exec.SIGBREAKF_CTRL_C);
            if (got & exec.SIGBREAKF_CTRL_C != 0 or walker.isHalted()) break;
            walker.walk(dl);
            order(walker.walking.list[0..walker.walking.count]);
            walks +%= 1;
            if (walks == 0) walks = 1;
            walker.walking.walks = walks;
            sys.ObtainSemaphore(&walker.lock);
            walker.found = walker.walking;
            sys.ReleaseSemaphore(&walker.lock);
            sys.Signal(walker.window, walker.signal());
        }
    }

    /// Every started file system asked, into `walking`.
    fn walk(walker: *Walker, dl: *DosBase) void {
        const drives = &walker.walking;
        drives.count = 0;
        const flags = dos.LDF_DEVICES | dos.LDF_VOLUMES | dos.LDF_READ;
        const first = dl.LockDosList(flags) orelse return;
        defer dl.UnLockDosList(flags);
        var node: ?*dos.DosList = first;
        while (dl.NextDosEntry(node.?, dos.LDF_DEVICES)) |entry| {
            node = entry;
            if (drives.count == max_drives or walker.isHalted()) break;
            const port = entry.task orelse continue;
            var info: dos.InfoData = .{};
            const action = @intFromEnum(dos.ActionCode.disk_info);
            if (dl.DoPkt(port, action, @bitCast(@intFromPtr(&info)), 0, 0, 0, 0) == dos.DOSFALSE) continue;
            if (!isFileSystem(info.disk_type) or info.num_blocks == 0 or info.bytes_per_block == 0) continue;
            // Two device names on one handler are one drive.
            if (walker.seen(port)) continue;
            const drive = &drives.list[drives.count];
            drive.* = .{
                .bytes = info.num_blocks * info.bytes_per_block,
                .used = @min(info.num_blocks_used, info.num_blocks) * info.bytes_per_block,
                .write_protected = info.disk_state == dos.ID_WRITE_PROTECTED,
                .share = info.disk_type == dos.smb.ID_SMB_DISK,
            };
            copyName(&drive.device, entry.name);
            copyName(&drive.name, entry.name);
            // The volume on the same handler names it.
            var other: ?*dos.DosList = first;
            while (dl.NextDosEntry(other.?, dos.LDF_VOLUMES)) |volume| {
                other = volume;
                if (volume.task != entry.task) continue;
                copyName(&drive.name, volume.name);
                break;
            }
            walker.ports[drives.count] = port;
            drives.count += 1;
        }
    }

    /// Whether a drive of this walk has `port` as its handler's already.
    fn seen(walker: *const Walker, port: *exec.MsgPort) bool {
        for (walker.ports[0..walker.walking.count]) |kept| {
            if (kept == port) return true;
        }
        return false;
    }
};

/// The DosTypes that are a file system with blocks to count, the flash
/// file system's, posfs's and a share's among them.
fn isFileSystem(disk_type: u32) bool {
    return switch (disk_type) {
        dos.ID_DOS_DISK,
        dos.ID_FFS_DISK,
        dos.ID_INTER_DOS_DISK,
        dos.ID_INTER_FFS_DISK,
        dos.ID_FASTDIR_DOS_DISK,
        dos.ID_FASTDIR_FFS_DISK,
        dos.ID_MSDOS_DISK,
        dos.flashfs.ID_FLASHFS_DISK,
        dos.posfs.ID_POSFS_DISK,
        dos.smb.ID_SMB_DISK,
        => true,
        else => false,
    };
}

/// A walk's drives, found newest first as the dos list holds them, put
/// in the order they came, the machine's own before the shares.
pub fn order(list: []Drive) void {
    var low: usize = 0;
    var high = list.len;
    while (high > low + 1) {
        high -= 1;
        const kept = list[low];
        list[low] = list[high];
        list[high] = kept;
        low += 1;
    }
    // The shares moved behind, each group keeping its order.
    var index: usize = 1;
    while (index < list.len) : (index += 1) {
        if (list[index].share) continue;
        const own = list[index];
        var place = index;
        while (place > 0 and list[place - 1].share) : (place -= 1) list[place] = list[place - 1];
        list[place] = own;
    }
}

fn copyName(into: *[name_max:0]u8, name: [*:0]const u8) void {
    into.* = @splat(0);
    var at: usize = 0;
    while (at < name_max and name[at] != 0) : (at += 1) into[at] = name[at];
}

fn walkerEntry(sys: *ExecBase) callconv(.c) void {
    const walker: *Walker = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    walker.serve();
}
