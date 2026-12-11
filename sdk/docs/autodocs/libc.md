# libc.library

libc.library's functions: the C library's calls on what PowerOS has -
memory from a pool of the opener's own, strings, numbers read and
sorted, and streams on dos's files (sdk.libc). Open it with
OpenLibrary("libc.library", 1): each opener gets a base of its own,
with its own errno, heap and streams, which closing gives back. A C
program does not call these itself: the SDK's start opens the library
and its stubs make each call under its C name (sdk/libc). On the
64-bit machines alone. The functions come in the order they were
written.

Generated from the source by `./zig build autodoc`.

## Index

- [abs](#abs) - Answers a number without its sign.
- [atexit](#atexit) - Keeps a function to be called when the program ends through `exit`.
- [atof](#atof) - Reads a number from a string, as a double.
- [atoi](#atoi) - Reads a whole number in base 10 from a string, as an `int`.
- [atol](#atol) - Reads a whole number in base 10 from a string, as a `long`.
- [bsearch](#bsearch) - Finds the item equal to `key` among `count` sorted items, by `compare`.
- [calloc](#calloc) - Takes a cleared block for `count` items from the opener's heap.
- [clearerr](#clearerr) - The stream's end and error marks cleared.
- [div](#div) - Divides two numbers, and answers the quotient and what is left.
- [fclose](#fclose) - A stream written out and closed; 0, or EOF when the last write failed.
- [feof](#feof) - Whether a read came to the stream's end.
- [ferror](#ferror) - Whether a read or a write of the stream failed.
- [fflush](#fflush) - What a stream holds written out; null: every stream of the opener. 0, or EOF with errno.
- [fgetc](#fgetc) - The next byte of a stream, or EOF at its end or on an error.
- [fgets](#fgets) - A line read into `buffer`, at most `size` - 1 bytes, its newline kept; null at the end before any byte.
- [fopen](#fopen) - A file opened as a stream, by a mode of "r", "w" or "a", with "+" and "b"; null, errno saying why.
- [fputc](#fputc) - A byte written; the byte, or EOF on an error.
- [fputs](#fputs) - A string written without its NUL; 0 or above, or EOF on an error.
- [fread](#fread) - Up to `count` items of `size` bytes read; how many whole items were.
- [free](#free) - Gives a block back to the opener's heap.
- [fseek](#fseek) - The place in a stream set, from its start (SEEK_SET), the place it is at (SEEK_CUR) or its end (SEEK_END); 0, or -1 with errno.
- [ftell](#ftell) - The place in a stream, in bytes from its start; -1 with errno when it has none.
- [fwrite](#fwrite) - `count` items of `size` bytes written; how many whole items were.
- [getchar](#getchar) - Reads the next byte of the standard input.
- [getenv](#getenv) - Answers a variable's value, the process's own or ENV:'s.
- [isalnum](#isalnum) - Says whether a character is a letter or a digit of ASCII.
- [isalpha](#isalpha) - Says whether a character is a letter of ASCII.
- [isblank](#isblank) - Says whether a character is a space or a tab.
- [iscntrl](#iscntrl) - Says whether a character is a control character of ASCII.
- [isdigit](#isdigit) - Says whether a character is a decimal digit.
- [isgraph](#isgraph) - Says whether a character is a character that is printed and is not the space.
- [islower](#islower) - Says whether a character is a small letter of ASCII.
- [isprint](#isprint) - Says whether a character is a character that is printed, the space among them.
- [ispunct](#ispunct) - Says whether a character is a printed character that is neither a letter, a digit nor the space.
- [isspace](#isspace) - Says whether a character is white space.
- [isupper](#isupper) - Says whether a character is a capital letter of ASCII.
- [isxdigit](#isxdigit) - Says whether a character is a hexadecimal digit.
- [labs](#labs) - Answers a long number without its sign.
- [ldiv](#ldiv) - Divides two long numbers, and answers the quotient and what is left.
- [libc_arguments](#libc_arguments) - Makes an argument line into `argv`.
- [libc_assertion](#libc_assertion) - Writes a failed assertion to the standard error stream.
- [libc_complain](#libc_complain) - Writes a line of the program's own to the standard error stream.
- [libc_errno](#libc_errno) - Answers the address of the opener's errno.
- [libc_exit_handlers](#libc_exit_handlers) - Calls every function `atexit` was handed, the last first.
- [libc_print_buffer](#libc_print_buffer) - Text made by a printf format into `buffer`, cut to `size` with a NUL, each argument asked of `arguments`; the bytes the whole text has.
- [libc_print_stream](#libc_print_stream) - Text made by a printf format and written to a stream, each argument asked of `arguments`; the bytes written, or below 0 on an error.
- [libc_stream](#libc_stream) - Answers the opener's standard input, output or error stream.
- [malloc](#malloc) - Takes a block of memory from the opener's heap.
- [memchr](#memchr) - Finds the first byte equal to `byte` among `length` bytes.
- [memcmp](#memcmp) - Compares `length` bytes of two blocks as unsigned bytes.
- [perror](#perror) - Writes what errno means to the standard error stream.
- [putchar](#putchar) - Writes a byte to the standard output.
- [puts](#puts) - Writes a string and a newline to the standard output.
- [qsort](#qsort) - Sorts `count` items of `size` bytes in place by `compare`.
- [rand](#rand) - Answers the next number of the opener's sequence, from 0 to RAND_MAX.
- [realloc](#realloc) - Makes a block of the opener's heap `size` bytes long.
- [remove](#remove) - A file deleted; 0, or -1 with errno.
- [rename](#rename) - A file given another name; 0, or -1 with errno.
- [rewind](#rewind) - Sets a stream back to its start.
- [setvbuf](#setvbuf) - How a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with what buffer; 0, or not 0 when it cannot be.
- [srand](#srand) - Begins the opener's sequence of random numbers anew from `seed`.
- [strcat](#strcat) - Adds a string to the end of another.
- [strchr](#strchr) - Finds the first `byte` in a string, its NUL counted.
- [strcmp](#strcmp) - Compares two strings as unsigned bytes.
- [strcpy](#strcpy) - Copies a string with its NUL.
- [strcspn](#strcspn) - Counts the bytes at the start of a string that are none of `set`.
- [strdup](#strdup) - Makes a copy of a string on the opener's heap.
- [strerror](#strerror) - Says what an errno value means, in English.
- [strlen](#strlen) - Counts the bytes a string has before its NUL.
- [strncat](#strncat) - Adds at most `count` bytes of a string to the end of another, and a NUL.
- [strncmp](#strncmp) - Compares at most `count` bytes of two strings as unsigned bytes.
- [strncpy](#strncpy) - Copies at most `count` bytes of a string and fills the rest of `count` with NULs.
- [strnlen](#strnlen) - Counts the bytes a string has before its NUL, up to `most`.
- [strpbrk](#strpbrk) - Finds the first byte of a string that is in `set`.
- [strrchr](#strrchr) - Finds the last `byte` in a string, its NUL counted.
- [strspn](#strspn) - Counts the bytes at the start of a string that are all in `set`.
- [strstr](#strstr) - Finds the first place `part` stands in a string.
- [strtod](#strtod) - Reads a number from a string to the double nearest it.
- [strtof](#strtof) - Reads a number from a string, as a float.
- [strtok](#strtok) - Cuts the next token off a string, the place kept for the opener.
- [strtok_r](#strtok_r) - Cuts the next token off a string at `separators`, the place kept in `state`.
- [strtol](#strtol) - Reads a whole number from a string in base `radix`.
- [strtold](#strtold) - Reads a number from a string, as a long double.
- [strtoul](#strtoul) - Reads an unsigned whole number from a string in base `radix`.
- [strxfrm](#strxfrm) - Makes a string into one that `strcmp` orders as `strcoll` orders the original.
- [tolower](#tolower) - Answers a capital letter of ASCII as its small one.
- [toupper](#toupper) - Answers a small letter of ASCII as its capital one.
- [ungetc](#ungetc) - A byte pushed back to be read next; the byte, or EOF when it cannot be.

## abs

Answers a number without its sign.

**SYNOPSIS**

```zig
fn abs(base: *LibCBase, number: c_int) c_int
```

**SINCE**

1.0. LVO -292.

**INPUTS**

- `number`: the number.

**RESULT**

`number` when it is 0 or above, and its negative when it is below.

**BEHAVIOR**

The lowest number of the type has no counterpart above 0. C leaves
its answer undefined; here it comes back as it went in, and nothing
traps.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its arguments alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`labs`, `div`

## atexit

Keeps a function to be called when the program ends through `exit`.

**SYNOPSIS**

```zig
fn atexit(base: *LibCBase, handler: libc.ExitFn) c_int
```

**SINCE**

1.0. LVO -356.

**INPUTS**

- `handler`: the function.

**RESULT**

0 when it is kept. Not 0 when the opener has 32 kept already
(`sdk.libc.ATEXIT_MAX`), which is what C asks for at least.

**BEHAVIOR**

The function is put behind the ones kept before it;
`libc_exit_handlers` calls them from the last one back. A function
handed over twice is called twice.

**CONTEXT**

- Waits: no.
- Interrupts: no: the list is the opener's, and nothing guards it.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The function has to be there as long as the opener's base: a program
must not hand over one of a library it closes before it ends.

**NOTES**

Closing the library calls none of them: only `exit` does, which is
the SDK's start's and calls `libc_exit_handlers`.

**SEE ALSO**

`libc_exit_handlers`

## atof

Reads a number from a string, as a double.

**SYNOPSIS**

```zig
fn atof(base: *LibCBase, text: [*:0]const u8) f64
```

**SINCE**

1.0. LVO -316.

**INPUTS**

- `text`: the string, as `strtod` reads one.

**RESULT**

The number; 0 when the string holds none.

**BEHAVIOR**

What `strtod(text, null)` reads, correctly rounded, with no word of
where it stopped. errno is set as `strtod` sets it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strtod`, `atoi`, `atol`

## atoi

Reads a whole number in base 10 from a string, as an `int`.

**SYNOPSIS**

```zig
fn atoi(base: *LibCBase, text: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -308.

**INPUTS**

- `text`: the string: white space, a sign or none, digits.

**RESULT**

The number; 0 when the string holds none.

**BEHAVIOR**

What `strtol(text, null, 10)` reads, with no word of where it stopped
or of an error that the answer could tell from a number. A number
that does not fit an `int` is cut to its low 32 bits, where C leaves
the answer undefined; one that does not fit a `long` either sets
errno to ERANGE, as `strtol` does.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strtol`, `atol`, `atof`

## atol

Reads a whole number in base 10 from a string, as a `long`.

**SYNOPSIS**

```zig
fn atol(base: *LibCBase, text: [*:0]const u8) c_long
```

**SINCE**

1.0. LVO -312.

**INPUTS**

- `text`: the string: white space, a sign or none, digits.

**RESULT**

The number; 0 when the string holds none.

**BEHAVIOR**

What `strtol(text, null, 10)` reads, with no word of where it stopped.
A number that does not fit a `long` answers the nearest that does and
sets errno to ERANGE, as `strtol` does. `atoll` is this call under
its name: a `long long` is as wide as a `long` on the 64-bit
machines.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strtol`, `atoi`, `atof`

## bsearch

Finds the item equal to `key` among `count` sorted items, by `compare`.

**SYNOPSIS**

```zig
fn bsearch(base: *LibCBase, key: *const anyopaque, items: ?*const anyopaque, count: usize, size: usize, compare: libc.CompareFn) ?*anyopaque
```

**SINCE**

1.0. LVO -140.

**INPUTS**

- `key`: what is looked for. It need not be an item: `compare` is all
  that looks at it.
- `items`: the first item of the array, sorted in rising order by
  `compare`; null is allowed with a `count` of 0 alone.
- `count`: how many items there are.
- `size`: how many bytes each one has.
- `compare`: called with `key` first and the address of an item
  second, answers below 0, 0 or above as the key stands before, with
  or after that item.

**RESULT**

The address of an item `compare` answers 0 for; null when there is
none, and for a `count` of 0.

**BEHAVIOR**

The array is halved until the item is found or nothing is left:
`compare` is called at most once more than log2 of `count`. Of
several items equal to the key, any one may be the one found, not
the first of them by rule. An array that is not in the order
`compare` gives is searched all the same and may hide an item that
is in it.

**CONTEXT**

- Waits: not in itself; `compare` is the caller's.
- Interrupts: safe in itself; nothing is allocated.
- Locks: none taken; the caller keeps other tasks off the array.
- Process: a Task will do.

**NOTES**

The result is not `const` though the array is, as C has it.

**SEE ALSO**

`qsort`

## calloc

Takes a cleared block for `count` items from the opener's heap.

**SYNOPSIS**

```zig
fn calloc(base: *LibCBase, count: usize, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `count`: how many items.
- `size`: the bytes of one.

**RESULT**

A block of `count` times `size` bytes, every one 0, aligned to 16
bytes. Null, errno ENOMEM, when there is no memory or the product
does not fit a `size_t`.

**CONTEXT**

- Waits: for the pool's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the pool's own.
- Process: a Task will do.

**OWNERSHIP**

As `malloc`'s block.

**SEE ALSO**

`malloc`, `free`

## clearerr

The stream's end and error marks cleared.

**SYNOPSIS**

```zig
fn clearerr(base: *LibCBase, stream: *libc.FILE) void
```

**SINCE**

1.0. LVO -212.

**INPUTS**

- `stream`: the stream.

**BEHAVIOR**

`feof` and `ferror` answer 0 after it. The next read asks the file
again: a console that gave an end of input is read on, and a file
that has grown since gives its new bytes. Nothing else of the stream
changes - not its place, not the bytes pushed back - and what made a
call fail is not mended by it. errno is not touched.

**CONTEXT**

- Waits: no.
- Interrupts: safe, on a stream no other code is using.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`feof`, `ferror`

## div

Divides two numbers, and answers the quotient and what is left.

**SYNOPSIS**

```zig
fn div(base: *LibCBase, numerator: c_int, denominator: c_int) libc.div_t
```

**SINCE**

1.0. LVO -300.

**INPUTS**

- `numerator`: the number divided.
- `denominator`: what it is divided by.

**RESULT**

`quot`, the quotient cut towards zero, and `rem`, what is left:
`quot * denominator + rem` is `numerator`, and `rem` has the
numerator's sign or is 0.

**BEHAVIOR**

C leaves two cases undefined, and a division of the machine's would
trap on them. Here they answer: a `denominator` of 0 gives a `quot`
of 0 and the numerator as `rem`; the lowest number divided by -1,
whose quotient does not fit, gives itself as `quot` and a `rem` of 0.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its arguments alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ldiv`, `abs`

## fclose

A stream written out and closed; 0, or EOF when the last write failed.

**SYNOPSIS**

```zig
fn fclose(base: *LibCBase, stream: ?*libc.FILE) c_int
```

**SINCE**

1.0. LVO -160.

**INPUTS**

- `stream`: a stream of `fopen`, or one of the opener's standard
  three.

**RESULT**

0. EOF with errno EBADF for null, for a standard stream closed
before, and for a stream that is not on the opener's list; EOF with
what dos failed with (ENOSPC for a full disk) when the bytes the
stream held could not be written. The stream is closed all the same.

**BEHAVIOR**

A stream of `fopen` is taken off the opener's list, its file closed
by dos's `Close`, which writes the waiting bytes out first, and its
memory freed. Bytes pushed back and read ahead are dropped.

A standard stream is written out and has no handle from then on, so
that every later call on it fails with EBADF. Its handle is the
process's and stays open; if `setvbuf` changed how it buffers, it
buffers as before again.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do.

**OWNERSHIP**

The stream is not the caller's any more, whatever the answer: a
stream of `fopen` is freed, and its pointer must not be used again.
A buffer the caller gave `setvbuf` is the caller's again.

**NOTES**

A stream closed twice is refused while its memory has not been
handed out again: it is no longer on the list. After that nothing
tells it from a new stream.

**SEE ALSO**

`fopen`, `fflush`

## feof

Whether a read came to the stream's end.

**SYNOPSIS**

```zig
fn feof(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -204.

**INPUTS**

- `stream`: the stream.

**RESULT**

Not 0 when the stream's end mark is set, 0 when it is not.

**BEHAVIOR**

The mark is set by the read that found no more bytes, not by the one
that took the last: a file read to its last byte answers 0 until the
next read. `clearerr`, `fseek` and `ungetc` clear it. While it is
set every read answers the end without asking the file. errno is not
touched.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ferror`, `clearerr`, `fgetc`

## ferror

Whether a read or a write of the stream failed.

**SYNOPSIS**

```zig
fn ferror(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -208.

**INPUTS**

- `stream`: the stream.

**RESULT**

Not 0 when the stream's error mark is set, 0 when it is not.

**BEHAVIOR**

The mark is set by a read or a write that failed - the handler's
refusal, a full disk, a stream used the way it was not opened for,
a stream without a handle - and by an `fflush`, `fseek` or `ftell`
that could not write the waiting bytes out. It stays until
`clearerr` clears it; a call that goes well does not. errno, which
said why at the time, is not touched here.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`feof`, `clearerr`

## fflush

What a stream holds written out; null: every stream of the opener. 0, or EOF with errno.

**SYNOPSIS**

```zig
fn fflush(base: *LibCBase, stream: ?*libc.FILE) c_int
```

**SINCE**

1.0. LVO -164.

**INPUTS**

- `stream`: the stream; null for every stream the opener has, the
  standard three among them.

**RESULT**

0. EOF when the bytes could not be written, the stream's error mark
set and errno saying why (ENOSPC for a full disk); EOF with errno
EBADF for a stream without a handle. With null, EOF when any stream
failed; the others are written out all the same.

**BEHAVIOR**

The bytes dos holds for the stream go to the file's handler (dos's
`Flush`); what could not be written stays in the buffer for the next
try. A stream opened for reading alone is left as it is, and answers
0. On a stream opened for both, what was read ahead is handed back
too: the handler then stands where the stream does, and a read may
follow a write, or a write a read. Bytes pushed back stay.

With null, a standard stream that has no handle is passed over.

**CONTEXT**

- Waits: yes, when there is something to write: for the file's
  handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

The bytes are with the handler after it, which is as far as dos's
`Flush` reaches: whether they are on the disk is the file system's
business.

**SEE ALSO**

`fclose`, `setvbuf`, `fseek`

## fgetc

The next byte of a stream, or EOF at its end or on an error.

**SYNOPSIS**

```zig
fn fgetc(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -176.

**INPUTS**

- `stream`: a stream that may be read.

**RESULT**

The byte, 0 to 255. EOF at the stream's end, its end mark set; EOF
on an error, its error mark set and errno saying why - EBADF for a
stream that may not be read or has no handle, otherwise what dos
failed with. `feof` and `ferror` tell the two apart.

**BEHAVIOR**

The byte pushed back last comes first; then the file's next, through
dos's buffer. A stream whose end mark is set answers EOF without
asking the file again, until `clearerr`, `fseek` or `ungetc` clears
the mark: a console that gave an end of input is read on after
`clearerr`.

**CONTEXT**

- Waits: yes, when the buffer is empty: for the file's handler, and
  at a console for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

Reading a console writes the opener's standard output and error
stream out first, so that what was asked can be seen.

**SEE ALSO**

`ungetc`, `fgets`, `fread`, `feof`, `ferror`

## fgets

A line read into `buffer`, at most `size` - 1 bytes, its newline kept; null at the end before any byte.

**SYNOPSIS**

```zig
fn fgets(base: *LibCBase, buffer: [*]u8, size: c_int, stream: *libc.FILE) ?[*:0]u8
```

**SINCE**

1.0. LVO -180.

**INPUTS**

- `buffer`: where the line goes.
- `size`: how many bytes `buffer` has, the NUL counted.
- `stream`: a stream that may be read.

**RESULT**

`buffer`, holding the bytes read and a NUL after them. Null when the
stream ends before any byte, its end mark set and `buffer` as it
was; null on an error, the error mark set, errno saying why, and
`buffer` holding what came before it; null, nothing touched, for a
`size` of 0 or less.

**BEHAVIOR**

Bytes are read until a newline, which is kept, until `size` - 1 of
them are in the buffer, or until the stream ends. A line longer than
the buffer comes in pieces: the next call reads on where this one
stopped. A line the stream's end cuts short is answered as it is,
with the end mark set. With a `size` of 1 the buffer gets its NUL
and the stream is not read. A NUL in the file is a byte like any
other, and hides what follows it in the buffer from C's strings.

**CONTEXT**

- Waits: yes, when dos's buffer is empty: for the file's handler,
  and at a console for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

Reading a console writes the opener's standard output and error
stream out first, so that what was asked can be seen.

**SEE ALSO**

`fgetc`, `fputs`, `feof`, `ferror`

## fopen

A file opened as a stream, by a mode of "r", "w" or "a", with "+" and "b"; null, errno saying why.

**SYNOPSIS**

```zig
fn fopen(base: *LibCBase, name: [*:0]const u8, mode: [*:0]const u8) ?*libc.FILE
```

**SINCE**

1.0. LVO -156.

**INPUTS**

- `name`: the file, as dos.library names one (`Work:dir/file`); a
  name without a device is in the process's current directory.
- `mode`: "r", "w" or "a", and after it "+", "b", both in either
  order, or neither.

**RESULT**

The stream. Null with errno EINVAL for a mode that is none of these,
ENOMEM when there is no memory for the stream, and otherwise what
dos's `Open` failed with: ENOENT for a file that is not there, EISDIR
for a directory, EBUSY for a file another has for itself, ENODEV for
a device nobody knows.

**BEHAVIOR**

- "r": a file that is there, to be read from its start (dos's
  MODE_OLDFILE).
- "w": a new file, or one that is there emptied, to be written
  (MODE_NEWFILE).
- "a": a file that is there or a new one, to be written at its end:
  every write goes to the end the file has then, wherever the stream
  was moved to (MODE_READWRITE).
- "+" lets the stream be read and written both. "r+" neither makes
  nor empties the file; "a+" reads from the file's start until it is
  moved, and still writes at its end.
- "b" changes nothing: a stream gives and takes the file's bytes as
  they are, a text stream too.

A stream that may not be read refuses every read, and one that may
not be written every write: 0 or EOF, its error mark set, errno
EBADF. The stream is put on the opener's list, so that `fflush(null)`
writes it out and `CloseLibrary` closes it.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do. dos keeps the reason a call failed for a
  process alone, though: from a task that is none errno is EIO,
  whatever went wrong.

**OWNERSHIP**

The stream is the opener's: `fclose` closes its file and frees it,
and what a program leaves open goes when the library is closed, its
bytes written out. One opener's streams are one task's at a time.

**NOTES**

- A file opened by "w" is the stream's alone until it is closed:
  opening it again, by any mode, fails with EBUSY. Files opened by
  "r" and "a" are shared.
- Buffering is dos's: a stream to a console is written out at each
  line's end, any other when its buffer is full, at `fflush` and at
  `fclose`. `setvbuf` changes it.

**BUGS**

- C11's "x" (fail when the file is there) is not known: EINVAL.
- An appending stream looks for the file's end when a write follows
  anything but a write. What another stream adds to the same file
  between two writes of this one is written over.

**SEE ALSO**

`fclose`, `fflush`, `setvbuf`, `libc_stream`

## fputc

A byte written; the byte, or EOF on an error.

**SYNOPSIS**

```zig
fn fputc(base: *LibCBase, byte: c_int, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -184.

**INPUTS**

- `byte`: the byte, of which the low 8 bits are written.
- `stream`: a stream that may be written.

**RESULT**

The byte written, 0 to 255. EOF on an error, the stream's error mark
set and errno saying why: EBADF for a stream that may not be written
or has no handle, otherwise what dos failed with.

**BEHAVIOR**

The byte goes into dos's buffer for the handle, as `fwrite` puts its
bytes there, and to the file when the buffer is full, at a line's
end on a console, at `fflush` and at `fclose`. A stream opened by
"a" writes it at the end its file has then.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`fputs`, `fwrite`, `fgetc`, `fflush`

## fputs

A string written without its NUL; 0 or above, or EOF on an error.

**SYNOPSIS**

```zig
fn fputs(base: *LibCBase, text: [*:0]const u8, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -188.

**INPUTS**

- `text`: the string.
- `stream`: a stream that may be written.

**RESULT**

0. EOF on an error, the stream's error mark set and errno saying
why: EBADF for a stream that may not be written or has no handle,
otherwise what dos failed with.

**BEHAVIOR**

The string's bytes are written as `fwrite` writes them, and nothing
after them: no newline, as C's `puts` adds one. An empty string
writes nothing and answers 0, whatever the stream.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`fputc`, `fwrite`, `fgets`, `fflush`

## fread

Up to `count` items of `size` bytes read; how many whole items were.

**SYNOPSIS**

```zig
fn fread(base: *LibCBase, items: ?*anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
```

**SINCE**

1.0. LVO -168.

**INPUTS**

- `items`: where the bytes go: room for `count` times `size` of
  them. Null reads nothing and answers 0.
- `size`: the bytes of one item.
- `count`: how many items are wanted.
- `stream`: a stream that may be read.

**RESULT**

How many whole items were read: `count`, or fewer at the stream's
end and on an error - `feof` and `ferror` tell which. 0 without
touching the stream when `size` or `count` is 0. 0 with the error
mark set and errno EBADF for a stream that may not be read or has no
handle, EOVERFLOW when `count` times `size` is more than a `size_t`
holds.

**BEHAVIOR**

Bytes pushed back come first, the newest first, then the file's,
through dos's buffer (`FRead`). It reads until it has all the bytes,
the file ends or a read fails: from a console that is line after
line until there are enough. The bytes of an item that came in part
are in `items` and are gone from the stream, without being counted.
A stream whose end mark is set gives what is pushed back and nothing
more until `clearerr` or `fseek` clears the mark.

**CONTEXT**

- Waits: yes: for the file's handler, and at a console for someone
  to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

Reading a console writes the opener's standard output and error
stream out first, so that what was asked can be seen.

**SEE ALSO**

`fwrite`, `fgetc`, `fgets`, `feof`, `ferror`

## free

Gives a block back to the opener's heap.

**SYNOPSIS**

```zig
fn free(base: *LibCBase, block: ?*anyopaque) void
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `block`: a block of `malloc`, `calloc`, `realloc` or `strdup`, of
  this base; null does nothing.

**BEHAVIOR**

The block goes back to the base's pool. A block of another base, one
freed before, or an address `malloc` never answered is not noticed:
the pool is handed whatever stands in front of it.

**CONTEXT**

- Waits: for the pool's lock while another task uses the heap.
- Interrupts: no.
- Locks: the pool's own.
- Process: a Task will do.

**OWNERSHIP**

The block is the heap's again; nothing of it may be used.

**SEE ALSO**

`malloc`, `realloc`

## fseek

The place in a stream set, from its start (SEEK_SET), the place it is at (SEEK_CUR) or its end (SEEK_END); 0, or -1 with errno.

**SYNOPSIS**

```zig
fn fseek(base: *LibCBase, stream: *libc.FILE, offset: c_long, whence: c_int) c_int
```

**SINCE**

1.0. LVO -196.

**INPUTS**

- `stream`: the stream.
- `offset`: how many bytes from the place `whence` names; it may be
  negative.
- `whence`: SEEK_SET for the file's start, SEEK_CUR for the place
  the stream is at, SEEK_END for the file's end.

**RESULT**

0. -1, the stream where it was, with errno:
- EINVAL for another `whence`, and for a place before the file's
  start or past its end;
- EBADF for a stream without a handle;
- ESPIPE for a console, and for a handler that knows no seeking;
- what dos failed with, the stream's error mark set, when the bytes
  waiting to be written could not be.

**BEHAVIOR**

What the stream holds to be written is written out first, and what
was read ahead is handed back; then dos's `Seek` moves the handle.
The end mark is cleared and the bytes pushed back are dropped.
SEEK_CUR counts from where `ftell` says the stream is, the bytes
pushed back taken off.

After it a stream opened for both ways may be read or written,
whichever was done last. A stream opened by "a" still writes at its
file's end, wherever it was moved to: the move is for reading.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**BUGS**

A place past the file's end is refused (EINVAL), where C lets a
stream be moved there and a write fill the gap: dos's `Seek` does
not go past the end.

**SEE ALSO**

`ftell`, `ungetc`, `fflush`

## ftell

The place in a stream, in bytes from its start; -1 with errno when it has none.

**SYNOPSIS**

```zig
fn ftell(base: *LibCBase, stream: *libc.FILE) c_long
```

**SINCE**

1.0. LVO -200.

**INPUTS**

- `stream`: the stream.

**RESULT**

How many bytes lie between the file's start and the byte the stream
reads or writes next. -1 with errno EBADF for a stream without a
handle, ESPIPE for a console and for a handler that knows no
seeking; -1 with what dos failed with, the stream's error mark set,
when the bytes waiting to be written could not be.

**BEHAVIOR**

The place is the handler's, asked by dos's `Seek` with no way to go,
which empties the handle's buffer first: so bytes written and still
waiting are counted, and bytes read ahead are not. Each byte pushed
back takes one off; the answer does not go below 0, which is all
that can be said of a byte pushed back before the file's start. The
stream's marks and the bytes pushed back are as they were.

A stream opened by "a" answers 0 until it is written, then the place
after its last write.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

It costs what a `fflush` costs, and on a stream being read the bytes
read ahead as well, which are read again: a loop that asks after
every byte is slow.

**SEE ALSO**

`fseek`, `ungetc`

## fwrite

`count` items of `size` bytes written; how many whole items were.

**SYNOPSIS**

```zig
fn fwrite(base: *LibCBase, items: ?*const anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
```

**SINCE**

1.0. LVO -172.

**INPUTS**

- `items`: the bytes: `count` times `size` of them. Null writes
  nothing and answers 0.
- `size`: the bytes of one item.
- `count`: how many items there are.
- `stream`: a stream that may be written.

**RESULT**

`count`; fewer on an error alone, the stream's error mark set and
errno saying why (ENOSPC for a full disk). 0 without touching the
stream when `size` or `count` is 0. 0 with the error mark set and
errno EBADF for a stream that may not be written or has no handle,
EOVERFLOW when `count` times `size` is more than a `size_t` holds.

**BEHAVIOR**

The bytes go into dos's buffer for the handle (`FWrite`), and from
there to the file when the buffer is full, at a line's end on a
console, at `fflush` and at `fclose`; as many bytes as the buffer
holds, or more, go straight to the handler. So a write that answers
`count` may still fail later, and `fflush` or `fclose` tells.

A stream opened by "a" writes at the end its file has then. On a
stream opened for both ways, bytes pushed back are dropped and the
write goes where `ftell` says the stream is; what was read ahead is
handed back by dos before it writes.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

- After a write that failed, where the stream stands is not known:
  part of the bytes may be in the file.
- The opener's standard error stream holds nothing back: what is
  written to it is with the handler when the call is back, until
  `setvbuf` says otherwise. If the process has no error output of
  its own, that is its output's handle, and what waited there goes
  out with it.

**SEE ALSO**

`fread`, `fputc`, `fputs`, `fflush`, `ferror`

## getchar

Reads the next byte of the standard input.

**SYNOPSIS**

```zig
fn getchar(base: *LibCBase) c_int
```

**SINCE**

1.0. LVO -344.

**INPUTS**

None.

**RESULT**

The byte, 0 to 255. EOF at the input's end, with the stream's end
mark set, and on an error, with its error mark set and errno saying
why.

**BEHAVIOR**

`fgetc` on the opener's standard input. `getc` is `fgetc` under its
name.

**CONTEXT**

- Waits: yes: for the file's handler, and at a console for a line to
  be typed.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose input it is.

**SEE ALSO**

`fgetc`, `fgets`, `ungetc`

## getenv

Answers a variable's value, the process's own or ENV:'s.

**SYNOPSIS**

```zig
fn getenv(base: *LibCBase, name: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -152.

**INPUTS**

- `name`: the variable's name, as dos has it: capitals and small
  letters are the same variable.

**RESULT**

The value as a string; empty for a variable that is there and holds
nothing. Null when there is no variable of that name. Null, errno
ENOMEM, when there is no memory to keep the value in.

**BEHAVIOR**

The value is asked of dos on every call (`GetVar`): the calling
process's local variable of that name comes first - what the shell's
`Set` makes -, then the file `ENV:name`, which `SetEnv` makes. It is
read as text: it ends at its first newline. The library keeps a copy
for each name asked and answers that. A name asked again gets the
same address when its value fits where the last one was, the bytes
rewritten when the value has changed. A value that has outgrown it
gets a new copy with twice the room or more, and the old one stays
on the heap as it is: asking for one name again and again takes no
more memory than a few times its longest value. A variable that has
gone since answers null, and its copy stays as it was.

**CONTEXT**

- Waits: yes, for a variable in ENV: (the file system's packets);
  and for the pool's lock.
- Interrupts: no.
- Locks: the heap's own for the copy. The list of copies has none:
  two tasks that share a base do not call `getenv` at once.
- Process: a Process, for its local variables; a Task gets ENV:'s
  alone.

**OWNERSHIP**

The text is the base's: read it, and neither write into it nor free
it. It is a string at that address until the library is closed. What
it says may change when the same name is asked again, and by nothing
else: who needs the value as it was keeps a copy (`strdup`).

**NOTES**

Names written in different cases are one variable to dos and
separate copies here. errno is not touched when the variable is
simply not there.

**SEE ALSO**

`strdup`

## isalnum

Says whether a character is a letter or a digit of ASCII.

**SYNOPSIS**

```zig
fn isalnum(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -236.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`A` to `Z`, `a` to `z` and `0` to `9` are. The classes are the "C"
locale's: no byte above 127 is in any, and neither is `EOF` or any
number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isalpha`, `isdigit`

## isalpha

Says whether a character is a letter of ASCII.

**SYNOPSIS**

```zig
fn isalpha(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -240.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`A` to `Z` and `a` to `z` are. The classes are the "C" locale's: no
byte above 127 is in any, and neither is `EOF` or any number that is
no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isupper`, `islower`, `isalnum`

## isblank

Says whether a character is a space or a tab.

**SYNOPSIS**

```zig
fn isblank(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -244.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The space and the horizontal tab: what stands between words in a
line are. The classes are the "C" locale's: no byte above 127 is in
any, and neither is `EOF` or any number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isspace`

## iscntrl

Says whether a character is a control character of ASCII.

**SYNOPSIS**

```zig
fn iscntrl(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -248.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The bytes 0 to 31 and 127 (DEL) are. The classes are the "C"
locale's: no byte above 127 is in any, and neither is `EOF` or any
number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isprint`

## isdigit

Says whether a character is a decimal digit.

**SYNOPSIS**

```zig
fn isdigit(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -252.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`0` to `9` are. The classes are the "C" locale's: no byte above 127
is in any, and neither is `EOF` or any number that is no byte's
value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isxdigit`, `isalnum`

## isgraph

Says whether a character is a character that is printed and is not the space.

**SYNOPSIS**

```zig
fn isgraph(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -256.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The bytes 33 to 126 are. The classes are the "C" locale's: no byte
above 127 is in any, and neither is `EOF` or any number that is no
byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isprint`, `ispunct`

## islower

Says whether a character is a small letter of ASCII.

**SYNOPSIS**

```zig
fn islower(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -260.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`a` to `z` are. The classes are the "C" locale's: no byte above 127
is in any, and neither is `EOF` or any number that is no byte's
value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isupper`, `toupper`

## isprint

Says whether a character is a character that is printed, the space among them.

**SYNOPSIS**

```zig
fn isprint(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -264.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The bytes 32 to 126 are. The classes are the "C" locale's: no byte
above 127 is in any, and neither is `EOF` or any number that is no
byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isgraph`, `iscntrl`

## ispunct

Says whether a character is a printed character that is neither a letter, a digit nor the space.

**SYNOPSIS**

```zig
fn ispunct(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -268.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The bytes 33 to 126 without the letters and the digits are. The
classes are the "C" locale's: no byte above 127 is in any, and
neither is `EOF` or any number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isgraph`, `isalnum`

## isspace

Says whether a character is white space.

**SYNOPSIS**

```zig
fn isspace(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -272.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

The space, the horizontal tab, the line feed, the vertical tab, the
form feed and the carriage return: the bytes 9 to 13 and 32 are. The
classes are the "C" locale's: no byte above 127 is in any, and
neither is `EOF` or any number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isblank`

## isupper

Says whether a character is a capital letter of ASCII.

**SYNOPSIS**

```zig
fn isupper(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -276.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`A` to `Z` are. The classes are the "C" locale's: no byte above 127
is in any, and neither is `EOF` or any number that is no byte's
value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`islower`, `tolower`

## isxdigit

Says whether a character is a hexadecimal digit.

**SYNOPSIS**

```zig
fn isxdigit(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -280.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

1 when it is, 0 when it is not.

**BEHAVIOR**

`0` to `9`, `A` to `F` and `a` to `f` are. The classes are the "C"
locale's: no byte above 127 is in any, and neither is `EOF` or any
number that is no byte's value.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isdigit`

## labs

Answers a long number without its sign.

**SYNOPSIS**

```zig
fn labs(base: *LibCBase, number: c_long) c_long
```

**SINCE**

1.0. LVO -296.

**INPUTS**

- `number`: the number.

**RESULT**

`number` when it is 0 or above, and its negative when it is below.

**BEHAVIOR**

The lowest number of the type has no counterpart above 0. C leaves
its answer undefined; here it comes back as it went in, and nothing
traps.

`long long` and `intmax_t` are as wide as `long` on the 64-bit
machines: `llabs` and `imaxabs` are this call under their names.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its arguments alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`abs`, `ldiv`

## ldiv

Divides two long numbers, and answers the quotient and what is left.

**SYNOPSIS**

```zig
fn ldiv(base: *LibCBase, numerator: c_long, denominator: c_long) libc.ldiv_t
```

**SINCE**

1.0. LVO -304.

**INPUTS**

- `numerator`: the number divided.
- `denominator`: what it is divided by.

**RESULT**

`quot`, the quotient cut towards zero, and `rem`, what is left:
`quot * denominator + rem` is `numerator`, and `rem` has the
numerator's sign or is 0.

**BEHAVIOR**

C leaves two cases undefined, and a division of the machine's would
trap on them. Here they answer: a `denominator` of 0 gives a `quot`
of 0 and the numerator as `rem`; the lowest number divided by -1,
whose quotient does not fit, gives itself as `quot` and a `rem` of 0.
`lldiv` and `imaxdiv` are this call under their names: their numbers
are as wide as a `long` on the 64-bit machines.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its arguments alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`div`, `labs`

## libc_arguments

Makes an argument line into `argv`.

**SYNOPSIS**

```zig
fn libc_arguments(base: *LibCBase, line: [*]const u8, length: usize, count: *c_int) ?[*]?[*:0]u8
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `line`: the argument line as the shell handed it to the program:
  what stood after the command's name.
- `length`: its bytes, a newline at its end among them or not.
- `count`: told how many strings the array holds, the program's name
  counted: C's `argc`.

**RESULT**

The array: the program's name, the arguments in their order, and a
null after the last. Null, errno ENOMEM, when there is no memory.

**BEHAVIOR**

The line is cut at spaces and tabs, and ends at its first newline or
NUL. An argument in double quotes keeps its spaces and loses the
quotes; in it `*"` is a quote, `**` an asterisk, `*n` a newline and
`*e` an escape, as dos's own reader of arguments has them. A quote
that is never closed ends with the line. The first string is the
program's name as dos knows it (`GetProgramName`), empty when it
knows none.

The line is then taken out of the standard input. dos hands a command
its arguments a second time, as what `Input()` has read ahead, where
`ReadArgs` looks for them; a C program has them as `argv` and would
read them again as its first line of input. `DropArgStr` drops what
is left of them there - whether or not the array could be made.

**CONTEXT**

- Waits: no.
- Interrupts: no; it allocates.
- Locks: the heap's.
- Process: a Process, for the program's name and its input; a Task
  gets an empty name.

**OWNERSHIP**

The array and its strings are one block of the opener's heap, which
`free` takes, and which goes with the heap at `CloseLibrary`. The
strings may be written into, as C lets a program write into `argv`.

**NOTES**

The SDK's start calls it once, before `main`.

**SEE ALSO**

`malloc`, dos.library's `DropArgStr`

## libc_assertion

Writes a failed assertion to the standard error stream.

**SYNOPSIS**

```zig
fn libc_assertion(base: *LibCBase, expression: [*:0]const u8, file: [*:0]const u8, line: c_uint, function: ?[*:0]const u8) void
```

**SINCE**

1.0. LVO -368.

**INPUTS**

- `expression`: the expression that was false, as the source has it.
- `file`: the source file's name.
- `line`: the line in it.
- `function`: the function it stands in, or null where the compiler
  says none.

**BEHAVIOR**

One line on the opener's standard error stream:

```
file:line: function: assertion failed: expression
```

without the function's part when there is none. A write that fails
is not reported. The program is not ended here: that is the caller's.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose error output it is.

**NOTES**

For `assert.h`: a failed `assert` calls the SDK's start, which calls
this and ends the program with `EXIT_FAILURE`. Under the C name
`__libc_assertion`.

**SEE ALSO**

`libc_complain`

## libc_complain

Writes a line of the program's own to the standard error stream.

**SYNOPSIS**

```zig
fn libc_complain(base: *LibCBase, text: [*:0]const u8) void
```

**SINCE**

1.0. LVO -364.

**INPUTS**

- `text`: what to say, without a newline.

**BEHAVIOR**

One line on the opener's standard error stream: the program's name
as dos knows it (`GetProgramName`), a colon and a space, where it
knows one; then `text`; then a newline. A write that fails is not
reported, and errno is not touched by anything but such a write.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose name and error output it is.

**NOTES**

For the SDK's start, which says with it why a program ended that did
not end by itself: `abort`, and a `main` that could not be run. Under
the C name `__libc_complain`.

**SEE ALSO**

`libc_assertion`, `perror`

## libc_errno

Answers the address of the opener's errno.

**SYNOPSIS**

```zig
fn libc_errno(base: *LibCBase) *c_int
```

**SINCE**

1.0. LVO -20.

**RESULT**

The address, the same for as long as the base is open.

**BEHAVIOR**

errno is one number for each opener of the library, 0 when the base
is made. The calls of this library set it when they fail and leave it
alone when they do not, as C has it; nothing sets it back to 0. The C
header's `errno` is what this address points at, fetched once by the
SDK's start.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The number is the base's, and goes with it at `CloseLibrary`.

**NOTES**

One errno for an opener, not for each of its tasks: two tasks that
share a base share it.

**SEE ALSO**

`strerror`

## libc_exit_handlers

Calls every function `atexit` was handed, the last first.

**SYNOPSIS**

```zig
fn libc_exit_handlers(base: *LibCBase) void
```

**SINCE**

1.0. LVO -360.

**INPUTS**

None.

**BEHAVIOR**

The functions are called in the opposite order they were handed
over, each one taken off the list before it is called: a second call
finds none left, and so does `exit` called by one of them, which goes
on with the ones still kept. One that a function hands over while it
runs is called too, next.

A function that does not return - it calls `exit` or `longjmp` -
leaves this call with it. Nothing of the library's is held while a
function runs, so that is safe.

**CONTEXT**

- Waits: whatever the functions do.
- Interrupts: no.
- Locks: none.
- Process: the opener's, on the stack the caller is on.

**NOTES**

For the SDK's start: `exit` calls it and then leaves the program.
Under the C name `__libc_exit_handlers`.

**SEE ALSO**

`atexit`

## libc_print_buffer

Text made by a printf format into `buffer`, cut to `size` with a NUL, each argument asked of `arguments`; the bytes the whole text has.

**SYNOPSIS**

```zig
fn libc_print_buffer(base: *LibCBase, buffer: ?[*]u8, size: usize, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.0. LVO -232.

**INPUTS**

- `buffer`: where the text goes; it may be null when `size` is 0,
  and null with any `size` is written nothing.
- `size`: how many bytes `buffer` has, the NUL counted.
- `format`: the format, as C's `printf` reads one.
- `arguments`: where the format's arguments come from: its `next`
  is called once for each, in the format's order, with the kind
  wanted.

**RESULT**

How many bytes the whole text has, the NUL not counted, whether they
fitted or not: a text was cut when the answer is `size` or more. -1
with errno EOVERFLOW for a text longer than INT_MAX bytes; `buffer`
then holds its beginning.

**BEHAVIOR**

C's `vsnprintf`. At most `size` - 1 bytes of the text are written
and a NUL after them, so the buffer holds a string whenever `size`
is not 0; with a `size` of 0 nothing is written, and the answer says
how long a buffer the text wants. The arguments are all asked for,
those of the part cut off too.

A directive is `%`, then flags, a width, a precision, a length and
a conversion, all but the last left out at will:
- flags: `-` the text at the field's left; `+` a sign on a number
  that is not negative too; a space in the sign's place; `#` a `0`
  before an octal number, `0x` before a hexadecimal one that is not
  0, the decimal point always, and `%g`'s zeros kept; `0` the field
  filled with zeros after the sign, unless `-` is there or a whole
  number has a precision.
- width: the fewest bytes the field has, a number or `*`, which
  asks an `int` (ARG_INT): a negative one is `-` and its magnitude.
- precision: `.` and a number, nothing (0) or `*`, a negative one
  of which is none at all: the fewest digits of a whole number, the
  digits after the point for `%e`, `%f` and `%a`, the digits that
  count for `%g`, the most bytes of a string.
- length: `hh` and `h` ask an `int` (ARG_INT, ARG_UINT) and cut it
  to a `char` or a `short`; none asks an `int`; `l`, `ll`, `j`, `z`
  and `t` ask 64 bits (ARG_LONG, ARG_ULONG). A floating-point number
  is asked as ARG_DOUBLE, with `L` as ARG_LONG_DOUBLE.
- conversions: `d` `i` a signed number in decimal; `u` `o` `x` `X`
  an unsigned one in decimal, octal and hexadecimal; `c` a byte
  (ARG_INT); `s` a string (ARG_POINTER), null written `(null)`; `p`
  a pointer (ARG_POINTER) as `0x` and hexadecimal digits, null
  written `(nil)`; `n` stores the bytes so far where its argument
  points (ARG_POINTER), in the type the length names, and writes
  nothing; `f` `F` a number with all its digits before the point;
  `e` `E` one digit, the rest and a power of ten of at least two
  digits; `g` `G` whichever of the two suits the number, its
  trailing zeros left out; `a` `A` the number's bits in hexadecimal
  with a power of two; `%` a percent sign.

Floating-point digits are the number's own: a double's exact decimal
value rounded at the precision, to the nearest and a tie to the even
digit, however large the precision. Infinity is `inf` and a NaN
`nan`, in capitals for the conversions written in capitals, with a
`-` when their sign bit is set.

**CONTEXT**

- Waits: no, unless `arguments.next` does.
- Interrupts: safe as far as `arguments.next` is; errno is the
  opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

- A conversion C does not know is written as it stands, percent
  sign and all, and asks no argument; so is a directive the format
  ends in the middle of.
- It uses under two kilobytes of stack, most of it for a
  floating-point number, and no memory beyond it.

**BUGS**

- `%lc` and `%ls` take a byte and a string of bytes, as `%c` and
  `%s` do: wide characters are not there yet.
- A `long double` is printed from the double it was handed over as,
  and `%La` in a double's shape.

**SEE ALSO**

`libc_print_stream`

## libc_print_stream

Text made by a printf format and written to a stream, each argument asked of `arguments`; the bytes written, or below 0 on an error.

**SYNOPSIS**

```zig
fn libc_print_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.0. LVO -228.

**INPUTS**

- `stream`: a stream that may be written.
- `format`: the format, as C's `printf` reads one; `libc_print_buffer`
  says what a directive may be.
- `arguments`: where the format's arguments come from: its `next`
  is called once for each, in the format's order, with the kind
  wanted.

**RESULT**

How many bytes were written. -1 on an error, the stream's error
mark set and errno saying why: EBADF for a stream that may not be
written or has no handle - no argument is asked for then -,
otherwise what dos failed with. -1 with errno EOVERFLOW for a text
longer than INT_MAX bytes, of which the beginning was written.

**BEHAVIOR**

C's `vfprintf`. The text is what `libc_print_buffer` makes of the
same format and arguments, written as `fwrite` writes: into dos's
buffer for the handle, at the file's end on a stream opened by "a".
It goes there in pieces as it is made, so a write that fails leaves
the beginning of the text in the stream; the rest of the format is
then left unread, and its arguments unasked.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**NOTES**

It uses under two kilobytes of stack, most of it for a
floating-point number, and no memory beyond it.

**BUGS**

Those of `libc_print_buffer`: `%lc` and `%ls` are `%c` and `%s`, and
a `long double` is printed as the double it was handed over as.

**SEE ALSO**

`libc_print_buffer`, `fwrite`, `fflush`

## libc_stream

Answers the opener's standard input, output or error stream.

**SYNOPSIS**

```zig
fn libc_stream(base: *LibCBase, which: c_int) ?*libc.FILE
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `which`: 0 for the standard input, 1 for the standard output, 2 for
  the standard error stream.

**RESULT**

The stream; null for another number.

**BEHAVIOR**

The three streams are made when the library is opened, from the
opening process's `Input()`, `Output()` and `ErrorOutput()` as they
are then; a process without an error output has its output as the
error stream too. The error stream holds nothing back: each write to
it is out before the call returns, until `setvbuf` says otherwise.
The C header's `stdin`, `stdout` and `stderr` are these, fetched once
by the SDK's start. A task that is no process has no such handles:
its three streams are there, and every call on them fails.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The streams are the base's. Their handles are the process's, and are
not closed with the library - written out, and left open.

**SEE ALSO**

`fopen`, `fflush`

## malloc

Takes a block of memory from the opener's heap.

**SYNOPSIS**

```zig
fn malloc(base: *LibCBase, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `size`: how many bytes; 0 gets a block of no bytes, with an address
  of its own.

**RESULT**

The block, aligned to 16 bytes, its content whatever it was. Null,
errno ENOMEM, when there is no memory.

**BEHAVIOR**

The heap is an exec pool the base was opened with: a block comes out
of a puddle of 64 KiB, and one of 16 KiB or more is memory of its own.

**CONTEXT**

- Waits: for the pool's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the pool's own, so two tasks may share a base's heap.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `free` or `realloc` takes it; what is still out
when the library is closed goes with the heap.

**SEE ALSO**

`calloc`, `realloc`, `free`

## memchr

Finds the first byte equal to `byte` among `length` bytes.

**SYNOPSIS**

```zig
fn memchr(base: *LibCBase, block: ?*const anyopaque, byte: c_int, length: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `block`: the bytes to look through; null finds nothing.
- `byte`: the byte looked for: the value made an `unsigned char`, so
  -1 looks for 0xFF and 0x141 for 0x41.
- `length`: how many bytes to look through at most.

**RESULT**

The address of the first such byte; null when none of the `length`
bytes is equal to it, and for a `length` of 0.

**BEHAVIOR**

The bytes are read one after the other from the first, and none after
the one found: `length` may say more than the block holds when the
byte is known to be in it. A NUL is a byte as any other.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

The result is not `const` though the block is, as C has it: writing
through it is the caller's business.

**SEE ALSO**

`strchr`, `memcmp`

## memcmp

Compares `length` bytes of two blocks as unsigned bytes.

**SYNOPSIS**

```zig
fn memcmp(base: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) c_int
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `a`: the first block; null is allowed with a `length` of 0 alone.
- `b`: the second block; null as for `a`.
- `length`: how many bytes of each to compare.

**RESULT**

0 when the `length` bytes are the same, and for a `length` of 0.
Otherwise the first byte that differs decides: below 0 when `a`'s is
the lower, above 0 when it is the higher. The number is the
difference of the two bytes, from -255 to 255.

**BEHAVIOR**

The bytes are compared as numbers from 0 to 255, so 0x80 stands above
0x7F. Nothing ends the comparison but a difference or `length`: a NUL
is a byte as any other.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

How long it takes says where the blocks differ: it is not the
comparison for a password or a key.

**SEE ALSO**

`strcmp`, `strncmp`, `memchr`

## perror

Writes what errno means to the standard error stream.

**SYNOPSIS**

```zig
fn perror(base: *LibCBase, text: ?[*:0]const u8) void
```

**SINCE**

1.0. LVO -352.

**INPUTS**

- `text`: what to say in front - what the program was doing - or
  null.

**BEHAVIOR**

One line on the opener's standard error stream: `text`, a colon and
a space, unless `text` is null or empty; then errno's meaning in the
words `strerror` has for it; then a newline. errno is read before
anything is written, and a write that fails is not reported.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose error output it is.

**SEE ALSO**

`strerror`, `libc_errno`

## putchar

Writes a byte to the standard output.

**SYNOPSIS**

```zig
fn putchar(base: *LibCBase, byte: c_int) c_int
```

**SINCE**

1.0. LVO -340.

**INPUTS**

- `byte`: the byte, as an `int`; its low 8 bits are written.

**RESULT**

The byte written, 0 to 255. EOF on an error, as `fputc` has it.

**BEHAVIOR**

`fputc` on the opener's standard output. `putc` is `fputc` under its
name.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose output it is.

**SEE ALSO**

`fputc`, `puts`

## puts

Writes a string and a newline to the standard output.

**SYNOPSIS**

```zig
fn puts(base: *LibCBase, text: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -336.

**INPUTS**

- `text`: the string.

**RESULT**

0. EOF on an error, the stream's error mark set and errno saying why,
as `fputs` has it.

**BEHAVIOR**

The string's bytes without the NUL, and a newline after them, as
`fputs` and `fputc` write them to the opener's standard output.

**CONTEXT**

- Waits: yes, when the buffer goes out: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Process, whose output it is.

**SEE ALSO**

`fputs`, `putchar`

## qsort

Sorts `count` items of `size` bytes in place by `compare`.

**SYNOPSIS**

```zig
fn qsort(base: *LibCBase, items: ?*anyopaque, count: usize, size: usize, compare: libc.CompareFn) void
```

**SINCE**

1.0. LVO -136.

**INPUTS**

- `items`: the first item of the array; null is allowed with a
  `count` of 0 alone.
- `count`: how many items there are.
- `size`: how many bytes each one has, any number; they stand one
  behind the other with nothing between.
- `compare`: called with the addresses of two items, answers below 0,
  0 or above as the first is to stand before, with or after the
  second.

**BEHAVIOR**

Afterwards the items stand in rising order by `compare`. Items that
compare as equal come out in any order: the sort is not stable.
Fewer than two items, or items of no bytes, are left as they are and
`compare` is not called. Items change places byte for byte, whatever
they are aligned to. `compare` is called about 2 × `count` × log2 of
`count` times at most, on the caller's task, with addresses inside
the array; it may not change the items. A `compare` that contradicts
itself leaves the items in some order, each of them still there:
nothing is read or written outside the array.

**CONTEXT**

- Waits: not in itself; `compare` is the caller's.
- Interrupts: safe in itself; nothing is allocated, and the stack
  used does not grow with `count`.
- Locks: none taken; the caller keeps other tasks off the array.
- Process: a Task will do.

**NOTES**

A heapsort, not a quicksort: C asks for the order, not the method.
It compares more often than a quicksort does on most inputs, and in
exchange has no input it is slow on.

**SEE ALSO**

`bsearch`

## rand

Answers the next number of the opener's sequence, from 0 to RAND_MAX.

**SYNOPSIS**

```zig
fn rand(base: *LibCBase) c_int
```

**SINCE**

1.0. LVO -144.

**RESULT**

A number from 0 to `RAND_MAX`, 2147483647, each as likely as any
other.

**BEHAVIOR**

The numbers follow from the seed alone: the same seed gives the same
numbers, on every machine. A base that was never seeded gives the
sequence of `srand(1)`. The sequence is the base's: another opener's
calls do not touch it. All 31 bits are equally good, the low ones as
the high ones, so `rand() % n` may be used; it favours the low
remainders by `n` in 2^31 at most. The sequence comes round after
2^64 numbers.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated.
- Locks: none. Two tasks that share a base and call at once may be
  handed the same number; the sequence stays a valid one.
- Process: a Task will do.

**NOTES**

Not for secrets: the numbers follow from a seed of 32 bits, and
whoever has seen a few of them can work out the rest. A key or a
token needs another source.

**SEE ALSO**

`srand`

## realloc

Makes a block of the opener's heap `size` bytes long.

**SYNOPSIS**

```zig
fn realloc(base: *LibCBase, block: ?*anyopaque, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `block`: a block of `malloc`, `calloc` or `realloc`; null makes a
  new one, as `malloc` does.
- `size`: how long it is to be; 0 gives the block back.

**RESULT**

The block, where it was or moved, its bytes kept up to the shorter of
the two lengths. Null, errno ENOMEM, when there is no memory: the
block is then as it was, and still the caller's. Null, errno
untouched, for a `size` of 0: the block is freed.

**BEHAVIOR**

A block made shorter stays where it is, and the heap gets nothing
back until it is freed. One made longer moves: a new block, the bytes
copied, the old one freed.

**CONTEXT**

- Waits: for the pool's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the pool's own.
- Process: a Task will do.

**OWNERSHIP**

The block answered is the caller's; the one handed in is not any
more, unless null came back for want of memory.

**SEE ALSO**

`malloc`, `free`

## remove

A file deleted; 0, or -1 with errno.

**SYNOPSIS**

```zig
fn remove(base: *LibCBase, name: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -220.

**INPUTS**

- `name`: the file, as dos.library names one.

**RESULT**

0. -1 with errno from what dos's `DeleteFile` failed with: ENOENT
for a file that is not there, EBUSY for one that is open or locked,
EACCES for one protected from deleting, ENOTEMPTY for a directory
that holds something, EROFS for a disk that cannot be written.

**BEHAVIOR**

dos's `DeleteFile`, which deletes an empty directory as it deletes a
file. A file that a stream has open is not deleted (EBUSY): close
the stream first.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do. dos keeps the reason a call failed for a
  process alone, though: from a task that is none errno is EIO,
  whatever went wrong.

**SEE ALSO**

`rename`, `fclose`

## rename

A file given another name; 0, or -1 with errno.

**SYNOPSIS**

```zig
fn rename(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -224.

**INPUTS**

- `from`: the file or directory, as dos.library names one.
- `to`: the name it is to have, which may be in another directory of
  the same disk.

**RESULT**

0. -1, everything as it was, with errno from what dos's `Rename`
failed with: ENOENT when `from` is not there, EEXIST when `to` is,
EXDEV when the two are on different disks, EBUSY for a file another
has for itself, EROFS for a disk that cannot be written.

**BEHAVIOR**

dos's `Rename`: the file keeps its content and its place on the
disk, and has another name, or stands in another directory.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do. dos keeps the reason a call failed for a
  process alone, though: from a task that is none errno is EIO,
  whatever went wrong.

**NOTES**

A file that has the new name already is not replaced, as POSIX's
`rename` replaces it: the call fails with EEXIST, which C allows.
`remove` it first.

**SEE ALSO**

`remove`

## rewind

Sets a stream back to its start.

**SYNOPSIS**

```zig
fn rewind(base: *LibCBase, stream: *libc.FILE) void
```

**SINCE**

1.0. LVO -348.

**INPUTS**

- `stream`: the stream.

**BEHAVIOR**

`fseek(stream, 0, SEEK_SET)`, and then the stream's end and error
marks cleared, whether the seek worked or not. What was waiting to be
written is written first, and bytes pushed back are forgotten.

There is no answer: a caller that has to know whether the stream is
at its start sets errno to 0 before and reads it after, or calls
`fseek`.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`fseek`, `ftell`, `clearerr`

## setvbuf

How a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with what buffer; 0, or not 0 when it cannot be.

**SYNOPSIS**

```zig
fn setvbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8, mode: c_int, size: usize) c_int
```

**SINCE**

1.0. LVO -216.

**INPUTS**

- `stream`: the stream, before anything was read from it or written
  to it.
- `buffer`: `size` bytes for the stream to buffer in; null to have
  dos allocate them.
- `mode`: _IOFBF to write when the buffer is full, _IOLBF to write
  at each line's end as well, _IONBF to hold nothing back.
- `size`: the buffer's bytes; 0 keeps the size the stream has.

**RESULT**

0. -1 with errno EINVAL for another `mode` and for a `size` past 32
bits, EBADF for a stream without a handle, ENOMEM when dos has no
memory for the buffer, and what dos failed with when the bytes the
old buffer held could not be written.

**BEHAVIOR**

dos's `SetVBuf` on the stream's handle, with BUF_FULL, BUF_LINE or
BUF_NONE. What the handle's buffer held is written out, or handed
back when it was read ahead; a buffer dos had allocated is freed.
With _IONBF, and with a `size` of 0, `buffer` is not used and the
size stays.

A standard stream's handle is the process's, and outlives the
program: its buffer is always dos's own, of `size` bytes, whatever
`buffer` was handed in, and when the stream or the library is closed
the handle buffers in the mode it had before. The standard error
stream, which until then has every write handed on at once, buffers
as the call says after it.

**CONTEXT**

- Waits: yes, when the old buffer held something: for the file's
  handler.
- Interrupts: no; it may allocate.
- Locks: none taken; none may be held around it, since it may wait.
- Process: a Task will do.

**OWNERSHIP**

A `buffer` handed in for a stream of `fopen` is the stream's until
`fclose`, and must live as long: then it is the caller's again, and
never freed by the library.

**NOTES**

- A handle starts line-buffered, which dos has write at a line's end
  on a console alone: to a file _IOLBF buffers as _IOFBF does.
- Called on a stream in use it loses nothing, where C leaves that
  undefined.

**SEE ALSO**

`fflush`, `fopen`

## srand

Begins the opener's sequence of random numbers anew from `seed`.

**SYNOPSIS**

```zig
fn srand(base: *LibCBase, seed: c_uint) void
```

**SINCE**

1.0. LVO -148.

**INPUTS**

- `seed`: where the sequence begins; any number, 0 too.

**BEHAVIOR**

The numbers `rand` answers from here on follow from `seed` alone:
the same seed, the same numbers. A base begins as if seeded with 1.
The seed is the generator's state as it is (`rand`), and no seed is
worse than another.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none; the sequence is the base's, written without one.
- Process: a Task will do.

**NOTES**

A program that wants other numbers on every run seeds with something
that differs between runs, the time for one. A seed has 32 bits: of
the generator's 2^64 states it reaches 2^32.

**SEE ALSO**

`rand`

## strcat

Adds a string to the end of another.

**SYNOPSIS**

```zig
fn strcat(base: *LibCBase, to: [*:0]u8, from: [*:0]const u8) [*:0]u8
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `to`: the string added to, in a buffer with room for both strings
  and one NUL.
- `from`: the string added.

**RESULT**

`to`.

**BEHAVIOR**

`from`'s bytes are written from `to`'s NUL on, its own NUL last. How
much room `to` has is not known here: what does not fit is written
past its end. The two may not overlap. `to`'s end is looked for anew
on every call, so adding many strings one by one costs the square of
what they come to.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads `from` and writes `to`.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strncat`, `strcpy`

## strchr

Finds the first `byte` in a string, its NUL counted.

**SYNOPSIS**

```zig
fn strchr(base: *LibCBase, text: [*:0]const u8, byte: c_int) ?[*:0]u8
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `text`: the string.
- `byte`: the byte looked for: the value made a `char`, its higher
  bits dropped.

**RESULT**

The place of the first such byte in the string: a string itself, the
rest of `text` from there. Null when the string has none. For a
`byte` of 0 the place of the string's NUL, which is always there.

**BEHAVIOR**

One byte is looked for, not a character: of a UTF-8 character of
several bytes it finds a single one of them, and `strstr` finds the
whole. Nothing is read past the NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

The result is not `const` though the string is, as C has it: writing
through it is the caller's business.

**SEE ALSO**

`strrchr`, `strstr`, `strpbrk`, `memchr`

## strcmp

Compares two strings as unsigned bytes.

**SYNOPSIS**

```zig
fn strcmp(base: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `a`: the first string.
- `b`: the second string.

**RESULT**

0 when the strings are the same. Otherwise the first byte that
differs decides: below 0 when `a`'s is the lower, above 0 when it is
the higher. A string that is the start of the other is the lower: its
NUL stands against a byte. The number is the difference of the two
bytes, from -255 to 255.

**BEHAVIOR**

The bytes are compared as numbers from 0 to 255, capitals and all, so
"Z" stands before "a" and every ASCII letter before a byte of a UTF-8
character. That is the order of UTF-8's code points, not a
dictionary's. Nothing is read past the first difference or the NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strncmp`, `memcmp`

## strcpy

Copies a string with its NUL.

**SYNOPSIS**

```zig
fn strcpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8) [*:0]u8
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `to`: where the copy goes: room for the string's bytes and its NUL.
- `from`: the string.

**RESULT**

`to`.

**BEHAVIOR**

The bytes are copied from the first up to and with the NUL. How much
room `to` has is not known here: a string longer than it is written
past its end. The two may not overlap; what a copy within one buffer
leaves is not defined.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads `from` and writes `to`.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strncpy`, `strcat`, `strdup`

## strcspn

Counts the bytes at the start of a string that are none of `set`.

**SYNOPSIS**

```zig
fn strcspn(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) usize
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `text`: the string.
- `set`: the bytes that end the count, as a string in any order; its
  NUL is not one of them.

**RESULT**

How many bytes of `text`, from its first, are none of `set`'s: the
index of the first byte that is one of them, the string's length when
none is - and so for an empty `set`.

**BEHAVIOR**

The set is one of bytes, as in `strspn`. `text[strcspn(text, "\n")] =
0` cuts a line at its newline, and leaves one without a newline as it
was. The time taken is the two lengths added.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strspn`, `strpbrk`, `strchr`

## strdup

Makes a copy of a string on the opener's heap.

**SYNOPSIS**

```zig
fn strdup(base: *LibCBase, text: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `text`: the string to copy.

**RESULT**

The copy: a block of the string's length and one byte, holding its
bytes and a NUL. Null, errno ENOMEM, when there is no memory.

**BEHAVIOR**

The block is taken as `malloc` takes one, and the string copied into
it. An empty string gets a block of one byte, the NUL.

**CONTEXT**

- Waits: for the pool's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the pool's own.
- Process: a Task will do.

**OWNERSHIP**

The copy is the caller's until `free` or `realloc` takes it; one
still out when the library is closed goes with the heap.

**SEE ALSO**

`malloc`, `free`, `strcpy`

## strerror

Says what an errno value means, in English.

**SYNOPSIS**

```zig
fn strerror(base: *LibCBase, code: c_int) [*:0]const u8
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `code`: an errno value, one of `E*`, or 0.

**RESULT**

A text of the library's own: a few words, a capital first, no full
stop and no newline. "No error" for 0, "Unknown error" for a number
that is none of the library's errno values. Never null.

**BEHAVIOR**

Every value of `sdk.libc`'s `E*` has a text of its own, the same on
every call. The number is not written into the text, so nothing is
made or kept for the call: two results may be held at once, and a
later call changes neither. errno is left as it is.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its input and allocates nothing.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The text is the library's: read it, and neither write into it nor
free it. It is there for as long as the library is in memory, and
an open base keeps it there.

**NOTES**

English alone: the texts are not asked of locale.library. dos's own
error codes are not errno values; `Fault` says what those mean.

**SEE ALSO**

`libc_errno`

## strlen

Counts the bytes a string has before its NUL.

**SYNOPSIS**

```zig
fn strlen(base: *LibCBase, text: [*:0]const u8) usize
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `text`: the string.

**RESULT**

How many bytes stand before the NUL; 0 for an empty string.

**BEHAVIOR**

Bytes are counted, not characters: a UTF-8 character of three bytes
counts three. Nothing is read past the NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its input and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strnlen`

## strncat

Adds at most `count` bytes of a string to the end of another, and a NUL.

**SYNOPSIS**

```zig
fn strncat(base: *LibCBase, to: [*:0]u8, from: [*]const u8, count: usize) [*:0]u8
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `to`: the string added to, in a buffer with room for its own bytes,
  `count` more and one NUL.
- `from`: the bytes added: a string, or `count` bytes with no NUL.
- `count`: how many bytes of `from` are added at most.

**RESULT**

`to`.

**BEHAVIOR**

`from`'s bytes up to its NUL or `count`, whichever comes first, are
written from `to`'s NUL on, and a NUL after them always: up to
`count` + 1 bytes are written, and `to` is a string afterwards.
`count` counts what is added, not what `to` has room for. A `count`
of 0 leaves `to` as it was. The two may not overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads `from` and writes `to`.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcat`, `strncpy`

## strncmp

Compares at most `count` bytes of two strings as unsigned bytes.

**SYNOPSIS**

```zig
fn strncmp(base: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) c_int
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `a`: the first string, or `count` bytes with no NUL.
- `b`: the second, as `a`.
- `count`: how many bytes of each to compare at most.

**RESULT**

0 when the two are the same up to their NUL or up to `count` bytes,
and for a `count` of 0. Otherwise the first byte that differs
decides, as in `strcmp`: below 0 when `a`'s is the lower, above 0
when it is the higher, the number being the difference of the two
bytes.

**BEHAVIOR**

The bytes are compared as numbers from 0 to 255. The comparison ends
at the first difference, at a NUL in both, or after `count` bytes:
what follows a NUL is not looked at, which is where it differs from
`memcmp`.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcmp`, `memcmp`

## strncpy

Copies at most `count` bytes of a string and fills the rest of `count` with NULs.

**SYNOPSIS**

```zig
fn strncpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) [*]u8
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `to`: where the copy goes: room for `count` bytes.
- `from`: the string.
- `count`: how many bytes are written, neither more nor fewer.

**RESULT**

`to`.

**BEHAVIOR**

Exactly `count` bytes of `to` are written: the string's bytes, and
after a string shorter than `count` NULs up to `count`. A string of
`count` bytes or more is cut at `count`, and `to` then holds no NUL:
it is not a string until the caller puts one there. Nothing of `from`
is read past its NUL or its first `count` bytes. A `count` of 0
writes nothing. The two may not overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads `from` and writes `to`.
- Locks: none.
- Process: a Task will do.

**NOTES**

It is the call for a field of a fixed size, which it fills; for a
string cut to a buffer, `libc_print_buffer` with "%s" ends in a NUL
always.

**SEE ALSO**

`strcpy`, `strncat`

## strnlen

Counts the bytes a string has before its NUL, up to `most`.

**SYNOPSIS**

```zig
fn strnlen(base: *LibCBase, text: [*]const u8, most: usize) usize
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `text`: the bytes, with a NUL among the first `most` or without.
- `most`: how many bytes to look at.

**RESULT**

How many bytes stand before the first NUL; `most` when none of the
first `most` bytes is one.

**BEHAVIOR**

No more than `most` bytes are read, and none after a NUL: it is the
length to ask for of a buffer that may hold no NUL at all.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its input and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strlen`, `memchr`

## strpbrk

Finds the first byte of a string that is in `set`.

**SYNOPSIS**

```zig
fn strpbrk(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `text`: the string.
- `set`: the bytes looked for, as a string in any order; its NUL is
  not one of them.

**RESULT**

The place of the first byte of `text` that is one of `set`'s: a
string itself, the rest of `text` from there. Null when the string
has none of them, and for an empty `set`.

**BEHAVIOR**

The set is one of bytes, as in `strspn`. The string's NUL is never
found. The time taken is the two lengths added.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

The result is not `const` though the string is, as C has it.

**SEE ALSO**

`strcspn`, `strchr`, `strtok_r`

## strrchr

Finds the last `byte` in a string, its NUL counted.

**SYNOPSIS**

```zig
fn strrchr(base: *LibCBase, text: [*:0]const u8, byte: c_int) ?[*:0]u8
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `text`: the string.
- `byte`: the byte looked for: the value made a `char`, its higher
  bits dropped.

**RESULT**

The place of the last such byte in the string: a string itself, the
rest of `text` from there. Null when the string has none. For a
`byte` of 0 the place of the string's NUL.

**BEHAVIOR**

The string is gone through once from its start, the last place found
kept. One byte is looked for, not a character. Nothing is read past
the NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

The result is not `const` though the string is, as C has it.

**SEE ALSO**

`strchr`, `strstr`

## strspn

Counts the bytes at the start of a string that are all in `set`.

**SYNOPSIS**

```zig
fn strspn(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) usize
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `text`: the string.
- `set`: the bytes counted, as a string in any order; its NUL is not
  one of them.

**RESULT**

How many bytes of `text`, from its first, are each one of `set`'s:
the index of the first byte that is none of them, the string's length
when every byte is one. 0 for an empty `set`.

**BEHAVIOR**

The set is one of bytes: a UTF-8 character of several bytes in it
puts each of its bytes in, not the character. A byte named twice is
in it once. The time taken is the two lengths added.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcspn`, `strpbrk`, `strtok_r`

## strstr

Finds the first place `part` stands in a string.

**SYNOPSIS**

```zig
fn strstr(base: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `text`: the string looked through.
- `part`: the string looked for.

**RESULT**

The first place in `text` where the bytes of `part` stand one after
the other: a string itself, the rest of `text` from there. `text`
itself for an empty `part`. Null when `part` is nowhere in it.

**BEHAVIOR**

Bytes are compared as they are, capitals and all; neither NUL takes
part. A UTF-8 character is found whole, as UTF-8 never has one
character's bytes begin inside another's. The time taken grows with
the length of `text` and of `part` added, never with their product.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads only its inputs and allocates nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

The result is not `const` though the string is, as C has it.

**SEE ALSO**

`strchr`, `strpbrk`, `strncmp`

## strtod

Reads a number from a string to the double nearest it.

**SYNOPSIS**

```zig
fn strtod(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) f64
```

**SINCE**

1.0. LVO -132.

**INPUTS**

- `text`: the string: white space, a `+` or a `-`, and a number in
  one of the forms below.
- `end`: told where the number stopped: the first byte that is not
  part of it, `text` itself when there was no number. Null when the
  caller does not want to know.

**RESULT**

The double nearest the number, to even on a tie. 0 when the string
holds no number; errno is then left alone, and `end` is `text`.
`HUGE_VAL` - infinity - with the number's sign, errno ERANGE, for a
number too large for a double. A zero with the number's sign, errno
ERANGE, for a number that is not zero and too small to be anything
else.

**BEHAVIOR**

White space in front is passed over, and one sign taken. Then, the
longest of these that stands there:
- decimal digits with a point among them, before them or after them
  or with none, and then an `e` or `E`, a sign or none, and decimal
  digits for a power of ten: `12`, `.5`, `3.`, `6.02e23`, `1E-7`;
- `0x` or `0X`, hexadecimal digits with a point or without, and then
  a `p` or `P`, a sign or none, and decimal digits for a power of
  two: `0x1p-3`, `0X1.8`, `0x.8p1`;
- `inf` or `infinity`, in any case: infinity;
- `nan`, in any case, and then nothing or letters, digits and
  underscores in round brackets: a quiet NaN, whatever the brackets
  hold.
A part that is begun and not finished is not the number's: an `e`
with no digits behind it, a `0x` with no hexadecimal digit, `nan(`
with no closing bracket and `infin` end the number before them. The
point is a `.` always. A `-` in front makes the result negative,
zeros, infinity and NaN too. As many digits as stand there are read,
and all of them count: the result is the double nearest the number
written, not the one nearest its first seventeen digits. errno is
set on a failure alone and never to 0.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated, and the stack
  used does not grow with the number's length. errno is the base's,
  written without a lock.
- Locks: none.
- Process: a Task will do.

**NOTES**

A number so small that it comes out as a subnormal double, less
exact than a double is, is not reported: errno is set when the
result is zero alone. "infinity" written out is infinity and no
error.

**SEE ALSO**

`strtol`, `strtoul`

## strtof

Reads a number from a string, as a float.

**SYNOPSIS**

```zig
fn strtof(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) f32
```

**SINCE**

1.0. LVO -320.

**INPUTS**

- `text`: the string, as `strtod` reads one.
- `end`: told where the number ended, or null.

**RESULT**

The number as a float. An infinity with errno ERANGE for one too
large for a float, and 0 with errno ERANGE for one that is not 0 and
too small to be anything else.

**BEHAVIOR**

The string is read as `strtod` reads it, and the double is rounded to
the nearest float.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

The number is rounded twice, to a double and then to a float. For a
text that lies almost exactly between two floats that can give the
neighbour of the nearest float.

**SEE ALSO**

`strtod`, `strtold`, `atof`

## strtok

Cuts the next token off a string, the place kept for the opener.

**SYNOPSIS**

```zig
fn strtok(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -328.

**INPUTS**

- `text`: the string to cut, for its first token; null to go on with
  the string of the call before.
- `separators`: the bytes that stand between tokens. They may differ
  from call to call.

**RESULT**

The token, or null when the string has no more.

**BEHAVIOR**

`strtok_r` with a place of the opener's own, kept in its base: what C
keeps in a hidden static. The string is written into - a NUL is put
behind each token.

**CONTEXT**

- Waits: no.
- Interrupts: no: the place is one for the whole opener.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The token is a part of the caller's own string.

**NOTES**

One place for an opener: two strings cannot be cut in turns, and a
library of Zig's that carries C code shares it among all its callers.
`strtok_r` has neither limit.

**SEE ALSO**

`strtok_r`, `strspn`, `strcspn`

## strtok_r

Cuts the next token off a string at `separators`, the place kept in `state`.

**SYNOPSIS**

```zig
fn strtok_r(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8, state: *?[*:0]u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `text`: the string to cut, on the first call; null on every call
  after it, to go on where `state` says.
- `separators`: the bytes that stand between tokens, as a string in
  any order. It may be another on every call.
- `state`: the caller's own pointer, which keeps the place between
  calls. Its content does not matter on a call with a `text`.

**RESULT**

The next token: a string of one byte or more, none of them a
separator, standing in `text`'s own memory. Null when only separators
are left, or nothing.

**BEHAVIOR**

Separators in front of the token are passed over, so several in a row
count as one and no token is empty. The token runs to the next
separator, which is overwritten with a NUL: the string is changed,
and must be one that may be. `state` is set behind that NUL, or at
the string's own NUL when the token was the last; after a null it
stays at the string's end, and every further call answers null.
A call with a null `text` and a null in `state` answers null.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads its inputs and writes into the string.
- Locks: none; the place is the caller's, so two strings may be cut
  in turns, and one in two tasks each with a `state` of its own.
- Process: a Task will do.

**OWNERSHIP**

The tokens are parts of the caller's string, not copies: they go when
it goes.

**SEE ALSO**

`strspn`, `strcspn`, `strpbrk`

## strtol

Reads a whole number from a string in base `radix`.

**SYNOPSIS**

```zig
fn strtol(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) c_long
```

**SINCE**

1.0. LVO -124.

**INPUTS**

- `text`: the string: white space, a `+` or a `-`, and digits.
- `end`: told where the number stopped: the first byte that is not
  part of it, `text` itself when there was no number. Null when the
  caller does not want to know.
- `radix`: the base, 2 to 36, the letters `a` to `z` in either case
  being the digits from 10 on; or 0, to take it from the number's
  start: `0x` or `0X` means 16, another leading `0` means 8,
  anything else 10.

**RESULT**

The number. 0 when the string holds none; errno is then left alone,
and `end` is `text`. `LONG_MAX` or `LONG_MIN`, errno ERANGE, for a
number above or below what a `long` of 64 bits holds; `end` is still
behind its last digit. 0, errno EINVAL, `end` at `text`, for a
`radix` that is none of the above.

**BEHAVIOR**

White space in front is passed over - the space and the bytes 9 to
13. One sign may follow, then in base 16 a `0x` or `0X`, then the
digits, as many as there are: the number ends at the first byte that
is no digit of the base. A `0x` with no hexadecimal digit behind it
is the number 0, stopped at the `x`. A sign with no digit behind it
is no number. `-9223372036854775808` is `LONG_MIN` and no error.
errno is set on a failure alone and never to 0: who wants to tell
`LONG_MAX` read from `LONG_MAX` out of range sets errno to 0 before
the call.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated. errno is the
  base's, written without a lock.
- Locks: none.
- Process: a Task will do.

**NOTES**

`0b` for base 2 is C23's and is not read: in base 2 or 0, "0b101" is
the number 0, stopped at the `b`.

**SEE ALSO**

`strtoul`, `strtod`

## strtold

Reads a number from a string, as a long double.

**SYNOPSIS**

```zig
fn strtold(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) c_longdouble
```

**SINCE**

1.0. LVO -324.

**INPUTS**

- `text`: the string, as `strtod` reads one.
- `end`: told where the number ended, or null.

**RESULT**

What `strtod` read, as a long double, and errno as `strtod` sets it.

**BEHAVIOR**

The number is read at the precision of a double and widened. That is
exact for every number a double holds.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

For a number no double holds the answer is 11 bits (x86-64) or 60
bits (AArch64, RISC-V 64) short of what the type could carry, and a
number beyond a double's range is an infinity or 0 though the type
could hold it.

**SEE ALSO**

`strtod`, `strtof`

## strtoul

Reads an unsigned whole number from a string in base `radix`.

**SYNOPSIS**

```zig
fn strtoul(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) c_ulong
```

**SINCE**

1.0. LVO -128.

**INPUTS**

- `text`: the string: white space, a `+` or a `-`, and digits.
- `end`: told where the number stopped: the first byte that is not
  part of it, `text` itself when there was no number. Null when the
  caller does not want to know.
- `radix`: the base, 2 to 36, or 0 to take it from the number's
  start, as in `strtol`.

**RESULT**

The number. 0 when the string holds none; errno is then left alone,
and `end` is `text`. `ULONG_MAX`, errno ERANGE, when the digits say
more than an `unsigned long` of 64 bits holds, with a `-` in front or
without; `end` is still behind the last digit. 0, errno EINVAL, `end`
at `text`, for a `radix` that is neither 0 nor 2 to 36.

**BEHAVIOR**

The string is read as `strtol` reads it: white space, one sign, in
base 16 a `0x`, the digits. A `-` is taken, as C has it: the digits'
number is read first and then negated as an unsigned one, so "-1" is
`ULONG_MAX` and no error. Only what the digits themselves come to
can be out of range. errno is set on a failure alone and never to 0.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself; nothing is allocated. errno is the
  base's, written without a lock.
- Locks: none.
- Process: a Task will do.

**NOTES**

A caller who must refuse negative numbers looks for the `-` itself:
nothing in the result tells "-1" from "18446744073709551615".

**SEE ALSO**

`strtol`, `strtod`

## strxfrm

Makes a string into one that `strcmp` orders as `strcoll` orders the original.

**SYNOPSIS**

```zig
fn strxfrm(base: *LibCBase, to: ?[*]u8, from: [*:0]const u8, count: usize) usize
```

**SINCE**

1.0. LVO -332.

**INPUTS**

- `to`: where the new string goes; may be null when `count` is 0.
- `from`: the string.
- `count`: how many bytes `to` holds.

**RESULT**

How long the new string is without its NUL. With an answer of `count`
or more it did not fit: `to` holds its first `count` bytes and no
NUL.

**BEHAVIOR**

In the "C" locale, the only one there is, `strcoll` orders by the
bytes: it is `strcmp` under its name, and the new string is a copy.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads its input and writes `to` alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcmp`, `strncpy`

## tolower

Answers a capital letter of ASCII as its small one.

**SYNOPSIS**

```zig
fn tolower(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -284.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

The small letter for one of the 26 capital letters of ASCII; any other
number as it came, `EOF` among them.

**BEHAVIOR**

The "C" locale's case: a letter above 127 has none here, whatever the
encoding of the text it stands in. The case of every character is
unicode.library's to say.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`toupper`, `isupper`

## toupper

Answers a small letter of ASCII as its capital one.

**SYNOPSIS**

```zig
fn toupper(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -288.

**INPUTS**

- `character`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

The capital letter for one of the 26 small letters of ASCII; any other
number as it came, `EOF` among them.

**BEHAVIOR**

The "C" locale's case: a letter above 127 has none here, whatever the
encoding of the text it stands in. The case of every character is
unicode.library's to say.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It looks at its argument alone.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`tolower`, `islower`

## ungetc

A byte pushed back to be read next; the byte, or EOF when it cannot be.

**SYNOPSIS**

```zig
fn ungetc(base: *LibCBase, byte: c_int, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -192.

**INPUTS**

- `byte`: the byte, of which the low 8 bits are kept; EOF pushes
  nothing back.
- `stream`: a stream that may be read.

**RESULT**

The byte pushed back, 0 to 255. EOF, the stream as it was, when
`byte` is EOF or eight bytes are waiting already; EOF with errno
EBADF for a stream that may not be read or has no handle.

**BEHAVIOR**

The byte is kept in the stream, not in the file, and the next read
gives it before anything else; of several the one pushed last comes
first. It need not be a byte the stream gave. The stream's end mark
is cleared. Each byte waiting moves the place `ftell` answers one
back; `fseek` and a write drop them all.

**CONTEXT**

- Waits: no.
- Interrupts: safe, on a stream no other code is using.
- Locks: none.
- Process: a Task will do.

**NOTES**

C promises one byte of pushing back; here there are eight.

**SEE ALSO**

`fgetc`, `fseek`, `ftell`
