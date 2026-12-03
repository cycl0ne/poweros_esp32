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
