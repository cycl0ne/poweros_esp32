// SPDX-License-Identifier: MIT
//! A page on the web read whole into memory, for MultiView to show as it
//! shows a file.
//!
//! bsdsocket.library and http.library are opened when the first page is
//! fetched, and not before: a MultiView that only ever shows files never
//! touches the network. The client made then keeps its connections, so
//! the next page from the same server comes over the one already open,
//! without a second TLS handshake. A redirect is followed, five at the
//! most, and the address the page came from in the end is the one its
//! links are read against.
//!
//! `https:` is checked as http.library checks it: the server's
//! certificate against the system's trusted roots, which needs the clock
//! set.
//!
//! A page's own style sheets and pictures come through the same client
//! (since 1.10): html.datatype asks for them through MultiView's fetch
//! hook, on the process that lays the page out, while MultiView may be
//! fetching the next page on its own. One fetch at a time goes over the
//! client, under the semaphore.
//!
//! A form a page sends with POST (since 1.11) goes over the same client
//! with its body and its type, and the page that answers is read as any
//! page is; a redirect after it - 303, or 301 and 302 - asks for the
//! page it leads to with GET, as http.library does.
//!
//! A page comes with what its server says it is (since 1.15): the
//! answer's `Content-Type`, its type and subtype (kind.zig), which
//! decides how it is shown, as a browser's does.
//!
//! A film saved (since 1.18) is fetched on a process of its own through
//! a `Web` of that process's - its own client, its own connections -, so
//! that the pages' fetches never wait behind it; it tells how far it has
//! come as each piece is written (`Progress`), and stops at Ctrl-C,
//! which the process is sent and which breaks a read that waits.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const bsd = sdk.bsdsocket;
const http = sdk.http;
const links = sdk.http.address;
const kinds = @import("kind.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const SocketBase = sdk.interface.bsdsocket.SocketBase;
const HttpBase = sdk.interface.http.HttpBase;
const UtilityBase = sdk.interface.utility.UtilityBase;

/// The most a page may be; one larger is not shown.
const page_most: usize = 16 << 20;
/// What a page's memory starts at when its length is not known.
const first_room: usize = 64 << 10;
const redirects_most = 5;
/// What a film saved is read in at a time.
const piece_size = 64 << 10;

/// A page fetched: its bytes, in memory from `AllocVec` that is the
/// caller's to free, and what the server said they are.
pub const Page = struct {
    bytes: []u8,
    /// The answer's media type; empty where it gave none.
    kind: kinds.Kind = .{},
};

/// The network, as far as it has been needed.
pub const Web = struct {
    sys: *ExecBase,
    /// Held over a fetch: the client is one task's at a time.
    lock: exec.SignalSemaphore = undefined,
    /// What the program calls itself to a server.
    agent: [*:0]const u8 = "PowerOS",
    socket_lib: ?*exec.Library = null,
    http_lib: ?*exec.Library = null,
    client: ?*http.Client = null,
    /// What went wrong with the last page that could not be fetched, in
    /// words.
    why: Why = @splat(0),
    /// What kind of failure that was, as Chrome's downloads name it -
    /// "Failed - Network error" - (since 1.18, download.zig).
    failure: Failure = .none,
    /// Told as each piece of what is saved is written (since 1.18).
    progress: ?Progress = null,

    pub const Why = [256]u8;

    /// A failure as Chrome sorts a download's (`DownloadInterruptReason`):
    /// the server's status - 404, 204 and 205 no file, 401 and 407 not
    /// authorized, 403 forbidden, any other a server problem -, a body
    /// that ended before its length, a time-out, any other failure of the
    /// network; no memory, the file not written - the disk full, or
    /// write-protected -; stopped.
    pub const Failure = enum { none, stopped, network, timeout, incomplete, no_file, unauthorized, forbidden, server, busy, file, disk_full, denied };

    /// How far a film being saved has come: `told` with the bytes
    /// written and the length the server gave - 0 where it gave none -
    /// on the task that saves it.
    pub const Progress = struct {
        context: *anyopaque,
        told: *const fn (context: *anyopaque, have: u64, total: u64) void,
    };

    /// Ready for the first fetch: nothing is opened yet.
    pub fn begin(web: *Web, sys: *ExecBase, agent: [*:0]const u8) void {
        web.* = .{ .sys = sys, .agent = agent };
        sys.InitSemaphore(&web.lock);
    }

    /// The libraries opened and the client made, if they are not yet.
    fn ready(web: *Web, why: *Why) bool {
        if (web.client != null) return true;
        const sys = web.sys;
        if (web.socket_lib == null) web.socket_lib = sys.OpenLibrary(bsd.SOCKETNAME, 1);
        if (web.http_lib == null) web.http_lib = sys.OpenLibrary(http.HTTPNAME, 1);
        web.failure = .network;
        const socket_lib = web.socket_lib orelse return say(why, bsd.SOCKETNAME ++ " is not there");
        const http_lib = web.http_lib orelse return say(why, http.HTTPNAME ++ " is not there");
        web.failure = .busy;
        const hb: *HttpBase = @ptrCast(http_lib);
        web.client = hb.CreateClient(@ptrCast(socket_lib), &[_]utility.TagItem{
            .{ .tag = http.HTTP_UserAgent, .data = @intFromPtr(web.agent) },
            .{},
        }) orelse return say(why, "there is no memory for the network");
        return true;
    }

    fn say(why: *Why, words: []const u8) bool {
        const length = @min(words.len, why.len - 1);
        @memcpy(why[0..length], words[0..length]);
        why[length] = 0;
        return false;
    }

    /// The client and the connections it kept closed, and the libraries
    /// with them.
    pub fn close(web: *Web) void {
        const sys = web.sys;
        if (web.client) |client| {
            const hb: *HttpBase = @ptrCast(web.http_lib.?);
            hb.DeleteClient(client);
            web.client = null;
        }
        if (web.http_lib) |lib| sys.CloseLibrary(lib);
        if (web.socket_lib) |lib| sys.CloseLibrary(lib);
        web.http_lib = null;
        web.socket_lib = null;
    }

    /// The page at `where`, read whole into memory, and what its server
    /// says it is; `where` then names where it came from, after the
    /// redirects. Null, with why in `why`, when it could not be had: no
    /// network, a server that answered with no page, Ctrl-C.
    pub fn fetch(web: *Web, dl: *DosBase, where: *links.Location) ?Page {
        web.sys.ObtainSemaphore(&web.lock);
        defer web.sys.ReleaseSemaphore(&web.lock);
        return web.get(dl, where, "text/html, */*", &web.why, null, null, null);
    }

    /// A form's body sent to `where` with POST, and the page that
    /// answers read as `fetch` reads one; `content_type` is the body's.
    pub fn post(web: *Web, dl: *DosBase, where: *links.Location, body: []const u8, content_type: []const u8) ?Page {
        web.sys.ObtainSemaphore(&web.lock);
        defer web.sys.ReleaseSemaphore(&web.lock);
        return web.get(dl, where, "text/html, */*", &web.why, .{ .body = body, .content_type = content_type }, null, null);
    }

    /// What a POST sends.
    const Posted = struct { body: []const u8, content_type: []const u8 };

    /// What a page names - a style sheet, a picture - fetched as `fetch`
    /// fetches a page, for any task; its bytes, the caller's to free.
    /// Why it could not be is not kept.
    pub fn fetchNamed(web: *Web, dl: *DosBase, where: *links.Location) ?[]u8 {
        var why: Why = @splat(0);
        web.sys.ObtainSemaphore(&web.lock);
        defer web.sys.ReleaseSemaphore(&web.lock);
        const page = web.get(dl, where, "*/*", &why, null, null, null) orelse return null;
        return page.bytes;
    }

    /// A picture of another origin a page names fetched in CORS mode, as
    /// a browser fetches a `shape-outside` image (html.library 1.74's
    /// `HPA_CorsFetch`, since 1.20), with credentials only for the
    /// page's own origin - this program sends none -: sent with the
    /// page's `origin`, its bytes had only where each answer, a redirect
    /// too, allows that origin - its `Access-Control-Allow-Origin` `*`
    /// or the origin, byte for byte, as Chrome's CORS check reads it. A
    /// redirect from one origin to another of a server not the page's
    /// sends the origin `null` from there on; one to an address with a
    /// user name or not on the web is had nowhere. The bytes are the
    /// caller's to free.
    pub fn fetchCors(web: *Web, dl: *DosBase, ub: *UtilityBase, where: *links.Location, origin: []const u8) ?[]u8 {
        var why: Why = @splat(0);
        web.sys.ObtainSemaphore(&web.lock);
        defer web.sys.ReleaseSemaphore(&web.lock);
        var cors = Cors{ .origin = origin, .ub = ub };
        const page = web.get(dl, where, "*/*", &why, null, null, &cors) orelse return null;
        return page.bytes;
    }

    /// A fetch in CORS mode: the page's origin, whether a redirect has
    /// made it `null` (`tainted`, as Fetch's tainted origin flag).
    const Cors = struct { origin: []const u8, tainted: bool = false, ub: *UtilityBase };

    /// What `where` holds - a film, a sound a page names - fetched as
    /// `fetch` fetches a page and written to `file` as it comes, however
    /// large (since 1.17). Whether all of it was; why not in `why`.
    pub fn save(web: *Web, dl: *DosBase, where: *links.Location, file: *dos.FileHandle) bool {
        web.sys.ObtainSemaphore(&web.lock);
        defer web.sys.ReleaseSemaphore(&web.lock);
        return web.get(dl, where, "*/*", &web.why, null, file, null) != null;
    }

    fn get(web: *Web, dl: *DosBase, where: *links.Location, accept: []const u8, why: *Why, posted: ?Posted, file: ?*dos.FileHandle, cors: ?*Cors) ?Page {
        if (!web.ready(why)) return null;
        const hb: *HttpBase = @ptrCast(web.http_lib.?);
        const client = web.client.?;
        var header: [64]u8 = undefined;
        const prefix = "Accept: ";
        @memcpy(header[0..prefix.len], prefix);
        @memcpy(header[prefix.len..][0..accept.len], accept);
        header[prefix.len + accept.len] = 0;
        // A POST's body and its type.
        var typed: [300]u8 = undefined;
        const type_prefix = "Content-Type: ";
        var posting = false;
        var has_type = false;
        if (posted) |p| {
            if (p.content_type.len + type_prefix.len >= typed.len) {
                _ = say(why, "the form's type is too long");
                return null;
            }
            has_type = p.content_type.len > 0;
            @memcpy(typed[0..type_prefix.len], type_prefix);
            @memcpy(typed[type_prefix.len..][0..p.content_type.len], p.content_type);
            typed[type_prefix.len + p.content_type.len] = 0;
            posting = true;
        }
        const body: []const u8 = if (posted) |p| p.body else &.{};
        // In CORS mode its redirects are followed here, each answer
        // checked as Chrome's CorsURLLoader checks it.
        var hops: u32 = 0;
        const request = while (true) {
            // In CORS mode: the page's origin sent, `null` once tainted.
            var sent_origin: [300]u8 = undefined;
            const origin_prefix = "Origin: ";
            const sent: []const u8 = if (cors) |c| (if (c.tainted) "null" else c.origin) else "";
            if (cors != null) {
                if (sent.len + origin_prefix.len >= sent_origin.len) return null;
                @memcpy(sent_origin[0..origin_prefix.len], origin_prefix);
                @memcpy(sent_origin[origin_prefix.len..][0..sent.len], sent);
                sent_origin[origin_prefix.len + sent.len] = 0;
            }
            var err: i32 = http.HTTPERR_OK;
            const r = hb.OpenRequest(client, if (posting) "POST" else "GET", where.name(), &[_]utility.TagItem{
                .{ .tag = http.HTTP_Header, .data = @intFromPtr(&header) },
                .{ .tag = if (has_type) http.HTTP_Header else utility.TAG_IGNORE, .data = @intFromPtr(&typed) },
                .{ .tag = if (cors != null) http.HTTP_Header else utility.TAG_IGNORE, .data = @intFromPtr(&sent_origin) },
                .{ .tag = if (posting) http.HTTP_Body else utility.TAG_IGNORE, .data = @intFromPtr(body.ptr) },
                .{ .tag = if (posting) http.HTTP_BodyLength else utility.TAG_IGNORE, .data = body.len },
                .{ .tag = http.HTTP_Redirects, .data = if (cors != null) 0 else redirects_most },
                .{},
            }, &err) orelse return web.failed(hb, err, why);
            const c = cors orelse break r;
            // Every answer allows the origin sent, a redirect's too.
            if (!allows(hb.GetHeader(r, "Access-Control-Allow-Origin"), sent)) {
                hb.CloseRequest(r);
                _ = say(why, "its server does not allow this page's origin");
                return null;
            }
            const status = hb.GetRequestAttr(r, http.HTTP_Status);
            const redirect = status == 301 or status == 302 or status == 303 or status == 307 or status == 308;
            const location = (if (redirect) hb.GetHeader(r, "Location") else null) orelse break r;
            var next: links.Location = .{};
            const led = hops < redirects_most and links.resolve(c.ub, where, std.mem.span(location), &next) == .there and
                next.web and !hasUser(next.slice());
            hb.CloseRequest(r);
            if (!led) {
                _ = say(why, "it is redirected where a picture of another origin is not had");
                return null;
            }
            // To another origin from one not the page's: tainted.
            var own: [300]u8 = undefined;
            var from: [300]u8 = undefined;
            var to: [300]u8 = undefined;
            const current = originOf(where.slice(), &from);
            if (!std.mem.eql(u8, current, originOf(next.slice(), &to)) and !std.mem.eql(u8, current, originOf(c.origin, &own))) c.tainted = true;
            where.* = next;
            hops += 1;
        };
        defer hb.CloseRequest(request);

        const status = hb.GetRequestAttr(request, http.HTTP_Status);
        if (status < 200 or status > 299) {
            web.failure = switch (status) {
                204, 205, 404 => .no_file,
                401, 407 => .unauthorized,
                403 => .forbidden,
                else => .server,
            };
            const line: [*:0]const u8 = @ptrFromInt(hb.GetRequestAttr(request, http.HTTP_StatusLine));
            var length: usize = 0;
            while (line[length] != 0) length += 1;
            _ = say(why, line[0..length]);
            return null;
        }
        // Where it came from in the end, which its links are read
        // against.
        const answered: ?[*:0]const u8 = @ptrFromInt(hb.GetRequestAttr(request, http.HTTP_URL));
        if (answered) |address| {
            var length: usize = 0;
            while (address[length] != 0) length += 1;
            _ = where.take(address[0..length]);
        }
        // What the server says the page is, kept: the request's own copy
        // goes with it.
        const said = kinds.Kind.of(hb.GetHeader(request, "Content-Type"));
        if (file) |into| return web.written(dl, hb, request, into, why);

        const told = hb.GetRequestAttr(request, http.HTTP_ContentLength);
        var room: usize = if (told != http.HTTP_LENGTH_UNKNOWN and told < page_most) told + 1 else first_room;
        var page: [*]u8 = @ptrCast(web.sys.AllocVec(room, exec.MEMF_ANY) orelse {
            _ = say(why, "there is no memory for the page");
            return null;
        });
        var have: usize = 0;
        while (true) {
            if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
                web.sys.FreeVec(page);
                _ = say(why, "stopped");
                return null;
            }
            if (have == room) {
                if (room >= page_most) {
                    web.sys.FreeVec(page);
                    _ = say(why, "the page is larger than this program shows");
                    return null;
                }
                const bigger = @min(room * 2, page_most);
                const grown: [*]u8 = @ptrCast(web.sys.AllocVec(bigger, exec.MEMF_ANY) orelse {
                    web.sys.FreeVec(page);
                    _ = say(why, "there is no memory for the page");
                    return null;
                });
                @memcpy(grown[0..have], page[0..have]);
                web.sys.FreeVec(page);
                page = grown;
                room = bigger;
            }
            const got = hb.ReadRequest(request, page + have, @intCast(@min(room - have, 0x7FFF_FFFF)));
            if (got == 0) break;
            if (got < 0) {
                web.sys.FreeVec(page);
                return web.failed(hb, got, why);
            }
            have += @intCast(got);
        }
        if (have == 0) {
            web.sys.FreeVec(page);
            _ = say(why, "the page is empty");
            return null;
        }
        return .{ .bytes = page[0..have], .kind = said };
    }

    /// What answers `request` written to `file` as it comes, in pieces
    /// of `piece_size`: a page of no bytes, or null with why.
    fn written(web: *Web, dl: *DosBase, hb: *HttpBase, request: *http.Request, file: *dos.FileHandle, why: *Why) ?Page {
        const piece: [*]u8 = @ptrCast(web.sys.AllocVec(piece_size, exec.MEMF_ANY) orelse {
            web.failure = .busy;
            _ = say(why, "there is no memory for it");
            return null;
        });
        defer web.sys.FreeVec(piece);
        const told = hb.GetRequestAttr(request, http.HTTP_ContentLength);
        const total: u64 = if (told != http.HTTP_LENGTH_UNKNOWN) told else 0;
        var have: u64 = 0;
        if (web.progress) |p| p.told(p.context, 0, total);
        while (true) {
            if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
                web.failure = .stopped;
                _ = say(why, "stopped");
                return null;
            }
            const got = hb.ReadRequest(request, piece, piece_size);
            if (got == 0) return .{ .bytes = &.{} };
            if (got < 0) return web.failed(hb, got, why);
            if (dl.Write(file, piece, got) != got) {
                web.failure = fileFailure(dl);
                _ = say(why, "the file could not be written");
                return null;
            }
            have += @intCast(got);
            if (web.progress) |p| p.told(p.context, have, total);
        }
    }

    /// A request that failed, said in http.library's words.
    fn failed(web: *Web, hb: *HttpBase, code: i32, why: *Why) ?Page {
        web.failure = switch (code) {
            http.HTTPERR_NOMEM => .busy,
            http.HTTPERR_TRUNCATED => .incomplete,
            http.HTTPERR_IO => io: {
                const sb: *SocketBase = @ptrCast(web.socket_lib orelse break :io .network);
                break :io switch (sb.Errno()) {
                    bsd.ETIMEDOUT => .timeout,
                    bsd.EINTR => .stopped,
                    else => .network,
                };
            },
            else => .network,
        };
        _ = hb.Fault(web.client, code, null, why, why.len);
        return null;
    }

    /// A file not written, as Chrome sorts it: the disk full, the disk
    /// or the file write-protected, else a failure of the file.
    pub fn fileFailure(dl: *DosBase) Failure {
        return switch (dl.IoErr()) {
            dos.ERROR_DISK_FULL => .disk_full,
            dos.ERROR_DISK_WRITE_PROTECTED, dos.ERROR_WRITE_PROTECTED, dos.ERROR_DELETE_PROTECTED => .denied,
            else => .file,
        };
    }
};

/// Whether a server's `Access-Control-Allow-Origin` - `answered`, null
/// for none - allows `origin`: `*`, or the origin itself byte for byte,
/// as Chrome's CORS check compares them.
fn allows(answered: ?[*:0]const u8, origin: []const u8) bool {
    const given = answered orelse return false;
    const value = std.mem.trim(u8, std.mem.span(given), " \t");
    return std.mem.eql(u8, value, "*") or std.mem.eql(u8, value, origin);
}

/// Whether an address on the web names a user (`http://user@host/`), as
/// Fetch refuses a CORS redirect to.
fn hasUser(address: []const u8) bool {
    const from = (std.mem.indexOf(u8, address, "://") orelse return false) + 3;
    const end = std.mem.indexOfAnyPos(u8, address, from, "/?#") orelse address.len;
    return std.mem.indexOfScalar(u8, address[from..end], '@') != null;
}

/// An address's origin as a browser writes it - its scheme and host in
/// small letters, its port where not the scheme's own, no user -, in
/// `into`; empty for one with none.
fn originOf(address: []const u8, into: *[300]u8) []const u8 {
    const marker = std.mem.indexOf(u8, address, "://") orelse return "";
    const from = marker + 3;
    const end = std.mem.indexOfAnyPos(u8, address, from, "/?#") orelse address.len;
    var host = address[from..end];
    if (std.mem.lastIndexOfScalar(u8, host, '@')) |at| host = host[at + 1 ..];
    const scheme = address[0..marker];
    // The port, where it is written after the host (not in an IPv6
    // address's brackets).
    var port: []const u8 = "";
    if (std.mem.lastIndexOfScalar(u8, host, ':')) |colon| if (std.mem.indexOfScalarPos(u8, host, colon, ']') == null) {
        port = host[colon + 1 ..];
        host = host[0..colon];
    };
    const own_port = if (std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "ws")) "80" else if (std.ascii.eqlIgnoreCase(scheme, "https") or std.ascii.eqlIgnoreCase(scheme, "wss")) "443" else "";
    if (std.mem.eql(u8, port, own_port)) port = "";
    const length = scheme.len + 3 + host.len + (if (port.len > 0) port.len + 1 else 0);
    if (length > into.len) return "";
    var at: usize = 0;
    for (scheme) |b| {
        into[at] = std.ascii.toLower(b);
        at += 1;
    }
    @memcpy(into[at..][0..3], "://");
    at += 3;
    for (host) |b| {
        into[at] = std.ascii.toLower(b);
        at += 1;
    }
    if (port.len > 0) {
        into[at] = ':';
        @memcpy(into[at + 1 ..][0..port.len], port);
        at += 1 + port.len;
    }
    return into[0..at];
}
