# html.library

html.library's functions: a page's bytes read into a tree as the HTML
standard reads them, or as XML, looked through, changed and written
out again (sdk.html). Open it with OpenLibrary("html.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [CreateHTMLElement](#createhtmlelement) - A new element of HTML's in a document, placed nowhere yet, as `createElement()` makes one.
- [CreateHTMLText](#createhtmltext) - New text in a document, placed nowhere yet, as `createTextNode()` makes it.
- [DisposeHTMLDocument](#disposehtmldocument) - A document and every node in it given back.
- [FindHTMLElement](#findhtmlelement) - The first element of a document's tree whose id is `id`, as `getElementById()` finds it.
- [FormatHTML](#formathtml) - A node written out as the HTML standard serialises it, as `outerHTML`, or with `HTMLFF_CHILDREN` `innerHTML`, has it.
- [GetHTMLAttribute](#gethtmlattribute) - The value of an element's attribute, as `getAttribute()` reads it.
- [HTMLText](#htmltext) - A node's text as a reader of the page sees it, a block a line, as `innerText` reads it.
- [InsertHTMLNode](#inserthtmlnode) - A node put into a parent before another of its children, or last, as `insertBefore()` puts it.
- [ParseHTMLTagList](#parsehtmltaglist) - `length` bytes read into a new document, as the HTML standard reads a page with scripting off, or as XML.
- [QueryHTML](#queryhtml) - The first element at or under `from` that a CSS selector names, as `querySelector()` finds it.
- [QueryHTMLAll](#queryhtmlall) - The elements at or under `from` that a CSS selector names, in the order of the page, as `querySelectorAll()` finds them.
- [ReadHTMLFile](#readhtmlfile) - A file read into a new document, as `ParseHTMLTagList` reads bytes.
- [RemoveHTMLNode](#removehtmlnode) - A node taken out of its parent, with all it holds, as `remove()` takes it.
- [SetHTMLAttribute](#sethtmlattribute) - An element's attribute set to a value, as `setAttribute()` sets it, or taken away, as `removeAttribute()` takes it.

## CreateHTMLElement

A new element of HTML's in a document, placed nowhere yet, as `createElement()` makes one.

**SYNOPSIS**

```zig
fn CreateHTMLElement(hb: *HTMLBase, document: *html.Document, name: [*:0]const u8) ?*html.Node
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `document`: the document it is made in and may go into.
- `name`: its local name, UTF-8: `p`, `my-widget`.

**RESULT**

The element, with no attributes and no children; null for a name no
element can have, and without the memory.

**BEHAVIOR**

The element is in HTML's namespace. Its name is put in lower case in
a document read as HTML, and kept as given in one read as XML, as an
XHTML page's. A name may hold any character but white space, NUL,
`/` and `>`, and starts with an ASCII letter, or past ASCII - as the
DOM has it now. A `template` comes with its content. It goes into
the tree with `InsertHTMLNode`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The element is the document's, placed or not, given back with it.

**BUGS**

An element of SVG's or MathML's cannot be made; read it from markup
with `ParseHTMLTagList` and `HTMLA_Context` instead.

**SEE ALSO**

`CreateHTMLText`, `SetHTMLAttribute`, `InsertHTMLNode`

**EXAMPLES**

```zig
const item = hb.CreateHTMLElement(document, "li") orelse return error.NoMemory;
_ = hb.InsertHTMLNode(list, item, null);
```

## CreateHTMLText

New text in a document, placed nowhere yet, as `createTextNode()` makes it.

**SYNOPSIS**

```zig
fn CreateHTMLText(hb: *HTMLBase, document: *html.Document, text: [*]const u8, length: u32) ?*html.Node
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `document`: the document it is made in and may go into.
- `text`, `length`: the text, UTF-8, as it is to read: no markup, no
  references - `<` is a `<`.

**RESULT**

The text node; null for text that is not UTF-8 or holds a NUL, and
without the memory.

**BEHAVIOR**

The text is copied into the document. Text put next to text by
`InsertHTMLNode` stays two nodes, as in the DOM; `FormatHTML` writes
them as one.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The node is the document's, placed or not, given back with it.
Nothing of `text` is kept.

**BUGS**

None known.

**SEE ALSO**

`CreateHTMLElement`, `InsertHTMLNode`

**EXAMPLES**

```zig
const label = "Next >";
const text = hb.CreateHTMLText(document, label, label.len) orelse return error.NoMemory;
_ = hb.InsertHTMLNode(button, text, null);
```

## DisposeHTMLDocument

A document and every node in it given back.

**SYNOPSIS**

```zig
fn DisposeHTMLDocument(hb: *HTMLBase, document: ?*html.Document) void
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `document`: what `ParseHTMLTagList` or `ReadHTMLFile` answered;
  null does nothing.

**RESULT**

None.

**BEHAVIOR**

Its pool goes in one: every node read or made for it, its strings,
the nodes taken out of its tree and those never placed in it, the
templates' contents and the shadow roots.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

No pointer into the document is good after it.

**BUGS**

None known.

**SEE ALSO**

`ParseHTMLTagList`, `ReadHTMLFile`

**EXAMPLES**

```zig
const document = hb.ParseHTMLTagList(text.ptr, text.len, null) orelse return;
defer hb.DisposeHTMLDocument(document);
```

## FindHTMLElement

The first element of a document's tree whose id is `id`, as `getElementById()` finds it.

**SYNOPSIS**

```zig
fn FindHTMLElement(hb: *HTMLBase, document: ?*const html.Document, id: [*:0]const u8) ?*html.Node
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `document`: the document; null finds nothing.
- `id`: the id, UTF-8; empty finds nothing.

**RESULT**

The element; null for none.

**BEHAVIOR**

Ids are compared byte for byte, capitals and all, in quirks mode
too. The tree is gone through in the order of the page from the
document's node - a fragment's, for a fragment -, so of two elements
with one id the first is found. A template's content and a shadow
root are trees of their own, not looked in; nor are nodes made and
not yet placed in the tree. Any element's `id` counts, of whatever
namespace.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The element is the document's.

**BUGS**

None known.

**SEE ALSO**

`QueryHTML`, `GetHTMLAttribute`

**EXAMPLES**

```zig
const menu = hb.FindHTMLElement(document, "menu") orelse return;
```

## FormatHTML

A node written out as the HTML standard serialises it, as `outerHTML`, or with `HTMLFF_CHILDREN` `innerHTML`, has it.

**SYNOPSIS**

```zig
fn FormatHTML(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize, flags: u32) usize
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `node`: any node; a document's node writes the whole page, its
  doctype included. Null writes nothing.
- `buffer`: where the text goes; null to only measure it.
- `size`: the buffer's size in bytes, its NUL included.
- `flags`: `HTMLFF_CHILDREN` - only what the node holds, not the
  node; `HTMLFF_SHADOW_ROOTS` - the shadow roots made serialisable
  (`shadowrootserializable`) written in their hosts as
  `<template shadowrootmode>`, as `getHTML({ serializableShadowRoots:
  true })` writes them. 0 for the node with what it holds.

**RESULT**

How long the whole text is in bytes, UTF-8, its NUL aside - more
than fits when the buffer was too small. 0, and an empty buffer,
without the memory.

**BEHAVIOR**

Elements are written by their qualified names, attributes in their
order with values in double quotes, `&`, the no-break space, `"`, `<`
and `>` escaped in them and all but `"` in text, but in `script`,
`style` and the other elements whose text is raw; void
elements without an end tag; a template's content inside it.
Comments, processing instructions and the doctype as the standard
writes them. The text read back by `ParseHTMLTagList` makes the same
tree, but where the standard says it may not - a `<p>` put into
another by `InsertHTMLNode`, say.

What fits is written, and a NUL after it whenever `size` is not 0;
a second call with a buffer of the answer plus one holds all of it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's. The room the walk keeps its place in is
the call's own, given back before it answers.

**NOTES**

The tree is walked without recursion: a page nested however deep
takes no more of the caller's stack.

**BUGS**

A document read as XML is written as HTML, not as XML: an empty
element gets an end tag, a namespace's declarations are not written,
and a CDATA section is written as the text it holds.

**SEE ALSO**

`HTMLText`, `ParseHTMLTagList`

**EXAMPLES**

```zig
const length = hb.FormatHTML(document.node, null, 0, 0);
const page: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return);
_ = hb.FormatHTML(document.node, page, length + 1, 0);
```

## GetHTMLAttribute

The value of an element's attribute, as `getAttribute()` reads it.

**SYNOPSIS**

```zig
fn GetHTMLAttribute(hb: *HTMLBase, element: ?*const html.Node, name: [*:0]const u8) ?[*:0]const u8
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `element`: the element; null, or another kind of node, has none.
- `name`: the attribute's qualified name, UTF-8 - `href`,
  `xlink:href`, `xml:lang`.

**RESULT**

Its value, UTF-8 with a NUL; null where it has none of that name.

**BEHAVIOR**

The name is matched against each attribute's prefix and local name
together, as written. On an HTML element of a document read as HTML
it is matched in any case of ASCII letters, as the attributes'
names there are all lower case; elsewhere - SVG's, MathML's, any of
an XML document - as given. Where two attributes have that name,
which only XML in two namespaces gives, the first is found. The
value's `length` in the node's `attributes` counts a NUL it may hold.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The value is the document's, good until the attribute is set again
or taken away, or the document is given back.

**BUGS**

None known.

**SEE ALSO**

`SetHTMLAttribute`, `FindHTMLElement`

**EXAMPLES**

```zig
const href = hb.GetHTMLAttribute(link, "href") orelse continue;
```

## HTMLText

A node's text as a reader of the page sees it, a block a line, as `innerText` reads it.

**SYNOPSIS**

```zig
fn HTMLText(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize) usize
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `node`: an element, a document's node, a fragment or a text node;
  null, or another kind of node, has no text.
- `buffer`: where the text goes; null to only measure it.
- `size`: the buffer's size in bytes, its NUL included.

**RESULT**

How long the whole text is in bytes, UTF-8, its NUL aside - more
than fits when the buffer was too small. 0, and an empty buffer,
without the memory.

**BEHAVIOR**

What the node holds is read as HTML's own rendering shows it, no
page's style asked: what it does not show is left out - the `head`,
scripts and styles, templates, `[hidden]`, a `dialog` not open, a
closed `details` but its summary, a select but its options, what an
image, a frame or a form control holds, SVG's text outside `<text>`.
White space is collapsed as CSS collapses it, and kept in `pre` and
its kin; a block is a line of its own, a paragraph has an empty line
before and after, `<br>` ends a line, a table's cells have a tab
between them and its rows a line each. A shadow root's slots read
the light nodes given to them. A node that is not shown, a `title` or
a `script`, reads as all the text in it, as it is; a text node as its
own text.

What fits is written, and a NUL after it whenever `size` is not 0,
so a buffer too small holds the text's start, cut perhaps inside a
character; a second call with a buffer of the answer plus one holds
all of it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's. The room the walk keeps its place in is
the call's own, given back before it answers.

**BUGS**

html.library 1.0 knows no page's style: an element a sheet hides,
or shows otherwise than HTML's rendering, reads as that rendering
shows it.

**SEE ALSO**

`FormatHTML`, `QueryHTML`

**EXAMPLES**

```zig
var title: [256]u8 = undefined;
_ = hb.HTMLText(hb.QueryHTML(document.node, "title"), &title, title.len);
```

## InsertHTMLNode

A node put into a parent before another of its children, or last, as `insertBefore()` puts it.

**SYNOPSIS**

```zig
fn InsertHTMLNode(hb: *HTMLBase, parent: *html.Node, node: *html.Node, before: ?*html.Node) bool
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `parent`: an element, a document's node, or a fragment - a
  template's content too.
- `node`: a node of the same document: made, taken out, or where it
  stands now.
- `before`: a child of `parent` to put it before; null for last.

**RESULT**

True when it is in; false where the DOM refuses it, and nothing is
changed.

**BEHAVIOR**

The node is taken from where it was, with all it holds, and put in.
A fragment's children go in its place, in their order, and the
fragment is left empty. Refused, as the DOM refuses it: a node of
another document; a node into itself or what it holds, a shadow
root's host and a template's included; `before` not a child of
`parent`; a document's node, or a doctype outside a document's node;
text, a second element or a second doctype in a document's node, or
an element before its doctype or a doctype after its element. The
document's `root` follows its node's element.

It does not do what the parser does: a `<p>` goes into a `<p>`, a
`<tr>` into a `<div>`, and `FormatHTML` writes them so - read back,
such markup makes another tree.

**CONTEXT**

- Waits: no.
- Interrupts: no; nothing is allocated.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

Nodes stay the document's wherever they are.

**BUGS**

A `select` does not choose again when options come or go.

**SEE ALSO**

`RemoveHTMLNode`, `CreateHTMLElement`, `CreateHTMLText`

**EXAMPLES**

```zig
// The first item to the end of its list.
_ = hb.InsertHTMLNode(list, list.first.?, null);
```

## ParseHTMLTagList

`length` bytes read into a new document, as the HTML standard reads a page with scripting off, or as XML.

**SYNOPSIS**

```zig
fn ParseHTMLTagList(hb: *HTMLBase, bytes: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*html.Document
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `bytes`, `length`: the page as it came, in any encoding.
- `tags`: `HTMLA_Charset` - the encoding the bytes came in as HTTP's
  `charset` names it, a label of the Encoding Standard's;
  `HTMLA_Address` - the address they came from, kept as the
  document's; `HTMLA_XML` - true to read them as XML; `HTMLA_Context`
  - an element of another document to read them inside, as a
  fragment. Null for none.

**RESULT**

The document; null without the memory. Bytes are never refused: what
is no HTML is read as the standard reads it, and XML that is not
well-formed is read up to where it breaks, `xml_error` saying why and
`error_line` and `error_column` where.

**BEHAVIOR**

The encoding is the byte order mark's, else the one `HTMLA_Charset`
names, else the one a `<meta>` names that the standard's prescan
finds in the first kilobytes - or, for XML, the XML declaration's -,
else UTF-8 where the bytes are that, else windows-1252: `charset` and
`charset_source` say which. A `<meta>` found later than the prescan
reads the bytes again in its encoding, as the standard does. One of
the Chinese, Japanese or Korean multi-byte encodings is read as
windows-1252, with `HTMLDF_UNREAD_CHARSET`.

The tree is built as the standard builds it with scripting off -
misnested formatting closed, tables' strays fostered out, `<svg>` and
`<math>` in their namespaces, `<noscript>`'s children read as markup -
and a `<template shadowrootmode>` becomes its parent's shadow root.
`quirks` is what the doctype says. With `HTMLA_Context` the document
holds what the bytes make inside that element, as `innerHTML` reads
them: its node is a fragment, `HTMLDF_FRAGMENT` is set, and `root` is
null. As XML the bytes are read by XML 1.0 and its namespaces, the
internal subset's entities and defaults included; the 2125 references
HTML names are read in a document whose doctype names XHTML or
MathML, as the standard asks; no external entity is fetched.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The document is the caller's, given back with
`DisposeHTMLDocument`. Nothing of `bytes`, the tags' strings or the
context is kept.

**NOTES**

It reads without recursion, in memory of its own: a page nested
however deep takes no more of the caller's stack.

**BUGS**

None known.

**SEE ALSO**

`ReadHTMLFile`, `DisposeHTMLDocument`, `FormatHTML`

**EXAMPLES**

```zig
const tags = [_]utility.TagItem{
    .{ .tag = html.HTMLA_Charset, .data = @intFromPtr(charset) },
    .{},
};
const document = hb.ParseHTMLTagList(body.ptr, body.len, &tags) orelse return error.NoMemory;
defer hb.DisposeHTMLDocument(document);
```

## QueryHTML

The first element at or under `from` that a CSS selector names, as `querySelector()` finds it.

**SYNOPSIS**

```zig
fn QueryHTML(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8) ?*html.Node
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `from`: where to look: a document's node, a fragment, an element;
  null, or another kind of node, finds nothing.
- `selector`: a selector list in CSS's words, UTF-8 - `nav >
  a[href^="https:"]`, `li:nth-child(2 of .done)`, `:has(> img)`.

**RESULT**

The first such element in the order of the page; null for none, for
a selector that is none, without css.library 1.3, and without the
memory.

**BEHAVIOR**

The selector is read and matched by css.library - every selector
it reads, `:has()`, `:is()`, `:nth-child(An+B of S)` and the
namespaces' `|` included - against the elements of the tree `from`
is in, as each stands: its names in HTML's case or XML's, its
attributes, its place among its siblings, `:lang()` and `:dir()`,
and the states HTML gives a page nobody has touched (`:checked`,
`:disabled`, `:link`, `:placeholder-shown`, `:open` ...; never
`:hover`, `:focus`, `:target` or `:visited`). What it names may lie
above `from` - `div p` asked of a `p`'s parent finds that `p` in any
`div` -, but only elements at or under `from` are found, `from`
itself among them. `:scope` is `from`, or the root where `from` is a
document. The document's quirks make classes and ids match in any
case, as in a browser.

A template's content and a shadow root are trees of their own: asked
of the document, nothing in them is found; asked of the content or
the root itself, what is in it is. Where the selector asks what
comes after an element - `:has()`, `:nth-last-child(... of S)` - the
whole tree is walked once before, so finding takes twice as long.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The element is the document's. css.library is opened for the call,
and what it is given closed before it answers.

**NOTES**

css.library's cascade does the matching: each element looked at is
given its style with no sheet, which is most of the time a query
takes.

**BUGS**

A selector that names nothing for want of memory is not told from
one that names nothing.

**SEE ALSO**

`QueryHTMLAll`, `FindHTMLElement`, css.library/`MatchSelector`

**EXAMPLES**

```zig
const title = hb.QueryHTML(document.node, "head > title") orelse return;
const length = hb.HTMLText(title, &buffer, buffer.len);
```

## QueryHTMLAll

The elements at or under `from` that a CSS selector names, in the order of the page, as `querySelectorAll()` finds them.

**SYNOPSIS**

```zig
fn QueryHTMLAll(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8, into: ?[*]*html.Node, room: u32) u32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `from`: where to look, as `QueryHTML` takes it.
- `selector`: a selector list in CSS's words, UTF-8.
- `into`: where the elements go; null to only count them.
- `room`: how many `into` holds.

**RESULT**

How many elements the selector names - more than `room` where they
did not all fit, the first `room` of them in `into`; 0 for none, for
a selector that is none, without css.library 1.3, and without the
memory.

**BEHAVIOR**

As `QueryHTML`'s, all the elements found: a second call with room
for the answer has them all.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

`into` is the caller's; the elements are the document's.

**BUGS**

As `QueryHTML`'s.

**SEE ALSO**

`QueryHTML`, `FindHTMLElement`

**EXAMPLES**

```zig
var links: [64]*html.Node = undefined;
const count = hb.QueryHTMLAll(document.node, "a[href]", &links, links.len);
for (links[0..@min(count, links.len)]) |link| use(hb.GetHTMLAttribute(link, "href").?);
```

## ReadHTMLFile

A file read into a new document, as `ParseHTMLTagList` reads bytes.

**SYNOPSIS**

```zig
fn ReadHTMLFile(hb: *HTMLBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*html.Document
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `name`: the file, as dos.library names one.
- `tags`: as `ParseHTMLTagList` takes them.

**RESULT**

The document; null when the file cannot be read - `IoErr()` says
why - or without the memory.

**BEHAVIOR**

The file is read to its end into memory that grows as it fills, so a
stream with no size - a pipe, a console - is read as a file is, then
read as `ParseHTMLTagList` reads bytes. The file's name is not the
document's address: `HTMLA_Address` gives one.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process: dos.library's calls need one.

**OWNERSHIP**

The document is the caller's, given back with
`DisposeHTMLDocument`. The file is closed and its bytes given back
before the call answers.

**BUGS**

None known.

**SEE ALSO**

`ParseHTMLTagList`, `DisposeHTMLDocument`

**EXAMPLES**

```zig
const book = hb.ReadHTMLFile("Work:Book/chapter1.xhtml", &.{
    .{ .tag = html.HTMLA_XML, .data = 1 },
    .{},
}) orelse return error.Unreadable;
defer hb.DisposeHTMLDocument(book);
```

## RemoveHTMLNode

A node taken out of its parent, with all it holds, as `remove()` takes it.

**SYNOPSIS**

```zig
fn RemoveHTMLNode(hb: *HTMLBase, node: *html.Node) void
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `node`: the node; one in no parent stays as it is.

**RESULT**

None.

**BEHAVIOR**

The node is placed nowhere, what it holds with it, and may go in
again with `InsertHTMLNode`. Taking out the root element leaves the
document's `root` null.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The node stays the document's, its memory given back with the
document's.

**BUGS**

A `select` does not choose again when an option goes.

**SEE ALSO**

`InsertHTMLNode`, `DisposeHTMLDocument`

**EXAMPLES**

```zig
while (hb.QueryHTML(document.node, "script")) |script| hb.RemoveHTMLNode(script);
```

## SetHTMLAttribute

An element's attribute set to a value, as `setAttribute()` sets it, or taken away, as `removeAttribute()` takes it.

**SYNOPSIS**

```zig
fn SetHTMLAttribute(hb: *HTMLBase, element: *html.Node, name: [*:0]const u8, value: ?[*:0]const u8) bool
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `element`: the element.
- `name`: the attribute's qualified name, UTF-8.
- `value`: its value, UTF-8; null to take the attribute away.

**RESULT**

True when it is set, or is no longer there; false for a node that is
no element, a name no attribute can have, a value that is not UTF-8,
and without the memory.

**BEHAVIOR**

The attribute is found as `GetHTMLAttribute` finds it; where there is
one, its value is replaced and it keeps its place. Where there is
none, one in no namespace is added after the others, its name put in
lower case on an HTML element of a document read as HTML. A name may
hold any character but white space, NUL, `/`, `=` and `>`, as the
DOM has it now. Taking away an attribute that is not there does
nothing.

What depends on the attribute follows at once: `FindHTMLElement`
finds the new `id`, `QueryHTML` matches the new `class`, and a
template's `shadowrootmode` - read only by the parser - does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Task will do.

**OWNERSHIP**

The value is copied into the document; the old one's room stays the
document's until it is given back.

**BUGS**

A `select` does not choose again when an option's `selected`
changes; `:checked` follows the attributes as they are.

**SEE ALSO**

`GetHTMLAttribute`, `CreateHTMLElement`

**EXAMPLES**

```zig
_ = hb.SetHTMLAttribute(link, "href", "https://example.org/");
_ = hb.SetHTMLAttribute(link, "target", null);
```
