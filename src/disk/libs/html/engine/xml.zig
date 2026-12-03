// SPDX-License-Identifier: MIT
//! XML read into the same tree (`HTMLA_XML`): XML 1.0 (Fifth Edition)
//! and Namespaces in XML 1.0, as the HTML standard's XML parser (§14.2)
//! reads a page, with scripting off. Each well-formedness and namespace
//! rule is checked as the text is read, and reading stops at the first
//! one broken, which the document keeps with its place (`HTMLXE_*`);
//! what was read before it stays in the tree.
//!
//! The internal subset's entities, general and parameter, and its
//! attribute defaults are read. An external subset is not, as the
//! standard asks, but a doctype whose public identifier is one of those
//! it lists for XHTML and MathML has HTML's named references for its
//! entities; a reference to another external entity reads as nothing,
//! as XML lets a processor that does not read it. A `template`'s
//! children go into its content, and options, selects and
//! `<selectedcontent>` act as they do in HTML. A fragment
//! (`HTMLA_Context`) is read as the content of its element, with the
//! prefixes in scope there and no entities but XML's five.
//!
//! Elements nest, and entities expand, in memory of the reader's own,
//! not on the stack; what entities expand to is capped - a megabyte and
//! eight times the text -, so a page made to grow without end (the
//! "billion laughs") stops with `HTMLXE_ENTITY`.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("tree.zig");
const xmlchar = @import("xmlchar.zig");
const entities = @import("entities.zig");
const selects_mod = @import("selects.zig");
const encoding_mod = @import("encoding.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;
const Doc = tree.Doc;
const Attribute = tree.Attribute;

pub const Error = memory_mod.Error;

const XE_SYNTAX = sdk_html.HTMLXE_SYNTAX;
const XE_MISMATCH = sdk_html.HTMLXE_MISMATCH;
const XE_END = sdk_html.HTMLXE_END;
const XE_ENTITY = sdk_html.HTMLXE_ENTITY;
const XE_PREFIX = sdk_html.HTMLXE_PREFIX;
const XE_DUPLICATE = sdk_html.HTMLXE_DUPLICATE;
const XE_ROOT = sdk_html.HTMLXE_ROOT;

pub const Options = struct {
    /// The element a fragment is read inside; null for a document.
    context: ?*const Node = null,
    /// The text ends where its bytes were not of their encoding: an
    /// error there, unless one comes before.
    cut: bool = false,
    /// The encoding the bytes were found to be in, from their byte order
    /// mark or their declaration, which an encoding declaration must
    /// name (XML §4.3.3); null where the caller named it, as HTTP does,
    /// and the declaration is not looked at.
    found: ?encoding_mod.Encoding = null,
};

/// The public identifiers whose DTD the standard makes HTML's named
/// references (§14.2).
const html_dtds = [_][]const u8{
    "-//W3C//DTD XHTML 1.0 Transitional//EN",
    "-//W3C//DTD XHTML 1.1//EN",
    "-//W3C//DTD XHTML 1.0 Strict//EN",
    "-//W3C//DTD XHTML 1.0 Frameset//EN",
    "-//W3C//DTD XHTML Basic 1.0//EN",
    "-//W3C//DTD XHTML 1.1 plus MathML 2.0//EN",
    "-//W3C//DTD XHTML 1.1 plus MathML 2.0 plus SVG 1.1//EN",
    "-//W3C//DTD MathML 2.0//EN",
    "-//WAPFORUM//DTD XHTML Mobile 1.0//EN",
    "-//WAPFORUM//DTD XHTML Mobile 1.1//EN",
    "-//WAPFORUM//DTD XHTML Mobile 1.2//EN",
};

const xml_address = tree.addresses[tree.NS_XML].?;
const xmlns_address = tree.addresses[tree.NS_XMLNS].?;

const Entity = struct {
    name: []const u8,
    /// The replacement text; null for an external entity, not read.
    value: ?[]const u8,
    /// An unparsed entity (`NDATA`), which no reference may name.
    unparsed: bool = false,
    /// Being expanded: a reference to it now would reach itself.
    open: bool = false,
};

/// An attribute the internal subset declares.
const Declared = struct {
    element: []const u8,
    name: []const u8,
    /// Of the type CDATA, whose value is not tokenized.
    cdata: bool,
    /// Its default; null for `#REQUIRED` and `#IMPLIED`.
    value: ?[]const u8,
};

const Binding = struct {
    /// "" for the default namespace.
    prefix: []const u8,
    /// The namespace's address; "" where a declaration takes it away.
    address: [:0]const u8,
};

/// Text being read: the document's, or an entity's replacement text.
const Input = struct {
    text: []const u8,
    pos: usize = 0,
    /// The entity whose replacement text this is; null for the document.
    entity: ?*Entity = null,
    /// Where in the document the reference that began the outermost
    /// entity stands: an error in its text is reported there.
    at: usize = 0,
    /// The open elements when the entity began: its content closes what
    /// it opens, and nothing else.
    depth: usize = 0,
};

const Open = struct {
    node: *Node,
    /// The name its start tag gave it, which its end tag must give.
    qname: []const u8,
    /// The namespace bindings before its own.
    bindings: usize,
};

/// An attribute of the start tag being read; its value in `values`.
const Raw = struct { qname: []const u8, start: usize, end: usize };

const QName = struct { prefix: ?[]const u8, local: []const u8 };

const Failed = error{ Failed, OutOfMemory };

fn predefined(name: []const u8) ?u8 {
    const list = [_]struct { []const u8, u8 }{ .{ "lt", '<' }, .{ "gt", '>' }, .{ "amp", '&' }, .{ "apos", '\'' }, .{ "quot", '"' } };
    for (list) |e| if (mem.eql(u8, e[0], name)) return e[1];
    return null;
}

/// Whether `s[i]` begins a character XML does not allow: a control but
/// tab, LF and CR, or U+FFFE or U+FFFF. The text is UTF-8, so no
/// surrogate is in it.
fn isBadAt(s: []const u8, i: usize) bool {
    const c = s[i];
    if (c < 0x20) return c != '\t' and c != '\n' and c != '\r';
    if (c == 0xEF) return i + 2 < s.len and s[i + 1] == 0xBF and (s[i + 2] == 0xBE or s[i + 2] == 0xBF);
    return false;
}

fn isAsciiNameStart(c: u8) bool {
    return c == ':' or c == '_' or (c >= 'A' and c <= 'Z') or (c >= 'a' and c <= 'z');
}

fn isAsciiNameChar(c: u8) bool {
    return isAsciiNameStart(c) or c == '-' or c == '.' or (c >= '0' and c <= '9');
}

/// Whether two public identifiers match, white space in them collapsed
/// as XML matches them (§4.2.2).
fn publicEql(id: []const u8, want: []const u8) bool {
    var i: usize = 0;
    var j: usize = 0;
    while (i < id.len and xmlchar.isSpace(id[i])) i += 1;
    while (i < id.len) {
        if (xmlchar.isSpace(id[i])) {
            while (i < id.len and xmlchar.isSpace(id[i])) i += 1;
            if (i == id.len) break;
            if (j >= want.len or want[j] != ' ') return false;
            j += 1;
            continue;
        }
        if (j >= want.len or want[j] != id[i]) return false;
        i += 1;
        j += 1;
    }
    return j == want.len;
}

const Parser = struct {
    doc: *Doc,
    memory: Memory,
    /// What lives only while reading: entities' texts, declarations,
    /// addresses.
    pool: Pool,
    /// The document's text, decoded.
    text: []const u8,
    inputs: List(Input) = .{},
    /// The replacement texts an attribute value reads, inside its own.
    att_inputs: List(Input) = .{},
    general: List(*Entity) = .{},
    parameters: List(*Entity) = .{},
    declared: List(Declared) = .{},
    bindings: List(Binding) = .{},
    open: List(Open) = .{},
    /// Text waiting to be put in the tree.
    pending: List(u8) = .{},
    /// The start tag's attributes and their values.
    raw: List(Raw) = .{},
    values: List(u8) = .{},
    expanded: usize = 0,
    limit: usize,
    /// The doctype names an XHTML or MathML DTD: HTML's references.
    html_references: bool = false,
    /// A parameter entity the reader did not read was referenced: the
    /// declarations after it are not acted on (XML §5.1).
    skip_declarations: bool = false,
    /// What says whether a reference to an entity no declaration names
    /// is an error (XML's "Entity Declared"): the doctype names an
    /// external subset, the internal one references a parameter entity,
    /// the declaration says `standalone="yes"`.
    external_subset: bool = false,
    parameter_references: bool = false,
    standalone: bool = false,
    fragment: bool = false,
    found: ?encoding_mod.Encoding = null,
    selects: selects_mod.Selects,
    /// The node the top level goes into: the document's.
    top: *Node,
    stop_kind: u32 = sdk_html.HTMLXE_OK,
    stop_at: usize = 0,

    fn deinit(p: *Parser) void {
        const m = p.memory;
        p.inputs.deinit(m);
        p.att_inputs.deinit(m);
        p.general.deinit(m);
        p.parameters.deinit(m);
        p.declared.deinit(m);
        p.bindings.deinit(m);
        p.open.deinit(m);
        p.pending.deinit(m);
        p.raw.deinit(m);
        p.values.deinit(m);
        p.selects.deinit();
        p.pool.deinit();
    }

    // --- reading ---------------------------------------------------------------

    fn input(p: *Parser) *Input {
        return &p.inputs.room[p.inputs.len - 1];
    }

    fn failIn(p: *Parser, in: *const Input, kind: u32, at: usize) Failed {
        p.stop_kind = kind;
        p.stop_at = if (in.entity != null) in.at else at;
        return error.Failed;
    }

    fn fail(p: *Parser, kind: u32, at: usize) Failed {
        return p.failIn(p.input(), kind, at);
    }

    /// The text ended where more was wanted: the document's end, or an
    /// entity's text that does not hold all it begins.
    fn endedIn(p: *Parser, in: *const Input) Failed {
        return p.failIn(in, if (in.entity == null) XE_END else XE_SYNTAX, in.text.len);
    }

    fn ended(p: *Parser) Failed {
        return p.endedIn(p.input());
    }

    /// The text did not go on as `what`: an end where what is left begins
    /// it, else a syntax error.
    fn expected(p: *Parser, what: []const u8) Failed {
        const in = p.input();
        const left = in.text[in.pos..];
        if (left.len < what.len and mem.startsWith(u8, what, left)) return p.ended();
        return p.fail(XE_SYNTAX, in.pos);
    }

    fn startsWith(p: *Parser, s: []const u8) bool {
        const in = p.input();
        return mem.startsWith(u8, in.text[in.pos..], s);
    }

    fn peek(p: *Parser) ?u8 {
        const in = p.input();
        return if (in.pos < in.text.len) in.text[in.pos] else null;
    }

    fn skip(p: *Parser, n: usize) void {
        p.input().pos += n;
    }

    fn skipSpace(p: *Parser) bool {
        const in = p.input();
        const start = in.pos;
        while (in.pos < in.text.len and xmlchar.isSpace(in.text[in.pos])) in.pos += 1;
        return in.pos > start;
    }

    fn requireSpace(p: *Parser) Failed!void {
        if (p.skipSpace()) return;
        return if (p.peek() == null) p.ended() else p.fail(XE_SYNTAX, p.input().pos);
    }

    fn expect(p: *Parser, s: []const u8) Failed!void {
        if (!p.startsWith(s)) return p.expected(s);
        p.skip(s.len);
    }

    /// `Eq`: an equals sign, with white space about it.
    fn eq(p: *Parser) Failed!void {
        _ = p.skipSpace();
        try p.expect("=");
        _ = p.skipSpace();
    }

    /// A `Name` read from `in`.
    fn nameIn(p: *Parser, in: *Input) Failed![]const u8 {
        const start = in.pos;
        var i = start;
        while (i < in.text.len) {
            const c = in.text[i];
            if (c < 0x80) {
                if (!(if (i == start) isAsciiNameStart(c) else isAsciiNameChar(c))) break;
                i += 1;
            } else {
                const d = xmlchar.decodeAt(in.text, i);
                if (!(if (i == start) xmlchar.isNameStart(d.cp) else xmlchar.isNameChar(d.cp))) break;
                i += d.len;
            }
        }
        if (i == start) return if (i >= in.text.len) p.endedIn(in) else p.failIn(in, XE_SYNTAX, i);
        in.pos = i;
        return in.text[start..i];
    }

    fn name(p: *Parser) Failed![]const u8 {
        return p.nameIn(p.input());
    }

    /// A `Nmtoken`: name characters, any first.
    fn nmtoken(p: *Parser) Failed!void {
        const in = p.input();
        const start = in.pos;
        while (in.pos < in.text.len) {
            const d = xmlchar.decodeAt(in.text, in.pos);
            if (!xmlchar.isNameChar(d.cp)) break;
            in.pos += d.len;
        }
        if (in.pos == start) return if (in.pos >= in.text.len) p.ended() else p.fail(XE_SYNTAX, in.pos);
    }

    /// A character reference at `in`'s `&#`: the character it names.
    fn charRefIn(p: *Parser, in: *Input) Failed!u21 {
        const at = in.pos;
        var i = at + 2;
        const hex = i < in.text.len and in.text[i] == 'x';
        if (hex) i += 1;
        const digits = i;
        var value: u32 = 0;
        while (i < in.text.len) : (i += 1) {
            const c = in.text[i];
            const d: u32 = switch (c) {
                '0'...'9' => c - '0',
                'a'...'f' => if (hex) c - 'a' + 10 else break,
                'A'...'F' => if (hex) c - 'A' + 10 else break,
                else => break,
            };
            value = @min(value * (if (hex) @as(u32, 16) else 10) + d, 0x110000);
        }
        if (i >= in.text.len) return p.endedIn(in);
        if (i == digits or in.text[i] != ';') return p.failIn(in, XE_SYNTAX, i);
        if (value > 0x10FFFF or !xmlchar.isChar(@intCast(value))) return p.failIn(in, XE_SYNTAX, at);
        in.pos = i + 1;
        return @intCast(value);
    }

    fn appendCodePoint(p: *Parser, out: *List(u8), cp: u21) Failed!void {
        var room: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &room) catch unreachable;
        try out.appendSlice(p.memory, room[0..n]);
    }

    /// A quoted literal - a system identifier, a version -: what is
    /// between its quotes.
    fn literal(p: *Parser, public: bool) Failed![]const u8 {
        const in = p.input();
        if (in.pos >= in.text.len) return p.ended();
        const quote = in.text[in.pos];
        if (quote != '"' and quote != '\'') return p.fail(XE_SYNTAX, in.pos);
        const start = in.pos + 1;
        var i = start;
        while (i < in.text.len and in.text[i] != quote) : (i += 1) {
            if (isBadAt(in.text, i)) return p.fail(XE_SYNTAX, i);
            if (public) {
                const c = in.text[i];
                const ok = std.ascii.isAlphanumeric(c) or c == ' ' or c == '\r' or c == '\n' or
                    mem.indexOfScalar(u8, "-'()+,./:=?;!*#@$_%", c) != null;
                if (!ok) return p.fail(XE_SYNTAX, i);
            }
        }
        if (i >= in.text.len) return p.ended();
        in.pos = i + 1;
        return in.text[start..i];
    }

    /// A copy kept while reading.
    fn keep(p: *Parser, bytes: []const u8) Failed![:0]const u8 {
        const room = p.pool.alloc(u8, bytes.len + 1) orelse return error.OutOfMemory;
        @memcpy(room[0..bytes.len], bytes);
        room[bytes.len] = 0;
        return room[0..bytes.len :0];
    }

    fn expand(p: *Parser, in: *const Input, length: usize, at: usize) Failed!void {
        p.expanded += length;
        if (p.expanded > p.limit) return p.failIn(in, XE_ENTITY, at);
    }

    /// Whether a reference to an entity no declaration names is an
    /// error: where every declaration was read and none is missing, or
    /// the document says it stands alone.
    fn undeclaredIsError(p: *Parser) bool {
        return p.standalone or (!p.external_subset and !p.parameter_references);
    }

    fn findGeneral(p: *Parser, n: []const u8) ?*Entity {
        for (p.general.items()) |e| if (mem.eql(u8, e.name, n)) return e;
        return null;
    }

    fn findParameter(p: *Parser, n: []const u8) ?*Entity {
        for (p.parameters.items()) |e| if (mem.eql(u8, e.name, n)) return e;
        return null;
    }

    fn declaredOf(p: *Parser, owner: []const u8, n: []const u8) ?*const Declared {
        for (p.declared.items()) |*d| {
            if (mem.eql(u8, d.element, owner) and mem.eql(u8, d.name, n)) return d;
        }
        return null;
    }

    // --- the tree --------------------------------------------------------------

    /// A node put where the reader is: in the open element - a
    /// template's content for a template -, else at the top.
    fn appendNode(p: *Parser, node: *Node) Failed!void {
        var parent = if (p.open.len > 0) p.open.room[p.open.len - 1].node else p.top;
        if (tree.isHtml(parent, .template)) parent = parent.content.?;
        tree.append(parent, node);
        try p.selects.inserted(node);
    }

    fn flush(p: *Parser) Failed!void {
        if (p.pending.len == 0) return;
        const node = p.doc.newText(tree.TEXT, p.pending.items()) orelse return error.OutOfMemory;
        p.pending.clear();
        try p.appendNode(node);
    }

    // --- the document ----------------------------------------------------------

    fn document(p: *Parser) Failed!void {
        if (mem.startsWith(u8, p.text, "<?xml") and p.text.len > 5 and xmlchar.isSpace(p.text[5])) try p.xmlDecl();
        var doctype_seen = false;
        var root_seen = false;
        while (true) {
            _ = p.skipSpace();
            const in = p.input();
            if (in.pos >= in.text.len) {
                if (!root_seen) return p.fail(XE_ROOT, in.pos);
                return;
            }
            if (in.text[in.pos] != '<') return p.fail(if (root_seen) XE_ROOT else XE_SYNTAX, in.pos);
            if (p.startsWith("<!--")) {
                try p.comment(true);
            } else if (p.startsWith("<?")) {
                try p.pi(true);
            } else if (p.startsWith("<!DOCTYPE")) {
                if (doctype_seen or root_seen) return p.fail(XE_SYNTAX, in.pos);
                doctype_seen = true;
                try p.doctype();
            } else if (p.startsWith("<!")) {
                return p.expected("<!DOCTYPE");
            } else {
                if (root_seen) return p.fail(XE_ROOT, in.pos);
                root_seen = true;
                try p.startTag();
                if (p.open.len > 0) try p.content();
            }
        }
    }

    /// The XML declaration: its version, encoding and standalone
    /// checked; the encoding was found from the bytes already.
    fn xmlDecl(p: *Parser) Failed!void {
        p.skip(5);
        try p.requireSpace();
        try p.expect("version");
        try p.eq();
        const version_at = p.input().pos;
        const version = try p.literal(false);
        if (version.len < 3 or !mem.startsWith(u8, version, "1.")) return p.fail(XE_SYNTAX, version_at);
        for (version[2..]) |c| if (!std.ascii.isDigit(c)) return p.fail(XE_SYNTAX, version_at);
        var spaced = p.skipSpace();
        if (spaced and p.startsWith("encoding")) {
            p.skip(8);
            try p.eq();
            const at = p.input().pos;
            const label = try p.literal(false);
            if (label.len == 0 or !std.ascii.isAlphabetic(label[0])) return p.fail(XE_SYNTAX, at);
            for (label) |c| if (!(std.ascii.isAlphanumeric(c) or c == '.' or c == '_' or c == '-')) return p.fail(XE_SYNTAX, at);
            // An encoding no reader knows, or not the one the bytes are in.
            const named = encoding_mod.getEncoding(label) orelse return p.fail(XE_SYNTAX, at);
            if (p.found) |found| {
                const utf16 = struct {
                    fn is(e: encoding_mod.Encoding) bool {
                        return e == .utf_16le or e == .utf_16be;
                    }
                };
                if (named != found and !(utf16.is(named) and utf16.is(found))) return p.fail(XE_SYNTAX, at);
            }
            spaced = p.skipSpace();
        }
        if (spaced and p.startsWith("standalone")) {
            p.skip(10);
            try p.eq();
            const at = p.input().pos;
            const value = try p.literal(false);
            if (!mem.eql(u8, value, "yes") and !mem.eql(u8, value, "no")) return p.fail(XE_SYNTAX, at);
            p.standalone = mem.eql(u8, value, "yes");
            _ = p.skipSpace();
        }
        try p.expect("?>");
    }

    fn doctype(p: *Parser) Failed!void {
        p.skip(9);
        try p.requireSpace();
        const doctype_name = try p.name();
        var public: ?[]const u8 = null;
        var system: ?[]const u8 = null;
        const spaced = p.skipSpace();
        if (spaced and (p.startsWith("SYSTEM") or p.startsWith("PUBLIC"))) {
            const id = try p.externalId(true);
            public = id.public;
            system = id.system;
            p.external_subset = true;
            _ = p.skipSpace();
        }
        if (public) |id| {
            for (html_dtds) |known| if (publicEql(id, known)) {
                p.html_references = true;
            };
        }
        if (p.startsWith("[")) {
            p.skip(1);
            try p.internalSubset();
            _ = p.skipSpace();
        }
        try p.expect(">");
        const node = p.doc.newNode(tree.DOCTYPE) orelse return error.OutOfMemory;
        node.name = (p.doc.dupeZ(doctype_name) orelse return error.OutOfMemory).ptr;
        if (public) |id| {
            const copy = p.doc.dupeZ(id) orelse return error.OutOfMemory;
            node.text = copy.ptr;
            node.length = @intCast(copy.len);
        }
        if (system) |id| node.system_id = (p.doc.dupeZ(id) orelse return error.OutOfMemory).ptr;
        try p.appendNode(node);
    }

    /// `ExternalID`: `SYSTEM` and a literal, or `PUBLIC` and two - the
    /// second optional where `system` is false (a notation's).
    fn externalId(p: *Parser, system: bool) Failed!struct { public: ?[]const u8, system: ?[]const u8 } {
        if (p.startsWith("SYSTEM")) {
            p.skip(6);
            try p.requireSpace();
            return .{ .public = null, .system = try p.literal(false) };
        }
        try p.expect("PUBLIC");
        try p.requireSpace();
        const public = try p.literal(true);
        if (!system) {
            const in = p.input();
            const before = in.pos;
            if (!p.skipSpace() or (p.peek() != '"' and p.peek() != '\'')) {
                in.pos = before;
                return .{ .public = public, .system = null };
            }
        } else {
            try p.requireSpace();
        }
        return .{ .public = public, .system = try p.literal(false) };
    }

    // --- the internal subset ---------------------------------------------------

    fn internalSubset(p: *Parser) Failed!void {
        while (true) {
            _ = p.skipSpace();
            const in = p.input();
            if (in.pos >= in.text.len) {
                if (in.entity) |e| {
                    e.open = false;
                    _ = p.inputs.pop();
                    continue;
                }
                return p.ended();
            }
            const c = in.text[in.pos];
            if (c == ']') {
                if (in.entity != null) return p.fail(XE_SYNTAX, in.pos);
                in.pos += 1;
                return;
            }
            if (c == '%') {
                try p.parameterReference();
            } else if (p.startsWith("<!ENTITY")) {
                try p.entityDecl();
            } else if (p.startsWith("<!ATTLIST")) {
                try p.attlistDecl();
            } else if (p.startsWith("<!ELEMENT")) {
                try p.elementDecl();
            } else if (p.startsWith("<!NOTATION")) {
                try p.notationDecl();
            } else if (p.startsWith("<!--")) {
                try p.comment(false);
            } else if (p.startsWith("<?")) {
                try p.pi(false);
            } else {
                return p.expected("<!ENTITY");
            }
        }
    }

    /// A parameter entity's text read where the reference stands, between
    /// declarations; one not read stops the declarations after it.
    fn parameterReference(p: *Parser) Failed!void {
        const in = p.input();
        const at = in.pos;
        in.pos += 1;
        const n = try p.nameIn(in);
        if (in.pos >= in.text.len) return p.ended();
        if (in.text[in.pos] != ';') return p.fail(XE_SYNTAX, in.pos);
        in.pos += 1;
        p.parameter_references = true;
        const e = p.findParameter(n) orelse {
            p.skip_declarations = true;
            return;
        };
        if (e.open) return p.fail(XE_ENTITY, at);
        const value = e.value orelse {
            p.skip_declarations = true;
            return;
        };
        try p.expand(in, value.len, at);
        e.open = true;
        const doc_at = if (in.entity != null) in.at else at;
        try p.inputs.append(p.memory, .{ .text = value, .entity = e, .at = doc_at, .depth = p.open.len });
    }

    /// An element's declaration, which the reader checks and does not
    /// keep: `EMPTY`, `ANY`, mixed content or content particles.
    fn elementDecl(p: *Parser) Failed!void {
        p.skip(9);
        try p.requireSpace();
        _ = try p.name();
        try p.requireSpace();
        if (p.startsWith("EMPTY")) {
            p.skip(5);
        } else if (p.startsWith("ANY")) {
            p.skip(3);
        } else {
            try p.expect("(");
            _ = p.skipSpace();
            if (p.startsWith("#PCDATA")) try p.mixed() else try p.particles();
        }
        _ = p.skipSpace();
        try p.expect(">");
    }

    /// `Mixed`, after its `(`: `#PCDATA`, names each after a `|`, and
    /// `)*` - or `)` where there are none.
    fn mixed(p: *Parser) Failed!void {
        p.skip(7);
        var names = false;
        while (true) {
            _ = p.skipSpace();
            const c = p.peek() orelse return p.ended();
            if (c == ')') {
                p.skip(1);
                if (p.peek() == '*') {
                    p.skip(1);
                } else if (names) {
                    return p.expected("*");
                }
                return;
            }
            if (c != '|') return p.fail(XE_SYNTAX, p.input().pos);
            p.skip(1);
            _ = p.skipSpace();
            _ = try p.name();
            names = true;
        }
    }

    /// `children`, after its first `(`: names and groups, each group's
    /// particles parted by one kind of separator, the groups open kept
    /// in memory of the reader's own.
    fn particles(p: *Parser) Failed!void {
        // Each open group's separator: 0 until its second particle.
        var groups: List(u8) = .{};
        defer groups.deinit(p.memory);
        try groups.append(p.memory, 0);
        var want_particle = true;
        while (true) {
            _ = p.skipSpace();
            const c = p.peek() orelse return p.ended();
            if (want_particle) {
                if (c == '(') {
                    p.skip(1);
                    try groups.append(p.memory, 0);
                    continue;
                }
                _ = try p.name();
                p.occurrence();
                want_particle = false;
                continue;
            }
            switch (c) {
                ',', '|' => {
                    const separator = &groups.room[groups.len - 1];
                    if (separator.* != 0 and separator.* != c) return p.fail(XE_SYNTAX, p.input().pos);
                    separator.* = c;
                    p.skip(1);
                    want_particle = true;
                },
                ')' => {
                    p.skip(1);
                    _ = groups.pop();
                    p.occurrence();
                    if (groups.len == 0) return;
                },
                else => return p.fail(XE_SYNTAX, p.input().pos),
            }
        }
    }

    fn occurrence(p: *Parser) void {
        const c = p.peek() orelse return;
        if (c == '?' or c == '*' or c == '+') p.skip(1);
    }

    /// A notation's declaration, checked and not kept.
    fn notationDecl(p: *Parser) Failed!void {
        const at = p.input().pos;
        p.skip(10);
        try p.requireSpace();
        const n = try p.name();
        if (mem.indexOfScalar(u8, n, ':') != null) return p.fail(XE_PREFIX, at);
        try p.requireSpace();
        _ = try p.externalId(false);
        _ = p.skipSpace();
        try p.expect(">");
    }

    fn entityDecl(p: *Parser) Failed!void {
        const at = p.input().pos;
        p.skip(8);
        try p.requireSpace();
        var parameter = false;
        if (p.peek() == '%') {
            p.skip(1);
            try p.requireSpace();
            parameter = true;
        }
        const n = try p.name();
        if (mem.indexOfScalar(u8, n, ':') != null) return p.fail(XE_PREFIX, at);
        try p.requireSpace();
        var value: ?[]const u8 = null;
        var unparsed = false;
        const c = p.peek() orelse return p.ended();
        if (c == '"' or c == '\'') {
            value = try p.entityValue();
        } else {
            _ = try p.externalId(true);
            const spaced = p.skipSpace();
            if (!parameter and spaced and p.startsWith("NDATA")) {
                p.skip(5);
                try p.requireSpace();
                _ = try p.name();
                unparsed = true;
            }
        }
        _ = p.skipSpace();
        try p.expect(">");
        if (p.skip_declarations) return;
        if (!parameter and predefined(n) != null) return;
        const list = if (parameter) &p.parameters else &p.general;
        for (list.items()) |e| if (mem.eql(u8, e.name, n)) return;
        const e = p.pool.create(Entity) orelse return error.OutOfMemory;
        e.* = .{ .name = n, .value = value, .unparsed = unparsed };
        try list.append(p.memory, e);
    }

    /// An entity's value: its character references read, its references
    /// to general entities kept as written, to be read where it is used.
    fn entityValue(p: *Parser) Failed![]const u8 {
        const in = p.input();
        const quote = in.text[in.pos];
        in.pos += 1;
        p.values.clear();
        while (true) {
            if (in.pos >= in.text.len) return p.ended();
            const c = in.text[in.pos];
            if (c == quote) {
                in.pos += 1;
                break;
            }
            switch (c) {
                // A parameter entity's reference may not stand in a
                // declaration of the internal subset.
                '%' => return p.fail(XE_SYNTAX, in.pos),
                '&' => {
                    if (mem.startsWith(u8, in.text[in.pos..], "&#")) {
                        try p.appendCodePoint(&p.values, try p.charRefIn(in));
                        continue;
                    }
                    const start = in.pos;
                    in.pos += 1;
                    _ = try p.nameIn(in);
                    if (in.pos >= in.text.len) return p.ended();
                    if (in.text[in.pos] != ';') return p.fail(XE_SYNTAX, in.pos);
                    in.pos += 1;
                    try p.values.appendSlice(p.memory, in.text[start..in.pos]);
                },
                else => {
                    if (isBadAt(in.text, in.pos)) return p.fail(XE_SYNTAX, in.pos);
                    try p.values.append(p.memory, c);
                    in.pos += 1;
                },
            }
        }
        return p.keep(p.values.items());
    }

    fn attlistDecl(p: *Parser) Failed!void {
        p.skip(9);
        try p.requireSpace();
        const owner = try p.name();
        while (true) {
            const spaced = p.skipSpace();
            const c = p.peek() orelse return p.ended();
            if (c == '>') {
                p.skip(1);
                return;
            }
            if (!spaced) return p.fail(XE_SYNTAX, p.input().pos);
            const n = try p.name();
            try p.requireSpace();
            var is_cdata = false;
            if (p.startsWith("CDATA")) {
                p.skip(5);
                is_cdata = true;
            } else if (p.startsWith("NOTATION")) {
                p.skip(8);
                try p.requireSpace();
                try p.enumeration(true);
            } else if (p.peek() == '(') {
                try p.enumeration(false);
            } else {
                const at = p.input().pos;
                const kind = try p.name();
                const kinds = [_][]const u8{ "ID", "IDREF", "IDREFS", "ENTITY", "ENTITIES", "NMTOKEN", "NMTOKENS" };
                for (kinds) |k| {
                    if (mem.eql(u8, k, kind)) break;
                } else return p.fail(XE_SYNTAX, at);
            }
            try p.requireSpace();
            var value: ?[]const u8 = null;
            if (p.startsWith("#REQUIRED")) {
                p.skip(9);
            } else if (p.startsWith("#IMPLIED")) {
                p.skip(8);
            } else {
                if (p.startsWith("#FIXED")) {
                    p.skip(6);
                    try p.requireSpace();
                }
                p.values.clear();
                try p.attValue(&p.values);
                if (!is_cdata) tokenize(&p.values, 0);
                value = try p.keep(p.values.items());
            }
            if (!p.skip_declarations and p.declaredOf(owner, n) == null) {
                try p.declared.append(p.memory, .{ .element = owner, .name = n, .cdata = is_cdata, .value = value });
            }
        }
    }

    /// `( a | b | c )`: an enumerated type's tokens, or a notation
    /// type's names.
    fn enumeration(p: *Parser, names: bool) Failed!void {
        try p.expect("(");
        while (true) {
            _ = p.skipSpace();
            if (names) _ = try p.name() else try p.nmtoken();
            _ = p.skipSpace();
            const c = p.peek() orelse return p.ended();
            p.skip(1);
            if (c == ')') return;
            if (c != '|') return p.fail(XE_SYNTAX, p.input().pos - 1);
        }
    }

    // --- markup anywhere ------------------------------------------------------

    /// A comment, put in the tree where `keep`.
    fn comment(p: *Parser, keep_it: bool) Failed!void {
        const in = p.input();
        const start = in.pos + 4;
        var i = start;
        while (true) {
            if (i + 1 >= in.text.len) return p.ended();
            if (in.text[i] == '-' and in.text[i + 1] == '-') {
                if (i + 2 >= in.text.len) return p.ended();
                if (in.text[i + 2] != '>') return p.fail(XE_SYNTAX, i);
                break;
            }
            if (isBadAt(in.text, i)) return p.fail(XE_SYNTAX, i);
            i += 1;
        }
        in.pos = i + 3;
        if (!keep_it) return;
        const node = p.doc.newText(tree.COMMENT, in.text[start..i]) orelse return error.OutOfMemory;
        try p.appendNode(node);
    }

    /// A processing instruction, put in the tree where `keep`.
    fn pi(p: *Parser, keep_it: bool) Failed!void {
        const at = p.input().pos;
        p.skip(2);
        const target = try p.name();
        if (std.ascii.eqlIgnoreCase(target, "xml")) return p.fail(XE_SYNTAX, at);
        if (mem.indexOfScalar(u8, target, ':') != null) return p.fail(XE_PREFIX, at);
        var data: []const u8 = "";
        if (!p.startsWith("?>")) {
            if (!p.skipSpace()) return p.expected("?>");
            const in = p.input();
            const end = mem.indexOfPos(u8, in.text, in.pos, "?>") orelse return p.ended();
            for (in.pos..end) |i| if (isBadAt(in.text, i)) return p.fail(XE_SYNTAX, i);
            data = in.text[in.pos..end];
            in.pos = end;
        }
        p.skip(2);
        if (!keep_it) return;
        const node = p.doc.newPi(target, data) orelse return error.OutOfMemory;
        try p.appendNode(node);
    }

    fn cdata(p: *Parser) Failed!void {
        const in = p.input();
        const start = in.pos + 9;
        const end = mem.indexOfPos(u8, in.text, start, "]]>") orelse return p.ended();
        for (start..end) |i| if (isBadAt(in.text, i)) return p.fail(XE_SYNTAX, i);
        in.pos = end + 3;
        const node = p.doc.newText(tree.TEXT, in.text[start..end]) orelse return error.OutOfMemory;
        node.flags |= sdk_html.HTMLNF_CDATA;
        try p.appendNode(node);
    }

    // --- content -----------------------------------------------------------------

    /// Content, until the element it began in closes - or, for a
    /// fragment, the text ends.
    fn content(p: *Parser) Failed!void {
        while (true) {
            const in = p.input();
            if (in.pos >= in.text.len) {
                if (in.entity) |e| {
                    if (p.open.len != in.depth) return p.fail(XE_SYNTAX, in.pos);
                    e.open = false;
                    _ = p.inputs.pop();
                    continue;
                }
                if (!p.fragment or p.open.len > 0) return p.ended();
                return p.flush();
            }
            switch (in.text[in.pos]) {
                '<' => {
                    try p.flush();
                    if (p.startsWith("</")) {
                        try p.endTag();
                        if (!p.fragment and p.open.len == 0) return;
                    } else if (p.startsWith("<!--")) {
                        try p.comment(true);
                    } else if (p.startsWith("<![CDATA[")) {
                        try p.cdata();
                    } else if (p.startsWith("<?")) {
                        try p.pi(true);
                    } else if (p.startsWith("<!")) {
                        const left = in.text[in.pos..];
                        if (left.len < 9 and (mem.startsWith(u8, "<!--", left) or mem.startsWith(u8, "<![CDATA[", left))) return p.ended();
                        return p.fail(XE_SYNTAX, in.pos);
                    } else {
                        try p.startTag();
                    }
                },
                '&' => try p.reference(),
                else => try p.charData(),
            }
        }
    }

    fn charData(p: *Parser) Failed!void {
        const in = p.input();
        const start = in.pos;
        var i = start;
        while (i < in.text.len) : (i += 1) {
            const c = in.text[i];
            if (c == '<' or c == '&') break;
            if (c == ']' and mem.startsWith(u8, in.text[i..], "]]>")) return p.fail(XE_SYNTAX, i);
            if (isBadAt(in.text, i)) return p.fail(XE_SYNTAX, i);
        }
        in.pos = i;
        try p.pending.appendSlice(p.memory, in.text[start..i]);
    }

    /// A reference in content: a character, one of XML's five, an
    /// entity's text read as content where it stands, or one of HTML's.
    fn reference(p: *Parser) Failed!void {
        const in = p.input();
        const at = in.pos;
        if (mem.startsWith(u8, in.text[in.pos..], "&#")) return p.appendCodePoint(&p.pending, try p.charRefIn(in));
        in.pos += 1;
        const n = try p.nameIn(in);
        if (in.pos >= in.text.len) return p.ended();
        if (in.text[in.pos] != ';') return p.fail(XE_SYNTAX, in.pos);
        in.pos += 1;
        if (predefined(n)) |c| return p.pending.append(p.memory, c);
        if (p.findGeneral(n)) |e| {
            if (e.unparsed or e.open) return p.fail(XE_ENTITY, at);
            const value = e.value orelse return;
            try p.expand(in, value.len, at);
            e.open = true;
            const doc_at = if (in.entity != null) in.at else at;
            try p.inputs.append(p.memory, .{ .text = value, .entity = e, .at = doc_at, .depth = p.open.len });
            return;
        }
        if (p.html_references) {
            if (entities.exact(in.text[at + 1 .. in.pos])) |m| {
                try p.appendCodePoint(&p.pending, m.first);
                if (m.second != 0) try p.appendCodePoint(&p.pending, m.second);
                return;
            }
        }
        // Perhaps declared where the reader did not look: read as nothing.
        if (p.undeclaredIsError()) return p.fail(XE_ENTITY, at);
    }

    /// An attribute's value, quoted, normalized as XML normalizes it:
    /// references read, white space made spaces.
    fn attValue(p: *Parser, out: *List(u8)) Failed!void {
        const main = p.input();
        if (main.pos >= main.text.len) return p.ended();
        const quote = main.text[main.pos];
        if (quote != '"' and quote != '\'') return p.fail(XE_SYNTAX, main.pos);
        main.pos += 1;
        p.att_inputs.clear();
        while (true) {
            const nested = p.att_inputs.len > 0;
            const in: *Input = if (nested) &p.att_inputs.room[p.att_inputs.len - 1] else p.input();
            if (in.pos >= in.text.len) {
                if (!nested) return p.ended();
                in.entity.?.open = false;
                _ = p.att_inputs.pop();
                continue;
            }
            const c = in.text[in.pos];
            if (!nested and c == quote) {
                in.pos += 1;
                return;
            }
            switch (c) {
                '<' => return p.failIn(in, XE_SYNTAX, in.pos),
                '&' => try p.attReference(in, out),
                ' ', '\t', '\n', '\r' => {
                    try out.append(p.memory, ' ');
                    in.pos += 1;
                },
                else => {
                    if (isBadAt(in.text, in.pos)) return p.failIn(in, XE_SYNTAX, in.pos);
                    try out.append(p.memory, c);
                    in.pos += 1;
                },
            }
        }
    }

    fn attReference(p: *Parser, in: *Input, out: *List(u8)) Failed!void {
        const at = in.pos;
        if (mem.startsWith(u8, in.text[in.pos..], "&#")) return p.appendCodePoint(out, try p.charRefIn(in));
        in.pos += 1;
        const n = try p.nameIn(in);
        if (in.pos >= in.text.len) return p.endedIn(in);
        if (in.text[in.pos] != ';') return p.failIn(in, XE_SYNTAX, in.pos);
        in.pos += 1;
        if (predefined(n)) |c| return out.append(p.memory, c);
        if (p.findGeneral(n)) |e| {
            // No external entity may stand in an attribute's value.
            if (e.unparsed or e.open or e.value == null) return p.failIn(in, XE_ENTITY, at);
            try p.expand(in, e.value.?.len, at);
            e.open = true;
            const doc_at = if (in.entity != null) in.at else at;
            // `in` may move as the list grows; it is not read after this.
            try p.att_inputs.append(p.memory, .{ .text = e.value.?, .entity = e, .at = doc_at });
            return;
        }
        if (p.html_references) {
            if (entities.exact(in.text[at + 1 .. in.pos])) |m| {
                try p.appendCodePoint(out, m.first);
                if (m.second != 0) try p.appendCodePoint(out, m.second);
                return;
            }
        }
        if (p.undeclaredIsError()) return p.failIn(in, XE_ENTITY, at);
    }

    fn startTag(p: *Parser) Failed!void {
        const at = p.input().pos;
        p.skip(1);
        const qname = try p.name();
        p.raw.clear();
        p.values.clear();
        var empty = false;
        while (true) {
            const spaced = p.skipSpace();
            const in = p.input();
            if (in.pos >= in.text.len) return p.ended();
            const c = in.text[in.pos];
            if (c == '>') {
                in.pos += 1;
                break;
            }
            if (c == '/') {
                try p.expect("/>");
                empty = true;
                break;
            }
            if (!spaced) return p.fail(XE_SYNTAX, in.pos);
            const name_at = in.pos;
            const att_name = try p.name();
            try p.eq();
            for (p.raw.items()) |r| if (mem.eql(u8, r.qname, att_name)) return p.fail(XE_DUPLICATE, name_at);
            const start = p.values.len;
            try p.attValue(&p.values);
            if (p.declaredOf(qname, att_name)) |d| if (!d.cdata) tokenize(&p.values, start);
            try p.raw.append(p.memory, .{ .qname = att_name, .start = start, .end = p.values.len });
        }
        // The defaults the internal subset declares for what is not given.
        for (p.declared.items()) |d| {
            const value = d.value orelse continue;
            if (!mem.eql(u8, d.element, qname)) continue;
            const given = for (p.raw.items()) |r| {
                if (mem.eql(u8, r.qname, d.name)) break true;
            } else false;
            if (given) continue;
            const start = p.values.len;
            try p.values.appendSlice(p.memory, value);
            try p.raw.append(p.memory, .{ .qname = d.name, .start = start, .end = p.values.len });
        }
        try p.makeElement(qname, at, empty);
    }

    fn bind(p: *Parser, prefix: []const u8, address: []const u8) Failed!void {
        try p.bindings.append(p.memory, .{ .prefix = prefix, .address = try p.keep(address) });
    }

    fn lookup(p: *Parser, prefix: []const u8) ?[:0]const u8 {
        var i = p.bindings.len;
        while (i > 0) {
            i -= 1;
            const b = p.bindings.room[i];
            if (mem.eql(u8, b.prefix, prefix)) return if (b.address.len == 0) null else b.address;
        }
        if (mem.eql(u8, prefix, "xml")) return xml_address;
        return null;
    }

    fn splitName(p: *Parser, qname: []const u8, at: usize) Failed!QName {
        const colon = mem.indexOfScalar(u8, qname, ':') orelse return .{ .prefix = null, .local = qname };
        const local = qname[colon + 1 ..];
        if (colon == 0 or local.len == 0 or mem.indexOfScalar(u8, local, ':') != null) return p.fail(XE_PREFIX, at);
        if (!xmlchar.isNameStart(xmlchar.decodeAt(local, 0).cp)) return p.fail(XE_PREFIX, at);
        return .{ .prefix = qname[0..colon], .local = local };
    }

    /// The element of the start tag just read: its namespace declarations
    /// bound, its name and its attributes' resolved, put in the tree.
    fn makeElement(p: *Parser, qname: []const u8, at: usize, empty: bool) Failed!void {
        const mark = p.bindings.len;
        for (p.raw.items()) |r| {
            const value = p.values.items()[r.start..r.end];
            const is_default = mem.eql(u8, r.qname, "xmlns");
            if (!is_default and !mem.startsWith(u8, r.qname, "xmlns:")) continue;
            const prefix = if (is_default) "" else r.qname[6..];
            if (!is_default) {
                if (prefix.len == 0 or mem.indexOfScalar(u8, prefix, ':') != null) return p.fail(XE_PREFIX, at);
                if (mem.eql(u8, prefix, "xmlns") or value.len == 0) return p.fail(XE_PREFIX, at);
                if (mem.eql(u8, prefix, "xml") != mem.eql(u8, value, xml_address)) return p.fail(XE_PREFIX, at);
            } else if (mem.eql(u8, value, xml_address)) {
                return p.fail(XE_PREFIX, at);
            }
            if (mem.eql(u8, value, xmlns_address)) return p.fail(XE_PREFIX, at);
            try p.bind(prefix, value);
        }
        const split = try p.splitName(qname, at);
        if (split.prefix) |prefix| if (mem.eql(u8, prefix, "xmlns")) return p.fail(XE_PREFIX, at);
        const address = p.lookup(split.prefix orelse "");
        if (split.prefix != null and address == null) return p.fail(XE_PREFIX, at);
        const space = tree.spaceOf(address);
        const node = p.doc.newElement(split.local, space, address) orelse return error.OutOfMemory;
        if (split.prefix) |prefix| node.prefix = (p.doc.dupeZ(prefix) orelse return error.OutOfMemory).ptr;
        if (p.raw.len > 0) {
            const room = p.doc.pool.alloc(Attribute, p.raw.len) orelse return error.OutOfMemory;
            for (p.raw.items(), room, 0..) |r, *a, i| {
                const value = p.values.items()[r.start..r.end];
                var local = r.qname;
                var prefix: ?[]const u8 = null;
                var att_address: ?[:0]const u8 = null;
                if (mem.eql(u8, r.qname, "xmlns")) {
                    att_address = xmlns_address;
                } else if (mem.startsWith(u8, r.qname, "xmlns:")) {
                    prefix = "xmlns";
                    local = r.qname[6..];
                    att_address = xmlns_address;
                } else {
                    const s = try p.splitName(r.qname, at);
                    if (s.prefix) |pre| {
                        att_address = p.lookup(pre) orelse return p.fail(XE_PREFIX, at);
                        prefix = pre;
                        local = s.local;
                    }
                }
                const att_space = tree.spaceOf(att_address);
                const value_copy = p.doc.dupeZ(value) orelse return error.OutOfMemory;
                a.* = .{
                    .name = (p.doc.dupeZ(local) orelse return error.OutOfMemory).ptr,
                    .value = value_copy.ptr,
                    .length = @intCast(value_copy.len),
                    .space = att_space,
                };
                if (prefix) |pre| a.prefix = (p.doc.dupeZ(pre) orelse return error.OutOfMemory).ptr;
                if (att_address) |addr| {
                    a.namespace = if (att_space < tree.addresses.len) tree.addresses[att_space].?.ptr else (p.doc.dupeZ(addr) orelse return error.OutOfMemory).ptr;
                }
                // Two attributes may not share a namespace and a local name.
                for (room[0..i]) |b| {
                    if (b.space != a.space or !mem.eql(u8, mem.span(b.name), local)) continue;
                    if (a.space == tree.NS_OTHER and !mem.eql(u8, mem.span(b.namespace.?), mem.span(a.namespace.?))) continue;
                    return p.fail(XE_DUPLICATE, at);
                }
            }
            node.attributes = room.ptr;
            node.attribute_count = @intCast(room.len);
        }
        try p.selects.created(node);
        try p.appendNode(node);
        if (empty) {
            p.bindings.len = mark;
            p.selects.finished(node);
            return;
        }
        try p.open.append(p.memory, .{ .node = node, .qname = qname, .bindings = mark });
    }

    fn endTag(p: *Parser) Failed!void {
        const in = p.input();
        const at = in.pos;
        in.pos += 2;
        const qname = try p.name();
        _ = p.skipSpace();
        try p.expect(">");
        if (p.open.len == 0) return p.fail(XE_MISMATCH, at);
        // An entity's text closes only what it opened.
        if (p.input().entity != null and p.open.len <= p.input().depth) return p.fail(XE_SYNTAX, at);
        const o = p.open.pop().?;
        if (!mem.eql(u8, o.qname, qname)) {
            p.open.append(p.memory, o) catch {};
            return p.fail(XE_MISMATCH, at);
        }
        p.bindings.len = o.bindings;
        p.selects.finished(o.node);
    }

    // --- a fragment ------------------------------------------------------------

    /// The prefixes in scope at the context, and its default namespace,
    /// as the DOM's lookupNamespaceURI() finds them: the nearest first.
    fn contextBindings(p: *Parser, context: *const Node) Failed!void {
        var seen: List([]const u8) = .{};
        defer seen.deinit(p.memory);
        var at: ?*const Node = context;
        while (at) |e| : (at = e.parent) {
            if (e.kind != tree.ELEMENT) break;
            if (e.namespace) |ns| {
                try p.bindOnce(&seen, if (e.prefix) |pre| mem.span(pre) else "", mem.span(ns));
            }
            for (tree.attributesOf(e)) |a| {
                if (a.space != tree.NS_XMLNS) continue;
                const local = mem.span(a.name);
                if (a.prefix) |pre| {
                    if (mem.eql(u8, mem.span(pre), "xmlns")) try p.bindOnce(&seen, local, a.value[0..a.length]);
                } else if (mem.eql(u8, local, "xmlns")) {
                    try p.bindOnce(&seen, "", a.value[0..a.length]);
                }
            }
        }
    }

    fn bindOnce(p: *Parser, seen: *List([]const u8), prefix: []const u8, address: []const u8) Failed!void {
        for (seen.items()) |s| if (mem.eql(u8, s, prefix)) return;
        try seen.append(p.memory, prefix);
        if (mem.eql(u8, prefix, "xml") or mem.eql(u8, prefix, "xmlns")) return;
        // The nearest is the last bound, so that it is found first.
        try p.bindings.insert(p.memory, 0, .{ .prefix = prefix, .address = try p.keep(address) });
    }
};

/// A tokenized type's value: spaces at its ends dropped, runs of them
/// made one.
fn tokenize(values: *List(u8), start: usize) void {
    const v = values.items()[start..];
    var out: usize = 0;
    var space = false;
    for (v) |c| {
        if (c == ' ') {
            space = out > 0;
            continue;
        }
        if (space) {
            v[out] = ' ';
            out += 1;
            space = false;
        }
        v[out] = c;
        out += 1;
    }
    values.len = start + out;
}

/// The line and column, from 1, of `offset` in `text`; columns count
/// characters.
fn position(text: []const u8, offset: usize) struct { line: u32, column: u32 } {
    var line: u32 = 1;
    var column: u32 = 1;
    for (text[0..@min(offset, text.len)]) |c| {
        if (c == '\n') {
            line += 1;
            column = 1;
        } else if (c & 0xC0 != 0x80) {
            column += 1;
        }
    }
    return .{ .line = line, .column = column };
}

/// `text`, decoded already and its line ends made LF, read as XML into
/// `doc`: the document's node's children, or a fragment's.
pub fn parse(doc: *Doc, memory: Memory, text: []const u8, options: Options) Error!void {
    var p: Parser = .{
        .doc = doc,
        .memory = memory,
        .pool = Pool.init(memory),
        .text = text,
        .limit = (1 << 20) + 8 * text.len,
        .selects = .{ .doc = doc, .memory = memory },
        .top = doc.public.node,
        .found = options.found,
    };
    defer p.deinit();
    try p.inputs.append(memory, .{ .text = text });
    const read = if (options.context) |context| blk: {
        p.fragment = true;
        p.contextBindings(context) catch |e| break :blk e;
        break :blk p.content();
    } else p.document();
    read catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Failed => p.flush() catch |f| switch (f) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Failed => {},
        },
    };
    if (options.cut and (p.stop_kind == sdk_html.HTMLXE_OK or p.stop_at >= text.len)) {
        p.stop_kind = XE_SYNTAX;
        p.stop_at = text.len;
    }
    try p.selects.finish();
    const public = &doc.public;
    public.flags |= sdk_html.HTMLDF_XML;
    if (p.stop_kind != sdk_html.HTMLXE_OK) {
        const where = position(text, p.stop_at);
        public.xml_error = p.stop_kind;
        public.error_offset = @intCast(p.stop_at);
        public.error_line = where.line;
        public.error_column = where.column;
    }
}

// --- tests ----------------------------------------------------------------------

const testing = std.testing;

fn spaceLetter(space: u32) []const u8 {
    return switch (space) {
        tree.NS_NONE => "",
        tree.NS_HTML => "{h}",
        tree.NS_SVG => "{s}",
        tree.NS_MATHML => "{m}",
        tree.NS_XLINK => "{l}",
        tree.NS_XML => "{x}",
        tree.NS_XMLNS => "{n}",
        else => "{o}",
    };
}

/// A tree written compactly: `<prefix:name{space} a{space}="v">children</>`,
/// text as it is, CDATA in brackets, a template's content after `#`.
fn dump(out: *std.ArrayList(u8), node: *const Node) !void {
    const a = testing.allocator;
    switch (node.kind) {
        tree.ELEMENT => {
            try out.append(a, '<');
            if (node.prefix) |pre| try out.print(a, "{s}:", .{pre});
            try out.print(a, "{s}{s}", .{ tree.nameOf(node), spaceLetter(node.space) });
            for (tree.attributesOf(node)) |at| {
                try out.append(a, ' ');
                if (at.prefix) |pre| try out.print(a, "{s}:", .{pre});
                try out.print(a, "{s}{s}=\"{s}\"", .{ at.name, spaceLetter(at.space), at.value[0..at.length] });
            }
            try out.append(a, '>');
            if (node.content) |content| {
                try out.append(a, '#');
                var c = content.first;
                while (c) |n| : (c = n.next) try dump(out, n);
            }
            var child = node.first;
            while (child) |n| : (child = n.next) try dump(out, n);
            try out.appendSlice(a, "</>");
        },
        tree.TEXT => if (node.flags & sdk_html.HTMLNF_CDATA != 0) try out.print(a, "[{s}]", .{node.text.?[0..node.length]}) else try out.appendSlice(a, node.text.?[0..node.length]),
        tree.COMMENT => try out.print(a, "<!--{s}-->", .{node.text.?[0..node.length]}),
        tree.PI => try out.print(a, "<?{s} {s}?>", .{ tree.nameOf(node), node.text.?[0..node.length] }),
        tree.DOCTYPE => {
            try out.print(a, "<!DOCTYPE {s}", .{tree.nameOf(node)});
            if (node.text) |t| try out.print(a, " \"{s}\"", .{t[0..node.length]});
            if (node.system_id) |s| try out.print(a, " \"{s}\"", .{s});
            try out.append(a, '>');
        },
        else => {},
    }
}

fn readXml(text: []const u8, context: ?*const Node) !*Doc {
    const doc = Doc.create(memory_mod.test_memory, if (context != null) tree.FRAGMENT else tree.DOCUMENT) orelse return error.OutOfMemory;
    errdefer doc.destroy();
    try parse(doc, memory_mod.test_memory, text, .{ .context = context });
    return doc;
}

fn expectXml(text: []const u8, expected: []const u8) !void {
    const doc = try readXml(text, null);
    defer doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    var child = doc.public.node.first;
    while (child) |n| : (child = n.next) try dump(&out, n);
    if (doc.public.xml_error != sdk_html.HTMLXE_OK) try out.print(testing.allocator, " !{d}@{d}:{d}", .{ doc.public.xml_error, doc.public.error_line, doc.public.error_column });
    try testing.expectEqualStrings(expected, out.items);
}

test "XHTML read into the tree" {
    try expectXml(
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<?xml-stylesheet href="a.css" type="text/css"?>
        \\<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">
        \\<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en"><head><title>A&amp;B&nbsp;&#x263A;&#65;</title></head>
        \\<body><p class='x'>One<br/>two<!-- c --><![CDATA[<raw>&]]></p>
        \\<svg xmlns="http://www.w3.org/2000/svg" xmlns:xl="http://www.w3.org/1999/xlink"><a xl:href="#t">t</a></svg>
        \\<P>not p</P><template><p>in</p></template></body></html>
        \\<!-- after -->
    ,
        "<?xml-stylesheet href=\"a.css\" type=\"text/css\"?><!DOCTYPE html \"-//W3C//DTD XHTML 1.0 Strict//EN\" \"http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd\">" ++
            "<html{h} xmlns{n}=\"http://www.w3.org/1999/xhtml\" xml:lang{x}=\"en\"><head{h}><title{h}>A&B\u{A0}\u{263A}A</></>\n" ++
            "<body{h}><p{h} class=\"x\">One<br{h}></>two<!-- c -->[<raw>&]</>\n" ++
            "<svg{s} xmlns{n}=\"http://www.w3.org/2000/svg\" xmlns:xl{n}=\"http://www.w3.org/1999/xlink\"><a{s} xl:href{l}=\"#t\">t</></>\n" ++
            "<P{h}>not p</><template{h}>#<p{h}>in</></></></><!-- after -->",
    );
}

test "the internal subset: entities, parameter entities, defaults" {
    try expectXml(
        \\<!DOCTYPE r [
        \\  <!ENTITY e "<b>&f;</b>">
        \\  <!ENTITY f "x&#38;#60;y">
        \\  <!ENTITY % decls "<!ENTITY g 'from a parameter entity'>">
        \\  %decls;
        \\  <!ENTITY ext SYSTEM "ext.xml">
        \\  <!ELEMENT r (#PCDATA|b)*>
        \\  <!ATTLIST r kind (a|b) "a" t NMTOKENS #IMPLIED href CDATA " # ">
        \\  <!ENTITY e "a second declaration counts for nothing">
        \\]>
        \\<r t="  one   two ">&e;|&g;|&ext;|<b a="&f;
        \\z"/></r>
    ,
        "<!DOCTYPE r><r t=\"one two\" kind=\"a\" href=\" # \"><b>x<y</>|from a parameter entity||<b a=\"x<y z\"></></>",
    );
}

test "XML that is not well-formed stops where it breaks" {
    try expectXml("<a><b></a>", "<a><b></></> !2@1:7");
    try expectXml("<a>&nbsp;</a>", "<a></> !4@1:4");
    try expectXml("<a><p:b/></a>", "<a></> !5@1:4");
    try expectXml("<a x='1' x='2'/>", " !6@1:10");
    try expectXml("<a xmlns:p='urn:p' xmlns:q='urn:p' p:x='1' q:x='2'/>", " !6@1:1");
    try expectXml("<a/><b/>", "<a></> !7@1:5");
    try expectXml("<!-- nothing -->", "<!-- nothing --> !7@1:17");
    try expectXml("<a>text", "<a>text</> !3@1:8");
    try expectXml("<a>]]></a>", "<a></> !1@1:4");
    try expectXml("<a><!-- -- --></a>", "<a></> !1@1:9");
    try expectXml("<a>\n  <b>\x01</b></a>", "<a>\n  <b></></> !1@2:6");
    try expectXml("text<a/>", " !1@1:1");
    try expectXml("<a><?xml version='1.0'?></a>", "<a></> !1@1:4");
    try expectXml("<!DOCTYPE a [<!ENTITY e '<b>'>]><a>&e;</a>", "<!DOCTYPE a><a><b></></> !1@1:36");
    try expectXml("<!DOCTYPE a [<!ENTITY e '&e;'>]><a>&e;</a>", "<!DOCTYPE a><a></> !4@1:36");
    // A character reference in an entity's value is read when it is
    // declared: its `<` is markup where the entity is used.
    try expectXml("<!DOCTYPE a [<!ENTITY e 'x&#60;y'>]><a>&e;</a>", "<!DOCTYPE a><a>x</> !1@1:40");
}

test "a billion laughs stops early" {
    var page: std.ArrayList(u8) = .empty;
    defer page.deinit(testing.allocator);
    try page.appendSlice(testing.allocator, "<!DOCTYPE l [<!ENTITY l0 'ha'>");
    for (1..12) |i| {
        try page.print(testing.allocator, "<!ENTITY l{d} '", .{i});
        for (0..10) |_| try page.print(testing.allocator, "&l{d};", .{i - 1});
        try page.appendSlice(testing.allocator, "'>");
    }
    try page.appendSlice(testing.allocator, "]><l>&l11;</l>");
    const doc = try readXml(page.items, null);
    defer doc.destroy();
    try testing.expectEqual(sdk_html.HTMLXE_ENTITY, doc.public.xml_error);
}

test "a fragment read in its element, with the prefixes in scope there" {
    const parse_mod = @import("parse.zig");
    const page = try parse_mod.parse(memory_mod.test_memory, "<svg xmlns:xlink=\"http://www.w3.org/1999/xlink\"><g id=c></g></svg>", .{});
    defer page.doc.destroy();
    const context = tree.findId(page.doc.public.node, "c").?;
    const doc = try readXml("<rect/>text<a xlink:href=\"#t\" xmlns=\"http://www.w3.org/1999/xhtml\">t</a>", context);
    defer doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    var child = doc.public.node.first;
    while (child) |n| : (child = n.next) try dump(&out, n);
    try testing.expectEqualStrings("<rect{s}></>text<a{h} xlink:href{l}=\"#t\" xmlns{n}=\"http://www.w3.org/1999/xhtml\">t</>", out.items);
    try testing.expectEqual(sdk_html.HTMLXE_OK, doc.public.xml_error);
}

test "a select's chosen option shown in its selectedcontent, as in HTML" {
    try expectXml("<select xmlns=\"http://www.w3.org/1999/xhtml\"><button><selectedcontent/></button><option>A</option><option selected=\"\">B<b>!</b></option></select>",
        "<select{h} xmlns{n}=\"http://www.w3.org/1999/xhtml\"><button{h}><selectedcontent{h}>B<b{h}>!</></></><option{h}>A</><option{h} selected=\"\">B<b{h}>!</></></>");
}
