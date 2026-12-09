# regexp.library

regexp.library's functions: regular expressions in ECMAScript's syntax,
compiled once and matched against UTF-8 text by any task (sdk.regexp).
Open it with OpenLibrary("regexp.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [CompileRegExp](#compileregexp) - Compiles a regular expression.
- [CountRegExpGroups](#countregexpgroups) - Tells how many groups a pattern has, the whole match counted.
- [EscapeRegExp](#escaperegexp) - Makes a text into a pattern that matches that text alone.
- [Fault](#fault) - Puts what a regexp.library error means into a buffer, in the user's language.
- [FindRegExpGroup](#findregexpgroup) - Finds the group a name names.
- [FreeRegExp](#freeregexp) - Gives a compiled pattern back.
- [GetRegExpGroupName](#getregexpgroupname) - Gives a group's name.
- [MatchRegExp](#matchregexp) - Finds a pattern's first match in a text.
- [ReplaceRegExp](#replaceregexp) - Makes a new text with a pattern's first match, or every match, replaced.
- [SubstituteRegExp](#substituteregexp) - Writes out the replacement of one match.

## CompileRegExp

Compiles a regular expression.

**SYNOPSIS**

```zig
fn CompileRegExp(base: *RegExpBase, pattern: [*]const u8, length: usize, flags: u32, report: ?*regexp.Error) ?*regexp.RegExp
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `pattern`: the pattern, UTF-8, in ECMAScript's syntax, without the
  slashes around it; it needs no NUL at its end.
- `length`: its length in bytes.
- `flags`: `REGEXPF_IGNORECASE`, `REGEXPF_MULTILINE`,
  `REGEXPF_DOTALL`, `REGEXPF_UNICODE`, `REGEXPF_UNICODESETS`,
  `REGEXPF_STICKY`, or none.
- `report`: filled in with why and where compiling stopped, or with
  `REGEXPERR_OK`; null when that is not wanted.

**RESULT**

The compiled pattern; null when it is not one or there was no memory,
`report` saying which (`REGEXPERR_*`) and the byte of the pattern
where.

**BEHAVIOR**

The syntax is ECMAScript's, with its annex B where neither
`REGEXPF_UNICODE` nor `REGEXPF_UNICODESETS` is given: a `{` or `]` that
starts nothing is itself, `\8` is `8`, `\1` past the groups an octal
escape, and an escape of a letter that has no meaning the letter. With
either, those are errors, `\u{...}` and `\p{...}` are read, and an
escaped surrogate pair is one character. `REGEXPF_UNICODESETS` adds
classes inside classes, `&&` and `--` between them, `\q{...}` and the
properties of strings. A character above U+FFFF is one character with
or without them.

`(?i:...)`, `(?-i:...)` and the like set `i`, `m` and `s` for their
inside. A group may be named once in each alternative. A pattern has
at most 255 groups, the whole match counted.

**CONTEXT**

- Waits: no.
- Interrupts: no - it allocates.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The pattern stays the caller's and may go once the call answers. The
compiled pattern is the caller's, given back with `FreeRegExp`; it is
only read after this, so any number of tasks may match with it at
once.

**NOTES**

The parser goes down a level of the stack for each group or class
inside another, and stops with `REGEXPERR_NESTING` before it would
take the last 8 KiB of the task's stack.

`\p{...}` needs the sets of unicode.library, which only the 64-bit
machines' ROMs have: elsewhere it is `REGEXPERR_PROPERTY`.

**BUGS**

A group name used in two alternatives is taken as used twice where
both can match only when the second follows the first in the same
alternative: `(?:(?<a>x)|y)(?<a>z)` compiles.

**SEE ALSO**

`FreeRegExp`, `CountRegExpGroups`, `GetRegExpGroupName`, `Fault`

**EXAMPLES**

```zig
const pattern = "(?<year>\\d{4})-(?<month>\\d{2})";
var report = regexp.Error{};
const re = rb.CompileRegExp(pattern.ptr, pattern.len, regexp.REGEXPF_UNICODE, &report) orelse {
    // report.code and report.offset say why and where
    return;
};
defer rb.FreeRegExp(re);
```

## CountRegExpGroups

Tells how many groups a pattern has, the whole match counted.

**SYNOPSIS**

```zig
fn CountRegExpGroups(base: *RegExpBase, re: *const regexp.RegExp) u32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `re`: a compiled pattern.

**RESULT**

The groups, 1 to 255: the whole match, group 0, and each `(...)` and
`(?<name>...)` of the pattern, numbered by their `(` from the left.

**BEHAVIOR**

Read from the pattern's header.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the pattern only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

It is the number of `Capture`s a match fills in.

**BUGS**

None known.

**SEE ALSO**

`GetRegExpGroupName`, `CompileRegExp`

**EXAMPLES**

```zig
const groups = rb.CountRegExpGroups(re); // 3 for "(a)(?<b>b)"
```

## EscapeRegExp

Makes a text into a pattern that matches that text alone.

**SYNOPSIS**

```zig
fn EscapeRegExp(base: *RegExpBase, text: [*]const u8, length: usize, into: ?[*]u8, size: usize) usize
```

**SINCE**

1.2. LVO -56.

**INPUTS**

- `text`, `length`: the text, UTF-8; it needs no NUL at its end.
- `into`: where the pattern goes; null to ask only its length.
- `size`: the room at `into` in bytes, the NUL included.

**RESULT**

The length in bytes the whole pattern takes, the NUL not counted. It
fitted where that is below `size`.

**BEHAVIOR**

The text is escaped as ECMAScript's `RegExp.escape` escapes it, so
that the pattern matches it with any flags, and also put inside a
larger pattern - after `\1`, in a class of `REGEXPF_UNICODESETS`:

- `^ $ \ . * + ? ( ) [ ] { } |` and `/` get a `\` before them.
- Tab, line feed, line tabulation, form feed and carriage return are
  written `\t \n \v \f \r`.
- `, - = < > # & ! % : ; @ ~ ' "` and the backtick, the other white
  space and line terminators, and a byte that starts no whole UTF-8
  sequence are written by their number: `\x2c` up to U+00FF,
  `　` above it, `\udcff` for the byte 0xFF.
- A digit or a letter of ASCII first in the text is written by its
  number too: `\x31` for `1`.
- Everything else is copied as it is.

As much as fits in `size - 1` bytes is written into `into`, cut
before a character rather than inside it, and a NUL after it.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it allocates nothing.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything is the caller's; nothing is kept.

**NOTES**

A text a user typed to be found as it is - a search that is not for a
pattern - goes through this call before `CompileRegExp`.

**BUGS**

None known.

**SEE ALSO**

`CompileRegExp`, `ReplaceRegExp`

**EXAMPLES**

```zig
// "1+1=2" becomes "\x31\+1\x3d2"
var pattern: [256]u8 = undefined;
const len = rb.EscapeRegExp(word.ptr, word.len, &pattern, pattern.len);
if (len >= pattern.len) return; // too long for the room
const re = rb.CompileRegExp(&pattern, len, regexp.REGEXPF_IGNORECASE, null);
```

## Fault

Puts what a regexp.library error means into a buffer, in the user's language.

**SYNOPSIS**

```zig
fn Fault(base: *RegExpBase, code: i32, header: ?[*:0]const u8, buffer: [*]u8, length: u32) i32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `code`: a REGEXPERR_*, as `CompileRegExp` put it into its report;
  negative as a match answers it is taken the same.
- `header`: put before the words with ": " after it, such as the
  program's name; null for none.
- `buffer`: where the words go.
- `length`: the buffer's size in bytes, the NUL included.

**RESULT**

The length of what was put into the buffer, the NUL not counted. 0
for REGEXPERR_OK or a `length` of 0.

**BEHAVIOR**

The words are a clause without its full stop, in lower case:
`a quantifier with nothing to repeat`, or `Search: a quantifier with
nothing to repeat` with a header. A code that is no REGEXPERR_* gives
`the pattern failed (<code>)`. The whole is cut to `length - 1` bytes,
before a character rather than inside it, and ended with a NUL.

The words are those of `sys/regexp.catalog` in the language the
locale prefers, where locale.library and a catalog are there, and
English otherwise.

**CONTEXT**

- Waits: yes, while locale.library and the catalog are opened.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: yes - the catalog is a file.

**OWNERSHIP**

The buffer is the caller's. Nothing is kept.

**NOTES**

Where in the pattern compiling stopped is the report's `offset`; the
words do not say it.

**BUGS**

None known.

**SEE ALSO**

`CompileRegExp`, dos.library `Fault`

**EXAMPLES**

```zig
var report = regexp.Error{};
const re = rb.CompileRegExp(pattern, len, 0, &report) orelse {
    var why: [128]u8 = undefined;
    _ = rb.Fault(report.code, "Search", &why, why.len);
    _ = dos.Printf(dl, "%s at byte %lu\n", .{ @as([*:0]const u8, @ptrCast(&why)), @as(u64, report.offset) });
    return dos.RETURN_ERROR;
};
```

## FindRegExpGroup

Finds the group a name names.

**SYNOPSIS**

```zig
fn FindRegExpGroup(base: *RegExpBase, re: *const regexp.RegExp, name: [*:0]const u8, captures: ?[*]const regexp.Capture) i32
```

**SINCE**

1.1. LVO -44.

**INPUTS**

- `re`: a compiled pattern.
- `name`: the group's name, UTF-8, as `(?<name>...)` gave it.
- `captures`: a match's groups, as `MatchRegExp` filled them in; null
  for none.

**RESULT**

The group's index, from 1; -1 when no group has the name.

**BEHAVIOR**

Groups in different alternatives may share a name, and at most one
of them takes part in a match. With `captures` the call answers the
one that took part; without, or where none did, the first group so
called.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the pattern only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is kept.

**NOTES**

The names are compared byte for byte.

**BUGS**

None known.

**SEE ALSO**

`GetRegExpGroupName`, `MatchRegExp`, `CountRegExpGroups`

**EXAMPLES**

```zig
if (rb.MatchRegExp(re, text.ptr, text.len, 0, &groups, 0) == 1) {
    const year = rb.FindRegExpGroup(re, "year", &groups);
    if (year > 0 and groups[@intCast(year)].start != regexp.REGEXP_UNSET) {
        const digits = text[groups[@intCast(year)].start..groups[@intCast(year)].end];
        _ = digits;
    }
}
```

## FreeRegExp

Gives a compiled pattern back.

**SYNOPSIS**

```zig
fn FreeRegExp(base: *RegExpBase, re: ?*regexp.RegExp) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `re`: what `CompileRegExp` made, or null.

**RESULT**

None.

**BEHAVIOR**

The pattern's block goes back to exec. Null does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The pattern is gone: no match may be running with it, nor start.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CompileRegExp`

**EXAMPLES**

```zig
const re = rb.CompileRegExp(pattern.ptr, pattern.len, 0, null) orelse return;
defer rb.FreeRegExp(re);
```

## GetRegExpGroupName

Gives a group's name.

**SYNOPSIS**

```zig
fn GetRegExpGroupName(base: *RegExpBase, re: *const regexp.RegExp, index: u32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `re`: a compiled pattern.
- `index`: the group, from 1; 0 is the whole match.

**RESULT**

The name, UTF-8 with a NUL after it, as `(?<name>...)` gave it, its
`\u` escapes undone; null for a group without a name, for the whole
match, and past the last group.

**BEHAVIOR**

The names follow the pattern's program, in the order of the groups.
Two groups may have one name where they are in different
alternatives.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it reads the pattern only.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The name is the pattern's, there until `FreeRegExp`.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CountRegExpGroups`, `CompileRegExp`

**EXAMPLES**

```zig
var index: u32 = 1;
while (index < rb.CountRegExpGroups(re)) : (index += 1) {
    if (rb.GetRegExpGroupName(re, index)) |name| _ = dos.Printf(dl, "%lu: %s\n", .{ @as(u64, index), name });
}
```

## MatchRegExp

Finds a pattern's first match in a text.

**SYNOPSIS**

```zig
fn MatchRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, start: usize, captures: ?[*]regexp.Capture, flags: u32) i32
```

**SINCE**

1.1. LVO -40.

**INPUTS**

- `re`: a pattern `CompileRegExp` made.
- `text`: the text, UTF-8; it needs no NUL at its end.
- `length`: its length in bytes.
- `start`: the byte the match may begin at, from 0 to `length`.
- `captures`: one `Capture` for each of the pattern's groups
  (`CountRegExpGroups`), the whole match first; null when only
  whether it matches is wanted.
- `flags`: `REGEXPMF_LATIN1`, or 0.

**RESULT**

1 when the pattern matched, `captures` holding where each group did:
its first byte and the byte after its last, both `REGEXP_UNSET` for a
group that took no part. 0 when it did not; `-REGEXPERR_NOMEM` when
the backtracking ran out of memory, `-REGEXPERR_BREAK` when the task
was sent a Ctrl-C. `captures` is changed only for a 1.

**BEHAVIOR**

The match is the first from `start` on, found as ECMAScript finds it:
at each place from `start` the pattern's ways are tried in their
order, and the first way that matches is the match. A pattern
compiled with `REGEXPF_STICKY` matches at `start` alone. A `start`
past `length` matches nothing.

The text is read a character at a time: a UTF-8 sequence is one
character, U+10000 and above too; a byte that starts no whole
sequence is a character of its own, U+DC00 plus its value, which `.`
and a class without it take and `\uDCxx` names. With
`REGEXPMF_LATIN1` each byte is the character of its value instead. A
`start` inside a UTF-8 sequence goes on to the next character, so
that a loop that steps a byte past an empty match never cuts one.

The text before `start` is seen: `^` with `REGEXPF_MULTILINE` after a
line's end, `\b` at a word's start, and a lookbehind read back into
it; `^` without it matches at byte 0 alone.

**CONTEXT**

- Waits: no.
- Interrupts: no - it allocates where the stack outgrows its frame.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

`re` and `text` stay the caller's and are only read: any number of
tasks may match with one pattern at once. `captures` is the caller's.

**NOTES**

Backtracking can take time that grows exponentially with the text for
a pattern such as `(a*)*b`. Every 10000 steps the call looks at the
task's signals: a Ctrl-C ends it with `-REGEXPERR_BREAK` and is left
set, so that the caller's own loop sees it too.

A match may be empty: to find every match, go on from its end, or a
byte after it where it was empty.

**BUGS**

None known.

**SEE ALSO**

`CompileRegExp`, `CountRegExpGroups`, `FindRegExpGroup`

**EXAMPLES**

```zig
var groups: [3]regexp.Capture = undefined; // CountRegExpGroups(re) of them
var start: usize = 0;
while (rb.MatchRegExp(re, text.ptr, text.len, start, &groups, 0) == 1) {
    const found = text[groups[0].start..groups[0].end];
    _ = found;
    start = if (groups[0].end > groups[0].start) groups[0].end else groups[0].end + 1;
    if (start > text.len) break;
}
```

## ReplaceRegExp

Makes a new text with a pattern's first match, or every match, replaced.

**SYNOPSIS**

```zig
fn ReplaceRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, replacement: [*:0]const u8, flags: u32, result_length: ?*usize) ?[*:0]u8
```

**SINCE**

1.2. LVO -52.

**INPUTS**

- `re`: a compiled pattern.
- `text`, `length`: the text, UTF-8; it needs no NUL at its end.
- `replacement`: the template each match is replaced by, its `$`
  forms written out as `SubstituteRegExp` writes them.
- `flags`: `REGEXPRF_ALL` for every match rather than the first;
  `REGEXPMF_LATIN1` for a text of Latin-1.
- `result_length`: where the new text's length goes, the NUL not
  counted; null when it is not wanted.

**RESULT**

The new text, with a NUL after it; the same as the text where
nothing matched. Null where there was no memory, or the task was
sent a Ctrl-C.

**BEHAVIOR**

The matches are found as `MatchRegExp` finds them, the first from
byte 0, each next from the end of the one before - a character on
where that one was empty, so an empty match is not found twice. A
pattern compiled with `REGEXPF_STICKY` matches only where the one
before it ended: its matches stop at the first gap. The text between
the matches is copied as it is.

**CONTEXT**

- Waits: no.
- Interrupts: no - it allocates.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The new text is the caller's, given back with exec's `FreeVec`. The
pattern, the text and the template stay the caller's.

**NOTES**

A Ctrl-C stays set, as `MatchRegExp` leaves it: after a null, a
caller tells it from a lack of memory by its signals.

**BUGS**

None known.

**SEE ALSO**

`SubstituteRegExp`, `MatchRegExp`, `EscapeRegExp`

**EXAMPLES**

```zig
// every run of white space made one space
const re = rb.CompileRegExp("\\s+", 3, 0, null) orelse return;
defer rb.FreeRegExp(re);
const tidy = rb.ReplaceRegExp(re, line.ptr, line.len, " ", regexp.REGEXPRF_ALL, null) orelse return;
defer sys.FreeVec(tidy);
```

## SubstituteRegExp

Writes out the replacement of one match.

**SYNOPSIS**

```zig
fn SubstituteRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, captures: [*]const regexp.Capture, replacement: [*:0]const u8, into: ?[*]u8, size: usize) usize
```

**SINCE**

1.2. LVO -48.

**INPUTS**

- `re`: the pattern that matched.
- `text`, `length`: the text it matched in.
- `captures`: the groups `MatchRegExp` answered for the match.
- `replacement`: the template, UTF-8.
- `into`: where the replacement goes; null to ask only its length.
- `size`: the room at `into` in bytes, the NUL included.

**RESULT**

The length in bytes the whole replacement takes, the NUL not counted.
It fitted where that is below `size`.

**BEHAVIOR**

The template is copied, its `$` forms replaced as ECMAScript's
`String.prototype.replace` replaces them:

- `$$`: a `$`.
- `$&`: the match.
- `` $` ``: the text before the match; `$'` the text after it.
- `$1` to `$99`: the group, empty where it took no part. Two digits
  are read where they name a group, else one and the second digit is
  copied; `$0`, `$00` and a group past the last are copied as they
  are.
- `$<name>`: the group so called - of several, the one that took
  part - empty where none took part or no group has the name. Where
  the pattern names no group, or no `>` follows, `$<` is copied.
- A `$` before anything else is copied.

As much as fits in `size - 1` bytes is written into `into`, cut
before a character rather than inside it, and a NUL after it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything is the caller's; nothing is kept.

**NOTES**

`ReplaceRegExp` replaces the matches of a whole text with this call.
A text made into a template that copies it as it is wants each `$`
doubled.

**BUGS**

None known.

**SEE ALSO**

`ReplaceRegExp`, `MatchRegExp`, `FindRegExpGroup`

**EXAMPLES**

```zig
// "2026-12-09" by (?<y>\d{4})-(?<m>\d\d)-(?<d>\d\d): "09.12.2026"
var line: [64]u8 = undefined;
const len = rb.SubstituteRegExp(re, text.ptr, text.len, &groups, "$<d>.$<m>.$<y>", &line, line.len);
if (len < line.len) _ = dos.PutStr(dl, @ptrCast(&line));
```
