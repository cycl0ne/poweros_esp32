// SPDX-License-Identifier: MIT
//! html.datatype's own attributes, beside datatypesclass's (since 2):
//! the page it shows, for a program that wants more of it.
//!
//! html.datatype 2 is an HTML page as a browser shows it: a datatypesclass
//! object whose contents are an html.library document laid out as a
//! page. A program gives it where its bytes came from
//! (`DTA_SourceAddress`) and how to fetch what they name
//! (`DTA_FetchHook`), reads the link a reader pressed (`DTA_Link`) and
//! goes to a part of the page by name (`DTM_GOTO`), as with any class.
//! Since 2.1 the page is used as a browser's is - its fields typed
//! into, its boxes ticked, its forms sent -: a form sent is a link too,
//! a POST's with `DTA_LinkMethod`, `DTA_LinkBody`, `DTA_LinkBodyLength`
//! and `DTA_LinkType` (datatypes.library 1.7), which the program sends;
//! a name for `DTM_GOTO` may carry text directives (`:~:text=`), whose
//! text is marked and gone to; the pointer over the page is the one its
//! `cursor` asks for (intuition 1.124).
//! Since 2.22 html.library 1.65's tags for a film's controls -
//! `HPA_PictureInPicture`, `HPA_Download`, `HPA_CaptionSettings` -
//! given to `NewDTObject` among the object's are passed on to its page:
//! the program shows a film in its own window, saves one, opens its
//! settings of captions; the hooks must last as long as the object.
//! Since 2.23 a program tells the object the user's settings changed -
//! it got `IDCMP_NEWPREFS` - by setting `HTMLDTA_PrefsChanged`: a page
//! that plays films reads the settings of captions again and shows its
//! captions in them at once.
//! Since 2.25 html.library 1.75's `HPA_Refresh` given among the object's
//! tags is passed on to its page as well: the program is told of the
//! page's `<meta http-equiv="refresh">` and goes where it says.
//! One that wants more reads the document and the page and goes on with
//! html.library's calls - its query, its text, its boxes - between
//! `DTA_Busy`'s ends, not while the page is laid out.
//!
//! The ESP32s' disks have html.datatype 1.4, which draws a page as text
//! as a text.datatype subclass, and answers neither.

const dtc = @import("datatypesclass.zig");

/// The class library, and the class it holds.
pub const HTML_LIBRARY = "datatypes/html.datatype";
pub const HTMLDTCLASS = "html.datatype";

pub const HDTA_Dummy = dtc.DTA_Dummy + 1100;
/// The page's document (`*html.Document`). Read only; the object's.
pub const HDTA_Document = HDTA_Dummy + 1;
/// The page made of it (`*html.Page`). Read only; the object's.
pub const HDTA_Page = HDTA_Dummy + 2;
/// The user's settings changed (bool, `OM_SET` - with
/// `SetGadgetAttrsTagList`, so the object is laid out at once): a
/// program sets it as it gets `IDCMP_NEWPREFS`. The page reads the
/// settings of captions again on the layout process (html.library
/// 1.67's `PagePrefsChanged`) and, where they changed, is laid out and
/// drawn again, the captions it shows in their new style, as Chrome
/// shows them at once. Since 2.23; with an html.library before 1.67, or
/// for a page that plays no films, it does nothing.
pub const HTMLDTA_PrefsChanged = HDTA_Dummy + 3;
/// The `title` of what is under the pointer (`?[*:0]const u8`, read only;
/// since 2.25): the nearest element's at or above the node the pointer
/// rests on - its frame's page followed -, null for none or an empty one.
/// Found as the pointer moves (`GM_HOVER`) under the page's lock; when it
/// changes the object tells its `ICA_TARGET` with this attribute
/// (`IDCMPUPDATE`), and the program shows it after a delay, as Chrome
/// shows a tooltip. The object's until the next change.
///
/// As Blink's `HitTestResult::Title`: an HTML element's `title`
/// attribute, an SVG element's first `<title>` child's text - not the
/// root's of an SVG document -, an image map's `<area>`'s and those above
/// it rather than the picture's; the first element that has one decides,
/// so an empty `title` stops the search. One of white space alone is
/// none too, which Chrome shows no tooltip for; a long one is cut at
/// 1,024 UTF-16 units, as Chrome cuts it. A press on the page, or a key
/// typed into it, takes it away - null, told as a change - until the
/// pointer comes to another title, as Chrome hides its tooltip then.
pub const HTMLDTA_Title = HDTA_Dummy + 4;
