// SPDX-License-Identifier: MIT
//! html.datatype 2: an HTML page as a browser shows it.
//!
//! A subclass of datatypesclass, no longer of text.datatype (the html
//! and css plan's §3.6): the page is html.library's. `OM_NEW` reads the
//! bytes - a file, memory, the clipboard - into a document with the
//! address they came from (`DTA_SourceAddress`), and makes the document
//! a page for the default public screen, with the program's hook to
//! fetch what it names (`DTA_FetchHook`): its style sheets then, its
//! pictures as it is laid out. A page fetches nothing without one.
//!
//! **Laid out on the layout process.** `GM_LAYOUT` is datatypesclass's,
//! which starts a process; there `DTM_ASYNCLAYOUT` lays the page out for
//! the object's box, on a stack of its own as large as a deep page
//! needs, so a long page takes as long as it takes and nothing waits on
//! it. `GM_RENDER` draws with `DrawPage`; while the page is being laid
//! out it draws the page as it was drawn last (since 2.5), and the
//! program, told the layout is done (`DTA_Sync`), has it drawn again. `DTA_TopVert` and
//! `DTA_TopHoriz` count pixels, as text.datatype's do.
//!
//! **What a reader does.** Dragging the pointer over the page marks its
//! text (`MarkPage`), in the colours the page's `::selection` gives;
//! `DTM_COPY` puts what is marked on the clipboard, as the page reads
//! (`PageText`). `DTM_GOTO` scrolls to the element whose `id` is the
//! name, or to the `<a>` whose `name` is, as the page's `scroll-margin`,
//! `scroll-padding` and snap put it (`RevealNode`), and makes it the
//! page's target (`:target`, `SetNodeState`); an empty name goes to the
//! top and leaves no target. A name with text directives (`:~:text=`,
//! since 2.1) marks the text they name `::target-text` and goes to the
//! first found (`TargetText`).
//!
//! **Used as a browser's page is** (since 2.1, with html.library 1.6). A
//! press let go where it was made is done as a browser does it with no
//! script (`ActivateNode`): the focus moved, a box ticked, a details
//! opened, a list of choices opened, a dialog shown, a form checked and
//! sent, a link followed. The gadget keeps the keyboard after a press on
//! a field, a line of text or a list of choices, and gives the keys to
//! the page (`PageKey`) - typing, Tab along the page's order, Enter
//! sending the form - until a press beside the page, the menu button, a
//! command key - but Amiga-C, X and V in a text field (since 2.16) - or
//! Escape. A link followed or a form sent is told the
//! program as `DTA_Link` with the object's `GA_RelVerify` gadget-up: the
//! address read against the page's own and its `<base>`, a GET's entries
//! its query; a POST's with `DTA_LinkMethod` `"POST"`, `DTA_LinkBody`,
//! `DTA_LinkBodyLength` and `DTA_LinkType` (datatypes.library 1.7). A
//! file field asks for its files in an ASL file requester of its own,
//! several where it says `multiple`, and takes their names
//! (`SetFieldValue`). The object is made with `GA_HoverMoves` (intuition
//! 1.124): the pointer over the page is the one its `cursor` asks for -
//! the hand over a link, the I-beam over text -, and the link or the
//! element under it has `:hover`, the one pressed `:active`. With
//! intuition 1.129 that goes on while a field has the keys; where the
//! button is let go the pointer is found before the page is busy taking
//! `:active` away, so that intuition's question at once has it (since
//! 2.14).
//!
//! **Text marked in a field by the pointer** (since 2.15, with
//! html.library 1.36). A press on a text field is done as the button goes
//! down, as Blink does it - the focus and the caret there -, and the
//! pointer moved with the button held marks the field's text from the
//! caret, not the page's (`MarkField`). The presses are counted as
//! intuition's `DoubleClick` says, each near the one before: a second
//! marks the word there, a third the line of text or the textarea's
//! paragraph, a drag after either growing the mark by whole ones. A
//! press with Shift in the field that has the focus takes the mark there.
//!
//! **Copy, cut and paste in a field** (since 2.16, with html.library
//! 1.37). Control-C, X and V in the field that has the keys - and
//! Amiga-C, X and V in a text field pressed, or one Tab took the focus
//! to (since 2.17, with html.library 1.41's `FocusNode`), which keeps
//! them from the menus, every other Amiga key still the window's - copy
//! what is marked in it to the clipboard (`FieldMarkText`), cut it -
//! copied, then taken out with Delete, nothing where the field is
//! `readonly` -, or put the clipboard's text in place of it
//! (`InsertFieldText`), as a browser takes a paste. They are done on the
//! layout process in their order with the keys. A password's text is not
//! copied. `DTM_COPY` copies what is marked in the field with the focus
//! where something is, else the page's text marked.
//!
//! **A box resized by its resizer** (since 2.18, with html.library
//! 1.44). A press where `HitPage` finds a box's resizer - a textarea's,
//! one with `resize` - holds it, as Blink takes it before what is under
//! it: no focus, no press on the page; the box is then resized as the
//! pointer is dragged until the button is let go (`ResizeNode`), on the
//! layout process, the last place dragged to replacing one not yet
//! done. The pointer over a resizer is the one the page asks for there.
//! A box's thumb is as long and as far along as its track is, which a
//! resizer's corner beside a bar alone shortens (`Scroll.track_v`,
//! `track_h`).
//!
//! **Chrome's bars** (since 2.19, with html.library 1.49). A box's bars
//! have an arrow button at each end: a press on one goes a line - 40
//! pixels - its way, then again after 250 milliseconds and every 50
//! after that while it is held and the pointer on it, as Chrome's do,
//! counted by the ticks' times; a press on a track goes a page towards
//! it, again in the same beat until the thumb is under the pointer. The
//! thumb and the track are where the page says they are
//! (`Scroll.thumb_v`, `track_v_at` and the others), and the thumb or the
//! arrow held is drawn pressed (`SetBarState`) until it is let go.
//!
//! **Films and sounds** (since 2.20, with html.library 1.58). The page
//! is made with `HPA_Media`: its `<video>` and `<audio>` elements play,
//! fetched through the program's hook, their controls Chrome's. A press
//! on one with controls is done as the button goes down, and again at
//! each place the pointer is dragged to with it held - the timeline
//! follows the drag, as Chrome's does (`ActivateNode`) -; the gadget
//! then keeps the keyboard, as after a press on a field, for its keys:
//! Space and Enter play and pause, the arrows move it and make it louder
//! or quieter (`PageKey`). While one plays, `:hover` is given again as
//! the pointer moves over it (`SetNodeState`), which shows its controls
//! for 2.5 seconds more. The frames come as `AnimatePage` asks - a
//! film's next picture, its controls' fade -, a tick apart at least and
//! five at most. Since 2.21, with html.library 1.62, where the pointer is
//! over one with controls - and once more as it leaves it, or the page -
//! the page is told where it is (`PointPage`) on the layout process: the
//! part of its controls under it is drawn as Chrome draws it - a
//! button's circle, the timeline's thumb, the volume slider opened
//! beside the mute button, which a press then sets the volume on -, and
//! only what changed is drawn again.
//! Since 2.22, with html.library 1.65, the program's hooks for what a
//! film's controls ask of it - `HPA_PictureInPicture`, `HPA_Download`,
//! `HPA_CaptionSettings`, given among the object's tags - are passed on
//! to the page as they were given: the menu's Picture in picture shows
//! the film in the program's window, Download hands it the film's
//! address, Caption settings opens its settings of captions. Each hook
//! is called on the layout process, which does the presses; the
//! program's window draws the film with `DrawMediaFrame` (`HDTA_Page`).
//! Since 2.23, with html.library 1.67, a program that sets
//! `HTMLDTA_PrefsChanged` as the user's settings change has the page
//! read the settings of captions again (`PagePrefsChanged`) on the layout
//! process, which lays it out again where they changed - where the view
//! was -: the captions shown change at once, as in Chrome.
//! Since 2.25, with html.library 1.75, `HPA_Refresh` given among the
//! object's tags is passed on to the page too: the program hears of the
//! page's `<meta http-equiv="refresh">` once it is laid out, and loads
//! it again or goes where it says after its seconds. The `title` under
//! the pointer is found as it moves (`GM_HOVER`), in a frame's page too,
//! and told to the object's target where it changed (`HTMLDTA_Title`),
//! for the program to show as Chrome shows its tooltip; a press or a key
//! takes it away. Activated from the keyboard (`ActivateGadget`), the
//! page takes the keys, the focus moved into it as Tab moves it.
//! Since 2.26, with html.library 1.77, `:hover` and `:active` given to a
//! scroll marker or button as the pointer moves onto it or off it; since
//! 2.27, with html.library 1.78, the page made with `HPA_ScrollParts`, so
//! that they are given again as it moves from one button to another of
//! the same element, a marker or a button pressed and pointed at as the
//! content is. Since 2.27 too, `HPA_Visited` given among the object's
//! tags is passed on to the page: the program says which of its links
//! the user visited, and they take their `:visited` colours.
//! Since 2.28, with html.library 1.79, the bar part and track piece
//! under the pointer told to the page as hovered and the one it left
//! as by itself, again when the pointer leaves the object or a held
//! bar is let go, so bars styled with ::-webkit-scrollbar-*:hover draw
//! as in Chrome.
//!
//! html.library does a press, a key and a state on a Process, laying the
//! page out again, and the input task is none: they are handed to the
//! layout process (`DoAsyncLayout`), which tells the program what to
//! draw again with `DTA_Sync`, as after any layout. The gadget stays
//! active until that is done, so that a link or a form is still told
//! with its gadget-up. Since 2.2, with html.library 1.9 - which styles
//! again only what a state reaches, and paints the page again where only
//! what is drawn changes -, `:hover` and `:active` are given to the
//! element under the pointer, as a browser gives them; with an older
//! html.library, which lays the page out again for each, to the link,
//! the button, the field or the label under it alone.
//!
//! **Parts laid out as they come near** (since 2.3, with html.library
//! 1.10). A page skips what a box with `content-visibility: auto` holds
//! while it is far from the view. Where the view or a box in the page
//! is scrolled so that such a part comes near, the page says so
//! (`PageStale`) as it is drawn, and the layout process lays it out
//! (`DoAsyncLayout`) - it is drawn as large as it was skipped till then
//! -; the page's size and the view told again, the view as the page
//! kept it on what it shows where parts above it grew.
//!
//! **Pages that move** (since 2.4, with html.library 1.12). A page's
//! CSS animations and transitions run. The layout process shows a frame
//! (`AnimatePage`) after each layout and each piece of the reader's
//! work - a transition `:hover` starts runs from there -, and tells the
//! program to draw it (`DTA_Sync`), as after any layout. While something
//! runs, the drawing of a frame hands the next to the layout process
//! (`DoAsyncLayout`), which waits a tick (a fiftieth of a second) and
//! shows it: one frame at a time, as fast as the page is laid out and
//! drawn and fifty a second at most, and none for a window that is not
//! drawn; a frame that draws nothing hands on the next itself (since
//! 2.20), so a film between two pictures goes on. Where
//! `ENV:Sys/ReducedMotion` is set, and not to `0`, the page
//! is made for a user who wants less motion (`HPA_ReducedMotion`): its
//! `prefers-reduced-motion: reduce` rules hold.
//!
//! **Drawn in one piece** (since 2.5). The page is drawn into a picture
//! of its own as large as the box, in the window's format, and laid onto
//! the window from there: what the window shows changes at once. While
//! the page is laid out again - the window made larger or smaller, a
//! part come near the view - the picture is what is drawn, as much of it
//! as fits, and where the box grew the colour the page had at its last
//! corner, as a browser shows a window it is still laying out; 2.4 drew
//! the screen's grey ground there till the layout was done. Without
//! memory for the picture the page is drawn on the window as before.
//! The picture is drawn whole each time it is made anew - the box's size
//! changed - or the view has moved since it was drawn, whatever part of
//! the window is asked for: a window made larger has its room drawn a
//! band of rows at a time, and a band asked for while the page is laid
//! out shows the picture. 2.5 to 2.12 drew only the part asked for into
//! a picture made anew, and the rest of it, never drawn, showed as
//! streaks of other pictures' pixels in the bands drawn after it.
//!
//! **Kept in tiles** (since 2.6, with html.library 1.15). What scrolls
//! with the page is kept in tiles 256 pixels high and as wide as the
//! page, 2048 at most (`DrawPageTagList`'s `HDPL_PAGE`): as the view is
//! scrolled, the tiles in it are laid into the picture, only those that
//! come into it drawn, and what is bound to the viewport - a header
//! fixed at the top, a sticky contents - drawn over them
//! (`HDPL_VIEWPORT`). A wheel's notch down Zig's language reference
//! takes half the time it took (1.3 ms against 2.6 on the NUC, 7.8
//! against 20.4 in q35). A tile is drawn again once the page changed -
//! laid out, worked, marked, a box in it scrolled, a frame shown -; the
//! first drawing after a change draws the view whole, as before, so a
//! page that moves, which changes with each frame, is drawn as 2.5 drew
//! it. What is drawn over what is bound comes with it (html.library
//! 1.18): Wikipedia's articles - a header sticky across the page,
//! boxes drawn after it - scroll in tiles too, a notch in 10.6 ms
//! against 20.4 drawn whole in q35. A page that may not be drawn in
//! parts - one that blends or filters what is under a box, as GitHub's
//! do - is drawn whole.
//! The tiles are as many as the view shows and a row above and below
//! it, 64 at most.
//!
//! **Drawn again where changed** (since 2.7, with html.library 1.16). A
//! `:hover` or `:active` that changes only what is drawn, and a frame of
//! the page's motion that does, damage only where that changed: only the
//! tiles there are drawn again, the view not drawn whole. A press, a
//! key, a layout and the rest still count as a change of all of it.
//!
//! **A press while the page is laid out** (since 2.8, with html.library
//! 1.6) is not waited for on intuition's input task, which holds every
//! window meanwhile - a long page's layout, after a `:hover` that moved
//! boxes, takes seconds. The press is kept where it was made: done once
//! the page can be asked, the button still held; let go before, it is
//! handed to the layout process as a press let go there, which finds
//! what was pressed once the page is laid out and does it - a link
//! followed then is told as any is, a field keeps the keyboard after
//! it. Dragged before the page could be asked, it marks nothing.
//!
//! **A page given back while it is laid out** (since 2.9, with
//! html.library 1.17) stops its layout first (`AbortLayout`): the task
//! that gives the object back - intuition's input task, where MultiView
//! replaces a layout.gadget's child for the next page, or for the one
//! before - waits for an element or a block of the layout, not for the
//! whole page, every window held meanwhile.
//!
//! **Boxes that move drawn over the tiles** (since 2.10, with
//! html.library 1.20). A box whose animations or transitions turn, move
//! or fade it is drawn apart from the tiles (`HDPL_MOVING`), from pixels
//! html.library keeps of it, between the tiles and what is bound to the
//! viewport; a frame or a `:hover` that only moved such boxes
//! (`MovedPart`) draws no tile again - the view is put together from the
//! tiles as they are. A page that blends or filters what is under a
//! box in what scrolls with it - GitHub's - is kept in tiles too
//! (html.library 1.20); one that does so in what is bound to the
//! viewport is still drawn whole.
//!
//! **Tiles drawn at once** (since 2.11, with html.library 1.23, which
//! lets several tasks draw a page's pieces). Where a drawing needs more
//! than one tile - the first view, a page down, a change across rows of
//! them, a window made larger - the task that draws the view posts a job
//! to exec's workers for each tile but one, as many as there are other
//! cores (`PostWork`), and each job and the task itself draw the next
//! tile not yet taken, till none is left; the view is put together from
//! them as before. The first drawing after a change is drawn in tiles
//! too, where the machine has as many cores as the view takes tiles -
//! three of 256 rows for a view of 720 -, not whole: the tiles then
//! take as long as one of them, and the next notch draws one row. With
//! an older html.library, on one core, or where a drawing needs one tile
//! - a wheel's notch -, they are drawn one after another on the task, as
//! 2.10 drew them. The view is drawn on a stack of the object's own, and
//! each job on one of its own, 64 KiB: a page's drawing goes deeper than
//! a program's stack leaves room for under intuition's calls.
//!
//! **A page that starts at its right** (since 2.12, with html.library
//! 1.25): one laid out `vertical-rl`, or read right to left and wider
//! than the window, is shown from its right end the first time it is
//! laid out - where `NodeScroll` puts the viewport -, its place down it
//! as the superclass has it. An older html.library answers 0 across, and
//! the view starts at the left as before.
//!
//! **Boxes that scroll.** A box in the page that scrolls (`overflow`)
//! is drawn with its own bars, as the page draws them (`DrawPage`), and
//! worked as a browser's are: the thumb dragged, a press on the track a
//! page towards it, the wheel over the box moving it as the view moves -
//! an eighth of what shows of it a notch, a line of 40 pixels at least -
//! until it goes no further, and the view after that (`GM_WHEEL`;
//! `HitPage`'s `scroller` and `part`, `NodeScroll`, `ScrollNode`). The
//! page's viewport is kept where the view is, so that a box fixed to it
//! is drawn and found there. Since 2.1 the page says what a turn
//! scrolls (`ScrollTarget`): up the chain of boxes as their
//! `overscroll-behavior` lets it, to where `scroll-snap-type` snaps -
//! the view too.
//!
//! The window's title is the page's `<title>`, its white space
//! collapsed; a page without one keeps the title it was made with. The
//! descriptor and the recognise call are 1.4's: a file named as a page
//! is one, bytes without a name are one when they start as a page does
//! (recognise.zig).
//!
//! **A program that wants more** reads the document and the page
//! (`HDTA_Document`, `HDTA_Page`) and goes on with html.library's
//! calls, between `DTA_Busy`'s ends - not while the page is laid out.
//!
//! It is on the 64-bit disks; the ESP32s' keep html.datatype 1.4, which
//! draws a page as text (html1/; the plan's decision D).

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const screens = intuition.screens;
const ie = sdk.devices.inputevent;
const gadgets = sdk.gadgets;
const support = gadgets.support;
const iffparse = sdk.iffparse;
const datatypes = sdk.datatypes;
const subclass = datatypes.subclass;
const dtc = datatypes.datatypesclass;
const hdc = datatypes.htmlclass;
const html = sdk.html;
const css = sdk.css;
const wn = intuition.windows;
const km = sdk.keymap;
const asl = sdk.asl;
const recognise_mod = @import("recognise.zig");
const DosBase = sdk.interface.dos.DosBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const IFFParseBase = sdk.interface.iffparse.IFFParseBase;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const KeymapBase = sdk.interface.keymap.KeymapBase;
const AslBase = sdk.interface.asl.AslBase;
const Class = classes.Class;
const Object = classes.Object;
const Base = gadgets.Base;
const TagItem = utility.TagItem;

/// The library the class is in; its ROM tag is `Library.resident_tag`.
/// Its one call, after the standard four, is the recognise function
/// datatypes.library asks.
///
/// datatypes.library is held because datatypesclass, the superclass, is
/// made when that library is first opened; html.library for the page,
/// iffparse.library because `DTM_COPY` writes an IFF form, dos.library
/// to read the file.
pub const Library = gadgets.ClassLibrary(.{
    .name = hdc.HTMLDTCLASS,
    .version = 2,
    .revision = 28,
    .date = "27.12.2026",
    .super = dtc.DATATYPESCLASS,
    .opens = &.{ datatypes.DATATYPESNAME, html.HTMLNAME, iffparse.IFFPARSENAME, dos.DOSNAME },
    .Instance = Data,
    .dispatch = dispatch,
    .functions = &.{exec.libraries.vec(recognise)},
});
comptime {
    _ = Library;
}

// The program's hook is handed to html.library as its own: the two are
// laid out alike.
comptime {
    if (@sizeOf(dtc.FetchHook) != @sizeOf(html.FetchHook) or
        @offsetOf(dtc.FetchHook, "fetch") != @offsetOf(html.FetchHook, "fetch") or
        @offsetOf(dtc.FetchHook, "release") != @offsetOf(html.FetchHook, "release") or
        @offsetOf(dtc.FetchHook, "data") != @offsetOf(html.FetchHook, "data"))
        @compileError("datatypes' FetchHook and html.library's are not laid out alike");
}

const opened_datatypes = 0;
const opened_html = 1;
const opened_iffparse = 2;
const opened_dos = 3;

/// The first html.library with what a reader does (`SetNodeState`,
/// `MarkPage`).
const HTML_REVISION = 2;
/// The first with forms used, keys, text directives and the scrolling a
/// page asks (`ActivateNode` to `RevealNode`); an older one is read and
/// shown as 2.0 shows it.
const FORMS_REVISION = 6;
/// The first that styles again only what a state reaches: `:hover`
/// given to every element.
const RESTYLE_REVISION = 9;
/// The first that skips the parts of a page far from the view
/// (`content-visibility: auto`) and says when one came near
/// (`PageStale`).
const STALE_REVISION = 10;
/// The first that runs a page's animations and transitions
/// (`AnimatePage`, `HPA_ReducedMotion`).
const ANIMATE_REVISION = 12;
/// The first that draws a page in parts (`DrawPageTagList`): what
/// scrolls with it kept in tiles.
const PARTS_REVISION = 15;
/// The first that stops a layout under way on another task
/// (`AbortLayout`): a page given back mid-layout is not waited for.
const ABORT_REVISION = 17;
/// The first that draws the boxes that move apart (`HDPL_MOVING`) and
/// says where only they moved (`MovedPart`).
const MOVING_REVISION = 20;
/// The first that lets several tasks draw a page's pieces at once
/// (`DrawPageTagList`'s `HDPL_PAGE`): the tiles drawn at once.
const SHARED_REVISION = 23;
/// The first that marks text in a field by the pointer (`MarkField`).
const FIELD_MARK_REVISION = 36;
/// The first that reads what is marked in a field and puts text into
/// one (`FieldMarkText`, `InsertFieldText`): copy, cut and paste.
const FIELD_CLIP_REVISION = 37;
/// The first that says which element has the focus (`FocusNode`): the
/// text field Tab took it to keeps Amiga-C, X and V.
const FOCUS_REVISION = 41;
/// html.library 1.49: Chrome's bars - arrows, the thumbs told,
/// `SetBarState`.
const BARS_REVISION = 49;
/// html.library 1.58: films and sounds played (`HPA_Media`), their
/// controls worked by presses, drags, keys and `:hover` (since 2.20).
const MEDIA_REVISION = 58;
/// html.library 1.62: the pointer told the page (`PointPage`): the parts
/// of a film's controls under it drawn hovered (since 2.21).
const POINT_REVISION = 62;
/// html.library 1.67: the user's settings of captions read again
/// (`PagePrefsChanged`, since 2.23).
const PREFS_REVISION = 67;
/// html.library 1.77: scroll markers and buttons, `:hover` and `:active`
/// theirs where the pointer is over them.
const SCROLL_BOXES_REVISION = 77;
/// html.library 1.78: scroll markers and buttons told by their own
/// `Hit.part` (`HPA_ScrollParts`).
const SCROLL_PARTS_REVISION = 78;
/// The first exec that tells how many cores it runs on (`CoreCount`),
/// and posts jobs to their workers (`PostWork`, 1.27).
const EXEC_CORES_REVISION = 33;

/// How long the layout process waits before a frame at least, in ticks
/// of a fiftieth of a second: fifty frames a second at most.
const frame_wait = 1;
/// And at most: a frame is shown five ticks after the last at the
/// latest, whatever the page says.
const frame_wait_most = 5;

/// The ticks the layout process waits before the next frame, as long as
/// `AnimatePage` said it is from now (`next`, in microseconds) - a
/// film's next picture 40 milliseconds on is two (since 2.20) -, between
/// `frame_wait` and `frame_wait_most`.
fn frameTicks(next: u32) u32 {
    return std.math.clamp(next / 20_000, frame_wait, frame_wait_most);
}
/// The variable that says the user wants less motion: set, and not to
/// `0`.
const reduced_motion_var = "Sys/ReducedMotion";

/// The stack a page is laid out on: a page's boxes are laid out by
/// calls in calls, as deep as its elements are in each other.
const layout_stack = 512 * 1024;
/// The stack of what is asked on intuition's input task (`input_stack`).
const input_stack_size = 64 * 1024;
/// The stack a view is drawn on (`draw_stack`, since 2.11), and each job
/// that draws its tiles on another core: DrawPage's calls go deep - a
/// group's effects drawn by vector.library under a box's text -, deeper
/// than a program's 32 KiB leave under intuition's and
/// datatypes.library's calls, or an exec worker's.
const draw_stack_size = 64 * 1024;

/// The longest link told - a form's GET with its entries -, the longest
/// body type and the longest title.
const link_most = 4095;
const type_most = 255;
const title_most = 255;
/// How many keys wait for the layout process at most.
const key_most = 32;
/// The stack an ASL requester is asked on: the layout process's own is
/// small.
const requester_stack = 64 * 1024;

/// Raw keys that type no character, as a page takes them.
const RAW_BACKSPACE = 0x41;
const RAW_TAB = 0x42;
const RAW_ENTER = 0x43;
const RAW_RETURN = 0x44;
const RAW_ESCAPE = 0x45;
const RAW_DELETE = 0x46;
const RAW_PAGEUP = 0x48;
const RAW_PAGEDOWN = 0x49;
const RAW_UP = 0x4C;
const RAW_DOWN = 0x4D;
const RAW_RIGHT = 0x4E;
const RAW_LEFT = 0x4F;
const RAW_HOME = 0x70;
const RAW_END = 0x71;
const RAW_LAMIGA = 0x66;
const RAW_RAMIGA = 0x67;
const COMMAND = ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_RCOMMAND;
/// Copy, cut and paste in a field, queued with the keys (since 2.16):
/// codes no key `PageKey` takes has.
const CLIP_KEY: u32 = 1 << 30;
const CLIP_COPY = CLIP_KEY | 'c';
const CLIP_CUT = CLIP_KEY | 'x';
const CLIP_PASTE = CLIP_KEY | 'v';

/// How large a window on a page looks right before it is laid out: a
/// page as a browser's window shows one.
const nominal_width = 800;
const nominal_height = 600;

/// How far the pointer goes from the press before it marks, in pixels:
/// a press that wobbles is still a press on a link.
const drag_slack = 3;

/// The view's place before the page's viewport is told it.
const unknown_view = std.math.minInt(i32);

/// A notch of the wheel moves a box in the page a line at least, in
/// pixels.
const wheel_line = 40;

/// html.datatype's part of an object.
pub const Data = extern struct {
    document: ?*html.Document = null,
    page: ?*html.Page = null,
    /// Kept by whatever lays the page out, changes it or asks it: held
    /// shared to draw and to ask what is where, alone to lay out, to
    /// mark and to go somewhere.
    lock: exec.SignalSemaphore = undefined,
    screen: html.Screen = .{},
    /// The viewport the page was laid out for, and how large it came
    /// out, in pixels; 0 before.
    laid_width: i32 = 0,
    laid_height: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    /// The press: where it was in the page, the link it was on, and
    /// whether the pointer has gone far enough to mark.
    press_x: i32 = 0,
    press_y: i32 = 0,
    press: html.Place = .{},
    press_link: ?*const html.Node = null,
    dragging: bool = false,
    /// What is marked: from `press` to `now`.
    marked: bool = false,
    now: html.Place = .{},
    /// The element `DTM_GOTO` made the page's target; null for none.
    target: ?*const html.Node = null,
    /// Where the page's viewport was scrolled to (`ScrollNode` for no
    /// node), in pixels: the view's place when it was drawn last.
    view_x: i32 = unknown_view,
    view_y: i32 = 0,
    /// A box's bar held: the box, the part (`HTMLHP_*`), along which
    /// side, where the pointer and the box were at the press, and how
    /// far the box goes for how far the thumb may; an arrow's or a
    /// track's way, whether the pointer is still on it and how many
    /// steps it went again since the press (since 2.19).
    held: ?*const html.Node = null,
    held_part: u32 = 0,
    held_back: bool = false,
    held_over: bool = false,
    held_steps: u32 = 0,
    held_vertical: bool = false,
    held_from: i32 = 0,
    held_at: i32 = 0,
    held_most: i32 = 0,
    held_travel: i32 = 0,
    /// The stack what is asked on intuition's input task runs on: a
    /// press's and a drag's `HitPage` and `MarkPage` walk the page's
    /// boxes as deep as they are in each other, and that task's own stack
    /// is small. One call at a time is on it: a hit is asked on the input
    /// task alone, holding the page shared, and a mark holds it alone.
    input_stack: ?*anyopaque = null,
    /// The stack the view is drawn on (2.11): one drawing at a time is on
    /// it, under `shown_lock`. Null without memory for it: drawn on the
    /// caller's.
    draw_stack: ?*anyopaque = null,
    /// The link the press was let go on, or the form sent (`DTA_Link`);
    /// empty for none.
    link: [link_most + 1]u8 = @splat(0),
    title: [title_most + 1]u8 = @splat(0),
    /// How the link is fetched (`DTA_LinkMethod`), a POST's body and its
    /// type (`DTA_LinkBody`, `DTA_LinkBodyLength`, `DTA_LinkType`).
    method: [8]u8 = "GET\x00\x00\x00\x00\x00".*,
    body: ?[*]u8 = null,
    body_length: usize = 0,
    link_type: [type_most + 1]u8 = @splat(0),
    /// Whether html.library uses the page as well as reads it (1.6).
    forms: bool = false,
    /// Whether it styles again only what a state reaches (1.9).
    restyles: bool = false,
    /// Whether it says when parts skipped came near the view (1.10).
    stales: bool = false,
    /// The layout process was asked to lay out the parts that came near
    /// the view (`PageStale`), and has not yet.
    stale_asked: bool = false,
    /// The page as it was drawn last, as large as the box was then
    /// (since 2.5): drawn into first and laid onto the window in one
    /// piece, and shown while the page is laid out again. Kept by
    /// `shown_lock`: a window's refresh and the program's draw it on
    /// tasks of their own.
    shown: ?*rtg.Surface = null,
    shown_rp: ?*graphics.RastPort = null,
    shown_width: i32 = 0,
    shown_height: i32 = 0,
    /// The picture drawn whole, at the view's place (`shown_x`,
    /// `shown_y`) (since 2.13): till it is, it is drawn whole, and not
    /// shown while the page is laid out.
    shown_whole: bool = false,
    shown_x: i32 = 0,
    shown_y: i32 = 0,
    shown_lock: exec.SignalSemaphore = undefined,
    /// What the gadget is doing while it is active.
    mode: Mode = .none,
    /// The press was on what takes keys: the gadget keeps the keyboard
    /// after it.
    field: bool = false,
    /// What was pressed, as `ActivateNode` takes it.
    press_node: ?*const html.Node = null,
    /// Whether html.library marks text in a field by the pointer (1.36).
    field_marks: bool = false,
    /// Whether it copies a field's text out and puts text in (1.37).
    field_clip: bool = false,
    /// Whether it says which element has the focus (1.41).
    focus_told: bool = false,
    /// html.library 1.49's bars: arrow buttons, the thumbs it tells
    /// (`Scroll.thumb_v`), `SetBarState` (since 2.19).
    bars: bool = false,
    /// html.library 1.58's films and sounds (`HPA_Media`, since 2.20).
    media: bool = false,
    /// Whether html.library is told where the pointer is (`PointPage`,
    /// 1.62); and whether it was last told a place over a media element
    /// with controls, by the input task (since 2.21).
    points: bool = false,
    pointed: bool = false,
    /// html.library 1.67's `PagePrefsChanged`, for a page that plays
    /// films; and whether the program set `HTMLDTA_PrefsChanged` since
    /// the layout process last asked it (since 2.23).
    prefs: bool = false,
    prefs_asked: bool = false,
    /// The press was on a `<video>` or an `<audio>` with controls, done
    /// as it went down: each place the pointer is dragged to with the
    /// button held is pressed too, and nothing more is done where it is
    /// let go (since 2.20).
    in_media: bool = false,
    /// Where it was last pressed at by a drag.
    media_x: i32 = 0,
    media_y: i32 = 0,
    /// The press was on a text field, done as it went down: the pointer
    /// moved with the button held marks the field's text, and nothing
    /// more is done where it is let go (since 2.15).
    in_field: bool = false,
    /// Shift held at the press, and when it was (the event's time).
    press_shift: bool = false,
    press_seconds: u32 = 0,
    press_micros: u32 = 0,
    /// How many presses this one is of a row near enough in time and
    /// place - 1, 2 or 3 -, and the last one's: where, when, and how many
    /// of a row on a text field it was, 0 for one elsewhere.
    press_clicks: u32 = 1,
    click_x: i32 = 0,
    click_y: i32 = 0,
    click_seconds: u32 = 0,
    click_micros: u32 = 0,
    clicks: u32 = 0,
    /// The text field a press gave the focus to last; null once Tab,
    /// Escape or a press elsewhere moved it - until the layout process,
    /// all the work asked done, finds the focus in one, where Tab took
    /// it (`Work.focus_field`, since 2.17).
    focus_field: ?*const html.Node = null,
    /// Where the pointer was last asked to mark a field's text to.
    extend_x: i32 = 0,
    extend_y: i32 = 0,
    /// The pointer last shown over the page (`GM_HOVER`'s answer), for
    /// a move while the page is busy.
    pointer_type: u32 = 0,
    /// The element `:hover` was last asked for, by the input task; and
    /// those that have `:hover` and `:active`, by the layout process.
    hover_asked: ?*const html.Node = null,
    hovered: ?*const html.Node = null,
    /// The box that scrolls where `:hover` was last asked, by the input
    /// task: a scroll marker or button is outside the scroller its
    /// element or its own content is in, and asked again for as the
    /// pointer moves onto it (html.library 1.77).
    hover_scroller: ?*const html.Node = null,
    scroll_boxes: bool = false,
    /// The part (`HTMLHP_SCROLL_*`) where `:hover` was last asked, by the
    /// input task: moved from one scroll button to another of the same
    /// element, it is asked again (html.library 1.78).
    hover_part: u32 = html.HTMLHP_CONTENT,
    scroll_parts: bool = false,
    /// The titles found under the pointer (`HTMLDTA_Title`, since 2.25),
    /// by the input task: two, the one told and the one the next is
    /// found in, so that what the program reads is not written into as
    /// the pointer moves on.
    tips: [2][tip_most + 1]u8 = @splat(@splat(0)),
    /// Which of them holds the title last found, and whether there is
    /// one.
    tip_at: u8 = 0,
    tip_found: bool = false,
    /// The title told: the one found, or null - none, or taken away by a
    /// press or a key (`hushTitle`) until the pointer comes to another.
    tip: ?[*:0]const u8 = null,
    activated: ?*const html.Node = null,
    /// keymap.library, for the keys typed into the page.
    keymap: ?*exec.Library = null,
    /// What the reader did, for the layout process to do.
    work: Work = .{},
    /// Whether html.library runs the page's animations (1.12).
    animates: bool = false,
    /// Something on the page runs: the drawing asks for the next frame
    /// (`AnimatePage` answered more than 0), set by the layout process.
    moving: bool = false,
    /// How long until the next frame is due, in microseconds, as
    /// `AnimatePage` last answered (since 2.20).
    frame_next: u32 = 0,
    /// The next frame was handed to the layout process, which has not
    /// yet shown it.
    frame_asked: bool = false,
    /// The layout process handed the next frame to itself, the last
    /// drawing nothing (since 2.20).
    frame_again: bool = false,
    /// A pass of the layout process changed what is drawn and the view
    /// has not been drawn since: the layout process tells the program
    /// (`DTA_Sync`) before it hands itself another frame, as a pass that
    /// is followed by another is told only once that one is done
    /// (since 2.22).
    undrawn: bool = false,
    /// Whether html.library draws a page in parts (1.15).
    parts: bool = false,
    /// Whether html.library stops a layout under way (1.17).
    aborts: bool = false,
    /// Whether html.library draws the boxes that move apart (1.20).
    moves: bool = false,
    /// Whether several tasks may draw the page's pieces at once
    /// (html.library 1.23), and how many cores exec runs on: the tiles a
    /// drawing needs drawn at once where it is more than one.
    shares: bool = false,
    cores: u32 = 1,
    /// Counts the changes to what the page draws - laid out, worked,
    /// marked, a box in it scrolled, a frame shown -, all but the view
    /// scrolled: under `lock` held alone. A tile drawn at another count
    /// is drawn again.
    painted: u32 = 0,
    /// What scrolls with the page, kept in tiles (since 2.6); made as it
    /// is first drawn in them. Kept by `shown_lock`.
    tiles: ?*Tiles = null,
};

/// What the gadget is doing while it is active: a press held, a box's
/// thumb dragged, a press let go being done, the keyboard kept; a press
/// made while the page was laid out, held until it can be asked
/// (`deferredInput`); a box's resizer held (since 2.18).
const Mode = enum(u8) { none, pressing, thumb, waiting, keys, deferred, resize, repeat };

/// What the reader did that html.library does on a Process - a press, a
/// key, `:hover` and `:active` -, handed by the input task to the layout
/// process (`DoAsyncLayout`); and what came of it. Held a moment at a
/// time by either.
const Work = extern struct {
    lock: exec.SignalSemaphore = undefined,
    /// `:hover` and `:active` asked for, and whether that is new.
    hover: ?*const html.Node = null,
    hover_new: bool = false,
    active: ?*const html.Node = null,
    active_new: bool = false,
    /// A press let go: on what, where on the page; or, where `press_find`,
    /// on what the layout process finds there - one made while the page
    /// was laid out.
    press: bool = false,
    press_node: ?*const html.Node = null,
    press_find: bool = false,
    press_x: i32 = 0,
    press_y: i32 = 0,
    /// The press is the pointer dragged on a media element with the
    /// button held (since 2.20): done before `:active` is taken away.
    press_drag: bool = false,
    /// `:hover` asked for again for the element that has it: a media
    /// element the pointer moved over while it plays (since 2.20).
    hover_again: bool = false,
    /// Where the pointer is, to be told the page (`PointPage`, since
    /// 2.21): the last place asked; (-1, -1) gone from it.
    point: bool = false,
    point_x: i32 = 0,
    point_y: i32 = 0,
    /// The keys typed, in order.
    keys: [key_most]u32 = @splat(0),
    key_count: u32 = 0,
    /// Text marked in the field with the focus (`MarkField`, since 2.15):
    /// a word or a line by a second or a third press, and the last place
    /// the pointer dragged the mark to; each after the press, and after
    /// as many of `keys` as were typed before it.
    unit: bool = false,
    unit_how: u32 = 0,
    unit_x: i32 = 0,
    unit_y: i32 = 0,
    unit_after: u32 = 0,
    extend: bool = false,
    extend_x: i32 = 0,
    extend_y: i32 = 0,
    extend_after: u32 = 0,
    /// A box's resizer pressed, and the last place it was dragged to
    /// (`ResizeNode`, since 2.18), done after the press.
    resize_start: bool = false,
    resize_start_x: i32 = 0,
    resize_start_y: i32 = 0,
    resize: bool = false,
    resize_x: i32 = 0,
    resize_y: i32 = 0,
    /// The presses, keys, marks and resizes given and not yet done.
    pending: u32 = 0,
    /// What the last done that asks the program anything asked:
    /// `HTMLACT_SUBMIT` or `HTMLACT_LINK`, the link kept to be told;
    /// `HTMLACT_NONE`.
    outcome: u32 = html.HTMLACT_NONE,
    /// A press found by the layout process (`press_find`) was done, and
    /// whether it was on what takes keys: for the gadget to keep the
    /// keyboard after it.
    found: bool = false,
    found_field: bool = false,
    /// The text field the focus was in after the last press or keys done
    /// (`FocusNode`, since 2.17), null for none; `focus_new` until the
    /// input task takes it, once no work waits.
    focus_field: ?*const html.Node = null,
    focus_new: bool = false,
};

fn htmlOf(base: *Base) *HTMLBase {
    return @ptrCast(base.opened[opened_html].?);
}

/// datatypes.library's question, asked once the name has matched or when
/// there is none: whether the bytes are a page. 1.4's, as it was.
fn recognise(_: *Base, context: *datatypes.DTHookContext) callconv(.c) bool {
    const fib = context.fib orelse return false;
    if (fib.file_name[0] != 0) return true;
    const buffer = context.buffer orelse return false;
    return recognise_mod.looksLikePage(buffer[0..context.buffer_length]);
}

fn askSuper(base: *Base, cl: *Class, o: *Object, attr: utility.Tag) i32 {
    return @truncate(@as(isize, @bitCast(subclass.superAsk(base.intuition_base, cl, o, attr))));
}

// --- made and given back ------------------------------------------------------

/// The page read, made and titled. What went wrong, or 0.
fn make(base: *Base, cl: *Class, o: *Object, dl: *DosBase, given: ?[*]const TagItem) i32 {
    const sys = base.sys_base;
    const ib = base.intuition_base;
    const hb = htmlOf(base);
    const own = classes.instData(Data, cl, o);
    if (hb.lib().revision < HTML_REVISION and hb.lib().version <= html.HTML_VERSION) return datatypes.DTERROR_INVALID_DATA;
    own.forms = hb.lib().revision >= FORMS_REVISION or hb.lib().version > html.HTML_VERSION;
    own.restyles = hb.lib().revision >= RESTYLE_REVISION or hb.lib().version > html.HTML_VERSION;
    own.stales = hb.lib().revision >= STALE_REVISION or hb.lib().version > html.HTML_VERSION;
    own.animates = hb.lib().revision >= ANIMATE_REVISION or hb.lib().version > html.HTML_VERSION;
    own.parts = hb.lib().revision >= PARTS_REVISION or hb.lib().version > html.HTML_VERSION;
    own.aborts = hb.lib().revision >= ABORT_REVISION or hb.lib().version > html.HTML_VERSION;
    own.moves = hb.lib().revision >= MOVING_REVISION or hb.lib().version > html.HTML_VERSION;
    own.shares = hb.lib().revision >= SHARED_REVISION or hb.lib().version > html.HTML_VERSION;
    own.field_marks = hb.lib().revision >= FIELD_MARK_REVISION or hb.lib().version > html.HTML_VERSION;
    own.field_clip = hb.lib().revision >= FIELD_CLIP_REVISION or hb.lib().version > html.HTML_VERSION;
    own.focus_told = hb.lib().revision >= FOCUS_REVISION or hb.lib().version > html.HTML_VERSION;
    own.bars = hb.lib().revision >= BARS_REVISION or hb.lib().version > html.HTML_VERSION;
    own.media = hb.lib().revision >= MEDIA_REVISION or hb.lib().version > html.HTML_VERSION;
    own.points = hb.lib().revision >= POINT_REVISION or hb.lib().version > html.HTML_VERSION;
    own.prefs = own.media and (hb.lib().revision >= PREFS_REVISION or hb.lib().version > html.HTML_VERSION);
    own.scroll_boxes = hb.lib().revision >= SCROLL_BOXES_REVISION or hb.lib().version > html.HTML_VERSION;
    own.scroll_parts = hb.lib().revision >= SCROLL_PARTS_REVISION or hb.lib().version > html.HTML_VERSION;
    if (sys.lib().revision >= EXEC_CORES_REVISION or sys.lib().version > 1) own.cores = @max(sys.CoreCount(), 1);
    // Told of the pointer's moves over it, for the pointer the page asks
    // and its `:hover` (intuition 1.124; an older one does not look).
    if (own.forms) {
        gc.gadget(o).flags |= gc.GFLG_HOVERMOVES;
        own.keymap = sys.OpenLibrary(km.KEYMAPNAME, 0);
    }

    own.input_stack = sys.AllocVec(input_stack_size, exec.MEMF_ANY) orelse return dos.ERROR_NO_FREE_STORE;
    own.draw_stack = sys.AllocVec(draw_stack_size, exec.MEMF_ANY);
    const bytes = switch (subclass.readSource(sys, dl, ib, cl, o)) {
        .got => |read| read,
        .too_large => return datatypes.DTERROR_TOO_LARGE,
        .no_file => return datatypes.DTERROR_COULDNT_OPEN,
    };
    defer sys.FreeVec(bytes.ptr);
    // Where it came from, which its addresses are read against: what the
    // program says, else the file's name.
    const address: ?[*:0]const u8 = @ptrFromInt(subclass.superAsk(ib, cl, o, dtc.DTA_SourceAddress));
    const document_tags = [_]TagItem{
        .{ .tag = if (address != null) html.HTMLA_Address else utility.TAG_IGNORE, .data = @intFromPtr(address) },
        .{},
    };
    const document = hb.ParseHTMLTagList(bytes.ptr, bytes.len, &document_tags) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    own.document = document;

    // The default public screen's ground says whether the user prefers
    // a dark page.
    if (ib.LockPubScreen(null)) |screen| {
        const draw_info = ib.GetScreenDrawInfo(screen);
        own.screen.ground = draw_info.pens[screens.BACKGROUNDPEN] | 0xFF00_0000;
        ib.FreeScreenDrawInfo(screen, draw_info);
        ib.UnlockPubScreen(null, screen);
    }
    const hook: ?*const dtc.FetchHook = @ptrFromInt(subclass.superAsk(ib, cl, o, dtc.DTA_FetchHook));
    const page_tags = [_]TagItem{
        .{ .tag = html.HPA_Screen, .data = @intFromPtr(&own.screen) },
        .{ .tag = if (hook != null) html.HPA_Fetch else utility.TAG_IGNORE, .data = @intFromPtr(hook) },
        .{ .tag = if (own.animates) html.HPA_ReducedMotion else utility.TAG_IGNORE, .data = @intFromBool(reducedMotion(dl)) },
        .{ .tag = if (own.media) html.HPA_Media else utility.TAG_IGNORE, .data = 1 },
        // Scroll markers and buttons by their own part, for `:hover`
        // moved between them (html.library 1.78; since 2.27).
        .{ .tag = if (own.scroll_parts) html.HPA_ScrollParts else utility.TAG_IGNORE, .data = 1 },
        // The program's hooks for what a film's controls ask of it,
        // passed on as it gave them (html.library 1.65; since 2.22).
        pageTag(given, html.HPA_PictureInPicture),
        pageTag(given, html.HPA_Download),
        pageTag(given, html.HPA_CaptionSettings),
        // How a picture of another origin is fetched in CORS mode - a
        // `shape-outside` image -, passed on as given (html.library 1.74).
        pageTag(given, html.HPA_CorsFetch),
        // What the program does with the page's refresh, passed on as
        // given (html.library 1.75).
        pageTag(given, html.HPA_Refresh),
        // Which links the user visited, for `:visited`, passed on as
        // given (html.library 1.78; since 2.27).
        pageTag(given, html.HPA_Visited),
        .{},
    };
    own.page = hb.CreatePageTagList(document, &page_tags) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;

    // The page's name, and what a window it is shown in is titled.
    if (titleOf(hb, document, &own.title)) {
        subclass.superTell(ib, cl, o, &[_]TagItem{
            .{ .tag = dtc.DTA_ObjName, .data = @intFromPtr(&own.title) },
            .{ .tag = dtc.DTA_Title, .data = @intFromPtr(&own.title) },
            .{},
        });
    }
    subclass.superTell(ib, cl, o, &[_]TagItem{
        .{ .tag = dtc.DTA_NominalHoriz, .data = nominal_width },
        .{ .tag = dtc.DTA_NominalVert, .data = nominal_height },
        .{ .tag = dtc.DTA_HorizUnit, .data = 1 },
        .{ .tag = dtc.DTA_VertUnit, .data = 1 },
        .{},
    });
    return 0;
}

/// The tag `wanted` among those the object was made with, to be passed
/// on to the page as it was given; one the page passes by where there is
/// none.
fn pageTag(given: ?[*]const TagItem, wanted: utility.Tag) TagItem {
    var at = given orelse return .{ .tag = utility.TAG_IGNORE, .data = 0 };
    while (true) {
        const t = at[0];
        switch (t.tag) {
            utility.TAG_DONE => return .{ .tag = utility.TAG_IGNORE, .data = 0 },
            utility.TAG_MORE => {
                if (t.data == 0) return .{ .tag = utility.TAG_IGNORE, .data = 0 };
                at = @ptrFromInt(t.data);
                continue;
            },
            utility.TAG_SKIP => {
                at += t.data + 1;
                continue;
            },
            else => if (t.tag == wanted) return t,
        }
        at += 1;
    }
}

/// The page's `<title>`, its white space collapsed, into `into`; false
/// where it has none, or an empty one.
fn titleOf(hb: *HTMLBase, document: *html.Document, into: *[title_most + 1]u8) bool {
    const title = hb.QueryHTML(document.node, "title") orelse return false;
    var room: [title_most * 2 + 1]u8 = undefined;
    const length = @min(hb.HTMLText(title, &room, room.len), room.len - 1);
    var n: usize = 0;
    var space = false;
    for (room[0..length]) |c| {
        const blank = c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
        if (blank) {
            space = n > 0;
            continue;
        }
        if (space) {
            if (n + 1 >= title_most) break;
            into[n] = ' ';
            n += 1;
            space = false;
        }
        if (n >= title_most) break;
        into[n] = c;
        n += 1;
    }
    // Not in the middle of a character.
    if (n == title_most) {
        while (n > 0 and into[n] & 0xC0 == 0x80) n -= 1;
        if (n > 0 and into[n - 1] & 0xC0 == 0xC0) n -= 1;
    }
    into[n] = 0;
    return n > 0;
}

/// Whether the user wants less motion: `ENV:Sys/ReducedMotion` set, and
/// not to `0`.
fn reducedMotion(dl: *DosBase) bool {
    var value: [8]u8 = undefined;
    const length = dl.GetVar(reduced_motion_var, &value, value.len, dos.GVF_GLOBAL_ONLY);
    if (length < 0) return false;
    return !(length == 1 and value[0] == '0');
}

fn dispose(base: *Base, own: *Data) void {
    const sys = base.sys_base;
    const hb = htmlOf(base);
    // A layout under way stopped first (html.library 1.17): it lets go of
    // the page after an element or a block, not the whole of it. The page
    // is the object's from its making to here, so it is had without the
    // lock.
    if (own.aborts) {
        if (own.page) |page| hb.AbortLayout(page, true);
    }
    // Nothing goes while the page is laid out.
    sys.ObtainSemaphore(&own.lock);
    defer sys.ReleaseSemaphore(&own.lock);
    hb.DisposePage(own.page);
    own.page = null;
    hb.DisposeHTMLDocument(own.document);
    own.document = null;
    if (own.input_stack) |stack| sys.FreeVec(stack);
    own.input_stack = null;
    if (own.draw_stack) |stack| sys.FreeVec(stack);
    own.draw_stack = null;
    if (own.body) |body| sys.FreeVec(body);
    own.body = null;
    if (own.keymap) |lib| sys.CloseLibrary(lib);
    own.keymap = null;
    sys.ObtainSemaphore(&own.shown_lock);
    defer sys.ReleaseSemaphore(&own.shown_lock);
    forgetShown(base.graphics_base, own);
    if (own.tiles) |tiles| {
        forgetTiles(base.graphics_base, tiles);
        for (tiles.stacks) |kept| if (kept) |stack| sys.FreeVec(stack);
        sys.FreeVec(tiles);
        own.tiles = null;
    }
}

// --- laid out -----------------------------------------------------------------

/// What `layOutOn` is handed on its stack.
const LayoutJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    width: u32,
    height: u32,
};

fn layOutOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *LayoutJob = @ptrCast(@alignCast(arg.?));
    return job.hb.LayoutPage(job.page, job.width, job.height);
}

/// The page laid out for the object's box, on the layout process, the
/// reader's work done (`Work`), and the superclass told what came of it.
fn layOutFor(base: *Base, cl: *Class, o: *Object, info: *classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const own = classes.instData(Data, cl, o);
    const box = gc.boxFor(gc.gadget(o), info);
    const width = @max(box.width, 1);
    const height = @max(box.height, 1);
    // A frame the drawing asked for: shown a tick from now, so that a
    // page that moves leaves the machine time between its frames.
    const frame_asked = @atomicLoad(bool, &own.frame_asked, .acquire) or own.frame_again;
    own.frame_again = false;
    defer @atomicStore(bool, &own.frame_asked, false, .release);
    if (frame_asked) {
        const dl: *DosBase = @ptrCast(base.opened[opened_dos].?);
        dl.Delay(frameTicks(@atomicLoad(u32, &own.frame_next, .acquire)));
    }
    var work = WorkJob{ .hb = htmlOf(base), .sys = sys, .own = own, .ip = @ptrCast(base.opened[opened_iffparse]) };
    if (own.forms) takeWork(sys, own, &work);
    defer if (own.forms) workDone(sys, own, &work);
    sys.ObtainSemaphore(&own.lock);
    const page = own.page orelse {
        sys.ReleaseSemaphore(&own.lock);
        return;
    };
    // Parts of the page that came near the view laid out, at the size
    // it has (`PageStale`): the view where the page kept it, on what it
    // shows.
    const stale = own.stales and own.laid_width != 0 and htmlOf(base).PageStale(page);
    own.stale_asked = false;
    // The user's settings of captions read again where the program said
    // they changed (`HTMLDTA_PrefsChanged`, since 2.23): the page styled
    // and laid out again where they did, where its view was.
    const prefs = @atomicRmw(bool, &own.prefs_asked, .Xchg, false, .acq_rel) and htmlOf(base).PagePrefsChanged(page);
    var kept_view: ?[2]i32 = null;
    const laid_now = width != own.laid_width or height != own.laid_height or stale or prefs;
    if (laid_now) {
        own.painted +%= 1;
        // A page laid out the first time shows where html.library puts the
        // view across it: the right end of one that starts at its right
        // (`vertical-rl`, read right to left; html.library 1.25), its
        // place down it as the superclass has it.
        const first = own.laid_width == 0;
        var job = LayoutJob{ .hb = htmlOf(base), .page = page, .width = @intCast(width), .height = @intCast(height) };
        if (sys.NewStackRun(&layOutOn, &job, layout_stack) == html.HTML_OK) {
            own.laid_width = width;
            own.laid_height = height;
            own.view_x = unknown_view;
            var view: html.Scroll = .{};
            if ((stale or prefs) and htmlOf(base).NodeScroll(page, null, &view)) {
                kept_view = .{ view.x, view.y };
            } else if (first and htmlOf(base).NodeScroll(page, null, &view) and view.x > 0) {
                kept_view = .{ view.x, -1 };
            }
        } else {
            own.laid_width = 0;
            own.laid_height = 0;
        }
        measure(htmlOf(base), own, page);
    }
    if (work.any() and own.laid_width != 0) {
        const size = [2]i32{ own.width, own.height };
        work.page = page;
        _ = sys.NewStackRun(&workOn, &work, layout_stack);
        measure(htmlOf(base), own, page);
        changedAt(sys, own, work.damage, work.whole, work.moved, size);
    }
    if (laid_now or work.any()) @atomicStore(bool, &own.undrawn, true, .release);
    // The page's animations and transitions at the time now, and
    // whether the drawing asks for the next frame.
    if (own.animates and own.laid_width != 0) {
        var frame = FrameJob{ .hb = htmlOf(base), .page = page, .moves = own.moves };
        _ = sys.NewStackRun(&frameOn, &frame, layout_stack);
        own.moving = frame.next != 0;
        @atomicStore(u32, &own.frame_next, frame.next, .release);
        if (frame.redrawn) {
            const size = [2]i32{ own.width, own.height };
            measure(htmlOf(base), own, page);
            changedAt(sys, own, frame.damage, false, frame.moved, size);
            @atomicStore(bool, &own.undrawn, true, .release);
        }
        // Something runs, and nothing of this pass is to be drawn - a
        // film between two pictures, a fade not yet under way -: no
        // drawing will hand on the next frame, so it is handed on here,
        // the layout process laying the object out again after this
        // pass (since 2.20). Not while what an earlier pass changed is
        // still to be drawn: the layout process would go on from frame
        // to frame without telling the program - a press, say, followed
        // by a film paused in picture in picture -, so it ends here, the
        // program told, and the drawing hands on the next frame (since
        // 2.22).
        if (own.moving and !frame.redrawn and !laid_now and !work.any() and !@atomicLoad(bool, &own.undrawn, .acquire)) {
            own.frame_again = true;
            kick(base, o, info);
        }
    }
    var total_w = own.width;
    var total_h = own.height;
    sys.ReleaseSemaphore(&own.lock);
    // A file field's files asked for with no lock held: the page is
    // drawn while the requester is up.
    if (work.file_field) |field| {
        if (pickFiles(base, own, field, info)) {
            sys.ObtainSemaphoreShared(&own.lock);
            total_w = own.width;
            total_h = own.height;
            sys.ReleaseSemaphore(&own.lock);
        }
    }
    tellSize(base, cl, o, box, total_w, total_h, kept_view);
}

/// What `frameOn` is handed on its stack, and what came of it.
const FrameJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    next: u32 = 0,
    redrawn: bool = false,
    /// Where it drew otherwise, in the page's pixels.
    damage: graphics.Rect = .{},
    /// Whether html.library says where only the boxes that move moved
    /// (1.20), and whether they alone did (`MovedPart`).
    moves: bool = false,
    moved: bool = false,
};

/// A frame of the page's animations and transitions (`AnimatePage`), on
/// a stack as large as a layout needs: it may lay the page out again.
fn frameOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *FrameJob = @ptrCast(@alignCast(arg.?));
    job.next = job.hb.AnimatePage(job.page, &job.damage);
    job.redrawn = job.damage.max_x > job.damage.min_x and job.damage.max_y > job.damage.min_y;
    var part: graphics.Rect = .{};
    job.moved = job.moves and job.hb.MovedPart(job.page, &part);
    return 0;
}

/// How large the page came out, kept in pixels. Under the lock.
fn measure(hb: *HTMLBase, own: *Data, page: *html.Page) void {
    var w: u32 = 0;
    var h: u32 = 0;
    hb.PageSize(page, &w, &h);
    own.width = @intCast(@min(w, std.math.maxInt(i32)));
    own.height = @intCast(@min(h, std.math.maxInt(i32)));
}

/// The superclass told how much there is and how much of it shows, the
/// view kept on the page - down it as the superclass has it where `view`
/// says -1 there.
fn tellSize(base: *Base, cl: *Class, o: *Object, box: gc.Box, total_w: i32, total_h: i32, view: ?[2]i32) void {
    const top_vert = @max(0, @min(if (view != null and view.?[1] >= 0) view.?[1] else askSuper(base, cl, o, dtc.DTA_TopVert), total_h - box.height));
    const top_horiz = @max(0, @min(if (view) |v| v[0] else askSuper(base, cl, o, dtc.DTA_TopHoriz), total_w - box.width));
    const tags = [_]TagItem{
        .{ .tag = dtc.DTA_TotalHoriz, .data = @bitCast(@as(isize, total_w)) },
        .{ .tag = dtc.DTA_TotalVert, .data = @bitCast(@as(isize, total_h)) },
        .{ .tag = dtc.DTA_VisibleHoriz, .data = @bitCast(@as(isize, @min(box.width, total_w))) },
        .{ .tag = dtc.DTA_VisibleVert, .data = @bitCast(@as(isize, @min(box.height, total_h))) },
        .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top_vert)) },
        .{ .tag = dtc.DTA_TopHoriz, .data = @bitCast(@as(isize, top_horiz)) },
        .{},
    };
    subclass.superTell(base.intuition_base, cl, o, &tags);
}

// --- drawn --------------------------------------------------------------------

fn draw(base: *Base, cl: *Class, o: *Object, r: *gc.GpRender) void {
    const info = r.gadget_info orelse return;
    const sys = base.sys_base;
    const gb = base.graphics_base;
    const own = classes.instData(Data, cl, o);
    const rp = r.rast_port;
    const box = gc.boxFor(gc.gadget(o), info);
    if (box.width <= 0 or box.height <= 0) return;
    const saved = support.Saved.of(gb, rp);
    defer saved.restore(gb, rp);
    const top_horiz = askSuper(base, cl, o, dtc.DTA_TopHoriz);
    const top_vert = askSuper(base, cl, o, dtc.DTA_TopVert);
    if (top_horiz != own.view_x or top_vert != own.view_y) viewAt(base, own, top_horiz, top_vert);
    // While the page is being laid out - after the window was made
    // larger or smaller, say -, the page as it was drawn last; else
    // the ground where the page does not reach, not under it: drawn in
    // place, a page that moves would flicker.
    if (!sys.AttemptSemaphoreShared(&own.lock)) return showLast(base, own, rp, box);
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return support.fill(gb, rp, box, own.screen.ground);
    if (own.laid_width == 0) return showLast(base, own, rp, box);
    // The view, or a box in the page, scrolled so that a part skipped
    // came near (`content-visibility: auto`): the layout process asked
    // to lay it out, once; it is drawn as large as it was skipped till
    // then.
    if (own.stales and !own.stale_asked and htmlOf(base).PageStale(page)) {
        own.stale_asked = true;
        kick(base, o, info);
    }
    // Within the box and nowhere else.
    var clip: graphics.Rect = .{};
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    const within = graphics.Rect{
        .min_x = @max(clip.min_x, box.left),
        .min_y = @max(clip.min_y, box.top),
        .max_x = @min(clip.max_x, box.left + box.width),
        .max_y = @min(clip.max_y, box.top + box.height),
    };
    if (within.max_x <= within.min_x or within.max_y <= within.min_y) return;
    const area = graphics.Rect{
        .min_x = top_horiz,
        .min_y = top_vert,
        .max_x = top_horiz + box.width,
        .max_y = top_vert + box.height,
    };
    // Drawn into the picture of the page first, then laid onto the
    // window in one piece; straight onto the window without memory for
    // one.
    sys.ObtainSemaphore(&own.shown_lock);
    const into = shownFor(gb, own, rp, box.width, box.height);
    const at: [2]i32 = if (into != null) .{ 0, 0 } else .{ box.left, box.top };
    const to = into orelse rp;
    const part = graphics.Rect{ .min_x = within.min_x - box.left + at[0], .min_y = within.min_y - box.top + at[1], .max_x = within.max_x - box.left + at[0], .max_y = within.max_y - box.top + at[1] };
    // The picture made anew, or drawn at another place of the page: drawn
    // whole, whatever part of the window is asked for - a window made
    // larger has its room drawn a band at a time, and the bands asked for
    // while the page is laid out show all of the picture (`showLast`).
    const whole = into != null and (!own.shown_whole or own.shown_x != top_horiz or own.shown_y != top_vert);
    const drawn = if (whole) graphics.Rect{ .max_x = box.width, .max_y = box.height } else part;
    var was: graphics.Rect = .{};
    gb.GetRPAttrs(to, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&was) }, .{} });
    gb.SetRPAttrs(to, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&drawn) }, .{} });
    // The ground where the page does not reach.
    groundBeyond(gb, to, .{ .left = at[0], .top = at[1], .width = box.width, .height = box.height }, own.width - top_horiz, own.height - top_vert, own.screen.ground);
    // On the stack of its own (2.11), where there is one.
    var job = DrawJob{ .base = base, .own = own, .page = page, .window = rp, .to = to, .tiled = into != null, .part = drawn, .area = area, .x = at[0] - top_horiz, .y = at[1] - top_vert };
    if (own.draw_stack) |stack| _ = sys.StackRun(&drawOn, &job, stack, draw_stack_size) else _ = drawOn(&job);
    gb.SetRPAttrs(to, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&was) }, .{} });
    if (into != null) {
        gb.BltBitMapRastPort(own.shown.?, part.min_x, part.min_y, rp, within.min_x, within.min_y, within.max_x - within.min_x, within.max_y - within.min_y);
        own.shown_whole = true;
        own.shown_x = top_horiz;
        own.shown_y = top_vert;
    }
    sys.ReleaseSemaphore(&own.shown_lock);
    // What the layout process changed is drawn now (since 2.22).
    @atomicStore(bool, &own.undrawn, false, .release);
    // A frame drawn while the page moves: the next handed to the layout
    // process, once till it is shown.
    if (own.moving and !@atomicRmw(bool, &own.frame_asked, .Xchg, true, .acq_rel)) kick(base, o, info);
}

/// What `drawOn` draws: the view in tiles where it is drawn into the
/// picture of the page, else whole.
const DrawJob = struct {
    base: *Base,
    own: *Data,
    page: *html.Page,
    window: *graphics.RastPort,
    to: *graphics.RastPort,
    tiled: bool,
    part: graphics.Rect,
    area: graphics.Rect,
    x: i32,
    y: i32,
};

fn drawOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *DrawJob = @ptrCast(@alignCast(arg.?));
    if (!job.tiled or !drawTiled(job.base, job.own, job.page, job.window, job.to, job.part, job.area)) htmlOf(job.base).DrawPage(job.page, job.to, job.x, job.y, &job.area);
    return 0;
}

/// The page as it was drawn last, laid onto the window at the box's
/// corner, as much of it as fits; where the box is larger now, the
/// colour the page had at its last corner, as a browser shows a window
/// made larger before the page is laid out for it. The ground where it
/// has not been drawn.
fn showLast(base: *Base, own: *Data, rp: *graphics.RastPort, box: gc.Box) void {
    const sys = base.sys_base;
    const gb = base.graphics_base;
    sys.ObtainSemaphore(&own.shown_lock);
    defer sys.ReleaseSemaphore(&own.shown_lock);
    // Only a picture drawn whole: one made anew holds whatever its memory
    // held.
    if (!own.shown_whole) return support.fill(gb, rp, box, own.screen.ground);
    const shown = own.shown orelse return support.fill(gb, rp, box, own.screen.ground);
    const w = @min(box.width, own.shown_width);
    const h = @min(box.height, own.shown_height);
    gb.BltBitMapRastPort(shown, 0, 0, rp, box.left, box.top, w, h);
    var corner: graphics.Pen = own.screen.ground;
    _ = gb.ReadPixel(own.shown_rp.?, own.shown_width - 1, own.shown_height - 1, &corner);
    groundBeyond(gb, rp, box, w, h, corner | 0xFF00_0000);
}

/// The picture of the page for a box `width` by `height`, its RastPort:
/// the one there is where it is that large, else one made anew in the
/// format of the window's, `rp`. Null without memory for it. Under
/// `shown_lock`.
fn shownFor(gb: *sdk.interface.graphics.GraphicsBase, own: *Data, rp: *graphics.RastPort, width: i32, height: i32) ?*graphics.RastPort {
    if (own.shown_rp) |made| {
        if (own.shown_width == width and own.shown_height == height) return made;
    }
    forgetShown(gb, own);
    var format: u32 = @intFromEnum(rtg.PixelFormat.bgra32);
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Format, .data = @intFromPtr(&format) }, .{} });
    const surface = gb.AllocBitMapTagList(&[_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = @intCast(width) },
        .{ .tag = graphics.BMTAG_Height, .data = @intCast(height) },
        .{ .tag = graphics.BMTAG_Format, .data = format },
        .{},
    }) orelse return null;
    const made = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) }, .{} }) orelse {
        gb.FreeBitMap(surface);
        return null;
    };
    own.shown = surface;
    own.shown_rp = made;
    own.shown_width = width;
    own.shown_height = height;
    return made;
}

/// The picture of the page given back. Under `shown_lock`.
fn forgetShown(gb: *sdk.interface.graphics.GraphicsBase, own: *Data) void {
    if (own.shown_rp) |made| gb.FreeRastPort(made);
    if (own.shown) |surface| gb.FreeBitMap(surface);
    own.shown_rp = null;
    own.shown = null;
    own.shown_width = 0;
    own.shown_height = 0;
    own.shown_whole = false;
}

// --- kept in tiles ------------------------------------------------------------

/// A tile's height, in pixels; it is as wide as the page, up to
/// `most_width`: each tile drawn walks the page's whole display list,
/// which on a long page takes longer than drawing a tile's pixels.
const tile_side = 256;
const most_width = 2048;
/// The most tiles kept.
const most_tiles = 64;

const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
const moving_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };

/// A piece of the page, `Tiles.width` pixels wide and `tile_side` high,
/// at (`column`, `row`) of them, drawn as it scrolls with the page
/// (`HDPL_PAGE`) in the window's format.
const Tile = struct {
    surface: ?*rtg.Surface = null,
    rp: ?*graphics.RastPort = null,
    column: i32 = 0,
    row: i32 = 0,
    /// Drawn, at `Data.painted`'s count `painted`.
    drawn: bool = false,
    painted: u32 = 0,
    /// The drawing it was last shown in (`Tiles.stamp`).
    used: u32 = 0,
};

/// The page's tiles, and what it is known to be.
const Tiles = struct {
    at: [most_tiles]Tile = @splat(.{}),
    count: u32 = 0,
    /// The window's format, the tiles'; how wide they are.
    format: u32 = 0,
    width: i32 = 0,
    /// Counts the drawings in tiles.
    stamp: u32 = 0,
    /// The count of changes the page was last drawn at (`Data.painted`).
    seen: u32 = 0,
    /// A count of changes the page may not be drawn in parts at.
    whole_at: ?u32 = null,
    /// The tiles a drawing draws, and the jobs that draw them with the
    /// task that draws the view (2.11): lent to exec till replied. Each
    /// job's stack is made the first time it is posted, and kept.
    batch: Batch = undefined,
    jobs: [most_jobs]TileJob = undefined,
    stacks: [most_jobs]?*anyopaque = @splat(null),
};

/// A job that draws tiles of a drawing, on a stack of its own.
const TileJob = struct {
    job: exec.WorkJob,
    batch: *Batch,
    stack: ?*anyopaque,
};

/// The most jobs posted for a drawing's tiles: the most cores drawn on
/// beside the task that draws the view.
const most_jobs = 15;

/// The tiles a drawing draws (since 2.11): taken one at a time - each
/// the next not yet taken - by the task that draws the view and by the
/// jobs it posted, each drawing its own tile's RastPort, into which no
/// other draws. The page is held shared meanwhile, and `shown_lock`.
const Batch = struct {
    sys: *sdk.interface.exec.ExecBase,
    hb: *HTMLBase,
    gb: *sdk.interface.graphics.GraphicsBase,
    page: *html.Page,
    ground: graphics.Pen,
    /// The tiles' width (`Tiles.width`).
    width: i32,
    tiles: [most_tiles]*Tile = undefined,
    count: u32 = 0,
    /// The next to take, counted on by whoever takes it.
    next: u32 = 0,
    /// A tile the page would not draw: it may not be drawn in parts.
    refused: bool = false,

    /// Tiles taken and drawn till none is left: each on the page's
    /// ground, then the page's part that scrolls with it
    /// (`HDPL_PAGE`).
    fn drawAll(b: *Batch) void {
        while (true) {
            const i = @atomicRmw(u32, &b.next, .Add, 1, .monotonic);
            if (i >= b.count) return;
            const tile = b.tiles[i];
            const square = graphics.Rect{ .min_x = tile.column * b.width, .min_y = tile.row * tile_side, .max_x = (tile.column + 1) * b.width, .max_y = (tile.row + 1) * tile_side };
            support.fill(b.gb, tile.rp.?, .{ .left = 0, .top = 0, .width = b.width, .height = tile_side }, b.ground);
            if (!b.hb.DrawPageTagList(b.page, tile.rp.?, -square.min_x, -square.min_y, &square, &page_part)) @atomicStore(bool, &b.refused, true, .release);
        }
    }
};

/// A job of a drawing's tiles, on a worker of another core: what it
/// takes of them drawn, on its own stack where it has one.
fn drawTilesJob(job: *exec.WorkJob) callconv(.c) void {
    const t: *TileJob = @fieldParentPtr("job", job);
    if (t.stack) |stack| _ = t.batch.sys.StackRun(&drawAllOn, t.batch, stack, draw_stack_size) else t.batch.drawAll();
}

fn drawAllOn(arg: ?*anyopaque) callconv(.c) i32 {
    const b: *Batch = @ptrCast(@alignCast(arg.?));
    b.drawAll();
    return 0;
}

/// The tiles in `b` drawn: at once where there are more than one, the
/// page lets several tasks draw it and there are other cores - a job
/// posted for each but one, as many as the other cores at most, each and
/// the task itself drawing the next tile not yet taken -, else one after
/// another. False where the page would not draw one.
fn drawBatch(sys: *sdk.interface.exec.ExecBase, own: *Data, tiles: *Tiles, b: *Batch) bool {
    if (b.count == 0) return true;
    var posted: u32 = 0;
    var port: ?*exec.MsgPort = null;
    if (own.shares and b.count > 1 and own.cores > 1) {
        const others = @min(b.count - 1, own.cores - 1, most_jobs);
        port = sys.CreateMsgPort();
        if (port) |p| for (tiles.jobs[0..others], tiles.stacks[0..others]) |*job, *stack| {
            if (stack.* == null) stack.* = sys.AllocVec(draw_stack_size, exec.MEMF_ANY);
            job.* = .{ .job = .{ .message = .{ .reply_port = p }, .work = &drawTilesJob }, .batch = b, .stack = stack.* };
            sys.PostWork(&job.job);
            posted += 1;
        };
    }
    b.drawAll();
    if (port) |p| {
        var back: u32 = 0;
        while (back < posted) {
            _ = sys.WaitPort(p);
            while (sys.GetMsg(p)) |_| back += 1;
        }
        sys.DeleteMsgPort(p);
    }
    return !@atomicLoad(bool, &b.refused, .acquire);
}

/// The view of the page, `area` of it, put together in `to` from its
/// tiles - those not yet drawn, or drawn before the page changed, drawn
/// -, then the boxes that move and what is bound to the viewport drawn
/// over them, within `part` of `to`. Under `shown_lock`, the page held shared. False, nothing
/// drawn, where it is drawn whole: html.library older than 1.15, a page
/// that may not be drawn in parts, too large a view or no memory for its
/// tiles; and in the first drawing after each change, which would draw
/// every tile in view, more than the view is - a page that moves changes
/// with each frame -, unless those are drawn at once, on as many cores as
/// there are of them (2.11). From the next on, the view scrolled draws
/// only the tiles that come into it - those it needs drawn at once
/// (`drawBatch`).
fn drawTiled(base: *Base, own: *Data, page: *html.Page, window: *graphics.RastPort, to: *graphics.RastPort, part: graphics.Rect, area: graphics.Rect) bool {
    if (!own.parts) return false;
    const gb = base.graphics_base;
    const hb = htmlOf(base);
    const tiles = tilesFor(base, own, window) orelse return false;
    const first = tiles.seen != own.painted;
    tiles.seen = own.painted;
    if (first and !(own.shares and own.cores > 1)) return false;
    if (tiles.whole_at) |count| if (count == own.painted) return false;
    // Whether the page may be drawn in parts: asked once for each change.
    const none: graphics.Rect = .{};
    if (!hb.DrawPageTagList(page, to, 0, 0, &none, &page_part)) {
        tiles.whole_at = own.painted;
        forgetTiles(gb, tiles);
        return false;
    }
    // As wide as the page, up to `most_width`: a page laid out at
    // another width has tiles of another.
    const width = std.math.clamp(@divFloor(own.width + 63, 64) * 64, 64, most_width);
    if (tiles.width != width) {
        forgetTiles(gb, tiles);
        tiles.width = width;
    }
    const left = area.min_x;
    const top = area.min_y;
    // What shows of the page, in its pixels; the tiles it is in.
    const want = graphics.Rect{ .min_x = part.min_x + left, .min_y = part.min_y + top, .max_x = part.max_x + left, .max_y = part.max_y + top };
    const reach_x = @min(want.max_x, own.width);
    const reach_y = @min(want.max_y, own.height);
    if (reach_x > want.min_x and reach_y > want.min_y and want.min_x >= 0 and want.min_y >= 0) {
        const first_column = @divFloor(want.min_x, width);
        const last_column = @divFloor(reach_x - 1, width);
        const first_row = @divFloor(want.min_y, tile_side);
        const last_row = @divFloor(reach_y - 1, tile_side);
        const needed: u32 = @intCast((last_column - first_column + 1) * (last_row - first_row + 1));
        // As many as the view can show and a row above and below it.
        const columns = @divFloor(own.width + width - 1, width);
        const across: u32 = @intCast(@min(columns, @divFloor(area.max_x - area.min_x + width - 1, width) + 1));
        const down: u32 = @intCast(@divFloor(area.max_y - area.min_y + tile_side - 1, tile_side) + 1);
        const budget = @min(most_tiles, @max(needed, across * (down + 2)));
        if (needed > most_tiles) return false;
        // The first drawing after a change in tiles only where they are
        // drawn at once, a core for each.
        if (first and (needed < 2 or needed > own.cores)) return false;
        tiles.stamp +%= 1;
        // Those there already kept from being taken for others.
        for (tiles.at[0..tiles.count]) |*t| {
            if (t.column >= first_column and t.column <= last_column and t.row >= first_row and t.row <= last_row) t.used = tiles.stamp;
        }
        // The tiles in view, and those of them to draw: drawn, at once
        // where they are several (`drawBatch`), before the view is put
        // together.
        var shown: [most_tiles]*Tile = undefined;
        var shown_count: usize = 0;
        const batch = &tiles.batch;
        batch.* = .{ .sys = base.sys_base, .hb = hb, .gb = gb, .page = page, .ground = own.screen.ground, .width = width };
        var row = first_row;
        while (row <= last_row) : (row += 1) {
            var column = first_column;
            while (column <= last_column) : (column += 1) {
                const tile = tileAt(gb, tiles, column, row, budget) orelse {
                    forgetTiles(gb, tiles);
                    return false;
                };
                tile.used = tiles.stamp;
                shown[shown_count] = tile;
                shown_count += 1;
                if (!tile.drawn or tile.painted != own.painted) {
                    batch.tiles[batch.count] = tile;
                    batch.count += 1;
                }
            }
        }
        if (!drawBatch(base.sys_base, own, tiles, batch)) {
            tiles.whole_at = own.painted;
            forgetTiles(gb, tiles);
            return false;
        }
        for (batch.tiles[0..batch.count]) |tile| {
            tile.drawn = true;
            tile.painted = own.painted;
        }
        for (shown[0..shown_count]) |tile| {
            const square = graphics.Rect{ .min_x = tile.column * width, .min_y = tile.row * tile_side, .max_x = (tile.column + 1) * width, .max_y = (tile.row + 1) * tile_side };
            const from = graphics.Rect{
                .min_x = @max(square.min_x, want.min_x),
                .min_y = @max(square.min_y, want.min_y),
                .max_x = @min(square.max_x, want.max_x),
                .max_y = @min(square.max_y, want.max_y),
            };
            gb.BltBitMapRastPort(tile.surface.?, from.min_x - square.min_x, from.min_y - square.min_y, to, from.min_x - left, from.min_y - top, from.max_x - from.min_x, from.max_y - from.min_y);
        }
        trimTiles(gb, tiles, budget);
    } else if (first) return false;
    if (own.moves) _ = hb.DrawPageTagList(page, to, -left, -top, &area, &moving_part);
    _ = hb.DrawPageTagList(page, to, -left, -top, &area, &viewport_part);
    return true;
}

/// The page's tiles, made at first; those there given back where the
/// window's format is no longer theirs. Null without memory for them.
fn tilesFor(base: *Base, own: *Data, window: *graphics.RastPort) ?*Tiles {
    const gb = base.graphics_base;
    var format: u32 = @intFromEnum(rtg.PixelFormat.bgra32);
    gb.GetRPAttrs(window, &[_]TagItem{ .{ .tag = graphics.RPTAG_Format, .data = @intFromPtr(&format) }, .{} });
    const tiles = own.tiles orelse made: {
        const memory = base.sys_base.AllocVec(@sizeOf(Tiles), exec.MEMF_ANY) orelse return null;
        const made: *Tiles = @ptrCast(@alignCast(memory));
        made.* = .{ .format = format, .seen = own.painted };
        own.tiles = made;
        break :made made;
    };
    if (tiles.format != format) {
        forgetTiles(gb, tiles);
        tiles.format = format;
    }
    return tiles;
}

/// The tile at (`column`, `row`): the one kept, else one made while
/// fewer than `budget` are, else the one shown longest ago and not in
/// this drawing, taken for it. Null where there is none to take.
fn tileAt(gb: *sdk.interface.graphics.GraphicsBase, tiles: *Tiles, column: i32, row: i32, budget: u32) ?*Tile {
    for (tiles.at[0..tiles.count]) |*t| {
        if (t.column == column and t.row == row) return t;
    }
    if (tiles.count < budget) made: {
        const t = &tiles.at[tiles.count];
        const surface = gb.AllocBitMapTagList(&[_]TagItem{
            .{ .tag = graphics.BMTAG_Width, .data = @intCast(tiles.width) },
            .{ .tag = graphics.BMTAG_Height, .data = tile_side },
            .{ .tag = graphics.BMTAG_Format, .data = tiles.format },
            .{},
        }) orelse break :made;
        const rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) }, .{} }) orelse {
            gb.FreeBitMap(surface);
            break :made;
        };
        t.* = .{ .surface = surface, .rp = rp, .column = column, .row = row };
        tiles.count += 1;
        return t;
    }
    var oldest: ?*Tile = null;
    for (tiles.at[0..tiles.count]) |*t| {
        if (t.used == tiles.stamp) continue;
        if (oldest) |o| {
            if (tiles.stamp -% t.used <= tiles.stamp -% o.used) continue;
        }
        oldest = t;
    }
    const t = oldest orelse return null;
    t.column = column;
    t.row = row;
    t.drawn = false;
    return t;
}

/// The tiles kept beyond `budget` given back, those shown longest ago
/// first; none in this drawing.
fn trimTiles(gb: *sdk.interface.graphics.GraphicsBase, tiles: *Tiles, budget: u32) void {
    while (tiles.count > budget) {
        var oldest: ?usize = null;
        for (tiles.at[0..tiles.count], 0..) |*t, i| {
            if (t.used == tiles.stamp) continue;
            if (oldest) |o| {
                if (tiles.stamp -% t.used <= tiles.stamp -% tiles.at[o].used) continue;
            }
            oldest = i;
        }
        const i = oldest orelse return;
        forgetTile(gb, &tiles.at[i]);
        tiles.count -= 1;
        tiles.at[i] = tiles.at[tiles.count];
        tiles.at[tiles.count] = .{};
    }
}

fn forgetTile(gb: *sdk.interface.graphics.GraphicsBase, tile: *Tile) void {
    if (tile.rp) |made| gb.FreeRastPort(made);
    if (tile.surface) |surface| gb.FreeBitMap(surface);
    tile.* = .{};
}

/// Every tile given back. Under `shown_lock`.
fn forgetTiles(gb: *sdk.interface.graphics.GraphicsBase, tiles: *Tiles) void {
    for (tiles.at[0..tiles.count]) |*t| forgetTile(gb, t);
    tiles.count = 0;
}

/// The ground in `box` right of `across` and below `down` pixels from
/// its corner: where the page does not reach.
fn groundBeyond(gb: *sdk.interface.graphics.GraphicsBase, rp: *graphics.RastPort, box: gc.Box, across: i32, down: i32, ground: u32) void {
    const x = std.math.clamp(across, 0, box.width);
    const y = std.math.clamp(down, 0, box.height);
    if (x < box.width) support.fill(gb, rp, .{ .left = box.left + x, .top = box.top, .width = box.width - x, .height = box.height }, ground);
    if (y < box.height and x > 0) support.fill(gb, rp, .{ .left = box.left, .top = box.top + y, .width = x, .height = box.height - y }, ground);
}

/// The page's viewport scrolled to where the view is (`ScrollNode` for
/// no node), so that a box fixed to it is drawn and found there: a
/// store, made on the caller's stack, holding the page alone - left for
/// the next drawing while anything else holds it.
fn viewAt(base: *Base, own: *Data, x: i32, y: i32) void {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return;
    if (own.laid_width == 0) return;
    var damage: graphics.Rect = .{};
    _ = htmlOf(base).ScrollNode(page, null, x, y, &damage);
    own.view_x = x;
    own.view_y = y;
}

// --- the reader's work, on the layout process ---------------------------------

/// What the layout process takes from `Work` and does on the page's
/// stack (`workOn`), holding the page alone; and what came of it.
const WorkJob = struct {
    hb: *HTMLBase,
    sys: *sdk.interface.exec.ExecBase,
    own: *Data,
    /// iffparse.library, for the clipboard.
    ip: ?*IFFParseBase = null,
    page: ?*html.Page = null,
    hover: ?*const html.Node = null,
    hover_new: bool = false,
    hover_again: bool = false,
    point: bool = false,
    point_x: i32 = 0,
    point_y: i32 = 0,
    active: ?*const html.Node = null,
    active_new: bool = false,
    press: bool = false,
    press_node: ?*const html.Node = null,
    press_find: bool = false,
    press_x: i32 = 0,
    press_y: i32 = 0,
    press_drag: bool = false,
    keys: [key_most]u32 = @splat(0),
    key_count: u32 = 0,
    unit: bool = false,
    unit_how: u32 = 0,
    unit_x: i32 = 0,
    unit_y: i32 = 0,
    unit_after: u32 = 0,
    extend: bool = false,
    extend_x: i32 = 0,
    extend_y: i32 = 0,
    extend_after: u32 = 0,
    resize_start: bool = false,
    resize_start_x: i32 = 0,
    resize_start_y: i32 = 0,
    resize: bool = false,
    resize_x: i32 = 0,
    resize_y: i32 = 0,
    /// How many presses, keys, marks and resizes it took, to be counted
    /// done.
    took: u32 = 0,
    /// `HTMLACT_SUBMIT` or `HTMLACT_LINK` where one of them asked for
    /// it, the link kept; and a file field that wants files.
    outcome: u32 = html.HTMLACT_NONE,
    file_field: ?*const html.Node = null,
    /// A press found (`press_find`): whether it was on what takes keys.
    found: bool = false,
    found_field: bool = false,
    /// After a press or keys, the text field with the focus (since 2.17).
    focus_new: bool = false,
    focus_field: ?*const html.Node = null,
    /// Where what is drawn changed, in the page's pixels; all of it
    /// where `whole` - after a press or a key, which may change anything.
    damage: graphics.Rect = .{},
    whole: bool = false,
    /// Each state given that drew otherwise moved only the boxes that
    /// move (`MovedPart`): the tiles stay as they are.
    moved: bool = true,

    fn any(job: *const WorkJob) bool {
        return job.hover_new or job.point or job.active_new or job.press or job.key_count > 0 or job.unit or job.extend or job.resize_start or job.resize;
    }

    /// The keys from `from` up to `to` given to the page, in order; where
    /// it got to.
    fn giveKeys(job: *WorkJob, page: *html.Page, from: u32, to: u32) u32 {
        const end = @max(from, @min(to, job.key_count));
        var damage: graphics.Rect = .{};
        for (job.keys[from..end]) |k| {
            if (k & CLIP_KEY != 0) job.clip(page, k) else acted(job, page, job.hb.PageKey(page, k, &damage));
        }
        return end;
    }

    /// Copy, cut or paste in the field with the focus (since 2.16): what
    /// is marked in it to the clipboard - a cut's then taken out, and
    /// told the clipboard only where it was, as Blink cuts nothing out
    /// of a field `readonly` -, or the clipboard's text put in.
    fn clip(job: *WorkJob, page: *html.Page, k: u32) void {
        const ip = job.ip orelse return;
        var damage: graphics.Rect = .{};
        if (k == CLIP_PASTE) {
            const text = iffparse.clip.readText(job.sys, ip) orelse return;
            defer job.sys.FreeVec(text.ptr);
            acted(job, page, job.hb.InsertFieldText(page, text.ptr, text.len, &damage));
            return;
        }
        const text = markedInField(job.sys, job.hb, page) orelse return;
        defer job.sys.FreeVec(text.ptr);
        if (k == CLIP_CUT and job.hb.PageKey(page, html.HTMLKEY_DELETE, &damage) == html.HTMLACT_NONE) return;
        _ = iffparse.clip.writeText(ip, text);
    }

    /// Text marked in the field with the focus: the page drawn again
    /// where it moved.
    fn mark(job: *WorkJob, page: *html.Page, x: i32, y: i32, how: u32) void {
        var damage: graphics.Rect = .{};
        if (job.hb.MarkField(page, x, y, how, &damage)) job.whole = true;
    }

    /// Whether the state just given, which drew otherwise in `damage`,
    /// moved only the boxes that move, kept with those before.
    fn movedAlone(job: *WorkJob, damage: graphics.Rect) void {
        if (damage.max_x <= damage.min_x or damage.max_y <= damage.min_y) return;
        var part: graphics.Rect = .{};
        if (!job.own.moves or !job.hb.MovedPart(job.page.?, &part)) job.moved = false;
    }
};

/// The reader's work taken for the layout process to do, `Work` left
/// empty for what comes next.
fn takeWork(sys: *sdk.interface.exec.ExecBase, own: *Data, job: *WorkJob) void {
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    defer sys.ReleaseSemaphore(&work.lock);
    job.hover = work.hover;
    job.hover_new = work.hover_new;
    job.hover_again = work.hover_again;
    job.point = work.point;
    job.point_x = work.point_x;
    job.point_y = work.point_y;
    job.active = work.active;
    job.active_new = work.active_new;
    job.press = work.press;
    job.press_node = work.press_node;
    job.press_find = work.press_find;
    job.press_x = work.press_x;
    job.press_y = work.press_y;
    job.press_drag = work.press_drag;
    job.keys = work.keys;
    job.key_count = work.key_count;
    job.unit = work.unit;
    job.unit_how = work.unit_how;
    job.unit_x = work.unit_x;
    job.unit_y = work.unit_y;
    job.unit_after = work.unit_after;
    job.extend = work.extend;
    job.extend_x = work.extend_x;
    job.extend_y = work.extend_y;
    job.extend_after = work.extend_after;
    job.resize_start = work.resize_start;
    job.resize_start_x = work.resize_start_x;
    job.resize_start_y = work.resize_start_y;
    job.resize = work.resize;
    job.resize_x = work.resize_x;
    job.resize_y = work.resize_y;
    job.took = @as(u32, @intFromBool(work.press)) + work.key_count + @intFromBool(work.unit) + @intFromBool(work.extend) +
        @intFromBool(work.resize_start) + @intFromBool(work.resize);
    work.hover_new = false;
    work.hover_again = false;
    work.point = false;
    work.active_new = false;
    work.press = false;
    work.press_drag = false;
    work.key_count = 0;
    work.unit = false;
    work.extend = false;
    work.resize_start = false;
    work.resize = false;
}

/// What the layout process took counted done, and what it came to kept
/// for the input task to tell.
fn workDone(sys: *sdk.interface.exec.ExecBase, own: *Data, job: *const WorkJob) void {
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    defer sys.ReleaseSemaphore(&work.lock);
    work.pending -|= job.took;
    if (job.outcome != html.HTMLACT_NONE) work.outcome = job.outcome;
    if (job.found) {
        work.found = true;
        work.found_field = job.found_field;
    }
    if (job.focus_new) {
        work.focus_new = true;
        work.focus_field = job.focus_field;
    }
}

/// The work done on the page, on a stack as large as a layout needs:
/// `:hover` and `:active` moved, the press and the keys given in order.
fn workOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *WorkJob = @ptrCast(@alignCast(arg.?));
    const hb = job.hb;
    const own = job.own;
    const page = job.page orelse return 0;
    var damage: graphics.Rect = .{};
    if (job.hover_new and (job.hover != own.hovered or (job.hover_again and job.hover != null))) {
        if (job.hover) |n| {
            _ = hb.SetNodeState(page, n, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, &damage);
        } else if (own.hovered) |n| {
            _ = hb.SetNodeState(page, n, html.HTMLSTATE_HOVER, 0, &damage);
        }
        job.movedAlone(damage);
        job.damage = joined(job.damage, damage);
        own.hovered = job.hover;
    }
    // Where the pointer is, told the page after `:hover`, which may have
    // shown a film's controls: the part of them under it drawn hovered,
    // only what changed drawn again (since 2.21).
    if (job.point) {
        var pointed: graphics.Rect = .{};
        if (hb.PointPage(page, job.point_x, job.point_y, &pointed)) {
            job.movedAlone(pointed);
            job.damage = joined(job.damage, pointed);
        }
    }
    // The pointer dragged on a media element: pressed there while it is
    // still held, before `:active` is taken away as the button is let
    // go (since 2.20).
    if (job.press and job.press_drag) {
        job.whole = true;
        acted(job, page, hb.ActivateNode(page, job.press_node, job.press_x, job.press_y, &damage));
        job.press = false;
    }
    if (job.active_new and job.active != own.activated) {
        if (job.active) |n| {
            _ = hb.SetNodeState(page, n, html.HTMLSTATE_ACTIVE, html.HTMLSTATE_ACTIVE, &damage);
        } else if (own.activated) |n| {
            _ = hb.SetNodeState(page, n, html.HTMLSTATE_ACTIVE, 0, &damage);
        }
        job.movedAlone(damage);
        job.damage = joined(job.damage, damage);
        own.activated = job.active;
    }
    // A resizer pressed and dragged (since 2.18), alone: the gadget
    // holds it until the button is let go.
    if (job.resize_start) _ = hb.ResizeNode(page, job.resize_start_x, job.resize_start_y, html.HTMLRS_START, &damage);
    if (job.resize and hb.ResizeNode(page, job.resize_x, job.resize_y, html.HTMLRS_DRAG, &damage)) job.whole = true;
    if (job.press or job.key_count > 0) job.whole = true;
    if (job.press) {
        // A press made while the page was laid out: on what is there now.
        var pressed = job.press_node;
        var found = true;
        if (job.press_find) {
            var hit: html.Hit = .{};
            found = hb.HitPage(page, job.press_x, job.press_y, &hit) and onContent(hit.part);
            pressed = hit.node;
            job.found = true;
            job.found_field = found and takesKeys(hb, pressed);
        }
        if (found) acted(job, page, hb.ActivateNode(page, pressed, job.press_x, job.press_y, &damage));
    }
    // The marks after the press and the keys typed before them.
    var typed: u32 = 0;
    if (job.unit) {
        typed = job.giveKeys(page, typed, job.unit_after);
        job.mark(page, job.unit_x, job.unit_y, job.unit_how);
    }
    if (job.extend) {
        typed = job.giveKeys(page, typed, job.extend_after);
        job.mark(page, job.extend_x, job.extend_y, html.HTMLMF_EXTEND);
    }
    _ = job.giveKeys(page, typed, job.key_count);
    // Where the press and the keys left the focus: in a text field,
    // Amiga-C, X and V are its (since 2.17).
    if (own.focus_told and (job.press or job.key_count > 0)) {
        job.focus_new = true;
        job.focus_field = textField(hb, hb.FocusNode(page));
    }
    return 0;
}

/// The least rectangle holding both; an empty one holds nothing.
fn joined(a: graphics.Rect, b: graphics.Rect) graphics.Rect {
    if (b.max_x <= b.min_x or b.max_y <= b.min_y) return a;
    if (a.max_x <= a.min_x or a.max_y <= a.min_y) return b;
    return .{ .min_x = @min(a.min_x, b.min_x), .min_y = @min(a.min_y, b.min_y), .max_x = @max(a.max_x, b.max_x), .max_y = @max(a.max_y, b.max_y) };
}

/// What a piece of work or a frame drew otherwise - `damage`, in the
/// page's pixels, or all of it where `whole` -, the page `size` before
/// it, taken to the tiles: those it touches are drawn again as they come
/// into view (html.library 1.16 damages no more than what changed), but
/// where it `moved` only the boxes that move (`MovedPart`, html.library
/// 1.20), drawn over the tiles as they are. The whole page damaged, or
/// the page grown or shrunk, counts as a change of all of it
/// (`painted`): the view drawn whole once, then every tile again. Under
/// `lock`, held alone.
fn changedAt(sys: *sdk.interface.exec.ExecBase, own: *Data, damage: graphics.Rect, whole: bool, moved: bool, size: [2]i32) void {
    const empty = damage.max_x <= damage.min_x or damage.max_y <= damage.min_y;
    const all = damage.min_x <= 0 and damage.min_y <= 0 and damage.max_x >= own.width and damage.max_y >= own.height;
    if (whole or (!empty and all) or own.width != size[0] or own.height != size[1]) {
        own.painted +%= 1;
        return;
    }
    if (empty or moved) return;
    sys.ObtainSemaphore(&own.shown_lock);
    defer sys.ReleaseSemaphore(&own.shown_lock);
    const tiles = own.tiles orelse return;
    for (tiles.at[0..tiles.count]) |*t| {
        const left = t.column * tiles.width;
        const top = t.row * tile_side;
        if (damage.max_x > left and damage.min_x < left + tiles.width and damage.max_y > top and damage.min_y < top + tile_side) t.drawn = false;
    }
}

/// What a press or a key came to: a link or a form kept to be told the
/// program, a file field to ask files for.
fn acted(job: *WorkJob, page: *html.Page, answer: u32) void {
    switch (answer) {
        html.HTMLACT_SUBMIT, html.HTMLACT_LINK => {
            var sent = html.Submission{};
            if (!job.hb.FormSubmission(page, &sent)) return;
            if (keepLink(job.sys, job.own, &sent)) job.outcome = answer;
        },
        html.HTMLACT_FILE => {
            var sent = html.Submission{};
            if (!job.hb.FormSubmission(page, &sent)) return;
            job.file_field = sent.node;
        },
        else => {},
    }
}

/// A link followed or a form sent kept as the object's link to be told
/// (`DTA_Link` and the three beside it), the last one's body given back;
/// false where its address is too long to keep or there is no memory
/// for its body.
fn keepLink(sys: *sdk.interface.exec.ExecBase, own: *Data, sent: *const html.Submission) bool {
    const address = std.mem.span(sent.address orelse return false);
    if (address.len == 0 or address.len > link_most) return false;
    var body: ?[*]u8 = null;
    if (sent.body) |bytes| {
        if (sent.body_length > 0) {
            const room: [*]u8 = @ptrCast(sys.AllocVec(sent.body_length, exec.MEMF_ANY) orelse return false);
            @memcpy(room[0..sent.body_length], bytes[0..sent.body_length]);
            body = room;
        }
    }
    if (own.body) |old| sys.FreeVec(old);
    own.body = body;
    own.body_length = if (body != null) sent.body_length else 0;
    @memcpy(own.link[0..address.len], address);
    own.link[address.len] = 0;
    const method = std.mem.span(sent.method);
    const m = @min(method.len, own.method.len - 1);
    @memcpy(own.method[0..m], method[0..m]);
    own.method[m] = 0;
    const kind = if (sent.content_type) |t| std.mem.span(t) else "";
    const k = @min(kind.len, type_most);
    @memcpy(own.link_type[0..k], kind[0..k]);
    own.link_type[k] = 0;
    return true;
}

/// What `askOn` is handed on its stack.
const AskJob = struct {
    al: *AslBase,
    request: *anyopaque,
    picked: bool = false,
};

fn askOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *AskJob = @ptrCast(@alignCast(arg.?));
    job.picked = job.al.AslRequest(job.request, null);
    return 0;
}

/// What `fieldOn` is handed on its stack.
const FieldJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    node: *const html.Node,
    value: [*:0]const u8,
};

fn fieldOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *FieldJob = @ptrCast(@alignCast(arg.?));
    var damage: graphics.Rect = .{};
    return @intFromBool(job.hb.SetFieldValue(job.page, job.node, job.value, &damage));
}

/// A file field's files asked for in an ASL file requester on the
/// object's screen - several where it says `multiple` - and given to it
/// as their whole names, a line each; whether it took them. On the
/// layout process, with no lock held while the requester is up.
fn pickFiles(base: *Base, own: *Data, field: *const html.Node, info: *classusr.GadgetInfo) bool {
    const sys = base.sys_base;
    const hb = htmlOf(base);
    const lib = sys.OpenLibrary(asl.ASLNAME, 0) orelse return false;
    defer sys.CloseLibrary(lib);
    const al: *AslBase = @ptrCast(lib);
    const several = hb.GetHTMLAttribute(field, "multiple") != null;
    const request = al.AllocAslRequest(asl.ASL_FileRequest, &[_]TagItem{
        .{ .tag = asl.ASLFR_TitleText, .data = if (several) @intFromPtr("Send which files?") else @intFromPtr("Send which file?") },
        .{ .tag = asl.ASLFR_Screen, .data = @intFromPtr(info.screen) },
        .{ .tag = asl.ASLFR_DoMultiSelect, .data = @intFromBool(several) },
        .{},
    }) orelse return false;
    defer al.FreeAslRequest(request);
    var ask = AskJob{ .al = al, .request = request };
    if (sys.NewStackRun(&askOn, &ask, requester_stack) != 0 or !ask.picked) return false;
    const file: *asl.FileRequester = @ptrCast(@alignCast(request));
    const drawer = std.mem.span(file.drawer orelse return false);

    // The names, a line each, in memory of their own.
    var names_buffer: [1]?[*:0]const u8 = .{file.file};
    var names: []const ?[*:0]const u8 = &names_buffer;
    var picked_names: [64]?[*:0]const u8 = undefined;
    if (several and file.num_args > 0) {
        if (file.arg_list) |args| {
            const count: usize = @min(@as(usize, @intCast(file.num_args)), picked_names.len);
            for (0..count) |i| picked_names[i] = args[i].name;
            names = picked_names[0..count];
        }
    }
    var length: usize = 0;
    for (names) |n| {
        if (n) |name| length += drawer.len + 1 + std.mem.span(name).len + 1;
    }
    if (length == 0) return false;
    const value: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return false);
    defer sys.FreeVec(value);
    var at: usize = 0;
    for (names) |n| {
        const name = std.mem.span(n orelse continue);
        if (name.len == 0) continue;
        if (at > 0) {
            value[at] = '\n';
            at += 1;
        }
        @memcpy(value[at..][0..drawer.len], drawer);
        at += drawer.len;
        if (drawer.len > 0 and drawer[drawer.len - 1] != ':' and drawer[drawer.len - 1] != '/') {
            value[at] = '/';
            at += 1;
        }
        @memcpy(value[at..][0..name.len], name);
        at += name.len;
    }
    if (at == 0) return false;
    value[at] = 0;

    sys.ObtainSemaphore(&own.lock);
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    var job = FieldJob{ .hb = hb, .page = page, .node = field, .value = @ptrCast(value) };
    if (sys.NewStackRun(&fieldOn, &job, layout_stack) != 1) return false;
    own.painted +%= 1;
    measure(hb, own, page);
    return true;
}

// --- the reader's work, handed over by the input task -------------------------

/// The layout process asked to do the reader's work: a layout for
/// nothing new besides (`DoAsyncLayout`), which comes to `layOutFor`.
fn kick(base: *Base, o: *Object, info: ?*classusr.GadgetInfo) void {
    const gi = info orelse return;
    const dt: *DataTypesBase = @ptrCast(base.opened[opened_datatypes].?);
    var lay = gc.GpLayout{ .gadget_info = gi };
    _ = dt.DoAsyncLayout(o, &lay);
}

/// `:hover` asked for the element given - none for null -, where that
/// is new, or `again` (since 2.20).
fn askHover(base: *Base, o: *Object, own: *Data, node: ?*const html.Node, again: bool, info: ?*classusr.GadgetInfo) void {
    if (node == own.hover_asked and !again) return;
    own.hover_asked = node;
    const sys = base.sys_base;
    sys.ObtainSemaphore(&own.work.lock);
    own.work.hover = node;
    own.work.hover_new = true;
    if (again) own.work.hover_again = true;
    sys.ReleaseSemaphore(&own.work.lock);
    kick(base, o, info);
}

/// The pointer's place on the page asked to be told it (`PointPage`,
/// since 2.21): the last one in place of one not yet told; (-1, -1)
/// for gone from it.
fn askPoint(base: *Base, o: *Object, own: *Data, x: i32, y: i32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&own.work.lock);
    own.work.point = true;
    own.work.point_x = x;
    own.work.point_y = y;
    sys.ReleaseSemaphore(&own.work.lock);
    kick(base, o, info);
}

/// `:active` asked for the element pressed, or taken away for null.
fn askActive(base: *Base, o: *Object, own: *Data, node: ?*const html.Node, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&own.work.lock);
    own.work.active = node;
    own.work.active_new = true;
    sys.ReleaseSemaphore(&own.work.lock);
    kick(base, o, info);
}

/// A press let go, to be done: the last one where one is still waiting.
/// Where `find`, on what the layout process finds at `x`, `y` once the
/// page is laid out, `node` unused. With nothing else waiting, what came
/// of work before and was not told is forgotten: the gadget stopped
/// waiting for it - a press beside the page while a press made during a
/// layout was still being done -, and it is not told with this press.
fn askPress(base: *Base, o: *Object, own: *Data, node: ?*const html.Node, find: bool, x: i32, y: i32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    if (work.pending == 0) {
        work.outcome = html.HTMLACT_NONE;
        work.found = false;
    }
    if (!work.press) work.pending += 1;
    // Marks asked before it are of an earlier press, which this one
    // undoes.
    dropMarks(work);
    work.press = true;
    work.press_drag = false;
    work.press_node = node;
    work.press_find = find;
    work.press_x = x;
    work.press_y = y;
    sys.ReleaseSemaphore(&work.lock);
    kick(base, o, info);
}

/// The pointer dragged on a media element with the button held, to
/// (`x`, `y`) in the page: pressed there on what was pressed, while it
/// is still held (since 2.20). Not in place of the press that began the
/// drag, not yet done - the next place dragged to comes after it -; in
/// place of a place dragged to before, not yet pressed.
fn askDrag(base: *Base, o: *Object, own: *Data, x: i32, y: i32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    if (work.press and !work.press_drag) {
        sys.ReleaseSemaphore(&work.lock);
        return;
    }
    if (work.pending == 0) {
        work.outcome = html.HTMLACT_NONE;
        work.found = false;
    }
    if (!work.press) work.pending += 1;
    work.press = true;
    work.press_drag = true;
    work.press_node = own.press_node;
    work.press_find = false;
    work.press_x = x;
    work.press_y = y;
    sys.ReleaseSemaphore(&work.lock);
    own.media_x = x;
    own.media_y = y;
    kick(base, o, info);
}

/// What is marked in the field with the focus, in memory of its own for
/// the caller to FreeVec; null where nothing is, or no memory.
fn markedInField(sys: *sdk.interface.exec.ExecBase, hb: *HTMLBase, page: *html.Page) ?[]u8 {
    const length = hb.FieldMarkText(page, null, 0);
    if (length == 0) return null;
    const memory: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return null);
    return memory[0..@min(hb.FieldMarkText(page, memory, length + 1), length)];
}

/// A key typed, to be given; none past as many as wait.
fn askKey(base: *Base, o: *Object, own: *Data, k: u32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    const room = work.key_count < key_most;
    if (room) {
        work.keys[work.key_count] = k;
        work.key_count += 1;
        work.pending += 1;
    }
    sys.ReleaseSemaphore(&work.lock);
    if (room) kick(base, o, info);
}

/// Text marked in the field with the focus (`MarkField`): after the
/// press and the keys asked before it. A word or a line marked anew
/// undoes a drag asked before it; a drag the one before.
fn askMark(base: *Base, o: *Object, own: *Data, how: u32, x: i32, y: i32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    if (how == html.HTMLMF_EXTEND) {
        if (!work.extend) work.pending += 1;
        work.extend = true;
        work.extend_x = x;
        work.extend_y = y;
        work.extend_after = work.key_count;
    } else {
        if (work.extend) work.pending -|= 1;
        work.extend = false;
        if (!work.unit) work.pending += 1;
        work.unit = true;
        work.unit_how = how;
        work.unit_x = x;
        work.unit_y = y;
        work.unit_after = work.key_count;
    }
    own.extend_x = x;
    own.extend_y = y;
    sys.ReleaseSemaphore(&work.lock);
    kick(base, o, info);
}

/// A box's resizer pressed (`HTMLRS_START`) or dragged to (`x`, `y`) on
/// the page, handed to the layout process (since 2.18): the last place
/// dragged to in place of one not yet done.
fn askResize(base: *Base, o: *Object, own: *Data, how: u32, x: i32, y: i32, info: ?*classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    if (how == html.HTMLRS_START) {
        if (!work.resize_start) work.pending += 1;
        if (work.resize) work.pending -|= 1;
        work.resize_start = true;
        work.resize_start_x = x;
        work.resize_start_y = y;
        work.resize = false;
    } else {
        if (!work.resize) work.pending += 1;
        work.resize = true;
        work.resize_x = x;
        work.resize_y = y;
    }
    own.extend_x = x;
    own.extend_y = y;
    sys.ReleaseSemaphore(&work.lock);
    kick(base, o, info);
}

/// The marks waiting taken away, under the work's lock.
fn dropMarks(work: *Work) void {
    work.pending -|= @as(u32, @intFromBool(work.unit)) + @intFromBool(work.extend);
    work.unit = false;
    work.extend = false;
}

/// What the work given came to, once all of it is done - `HTMLACT_NONE`
/// where it asks the program nothing -; null while any is waiting. A
/// press the layout process found tells whether the gadget keeps the
/// keyboard after it (`field`).
fn taken(base: *Base, own: *Data) ?u32 {
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    defer sys.ReleaseSemaphore(&work.lock);
    if (work.pending != 0) return null;
    if (work.found) own.field = work.found_field;
    work.found = false;
    const outcome = work.outcome;
    work.outcome = html.HTMLACT_NONE;
    return outcome;
}

/// The text field the layout process found the focus in, taken once all
/// the work asked is done (since 2.17, html.library 1.41): where Tab took
/// it to one, or from one. Before that, what the input task last made of
/// a press or a key stands.
fn noteFocus(base: *Base, own: *Data) void {
    if (!own.focus_told) return;
    const sys = base.sys_base;
    const work = &own.work;
    sys.ObtainSemaphore(&work.lock);
    defer sys.ReleaseSemaphore(&work.lock);
    if (work.pending != 0 or !work.focus_new) return;
    own.focus_field = work.focus_field;
    work.focus_new = false;
}

fn isHtml(n: *const html.Node, tag: html.Tag) bool {
    return n.kind == html.HTML_ELEMENT and n.space == html.HTMLNS_HTML and n.tag == @intFromEnum(tag);
}

/// Whether a press on `node` gives the page keys to keep: a field typed
/// into, a list of choices - a control, not a button or a box ticked,
/// whose keys a press alone does.
fn takesKeys(hb: *HTMLBase, node: ?*const html.Node) bool {
    var at = node;
    var depth: u32 = 0;
    while (at) |n| : (at = n.parent) {
        if (isHtml(n, .textarea) or isHtml(n, .select)) return true;
        if (isHtml(n, .input)) {
            const kind = std.mem.span(hb.GetHTMLAttribute(n, "type") orelse return true);
            const without = [_][]const u8{ "checkbox", "radio", "submit", "reset", "button", "image", "file", "hidden", "color" };
            for (without) |w| {
                if (std.ascii.eqlIgnoreCase(kind, w)) return false;
            }
            return true;
        }
        depth += 1;
        if (depth > 3) return false;
    }
    return false;
}

/// The `<video>` or `<audio>` with controls `node` is or is in; null for
/// none (since 2.20).
fn mediaOf(hb: *HTMLBase, node: ?*const html.Node) ?*const html.Node {
    var at = node;
    var depth: u32 = 0;
    while (at) |n| : (at = n.parent) {
        if (isHtml(n, .video) or isHtml(n, .audio)) return if (hb.GetHTMLAttribute(n, "controls") != null) n else null;
        depth += 1;
        if (depth > 2) return null;
    }
    return null;
}

/// The text field `node` is or is in - a textarea, an `<input>` of a
/// line of text, whose caret a press places -; null for none.
fn textField(hb: *HTMLBase, node: ?*const html.Node) ?*const html.Node {
    var at = node;
    var depth: u32 = 0;
    while (at) |n| : (at = n.parent) {
        if (isHtml(n, .textarea)) return n;
        if (isHtml(n, .input)) {
            const kind = std.mem.span(hb.GetHTMLAttribute(n, "type") orelse return n);
            const without = [_][]const u8{ "checkbox", "radio", "submit", "reset", "button", "image", "file", "hidden", "color", "range", "date", "month", "week", "time", "datetime-local" };
            for (without) |w| {
                if (std.ascii.eqlIgnoreCase(kind, w)) return null;
            }
            return n;
        }
        depth += 1;
        if (depth > 3) return null;
    }
    return null;
}

/// The key an event is, as `PageKey` takes it, with its qualifiers;
/// null for none - a key let go, a control character.
fn pageKeyOf(own: *Data, e: *const ie.InputEvent) ?u32 {
    if (e.class == ie.IECLASS_CHARACTER) return ie.character(e);
    if (e.class != ie.IECLASS_RAWKEY or e.code & ie.IECODE_UP_PREFIX != 0) return null;
    var flags: u32 = 0;
    if (e.qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0) flags |= html.HTMLKEYF_SHIFT;
    if (e.qualifier & ie.IEQUALIFIER_CONTROL != 0) flags |= html.HTMLKEYF_CONTROL;
    if (e.qualifier & (ie.IEQUALIFIER_LALT | ie.IEQUALIFIER_RALT) != 0) flags |= html.HTMLKEYF_ALT;
    const named: u32 = switch (e.code) {
        RAW_TAB => html.HTMLKEY_TAB,
        RAW_RETURN, RAW_ENTER => html.HTMLKEY_ENTER,
        RAW_ESCAPE => html.HTMLKEY_ESCAPE,
        RAW_BACKSPACE => html.HTMLKEY_BACKSPACE,
        RAW_DELETE => html.HTMLKEY_DELETE,
        RAW_LEFT => html.HTMLKEY_LEFT,
        RAW_RIGHT => html.HTMLKEY_RIGHT,
        RAW_UP => html.HTMLKEY_UP,
        RAW_DOWN => html.HTMLKEY_DOWN,
        RAW_HOME => html.HTMLKEY_HOME,
        RAW_END => html.HTMLKEY_END,
        RAW_PAGEUP => html.HTMLKEY_PAGEUP,
        RAW_PAGEDOWN => html.HTMLKEY_PAGEDOWN,
        else => 0,
    };
    if (named != 0) return named | flags;
    const kb: *KeymapBase = @ptrCast(own.keymap orelse return null);
    var mapped: [32]u8 = undefined;
    const count = kb.MapRawKey(e, &mapped, mapped.len, null);
    var char = km.character(&mapped, count) orelse return null;
    // Control with a letter: the letter, whatever the keymap made of it.
    if (flags & html.HTMLKEYF_CONTROL != 0 and char >= 1 and char <= 26) char = 'a' + char - 1;
    if (char < 0x20 or char == 0x7F) return null;
    // Alt makes a character of its own: it is typed as made.
    return char | (flags & ~html.HTMLKEYF_ALT);
}

/// Copy, cut or paste (`CLIP_*`, since 2.16): C, X or V with Control
/// in the field that has the keys, or with Amiga in a text field pressed
/// or Tab took the focus to (since 2.17) - Amiga-C, X and V are the
/// menus' elsewhere -; Shift with V alone, a paste of plain text, which
/// is all a field takes. Null for any other key.
fn clipKeyOf(base: *Base, own: *Data, e: *const ie.InputEvent) ?u32 {
    if (!own.field_clip or e.class != ie.IECLASS_RAWKEY or e.code & ie.IECODE_UP_PREFIX != 0) return null;
    const q = e.qualifier;
    if (q & (ie.IEQUALIFIER_LALT | ie.IEQUALIFIER_RALT) != 0) return null;
    if (q & COMMAND != 0) noteFocus(base, own);
    const by_command = q & COMMAND != 0 and own.focus_field != null;
    if (q & ie.IEQUALIFIER_CONTROL == 0 and !by_command) return null;
    // The letter the key is, by the keymap, without what is held.
    const kb: *KeymapBase = @ptrCast(own.keymap orelse return null);
    const shift = ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT;
    var plain = e.*;
    plain.qualifier = q & ~(COMMAND | ie.IEQUALIFIER_CONTROL | shift | ie.IEQUALIFIER_CAPSLOCK);
    var mapped: [32]u8 = undefined;
    const count = kb.MapRawKey(&plain, &mapped, mapped.len, null);
    const char = km.character(&mapped, count) orelse return null;
    const shifted = q & shift != 0;
    return switch (char) {
        'c' => if (shifted) null else CLIP_COPY,
        'x' => if (shifted) null else CLIP_CUT,
        'v' => CLIP_PASTE,
        else => null,
    };
}

/// The system's pointer a page's `cursor` asks for.
fn pointerFor(cursor: u32) u32 {
    const C = css.Cursor;
    if (cursor > @intFromEnum(C.zoom_out)) return wn.POINTERTYPE_NORMAL;
    return switch (@as(C, @enumFromInt(cursor))) {
        .auto, .default => wn.POINTERTYPE_NORMAL,
        .none => wn.POINTERTYPE_NONE,
        .context_menu => wn.POINTERTYPE_CONTEXTMENU,
        .help => wn.POINTERTYPE_HELP,
        .pointer => wn.POINTERTYPE_LINK,
        .progress => wn.POINTERTYPE_PROGRESS,
        .wait => wn.POINTERTYPE_BUSY,
        .cell => wn.POINTERTYPE_CELL,
        .crosshair => wn.POINTERTYPE_CROSSHAIR,
        .text => wn.POINTERTYPE_TEXT,
        .vertical_text => wn.POINTERTYPE_VERTICALTEXT,
        .alias => wn.POINTERTYPE_ALIAS,
        .copy => wn.POINTERTYPE_COPY,
        .move => wn.POINTERTYPE_MOVE,
        .no_drop => wn.POINTERTYPE_NODROP,
        .not_allowed => wn.POINTERTYPE_NOTALLOWED,
        .grab => wn.POINTERTYPE_GRAB,
        .grabbing => wn.POINTERTYPE_GRABBING,
        .e_resize => wn.POINTERTYPE_ERESIZE,
        .n_resize => wn.POINTERTYPE_NRESIZE,
        .ne_resize => wn.POINTERTYPE_NERESIZE,
        .nw_resize => wn.POINTERTYPE_NWRESIZE,
        .s_resize => wn.POINTERTYPE_SRESIZE,
        .se_resize => wn.POINTERTYPE_SERESIZE,
        .sw_resize => wn.POINTERTYPE_SWRESIZE,
        .w_resize => wn.POINTERTYPE_WRESIZE,
        .ew_resize => wn.POINTERTYPE_EWRESIZE,
        .ns_resize => wn.POINTERTYPE_NSRESIZE,
        .nesw_resize => wn.POINTERTYPE_NESWRESIZE,
        .nwse_resize => wn.POINTERTYPE_NWSERESIZE,
        .col_resize => wn.POINTERTYPE_COLRESIZE,
        .row_resize => wn.POINTERTYPE_ROWRESIZE,
        .all_scroll => wn.POINTERTYPE_ALLSCROLL,
        .zoom_in => wn.POINTERTYPE_ZOOMIN,
        .zoom_out => wn.POINTERTYPE_ZOOMOUT,
    };
}

/// What `:hover` is given to under the pointer: the element, a text's
/// own (html.library 1.9); with an older html.library the link, else the
/// button, the field, the list, the label or the summary it is in.
fn hoverTarget(own: *const Data, hit: html.Hit) ?*const html.Node {
    if (own.restyles) {
        var under = hit.node;
        while (under) |n| : (under = n.parent) {
            if (n.kind == html.HTML_ELEMENT) return n;
        }
        return hit.link;
    }
    if (hit.link) |link| return link;
    var at = hit.node;
    var depth: u32 = 0;
    while (at) |n| : (at = n.parent) {
        for ([_]html.Tag{ .button, .input, .select, .textarea, .label, .summary }) |tag| {
            if (isHtml(n, tag)) return n;
        }
        depth += 1;
        if (depth > 4) break;
    }
    return null;
}

/// The most bytes of a title (`HTMLDTA_Title`): 1,024 UTF-16 units, as
/// Chrome cuts a tooltip (`kMaxTooltipLength`), are at most three bytes
/// each.
const tip_most = 3 * 1024;
const title_units = 1024;

/// The title at `node` written into `out` (`HTMLDTA_Title`), as Blink's
/// `HitTestResult::Title`: the first element at or above it that has
/// one decides - an HTML element's `title` attribute, an SVG element's
/// first `<title>` child's text but the root's of an SVG document -; its
/// length, null for none. The page held.
fn titleInto(hb: *HTMLBase, node: ?*const html.Node, out: *[tip_most]u8) ?usize {
    var at = node;
    var depth: u32 = 0;
    while (at) |n| : (at = n.parent) {
        depth += 1;
        if (depth > 4096) return null;
        if (n.kind != html.HTML_ELEMENT) continue;
        if (n.space == html.HTMLNS_HTML) {
            const t = hb.GetHTMLAttribute(n, "title") orelse continue;
            var cut = Cut{ .out = out };
            cut.add(std.mem.span(t));
            return cut.length;
        }
        if (n.space != html.HTMLNS_SVG) continue;
        if (n.parent) |up| if (up.kind == html.HTML_DOCUMENT) continue;
        var child = n.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != html.HTML_ELEMENT or c.space != html.HTMLNS_SVG) continue;
            const name = c.name orelse continue;
            if (!std.mem.eql(u8, std.mem.span(name), "title")) continue;
            // Its text: that of every text in it, in order.
            var cut = Cut{ .out = out };
            var t = c.first;
            var steps: u32 = 0;
            while (t) |tn| : (steps += 1) {
                if (steps > 1 << 16) break;
                if (tn.kind == html.HTML_TEXT) if (tn.text) |text| cut.add(text[0..tn.length]);
                if (tn.first) |first| {
                    t = first;
                    continue;
                }
                var up: ?*const html.Node = tn;
                t = null;
                while (up) |u| : (up = u.parent) {
                    if (u == c) break;
                    if (u.next) |after| {
                        t = after;
                        break;
                    }
                }
            }
            return cut.length;
        }
    }
    return null;
}

/// A title written out as far as Chrome keeps it: 1,024 UTF-16 units,
/// a character never cut through.
const Cut = struct {
    out: *[tip_most]u8,
    length: usize = 0,
    units: usize = 0,

    fn add(cut: *Cut, text: []const u8) void {
        var i: usize = 0;
        while (i < text.len) {
            const size = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
            if (i + size > text.len) return;
            const units: usize = if (size == 4) 2 else 1;
            if (cut.units + units > title_units or cut.length + size > tip_most) return;
            @memcpy(cut.out[cut.length..][0..size], text[i..][0..size]);
            cut.length += size;
            cut.units += units;
            i += size;
        }
    }
};

/// The title just found in the spare of `titles` - its length, null for
/// none - taken as the one under the pointer; one of white space alone
/// is none, as Chrome shows no tooltip for it. Whether what is told
/// (`title`) changed: not for the one found last again, which stays
/// taken away after a press.
fn takeTitle(own: *Data, found: ?usize) bool {
    const spare: u8 = own.tip_at ^ 1;
    const told = own.tip;
    var now = found;
    if (now) |n| {
        if (std.mem.trim(u8, own.tips[spare][0..n], " \t\n\r\x0c").len == 0) now = null;
    }
    const n = now orelse {
        own.tip_found = false;
        own.tip = null;
        return told != null;
    };
    if (own.tip_found and std.mem.eql(u8, own.tips[spare][0..n], std.mem.sliceTo(&own.tips[own.tip_at], 0))) return false;
    own.tips[spare][n] = 0;
    own.tip_at = spare;
    own.tip_found = true;
    own.tip = @ptrCast(&own.tips[spare]);
    return true;
}

/// The object's target told the title changed (`HTMLDTA_Title`).
fn tellTitle(base: *Base, o: *Object, own: *const Data, info: ?*classusr.GadgetInfo) void {
    const tags = [_]TagItem{
        .{ .tag = hdc.HTMLDTA_Title, .data = @intFromPtr(own.tip) },
        .{ .tag = gc.GA_ID, .data = gc.gadget(o).id },
        .{},
    };
    support.notify(base.intuition_base, o, info, &tags, 0);
}

/// The title taken away - a press, a key -, until the pointer comes to
/// another, as Chrome hides its tooltip then.
fn hushTitle(base: *Base, o: *Object, own: *Data, info: ?*classusr.GadgetInfo) void {
    if (own.tip == null) return;
    own.tip = null;
    tellTitle(base, o, own, info);
}

/// The hit at (`x`, `y`) for `GM_HOVER`, and the title there found
/// (`takeTitle`) under the same hold of the page: `.busy` while it is
/// laid out, the title as it was.
fn hoverHit(base: *Base, own: *Data, x: i32, y: i32, titled: *bool) Asked {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphoreShared(&own.lock)) return .busy;
    defer sys.ReleaseSemaphore(&own.lock);
    const hit = hitHeld(base, own, x, y) orelse {
        titled.* = takeTitle(own, null);
        return .none;
    };
    titled.* = takeTitle(own, titleInto(htmlOf(base), hit.node, own.tips[own.tip_at ^ 1][0..tip_most]));
    return .{ .hit = hit };
}

/// `GM_HOVER`: the pointer the page asks for at the point, and `:hover`
/// asked for what is under it; taken away as it leaves. The title under
/// it found and, where it changed, told (`HTMLDTA_Title`, since 2.25).
fn hover(base: *Base, cl: *Class, o: *Object, h: *gc.GpHover) usize {
    const own = classes.instData(Data, cl, o);
    if (!own.forms) return 0;
    if (h.flags & gc.GMHF_LEAVE != 0) {
        if (takeTitle(own, null)) tellTitle(base, o, own, h.gadget_info);
        askHover(base, o, own, null, false, h.gadget_info);
        // Gone from the page: what it was over of a film's controls
        // drawn as without it (since 2.21).
        if (own.pointed) askPoint(base, o, own, -1, -1, h.gadget_info);
        own.pointed = false;
        // Off the page: the bar's part it was over drawn as by itself.
        if (own.held == null) if (own.hover_scroller) |was| if (onBar(own.hover_part)) {
            if (h.gadget_info) |info| barState(base, o, own, info, was, own.hover_part, html.HTMLBS_NONE);
            own.hover_scroller = null;
            own.hover_part = html.HTMLHP_CONTENT;
        };
        return 0;
    }
    const at = placeIn(base, cl, o, h.mouse);
    // The page busy: the pointer as it was.
    var titled = false;
    const asked = hoverHit(base, own, at.x, at.y, &titled);
    if (titled) tellTitle(base, o, own, h.gadget_info);
    const hit = switch (asked) {
        .hit => |found| found,
        else => return own.pointer_type,
    };
    own.pointer_type = pointerOf(hit);
    // Over a resizer the box is still pointed at, as in Blink (since 2.18).
    const over = onContent(hit.part) or hit.part == html.HTMLHP_RESIZER;
    const target = if (over) hoverTarget(own, hit) else null;
    // Over a film or a sound that plays, `:hover` given again as the
    // pointer moves: its controls shown 2.5 seconds more (since 2.20).
    const on_media = own.media and target != null and mediaOf(htmlOf(base), target) != null;
    // Onto a scroll marker or button from its element, or off it: the
    // same element, but out of the scroller it is in - or in it -, its
    // `:hover` given again for the marker's or the button's own.
    const scroller_moved = own.scroll_boxes and target != null and target == own.hover_asked and (hit.scroller != own.hover_scroller or hit.part != own.hover_part);
    // Onto a bar's part, or off one, the page told (`SetBarState`): a
    // bar drawn by its parts' styles (`::-webkit-scrollbar-thumb:hover`,
    // html.library 1.79) draws the part under the pointer hovered, and
    // the one it left as by itself (since 2.28). Not while a bar is
    // held: its part stays pressed.
    if (own.held == null and (hit.scroller != own.hover_scroller or hit.part != own.hover_part)) {
        if (h.gadget_info) |info| {
            if (own.hover_scroller) |was| if (onBar(own.hover_part)) barState(base, o, own, info, was, own.hover_part, html.HTMLBS_NONE);
            if (hit.scroller) |now| if (onBar(hit.part)) barState(base, o, own, info, now, hit.part, html.HTMLBS_HOVER);
        }
    } else if (own.held == null and (hit.part == html.HTMLHP_TRACK_V or hit.part == html.HTMLHP_TRACK_H)) {
        // Along the same track, told again: the page finds which of its
        // pieces, before or after the thumb, the pointer is on, and
        // draws it hovered where that changed
        // (`::-webkit-scrollbar-track-piece:hover`, html.library 1.79;
        // nothing is drawn where it did not).
        if (h.gadget_info) |info| if (hit.scroller) |now| barState(base, o, own, info, now, hit.part, html.HTMLBS_HOVER);
    }
    own.hover_scroller = hit.scroller;
    own.hover_part = hit.part;
    const again = (own.moving and on_media) or scroller_moved;
    askHover(base, o, own, target, again, h.gadget_info);
    // Over a film's or a sound's controls, the page told where the
    // pointer is - and once more as it leaves them -: the part under it
    // drawn hovered (`PointPage`, since 2.21).
    if (own.points and (on_media or own.pointed)) askPoint(base, o, own, at.x, at.y, h.gadget_info);
    own.pointed = own.points and on_media;
    return own.pointer_type;
}

/// The pointer a hit asks for: its `cursor`'s on the content and on a
/// resizer (since 2.18), the arrow over a scroll bar.
fn pointerOf(hit: html.Hit) u32 {
    return if (onContent(hit.part) or hit.part == html.HTMLHP_RESIZER) pointerFor(hit.cursor) else wn.POINTERTYPE_NORMAL;
}

/// Whether `part` is of a scroll bar: its track, its thumb or an arrow
/// (`HTMLHP_TRACK_V` ... `HTMLHP_ARROW_RIGHT`), not its corner nor its
/// resizer.
fn onBar(part: u32) bool {
    return (part >= html.HTMLHP_TRACK_V and part <= html.HTMLHP_THUMB_H) or (part >= html.HTMLHP_ARROW_UP and part <= html.HTMLHP_ARROW_RIGHT);
}

/// Whether `part` is the page's content: a scroll marker or button is
/// (`HPA_ScrollParts`, html.library 1.78), pressed as a link or a
/// button is.
fn onContent(part: u32) bool {
    return part == html.HTMLHP_CONTENT or (part >= html.HTMLHP_SCROLL_MARKER and part <= html.HTMLHP_SCROLL_BUTTON_BLOCK_END);
}

/// The pointer at (`x`, `y`) in the page kept for `GM_HOVER`'s answer,
/// where the page can be asked at once.
fn pointerAt(base: *Base, own: *Data, x: i32, y: i32) void {
    const hit = hitAt(base, own, x, y, false) orelse return;
    own.pointer_type = pointerOf(hit);
}

// --- what a reader does -------------------------------------------------------

/// Where a pointer event fell on the page: the event says where it is in
/// the box, so what is left is how far the view has been scrolled.
fn placeIn(base: *Base, cl: *Class, o: *Object, where: graphics.Point) struct { x: i32, y: i32 } {
    return .{
        .x = where.x + askSuper(base, cl, o, dtc.DTA_TopHoriz),
        .y = where.y + askSuper(base, cl, o, dtc.DTA_TopVert),
    };
}

/// What `hitOn` is handed on the input stack.
const HitJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    x: i32,
    y: i32,
    hit: html.Hit = .{},
};

fn hitOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *HitJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.hb.HitPage(job.page, job.x, job.y, &job.hit));
}

/// The hit at (`x`, `y`) on the page, if the page is there to ask: not
/// while it is laid out, unless `wait` - a press waits for the layout,
/// a move does not. Asked on intuition's input task alone.
fn hitAt(base: *Base, own: *Data, x: i32, y: i32, wait: bool) ?html.Hit {
    const sys = base.sys_base;
    if (wait) {
        sys.ObtainSemaphoreShared(&own.lock);
    } else if (!sys.AttemptSemaphoreShared(&own.lock)) return null;
    defer sys.ReleaseSemaphore(&own.lock);
    return hitHeld(base, own, x, y);
}

/// The hit at (`x`, `y`) if the page can be asked at once: `.busy` while
/// it is laid out, `.none` where there is nothing to hit. Asked on
/// intuition's input task alone.
const Asked = union(enum) { busy, none, hit: html.Hit };

fn hitNow(base: *Base, own: *Data, x: i32, y: i32) Asked {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphoreShared(&own.lock)) return .busy;
    defer sys.ReleaseSemaphore(&own.lock);
    return if (hitHeld(base, own, x, y)) |hit| .{ .hit = hit } else .none;
}

/// The hit at (`x`, `y`), the page held.
fn hitHeld(base: *Base, own: *Data, x: i32, y: i32) ?html.Hit {
    const sys = base.sys_base;
    const page = own.page orelse return null;
    const stack = own.input_stack orelse return null;
    if (own.laid_width == 0) return null;
    var job = HitJob{ .hb = htmlOf(base), .page = page, .x = x, .y = y };
    if (sys.StackRun(&hitOn, &job, stack, input_stack_size) != 1) return null;
    return job.hit;
}

/// What `markOn` is handed on the input stack.
const MarkJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    from: ?*const html.Place,
    to: ?*const html.Place,
    damage: graphics.Rect = .{},
};

fn markOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *MarkJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.hb.MarkPage(job.page, job.from, job.to, &job.damage));
}

/// The mark set to run from the press to `to`, or taken away for null;
/// whether anything is to be drawn again.
fn markTo(base: *Base, own: *Data, to: ?html.Place) bool {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return false;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    const stack = own.input_stack orelse return false;
    var job = MarkJob{ .hb = htmlOf(base), .page = page, .from = null, .to = null };
    if (to) |place| {
        own.now = place;
        own.marked = true;
        job.from = &own.press;
        job.to = &own.now;
    } else {
        own.marked = false;
    }
    // Counted as a change either way: a mark that ran out of memory has
    // taken the last one away.
    const marked = sys.StackRun(&markOn, &job, stack, input_stack_size) == 1;
    own.painted +%= 1;
    return marked;
}

/// What `scrollOn` is handed on the input stack: a box that scrolls
/// asked where it is (`ask`), or scrolled.
const ScrollJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    node: *const html.Node,
    ask: bool = false,
    x: i32 = 0,
    y: i32 = 0,
    scroll: html.Scroll = .{},
    damage: graphics.Rect = .{},
    /// `SetBarState`'s `part` given `state` in place of a scroll.
    bar: bool = false,
    part: u32 = 0,
    state: u32 = 0,
};

fn scrollOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *ScrollJob = @ptrCast(@alignCast(arg.?));
    if (job.ask) return @intFromBool(job.hb.NodeScroll(job.page, job.node, &job.scroll));
    if (job.bar) return @intFromBool(job.hb.SetBarState(job.page, job.node, job.part, job.state, &job.damage));
    return @intFromBool(job.hb.ScrollNode(job.page, job.node, job.x, job.y, &job.damage));
}

/// Where `node`'s box that scrolls is, asked on intuition's input task
/// holding the page shared; null while it is laid out.
fn scrollOf(base: *Base, own: *Data, node: *const html.Node) ?html.Scroll {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphoreShared(&own.lock)) return null;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return null;
    const stack = own.input_stack orelse return null;
    if (own.laid_width == 0) return null;
    var job = ScrollJob{ .hb = htmlOf(base), .page = page, .node = node, .ask = true };
    if (sys.StackRun(&scrollOn, &job, stack, input_stack_size) != 1) return null;
    return job.scroll;
}

/// `node`'s box scrolled to (`x`, `y`) on the input task, holding the
/// page alone; whether it moved.
fn scrollTo(base: *Base, own: *Data, node: *const html.Node, x: i32, y: i32) bool {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return false;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    const stack = own.input_stack orelse return false;
    if (own.laid_width == 0) return false;
    var job = ScrollJob{ .hb = htmlOf(base), .page = page, .node = node, .x = x, .y = y };
    if (sys.StackRun(&scrollOn, &job, stack, input_stack_size) != 1) return false;
    own.painted +%= 1;
    return true;
}

/// A box's thumb along one of its bars, in pixels: where it is on its
/// track and how far it may go. With html.library 1.49 as the page says
/// (`Scroll.thumb_v` and the others: Chrome's bars, arrow buttons at
/// their ends); before, worked out as it drew them - as long against the
/// track (`trackOf`) as what shows is against all the box holds, 18
/// pixels at least.
const Thumb = struct { at: i32, travel: i32 };

/// How long a bar's track is: what shows of the box, shorter by a
/// resizer's corner beside a bar alone (html.library 1.44's
/// `Scroll.track_v`, `track_h`; 0 before), between its arrow buttons
/// since 1.49.
fn trackOf(s: html.Scroll, vertical: bool) i64 {
    const told: i64 = if (vertical) s.track_v else s.track_h;
    if (told > 0) return told;
    return if (vertical) s.view_height else s.view_width;
}

fn thumbOf(own: *const Data, s: html.Scroll, vertical: bool) Thumb {
    const track: i64 = trackOf(s, vertical);
    if (own.bars) {
        const length: i64 = if (vertical) s.thumb_v else s.thumb_h;
        if (length == 0) return .{ .at = 0, .travel = 0 };
        const at: i64 = @as(i64, if (vertical) s.thumb_v_at else s.thumb_h_at) - @as(i64, if (vertical) s.track_v_at else s.track_h_at);
        return .{ .at = @intCast(at), .travel = @intCast(@max(0, track - length)) };
    }
    const seen: i64 = if (vertical) s.view_height else s.view_width;
    const whole: i64 = if (vertical) s.height else s.width;
    const most: i64 = if (vertical) s.most_y else s.most_x;
    const at: i64 = if (vertical) s.y else s.x;
    if (whole <= 0 or most <= 0 or track <= 0) return .{ .at = 0, .travel = 0 };
    const length = @max(@min(track, 18), @divTrunc(track * seen, whole));
    const travel = track - length;
    return .{ .at = @intCast(@divTrunc(travel * std.math.clamp(at, 0, most), most)), .travel = @intCast(travel) };
}

/// How far an arrow goes a step, as Chrome's: a line, 40 pixels.
const arrow_step = 40;
/// Chrome's bar held on an arrow or its track: a step at the press, the
/// next after 250 milliseconds, then one every 50 (Blink's autoscroll).
const repeat_first_ms = 250;
const repeat_ms = 50;

/// A press on a scroll bar of a box in the page (`part`): its thumb
/// held, to be dragged; an arrow (html.library 1.49) a line its way, a
/// track a page towards the press - seven eighths of what shows -, each
/// again while held, as Chrome's bar goes; nothing on the corner
/// between two bars. The part held drawn pressed (`SetBarState`).
fn pressBar(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, hit: html.Hit, x: i32, y: i32) u32 {
    const scroller = hit.scroller orelse return gc.GMR_NOREUSE;
    if (hit.part == html.HTMLHP_CORNER) return gc.GMR_NOREUSE;
    const s = scrollOf(base, own, scroller) orelse return gc.GMR_NOREUSE;
    const vertical = switch (hit.part) {
        html.HTMLHP_THUMB_V, html.HTMLHP_TRACK_V, html.HTMLHP_ARROW_UP, html.HTMLHP_ARROW_DOWN => true,
        else => false,
    };
    const thumb = thumbOf(own, s, vertical);
    own.held = scroller;
    own.held_part = hit.part;
    own.held_vertical = vertical;
    own.held_over = true;
    own.held_steps = 0;
    if (hit.part == html.HTMLHP_THUMB_V or hit.part == html.HTMLHP_THUMB_H) {
        own.held_from = if (vertical) y else x;
        own.held_at = if (vertical) s.y else s.x;
        own.held_most = if (vertical) s.most_y else s.most_x;
        own.held_travel = thumb.travel;
        barState(base, o, own, info, scroller, hit.part, html.HTMLBS_PRESSED);
        return gc.GMR_MEACTIVE;
    }
    if (hit.part == html.HTMLHP_TRACK_V or hit.part == html.HTMLHP_TRACK_H) {
        // Towards the press: before the thumb or after it.
        var start = if (vertical) s.view_y else s.view_x;
        if (own.bars) {
            start += @intCast(if (vertical) s.track_v_at else s.track_h_at);
        } else {
            // A horizontal bar a resizer's corner shortens on its left -
            // right to left - starts past it (since 2.18).
            const short: i32 = @intCast(@as(i64, s.view_width) - trackOf(s, false));
            if (!vertical and short > 0) {
                if (hitAt(base, own, s.view_x, y, false)) |left| {
                    if (left.part == html.HTMLHP_RESIZER) start += short;
                }
            }
        }
        own.held_back = (if (vertical) y else x) < start + thumb.at;
        own.held_from = if (vertical) y else x;
    } else {
        own.held_back = hit.part == html.HTMLHP_ARROW_UP or hit.part == html.HTMLHP_ARROW_LEFT;
        barState(base, o, own, info, scroller, hit.part, html.HTMLBS_PRESSED);
    }
    if (stepBar(base, own)) support.redraw(base.intuition_base, o, info);
    // Before html.library 1.49 a track went a page a press.
    if (!own.bars) {
        own.held = null;
        return gc.GMR_NOREUSE;
    }
    return gc.GMR_MEACTIVE;
}

/// The arrow or the track held gone a step its way: a line for an
/// arrow, a page - seven eighths of what shows - for a track, which
/// stops once its thumb is under the pointer, as Blink's does. Whether
/// the box moved.
fn stepBar(base: *Base, own: *Data) bool {
    const held = own.held orelse return false;
    const s = scrollOf(base, own, held) orelse return false;
    const vertical = own.held_vertical;
    const track = own.held_part == html.HTMLHP_TRACK_V or own.held_part == html.HTMLHP_TRACK_H;
    var by: i32 = arrow_step;
    if (track) {
        const seen: i32 = @intCast(if (vertical) s.view_height else s.view_width);
        by = @max(@divTrunc(seen * 7, 8), 1);
        if (own.bars and own.held_steps > 0) {
            // Past the thumb now: the track's press is done.
            const thumb = thumbOf(own, s, vertical);
            const start = (if (vertical) s.view_y else s.view_x) + @as(i32, @intCast(if (vertical) s.track_v_at else s.track_h_at));
            const length: i32 = @intCast(if (vertical) s.thumb_v else s.thumb_h);
            const before = own.held_from < start + thumb.at;
            const after = own.held_from >= start + thumb.at + length;
            if ((own.held_back and !before) or (!own.held_back and !after)) return false;
        }
    }
    if (own.held_back) by = -by;
    return if (vertical) scrollTo(base, own, held, s.x, s.y + by) else scrollTo(base, own, held, s.x + by, s.y);
}

/// The part held drawn as `state` (`SetBarState`, html.library 1.49).
fn barState(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, node: *const html.Node, part: u32, state: u32) void {
    if (!own.bars) return;
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return;
    const stack = own.input_stack orelse return;
    if (own.laid_width == 0) return;
    var job = ScrollJob{ .hb = htmlOf(base), .page = page, .node = node, .bar = true, .part = part, .state = state };
    if (sys.StackRun(&scrollOn, &job, stack, input_stack_size) != 1) return;
    own.painted +%= 1;
    support.redraw(base.intuition_base, o, info);
}

/// The thumb held dragged to where the pointer is: the box as far along
/// what it holds as the thumb is along its track.
fn dragThumb(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, x: i32, y: i32) void {
    const held = own.held orelse return;
    if (own.held_travel <= 0) return;
    const moved_by = (if (own.held_vertical) y else x) - own.held_from;
    const to = own.held_at + @as(i32, @intCast(@divTrunc(@as(i64, moved_by) * own.held_most, own.held_travel)));
    const s = scrollOf(base, own, held) orelse return;
    const moved = if (own.held_vertical) scrollTo(base, own, held, s.x, to) else scrollTo(base, own, held, to, s.y);
    if (moved) support.redraw(base.intuition_base, o, info);
}

/// `GM_WHEEL`: a box in the page under the pointer that scrolls moved
/// as the view would be - an eighth of what shows of it a notch, a line
/// at least -, and the turn taken; where there is none, or it goes no
/// further that way, the view's (false).
fn wheel(base: *Base, cl: *Class, o: *Object, wh: *gc.GpWheel) bool {
    const own = classes.instData(Data, cl, o);
    const at = placeIn(base, cl, o, wh.mouse);
    if (own.forms) return wheelAsked(base, cl, o, own, wh, at.x, at.y);
    const hit = hitAt(base, own, at.x, at.y, false) orelse return false;
    const scroller = hit.scroller orelse return false;
    const s = scrollOf(base, own, scroller) orelse return false;
    const x = wheeled(s.x, @intCast(s.view_width), s.most_x, wh.across);
    const y = wheeled(s.y, @intCast(s.view_height), s.most_y, wh.down);
    if (x == s.x and y == s.y) return false;
    if (scrollTo(base, own, scroller, x, y)) support.redraw(base.intuition_base, o, wh.gadget_info);
    return true;
}

/// What `wheelOn` is handed on the input stack.
const WheelJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    x: i32,
    y: i32,
    dx: i32,
    dy: i32,
    to: html.ScrollTo = .{},
};

fn wheelOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *WheelJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.hb.ScrollTarget(job.page, job.x, job.y, job.dx, job.dy, &job.to));
}

/// `GM_WHEEL` as the page says (`ScrollTarget`, since 2.1): the box at
/// the point that takes the turn - up the chain as `overscroll-behavior`
/// lets it, snapped -, or the view; an eighth of what shows a notch, a
/// line at least. False where nothing moves that way.
fn wheelAsked(base: *Base, cl: *Class, o: *Object, own: *Data, wh: *gc.GpWheel, x: i32, y: i32) bool {
    const sys = base.sys_base;
    const across = @max(@divTrunc(askSuper(base, cl, o, dtc.DTA_VisibleHoriz), 8), wheel_line);
    const down = @max(@divTrunc(askSuper(base, cl, o, dtc.DTA_VisibleVert), 8), wheel_line);
    var job: WheelJob = undefined;
    {
        if (!sys.AttemptSemaphoreShared(&own.lock)) return false;
        defer sys.ReleaseSemaphore(&own.lock);
        const page = own.page orelse return false;
        const stack = own.input_stack orelse return false;
        if (own.laid_width == 0) return false;
        job = .{ .hb = htmlOf(base), .page = page, .x = x, .y = y, .dx = wh.across * across, .dy = wh.down * down };
        if (sys.StackRun(&wheelOn, &job, stack, input_stack_size) != 1) return false;
    }
    if (job.to.node) |node| {
        if (scrollTo(base, own, node, job.to.x, job.to.y)) support.redraw(base.intuition_base, o, wh.gadget_info);
        return true;
    }
    viewTo(base, cl, o, wh.gadget_info, job.to.x, job.to.y);
    return true;
}

/// The view moved to (`x`, `y`) on the page, as far as it goes, as the
/// object's own update - drawn where it has a window - and its target
/// told the new tops, so that its bars follow.
fn viewTo(base: *Base, cl: *Class, o: *Object, info: ?*classusr.GadgetInfo, x: i32, y: i32) void {
    const ib = base.intuition_base;
    const own = classes.instData(Data, cl, o);
    const top = @max(0, @min(y, own.height - askSuper(base, cl, o, dtc.DTA_VisibleVert)));
    const left = @max(0, @min(x, own.width - askSuper(base, cl, o, dtc.DTA_VisibleHoriz)));
    const tags = [_]TagItem{
        .{ .tag = dtc.DTA_TotalVert, .data = @bitCast(@as(isize, own.height)) },
        .{ .tag = dtc.DTA_TotalHoriz, .data = @bitCast(@as(isize, own.width)) },
        .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top)) },
        .{ .tag = dtc.DTA_TopHoriz, .data = @bitCast(@as(isize, left)) },
        .{},
    };
    var update = classusr.OpUpdate{ .method_id = classusr.OM_UPDATE, .attr_list = &tags, .gadget_info = info, .flags = 0 };
    _ = ib.SendMessage(o, @ptrCast(&update));
    support.notify(ib, o, info, &tags, 0);
    support.redraw(ib, o, info);
}

fn wheeled(at: i32, seen: i32, most: i32, notches: i32) i32 {
    if (notches == 0 or most <= 0) return at;
    const per_notch: i64 = @max(@divTrunc(seen, 8), @min(wheel_line, @divTrunc(seen * 7, 8)), 1);
    return @intCast(std.math.clamp(@as(i64, at) + per_notch * notches, 0, most));
}

fn goActive(base: *Base, cl: *Class, o: *Object, input: *gc.GpInput) u32 {
    const info = input.gadget_info orelse return gc.GMR_NOREUSE;
    const own = classes.instData(Data, cl, o);
    // Activated from the keyboard (`ActivateGadget`, no event; since
    // 2.25): the keyboard the page's, as after a press on a field, and
    // the focus moved into it as Tab moves it - as Chrome's focus comes
    // into a page from its window -, the focus ring shown.
    // A press, or the keyboard come in: the title taken away (since 2.25).
    hushTitle(base, o, own, info);
    if (input.event == null and own.forms) {
        own.link[0] = 0;
        own.field = true;
        own.mode = .keys;
        askKey(base, o, own, html.HTMLKEY_TAB, info);
        return gc.GMR_MEACTIVE;
    }
    if (!own.forms) own.link[0] = 0;
    notePress(own, input.event);
    return press(base, cl, o, own, info, input.mouse);
}

/// Whether Shift was held at a press, and when it was made.
fn notePress(own: *Data, event: ?*const ie.InputEvent) void {
    const e = event orelse {
        own.press_shift = false;
        own.press_seconds = 0;
        own.press_micros = 0;
        // No time to count it by: the first of a row.
        own.clicks = 0;
        return;
    };
    own.press_shift = e.qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0;
    own.press_seconds = e.time.secs;
    own.press_micros = e.time.micro;
}

/// How many presses of a row this one at (`x`, `y`) is (since 2.15): one
/// more than the last where that was on a text field, as near in time
/// as intuition's `DoubleClick` says and no further off than the
/// slack; three at most. Where the press is on a text field is told
/// later (`pressField`).
fn countPress(base: *Base, own: *Data, x: i32, y: i32) void {
    const near = @abs(x - own.click_x) <= drag_slack and @abs(y - own.click_y) <= drag_slack;
    const again = own.clicks > 0 and near and !own.press_shift and
        base.intuition_base.DoubleClick(own.click_seconds, own.click_micros, own.press_seconds, own.press_micros);
    own.press_clicks = if (again) @min(own.clicks + 1, 3) else 1;
    own.click_x = x;
    own.click_y = y;
    own.click_seconds = own.press_seconds;
    own.click_micros = own.press_micros;
    // Where it is not found to be on a text field, none of a row.
    own.clicks = 0;
}

/// A press on the page at `mouse` in the box: on a box's scroll bar, the
/// bar's; on the content, held until it is let go - the text marked
/// where it is dragged -, what was marked taken away, and `:active`
/// asked for the link or the control pressed.
fn press(base: *Base, cl: *Class, o: *Object, own: *Data, info: *classusr.GadgetInfo, mouse: graphics.Point) u32 {
    const at = placeIn(base, cl, o, mouse);
    own.dragging = false;
    own.held = null;
    own.mode = .none;
    own.press_x = at.x;
    own.press_y = at.y;
    own.in_field = false;
    if (own.field_marks) countPress(base, own, at.x, at.y);
    // With html.library 1.6 and on, a press while the page is laid out
    // is kept, not waited for: the input task holds every window.
    const hit = if (own.forms) switch (hitNow(base, own, at.x, at.y)) {
        .hit => |h| h,
        .none => return gc.GMR_NOREUSE,
        .busy => {
            own.field = false;
            own.mode = .deferred;
            // Taken to be on the text field the row's last was on, till
            // it is found: the page is mostly busy with that one.
            if (own.press_clicks > 1) own.clicks = own.press_clicks;
            return gc.GMR_MEACTIVE;
        },
    } else hitAt(base, own, at.x, at.y, true) orelse return gc.GMR_NOREUSE;
    return pressOn(base, o, own, info, hit, at.x, at.y);
}

/// A press on what `hit` is at (`x`, `y`) in the page.
fn pressOn(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, hit: html.Hit, x: i32, y: i32) u32 {
    // A box's resizer (since 2.18): held, resized as it is dragged -
    // before what is under it, as Blink takes it; no focus.
    if (hit.part == html.HTMLHP_RESIZER) {
        askResize(base, o, own, html.HTMLRS_START, x, y, info);
        own.mode = .resize;
        return gc.GMR_MEACTIVE;
    }
    if (!onContent(hit.part)) {
        const answer = pressBar(base, o, own, info, hit, x, y);
        if (answer == gc.GMR_MEACTIVE) own.mode = if (hit.part == html.HTMLHP_THUMB_V or hit.part == html.HTMLHP_THUMB_H) .thumb else .repeat;
        return answer;
    }
    own.press = hit.place;
    own.press_link = hit.link;
    own.press_node = hit.node;
    own.field = own.forms and takesKeys(htmlOf(base), hit.node);
    own.mode = .pressing;
    own.in_media = false;
    // A press takes away what was marked.
    if (own.marked and markTo(base, own, null)) support.redraw(base.intuition_base, o, info);
    if (own.forms) {
        if (hoverTarget(own, hit)) |pressed| askActive(base, o, own, pressed, info);
    }
    if (own.field_marks) pressField(base, o, own, info, hit.node, x, y);
    // A film's or a sound's controls (since 2.20): pressed as the button
    // goes down, as Chrome's timeline is; the keyboard kept after it,
    // for their keys.
    if (own.media and !own.in_field and mediaOf(htmlOf(base), hit.node) != null) {
        own.in_media = true;
        own.field = true;
        own.media_x = x;
        own.media_y = y;
        askPress(base, o, own, hit.node, false, x, y, info);
    }
    return gc.GMR_MEACTIVE;
}

/// A press on a text field (since 2.15, html.library 1.36): done at once
/// - the focus and the caret there, as Blink does it as the button goes
/// down -, the second of a row marking the word there, the third the
/// line or the paragraph; with Shift held in the field that has the
/// focus, the mark taken there. The press elsewhere is done where it is
/// let go, as before.
fn pressField(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, node: ?*const html.Node, x: i32, y: i32) void {
    const field = textField(htmlOf(base), node) orelse {
        own.clicks = 0;
        own.focus_field = null;
        return;
    };
    own.in_field = true;
    own.extend_x = x;
    own.extend_y = y;
    // A field Tab took the focus to is one Shift takes the mark in.
    noteFocus(base, own);
    if (own.press_shift and own.focus_field == field) {
        own.clicks = 1;
        askMark(base, o, own, html.HTMLMF_EXTEND, x, y, info);
        return;
    }
    own.clicks = own.press_clicks;
    own.focus_field = field;
    switch (own.clicks) {
        1 => askPress(base, o, own, node, false, x, y, info),
        2 => askMark(base, o, own, html.HTMLMF_WORD, x, y, info),
        else => askMark(base, o, own, html.HTMLMF_LINE, x, y, info),
    }
}

fn isPointer(e: *const ie.InputEvent) bool {
    return e.class == ie.IECLASS_NEWPOINTERPOS or e.class == ie.IECLASS_RAWMOUSE;
}

fn handleInput(base: *Base, cl: *Class, o: *Object, input: *gc.GpInput) u32 {
    const info = input.gadget_info orelse return gc.GMR_NOREUSE;
    const own = classes.instData(Data, cl, o);
    const event = input.event orelse return gc.GMR_MEACTIVE;
    // A key typed: the title taken away, as Chrome hides its tooltip
    // (since 2.25).
    if (event.class == ie.IECLASS_RAWKEY and event.code & ie.IECODE_UP_PREFIX == 0) hushTitle(base, o, own, info);
    return switch (own.mode) {
        .thumb => thumbInput(base, cl, o, own, input, info, event),
        .repeat => repeatInput(base, cl, o, own, input, info, event),
        .pressing => pressInput(base, cl, o, own, input, info, event),
        .waiting, .keys => keysInput(base, cl, o, own, input, info, event),
        .deferred => deferredInput(base, cl, o, own, input, info, event),
        .resize => resizeInput(base, cl, o, own, input, info, event),
        .none => gc.GMR_NOREUSE,
    };
}

/// A press made while the page was laid out (`press`), the button held:
/// done where it was made once the page can be asked, and this event
/// handled as the press's; let go first, handed to the layout process
/// as a press let go where it was made, which finds what is there once
/// the page is laid out - the gadget waiting for what came of it, as
/// after any press let go. Dragged beyond the slack first, nothing.
fn deferredInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (isPointer(event)) {
        const at = placeIn(base, cl, o, input.mouse);
        if (@abs(at.x - own.press_x) > drag_slack or @abs(at.y - own.press_y) > drag_slack) own.dragging = true;
    }
    switch (hitNow(base, own, own.press_x, own.press_y)) {
        .busy => {},
        .none => {
            own.mode = .none;
            input.termination.* = 0;
            return gc.GMR_NOREUSE;
        },
        .hit => |hit| {
            const dragged = own.dragging;
            const answer = pressOn(base, o, own, info, hit, own.press_x, own.press_y);
            own.dragging = dragged;
            if (answer != gc.GMR_MEACTIVE) return answer;
            return handleInput(base, cl, o, input);
        },
    }
    if (!isPointer(event) or event.code != ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) return gc.GMR_MEACTIVE;
    input.termination.* = 0;
    if (own.dragging) {
        own.mode = .none;
        return gc.GMR_NOREUSE;
    }
    // The second or the third press of a row on a text field (since
    // 2.15): the word or the line marked where it was made.
    if (own.field_marks and own.clicks > 1) {
        askMark(base, o, own, if (own.clicks == 2) html.HTMLMF_WORD else html.HTMLMF_LINE, own.press_x, own.press_y, info);
        own.field = true;
        own.mode = .waiting;
        return gc.GMR_MEACTIVE;
    }
    askPress(base, o, own, null, true, own.press_x, own.press_y, info);
    own.mode = .waiting;
    return gc.GMR_MEACTIVE;
}

/// A resizer held (since 2.18): its box resized to where the pointer is
/// dragged, until the button is let go.
fn resizeInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (!isPointer(event)) return gc.GMR_MEACTIVE;
    const at = placeIn(base, cl, o, input.mouse);
    if (at.x != own.extend_x or at.y != own.extend_y) askResize(base, o, own, html.HTMLRS_DRAG, at.x, at.y, info);
    if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
        own.mode = .none;
        input.termination.* = 0;
        return gc.GMR_NOREUSE;
    }
    return gc.GMR_MEACTIVE;
}

/// A thumb held: dragged until the button is let go.
fn thumbInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (!isPointer(event)) return gc.GMR_MEACTIVE;
    if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
        letGo(base, o, own, info);
        input.termination.* = 0;
        return gc.GMR_NOREUSE;
    }
    const at = placeIn(base, cl, o, input.mouse);
    dragThumb(base, o, own, info, at.x, at.y);
    return gc.GMR_MEACTIVE;
}

/// An arrow or a track held (since 2.19): a step its way again after
/// 250 milliseconds and every 50 after that - counted from the press by
/// the ticks' times, ten a second, so as far as Chrome's goes - while
/// the pointer is on it, until the button is let go.
fn repeatInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (isPointer(event)) {
        if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
            letGo(base, o, own, info);
            input.termination.* = 0;
            return gc.GMR_NOREUSE;
        }
        const at = placeIn(base, cl, o, input.mouse);
        const hit = hitAt(base, own, at.x, at.y, false);
        own.held_over = hit != null and hit.?.scroller == own.held and hit.?.part == own.held_part;
        if (own.held_part == html.HTMLHP_TRACK_V or own.held_part == html.HTMLHP_TRACK_H) {
            if (own.held_over) own.held_from = if (own.held_vertical) at.y else at.x;
        }
        return gc.GMR_MEACTIVE;
    }
    if (event.class != ie.IECLASS_TIMER or !own.held_over) return gc.GMR_MEACTIVE;
    const seconds: i64 = @as(i64, event.time.secs) - own.press_seconds;
    const ms = seconds * 1000 + @divTrunc(@as(i64, event.time.micro) - own.press_micros, 1000);
    if (ms < repeat_first_ms) return gc.GMR_MEACTIVE;
    const due: u32 = @intCast(@min(@divTrunc(ms - repeat_first_ms, repeat_ms) + 1, 1000));
    var moved = false;
    while (own.held_steps < due) : (own.held_steps += 1) {
        if (stepBar(base, own)) moved = true;
    }
    if (moved) support.redraw(base.intuition_base, o, info);
    return gc.GMR_MEACTIVE;
}

/// The bar held let go: its part drawn as by itself again.
fn letGo(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo) void {
    if (own.held) |held| barState(base, o, own, info, held, html.HTMLHP_CONTENT, html.HTMLBS_NONE);
    own.held = null;
    own.mode = .none;
    // The part under the pointer told again as it next moves (since
    // 2.28): drawn hovered once more.
    own.hover_part = html.HTMLHP_CONTENT;
}

/// The button held on the page: the text marked where it is dragged; let
/// go where it was pressed, the press done - by the layout process, the
/// gadget waiting for what came of it.
fn pressInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (!isPointer(event)) return gc.GMR_MEACTIVE;
    const at = placeIn(base, cl, o, input.mouse);
    if (!own.dragging and (@abs(at.x - own.press_x) > drag_slack or @abs(at.y - own.press_y) > drag_slack)) own.dragging = true;

    if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
        input.termination.* = 0;
        own.mode = .none;
        if (!own.forms) {
            // The link it was pressed on, told where it is let go on it;
            // else the mark stays as it is.
            if (own.dragging) return gc.GMR_NOREUSE;
            const link = own.press_link orelse return gc.GMR_NOREUSE;
            const hit = hitAt(base, own, at.x, at.y, false);
            if (hit != null and hit.?.link == link) {
                if (tellLink(base, own, link)) return gc.GMR_NOREUSE | gc.GMR_VERIFY;
            }
            return gc.GMR_NOREUSE;
        }
        // The pointer of what it is let go over, taken before the layout
        // process is handed `:active` to take away: intuition asks
        // (`GM_HOVER`, intuition 1.129) at once, and the page busy then
        // answers the pointer as it was - the I-beam a drag from a field
        // began with (since 2.14).
        pointerAt(base, own, at.x, at.y);
        if (own.work.active != null) askActive(base, o, own, null, info);
        // A press on a text field was done as it went down (since 2.15):
        // the keyboard kept once it is. One on a media element's
        // controls likewise (since 2.20).
        if (own.in_field or own.in_media) {
            own.mode = .waiting;
            return gc.GMR_MEACTIVE;
        }
        if (own.dragging) return gc.GMR_NOREUSE;
        // Let go on something else than was pressed: nothing pressed.
        if (hitAt(base, own, at.x, at.y, false)) |hit| {
            if (hit.node != own.press_node) return gc.GMR_NOREUSE;
        }
        askPress(base, o, own, own.press_node, false, at.x, at.y, info);
        own.mode = .waiting;
        return gc.GMR_MEACTIVE;
    }
    // Dragged from a press on a media element's controls: pressed at
    // each place it is dragged to, the element still held (since 2.20);
    // no text marked.
    if (own.in_media) {
        if (at.x != own.media_x or at.y != own.media_y) askDrag(base, o, own, at.x, at.y, info);
        return gc.GMR_MEACTIVE;
    }
    // Dragged from a press on a text field: its text marked to the
    // point, by the layout process after the press (since 2.15).
    if (own.in_field) {
        if (at.x != own.extend_x or at.y != own.extend_y) askMark(base, o, own, html.HTMLMF_EXTEND, at.x, at.y, info);
        return gc.GMR_MEACTIVE;
    }
    if (own.dragging) {
        if (hitAt(base, own, at.x, at.y, false)) |hit| {
            if (hit.place.node != null and own.press.node != null) {
                if (markTo(base, own, hit.place)) support.redraw(base.intuition_base, o, info);
            }
        }
    }
    return gc.GMR_MEACTIVE;
}

/// A press let go being done, and the keyboard kept after one on a
/// field: the keys given to the page in order; a press on the page
/// another press, one beside it the end and the press the other gadget's,
/// as the menu button and a command key are the window's. Once the work
/// is done, a link followed or a form sent is told with the gadget-up.
fn keysInput(base: *Base, cl: *Class, o: *Object, own: *Data, input: *gc.GpInput, info: *classusr.GadgetInfo, event: *const ie.InputEvent) u32 {
    if (isPointer(event)) {
        if (event.code == ie.IECODE_LBUTTON) {
            const box = gc.boxFor(gc.gadget(o), info);
            const m = input.mouse;
            if (m.x >= 0 and m.y >= 0 and m.x < box.width and m.y < box.height) {
                notePress(own, event);
                return press(base, cl, o, own, info, m);
            }
            own.mode = .none;
            return gc.GMR_REUSE;
        }
        if (event.code == ie.IECODE_RBUTTON) {
            own.mode = .none;
            return gc.GMR_REUSE;
        }
    } else if (own.field and (event.class == ie.IECLASS_RAWKEY or event.class == ie.IECLASS_CHARACTER)) {
        // Copy, cut and paste: the field's, in their order with the keys
        // (since 2.16).
        if (clipKeyOf(base, own, event)) |k| {
            askKey(base, o, own, k, info);
            return gc.GMR_MEACTIVE;
        }
        // An Amiga key with another gives the keyboard back, for the
        // menus; held alone it is kept, as Shift and Control are, for
        // the key that comes with it (since 2.16).
        if (event.class == ie.IECLASS_RAWKEY and event.qualifier & COMMAND != 0 and event.code & ie.IECODE_UP_PREFIX == 0 and
            event.code != RAW_LAMIGA and event.code != RAW_RAMIGA)
        {
            own.mode = .none;
            return gc.GMR_REUSE;
        }
        if (pageKeyOf(own, event)) |k| {
            askKey(base, o, own, k, info);
            // Tab and Escape take the focus from the field pressed -
            // until the layout process finds where Tab took it (2.17).
            const code = k & html.HTMLKEY_MASK;
            if (code == html.HTMLKEY_TAB or code == html.HTMLKEY_ESCAPE) own.focus_field = null;
            // Escape gives the keyboard back, after the page had it.
            if (k & html.HTMLKEY_MASK == html.HTMLKEY_ESCAPE) {
                own.mode = .none;
                return gc.GMR_NOREUSE;
            }
        }
        return gc.GMR_MEACTIVE;
    }
    const outcome = taken(base, own) orelse return gc.GMR_MEACTIVE;
    if (outcome == html.HTMLACT_SUBMIT or outcome == html.HTMLACT_LINK) {
        input.termination.* = 0;
        own.mode = .none;
        return gc.GMR_NOREUSE | gc.GMR_VERIFY;
    }
    if (!own.field) {
        own.mode = .none;
        return gc.GMR_NOREUSE;
    }
    own.mode = .keys;
    return gc.GMR_MEACTIVE;
}

/// The link's address as the page writes it, kept to be told; false
/// for one with none, or one too long to keep.
fn tellLink(base: *Base, own: *Data, link: *const html.Node) bool {
    const href = htmlOf(base).GetHTMLAttribute(link, "href") orelse return false;
    const text = std.mem.span(href);
    const trimmed = std.mem.trim(u8, text, " \t\n\r\x0C");
    if (trimmed.len == 0 or trimmed.len > link_most) return false;
    @memcpy(own.link[0..trimmed.len], trimmed);
    own.link[trimmed.len] = 0;
    return true;
}

/// What `textOn` is handed on its stack: the text from one place to
/// another, measured for a null buffer.
const TextJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    from: *const html.Place,
    to: *const html.Place,
    buffer: ?[*]u8 = null,
    size: usize = 0,
    length: usize = 0,
};

fn textOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *TextJob = @ptrCast(@alignCast(arg.?));
    job.length = job.hb.PageText(job.page, job.from, job.to, job.buffer, job.size);
    return 0;
}

/// `DTM_COPY`: the text marked put on the clipboard - what is marked in
/// the field with the focus, where something is (since 2.16), else the
/// page's, as the page reads. The page's text is walked on a stack of
/// its own, as deep as the page is, which the caller's may not be.
fn copy(base: *Base, own: *Data) bool {
    const sys = base.sys_base;
    const ip: *IFFParseBase = @ptrCast(base.opened[opened_iffparse] orelse return false);
    sys.ObtainSemaphoreShared(&own.lock);
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    if (own.field_clip) {
        if (markedInField(sys, htmlOf(base), page)) |text| {
            defer sys.FreeVec(text.ptr);
            return iffparse.clip.writeText(ip, text);
        }
    }
    if (!own.marked) return false;
    var job = TextJob{ .hb = htmlOf(base), .page = page, .from = &own.press, .to = &own.now };
    if (sys.NewStackRun(&textOn, &job, layout_stack) != 0 or job.length == 0) return false;
    const length = job.length;
    const memory: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return false);
    defer sys.FreeVec(memory);
    job.buffer = memory;
    job.size = length + 1;
    if (sys.NewStackRun(&textOn, &job, layout_stack) != 0) return false;
    return iffparse.clip.writeText(ip, memory[0..@min(job.length, length)]);
}

// --- gone to ------------------------------------------------------------------

/// What `targetOn` is handed on its stack: the target given, which lays
/// the page out again.
const TargetJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    node: *const html.Node,
    set: u32,
};

fn targetOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *TargetJob = @ptrCast(@alignCast(arg.?));
    var damage: graphics.Rect = .{};
    return @intFromBool(job.hb.SetNodeState(job.page, job.node, html.HTMLSTATE_TARGET, job.set, &damage));
}

/// The element a place's name names, as the HTML standard finds a
/// page's indicated part: the first whose `id` it is, else the first
/// `<a>` whose `name` it is.
fn indicated(hb: *HTMLBase, document: *html.Document, name: [*:0]const u8) ?*const html.Node {
    if (hb.FindHTMLElement(document, name)) |found| return found;
    const wanted = std.mem.span(name);
    var at: ?*const html.Node = document.node.first;
    while (at) |n| {
        if (n.kind == html.HTML_ELEMENT and n.space == html.HTMLNS_HTML and n.tag == @intFromEnum(html.Tag.a)) {
            if (hb.GetHTMLAttribute(n, "name")) |value| {
                if (std.mem.eql(u8, std.mem.span(value), wanted)) return n;
            }
        }
        // The next in the order of the page.
        if (n.first) |child| {
            at = child;
            continue;
        }
        var up: ?*const html.Node = n;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u.next) |next| {
                at = next;
                break;
            }
        }
    }
    return null;
}

/// A place's name as an address writes it - `%20` for a space - read
/// back, into `into`; null where it has nothing to read back or is too
/// long.
fn decoded(name: [*:0]const u8, into: []u8) ?[*:0]const u8 {
    const text = std.mem.span(name);
    if (std.mem.indexOfScalar(u8, text, '%') == null) return null;
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) {
        if (n + 1 >= into.len) return null;
        if (text[i] == '%' and i + 2 < text.len) {
            const hi = std.fmt.charToDigit(text[i + 1], 16) catch null;
            const lo = std.fmt.charToDigit(text[i + 2], 16) catch null;
            if (hi != null and lo != null) {
                into[n] = hi.? * 16 + lo.?;
                n += 1;
                i += 3;
                continue;
            }
        }
        into[n] = text[i];
        n += 1;
        i += 1;
    }
    into[n] = 0;
    return @ptrCast(into.ptr);
}

/// What `fragmentOn` is handed on its stack: the text directives to
/// mark - null to mark none -, and the element to show.
const FragmentJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    directives: ?[*:0]const u8,
    node: ?*const html.Node,
    found: u32 = 0,
    box: graphics.Rect = .{},
    reveal: html.ScrollTo = .{},
    revealed: bool = false,
};

fn fragmentOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *FragmentJob = @ptrCast(@alignCast(arg.?));
    var damage: graphics.Rect = .{};
    job.found = job.hb.TargetText(job.page, job.directives, &job.box, &damage);
    if (job.node) |n| job.revealed = job.hb.RevealNode(job.page, n, &job.reveal);
    return 0;
}

/// `DTM_GOTO`: the view scrolled to the element the message names, made
/// the page's target, as the object's own update - so that it is drawn,
/// where it has a window - and its target told the new top, so that its
/// bars follow. An empty name goes to the top and leaves no target.
///
/// Since 2.1, with html.library 1.6: the element is shown as its
/// `scroll-margin`, its boxes' `scroll-padding` and the snap put it
/// (`RevealNode`); text directives after `:~:` mark the text they name
/// `::target-text` (`TargetText`) - a name without them takes the marks
/// away -, and the first found is shown in the middle of the view where
/// no element is named. A text not found leaves the view where it is.
fn goTo(base: *Base, cl: *Class, o: *Object, msg: *dtc.DtGoto) usize {
    const sys = base.sys_base;
    const hb = htmlOf(base);
    const own = classes.instData(Data, cl, o);
    const name = msg.node_name orelse return 0;
    const whole = std.mem.span(name);
    const split: ?usize = if (own.forms) std.mem.indexOf(u8, whole, ":~:") else null;
    const element = whole[0 .. split orelse whole.len];
    const directives: ?[*:0]const u8 = if (split) |at| name + at + 3 else null;
    var top: i32 = 0;
    var left: i32 = 0;
    {
        sys.ObtainSemaphore(&own.lock);
        defer sys.ReleaseSemaphore(&own.lock);
        const document = own.document orelse return 0;
        const page = own.page orelse return 0;
        var node: ?*const html.Node = null;
        if (element.len != 0) {
            var named: [256]u8 = undefined;
            if (element.len >= named.len) return 0;
            @memcpy(named[0..element.len], element);
            named[element.len] = 0;
            const plain: [*:0]const u8 = @ptrCast(&named);
            node = indicated(hb, document, plain);
            if (node == null) {
                var room: [256]u8 = undefined;
                if (decoded(plain, &room)) |read| node = indicated(hb, document, read);
            }
            if (node == null and directives == null) return 0;
        }
        // The target given - or the last one taken away -, which lays
        // the page out again.
        const changes: ?*const html.Node = if (node) |n| (if (n != own.target) n else null) else own.target;
        if (changes) |t| {
            var job = TargetJob{ .hb = hb, .page = page, .node = t, .set = if (node != null) html.HTMLSTATE_TARGET else 0 };
            _ = sys.NewStackRun(&targetOn, &job, layout_stack);
            own.painted +%= 1;
            own.target = node;
            measure(hb, own, page);
        }
        if (own.forms) {
            var job = FragmentJob{ .hb = hb, .page = page, .directives = directives, .node = node };
            _ = sys.NewStackRun(&fragmentOn, &job, layout_stack);
            own.painted +%= 1;
            if (node != null) {
                if (!job.revealed) return 0;
                top = job.reveal.y;
                left = job.reveal.x;
            } else if (directives != null) {
                // Text not found: the marks gone, the view where it is.
                if (job.found == 0) {
                    top = askSuper(base, cl, o, dtc.DTA_TopVert);
                    left = askSuper(base, cl, o, dtc.DTA_TopHoriz);
                } else {
                    const seen = askSuper(base, cl, o, dtc.DTA_VisibleVert);
                    top = job.box.min_y - @divTrunc(seen - (job.box.max_y - job.box.min_y), 2);
                    left = askSuper(base, cl, o, dtc.DTA_TopHoriz);
                }
            }
        } else if (node) |n| {
            var box: graphics.Rect = .{};
            if (!hb.NodeBox(page, n, &box)) return 0;
            top = box.min_y;
        }
    }
    viewTo(base, cl, o, msg.gadget_info, left, top);
    return 1;
}

// --- the dispatcher -----------------------------------------------------------

fn getAttr(own: *Data, attr: utility.Tag, storage: *usize) bool {
    storage.* = switch (attr) {
        dtc.DTA_Link => @intFromPtr(&own.link),
        dtc.DTA_LinkMethod => @intFromPtr(&own.method),
        dtc.DTA_LinkBody => @intFromPtr(own.body),
        dtc.DTA_LinkBodyLength => own.body_length,
        dtc.DTA_LinkType => @intFromPtr(&own.link_type),
        hdc.HDTA_Document => @intFromPtr(own.document),
        hdc.HDTA_Page => @intFromPtr(own.page),
        hdc.HTMLDTA_Title => @intFromPtr(own.tip),
        else => return false,
    };
    return true;
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const base = gadgets.baseOf(cl);
    const ib = base.intuition_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = ib.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const obj: *Object = @ptrFromInt(made);
            const own = classes.instData(Data, cl, obj);
            own.* = .{};
            base.sys_base.InitSemaphore(&own.lock);
            base.sys_base.InitSemaphore(&own.shown_lock);
            base.sys_base.InitSemaphore(&own.work.lock);
            const dl: *DosBase = @ptrCast(base.opened[opened_dos].?);
            const set: *const classusr.OpSet = @ptrCast(@alignCast(msg));
            const failure = make(base, cl, obj, dl, set.attr_list);
            if (failure != 0) {
                _ = dl.SetIoErr(failure);
                ib.DisposeObject(obj);
                return 0;
            }
            return made;
        },
        classusr.OM_DISPOSE => {
            dispose(base, classes.instData(Data, cl, o orelse return 0));
            return ib.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            if (getAttr(classes.instData(Data, cl, o.?), get.attr_id, get.storage)) return 1;
            return ib.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_SET => {
            // The user's settings changed (since 2.23): the layout
            // process asked to read them again, at once where the object
            // was set in its window.
            const set: *const classusr.OpSet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const changed = pageTag(set.attr_list, hdc.HTMLDTA_PrefsChanged);
            if (own.prefs and changed.tag == hdc.HTMLDTA_PrefsChanged and changed.data != 0) {
                @atomicStore(bool, &own.prefs_asked, true, .release);
                kick(base, o.?, set.gadget_info);
            }
            return ib.SendSuperMessage(cl, o, msg);
        },
        dtc.DTM_GOTO => return goTo(base, cl, o.?, @ptrCast(@alignCast(msg))),
        gc.GM_RENDER => {
            draw(base, cl, o.?, @ptrCast(@alignCast(msg)));
            return 0;
        },
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        gc.GM_WHEEL => {
            if (wheel(base, cl, o.?, @ptrCast(@alignCast(msg)))) return gc.GMWR_TAKEN;
            return ib.SendSuperMessage(cl, o, msg);
        },
        gc.GM_GOACTIVE => return goActive(base, cl, o.?, @ptrCast(@alignCast(msg))),
        gc.GM_GOINACTIVE => {
            // Taken away - another window active, a press elsewhere: what
            // was pressed is pressed no more.
            const own = classes.instData(Data, cl, o.?);
            const gone: *gc.GpGoInactive = @ptrCast(@alignCast(msg));
            if (own.mode == .pressing and own.work.active != null) askActive(base, o.?, own, null, gone.gadget_info);
            if (gone.gadget_info) |gi| {
                if (own.held != null) letGo(base, o.?, own, gi);
            }
            own.mode = .none;
            own.held = null;
            return ib.SendSuperMessage(cl, o, msg);
        },
        gc.GM_HOVER => return hover(base, cl, o.?, @ptrCast(@alignCast(msg))),
        gc.GM_HANDLEINPUT => return handleInput(base, cl, o.?, @ptrCast(@alignCast(msg))),
        dtc.DTM_PROCLAYOUT, dtc.DTM_ASYNCLAYOUT => {
            const lay: *gc.GpLayout = @ptrCast(@alignCast(msg));
            const info = lay.gadget_info orelse return 0;
            layOutFor(base, cl, o.?, info);
            return 1;
        },
        dtc.DTM_FRAMEBOX => {
            const frame: *dtc.DtFrameBox = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            frame.frame_info.* = frame.contents_info.*;
            frame.frame_info.width = @intCast(@max(if (own.width > 0) own.width else nominal_width, 0));
            frame.frame_info.height = @intCast(@max(if (own.height > 0) own.height else nominal_height, 0));
            frame.frame_info.flags = dtc.FIF_SCROLLABLE;
            return 1;
        },
        dtc.DTM_CLEARSELECTED => {
            const own = classes.instData(Data, cl, o.?);
            if (own.marked) _ = markTo(base, own, null);
            return 1;
        },
        dtc.DTM_COPY => return @intFromBool(copy(base, classes.instData(Data, cl, o.?))),
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}
