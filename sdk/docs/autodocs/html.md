# html.library

html.library's functions: a page's bytes read into a tree as the HTML
standard reads them, or as XML, looked through, changed and written
out again, and laid out and drawn as a page (sdk.html). Open it with
OpenLibrary("html.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [AbortLayout](#abortlayout) - A layout of the page under way on another task stopped as soon as it can, and every one after it at once, until they are let be again.
- [ActivateNode](#activatenode) - A press - a click, a tap - on a page: what a browser does by default with no script.
- [AnimatePage](#animatepage) - A frame of the page's CSS animations and transitions at the time now: what they move styled again, and drawn again.
- [CreateHTMLElement](#createhtmlelement) - A new element of HTML's in a document, placed nowhere yet, as `createElement()` makes one.
- [CreateHTMLText](#createhtmltext) - New text in a document, placed nowhere yet, as `createTextNode()` makes it.
- [CreatePageTagList](#createpagetaglist) - A document made a page, to be laid out, drawn and asked what is where.
- [DisposeHTMLDocument](#disposehtmldocument) - A document and every node in it given back.
- [DisposePage](#disposepage) - A page given back, its document left as it is.
- [DrawMediaFrame](#drawmediaframe) - The picture a video's film is at drawn into the program's window, while the video is in picture in picture.
- [DrawPage](#drawpage) - The part `area` of a page drawn into a RastPort.
- [DrawPageTagList](#drawpagetaglist) - The part `area` of a page drawn into a RastPort, as `DrawPage` draws it - all of it, or only what scrolls with the page, or only what is bound to the viewport.
- [FieldMarkText](#fieldmarktext) - The text marked in the text field with the focus: what a copy takes and a cut takes out.
- [FieldValue](#fieldvalue) - A field's value as the user left it.
- [FindHTMLElement](#findhtmlelement) - The first element of a document's tree whose id is `id`, as `getElementById()` finds it.
- [FocusNode](#focusnode) - The element of the page with the focus: the one `PageKey` gives keys to, as `:focus` styles it.
- [FormSubmission](#formsubmission) - What the last `ActivateNode` or `PageKey` that answered `HTMLACT_SUBMIT`, `HTMLACT_FILE` or `HTMLACT_LINK` asks of the program: a form to send, a file field that wants files, a link to follow.
- [FormatHTML](#formathtml) - A node written out as the HTML standard serialises it, as `outerHTML`, or with `HTMLFF_CHILDREN` `innerHTML`, has it.
- [GetHTMLAttribute](#gethtmlattribute) - The value of an element's attribute, as `getAttribute()` reads it.
- [HTMLText](#htmltext) - A node's text as a reader of the page sees it, a block a line, as `innerText` reads it.
- [HitPage](#hitpage) - What is at a point of a page: the element, the place in its text, the link.
- [InsertFieldText](#insertfieldtext) - Text put into the text field with the focus as typing it would put it, laid out once: a paste.
- [InsertHTMLNode](#inserthtmlnode) - A node put into a parent before another of its children, or last, as `insertBefore()` puts it.
- [LayoutPage](#layoutpage) - A page styled and laid out for a viewport of `width` by `height` pixels.
- [MarkField](#markfield) - Text marked in the field with the focus by the pointer - dragged over, pressed with Shift held, pressed twice or three times - as a browser marks it.
- [MarkPage](#markpage) - The text from one place to another marked, or nothing marked.
- [MediaFrameSize](#mediaframesize) - The natural size of a video's film: HTML's `videoWidth` and `videoHeight`.
- [MovedPart](#movedpart) - Whether the last change to a page moved or faded only its boxes that move, drawn apart from the rest (`DrawPageTagList`'s `HDPL_MOVING`): the pieces of the page a program keeps stay as they are.
- [NodeBox](#nodebox) - Where an element is on a page, as a browser's `getBoundingClientRect` has it.
- [NodeScroll](#nodescroll) - Where a box that scrolls what it holds, or the viewport, is scrolled to, and how far it may be.
- [PageKey](#pagekey) - A key given to the element of a page with the focus: what a browser does by default with no script.
- [PagePrefsChanged](#pageprefschanged) - Reads the user's settings of captions again for a page, and asks again which of its links were visited.
- [PageSize](#pagesize) - How large the page laid out is, in pixels.
- [PageStale](#pagestale) - Whether parts of the page with `content-visibility: auto` came near the view since it was laid out, and wait to be laid out; or a scroll moved what an animation on a scroll or view timeline shows (since 1.14).
- [PageText](#pagetext) - The text of a page from one place to another, as it reads.
- [ParseHTMLTagList](#parsehtmltaglist) - `length` bytes read into a new document, as the HTML standard reads a page with scripting off, or as XML.
- [PointPage](#pointpage) - The pointer told the page as it moves over it: what it is over of the controls the page draws itself - a `<video>`'s or an `<audio>`'s - drawn as Chrome draws it under the pointer.
- [QueryHTML](#queryhtml) - The first element at or under `from` that a CSS selector names, as `querySelector()` finds it.
- [QueryHTMLAll](#queryhtmlall) - The elements at or under `from` that a CSS selector names, in the order of the page, as `querySelectorAll()` finds them.
- [ReadHTMLFile](#readhtmlfile) - A file read into a new document, as `ParseHTMLTagList` reads bytes.
- [RemoveHTMLNode](#removehtmlnode) - A node taken out of its parent, with all it holds, as `remove()` takes it.
- [ResizeNode](#resizenode) - A box resized by its resizer (`resize`) - pressed, then dragged with the button held - as Blink resizes it.
- [RevealNode](#revealnode) - Where to scroll to show an element: the boxes inside the viewport that scroll it scrolled there now, and the viewport's place given back for the program to scroll it to.
- [ScrollNode](#scrollnode) - A box that scrolls what it holds, or the viewport, scrolled.
- [ScrollTarget](#scrolltarget) - What a wheel or a key scrolling by (`dx`, `dy`) at (`x`, `y`) scrolls, and where to: the place the program then scrolls it to.
- [SetBarState](#setbarstate) - A part of the scroll bars of a box in the page given a state - under the pointer, pressed - as a program's pointer goes over them, drawn as Chrome draws its own.
- [SetFieldValue](#setfieldvalue) - A field's value set by the program: the files a file field holds, a value the program kept from before.
- [SetHTMLAttribute](#sethtmlattribute) - An element's attribute set to a value, as `setAttribute()` sets it, or taken away, as `removeAttribute()` takes it.
- [SetNodeState](#setnodestate) - States given to an element, or taken from it: the one the pointer is over, the one pressed, the one with the focus, the one gone to.
- [TargetText](#targettext) - The text a URL's text directives name (`#:~:text=`) found on the page and marked `::target-text`.

## AbortLayout

A layout of the page under way on another task stopped as soon as it can, and every one after it at once, until they are let be again.

**SYNOPSIS**

```zig
fn AbortLayout(hb: *HTMLBase, page: *html.Page, abort: bool) void
```

**SINCE**

1.17. LVO -168.

**INPUTS**

- `page`: what `CreatePageTagList` made.
- `abort`: true to stop the page's layouts, false to let them be
  laid out again.

**RESULT**

None.

**BEHAVIOR**

While `abort` is set, a call that styles or lays the page out stops
before the next element it styles or the next block it lays out:
`LayoutPage` returns `HTMLERR_ABORTED`; `SetNodeState`,
`ActivateNode`, `PageKey`, `SetFieldValue` and `AnimatePage`, where
what they change lays the page out again, return what they return
where memory runs out. The page then has nothing to draw and nothing
to ask of until it is laid out again, as after `HTMLERR_NOMEM`.

A call under way on another task when `abort` is set stops so: the
task that waits for the page - to give it back, or to lay it out at
another size - waits for an element or a block, not for the whole of
a layout (GitHub's pages took 20 s and more on a NUC before
html.library 1.17). The setting is the page's until it is changed: a
layout asked for while it is set stops at once, so a stop asked for
just before the other task begins is not lost.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken - it is the one call that may be made while
  another task lays the page out.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

The other task sees the setting at its next element or block; on a
machine with several processors that is soon after the call returns,
not at once. Each call also stops at that point where it is made on
the task that lays the page out.

**BUGS**

None known.

**SEE ALSO**

`LayoutPage`, `DisposePage`

**EXAMPLES**

```zig
// The layout process let go of the page in a moment, not a layout.
hb.AbortLayout(page, true);
sys.ObtainSemaphore(&lock);
hb.DisposePage(page);
sys.ReleaseSemaphore(&lock);
```

## ActivateNode

A press - a click, a tap - on a page: what a browser does by default with no script.

**SYNOPSIS**

```zig
fn ActivateNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) u32
```

**SINCE**

1.6. LVO -124.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: what was pressed - `HitPage`'s `node`, the innermost
  element at the point, or a text in it -; null for none.
- `x`, `y`: where, in pixels on the page, as `HitPage` takes them.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

- `HTMLACT_NONE`: nothing happened.
- `HTMLACT_CHANGED`: the page changed; `damage` says where.
- `HTMLACT_SUBMIT`: a form is to be sent - `FormSubmission` says
  where and what.
- `HTMLACT_FILE`: a file field wants files: the program asks the
  user for them and gives their names to `SetFieldValue`.
- `HTMLACT_LINK`: a link is followed - `FormSubmission`'s `address`.

**BEHAVIOR**

The focus goes to what was pressed where that takes it - a link, a
field, a button, a details' summary, an element with a `tabindex` -,
else to the nearest element it is in that takes it, else nowhere;
`:focus` matches it from now on - `:focus-visible` too in a field
typed into, a line of text or a textarea, but elsewhere only once a
key is given, as Blink shows the focus (since 1.42). Then, by what
was pressed:
- a checkbox is ticked or unticked, a radio button chosen and the
  others of its group no more; a range set to the point;
- a text field gets the caret at the character nearest the point,
  drawn in its `caret-color`;
- a `<label>` does what a press on its field does, and gives it the
  focus;
- a `<details>`' summary opens it or closes it;
- an option of a list is chosen - one more of a list of several;
- a select of one line opens its list, under it in the top layer,
  `:open` matching the select; a press on an option there chooses
  it and closes the list, a press elsewhere closes it too;
- a submit button sends its form: its fields are checked first, as
  their `required`, `pattern`, `min`, `max`, `step`, `minlength` and
  types ask, unless the form says `novalidate` or the button
  `formnovalidate`; with one not valid nothing is sent, the focus
  goes to the first of them and all the form's fields are shown as
  `:user-invalid` or `:user-valid`. A form with `method=dialog`
  closes the dialog it is in instead;
- a reset button gives its form's fields their first values back;
- a button with `commandfor` does its `command` to the element it
  names - `show-modal`, `close` or `request-close` to a `<dialog>`,
  `toggle-popover`, `show-popover` or `hide-popover` to a popover -,
  one with `popovertarget` its `popovertargetaction`;
- a link is followed;
- on a `<video>`'s or an `<audio>`'s controls (since 1.58), each
  does what Chrome's does: the play button, or a video's picture,
  plays it or pauses it, the volume's mutes it - a film that has
  sound -, a press on the timeline moves it there, the menu's button
  (⋮) opens its menu of captions, where it has text tracks; full
  screen is drawn but does nothing. A press while the element is
  still held by the one before - `:active` given it at that press and
  not yet taken away - is the pointer dragged: one that began on the
  timeline moves the film to the point across it, as Chrome's
  timeline follows a drag, any other does nothing. A program calls
  it as the button goes down on one, and again for each place it is
  dragged to.

A modal dialog and a popover showing are in the page's top layer:
laid out against the viewport and drawn above all the page, in the
order shown, each over its `::backdrop`; `:modal` and
`:popover-open` match them. A modal dialog gets the focus as shown -
what in it says `autofocus`, else the first that takes it - and
gives it back as it closes; the page under it is inert: a press
there does nothing, Tab keeps to it. A press outside the `auto`
popovers hides them - but the one it is in, or whose button it is
on, and those that one was shown from -, and closes a modal dialog
that says `closedby=any`; showing an `auto` popover hides the others
but those it is in.

Where the page changed it is styled and laid out again, and `damage`
is the whole page.

Since 1.61 the point is taken into what was pressed as it is drawn,
as Chrome 158 takes it: back through the transforms of the boxes it
is in and its own - a `<foreignObject>`'s place in its `<svg>` among
them - where a range is set, a text field's caret placed, an image
button's point sent, and a press found in or out of a popover or a
dialog.

**CONTEXT**

- Waits: as `LayoutPage` waits, where it lays the page out.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

What `FormSubmission` gives stays the page's until the next
`ActivateNode` or `PageKey`.

**NOTES**

A file field's `multiple` and `accept` say how many files, and of
what kind, the program asks for (`GetHTMLAttribute`). Without the
memory to lay the page out again, it has nothing to draw until the
next `LayoutPage`, and the answer is `HTMLACT_CHANGED`.

**BUGS**

None known.

**SEE ALSO**

`PageKey`, `FormSubmission`, `FieldValue`, `SetFieldValue`,
`HitPage`, `SetNodeState`

**EXAMPLES**

```zig
var hit: html.Hit = .{};
_ = hb.HitPage(page, px, py, &hit);
var damage: graphics.Rect = .{};
switch (hb.ActivateNode(page, hit.node, px, py, &damage)) {
    html.HTMLACT_CHANGED => redraw(damage),
    html.HTMLACT_SUBMIT, html.HTMLACT_LINK => {
        var s: html.Submission = .{};
        if (hb.FormSubmission(page, &s)) go(s.address, s.body, s.body_length);
    },
    else => {},
}
```

## AnimatePage

A frame of the page's CSS animations and transitions at the time now: what they move styled again, and drawn again.

**SYNOPSIS**

```zig
fn AnimatePage(hb: *HTMLBase, page: *html.Page, damage: *graphics.Rect) u32
```

**SINCE**

1.12. LVO -160.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

How long until the next frame is due, in microseconds: a sixtieth of
a second while an animation or a transition runs - one waiting for
its delay too -; 0 where none does, and for a page not laid out.
Since 1.75 also as long as till the `<meta http-equiv=refresh>` of
one of its frames' documents is due: the call that comes after shows
that frame's document again, or where it names, as Chrome 159 does,
and the page is drawn again (the page's own refresh is the
program's: `HPA_Refresh`).

**BEHAVIOR**

The page's time is timer.device's E-clock, in seconds since the page
was made (`CreatePageTagList`). An element's animations begin as it
is first styled with their names in `animation-name` - a name it
keeps as its style changes goes on where it was -, and stand still
while `animation-play-state` pauses them; its transitions start as a
state given it (`SetNodeState`, `ActivateNode`, `PageKey`) changes
its style, and, as the page is laid out the first time, from its
starting style (`@starting-style`). css.library 1.17 interpolates the
values; an older one runs none.

Each call styles again the elements whose animations or transitions
ran at the last frame, at the time now, as a state given each would:
where only what is drawn changed - a colour, an opacity, a transform
-, their boxes are painted again, and the damage is where what is
drawn changed (since 1.16, as `SetNodeState` finds it); where a
size or a place changed, the page is laid out again at the size it
has, and the program reads `PageSize` again. A transition a state
started is shown at once, from where it starts, by the call that
gave the state.

A program shows the page's motion by calling it on a timer - after
`LayoutPage`, and after each call that gave a state, while the last
answer was not 0 -, and drawing the damage (`DrawPage`). The page
keeps the styles of the frames it painted again until it is styled
whole: every 600 frames it is laid out again, which gives them back.

`prefers-reduced-motion: reduce` holds where the page was made with
`HPA_ReducedMotion`: the page's own rules choose what moves less.

Since 1.58 each call plays the page's films and sounds on, where it
was made with `HPA_Media`: where a film put up a new picture, the
damage is its box - the program draws it again (`DrawPage`), and the
film draws its picture -; where its controls changed - a new second
in their time, a fade, hidden 2.5 seconds after it plays as Chrome
hides them -, the page is painted again; where it ended, paused at
its end (`:paused`), the page is laid out again. While one plays the
next frame is due at its next picture: as often as its pictures a
second say.

**CONTEXT**

- Waits: yes, where the page is laid out again: a picture or a font
  the page names may be fetched.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

None.

**NOTES**

Animations on a scroll or view timeline (`animation-timeline:
scroll()`, `view()`) are not run: they stand at their start.

**BUGS**

Where what moved is moved by a scroll - in a box that scrolls, fixed
to the viewport or sticky -, or where something on the page reads
what is drawn under it, the damage is the whole page, even where one
box moved; before 1.16 it always was.

**SEE ALSO**

`LayoutPage`, `DrawPage`, `SetNodeState`, `PageSize`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
const next = hb.AnimatePage(page, &damage);
if (damage.max_x > damage.min_x) redraw(damage);
if (next != 0) wakeIn(next);
```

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

## CreatePageTagList

A document made a page, to be laid out, drawn and asked what is where.

**SYNOPSIS**

```zig
fn CreatePageTagList(hb: *HTMLBase, document: *html.Document, tags: ?[*]const utility.TagItem) ?*html.Page
```

**SINCE**

1.1. LVO -76.

**INPUTS**

- `document`: the document, read by `ParseHTMLTagList` or
  `ReadHTMLFile`, or built.
- `tags`:
  - `HPA_Screen` - a `*const html.Screen`: what the page is shown on,
    its dots per inch, its ground and its colours (96, white,
    css.library's).
  - `HPA_Fetch` - a `*const html.FetchHook`: how what the page names
    - its style sheets, its pictures - is fetched (nothing is).
  - `HPA_UserSheet` - `[*:0]const u8`: a style sheet of the user's,
    between the system's and the page's (none).
  - `HPA_Look` - `HTMLLOOK_SYSTEM` or `HTMLLOOK_STANDARD`: the look
    of a page that brings none of its own (`SYSTEM`).
  - `HPA_ReducedMotion` - `bool`: the user wants less motion, and
    `prefers-reduced-motion: reduce` holds (false). Since 1.12.
  - `HPA_Media` - `bool`: the page plays the films and sounds its
    `<video>` and `<audio>` elements name (false). Since 1.58.
  - `HPA_PictureInPicture` - a `*const html.PictureInPictureHook`:
    how the program shows a video's film in a window of its own
    (none). Since 1.65.
  - `HPA_Download` - a `*const html.DownloadHook`: how the program
    saves a film or a sound (none). Since 1.65.
  - `HPA_CaptionSettings` - a `*const html.CaptionSettingsHook`: how
    the program opens the user's settings of captions (none). Since
    1.65.
  - `HPA_CorsFetch` - a `*const html.CorsFetchHook`: how a picture of
    another origin is fetched in CORS mode - a `shape-outside` image
    - (none: such a picture is not had). Since 1.74.
  - `HPA_Refresh` - a `*const html.RefreshHook`: what the program
    does with the page's `<meta http-equiv="refresh">`, told once the
    page is first laid out (none: the element does nothing). Since
    1.75.
  - `HPA_ScrollParts` - `bool`: `HitPage` tells scroll markers and
    scroll buttons by their own `Hit.part`, `HTMLHP_SCROLL_MARKER`
    and `HTMLHP_SCROLL_BUTTON_*` (default false: `HTMLHP_CONTENT`).
    Since 1.78.
  - `HPA_Visited` - a `*const html.VisitedHook`: which of the page's
    links the user visited, for `:visited`, asked once per link with
    its address read against the page's, until the page is styled
    anew (none: only a link whose `href` is empty is). Since 1.78.

**RESULT**

The page, not yet laid out; null without the memory, or without
css.library 1.25, diskfont.library 1.19 or graphics.library 0.61.

**BEHAVIOR**

The page's style sheets are read: the system's - the HTML
standard's rendering rules, and those of quirks mode where the
document is in it -, the user's, and the page's own in the order of
its tree - its shadow trees' in theirs, since 1.52 -, each `<style>`
and each `<link rel="stylesheet">` the hook fetches, its address
read against the page's address and its `<base>` and kept with it:
the pictures the sheet names are read against it. They are styled and laid out by `LayoutPage`, which may
be called again for another viewport.

The pictures its `<img>` elements and its backgrounds name are
fetched through the same hook as `LayoutPage` first lays them out or
paints them, made pictures by datatypes.library - any kind it reads,
from the bytes -, and kept with the page until `DisposePage`. A
`data:` address's picture is read without the hook, and since 1.59
made on a page that has none too, an inline `svg`'s drawing among
them.

Since 1.58, made with `HPA_Media`, the page plays the films and
sounds its `<video>` and `<audio>` elements name - `src`, else the
first `<source>` whose `type` and `media` fit that can be had -:
each fetched through the same hook as the page is first laid out
(not one with `preload="none"` until it is played), made an object
by datatypes.library - a film of videocodec.datatype 1.3, a sound of
sound.datatype -, which plays it on a process of its own, its sound
through audio.device, until `DisposePage`. One plays by itself
(`autoplay`) only where it is `muted`, as Chrome lets a page play
one; `loop` plays it again and again. A video is laid out at its
film's size, its poster shown until it is played.

Since 1.65 the menu of a film's controls does what the program's
hooks do: Picture in picture shows a video's film in the program's
window (`HPA_PictureInPicture`), the element meanwhile drawn as
Chrome 159 draws it - black, its poster blurred grey behind "Playing
in picture-in-picture" -, the row then "Exit picture-in-picture";
Download, offered for a film or a sound not had from a file -
`http:`, `https:`, `data:`, as Chrome offers it -, hands its address
and the name Chrome suggests to the program (`HPA_Download`); the
list of captions' Caption settings opens the user's settings
(`HPA_CaptionSettings`). The hooks must last as long as the page.

A page with no look of its own - no style sheet, no `style`
attribute, no colour from its attributes (`bgcolor`, `text`, a
link's colours, `<font color>` ...) - is shown under
`HTMLLOOK_SYSTEM` in the system's look for documents, as
text.datatype shows a Markdown file: GitHub's spaces and colours, in
the fonts font.prefs names for documents and their listings
(DOCUMENT and CODE, else DEFAULT and FIXED), `medium` the document
font's em, and dark where the user prefers a dark scheme. A page
with a look of its own is shown on the standard's defaults it was
written against, as a browser shows it; under `HTMLLOOK_STANDARD`
every page is.

A ground whose brightness is below the half tells the page the user
prefers a dark scheme (`prefers-color-scheme: dark`). Where the page
gives no background, it is drawn on the `Canvas` colour of its
root's scheme, as a browser draws it: white on a page that names no
scheme, the palette's dark `Canvas` on one that allows a dark scheme
(`color-scheme: light dark`) for a user who prefers it. Since 1.59 a
page whose root element is SVG's `<svg>` - an SVG file read with
`HTMLA_XML`, as svg.datatype 1.18 draws one whose `<foreignObject>`s
hold something - has no canvas of its own: `DrawPage` leaves what
it does not draw as the RastPort holds it, the root's own background
drawn still.

The page has a time, from timer.device's E-clock, in seconds since
it was made: its CSS animations begin as their elements are first
styled, its transitions as a style changes, and `AnimatePage` shows
them as the time goes on. Without timer.device it stands still at 0.

Since 1.52 the shadow trees the page gives its elements (`<template
shadowrootmode>`) are laid out, as Chrome lays them out: each in
place of its host's children - the flat tree of CSS Scoping 1 -, a
`<slot>` showing the host's children assigned to it - those whose
`slot` names it, the first slot of a name taking them, white space
too -, else its own, and a host's child assigned to no slot not at
all. Each tree is styled by its own `<style>` and `<link
rel="stylesheet">` sheets (css.library 1.25's `CSSA_Tree`): its
elements by those alone, its host by their `:host` rules and what is
in its slots by their `::slotted()` rules besides the host's tree's,
its `part`s by the outer trees' `::part()` rules; what is in a tree
inherits from where the flat tree puts it. Counters, quotes, the
first line and letter, `:hover`, `:active` and `:focus-within`
follow the flat tree; a host has the focus of an element in its tree
(`:focus`, not `:focus-visible`), Tab goes through each tree in its
host's place and through a slot's elements in the slot's, a host
whose root delegates the focus gives it to its first field; a field
in a tree belongs to a form of that tree alone, and an `id` in one is
no target of the page's address.

Since 1.66 the captions of a page made with `HPA_Media` are shown as
the user set them - `ENV:Sys/captions.prefs`, which Prefs' Captions
page writes (`sdk.prefs.captions`) -, over what the page's `::cue`
rules give them, `!important` too, as Chrome 159's caption settings
are: their size in percent of the size the video gives its cues,
their family, their text's colour and opacity, the colour and
opacity behind their lines, their edge - Chrome's shadows for raised,
depressed, uniform and drop shadow -, and the colour behind the whole
of each cue. What the file leaves out, and a colour's opacity alone,
is as the page has it; `::cue()` rules of what is in a cue are over
them, as in Chrome. The file is read as the page is made: settings
changed later are seen by the next page made.

Since 1.51 text whose style asks for it (`hyphens: auto`) is
hyphenated by its language - the `lang` of the nearest element over
it, else the document's `<meta http-equiv="content-language">` - as
locale.library 1.10's `Hyphenate` finds its patterns in
LOCALE:Hyphenation, and as Chrome breaks it: the word that overflows
a line broken at its last place where a part and its hyphen fit.
Without locale.library 1.10, or patterns for the language, it is
not.

**CONTEXT**

- Waits: yes: a style sheet is fetched through the hook, the
  libraries are opened, and `ENV:Sys/font.prefs` is read for the
  system's look, `ENV:Sys/captions.prefs` for a page that plays
  films.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the document.
- Process: a Process, for the libraries that load from the disk.

**OWNERSHIP**

The page is the caller's until `DisposePage`, and keeps css.library,
diskfont.library, graphics.library, utility.library and timer.device
open until then, datatypes.library from its first picture, and
locale.library from its first word hyphenated (1.51). It reads the
document as it is laid out: the document must last as long as the
page, and must not be changed while a page call runs. The screen,
the hook and the user's sheet are copied or held as the call gives
them: the hook must last as long as the page.

**NOTES**

A page keeps the fonts it opens, and the families it found on
FONTS:, until `DisposePage`: a font installed, or font.prefs changed,
while it is open is seen by the next page made. So with its
pictures: a picture changed where its address names it is seen by
the next page.

A page on a screen of more dots to the inch is not yet drawn larger:
a CSS pixel is a pixel.

**BUGS**

None known.

**SEE ALSO**

`DisposePage`, `LayoutPage`, `DrawPage`, `ParseHTMLTagList`

**EXAMPLES**

```zig
const screen = html.Screen{ .ground = 0xFF101010 };
const tags = [_]utility.TagItem{
    .{ .tag = html.HPA_Screen, .data = @intFromPtr(&screen) },
    .{},
};
const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
defer hb.DisposePage(page);
if (hb.LayoutPage(page, 800, 600) != html.HTML_OK) return error.NoMemory;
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

## DisposePage

A page given back, its document left as it is.

**SYNOPSIS**

```zig
fn DisposePage(hb: *HTMLBase, page: ?*html.Page) void
```

**SINCE**

1.1. LVO -80.

**INPUTS**

- `page`: what `CreatePageTagList` made, or null.

**RESULT**

None.

**BEHAVIOR**

The page's boxes, its lines and what it draws are freed, its fonts
closed, its style sheets and its cascade given back to css.library,
and the libraries it opened closed. The document is not touched.
Null does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken.
- Process: a Task will do.

**OWNERSHIP**

The page is gone after the call; what `HitPage` gave of it - nodes
- is the document's and stays.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreatePageTagList`, `DisposeHTMLDocument`

**EXAMPLES**

```zig
hb.DisposePage(page);
hb.DisposeHTMLDocument(document);
```

## DrawMediaFrame

The picture a video's film is at drawn into the program's window, while the video is in picture in picture.

**SYNOPSIS**

```zig
fn DrawMediaFrame(hb: *HTMLBase, page: *html.Page, node: *const html.Node, rp: ?*graphics.RastPort, x: i32, y: i32, width: i32, height: i32) u32
```

**SINCE**

1.65. LVO -204.

**INPUTS**

- `page`: a page made with `HPA_Media` and `HPA_PictureInPicture`.
- `node`: the `<video>` the program's `PictureInPictureHook` was
  called for.
- `rp`: where to draw - the program's window's RastPort -; null where
  the program closed its window.
- `x`, `y`, `width`, `height`: the box to draw in, in `rp`'s pixels.

**RESULT**

The microseconds until the film's next picture - its frame's while it
plays (a 30th of a second where it does not say), a quarter of a
second while it stands, as it may be played or moved by its controls
on the page meanwhile -: when to draw it again. 0 where the element
is not in picture in picture: nothing is drawn, and the program
closes its window. 0 for a null `rp`.

**BEHAVIOR**

The picture the film is at is drawn scaled into the box, its shape
kept, in its middle - the rest of the box left as it is, which the
program fills (Chrome's window is black there) -, as the film's
object draws it on the page. Where the film has no picture up yet,
nothing is drawn. A null `rp` tells the page the program's window
was closed: picture in picture is left and the film paused, as Chrome
pauses one whose window's close button is pressed; the element is
drawn again as it is at the page's next frame (`AnimatePage`), which
the page asks for within a quarter of a second while one is in
picture in picture. The program is not called back for that.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken. It may be called on the program's own task
  while another lays the page out or animates it: it reads only what
  the page keeps of the element's film, and the film's object draws
  itself, as it does for the page's own drawing.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

The program stops drawing as its hook is called to close the window:
the page and its films may be given back right after that call.

**BUGS**

None known.

**SEE ALSO**

`CreatePageTagList` (`HPA_PictureInPicture`), `AnimatePage`

**EXAMPLES**

```zig
const next = hb.DrawMediaFrame(page, node, window.rport, left, top, width, height);
if (next == 0) closeWindow() else waitMicroseconds(next);
// The window's close gadget pressed:
_ = hb.DrawMediaFrame(page, node, null, 0, 0, 0, 0);
```

## DrawPage

The part `area` of a page drawn into a RastPort.

**SYNOPSIS**

```zig
fn DrawPage(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect) void
```

**SINCE**

1.1. LVO -92.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `rp`: where it is drawn.
- `x`, `y`: where in `rp` the page's top left corner goes; the part
  of a page scrolled down by 300 pixels is drawn at `y` -300.
- `area`: the part of the page drawn, in the page's pixels, from
  `min` to `max` - the pixels of the window that are to be drawn
  again, less `x` and `y`.

**RESULT**

None.

**BEHAVIOR**

What the page draws that reaches into `area` is drawn there, in the
order CSS paints it: the canvas - the root's background or the
body's, over the `Canvas` colour of the root's colour scheme -, then
each block's background and
borders, then the lines - the backgrounds and borders of the inline
boxes, the text, its decorations, the pictures -, a list's markers
beside them. A picture is scaled to fill its box inside its border
and padding, mixed over what is drawn beneath it where it is not
opaque; smooth, unless the page asks for its pixels kept whole
(`image-rendering: pixelated` or `crisp-edges`); stood up as its
Exif says the camera was held, as datatypes.library stands it up,
or as the file has it under `image-orientation: none` - a copy
turned back, made the first time it is drawn so; a background's and
a mask's pictures too (since 1.4). A background's
pictures are drawn as its colour is, under the borders: each copy
of one scaled to the size `background-size` gives it, as often as
`background-repeat` says, within the box `background-clip` names -
all of a layer's copies in one call of graphics' `TilePixelArray`,
so a picture of a few pixels across a window costs no more than its
pixels. A `border-image` is drawn in place of the borders, its
picture cut in nine and each part's copies laid in one such call of
its slice (since 1.4; a gradient's on a layer, as the effects are).
A background clipped to the text (`background-clip: text`) shows
through the glyphs and decoration lines of the box's text alone,
and layers that blend (`background-blend-mode`) blend with those
under them within the box's background, both on layers too.
The pictures are those the page chooses (since 1.4): of an
`<img>`'s `srcset` and the `<source>`s of its `<picture>`, and of an
`image-set()`, the one for a screen of a dot a pixel, shown its
file's size over its density; an `<object>`'s, an `<embed>`'s, a
`<video>`'s poster, `content`'s and `list-style-image`'s too, and an
SVG file drawn by svg.datatype.
Since 1.58 a `<video>`'s film, where the page was made with
`HPA_Media`, is drawn by its object (videocodec.datatype 1.3's
`DrawDTObjectA` with `VDTA_Fill`), its picture as it is up stretched
over the box `object-fit` and `object-position` place it in; before
its first picture is up, nothing. Over it, a video's and an audio
element's controls with `controls`, as Chrome 158 draws them: the
play button, the times, the timeline, the volume, full screen and
the menu's button, on a shade at the foot of a video and a grey pill
for a sound - dark where the element's `color-scheme` is -, hidden
as a film plays; a video with no picture to show is grey (`#333`).
A colour that is not opaque - `rgba()`, a `transparent` mixed in -
is laid over what is drawn beneath it. Text marked with `MarkPage`
(since 1.2) is drawn in its marked colours over its marked ground.
Since 1.3 a run of text that reads from right to left is drawn so,
through graphics' `RPTAG_TextDirection`: from its right end, its
mirrored characters as their mirror images.
Since 1.29 a text set down a column of vertical text (`writing-mode`'s
vertical and sideways modes) is drawn so through graphics.library
0.65's `RPTAG_TextOrientation` - each character upright or turned as
`text-orientation` has it -, its marks, shadows, lines and stroke
down the column with it; graphics before 0.65 draws it across.
Since 1.33 a text's emphasis marks (`text-emphasis`) are drawn over
or under each of its characters - right or left of it down a
column -, each its mark's character in the text's font at half its
size, in `text-emphasis-color`.
Since 1.34 a text combined down a column (`text-combine-upright:
all`) is drawn across as one upright unit an em long - in the font's
forms half, a third or a quarter as wide where it is wider and the
font has them, else squeezed to the em on a layer, as a transform
is -, with one emphasis mark.
Since 1.4 a box's corners are rounded (`border-radius`), its
background and borders with them and what it cuts off cut off
round; a background's gradients are drawn - linear, radial and
conic, repeating, their colours mixed in the space they name -, a
box's shadows outside it and inset (`box-shadow`), and a stacking
context less opaque (`opacity`, `::first-letter`'s and
`::first-line`'s too) or moved, turned, scaled and skewed
(`transform`, `translate`, `rotate`, `scale`) is drawn as one: on a
layer of its own, as much of it as can show, then laid down. Since
1.62 a layer is drawn at the scale its transform shows it at - an
`<svg>`'s `viewBox` its `<foreignObject>` is enlarged by, CSS's
`scale()`, nested ones multiplied -, its text through its font at
that size, its edges, pictures, gradients and shadows that large,
as sharp as Chrome draws it; one that scales more one way than the
other at the smaller, at least the page's pixel. A
picture is sized and placed in its box by `object-fit` and
`object-position`, cut off at its content box as `overflow` says.
A box's outline is drawn round it after its content (`outline`,
`outline-offset`, round where its corners are), a text's shadows
under it (`text-shadow`, blurred where they say). A stacking context
is drawn as one, too, where it is filtered (`filter`: `blur()`,
`drop-shadow()` and the colour functions), filters what is under it
within itself (`backdrop-filter`), blends with what is under it
(`mix-blend-mode` - a stacking context in which a box blends is
drawn on its own, as `isolation: isolate` does) or is cut to a shape
or a mask (`clip-path`'s basic shapes and boxes, `mask-*` of
gradients and pictures); a block within an inline box is drawn
through the inline box's opacity, filter and blend. What a box blends
with or filters under it is read from the page's own pixels: such a
page is drawn on a layer of the window's size first.
These are drawn by vector.library on layers of graphics.library
0.63 that keep their alpha (`BMTAG_Alpha`), laid over the RastPort
with `BlendPixelArray`; a page without them draws as before, and
without the two libraries at those revisions they are not drawn - a
group as if it were none. A text stroked (`-webkit-text-stroke`,
over its fill or under it as `paint-order` says, its shadow too) is
its glyphs' outlines on the places `Text` puts the glyphs
(graphics.library 0.64's `TextGlyphs`), each font's outline opened
by diskfont.library - as the page is painted since 1.23, for the
call before - and its glyphs' segments read by truetype.library,
stroked by vector.library; a font of bitmaps, or graphics before
0.64, draws the text without its stroke.
Since 1.2 the page's boxes are floated, positioned and stacked as
CSS has them; a box that cuts off what it holds (`overflow`) draws
it within itself, one that scrolls where it is scrolled to
(`ScrollNode`) with its scroll bars - in `scrollbar-color`, as thick
as `scrollbar-width` says, its thumb as long and as far along as
what is seen of what it holds -, and a box `fixed` to the viewport
where the viewport is scrolled to.
Since 1.14 a border, an outline, a column rule and a table's
collapsed border `dashed` or `dotted` is drawn in dashes or dots -
a dash or a dot on each corner, round ones where the corners are
round -, by vector.library as the other effects are; without it,
whole. A side of a border with rounded corners in a colour or a
style of its own reaches in to the middle of its corners' curves.
Since 1.21 a transform with depth (CSS Transforms 2: `perspective`
and `perspective()`, the turns about x and y, `translateZ()`,
`matrix3d()` ...) draws a box's layer where its plane is seen - read
smaller where it is farther off, cut where it would be behind the
eye, not at all where it is turned away with
`backface-visibility: hidden` -, by vector.library 1.7; before it, by
the transform's 2D part. The boxes of a 3D rendering context
(`transform-style: preserve-3d`) are drawn each on a layer of its own
and laid down together, back to front as the eye sees them, a plane
that crosses another cut where they meet. A clip path or a mask
under a transform with depth is not drawn (not yet).
Since 1.43 a box that scrolls and may be resized (`resize`, a
`<textarea>` by the system's sheet) draws its resizer as Blink draws
it: two short lines across the corner of its padding box, bottom
right - bottom left where its vertical bar is on the left -, dark
over light, over what it holds, a box of its own in it too; not
beside one scroll bar alone (not yet).
Since 1.59 an inline `<svg>`'s `<foreignObject>`s are drawn where
SVG's order has them, between the stretches of its graphics, each as
one stacking context - what is in it, whatever its `z-index`, drawn
with it - through the svg's `viewBox` and `preserveAspectRatio`, the
nested `<svg>`s' viewports and the transforms it is in and has; cut
off at its own box where its `overflow` says, at each nested
viewport that does, and at the svg's content box; the SVG groups
(`<g>`, a nested `<svg>`) around them less opaque, blended or
isolated laid down as one with them, as Chrome 158 draws them.
Since 1.61 so are the `clip-path` and `mask` that name an SVG
element by `url()` - a foreignObject's own, a group's around one,
a group's basic shape too - and a `filter` that names a `<filter>`:
drawn on all the group holds at once, its graphics and the
foreignObjects' content, as Chrome 158 draws them - the clip and the
mask, and the filter's region, by the alpha of the svg drawn again
with that element alone flooded white, the filter run as its
primitives in the element's user space. And
a page whose root element is SVG's `<svg>` - an SVG file read with
`HTMLA_XML`, as svg.datatype 1.18 hands one over to draw its
`<foreignObject>`s - lays no canvas under the root's background:
what it leaves undrawn stays as the RastPort holds it.
Nothing is drawn outside `area` or the RastPort's clip; the RastPort's
pen, mode, font, clip, spacing, smoothing, text direction,
`RPTAG_FractionalText` and `RPTAG_InkOverflow` are as they were after
the call; its point is
left where the last text drawn ended. A page not laid out, or whose
last layout ran out of memory, draws nothing.

Every edge falls on a whole pixel as a browser puts it there, and
text is drawn by graphics in the fonts it was measured in - since
1.50 on graphics.library 0.67 from its advances in 64ths
(`RPTAG_FractionalText`) and from where it starts on the page, the
cursor at the whole pixel before it and the rest the point's fraction
(`RPTAG_TextFraction`): each glyph at the whole pixel its place on
the page rounds to, as a browser draws it. A line with text read from
right to left is painted in the order its pieces stand, its
ellipsis among them, as Blink paints it in its visual order (1.50).

**CONTEXT**

- Waits: no, but drawing text loads the glyphs it has not drawn
  before - for a moment, where another task loads the same. The
  pictures were fetched and made as the page was laid out; since 1.23
  vector.library and the outlines a stroked text or a text in colour
  is drawn from are opened as the page is painted, before by the first
  drawing that needed them. A picture turned back is made the first
  time it is drawn so.
- Interrupts: no.
- Locks: none taken but for a moment, while a picture is turned back
  (since 1.23); the caller keeps other tasks from changing the page.
  Several may draw it at once (`DrawPageTagList`).
- Process: a Task will do.

**OWNERSHIP**

None; the RastPort is the caller's. An effect's layers are taken for
the call and given back before it returns; the outlines a stroked
text is drawn from are the page's (since 1.23).

**NOTES**

The canvas covers the page and the whole viewport: a program that
draws the area below a short page gets the page's canvas there - but
for a page whose root element is SVG's `<svg>`, which has none of
its own (since 1.59).

**BUGS**

What a `<foreignObject>` holds is not filtered by a `<filter>` that
holds `feImage` or a lighting primitive, more than 16 primitives, or
takes its primitives from another by its `href` - its own or those
of the SVG elements it is in, a group's also where its
`primitiveUnits` are `objectBoundingBox` -, where Chrome filters it: the svg's
graphics alone are, as svg.datatype draws them (since 1.61; until
then no `clip-path`, `mask` nor `filter` by `url()` reached it).
What a transform scales up is drawn at its own size and then scaled,
softer than Chrome draws it, where it cannot be drawn at another: a
text in a font of the ROM, a box of a 3D rendering context, a group
that reads what is under it (`backdrop-filter`), is filtered by an
SVG `<filter>` or is drawn apart as it is animated, and the groups
it is in; and the larger way of one that scales more one way than
the other (`scale(2, 1)`).

**SEE ALSO**

`LayoutPage`, `PageSize`, graphics.library/`Text`,
graphics.library/`ScalePixelArray`,
graphics.library/`TilePixelArray`, graphics.library/`RectFill`,
graphics.library/`BlendPixelArray`, graphics.library/`TextGlyphs`,
vector.library/`FillPath`, vector.library/`StrokePath`

**EXAMPLES**

```zig
// The window's inner box, the page scrolled down by `top`.
const area = graphics.Rect{ .min_x = 0, .min_y = top, .max_x = inner_width, .max_y = top + inner_height };
hb.DrawPage(page, rp, left_edge, top_edge - top, &area);
```

## DrawPageTagList

The part `area` of a page drawn into a RastPort, as `DrawPage` draws it - all of it, or only what scrolls with the page, or only what is bound to the viewport.

**SYNOPSIS**

```zig
fn DrawPageTagList(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect, tags: ?[*]const utility.TagItem) bool
```

**SINCE**

1.15. LVO -164.

**INPUTS**

- `page`, `rp`, `x`, `y`, `area`: as `DrawPage` takes them.
- `tags`:
  - `HDPA_Layer` (`HDPL_*`): what is drawn. `HDPL_ALL`, the default,
    is the whole page, as `DrawPage` draws it. `HDPL_PAGE` is what
    scrolls with the page: all of it but what is bound to the
    viewport - a box `fixed` to it, a box `sticky` in it rather than
    in a box that scrolls, a background fixed to it -, and what
    those hold, and what is drawn over them; since 1.20 without the
    boxes that move (`HDPL_MOVING`). `HDPL_VIEWPORT` is what is
    bound, where the viewport is now (`ScrollNode` with a null node),
    and since 1.18 what scrolls with the page but is drawn over it
    where it may be, drawn over what is in the RastPort. `HDPL_MOVING`
    (since 1.20) is the boxes that move, as they are now, over what
    is in the RastPort.

**RESULT**

True where it was drawn; false, and nothing drawn, where the page may
not be drawn in parts. `HDPL_ALL` is always drawn.

**BEHAVIOR**

The parts together are the page: `HDPL_PAGE` drawn, `HDPL_MOVING`
over it and `HDPL_VIEWPORT` over that make the pixels `HDPL_ALL`
makes. What
`HDPL_PAGE` draws does not depend on where the viewport is, and may
be drawn in pieces of any size, each on its own - a program keeps the
pieces as pixels, lays them down again as the viewport is scrolled
and draws only those that come into view, then the viewport's part
over them.

What is drawn after what is bound to the viewport and can be where
that is, at any scroll, is drawn over it: since 1.18 it goes with it
into the viewport's part, in the order the page draws them, and so
does what is drawn after that and can be where it is - a group, an
opacity or a transform of the page's, whole. A box fixed to the
viewport may be anywhere down the page, a sticky one anywhere in its
containing block, and what a box that scrolls holds anywhere in that
box; each is taken where it may be on its own. A page's header fixed
at its top with a `z-index`, the page's own header drawn over a box
fixed under it, a contents kept in its own column by `position:
sticky` beside the text and a box moved over that column are each
drawn in parts so. Before 1.18 a page with anything drawn over what
is bound was drawn whole.

Since 1.20 a box whose animations or transitions run is drawn apart,
in `HDPL_MOVING`, where it may be (`MovedPart` says where): from
pixels the page keeps of all it holds, unturned, drawn the first time
it is asked for, moved and faded as it is now. A frame that only
turns, moves or fades it changes nothing `HDPL_PAGE` draws - a
spinner, a box that slides in, a card that grows as the pointer is
over it draw no piece of the page again. Before 1.20 such a frame
drew the pieces it touched again, and a program that draws
`HDPL_PAGE` and `HDPL_VIEWPORT` alone now leaves those boxes out.

A page may not be drawn in parts where what is bound is in a group of
the page's that does something to what it holds (an opacity, a
filter, a transform, a clip path or a mask of a box it is in): that
is of the whole group; and where what reads what is drawn under it
(`backdrop-filter`, `mix-blend-mode`) is bound or drawn over what is:
in the viewport's part it would read that part, not what the RastPort
holds under it. Since 1.20 a page that reads what is under a box in
what scrolls with it - GitHub's pages, three buttons in their header
with a frosted glass - is drawn in parts: `HDPL_PAGE` draws a piece
as far round as such a box reads, so that near the piece's edge it
reads what the page drawn whole has, and on such a page what is bound
is in no group of the page's at all. Before 1.20 such a page was
drawn whole. A page with nothing bound to the viewport, drawn over
what is, or moving, has a viewport part of nothing. More than 64 stretches drawn over what is bound, or groups
more than 64 deep, and the page is drawn whole.

Since 1.23 several tasks may draw one page at once, `HDPL_PAGE` and
`HDPL_VIEWPORT` - a program draws the pieces it keeps on the other
cores (exec's `PostWork`), each into a RastPort of its own -, while
the page is held from changes: no task lays it out, works it, marks
it, scrolls it or shows a frame of it meanwhile. A drawing only reads
the page: what it would make the first time - vector.library opened,
the outlines a stroked text or a text in colour is drawn from - is
made as the page is painted, and a picture turned back is made once,
under a lock of the page's. Each task's pieces have the pixels one
task drawing them all would draw. `HDPL_MOVING` keeps the layers it
draws, and stays one task's at a time.

**CONTEXT**

- Waits: no, as `DrawPage`.
- Interrupts: no.
- Locks: none taken but for a moment, as `DrawPage`; the caller keeps
  other tasks from changing the page - drawing it, since 1.23, from
  several tasks at once for `HDPL_PAGE` and `HDPL_VIEWPORT`.
- Process: a Task will do; since 1.23 a worker of exec's (`PostWork`)
  will, as it opens nothing and reads no file.

**OWNERSHIP**

None; the RastPort is the caller's. The pixels `HDPL_MOVING` keeps
are the page's: given back as it is painted again, or given back.

**NOTES**

Whether a page may be drawn in parts holds till it is laid out or
painted again (`LayoutPage`, `SetNodeState`, `AnimatePage` ...).
`ScrollNode` with a null node damages the whole viewport for a
program that draws the page whole; one that keeps the page's part
draws only the viewport's part again.

**BUGS**

None known.

**SEE ALSO**

`DrawPage`, `ScrollNode`, `LayoutPage`, `MovedPart`

**EXAMPLES**

```zig
// A piece of 256 by 256 pixels kept, then the view put together.
const piece = graphics.Rect{ .min_x = 0, .min_y = 512, .max_x = 256, .max_y = 768 };
const page_part = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
if (hb.DrawPageTagList(page, tile_rp, 0, -512, &piece, &page_part)) {
    // ... the pieces laid into the view's picture, then:
    const moving = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
    _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &view, &moving);
    const over = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
    _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &view, &over);
} else hb.DrawPage(page, view_rp, -view_x, -view_y, &view);
```

## FieldMarkText

The text marked in the text field with the focus: what a copy takes and a cut takes out.

**SYNOPSIS**

```zig
fn FieldMarkText(hb: *HTMLBase, page: *html.Page, buffer: ?[*]u8, size: usize) usize
```

**SINCE**

1.37. LVO -180.

**INPUTS**

- `page`: the page.
- `buffer`: where it goes, cut to `size` with a NUL - not in the
  middle of a character -; null to ask its length.
- `size`: how large `buffer` is.

**RESULT**

The length of the whole text marked, in bytes of UTF-8, without its
NUL; 0 where nothing is marked, no text field has the focus, or it
is a password field.

**BEHAVIOR**

It reads the text field with the focus - a line of text, a search
field, a number field, a textarea -: the part of its text between
the caret and the other end of what is marked, whichever end the
caret is at, as the field shows it - a number field's as typed, a
textarea's line breaks LF. What `PageKey` marked with Shift or
Control-A, `MarkField` by the pointer, `ActivateNode` or Tab as the
field got the focus.

A password field answers 0: its text is not copied, as browsers
copy none of it. A field `readonly` answers what is marked in it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A cut is this, then `PageKey` with `HTMLKEY_DELETE`, which takes out
what is marked - and nothing in a field `readonly`. The clipboard is
the program's: iffparse.library's, as a program puts text there.

**BUGS**

None known.

**SEE ALSO**

`InsertFieldText`, `MarkField`, `PageKey`, `FieldValue`, `PageText`

**EXAMPLES**

```zig
// Control-C in a field: what is marked to the clipboard.
const length = hb.FieldMarkText(page, null, 0);
if (length == 0) return;
const text = allocate(length + 1) orelse return;
_ = hb.FieldMarkText(page, text.ptr, text.len);
_ = clip.writeText(ip, text[0..length]);
```

## FieldValue

A field's value as the user left it.

**SYNOPSIS**

```zig
fn FieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, buffer: ?[*]u8, size: usize) usize
```

**SINCE**

1.6. LVO -136.

**INPUTS**

- `page`: the page.
- `node`: an `<input>`, a `<textarea>` or a `<select>` of the page's
  document.
- `buffer`: where it goes, cut to `size` with a NUL - not in the
  middle of a character -; null to ask its length.
- `size`: how large `buffer` is.

**RESULT**

The length of the whole value, without its NUL; 0 for an empty one
and for an element that is no field.

**BEHAVIOR**

A text's value as it is typed, sanitised as its type says - a
number field's text that is no number is no value -; a
`<textarea>`'s with its line ends LF; a checkbox's or a radio
button's `value` (`on` without one) where it is checked, nothing
where it is not; a select's chosen options' values, a line each; a
file field's names as `SetFieldValue` gave them, a line each. Before
the user changed it, a field's value is the page's.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`SetFieldValue`, `FormSubmission`

**EXAMPLES**

```zig
const field = hb.FindHTMLElement(document, "search") orelse return;
var words: [256]u8 = undefined;
_ = hb.FieldValue(page, field, &words, words.len);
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

## FocusNode

The element of the page with the focus: the one `PageKey` gives keys to, as `:focus` styles it.

**SYNOPSIS**

```zig
fn FocusNode(hb: *HTMLBase, page: *html.Page) ?*const html.Node
```

**SINCE**

1.41. LVO -188.

**INPUTS**

- `page`: the page.

**RESULT**

The element with the focus; null where none has it - before any
press or Tab gave it one, or after the program took it away.

**BEHAVIOR**

It answers where the focus is now, after whatever moved it last:
Tab and Shift-Tab along the page's order (`PageKey`), a press on what
takes the focus or on a label for it (`ActivateNode`), a dialog shown
or closed, or the program (`SetNodeState` with `HTMLSTATE_FOCUS`).
Nothing is laid out; the page need not have been.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

The node is the document's.

**NOTES**

A program that keeps keys of its own away from the page while a text
field has the focus - its menus' shortcuts - asks this after the keys
it gave, as Tab may have taken the focus elsewhere.

**BUGS**

None known.

**SEE ALSO**

`PageKey`, `ActivateNode`, `SetNodeState`, `FieldMarkText`

**EXAMPLES**

```zig
// After Tab: whether a textarea has the keys now.
_ = hb.PageKey(page, html.HTMLKEY_TAB, &damage);
const focus = hb.FocusNode(page);
const in_textarea = focus != null and focus.?.tag == @intFromEnum(html.Tag.textarea);
```

## FormSubmission

What the last `ActivateNode` or `PageKey` that answered `HTMLACT_SUBMIT`, `HTMLACT_FILE` or `HTMLACT_LINK` asks of the program: a form to send, a file field that wants files, a link to follow.

**SYNOPSIS**

```zig
fn FormSubmission(hb: *HTMLBase, page: *html.Page, submission: *html.Submission) bool
```

**SINCE**

1.6. LVO -132.

**INPUTS**

- `page`: the page.
- `submission`: where it goes.

**RESULT**

True with `submission` filled in; false where the last press or key
asked nothing - `submission` then `HTMLACT_NONE`.

**BEHAVIOR**

A form sent (HTML's §4.10.21) has as its entries each of its fields
that has a name and is not disabled, in the order of the page: a
text's value, a checkbox's or a radio button's where it is checked,
a select's chosen options, a file field's files, the button that
sent it - an image button's point as `name.x` and `name.y` -, a
field's `dirname` with its text's direction. Its method is the
button's `formmethod`, else the form's `method`: a GET puts the
entries in its address's query, `application/x-www-form-urlencoded`;
a POST has them as its body, as its `formenctype` or `enctype` says:
`application/x-www-form-urlencoded`, `multipart/form-data` - each
file's bytes read through dos.library -, or `text/plain`, always in
UTF-8. Its address is the button's `formaction`, else the form's
`action`, else the page's own, read against the page's address and
its `<base>` - as a link's `href` is - where the page has
`HPA_Fetch`, as it is written where it has not. A link's address
keeps the place its `href` names: `/#faq` on `http://host/` is
`http://host/#faq`, `#faq` stays `#faq` (since 1.13).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

Its strings and body are the page's until the next `ActivateNode`
or `PageKey`.

**NOTES**

A form's `target` and a link's are the program's to read
(`GetHTMLAttribute` on `node`); so are a file field's `multiple` and
`accept`. Where a file named in a file field cannot be read, it is
sent empty.

**BUGS**

None known.

**SEE ALSO**

`ActivateNode`, `PageKey`, `SetFieldValue`

**EXAMPLES**

```zig
var s: html.Submission = .{};
if (hb.FormSubmission(page, &s) and s.action == html.HTMLACT_SUBMIT) {
    post(s.method, s.address.?, s.content_type, s.body, s.body_length);
}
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

## HitPage

What is at a point of a page: the element, the place in its text, the link.

**SYNOPSIS**

```zig
fn HitPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, hit: *html.Hit) bool
```

**SINCE**

1.1. LVO -96.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `x`, `y`: the pixel, from the page's top left corner.
- `hit`: where the answer goes.

**RESULT**

True with `hit` filled; false for a page not laid out, with `hit`
emptied.

**BEHAVIOR**

`hit.node` is the innermost element whose box holds the pixel's
middle - an inline element where the point is on one of its parts
on a line -, the root where the point is below the page's content.
What is painted over the rest is found first: a box positioned or
floated over the flow, a higher `z-index` over a lower one (since
1.2). Only what is shown is found: not what a box cuts off
(`overflow`), and what a box that scrolls holds where it is scrolled
to (`ScrollNode`), a box `fixed` to the viewport where the viewport
is; not a box hidden (`visibility`), nor one that `pointer-events:
none` lets the pointer through - what is beneath it is found.
`hit.place` is the place in the text the point is nearest on the
line it is at, or nearest it: a text node and the byte of it a
character starts at, as its white space is in the document, so that
a selection dragged from there begins between the two characters
the pointer is between; its node is null where the line has no
text. Generated content - a list's marker, `::before` and `::after`
- is no place. `hit.link` is the `<a>` with an `href` the element
is in, null for none.

Since 1.2, `hit.scroller` is the element of the innermost box that
scrolls the point is over, null where it is only the viewport; and
`hit.part` what of the page the point is on: `HTMLHP_CONTENT`, or a
part of `hit.scroller`'s scroll bars, which the page draws -
`HTMLHP_TRACK_V` and `HTMLHP_THUMB_V` for the vertical one,
`HTMLHP_TRACK_H` and `HTMLHP_THUMB_H` for the horizontal one,
`HTMLHP_CORNER` where the two meet.
Since 1.44, `HTMLHP_RESIZER` where the point is on the resizer of a
box that may be resized (`resize`, a textarea's): the corner of its
padding box where its bars meet - bottom right, bottom left right to
left -, as thick as the bar it has, which it shortens, 15 pixels
square with none, over what the box holds; found before what it is
over, as Blink takes a press there before all. `hit.scroller` is the
box's element, `hit.cursor` the pointer Blink shows there
(`ns_resize`, `ew_resize`, `se_resize`, `sw_resize`), and
`ResizeNode` what a press there does.
Since 1.49 the bars are Chrome's own, an arrow button at each end:
`HTMLHP_ARROW_UP` and `HTMLHP_ARROW_DOWN` at the top and the bottom
of the vertical one, `HTMLHP_ARROW_LEFT` and `HTMLHP_ARROW_RIGHT` at
the ends of the horizontal one - 18 pixels long, 12 on a thin bar -,
the track between them; the thumb is found the bar across, as in
Chrome, though drawn thinner. `SetBarState` draws the part pressed.
Since 1.59 a box a transform moves - `transform`, `translate`,
`rotate`, `scale`, a `perspective`, its own or one it is in - is
found where it is drawn: within its turned corners, not where it was
laid out, a point inside the box round its corners but outside them
on what is beneath; `hit.place` where the point is on its turned
lines. So is what a `<foreignObject>` holds, through what places it
in its `<svg>` and within what cuts it off there; the
foreignObject's own area, where it holds nothing, is the
foreignObject, and what an `<svg>` draws of its own the `<svg>`.
Since 1.61 what a foreignObject holds is found in SVG's order, as
Chrome 158 finds it: not where a graphic the svg draws after it is
over it - by that graphic's alpha there -, nor past a clip by `url()`
of an SVG element around it; the `<svg>` is found there.
Since 1.78, on a page made with `HPA_ScrollParts`, a scroll marker
under the point is `HTMLHP_SCROLL_MARKER` and a scroll button
`HTMLHP_SCROLL_BUTTON_BLOCK_START`, `_INLINE_START`, `_INLINE_END`
or `_BLOCK_END`, `hit.node` the element they are of; a press there is
the content's still (`ActivateNode`). Without it they are
`HTMLHP_CONTENT`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

The nodes are the document's.

**NOTES**

The pointer over a link is what `hit.link` says; a press on it is
the program's to follow, with the address read against the page's.
A press on a scroll bar is the program's too: a thumb dragged, the
track pressed a page on, with `NodeScroll` and `ScrollNode`; the
wheel scrolls `hit.scroller`, the viewport where it is null or
scrolled as far as it goes.

**BUGS**

Where an `<svg>`'s graphic is over what a `<foreignObject>` holds,
the point finds the `<svg>`, where Chrome finds the graphic's
element (since 1.61; until then it found what the foreignObject
holds). What
spills out of a foreignObject past an `<svg>` of `overflow:
visible` is found as far as it is drawn; Chrome finds it only
within the svg's box and its foreignObjects' own.

**SEE ALSO**

`PageText`, `NodeBox`, `ScrollNode`, `NodeScroll`

**EXAMPLES**

```zig
var hit: html.Hit = .{};
if (hb.HitPage(page, mouse_x, mouse_y + top, &hit)) {
    if (hit.link) |a| follow(hb.GetHTMLAttribute(a, "href"));
}
```

## InsertFieldText

Text put into the text field with the focus as typing it would put it, laid out once: a paste.

**SYNOPSIS**

```zig
fn InsertFieldText(hb: *HTMLBase, page: *html.Page, text: [*]const u8, length: usize, damage: *graphics.Rect) u32
```

**SINCE**

1.37. LVO -184.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `text`, `length`: the text, in bytes of UTF-8; bytes that are no
  UTF-8 read each as U+FFFD.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

- `HTMLACT_CHANGED`: the field's value changed; `damage` is the
  whole page.
- `HTMLACT_NONE`: nothing changed - no text field has the focus, it
  is `readonly`, the field took none of the text and nothing was
  marked -; `damage` empty.

**BEHAVIOR**

It acts in the text field with the focus - a line of text, a
password, a search field, a number field, a textarea -, as if each
character of the text were typed there with `PageKey`, one after
the other: what is marked is taken out, the text goes in at the
caret, and the caret is after it. The field takes the text as
Blink's fields take a paste:
- A line of text: the line breaks at the text's end are left out,
  the others - CR LF, CR, LF - are each a space.
- A textarea: CR LF and CR are each an LF.
- `maxlength`: no more than it leaves room for, counted in UTF-16
  code units as a script counts a string - a character past U+FFFF
  two -, the text cut where the room ends.
- A number field: only the characters a number is written with -
  digits, `.`, `e`, `E`, `+`, `-`; the full-width digits, minus and
  full stop as those -, each where one may stand: no second `.` or
  `e`, no `.` after the `e`, a sign at the start or just after the
  `e`. Its `maxlength` counts for nothing.
- Tabs and the other control characters go in as they are.

Where the field takes none of the text, what is marked is still
taken out. Nothing goes into a field `readonly`. The field is then
one the user changed, `:user-valid` or `:user-invalid`, as after
typing, and the page is laid out again.

**CONTEXT**

- Waits: as `LayoutPage` waits, where it lays the page out.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

`text` stays the caller's; the field keeps a copy.

**NOTES**

Control-V and Amiga-V in a field are this with the clipboard's text,
which the program reads - iffparse.library's, as a program reads
text there. `SetFieldValue` sets a whole value as the program's,
not the user's.

**BUGS**

None known.

**SEE ALSO**

`FieldMarkText`, `PageKey`, `MarkField`, `SetFieldValue`

**EXAMPLES**

```zig
// Control-V in a field: the clipboard's text put in.
const text = clip.readText(sys, ip) orelse return;
defer sys.FreeVec(text.ptr);
var damage: graphics.Rect = .{};
if (hb.InsertFieldText(page, text.ptr, text.len, &damage) == html.HTMLACT_CHANGED) redraw(damage);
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

## LayoutPage

A page styled and laid out for a viewport of `width` by `height` pixels.

**SYNOPSIS**

```zig
fn LayoutPage(hb: *HTMLBase, page: *html.Page, width: u32, height: u32) i32
```

**SINCE**

1.1. LVO -84.

**INPUTS**

- `page`: what `CreatePageTagList` made.
- `width`, `height`: the viewport, in pixels: what the page's root
  is as wide as, and what `vw`, `vh` and media queries are asked of.

**RESULT**

`HTML_OK`, or `HTMLERR_NOMEM` - the page then has nothing to draw
and nothing to ask of until it is laid out again; or, since 1.17,
`HTMLERR_ABORTED` where `AbortLayout` stopped it, the page so too.

**BEHAVIOR**

Every element is styled by the cascade, through css.library, and
made the boxes CSS makes of it; then the boxes are laid out - blocks
down the page in normal flow, their margins collapsing, the text in
lines broken where Unicode lets them, each line put at its side;
floats at their sides, the lines beside them wrapped around their
shapes; boxes positioned relatively, absolutely, fixed to the
viewport or sticky; tables as CSS Tables 3 lays them out, with
HTML's attributes; flex boxes as CSS Flexbox 1 does; a box whose
overflow is not visible clipped, and given scroll bars where it
scrolls - and what is drawn listed in the order CSS paints it,
stacking context by stacking context. Each call styles the document
as it is then, so a program that changed it - a node put in, an
attribute set - lays the page out again to show the change; a box
scrolled keeps where it was scrolled to.

Since 1.3 text reads in both directions (CSS Writing Modes 3's 2.4):
where a block or a box in it reads from right to left, or its text
has a letter that may, its characters are given their levels by
Unicode's bidirectional algorithm - through truetypeshaping.library,
with the controls `unicode-bidi` asks for -, and each line is put in
the order it is drawn in as Blink puts it: its runs reversed by
level, an inline box cut into a part for each stretch of the line
that holds it together, its sides where CSS 2's 8.6 puts them; a run
is measured in its direction. A line is put at its side, its indent
and the mark of `text-overflow` or `block-ellipsis` at their sides,
by its paragraph's direction - each paragraph's own by its first
letter of a direction under `unicode-bidi: plaintext`.

Since 1.5 a grid is laid out as CSS Grid 2 lays it out: its explicit
grid the tracks, line names and areas `grid-template` gives -
`repeat()` with `auto-fill` and `auto-fit` filled to its room -; its
items placed by their lines, names and areas, the others in turn as
`grid-auto-flow` says, sparse or dense, in the tracks `grid-auto-rows`
and `grid-auto-columns` add; its tracks sized by what their items ask
and their shares (`fr`), the room left put between them by
`justify-content` and `align-content`; each item in its area as
`justify-self` and `align-self` say - stretched, at a side, centred or
on its row's baseline. A box positioned absolutely in a grid is held
in the area its lines make. A grid's and a flex box's items are
painted in their `order`. A grid item whose columns or rows are
`subgrid` takes the tracks it spans for its own there: its lines named
as its list and the grid's name them, its items sized with the grid's
- its margin, border and padding at its edges and half the difference
of its gaps and the grid's within -, their baselines shared with the
grid's items in its rows.

Since 1.6 a form's fields are laid out and drawn as the browsers'
are: a line of text, a text field of lines, a select, a file field
and an `<input>`'s button each a block of its value - or of its
`::placeholder`, its `::file-selector-button` -, as wide as its
`size`, `cols` or widest option and as high as its `rows` or its
list's `size` say, its text in the middle of its height; a `<button>`
and a list of options show their children. A checkbox, a radio
button, a range, a colour, `<meter>` and `<progress>` are drawn by the
library in their state, in the page's `accent-color`, each as large
as the browsers make it unless the page gives it a size;
`appearance: none` leaves a field to the page's style alone, and a
field the page gives a border or background of its own is drawn as
the page says. `field-sizing: content` makes a field as large as what
it holds. A `<details>` shows its `<summary>` and, open, its
`::details-content`, the summary's marker a triangle turned as the
details are.

Since 1.10 a box is contained as CSS Contain 2 says (`contain`, and
what `container-type` - size containment and style, a formatting
context of its own - and `content-visibility` add): its layout - a
formatting context, a stacking context and the containing block of
what is positioned in it of its own, no baseline to be aligned by,
what it holds no one's to scroll to -; its painting - that and what
it holds cut off at its overflow clip edge -; its size - as large as
`contain-intrinsic-size` says, else as if it held nothing, a grid's
tracks sized without its items -; its style - the counters and quotes
in it its own. Neither the root nor the body contained gives its
background or its overflow to the viewport. `content-visibility:
hidden` lays out, draws and finds nothing of what a box holds. Where
the page has size containers (CSS Conditional 5's container
queries), it is styled again with their content boxes as they were
laid out - for `@container` and the `cq` units of what they hold -
and laid out again, until they stay, four times at most: the sizes
kept with the page for the next layout. A scroll bar a container has
for what it holds does not count against its size; one it always
has does. `content-visibility: auto` skips what a box holds while it
is far from the view - it is as large as `contain-intrinsic-size`
says -, and lays it out once it is within half the viewport's height
and width of the view, or holds the focus or the target, from then
on; the page is laid out again until none more comes near. Where it
was laid out at the same size and only parts came near since
(`PageStale`), it is laid out again as it was styled, and the view
kept on what it shows where parts above it grew - styled again,
since 1.77, where a program changed its document since it was
styled (`SetHTMLAttribute`, `InsertHTMLNode`, `RemoveHTMLNode`).

Since 1.14 an animation on a scroll or view timeline (CSS
Scroll-driven Animations 1) is shown where it is in its range as the
page is laid out: once laid out, what such animations show is styled
again - the page laid out again where that changes more than what is
drawn. Where only a scroll moved them since (`PageStale`), those
elements alone are styled again.

Since 1.75 the page's frames - `<iframe>`, `<frame>` in a
`<frameset>`, an `<object>` or `<embed>` of a page or an SVG
document - are pages of their own, each fetched through the hook and
laid out in its box as Chrome 159 lays it out, and its `<meta
http-equiv="refresh">` is handed to the program once it is first laid
out (`HPA_Refresh`).

Since 1.11 a block with `column-count` or `column-width` lays its
content out in columns (CSS Multi-column Layout 1): as many and as
wide as its width, the count and the width and `column-gap` make
them, its content one flow as wide as a column, broken between its
blocks and lines - not in a box that is monolithic, as `break-before`,
`break-after`, `break-inside`, `orphans` and `widows` force or avoid -
and anywhere in a block's room below what it holds or in a float that
holds nothing. The columns are balanced, as Blink balances them,
where its height is not given; filled one after another where it is,
or where `max-height` holds it and `column-fill` is `auto`, more
columns past its end where the flow does not fit. `column-span: all`
lays a block in the flow - in blocks that begin no formatting context
too - across all the columns, parting them into sets, each balanced
alone; a fieldset's legend stays above its columns, a button's
content has them. `column-rule` is drawn between the columns that
hold something, the last set's to the content box's end where the
height is given; a line, or a box painted whole, is drawn in the
column it begins in, all of it, and what is positioned in the flow
is broken across the columns as the flow is. What is at a point and
where a node is are found through the columns; a column that holds a
multi-column container breaks it not.

An `<img>` is as large as its picture, a side the page gives the
other by the picture's ratio, held in by `min-width` and `max-width`
as CSS 2 holds a replaced element, on the baseline where it is
inline. Its picture is fetched through the program's hook and made
the first time it is laid out, and kept with the page. One that
cannot be had is shown as the HTML standard says: its `alt` text in
its place, else a box of the size the page gives it where the page
gives both sides, else nothing.

A background's pictures are sized, placed, repeated and clipped as
CSS Backgrounds 3 says, layer by layer, each fetched through the hook
and made the first time a box that shows it is painted - one a
`<link>`'s sheet names read against the sheet's address -, and kept
with the page; one that cannot be had is not drawn. The canvas takes
the root's background, or the body's where the root's is
transparent and has no picture, placed as the root's would be. An
inline box's parts on several lines are painted as one box cut up:
its pictures run on from one part into the next.

**CONTEXT**

- Waits: yes, for a font to be loaded, for font.prefs to be read for
  the generic families, and for the program's hook to fetch a
  picture and datatypes.library to make it.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page and
  its document.
- Process: a Process, for the fonts that load from the disk and the
  datatypes that read pictures.

**OWNERSHIP**

What it lays out is the page's.

**NOTES**

A grid comes with a later revision; until then it is laid out as a
block in normal flow. Text runs across the page only: the vertical
writing modes come later. Without truetypeshaping.library a page's
text keeps the order it is in, each line in its block's direction. A background `fixed` to the
viewport is placed in it as the page is at its top, and one `local`
to its box as `scroll`, until a later revision moves them as they
scroll; gradients come with a later css.library, and until then a
background that names one is passed over, as a browser passes over
what it cannot read.

**BUGS**

None known.

**SEE ALSO**

`CreatePageTagList`, `PageSize`, `DrawPage`

**EXAMPLES**

```zig
if (hb.LayoutPage(page, window_width, window_height) != html.HTML_OK) return error.NoMemory;
var width: u32 = 0;
var height: u32 = 0;
hb.PageSize(page, &width, &height);
```

## MarkField

Text marked in the field with the focus by the pointer - dragged over, pressed with Shift held, pressed twice or three times - as a browser marks it.

**SYNOPSIS**

```zig
fn MarkField(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool
```

**SINCE**

1.36. LVO -176.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `x`, `y`: where the pointer is, in pixels on the page, as
  `HitPage` takes them; beyond the field too.
- `how`: what is marked - `HTMLMF_EXTEND`, `HTMLMF_WORD` or
  `HTMLMF_LINE`.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

- true: the caret or the mark moved; `damage` says where.
- false: nothing moved - no text field has the focus, the point
  leaves the caret where it is, `how` is none of the three -;
  `damage` empty.

**BEHAVIOR**

It acts in the text field with the focus - a line of text, a
password, a search field, a textarea; laid out across or down a
column -, which `ActivateNode` gave it, the caret at the press. The
place nearest the point is the one between two characters of its
text closest to it, on the line nearest the point: a point beyond
the field, as a drag past its end leaves it, is taken to the
field's nearest edge. Then, by `how`:
- `HTMLMF_EXTEND`: the caret goes to that place, the other end of
  the mark kept where it is anchored - a press, the last word or
  paragraph marked -: a drag with the button held, a press with
  Shift held. After a `HTMLMF_WORD` or a `HTMLMF_LINE`, the mark
  grows by whole words or paragraphs: from the one those marked to
  the end of the one at the point, or back to its start - the far
  end of the first then the anchor.
- `HTMLMF_WORD`: the word at the place is marked, the caret at its
  end - a second press. The word is the piece of the text between
  Unicode's word bounds (UAX #29) that holds the character after the
  place, the one before it at the text's end: a word, a run of
  spaces, a mark of punctuation, a line break. As Blink has them, a
  colon ends a word and is one of its own, a full stop as well but
  between two digits: `example.com` is three pieces, `3.14` one,
  `don't` one.
- `HTMLMF_LINE`: all of a line of text is marked, of a textarea the
  paragraph at the place, from the line break before it to the one
  after it, that one with it - a third press.

A password field marks its whole value for a word and a paragraph.
A key (`PageKey`) and a press (`ActivateNode`) leave the words and
paragraphs: the next `HTMLMF_EXTEND` keeps the anchor and moves the
caret alone. What is marked is drawn in the field's `::selection`
colours, the system's Highlight and HighlightText where it gives
none; `PageKey` types over it and takes it out.

Where the caret or the mark moved the page is laid out again, and
`damage` is the whole page.

**CONTEXT**

- Waits: as `LayoutPage` waits, where it lays the page out.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

Nothing is given or taken.

**NOTES**

A program counts the presses itself - as intuition.library's
`DoubleClick` says, near enough the last -, does a first press with
`ActivateNode` as the button goes down, and calls this as the
pointer moves with the button held after any of them. The page's own
text, which `MarkPage` marks, stays as it is.

**BUGS**

As with the keys, a field's text is not scrolled to keep the caret
in sight.

**SEE ALSO**

`ActivateNode`, `PageKey`, `FieldValue`, `MarkPage`, `HitPage`

**EXAMPLES**

```zig
// The button went down a second time at (px, py) on the field that
// has the focus.
var damage: graphics.Rect = .{};
if (hb.MarkField(page, px, py, html.HTMLMF_WORD, &damage)) redraw(damage);
// ... and the pointer moved to (qx, qy) with it held: by words.
if (hb.MarkField(page, qx, qy, html.HTMLMF_EXTEND, &damage)) redraw(damage);
```

## MarkPage

The text from one place to another marked, or nothing marked.

**SYNOPSIS**

```zig
fn MarkPage(hb: *HTMLBase, page: *html.Page, from: ?*const html.Place, to: ?*const html.Place, damage: *graphics.Rect) bool
```

**SINCE**

1.2. LVO -112.

**INPUTS**

- `page`: a page.
- `from`, `to`: two places, as `HitPage` gives them, in either order;
  one whose node is null is the page's start for `from` and its end
  for `to`, as `PageText` takes them. Null for either marks nothing.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True with `damage` set where what is drawn changed - the text marked
before and the text marked now -; false where nothing need be drawn
again, and without the memory, when nothing is marked.

**BEHAVIOR**

`DrawPage` draws the text between the two places marked: on the
colour the page's `::selection` gives its `background-color`, in
the one it gives its `color` - the `::selection` of the nearest
element the text is in that a rule names one for -, and where the
page names none, on the system's `Highlight` in `HighlightText`, as
the element's colour scheme has them. Only the page's own text is
marked: generated content - a list's markers, `::before` and
`::after` - is not, as it is not copied (`PageText`). The places are
kept with the page, and what they mark is found again each time it
is laid out.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

The places are copied; their nodes must stay in the document while
they are marked.

**NOTES**

What a reader does as the pointer is dragged over a page: `HitPage`
where the press was and where the pointer is, `MarkPage` with the
two places, and `DrawPage` for `damage`; `PageText` with the same
places is what it copies.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `PageText`, `DrawPage`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
if (hb.MarkPage(page, &pressed.place, &now.place, &damage)) redraw(damage);
```

## MediaFrameSize

The natural size of a video's film: HTML's `videoWidth` and `videoHeight`.

**SYNOPSIS**

```zig
fn MediaFrameSize(hb: *HTMLBase, page: *html.Page, node: *const html.Node, width: *u32, height: *u32) bool
```

**SINCE**

1.66. LVO -208.

**INPUTS**

- `page`: a page made with `HPA_Media`.
- `node`: a `<video>` of the page - the one the program's
  `PictureInPictureHook` was called for, say.
- `width`, `height`: where its size is written.

**RESULT**

True with the film's pictures' size in pixels written to `width` and
`height`, as the film says it - its `videoWidth` and `videoHeight`;
false, nothing written, where the element has no film with pictures:
a sound, an `<audio>`, a film not had yet or that could not be.

**BEHAVIOR**

The program asks it as it opens its picture in picture window, to
open the window in the film's shape - as Chrome 159 opens its, a
fifth of the screen wide where the film is wider than the screen's
fifth is (a 4:3 film on 1920 by 1080: 384 by 288 at 1513, 769), else
as high as that - and to keep it in that shape as the user resizes
it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken. The element in picture in picture may be asked
  on the program's own task while another lays the page out, as
  `DrawMediaFrame` draws it; another, only where the caller keeps
  other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

The size is that of the film's pictures, not of the box the page
shows them in (`NodeBox`).

**BUGS**

None known.

**SEE ALSO**

`DrawMediaFrame`, `CreatePageTagList` (`HPA_PictureInPicture`)

**EXAMPLES**

```zig
var w: u32 = 0;
var h: u32 = 0;
if (hb.MediaFrameSize(page, node, &w, &h)) openWindowShaped(w, h);
```

## MovedPart

Whether the last change to a page moved or faded only its boxes that move, drawn apart from the rest (`DrawPageTagList`'s `HDPL_MOVING`): the pieces of the page a program keeps stay as they are.

**SYNOPSIS**

```zig
fn MovedPart(hb: *HTMLBase, page: *html.Page, part: *graphics.Rect) bool
```

**SINCE**

1.20. LVO -172.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `part`: where those boxes were and are now, in the page's pixels -
  the damage the call gave, empty where it answers false.

**RESULT**

True where the last `SetNodeState`, `ActivateNode`, `PageKey` or
`AnimatePage` changed only how the page's groups that move are moved
and faded, and nothing `HDPL_PAGE` or `HDPL_VIEWPORT` draws; false
where anything else changed, or nothing did.

**BEHAVIOR**

A box whose animations or transitions run, that holds no box that
scrolls, is fixed or sticky, is in none fixed to the viewport or
sticky in it, and that no group of the page's around it fades, turns
or filters, is drawn apart where nothing bound to the viewport, or
drawn over that, may be where it lands - in a box that scrolls,
anywhere in that box as it is scrolled: `HDPL_PAGE` leaves it out,
and `HDPL_MOVING` draws it, from pixels the page keeps of all it
holds, moved and faded as it is now. What is drawn after it where it
may be is drawn over it, with what is bound (`HDPL_VIEWPORT`) - what
the box that scrolls it holds where it is in that box, which scrolls
with it. Where a box swept before, as it goes round, is where it is
taken to be: what is drawn over it changes no more.

A frame of an animation of `transform`, `translate`, `rotate`, `scale`
or `opacity` - a spinner, a box that fades in - and a `:hover` that
changes only those then change only where those boxes are: the
program lays down its pieces of the page as they are, draws
`HDPL_MOVING` and `HDPL_VIEWPORT` over them within `part`, and draws
no piece again.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

The answer is the last call's: a program that makes several - a
`:hover` moved, then `:active` - asks after each. `HDPL_MOVING` keeps
the pixels of each box that moves, 4 MiB of them for the page at
most, until the page is painted again or given back.

**BUGS**

None known.

**SEE ALSO**

`DrawPageTagList`, `AnimatePage`, `SetNodeState`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
const next = hb.AnimatePage(page, &damage);
var part: graphics.Rect = .{};
if (hb.MovedPart(page, &part)) {
    // The pieces kept laid down within `part`, then:
    const moving = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
    _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &part, &moving);
    // ... and HDPL_VIEWPORT over it.
} else {
    // The pieces in `damage` drawn again.
}
_ = next;
```

## NodeBox

Where an element is on a page, as a browser's `getBoundingClientRect` has it.

**SYNOPSIS**

```zig
fn NodeBox(hb: *HTMLBase, page: *html.Page, node: *const html.Node, box: *graphics.Rect) bool
```

**SINCE**

1.1. LVO -100.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: an element of the page's document.
- `box`: where its place goes.

**RESULT**

True with `box` filled, in the page's pixels; false where the
element makes no box - `display: none`, `display: contents`, in a
`<head>` - or the page is not laid out.

**BEHAVIOR**

A block's or an inline block's border box; for an inline element,
its parts on every line joined - each the height of its font with
its paddings and borders -, with the blocks that split it, where it
holds any, in between. The ellipsis a line ends with - a clamp's,
`text-overflow`'s - is one of those parts where it is put after
what the element holds and neither the element nor one between has
a background, border, padding, margin, outline or position of its
own, as Chrome measures it; a `<br>` that ends such a line has that
ellipsis's box, and none elsewhere (since 1.56). Lines a
`line-clamp` hides are none. The edges fall on whole pixels as a
browser puts them when it draws.

Since 1.59 a box a transform moves - its own or one of a box it is
in: `transform`, `translate`, `rotate`, `scale`, a `perspective` it
is seen through - is where it is drawn: the box round its turned
corners, as Chrome's `getBoundingClientRect` has it. So is what a
`<foreignObject>` holds, and the foreignObject: through its
`<svg>`'s `viewBox` and `preserveAspectRatio`, the nested `<svg>`s
and the transforms of the elements it is in - `transform="rotate(30)"`
on a `<g>` turns its box as `rotate(30deg)` would.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

What a program scrolls to for an anchor - `#top` - is the top of
this box.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `FindHTMLElement`

**EXAMPLES**

```zig
const target = hb.FindHTMLElement(document, "notes") orelse return;
var box: graphics.Rect = .{};
if (hb.NodeBox(page, target, &box)) scrollTo(box.min_y);
```

## NodeScroll

Where a box that scrolls what it holds, or the viewport, is scrolled to, and how far it may be.

**SYNOPSIS**

```zig
fn NodeScroll(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, scroll: *html.Scroll) bool
```

**SINCE**

1.2. LVO -120.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: the element whose box scrolls; null for the viewport.
- `scroll`: where it goes, in pixels.

**RESULT**

True with `scroll` set; false, and `scroll` all 0, where `node` makes
no box that scrolls on the page, or the page is not laid out.

**BEHAVIOR**

`x` and `y` are how far it is scrolled, as `ScrollNode` takes them,
`most_x` and `most_y` the most it may be - 0 along a side it is not
scrolled along -; `view_width` and `view_height` what is seen of what
it holds at once, its scrollport - its padding box less its scroll
bars -, and `width` and `height` how far what it holds reaches, its
scrollable overflow, no less than the scrollport; `view_x` and
`view_y` where the scrollport is on the page as it is drawn now,
moved as the boxes it is in are scrolled. For the viewport, the size
it was laid out for, the page's size, and where it is scrolled to.
Since 1.44 `track_v` and `track_h` are how long its bars' tracks
are: in 1.44 to 1.48 as what is seen, but shorter by its resizer's
corner beside a bar alone (`HTMLHP_RESIZER`); since 1.49, as Chrome
lays its own bars out, between the arrow buttons at their ends, 18
pixels long - 12 on a thin bar, each half the bar where it is
shorter than two -, `track_v_at` and `track_h_at` where they start
from the top and the left of what is seen: past the button at their
start, and a resizer's corner on the left of a horizontal bar alone.
`thumb_v_at` and `thumb_v`, `thumb_h_at` and `thumb_h` (since 1.49)
are where its thumbs are from there and how long, as the page draws
them: as long of the track as what is seen is of all it holds,
rounded, but no shorter than 17 pixels - 11 on a thin bar - nor
longer than the track; as far along it as it is scrolled of the
most it may be, a pixel at least once it is scrolled at all. 0
where it has no thumb that way: all it holds is seen, or it shows no
bar.

A box, or a page, that starts at its right - in `vertical-rl`, or
read right to left - has its scroll origin at its right end (since
1.25): what it holds reaches left from there, and `x` 0 is its left
end. It is laid out scrolled to its origin, at `most_x`; so is the
viewport after the page's first layout, which a program that keeps
its own scroll position takes from here. A later layout keeps the
viewport on what it showed, as the page grows or shrinks leftwards.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

What a program drawing scroll bars of its own reads - the page draws
a box's own, in its `scrollbar-color` and `scrollbar-width` -, and
one dragging a box's thumb: the box goes as far of `most_y` as the
pointer goes of the track less the thumb (`track_v - thumb_v`). The
viewport's bars are the program's: for it the tracks are what is
seen, the rest 0.

**BUGS**

None known.

**SEE ALSO**

`ScrollNode`, `HitPage`, `PageSize`

**EXAMPLES**

```zig
var s: html.Scroll = .{};
if (hb.NodeScroll(page, hit.scroller, &s) and s.most_y > 0) {
    // A page down: what is seen, less a line.
    _ = hb.ScrollNode(page, hit.scroller, s.x, s.y + @as(i32, @intCast(s.view_height)) - 16, &damage);
}
```

## PageKey

A key given to the element of a page with the focus: what a browser does by default with no script.

**SYNOPSIS**

```zig
fn PageKey(hb: *HTMLBase, page: *html.Page, key: u32, damage: *graphics.Rect) u32
```

**SINCE**

1.6. LVO -128.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `key`: a character typed, as its code point, or one of
  `HTMLKEY_*`; `HTMLKEYF_SHIFT`, `_CONTROL` and `_ALT` or'd in for
  the qualifiers held.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

`HTMLACT_*`, as `ActivateNode` answers: `HTMLACT_NONE` for a key the
page did nothing with - which the program may use itself, to scroll
or to go back.

**BEHAVIOR**

- Tab moves the focus along the page's order, Shift-Tab back: the
  elements with a `tabindex` above 0 by it first, then the others
  that take the focus as the page has them; none with a `tabindex`
  below 0, none disabled, none not shown. A text field Tab comes to
  has all its text marked; a `<textarea>` its caret and mark where
  it left them, at its start the first time, as Blink brings them
  back (since 1.42).
- Any key shows the focus (`:focus-visible`, since 1.42), where a
  press alone left it unshown; the page's `outline: auto` drawn
  round it as Blink draws its focus ring.
- In a text field: a character typed goes in at the caret, in place
  of what is marked, as many as `maxlength` leaves room for - counted
  in UTF-16 code units, a character past U+FFFF two, as Blink counts
  them (since 1.37) -, none where it is `readonly` or disabled; a
  number field takes only a number's characters, where one may stand,
  as Blink's does (since 1.37) - see `InsertFieldText` -, what is
  marked taken out by one it does not take; Backspace and Delete
  take one out, or what is marked; Left, Right, Home and End move the caret -
  Up and Down too in a `<textarea>` -, marking with Shift;
  Control-A marks all of it. Enter goes in a `<textarea>`, and in a
  line of text sends its form: as its first submit button would,
  or, with none, where the form has no other line of text.
- On a button, a checkbox, a radio button, a details' summary:
  Space does what a press does, Enter too but on a checkbox.
- On a link, Enter follows it.
- On a `<video>` or an `<audio>` with controls (since 1.58): Space
  and Enter play it or pause it, Left and Right move it a hundredth
  of its length back or on, Home and End to its start and its end,
  Up and Down make it louder or quieter, as Chrome's controls take
  them.
- The arrows go round a radio button's group, choosing as they go,
  step a range - up by Up and Right, by Left where it is read right
  to left (since 1.35), as Blink has it -, and choose a select's next
  option or the one before; Space or Alt and an arrow opens a
  select's list, Space or Enter closes it.
- In a field set down a column - its writing mode vertical, since
  1.32 -, the arrows are turned with it, as Blink's and Gecko's are:
  Down moves on along the column (Up in `sideways-lr`), Left and
  Right from line to line - Left to the next in `vertical-rl` -, and
  choose a list's option, which lie across; a range steps up by the
  arrows toward its inline-end side and its line-over side.
- Escape closes a select's list open, else hides the `auto` popover
  shown last, or closes the modal dialog shown last, unless it says
  `closedby=none`; a `manual` popover stays.

Where the page changed it is styled and laid out again, and `damage`
is the whole page.

**CONTEXT**

- Waits: as `LayoutPage` waits, where it lays the page out.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

As for `ActivateNode`.

**NOTES**

A program gives the page the keys a window gets while the page has
a focus, and keeps those it answers `HTMLACT_NONE` for - Escape with
nothing to close among them.

**BUGS**

None known.

**SEE ALSO**

`ActivateNode`, `FormSubmission`, `FieldValue`, `InsertFieldText`, `FieldMarkText`, `MarkField`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
const what = hb.PageKey(page, html.HTMLKEY_TAB | html.HTMLKEYF_SHIFT, &damage);
if (what == html.HTMLACT_CHANGED) redraw(damage);
```

## PagePrefsChanged

Reads the user's settings of captions again for a page, and asks again which of its links were visited.

**SYNOPSIS**

```zig
fn PagePrefsChanged(hb: *HTMLBase, page: *html.Page) bool
```

**SINCE**

1.67. LVO -212.

**INPUTS**

- `page`: a page made with `HPA_Media` or `HPA_Visited`.

**RESULT**

True where the settings changed, or since 1.78 a link was visited or
no more: the page's next `LayoutPage` styles it again with them, and
its captions and links are drawn so from then on - the program lays
it out again and draws it. False where they are as the page has
them, ENV:Sys/captions.prefs is as it was and each link's answer is
the same, or the page was made with neither tag.

**BEHAVIOR**

ENV:Sys/captions.prefs is read again, as `CreatePageTagList` reads it
for a page made with `HPA_Media`: its size, font, colours, opacities
and edge put over what the page's `::cue` rules give the cues of its
videos, and its window colour behind each cue. A file that cannot be
read, or whose line is not one, is no settings: the page's own. The
next `LayoutPage` styles the page again and lays out the cues shown
in their new style - as Chrome 159 restyles the captions it shows at
once when its caption settings change. A program calls it when the
preferences change (`IDCMP_NEWPREFS`): Prefs' Captions page sends
that as the settings are used or saved.

Since 1.78, a page made with `HPA_Visited` asks its `VisitedHook`
again about each link it asked about since it was last styled, its
frames' too, on the calling task - as Chrome restyles a link its
history changes. A program calls it when a page was visited - the
user followed a link, another window went somewhere.

**CONTEXT**

- Waits: yes, for ENV: to be read.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page, as
  for `LayoutPage`.
- Process: a Process, for the file.

**OWNERSHIP**

None.

**NOTES**

What changed shows from the next `LayoutPage`: until then the page
is drawn as it was laid out.

**BUGS**

None known.

**SEE ALSO**

`CreatePageTagList` (`HPA_Media`), `LayoutPage`

**EXAMPLES**

```zig
// On IDCMP_NEWPREFS:
if (hb.PagePrefsChanged(page)) {
    _ = hb.LayoutPage(page, width, height);
    redraw();
}
```

## PageSize

How large the page laid out is, in pixels.

**SYNOPSIS**

```zig
fn PageSize(hb: *HTMLBase, page: *const html.Page, width: *u32, height: *u32) void
```

**SINCE**

1.1. LVO -88.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `width`, `height`: where its size goes.

**RESULT**

None; the size is in `width` and `height`: 0 by 0 for a page not
laid out, or whose last layout ran out of memory.

**BEHAVIOR**

The viewport it was laid out for at least, and as far right and
down as anything it draws reaches, a part of a pixel counted as a
pixel: what a program scrolls through.

A page that starts at its right - its writing mode `vertical-rl`,
or read right to left - counts too what reaches left of the
viewport (since 1.25): its coordinates begin at the leftmost thing
it draws, and `NodeScroll` of no node tells where the viewport is,
at its right end after its first layout.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`LayoutPage`, `DrawPage`

**EXAMPLES**

```zig
var width: u32 = 0;
var height: u32 = 0;
hb.PageSize(page, &width, &height);
```

## PageStale

Whether parts of the page with `content-visibility: auto` came near the view since it was laid out, and wait to be laid out; or a scroll moved what an animation on a scroll or view timeline shows (since 1.14).

**SYNOPSIS**

```zig
fn PageStale(hb: *HTMLBase, page: *const html.Page) bool
```

**SINCE**

1.10. LVO -156.

**INPUTS**

- `page`: a page `LayoutPage` laid out.

**RESULT**

True where `ScrollNode` moved the viewport, or a box that scrolls,
so that a part skipped came near the view, or an animation on a
scroll or view timeline is somewhere else in its range; false where
none did, and for a page not laid out.

**BEHAVIOR**

A box with `content-visibility: auto` far from the view is laid out
as its `contain-intrinsic-size` makes it, and what it holds is
neither laid out, nor drawn, nor found (CSS Contain 2's 4.1). Within
half the viewport's height and width of the view - and of the
scrollport of a box that scrolls it -, or holding the element with
the focus or the target, it is near, and `LayoutPage` lays out what
it holds; from then on for the page's life. `ScrollNode` lays out
nothing: it finds where a part skipped comes near, and the page is
stale. `LayoutPage` at the size the page has lays it out then
without styling the page again, and keeps the view on what it shows
where parts above it grew: the program reads `PageSize` and where
the viewport is (`NodeScroll` for no node) again after it.

An animation whose `animation-timeline` is `scroll()`, `view()` or a
timeline's name runs through its range as its scroller is scrolled
(CSS Scroll-driven Animations 1). `ScrollNode` takes where each such
animation is then, and the page is stale where one shows something
else; `LayoutPage` at the size the page has styles those elements
again - painting the page again where only what is drawn changed -
and lays nothing else out (since 1.14).

A program that lays the page out on a process of its own, and moves
the view on a task that may not, asks after a scroll, and has the
page laid out where it is stale - a part shows as large as its
`contain-intrinsic-size` until then, as in a browser.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

A part once near stays laid out while the page lives; a browser
skips it again once it is far.

**SEE ALSO**

`ScrollNode`, `LayoutPage`, `PageSize`, `NodeScroll`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
_ = hb.ScrollNode(page, null, 0, top, &damage);
if (hb.PageStale(page)) _ = hb.LayoutPage(page, width, height);
```

## PageText

The text of a page from one place to another, as it reads.

**SYNOPSIS**

```zig
fn PageText(hb: *HTMLBase, page: *html.Page, from: *const html.Place, to: *const html.Place, buffer: ?[*]u8, size: usize) usize
```

**SINCE**

1.1. LVO -104.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `from`, `to`: two places, as `HitPage` gives them, in either
  order; one whose node is null is the page's start for `from` and
  its end for `to`.
- `buffer`, `size`: where the text goes, and how much room there is;
  a null buffer, or 0, asks only how long it is.

**RESULT**

The length of the whole text in bytes, without its NUL: as much of
it as fits goes into `buffer`, cut at a character's start, with a
NUL after it. 0 for a page not laid out, a place that is not on it,
or without the memory.

**BEHAVIOR**

The text as the page shows it: its white space collapsed as it was
laid out, a line feed after each block and for each `<br>`, an
inline block's text where it stands. Generated content - a list's
markers, `::before` and `::after` - is left out, as a browser leaves
it out of what is copied.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's.

**NOTES**

What a program copies when the user has marked text from one
`HitPage` to another.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `HTMLText`

**EXAMPLES**

```zig
const length = hb.PageText(page, &start.place, &end.place, null, 0);
const text = allocate(length + 1);
_ = hb.PageText(page, &start.place, &end.place, text.ptr, text.len);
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
reads the bytes again in its encoding, as the standard does. Since
1.24 the Chinese, Japanese and Korean multi-byte encodings are read
too - Shift_JIS, EUC-JP, ISO-2022-JP, gb18030, GBK, Big5 and EUC-KR,
as the Encoding Standard decodes them; before, their bytes were read
as windows-1252, with `HTMLDF_UNREAD_CHARSET`.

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

## PointPage

The pointer told the page as it moves over it: what it is over of the controls the page draws itself - a `<video>`'s or an `<audio>`'s - drawn as Chrome draws it under the pointer.

**SYNOPSIS**

```zig
fn PointPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, damage: *graphics.Rect) bool
```

**SINCE**

1.62. LVO -200.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `x`, `y`: where the pointer is, in pixels on the page, as `HitPage`
  takes them; (-1, -1) where it left the page.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True where what is drawn changed, `damage` the parts whose look
changed - a button's circle, a thumb, the row of buttons an opened
volume slider moved -, where they were and are, not the whole of the
element; false where nothing drawn changed, `damage` empty.

**BEHAVIOR**

The media elements with controls (`controls`) the page plays
(`HPA_Media`) keep the part of their controls the pointer is over,
drawn as Chrome 159 draws it: behind a button that does something -
the play, full screen and more buttons - a dark circle, a video's 36
pixels across at rgba(32, 33, 36, 0.71), an audio's 32 at 0.06; the
timeline's thumb, 12 across, where the film is, shown only while the
pointer is over it; over the mute button of a film with sound, the
volume slider opened at its left - 52 pixels, on a pill as dark as a
button's circle under both, the parts beside it moved as Chrome's
row moves them -, its thumb shown while the pointer is on the
slider. The slider stays open while the pointer is over it or the
mute button, and after a press on either while the element has the
focus, until a press elsewhere. A press on it (`ActivateNode`) sets
the volume where the thumb's middle falls and unmutes the element; a
press held and dragged goes on setting it. In the list of captions
the overflow menu opens, the row the pointer was last over is marked.
The pointer leaving an element - over another, or (-1, -1) - takes
what it was over away. Controls hidden while their film plays keep
what is under the pointer for when they are shown again; nothing is
drawn otherwise till then. A page without media elements with
controls answers at once.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do, on a stack as deep as `DrawPage`'s: what
  changed is painted again.

**OWNERSHIP**

None.

**NOTES**

A program calls it as the pointer moves over the page - with
`SetNodeState`'s `HTMLSTATE_HOVER` for the element under it, which
shows a playing film's controls -, and with (-1, -1) as it leaves.
`HitPage` finds the element; this finds the part of its controls,
which `HitPage` does not tell.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `SetNodeState`, `ActivateNode`, `DrawPage`

**EXAMPLES**

```zig
var damage: graphics.Rect = .{};
if (hb.PointPage(page, x, y, &damage)) redraw(damage);
// The pointer gone from the page:
if (hb.PointPage(page, -1, -1, &damage)) redraw(damage);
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

## ResizeNode

A box resized by its resizer (`resize`) - pressed, then dragged with the button held - as Blink resizes it.

**SYNOPSIS**

```zig
fn ResizeNode(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool
```

**SINCE**

1.44. LVO -192.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `x`, `y`: where the pointer is, in pixels on the page, as
  `HitPage` takes them; anywhere while a resizer is held.
- `how`: `HTMLRS_START` for the press, `HTMLRS_DRAG` for each place
  the pointer is dragged to after it.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

- `HTMLRS_START`: true where the point is on a box's resizer - where
  `HitPage` finds `HTMLHP_RESIZER` -, the box held from then on;
  false elsewhere, none held. `damage` empty.
- `HTMLRS_DRAG`: true where the box held was resized, the page laid
  out again and `damage` all of it; false where nothing changed - no
  resizer held, the size the same -, `damage` empty.

**BEHAVIOR**

As Blink resizes a box (its `PaintLayerScrollableArea::Resize`), the
corner of the box held follows the pointer as far from it as it was
at the press: the box's border box as large, across and down, as it
was at the press and as far again as the pointer moved from there -
across the other way where its resizer is on the left, right to
left -, in whole pixels, no smaller than its resizer's corner. Only
which way it resizes changes: across and down for `both`, across
alone for `horizontal`, down alone for `vertical`, `block` and
`inline` as its writing mode turns them. The size is written as
Chrome writes it, into the element's `style` attribute - `width`
and `height` in pixels, less its borders and padding for a
`content-box` one, each only where it changes, in place of one there
or after the others -, which `GetHTMLAttribute` reads back and the
page keeps as the author's. The press gives no element the focus,
marks nothing and is not a press on what the box holds: Blink takes
it before all.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: lays the page out, as `ActivateNode` does: on a stack as
  large as `LayoutPage` needs.

**OWNERSHIP**

None.

**NOTES**

A program asks `HitPage` at a press: where it finds `HTMLHP_RESIZER`,
it calls this with `HTMLRS_START` in place of `ActivateNode`, then
with `HTMLRS_DRAG` as the pointer moves until the button is let go;
over the resizer `Hit.cursor` is the pointer to show. A box with no
bars has its resizer over what it holds, the bottom right 15 pixels
square of its padding box.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `ActivateNode`, `NodeScroll`, `GetHTMLAttribute`

**EXAMPLES**

```zig
// A press on a textarea's resizer, dragged 40 pixels right and down.
var hit: html.Hit = .{};
if (hb.HitPage(page, x, y, &hit) and hit.part == html.HTMLHP_RESIZER) {
    _ = hb.ResizeNode(page, x, y, html.HTMLRS_START, &damage);
    if (hb.ResizeNode(page, x + 40, y + 40, html.HTMLRS_DRAG, &damage)) redraw(damage);
}
```

## RevealNode

Where to scroll to show an element: the boxes inside the viewport that scroll it scrolled there now, and the viewport's place given back for the program to scroll it to.

**SYNOPSIS**

```zig
fn RevealNode(hb: *HTMLBase, page: *html.Page, node: *const html.Node, to: *html.ScrollTo) bool
```

**SINCE**

1.6. LVO -152.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: an element of the page's document: a fragment's target,
  the element the focus went to.
- `to`: where to scroll the viewport goes, a null `node`; and in its
  `damage` where the boxes scrolled changed what is drawn.

**RESULT**

True with `to` set; false where the element makes no box.

**BEHAVIOR**

Each box that scrolls the element, from the innermost out, is
scrolled to show it: its border box with its `scroll-margin`, at the
start of the box's scrollport less its `scroll-padding` - at its end
or its middle where its `scroll-snap-align` says `end` or `center`
-, sideways only as far as shows it, as far as the box may be
scrolled, then snapped as its `scroll-snap-type` says. The viewport
is not scrolled: its place is in `to`, `HTMLSCROLLF_SMOOTH` where
the root's `scroll-behavior` is `smooth`.
Since 1.61 its box is taken where it is drawn, as Chrome 158's
`scrollIntoView` takes it: through the transforms of the boxes it is
in and its own - a `<foreignObject>`'s place in its `<svg>` among
them -, the box round its corners, into each box that scrolls it as
that lays out what it holds; once that is scrolled, what of it its
scrollport shows is what the boxes outside it show. A
foreignObject's own box, which cuts off what it holds, is one that
scrolls it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A box that scrolls inside the viewport is scrolled at once, smooth
or not.

**BUGS**

None known.

**SEE ALSO**

`ScrollTarget`, `ScrollNode`, `NodeBox`

**EXAMPLES**

```zig
// page.html#notes: the element of that id shown.
var to: html.ScrollTo = .{};
if (hb.RevealNode(page, notes, &to)) {
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, to.x, to.y, &damage);
    redrawAll();
}
```

## ScrollNode

A box that scrolls what it holds, or the viewport, scrolled.

**SYNOPSIS**

```zig
fn ScrollNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) bool
```

**SINCE**

1.2. LVO -116.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: the element whose box scrolls - one whose `overflow` is
  `auto`, `scroll` or `hidden` -; null for the viewport.
- `x`, `y`: where it is scrolled to, in pixels: how far what it holds
  is moved to the left and up, 0 its start.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True with `damage` set where it moved; false where it was there
already, or `node` makes no box that scrolls on the page.

**BEHAVIOR**

It is held to its content: from 0 to how far its scrollable
overflow reaches past its scrollport - its padding box less its
scroll bars -, along a side it may be scrolled at all. `DrawPage` and
`HitPage` take what it holds as moved that far: `damage` is its
scrollport and its scroll bars as they are drawn now. Where the page
is laid out again - a new size, `SetNodeState` - each box keeps where
its element was scrolled to, held to its new content.

The viewport is the window the page is shown in: the program draws
the part of the page it shows itself (`DrawPage`), and tells the
page where that is with a null `node`, so that a box `fixed` to the
viewport stays where it is in it, and one `sticky` to it keeps to it.
Its `damage` is the whole viewport where it is now. A page laid out
again keeps the viewport where it was, held to the page as large as
it is then.

Since 1.10 it lays nothing out: where the viewport or a box moved so
that a part with `content-visibility: auto` whose contents are
skipped comes near the view, the page is stale (`PageStale`), and
`LayoutPage` at the size it has lays that part out. Since 1.14 it
styles nothing either: where it moved an animation on a scroll or
view timeline on in its range, the page is stale, and `LayoutPage`
at the size it has styles that element again.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

Where a box is scrolled to is given as a browser's `scrollLeft` and
`scrollTop` are, but for a box laid out right to left, which is
scrolled by 0 at its start - its right - here, and by more to its
left. `NodeScroll` says how far a box may be scrolled; `HitPage`
which box is under the pointer and which part of its scroll bars.

**BUGS**

None known.

**SEE ALSO**

`NodeScroll`, `HitPage`, `DrawPage`, `LayoutPage`

**EXAMPLES**

```zig
// The wheel turned over a page: the box under the pointer scrolled
// three lines down.
var hit: html.Hit = .{};
var s: html.Scroll = .{};
if (hb.HitPage(page, px, py, &hit) and hb.NodeScroll(page, hit.scroller, &s)) {
    var damage: graphics.Rect = .{};
    if (hb.ScrollNode(page, hit.scroller, s.x, s.y + 48, &damage)) redraw(damage);
}
```

## ScrollTarget

What a wheel or a key scrolling by (`dx`, `dy`) at (`x`, `y`) scrolls, and where to: the place the program then scrolls it to.

**SYNOPSIS**

```zig
fn ScrollTarget(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, dx: i32, dy: i32, to: *html.ScrollTo) bool
```

**SINCE**

1.6. LVO -148.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `x`, `y`: the point, in pixels on the page, as `HitPage` takes it.
- `dx`, `dy`: how far the user scrolls, in pixels: right and down
  more than 0, left and up less.
- `to`: the box to scroll and where to goes.

**RESULT**

True with `to` set; false where nothing at the point may be
scrolled that way.

**BEHAVIOR**

The innermost box that scrolls at the point - `HitPage`'s
`scroller` -, or the viewport. One the user may not scroll along an
axis (`overflow: hidden`), or that is at its end, lets the scroll go
on to the box that scrolls it in turn, up to the viewport, unless
its `overscroll-behavior` there is `contain` or `none`. Where the
box goes is snapped as its `scroll-snap-type` says (CSS Scroll Snap
1): to the place one of its snap areas' `scroll-snap-align` makes it
nearest where it would go, past where it is that way - at once where
it is `mandatory`, within a third of the scrollport by `proximity`
-, a snap area that says `scroll-snap-stop: always` not passed; with
its `scroll-padding` and the areas' `scroll-margin`.
`HTMLSCROLLF_SMOOTH` where its `scroll-behavior` is `smooth`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

It scrolls nothing: the program does, by `ScrollNode`, at once or a
little at a time for `HTMLSCROLLF_SMOOTH`. `overscroll-behavior`'s
bounce at the end is the program's; a snap's block axis is taken as
the vertical one.

**BUGS**

None known.

**SEE ALSO**

`ScrollNode`, `RevealNode`, `HitPage`

**EXAMPLES**

```zig
// The wheel turned down three lines at the pointer.
var to: html.ScrollTo = .{};
if (hb.ScrollTarget(page, px, py, 0, 48, &to)) {
    var damage: graphics.Rect = .{};
    if (hb.ScrollNode(page, to.node, to.x, to.y, &damage)) redraw(damage);
}
```

## SetBarState

A part of the scroll bars of a box in the page given a state - under the pointer, pressed - as a program's pointer goes over them, drawn as Chrome draws its own.

**SYNOPSIS**

```zig
fn SetBarState(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, part: u32, state: u32, damage: *graphics.Rect) bool
```

**SINCE**

1.49. LVO -196.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: the element whose box scrolls - `Hit.scroller` -; null,
  the viewport, whose bars a program draws itself, does nothing.
- `part`: the part of its bars (`HTMLHP_*`) - its thumbs, its arrow
  buttons, its tracks -, as `HitPage` finds it; `HTMLHP_CONTENT`
  with `HTMLBS_NONE` for all of them at once.
- `state`: `HTMLBS_NONE`, `HTMLBS_HOVER` or `HTMLBS_PRESSED`.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True where the bars look otherwise for it - a thumb or an arrow
pressed or let go -, `damage` the bar it is on where it is drawn now,
both where the one let go was on the other; false where nothing
drawn changed, `damage` empty.

**BEHAVIOR**

A box's bars have one part under the pointer and one pressed, as
Blink's `Scrollbar` keeps them: `HTMLBS_HOVER` makes `part` the one
under the pointer, `HTMLBS_PRESSED` the one pressed, `HTMLBS_NONE`
it neither. A thumb or an arrow pressed is drawn as Chrome draws it
held: Chrome's own grey darker (#636363 for #8B8B8B; #D1D1D1 for the
dark scheme's #9F9F9F), a page's own `scrollbar-color` blended
towards white where it is dark and towards #202124 where not, until
the two stand 1.8 to 1 apart in contrast. A part under the pointer
is drawn as it is by itself, as Chrome's own bars are; a track
pressed too. The states last until set again, or the page is laid
out again.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A program that scrolls a box by its bars - `HitPage` finding a
thumb, an arrow (`HTMLHP_ARROW_UP` and the others) or a track -
sets the part pressed at the press and `HTMLBS_NONE` when the button
is let go. Chrome's arrow scrolls a line - 40 pixels - at the press,
then again every 50 milliseconds from 250 on while it is held, the
thumb follows the pointer, a track's press goes a page: seven
eighths of what is seen.

**BUGS**

None known.

**SEE ALSO**

`HitPage`, `NodeScroll`, `ScrollNode`, `DrawPage`

**EXAMPLES**

```zig
var hit: html.Hit = .{};
if (hb.HitPage(page, x, y, &hit) and hit.part == html.HTMLHP_ARROW_DOWN) {
    var damage: graphics.Rect = .{};
    if (hb.SetBarState(page, hit.scroller, hit.part, html.HTMLBS_PRESSED, &damage)) redraw(damage);
}
```

## SetFieldValue

A field's value set by the program: the files a file field holds, a value the program kept from before.

**SYNOPSIS**

```zig
fn SetFieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, value: [*:0]const u8, damage: *graphics.Rect) bool
```

**SINCE**

1.6. LVO -140.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `node`: an `<input>`, a `<textarea>` or a `<select>` of the page's
  document.
- `value`: its value, UTF-8.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True with `damage` the whole page; false for an element that is no
field.

**BEHAVIOR**

A text's value is sanitised as its type says - its line ends taken
out of a line of text, a number that is no number none, a colour
made `#rrggbb` -; a checkbox or a radio button is checked by its own
value (`on` without one) and unchecked by any other, a radio button
checked unchecking its group; a select's options are chosen by their
values, a line each, the first of them only for a select of one; a
file field holds the files named, a line each, as the program found
them for `HTMLACT_FILE` - `FormSubmission` reads them through
dos.library. The field is not the user's for `:user-valid` and
`:user-invalid`. The page is styled and laid out again.

**CONTEXT**

- Waits: as `LayoutPage` waits.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

The page copies `value`.

**NOTES**

A reset button gives a field its first value back, whatever was set.

**BUGS**

None known.

**SEE ALSO**

`FieldValue`, `ActivateNode`

**EXAMPLES**

```zig
// HTMLACT_FILE: the user picked a file.
var s: html.Submission = .{};
if (hb.FormSubmission(page, &s) and s.action == html.HTMLACT_FILE) {
    var damage: graphics.Rect = .{};
    if (hb.SetFieldValue(page, s.node.?, "Work:notes.txt", &damage)) redraw(damage);
}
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

## SetNodeState

States given to an element, or taken from it: the one the pointer is over, the one pressed, the one with the focus, the one gone to.

**SYNOPSIS**

```zig
fn SetNodeState(hb: *HTMLBase, page: *html.Page, node: *const html.Node, which: u32, set: u32, damage: *graphics.Rect) bool
```

**SINCE**

1.2. LVO -108.

**INPUTS**

- `page`: a page of `node`'s document.
- `node`: the element.
- `which`: the states it is about, `HTMLSTATE_*` or'd together.
- `set`: those of them it has from now on; the others of `which` it
  has no more.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

True where anything changed, with `damage` set - empty where no style
changed with it, and nothing is drawn otherwise; false where nothing
did, for a node that is not an element of the page's document. Without
the memory true, the whole page damaged, and the page has nothing to
draw until it is laid out again.

**BEHAVIOR**

Each state is held by one element at a time: given to `node`, it is
taken from the element that had it. What holds one passes a part of
it to the elements it is in - `:hover` and `:active` are theirs too,
and `:focus-within` and `:target-within` -, as a browser has them.
Where anything changed, what it reaches by the page's style sheets is
styled again (css.library 1.14's `StateEffects`): the elements whose
states changed, what they hold, the siblings after them, as the rules
that test the states say. Where only what is drawn changed - colours,
backgrounds, borders' colours and corners, shadows, outlines,
decorations, a transform or a filter for another, the caret, the
pointer -, the page is painted again, not laid out, and `damage` is
where what is drawn changed: since 1.16 the display list painted
before and after are compared - where what changed moves with a
scroll, or something reads what is drawn under it (`backdrop-filter`),
it is the whole page. Since 1.19 only what the elements given new
styles draw is compared, found in each list, not the lists whole;
those are compared whole where the caret moved, or where the root's
or the body's style changed, whose background the canvas may take.
Else - a box's size, a pseudo-element that comes or goes, a state in
`:has()` - it is styled and laid out again whole for the viewport
`LayoutPage` last laid it out for, and `damage` is the whole page. Before the first `LayoutPage` the states
are kept for it.

**CONTEXT**

- Waits: as `LayoutPage` waits, where it lays the page out.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Process, as for `LayoutPage`.

**OWNERSHIP**

The page keeps the node until another is given the state or the
page goes: it must stay in the document that long.

Since 1.58 `HTMLSTATE_HOVER` given to an element in a `<video>` or
an `<audio>` with controls shows its controls while it plays, as
Chrome shows them as the pointer moves over it, for 2.5 seconds, and
taken from it hides them: `damage` is then the element's box, and
the answer TRUE though no style changed. A program gives it again as
the pointer moves.

**NOTES**

`HTMLSTATE_TARGET` is what a reader sets as it goes to a place on a
page - html.datatype's `DTM_GOTO` -, so a page draws its target as
its style sheet says. Since 1.9 a state styles again only what it
reaches, and lays out nothing where only what is drawn changes: a
reader may give `:hover` to every element the pointer is over.

**BUGS**

None known.

**SEE ALSO**

`LayoutPage`, `DrawPage`, `MarkPage`

**EXAMPLES**

```zig
const target = hb.FindHTMLElement(document, "notes") orelse return;
var damage: graphics.Rect = .{};
if (hb.SetNodeState(page, target, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage)) redraw(damage);
```

## TargetText

The text a URL's text directives name (`#:~:text=`) found on the page and marked `::target-text`.

**SYNOPSIS**

```zig
fn TargetText(hb: *HTMLBase, page: *html.Page, directives: ?[*:0]const u8, box: *graphics.Rect, damage: *graphics.Rect) u32
```

**SINCE**

1.6. LVO -144.

**INPUTS**

- `page`: a page `LayoutPage` laid out.
- `directives`: the URL's fragment directive, UTF-8 - what follows
  `:~:` in its fragment; the fragment whole will do -, or null to
  mark nothing.
- `box`: where the first text found is drawn goes, in pixels: what
  the program scrolls to.
- `damage`: where what must be drawn again goes, in pixels.

**RESULT**

How many of the directives' texts were found: 0 for none, with
`box` empty; `damage` where what was marked and what is are drawn,
empty where neither is anything.

**BEHAVIOR**

As URL Fragment Text Directives reads them, the `text=` directives
joined by `&` - others passed by -, each
`text=[prefix-,]start[,end][,-suffix]` with its parts
percent-encoded; each finds the first text on the page that fits:
- The page's text as it is shown is searched: its white space
  collapsed - a no-break space white space too -, generated content
  and what is not drawn left out. A
  block, an inline block, a float or a box positioned out of the
  flow is a text of its own, which a start or an end does not run
  across; the range from a start to its end may.
- A part found begins and ends where a word does; ASCII's capitals
  and small letters are not told apart.
- A prefix is followed by the start, the suffix follows the range,
  with nothing but white space between, across blocks as well.

The text found is drawn in the `::target-text` colours of the
element it is in - the system's `Mark` and `MarkText` where no rule
names it -, under what `MarkPage` marks. It is kept as the page is
laid out again, until `TargetText` is called once more.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken; the caller keeps other tasks off the page.
- Process: a Task will do.

**OWNERSHIP**

The page keeps the places found, not `directives`.

**NOTES**

A browser scrolls the first text found to the middle of the
viewport; the program does it with `box` and `ScrollNode`. Words
are told apart at what is no letter or digit of ASCII: a script
without spaces between its words is matched wherever its text is.

**BUGS**

None known.

**SEE ALSO**

`MarkPage`, `ScrollNode`, `DrawPage`

**EXAMPLES**

```zig
// https://example.org/page#:~:text=an%20example
var box: graphics.Rect = .{};
var damage: graphics.Rect = .{};
if (hb.TargetText(page, "text=an%20example", &box, &damage) > 0) {
    var damage2: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, box.min_y - view_height / 2, &damage2);
}
```
