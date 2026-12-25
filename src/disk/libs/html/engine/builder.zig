// SPDX-License-Identifier: MIT
//! The HTML standard's tree construction (§13.2.6) with scripting off:
//! its insertion modes, the stack of open elements, the list of active
//! formatting elements and the adoption agency, foster parenting in
//! tables, foreign content, templates - a `<template shadowrootmode>`
//! made its parent's shadow root, a `<template for>` patching the part
//! of the page its markers mark -, a select's `<selectedcontent>` given
//! its option's copy, quirks mode from the doctype, and the fragment
//! case. Written as the standard has it today (2026), without its
//! sanitizer and its scripts.
//!
//! The builder is the tokenizer's sink: each token goes through the
//! dispatcher to the insertion mode or to the rules for foreign content.
//! Text gathers as the standard's pending text and becomes a node, or
//! joins the one before, when anything else is inserted.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const tokenizer_mod = @import("tokenizer.zig");
const encoding_mod = @import("encoding.zig");
const pseudo = @import("pseudo.zig");
const selects_mod = @import("selects.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;
const Attribute = tree.Attribute;
const Doc = tree.Doc;
const Tag = tree.Tag;
const Token = tokenizer_mod.Token;
const TagToken = tokenizer_mod.TagToken;
const Attr = tokenizer_mod.Attr;
const isHtml = tree.isHtml;

pub const Tokenizer = tokenizer_mod.Tokenizer(Builder);

pub const Error = error{
    OutOfMemory,
    /// A `<meta>` named another encoding while the one read in was
    /// tentative: the page is read again in it (`change_to`).
    ChangeEncoding,
};

pub const Options = struct {
    /// The element a fragment is read inside; null for a document.
    context: ?*const Node = null,
    /// The quirks mode of the context's document (`HTMLQ_*`).
    context_quirks: u32 = sdk_html.HTMLQ_NONE,
    /// Whether `<template shadowrootmode>` makes a shadow root.
    allow_shadow_roots: bool = true,
    /// An iframe `srcdoc` document: never in quirks mode.
    srcdoc: bool = false,
    /// The encoding the text was decoded from, and how sure that is.
    encoding: encoding_mod.Encoding = .utf_8,
    confidence: encoding_mod.Confidence = .certain,
};

const Mode = enum {
    initial,
    before_html,
    before_head,
    in_head,
    in_head_noscript,
    after_head,
    in_body,
    text,
    in_table,
    in_table_text,
    in_caption,
    in_column_group,
    in_table_body,
    in_row,
    in_cell,
    in_template,
    after_body,
    in_frameset,
    after_frameset,
    after_after_body,
    after_after_frameset,
};

const Location = struct { parent: *Node, before: ?*Node = null };

/// A `<template for>` whose content patches a part of the page: where
/// its nodes go, between which markers.
const Patch = struct { template: *Node, target: *Node, start: *Node, end: ?*Node };

const ScopeKind = enum { default, list_item, button, table };

fn tagSet(comptime tags: []const Tag) [@typeInfo(Tag).@"enum".fields.len]bool {
    var set = [_]bool{false} ** @typeInfo(Tag).@"enum".fields.len;
    for (tags) |t| set[@intFromEnum(t)] = true;
    return set;
}

const special_tags = tagSet(&.{
    .address,    .applet,   .area,   .article, .aside,     .base,     .basefont, .bgsound,
    .blockquote, .body,     .br,     .button,  .caption,   .center,   .col,      .colgroup,
    .dd,         .details,  .dir,    .div,     .dl,        .dt,       .embed,    .fieldset,
    .figcaption, .figure,   .footer, .form,    .frame,     .frameset, .h1,       .h2,
    .h3,         .h4,       .h5,     .h6,      .head,      .header,   .hgroup,   .hr,
    .html,       .iframe,   .img,    .input,   .keygen,    .li,       .link,     .listing,
    .main,       .marquee,  .menu,   .meta,    .nav,       .noembed,  .noframes, .noscript,
    .object,     .ol,       .p,      .param,   .plaintext, .pre,      .script,   .search,
    .section,    .select,   .source, .style,   .summary,   .table,    .tbody,    .td,
    .template,   .textarea, .tfoot,  .th,      .thead,     .title,    .tr,       .track,
    .ul,         .wbr,      .xmp,
});

const default_scope_tags = tagSet(&.{ .applet, .caption, .html, .table, .td, .th, .marquee, .object, .select, .template });
const implied_end_tags = tagSet(&.{ .dd, .dt, .li, .optgroup, .option, .p, .rb, .rp, .rt, .rtc });
const thorough_end_tags = tagSet(&.{ .caption, .colgroup, .dd, .dt, .li, .optgroup, .option, .p, .rb, .rp, .rt, .rtc, .tbody, .td, .tfoot, .th, .thead, .tr });

inline fn inSet(set: anytype, tag: Tag) bool {
    return set[@intFromEnum(tag)];
}

fn isSpace(c: u8) bool {
    return c == '\t' or c == '\n' or c == 0x0C or c == '\r' or c == ' ';
}

fn allSpace(s: []const u8) bool {
    for (s) |c| if (!isSpace(c)) return false;
    return true;
}

/// How many bytes of `s` are blanks before anything else.
fn leadingSpace(s: []const u8) usize {
    var i: usize = 0;
    while (i < s.len and isSpace(s[i])) i += 1;
    return i;
}

fn attrOf(t: TagToken, name: []const u8) ?[]const u8 {
    for (t.attrs) |a| if (mem.eql(u8, a.name, name)) return a.value;
    return null;
}

fn isMathml(node: *const Node, name: []const u8) bool {
    return tree.isNamed(node, tree.NS_MATHML, name);
}

fn isSvg(node: *const Node, name: []const u8) bool {
    return tree.isNamed(node, tree.NS_SVG, name);
}

fn isMathmlTextIntegrationPoint(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_MATHML) return false;
    const n = tree.nameOf(node);
    return mem.eql(u8, n, "mi") or mem.eql(u8, n, "mo") or mem.eql(u8, n, "mn") or mem.eql(u8, n, "ms") or mem.eql(u8, n, "mtext");
}

fn isHtmlIntegrationPoint(node: *const Node) bool {
    if (isMathml(node, "annotation-xml")) {
        const enc = tree.attributeValue(node, "encoding") orelse return false;
        return std.ascii.eqlIgnoreCase(enc, "text/html") or std.ascii.eqlIgnoreCase(enc, "application/xhtml+xml");
    }
    return isSvg(node, "foreignObject") or isSvg(node, "desc") or isSvg(node, "title");
}

fn isSpecial(node: *const Node) bool {
    if (node.kind != tree.ELEMENT) return false;
    if (node.space == tree.NS_HTML) return inSet(special_tags, @enumFromInt(node.tag));
    if (node.space == tree.NS_MATHML) return isMathmlTextIntegrationPoint(node) or isMathml(node, "annotation-xml");
    if (node.space == tree.NS_SVG) return isSvg(node, "foreignObject") or isSvg(node, "desc") or isSvg(node, "title");
    return false;
}

fn isScopeBoundary(node: *const Node, kind: ScopeKind) bool {
    if (node.space == tree.NS_HTML) {
        const tag: Tag = @enumFromInt(node.tag);
        return switch (kind) {
            .table => tag == .html or tag == .table or tag == .template,
            .default => inSet(default_scope_tags, tag),
            .list_item => inSet(default_scope_tags, tag) or tag == .ol or tag == .ul,
            .button => inSet(default_scope_tags, tag) or tag == .button,
        };
    }
    if (kind == .table) return false;
    if (node.space == tree.NS_MATHML) return isMathmlTextIntegrationPoint(node) or isMathml(node, "annotation-xml");
    if (node.space == tree.NS_SVG) return isSvg(node, "foreignObject") or isSvg(node, "desc") or isSvg(node, "title");
    return false;
}

// --- names the standard adjusts ------------------------------------------------

const svg_attributes = std.StaticStringMap([]const u8).initComptime(.{
    .{ "attributename", "attributeName" },             .{ "attributetype", "attributeType" },
    .{ "basefrequency", "baseFrequency" },             .{ "baseprofile", "baseProfile" },
    .{ "calcmode", "calcMode" },                       .{ "clippathunits", "clipPathUnits" },
    .{ "diffuseconstant", "diffuseConstant" },         .{ "edgemode", "edgeMode" },
    .{ "filterunits", "filterUnits" },                 .{ "glyphref", "glyphRef" },
    .{ "gradienttransform", "gradientTransform" },     .{ "gradientunits", "gradientUnits" },
    .{ "kernelmatrix", "kernelMatrix" },               .{ "kernelunitlength", "kernelUnitLength" },
    .{ "keypoints", "keyPoints" },                     .{ "keysplines", "keySplines" },
    .{ "keytimes", "keyTimes" },                       .{ "lengthadjust", "lengthAdjust" },
    .{ "limitingconeangle", "limitingConeAngle" },     .{ "markerheight", "markerHeight" },
    .{ "markerunits", "markerUnits" },                 .{ "markerwidth", "markerWidth" },
    .{ "maskcontentunits", "maskContentUnits" },       .{ "maskunits", "maskUnits" },
    .{ "numoctaves", "numOctaves" },                   .{ "pathlength", "pathLength" },
    .{ "patterncontentunits", "patternContentUnits" }, .{ "patterntransform", "patternTransform" },
    .{ "patternunits", "patternUnits" },               .{ "pointsatx", "pointsAtX" },
    .{ "pointsaty", "pointsAtY" },                     .{ "pointsatz", "pointsAtZ" },
    .{ "preservealpha", "preserveAlpha" },             .{ "preserveaspectratio", "preserveAspectRatio" },
    .{ "primitiveunits", "primitiveUnits" },           .{ "refx", "refX" },
    .{ "refy", "refY" },                               .{ "repeatcount", "repeatCount" },
    .{ "repeatdur", "repeatDur" },                     .{ "requiredextensions", "requiredExtensions" },
    .{ "requiredfeatures", "requiredFeatures" },       .{ "specularconstant", "specularConstant" },
    .{ "specularexponent", "specularExponent" },       .{ "spreadmethod", "spreadMethod" },
    .{ "startoffset", "startOffset" },                 .{ "stddeviation", "stdDeviation" },
    .{ "stitchtiles", "stitchTiles" },                 .{ "surfacescale", "surfaceScale" },
    .{ "systemlanguage", "systemLanguage" },           .{ "tablevalues", "tableValues" },
    .{ "targetx", "targetX" },                         .{ "targety", "targetY" },
    .{ "textlength", "textLength" },                   .{ "viewbox", "viewBox" },
    .{ "viewtarget", "viewTarget" },                   .{ "xchannelselector", "xChannelSelector" },
    .{ "ychannelselector", "yChannelSelector" },       .{ "zoomandpan", "zoomAndPan" },
});

const svg_tags = std.StaticStringMap([]const u8).initComptime(.{
    .{ "altglyph", "altGlyph" },                     .{ "altglyphdef", "altGlyphDef" },
    .{ "altglyphitem", "altGlyphItem" },             .{ "animatecolor", "animateColor" },
    .{ "animatemotion", "animateMotion" },           .{ "animatetransform", "animateTransform" },
    .{ "clippath", "clipPath" },                     .{ "feblend", "feBlend" },
    .{ "fecolormatrix", "feColorMatrix" },           .{ "fecomponenttransfer", "feComponentTransfer" },
    .{ "fecomposite", "feComposite" },               .{ "feconvolvematrix", "feConvolveMatrix" },
    .{ "fediffuselighting", "feDiffuseLighting" },   .{ "fedisplacementmap", "feDisplacementMap" },
    .{ "fedistantlight", "feDistantLight" },         .{ "fedropshadow", "feDropShadow" },
    .{ "feflood", "feFlood" },                       .{ "fefunca", "feFuncA" },
    .{ "fefuncb", "feFuncB" },                       .{ "fefuncg", "feFuncG" },
    .{ "fefuncr", "feFuncR" },                       .{ "fegaussianblur", "feGaussianBlur" },
    .{ "feimage", "feImage" },                       .{ "femerge", "feMerge" },
    .{ "femergenode", "feMergeNode" },               .{ "femorphology", "feMorphology" },
    .{ "feoffset", "feOffset" },                     .{ "fepointlight", "fePointLight" },
    .{ "fespecularlighting", "feSpecularLighting" }, .{ "fespotlight", "feSpotLight" },
    .{ "fetile", "feTile" },                         .{ "feturbulence", "feTurbulence" },
    .{ "foreignobject", "foreignObject" },           .{ "glyphref", "glyphRef" },
    .{ "lineargradient", "linearGradient" },         .{ "radialgradient", "radialGradient" },
    .{ "textpath", "textPath" },
});

/// The attributes of foreign elements the standard puts in a namespace:
/// their prefix, local name and namespace.
const ForeignAttr = struct { prefix: ?[:0]const u8, local: [:0]const u8, space: u32 };
const foreign_attributes = std.StaticStringMap(ForeignAttr).initComptime(.{
    .{ "xlink:actuate", ForeignAttr{ .prefix = "xlink", .local = "actuate", .space = tree.NS_XLINK } },
    .{ "xlink:arcrole", ForeignAttr{ .prefix = "xlink", .local = "arcrole", .space = tree.NS_XLINK } },
    .{ "xlink:href", ForeignAttr{ .prefix = "xlink", .local = "href", .space = tree.NS_XLINK } },
    .{ "xlink:role", ForeignAttr{ .prefix = "xlink", .local = "role", .space = tree.NS_XLINK } },
    .{ "xlink:show", ForeignAttr{ .prefix = "xlink", .local = "show", .space = tree.NS_XLINK } },
    .{ "xlink:title", ForeignAttr{ .prefix = "xlink", .local = "title", .space = tree.NS_XLINK } },
    .{ "xlink:type", ForeignAttr{ .prefix = "xlink", .local = "type", .space = tree.NS_XLINK } },
    .{ "xml:lang", ForeignAttr{ .prefix = "xml", .local = "lang", .space = tree.NS_XML } },
    .{ "xml:space", ForeignAttr{ .prefix = "xml", .local = "space", .space = tree.NS_XML } },
    .{ "xmlns", ForeignAttr{ .prefix = null, .local = "xmlns", .space = tree.NS_XMLNS } },
    .{ "xmlns:xlink", ForeignAttr{ .prefix = "xmlns", .local = "xlink", .space = tree.NS_XMLNS } },
});

/// The tags that leave foreign content for HTML's.
const breakout_tags = tagSet(&.{
    .b,     .big,   .blockquote, .body,   .br,   .center, .code,  .dd, .div,  .dl,   .dt,
    .em,    .embed, .h1,         .h2,     .h3,   .h4,     .h5,    .h6, .head, .hr,   .i,
    .img,   .li,    .listing,    .menu,   .meta, .nobr,   .ol,    .p,  .pre,  .ruby, .s,
    .small, .span,  .strong,     .strike, .sub,  .sup,    .table, .tt, .u,    .ul,   .@"var",
});

/// The public identifiers whose start sets quirks mode.
const quirks_prefixes = [_][]const u8{
    "+//silmaril//dtd html pro v0r11 19970101//",                            "-//as//dtd html 3.0 aswedit + extensions//",
    "-//advasoft ltd//dtd html 3.0 aswedit + extensions//",                  "-//ietf//dtd html 2.0 level 1//",
    "-//ietf//dtd html 2.0 level 2//",                                       "-//ietf//dtd html 2.0 strict level 1//",
    "-//ietf//dtd html 2.0 strict level 2//",                                "-//ietf//dtd html 2.0 strict//",
    "-//ietf//dtd html 2.0//",                                               "-//ietf//dtd html 2.1e//",
    "-//ietf//dtd html 3.0//",                                               "-//ietf//dtd html 3.2 final//",
    "-//ietf//dtd html 3.2//",                                               "-//ietf//dtd html 3//",
    "-//ietf//dtd html level 0//",                                           "-//ietf//dtd html level 1//",
    "-//ietf//dtd html level 2//",                                           "-//ietf//dtd html level 3//",
    "-//ietf//dtd html strict level 0//",                                    "-//ietf//dtd html strict level 1//",
    "-//ietf//dtd html strict level 2//",                                    "-//ietf//dtd html strict level 3//",
    "-//ietf//dtd html strict//",                                            "-//ietf//dtd html//",
    "-//metrius//dtd metrius presentational//",                              "-//microsoft//dtd internet explorer 2.0 html strict//",
    "-//microsoft//dtd internet explorer 2.0 html//",                        "-//microsoft//dtd internet explorer 2.0 tables//",
    "-//microsoft//dtd internet explorer 3.0 html strict//",                 "-//microsoft//dtd internet explorer 3.0 html//",
    "-//microsoft//dtd internet explorer 3.0 tables//",                      "-//netscape comm. corp.//dtd html//",
    "-//netscape comm. corp.//dtd strict html//",                            "-//o'reilly and associates//dtd html 2.0//",
    "-//o'reilly and associates//dtd html extended 1.0//",                   "-//o'reilly and associates//dtd html extended relaxed 1.0//",
    "-//sq//dtd html 2.0 hotmetal + extensions//",                           "-//softquad software//dtd hotmetal pro 6.0::19990601::extensions to html 4.0//",
    "-//softquad//dtd hotmetal pro 4.0::19971010::extensions to html 4.0//", "-//spyglass//dtd html 2.0 extended//",
    "-//sun microsystems corp.//dtd hotjava html//",                         "-//sun microsystems corp.//dtd hotjava strict html//",
    "-//w3c//dtd html 3 1995-03-24//",                                       "-//w3c//dtd html 3.2 draft//",
    "-//w3c//dtd html 3.2 final//",                                          "-//w3c//dtd html 3.2//",
    "-//w3c//dtd html 3.2s draft//",                                         "-//w3c//dtd html 4.0 frameset//",
    "-//w3c//dtd html 4.0 transitional//",                                   "-//w3c//dtd html experimental 19960712//",
    "-//w3c//dtd html experimental 970421//",                                "-//w3c//dtd w3 html//",
    "-//w3o//dtd w3 html 3.0//",                                             "-//webtechs//dtd mozilla html 2.0//",
    "-//webtechs//dtd mozilla html//",
};

fn startsWithIgnoreCase(s: []const u8, prefix: []const u8) bool {
    return s.len >= prefix.len and std.ascii.eqlIgnoreCase(s[0..prefix.len], prefix);
}

/// The quirks mode a doctype sets (§13.2.6.4.1).
fn quirksOf(d: tokenizer_mod.Doctype) u32 {
    const public = d.public_id orelse "";
    const system_missing_or_empty = d.system_id == null or d.system_id.?.len == 0;
    if (d.force_quirks) return sdk_html.HTMLQ_QUIRKS;
    if (d.name == null or !mem.eql(u8, d.name.?, "html")) return sdk_html.HTMLQ_QUIRKS;
    if (std.ascii.eqlIgnoreCase(public, "-//W3O//DTD W3 HTML Strict 3.0//EN//") or
        std.ascii.eqlIgnoreCase(public, "-/W3C/DTD HTML 4.0 Transitional/EN") or
        std.ascii.eqlIgnoreCase(public, "HTML")) return sdk_html.HTMLQ_QUIRKS;
    if (d.system_id) |s| {
        if (std.ascii.eqlIgnoreCase(s, "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd")) return sdk_html.HTMLQ_QUIRKS;
    }
    for (quirks_prefixes) |p| if (startsWithIgnoreCase(public, p)) return sdk_html.HTMLQ_QUIRKS;
    const html401 = startsWithIgnoreCase(public, "-//W3C//DTD HTML 4.01 Frameset//") or startsWithIgnoreCase(public, "-//W3C//DTD HTML 4.01 Transitional//");
    if (system_missing_or_empty and html401) return sdk_html.HTMLQ_QUIRKS;
    if (startsWithIgnoreCase(public, "-//W3C//DTD XHTML 1.0 Frameset//") or startsWithIgnoreCase(public, "-//W3C//DTD XHTML 1.0 Transitional//")) return sdk_html.HTMLQ_LIMITED;
    if (!system_missing_or_empty and html401) return sdk_html.HTMLQ_LIMITED;
    return sdk_html.HTMLQ_NONE;
}

/// The names a shadow root may be attached to, besides a custom
/// element's.
const shadow_host_tags = tagSet(&.{ .article, .aside, .blockquote, .body, .div, .footer, .h1, .h2, .h3, .h4, .h5, .h6, .header, .main, .nav, .p, .section, .span });

fn isValidCustomElementName(name: []const u8) bool {
    if (name.len == 0 or name[0] < 'a' or name[0] > 'z') return false;
    if (mem.indexOfScalar(u8, name, '-') == null) return false;
    for (name) |c| if (c >= 'A' and c <= 'Z') return false;
    const reserved = [_][]const u8{ "annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph" };
    for (reserved) |r| if (mem.eql(u8, r, name)) return false;
    return true;
}

// --- the builder -----------------------------------------------------------------

pub const Builder = struct {
    doc: *Doc,
    memory: Memory,
    options: Options,
    tokenizer: *Tokenizer = undefined,

    mode: Mode = .initial,
    original_mode: Mode = .initial,
    template_modes: List(Mode) = .{},
    stack: List(*Node) = .{},
    /// The list of active formatting elements; null is a marker.
    active: List(?*Node) = .{},
    head: ?*Node = null,
    form: ?*Node = null,
    frameset_ok: bool = true,
    foster: bool = false,
    /// An LF that begins the next token is dropped: after `<pre>`,
    /// `<listing>` and `<textarea>`.
    skip_newline: bool = false,
    /// The characters "in table text" gathers.
    table_text: List(u8) = .{},
    /// The pending text, and where it goes.
    pending: List(u8) = .{},
    pending_at: ?Location = null,
    /// The fragment case: the root `html` element, whose insertions go
    /// to `fragment`, the node that holds what is read.
    root: ?*Node = null,
    fragment: ?*Node = null,
    patches: List(Patch) = .{},
    /// The options, selects and `<selectedcontent>`s made, and what the
    /// standard keeps on them.
    selects: selects_mod.Selects,
    quirks: u32 = sdk_html.HTMLQ_NONE,
    stopped: bool = false,
    confidence: encoding_mod.Confidence,
    /// The encoding a `<meta>` asks for, once it does.
    change_to: ?encoding_mod.Encoding = null,

    pub fn init(doc: *Doc, memory: Memory, options: Options) Builder {
        return .{ .doc = doc, .memory = memory, .options = options, .confidence = options.confidence, .selects = .{ .doc = doc, .memory = memory } };
    }

    pub fn deinit(b: *Builder) void {
        const m = b.memory;
        b.template_modes.deinit(m);
        b.stack.deinit(m);
        b.active.deinit(m);
        b.table_text.deinit(m);
        b.pending.deinit(m);
        b.patches.deinit(m);
        b.selects.deinit();
    }

    // --- the sink's side --------------------------------------------------------

    /// Whether the adjusted current node is in a namespace other than
    /// HTML's: a `<![CDATA[` is then a CDATA section.
    pub fn inForeignContent(b: *Builder) bool {
        const node = b.adjustedCurrent() orelse return false;
        return node.space != tree.NS_HTML;
    }

    pub fn token(b: *Builder, t: Token) Error!void {
        if (b.stopped) return;
        if (b.selects.out_of_memory) return error.OutOfMemory;
        var tok = t;
        if (b.skip_newline) {
            b.skip_newline = false;
            if (tok == .chars and tok.chars.len > 0 and tok.chars[0] == '\n') {
                if (tok.chars.len == 1) return;
                tok = .{ .chars = tok.chars[1..] };
            }
        }
        if (tok != .chars) try b.flushText();
        try b.dispatch(tok);
    }

    // --- the parser's state ---------------------------------------------------------

    fn current(b: *Builder) *Node {
        return b.stack.room[b.stack.len - 1];
    }

    fn adjustedCurrent(b: *Builder) ?*const Node {
        if (b.stack.len == 0) return null;
        if (b.options.context) |c| {
            if (b.stack.len == 1) return c;
        }
        return b.current();
    }

    fn inStack(b: *Builder, node: *const Node) ?usize {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            if (b.stack.room[i] == node) return i;
        }
        return null;
    }

    fn hasTemplateInStack(b: *Builder) bool {
        for (b.stack.items()) |n| if (isHtml(n, .template)) return true;
        return false;
    }

    /// Whether the parser is parsing template contents: a template is
    /// open, or the fragment is read in one. The form element pointer
    /// is left alone there.
    fn parsingTemplateContents(b: *Builder) bool {
        if (b.options.context) |c| if (isHtml(c, .template)) return true;
        return b.hasTemplateInStack();
    }

    fn hasInScope(b: *Builder, tag: Tag, kind: ScopeKind) bool {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            const n = b.stack.room[i];
            if (isHtml(n, tag)) return true;
            if (isScopeBoundary(n, kind)) return false;
        }
        return false;
    }

    fn hasAnyInScope(b: *Builder, tags: []const Tag, kind: ScopeKind) bool {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            const n = b.stack.room[i];
            for (tags) |tag| if (isHtml(n, tag)) return true;
            if (isScopeBoundary(n, kind)) return false;
        }
        return false;
    }

    fn hasNodeInScope(b: *Builder, node: *const Node, kind: ScopeKind) bool {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            const n = b.stack.room[i];
            if (n == node) return true;
            if (isScopeBoundary(n, kind)) return false;
        }
        return false;
    }

    // --- popping, and what an element's end sets off ------------------------------

    fn pop(b: *Builder) void {
        const node = b.stack.pop().?;
        b.finished(node);
    }

    fn popUntilTag(b: *Builder, tag: Tag) void {
        while (b.stack.len > 0) {
            const node = b.stack.pop().?;
            b.finished(node);
            if (isHtml(node, tag)) return;
        }
    }

    fn popUntilAny(b: *Builder, tags: []const Tag) void {
        while (b.stack.len > 0) {
            const node = b.stack.pop().?;
            b.finished(node);
            for (tags) |tag| if (isHtml(node, tag)) return;
        }
    }

    fn popUntilNode(b: *Builder, target: *const Node) void {
        while (b.stack.len > 0) {
            const node = b.stack.pop().?;
            b.finished(node);
            if (node == target) return;
        }
    }

    fn removeFromStack(b: *Builder, node: *const Node) void {
        const index = b.inStack(node) orelse return;
        b.stack.orderedRemove(index);
        b.finished(@constCast(node));
    }

    /// Finish parsing the children of an element: the option children
    /// parsed steps, a selected option copied into its select's
    /// `<selectedcontent>`s.
    fn finished(b: *Builder, node: *Node) void {
        b.selects.finished(node);
    }

    fn generateImpliedEndTags(b: *Builder, except: ?Tag) void {
        while (b.stack.len > 0) {
            const n = b.current();
            if (n.space != tree.NS_HTML) return;
            const tag: Tag = @enumFromInt(n.tag);
            if (!inSet(implied_end_tags, tag) or tag == except) return;
            b.pop();
        }
    }

    fn generateAllImpliedEndTags(b: *Builder) void {
        while (b.stack.len > 0) {
            const n = b.current();
            if (n.space != tree.NS_HTML or !inSet(thorough_end_tags, @enumFromInt(n.tag))) return;
            b.pop();
        }
    }

    fn closeP(b: *Builder) void {
        b.generateImpliedEndTags(.p);
        b.popUntilTag(.p);
    }

    fn closePInButtonScope(b: *Builder) void {
        if (b.hasInScope(.p, .button)) b.closeP();
    }

    // --- where nodes go ----------------------------------------------------------------

    fn patchOf(b: *Builder, template: *const Node) ?*Patch {
        for (b.patches.items()) |*p| if (p.template == template) return p;
        return null;
    }

    /// The appropriate place for inserting a node: foster parenting in a
    /// table, a template's content or the part of the page it patches.
    fn appropriatePlace(b: *Builder, override: ?*Node) Location {
        var target = override orelse b.current();
        var before: ?*Node = null;
        if (b.foster and target.space == tree.NS_HTML and switch (tree.tagIn(target)) {
            .table, .tbody, .tfoot, .thead, .tr => true,
            else => false,
        }) {
            var i = b.stack.len;
            const last: ?usize = while (i > 0) {
                i -= 1;
                const n = b.stack.room[i];
                if (isHtml(n, .template) or isHtml(n, .table)) break i;
            } else null;
            const index = last orelse return .{ .parent = b.stack.room[0] };
            const found = b.stack.room[index];
            if (isHtml(found, .template)) {
                target = found;
            } else if (found.parent) |p| {
                target = p;
                before = found;
            } else {
                target = b.stack.room[index - 1];
            }
        }
        if (!isHtml(target, .template)) return .{ .parent = target, .before = before };
        const patch = b.patchOf(target) orelse return .{ .parent = target.content.? };
        if (patch.end) |end| {
            if (end.parent == patch.target) return .{ .parent = patch.target, .before = end };
        }
        return .{ .parent = patch.target };
    }

    /// The adjusted insertion location: what goes into the fragment
    /// case's root goes to the fragment.
    fn adjusted(b: *Builder, location: ?Location) Location {
        const l = location orelse b.appropriatePlace(null);
        if (b.root) |root| {
            if (l.parent == root) return .{ .parent = b.fragment.? };
        }
        return l;
    }

    fn hasElementChild(node: *const Node) bool {
        var child = node.first;
        while (child) |c| : (child = c.next) if (c.kind == tree.ELEMENT) return true;
        return false;
    }

    /// An element put where it goes, unless the DOM would refuse it.
    fn insertElementAt(b: *Builder, element: *Node, location: ?Location) Error!void {
        const l = b.adjusted(location);
        if (element.parent != null) return;
        if (isHostIncludingInclusiveAncestor(element, l.parent)) return;
        if (l.parent.kind == tree.DOCUMENT and hasElementChild(l.parent)) return;
        if (l.before) |before| if (before.parent != l.parent) return;
        try b.insertNode(l.parent, element, l.before);
    }

    /// An element made for a token: its attributes adjusted for its
    /// namespace, as the standard adjusts them.
    fn createElement(b: *Builder, t: TagToken, space: u32) Error!*Node {
        var name = t.name;
        if (space == tree.NS_SVG) {
            if (svg_tags.get(name)) |fixed| name = fixed;
        }
        const element = b.doc.newElement(name, space, null) orelse return error.OutOfMemory;
        if (t.attrs.len > 0) try b.setTokenAttributes(element, t, space);
        if (space == tree.NS_HTML) try b.created(element);
        return element;
    }

    fn created(b: *Builder, element: *Node) Error!void {
        try b.selects.created(element);
    }

    /// A token's attributes set on its element: their names adjusted
    /// for the element's namespace.
    fn setTokenAttributes(b: *Builder, element: *Node, t: TagToken, space: u32) Error!void {
        var stack_room: [16]Attribute = undefined;
        var heap: []Attribute = &.{};
        defer if (heap.len > 0) b.memory.free(Attribute, heap);
        const list: []Attribute = if (t.attrs.len <= stack_room.len) stack_room[0..t.attrs.len] else blk: {
            heap = b.memory.alloc(Attribute, t.attrs.len) orelse return error.OutOfMemory;
            break :blk heap;
        };
        for (t.attrs, list) |a, *out| {
            var attr_name: []const u8 = a.name;
            var prefix: ?[:0]const u8 = null;
            var attr_space: u32 = tree.NS_NONE;
            if (space == tree.NS_SVG) {
                if (svg_attributes.get(attr_name)) |fixed| attr_name = fixed;
            } else if (space == tree.NS_MATHML) {
                if (mem.eql(u8, attr_name, "definitionurl")) attr_name = "definitionURL";
            }
            if (space != tree.NS_HTML) {
                if (foreign_attributes.get(a.name)) |f| {
                    attr_name = f.local;
                    prefix = f.prefix;
                    attr_space = f.space;
                }
            }
            const name_z = b.doc.dupeZ(attr_name) orelse return error.OutOfMemory;
            const value_z = b.doc.dupeZ(a.value) orelse return error.OutOfMemory;
            out.* = .{ .name = name_z.ptr, .value = value_z.ptr, .length = @intCast(value_z.len), .space = attr_space, .prefix = if (prefix) |p| p.ptr else null };
        }
        if (!b.doc.setAttributes(element, list)) return error.OutOfMemory;
    }

    /// Insert a foreign element: made, put where it goes, and pushed.
    fn insertForeign(b: *Builder, t: TagToken, space: u32) Error!*Node {
        try b.flushText();
        const element = try b.createElement(t, space);
        try b.insertElementAt(element, null);
        try b.stack.append(b.memory, element);
        return element;
    }

    fn insertHtml(b: *Builder, t: TagToken) Error!*Node {
        return b.insertForeign(t, tree.NS_HTML);
    }

    fn insertHtmlNamed(b: *Builder, name: []const u8) Error!*Node {
        return b.insertHtml(.{ .name = name });
    }

    /// Insert a character: added to the pending text, which is put in
    /// the tree when anything else is.
    fn insertChars(b: *Builder, s: []const u8) Error!void {
        if (s.len == 0) return;
        const l = b.adjusted(null);
        if (b.pending_at) |at| {
            if (at.parent != l.parent or at.before != l.before) try b.flushText();
        }
        if (l.parent.kind == tree.DOCUMENT) return;
        if (l.before) |before| if (before.parent != l.parent) return;
        if (b.pending_at == null) b.pending_at = l;
        try b.pending.appendSlice(b.memory, s);
    }

    fn flushText(b: *Builder) Error!void {
        const at = b.pending_at orelse return;
        b.pending_at = null;
        defer b.pending.clear();
        const data = b.pending.items();
        if (data.len == 0) return;
        const previous = if (at.before) |before| before.prev else at.parent.last;
        if (previous) |p| {
            if (p.kind == tree.TEXT) {
                if (!b.doc.appendText(p, data)) return error.OutOfMemory;
                return;
            }
        }
        const text = b.doc.newText(tree.TEXT, data) orelse return error.OutOfMemory;
        tree.insertBefore(at.parent, text, at.before);
    }

    fn insertComment(b: *Builder, data: []const u8, location: ?Location) Error!void {
        const l = b.adjusted(location);
        if (l.before) |before| if (before.parent != l.parent) return;
        const node = b.doc.newText(tree.COMMENT, data) orelse return error.OutOfMemory;
        tree.insertBefore(l.parent, node, l.before);
    }

    fn insertPi(b: *Builder, pi: tokenizer_mod.Pi, location: ?Location) Error!void {
        const l = b.adjusted(location);
        if (l.before) |before| if (before.parent != l.parent) return;
        const node = b.doc.newPi(pi.target, pi.data) orelse return error.OutOfMemory;
        tree.insertBefore(l.parent, node, l.before);
    }

    fn documentNode(b: *Builder) Location {
        return .{ .parent = b.doc.public.node };
    }

    // --- the list of active formatting elements --------------------------------------

    fn sameAttributes(a: *const Node, c: *const Node) bool {
        const x = tree.attributesOf(a);
        const y = tree.attributesOf(c);
        if (x.len != y.len) return false;
        outer: for (x) |p| {
            for (y) |q| {
                if (p.space == q.space and mem.eql(u8, mem.span(p.name), mem.span(q.name))) {
                    if (!mem.eql(u8, p.value[0..p.length], q.value[0..q.length])) return false;
                    continue :outer;
                }
            }
            return false;
        }
        return true;
    }

    fn pushActive(b: *Builder, element: *Node) Error!void {
        var count: usize = 0;
        var earliest: ?usize = null;
        var i = b.active.len;
        while (i > 0) {
            i -= 1;
            const entry = b.active.room[i] orelse break;
            if (entry.tag == element.tag and entry.space == element.space and mem.eql(u8, tree.nameOf(entry), tree.nameOf(element)) and sameAttributes(entry, element)) {
                count += 1;
                earliest = i;
            }
        }
        if (count >= 3) b.active.orderedRemove(earliest.?);
        try b.active.append(b.memory, element);
    }

    fn inActive(b: *Builder, node: *const Node) ?usize {
        var i = b.active.len;
        while (i > 0) {
            i -= 1;
            if (b.active.room[i] == node) return i;
        }
        return null;
    }

    fn insertMarker(b: *Builder) Error!void {
        try b.active.append(b.memory, null);
    }

    fn clearActiveToMarker(b: *Builder) void {
        while (b.active.pop()) |entry| {
            if (entry == null) return;
        }
    }

    /// An element made again for the token it was made for: its name,
    /// namespace and attributes.
    fn recreate(b: *Builder, element: *const Node) Error!*Node {
        const copy = b.doc.newElement(tree.nameOf(element), element.space, null) orelse return error.OutOfMemory;
        if (!b.doc.setAttributes(copy, tree.attributesOf(element))) return error.OutOfMemory;
        return copy;
    }

    fn reconstructActive(b: *Builder) Error!void {
        if (b.active.len == 0) return;
        const last = b.active.room[b.active.len - 1];
        if (last == null or b.inStack(last.?) != null) return;
        var index = b.active.len - 1;
        // Rewind.
        while (index > 0) {
            const entry = b.active.room[index - 1];
            if (entry == null or b.inStack(entry.?) != null) break;
            index -= 1;
        }
        // Advance and create.
        while (index < b.active.len) : (index += 1) {
            const entry = b.active.room[index].?;
            try b.flushText();
            const element = try b.recreate(entry);
            try b.insertElementAt(element, null);
            try b.stack.append(b.memory, element);
            b.active.room[index] = element;
        }
    }

    /// The adoption agency algorithm, for a formatting element's end tag
    /// (or an `<a>` or `<nobr>` that meets an open one): true where the
    /// token is to be handled as any other end tag.
    fn adoptionAgency(b: *Builder, subject: []const u8) Error!bool {
        const cur = b.current();
        if (cur.space == tree.NS_HTML and mem.eql(u8, tree.nameOf(cur), subject) and b.inActive(cur) == null) {
            b.pop();
            return false;
        }
        var outer: usize = 0;
        while (outer < 8) {
            outer += 1;
            // The formatting element: the last in the list after the last
            // marker named `subject`.
            var fe_index: ?usize = null;
            var i = b.active.len;
            while (i > 0) {
                i -= 1;
                const entry = b.active.room[i] orelse break;
                if (entry.space == tree.NS_HTML and mem.eql(u8, tree.nameOf(entry), subject)) {
                    fe_index = i;
                    break;
                }
            }
            const fe_at = fe_index orelse return true;
            const formatting = b.active.room[fe_at].?;
            const fe_stack = b.inStack(formatting) orelse {
                b.active.orderedRemove(fe_at);
                return false;
            };
            if (!b.hasNodeInScope(formatting, .default)) return false;
            // The furthest block: the topmost special element below it.
            var furthest_index: ?usize = null;
            for (b.stack.items()[fe_stack + 1 ..], fe_stack + 1..) |n, k| {
                if (isSpecial(n)) {
                    furthest_index = k;
                    break;
                }
            }
            const fb_index = furthest_index orelse {
                b.popUntilNode(formatting);
                if (b.inActive(formatting)) |k| b.active.orderedRemove(k);
                return false;
            };
            const furthest = b.stack.room[fb_index];
            const common = b.stack.room[fe_stack - 1];
            var bookmark = fe_at;
            var node_index = fb_index;
            var node: *Node = furthest;
            var last_node: ?*Node = furthest;
            const first_place = b.adjusted(b.appropriatePlace(common));
            if (first_place.before) |before| {
                if (before.parent != first_place.parent) last_node = null;
            }
            var inner: usize = 0;
            var bookmark_moved = false;
            while (true) {
                inner += 1;
                // The element above `node` in the stack, as it was.
                node_index -= 1;
                node = b.stack.room[node_index];
                if (node == formatting) break;
                if (inner > 3) {
                    if (b.inActive(node)) |k| {
                        b.active.orderedRemove(k);
                        if (k < bookmark) bookmark -= 1;
                    }
                }
                const active_at = b.inActive(node) orelse {
                    b.stack.orderedRemove(node_index);
                    b.finished(node);
                    continue;
                };
                const replacement = try b.recreate(node);
                b.active.room[active_at] = replacement;
                b.stack.room[node_index] = replacement;
                b.finished(node);
                node = replacement;
                if (!bookmark_moved) {
                    bookmark = active_at + 1;
                    bookmark_moved = true;
                }
                if (last_node) |l| {
                    try b.removeNode(l);
                    try b.insertNode(node, l, null);
                }
                last_node = node;
            }
            // The last node put at the appropriate place for inserting a
            // node in the common ancestor.
            const place = b.adjusted(b.appropriatePlace(common));
            if (last_node) |l| {
                const fits = if (place.before) |before| before.parent == place.parent else true;
                if (l.parent != null and fits) try b.removeNode(l);
                if (l.parent == null and fits and !isHostIncludingInclusiveAncestor(l, place.parent) and
                    !(place.parent.kind == tree.DOCUMENT and hasElementChild(place.parent)))
                {
                    try b.insertNode(place.parent, l, place.before);
                }
            }
            // A new formatting element takes the furthest block's children
            // and goes into it.
            const fresh = try b.recreate(formatting);
            if (b.inActive(formatting)) |k| {
                b.active.orderedRemove(k);
                if (k < bookmark) bookmark -= 1;
            }
            try b.active.insert(b.memory, @min(bookmark, b.active.len), fresh);
            b.removeFromStack(formatting);
            const fb_now = b.inStack(furthest).?;
            try b.stack.insert(b.memory, fb_now + 1, fresh);
            while (furthest.first) |child| {
                try b.removeNode(child);
                try b.insertNode(fresh, child, null);
            }
            try b.insertNode(furthest, fresh, null);
        }
        return false;
    }

    // --- templates, shadow roots and patches -------------------------------------------

    fn templateStart(b: *Builder, t: TagToken) Error!void {
        try b.insertMarker();
        b.frameset_ok = false;
        b.mode = .in_template;
        try b.template_modes.append(b.memory, .in_template);
        const host = b.current();
        const host_is_root = b.stack.len > 0 and b.stack.room[0] == host;
        try b.flushText();
        const template = try b.createElement(t, tree.NS_HTML);
        const location = b.appropriatePlace(null);
        try b.stack.append(b.memory, template);
        if (attrOf(t, "shadowrootmode")) |mode_value| {
            const closed = std.ascii.eqlIgnoreCase(mode_value, "closed");
            const open = std.ascii.eqlIgnoreCase(mode_value, "open");
            if (open or closed) {
                if (!b.options.allow_shadow_roots or host_is_root or host.shadow != null or !canHostShadow(host)) {
                    return b.insertElementAt(template, location);
                }
                const shadow = b.doc.newNode(tree.FRAGMENT) orelse return error.OutOfMemory;
                if (closed) shadow.flags |= sdk_html.HTMLNF_CLOSED;
                if (attrOf(t, "shadowrootdelegatesfocus") != null) shadow.flags |= sdk_html.HTMLNF_DELEGATES_FOCUS;
                if (attrOf(t, "shadowrootserializable") != null) shadow.flags |= sdk_html.HTMLNF_SERIALIZABLE;
                if (attrOf(t, "shadowrootclonable") != null) shadow.flags |= sdk_html.HTMLNF_CLONABLE;
                if (attrOf(t, "shadowrootslotassignment")) |s| {
                    if (std.ascii.eqlIgnoreCase(s, "manual")) shadow.flags |= sdk_html.HTMLNF_MANUAL_SLOTS;
                }
                shadow.host = host;
                host.shadow = shadow;
                template.content = shadow;
                return;
            }
        }
        if (attrOf(t, "for")) |marker_name| {
            const l = b.adjusted(location);
            if (l.before) |before| if (before.parent != l.parent) return;
            var scope = l.parent;
            if (isHtml(scope, .body) and b.inStack(scope) != null and b.isDocumentBody(scope)) scope = scope.parent.?;
            if (try b.preparePatch(scope, template, marker_name)) return;
        }
        try b.insertElementAt(template, location);
    }

    fn isDocumentBody(b: *Builder, node: *const Node) bool {
        const html = b.doc.public.node.first orelse return false;
        var at = html;
        while (at.kind != tree.ELEMENT) at = at.next orelse return false;
        if (!isHtml(at, .html)) return false;
        var child = at.first;
        while (child) |c| : (child = c.next) {
            if (isHtml(c, .body) or isHtml(c, .frameset)) return c == node;
        }
        return false;
    }

    fn canHostShadow(host: *const Node) bool {
        if (host.space != tree.NS_HTML) return false;
        if (host.tag != 0) return inSet(shadow_host_tags, @enumFromInt(host.tag));
        return isValidCustomElementName(tree.nameOf(host));
    }

    /// Prepare content patching: the markers named `name` under `scope`
    /// found, what is between them taken away; false where there are
    /// none.
    fn preparePatch(b: *Builder, scope: *Node, template: *Node, name: []const u8) Error!bool {
        if (name.len == 0) return false;
        var start: ?*Node = null;
        var end: ?*Node = null;
        var at = scope.first;
        search: while (at) |node| : (at = tree.nextInTree(node, scope)) {
            if (node.kind != tree.PI) continue;
            const attr = pseudo.get(node.text.?[0..node.length], "name") orelse continue;
            if (!attr.eql(name)) continue;
            const target = tree.nameOf(node);
            if (mem.eql(u8, target, "marker")) {
                start = node;
                end = node;
                break :search;
            }
            if (mem.eql(u8, target, "start")) {
                start = node;
                var depth: usize = 0;
                var sibling = node.next;
                while (sibling) |s| : (sibling = s.next) {
                    if (s.kind != tree.PI) continue;
                    if (mem.eql(u8, tree.nameOf(s), "start")) depth += 1;
                    if (mem.eql(u8, tree.nameOf(s), "end")) {
                        if (depth == 0) {
                            end = s;
                            break;
                        }
                        depth -= 1;
                    }
                }
                break :search;
            }
        }
        const s = start orelse return false;
        try b.patches.append(b.memory, .{ .template = template, .target = s.parent.?, .start = s, .end = end });
        if (s == end) return true;
        while (s.next) |n| {
            if (n == end) break;
            try b.removeNode(n);
        }
        return true;
    }

    fn templateEnd(b: *Builder) void {
        if (!b.hasTemplateInStack()) return;
        b.generateAllImpliedEndTags();
        var template: ?*Node = null;
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            if (isHtml(b.stack.room[i], .template)) {
                template = b.stack.room[i];
                break;
            }
        }
        if (b.patchOf(template.?)) |patch| {
            tree.detach(patch.start);
            if (patch.end) |end| tree.detach(end);
            const index = (@intFromPtr(patch) - @intFromPtr(b.patches.room.ptr)) / @sizeOf(Patch);
            b.patches.orderedRemove(index);
        }
        b.popUntilTag(.template);
        b.clearActiveToMarker();
        _ = b.template_modes.pop();
        b.resetInsertionMode();
    }

    // --- putting nodes in and taking them out -----------------------------------------

    /// Whether `a` is `node` or above it, through the hosts of shadow roots
    /// and of template contents.
    fn isHostIncludingInclusiveAncestor(a: *const Node, node: *const Node) bool {
        var at: ?*const Node = node;
        while (at) |n| {
            if (n == a) return true;
            at = n.parent orelse n.host;
        }
        return false;
    }

    /// A node put in the tree, and the insertion and post-connection steps
    /// of the options and `<selectedcontent>`s it holds.
    fn insertNode(b: *Builder, parent: *Node, node: *Node, before: ?*Node) Error!void {
        tree.insertBefore(parent, node, before);
        try b.selects.inserted(node);
    }

    /// A node taken out of the tree, and the removing steps of the options
    /// it holds.
    fn removeNode(b: *Builder, node: *Node) Error!void {
        tree.detach(node);
        try b.selects.removed(node);
    }

    // --- the dispatcher and the insertion modes ------------------------------------------

    fn dispatch(b: *Builder, t: Token) Error!void {
        const node = b.adjustedCurrent() orelse return b.process(b.mode, t);
        if (node.space == tree.NS_HTML or t == .eof) return b.process(b.mode, t);
        if (isMathmlTextIntegrationPoint(node)) {
            if (t == .chars) return b.process(b.mode, t);
            if (t == .start and !mem.eql(u8, t.start.name, "mglyph") and !mem.eql(u8, t.start.name, "malignmark")) return b.process(b.mode, t);
        }
        if (isMathml(node, "annotation-xml") and t == .start and mem.eql(u8, t.start.name, "svg")) return b.process(b.mode, t);
        if (isHtmlIntegrationPoint(node) and (t == .start or t == .chars)) return b.process(b.mode, t);
        return b.foreignContent(t);
    }

    fn process(b: *Builder, mode: Mode, t: Token) Error!void {
        switch (mode) {
            .initial => try b.initial(t),
            .before_html => try b.beforeHtml(t),
            .before_head => try b.beforeHead(t),
            .in_head => try b.inHead(t),
            .in_head_noscript => try b.inHeadNoscript(t),
            .after_head => try b.afterHead(t),
            .in_body => try b.inBody(t),
            .text => try b.inText(t),
            .in_table => try b.inTable(t),
            .in_table_text => try b.inTableText(t),
            .in_caption => try b.inCaption(t),
            .in_column_group => try b.inColumnGroup(t),
            .in_table_body => try b.inTableBody(t),
            .in_row => try b.inRow(t),
            .in_cell => try b.inCell(t),
            .in_template => try b.inTemplate(t),
            .after_body => try b.afterBody(t),
            .in_frameset => try b.inFrameset(t),
            .after_frameset => try b.afterFrameset(t),
            .after_after_body => try b.afterAfterBody(t),
            .after_after_frameset => try b.afterAfterFrameset(t),
        }
    }

    fn reprocess(b: *Builder, mode: Mode, t: Token) Error!void {
        b.mode = mode;
        return b.dispatch(t);
    }

    fn stop(b: *Builder) Error!void {
        try b.flushText();
        while (b.stack.len > 0) b.pop();
        b.stopped = true;
    }

    fn initial(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                if (n == s.len) return;
                return b.initialElse(.{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, b.documentNode()),
            .pi => |p| return b.insertPi(p, b.documentNode()),
            .doctype => |d| {
                const node = b.doc.newNode(tree.DOCTYPE) orelse return error.OutOfMemory;
                if (d.name) |name| node.name = (b.doc.dupeZ(name) orelse return error.OutOfMemory).ptr;
                if (d.public_id) |id| {
                    const public = b.doc.dupeZ(id) orelse return error.OutOfMemory;
                    node.text = public.ptr;
                    node.length = @intCast(public.len);
                }
                if (d.system_id) |id| node.system_id = (b.doc.dupeZ(id) orelse return error.OutOfMemory).ptr;
                const document = b.doc.public.node;
                var has = false;
                var child = document.first;
                while (child) |c| : (child = c.next) {
                    if (c.kind == tree.DOCTYPE or c.kind == tree.ELEMENT) has = true;
                }
                if (!has) tree.append(document, node);
                b.quirks = if (b.options.srcdoc) sdk_html.HTMLQ_NONE else quirksOf(d);
                b.mode = .before_html;
            },
            else => try b.initialElse(t),
        }
    }

    fn initialElse(b: *Builder, t: Token) Error!void {
        if (!b.options.srcdoc) b.quirks = sdk_html.HTMLQ_QUIRKS;
        return b.reprocess(.before_html, t);
    }

    fn beforeHtml(b: *Builder, t: Token) Error!void {
        switch (t) {
            .doctype => return,
            .comment => |c| return b.insertComment(c, b.documentNode()),
            .pi => |p| return b.insertPi(p, b.documentNode()),
            .chars => |s| {
                const n = leadingSpace(s);
                if (n == s.len) return;
                return b.beforeHtmlElse(.{ .chars = s[n..] });
            },
            .start => |tag| if (mem.eql(u8, tag.name, "html")) {
                const element = try b.createElement(tag, tree.NS_HTML);
                try b.insertElementAt(element, b.documentNode());
                try b.stack.append(b.memory, element);
                b.mode = .before_head;
                return;
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .head, .body, .html, .br => {},
                else => return,
            },
            else => {},
        }
        return b.beforeHtmlElse(t);
    }

    fn beforeHtmlElse(b: *Builder, t: Token) Error!void {
        const element = b.doc.newElement("html", tree.NS_HTML, null) orelse return error.OutOfMemory;
        try b.insertElementAt(element, b.documentNode());
        try b.stack.append(b.memory, element);
        return b.reprocess(.before_head, t);
    }

    fn beforeHead(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                if (n == s.len) return;
                return b.beforeHeadElse(.{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .head => {
                    b.head = try b.insertHtml(tag);
                    b.mode = .in_head;
                    return;
                },
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .head, .body, .html, .br => {},
                else => return,
            },
            else => {},
        }
        return b.beforeHeadElse(t);
    }

    fn beforeHeadElse(b: *Builder, t: Token) Error!void {
        b.head = try b.insertHtmlNamed("head");
        return b.reprocess(.in_head, t);
    }

    /// The generic raw text or RCDATA element parsing algorithm.
    fn genericText(b: *Builder, tag: TagToken, state: tokenizer_mod.State) Error!void {
        _ = try b.insertHtml(tag);
        b.tokenizer.state = state;
        b.original_mode = b.mode;
        b.mode = .text;
    }

    fn inHead(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                try b.insertChars(s[0..n]);
                if (n == s.len) return;
                return b.inHeadElse(.{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .base, .basefont, .bgsound, .link => {
                    _ = try b.insertHtml(tag);
                    b.pop();
                    return;
                },
                .meta => {
                    _ = try b.insertHtml(tag);
                    b.pop();
                    return b.metaEncoding(tag);
                },
                .title => return b.genericText(tag, .rcdata),
                .noframes, .style => return b.genericText(tag, .rawtext),
                .noscript => {
                    _ = try b.insertHtml(tag);
                    b.mode = .in_head_noscript;
                    return;
                },
                .script => {
                    _ = try b.insertHtml(tag);
                    b.tokenizer.state = .script_data;
                    b.original_mode = b.mode;
                    b.mode = .text;
                    return;
                },
                .template => return b.templateStart(tag),
                .head => return,
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .head => {
                    b.pop();
                    b.mode = .after_head;
                    return;
                },
                .body, .html, .br => {},
                .template => return b.templateEnd(),
                else => return,
            },
            else => {},
        }
        return b.inHeadElse(t);
    }

    fn inHeadElse(b: *Builder, t: Token) Error!void {
        b.pop();
        return b.reprocess(.after_head, t);
    }

    /// A `<meta>` that names an encoding while the one read in is
    /// tentative: the page read again in it (§13.2.3.4).
    fn metaEncoding(b: *Builder, tag: TagToken) Error!void {
        if (b.confidence != .tentative) return;
        var found: ?encoding_mod.Encoding = null;
        if (attrOf(tag, "charset")) |c| {
            found = encoding_mod.getEncoding(c);
        } else if (attrOf(tag, "http-equiv")) |h| {
            if (std.ascii.eqlIgnoreCase(h, "content-type")) {
                if (attrOf(tag, "content")) |content| found = encoding_mod.extractFromMeta(content);
            }
        }
        var new = found orelse return;
        const now = b.options.encoding;
        if (now == .utf_16be or now == .utf_16le) {
            b.confidence = .certain;
            return;
        }
        if (new == .utf_16be or new == .utf_16le) new = .utf_8;
        if (new == .x_user_defined) new = .windows_1252;
        if (new == now) {
            b.confidence = .certain;
            return;
        }
        b.change_to = new;
        return error.ChangeEncoding;
    }

    fn inHeadNoscript(b: *Builder, t: Token) Error!void {
        switch (t) {
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .basefont, .bgsound, .link, .meta, .noframes, .style => return b.inHead(t),
                .head, .noscript => return,
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .noscript => {
                    b.pop();
                    b.mode = .in_head;
                    return;
                },
                .br => {},
                else => return,
            },
            .chars => |s| {
                const n = leadingSpace(s);
                try b.inHead(.{ .chars = s[0..n] });
                if (n == s.len) return;
                b.pop();
                return b.reprocess(.in_head, .{ .chars = s[n..] });
            },
            .comment, .pi => return b.inHead(t),
            else => {},
        }
        b.pop();
        return b.reprocess(.in_head, t);
    }

    fn afterHead(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                try b.insertChars(s[0..n]);
                if (n == s.len) return;
                return b.afterHeadElse(.{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .body => {
                    _ = try b.insertHtml(tag);
                    b.frameset_ok = false;
                    b.mode = .in_body;
                    return;
                },
                .frameset => {
                    _ = try b.insertHtml(tag);
                    b.mode = .in_frameset;
                    return;
                },
                .base, .basefont, .bgsound, .link, .meta, .noframes, .script, .style, .template, .title => {
                    const head = b.head.?;
                    try b.stack.append(b.memory, head);
                    try b.inHead(t);
                    b.removeFromStack(head);
                    return;
                },
                .head => return,
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .template => return b.inHead(t),
                .body, .html, .br => {},
                else => return,
            },
            else => {},
        }
        return b.afterHeadElse(t);
    }

    fn afterHeadElse(b: *Builder, t: Token) Error!void {
        _ = try b.insertHtmlNamed("body");
        b.frameset_ok = true;
        return b.reprocess(.in_body, t);
    }

    fn inBody(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                if (s.len == 1 and s[0] == 0) return;
                try b.reconstructActive();
                try b.insertChars(s);
                if (!allSpace(s)) b.frameset_ok = false;
            },
            .comment => |c| try b.insertComment(c, null),
            .pi => |p| try b.insertPi(p, null),
            .doctype => {},
            .start => |tag| try b.inBodyStart(tag, t),
            .end => |tag| try b.inBodyEnd(tag, t),
            .eof => {
                if (b.template_modes.len > 0) return b.inTemplate(t);
                return b.stop();
            },
        }
    }

    fn addMissingAttributes(b: *Builder, element: *Node, tag: TagToken) Error!void {
        for (tag.attrs) |a| {
            if (tree.attribute(element, a.name) == null) {
                if (!b.doc.setAttribute(element, a.name, a.value)) return error.OutOfMemory;
            }
        }
    }

    fn inBodyStart(b: *Builder, tag: TagToken, t: Token) Error!void {
        const tg = tree.tagOf(tag.name);
        switch (tg) {
            .html => {
                if (b.hasTemplateInStack()) return;
                try b.addMissingAttributes(b.stack.room[0], tag);
            },
            .base, .basefont, .bgsound, .link, .meta, .noframes, .script, .style, .template, .title => try b.inHead(t),
            .body => {
                if (b.stack.len == 1 or !isHtml(b.stack.room[1], .body) or b.hasTemplateInStack()) return;
                b.frameset_ok = false;
                try b.addMissingAttributes(b.stack.room[1], tag);
            },
            .frameset => {
                if (b.stack.len == 1 or !isHtml(b.stack.room[1], .body)) return;
                if (!b.frameset_ok) return;
                try b.removeNode(b.stack.room[1]);
                while (b.stack.len > 1) b.pop();
                _ = try b.insertHtml(tag);
                b.mode = .in_frameset;
            },
            .address, .article, .aside, .blockquote, .center, .details, .dialog, .dir, .div, .dl, .fieldset, .figcaption, .figure, .footer, .header, .hgroup, .main, .menu, .nav, .ol, .p, .search, .section, .summary, .ul => {
                b.closePInButtonScope();
                _ = try b.insertHtml(tag);
            },
            .h1, .h2, .h3, .h4, .h5, .h6 => {
                b.closePInButtonScope();
                switch (tree.tagIn(b.current())) {
                    .h1, .h2, .h3, .h4, .h5, .h6 => b.pop(),
                    else => {},
                }
                _ = try b.insertHtml(tag);
            },
            .pre, .listing => {
                b.closePInButtonScope();
                _ = try b.insertHtml(tag);
                b.skip_newline = true;
                b.frameset_ok = false;
            },
            .form => {
                const in_template = b.parsingTemplateContents();
                if (b.form != null and !in_template) return;
                b.closePInButtonScope();
                const element = try b.insertHtml(tag);
                if (!in_template) b.form = element;
            },
            .li, .dd, .dt => {
                b.frameset_ok = false;
                var i = b.stack.len;
                while (i > 0) {
                    i -= 1;
                    const node = b.stack.room[i];
                    const closes: ?Tag = if (tg == .li) (if (isHtml(node, .li)) .li else null) else if (isHtml(node, .dd)) .dd else if (isHtml(node, .dt)) .dt else null;
                    if (closes) |c| {
                        b.generateImpliedEndTags(c);
                        b.popUntilTag(c);
                        break;
                    }
                    if (isSpecial(node) and !isHtml(node, .address) and !isHtml(node, .div) and !isHtml(node, .p)) break;
                }
                b.closePInButtonScope();
                _ = try b.insertHtml(tag);
            },
            .plaintext => {
                b.closePInButtonScope();
                _ = try b.insertHtml(tag);
                b.tokenizer.state = .plaintext;
            },
            .button => {
                if (b.hasInScope(.button, .default)) {
                    b.generateImpliedEndTags(null);
                    b.popUntilTag(.button);
                }
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
                b.frameset_ok = false;
            },
            .a => {
                var i = b.active.len;
                while (i > 0) {
                    i -= 1;
                    const entry = b.active.room[i] orelse break;
                    if (isHtml(entry, .a)) {
                        if (try b.adoptionAgency("a")) b.anyOtherEndTag("a");
                        if (b.inActive(entry)) |k| b.active.orderedRemove(k);
                        b.removeFromStack(entry);
                        break;
                    }
                }
                try b.reconstructActive();
                const element = try b.insertHtml(tag);
                try b.pushActive(element);
            },
            .b, .big, .code, .em, .font, .i, .s, .small, .strike, .strong, .tt, .u => {
                try b.reconstructActive();
                const element = try b.insertHtml(tag);
                try b.pushActive(element);
            },
            .nobr => {
                try b.reconstructActive();
                if (b.hasInScope(.nobr, .default)) {
                    if (try b.adoptionAgency("nobr")) b.anyOtherEndTag("nobr");
                    try b.reconstructActive();
                }
                const element = try b.insertHtml(tag);
                try b.pushActive(element);
            },
            .applet, .marquee, .object => {
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
                try b.insertMarker();
                b.frameset_ok = false;
            },
            .table => {
                if (b.quirks != sdk_html.HTMLQ_QUIRKS) b.closePInButtonScope();
                _ = try b.insertHtml(tag);
                b.frameset_ok = false;
                b.mode = .in_table;
            },
            .area, .br, .embed, .img, .keygen, .wbr => {
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
                b.pop();
                b.frameset_ok = false;
            },
            .input => {
                if (b.options.context) |c| if (isHtml(c, .select)) return;
                if (b.hasInScope(.select, .default)) {
                    b.popUntilTag(.select);
                }
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
                b.pop();
                const kind = attrOf(tag, "type");
                if (kind == null or !std.ascii.eqlIgnoreCase(kind.?, "hidden")) b.frameset_ok = false;
            },
            .param, .source, .track => {
                _ = try b.insertHtml(tag);
                b.pop();
            },
            .hr => {
                b.closePInButtonScope();
                if (b.hasInScope(.select, .default)) b.generateImpliedEndTags(null);
                _ = try b.insertHtml(tag);
                b.pop();
                b.frameset_ok = false;
            },
            .image => {
                var renamed = tag;
                renamed.name = "img";
                return b.dispatch(.{ .start = renamed });
            },
            .textarea => {
                _ = try b.insertHtml(tag);
                b.skip_newline = true;
                b.tokenizer.state = .rcdata;
                b.original_mode = b.mode;
                b.frameset_ok = false;
                b.mode = .text;
            },
            .xmp => {
                b.closePInButtonScope();
                try b.reconstructActive();
                b.frameset_ok = false;
                try b.genericText(tag, .rawtext);
            },
            .iframe => {
                b.frameset_ok = false;
                try b.genericText(tag, .rawtext);
            },
            .noembed => try b.genericText(tag, .rawtext),
            .select => {
                if (b.options.context) |c| if (isHtml(c, .select)) return;
                if (b.hasInScope(.select, .default)) {
                    b.popUntilTag(.select);
                    return;
                }
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
                b.frameset_ok = false;
            },
            .option => {
                if (b.hasInScope(.select, .default)) {
                    b.generateImpliedEndTags(.optgroup);
                } else if (isHtml(b.current(), .option)) {
                    b.pop();
                }
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
            },
            .optgroup => {
                if (b.hasInScope(.select, .default)) {
                    b.generateImpliedEndTags(null);
                } else if (isHtml(b.current(), .option)) {
                    b.pop();
                }
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
            },
            .rb, .rtc => {
                if (b.hasInScope(.ruby, .default)) b.generateImpliedEndTags(null);
                _ = try b.insertHtml(tag);
            },
            .rp, .rt => {
                if (b.hasInScope(.ruby, .default)) b.generateImpliedEndTags(.rtc);
                _ = try b.insertHtml(tag);
            },
            .caption, .col, .colgroup, .frame, .head, .tbody, .td, .tfoot, .th, .thead, .tr => {},
            else => {
                if (mem.eql(u8, tag.name, "math") or mem.eql(u8, tag.name, "svg")) {
                    try b.reconstructActive();
                    _ = try b.insertForeign(tag, if (tag.name[0] == 'm') tree.NS_MATHML else tree.NS_SVG);
                    if (tag.self_closing) b.pop();
                    return;
                }
                if (tg == .noscript and !b.scriptingDisabled()) return b.genericText(tag, .rawtext);
                try b.reconstructActive();
                _ = try b.insertHtml(tag);
            },
        }
    }

    fn scriptingDisabled(b: *Builder) bool {
        _ = b;
        return true;
    }

    fn anyOtherEndTag(b: *Builder, name: []const u8) void {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            const node = b.stack.room[i];
            if (node.space == tree.NS_HTML and mem.eql(u8, tree.nameOf(node), name)) {
                b.generateImpliedEndTagsExceptName(name);
                b.popUntilNode(node);
                return;
            }
            if (isSpecial(node)) return;
        }
    }

    fn generateImpliedEndTagsExceptName(b: *Builder, name: []const u8) void {
        while (b.stack.len > 0) {
            const n = b.current();
            if (n.space != tree.NS_HTML) return;
            const tag: Tag = @enumFromInt(n.tag);
            if (!inSet(implied_end_tags, tag) or mem.eql(u8, tree.nameOf(n), name)) return;
            b.pop();
        }
    }

    fn inBodyEnd(b: *Builder, tag: TagToken, t: Token) Error!void {
        const tg = tree.tagOf(tag.name);
        switch (tg) {
            .template => try b.inHead(t),
            .body => {
                if (!b.hasInScope(.body, .default)) return;
                b.mode = .after_body;
            },
            .html => {
                if (!b.hasInScope(.body, .default)) return;
                return b.reprocess(.after_body, t);
            },
            .address, .article, .aside, .blockquote, .button, .center, .details, .dialog, .dir, .div, .dl, .fieldset, .figcaption, .figure, .footer, .header, .hgroup, .listing, .main, .menu, .nav, .ol, .pre, .search, .section, .select, .summary, .ul => {
                if (!b.hasInScope(tg, .default)) return;
                b.generateImpliedEndTags(null);
                b.popUntilTag(tg);
            },
            .form => {
                if (!b.parsingTemplateContents()) {
                    const node = b.form;
                    b.form = null;
                    const n = node orelse return;
                    if (!b.hasNodeInScope(n, .default)) return;
                    b.generateImpliedEndTags(null);
                    b.removeFromStack(n);
                } else {
                    if (!b.hasInScope(.form, .default)) return;
                    b.generateImpliedEndTags(null);
                    b.popUntilTag(.form);
                }
            },
            .p => {
                if (!b.hasInScope(.p, .button)) _ = try b.insertHtmlNamed("p");
                b.closeP();
            },
            .li => {
                if (!b.hasInScope(.li, .list_item)) return;
                b.generateImpliedEndTags(.li);
                b.popUntilTag(.li);
            },
            .dd, .dt => {
                if (!b.hasInScope(tg, .default)) return;
                b.generateImpliedEndTags(tg);
                b.popUntilTag(tg);
            },
            .h1, .h2, .h3, .h4, .h5, .h6 => {
                const headings = [_]Tag{ .h1, .h2, .h3, .h4, .h5, .h6 };
                if (!b.hasAnyInScope(&headings, .default)) return;
                b.generateImpliedEndTags(null);
                b.popUntilAny(&headings);
            },
            .a, .b, .big, .code, .em, .font, .i, .nobr, .s, .small, .strike, .strong, .tt, .u => {
                if (try b.adoptionAgency(tag.name)) b.anyOtherEndTag(tag.name);
            },
            .applet, .marquee, .object => {
                if (!b.hasInScope(tg, .default)) return;
                b.generateImpliedEndTags(null);
                b.popUntilTag(tg);
                b.clearActiveToMarker();
            },
            .br => {
                try b.inBodyStart(.{ .name = "br" }, .{ .start = .{ .name = "br" } });
            },
            else => b.anyOtherEndTag(tag.name),
        }
    }

    fn inText(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| try b.insertChars(s),
            .eof => {
                b.pop();
                return b.reprocess(b.original_mode, t);
            },
            .end => {
                b.pop();
                b.mode = b.original_mode;
            },
            else => {},
        }
    }

    fn clearStackToTableContext(b: *Builder) void {
        while (true) {
            switch (tree.tagIn(b.current())) {
                .table, .template, .html => if (b.current().space == tree.NS_HTML) return,
                else => {},
            }
            b.pop();
        }
    }

    fn inTable(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => {
                switch (tree.tagIn(b.current())) {
                    .table, .tbody, .template, .tfoot, .thead, .tr => {
                        b.table_text.clear();
                        b.original_mode = b.mode;
                        return b.reprocess(.in_table_text, t);
                    },
                    else => {},
                }
            },
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .caption => {
                    b.clearStackToTableContext();
                    try b.insertMarker();
                    _ = try b.insertHtml(tag);
                    b.mode = .in_caption;
                    return;
                },
                .colgroup => {
                    b.clearStackToTableContext();
                    _ = try b.insertHtml(tag);
                    b.mode = .in_column_group;
                    return;
                },
                .col => {
                    b.clearStackToTableContext();
                    _ = try b.insertHtmlNamed("colgroup");
                    return b.reprocess(.in_column_group, t);
                },
                .tbody, .tfoot, .thead => {
                    b.clearStackToTableContext();
                    _ = try b.insertHtml(tag);
                    b.mode = .in_table_body;
                    return;
                },
                .td, .th, .tr => {
                    b.clearStackToTableContext();
                    _ = try b.insertHtmlNamed("tbody");
                    return b.reprocess(.in_table_body, t);
                },
                .table => {
                    if (!b.hasInScope(.table, .table)) return;
                    b.popUntilTag(.table);
                    b.resetInsertionMode();
                    return b.dispatch(t);
                },
                .style, .script, .template => return b.inHead(t),
                .input => {
                    const kind = attrOf(tag, "type");
                    if (kind != null and std.ascii.eqlIgnoreCase(kind.?, "hidden")) {
                        _ = try b.insertHtml(tag);
                        b.pop();
                        return;
                    }
                },
                .form => {
                    const in_template = b.parsingTemplateContents();
                    if (b.form != null and !in_template) return;
                    const element = try b.insertHtml(tag);
                    if (!in_template) b.form = element;
                    b.pop();
                    return;
                },
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .table => {
                    if (!b.hasInScope(.table, .table)) return;
                    b.popUntilTag(.table);
                    b.resetInsertionMode();
                    return;
                },
                .body, .caption, .col, .colgroup, .html, .tbody, .td, .tfoot, .th, .thead, .tr => return,
                .template => return b.inHead(t),
                else => {},
            },
            .eof => return b.inBody(t),
        }
        // Anything else: in body, with foster parenting.
        b.foster = true;
        defer b.foster = false;
        try b.inBody(t);
    }

    fn inTableText(b: *Builder, t: Token) Error!void {
        if (t == .chars) {
            const s = t.chars;
            if (s.len == 1 and s[0] == 0) return;
            return b.table_text.appendSlice(b.memory, s);
        }
        const text = b.table_text.items();
        if (!allSpace(text)) {
            b.foster = true;
            defer b.foster = false;
            try b.inBody(.{ .chars = text });
        } else {
            try b.insertChars(text);
        }
        b.table_text.clear();
        try b.flushText();
        return b.reprocess(b.original_mode, t);
    }

    fn inCaption(b: *Builder, t: Token) Error!void {
        switch (t) {
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .caption => {
                    if (!b.hasInScope(.caption, .table)) return;
                    b.closeCaption();
                    return;
                },
                .table => {
                    if (!b.hasInScope(.caption, .table)) return;
                    b.closeCaption();
                    return b.dispatch(t);
                },
                .body, .col, .colgroup, .html, .tbody, .td, .tfoot, .th, .thead, .tr => return,
                else => {},
            },
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .caption, .col, .colgroup, .tbody, .td, .tfoot, .th, .thead, .tr => {
                    if (!b.hasInScope(.caption, .table)) return;
                    b.closeCaption();
                    return b.dispatch(t);
                },
                else => {},
            },
            else => {},
        }
        return b.inBody(t);
    }

    fn closeCaption(b: *Builder) void {
        b.generateImpliedEndTags(null);
        b.popUntilTag(.caption);
        b.clearActiveToMarker();
        b.mode = .in_table;
    }

    fn inColumnGroup(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                try b.insertChars(s[0..n]);
                if (n == s.len) return;
                return b.columnGroupElse(.{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .col => {
                    _ = try b.insertHtml(tag);
                    b.pop();
                    return;
                },
                .template => return b.inHead(t),
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .colgroup => {
                    if (!isHtml(b.current(), .colgroup)) return;
                    b.pop();
                    b.mode = .in_table;
                    return;
                },
                .col => return,
                .template => return b.inHead(t),
                else => {},
            },
            .eof => return b.inBody(t),
        }
        return b.columnGroupElse(t);
    }

    fn columnGroupElse(b: *Builder, t: Token) Error!void {
        if (!isHtml(b.current(), .colgroup)) return;
        b.pop();
        return b.reprocess(.in_table, t);
    }

    fn clearStackToTableBodyContext(b: *Builder) void {
        while (true) {
            const c = b.current();
            if (c.space == tree.NS_HTML) switch (tree.tagIn(c)) {
                .tbody, .tfoot, .thead, .template, .html => return,
                else => {},
            };
            b.pop();
        }
    }

    fn inTableBody(b: *Builder, t: Token) Error!void {
        switch (t) {
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .tr => {
                    b.clearStackToTableBodyContext();
                    _ = try b.insertHtml(tag);
                    b.mode = .in_row;
                    return;
                },
                .th, .td => {
                    b.clearStackToTableBodyContext();
                    _ = try b.insertHtmlNamed("tr");
                    return b.reprocess(.in_row, t);
                },
                .caption, .col, .colgroup, .tbody, .tfoot, .thead => {
                    if (!b.hasAnyInScope(&.{ .tbody, .thead, .tfoot }, .table)) return;
                    b.clearStackToTableBodyContext();
                    b.pop();
                    return b.reprocess(.in_table, t);
                },
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .tbody, .tfoot, .thead => |tg| {
                    if (!b.hasInScope(tg, .table)) return;
                    b.clearStackToTableBodyContext();
                    b.pop();
                    b.mode = .in_table;
                    return;
                },
                .table => {
                    if (!b.hasAnyInScope(&.{ .tbody, .thead, .tfoot }, .table)) return;
                    b.clearStackToTableBodyContext();
                    b.pop();
                    return b.reprocess(.in_table, t);
                },
                .body, .caption, .col, .colgroup, .html, .td, .th, .tr => return,
                else => {},
            },
            else => {},
        }
        return b.inTable(t);
    }

    fn clearStackToRowContext(b: *Builder) void {
        while (true) {
            const c = b.current();
            if (c.space == tree.NS_HTML) switch (tree.tagIn(c)) {
                .tr, .template, .html => return,
                else => {},
            };
            b.pop();
        }
    }

    fn inRow(b: *Builder, t: Token) Error!void {
        switch (t) {
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .th, .td => {
                    b.clearStackToRowContext();
                    _ = try b.insertHtml(tag);
                    b.mode = .in_cell;
                    try b.insertMarker();
                    return;
                },
                .caption, .col, .colgroup, .tbody, .tfoot, .thead, .tr => {
                    if (!b.hasInScope(.tr, .table)) return;
                    b.clearStackToRowContext();
                    b.pop();
                    return b.reprocess(.in_table_body, t);
                },
                else => {},
            },
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .tr => {
                    if (!b.hasInScope(.tr, .table)) return;
                    b.clearStackToRowContext();
                    b.pop();
                    b.mode = .in_table_body;
                    return;
                },
                .table => {
                    if (!b.hasInScope(.tr, .table)) return;
                    b.clearStackToRowContext();
                    b.pop();
                    return b.reprocess(.in_table_body, t);
                },
                .tbody, .tfoot, .thead => |tg| {
                    if (!b.hasInScope(tg, .table)) return;
                    if (!b.hasInScope(.tr, .table)) return;
                    b.clearStackToRowContext();
                    b.pop();
                    return b.reprocess(.in_table_body, t);
                },
                .body, .caption, .col, .colgroup, .html, .td, .th => return,
                else => {},
            },
            else => {},
        }
        return b.inTable(t);
    }

    fn closeCell(b: *Builder) void {
        b.generateImpliedEndTags(null);
        b.popUntilAny(&.{ .td, .th });
        b.clearActiveToMarker();
        b.mode = .in_row;
    }

    fn inCell(b: *Builder, t: Token) Error!void {
        switch (t) {
            .end => |tag| switch (tree.tagOf(tag.name)) {
                .td, .th => |tg| {
                    if (!b.hasInScope(tg, .table)) return;
                    b.generateImpliedEndTags(null);
                    b.popUntilTag(tg);
                    b.clearActiveToMarker();
                    b.mode = .in_row;
                    return;
                },
                .body, .caption, .col, .colgroup, .html => return,
                .table, .tbody, .tfoot, .thead, .tr => |tg| {
                    if (!b.hasInScope(tg, .table)) return;
                    b.closeCell();
                    return b.dispatch(t);
                },
                else => {},
            },
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .caption, .col, .colgroup, .tbody, .td, .tfoot, .th, .thead, .tr => {
                    if (!b.hasAnyInScope(&.{ .td, .th }, .table)) return;
                    b.closeCell();
                    return b.dispatch(t);
                },
                else => {},
            },
            else => {},
        }
        return b.inBody(t);
    }

    fn switchTemplateMode(b: *Builder, mode: Mode, t: Token) Error!void {
        _ = b.template_modes.pop();
        try b.template_modes.append(b.memory, mode);
        return b.reprocess(mode, t);
    }

    fn inTemplate(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars, .comment, .pi, .doctype => return b.inBody(t),
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .base, .basefont, .bgsound, .link, .meta, .noframes, .script, .style, .template, .title => return b.inHead(t),
                .caption, .colgroup, .tbody, .tfoot, .thead => return b.switchTemplateMode(.in_table, t),
                .col => return b.switchTemplateMode(.in_column_group, t),
                .tr => return b.switchTemplateMode(.in_table_body, t),
                .td, .th => return b.switchTemplateMode(.in_row, t),
                else => return b.switchTemplateMode(.in_body, t),
            },
            .end => |tag| {
                if (tree.tagOf(tag.name) == .template) return b.inHead(t);
            },
            .eof => {
                if (!b.hasTemplateInStack()) return b.stop();
                b.templateEnd();
                return b.dispatch(t);
            },
        }
    }

    fn afterBody(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                const n = leadingSpace(s);
                if (n > 0) try b.inBody(.{ .chars = s[0..n] });
                if (n == s.len) return;
                return b.reprocess(.in_body, .{ .chars = s[n..] });
            },
            .comment => |c| return b.insertComment(c, .{ .parent = b.stack.room[0] }),
            .pi => |p| return b.insertPi(p, .{ .parent = b.stack.room[0] }),
            .doctype => return,
            .start => |tag| if (tree.tagOf(tag.name) == .html) return b.inBody(t),
            .end => |tag| if (tree.tagOf(tag.name) == .html) {
                if (b.options.context != null) return;
                b.mode = .after_after_body;
                return;
            },
            .eof => return b.stop(),
        }
        return b.reprocess(.in_body, t);
    }

    /// Only the blanks of a run of characters, which the frameset modes
    /// insert where they ignore the rest.
    fn insertOnlySpace(b: *Builder, s: []const u8) Error!void {
        var i: usize = 0;
        while (i < s.len) {
            const start = i;
            while (i < s.len and isSpace(s[i])) i += 1;
            try b.insertChars(s[start..i]);
            while (i < s.len and !isSpace(s[i])) i += 1;
        }
    }

    fn inFrameset(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| return b.insertOnlySpace(s),
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .frameset => {
                    _ = try b.insertHtml(tag);
                },
                .frame => {
                    _ = try b.insertHtml(tag);
                    b.pop();
                },
                .noframes => return b.inHead(t),
                else => {},
            },
            .end => |tag| if (tree.tagOf(tag.name) == .frameset) {
                if (b.stack.len == 1) return;
                b.pop();
                if (b.options.context == null and !isHtml(b.current(), .frameset)) b.mode = .after_frameset;
            },
            .eof => return b.stop(),
        }
    }

    fn afterFrameset(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| return b.insertOnlySpace(s),
            .comment => |c| return b.insertComment(c, null),
            .pi => |p| return b.insertPi(p, null),
            .doctype => return,
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .noframes => return b.inHead(t),
                else => {},
            },
            .end => |tag| if (tree.tagOf(tag.name) == .html) {
                b.mode = .after_after_frameset;
            },
            .eof => return b.stop(),
        }
    }

    fn afterAfterBody(b: *Builder, t: Token) Error!void {
        switch (t) {
            .comment => |c| return b.insertComment(c, b.documentNode()),
            .pi => |p| return b.insertPi(p, b.documentNode()),
            .doctype => return b.inBody(t),
            .chars => |s| {
                const n = leadingSpace(s);
                if (n > 0) try b.inBody(.{ .chars = s[0..n] });
                if (n == s.len) return;
                return b.reprocess(.in_body, .{ .chars = s[n..] });
            },
            .start => |tag| if (tree.tagOf(tag.name) == .html) return b.inBody(t),
            .eof => return b.stop(),
            else => {},
        }
        return b.reprocess(.in_body, t);
    }

    fn afterAfterFrameset(b: *Builder, t: Token) Error!void {
        switch (t) {
            .comment => |c| return b.insertComment(c, b.documentNode()),
            .pi => |p| return b.insertPi(p, b.documentNode()),
            .doctype => return b.inBody(t),
            .chars => |s| {
                var i: usize = 0;
                while (i < s.len) {
                    const start = i;
                    while (i < s.len and isSpace(s[i])) i += 1;
                    if (i > start) try b.inBody(.{ .chars = s[start..i] });
                    while (i < s.len and !isSpace(s[i])) i += 1;
                }
            },
            .start => |tag| switch (tree.tagOf(tag.name)) {
                .html => return b.inBody(t),
                .noframes => return b.inHead(t),
                else => {},
            },
            .eof => return b.stop(),
            else => {},
        }
    }

    fn foreignContent(b: *Builder, t: Token) Error!void {
        switch (t) {
            .chars => |s| {
                if (s.len == 1 and s[0] == 0) return b.insertChars("\u{FFFD}");
                try b.insertChars(s);
                if (!allSpace(s)) b.frameset_ok = false;
            },
            .comment => |c| try b.insertComment(c, null),
            .pi => |p| try b.insertPi(p, null),
            .doctype => {},
            .start => |tag| {
                const tg = tree.tagOf(tag.name);
                const breakout = inSet(breakout_tags, tg) or (tg == .font and (attrOf(tag, "color") != null or attrOf(tag, "face") != null or attrOf(tag, "size") != null));
                if (breakout) {
                    b.popToHtmlContent();
                    return b.process(b.mode, t);
                }
                const space = b.adjustedCurrent().?.space;
                _ = try b.insertForeign(tag, space);
                if (tag.self_closing) b.pop();
            },
            .end => |tag| {
                if (mem.eql(u8, tag.name, "br") or mem.eql(u8, tag.name, "p")) {
                    b.popToHtmlContent();
                    return b.process(b.mode, t);
                }
                if (mem.eql(u8, tag.name, "script") and isSvg(b.current(), "script")) {
                    b.pop();
                    return;
                }
                var i = b.stack.len - 1;
                var node = b.stack.room[i];
                while (true) {
                    if (i == 0) return;
                    if (std.ascii.eqlIgnoreCase(tree.nameOf(node), tag.name)) {
                        b.popUntilNode(node);
                        return;
                    }
                    i -= 1;
                    node = b.stack.room[i];
                    if (node.space == tree.NS_HTML) return b.process(b.mode, t);
                }
            },
            .eof => {},
        }
    }

    fn popToHtmlContent(b: *Builder) void {
        while (b.stack.len > 0) {
            const c = b.current();
            if (isMathmlTextIntegrationPoint(c) or isHtmlIntegrationPoint(c) or c.space == tree.NS_HTML) return;
            b.pop();
        }
    }

    fn resetInsertionMode(b: *Builder) void {
        var i = b.stack.len;
        while (i > 0) {
            i -= 1;
            var node: *const Node = b.stack.room[i];
            const last = i == 0;
            if (last) {
                if (b.options.context) |c| node = c;
            }
            if (node.space == tree.NS_HTML) switch (tree.tagIn(node)) {
                .td, .th => if (!last) {
                    b.mode = .in_cell;
                    return;
                },
                .tr => {
                    b.mode = .in_row;
                    return;
                },
                .tbody, .thead, .tfoot => {
                    b.mode = .in_table_body;
                    return;
                },
                .caption => {
                    b.mode = .in_caption;
                    return;
                },
                .colgroup => {
                    b.mode = .in_column_group;
                    return;
                },
                .table => {
                    b.mode = .in_table;
                    return;
                },
                .template => {
                    b.mode = b.template_modes.last().?;
                    return;
                },
                .head => if (!last) {
                    b.mode = .in_head;
                    return;
                },
                .body => {
                    b.mode = .in_body;
                    return;
                },
                .frameset => {
                    b.mode = .in_frameset;
                    return;
                },
                .html => {
                    b.mode = if (b.head == null) .before_head else .after_head;
                    return;
                },
                else => {},
            };
            if (last) {
                b.mode = .in_body;
                return;
            }
        }
    }

    // --- running it ----------------------------------------------------------------------

    /// The fragment case set up (§13.4): the root `html` element, the
    /// tokenizer's state for the context, the template mode, the form.
    fn setUpFragment(b: *Builder) Error!void {
        const context = b.options.context.?;
        b.quirks = b.options.context_quirks;
        if (context.space == tree.NS_HTML) {
            b.tokenizer.state = switch (tree.tagIn(context)) {
                .title, .textarea => .rcdata,
                .style, .xmp, .iframe, .noembed, .noframes => .rawtext,
                .script => .script_data,
                .noscript => if (b.scriptingDisabled()) .data else .rawtext,
                .plaintext => .plaintext,
                else => .data,
            };
        }
        const root = b.doc.newElement("html", tree.NS_HTML, null) orelse return error.OutOfMemory;
        b.root = root;
        b.fragment = b.doc.public.node;
        try b.stack.append(b.memory, root);
        if (isHtml(context, .template)) try b.template_modes.append(b.memory, .in_template);
        b.resetInsertionMode();
        var at: ?*const Node = context;
        while (at) |n| : (at = n.parent) {
            if (isHtml(n, .form)) {
                b.form = @constCast(n);
                break;
            }
        }
    }

    pub fn run(b: *Builder, text: []const u8) Error!void {
        var t = Tokenizer.init(b.memory, b, text);
        defer t.deinit();
        b.tokenizer = &t;
        if (b.options.context != null) try b.setUpFragment();
        try t.run();
        try b.flushText();
        try b.selects.finish();
        b.doc.public.quirks = b.quirks;
    }
};
