// SPDX-License-Identifier: MIT
//! What QueryHTML and QueryHTMLAll share: css.library opened for the
//! call, the selector read and added to a cascade of its own, and the
//! module's walk (engine/query.zig) run on it through the jump table.

const sdk = @import("sdk");
const css = sdk.css;
const html = sdk.html;
const utility = sdk.utility;
const CSSBase = sdk.interface.css.CSSBase;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// css.library's first revision with AddSelector and ScopeElement.
pub const CSS_REVISION = 3;

/// A cascade made through css.library's jump table, as the walk asks.
const LibraryCascade = struct {
    cb: *CSSBase,
    cascade: *css.Cascade,
    selector: *const css.Selector,

    pub fn usesLookAhead(l: LibraryCascade) bool {
        return l.cb.CascadeUsesHas(l.cascade);
    }
    pub fn markWords(l: LibraryCascade) u32 {
        return l.cb.CascadeMarkWords(l.cascade);
    }
    pub fn mark(l: LibraryCascade, element: *const css.Element) bool {
        return l.cb.MarkElement(l.cascade, element);
    }
    pub fn style(l: LibraryCascade, element: *const css.Element) bool {
        return l.cb.StyleElement(l.cascade, element) != null;
    }
    pub fn scope(l: LibraryCascade) void {
        l.cb.ScopeElement(l.cascade);
    }
    pub fn matches(l: LibraryCascade) bool {
        return l.cb.MatchSelector(l.cascade, l.selector);
    }
    pub fn leave(l: LibraryCascade) void {
        l.cb.LeaveElement(l.cascade);
    }
    pub fn reset(l: LibraryCascade) void {
        l.cb.ResetCascade(l.cascade, null);
    }
};

fn lengthOf(text: [*:0]const u8) usize {
    var n: usize = 0;
    while (text[n] != 0) n += 1;
    return n;
}

/// The elements at or under `from` that `selector` names, into `found`;
/// nothing for a selector that is none, without css.library 1.3, or
/// without the memory.
pub fn query(hb: *HTMLBase, from: *const html.Node, selector: [*:0]const u8, found: *engine.query.Found) void {
    const sys = hb.sys_base;
    const css_lib = sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return;
    defer sys.CloseLibrary(css_lib);
    if (css_lib.version == css.CSS_VERSION and css_lib.revision < CSS_REVISION) return;
    const cb: *CSSBase = @ptrCast(css_lib);

    const list = cb.ParseSelector(selector, lengthOf(selector)) orelse return;
    defer cb.DisposeSelector(list);
    const quirks = if (from.document) |d| d.quirks == html.HTMLQ_QUIRKS else false;
    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Quirks, .data = @intFromBool(quirks) },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    const cascade = cb.CreateCascadeTagList(&tags) orelse return;
    defer cb.DisposeCascade(cascade);
    if (!cb.AddSelector(cascade, list)) return;
    engine.query.query(_base.memoryOf(hb), LibraryCascade{ .cb = cb, .cascade = cascade, .selector = list }, from, found) catch {};
}
