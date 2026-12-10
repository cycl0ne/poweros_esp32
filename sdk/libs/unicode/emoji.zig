// SPDX-License-Identifier: MIT
//! How a character stands to the emoji, as unicode.library's
//! `CharEmoji` answers, from emoji-data.txt as it is used with Emoji
//! 18.0.0. Written by tools/foldgen (`foldgen emoji`) from the files
//! scripts/fetch-unicode.sh fetches; never edited by hand.

/// How a character stands to the emoji.
pub const Emoji = enum(u8) {
    /// No emoji.
    none = 0,
    /// An emoji drawn as text - a heart, a digit, which a keycap is
    /// made of - until U+FE0F behind it asks for its picture.
    text = 1,
    /// An emoji drawn as a picture, until U+FE0E behind it asks for
    /// its text form.
    picture = 2,
    /// As `text`, and a skin tone may stand behind it.
    toned_text = 3,
    /// As `picture`, and a skin tone may stand behind it.
    toned_picture = 4,
    /// A skin tone: by itself a picture, behind a character that
    /// takes one a part of that one's.
    tone = 5,
};
