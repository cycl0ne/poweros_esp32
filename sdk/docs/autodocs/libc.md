# libc.library

libc.library's functions: the C library's calls and POSIX's on what
PowerOS has - memory from a pool of the opener's own, strings,
numbers, mathematics, time, streams and descriptors on dos's files,
sockets on bsdsocket.library (sdk.libc). Open it with
OpenLibrary("libc.library", 1): each opener gets a base of its own,
with its own errno, heap, streams and descriptors, which closing
gives back. A C program does not call these itself: the SDK's start
opens the library and its stubs make each call under its C name
(sdk/libc). On the 64-bit machines alone. The functions of 1.0 to
1.3 stand by area - the folder a call's file is in -, sorted so with
1.3; a call that came later is at the end, under its version, so
that every call keeps its slot.

Generated from the source by `./zig build autodoc`.

## Index

- [abs](#abs) - Answers a number without its sign.
- [accept](#accept) - Takes the next connection that waits at a listener.
- [access](#access) - Whether a file is there and allows what `mode` asks.
- [acos](#acos) - Answers the angle whose cosine is `x`.
- [acosf](#acosf) - Answers the angle whose cosine is `x`, for a float.
- [acosh](#acosh) - Answers the number, 0 or above, whose hyperbolic cosine is `x`.
- [acoshf](#acoshf) - Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a float.
- [acoshl](#acoshl) - Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a long double.
- [acosl](#acosl) - Answers the angle whose cosine is `x`, for a long double.
- [aligned_alloc](#aligned_alloc) - Takes `size` bytes from the opener's heap at an address that is a multiple of `alignment`.
- [asctime](#asctime) - Writes a `tm` as "Thu Jan  1 00:00:00 1970\n", in a text the library keeps.
- [asctime_r](#asctime_r) - Writes a `tm` as "Thu Jan  1 00:00:00 1970\n".
- [asin](#asin) - Answers the angle whose sine is `x`.
- [asinf](#asinf) - Answers the angle whose sine is `x`, for a float.
- [asinh](#asinh) - Answers the number whose hyperbolic sine is `x`.
- [asinhf](#asinhf) - Answers the number whose hyperbolic sine is `x`, for a float.
- [asinhl](#asinhl) - Answers the number whose hyperbolic sine is `x`, for a long double.
- [asinl](#asinl) - Answers the angle whose sine is `x`, for a long double.
- [at_quick_exit](#at_quick_exit) - Keeps a function to be called when the program ends through `quick_exit`.
- [atan](#atan) - Answers the angle whose tangent is `x`.
- [atan2](#atan2) - Answers the angle of the point (`x`, `y`) seen from the origin.
- [atan2f](#atan2f) - Answers the angle of the point (`x`, `y`) seen from the origin, for a float.
- [atan2l](#atan2l) - Answers the angle of the point (`x`, `y`) seen from the origin, for a long double.
- [atanf](#atanf) - Answers the angle whose tangent is `x`, for a float.
- [atanh](#atanh) - Answers the number whose hyperbolic tangent is `x`.
- [atanhf](#atanhf) - Answers the number whose hyperbolic tangent is `x`, for a float.
- [atanhl](#atanhl) - Answers the number whose hyperbolic tangent is `x`, for a long double.
- [atanl](#atanl) - Answers the angle whose tangent is `x`, for a long double.
- [atexit](#atexit) - Keeps a function to be called when the program ends through `exit`.
- [atof](#atof) - Reads a number from a string, as a double.
- [atoi](#atoi) - Reads a whole number in base 10 from a string, as an `int`.
- [atol](#atol) - Reads a whole number in base 10 from a string, as a `long`.
- [bcmp](#bcmp) - Says whether `length` bytes of two blocks differ.
- [bcopy](#bcopy) - Copies `length` bytes, which may overlap.
- [bind](#bind) - Gives a socket the address and port it is reached at.
- [bsearch](#bsearch) - Finds the item equal to `key` among `count` sorted items, by `compare`.
- [btowc](#btowc) - Makes a single byte a wide character.
- [bzero](#bzero) - Sets `length` bytes to 0.
- [calloc](#calloc) - Takes a cleared block for `count` items from the opener's heap.
- [cbrt](#cbrt) - Answers the cube root of `x`.
- [cbrtf](#cbrtf) - Answers the cube root of `x`, for a float.
- [cbrtl](#cbrtl) - Answers the cube root of `x`, for a long double.
- [ceil](#ceil) - Rounds a number up to a whole number.
- [ceilf](#ceilf) - Rounds a number up to a whole number, for a float.
- [ceill](#ceill) - Rounds a number up to a whole number, for a long double.
- [chdir](#chdir) - Makes a directory the current one.
- [chmod](#chmod) - Sets a file's protection from mode bits.
- [chown](#chown) - Sets the user and group numbers kept with a file.
- [clearerr](#clearerr) - The stream's end and error marks cleared.
- [clock](#clock) - Answers the time since the opener's base was made, in microseconds: `CLOCKS_PER_SEC` is 1000000.
- [clock_getres](#clock_getres) - Tells the smallest step of one of `clock_gettime`'s clocks.
- [clock_gettime](#clock_gettime) - Reads a clock: the time of day, or the time since the machine came up.
- [close](#close) - The base is being closed, its streams are closed already and its heap is still there: the files of `tmpfile` are deleted, the process's variables put back as they were before the opener changed them, and unicode.library closed.
- [closedir](#closedir) - Closes a directory.
- [connect](#connect) - Connects a socket to an address.
- [copysign](#copysign) - Answers the magnitude of `x` with the sign of `y`.
- [copysignf](#copysignf) - Answers the magnitude of `x` with the sign of `y`, for a float.
- [copysignl](#copysignl) - Answers the magnitude of `x` with the sign of `y`, for a long double.
- [cos](#cos) - Answers the cosine of an angle in radians.
- [cosf](#cosf) - Answers the cosine of an angle in radians, for a float.
- [cosh](#cosh) - Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2.
- [coshf](#coshf) - Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2, for a float.
- [coshl](#coshl) - Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2, for a long double.
- [cosl](#cosl) - Answers the cosine of an angle in radians, for a long double.
- [creat](#creat) - Makes or empties a file and opens it for writing.
- [ctime](#ctime) - Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone, in a text the library keeps.
- [ctime_r](#ctime_r) - Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone.
- [difftime](#difftime) - Answers how many seconds `later` is after `earlier`.
- [dirfd](#dirfd) - The descriptor of an open directory.
- [div](#div) - Divides two numbers, and answers the quotient and what is left.
- [dup](#dup) - Makes a second descriptor for what `fd` has open.
- [dup2](#dup2) - Makes `to` a descriptor for what `fd` has open.
- [erf](#erf) - The error function of x.
- [erfc](#erfc) - 1 - erf(x), without the loss of 1 - erf(x) where erf is near 1.
- [erfcf](#erfcf) - Answers 1 - erf(`x`), for a float.
- [erfcl](#erfcl) - Answers 1 - erf(`x`), for a long double.
- [erff](#erff) - Answers the error function of `x`, for a float.
- [erfl](#erfl) - Answers the error function of `x`, for a long double.
- [exp](#exp) - Answers e to the power `x`.
- [exp2](#exp2) - Answers 2 to the power `x`.
- [exp2f](#exp2f) - Answers 2 to the power `x`, for a float.
- [exp2l](#exp2l) - Answers 2 to the power `x`, for a long double.
- [expf](#expf) - Answers e to the power `x`, for a float.
- [expl](#expl) - Answers e to the power `x`, for a long double.
- [expm1](#expm1) - Answers e to the power `x`, less 1.
- [expm1f](#expm1f) - Answers e to the power `x`, less 1, for a float.
- [expm1l](#expm1l) - Answers e to the power `x`, less 1, for a long double.
- [fabs](#fabs) - Answers a number without its sign.
- [fabsf](#fabsf) - Answers a number without its sign, for a float.
- [fabsl](#fabsl) - Answers a number without its sign, for a long double.
- [fchdir](#fchdir) - Makes the directory a descriptor has open the current one.
- [fchmod](#fchmod) - Sets the protection of the file a descriptor has open.
- [fchown](#fchown) - Sets the user and group numbers kept with the file a descriptor has open.
- [fclose](#fclose) - A stream written out and closed; 0, or EOF when the last write failed.
- [fdim](#fdim) - Answers `x` - `y` when `x` is the larger, and +0 otherwise.
- [fdimf](#fdimf) - Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a float.
- [fdiml](#fdiml) - Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a long double.
- [fdopen](#fdopen) - Makes a stream on an open file's descriptor.
- [feof](#feof) - Whether a read came to the stream's end.
- [ferror](#ferror) - Whether a read or a write of the stream failed.
- [fflush](#fflush) - What a stream holds written out; null: every stream of the opener. 0, or EOF with errno.
- [ffs](#ffs) - Finds the lowest bit set in a number.
- [fgetc](#fgetc) - The next byte of a stream, or EOF at its end or on an error.
- [fgetpos](#fgetpos) - Notes the place a stream is at.
- [fgets](#fgets) - A line read into `buffer`, at most `size` - 1 bytes, its newline kept; null at the end before any byte.
- [fgetwc](#fgetwc) - Reads the next wide character of a stream.
- [fgetws](#fgetws) - Reads a line of a stream as wide characters.
- [fileno](#fileno) - The descriptor of a stream.
- [flockfile](#flockfile) - Takes a stream for the calling task alone; here it does nothing.
- [floor](#floor) - Rounds a number down to a whole number.
- [floorf](#floorf) - Rounds a number down to a whole number, for a float.
- [floorl](#floorl) - Rounds a number down to a whole number, for a long double.
- [fma](#fma) - Answers `x` * `y` + `z`, rounded once.
- [fmaf](#fmaf) - Answers `x` * `y` + `z`, rounded once, for a float.
- [fmal](#fmal) - Answers `x` * `y` + `z`, rounded once, for a long double.
- [fmax](#fmax) - Answers the larger of two numbers.
- [fmaxf](#fmaxf) - Answers the larger of two numbers, for a float.
- [fmaxl](#fmaxl) - Answers the larger of two numbers, for a long double.
- [fmin](#fmin) - Answers the smaller of two numbers.
- [fminf](#fminf) - Answers the smaller of two numbers, for a float.
- [fminl](#fminl) - Answers the smaller of two numbers, for a long double.
- [fmod](#fmod) - x - n * y, n being x / y cut towards zero: the result has the sign of x and is smaller than y. A NaN when y is 0, x is infinite or either is a NaN.
- [fmodf](#fmodf) - Answers the remainder of `x` / `y`, the quotient cut towards zero, for a float.
- [fmodl](#fmodl) - Answers the remainder of `x` / `y`, the quotient cut towards zero, for a long double.
- [fopen](#fopen) - A file opened as a stream, by a mode of "r", "w" or "a", with "+", "b" and "x"; null, errno saying why.
- [fputc](#fputc) - A byte written; the byte, or EOF on an error.
- [fputs](#fputs) - A string written without its NUL; 0 or above, or EOF on an error.
- [fputwc](#fputwc) - Writes a wide character to a stream.
- [fputws](#fputws) - Writes a wide string to a stream.
- [fread](#fread) - Up to `count` items of `size` bytes read; how many whole items were.
- [free](#free) - Gives a block back to the opener's heap.
- [freeaddrinfo](#freeaddrinfo) - Gives back a list `getaddrinfo` answered.
- [freopen](#freopen) - A stream closed and opened again on the file `name`, by a mode as `fopen` takes one; the stream, or null with errno, the stream closed.
- [frexp](#frexp) - Splits a number into a mantissa and a power of two.
- [frexpf](#frexpf) - Splits a number into a mantissa and a power of two, for a float.
- [frexpl](#frexpl) - Splits a number into a mantissa and a power of two, for a long double.
- [fseek](#fseek) - The place in a stream set, from its start (SEEK_SET), the place it is at (SEEK_CUR) or its end (SEEK_END); 0, or -1 with errno.
- [fsetpos](#fsetpos) - Moves a stream to a place `fgetpos` noted.
- [fstat](#fstat) - Fills in what dos says of the file a descriptor has open.
- [fsync](#fsync) - Has a file's handler write out what it holds.
- [ftell](#ftell) - The place in a stream, in bytes from its start; -1 with errno when it has none.
- [ftruncate](#ftruncate) - Makes an open file `length` bytes long.
- [ftrylockfile](#ftrylockfile) - Takes a stream for the calling task if no other has it; here it always can.
- [funlockfile](#funlockfile) - Gives a stream up again after `flockfile`; here it does nothing.
- [fwide](#fwide) - Asks for a stream's orientation, and sets it when it has none.
- [fwrite](#fwrite) - `count` items of `size` bytes written; how many whole items were.
- [gai_strerror](#gai_strerror) - Answers the text for a code of `getaddrinfo`'s or `getnameinfo`'s.
- [getaddrinfo](#getaddrinfo) - Finds the addresses of a host and the port of a service, ready for `connect` or `bind`.
- [getchar](#getchar) - Reads the next byte of the standard input.
- [getcwd](#getcwd) - The current directory's whole name.
- [getenv](#getenv) - Answers a variable's value, the process's own or ENV:'s.
- [gethostbyname](#gethostbyname) - Finds a host's IPv4 addresses by its name.
- [gethostname](#gethostname) - Writes the machine's host name.
- [getnameinfo](#getnameinfo) - Finds the name of the host an address belongs to and of the service at its port, or writes both as numbers.
- [getpeername](#getpeername) - Answers the address and port of a connected socket's peer.
- [getpid](#getpid) - A number that stands for the process that opened the library.
- [getpwnam](#getpwnam) - The user called `name`.
- [getpwuid](#getpwuid) - The user with the number `uid`.
- [getrusage](#getrusage) - Tells what the program has used of the machine: the time since it began as its user time, and zeros for everything else.
- [getsockname](#getsockname) - Answers a socket's own address and port.
- [getsockopt](#getsockopt) - Reads one of a socket's options.
- [gettimeofday](#gettimeofday) - Tells the time now in seconds since 1 January 1970, 00:00 UTC, and the microseconds of the second begun.
- [getuid](#getuid) - The number of the user the program runs as.
- [getwchar](#getwchar) - Reads the next wide character of the standard input.
- [gmtime](#gmtime) - Splits a time into year, month, day, hour, minute and second in UTC, in a `tm` the library keeps.
- [gmtime_r](#gmtime_r) - Splits a time into year, month, day, hour, minute and second in UTC.
- [htonl](#htonl) - Turns a 32-bit number from the machine's byte order into the network's, or back.
- [htons](#htons) - Turns a 16-bit number - a port - from the machine's byte order into the network's, or back.
- [hypot](#hypot) - Answers the square root of x^2 + y^2.
- [hypotf](#hypotf) - Answers the square root of x^2 + y^2, for a float.
- [hypotl](#hypotl) - Answers the square root of x^2 + y^2, for a long double.
- [ilogb](#ilogb) - Answers a number's exponent of two, as an int.
- [ilogbf](#ilogbf) - Answers a number's exponent of two, as an int, for a float.
- [ilogbl](#ilogbl) - Answers a number's exponent of two, as an int, for a long double.
- [inet_addr](#inet_addr) - Reads an IPv4 address from dotted text.
- [inet_ntop](#inet_ntop) - Writes an IPv4 or IPv6 address as text.
- [inet_pton](#inet_pton) - Reads an IPv4 or IPv6 address from text.
- [isalnum](#isalnum) - Says whether a character is a letter or a digit of ASCII.
- [isalpha](#isalpha) - Says whether a character is a letter of ASCII.
- [isatty](#isatty) - Whether a descriptor is a console.
- [isblank](#isblank) - Says whether a character is a space or a tab.
- [iscntrl](#iscntrl) - Says whether a character is a control character of ASCII.
- [isdigit](#isdigit) - Says whether a character is a decimal digit.
- [isgraph](#isgraph) - Says whether a character is a character that is printed and is not the space.
- [islower](#islower) - Says whether a character is a small letter of ASCII.
- [isprint](#isprint) - Says whether a character is a character that is printed, the space among them.
- [ispunct](#ispunct) - Says whether a character is a printed character that is neither a letter, a digit nor the space.
- [isspace](#isspace) - Says whether a character is white space.
- [isupper](#isupper) - Says whether a character is a capital letter of ASCII.
- [iswalnum](#iswalnum) - Says whether a wide character is a letter (`iswalpha`) or a digit (`iswdigit`).
- [iswalpha](#iswalpha) - Says whether a wide character is a letter.
- [iswblank](#iswblank) - Says whether a wide character is a space that separates words within a line.
- [iswcntrl](#iswcntrl) - Says whether a wide character is a control character.
- [iswctype](#iswctype) - Says whether a wide character is in a class `wctype` answered.
- [iswdigit](#iswdigit) - Says whether a wide character is one of the ten digits `0` to `9`.
- [iswgraph](#iswgraph) - Says whether a wide character is a character that is printed and is no space.
- [iswlower](#iswlower) - Says whether a wide character is a small letter.
- [iswprint](#iswprint) - Says whether a wide character is a character that is printed, the space among them.
- [iswpunct](#iswpunct) - Says whether a wide character is punctuation or a symbol.
- [iswspace](#iswspace) - Says whether a wide character is white space.
- [iswupper](#iswupper) - Says whether a wide character is a capital letter.
- [iswxdigit](#iswxdigit) - Says whether a wide character is a hexadecimal digit.
- [isxdigit](#isxdigit) - Says whether a character is a hexadecimal digit.
- [labs](#labs) - Answers a long number without its sign.
- [ldiv](#ldiv) - Divides two long numbers, and answers the quotient and what is left.
- [lgamma](#lgamma) - log(|Gamma(x)|); `sign` is told the sign of Gamma(x), 1 or -1.
- [lgammaf](#lgammaf) - Answers the natural logarithm of |gamma(`x`)|, for a float.
- [lgammal](#lgammal) - Answers the natural logarithm of |gamma(`x`)|, for a long double.
- [libc_arguments](#libc_arguments) - Makes an argument line into `argv`.
- [libc_assertion](#libc_assertion) - Writes a failed assertion to the standard error stream.
- [libc_complain](#libc_complain) - Writes a line of the program's own to the standard error stream.
- [libc_errno](#libc_errno) - Answers the address of the opener's errno.
- [libc_exit_handlers](#libc_exit_handlers) - Calls every function `atexit` was handed, the last first.
- [libc_fcntl](#libc_fcntl) - Asks or changes what a descriptor is, by `command`.
- [libc_h_errno](#libc_h_errno) - Answers the address of the opener's `h_errno`.
- [libc_inet_ntoa](#libc_inet_ntoa) - Writes an IPv4 address as dotted text, in a buffer of the library's.
- [libc_ioctl](#libc_ioctl) - Asks or tells a descriptor one of the few things `ioctl` knows.
- [libc_open](#libc_open) - Opens a file as a descriptor, by O_* flags.
- [libc_posix_paths](#libc_posix_paths) - Switches POSIX's paths on or off for the opener; what they were.
- [libc_print_buffer](#libc_print_buffer) - Text made by a printf format into `buffer`, cut to `size` with a NUL, each argument asked of `arguments`; the bytes the whole text has.
- [libc_print_stream](#libc_print_stream) - Text made by a printf format and written to a stream, each argument asked of `arguments`; the bytes written, or below 0 on an error.
- [libc_quick_exit_handlers](#libc_quick_exit_handlers) - Calls every function `at_quick_exit` was handed, the last first.
- [libc_scan_buffer](#libc_scan_buffer) - Reads a string by a scanf format, each item stored where the next of `arguments` points.
- [libc_scan_stream](#libc_scan_stream) - Reads a stream by a scanf format, each item stored where the next of `arguments` points.
- [libc_stream](#libc_stream) - Answers the opener's standard input, output or error stream.
- [libc_timezone](#libc_timezone) - Answers the address of the opener's `tzname`, `timezone` and `daylight`.
- [libc_way_out](#libc_way_out) - Hands the library the function that ends the opener's program, for a signal's default action to end it through.
- [link](#link) - Gives a file a second name: a hard link.
- [listen](#listen) - Makes a bound stream socket a listener.
- [localeconv](#localeconv) - Answers how the locale writes numbers and money: the "C" locale's way.
- [localtime](#localtime) - Splits a time into year, month, day, hour, minute and second in the local zone, in a `tm` the library keeps.
- [localtime_r](#localtime_r) - Splits a time into year, month, day, hour, minute and second in the local zone.
- [log](#log) - Answers the natural logarithm of `x`.
- [log10](#log10) - Answers the logarithm of `x` to base 10.
- [log10f](#log10f) - Answers the logarithm of `x` to base 10, for a float.
- [log10l](#log10l) - Answers the logarithm of `x` to base 10, for a long double.
- [log1p](#log1p) - Answers the natural logarithm of 1 + `x`.
- [log1pf](#log1pf) - Answers the natural logarithm of 1 + `x`, for a float.
- [log1pl](#log1pl) - Answers the natural logarithm of 1 + `x`, for a long double.
- [log2](#log2) - Answers the logarithm of `x` to base 2.
- [log2f](#log2f) - Answers the logarithm of `x` to base 2, for a float.
- [log2l](#log2l) - Answers the logarithm of `x` to base 2, for a long double.
- [logb](#logb) - Answers a number's exponent of two, as a floating-point number.
- [logbf](#logbf) - Answers a number's exponent of two, as a floating-point number, for a float.
- [logbl](#logbl) - Answers a number's exponent of two, as a floating-point number, for a long double.
- [logf](#logf) - Answers the natural logarithm of `x`, for a float.
- [logl](#logl) - Answers the natural logarithm of `x`, for a long double.
- [lrint](#lrint) - Rounds a number to the nearest whole number, a half to the even one, as a long.
- [lrintf](#lrintf) - Rounds a number to the nearest whole number, a half to the even one, as a long, for a float.
- [lrintl](#lrintl) - Rounds a number to the nearest whole number, a half to the even one, as a long, for a long double.
- [lround](#lround) - Rounds a number to the nearest whole number, a half away from zero, as a long.
- [lroundf](#lroundf) - Rounds a number to the nearest whole number, a half away from zero, as a long, for a float.
- [lroundl](#lroundl) - Rounds a number to the nearest whole number, a half away from zero, as a long, for a long double.
- [lseek](#lseek) - Moves a descriptor in its file; where it stands then.
- [malloc](#malloc) - Takes a block of memory from the opener's heap.
- [mblen](#mblen) - Says how many bytes the multibyte character at `text` takes.
- [mbrlen](#mbrlen) - Says how many bytes the next multibyte character takes, gone on from a state.
- [mbrtowc](#mbrtowc) - Makes the next multibyte character a wide one, also when its bytes come in pieces.
- [mbsinit](#mbsinit) - Says whether a conversion state stands between two characters.
- [mbsrtowcs](#mbsrtowcs) - Makes a multibyte string a wide one, and says where it stopped.
- [mbstowcs](#mbstowcs) - Makes a multibyte string a wide one.
- [mbtowc](#mbtowc) - Makes the multibyte character at `text` a wide one.
- [memccpy](#memccpy) - Copies bytes up to and with the first one equal to `byte`.
- [memchr](#memchr) - Finds the first byte equal to `byte` among `length` bytes.
- [memcmp](#memcmp) - Compares `length` bytes of two blocks as unsigned bytes.
- [memmem](#memmem) - Finds the first place a run of bytes stands in a block.
- [mkdir](#mkdir) - Makes a directory.
- [mkstemp](#mkstemp) - Makes and opens a file whose name is made from a template.
- [mktime](#mktime) - Answers the time a date and time of day in the local zone name, and puts the `tm` right.
- [modf](#modf) - Splits a number into its whole part and its fraction.
- [modff](#modff) - Splits a number into its whole part and its fraction, for a float.
- [modfl](#modfl) - Splits a number into its whole part and its fraction, for a long double.
- [nan](#nan) - Answers a quiet NaN.
- [nanf](#nanf) - Answers a quiet NaN, for a float.
- [nanl](#nanl) - Answers a quiet NaN, for a long double.
- [nanosleep](#nanosleep) - Waits for the time given, or until Ctrl-C.
- [nextafter](#nextafter) - Answers the number of the type next to `x` in the direction of `y`.
- [nextafterf](#nextafterf) - Answers the number of the type next to `x` in the direction of `y`, for a float.
- [nextafterl](#nextafterl) - Answers the number of the type next to `x` in the direction of `y`, for a long double.
- [nexttoward](#nexttoward) - Answers the number of the type next to `x` in the direction of `y`, a long double.
- [nexttowardf](#nexttowardf) - Answers the number of the type next to `x` in the direction of `y`, a long double, for a float.
- [opendir](#opendir) - Opens a directory for `readdir`.
- [perror](#perror) - Writes what errno means to the standard error stream.
- [poll](#poll) - Looks whether Ctrl-C was pressed, and raises SIGINT if so: the break signal is taken from the task. Called where nothing is held that the program's end would lose - by the streams before a read and before a write.
- [posix_memalign](#posix_memalign) - Takes `size` bytes from the opener's heap at an address that is a multiple of `alignment`, POSIX's way.
- [pow](#pow) - x to the power y.
- [powf](#powf) - Answers `x` to the power `y`, for a float.
- [powl](#powl) - Answers `x` to the power `y`, for a long double.
- [pread](#pread) - Reads up to `count` bytes at `offset` of a file.
- [putchar](#putchar) - Writes a byte to the standard output.
- [putenv](#putenv) - Sets a variable from a text of the form `name=value`.
- [puts](#puts) - Writes a string and a newline to the standard output.
- [putwchar](#putwchar) - Writes a wide character to the standard output.
- [pwrite](#pwrite) - Writes `count` bytes at `offset` of a file.
- [qsort](#qsort) - Sorts `count` items of `size` bytes in place by `compare`.
- [raise](#raise) - Has a signal do what `signal` said it does.
- [rand](#rand) - Answers the next number of the opener's sequence, from 0 to RAND_MAX.
- [read](#read) - Reads up to `count` bytes from a descriptor.
- [readdir](#readdir) - The next entry of a directory.
- [readlink](#readlink) - Reads the path a soft link leads to.
- [realloc](#realloc) - Makes a block of the opener's heap `size` bytes long.
- [realpath](#realpath) - The whole name of a file or directory that is there.
- [recv](#recv) - Receives bytes from a socket.
- [recvfrom](#recvfrom) - Receives a datagram and its sender's address, or bytes from a socket's peer.
- [remainder](#remainder) - Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number.
- [remainderf](#remainderf) - Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number, for a float.
- [remainderl](#remainderl) - Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number, for a long double.
- [remove](#remove) - The file of an entry `take` answered deleted, and the entry freed.
- [remquo](#remquo) - x - n * y, n being x / y rounded to the nearest whole number, to the even one of two as near; `quotient` is told n's sign and its low 31 bits. The result is at most half of y, of either sign. A NaN, and a quotient of 0, when y is 0, x is infinite or either is a NaN.
- [remquof](#remquof) - Answers the remainder of `x` / `y` as `remainder` does, and tells the quotient's low bits, for a float.
- [remquol](#remquol) - Answers the remainder of `x` / `y` as `remainder` does, and tells the quotient's low bits, for a long double.
- [rename](#rename) - A file given another name; 0, or -1 with errno.
- [rewind](#rewind) - Sets a stream back to its start.
- [rewinddir](#rewinddir) - Sets a directory back to its first entry.
- [rint](#rint) - Rounds a number to the nearest whole number, a half to the even one.
- [rintf](#rintf) - Rounds a number to the nearest whole number, a half to the even one, for a float.
- [rintl](#rintl) - Rounds a number to the nearest whole number, a half to the even one, for a long double.
- [rmdir](#rmdir) - Deletes a directory that holds nothing.
- [round](#round) - Rounds a number to the nearest whole number, a half away from zero.
- [roundf](#roundf) - Rounds a number to the nearest whole number, a half away from zero, for a float.
- [roundl](#roundl) - Rounds a number to the nearest whole number, a half away from zero, for a long double.
- [scalbln](#scalbln) - Multiplies a number by 2 to the power `n`, a long.
- [scalblnf](#scalblnf) - Multiplies a number by 2 to the power `n`, a long, for a float.
- [scalblnl](#scalblnl) - Multiplies a number by 2 to the power `n`, a long, for a long double.
- [scalbn](#scalbn) - Multiplies a number by 2 to the power `n`.
- [scalbnf](#scalbnf) - Multiplies a number by 2 to the power `n`, for a float.
- [scalbnl](#scalbnl) - Multiplies a number by 2 to the power `n`, for a long double.
- [select](#select) - Waits until one of the descriptors in three sets is ready, or a time has passed.
- [send](#send) - Sends bytes to a socket's peer.
- [sendto](#sendto) - Sends a datagram to an address, or bytes to a socket's peer.
- [setbuf](#setbuf) - Gives a stream a buffer of `BUFSIZ` bytes, or none.
- [setenv](#setenv) - Sets a variable of the calling process.
- [setlocale](#setlocale) - Asks for a locale, or asks which one holds: "C" is the one there is.
- [setsockopt](#setsockopt) - Sets one of a socket's options.
- [setvbuf](#setvbuf) - How a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with what buffer; 0, or not 0 when it cannot be.
- [shutdown](#shutdown) - Ends the receiving, the sending, or both, of a socket that stays open.
- [signal](#signal) - Says what a signal does from now on: call a function, nothing, or the default action.
- [sin](#sin) - Answers the sine of an angle in radians.
- [sinf](#sinf) - Answers the sine of an angle in radians, for a float.
- [sinh](#sinh) - Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2.
- [sinhf](#sinhf) - Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a float.
- [sinhl](#sinhl) - Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a long double.
- [sinl](#sinl) - Answers the sine of an angle in radians, for a long double.
- [sleep](#sleep) - Waits `seconds` seconds.
- [socket](#socket) - Makes a socket and answers its descriptor.
- [sqrt](#sqrt) - Answers the square root of `x`.
- [sqrtf](#sqrtf) - Answers the square root of `x`, for a float.
- [sqrtl](#sqrtl) - Answers the square root of `x`, for a long double.
- [srand](#srand) - Begins the opener's sequence of random numbers anew from `seed`.
- [stat](#stat) - Fills in what dos says of a file or directory.
- [stpcpy](#stpcpy) - Copies a string with its NUL and answers where the copy ends.
- [stpncpy](#stpncpy) - Copies at most `count` bytes of a string, fills up with NULs, and answers where the copy ends.
- [strcasecmp](#strcasecmp) - Compares two strings with ASCII's capitals taken as small letters.
- [strcasestr](#strcasestr) - Finds the first place `part` stands in a string, whatever the case of ASCII's letters.
- [strcat](#strcat) - Adds a string to the end of another.
- [strchr](#strchr) - Finds the first `byte` in a string, its NUL counted.
- [strcmp](#strcmp) - Compares two strings as unsigned bytes.
- [strcpy](#strcpy) - Copies a string with its NUL.
- [strcspn](#strcspn) - Counts the bytes at the start of a string that are none of `set`.
- [strdup](#strdup) - Makes a copy of a string on the opener's heap.
- [strerror](#strerror) - Says what an errno value means, in English.
- [strerror_r](#strerror_r) - Copies what an errno value means into a buffer.
- [strftime](#strftime) - Writes a date and time as text, each `%` conversion of the format replaced by a part of them.
- [strlcat](#strlcat) - Adds a string to the one in a buffer of `size` bytes, cut to fit.
- [strlcpy](#strlcpy) - Copies a string into a buffer of `size` bytes, cut to fit.
- [strlen](#strlen) - Counts the bytes a string has before its NUL.
- [strncasecmp](#strncasecmp) - Compares at most `count` bytes of two strings with ASCII's capitals taken as small letters.
- [strncat](#strncat) - Adds at most `count` bytes of a string to the end of another, and a NUL.
- [strncmp](#strncmp) - Compares at most `count` bytes of two strings as unsigned bytes.
- [strncpy](#strncpy) - Copies at most `count` bytes of a string and fills the rest of `count` with NULs.
- [strndup](#strndup) - Copies at most `most` bytes of a string onto the opener's heap.
- [strnlen](#strnlen) - Counts the bytes a string has before its NUL, up to `most`.
- [strpbrk](#strpbrk) - Finds the first byte of a string that is in `set`.
- [strrchr](#strrchr) - Finds the last `byte` in a string, its NUL counted.
- [strsep](#strsep) - Cuts the next field off a string, empty fields among them.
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
- [symlink](#symlink) - Makes a soft link: a name that leads to `target`.
- [sysconf](#sysconf) - One of the system's limits or sizes.
- [system](#system) - Runs a command line in a shell and waits for it.
- [tan](#tan) - Answers the tangent of an angle in radians.
- [tanf](#tanf) - Answers the tangent of an angle in radians, for a float.
- [tanh](#tanh) - Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x).
- [tanhf](#tanhf) - Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x), for a float.
- [tanhl](#tanhl) - Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x), for a long double.
- [tanl](#tanl) - Answers the tangent of an angle in radians, for a long double.
- [tgamma](#tgamma) - Gamma(x).
- [tgammaf](#tgammaf) - Answers the gamma function of `x`, for a float.
- [tgammal](#tgammal) - Answers the gamma function of `x`, for a long double.
- [time](#time) - Answers the time now: seconds since 1 January 1970, 00:00 UTC.
- [timegm](#timegm) - Answers the time a date and time of day in UTC name, and puts the `tm` right: `gmtime`'s way back.
- [timespec_get](#timespec_get) - Tells the time now in seconds since 1 January 1970, 00:00 UTC, and the nanoseconds of the second begun.
- [tmpfile](#tmpfile) - Opens a new file in `T:` that is deleted when its stream is closed.
- [tmpnam](#tmpnam) - Makes a name in `T:` that no file has.
- [tolower](#tolower) - Answers a capital letter of ASCII as its small one.
- [toupper](#toupper) - Answers a small letter of ASCII as its capital one.
- [towctrans](#towctrans) - Maps a wide character by a mapping `wctrans` answered.
- [towlower](#towlower) - Answers a wide character's small letter.
- [towupper](#towupper) - Answers a wide character's capital.
- [trunc](#trunc) - Cuts a number to a whole number, towards zero.
- [truncate](#truncate) - Makes a file `length` bytes long.
- [truncf](#truncf) - Cuts a number to a whole number, towards zero, for a float.
- [truncl](#truncl) - Cuts a number to a whole number, towards zero, for a long double.
- [tzset](#tzset) - Reads the opener's zone: what `localtime`, `mktime` and `strftime` go by, and what `tzname`, `timezone` and `daylight` say.
- [umask](#umask) - Sets the bits `open` and `mkdir` take out of a new file's mode; what they were.
- [ungetc](#ungetc) - A byte pushed back to be read next; the byte, or EOF when it cannot be.
- [ungetwc](#ungetwc) - Pushes a wide character back onto a stream.
- [unlink](#unlink) - Deletes a file.
- [unsetenv](#unsetenv) - Takes a variable out of the program's environment.
- [usleep](#usleep) - Waits at least `microseconds` millionths of a second.
- [utime](#utime) - Sets the date a file was last changed.
- [utimes](#utimes) - Sets the date a file was last changed.
- [wcrtomb](#wcrtomb) - Writes a wide character as a multibyte one, with a state.
- [wcscat](#wcscat) - Adds a wide string to the end of another.
- [wcschr](#wcschr) - Finds the first `character` in a wide string.
- [wcscmp](#wcscmp) - Compares two wide strings by their code points.
- [wcscpy](#wcscpy) - Copies a wide string with its NUL.
- [wcscspn](#wcscspn) - Counts the wide characters at the start of a wide string that are none of `set`.
- [wcslen](#wcslen) - Counts the wide characters of a wide string.
- [wcsncat](#wcsncat) - Adds at most `count` wide characters of a wide string to the end of another.
- [wcsncmp](#wcsncmp) - Compares at most `count` wide characters of two wide strings.
- [wcsncpy](#wcsncpy) - Copies at most `count` wide characters of a wide string and fills up with NULs.
- [wcspbrk](#wcspbrk) - Finds the first wide character of a wide string that is in `set`.
- [wcsrchr](#wcsrchr) - Finds the last `character` in a wide string.
- [wcsrtombs](#wcsrtombs) - Makes a wide string a multibyte one, and says where it stopped.
- [wcsspn](#wcsspn) - Counts the wide characters at the start of a wide string that are all in `set`.
- [wcsstr](#wcsstr) - Finds the first place `part` stands in a wide string.
- [wcstod](#wcstod) - Reads a number from a wide string to the double nearest it.
- [wcstof](#wcstof) - Reads a number from a wide string to the float nearest it.
- [wcstok](#wcstok) - Cuts the next token off a wide string, the place kept by the caller.
- [wcstol](#wcstol) - Reads a whole number from a wide string.
- [wcstold](#wcstold) - Reads a number from a wide string, answered as a long double.
- [wcstombs](#wcstombs) - Makes a wide string a multibyte one.
- [wcstoul](#wcstoul) - Reads an unsigned whole number from a wide string.
- [wcsxfrm](#wcsxfrm) - Makes a wide string into one that `wcscmp` orders as `wcscoll` orders the first.
- [wctob](#wctob) - Makes a wide character a single byte, when it is one.
- [wctomb](#wctomb) - Writes a wide character as a multibyte one.
- [wctrans](#wctrans) - Answers the number of a mapping of wide characters, by the mapping's name.
- [wctype](#wctype) - Answers the number of a class of wide characters, by the class's name.
- [wmemchr](#wmemchr) - Finds the first `character` among `count` wide characters.
- [wmemcmp](#wmemcmp) - Compares `count` wide characters of two blocks.
- [wmemcpy](#wmemcpy) - Copies `count` wide characters.
- [wmemmove](#wmemmove) - Copies `count` wide characters that may overlap.
- [wmemset](#wmemset) - Sets `count` wide characters to `character`.
- [write](#write) - Writes `count` bytes to a descriptor.

## abs

Answers a number without its sign.

**SYNOPSIS**

```zig
fn abs(base: *LibCBase, number: c_int) c_int
```

**SINCE**

1.0. LVO -316.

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

## accept

Takes the next connection that waits at a listener.

**SYNOPSIS**

```zig
fn accept(base: *LibCBase, fd: c_int, address: ?*libc.sockaddr, length: ?*libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1724.

**INPUTS**

- `fd`: a listener's descriptor.
- `address`: where the peer's address goes, or null.
- `length`: in, the room at `address`; out, the address's size.
  Null with a null `address`.

**RESULT**

The connection's descriptor: the lowest number free in the table.
-1 with errno EBADF, ENOTSOCK, EINVAL for a socket that does not
listen, EAGAIN when none waits and the listener has O_NONBLOCK,
EMFILE (the connection keeps waiting when it is the stack's table
that is full, and is closed when it is the descriptors'), EINTR
for a break.

**BEHAVIOR**

The stack's `Accept`: with no connection waiting, the call waits
for one. The new socket is connected, and waits in its calls as the
listener does: it has the listener's O_NONBLOCK. The listener goes
on listening.

**CONTEXT**

- Waits: yes, without O_NONBLOCK.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**OWNERSHIP**

The new socket is the opener's until `close`.

**SEE ALSO**

`listen`, `select`, `getpeername`, bsdsocket.library's `Accept`

## access

Whether a file is there and allows what `mode` asks.

**SYNOPSIS**

```zig
fn access(base: *LibCBase, path: [*:0]const u8, mode: c_int) c_int
```

**SINCE**

1.2. LVO -1576.

**INPUTS**

- `path`: the file or directory.
- `mode`: F_OK for whether it is there, or any of R_OK, W_OK and
  X_OK.

**RESULT**

0 when it is there and allows all that was asked. -1 with errno
ENOENT for nothing of that name, EACCES when its protection forbids
one of them, EINVAL for a `mode` with other bits.

**BEHAVIOR**

The file is locked and examined, and its protection bits compared:
R_OK wants reading allowed, W_OK writing, X_OK executing; a
directory always allows X_OK. A file somebody has for itself alone
(opened by dos's MODE_NEWFILE) cannot be examined: it is there, and
is taken to allow everything.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**BUGS**

W_OK does not look at whether the disk itself can be written.

**SEE ALSO**

`stat`, `chmod`

## acos

Answers the angle whose cosine is `x`.

**SYNOPSIS**

```zig
fn acos(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -512.

**INPUTS**

- `x`: the cosine, from -1 to 1.

**RESULT**

The angle in radians, from 0 to pi.

**BEHAVIOR**

acos(1) is +0. An `x` beyond -1 to 1, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`asin`, `atan`, `cos`

## acosf

Answers the angle whose cosine is `x`, for a float.

**SYNOPSIS**

```zig
fn acosf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -516.

**INPUTS**

- `x`: the cosine, from -1 to 1.

**RESULT**

The angle in radians, from 0 to pi.

**BEHAVIOR**

acos(1) is +0. An `x` beyond -1 to 1, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`acos`, `asin`, `atan`, `cos`

## acosh

Answers the number, 0 or above, whose hyperbolic cosine is `x`.

**SYNOPSIS**

```zig
fn acosh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -596.

**INPUTS**

- `x`: the hyperbolic cosine, 1 or above.

**RESULT**

The number, 0 or above.

**BEHAVIOR**

acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
NaN.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cosh`, `asinh`, `atanh`

## acoshf

Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a float.

**SYNOPSIS**

```zig
fn acoshf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -600.

**INPUTS**

- `x`: the hyperbolic cosine, 1 or above.

**RESULT**

The number, 0 or above.

**BEHAVIOR**

acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`acosh`, `cosh`, `asinh`, `atanh`

## acoshl

Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a long double.

**SYNOPSIS**

```zig
fn acoshl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -604.

**INPUTS**

- `x`: the hyperbolic cosine, 1 or above.

**RESULT**

The number, 0 or above.

**BEHAVIOR**

acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
NaN.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`acosh`, `cosh`, `asinh`, `atanh`

## acosl

Answers the angle whose cosine is `x`, for a long double.

**SYNOPSIS**

```zig
fn acosl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -520.

**INPUTS**

- `x`: the cosine, from -1 to 1.

**RESULT**

The angle in radians, from 0 to pi.

**BEHAVIOR**

acos(1) is +0. An `x` beyond -1 to 1, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`acos`, `asin`, `atan`, `cos`

## aligned_alloc

Takes `size` bytes from the opener's heap at an address that is a multiple of `alignment`.

**SYNOPSIS**

```zig
fn aligned_alloc(base: *LibCBase, alignment: usize, size: usize) ?*anyopaque
```

**SINCE**

1.1. LVO -72.

**INPUTS**

- `alignment`: what the address is to be a multiple of: a power of
  two.
- `size`: how many bytes; it need not be a multiple of `alignment`.

**RESULT**

The block, its content whatever it was. Null with errno EINVAL for an
`alignment` that is 0 or no power of two, ENOMEM when there is no
memory.

**BEHAVIOR**

A block of `malloc` with its address chosen: every block is aligned to
16 bytes already, and one that wants more is cut out of a block
that much longer. `free` takes it as any block. `realloc` takes it
too, and a block it has to move is then aligned as `malloc`'s are - to
16 bytes, not to `alignment`.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the heap's own, so two tasks may share a base's heap.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `free` or `realloc` takes it; what is still out
when the library is closed goes with the heap.

**SEE ALSO**

`posix_memalign`, `malloc`, `free`

## asctime

Writes a `tm` as "Thu Jan  1 00:00:00 1970\n", in a text the library keeps.

**SYNOPSIS**

```zig
fn asctime(base: *LibCBase, fields: *const libc.tm) ?[*:0]u8
```

**SINCE**

1.1. LVO -1176.

**INPUTS**

- `fields`: the date and time, as they stand.

**RESULT**

The opener's text, written as `asctime_r` writes one. Null, errno
EOVERFLOW, when the line does not fit in its 26 bytes.

**BEHAVIOR**

As `asctime_r`, into the one text of the opener's base.

**CONTEXT**

- Waits: no.
- Interrupts: no: the text is the opener's one.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The text is the base's: it is not freed. `asctime` and `ctime` share
it: the next call of either overwrites what this one answered.

**SEE ALSO**

`asctime_r`, `ctime`, `strftime`

## asctime_r

Writes a `tm` as "Thu Jan  1 00:00:00 1970\n".

**SYNOPSIS**

```zig
fn asctime_r(base: *LibCBase, fields: *const libc.tm, text: *[26]u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -1184.

**INPUTS**

- `fields`: `tm_wday`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min`,
  `tm_sec` and `tm_year`, as they stand: nothing is put right or
  worked out.
- `text`: room for 26 bytes.

**RESULT**

`text`: 24 characters, a newline and a NUL for a year of four
digits. Null, errno EOVERFLOW, when the line does not fit in 26
bytes - a year past 9999 - and then what `text` holds is not a
string.

**BEHAVIOR**

The day's and the month's names are English and three letters long;
the day of the month takes two places, with a space in front of one
digit; hour, minute and second take two digits each. A `tm_wday` or
`tm_mon` that names no day or month is written as "?".

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`strftime` writes a date in any shape, into a buffer of any size.

**SEE ALSO**

`asctime`, `ctime_r`, `strftime`

## asin

Answers the angle whose sine is `x`.

**SYNOPSIS**

```zig
fn asin(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -524.

**INPUTS**

- `x`: the sine, from -1 to 1.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An `x` beyond -1 to 1, an
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`acos`, `atan`, `sin`

## asinf

Answers the angle whose sine is `x`, for a float.

**SYNOPSIS**

```zig
fn asinf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -528.

**INPUTS**

- `x`: the sine, from -1 to 1.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An `x` beyond -1 to 1, an
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`asin`, `acos`, `atan`, `sin`

## asinh

Answers the number whose hyperbolic sine is `x`.

**SYNOPSIS**

```zig
fn asinh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -608.

**INPUTS**

- `x`: the hyperbolic sine: any number.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sinh`, `acosh`, `atanh`

## asinhf

Answers the number whose hyperbolic sine is `x`, for a float.

**SYNOPSIS**

```zig
fn asinhf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -612.

**INPUTS**

- `x`: the hyperbolic sine: any number.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`asinh`, `sinh`, `acosh`, `atanh`

## asinhl

Answers the number whose hyperbolic sine is `x`, for a long double.

**SYNOPSIS**

```zig
fn asinhl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -616.

**INPUTS**

- `x`: the hyperbolic sine: any number.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`asinh`, `sinh`, `acosh`, `atanh`

## asinl

Answers the angle whose sine is `x`, for a long double.

**SYNOPSIS**

```zig
fn asinl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -532.

**INPUTS**

- `x`: the sine, from -1 to 1.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An `x` beyond -1 to 1, an
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`asin`, `acos`, `atan`, `sin`

## at_quick_exit

Keeps a function to be called when the program ends through `quick_exit`.

**SYNOPSIS**

```zig
fn at_quick_exit(base: *LibCBase, handler: libc.ExitFn) c_int
```

**SINCE**

1.1. LVO -48.

**INPUTS**

- `handler`: the function: called once, with nothing.

**RESULT**

0. -1 when the opener has 32 kept already; the function is then not
called.

**BEHAVIOR**

`atexit`'s twin for `quick_exit`: a list of its own in the opener's
base, called last first. `exit` calls none of these, and `quick_exit`
none of `atexit`'s. Closing the library calls none of them either:
only `quick_exit` does, which is the SDK's start's and calls
`libc_quick_exit_handlers`.

**CONTEXT**

- Waits: no.
- Interrupts: no: the list is the opener's, and has no lock.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`libc_quick_exit_handlers`, `atexit`

## atan

Answers the angle whose tangent is `x`.

**SYNOPSIS**

```zig
fn atan(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -536.

**INPUTS**

- `x`: the tangent: any number.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity answers pi/2 with its
sign. A NaN answers a NaN. There is no error.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`atan2`, `asin`, `tan`

## atan2

Answers the angle of the point (`x`, `y`) seen from the origin.

**SYNOPSIS**

```zig
fn atan2(base: *LibCBase, y: f64, x: f64) f64
```

**SINCE**

1.1. LVO -548.

**INPUTS**

- `y`: the point's height.
- `x`: the point's distance along the axis the angle is counted from.

**RESULT**

The angle in radians, from -pi to pi: positive for a `y` above 0,
negative for one below.

**BEHAVIOR**

The signs of both arguments choose the quadrant, which `atan(y / x)`
cannot know. Where `x` is 0 the answer is pi/2 with the sign of `y`.

The origin itself is no error: atan2(+-0, +0) is +-0 and atan2(+-0, -0)
is +-pi. With infinities the answers are the limits: atan2(+-y, +inf)
is +-0, atan2(+-y, -inf) is +-pi, atan2(+-inf, x) is +-pi/2,
atan2(+-inf, +inf) is +-pi/4 and atan2(+-inf, -inf) is +-3pi/4. A NaN
in either argument answers a NaN. errno is never set.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`atan`, `hypot`

## atan2f

Answers the angle of the point (`x`, `y`) seen from the origin, for a float.

**SYNOPSIS**

```zig
fn atan2f(base: *LibCBase, y: f32, x: f32) f32
```

**SINCE**

1.1. LVO -552.

**INPUTS**

- `y`: the point's height.
- `x`: the point's distance along the axis the angle is counted from.

**RESULT**

The angle in radians, from -pi to pi: positive for a `y` above 0,
negative for one below.

**BEHAVIOR**

The signs of both arguments choose the quadrant, which `atan(y / x)`
cannot know. Where `x` is 0 the answer is pi/2 with the sign of `y`.

The origin itself is no error: atan2(+-0, +0) is +-0 and atan2(+-0, -0)
is +-pi. With infinities the answers are the limits: atan2(+-y, +inf)
is +-0, atan2(+-y, -inf) is +-pi, atan2(+-inf, x) is +-pi/2,
atan2(+-inf, +inf) is +-pi/4 and atan2(+-inf, -inf) is +-3pi/4. A NaN
in either argument answers a NaN. errno is never set.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`atan2`, `atan`, `hypot`

## atan2l

Answers the angle of the point (`x`, `y`) seen from the origin, for a long double.

**SYNOPSIS**

```zig
fn atan2l(base: *LibCBase, y: c_longdouble, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -556.

**INPUTS**

- `y`: the point's height.
- `x`: the point's distance along the axis the angle is counted from.

**RESULT**

The angle in radians, from -pi to pi: positive for a `y` above 0,
negative for one below.

**BEHAVIOR**

The signs of both arguments choose the quadrant, which `atan(y / x)`
cannot know. Where `x` is 0 the answer is pi/2 with the sign of `y`.

The origin itself is no error: atan2(+-0, +0) is +-0 and atan2(+-0, -0)
is +-pi. With infinities the answers are the limits: atan2(+-y, +inf)
is +-0, atan2(+-y, -inf) is +-pi, atan2(+-inf, x) is +-pi/2,
atan2(+-inf, +inf) is +-pi/4 and atan2(+-inf, -inf) is +-3pi/4. A NaN
in either argument answers a NaN. errno is never set.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`atan2`, `atan`, `hypot`

## atanf

Answers the angle whose tangent is `x`, for a float.

**SYNOPSIS**

```zig
fn atanf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -540.

**INPUTS**

- `x`: the tangent: any number.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity answers pi/2 with its
sign. A NaN answers a NaN. There is no error.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`atan`, `atan2`, `asin`, `tan`

## atanh

Answers the number whose hyperbolic tangent is `x`.

**SYNOPSIS**

```zig
fn atanh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -620.

**INPUTS**

- `x`: the hyperbolic tangent, between -1 and 1.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero answers itself. 1 and -1 are poles: an infinity of that sign,
and errno ERANGE. An `x` beyond them, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`tanh`, `asinh`, `acosh`

## atanhf

Answers the number whose hyperbolic tangent is `x`, for a float.

**SYNOPSIS**

```zig
fn atanhf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -624.

**INPUTS**

- `x`: the hyperbolic tangent, between -1 and 1.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero answers itself. 1 and -1 are poles: an infinity of that sign,
and errno ERANGE. An `x` beyond them, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`atanh`, `tanh`, `asinh`, `acosh`

## atanhl

Answers the number whose hyperbolic tangent is `x`, for a long double.

**SYNOPSIS**

```zig
fn atanhl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -628.

**INPUTS**

- `x`: the hyperbolic tangent, between -1 and 1.

**RESULT**

The number, with the sign of `x`.

**BEHAVIOR**

A zero answers itself. 1 and -1 are poles: an infinity of that sign,
and errno ERANGE. An `x` beyond them, an infinity among them, is a
domain error: a NaN, and errno EDOM. A NaN answers a NaN.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`atanh`, `tanh`, `asinh`, `acosh`

## atanl

Answers the angle whose tangent is `x`, for a long double.

**SYNOPSIS**

```zig
fn atanl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -544.

**INPUTS**

- `x`: the tangent: any number.

**RESULT**

The angle in radians, from -pi/2 to pi/2.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity answers pi/2 with its
sign. A NaN answers a NaN. There is no error.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`atan`, `atan2`, `asin`, `tan`

## atexit

Keeps a function to be called when the program ends through `exit`.

**SYNOPSIS**

```zig
fn atexit(base: *LibCBase, handler: libc.ExitFn) c_int
```

**SINCE**

1.0. LVO -32.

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

1.0. LVO -340.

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

1.0. LVO -332.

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

1.0. LVO -336.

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

## bcmp

Says whether `length` bytes of two blocks differ.

**SYNOPSIS**

```zig
fn bcmp(base: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) c_int
```

**SINCE**

1.1. LVO -220.

**INPUTS**

- `a`: the first block; it may be null when `length` is 0.
- `b`: the second; likewise.
- `length`: how many bytes are compared.

**RESULT**

0 when the bytes are the same, and for a `length` of 0. Not 0 when
they differ; the number says nothing of which stands first.

**BEHAVIOR**

`memcmp` asked only whether, under the name BSD gave it.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`memcmp`, `bzero`, `bcopy`

## bcopy

Copies `length` bytes, which may overlap.

**SYNOPSIS**

```zig
fn bcopy(base: *LibCBase, from: ?*const anyopaque, to: ?*anyopaque, length: usize) void
```

**SINCE**

1.1. LVO -216.

**INPUTS**

- `from`: the bytes; it may be null when `length` is 0.
- `to`: where they go; likewise.
- `length`: how many.

**RESULT**

Nothing.

**BEHAVIOR**

`memmove(to, from, length)`, under the name BSD gave it and with the
first two arguments the other way round: the source comes first.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`bzero`, `bcmp`

## bind

Gives a socket the address and port it is reached at.

**SYNOPSIS**

```zig
fn bind(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1716.

**INPUTS**

- `fd`: a socket's descriptor.
- `address`: a `sockaddr_in` or `sockaddr_in6`: INADDR_ANY for
  every address of the machine, port 0 for one the stack chooses.
- `length`: the address's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EINVAL (bound already, or an
address that is none), EAFNOSUPPORT, EADDRINUSE, EADDRNOTAVAIL.

**BEHAVIOR**

The stack's `Bind`. A port another socket has is refused unless
both set SO_REUSEADDR as the stack has it. Any port may be bound:
there is no user the low ones are kept for.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`listen`, `getsockname`, `setsockopt`, bsdsocket.library's `Bind`

## bsearch

Finds the item equal to `key` among `count` sorted items, by `compare`.

**SYNOPSIS**

```zig
fn bsearch(base: *LibCBase, key: *const anyopaque, items: ?*const anyopaque, count: usize, size: usize, compare: libc.CompareFn) ?*anyopaque
```

**SINCE**

1.0. LVO -300.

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

## btowc

Makes a single byte a wide character.

**SYNOPSIS**

```zig
fn btowc(base: *LibCBase, byte: c_int) libc.wint_t
```

**SINCE**

1.1. LVO -1268.

**INPUTS**

- `byte`: a byte's value, 0 to 255, or `EOF`.

**RESULT**

The character, for 0 to 127. `WEOF` for `EOF`, and for 128 to 255: in
UTF-8 such a byte is a part of a character and never one by itself.

**BEHAVIOR**

A byte of ASCII is its own code point.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wctob`, `mbrtowc`

## bzero

Sets `length` bytes to 0.

**SYNOPSIS**

```zig
fn bzero(base: *LibCBase, block: ?*anyopaque, length: usize) void
```

**SINCE**

1.1. LVO -212.

**INPUTS**

- `block`: the bytes; it may be null when `length` is 0.
- `length`: how many.

**RESULT**

Nothing.

**BEHAVIOR**

`memset(block, 0, length)`, under the name BSD gave it.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`bcopy`, `bcmp`

## calloc

Takes a cleared block for `count` items from the opener's heap.

**SYNOPSIS**

```zig
fn calloc(base: *LibCBase, count: usize, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `count`: how many items.
- `size`: the bytes of one.

**RESULT**

A block of `count` times `size` bytes, every one 0, aligned to 16
bytes. Null, errno ENOMEM, when there is no memory or the product
does not fit a `size_t`.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the heap's own.
- Process: a Task will do.

**OWNERSHIP**

As `malloc`'s block.

**SEE ALSO**

`malloc`, `free`

## cbrt

Answers the cube root of `x`.

**SYNOPSIS**

```zig
fn cbrt(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -836.

**INPUTS**

- `x`: any number.

**RESULT**

The root, with the sign of `x`.

**BEHAVIOR**

A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sqrt`, `pow`

## cbrtf

Answers the cube root of `x`, for a float.

**SYNOPSIS**

```zig
fn cbrtf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -840.

**INPUTS**

- `x`: any number.

**RESULT**

The root, with the sign of `x`.

**BEHAVIOR**

A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cbrt`, `sqrt`, `pow`

## cbrtl

Answers the cube root of `x`, for a long double.

**SYNOPSIS**

```zig
fn cbrtl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -844.

**INPUTS**

- `x`: any number.

**RESULT**

The root, with the sign of `x`.

**BEHAVIOR**

A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
A zero and an infinity answer themselves. A NaN answers a NaN. There is
no error.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`cbrt`, `sqrt`, `pow`

## ceil

Rounds a number up to a whole number.

**SYNOPSIS**

```zig
fn ceil(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -932.

**INPUTS**

- `x`: the number.

**RESULT**

The smallest whole number not below `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`floor`, `trunc`, `round`, `rint`

## ceilf

Rounds a number up to a whole number, for a float.

**SYNOPSIS**

```zig
fn ceilf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -936.

**INPUTS**

- `x`: the number.

**RESULT**

The smallest whole number not below `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ceil`, `floor`, `trunc`, `round`, `rint`

## ceill

Rounds a number up to a whole number, for a long double.

**SYNOPSIS**

```zig
fn ceill(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -940.

**INPUTS**

- `x`: the number.

**RESULT**

The smallest whole number not below `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`ceil`, `floor`, `trunc`, `round`, `rint`

## chdir

Makes a directory the current one.

**SYNOPSIS**

```zig
fn chdir(base: *LibCBase, path: [*:0]const u8) c_int
```

**SINCE**

1.2. LVO -1592.

**INPUTS**

- `path`: the directory.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, ENOTDIR for a
file, ENOSYS from a task that is no process and has no current
directory.

**BEHAVIOR**

The directory is locked and made the process's current directory
(dos's `CurrentDir`): every path without a device is from there
now, for the library's calls and for every call of dos's the
process makes. The lock the process had when the first `chdir` was
made is kept, and put back when the library is closed - a command
leaves the shell's current directory as it found it.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process alone has a current directory.

**NOTES**

The current directory is the process's, not the opener's: a library
that carries C code and calls this changes it for the program that
called the library.

**SEE ALSO**

`fchdir`, `getcwd`

## chmod

Sets a file's protection from mode bits.

**SYNOPSIS**

```zig
fn chmod(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
```

**SINCE**

1.2. LVO -1624.

**INPUTS**

- `path`: the file or directory.
- `mode`: the bits; the user's three (S_IRUSR, S_IWUSR, S_IXUSR) are
  what is looked at.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, EBUSY for a file
somebody has for itself alone, EROFS, ENOSYS for a file system that
keeps no protection.

**BEHAVIOR**

dos has one set of protection bits. The user's r, w and x say
whether reading, writing and executing are allowed; w also says
whether the file may be deleted. The group's and the others' bits
are not kept, and neither are S_ISUID, S_ISGID and S_ISVTX. dos's
other bits (archived, pure, script) stay as they are. The umask is
not applied, as POSIX has it.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`fchmod`, `stat`, `umask`

## chown

Sets the user and group numbers kept with a file.

**SYNOPSIS**

```zig
fn chown(base: *LibCBase, path: [*:0]const u8, owner: libc.uid_t, group: libc.gid_t) c_int
```

**SINCE**

1.2. LVO -1700.

**INPUTS**

- `path`: the file or directory.
- `owner`: the user's number, 0 to 65535; `(uid_t)-1` to leave it.
- `group`: the group's number, 0 to 65535; `(gid_t)-1` to leave it.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, EINVAL for a
number above 65535, EROFS.

**BEHAVIOR**

dos's `SetOwner`: the two numbers are kept with the file where its
file system keeps them, and `stat` answers them as `st_uid` and
`st_gid`. They mean nothing to PowerOS, which has no users: nobody
is let in or kept out by them. A file system that keeps no owner
answers 0 and keeps nothing. `lchown` is this call under a second
name: dos follows links.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`fchown`, `stat`, `getuid`

## clearerr

The stream's end and error marks cleared.

**SYNOPSIS**

```zig
fn clearerr(base: *LibCBase, stream: *libc.FILE) void
```

**SINCE**

1.0. LVO -424.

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

## clock

Answers the time since the opener's base was made, in microseconds: `CLOCKS_PER_SEC` is 1000000.

**SYNOPSIS**

```zig
fn clock(base: *LibCBase) libc.clock_t
```

**SINCE**

1.1. LVO -1148.

**RESULT**

The microseconds, from 0 up. There is no failure.

**BEHAVIOR**

The clock is exec's count of microseconds since the machine came up
(`UptimeUs`), less what it said when this opener opened the library -
for a C program, when it started. Nothing sets that clock, so the
difference of two answers is the time that passed between them.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

C has `clock` count the processor time the program used. PowerOS
does not count a task's processor time, so this is the time on the
wall: what the program spent waiting - for a key, for the disk, for
other tasks to have their turn - is counted in.

**SEE ALSO**

`clock_gettime`, `time`

## clock_getres

Tells the smallest step of one of `clock_gettime`'s clocks.

**SYNOPSIS**

```zig
fn clock_getres(base: *LibCBase, which: libc.clockid_t, step: ?*libc.timespec) c_int
```

**SINCE**

1.1. LVO -1212.

**INPUTS**

- `which`: CLOCK_REALTIME (0) or CLOCK_MONOTONIC (1).
- `step`: told the step; null tells nothing.

**RESULT**

0. -1 and errno EINVAL for another clock.

**BEHAVIOR**

Both clocks count microseconds: the step is 1000 nanoseconds. That
is the unit they are told in, not how often the machine's own
counter moves, which is exec's to say (`GetTimeBase`). On a machine
without timer.device the time of day is dos's, and its step a
fiftieth of a second.

**CONTEXT**

- Waits: at an opener's first call about the time of day, which
  opens timer.device; no after that.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`clock_gettime`

## clock_gettime

Reads a clock: the time of day, or the time since the machine came up.

**SYNOPSIS**

```zig
fn clock_gettime(base: *LibCBase, which: libc.clockid_t, now: *libc.timespec) c_int
```

**SINCE**

1.1. LVO -1208.

**INPUTS**

- `which`: CLOCK_REALTIME (0) or CLOCK_MONOTONIC (1).
- `now`: told the clock's time.

**RESULT**

0. -1, errno EINVAL and `now` as it was, for another clock.

**BEHAVIOR**

CLOCK_REALTIME is `time`'s clock - seconds since 1 January 1970,
00:00 UTC, from timer.device's system time with the zone taken off -
and jumps when the clock is set. CLOCK_MONOTONIC is exec's count
since the machine came up (`UptimeUs`), which nothing sets: the one
to measure with. Both count microseconds, so the nanoseconds told
are whole thousands.

**CONTEXT**

- Waits: at an opener's first call for the time of day, which opens
  timer.device and utility.library; no after that, and never for
  CLOCK_MONOTONIC.
- Interrupts: CLOCK_MONOTONIC is safe; CLOCK_REALTIME is not.
- Locks: none.
- Process: a Task will do.

**NOTES**

There is no clock of the processor time a program used
(CLOCK_PROCESS_CPUTIME_ID): PowerOS does not count it.

**SEE ALSO**

`clock_getres`, `time`, `gettimeofday`, `timespec_get`, `clock`

## close

The base is being closed, its streams are closed already and its heap is still there: the files of `tmpfile` are deleted, the process's variables put back as they were before the opener changed them, and unicode.library closed.

## closedir

Closes a directory.

**SYNOPSIS**

```zig
fn closedir(base: *LibCBase, dir: *libc.DIR) c_int
```

**SINCE**

1.2. LVO -1656.

**INPUTS**

- `dir`: a directory of `opendir`'s.

**RESULT**

0. -1 with errno EBADF for a pointer that is no open directory of
the opener's, which is not touched.

**BEHAVIOR**

The directory's lock is given back, its listing and its memory
freed, and the descriptor `dirfd` made for it closed.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**SEE ALSO**

`opendir`, `dirfd`

## connect

Connects a socket to an address.

**SYNOPSIS**

```zig
fn connect(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1712.

**INPUTS**

- `fd`: a socket's descriptor.
- `address`: the peer: a `sockaddr_in` or a `sockaddr_in6`, its
  port and address in network order.
- `length`: the address's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EINVAL, EAFNOSUPPORT,
EADDRNOTAVAIL; for a stream socket also ECONNREFUSED, ETIMEDOUT,
ENETUNREACH, EISCONN, EALREADY, EINTR for a break, and EINPROGRESS
when the socket has O_NONBLOCK and the connection is on its way.

**BEHAVIOR**

The stack's `Connect`. A stream socket waits until the connection
stands or failed. With O_NONBLOCK it answers EINPROGRESS at once:
`select` or `poll` then say the socket is writable when the
connection stands, and `getsockopt` with SO_ERROR says why it
failed if it did. A datagram socket sends nothing and only
remembers the peer, for `send`, `write` and `recv`.

**CONTEXT**

- Waits: yes, for a stream socket without O_NONBLOCK.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**NOTES**

The address's first byte is its length and its second its family,
as BSD has it (`sin_len`, `sin_family`): a program sets the family
by name and may leave the length 0.

**SEE ALSO**

`socket`, `getaddrinfo`, `select`, bsdsocket.library's `Connect`

## copysign

Answers the magnitude of `x` with the sign of `y`.

**SYNOPSIS**

```zig
fn copysign(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1052.

**INPUTS**

- `x`: the number whose magnitude is kept.
- `y`: the number whose sign is taken.

**RESULT**

`x` with the sign bit of `y`.

**BEHAVIOR**

Only the sign bit is touched: a zero, an infinity and a NaN take and
give their sign as any number does. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fabs`, `signbit`

## copysignf

Answers the magnitude of `x` with the sign of `y`, for a float.

**SYNOPSIS**

```zig
fn copysignf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1056.

**INPUTS**

- `x`: the number whose magnitude is kept.
- `y`: the number whose sign is taken.

**RESULT**

`x` with the sign bit of `y`.

**BEHAVIOR**

Only the sign bit is touched: a zero, an infinity and a NaN take and
give their sign as any number does. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`copysign`, `fabs`, `signbit`

## copysignl

Answers the magnitude of `x` with the sign of `y`, for a long double.

**SYNOPSIS**

```zig
fn copysignl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1060.

**INPUTS**

- `x`: the number whose magnitude is kept.
- `y`: the number whose sign is taken.

**RESULT**

`x` with the sign bit of `y`.

**BEHAVIOR**

Only the sign bit is touched: a zero, an infinity and a NaN take and
give their sign as any number does. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`copysign`, `fabs`, `signbit`

## cos

Answers the cosine of an angle in radians.

**SYNOPSIS**

```zig
fn cos(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -560.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The cosine, from -1 to 1.

**BEHAVIOR**

cos(+-0) is 1. An infinity is a domain error: a NaN, and errno EDOM. A
NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
cos(1e300) is as good as cos(1).

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sin`, `tan`, `acos`

## cosf

Answers the cosine of an angle in radians, for a float.

**SYNOPSIS**

```zig
fn cosf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -564.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The cosine, from -1 to 1.

**BEHAVIOR**

cos(+-0) is 1. An infinity is a domain error: a NaN, and errno EDOM. A
NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
cos(1e300) is as good as cos(1).

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cos`, `sin`, `tan`, `acos`

## cosh

Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2.

**SYNOPSIS**

```zig
fn cosh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -632.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic cosine, 1 or above.

**BEHAVIOR**

cosh(+-0) is 1 and cosh(+-inf) is +inf. An answer too large for the
type is +inf, with errno ERANGE. A NaN answers a NaN.

A double overflows for an `x` beyond 710.47 either way.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sinh`, `tanh`, `acosh`

## coshf

Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2, for a float.

**SYNOPSIS**

```zig
fn coshf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -636.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic cosine, 1 or above.

**BEHAVIOR**

cosh(+-0) is 1 and cosh(+-inf) is +inf. An answer too large for the
type is +inf, with errno ERANGE. A NaN answers a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cosh`, `sinh`, `tanh`, `acosh`

## coshl

Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2, for a long double.

**SYNOPSIS**

```zig
fn coshl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -640.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic cosine, 1 or above.

**BEHAVIOR**

cosh(+-0) is 1 and cosh(+-inf) is +inf. An answer too large for the
type is +inf, with errno ERANGE. A NaN answers a NaN.

A double overflows for an `x` beyond 710.47 either way.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`cosh`, `sinh`, `tanh`, `acosh`

## cosl

Answers the cosine of an angle in radians, for a long double.

**SYNOPSIS**

```zig
fn cosl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -568.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The cosine, from -1 to 1.

**BEHAVIOR**

cos(+-0) is 1. An infinity is a domain error: a NaN, and errno EDOM. A
NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
cos(1e300) is as good as cos(1).

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`cos`, `sin`, `tan`, `acos`

## creat

Makes or empties a file and opens it for writing.

**SYNOPSIS**

```zig
fn creat(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
```

**SINCE**

1.2. LVO -1512.

**INPUTS**

- `path`: the file.
- `mode`: the protection it gets when it is made, less `umask`'s
  bits.

**RESULT**

The descriptor, or -1 with errno, as `open` answers.

**BEHAVIOR**

`open(path, O_WRONLY | O_CREAT | O_TRUNC, mode)`.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`libc_open`, `close`

## ctime

Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone, in a text the library keeps.

**SYNOPSIS**

```zig
fn ctime(base: *LibCBase, when: *const libc.time_t) ?[*:0]u8
```

**SINCE**

1.1. LVO -1180.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC.

**RESULT**

The opener's text. Null, errno EOVERFLOW, when the year is none a
`tm` holds or the line does not fit in the text's 26 bytes.

**BEHAVIOR**

`asctime(localtime(when))`, as C has it: both of the opener's own,
its `tm` and its text, are written.

**CONTEXT**

- Waits: at the opener's first call, which reads the zone; no after
  that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file the zone is read
  from.

**OWNERSHIP**

The text is the base's: it is not freed. `asctime` and `ctime` share
it, and `ctime` writes the `tm` that `gmtime` and `localtime` share
as well.

**SEE ALSO**

`ctime_r`, `localtime`, `asctime`, `strftime`

## ctime_r

Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone.

**SYNOPSIS**

```zig
fn ctime_r(base: *LibCBase, when: *const libc.time_t, text: *[26]u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -1188.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC.
- `text`: room for 26 bytes.

**RESULT**

`text`. Null, errno EOVERFLOW, when the year is none a `tm` holds or
the line does not fit in 26 bytes - a year past 9999.

**BEHAVIOR**

What `localtime_r` and then `asctime_r` do, with a `tm` of the
call's own: the opener's `tm` is not touched.

**CONTEXT**

- Waits: at the opener's first call, which reads the zone; no after
  that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file the zone is read
  from.

**SEE ALSO**

`ctime`, `localtime_r`, `asctime_r`, `strftime`

## difftime

Answers how many seconds `later` is after `earlier`.

**SYNOPSIS**

```zig
fn difftime(base: *LibCBase, later: libc.time_t, earlier: libc.time_t) f64
```

**SINCE**

1.1. LVO -1152.

**INPUTS**

- `later`, `earlier`: two times, as `time` answers them.

**RESULT**

`later` less `earlier` in seconds, below 0 when `later` is the
earlier one.

**BEHAVIOR**

The difference is taken in whole numbers and made a double after,
so it is exact while it is below 2^53 seconds - 285 million years -
and the nearest double beyond. Two times so far apart that their
difference is no 64-bit number are subtracted as doubles.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`time`, `mktime`

## dirfd

The descriptor of an open directory.

**SYNOPSIS**

```zig
fn dirfd(base: *LibCBase, dir: *libc.DIR) c_int
```

**SINCE**

1.2. LVO -1660.

**INPUTS**

- `dir`: a directory of `opendir`'s.

**RESULT**

The descriptor. -1 with errno EMFILE or ENOMEM.

**BEHAVIOR**

The first call makes a descriptor that borrows the directory's
lock, for `fstat` and `fchdir`; later calls answer the same number.
`closedir` closes it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**SEE ALSO**

`opendir`, `closedir`, `fchdir`, `fstat`

## div

Divides two numbers, and answers the quotient and what is left.

**SYNOPSIS**

```zig
fn div(base: *LibCBase, numerator: c_int, denominator: c_int) libc.div_t
```

**SINCE**

1.0. LVO -324.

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

## dup

Makes a second descriptor for what `fd` has open.

**SYNOPSIS**

```zig
fn dup(base: *LibCBase, fd: c_int) c_int
```

**SINCE**

1.2. LVO -1540.

**INPUTS**

- `fd`: the descriptor.

**RESULT**

The new descriptor: the lowest number that is free. -1 with errno
EBADF for a number that names nothing, EMFILE when 1024 are open.

**BEHAVIOR**

Both numbers name one open file, directory or socket: one place in
the file, one set of flags (O_APPEND, O_NONBLOCK). It is closed
when the last of its numbers is. The new number's own flag
(FD_CLOEXEC) is clear.

**CONTEXT**

- Waits: no.
- Interrupts: no: the table is the opener's.
- Locks: the heap's, when the table grows.
- Process: a Task will do.

**SEE ALSO**

`dup2`, `libc_fcntl`, `close`

## dup2

Makes `to` a descriptor for what `fd` has open.

**SYNOPSIS**

```zig
fn dup2(base: *LibCBase, fd: c_int, to: c_int) c_int
```

**SINCE**

1.2. LVO -1544.

**INPUTS**

- `fd`: the descriptor.
- `to`: the number it is to have as well, 0 to 1023.

**RESULT**

`to`. -1 with errno EBADF for an `fd` that names nothing or a `to`
out of range, EMFILE when there is no memory for the table.

**BEHAVIOR**

What `to` named before is closed first, as `close` closes it; then
both numbers name what `fd` has open. When the two are the same
number nothing happens.

With `to` 0, 1 or 2, the standard stream of that number reads or
writes the file from now on: `dup2(file, 1)` sends `printf` to the
file, and a `dup2` of a number kept by `dup(1)` before brings it
back. A socket there leaves the stream without a handle.

**CONTEXT**

- Waits: yes, when `to` had a file open: for its handler.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**SEE ALSO**

`dup`, `close`, `fileno`

## erf

The error function of x.

## erfc

1 - erf(x), without the loss of 1 - erf(x) where erf is near 1.

## erfcf

Answers 1 - erf(`x`), for a float.

**SYNOPSIS**

```zig
fn erfcf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -900.

**INPUTS**

- `x`: any number.

**RESULT**

erfc(x), from 0 to 2.

**BEHAVIOR**

For a large `x`, where erf(x) is 1 to every digit, the answer still has
its own digits. erfc(-inf) is 2 and erfc(+inf) is +0. An answer too
small to be anything but 0 is +0, with errno ERANGE. A NaN answers a
NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`erfc`, `erf`, `exp`

## erfcl

Answers 1 - erf(`x`), for a long double.

**SYNOPSIS**

```zig
fn erfcl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -904.

**INPUTS**

- `x`: any number.

**RESULT**

erfc(x), from 0 to 2.

**BEHAVIOR**

For a large `x`, where erf(x) is 1 to every digit, the answer still has
its own digits. erfc(-inf) is 2 and erfc(+inf) is +0. An answer too
small to be anything but 0 is +0, with errno ERANGE. A NaN answers a
NaN.

For a double that is from 27.3 on; from 26.6 on the answer is
subnormal, and has fewer good bits the smaller it is.

At the precision of a double the answer is within 4 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`erfc`, `erf`, `exp`

## erff

Answers the error function of `x`, for a float.

**SYNOPSIS**

```zig
fn erff(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -888.

**INPUTS**

- `x`: any number.

**RESULT**

erf(x), from -1 to 1, with the sign of `x`.

**BEHAVIOR**

A zero answers itself, and an infinity 1 with its sign. A NaN answers a
NaN. There is no error.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`erf`, `erfc`, `exp`

## erfl

Answers the error function of `x`, for a long double.

**SYNOPSIS**

```zig
fn erfl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -892.

**INPUTS**

- `x`: any number.

**RESULT**

erf(x), from -1 to 1, with the sign of `x`.

**BEHAVIOR**

A zero answers itself, and an infinity 1 with its sign. A NaN answers a
NaN. There is no error.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`erf`, `erfc`, `exp`

## exp

Answers e to the power `x`.

**SYNOPSIS**

```zig
fn exp(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -668.

**INPUTS**

- `x`: the power.

**RESULT**

e^x, above 0.

**BEHAVIOR**

exp(+-0) is 1, exp(+inf) is +inf and exp(-inf) is +0. An answer too
large for the type is +inf, and one too small to be anything but 0 is
+0, each with errno ERANGE; a subnormal answer sets nothing. A NaN
answers a NaN.

A double overflows for an `x` above 709.78 and is 0 below -745.13.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`exp2`, `expm1`, `log`, `pow`

## exp2

Answers 2 to the power `x`.

**SYNOPSIS**

```zig
fn exp2(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -680.

**INPUTS**

- `x`: the power.

**RESULT**

2^x, above 0.

**BEHAVIOR**

exp2(+-0) is 1, exp2(+inf) is +inf and exp2(-inf) is +0. A whole `x`
answers the power of two exactly. An answer too large for the type is
+inf, and one too small to be anything but 0 is +0, each with errno
ERANGE; a subnormal answer sets nothing. A NaN answers a NaN.

A double overflows for an `x` of 1024 and above and is 0 below -1075.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`exp`, `log2`, `scalbn`, `pow`

## exp2f

Answers 2 to the power `x`, for a float.

**SYNOPSIS**

```zig
fn exp2f(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -684.

**INPUTS**

- `x`: the power.

**RESULT**

2^x, above 0.

**BEHAVIOR**

exp2(+-0) is 1, exp2(+inf) is +inf and exp2(-inf) is +0. A whole `x`
answers the power of two exactly. An answer too large for the type is
+inf, and one too small to be anything but 0 is +0, each with errno
ERANGE; a subnormal answer sets nothing. A NaN answers a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`exp2`, `exp`, `log2`, `scalbn`, `pow`

## exp2l

Answers 2 to the power `x`, for a long double.

**SYNOPSIS**

```zig
fn exp2l(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -688.

**INPUTS**

- `x`: the power.

**RESULT**

2^x, above 0.

**BEHAVIOR**

exp2(+-0) is 1, exp2(+inf) is +inf and exp2(-inf) is +0. A whole `x`
answers the power of two exactly. An answer too large for the type is
+inf, and one too small to be anything but 0 is +0, each with errno
ERANGE; a subnormal answer sets nothing. A NaN answers a NaN.

A double overflows for an `x` of 1024 and above and is 0 below -1075.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`exp2`, `exp`, `log2`, `scalbn`, `pow`

## expf

Answers e to the power `x`, for a float.

**SYNOPSIS**

```zig
fn expf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -672.

**INPUTS**

- `x`: the power.

**RESULT**

e^x, above 0.

**BEHAVIOR**

exp(+-0) is 1, exp(+inf) is +inf and exp(-inf) is +0. An answer too
large for the type is +inf, and one too small to be anything but 0 is
+0, each with errno ERANGE; a subnormal answer sets nothing. A NaN
answers a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`exp`, `exp2`, `expm1`, `log`, `pow`

## expl

Answers e to the power `x`, for a long double.

**SYNOPSIS**

```zig
fn expl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -676.

**INPUTS**

- `x`: the power.

**RESULT**

e^x, above 0.

**BEHAVIOR**

exp(+-0) is 1, exp(+inf) is +inf and exp(-inf) is +0. An answer too
large for the type is +inf, and one too small to be anything but 0 is
+0, each with errno ERANGE; a subnormal answer sets nothing. A NaN
answers a NaN.

A double overflows for an `x` above 709.78 and is 0 below -745.13.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`exp`, `exp2`, `expm1`, `log`, `pow`

## expm1

Answers e to the power `x`, less 1.

**SYNOPSIS**

```zig
fn expm1(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -692.

**INPUTS**

- `x`: the power.

**RESULT**

e^x - 1, above -1.

**BEHAVIOR**

For an `x` near 0, where `exp(x) - 1` loses most of its digits, every
digit of the answer is good. A zero answers itself, expm1(-inf) is -1
and expm1(+inf) is +inf. An answer too large for the type is +inf, with
errno ERANGE. A NaN answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`exp`, `log1p`

## expm1f

Answers e to the power `x`, less 1, for a float.

**SYNOPSIS**

```zig
fn expm1f(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -696.

**INPUTS**

- `x`: the power.

**RESULT**

e^x - 1, above -1.

**BEHAVIOR**

For an `x` near 0, where `exp(x) - 1` loses most of its digits, every
digit of the answer is good. A zero answers itself, expm1(-inf) is -1
and expm1(+inf) is +inf. An answer too large for the type is +inf, with
errno ERANGE. A NaN answers a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`expm1`, `exp`, `log1p`

## expm1l

Answers e to the power `x`, less 1, for a long double.

**SYNOPSIS**

```zig
fn expm1l(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -700.

**INPUTS**

- `x`: the power.

**RESULT**

e^x - 1, above -1.

**BEHAVIOR**

For an `x` near 0, where `exp(x) - 1` loses most of its digits, every
digit of the answer is good. A zero answers itself, expm1(-inf) is -1
and expm1(+inf) is +inf. An answer too large for the type is +inf, with
errno ERANGE. A NaN answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`expm1`, `exp`, `log1p`

## fabs

Answers a number without its sign.

**SYNOPSIS**

```zig
fn fabs(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -848.

**INPUTS**

- `x`: the number.

**RESULT**

The magnitude of `x`.

**BEHAVIOR**

The sign bit is cleared and nothing else done: -0 answers +0, minus
infinity +inf, and a NaN a NaN. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`copysign`, `abs`

## fabsf

Answers a number without its sign, for a float.

**SYNOPSIS**

```zig
fn fabsf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -852.

**INPUTS**

- `x`: the number.

**RESULT**

The magnitude of `x`.

**BEHAVIOR**

The sign bit is cleared and nothing else done: -0 answers +0, minus
infinity +inf, and a NaN a NaN. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fabs`, `copysign`, `abs`

## fabsl

Answers a number without its sign, for a long double.

**SYNOPSIS**

```zig
fn fabsl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -856.

**INPUTS**

- `x`: the number.

**RESULT**

The magnitude of `x`.

**BEHAVIOR**

The sign bit is cleared and nothing else done: -0 answers +0, minus
infinity +inf, and a NaN a NaN. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fabs`, `copysign`, `abs`

## fchdir

Makes the directory a descriptor has open the current one.

**SYNOPSIS**

```zig
fn fchdir(base: *LibCBase, fd: c_int) c_int
```

**SINCE**

1.2. LVO -1596.

**INPUTS**

- `fd`: a directory's descriptor, from `open` or `dirfd`.

**RESULT**

0. -1 with errno EBADF for a number that names nothing, ENOTDIR for
a file or a socket, ENOSYS from a task that is no process.

**BEHAVIOR**

As `chdir`, with a copy of the descriptor's lock (dos's `DupLock`):
the descriptor stays open. A program keeps where it is with
`open(".", O_RDONLY)` and comes back with this.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process alone has a current directory.

**SEE ALSO**

`chdir`, `getcwd`, `dirfd`

## fchmod

Sets the protection of the file a descriptor has open.

**SYNOPSIS**

```zig
fn fchmod(base: *LibCBase, fd: c_int, mode: libc.mode_t) c_int
```

**SINCE**

1.2. LVO -1628.

**INPUTS**

- `fd`: the descriptor of a file or a directory.
- `mode`: the bits, as `chmod` reads them.

**RESULT**

0. -1 with errno EBADF for a number that names nothing, EINVAL for
a socket, a console or a volume's root, or what dos failed with.

**BEHAVIOR**

dos sets protection by name: the open file is examined for the name
it has (`ExamineFH`), the directory it stands in is locked
(`ParentOfFH`), and `SetProtection` called for that name from there
- so the file is found whatever became of the path it was opened
by. Whether a descriptor that is open goes on writing a file made
unwritable is its handler's business: one looks at the bits at each
write, another does not.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`chmod`, `fstat`

## fchown

Sets the user and group numbers kept with the file a descriptor has open.

**SYNOPSIS**

```zig
fn fchown(base: *LibCBase, fd: c_int, owner: libc.uid_t, group: libc.gid_t) c_int
```

**SINCE**

1.2. LVO -1704.

**INPUTS**

- `fd`: a file's descriptor.
- `owner`, `group`: the numbers, as `chown` takes them.

**RESULT**

0. -1 with errno EBADF for a number that names nothing, EINVAL for
a number above 65535.

**BEHAVIOR**

As `chown`, for the name the open file has in its directory
(`ExamineFH`, `ParentOfFH`). What has no name to set an owner by -
a console, NIL:, a socket, a directory's descriptor - answers 0 and
keeps nothing, and so does a file system that keeps no owner: the
numbers mean nothing here, and a program that hands a file it made
to the user it runs as is not stopped for it.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`chown`, `fstat`

## fclose

A stream written out and closed; 0, or EOF when the last write failed.

**SYNOPSIS**

```zig
fn fclose(base: *LibCBase, stream: ?*libc.FILE) c_int
```

**SINCE**

1.0. LVO -372.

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
memory freed. Bytes pushed back and read ahead are dropped. The file
of a stream `tmpfile` made is deleted once it is closed.

A standard stream is written out and has no handle from then on, so
that every later call on it fails with EBADF. Its handle is the
process's and stays open; if `setvbuf` changed how it buffers, it
buffers as before again. A file `freopen` put under a standard
stream is the library's own, and is closed.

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

## fdim

Answers `x` - `y` when `x` is the larger, and +0 otherwise.

**SYNOPSIS**

```zig
fn fdim(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1096.

**INPUTS**

- `x`: the number subtracted from.
- `y`: the number subtracted.

**RESULT**

The difference, 0 or above.

**BEHAVIOR**

A NaN in either argument answers a NaN. A difference too large for the
type is +inf, with errno ERANGE.

The difference is rounded once, as a subtraction is.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmax`, `fmin`, `fabs`

## fdimf

Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a float.

**SYNOPSIS**

```zig
fn fdimf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1100.

**INPUTS**

- `x`: the number subtracted from.
- `y`: the number subtracted.

**RESULT**

The difference, 0 or above.

**BEHAVIOR**

A NaN in either argument answers a NaN. A difference too large for the
type is +inf, with errno ERANGE.

The difference is rounded once, as a subtraction is.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fdim`, `fmax`, `fmin`, `fabs`

## fdiml

Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a long double.

**SYNOPSIS**

```zig
fn fdiml(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1104.

**INPUTS**

- `x`: the number subtracted from.
- `y`: the number subtracted.

**RESULT**

The difference, 0 or above.

**BEHAVIOR**

A NaN in either argument answers a NaN. A difference too large for the
type is +inf, with errno ERANGE.

The difference is rounded once, as a subtraction is.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fdim`, `fmax`, `fmin`, `fabs`

## fdopen

Makes a stream on an open file's descriptor.

**SYNOPSIS**

```zig
fn fdopen(base: *LibCBase, fd: c_int, mode: [*:0]const u8) ?*libc.FILE
```

**SINCE**

1.2. LVO -1572.

**INPUTS**

- `fd`: a file's descriptor.
- `mode`: "r", "w" or "a", and after it "+", "b", both or neither,
  as `fopen` takes it. It must ask for no more than the descriptor
  was opened for.

**RESULT**

The stream. Null with errno EBADF for a number that names nothing,
EINVAL for a mode that is none or that the descriptor does not
allow, EISDIR for a directory, EOPNOTSUPP for a socket, ENOMEM.

**BEHAVIOR**

The stream reads and writes the descriptor's file from where the
descriptor stands. "w" does not empty the file, as `fopen`'s does;
"a" writes at the file's end. The stream borrows the file's handle
and remembers the descriptor: `fclose` writes the stream out and
closes that descriptor, and the file is closed when no other
descriptor (`dup`) has it.

The stream is on the opener's list, as `fopen`'s are: `fflush(NULL)`
writes it out, and closing the library closes it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**OWNERSHIP**

The stream is the opener's until `fclose`.

**BUGS**

A socket has no handle of dos's, and so no stream: EOPNOTSUPP.

**SEE ALSO**

`fileno`, `fopen`, `fclose`, `libc_open`

## feof

Whether a read came to the stream's end.

**SYNOPSIS**

```zig
fn feof(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -416.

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

1.0. LVO -420.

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

1.0. LVO -376.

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

## ffs

Finds the lowest bit set in a number.

**SYNOPSIS**

```zig
fn ffs(base: *LibCBase, number: c_int) c_int
```

**SINCE**

1.1. LVO -224.

**INPUTS**

- `number`: the number.

**RESULT**

1 for a number whose lowest bit is set, 32 for one that has the
highest alone. 0 for 0.

**BEHAVIOR**

The bits are counted from the lowest, which is bit 1.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`abs`

## fgetc

The next byte of a stream, or EOF at its end or on an error.

**SYNOPSIS**

```zig
fn fgetc(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -388.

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

## fgetpos

Notes the place a stream is at.

**SYNOPSIS**

```zig
fn fgetpos(base: *LibCBase, stream: *libc.FILE, place: *libc.fpos_t) c_int
```

**SINCE**

1.1. LVO -484.

**INPUTS**

- `stream`: the stream.
- `place`: told the place.

**RESULT**

0. -1 with errno as `ftell` sets it - ESPIPE for a console, EBADF for
a stream without a handle -, and `place` as it was.

**BEHAVIOR**

The place is what `ftell` answers, in bytes from the file's start: a
multibyte character has no state between its bytes that a place would
have to carry, since the encoding is UTF-8.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`fsetpos`, `ftell`

## fgets

A line read into `buffer`, at most `size` - 1 bytes, its newline kept; null at the end before any byte.

**SYNOPSIS**

```zig
fn fgets(base: *LibCBase, buffer: [*]u8, size: c_int, stream: *libc.FILE) ?[*:0]u8
```

**SINCE**

1.0. LVO -392.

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

## fgetwc

Reads the next wide character of a stream.

**SYNOPSIS**

```zig
fn fgetwc(base: *LibCBase, stream: *libc.FILE) libc.wint_t
```

**SINCE**

1.1. LVO -1400.

**INPUTS**

- `stream`: the stream, opened for reading.

**RESULT**

The character. `WEOF` at the stream's end, the end mark set; on an
error of the file's, the error mark set and errno saying which; and
with the error mark and errno EILSEQ when the bytes are no character,
or the file ends inside one.

**BEHAVIOR**

Bytes are read until they are one character of UTF-8, one to four of
them. A byte that cannot go on a character begun is left to be read
again, so the call after an EILSEQ begins at it; a byte that can begin
none is passed over. The stream becomes a wide one if it had no
orientation. `getwc` is this call under a second name.

A wide character on a stream is its UTF-8: the stream is the same one
the calls of bytes read and write, and the two may be mixed on it.

**CONTEXT**

- Waits: yes: for the file's handler, or for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`getwchar`, `fgetws`, `ungetwc`, `fputwc`, `fgetc`

## fgetws

Reads a line of a stream as wide characters.

**SYNOPSIS**

```zig
fn fgetws(base: *LibCBase, buffer: [*]libc.wchar_t, size: c_int, stream: *libc.FILE) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1416.

**INPUTS**

- `buffer`: where the line goes: `size` wide characters.
- `size`: how many wide characters `buffer` has room for, the NUL
  counted.
- `stream`: the stream, opened for reading.

**RESULT**

`buffer`, holding a wide string. Null when the stream was at its end
before a character was read, `buffer` left as it was; null on an error
- of the file's, or errno EILSEQ for bytes that are no character -,
`buffer` then holding the characters read before it and a NUL; null
for a `size` below 1.

**BEHAVIOR**

`fgets` in wide characters: they are read as `fgetwc` reads them until
`size` - 1 are stored, a newline is, or the stream ends. A NUL is
always put behind them.

**CONTEXT**

- Waits: yes: for the file's handler, or for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`fgetwc`, `fputws`, `fgets`

## fileno

The descriptor of a stream.

**SYNOPSIS**

```zig
fn fileno(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.2. LVO -1568.

**INPUTS**

- `stream`: a stream of the opener's.

**RESULT**

The descriptor. -1 with errno EBADF for a stream that has no file
(one that was closed, a standard stream of a process without that
handle), EMFILE when 1024 descriptors are open, ENOMEM.

**BEHAVIOR**

`stdin`, `stdout` and `stderr` answer 0, 1 and 2 while those are
the handles they are on. A stream `fdopen` made answers the
descriptor it was made of. A stream `fopen` made has no descriptor
until it is asked for: the first `fileno` makes one that borrows
the stream's handle, and every later one answers the same number.
`fclose` closes that descriptor with the stream.

The descriptor and the stream share one handle and so one place in
the file: `fstat`, `fsync`, `isatty` and `ftruncate` on the
descriptor see what the stream wrote, and a `read` or `write` goes
on where the stream is (`posix/_fd.zig`).

**CONTEXT**

- Waits: no.
- Interrupts: no: the table is the opener's.
- Locks: the heap's, when a descriptor is made.
- Process: a Task will do.

**NOTES**

Closing the borrowed descriptor with `close` leaves the stream as
it is; the next `fileno` makes another.

**SEE ALSO**

`fdopen`, `fclose`, `dup2`

## flockfile

Takes a stream for the calling task alone; here it does nothing.

**SYNOPSIS**

```zig
fn flockfile(base: *LibCBase, stream: *libc.FILE) void
```

**SINCE**

1.1. LVO -492.

**INPUTS**

- `stream`: the stream.

**RESULT**

Nothing.

**BEHAVIOR**

POSIX's lock around several calls on one stream. An opener's streams
have no lock: they are one task's at a time, which is the caller's to
see to. So there is nothing to take, and the call is here for the
programs that make it.

**CONTEXT**

- Waits: no.
- Interrupts: safe: it does nothing.
- Locks: none.
- Process: a Task will do.

**NOTES**

`getc_unlocked`, `putc_unlocked`, `getchar_unlocked` and
`putchar_unlocked` are `fgetc`, `fputc`, `getchar` and `putchar` under
a second name, for the same reason.

**SEE ALSO**

`funlockfile`, `ftrylockfile`

## floor

Rounds a number down to a whole number.

**SYNOPSIS**

```zig
fn floor(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -944.

**INPUTS**

- `x`: the number.

**RESULT**

The largest whole number not above `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. There
is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ceil`, `trunc`, `round`, `rint`

## floorf

Rounds a number down to a whole number, for a float.

**SYNOPSIS**

```zig
fn floorf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -948.

**INPUTS**

- `x`: the number.

**RESULT**

The largest whole number not above `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. There
is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`floor`, `ceil`, `trunc`, `round`, `rint`

## floorl

Rounds a number down to a whole number, for a long double.

**SYNOPSIS**

```zig
fn floorl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -952.

**INPUTS**

- `x`: the number.

**RESULT**

The largest whole number not above `x`, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. There
is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`floor`, `ceil`, `trunc`, `round`, `rint`

## fma

Answers `x` * `y` + `z`, rounded once.

**SYNOPSIS**

```zig
fn fma(base: *LibCBase, x: f64, y: f64, z: f64) f64
```

**SINCE**

1.1. LVO -1132.

**INPUTS**

- `x`: one factor.
- `y`: the other factor.
- `z`: the number added.

**RESULT**

x * y + z.

**BEHAVIOR**

The product is not rounded before the sum is made, which `x * y + z` in
C may or may not do. 0 times an infinity, and an infinite product added
to the infinity of the other sign, are domain errors: a NaN, and errno
EDOM. A sum too large for the type is an infinity, with errno ERANGE. A
NaN in any argument answers a NaN.

The answer is the number of the type nearest the true x * y + z.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmod`, `scalbn`

## fmaf

Answers `x` * `y` + `z`, rounded once, for a float.

**SYNOPSIS**

```zig
fn fmaf(base: *LibCBase, x: f32, y: f32, z: f32) f32
```

**SINCE**

1.1. LVO -1136.

**INPUTS**

- `x`: one factor.
- `y`: the other factor.
- `z`: the number added.

**RESULT**

x * y + z.

**BEHAVIOR**

The product is not rounded before the sum is made, which `x * y + z` in
C may or may not do. 0 times an infinity, and an infinite product added
to the infinity of the other sign, are domain errors: a NaN, and errno
EDOM. A sum too large for the type is an infinity, with errno ERANGE. A
NaN in any argument answers a NaN.

The answer is the number of the type nearest the true x * y + z.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fma`, `fmod`, `scalbn`

## fmal

Answers `x` * `y` + `z`, rounded once, for a long double.

**SYNOPSIS**

```zig
fn fmal(base: *LibCBase, x: c_longdouble, y: c_longdouble, z: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1140.

**INPUTS**

- `x`: one factor.
- `y`: the other factor.
- `z`: the number added.

**RESULT**

x * y + z.

**BEHAVIOR**

The product is not rounded before the sum is made, which `x * y + z` in
C may or may not do. 0 times an infinity, and an infinite product added
to the infinity of the other sign, are domain errors: a NaN, and errno
EDOM. A sum too large for the type is an infinity, with errno ERANGE. A
NaN in any argument answers a NaN.

The answer is the number of the type nearest the true x * y + z.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fma`, `fmod`, `scalbn`

## fmax

Answers the larger of two numbers.

**SYNOPSIS**

```zig
fn fmax(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1108.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The larger; of +0 and -0, +0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmin`, `fdim`

## fmaxf

Answers the larger of two numbers, for a float.

**SYNOPSIS**

```zig
fn fmaxf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1112.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The larger; of +0 and -0, +0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmax`, `fmin`, `fdim`

## fmaxl

Answers the larger of two numbers, for a long double.

**SYNOPSIS**

```zig
fn fmaxl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1116.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The larger; of +0 and -0, +0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fmax`, `fmin`, `fdim`

## fmin

Answers the smaller of two numbers.

**SYNOPSIS**

```zig
fn fmin(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1120.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The smaller; of +0 and -0, -0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmax`, `fdim`

## fminf

Answers the smaller of two numbers, for a float.

**SYNOPSIS**

```zig
fn fminf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1124.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The smaller; of +0 and -0, -0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmin`, `fmax`, `fdim`

## fminl

Answers the smaller of two numbers, for a long double.

**SYNOPSIS**

```zig
fn fminl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1128.

**INPUTS**

- `x`: one number.
- `y`: the other.

**RESULT**

The smaller; of +0 and -0, -0.

**BEHAVIOR**

A NaN is taken for missing: when one argument is a NaN the other is
answered, and a NaN only when both are. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fmin`, `fmax`, `fdim`

## fmod

x - n * y, n being x / y cut towards zero: the result has the sign of x and is smaller than y. A NaN when y is 0, x is infinite or either is a NaN.

## fmodf

Answers the remainder of `x` / `y`, the quotient cut towards zero, for a float.

**SYNOPSIS**

```zig
fn fmodf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1020.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.

**RESULT**

x - n * y for the whole n that leaves a remainder with the sign of `x`
and a magnitude below that of `y`.

**BEHAVIOR**

The remainder is exact, whatever the two numbers' sizes. An `x` smaller
than `y` answers itself, and so does any finite `x` for an infinite
`y`; a zero answers itself. A `y` of 0 and an infinite `x` are domain
errors: a NaN, and errno EDOM. A NaN in either argument answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fmod`, `remainder`, `remquo`, `modf`

## fmodl

Answers the remainder of `x` / `y`, the quotient cut towards zero, for a long double.

**SYNOPSIS**

```zig
fn fmodl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1024.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.

**RESULT**

x - n * y for the whole n that leaves a remainder with the sign of `x`
and a magnitude below that of `y`.

**BEHAVIOR**

The remainder is exact, whatever the two numbers' sizes. An `x` smaller
than `y` answers itself, and so does any finite `x` for an infinite
`y`; a zero answers itself. A `y` of 0 and an infinite `x` are domain
errors: a NaN, and errno EDOM. A NaN in either argument answers a NaN.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`fmod`, `remainder`, `remquo`, `modf`

## fopen

A file opened as a stream, by a mode of "r", "w" or "a", with "+", "b" and "x"; null, errno saying why.

**SYNOPSIS**

```zig
fn fopen(base: *LibCBase, name: [*:0]const u8, mode: [*:0]const u8) ?*libc.FILE
```

**SINCE**

1.0. LVO -368.

**INPUTS**

- `name`: the file, as dos.library names one (`Work:dir/file`); a
  name without a device is in the process's current directory.
- `mode`: "r", "w" or "a", and after it "+", "b", both in either
  order, or neither; with "w", an "x" among them or not.

**RESULT**

The stream. Null with errno EINVAL for a mode that is none of these,
ENOMEM when there is no memory for the stream, and otherwise what
dos's `Open` failed with: ENOENT for a file that is not there, EISDIR
for a directory, EBUSY for a file another has for itself, ENODEV for
a device nobody knows. With "w", EACCES for a file whose protection
forbids writing it (and with "+" reading it). With "x", EEXIST for a
name that is there.

**BEHAVIOR**

- "r": a file that is there, to be read from its start (dos's
  MODE_OLDFILE).
- "w": a new file, or one that is there emptied, to be written. On a
  file system the file is opened shared (MODE_READWRITE) and cut to
  nothing (`SetFileSize`), as `open` with O_CREAT and O_TRUNC does;
  a console, NIL:, a pipe or another device that is no file system
  is opened by MODE_NEWFILE, so that a console knows nobody reads
  from it.
- "a": a file that is there or a new one, to be written at its end:
  every write goes to the end the file has then, wherever the stream
  was moved to (MODE_READWRITE).
- "+" lets the stream be read and written both. "r+" neither makes
  nor empties the file; "a+" reads from the file's start until it is
  moved, and still writes at its end.
- "b" changes nothing: a stream gives and takes the file's bytes as
  they are, a text stream too.
- "x" (C11), with "w" alone: the file must not be there - a file, a
  directory or anything else of that name makes the call fail with
  EEXIST and is left as it is. "rx" and "ax" are no modes (EINVAL).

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

- Every file a stream has open is shared, one opened by "w" too
  (since 1.5; before, "w" had it for itself alone, and opening it
  again failed with EBUSY): another stream or a descriptor can open
  and read it while it is written, and finds there what has been
  written out (`fflush`). Only a file another program has opened by
  dos's MODE_NEWFILE is refused, with EBUSY.
- Buffering is dos's: a stream to a console is written out at each
  line's end, any other when its buffer is full, at `fflush` and at
  `fclose`. `setvbuf` changes it.

**BUGS**

- "x" looks for the name and then makes the file, in two calls of
  dos's (`Lock`, `Open`): a file another task makes between the two
  is emptied, where C wants the call to fail. dos has no one call
  that makes a file only when there is none.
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

1.0. LVO -396.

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

1.0. LVO -400.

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

## fputwc

Writes a wide character to a stream.

**SYNOPSIS**

```zig
fn fputwc(base: *LibCBase, character: libc.wchar_t, stream: *libc.FILE) libc.wint_t
```

**SINCE**

1.1. LVO -1408.

**INPUTS**

- `character`: the character: a Unicode code point.
- `stream`: the stream, opened for writing.

**RESULT**

The character. `WEOF` with the stream's error mark set: errno EILSEQ
for a number that is no character, of which nothing is written, and
else what the write failed with.

**BEHAVIOR**

The character's UTF-8 is written, one to four bytes in one piece. The
stream becomes a wide one if it had no orientation. `putwc` is this
call under a second name.

A wide character on a stream is its UTF-8: the stream is the same one
the calls of bytes read and write, and the two may be mixed on it.

**CONTEXT**

- Waits: yes, when dos's buffer is written out: for the file's
  handler.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`putwchar`, `fputws`, `fgetwc`, `fputc`

## fputws

Writes a wide string to a stream.

**SYNOPSIS**

```zig
fn fputws(base: *LibCBase, text: [*:0]const libc.wchar_t, stream: *libc.FILE) c_int
```

**SINCE**

1.1. LVO -1420.

**INPUTS**

- `text`: the wide string.
- `stream`: the stream, opened for writing.

**RESULT**

0 when all of it was written. -1 with the stream's error mark set:
errno EILSEQ when the string holds a number that is no character -
what stands before it was written -, and else what the write failed
with.

**BEHAVIOR**

Each character's UTF-8 is written, the string's NUL not; no newline is
added. The stream becomes a wide one if it had no orientation.

**CONTEXT**

- Waits: yes, when dos's buffer is written out: for the file's
  handler.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`fputwc`, `fgetws`, `fputs`

## fread

Up to `count` items of `size` bytes read; how many whole items were.

**SYNOPSIS**

```zig
fn fread(base: *LibCBase, items: ?*anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
```

**SINCE**

1.0. LVO -380.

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

1.0. LVO -68.

**INPUTS**

- `block`: a block of `malloc`, `calloc`, `realloc` or `strdup`, of
  this base; null does nothing.

**BEHAVIOR**

The block is the heap's again, made one with the free bytes in front
of it and behind it. A block of 32 KiB or more goes back to the
system at once; a region of the heap does when nothing of it is in
use any more, but for one that is kept for the next `malloc`. A
block of another base, one freed before, or an address `malloc`
never answered is not noticed: the heap takes what stands in front
of it for a block's header.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no.
- Locks: the heap's own.
- Process: a Task will do.

**OWNERSHIP**

The block is the heap's again; nothing of it may be used.

**SEE ALSO**

`malloc`, `realloc`

## freeaddrinfo

Gives back a list `getaddrinfo` answered.

**SYNOPSIS**

```zig
fn freeaddrinfo(base: *LibCBase, list: ?*libc.addrinfo) void
```

**SINCE**

1.3. LVO -1792.

**INPUTS**

- `list`: the first entry of a list of `getaddrinfo`'s, or null,
  which does nothing.

**BEHAVIOR**

The stack's `FreeAddrInfo`: every entry, its address and its name
are freed.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The list is gone: nothing of it may be used after.

**SEE ALSO**

`getaddrinfo`

## freopen

A stream closed and opened again on the file `name`, by a mode as `fopen` takes one; the stream, or null with errno, the stream closed.

**SYNOPSIS**

```zig
fn freopen(base: *LibCBase, name: ?[*:0]const u8, mode: [*:0]const u8, stream: *libc.FILE) ?*libc.FILE
```

**SINCE**

1.1. LVO -468.

**INPUTS**

- `name`: the file to open, as `fopen` takes a name. Null for the
  file the stream has now, to be opened again by `mode`.
- `mode`: as `fopen`'s: "r", "w" or "a", with "+", "b" and "x".
- `stream`: a stream of `fopen` or one of the opener's standard
  three; it may be one that was closed, if it is a standard one.

**RESULT**

`stream`, now on the new file. Null with errno, and the stream closed
for good - a stream of `fopen` freed, as `fclose` leaves it:
- EINVAL for a mode that is none;
- EBADF for a stream that is none of the opener's, which is not
  touched, and for a null `name` on a stream without a handle;
- what dos's `NameFromFH` failed with, for a null `name` on a handle
  that has no name;
- what `fopen` fails with for the name and the mode.

**BEHAVIOR**

The stream is closed first, as `fclose` closes it - written out, its
file closed (and deleted, when `tmpfile` made it), the bytes pushed
back dropped - and whether that went well is not looked at. Then the
file is opened as `fopen` opens it and put under the same `FILE`, its
end and error marks clear.

A standard stream keeps being that stream: `stdout` made a file by
`freopen("log", "w", stdout)` is where `printf` writes from then on,
and what `system` starts writes there too. The process's own handle
is not closed - it is the shell's - only left; the new file is the
library's, closed by `fclose` or with the library. The standard error
stream still hands every write on at once.

The stream's descriptors go the stream's way (1.2). A standard
stream's number - 0, 1 or 2 - names the new file from then on, so
`write(1, ...)` goes where `printf` goes. A descriptor `fileno` made
on the handle of a stream of `fopen`'s is closed with that handle. A
stream `fdopen` made closes the descriptor it was made of, and is a
stream of `fopen`'s on the new file.

`name` is a path as `fopen` takes one: POSIX's when the program
switched those on (`libc_posix_paths`).

With a null `name` the file is the one dos names for the stream's
handle (`NameFromFH`), asked before the stream is closed, and opened
again by that name: "w" empties it, as it does a file opened by name.

**CONTEXT**

- Waits: yes: for the files' handlers.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do; errno is then EIO for whatever dos
  refused.

**OWNERSHIP**

The stream stays the opener's. After a failure a stream of `fopen`
is freed and its pointer must not be used again; a standard stream
is closed and may be handed to `freopen` once more.

**NOTES**

- A console, a pipe or another handle without a name cannot be
  opened again by a null `name`: the stream is then closed.
- The process's `Input()` and `Output()` stay what they were: only
  the C library's streams, and the commands `system` runs, see the
  new file.

**SEE ALSO**

`fopen`, `fclose`, `system`

## frexp

Splits a number into a mantissa and a power of two.

**SYNOPSIS**

```zig
fn frexp(base: *LibCBase, x: f64, exponent: *c_int) f64
```

**SINCE**

1.1. LVO -704.

**INPUTS**

- `x`: the number.
- `exponent`: told the power of two.

**RESULT**

The mantissa, with the sign of `x` and a magnitude from 0.5 up to, not
reaching, 1.

**BEHAVIOR**

`x` is the mantissa times 2 to the power told, exactly. A subnormal
number is split as any other. A zero, an infinity and a NaN answer
themselves, with 0 for the exponent. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`scalbn`, `ilogb`, `modf`

## frexpf

Splits a number into a mantissa and a power of two, for a float.

**SYNOPSIS**

```zig
fn frexpf(base: *LibCBase, x: f32, exponent: *c_int) f32
```

**SINCE**

1.1. LVO -708.

**INPUTS**

- `x`: the number.
- `exponent`: told the power of two.

**RESULT**

The mantissa, with the sign of `x` and a magnitude from 0.5 up to, not
reaching, 1.

**BEHAVIOR**

`x` is the mantissa times 2 to the power told, exactly. A subnormal
number is split as any other. A zero, an infinity and a NaN answer
themselves, with 0 for the exponent. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`frexp`, `scalbn`, `ilogb`, `modf`

## frexpl

Splits a number into a mantissa and a power of two, for a long double.

**SYNOPSIS**

```zig
fn frexpl(base: *LibCBase, x: c_longdouble, exponent: *c_int) c_longdouble
```

**SINCE**

1.1. LVO -712.

**INPUTS**

- `x`: the number.
- `exponent`: told the power of two.

**RESULT**

The mantissa, with the sign of `x` and a magnitude from 0.5 up to, not
reaching, 1.

**BEHAVIOR**

`x` is the mantissa times 2 to the power told, exactly. A subnormal
number is split as any other. A zero, an infinity and a NaN answer
themselves, with 0 for the exponent. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`frexp`, `scalbn`, `ilogb`, `modf`

## fseek

The place in a stream set, from its start (SEEK_SET), the place it is at (SEEK_CUR) or its end (SEEK_END); 0, or -1 with errno.

**SYNOPSIS**

```zig
fn fseek(base: *LibCBase, stream: *libc.FILE, offset: c_long, whence: c_int) c_int
```

**SINCE**

1.0. LVO -408.

**INPUTS**

- `stream`: the stream.
- `offset`: how many bytes from the place `whence` names; it may be
  negative.
- `whence`: SEEK_SET for the file's start, SEEK_CUR for the place
  the stream is at, SEEK_END for the file's end.

**RESULT**

0. -1, the stream where it was, with errno:
- EINVAL for another `whence`, for a place before the file's start,
  and for one past its end on a stream that may not be written;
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

A place past the file's end, on a stream that may be written: the
file is made that long first, the new bytes zeros (dos's
`SetFileSize`), and the stream stands at its new end. What is written
there next leaves the gap behind it reading as zeros, as C has it.

After it a stream opened for both ways may be read or written,
whichever was done last. A stream opened by "a" still writes at its
file's end, wherever it was moved to: the move is for reading.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**BUGS**

- The file grows at the seek, where C grows it with the write that
  follows: a stream moved past the end and then closed, or moved
  back, leaves the file longer. dos's `Seek` does not go past the
  end.
- A stream that may only be read is not moved past the end (EINVAL),
  where C lets it stand there and read nothing.

**SEE ALSO**

`ftell`, `ungetc`, `fflush`

## fsetpos

Moves a stream to a place `fgetpos` noted.

**SYNOPSIS**

```zig
fn fsetpos(base: *LibCBase, stream: *libc.FILE, place: *const libc.fpos_t) c_int
```

**SINCE**

1.1. LVO -488.

**INPUTS**

- `stream`: the stream.
- `place`: a place `fgetpos` noted on this stream.

**RESULT**

0. -1 with errno as `fseek` sets it, the stream where it was.

**BEHAVIOR**

`fseek(stream, place, SEEK_SET)`: the end mark is cleared and the
bytes pushed back are dropped.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`fgetpos`, `fseek`

## fstat

Fills in what dos says of the file a descriptor has open.

**SYNOPSIS**

```zig
fn fstat(base: *LibCBase, fd: c_int, info: *libc.stat) c_int
```

**SINCE**

1.2. LVO -1620.

**INPUTS**

- `fd`: the descriptor.
- `info`: what is filled in.

**RESULT**

0. -1, `info` as it was, with errno EBADF for a number that names
nothing, or what dos's `ExamineFH` failed with.

**BEHAVIOR**

A file is examined through its handle (dos's `ExamineFH`), a
directory through its lock, and `info` filled in as `stat` fills
it; the size counts what a stream on the handle has written and not
yet handed on. `st_dev` and `st_ino` are made from the file's name
the first time they are asked for and kept with the descriptor: the
same numbers `stat` answers for that name.

A console, and a handle whose handler examines nothing (NIL:), is a
character device: S_IFCHR, 0666, no size. A socket is S_IFSOCK.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`stat`, `fileno`, `isatty`

## fsync

Has a file's handler write out what it holds.

**SYNOPSIS**

```zig
fn fsync(base: *LibCBase, fd: c_int) c_int
```

**SINCE**

1.2. LVO -1556.

**INPUTS**

- `fd`: the descriptor of a file or a directory.

**RESULT**

0. -1 with errno EBADF for a number that names nothing, EINVAL for
a socket, or what the writing failed with (ENOSPC, EIO).

**BEHAVIOR**

What a stream on the same handle holds to be written goes to the
handler (dos's `Flush`), and the handler is told to write out what
it holds itself (ACTION_FLUSH): a file system writes its blocks to
the medium, as far as the medium's device lets it. A handler that
does not know the packet has nothing to write. For a directory's
descriptor nothing is done.

`fdatasync` is this call under a second name: dos does not tell a
file's bytes from what it keeps about the file.

**CONTEXT**

- Waits: yes: for the file's handler and its medium.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**BUGS**

ACTION_FLUSH is asked of the handler as a whole: it writes out all
its files, not this one alone.

**SEE ALSO**

`write`, `fflush`, `close`

## ftell

The place in a stream, in bytes from its start; -1 with errno when it has none.

**SYNOPSIS**

```zig
fn ftell(base: *LibCBase, stream: *libc.FILE) c_long
```

**SINCE**

1.0. LVO -412.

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

## ftruncate

Makes an open file `length` bytes long.

**SYNOPSIS**

```zig
fn ftruncate(base: *LibCBase, fd: c_int, length: libc.off_t) c_int
```

**SINCE**

1.2. LVO -1560.

**INPUTS**

- `fd`: a file's descriptor, opened to be written.
- `length`: the bytes the file is to have.

**RESULT**

0. -1 with errno EBADF for no descriptor, EINVAL for one opened for
reading alone, a negative length, a socket, or a handler that sets
no sizes (a console, NIL:), EISDIR for a directory, ENOSPC when the
disk has no room to grow it.

**BEHAVIOR**

dos's `SetFileSize`. A file made longer gains zeros. The descriptor
stands where it stood, which may be past the new end.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`truncate`, `lseek`, `libc_open`

## ftrylockfile

Takes a stream for the calling task if no other has it; here it always can.

**SYNOPSIS**

```zig
fn ftrylockfile(base: *LibCBase, stream: *libc.FILE) c_int
```

**SINCE**

1.1. LVO -496.

**INPUTS**

- `stream`: the stream.

**RESULT**

0: the stream is the caller's.

**BEHAVIOR**

As `flockfile`: there is no lock, so there is none another task could
hold.

**CONTEXT**

- Waits: no.
- Interrupts: safe: it does nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`flockfile`, `funlockfile`

## funlockfile

Gives a stream up again after `flockfile`; here it does nothing.

**SYNOPSIS**

```zig
fn funlockfile(base: *LibCBase, stream: *libc.FILE) void
```

**SINCE**

1.1. LVO -500.

**INPUTS**

- `stream`: the stream.

**RESULT**

Nothing.

**BEHAVIOR**

As `flockfile`: there is no lock to give back.

**CONTEXT**

- Waits: no.
- Interrupts: safe: it does nothing.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`flockfile`, `ftrylockfile`

## fwide

Asks for a stream's orientation, and sets it when it has none.

**SYNOPSIS**

```zig
fn fwide(base: *LibCBase, stream: *libc.FILE, mode: c_int) c_int
```

**SINCE**

1.1. LVO -1428.

**INPUTS**

- `stream`: the stream.
- `mode`: above 0 to make it a wide stream, below 0 one of bytes, 0
  only to ask.

**RESULT**

Above 0 for a wide stream, below 0 for one of bytes, 0 for one that
has no orientation, after the call.

**BEHAVIOR**

An orientation once set stays until the stream is closed or `freopen`
has it opened anew. The calls that read and write wide characters set
"wide" on a stream that has none.

**CONTEXT**

- Waits: no.
- Interrupts: safe on a stream no other task uses.
- Locks: none.
- Process: a Task will do.

**BUGS**

The calls that read and write bytes set no orientation: a stream only
they have used answers 0, and can still be made a wide one. Nothing is
refused by an orientation either - wide characters are UTF-8 on every
stream, so the two kinds of call may be mixed, where C leaves that
undefined.

**SEE ALSO**

`fgetwc`, `fputwc`, `freopen`

## fwrite

`count` items of `size` bytes written; how many whole items were.

**SYNOPSIS**

```zig
fn fwrite(base: *LibCBase, items: ?*const anyopaque, size: usize, count: usize, stream: *libc.FILE) usize
```

**SINCE**

1.0. LVO -384.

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

## gai_strerror

Answers the text for a code of `getaddrinfo`'s or `getnameinfo`'s.

**SYNOPSIS**

```zig
fn gai_strerror(base: *LibCBase, code: c_int) [*:0]const u8
```

**SINCE**

1.3. LVO -1796.

**INPUTS**

- `code`: an EAI_* code, or 0.

**RESULT**

The text, in English; "Unknown error" for a number that is no
code.

**BEHAVIOR**

A table of the library's own: the call needs no network.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The text is the library's, never freed and never changed.

**SEE ALSO**

`getaddrinfo`, `getnameinfo`, `strerror`

## getaddrinfo

Finds the addresses of a host and the port of a service, ready for `connect` or `bind`.

**SYNOPSIS**

```zig
fn getaddrinfo(base: *LibCBase, node: ?[*:0]const u8, service: ?[*:0]const u8,
    hints: ?*const libc.addrinfo, result: *?*libc.addrinfo) c_int
```

**SINCE**

1.3. LVO -1788.

**INPUTS**

- `node`: a host's name, or an address as text; null for this
  machine (the loopback address, or every address with AI_PASSIVE).
- `service`: a port as a number in text, or a service's name the
  stack knows; null for port 0.
- `hints`: what is wanted, or null for anything: `ai_family`
  (AF_UNSPEC, AF_INET, AF_INET6), `ai_socktype`, `ai_protocol` and
  `ai_flags` (AI_PASSIVE, AI_CANONNAME, AI_NUMERICHOST,
  AI_NUMERICSERV, AI_V4MAPPED, AI_ALL, AI_ADDRCONFIG). The rest of
  it is zero.
- `result`: where the list's first entry goes.

**RESULT**

0 with the list in `*result`. Otherwise an EAI_* code, which
`gai_strerror` puts into words, and `*result` null: EAI_NONAME,
EAI_AGAIN (no name server answered), EAI_FAIL, EAI_FAMILY,
EAI_SOCKTYPE, EAI_SERVICE, EAI_BADFLAGS, EAI_MEMORY, and EAI_SYSTEM
with errno ENETDOWN when bsdsocket.library cannot be opened.

**BEHAVIOR**

The stack's `GetAddrInfo`. A name is looked for in the hosts file
(`ENVARC:Sys/net/hosts`), then asked of the name servers, each
three times for two seconds: a name nobody answers for takes that
long. An address as text is its own answer and asks nobody. Each
entry has an address of its family with the port in it,
`ai_addrlen` long, for a `socket` of its `ai_family`,
`ai_socktype` and `ai_protocol`.

**CONTEXT**

- Waits: yes: for bsdsocket.library to load, and for the name
  servers.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process, for a name: the hosts file is read. A Task
  will do for an address as text.

**OWNERSHIP**

The list is the stack's memory, the caller's to give back whole
with `freeaddrinfo`.

**NOTES**

`struct addrinfo` has its fields in BSD's order - `ai_canonname`
before `ai_addr` - which a program that names them never notices.

**SEE ALSO**

`freeaddrinfo`, `gai_strerror`, `getnameinfo`, `gethostbyname`,
bsdsocket.library's `GetAddrInfo`

## getchar

Reads the next byte of the standard input.

**SYNOPSIS**

```zig
fn getchar(base: *LibCBase) c_int
```

**SINCE**

1.0. LVO -456.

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

## getcwd

The current directory's whole name.

**SYNOPSIS**

```zig
fn getcwd(base: *LibCBase, buffer: ?[*]u8, size: usize) ?[*:0]u8
```

**SINCE**

1.2. LVO -1600.

**INPUTS**

- `buffer`: where the name goes; null to have one made on the heap.
- `size`: the buffer's bytes; with a null buffer the bytes to make,
  or 0 for as many as the name needs.

**RESULT**

`buffer`, or the heap's block, with the name and its NUL. Null with
errno ERANGE when `size` bytes do not hold it, EINVAL for a buffer
of no bytes, ENOMEM, or what dos failed with.

**BEHAVIOR**

The current directory is locked and named from its volume down
(dos's `NameFromLock`): "Work:dir/sub", in the letters the names
were made with, whatever assign or link led there. With POSIX's
paths on it is "/Work/dir/sub".

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's, for a null buffer.
- Process: a process alone has a current directory.

**OWNERSHIP**

A block made for a null buffer is the caller's, to be freed with
`free`.

**SEE ALSO**

`chdir`, `realpath`, `libc_posix_paths`

## getenv

Answers a variable's value, the process's own or ENV:'s.

**SYNOPSIS**

```zig
fn getenv(base: *LibCBase, name: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -312.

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
gone since answers null, and its copy stays as it was. So does one
the opener took away with `unsetenv`, also when ENV: has a file of
that name; what `setenv` set is the process's local variable, and is
answered as any is.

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

`setenv`, `unsetenv`, `strdup`

## gethostbyname

Finds a host's IPv4 addresses by its name.

**SYNOPSIS**

```zig
fn gethostbyname(base: *LibCBase, name: [*:0]const u8) ?*libc.hostent
```

**SINCE**

1.3. LVO -1804.

**INPUTS**

- `name`: the host's name, or an IPv4 address as dotted text.

**RESULT**

A `hostent`: the name, and up to eight addresses of 4 bytes in
network order (`h_addr_list`, ended by null; `h_addr` is the
first). Null with `h_errno` saying why: HOST_NOT_FOUND, NO_DATA,
TRY_AGAIN, NO_RECOVERY - the last also when bsdsocket.library
cannot be opened.

**BEHAVIOR**

The stack's `GetHostByName`: dotted text is its own answer; a name
is looked for in the hosts file, then asked of the name servers.
errno is not set: `h_errno` is.

**CONTEXT**

- Waits: yes, for the name servers.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process, for a name.

**OWNERSHIP**

The `hostent` is the stack's, one for the opener: the next lookup
writes over it.

**NOTES**

IPv4 alone. `getaddrinfo` finds both families and is the call for
a new program.

**SEE ALSO**

`getaddrinfo`, `libc_h_errno`, bsdsocket.library's `GetHostByName`

## gethostname

Writes the machine's host name.

**SYNOPSIS**

```zig
fn gethostname(base: *LibCBase, name: [*]u8, size: usize) c_int
```

**SINCE**

1.3. LVO -1812.

**INPUTS**

- `name`: where the name and its NUL go.
- `size`: the room there: HOST_NAME_MAX + 1 holds any.

**RESULT**

0. -1 with errno ENAMETOOLONG when the name and its NUL do not
fit; `name` is then untouched.

**BEHAVIOR**

The stack's `GetHostName`: the name in `ENVARC:Sys/net/hostname`,
or "poweros" without one. On a machine whose bsdsocket.library
cannot be opened the name is "localhost".

**CONTEXT**

- Waits: yes: bsdsocket.library is loaded the first time, and the
  name's file read.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process.

**SEE ALSO**

`getaddrinfo`, bsdsocket.library's `GetHostName`

## getnameinfo

Finds the name of the host an address belongs to and of the service at its port, or writes both as numbers.

**SYNOPSIS**

```zig
fn getnameinfo(base: *LibCBase, address: *const libc.sockaddr, length: libc.socklen_t,
    host: ?[*]u8, host_size: libc.socklen_t, service: ?[*]u8, service_size: libc.socklen_t, flags: c_int) c_int
```

**SINCE**

1.3. LVO -1800.

**INPUTS**

- `address`, `length`: a `sockaddr_in` or `sockaddr_in6`.
- `host`, `host_size`: room for the host's name, or null and 0:
  NI_MAXHOST holds any.
- `service`, `service_size`: room for the service's, or null and
  0: NI_MAXSERV holds any.
- `flags`: NI_NUMERICHOST (the address as text, nobody asked),
  NI_NUMERICSERV (the port as a number), NI_NAMEREQD (fail without
  a name), NI_NOFQDN, NI_DGRAM, or'ed.

**RESULT**

0. Otherwise an EAI_* code: EAI_FAMILY, EAI_NONAME, EAI_AGAIN,
EAI_OVERFLOW for a buffer too small, and EAI_SYSTEM with errno
ENETDOWN when bsdsocket.library cannot be opened.

**BEHAVIOR**

The stack's `GetNameInfo`. Without NI_NUMERICHOST the name is
looked for in the hosts file and asked of the name servers; when
there is none, the address as text is the answer, unless
NI_NAMEREQD forbids it.

**CONTEXT**

- Waits: yes, for the name servers, unless NI_NUMERICHOST.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process, for a name; a Task will do with
  NI_NUMERICHOST.

**SEE ALSO**

`getaddrinfo`, `inet_ntop`, `gai_strerror`, bsdsocket.library's
`GetNameInfo`

## getpeername

Answers the address and port of a connected socket's peer.

**SYNOPSIS**

```zig
fn getpeername(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1760.

**INPUTS**

- `fd`: a socket's descriptor.
- `address`: where the address goes.
- `length`: in, the room at `address`; out, the address's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EINVAL, ENOTCONN for a socket
without a peer.

**BEHAVIOR**

The stack's `GetPeerName`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`getsockname`, `connect`, `accept`, bsdsocket.library's
`GetPeerName`

## getpid

A number that stands for the process that opened the library.

**SYNOPSIS**

```zig
fn getpid(base: *LibCBase) libc.pid_t
```

**SINCE**

1.2. LVO -1680.

**RESULT**

The number: above 0, and no other process running has it.

**BEHAVIOR**

A process a shell runs answers its CLI number, the one `Status`
lists it by. Any other task answers a number above 1073741823 made
from the address of its task structure. exec has no process
numbers, and no call takes one: the number is for a program that
wants one in a file's name or a random seed.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`getuid`

## getpwnam

The user called `name`.

**SYNOPSIS**

```zig
fn getpwnam(base: *LibCBase, name: [*:0]const u8) ?*libc.passwd
```

**SINCE**

1.2. LVO -1676.

**INPUTS**

- `name`: the user's name, letter for letter.

**RESULT**

The user, as `getpwuid(0)` answers it, when `name` is its name
(the variable USER, or "root"). Null, errno as it was, for any
other name; null with errno ENOMEM.

**CONTEXT**

- Waits: yes: for ENV:'s handler, when a variable is looked for
  there.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**OWNERSHIP**

The block is the opener's, and filled in anew by the next
`getpwuid` or `getpwnam`.

**SEE ALSO**

`getpwuid`

## getpwuid

The user with the number `uid`.

**SYNOPSIS**

```zig
fn getpwuid(base: *LibCBase, uid: libc.uid_t) ?*libc.passwd
```

**SINCE**

1.2. LVO -1672.

**INPUTS**

- `uid`: the number; 0 is the one user there is.

**RESULT**

The user. Null, errno as it was, for any other number; null with
errno ENOMEM.

**BEHAVIOR**

PowerOS has no users; the library answers one, so that a program
that asks for its home directory finds one:
- `pw_name`: the variable USER (the process's own or ENV:'s), "root"
  without one.
- `pw_uid`, `pw_gid`: 0, as `getuid` answers.
- `pw_dir`: the variable HOME, `SYS:` without one - `/SYS` with
  POSIX's paths on.
- `pw_passwd`, `pw_gecos`, `pw_shell`: empty. The shell is in ROM
  and is no file.

**CONTEXT**

- Waits: yes: for ENV:'s handler, when a variable is looked for
  there.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**OWNERSHIP**

The block is the opener's, and filled in anew by the next
`getpwuid` or `getpwnam`.

**SEE ALSO**

`getpwnam`, `getuid`, `getenv`

## getrusage

Tells what the program has used of the machine: the time since it began as its user time, and zeros for everything else.

**SYNOPSIS**

```zig
fn getrusage(base: *LibCBase, who: c_int, usage: *libc.rusage) c_int
```

**SINCE**

1.4. LVO -1828.

**INPUTS**

- `who`: RUSAGE_SELF (0), the program itself, or RUSAGE_CHILDREN
  (-1), the programs it started and waited for.
- `usage`: told what was used; every field is written.

**RESULT**

0. -1, errno EINVAL and `usage` as it was, for another `who`.

**BEHAVIOR**

For RUSAGE_SELF `ru_utime` is `clock`'s time in seconds and
microseconds: exec's count since the machine came up (`UptimeUs`),
less what it said when this opener opened the library - for a C
program, when it started. Nothing sets that clock, so the difference
of two answers is the time that passed between them. `ru_stime` and
the fourteen counts after it are 0.

For RUSAGE_CHILDREN everything is 0: what `system` started is not
accounted for.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

POSIX has `ru_utime` and `ru_stime` count the processor time the
program used, in its own code and in the system's for it. PowerOS
does not count a task's processor time, so `ru_utime` is the time on
the wall, as `clock`'s is: what the program spent waiting - for a
key, for the disk, for other tasks to have their turn - is counted
in, and nothing is told apart as the system's. A program that
prints "real", "user" and "sys" prints the same time twice and a 0.

The memory used, the faults, the blocks read and written and the
switches of context (`ru_maxrss` to `ru_nivcsw`) are not counted
either: they are 0, which says nothing about the program.

**SEE ALSO**

`clock`, `clock_gettime`, `gettimeofday`

## getsockname

Answers a socket's own address and port.

**SYNOPSIS**

```zig
fn getsockname(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1756.

**INPUTS**

- `fd`: a socket's descriptor.
- `address`: where the address goes: room for a
  `sockaddr_storage` holds any.
- `length`: in, the room at `address`; out, the address's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EINVAL.

**BEHAVIOR**

The stack's `GetSockName`: the port `bind` with port 0, `connect`
or the first datagram sent chose, and the address once the socket
has one. An address that does not fit its room is cut.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`getpeername`, `bind`, bsdsocket.library's `GetSockName`

## getsockopt

Reads one of a socket's options.

**SYNOPSIS**

```zig
fn getsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*anyopaque, length: ?*libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1748.

**INPUTS**

- `fd`: a socket's descriptor.
- `level`, `option`: as `setsockopt` takes them, and SO_ERROR and
  SO_TYPE, which can only be read.
- `value`: where the value goes.
- `length`: in, the room at `value`; out, the value's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, ENOPROTOOPT, EINVAL for a null
pointer or too little room.

**BEHAVIOR**

The stack's `GetSockOpt`. SO_ERROR answers the error that waits on
the socket - why a connection begun without waiting failed, say -
as errno counts it, and takes it off the socket. SO_SNDTIMEO and
SO_RCVTIMEO answer a `struct timeval`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`setsockopt`, `connect`, bsdsocket.library's `GetSockOpt`

## gettimeofday

Tells the time now in seconds since 1 January 1970, 00:00 UTC, and the microseconds of the second begun.

**SYNOPSIS**

```zig
fn gettimeofday(base: *LibCBase, now: ?*libc.timeval, zone: ?*anyopaque) c_int
```

**SINCE**

1.1. LVO -1220.

**INPUTS**

- `now`: told the time; null tells nothing.
- `zone`: not looked at, and nothing is written there.

**RESULT**

0. There is no failure.

**BEHAVIOR**

The clock is `time`'s, read once for both numbers: timer.device's
system time with the zone taken off. It counts microseconds, and
jumps when the clock is set: what measures how long something took
reads `clock_gettime`'s CLOCK_MONOTONIC instead.

**CONTEXT**

- Waits: at an opener's first call for the time, which opens
  timer.device and utility.library; no after that.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**NOTES**

POSIX's second argument was a `struct timezone`, which no system
fills any more and `sys/time.h` here does not declare: the zone is
`localtime`'s to tell (`tm_gmtoff`), or `timezone`'s.

On a machine without timer.device the time is dos's `DateStamp`,
which counts fiftieths of a second.

**SEE ALSO**

`time`, `clock_gettime`, `localtime`

## getuid

The number of the user the program runs as.

**SYNOPSIS**

```zig
fn getuid(base: *LibCBase) libc.uid_t
```

**SINCE**

1.2. LVO -1684.

**RESULT**

0.

**BEHAVIOR**

PowerOS has no users and keeps nobody from anything: everyone is
the one user `getpwuid(0)` describes. `geteuid`, `getgid` and
`getegid` are this call under other names, and answer 0 as well.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**NOTES**

A program that refuses to run as user 0 refuses to run here.

**SEE ALSO**

`getpwuid`, `getpid`

## getwchar

Reads the next wide character of the standard input.

**SYNOPSIS**

```zig
fn getwchar(base: *LibCBase) libc.wint_t
```

**SINCE**

1.1. LVO -1404.

**RESULT**

As `fgetwc`: the character, or `WEOF`.

**BEHAVIOR**

`fgetwc(stdin)`.

**CONTEXT**

- Waits: yes: for the file's handler, or for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`fgetwc`, `putwchar`, `getchar`

## gmtime

Splits a time into year, month, day, hour, minute and second in UTC, in a `tm` the library keeps.

**SYNOPSIS**

```zig
fn gmtime(base: *LibCBase, when: *const libc.time_t) ?*libc.tm
```

**SINCE**

1.1. LVO -1160.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC.

**RESULT**

The opener's `tm`, filled in as `gmtime_r` fills one. Null, errno
EOVERFLOW and the `tm` as it was, when the year is none a `tm` holds.

**BEHAVIOR**

As `gmtime_r`, into the one `tm` of the opener's base.

**CONTEXT**

- Waits: no.
- Interrupts: no: the `tm` is the opener's one.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The `tm` is the base's: it may be read and written, and is not
freed. `gmtime` and `localtime` share it: the next call of either
overwrites what this one answered.

**SEE ALSO**

`gmtime_r`, `localtime`, `timegm`

## gmtime_r

Splits a time into year, month, day, hour, minute and second in UTC.

**SYNOPSIS**

```zig
fn gmtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) ?*libc.tm
```

**SINCE**

1.1. LVO -1168.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC; before it, below
  0.
- `result`: filled in.

**RESULT**

`result`. Null, errno EOVERFLOW and `result` as it was, when the year
is none a `tm` holds - `tm_year`, the year less 1900, is an int: a
time more than two billion years away.

**BEHAVIOR**

The calendar is the Gregorian one, counted backwards before it was
kept, and a day has 86400 seconds: `tm_sec` is never 60. `tm_wday`
and `tm_yday` are filled in, `tm_isdst` is 0, `tm_gmtoff` 0 and
`tm_zone` "UTC".

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`gmtime`, `localtime_r`, `timegm`, `strftime`

## htonl

Turns a 32-bit number from the machine's byte order into the network's, or back.

**SYNOPSIS**

```zig
fn htonl(base: *LibCBase, value: u32) u32
```

**SINCE**

1.3. LVO -1764.

**INPUTS**

- `value`: the number, in one order.

**RESULT**

The number in the other order.

**BEHAVIOR**

The network's order is the most significant byte first. On the
machines this library runs on that is the bytes reversed, and going
back is the same turn: `ntohl` is this call under its second name.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`htons`, `inet_pton`

## htons

Turns a 16-bit number - a port - from the machine's byte order into the network's, or back.

**SYNOPSIS**

```zig
fn htons(base: *LibCBase, value: u16) u16
```

**SINCE**

1.3. LVO -1768.

**INPUTS**

- `value`: the number, in one order.

**RESULT**

The number in the other order.

**BEHAVIOR**

As `htonl`, for two bytes. `ntohs` is this call under its second
name.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`htonl`

## hypot

Answers the square root of x^2 + y^2.

**SYNOPSIS**

```zig
fn hypot(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -860.

**INPUTS**

- `x`: one side.
- `y`: the other side.

**RESULT**

The length, 0 or above.

**BEHAVIOR**

The squares are never formed, so the answer is good where `sqrt(x*x +
y*y)` would overflow or lose everything. An infinity in either argument
answers +inf, a NaN in the other too; otherwise a NaN answers a NaN. A
root too large for the type is +inf, with errno ERANGE.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sqrt`, `atan2`

## hypotf

Answers the square root of x^2 + y^2, for a float.

**SYNOPSIS**

```zig
fn hypotf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -864.

**INPUTS**

- `x`: one side.
- `y`: the other side.

**RESULT**

The length, 0 or above.

**BEHAVIOR**

The squares are never formed, so the answer is good where `sqrt(x*x +
y*y)` would overflow or lose everything. An infinity in either argument
answers +inf, a NaN in the other too; otherwise a NaN answers a NaN. A
root too large for the type is +inf, with errno ERANGE.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`hypot`, `sqrt`, `atan2`

## hypotl

Answers the square root of x^2 + y^2, for a long double.

**SYNOPSIS**

```zig
fn hypotl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -868.

**INPUTS**

- `x`: one side.
- `y`: the other side.

**RESULT**

The length, 0 or above.

**BEHAVIOR**

The squares are never formed, so the answer is good where `sqrt(x*x +
y*y)` would overflow or lose everything. An infinity in either argument
answers +inf, a NaN in the other too; otherwise a NaN answers a NaN. A
root too large for the type is +inf, with errno ERANGE.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`hypot`, `sqrt`, `atan2`

## ilogb

Answers a number's exponent of two, as an int.

**SYNOPSIS**

```zig
fn ilogb(base: *LibCBase, x: f64) c_int
```

**SINCE**

1.1. LVO -716.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1).

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa, below the smallest normal one. What has no exponent is a
domain error, errno EDOM: 0 answers FP_ILOGB0 (INT_MIN), an infinity
INT_MAX, and a NaN FP_ILOGBNAN (INT_MAX).

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`logb`, `frexp`, `scalbn`

## ilogbf

Answers a number's exponent of two, as an int, for a float.

**SYNOPSIS**

```zig
fn ilogbf(base: *LibCBase, x: f32) c_int
```

**SINCE**

1.1. LVO -720.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1).

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa, below the smallest normal one. What has no exponent is a
domain error, errno EDOM: 0 answers FP_ILOGB0 (INT_MIN), an infinity
INT_MAX, and a NaN FP_ILOGBNAN (INT_MAX).

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ilogb`, `logb`, `frexp`, `scalbn`

## ilogbl

Answers a number's exponent of two, as an int, for a long double.

**SYNOPSIS**

```zig
fn ilogbl(base: *LibCBase, x: c_longdouble) c_int
```

**SINCE**

1.1. LVO -724.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1).

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa, below the smallest normal one. What has no exponent is a
domain error, errno EDOM: 0 answers FP_ILOGB0 (INT_MIN), an infinity
INT_MAX, and a NaN FP_ILOGBNAN (INT_MAX).

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is found from that. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`ilogb`, `logb`, `frexp`, `scalbn`

## inet_addr

Reads an IPv4 address from dotted text.

**SYNOPSIS**

```zig
fn inet_addr(base: *LibCBase, text: [*:0]const u8) libc.in_addr_t
```

**SINCE**

1.3. LVO -1780.

**INPUTS**

- `text`: four decimal numbers with dots between.

**RESULT**

The address in network order, as `in_addr.s_addr` holds it.
INADDR_NONE (all bits set) when the text is no address, and when
bsdsocket.library cannot be opened.

**BEHAVIOR**

The stack's `Inet_Addr`. The answer for 255.255.255.255 is the
same as the one for no address: `inet_pton` tells them apart.

**CONTEXT**

- Waits: yes, the first time: bsdsocket.library is loaded.
- Interrupts: no.
- Locks: none.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**NOTES**

Only the four-part decimal form is read: not the shorter, octal
and hex forms other systems' `inet_addr` also takes.

**SEE ALSO**

`inet_pton`, `libc_inet_ntoa`

## inet_ntop

Writes an IPv4 or IPv6 address as text.

**SYNOPSIS**

```zig
fn inet_ntop(base: *LibCBase, family: c_int, address: *const anyopaque, text: [*]u8, size: libc.socklen_t) ?[*:0]const u8
```

**SINCE**

1.3. LVO -1776.

**INPUTS**

- `family`: AF_INET or AF_INET6.
- `address`: an `in_addr` or an `in6_addr`, in network order.
- `text`: where the text goes.
- `size`: the room there: INET_ADDRSTRLEN (16) holds any IPv4
  address, INET6_ADDRSTRLEN (46) any IPv6 one.

**RESULT**

`text`. Null with errno EAFNOSUPPORT for another family, ENOSPC
when the text and its NUL do not fit, ENETDOWN when
bsdsocket.library cannot be opened.

**BEHAVIOR**

The stack's `Inet_NtoP`: IPv4 as four decimal numbers with dots
between; IPv6 in lower case, the longest run of zero groups as
`::`, an IPv4 address mapped into IPv6 with its last 32 bits
dotted.

**CONTEXT**

- Waits: yes, the first time: bsdsocket.library is loaded.
- Interrupts: no.
- Locks: none.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`inet_pton`, `libc_inet_ntoa`, `getnameinfo`

## inet_pton

Reads an IPv4 or IPv6 address from text.

**SYNOPSIS**

```zig
fn inet_pton(base: *LibCBase, family: c_int, text: [*:0]const u8, address: *anyopaque) c_int
```

**SINCE**

1.3. LVO -1772.

**INPUTS**

- `family`: AF_INET or AF_INET6.
- `text`: the address as text.
- `address`: where it goes: an `in_addr` (4 bytes) or an
  `in6_addr` (16), in network order.

**RESULT**

1 with the address written; 0 when the text is no address of the
family, `address` untouched; -1 with errno EAFNOSUPPORT for another
family, ENETDOWN when bsdsocket.library cannot be opened.

**BEHAVIOR**

The stack's `Inet_PtoN`: AF_INET takes four decimal numbers from 0
to 255 with dots between; AF_INET6 eight groups of hex digits, one
run of them written `::`, the last two as a dotted IPv4 address if
the text likes.

**CONTEXT**

- Waits: yes, the first time: bsdsocket.library is loaded.
- Interrupts: no.
- Locks: none.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**NOTES**

The text is read by bsdsocket.library, so the call needs the
library on the disk, though not a network.

**SEE ALSO**

`inet_ntop`, `inet_addr`, `getaddrinfo`

## isalnum

Says whether a character is a letter or a digit of ASCII.

**SYNOPSIS**

```zig
fn isalnum(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -228.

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

1.0. LVO -232.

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

## isatty

Whether a descriptor is a console.

**SYNOPSIS**

```zig
fn isatty(base: *LibCBase, fd: c_int) c_int
```

**SINCE**

1.2. LVO -1552.

**INPUTS**

- `fd`: the descriptor.

**RESULT**

1 for a console. 0 with errno ENOTTY for a file, a directory or a
socket, EBADF for a number that names nothing.

**BEHAVIOR**

What dos's `IsInteractive` said of the handle when the descriptor
was made: a console window, the serial console, a telnet or SSH
session's console.

**CONTEXT**

- Waits: no.
- Interrupts: no: the table is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fileno`, `fstat`

## isblank

Says whether a character is a space or a tab.

**SYNOPSIS**

```zig
fn isblank(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -236.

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

1.0. LVO -240.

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

1.0. LVO -244.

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

1.0. LVO -248.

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

1.0. LVO -252.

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

1.0. LVO -256.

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

1.0. LVO -260.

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

1.0. LVO -264.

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

1.0. LVO -268.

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

## iswalnum

Says whether a wide character is a letter (`iswalpha`) or a digit (`iswdigit`).

**SYNOPSIS**

```zig
fn iswalnum(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1432.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

`iswalpha` or `iswdigit`.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isalnum`

## iswalpha

Says whether a wide character is a letter.

**SYNOPSIS**

```zig
fn iswalpha(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1436.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

ASCII's letters; above ASCII, every letter Unicode has (the categories
Lu, Ll, Lt, Lm, Lo) and the decimal digits of other scripts (Nd),
which are parts of words and which `iswdigit` must not be. A character
above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isalpha`

## iswblank

Says whether a wide character is a space that separates words within a line.

**SYNOPSIS**

```zig
fn iswblank(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1440.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

The space and the tab; above ASCII, Unicode's spaces (Zs) but the
three that do not break a line (U+00A0, U+2007, U+202F). A character
above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isblank`

## iswcntrl

Says whether a wide character is a control character.

**SYNOPSIS**

```zig
fn iswcntrl(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1444.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

U+0000 to U+001F and U+007F; above ASCII, U+0080 to U+009F (Cc) and
the separators of lines and paragraphs (U+2028, U+2029). A character
above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `iscntrl`

## iswctype

Says whether a wide character is in a class `wctype` answered.

**SYNOPSIS**

```zig
fn iswctype(base: *LibCBase, character: libc.wint_t, class: libc.wctype_t) c_int
```

**SINCE**

1.1. LVO -1492.

**INPUTS**

- `character`: a wide character, or `WEOF`.
- `class`: what `wctype` answered.

**RESULT**

Not 0 when it is, 0 when it is not; 0 for a class of 0 and for any
number `wctype` does not answer.

**BEHAVIOR**

`iswctype(c, wctype("alpha"))` is `iswalpha(c)`, and so for each of
the twelve.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wctype`, `towctrans`

## iswdigit

Says whether a wide character is one of the ten digits `0` to `9`.

**SYNOPSIS**

```zig
fn iswdigit(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1448.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

`0` to `9` alone, as C has it: a digit of another script is not one.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isdigit`

## iswgraph

Says whether a wide character is a character that is printed and is no space.

**SYNOPSIS**

```zig
fn iswgraph(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1452.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

ASCII's `!` to `~`; above ASCII, every character there is that is no
control, no separator and no space. A character above ASCII is asked
of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isgraph`

## iswlower

Says whether a wide character is a small letter.

**SYNOPSIS**

```zig
fn iswlower(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1456.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

`a` to `z`; above ASCII, Unicode's small letters (Ll). A character
above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `islower`

## iswprint

Says whether a wide character is a character that is printed, the space among them.

**SYNOPSIS**

```zig
fn iswprint(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1460.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

ASCII's space to `~`; above ASCII, every character there is that is no
control and no separator of lines or paragraphs. A character above
ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isprint`

## iswpunct

Says whether a wide character is punctuation or a symbol.

**SYNOPSIS**

```zig
fn iswpunct(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1464.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

What `iswgraph` has and `iswalnum` has not: ASCII's punctuation, and
above ASCII the punctuation, symbols, marks and numbers that are no
decimal digits. A character above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `ispunct`

## iswspace

Says whether a wide character is white space.

**SYNOPSIS**

```zig
fn iswspace(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1468.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

The space and U+0009 to U+000D; above ASCII, what Unicode calls
White_Space but the three spaces that do not break a line (U+00A0,
U+2007, U+202F). A character above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isspace`

## iswupper

Says whether a wide character is a capital letter.

**SYNOPSIS**

```zig
fn iswupper(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1472.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

`A` to `Z`; above ASCII, Unicode's capitals and its title-case letters
(Lu, Lt). A character above ASCII is asked of unicode.library.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isupper`

## iswxdigit

Says whether a wide character is a hexadecimal digit.

**SYNOPSIS**

```zig
fn iswxdigit(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1476.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
that is no character.

**BEHAVIOR**

`0` to `9`, `a` to `f` and `A` to `F` alone.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctype`, `isxdigit`

## isxdigit

Says whether a character is a hexadecimal digit.

**SYNOPSIS**

```zig
fn isxdigit(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -272.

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

1.0. LVO -320.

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

1.0. LVO -328.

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

## lgamma

log(|Gamma(x)|); `sign` is told the sign of Gamma(x), 1 or -1.

## lgammaf

Answers the natural logarithm of |gamma(`x`)|, for a float.

**SYNOPSIS**

```zig
fn lgammaf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -912.

**INPUTS**

- `x`: any number that is not 0 or a negative whole number.

**RESULT**

log(|gamma(x)|).

**BEHAVIOR**

lgamma(1) and lgamma(2) are +0. 0 and the negative whole numbers are
poles: +inf, and errno ERANGE. An infinity of either sign answers +inf.
An answer too large for the type is +inf, with errno ERANGE. A NaN
answers a NaN.

The sign of gamma(x) is not told: there is no `signgam` and no
`lgamma_r`.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Between the negative whole numbers gamma crosses 1 and -1, and its
logarithm 0: near those places the answer is good to about 1e-16 of 1,
not of itself, so few of its digits are right.

**SEE ALSO**

`lgamma`, `tgamma`, `log`

## lgammal

Answers the natural logarithm of |gamma(`x`)|, for a long double.

**SYNOPSIS**

```zig
fn lgammal(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -916.

**INPUTS**

- `x`: any number that is not 0 or a negative whole number.

**RESULT**

log(|gamma(x)|).

**BEHAVIOR**

lgamma(1) and lgamma(2) are +0. 0 and the negative whole numbers are
poles: +inf, and errno ERANGE. An infinity of either sign answers +inf.
An answer too large for the type is +inf, with errno ERANGE. A NaN
answers a NaN.

The sign of gamma(x) is not told: there is no `signgam` and no
`lgamma_r`.

At the precision of a double the answer is within 3 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`lgamma`, `tgamma`, `log`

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

1.0. LVO -44.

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

1.0. LVO -40.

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

1.0. LVO -36.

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

## libc_fcntl

Asks or changes what a descriptor is, by `command`.

**SYNOPSIS**

```zig
fn libc_fcntl(base: *LibCBase, fd: c_int, command: c_int, argument: usize) c_int
```

**SINCE**

1.2. LVO -1548.

**INPUTS**

- `fd`: the descriptor.
- `command`: F_DUPFD, F_DUPFD_CLOEXEC, F_GETFD, F_SETFD, F_GETFL,
  F_SETFL, F_GETLK, F_SETLK or F_SETLKW.
- `argument`: an `int` for F_DUPFD, F_SETFD and F_SETFL, the address
  of a `struct flock` for the three lock commands, nothing for the
  others.

**RESULT**

What the command answers, below; -1 with errno EBADF for a number
that names nothing, EINVAL for a command that is none.

**BEHAVIOR**

- F_DUPFD: another number for what `fd` has open, the lowest free
  one from `argument` on; the number. F_DUPFD_CLOEXEC sets the new
  number's FD_CLOEXEC as well. EINVAL for an `argument` out of
  range, EMFILE when none is free.
- F_GETFD, F_SETFD: the number's own flag, FD_CLOEXEC. It is kept
  and answered and does nothing: no call here puts another program
  in this one's place.
- F_GETFL: the way the file was opened (O_RDONLY, O_WRONLY, O_RDWR)
  and O_APPEND, O_NONBLOCK, O_SYNC, O_DSYNC. F_SETFL sets O_APPEND
  and O_NONBLOCK from `argument` and leaves the rest; on a socket
  O_NONBLOCK is told to bsdsocket.library.
- F_SETLK: the range of the file the `flock` names locked for
  reading (`l_type` F_RDLCK: others may lock it for reading too) or
  for writing (F_WRLCK: nobody else may lock it), or given back
  (F_UNLCK); 0. EAGAIN when another holds a lock in the way. A range
  is `l_len` bytes from `l_start`, counted from `l_whence`; `l_len`
  0 is to the file's end, however it grows.
- F_SETLKW: as F_SETLK, but it waits until the range is free.
- F_GETLK: whether the lock the `flock` names could be set. If so
  its `l_type` becomes F_UNLCK; if not, `l_type` says what kind of
  lock is in the way, and `l_whence`, `l_start` and `l_len` the range
  that was asked about.

The locks are dos's record locks (`LockRecord`), and keep out other
record locks alone: nobody is kept from reading or writing. They
are the opener's, as POSIX's are a process's: a second descriptor
of the same file is not in the first's way, a range may be locked
again in another kind, cut or given back in parts. They go when the
descriptor they were set through is closed, and with the library.
`posix/_record.zig` says how.

C's `fcntl` is in the program (`sdk/libc/variadic.c`), since it
takes `...`.

**CONTEXT**

- Waits: yes for the lock commands: for the file's handler, and
  F_SETLKW for whoever holds the range.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**BUGS**

- F_GETLK cannot say who holds the lock in the way, nor which bytes
  of the range it covers: `l_pid` is 0 and the range is the one
  asked about. dos tells neither.
- A handler that keeps no record locks (a console, NIL:, FAT)
  answers the three lock commands with ENOLCK.
- F_SETLKW does not notice two programs waiting for each other
  (EDEADLK).
- POSIX gives back every lock of a process on a file when any
  descriptor of that file is closed. Here they go with the
  descriptor they are held through and with one a lock call was
  made through; another descriptor of the same file closes without
  touching them.

**SEE ALSO**

`libc_open`, `dup`, `close`

## libc_h_errno

Answers the address of the opener's `h_errno`.

**SYNOPSIS**

```zig
fn libc_h_errno(base: *LibCBase) *c_int
```

**SINCE**

1.3. LVO -1808.

**RESULT**

Where the number is: HOST_NOT_FOUND, TRY_AGAIN, NO_RECOVERY or
NO_DATA after a `gethostbyname` that found nothing, 0 before the
first.

**BEHAVIOR**

`netdb.h`'s `h_errno` is this call, followed: a number of the
opener's own, as errno is. Only `gethostbyname` sets it.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The number is in the opener's base, there for as long as the
library is open.

**SEE ALSO**

`gethostbyname`, `libc_errno`

## libc_inet_ntoa

Writes an IPv4 address as dotted text, in a buffer of the library's.

**SYNOPSIS**

```zig
fn libc_inet_ntoa(base: *LibCBase, address: libc.in_addr_t) [*:0]const u8
```

**SINCE**

1.3. LVO -1784.

**INPUTS**

- `address`: the address, in network order: an `in_addr`'s
  `s_addr`.

**RESULT**

The text: four numbers from 0 to 255 with dots between. An empty
text when bsdsocket.library cannot be opened.

**BEHAVIOR**

`inet_ntoa` in C takes a `struct in_addr` by value, and how a
struct travels in a call is the C compiler's to know: so
`sdk/libc/variadic.c` has `inet_ntoa`, which takes the number out
and makes this call. The text is the stack's `Inet_NtoA`'s.

**CONTEXT**

- Waits: yes, the first time: bsdsocket.library is loaded.
- Interrupts: no.
- Locks: none.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**OWNERSHIP**

The text is the stack's, one buffer for the opener: the next call
writes over it. `inet_ntop` writes into the caller's own.

**SEE ALSO**

`inet_ntop`, `inet_addr`

## libc_ioctl

Asks or tells a descriptor one of the few things `ioctl` knows.

**SYNOPSIS**

```zig
fn libc_ioctl(base: *LibCBase, fd: c_int, request: c_ulong, argument: ?*anyopaque) c_int
```

**SINCE**

1.3. LVO -1824.

**INPUTS**

- `fd`: the descriptor.
- `request`: FIONBIO or FIONREAD; for a socket also what the
  stack's `IoctlSocket` knows (SIOCATMARK).
- `argument`: an `int`'s address: in for FIONBIO (not 0: the
  descriptor does not wait), out for the others.

**RESULT**

0. -1 with errno EBADF for a number that names nothing, EINVAL for
a null argument or a request a socket does not know, ENOTTY for a
request a file does not know.

**BEHAVIOR**

`ioctl` in C: `sdk/libc/variadic.c` reads the one argument after
the request, a pointer, and makes this call.
- FIONBIO sets or clears O_NONBLOCK, as `fcntl` with F_SETFL does:
  on a socket the stack is told, on a console reads look first
  whether a line waits.
- FIONREAD answers how many bytes a read would get without
  waiting: a socket's as the stack counts them, a file's from
  where the descriptor stands to its end, 0 for what has no
  places (NIL:). For a console it is 1 when a line waits and 0 when
  none does: whether, not how many.

**CONTEXT**

- Waits: for the file's handler, where it asks one.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Task will do for a socket: the one the opener's socket
  calls belong to.

**NOTES**

There are no terminal requests (TIOCGWINSZ and the like): a
console's size is asked of the console.

**SEE ALSO**

`libc_fcntl`, `select`, bsdsocket.library's `IoctlSocket`

## libc_open

Opens a file as a descriptor, by O_* flags.

**SYNOPSIS**

```zig
fn libc_open(base: *LibCBase, path: [*:0]const u8, flags: c_int, mode: libc.mode_t) c_int
```

**SINCE**

1.2. LVO -1508.

**INPUTS**

- `path`: the file (`posix/_path.zig` says how a path is read).
- `flags`: O_RDONLY, O_WRONLY or O_RDWR, and any of O_CREAT, O_EXCL,
  O_TRUNC, O_APPEND, O_NONBLOCK, O_DIRECTORY, O_CLOEXEC. O_SYNC and
  O_DSYNC are kept and change nothing; O_NOCTTY and O_NOFOLLOW are
  ignored.
- `mode`: the protection a file made by O_CREAT gets, less the bits
  of `umask`; not looked at otherwise.

**RESULT**

The descriptor: the lowest number that is free. -1 with errno:
EINVAL for flags that name none of the three ways, EEXIST for
O_CREAT with O_EXCL when the name is taken, ENOENT for a file that
is not there without O_CREAT, EISDIR for a directory opened to be
written, EACCES for a file whose protection forbids the way it is
opened, ENOTDIR for O_DIRECTORY on a file, EMFILE when 1024
descriptors are open, ENOMEM, and otherwise what dos's `Open` failed
with (EBUSY for a file somebody has for itself alone, ENODEV for a
device nobody knows).

**BEHAVIOR**

- Without O_CREAT the file must be there (dos's MODE_OLDFILE). With
  it a file that is not there is made (MODE_READWRITE) and given the
  protection `mode & ~umask` asks for: the user's r, w and x, which
  is all dos keeps.
- O_EXCL with O_CREAT fails when the name is taken.
- O_TRUNC cuts a file that was there to nothing, unless it is
  opened for reading alone.
- O_APPEND makes every `write` go to the end the file has then.
- O_NONBLOCK is kept for F_GETFL; a console's `read` fails with
  EAGAIN instead of waiting for a line. A file is never waited for.
- A directory opened for reading alone gives a descriptor that
  `fstat`, `fsync`, `fchdir` and `close` take, and `read` refuses
  with EISDIR.

The file is shared: it can be opened again while the descriptor is
open, by a descriptor or a stream. C's `open` is in the program
(`sdk/libc/variadic.c`), since it takes `...`: it hands this call
the mode when O_CREAT is among the flags, and 0 otherwise.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do. dos keeps the reason a call failed for a
  process alone, though: from a task that is none errno is EIO,
  whatever went wrong.

**OWNERSHIP**

The descriptor is the opener's until `close`; what is open when the
library is closed is closed with it.

**BUGS**

- O_EXCL looks and then makes: two programs that do so at the same
  moment may both be told they made the file.
- A file made with a mode that takes the user's w away is
  protected from the start: where the handler looks at the bits at
  each write, the descriptor that made it cannot write it either.

**SEE ALSO**

`creat`, `close`, `read`, `write`, `libc_fcntl`, `fdopen`

## libc_posix_paths

Switches POSIX's paths on or off for the opener; what they were.

**SYNOPSIS**

```zig
fn libc_posix_paths(base: *LibCBase, on: c_int) c_int
```

**SINCE**

1.2. LVO -1504.

**INPUTS**

- `on`: not 0 for POSIX's paths, 0 for PowerOS's own.

**RESULT**

1 when POSIX's paths were on before the call, 0 when they were not.

**BEHAVIOR**

An opener starts with PowerOS's paths: a name goes to dos as the
program wrote it (`Work:dir/file`). With POSIX's paths on, every
call that takes a path translates it first - `/Work/dir/file` is
`Work:dir/file`, `/tmp/x` is `T:x`, `/dev/null` is `NIL:`, `.` and
`..` and doubled slashes mean what POSIX says - and every call that
answers a path (`getcwd`, `realpath`, `getpwuid`'s home directory)
answers it in that form. A path with a colon before its first slash
is dos's own and still goes through unchanged. `posix/_path.zig`
has the rules in full.

A C program's start calls this before `main` when the program
defines `int __posix_paths = 1;` in one of its files; C code calls
it as `__libc_posix_paths` (`unistd.h`).

**CONTEXT**

- Waits: no.
- Interrupts: no: the switch is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

The switch is one for the opener: a library of Zig's that carries C
code switches it for all of its callers. `argv` is not translated:
a name a user typed is dos's, and goes through either way.

**SEE ALSO**

`libc_open`, `getcwd`, `realpath`

## libc_print_buffer

Text made by a printf format into `buffer`, cut to `size` with a NUL, each argument asked of `arguments`; the bytes the whole text has.

**SYNOPSIS**

```zig
fn libc_print_buffer(base: *LibCBase, buffer: ?[*]u8, size: usize, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.0. LVO -444.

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
then holds its beginning. -1 with errno EILSEQ when `%lc` or `%ls`
is handed a number that is no character (1.1); `buffer` then holds
what stands before that directive.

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
  (ARG_INT); `s` a string (ARG_POINTER), null written `(null)`;
  with `l`, from 1.1, `c` a wide character (a `wint_t`, ARG_INT)
  and `s` a wide string (ARG_POINTER), written as UTF-8 - width and
  precision count its bytes, and the precision cuts between two
  characters, never inside one; `p`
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

A `long double` is printed from the double it was handed over as,
and `%La` in a double's shape. (Until 1.1 `%lc` and `%ls` took a
byte and a string of bytes, as `%c` and `%s` do.)

**SEE ALSO**

`libc_print_stream`

## libc_print_stream

Text made by a printf format and written to a stream, each argument asked of `arguments`; the bytes written, or below 0 on an error.

**SYNOPSIS**

```zig
fn libc_print_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.0. LVO -440.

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
longer than INT_MAX bytes, of which the beginning was written. -1
with errno EILSEQ when `%lc` or `%ls` is handed a number that is no
character (1.1); what stands before that directive was written, and
the stream's error mark is not set.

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

That of `libc_print_buffer`: a `long double` is printed as the
double it was handed over as. (Until 1.1 `%lc` and `%ls` were `%c`
and `%s`.)

**SEE ALSO**

`libc_print_buffer`, `fwrite`, `fflush`

## libc_quick_exit_handlers

Calls every function `at_quick_exit` was handed, the last first.

**SYNOPSIS**

```zig
fn libc_quick_exit_handlers(base: *LibCBase) void
```

**SINCE**

1.1. LVO -52.

**RESULT**

Nothing.

**BEHAVIOR**

Each function is taken off the list before it is called, so one that
calls `quick_exit` itself has the rest called and is not called again;
a function kept while the others run is called too.

**CONTEXT**

- Waits: whatever the functions do.
- Interrupts: no.
- Locks: none.
- Process: the opener's, on the stack the caller is on.

**NOTES**

For the SDK's start: `quick_exit` calls it and then leaves the program
as `_Exit` does. Under the C name `__libc_quick_exit_handlers`.

**SEE ALSO**

`at_quick_exit`, `libc_exit_handlers`

## libc_scan_buffer

Reads a string by a scanf format, each item stored where the next of `arguments` points.

**SYNOPSIS**

```zig
fn libc_scan_buffer(base: *LibCBase, text: [*:0]const u8, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.1. LVO -504.

**INPUTS**

- `text`: the string read.
- `format`: the format, as C's `scanf` reads one.
- `arguments`: where the format's arguments come from: its `next` is
  called once for each directive that stores, in the format's order,
  always for a pointer (ARG_POINTER).

**RESULT**

How many items were stored: fewer than the format has directives when
the input did not match one of them (the walk ends at the first that
fails, the byte that did not fit left unread), and 0 when the first
did not. `EOF` when the input ended, or could not be read, before any
item was stored.

**BEHAVIOR**

C's `vsscanf`. The format is walked once: as well; percent sign, with
white space before it passed over; asked for), a width (the most bytes
of input the item may take), a length and a conversion, all but the
last left out at will.
- white space in it passes over all the white space the input has
  next, none
- any other byte must be the input's next byte, which is taken; `%%`
  is a
- a directive is `%`, then a `*` (read and store nothing: no argument
  is

The conversions, each storing where the next argument points
(ARG_POINTER): `0` 8, else 10); `u` decimal, `o` octal, `x` `X`
hexadecimal with `0x` or without - into an `int`, or by the length a
`char` (`hh`), a `short` (`h`), a `long` (`l`) or 64 bits (`ll`, `j`,
`z`, `t`, `L`). A sign may stand in front of each. A number too large
is stored as the largest of its sign, cut to the width asked for. or
hexadecimal, `inf`, `infinity`, `nan`, `nan(...)` - into a `float`,
with `l` a `double`, with `L` a `long double`; rounded once, to the
nearest. array of `char`; no NUL is added. `s` a run of bytes that are
no white space, and a NUL. `[` a run of the bytes named up to the `]`,
and a NUL: `^` first names the bytes not wanted, a `]` first of the
names is one of them, and `a-z` is every byte from `a` to `z`. as
UTF-8, the width still counts bytes, and a scanset still names bytes.
length names; it reads nothing and is not counted in the answer.
- `d` a decimal whole number; `i` one in the base its prefix names
  (`0x` 16,
- `a` `e` `f` `g`, and their capitals: a number as `strtod` reads one
  - decimal
- `c` exactly as many bytes as the width says, one without a width,
  into an
- with `l`, `c`, `s` and `[` store wide characters: the bytes taken
  are read
- `p` a pointer as printf's `%p` writes one: hexadecimal, or `(nil)`.
- `n` stores how many bytes of input were taken so far, in the type
  the

White space of the input is passed over before every conversion but
`c`, `[` and `n`. An item is the longest run of input that is what the
conversion reads, or the beginning of it; one byte past it is looked
at and no more, so `1e+x` under `%f` and `0xg` under `%x` are no
numbers - the walk ends there with the `x` and the `g` unread, where
`strtod` and `strtol` would step back and read a `1` and a `0`.

The string's NUL is the input's end. With "%s" and "%[" the caller
says how much room there is by a width: without one a long input
writes past the array.

**CONTEXT**

- Waits: no, unless `arguments.next` does.
- Interrupts: safe as far as `arguments.next` is; errno is the
  opener's, and a floating-point number of more than 127 bytes takes a
  block of the opener's heap for the time of the call.
- Locks: none.
- Process: a Task will do.

**NOTES**

- A conversion C does not know, `%` and a width alone, and a scanset
  without its `]` end the walk as input that does not match does.
- A null pointer among the arguments is stored nothing, and its item
  is counted all the same.
- POSIX's `%m...` (a buffer allocated by the call) and `%1$...`
  (arguments by number) are not read: both end the walk.
- It uses under a kilobyte of stack.

**BUGS**

- A `long double` (`%Lf`) is computed as a double: digits past a
  double's precision are lost.
- A whole number that does not fit sets no errno, and neither does a
  floating-point number out of range: it is stored as `strtod` answers
  it, an infinity or 0.

**SEE ALSO**

`libc_scan_stream`, `libc_print_buffer`, `strtol`, `strtod`

## libc_scan_stream

Reads a stream by a scanf format, each item stored where the next of `arguments` points.

**SYNOPSIS**

```zig
fn libc_scan_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) c_int
```

**SINCE**

1.1. LVO -508.

**INPUTS**

- `stream`: a stream that may be read.
- `format`: the format, as C's `scanf` reads one; `libc_scan_buffer`
  says what a directive may be.
- `arguments`: where the format's arguments come from: its `next` is
  called once for each directive that stores, in the format's order,
  always for a pointer (ARG_POINTER).

**RESULT**

How many items were stored: fewer than the format has directives when
the input did not match one of them (the walk ends at the first that
fails, the byte that did not fit left unread), and 0 when the first
did not. `EOF` when the input ended, or could not be read, before any
item was stored. `EOF` with the stream's error mark and errno EBADF
for a stream that may not be read or has no handle; no argument is
asked for then.

**BEHAVIOR**

C's `vfscanf`. The stream's bytes are read as `fgetc` reads them and
matched against the format as `libc_scan_buffer` matches a string's.
The one byte looked at past the last item is pushed back as by
`ungetc`, so the next read begins at it: after "%d" has read `42` from
a line, the newline is still to come. At the stream's end its end mark
is set, on an error of the file's its error mark; bytes that are no
UTF-8 under `%lc`, `%ls` or `%l[` set errno EILSEQ and no mark.

**CONTEXT**

- Waits: yes: for the file's handler, or for someone to type.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**NOTES**

- White space at a format's end reads on until a byte that is none
  comes: on a console, `scanf("%d\n", ...)` waits for the line after
  the number.
- It uses under a kilobyte of stack.

**BUGS**

Those of `libc_scan_buffer`.

**SEE ALSO**

`libc_scan_buffer`, `libc_print_stream`, `fgetc`, `ungetc`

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

## libc_timezone

Answers the address of the opener's `tzname`, `timezone` and `daylight`.

**SYNOPSIS**

```zig
fn libc_timezone(base: *LibCBase) *libc.TimeZone
```

**SINCE**

1.1. LVO -1224.

**RESULT**

The address, the same for as long as the base is open.

**BEHAVIOR**

C has the three as variables of the program. They are the opener's
here, kept in its base, and `time.h` makes each name a look through
this address: `tzname` the two names, `timezone` the seconds west of
UTC in standard time, `daylight` whether there is a summer time.
`tzset` fills them in; when the zone was never read, this call reads
it first, so what is found there is never empty.

**CONTEXT**

- Waits: at the opener's first call that needs the zone, which
  reads it; no after that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file the zone is read
  from.

**OWNERSHIP**

The three are the base's, and go with it at `CloseLibrary`. A
program reads them; what it writes there is overwritten by the next
`tzset` and changes nothing about how times are told.

**SEE ALSO**

`tzset`, `localtime_r`

## libc_way_out

Hands the library the function that ends the opener's program, for a signal's default action to end it through.

**SYNOPSIS**

```zig
fn libc_way_out(base: *LibCBase, way: ?libc.LeaveFn) void
```

**SINCE**

1.1. LVO -1244.

**INPUTS**

- `way`: a function that is called with the program's return code
  and does not come back; null takes the way out away again.

**BEHAVIOR**

A library cannot leave a program: that is a jump back to where the
program's `main` was called, which only the program's start can
make. The start of a C program (`sdk/libc/start.zig`) hands its
`_Exit` over with this call before `main` runs. From then on the
default action of a signal ends the program through it - `raise`,
`abort`, and Ctrl-C, which the library looks for in this opener's
stream reads and writes and in its waits once it has a way out.

The library calls `way` on the task that raised the signal, with
nothing of its own held, and at most once.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The function stays the opener's. It has to be there to call until
the library is closed or another is handed over.

**NOTES**

Not a call of C's: the SDK's start makes it. An opener that makes
none - C code inside a library - keeps its task's Ctrl-C to itself
and has no default action: `raise` answers -1 there.

**SEE ALSO**

`signal`, `raise`

## link

Gives a file a second name: a hard link.

**SYNOPSIS**

```zig
fn link(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) c_int
```

**SINCE**

1.2. LVO -1604.

**INPUTS**

- `from`: the file.
- `to`: the name it is to have as well, on the same volume.

**RESULT**

0. -1 with errno ENOENT when `from` is not there, EEXIST when `to`
is, EXDEV for two volumes, EPERM when the file system has no hard
links (the RAM disk, FAT) or none to a directory.

**BEHAVIOR**

dos's `MakeLink` with a lock on `from`. Either name opens the file,
which stays until its last name is deleted.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`symlink`, `unlink`

## listen

Makes a bound stream socket a listener.

**SYNOPSIS**

```zig
fn listen(base: *LibCBase, fd: c_int, backlog: c_int) c_int
```

**SINCE**

1.3. LVO -1720.

**INPUTS**

- `fd`: a stream socket's descriptor, bound.
- `backlog`: how many connections may wait to be accepted; the
  stack keeps at most SOMAXCONN.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EOPNOTSUPP for a socket that is
no stream socket, EINVAL, EADDRINUSE.

**BEHAVIOR**

The stack's `Listen`. Connections that come are taken up to the
backlog and wait for `accept`; `select` and `poll` say the listener
is readable while one waits.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`bind`, `accept`, bsdsocket.library's `Listen`

## localeconv

Answers how the locale writes numbers and money: the "C" locale's way.

**SYNOPSIS**

```zig
fn localeconv(base: *LibCBase) *const libc.lconv
```

**SINCE**

1.1. LVO -1232.

**RESULT**

The address of a `lconv`, the same at every call.

**BEHAVIOR**

`decimal_point` is "."; every other text is empty, and every number
CHAR_MAX: the "C" locale groups no digits and says nothing about
money. That is how `printf` and `strtod` write and read a number,
whatever the user's country.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The `lconv` and its texts are the library's, one for all its
openers: read them, and write nothing there. They stay until the
library is closed.

**NOTES**

CHAR_MAX is 255 on AArch64 and RISC-V, where a `char` has no sign,
and 127 on x86-64.

**SEE ALSO**

`setlocale`

## localtime

Splits a time into year, month, day, hour, minute and second in the local zone, in a `tm` the library keeps.

**SYNOPSIS**

```zig
fn localtime(base: *LibCBase, when: *const libc.time_t) ?*libc.tm
```

**SINCE**

1.1. LVO -1164.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC.

**RESULT**

The opener's `tm`, filled in as `localtime_r` fills one. Null, errno
EOVERFLOW and the `tm` as it was, when the year is none a `tm` holds.

**BEHAVIOR**

As `localtime_r`, into the one `tm` of the opener's base.

**CONTEXT**

- Waits: at the opener's first call, which reads the zone; no after
  that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file the zone is read
  from.

**OWNERSHIP**

The `tm` is the base's: it may be read and written, and is not
freed. `gmtime` and `localtime` share it: the next call of either
overwrites what this one answered.

**SEE ALSO**

`localtime_r`, `gmtime`, `mktime`, `tzset`

## localtime_r

Splits a time into year, month, day, hour, minute and second in the local zone.

**SYNOPSIS**

```zig
fn localtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) ?*libc.tm
```

**SINCE**

1.1. LVO -1172.

**INPUTS**

- `when`: seconds since 1 January 1970, 00:00 UTC.
- `result`: filled in.

**RESULT**

`result`. Null, errno EOVERFLOW and `result` as it was, when the year
is none a `tm` holds.

**BEHAVIOR**

The zone is the opener's, read at the first call that needs it and
again at each `tzset`: the variable `TZ` when it holds a POSIX rule,
else the system's rule in `ENV:Sys/timezone`, else what
utility.library says the clock's zone is at that moment. The rule's
summer time holds for every year asked about, the ones before it was
made among them.

`tm_isdst` is 1 in the zone's summer time and 0 otherwise.
`tm_gmtoff` is how many seconds the zone is east of UTC at that
moment, and `tm_zone` its name then: the same text `tzname` has.

**CONTEXT**

- Waits: at the opener's first call, which reads the zone (a
  variable, a file of ENV:); no after that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file; to a Task the
  zone is utility.library's.

**OWNERSHIP**

`tm_zone` points into the opener's base: it is text until the
library is closed, and may say another name after a `tzset`.

**NOTES**

A `TZ` changed while the program runs is not seen until the program
calls `tzset`: the zone is not read again at every call.

**SEE ALSO**

`localtime`, `gmtime_r`, `mktime`, `tzset`, `strftime`

## log

Answers the natural logarithm of `x`.

**SYNOPSIS**

```zig
fn log(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -728.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power e is raised to for `x`.

**BEHAVIOR**

log(1) is +0 and log(+inf) is +inf. 0 of either sign is a pole: minus
infinity, and errno ERANGE. An `x` below 0, minus infinity among them,
is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log10`, `log2`, `log1p`, `exp`

## log10

Answers the logarithm of `x` to base 10.

**SYNOPSIS**

```zig
fn log10(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -740.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 10 is raised to for `x`.

**BEHAVIOR**

log10(1) is +0 and log10(+inf) is +inf. 0 of either sign is a pole:
minus infinity, and errno ERANGE. An `x` below 0, minus infinity among
them, is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log`, `log2`, `pow`

## log10f

Answers the logarithm of `x` to base 10, for a float.

**SYNOPSIS**

```zig
fn log10f(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -744.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 10 is raised to for `x`.

**BEHAVIOR**

log10(1) is +0 and log10(+inf) is +inf. 0 of either sign is a pole:
minus infinity, and errno ERANGE. An `x` below 0, minus infinity among
them, is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log10`, `log`, `log2`, `pow`

## log10l

Answers the logarithm of `x` to base 10, for a long double.

**SYNOPSIS**

```zig
fn log10l(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -748.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 10 is raised to for `x`.

**BEHAVIOR**

log10(1) is +0 and log10(+inf) is +inf. 0 of either sign is a pole:
minus infinity, and errno ERANGE. An `x` below 0, minus infinity among
them, is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`log10`, `log`, `log2`, `pow`

## log1p

Answers the natural logarithm of 1 + `x`.

**SYNOPSIS**

```zig
fn log1p(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -764.

**INPUTS**

- `x`: a number above -1.

**RESULT**

log(1 + x).

**BEHAVIOR**

For an `x` near 0, where `1 + x` loses most of its digits, every digit
of the answer is good. A zero answers itself and log1p(+inf) is +inf.
-1 is a pole: minus infinity, and errno ERANGE. An `x` below -1, minus
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log`, `expm1`

## log1pf

Answers the natural logarithm of 1 + `x`, for a float.

**SYNOPSIS**

```zig
fn log1pf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -768.

**INPUTS**

- `x`: a number above -1.

**RESULT**

log(1 + x).

**BEHAVIOR**

For an `x` near 0, where `1 + x` loses most of its digits, every digit
of the answer is good. A zero answers itself and log1p(+inf) is +inf.
-1 is a pole: minus infinity, and errno ERANGE. An `x` below -1, minus
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log1p`, `log`, `expm1`

## log1pl

Answers the natural logarithm of 1 + `x`, for a long double.

**SYNOPSIS**

```zig
fn log1pl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -772.

**INPUTS**

- `x`: a number above -1.

**RESULT**

log(1 + x).

**BEHAVIOR**

For an `x` near 0, where `1 + x` loses most of its digits, every digit
of the answer is good. A zero answers itself and log1p(+inf) is +inf.
-1 is a pole: minus infinity, and errno ERANGE. An `x` below -1, minus
infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`log1p`, `log`, `expm1`

## log2

Answers the logarithm of `x` to base 2.

**SYNOPSIS**

```zig
fn log2(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -752.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 2 is raised to for `x`.

**BEHAVIOR**

log2(1) is +0 and log2(+inf) is +inf; a power of two answers its
exponent exactly. 0 of either sign is a pole: minus infinity, and errno
ERANGE. An `x` below 0, minus infinity among them, is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log`, `log10`, `exp2`, `logb`

## log2f

Answers the logarithm of `x` to base 2, for a float.

**SYNOPSIS**

```zig
fn log2f(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -756.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 2 is raised to for `x`.

**BEHAVIOR**

log2(1) is +0 and log2(+inf) is +inf; a power of two answers its
exponent exactly. 0 of either sign is a pole: minus infinity, and errno
ERANGE. An `x` below 0, minus infinity among them, is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log2`, `log`, `log10`, `exp2`, `logb`

## log2l

Answers the logarithm of `x` to base 2, for a long double.

**SYNOPSIS**

```zig
fn log2l(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -760.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power 2 is raised to for `x`.

**BEHAVIOR**

log2(1) is +0 and log2(+inf) is +inf; a power of two answers its
exponent exactly. 0 of either sign is a pole: minus infinity, and errno
ERANGE. An `x` below 0, minus infinity among them, is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`log2`, `log`, `log10`, `exp2`, `logb`

## logb

Answers a number's exponent of two, as a floating-point number.

**SYNOPSIS**

```zig
fn logb(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -776.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1),
a whole number.

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa. 0 of either sign is a pole: minus infinity, and errno ERANGE.
An infinity of either sign answers +inf. A NaN answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`ilogb`, `frexp`, `log2`

## logbf

Answers a number's exponent of two, as a floating-point number, for a float.

**SYNOPSIS**

```zig
fn logbf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -780.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1),
a whole number.

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa. 0 of either sign is a pole: minus infinity, and errno ERANGE.
An infinity of either sign answers +inf. A NaN answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`logb`, `ilogb`, `frexp`, `log2`

## logbl

Answers a number's exponent of two, as a floating-point number, for a long double.

**SYNOPSIS**

```zig
fn logbl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -784.

**INPUTS**

- `x`: the number.

**RESULT**

The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1),
a whole number.

**BEHAVIOR**

A subnormal number answers the exponent it would have with a whole
mantissa. 0 of either sign is a pole: minus infinity, and errno ERANGE.
An infinity of either sign answers +inf. A NaN answers a NaN.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`logb`, `ilogb`, `frexp`, `log2`

## logf

Answers the natural logarithm of `x`, for a float.

**SYNOPSIS**

```zig
fn logf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -732.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power e is raised to for `x`.

**BEHAVIOR**

log(1) is +0 and log(+inf) is +inf. 0 of either sign is a pole: minus
infinity, and errno ERANGE. An `x` below 0, minus infinity among them,
is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`log`, `log10`, `log2`, `log1p`, `exp`

## logl

Answers the natural logarithm of `x`, for a long double.

**SYNOPSIS**

```zig
fn logl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -736.

**INPUTS**

- `x`: a number above 0.

**RESULT**

The power e is raised to for `x`.

**BEHAVIOR**

log(1) is +0 and log(+inf) is +inf. 0 of either sign is a pole: minus
infinity, and errno ERANGE. An `x` below 0, minus infinity among them,
is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`log`, `log10`, `log2`, `log1p`, `exp`

## lrint

Rounds a number to the nearest whole number, a half to the even one, as a long.

**SYNOPSIS**

```zig
fn lrint(base: *LibCBase, x: f64) c_long
```

**SINCE**

1.1. LVO -992.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4, as `rint` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llrint` is this call under its other name: a long long is as wide as a
long.

**SEE ALSO**

`rint`, `lround`

## lrintf

Rounds a number to the nearest whole number, a half to the even one, as a long, for a float.

**SYNOPSIS**

```zig
fn lrintf(base: *LibCBase, x: f32) c_long
```

**SINCE**

1.1. LVO -996.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4, as `rint` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llrintf` is this call under its other name: a long long is as wide as
a long.

**SEE ALSO**

`lrint`, `rint`, `lround`

## lrintl

Rounds a number to the nearest whole number, a half to the even one, as a long, for a long double.

**SYNOPSIS**

```zig
fn lrintl(base: *LibCBase, x: c_longdouble) c_long
```

**SINCE**

1.1. LVO -1000.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4, as `rint` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llrintl` is this call under its other name: a long long is as wide as
a long.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is found from that. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`lrint`, `rint`, `lround`

## lround

Rounds a number to the nearest whole number, a half away from zero, as a long.

**SYNOPSIS**

```zig
fn lround(base: *LibCBase, x: f64) c_long
```

**SINCE**

1.1. LVO -1004.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3, as `round` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llround` is this call under its other name: a long long is as wide as
a long.

**SEE ALSO**

`round`, `lrint`

## lroundf

Rounds a number to the nearest whole number, a half away from zero, as a long, for a float.

**SYNOPSIS**

```zig
fn lroundf(base: *LibCBase, x: f32) c_long
```

**SINCE**

1.1. LVO -1008.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3, as `round` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llroundf` is this call under its other name: a long long is as wide as
a long.

**SEE ALSO**

`lround`, `round`, `lrint`

## lroundl

Rounds a number to the nearest whole number, a half away from zero, as a long, for a long double.

**SYNOPSIS**

```zig
fn lroundl(base: *LibCBase, x: c_longdouble) c_long
```

**SINCE**

1.1. LVO -1012.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3, as `round` rounds. A number beyond a
long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
answer open there.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`llroundl` is this call under its other name: a long long is as wide as
a long.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is found from that. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`lround`, `round`, `lrint`

## lseek

Moves a descriptor in its file; where it stands then.

**SYNOPSIS**

```zig
fn lseek(base: *LibCBase, fd: c_int, offset: libc.off_t, whence: c_int) libc.off_t
```

**SINCE**

1.2. LVO -1528.

**INPUTS**

- `fd`: a file's descriptor.
- `offset`: the bytes to count, which may be negative.
- `whence`: from the file's start (SEEK_SET), from where the
  descriptor stands (SEEK_CUR) or from the file's end (SEEK_END).

**RESULT**

The place, in bytes from the file's start. -1 with errno EBADF for
no descriptor, ESPIPE for a console, a socket or a handler that
knows no places, EISDIR for a directory, EINVAL for a `whence` that
is none or a place before the file's start, EOVERFLOW for one no
`off_t` holds. The descriptor stands where it stood then.

**BEHAVIOR**

dos's `Seek`. A place past the file's end is allowed, as POSIX has
it, though dos has none: the descriptor remembers it, a `read`
there answers 0, and the next `write` grows the file to it first,
the gap filled with zeros. `lseek(fd, 0, SEEK_CUR)` asks the place
and moves nothing.

A stream on the same handle moves with the descriptor, and gives
back what it read ahead first.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`read`, `write`, `pread`, `ftruncate`

## malloc

Takes a block of memory from the opener's heap.

**SYNOPSIS**

```zig
fn malloc(base: *LibCBase, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `size`: how many bytes; 0 gets a block of no bytes, with an address
  of its own.

**RESULT**

The block, aligned to 16 bytes, its content whatever it was. Null,
errno ENOMEM, when there is no memory.

**BEHAVIOR**

The heap is the base's own (`memory/_heap.zig`): a block is cut out
of a region - 64 KiB the first, later ones up to 1 MiB - taken from
an exec pool the base was opened with, and one of 32 KiB or more is
memory of its own. A free block that is long enough is found in a
time that does not grow with the heap: a program may keep hundreds
of thousands of blocks.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the heap's own, so two tasks may share a base's heap.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `free` or `realloc` takes it; what is still out
when the library is closed goes with the heap.

**SEE ALSO**

`calloc`, `realloc`, `free`

## mblen

Says how many bytes the multibyte character at `text` takes.

**SYNOPSIS**

```zig
fn mblen(base: *LibCBase, text: ?[*]const u8, most: usize) c_int
```

**SINCE**

1.1. LVO -1248.

**INPUTS**

- `text`: the bytes; null to ask whether the encoding has shift
  states.
- `most`: how many bytes may be looked at.

**RESULT**

The bytes the character takes, 1 to 4; 0 when it is the NUL character.
-1 with errno EILSEQ when the bytes are no character, or are the
beginning of one that `most` cuts short - `most` 0 among them. For a
null `text`: 0, UTF-8 has no shift states.

**BEHAVIOR**

`mbtowc` without a place to store the character. The encoding is
UTF-8, in every locale, and only its well-formed sequences are
characters: no longer form of a character that has a shorter one, no
half of a UTF-16 pair, nothing above U+10FFFF. Each call begins
between two characters: nothing is kept from the call before.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbtowc`, `mbrlen`

## mbrlen

Says how many bytes the next multibyte character takes, gone on from a state.

**SYNOPSIS**

```zig
fn mbrlen(base: *LibCBase, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) usize
```

**SINCE**

1.1. LVO -1280.

**INPUTS**

- `text`: the bytes; null stands for the empty string.
- `most`: how many bytes may be looked at.
- `state`: what was read of the character before, and what is kept of
  it; null for a state of the opener's base that is this call's own.

**RESULT**

As `mbrtowc`: the bytes this call took to end the character, 0 for the
NUL character, `(size_t)-2` when the bytes are a character's beginning
and no more, `(size_t)-1` with errno EILSEQ when they are no
character.

**BEHAVIOR**

`mbrtowc` without a place to store the character, and with a state of
its own for a null `state`.

**CONTEXT**

- Waits: no.
- Interrupts: safe with a state of the caller's own; the state it
  keeps when handed none is the opener's, and has no lock.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbrtowc`, `mblen`, `mbsinit`

## mbrtowc

Makes the next multibyte character a wide one, also when its bytes come in pieces.

**SYNOPSIS**

```zig
fn mbrtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize, state: ?*libc.mbstate_t) usize
```

**SINCE**

1.1. LVO -1284.

**INPUTS**

- `to`: told the character once it is whole; null when it is not
  wanted.
- `text`: the bytes; null stands for the empty string, and `to` is
  then not written.
- `most`: how many bytes may be looked at.
- `state`: what was read of the character before, and what is kept of
  it; null for a state of the opener's base that is this call's own.

**RESULT**

- The bytes this call took to end the character, 1 to 4, and the
  character in `to`; the state stands between two characters again.
- 0 when the character is the NUL one, which is stored.
- `(size_t)-2` when all `most` bytes were taken and the character
  wants more: the state holds them, and the next call goes on with the
  bytes that follow. `most` 0 answers this too.
- `(size_t)-1` with errno EILSEQ when a byte cannot stand where it
  does; the state then stands between two characters, and `to` is as
  it was.

**BEHAVIOR**

The bytes are read as UTF-8, one after the other, from where `state`
says the character has come to: a character of three bytes may be
handed over as one byte, then two. Only well-formed UTF-8 is a
character - the shortest form of each, none of U+D800 to U+DFFF,
nothing above U+10FFFF - and the byte that breaks it is the error, at
once: the bytes before it are not looked at again.

**CONTEXT**

- Waits: no.
- Interrupts: safe with a state of the caller's own; the state it
  keeps when handed none is the opener's, and has no lock.
- Locks: none.
- Process: a Task will do.

**NOTES**

A state is to be all zeros before its first use: `mbstate_t state =
{0};`.

**SEE ALSO**

`mbrlen`, `wcrtomb`, `mbsrtowcs`, `mbsinit`, `mbtowc`

## mbsinit

Says whether a conversion state stands between two characters.

**SYNOPSIS**

```zig
fn mbsinit(base: *LibCBase, state: ?*const libc.mbstate_t) c_int
```

**SINCE**

1.1. LVO -1276.

**INPUTS**

- `state`: the state, or null.

**RESULT**

Not 0 when the state holds no part of a character - one that is all
zeros, as `memset` or `= {0}` makes it - and for null. 0 when a
character was begun and not ended.

**BEHAVIOR**

A state holds what `mbrtowc` has read of a character whose bytes came
in pieces. UTF-8 has no shift states, so there is nothing else in it.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbrtowc`, `mbrlen`

## mbsrtowcs

Makes a multibyte string a wide one, and says where it stopped.

**SYNOPSIS**

```zig
fn mbsrtowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: *?[*:0]const u8, count: usize, state: ?*libc.mbstate_t) usize
```

**SINCE**

1.1. LVO -1292.

**INPUTS**

- `to`: where the wide characters go: room for `count`. Null to have
  them counted only; `from` is then left as it is.
- `from`: where the string is, and - when `to` is not null - told
  where the conversion stopped: null after the NUL, which was stored;
  else the byte behind the last character stored, or the first byte of
  what is no character.
- `count`: the most wide characters stored; not looked at when `to` is
  null.
- `state`: what was read of a character before; null for a state of
  the opener's base that is this call's own.

**RESULT**

How many wide characters were stored, the NUL not counted; with a null
`to`, how many the string makes. `(size_t)-1` with errno EILSEQ for
bytes that are no character.

**BEHAVIOR**

`mbstowcs` that can be gone on with: a long string is converted a
buffer at a time, each call beginning where `from` was left. The state
is the one between two characters after the NUL, and after every whole
character.

**CONTEXT**

- Waits: no.
- Interrupts: safe with a state of the caller's own; the state it
  keeps when handed none is the opener's, and has no lock.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbstowcs`, `wcsrtombs`, `mbrtowc`

## mbstowcs

Makes a multibyte string a wide one.

**SYNOPSIS**

```zig
fn mbstowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const u8, count: usize) usize
```

**SINCE**

1.1. LVO -1260.

**INPUTS**

- `to`: where the wide characters go: room for `count`. Null to have
  them counted only.
- `from`: the string, in UTF-8.
- `count`: the most wide characters stored, the NUL among them; not
  looked at when `to` is null.

**RESULT**

How many wide characters were stored, the NUL not counted: `count`
when the string has that many or more, and `to` then ends in no NUL.
With a null `to`, how many the whole string makes. `(size_t)-1` with
errno EILSEQ when the string holds bytes that are no character; what
was stored before them stays.

**BEHAVIOR**

Each character's UTF-8 becomes its code point, up to and with the NUL,
or until `count` are stored. A string of ASCII makes as many wide
characters as it has bytes; any other makes fewer.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstombs`, `mbsrtowcs`, `mbtowc`

## mbtowc

Makes the multibyte character at `text` a wide one.

**SYNOPSIS**

```zig
fn mbtowc(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize) c_int
```

**SINCE**

1.1. LVO -1252.

**INPUTS**

- `to`: told the character; null when only its length is wanted.
- `text`: the bytes; null to ask whether the encoding has shift
  states.
- `most`: how many bytes may be looked at.

**RESULT**

The bytes the character took, 1 to 4; 0 when it is the NUL character,
which is stored too. -1 with errno EILSEQ when the bytes are no
character or `most` cuts one short; `to` is then left as it was. For a
null `text`: 0.

**BEHAVIOR**

The character's UTF-8 is read and its code point stored: `é` is the
two bytes C3 A9 and the wide character U+00E9. Only well-formed UTF-8
is a character (`mblen` says what that leaves out). Each call begins
between two characters; `mbrtowc` reads one that comes in pieces.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mblen`, `wctomb`, `mbrtowc`, `mbstowcs`

## memccpy

Copies bytes up to and with the first one equal to `byte`.

**SYNOPSIS**

```zig
fn memccpy(base: *LibCBase, to: ?*anyopaque, from: ?*const anyopaque, byte: c_int, length: usize) ?*anyopaque
```

**SINCE**

1.1. LVO -184.

**INPUTS**

- `to`: where the copy goes; it may be null when `length` is 0.
- `from`: the bytes; likewise.
- `byte`: the byte the copy stops behind, as an `unsigned char`: its
  higher bits are dropped.
- `length`: the most bytes copied.

**RESULT**

The address in `to` behind the copy of `byte`. Null when none of the
`length` bytes is `byte`: all `length` were then copied.

**BEHAVIOR**

The bytes are copied from the first on. The two blocks must not
overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`memchr`, `stpcpy`

## memchr

Finds the first byte equal to `byte` among `length` bytes.

**SYNOPSIS**

```zig
fn memchr(base: *LibCBase, block: ?*const anyopaque, byte: c_int, length: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -80.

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

1.0. LVO -84.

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

## memmem

Finds the first place a run of bytes stands in a block.

**SYNOPSIS**

```zig
fn memmem(base: *LibCBase, block: ?*const anyopaque, length: usize, part: ?*const anyopaque, part_length: usize) ?*anyopaque
```

**SINCE**

1.1. LVO -188.

**INPUTS**

- `block`: the bytes searched; it may be null when `length` is 0.
- `length`: how many they are.
- `part`: the bytes looked for; it may be null when `part_length` is
  0.
- `part_length`: how many they are.

**RESULT**

The address in `block` where the first run equal to `part` begins.
`block` for a `part_length` of 0. Null when there is none, or the part
is longer than the block.

**BEHAVIOR**

`strstr` for bytes that may hold NULs, by the same two-way search: the
time grows with the two lengths and not with their product, and no
memory is taken.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strstr`, `memchr`

## mkdir

Makes a directory.

**SYNOPSIS**

```zig
fn mkdir(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
```

**SINCE**

1.2. LVO -1588.

**INPUTS**

- `path`: the directory to make. The one it is to stand in must be
  there.
- `mode`: its protection, less `umask`'s bits: the user's r and w.

**RESULT**

0. -1 with errno EEXIST when the name is taken, ENOENT when the
directory above is not there, EROFS, ENOSPC.

**BEHAVIOR**

dos's `CreateDir`. A mode that takes the user's r or w away sets
the directory's protection to say so (`SetProtection`); x means
nothing for a directory of dos's, which is always entered.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`rmdir`, `umask`, `chmod`

## mkstemp

Makes and opens a file whose name is made from a template.

**SYNOPSIS**

```zig
fn mkstemp(base: *LibCBase, template: [*:0]u8) c_int
```

**SINCE**

1.2. LVO -1664.

**INPUTS**

- `template`: a path that ends in "XXXXXX". The six are written
  over with the letters and digits that make the name.

**RESULT**

The descriptor of the new file, opened for reading and writing.
-1 with errno EINVAL for a template that does not end in six X,
EEXIST when a hundred names were all taken, or what `open` failed
with; the six bytes are then whatever was tried last.

**BEHAVIOR**

Six small letters and digits are drawn - dos does not tell capital
letters from small ones in a name - and the file opened with
O_RDWR, O_CREAT and O_EXCL, mode 0600, until a name is free. The
sequence is the opener's own, begun from the time since the system
started.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**NOTES**

The file stays when the program ends. A program that wants it gone
calls `unlink` with the name at once: the file is then deleted when
its descriptor is closed.

**SEE ALSO**

`libc_open`, `unlink`

## mktime

Answers the time a date and time of day in the local zone name, and puts the `tm` right.

**SYNOPSIS**

```zig
fn mktime(base: *LibCBase, fields: *libc.tm) libc.time_t
```

**SINCE**

1.1. LVO -1156.

**INPUTS**

- `fields`: `tm_year`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min` and
  `tm_sec` say when, and `tm_isdst` whether that is meant in summer
  time (above 0), in standard time (0), or as the zone has it then
  (below 0). `tm_wday`, `tm_yday`, `tm_gmtoff` and `tm_zone` are not
  read. All of it is rewritten as `localtime_r` would fill it for
  the answer.

**RESULT**

The seconds since 1 January 1970, 00:00 UTC. -1, errno EOVERFLOW and
`fields` as it was, when the year is beyond what a `tm` holds.

**BEHAVIOR**

A field outside its range is carried into the next: 32 January is
1 February, month 12 the next year's January, hour -1 is 23 o'clock
the day before, second 3600 an hour on. That is how a program adds
to a date: it adds to a field and calls `mktime`.

With `tm_isdst` below 0 the zone decides which of its two times
holds. The hour the clocks show twice, when summer time ends, is
taken as the second of the two, the one in standard time. An hour
they skip, when it starts, is counted on in standard time, which
makes it the hour after: 02:30 on that night comes back as 03:30. With
`tm_isdst` 0 or above, the time is read in standard or summer time
as said, whatever the date, and comes back in what the zone has
then: noon in "summer time" in January is 11 o'clock.

The zone is the opener's, as `localtime_r` has it.

**CONTEXT**

- Waits: at the opener's first call, which reads the zone; no after
  that.
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file the zone is read
  from.

**NOTES**

-1 is also the second before 1970: who needs to tell the two apart
sets errno to 0 before the call.

**SEE ALSO**

`localtime_r`, `timegm`, `tzset`, `difftime`

## modf

Splits a number into its whole part and its fraction.

**SYNOPSIS**

```zig
fn modf(base: *LibCBase, x: f64, whole: *f64) f64
```

**SINCE**

1.1. LVO -788.

**INPUTS**

- `x`: the number.
- `whole`: told the whole part: `x` cut towards zero.

**RESULT**

The fraction, with the sign of `x` and a magnitude below 1.

**BEHAVIOR**

Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
and -0.25, and the fraction of -3 is -0. An infinity is its own whole
part, with a fraction of 0 of its sign. A NaN is both parts. There is
no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`trunc`, `frexp`, `fmod`

## modff

Splits a number into its whole part and its fraction, for a float.

**SYNOPSIS**

```zig
fn modff(base: *LibCBase, x: f32, whole: *f32) f32
```

**SINCE**

1.1. LVO -792.

**INPUTS**

- `x`: the number.
- `whole`: told the whole part: `x` cut towards zero.

**RESULT**

The fraction, with the sign of `x` and a magnitude below 1.

**BEHAVIOR**

Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
and -0.25, and the fraction of -3 is -0. An infinity is its own whole
part, with a fraction of 0 of its sign. A NaN is both parts. There is
no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`modf`, `trunc`, `frexp`, `fmod`

## modfl

Splits a number into its whole part and its fraction, for a long double.

**SYNOPSIS**

```zig
fn modfl(base: *LibCBase, x: c_longdouble, whole: *c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -796.

**INPUTS**

- `x`: the number.
- `whole`: told the whole part: `x` cut towards zero.

**RESULT**

The fraction, with the sign of `x` and a magnitude below 1.

**BEHAVIOR**

Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
and -0.25, and the fraction of -3 is -0. An infinity is its own whole
part, with a fraction of 0 of its sign. A NaN is both parts. There is
no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and both parts are doubles widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`modf`, `trunc`, `frexp`, `fmod`

## nan

Answers a quiet NaN.

**SYNOPSIS**

```zig
fn nan(base: *LibCBase, tag: [*:0]const u8) f64
```

**SINCE**

1.1. LVO -1064.

**INPUTS**

- `tag`: a string C lets an implementation put into the NaN; not read
  here.

**RESULT**

A quiet NaN, positive, with no bits of a tag.

**BEHAVIOR**

Every tag answers the same NaN. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`isnan`, `strtod`

## nanf

Answers a quiet NaN, for a float.

**SYNOPSIS**

```zig
fn nanf(base: *LibCBase, tag: [*:0]const u8) f32
```

**SINCE**

1.1. LVO -1068.

**INPUTS**

- `tag`: a string C lets an implementation put into the NaN; not read
  here.

**RESULT**

A quiet NaN, positive, with no bits of a tag.

**BEHAVIOR**

Every tag answers the same NaN. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`nan`, `isnan`, `strtod`

## nanl

Answers a quiet NaN, for a long double.

**SYNOPSIS**

```zig
fn nanl(base: *LibCBase, tag: [*:0]const u8) c_longdouble
```

**SINCE**

1.1. LVO -1072.

**INPUTS**

- `tag`: a string C lets an implementation put into the NaN; not read
  here.

**RESULT**

A quiet NaN, positive, with no bits of a tag.

**BEHAVIOR**

Every tag answers the same NaN. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

The NaN is a double's, widened.

**SEE ALSO**

`nan`, `isnan`, `strtod`

## nanosleep

Waits for the time given, or until Ctrl-C.

**SYNOPSIS**

```zig
fn nanosleep(base: *LibCBase, wanted: *const libc.timespec, left: ?*libc.timespec) c_int
```

**SINCE**

1.1. LVO -1216.

**INPUTS**

- `wanted`: how long to wait: seconds, and nanoseconds from 0 to
  999999999.
- `left`: told how much of the wait was left when it was broken off;
  null tells nothing. Not written when the wait was whole.

**RESULT**

0 when the time has passed. -1 and errno EINTR when Ctrl-C broke the
wait off, -1 and EINVAL for a time below 0 or nanoseconds outside
their range, -1 and ENOMEM when there is no message port to be had
for the wait.

**BEHAVIOR**

The wait is timer.device's, in microseconds: the time is rounded up
to the next one, and the task sleeps - it does not spin. A wait of
0 comes straight back.

Ctrl-C breaks the wait off in a program that listens for it: one
whose start handed the library its way out (`libc_way_out`), which
every C program's does, or one with a handler for SIGINT. The signal
is then raised as `raise(SIGINT)` raises it. With the default action
the program ends, and the call does not come back; with a handler,
the handler runs, and after it the call answers -1 with EINTR and
what was left. C code that is part of something else - a library
that opened libc.library for itself - is not listened for: its
waits are whole, and a Ctrl-C stays with the task for whoever asks.

**CONTEXT**

- Waits: yes.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**NOTES**

On a machine without timer.device the wait is dos's `Delay`, in
fiftieths of a second, rounded up, and Ctrl-C does not break it off.

The longest wait is 2^32 seconds, 136 years: a longer one is cut to
that.

**SEE ALSO**

`clock_gettime`, `signal`, `raise`

## nextafter

Answers the number of the type next to `x` in the direction of `y`.

**SYNOPSIS**

```zig
fn nextafter(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1076.

**INPUTS**

- `x`: the number to start from.
- `y`: the number that names the direction.

**RESULT**

The neighbour of `x` on the side of `y`; `y` itself when the two are
equal.

**BEHAVIOR**

From 0 the neighbour is the smallest subnormal number, of the sign of
the direction; from the smallest it is a 0 of that sign. From the
largest number onwards the answer is an infinity, with errno ERANGE;
from an infinity inwards it is the largest number. Equal arguments
answer `y`: nextafter(+0, -0) is -0. A NaN in either argument answers a
NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`nexttoward`

## nextafterf

Answers the number of the type next to `x` in the direction of `y`, for a float.

**SYNOPSIS**

```zig
fn nextafterf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1080.

**INPUTS**

- `x`: the number to start from.
- `y`: the number that names the direction.

**RESULT**

The neighbour of `x` on the side of `y`; `y` itself when the two are
equal.

**BEHAVIOR**

From 0 the neighbour is the smallest subnormal number, of the sign of
the direction; from the smallest it is a 0 of that sign. From the
largest number onwards the answer is an infinity, with errno ERANGE;
from an infinity inwards it is the largest number. Equal arguments
answer `y`: nextafter(+0, -0) is -0. A NaN in either argument answers a
NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`nextafter`, `nexttoward`

## nextafterl

Answers the number of the type next to `x` in the direction of `y`, for a long double.

**SYNOPSIS**

```zig
fn nextafterl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1084.

**INPUTS**

- `x`: the number to start from.
- `y`: the number that names the direction.

**RESULT**

The neighbour of `x` on the side of `y`; `y` itself when the two are
equal.

**BEHAVIOR**

From 0 the neighbour is the smallest subnormal number, of the sign of
the direction; from the smallest it is a 0 of that sign. From the
largest number onwards the answer is an infinity, with errno ERANGE;
from an infinity inwards it is the largest number. Equal arguments
answer `y`: nextafter(+0, -0) is -0. A NaN in either argument answers a
NaN.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`nexttowardl` is this call under its other name: both of its arguments
are long doubles.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry. The neighbour answered is a double's
neighbour, not a long double's: the step is that much coarser.

**SEE ALSO**

`nextafter`, `nexttoward`

## nexttoward

Answers the number of the type next to `x` in the direction of `y`, a long double.

**SYNOPSIS**

```zig
fn nexttoward(base: *LibCBase, x: f64, y: c_longdouble) f64
```

**SINCE**

1.1. LVO -1088.

**INPUTS**

- `x`: the number to start from.
- `y`: the number that names the direction, at its full precision.

**RESULT**

The neighbour of `x` on the side of `y`; `y`, in the type of `x`, when
the two are equal.

**BEHAVIOR**

As `nextafter`, but the direction is compared at the precision of a
long double, so a `y` that differs from `x` by less than the type of
`x` can tell still names a side. From the largest number onwards the
answer is an infinity, with errno ERANGE. A NaN in either argument
answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`nextafter`

## nexttowardf

Answers the number of the type next to `x` in the direction of `y`, a long double, for a float.

**SYNOPSIS**

```zig
fn nexttowardf(base: *LibCBase, x: f32, y: c_longdouble) f32
```

**SINCE**

1.1. LVO -1092.

**INPUTS**

- `x`: the number to start from.
- `y`: the number that names the direction, at its full precision.

**RESULT**

The neighbour of `x` on the side of `y`; `y`, in the type of `x`, when
the two are equal.

**BEHAVIOR**

As `nextafter`, but the direction is compared at the precision of a
long double, so a `y` that differs from `x` by less than the type of
`x` can tell still names a side. From the largest number onwards the
answer is an infinity, with errno ERANGE. A NaN in either argument
answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`nexttoward`, `nextafter`

## opendir

Opens a directory for `readdir`.

**SYNOPSIS**

```zig
fn opendir(base: *LibCBase, path: [*:0]const u8) ?*libc.DIR
```

**SINCE**

1.2. LVO -1644.

**INPUTS**

- `path`: the directory; a volume's root (`Work:`) is one.

**RESULT**

The directory. Null with errno ENOENT for nothing of that name,
ENOTDIR for a file, ENOMEM.

**BEHAVIOR**

The directory is locked (dos's `Lock`, shared) and stays locked
until `closedir`: it cannot be deleted meanwhile. Its names are
listed at the first `readdir`.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**OWNERSHIP**

The directory is the opener's until `closedir`; one left open is
unlocked when the library is closed.

**SEE ALSO**

`readdir`, `rewinddir`, `closedir`, `dirfd`

## perror

Writes what errno means to the standard error stream.

**SYNOPSIS**

```zig
fn perror(base: *LibCBase, text: ?[*:0]const u8) void
```

**SINCE**

1.0. LVO -464.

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

## poll

Looks whether Ctrl-C was pressed, and raises SIGINT if so: the break signal is taken from the task. Called where nothing is held that the program's end would lose - by the streams before a read and before a write.

## posix_memalign

Takes `size` bytes from the opener's heap at an address that is a multiple of `alignment`, POSIX's way.

**SYNOPSIS**

```zig
fn posix_memalign(base: *LibCBase, block: *?*anyopaque, alignment: usize, size: usize) c_int
```

**SINCE**

1.1. LVO -76.

**INPUTS**

- `block`: told the block's address; left as it was when the call
  fails.
- `alignment`: what the address is to be a multiple of: a power of
  two, and a multiple of a pointer's size.
- `size`: how many bytes.

**RESULT**

0, and `block` holds the address. EINVAL for an `alignment` that is no
power of two or smaller than a pointer, ENOMEM when there is no
memory: the number is the answer, and errno is left as it was.

**BEHAVIOR**

`aligned_alloc`, with the error as the answer and the block through a
pointer.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the heap's own.
- Process: a Task will do.

**OWNERSHIP**

The block is the caller's until `free` or `realloc` takes it.

**SEE ALSO**

`aligned_alloc`, `malloc`, `free`

## pow

x to the power y.

## powf

Answers `x` to the power `y`, for a float.

**SYNOPSIS**

```zig
fn powf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -876.

**INPUTS**

- `x`: the base.
- `y`: the power.

**RESULT**

x^y.

**BEHAVIOR**

A whole number to a whole power is exact while the type holds it. A
negative `x` has a power for a whole `y` alone - positive for an even
one, negative for an odd one -; with any other finite `y` it is a
domain error: a NaN, and errno EDOM.

Anything to the power 0 is 1, and 1 to any power is 1, a NaN among
them. Any other NaN answers a NaN. 0 to a negative power is a pole: an
infinity, negative for -0 and an odd whole `y`, and errno ERANGE; 0 to
a positive power is 0. -1 to an infinite power is 1. With an infinite
`y`, an `x` beyond -1 to 1 answers +inf for +inf and +0 for -inf, and
one between them the other way round. An infinite `x` answers an
infinity for a positive `y` and a 0 for a negative one, of a negative
sign for minus infinity and an odd whole `y` alone.

An answer too large for the type is an infinity, and one too small to
be anything but 0 is a 0, each with the sign the answer has and errno
ERANGE; a subnormal answer sets nothing.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`pow`, `exp`, `exp2`, `sqrt`, `cbrt`

## powl

Answers `x` to the power `y`, for a long double.

**SYNOPSIS**

```zig
fn powl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -880.

**INPUTS**

- `x`: the base.
- `y`: the power.

**RESULT**

x^y.

**BEHAVIOR**

A whole number to a whole power is exact while the type holds it. A
negative `x` has a power for a whole `y` alone - positive for an even
one, negative for an odd one -; with any other finite `y` it is a
domain error: a NaN, and errno EDOM.

Anything to the power 0 is 1, and 1 to any power is 1, a NaN among
them. Any other NaN answers a NaN. 0 to a negative power is a pole: an
infinity, negative for -0 and an odd whole `y`, and errno ERANGE; 0 to
a positive power is 0. -1 to an infinite power is 1. With an infinite
`y`, an `x` beyond -1 to 1 answers +inf for +inf and +0 for -inf, and
one between them the other way round. An infinite `x` answers an
infinity for a positive `y` and a 0 for a negative one, of a negative
sign for minus infinity and an odd whole `y` alone.

An answer too large for the type is an infinity, and one too small to
be anything but 0 is a 0, each with the sign the answer has and errno
ERANGE; a subnormal answer sets nothing.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`pow`, `exp`, `exp2`, `sqrt`, `cbrt`

## pread

Reads up to `count` bytes at `offset` of a file.

**SYNOPSIS**

```zig
fn pread(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize, offset: libc.off_t) libc.ssize_t
```

**SINCE**

1.2. LVO -1532.

**INPUTS**

- `fd`: a file's descriptor.
- `buffer`: where the bytes go. Null will do when `count` is 0; with
  bytes wanted it is -1 and EFAULT.
- `count`: how many are wanted.
- `offset`: where to read, in bytes from the file's start.

**RESULT**

How many bytes were read, 0 at the file's end and past it. -1 with
errno EBADF, ESPIPE for a console or a socket, EISDIR, EINVAL for a
negative `offset`, or what dos failed with.

**BEHAVIOR**

The descriptor is moved to `offset`, read as `read` reads it and
moved back: three calls of dos's where POSIX has one. The opener is
one task at a time, so nothing of its own comes between them.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**SEE ALSO**

`read`, `pwrite`, `lseek`

## putchar

Writes a byte to the standard output.

**SYNOPSIS**

```zig
fn putchar(base: *LibCBase, byte: c_int) c_int
```

**SINCE**

1.0. LVO -452.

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

## putenv

Sets a variable from a text of the form `name=value`.

**SYNOPSIS**

```zig
fn putenv(base: *LibCBase, text: [*:0]u8) c_int
```

**SINCE**

1.1. LVO -364.

**INPUTS**

- `text`: `name=value`: the name before the first `=`, the value after
  it. A name alone, with no `=`, takes the variable away.

**RESULT**

0. -1 with errno EINVAL for a text that begins with `=` or is empty,
ENOMEM when there is no memory, and otherwise what `setenv` fails
with.

**BEHAVIOR**

`setenv(name, value, 1)` with the two halves of the text, and
`unsetenv` for a text without a `=`. The variable is the calling
process's local one, and closing the library puts back what it was.

**CONTEXT**

- Waits: for the pool's lock.
- Interrupts: no: it allocates.
- Locks: the heap's own.
- Process: a Process, as `setenv`.

**OWNERSHIP**

The text is the caller's, and is only read: the value is copied. POSIX
has the text itself become part of the environment, so that writing
into it later changes the variable; here it does not.

**SEE ALSO**

`setenv`, `unsetenv`, `getenv`

## puts

Writes a string and a newline to the standard output.

**SYNOPSIS**

```zig
fn puts(base: *LibCBase, text: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -448.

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

## putwchar

Writes a wide character to the standard output.

**SYNOPSIS**

```zig
fn putwchar(base: *LibCBase, character: libc.wchar_t) libc.wint_t
```

**SINCE**

1.1. LVO -1412.

**INPUTS**

- `character`: the character.

**RESULT**

As `fputwc`: the character, or `WEOF`.

**BEHAVIOR**

`fputwc(character, stdout)`.

**CONTEXT**

- Waits: yes, when dos's buffer is written out: for the file's
  handler.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Task will do for a stream of `fopen`; a standard stream
  is a Process's.

**SEE ALSO**

`fputwc`, `getwchar`, `putchar`

## pwrite

Writes `count` bytes at `offset` of a file.

**SYNOPSIS**

```zig
fn pwrite(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize, offset: libc.off_t) libc.ssize_t
```

**SINCE**

1.2. LVO -1536.

**INPUTS**

- `fd`: a file's descriptor.
- `buffer`: the bytes. Null will do when `count` is 0; with bytes to
  write it is -1 and EFAULT.
- `count`: how many.
- `offset`: where to write, in bytes from the file's start; past
  the file's end the gap is filled with zeros.

**RESULT**

How many bytes were written. -1 with errno EBADF, ESPIPE for a
console or a socket, EISDIR, EINVAL for a negative `offset`, ENOSPC,
or what dos failed with.

**BEHAVIOR**

The descriptor is moved to `offset`, written as `write` writes it
and moved back.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**BUGS**

A descriptor opened with O_APPEND writes at the file's end,
whatever `offset` says - as Linux does, and not as POSIX wants it.

**SEE ALSO**

`write`, `pread`, `lseek`

## qsort

Sorts `count` items of `size` bytes in place by `compare`.

**SYNOPSIS**

```zig
fn qsort(base: *LibCBase, items: ?*anyopaque, count: usize, size: usize, compare: libc.CompareFn) void
```

**SINCE**

1.0. LVO -296.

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

## raise

Has a signal do what `signal` said it does.

**SYNOPSIS**

```zig
fn raise(base: *LibCBase, number: c_int) c_int
```

**SINCE**

1.1. LVO -1240.

**INPUTS**

- `number`: SIGINT (2), SIGILL (4), SIGABRT (6), SIGFPE (8), SIGSEGV
  (11) or SIGTERM (15).

**RESULT**

0 when the signal was ignored or its handler came back. -1 and errno
EINVAL for a number that is none of the six. -1 and errno ENOSYS
when the default action is the signal's and the opener has no
program to end. With the default action in a program, the call does
not come back.

**BEHAVIOR**

The signal's handler is called with `number`, before `raise`
answers. For a signal that is ignored nothing happens. The default
action ends the program through the way out its start handed the
library (`libc_way_out`): SIGINT with the line "***Break" and the
return code 5, the others with a line on the standard error stream
and the code 20 - "aborted" for SIGABRT, which is what `abort` does.
The streams are written out; the `atexit` handlers are not called.

**CONTEXT**

- Waits: with the default action, for the line it writes.
- Interrupts: no.
- Locks: none.
- Process: a Task will do; the default action needs a program.

**SEE ALSO**

`signal`, `libc_way_out`

## rand

Answers the next number of the opener's sequence, from 0 to RAND_MAX.

**SYNOPSIS**

```zig
fn rand(base: *LibCBase) c_int
```

**SINCE**

1.0. LVO -304.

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

## read

Reads up to `count` bytes from a descriptor.

**SYNOPSIS**

```zig
fn read(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize) libc.ssize_t
```

**SINCE**

1.2. LVO -1520.

**INPUTS**

- `fd`: the descriptor.
- `buffer`: where the bytes go; `count` bytes of room. Null will do
  when `count` is 0; with bytes wanted it is -1 and EFAULT.
- `count`: how many are wanted. 0 reads nothing and answers 0.

**RESULT**

How many bytes were read: 0 at a file's end, and when a socket's
peer has closed. -1 with errno EBADF for no descriptor or one
opened for writing alone, EISDIR for a directory, EAGAIN for a
console or socket with O_NONBLOCK that has nothing, or what dos or
bsdsocket.library failed with.

**BEHAVIOR**

A file is read where the descriptor stands, and the descriptor
moves on (dos's `Read`). Fewer bytes than asked come at the file's
end and from a console, which answers the line typed; before a
console is read, what the standard output and error streams hold
is written out. A socket is read as `recv` reads it, without flags.

A stream on the same handle shares the place: bytes it read ahead
are read here first (`posix/_fd.zig`). What `ungetc` pushed back is
the stream's alone.

**CONTEXT**

- Waits: yes: for the file's handler, a line at a console, a
  socket's bytes.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`write`, `pread`, `lseek`, `libc_open`

## readdir

The next entry of a directory.

**SYNOPSIS**

```zig
fn readdir(base: *LibCBase, dir: *libc.DIR) ?*libc.dirent
```

**SINCE**

1.2. LVO -1648.

**INPUTS**

- `dir`: a directory of `opendir`'s.

**RESULT**

The entry: `d_name`, its name, and `d_type` - DT_DIR, DT_REG, or
DT_LNK for a soft link. Null after the last, errno as it was; null
with errno ENOMEM or dos's error when the directory cannot be
listed.

**BEHAVIOR**

The first call has dos list the whole directory (`ExAll`) into the
opener's heap; every call answers the next name of that listing, in
the order the file system gave them, which is no order to count on.
What is made in the directory or deleted from it afterwards changes
nothing until `rewinddir`: a program may delete every name it is
handed. "." and ".." are not among the names. `d_ino` is 1 for
every entry: dos lists names without a number (`stat` has the
file's).

**CONTEXT**

- Waits: yes at the first call: for the file's handler.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**OWNERSHIP**

The entry is the directory's, and written over by the next call on
that directory.

**SEE ALSO**

`opendir`, `rewinddir`, `closedir`, `stat`

## readlink

Reads the path a soft link leads to.

**SYNOPSIS**

```zig
fn readlink(base: *LibCBase, path: [*:0]const u8, buffer: [*]u8, size: usize) libc.ssize_t
```

**SINCE**

1.2. LVO -1612.

**INPUTS**

- `path`: the link.
- `buffer`: where its path goes, without a NUL.
- `size`: the buffer's bytes.

**RESULT**

How many bytes were put in the buffer: the link's path, cut to
`size`. -1 with errno EINVAL for a name that is no soft link or a
file system that has none, ENOENT for nothing of that name.

**BEHAVIOR**

dos's `ReadLink`, asked of the name's handler. The path is dos's
own form; with POSIX's paths on, one with a device comes back as
`/Device/...`, and each `/` at the front of one without as `../`.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**BUGS**

dos resolves the first soft link on the way to the name: when a
directory in `path` is a link itself, the answer is `path` with
that link's target in its place, and not what the last name holds.

**SEE ALSO**

`symlink`, `realpath`

## realloc

Makes a block of the opener's heap `size` bytes long.

**SYNOPSIS**

```zig
fn realloc(base: *LibCBase, block: ?*anyopaque, size: usize) ?*anyopaque
```

**SINCE**

1.0. LVO -64.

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

A block made shorter stays where it is, and what it gives up is
free again. One made longer stays too when the bytes behind it are
free; else it moves: a new block, the bytes copied, the old one
freed. A block of 32 KiB or more is memory of its own: it moves
when it grows, and when it is made shorter than half of what it
was, so that the rest goes back to the system. A block of
`aligned_alloc` made shorter stays as it is.

**CONTEXT**

- Waits: for the heap's lock while another task uses the heap.
- Interrupts: no; it allocates.
- Locks: the heap's own.
- Process: a Task will do.

**OWNERSHIP**

The block answered is the caller's; the one handed in is not any
more, unless null came back for want of memory.

**SEE ALSO**

`malloc`, `free`

## realpath

The whole name of a file or directory that is there.

**SYNOPSIS**

```zig
fn realpath(base: *LibCBase, path: [*:0]const u8, resolved: ?[*]u8) ?[*:0]u8
```

**SINCE**

1.2. LVO -1668.

**INPUTS**

- `path`: the file or directory.
- `resolved`: where the name goes, PATH_MAX (1024) bytes; null to
  have a block made on the heap.

**RESULT**

`resolved`, or the heap's block, with the name and its NUL. Null
with errno ENOENT for nothing of that name, EBUSY for a file
somebody has for itself alone, ERANGE for a name PATH_MAX bytes do
not hold, ENOMEM.

**BEHAVIOR**

The object is locked and named from its volume down (dos's
`NameFromLock`): "Work:dir/file", whatever assign, link or current
directory the path went through, each name in the letters it was
made with. With POSIX's paths on it is "/Work/dir/file".

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's, for a null `resolved`.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**OWNERSHIP**

A block made for a null `resolved` is the caller's, to be freed
with `free`.

**SEE ALSO**

`getcwd`, `readlink`, `libc_posix_paths`

## recv

Receives bytes from a socket.

**SYNOPSIS**

```zig
fn recv(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int) libc.ssize_t
```

**SINCE**

1.3. LVO -1732.

**INPUTS**

- `fd`: a socket's descriptor.
- `buffer`: where the bytes go; `length` bytes of room.
- `length`: the room.
- `flags`: 0, or MSG_PEEK (the bytes stay to be read again),
  MSG_DONTWAIT (this call does not wait) and MSG_OOB (the urgent
  byte of a stream socket) or'ed.

**RESULT**

How many bytes were put in `buffer`: 0 when a stream's peer has
closed its side. -1 with errno EBADF, ENOTSOCK, ENOTCONN for a
stream socket that never had a connection, EAGAIN when nothing is
there and the call may not wait or SO_RCVTIMEO passed, ECONNRESET,
ETIMEDOUT, EINTR for a break.

**BEHAVIOR**

The stack's `Recv`. A stream socket answers what has come, up to
`length`, and waits only while there is nothing. A datagram socket
answers one datagram; what does not fit `buffer` is lost. `read`
on the descriptor is this call without flags.

**CONTEXT**

- Waits: yes, until something came, unless O_NONBLOCK or
  MSG_DONTWAIT say otherwise, and at most SO_RCVTIMEO.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`recvfrom`, `send`, `read`, `select`, bsdsocket.library's `Recv`

## recvfrom

Receives a datagram and its sender's address, or bytes from a socket's peer.

**SYNOPSIS**

```zig
fn recvfrom(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int,
    from: ?*libc.sockaddr, from_length: ?*libc.socklen_t) libc.ssize_t
```

**SINCE**

1.3. LVO -1740.

**INPUTS**

- `fd`: a socket's descriptor.
- `buffer`, `length`: the room for the bytes.
- `flags`: as `recv` takes them.
- `from`: where the sender's address goes, or null.
- `from_length`: in, the room at `from`; out, the address's size.
  Null with a null `from`.

**RESULT**

How many bytes were put in `buffer`, as `recv` answers; -1 with
errno as `recv`.

**BEHAVIOR**

The stack's `RecvFrom`. A stream socket's sender is its peer, and
`from` is left as it was.

**CONTEXT**

- Waits: as `recv`.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`recv`, `sendto`, bsdsocket.library's `RecvFrom`

## remainder

Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number.

**SYNOPSIS**

```zig
fn remainder(base: *LibCBase, x: f64, y: f64) f64
```

**SINCE**

1.1. LVO -1028.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.

**RESULT**

x - n * y for the whole n nearest x / y, the even one of two as near.

**BEHAVIOR**

The remainder is exact, and at most half of `y` in magnitude; its sign
is whatever the rounding leaves, and a remainder of 0 has the sign of
`x`. Any finite `x` answers itself for an infinite `y`. A `y` of 0 and
an infinite `x` are domain errors: a NaN, and errno EDOM. A NaN in
either argument answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`remquo`, `fmod`

## remainderf

Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number, for a float.

**SYNOPSIS**

```zig
fn remainderf(base: *LibCBase, x: f32, y: f32) f32
```

**SINCE**

1.1. LVO -1032.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.

**RESULT**

x - n * y for the whole n nearest x / y, the even one of two as near.

**BEHAVIOR**

The remainder is exact, and at most half of `y` in magnitude; its sign
is whatever the rounding leaves, and a remainder of 0 has the sign of
`x`. Any finite `x` answers itself for an infinite `y`. A `y` of 0 and
an infinite `x` are domain errors: a NaN, and errno EDOM. A NaN in
either argument answers a NaN.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`remainder`, `remquo`, `fmod`

## remainderl

Answers the remainder of `x` / `y`, the quotient rounded to the nearest whole number, for a long double.

**SYNOPSIS**

```zig
fn remainderl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -1036.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.

**RESULT**

x - n * y for the whole n nearest x / y, the even one of two as near.

**BEHAVIOR**

The remainder is exact, and at most half of `y` in magnitude; its sign
is whatever the rounding leaves, and a remainder of 0 has the sign of
`x`. Any finite `x` answers itself for an infinite `y`. A `y` of 0 and
an infinite `x` are domain errors: a NaN, and errno EDOM. A NaN in
either argument answers a NaN.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`remainder`, `remquo`, `fmod`

## remove

The file of an entry `take` answered deleted, and the entry freed.

## remquo

x - n * y, n being x / y rounded to the nearest whole number, to the even one of two as near; `quotient` is told n's sign and its low 31 bits. The result is at most half of y, of either sign. A NaN, and a quotient of 0, when y is 0, x is infinite or either is a NaN.

## remquof

Answers the remainder of `x` / `y` as `remainder` does, and tells the quotient's low bits, for a float.

**SYNOPSIS**

```zig
fn remquof(base: *LibCBase, x: f32, y: f32, quotient: *c_int) f32
```

**SINCE**

1.1. LVO -1044.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.
- `quotient`: told the whole quotient's sign and the low 31 bits of its
  magnitude.

**RESULT**

x - n * y for the whole n nearest x / y, the even one of two as near.

**BEHAVIOR**

The remainder is `remainder`'s, exact. `quotient` is told n cut to 31
bits with the sign of x / y: enough to know which part of a period `x`
fell into. A `y` of 0 and an infinite `x` are domain errors: a NaN,
errno EDOM, and a quotient of 0. A NaN in either argument answers a
NaN, with a quotient of 0.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`remquo`, `remainder`, `fmod`

## remquol

Answers the remainder of `x` / `y` as `remainder` does, and tells the quotient's low bits, for a long double.

**SYNOPSIS**

```zig
fn remquol(base: *LibCBase, x: c_longdouble, y: c_longdouble, quotient: *c_int) c_longdouble
```

**SINCE**

1.1. LVO -1048.

**INPUTS**

- `x`: the number divided.
- `y`: the number divided by.
- `quotient`: told the whole quotient's sign and the low 31 bits of its
  magnitude.

**RESULT**

x - n * y for the whole n nearest x / y, the even one of two as near.

**BEHAVIOR**

The remainder is `remainder`'s, exact. `quotient` is told n cut to 31
bits with the sign of x / y: enough to know which part of a period `x`
fell into. A `y` of 0 and an infinite `x` are domain errors: a NaN,
errno EDOM, and a quotient of 0. A NaN in either argument answers a
NaN, with a quotient of 0.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the arguments are rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`remquo`, `remainder`, `fmod`

## rename

A file given another name; 0, or -1 with errno.

**SYNOPSIS**

```zig
fn rename(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) c_int
```

**SINCE**

1.0. LVO -436.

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

1.0. LVO -460.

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

## rewinddir

Sets a directory back to its first entry.

**SYNOPSIS**

```zig
fn rewinddir(base: *LibCBase, dir: *libc.DIR) void
```

**SINCE**

1.2. LVO -1652.

**INPUTS**

- `dir`: a directory of `opendir`'s.

**BEHAVIOR**

The listing `readdir` made is dropped: the next `readdir` has dos
list the directory again, as it is then.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the heap's.
- Process: a Task will do.

**SEE ALSO**

`readdir`, `opendir`

## rint

Rounds a number to the nearest whole number, a half to the even one.

**SYNOPSIS**

```zig
fn rint(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -980.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4: this is the rounding every operation
of the library has, and the only one, since there is no `fenv.h` to
choose another. A whole number, a zero, an infinity and a NaN answer
themselves; a number between -0.5 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**NOTES**

`nearbyint` is this call under its other name: the two differ in the
"inexact" floating-point exception alone, which the library does not
promise.

**SEE ALSO**

`lrint`, `round`, `floor`, `ceil`, `trunc`

## rintf

Rounds a number to the nearest whole number, a half to the even one, for a float.

**SYNOPSIS**

```zig
fn rintf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -984.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4: this is the rounding every operation
of the library has, and the only one, since there is no `fenv.h` to
choose another. A whole number, a zero, an infinity and a NaN answer
themselves; a number between -0.5 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**NOTES**

`nearbyintf` is this call under its other name: the two differ in the
"inexact" floating-point exception alone, which the library does not
promise.

**SEE ALSO**

`rint`, `lrint`, `round`, `floor`, `ceil`, `trunc`

## rintl

Rounds a number to the nearest whole number, a half to the even one, for a long double.

**SYNOPSIS**

```zig
fn rintl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -988.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 2 and 3.5 answers 4: this is the rounding every operation
of the library has, and the only one, since there is no `fenv.h` to
choose another. A whole number, a zero, an infinity and a NaN answer
themselves; a number between -0.5 and 0 answers -0. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**NOTES**

`nearbyintl` is this call under its other name: the two differ in the
"inexact" floating-point exception alone, which the library does not
promise.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`rint`, `lrint`, `round`, `floor`, `ceil`, `trunc`

## rmdir

Deletes a directory that holds nothing.

**SYNOPSIS**

```zig
fn rmdir(base: *LibCBase, path: [*:0]const u8) c_int
```

**SINCE**

1.2. LVO -1584.

**INPUTS**

- `path`: the directory.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, ENOTDIR for a
file, ENOTEMPTY for a directory that holds something, EBUSY for one
that is somebody's current directory or locked, EACCES for one
protected from deleting.

**BEHAVIOR**

The object is examined, and dos's `DeleteFile` deletes it when it
is a directory.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`mkdir`, `unlink`, `remove`

## round

Rounds a number to the nearest whole number, a half away from zero.

**SYNOPSIS**

```zig
fn round(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -968.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3. A whole number, a zero, an infinity
and a NaN answer themselves; a number between -0.5 and 0 answers -0.
There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`rint`, `lround`, `floor`, `ceil`, `trunc`

## roundf

Rounds a number to the nearest whole number, a half away from zero, for a float.

**SYNOPSIS**

```zig
fn roundf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -972.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3. A whole number, a zero, an infinity
and a NaN answer themselves; a number between -0.5 and 0 answers -0.
There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`round`, `rint`, `lround`, `floor`, `ceil`, `trunc`

## roundl

Rounds a number to the nearest whole number, a half away from zero, for a long double.

**SYNOPSIS**

```zig
fn roundl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -976.

**INPUTS**

- `x`: the number.

**RESULT**

The whole number nearest `x`, in the type of `x`.

**BEHAVIOR**

2.5 answers 3 and -2.5 answers -3. A whole number, a zero, an infinity
and a NaN answer themselves; a number between -0.5 and 0 answers -0.
There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`round`, `rint`, `lround`, `floor`, `ceil`, `trunc`

## scalbln

Multiplies a number by 2 to the power `n`, a long.

**SYNOPSIS**

```zig
fn scalbln(base: *LibCBase, x: f64, n: c_long) f64
```

**SINCE**

1.1. LVO -812.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

As `scalbn`, with a power of any size: one beyond an int's range is
beyond every exponent, and answers what the largest or the smallest int
would. A zero, an infinity and a NaN answer themselves. An answer too
large for the type is an infinity with the sign of `x`, and one too
small to be anything but 0 is a 0 of that sign, each with errno ERANGE.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`scalbn`, `frexp`

## scalblnf

Multiplies a number by 2 to the power `n`, a long, for a float.

**SYNOPSIS**

```zig
fn scalblnf(base: *LibCBase, x: f32, n: c_long) f32
```

**SINCE**

1.1. LVO -816.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

As `scalbn`, with a power of any size: one beyond an int's range is
beyond every exponent, and answers what the largest or the smallest int
would. A zero, an infinity and a NaN answer themselves. An answer too
large for the type is an infinity with the sign of `x`, and one too
small to be anything but 0 is a 0 of that sign, each with errno ERANGE.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`scalbln`, `scalbn`, `frexp`

## scalblnl

Multiplies a number by 2 to the power `n`, a long, for a long double.

**SYNOPSIS**

```zig
fn scalblnl(base: *LibCBase, x: c_longdouble, n: c_long) c_longdouble
```

**SINCE**

1.1. LVO -820.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

As `scalbn`, with a power of any size: one beyond an int's range is
beyond every exponent, and answers what the largest or the smallest int
would. A zero, an infinity and a NaN answer themselves. An answer too
large for the type is an infinity with the sign of `x`, and one too
small to be anything but 0 is a 0 of that sign, each with errno ERANGE.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`scalbln`, `scalbn`, `frexp`

## scalbn

Multiplies a number by 2 to the power `n`.

**SYNOPSIS**

```zig
fn scalbn(base: *LibCBase, x: f64, n: c_int) f64
```

**SINCE**

1.1. LVO -800.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

The exponent is changed and nothing computed, so the answer is exact
while it is a normal number; a subnormal answer is rounded once. A
zero, an infinity and a NaN answer themselves. An answer too large for
the type is an infinity with the sign of `x`, and one too small to be
anything but 0 is a 0 of that sign, each with errno ERANGE.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`ldexp` is this call under its other name: the two differ only where a
floating-point number's base is not 2.

**SEE ALSO**

`scalbln`, `frexp`, `ilogb`, `exp2`

## scalbnf

Multiplies a number by 2 to the power `n`, for a float.

**SYNOPSIS**

```zig
fn scalbnf(base: *LibCBase, x: f32, n: c_int) f32
```

**SINCE**

1.1. LVO -804.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

The exponent is changed and nothing computed, so the answer is exact
while it is a normal number; a subnormal answer is rounded once. A
zero, an infinity and a NaN answer themselves. An answer too large for
the type is an infinity with the sign of `x`, and one too small to be
anything but 0 is a 0 of that sign, each with errno ERANGE.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`ldexpf` is this call under its other name: the two differ only where a
floating-point number's base is not 2.

**SEE ALSO**

`scalbn`, `scalbln`, `frexp`, `ilogb`, `exp2`

## scalbnl

Multiplies a number by 2 to the power `n`, for a long double.

**SYNOPSIS**

```zig
fn scalbnl(base: *LibCBase, x: c_longdouble, n: c_int) c_longdouble
```

**SINCE**

1.1. LVO -808.

**INPUTS**

- `x`: the number.
- `n`: the power of two.

**RESULT**

x * 2^n.

**BEHAVIOR**

The exponent is changed and nothing computed, so the answer is exact
while it is a normal number; a subnormal answer is rounded once. A
zero, an infinity and a NaN answer themselves. An answer too large for
the type is an infinity with the sign of `x`, and one too small to be
anything but 0 is a 0 of that sign, each with errno ERANGE.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

`ldexpl` is this call under its other name: the two differ only where a
floating-point number's base is not 2.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`scalbn`, `scalbln`, `frexp`, `ilogb`, `exp2`

## select

Waits until one of the descriptors in three sets is ready, or a time has passed.

**SYNOPSIS**

```zig
fn select(base: *LibCBase, count: c_int, readers: ?*libc.fd_set, writers: ?*libc.fd_set, exceptions: ?*libc.fd_set,
    timeout: ?*libc.timeval) c_int
```

**SINCE**

1.3. LVO -1816.

**INPUTS**

- `count`: one more than the highest descriptor in any set; at
  most FD_SETSIZE (1024).
- `readers`: the descriptors to wait for until reading them would not
  wait, or null.
- `writers`: until writing them would not wait, or null.
- `exceptions`: until something exceptional comes, or null.
- `timeout`: how long to wait at most; zero only looks; null waits
  for ever.

**RESULT**

How many descriptors are ready, counted once for each set they are
ready in; the sets then hold only those. 0 when the time passed:
the sets are empty. -1 with errno EBADF for a number in a set that
names nothing, EINVAL for a `count` or a time that is none, EINTR
for a break, ENOMEM; the sets are then as they were.

**BEHAVIOR**

Sockets, files and consoles may stand in the same sets, and what
"ready" means depends on which a descriptor is
(`socket/_wait.zig`):
- a socket is ready when the stack says so: data or a connection
  to accept or the stream's end to read, room to send or a
  connection begun without waiting that now stands to write,
  urgent data as the exception;
- a file is always ready to read and to write, whether or not
  anything is left in it, and so is NIL:;
- a console is always ready to write, and ready to read once a
  line was typed (dos's `WaitForChar`);
- only a socket is ever exceptional.

Sockets alone are waited for in one call of the stack's. A console
among sockets is asked every 50 ms while the sockets are waited
for, so a line typed is noticed up to that much late. With no
descriptor in any set the call sleeps for the time, to dos's tick
of 20 ms.

`timeout` is left as it was: the time that was left is not written
back.

**CONTEXT**

- Waits: yes, unless something is ready or the time is zero.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a process for a console or the plain sleep; a Task will
  do for sockets: the one the opener's socket calls belong to.

**NOTES**

A socket's connection that failed is told as readable, as the
stack tells it; `recv` then says why.

**SEE ALSO**

`poll`, `recv`, `accept`, `connect`, bsdsocket.library's
`WaitSelect`

## send

Sends bytes to a socket's peer.

**SYNOPSIS**

```zig
fn send(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int) libc.ssize_t
```

**SINCE**

1.3. LVO -1728.

**INPUTS**

- `fd`: a connected socket's descriptor.
- `buffer`: the bytes. Null will do when `length` is 0; with bytes
  to send it is -1 and EFAULT.
- `length`: how many. 0 sends nothing on a stream socket and an
  empty datagram on a datagram socket.
- `flags`: 0, or MSG_DONTWAIT (this call does not wait) and
  MSG_OOB (urgent data on a stream socket) or'ed.

**RESULT**

How many bytes were taken. -1 with errno EBADF, ENOTSOCK,
EDESTADDRREQ or ENOTCONN for a socket without a peer, EMSGSIZE for
a datagram too long, EAGAIN when it would wait and may not, EPIPE
after the sending was shut down, ECONNRESET, ETIMEDOUT, ENOBUFS,
EINTR for a break.

**BEHAVIOR**

The stack's `Send`. A stream socket takes the bytes into its send
buffer and waits while that is full; a datagram socket sends one
datagram. `write` on the descriptor is this call without flags.
Nothing ends the program when the peer is gone: there is no
SIGPIPE, the call fails.

**CONTEXT**

- Waits: yes, for room in a stream socket's buffer, unless
  O_NONBLOCK or MSG_DONTWAIT say otherwise, and at most SO_SNDTIMEO.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`sendto`, `recv`, `write`, bsdsocket.library's `Send`

## sendto

Sends a datagram to an address, or bytes to a socket's peer.

**SYNOPSIS**

```zig
fn sendto(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int,
    to: ?*const libc.sockaddr, to_length: libc.socklen_t) libc.ssize_t
```

**SINCE**

1.3. LVO -1736.

**INPUTS**

- `fd`: a socket's descriptor.
- `buffer`, `length`: the bytes. A null `buffer` will do when
  `length` is 0; with bytes to send it is -1 and EFAULT.
- `flags`: as `send` takes them.
- `to`: whom the datagram is for, or null for the peer of a
  connected socket.
- `to_length`: the address's size; 0 with a null `to`.

**RESULT**

How many bytes were taken. -1 with errno as `send`, and EISCONN for
an address given to a connected socket, EAFNOSUPPORT, ENETUNREACH
and EHOSTUNREACH when there is no way to the address.

**BEHAVIOR**

The stack's `SendTo`. A datagram socket that is not bound yet is
bound to a port of its own by the first datagram it sends.

**CONTEXT**

- Waits: as `send`.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`send`, `recvfrom`, bsdsocket.library's `SendTo`

## setbuf

Gives a stream a buffer of `BUFSIZ` bytes, or none.

**SYNOPSIS**

```zig
fn setbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8) void
```

**SINCE**

1.1. LVO -480.

**INPUTS**

- `stream`: the stream, before anything was read from it or written to
  it.
- `buffer`: `BUFSIZ` (4096) bytes for the stream to buffer in; null to
  have nothing held back.

**RESULT**

Nothing; what `setvbuf` would have answered is dropped.

**BEHAVIOR**

`setvbuf(stream, buffer, _IOFBF, BUFSIZ)` with a buffer, and
`setvbuf(stream, null, _IONBF, 0)` without one.

**CONTEXT**

- Waits: yes, when the old buffer held something: for the file's
  handler.
- Interrupts: no; it may allocate.
- Locks: none taken; none may be held around it.
- Process: a Task will do.

**OWNERSHIP**

A `buffer` handed in is the stream's until `fclose`, and must live as
long; then it is the caller's again.

**SEE ALSO**

`setvbuf`, `fflush`

## setenv

Sets a variable of the calling process.

**SYNOPSIS**

```zig
fn setenv(base: *LibCBase, name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) c_int
```

**SINCE**

1.1. LVO -356.

**INPUTS**

- `name`: the variable's name: not empty, and without a `=`. Capitals
  and small letters are the same variable, as dos has it.
- `value`: what it is to hold.
- `overwrite`: 0 to leave a variable that is there - the process's own
  or ENV:'s - as it is.

**RESULT**

0: the variable holds `value`, or was there and `overwrite` is 0. -1
with errno EINVAL for a name that is empty or holds a `=`, ENOMEM when
there is no memory, and otherwise what dos's `SetVar` failed with.

**BEHAVIOR**

The variable is the calling process's local one - what the shell's
`Set` makes (dos's `SetVar` with LV_VAR and GVF_LOCAL_ONLY). `getenv`
answers it before anything ENV: holds, and every command started with
`system` is handed a copy. ENV: itself, which every process sees, is
not written to.

The first time the opener changes a name, what the process's variable
held is noted, and closing the library puts it back - or takes the
variable away again, when there was none. A program runs on the
process of the shell that started it: without that, what it set would
stay in that shell after it.

**CONTEXT**

- Waits: for the pool's lock.
- Interrupts: no: it allocates.
- Locks: the heap's own.
- Process: a Process: a Task that is none has no variables, and the
  call fails with ENOENT.

**NOTES**

`getenv` reads a value as text, up to its first newline: a value set
with a newline in it comes back cut there. A text `getenv` handed out
for the name before keeps its bytes until the name is asked again.

**SEE ALSO**

`getenv`, `unsetenv`, `putenv`, `system`

## setlocale

Asks for a locale, or asks which one holds: "C" is the one there is.

**SYNOPSIS**

```zig
fn setlocale(base: *LibCBase, category: c_int, name: ?[*:0]const u8) ?[*:0]const u8
```

**SINCE**

1.1. LVO -1228.

**INPUTS**

- `category`: which part of the locale: LC_CTYPE (0), LC_NUMERIC
  (1), LC_TIME (2), LC_COLLATE (3), LC_MONETARY (4), LC_MESSAGES (5)
  or LC_ALL (6).
- `name`: the locale wanted: "C", "POSIX", or "" for the one the
  user set, which is "C" here too. Null asks which one holds and
  changes nothing.

**RESULT**

"C". Null for any other name and for a category that is none of the
seven: the locale stays as it is, which is "C".

**BEHAVIOR**

The library has the "C" locale and no other: the decimal point is a
point, letters are ASCII's, strings are compared byte by byte, and
days and months have their English names. So nothing changes with
this call, and what it answers is the same at every call.

The user's language and country, which locale.library keeps, are not
looked at: a C program writes and reads numbers the same on every
machine.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The name is the library's: read it, and neither write into it nor
free it. It is a string until the library is closed.

**SEE ALSO**

`localeconv`, `strcoll`, `strftime`

## setsockopt

Sets one of a socket's options.

**SYNOPSIS**

```zig
fn setsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*const anyopaque, length: libc.socklen_t) c_int
```

**SINCE**

1.3. LVO -1752.

**INPUTS**

- `fd`: a socket's descriptor.
- `level`: whose option: SOL_SOCKET, IPPROTO_TCP, IPPROTO_IP or
  IPPROTO_IPV6.
- `option`: SO_REUSEADDR, SO_KEEPALIVE, SO_BROADCAST, SO_LINGER,
  SO_SNDBUF, SO_RCVBUF, SO_SNDTIMEO, SO_RCVTIMEO; TCP_NODELAY; the
  multicast options of IP and IPv6; IPV6_V6ONLY.
- `value`: the value: an `int` for most, a `struct linger` for
  SO_LINGER, a `struct timeval` for the two times, an `ip_mreq` or
  `ipv6_mreq` for a group.
- `length`: the value's size.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, ENOPROTOOPT for an option the
stack does not have, EINVAL for a value of the wrong size or a time
that is none, EDOM for a time longer than the stack counts.

**BEHAVIOR**

The stack's `SetSockOpt`, with the value as it is - but for
SO_SNDTIMEO and SO_RCVTIMEO, whose `struct timeval` is turned into
the stack's. A time of zero waits for ever. A receive that ran out
of its time fails with EAGAIN.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`getsockopt`, bsdsocket.library's `SetSockOpt`

## setvbuf

How a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with what buffer; 0, or not 0 when it cannot be.

**SYNOPSIS**

```zig
fn setvbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8, mode: c_int, size: usize) c_int
```

**SINCE**

1.0. LVO -428.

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

## shutdown

Ends the receiving, the sending, or both, of a socket that stays open.

**SYNOPSIS**

```zig
fn shutdown(base: *LibCBase, fd: c_int, how: c_int) c_int
```

**SINCE**

1.3. LVO -1744.

**INPUTS**

- `fd`: a socket's descriptor.
- `how`: SHUT_RD, SHUT_WR or SHUT_RDWR.

**RESULT**

0. -1 with errno EBADF, ENOTSOCK, EINVAL for another `how`,
ENOTCONN for a socket without a connection, EOPNOTSUPP for one
that is no stream socket.

**BEHAVIOR**

The stack's `Shutdown`, for stream sockets alone. SHUT_WR sends
what is still to be sent and then the end of the stream, which the
peer reads as 0 bytes; the socket still receives. SHUT_RD drops
what waits to be read and what comes later. The descriptor stays
until `close`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the stack's, inside the call.
- Process: a Task will do: the one the opener's socket calls belong
  to.

**SEE ALSO**

`close`, `send`, bsdsocket.library's `Shutdown`

## signal

Says what a signal does from now on: call a function, nothing, or the default action.

**SYNOPSIS**

```zig
fn signal(base: *LibCBase, number: c_int, handler: libc.SignalHandler) libc.SignalHandler
```

**SINCE**

1.1. LVO -1236.

**INPUTS**

- `number`: SIGINT (2), SIGILL (4), SIGABRT (6), SIGFPE (8), SIGSEGV
  (11) or SIGTERM (15).
- `handler`: the address of a `fn (c_int) callconv(.c) void`, which
  is called with the signal's number; SIG_IGN (1), and the signal
  does nothing; or SIG_DFL (0), the default action.

**RESULT**

What the signal did before: a handler's address, SIG_IGN or SIG_DFL.
SIG_ERR (all bits set) and errno EINVAL for a number that is none of
the six.

**BEHAVIOR**

Every signal starts with the default action, which ends the program:
for SIGINT as dos's own commands end at Ctrl-C, with the line
"***Break" and the return code 5; for the others with a line on the
standard error stream ("aborted" for SIGABRT) and the code 20. The
`atexit` handlers are not called; the streams are written out.

A signal happens in two ways. The program raises it (`raise`,
`abort`). And Ctrl-C at the console is SIGINT: exec's break signal,
which the library looks at before a stream is read or written, while
a read waits at the console for a line (since 1.5), and when
`nanosleep` waits. Nothing else sends one: there is no SIGSEGV from a
bad pointer and no SIGFPE from a division by 0.

A handler is called by the library where it looked, as any function
is called: on the program's task and stack, between two of the
program's own steps, never in the middle of one. It may call any
function of the library and may leave by `longjmp`. It stays the
signal's handler while it runs and after: it is not put back to the
default, and the signal is not held off meanwhile.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The handlers are the opener's, kept in its base: another opener of
the library has its own six.

**NOTES**

A program that waits at the console for a line sees Ctrl-C at once:
the console gives the read back (dos.library 1.32, its AbortPkt), and
when the program goes on - SIGINT handled or ignored - the read waits
again, what was typed of the line kept. On an older dos the read
waits for its line first. One that computes without reading, writing
or sleeping does not see Ctrl-C until it does.

C code without a program of its own - part of a library that opened
libc.library for itself - has no default action, since there is no
program for it to end, and its task's Ctrl-C is left alone until it
sets a handler for SIGINT.

**SEE ALSO**

`raise`, `libc_way_out`, `nanosleep`

## sin

Answers the sine of an angle in radians.

**SYNOPSIS**

```zig
fn sin(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -572.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The sine, from -1 to 1.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
sin(1e300) is as good as sin(1).

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cos`, `tan`, `asin`

## sinf

Answers the sine of an angle in radians, for a float.

**SYNOPSIS**

```zig
fn sinf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -576.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The sine, from -1 to 1.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
sin(1e300) is as good as sin(1).

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sin`, `cos`, `tan`, `asin`

## sinh

Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2.

**SYNOPSIS**

```zig
fn sinh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -644.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic sine, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. An answer too large for the
type is an infinity with the sign of `x`, with errno ERANGE. A NaN
answers a NaN.

A double overflows for an `x` beyond 710.47 either way.

The answer is within 2 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cosh`, `tanh`, `asinh`

## sinhf

Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a float.

**SYNOPSIS**

```zig
fn sinhf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -648.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic sine, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. An answer too large for the
type is an infinity with the sign of `x`, with errno ERANGE. A NaN
answers a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sinh`, `cosh`, `tanh`, `asinh`

## sinhl

Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a long double.

**SYNOPSIS**

```zig
fn sinhl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -652.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic sine, with the sign of `x`.

**BEHAVIOR**

A zero and an infinity answer themselves. An answer too large for the
type is an infinity with the sign of `x`, with errno ERANGE. A NaN
answers a NaN.

A double overflows for an `x` beyond 710.47 either way.

At the precision of a double the answer is within 2 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`sinh`, `cosh`, `tanh`, `asinh`

## sinl

Answers the sine of an angle in radians, for a long double.

**SYNOPSIS**

```zig
fn sinl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -580.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The sine, from -1 to 1.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

An angle of any size is reduced by a pi of as many bits as it takes:
sin(1e300) is as good as sin(1).

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`sin`, `cos`, `tan`, `asin`

## sleep

Waits `seconds` seconds.

**SYNOPSIS**

```zig
fn sleep(base: *LibCBase, seconds: c_uint) c_uint
```

**SINCE**

1.2. LVO -1688.

**INPUTS**

- `seconds`: how long.

**RESULT**

0: the whole time has passed.

**BEHAVIOR**

dos's `Delay`, 50 ticks for each second; other tasks run meanwhile.
Nothing cuts the wait short: no signal interrupts a call here.

**CONTEXT**

- Waits: yes.
- Interrupts: no.
- Locks: none may be held around it.
- Process: a Task will do.

**SEE ALSO**

`usleep`

## socket

Makes a socket and answers its descriptor.

**SYNOPSIS**

```zig
fn socket(base: *LibCBase, domain: c_int, kind: c_int, protocol: c_int) c_int
```

**SINCE**

1.3. LVO -1708.

**INPUTS**

- `domain`: AF_INET or AF_INET6.
- `kind`: SOCK_STREAM, SOCK_DGRAM or SOCK_RAW, with SOCK_NONBLOCK
  and SOCK_CLOEXEC or'ed in at will.
- `protocol`: 0 for the kind's own, or IPPROTO_TCP, IPPROTO_UDP,
  and for SOCK_RAW the protocol the socket speaks.

**RESULT**

The descriptor: the lowest number free in the opener's table. -1
with errno ENETDOWN when bsdsocket.library cannot be opened,
EAFNOSUPPORT, ESOCKTNOSUPPORT or EPROTONOSUPPORT for what the stack
does not have, EMFILE when the table or the stack's own is full,
ENOMEM.

**BEHAVIOR**

The first socket call of an opener opens bsdsocket.library for it;
closing libc.library closes it. The stack's `Socket` makes the
socket, and the descriptor table takes it as it takes a file:
`read`, `write`, `close`, `dup`, `dup2`, `fcntl` and `fstat` work on
the number, `select` and `poll` take it among files. SOCK_NONBLOCK
is O_NONBLOCK set from the start, SOCK_CLOEXEC is FD_CLOEXEC.

**CONTEXT**

- Waits: yes, the first time: bsdsocket.library is loaded.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do, where the library is in memory. The
  task that makes the opener's first socket call is the one all its
  socket calls belong to (`socket/_socket.zig`).

**OWNERSHIP**

The socket is the opener's until `close`; closing the library
closes what is left.

**NOTES**

There is no AF_UNIX, and no `socketpair`.

**SEE ALSO**

`connect`, `bind`, `close`, bsdsocket.library's `Socket`

## sqrt

Answers the square root of `x`.

**SYNOPSIS**

```zig
fn sqrt(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -824.

**INPUTS**

- `x`: a number that is 0 or above.

**RESULT**

The root, 0 or above.

**BEHAVIOR**

A zero answers itself, its sign kept, and +inf answers +inf. An `x`
below 0, minus infinity among them, is a domain error: a NaN, and errno
EDOM. A NaN answers a NaN.

The answer is the number of the type nearest the true root.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`cbrt`, `hypot`, `pow`

## sqrtf

Answers the square root of `x`, for a float.

**SYNOPSIS**

```zig
fn sqrtf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -828.

**INPUTS**

- `x`: a number that is 0 or above.

**RESULT**

The root, 0 or above.

**BEHAVIOR**

A zero answers itself, its sign kept, and +inf answers +inf. An `x`
below 0, minus infinity among them, is a domain error: a NaN, and errno
EDOM. A NaN answers a NaN.

The answer is the number of the type nearest the true root.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sqrt`, `cbrt`, `hypot`, `pow`

## sqrtl

Answers the square root of `x`, for a long double.

**SYNOPSIS**

```zig
fn sqrtl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -832.

**INPUTS**

- `x`: a number that is 0 or above.

**RESULT**

The root, 0 or above.

**BEHAVIOR**

A zero answers itself, its sign kept, and +inf answers +inf. An `x`
below 0, minus infinity among them, is a domain error: a NaN, and errno
EDOM. A NaN answers a NaN.

The answer is the number of the type nearest the true root.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`sqrt`, `cbrt`, `hypot`, `pow`

## srand

Begins the opener's sequence of random numbers anew from `seed`.

**SYNOPSIS**

```zig
fn srand(base: *LibCBase, seed: c_uint) void
```

**SINCE**

1.0. LVO -308.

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

## stat

Fills in what dos says of a file or directory.

**SYNOPSIS**

```zig
fn stat(base: *LibCBase, path: [*:0]const u8, info: *libc.stat) c_int
```

**SINCE**

1.2. LVO -1616.

**INPUTS**

- `path`: the file or directory.
- `info`: what is filled in.

**RESULT**

0. -1, `info` as it was, with errno ENOENT for nothing of that
name, EBUSY for a file somebody has for itself alone, ENODEV for a
device nobody knows.

**BEHAVIOR**

The object is locked and examined (dos's `Lock`, `Examine`).
- `st_mode`: S_IFDIR or S_IFREG, and the protection as mode bits: r
  for all when reading is allowed, w for the user when writing is,
  x for all when executing is - and always for a directory. A file
  as dos makes it is 0755.
- `st_size`, and `st_blocks` counted from it in units of 512.
- `st_mtim`, `st_atim`, `st_ctim`: the one date dos keeps, when the
  file was last changed, as seconds from 1.1.1970 UTC by the
  system's time zone, to a fiftieth of a second.
- `st_dev`, `st_ino`: numbers made from the volume's name and from
  the file's whole name. Two names for one file - through an assign,
  in other letters - answer the same numbers; a file renamed
  answers others.
- `st_uid`, `st_gid`: what the file system keeps as the owner, 0
  where it keeps none. `st_nlink` is 1.

`lstat` is this call under a second name: dos follows a soft link
whenever a name is locked, so the link itself is never what is
examined.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**BUGS**

- A file another program opened by dos's MODE_NEWFILE, which it has
  for itself alone, cannot be locked: EBUSY until it is closed.
- `lstat` never answers S_IFLNK. `readlink` tells a link, and
  `readdir` names one as DT_LNK.
- Two hard links to one file answer two `st_ino`.

**SEE ALSO**

`fstat`, `access`, `chmod`, `utime`

## stpcpy

Copies a string with its NUL and answers where the copy ends.

**SYNOPSIS**

```zig
fn stpcpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8) [*:0]u8
```

**SINCE**

1.1. LVO -176.

**INPUTS**

- `to`: where the copy goes: room for the string and its NUL.
- `from`: the string.

**RESULT**

The address of the NUL written into `to`: where a string added next
would begin.

**BEHAVIOR**

`strcpy`, with another answer: strings are put one after the other
without their lengths being counted again. The two must not overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcpy`, `stpncpy`

## stpncpy

Copies at most `count` bytes of a string, fills up with NULs, and answers where the copy ends.

**SYNOPSIS**

```zig
fn stpncpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) [*]u8
```

**SINCE**

1.1. LVO -180.

**INPUTS**

- `to`: where the copy goes: `count` bytes.
- `from`: the string.
- `count`: how many bytes are written, no more and no fewer.

**RESULT**

The address of the first NUL written into `to`; `to` + `count` when
the string has `count` bytes or more, and `to` then holds no NUL.

**BEHAVIOR**

`strncpy`, with another answer. Exactly `count` bytes are written: the
string's, and NULs after them when it is shorter. The two must not
overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strncpy`, `stpcpy`

## strcasecmp

Compares two strings with ASCII's capitals taken as small letters.

**SYNOPSIS**

```zig
fn strcasecmp(base: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) c_int
```

**SINCE**

1.1. LVO -164.

**INPUTS**

- `a`: the first string.
- `b`: the second.

**RESULT**

0 when the strings are the same but for the case of ASCII's letters.
Otherwise the difference of the first two bytes that differ, each as
an unsigned byte and a capital as its small letter: below 0 when `a`
stands first, above when `b` does.

**BEHAVIOR**

`strcmp` on the bytes as `tolower` would make them: `A` to `Z` are
compared as `a` to `z`, every other byte as it is. So the order is
that of the small letters - `_` stands before `a`, and `Z` after it. A
byte above 127 has no case here: `Ä` and `ä`, two bytes each in UTF-8,
are different strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The "C" locale is the only one, so the folding is ASCII's. For names
as dos compares them - by Unicode's folding - there is
utility.library's `Stricmp`.

**SEE ALSO**

`strncasecmp`, `strcasestr`, `strcmp`

## strcasestr

Finds the first place `part` stands in a string, whatever the case of ASCII's letters.

**SYNOPSIS**

```zig
fn strcasestr(base: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -192.

**INPUTS**

- `text`: the string searched.
- `part`: the string looked for.

**RESULT**

The address in `text` where the first run begins that equals `part`
but for the case of ASCII's letters. `text` for an empty part. Null
when there is none.

**BEHAVIOR**

`strstr` with the bytes compared as `strcasecmp` compares them: `A` to
`Z` as `a` to `z`, every other byte as it is.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The part is tried at each place in turn: a part of many equal letters
in a text of many more costs the product of the two lengths, which
`strstr`'s search does not.

**SEE ALSO**

`strstr`, `strcasecmp`

## strcat

Adds a string to the end of another.

**SYNOPSIS**

```zig
fn strcat(base: *LibCBase, to: [*:0]u8, from: [*:0]const u8) [*:0]u8
```

**SINCE**

1.0. LVO -104.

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

1.0. LVO -120.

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

1.0. LVO -112.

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

1.0. LVO -96.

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

1.0. LVO -136.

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

1.0. LVO -148.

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

1.0. LVO -152.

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

## strerror_r

Copies what an errno value means into a buffer.

**SYNOPSIS**

```zig
fn strerror_r(base: *LibCBase, code: c_int, buffer: [*]u8, size: usize) c_int
```

**SINCE**

1.1. LVO -208.

**INPUTS**

- `code`: an errno value, one of `E*`, or 0.
- `buffer`: where the text goes.
- `size`: how many bytes the buffer has, the NUL counted.

**RESULT**

0. EINVAL for a number that is none of the library's errno values: the
buffer then says "Unknown error". ERANGE when the text did not fit:
the buffer holds its beginning, with a NUL when `size` is not 0. errno
itself is left as it is.

**BEHAVIOR**

POSIX's `strerror_r`, the one that answers a number: the text is
`strerror`'s, copied.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

`strerror`'s own texts are constants of the library, so it is as safe
from several tasks as this call is. GNU's `strerror_r`, which answers
a `char *`, is not here.

**SEE ALSO**

`strerror`

## strftime

Writes a date and time as text, each `%` conversion of the format replaced by a part of them.

**SYNOPSIS**

```zig
fn strftime(base: *LibCBase, text: [*]u8, size: usize, format: [*:0]const u8, fields: *const libc.tm) usize
```

**SINCE**

1.1. LVO -1192.

**INPUTS**

- `text`: where the text goes.
- `size`: how many bytes there are, the NUL's among them.
- `format`: what to write: every byte as it is, but for the
  conversions.
- `fields`: the date and time, as they stand: nothing is put right
  or worked out, so `tm_wday` and `tm_yday` have to be true for the
  conversions that read them - `mktime` makes them so.

**RESULT**

How many bytes were written, the NUL not counted. 0 when the text
and its NUL do not fit in `size` bytes; what `text` holds then is not
to be read. 0 is also the length of an empty text.

**BEHAVIOR**

Every conversion of C99, as the "C" locale writes it:
- `%a`, `%A`: the weekday's name, three letters or whole (Sun,
  Sunday). `%b`, `%h`, `%B`: the month's (Jan, January).
- `%d`: the day of the month, two digits (01-31). `%e`: the same
  with a space for the first digit. `%j`: the day of the year, three
  digits (001-366).
- `%m`: the month (01-12). `%y`: the year's last two digits. `%Y`:
  the year, four digits or more. `%C`: the century, the year divided
  by 100 (20).
- `%H`: the hour (00-23). `%I`: the hour of twelve (01-12). `%p`: AM
  or PM. `%M`: the minute. `%S`: the second (00-60).
- `%u`: the weekday from Monday, 1 to 7. `%w`: the weekday from
  Sunday, 0 to 6.
- `%U`: the week of the year, the first Sunday starting week 01 and
  the days before it week 00. `%W`: the same with Monday.
- `%V`, `%G`, `%g`: the week of ISO 8601 (01-53), which starts on
  Monday and belongs to the year its Thursday is in, that year with
  four digits, and its last two. Around the new year `%G` is not
  `%Y`.
- `%D`: `%m/%d/%y`. `%F`: `%Y-%m-%d`. `%R`: `%H:%M`. `%T`:
  `%H:%M:%S`. `%r`: `%I:%M:%S %p`.
- `%c`: `%a %b %e %H:%M:%S %Y`. `%x`: `%m/%d/%y`. `%X`: `%H:%M:%S`.
- `%z`: the zone as hours and minutes east of UTC (+0100, -0330),
  from `tm_gmtoff`. `%Z`: the zone's name: "UTC" for a `tm` that
  `gmtime` filled, else the opener's name for standard or summer
  time, as `tm_isdst` says. Both write nothing when `tm_isdst` is
  below 0.
- `%n`: a newline. `%t`: a tab. `%%`: a percent sign.

An `E` or an `O` between the `%` and the letter asks for a locale's
other way of writing and changes nothing here. A `%` followed by
anything else is written as it stands, both characters.

A field that is out of its range is written as the number it is; a
weekday or month that has no name, as "?". Nothing is read outside
the `tm`.

**CONTEXT**

- Waits: for `%Z`, at the opener's first call that needs the zone;
  no otherwise.
- Interrupts: no.
- Locks: none.
- Process: a Task will do; `%Z` reads the zone as `localtime_r`
  does.

**NOTES**

`%Y` pads the year to four digits with zeros (0099), so that `%F` is
ISO 8601's date for every year from 0000 to 9999.

There is no flag and no width between the `%` and the letter, as
POSIX has them (`%-d`, `%10Y`): C does not.

**SEE ALSO**

`localtime_r`, `gmtime_r`, `mktime`, `asctime`

## strlcat

Adds a string to the one in a buffer of `size` bytes, cut to fit.

**SYNOPSIS**

```zig
fn strlcat(base: *LibCBase, to: [*]u8, from: [*:0]const u8, size: usize) usize
```

**SINCE**

1.1. LVO -204.

**INPUTS**

- `to`: the buffer, holding a string.
- `from`: the string to add.
- `size`: how many bytes the buffer has in all, the NUL counted.

**RESULT**

The length the two strings have together, whether they fitted or not:
the second was cut when the answer is `size` or more. When the buffer
holds no NUL in its `size` bytes, `size` and the length of `from`, and
nothing is written.

**BEHAVIOR**

As much of `from` as fits is put behind the string in `to`, and a NUL
after it: the buffer holds at most `size` - 1 bytes of text.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strlcpy`, `strncat`

## strlcpy

Copies a string into a buffer of `size` bytes, cut to fit.

**SYNOPSIS**

```zig
fn strlcpy(base: *LibCBase, to: ?[*]u8, from: [*:0]const u8, size: usize) usize
```

**SINCE**

1.1. LVO -200.

**INPUTS**

- `to`: the buffer; it may be null when `size` is 0.
- `from`: the string.
- `size`: how many bytes the buffer has, the NUL counted.

**RESULT**

The length of `from`, whether it fitted or not: the copy was cut when
the answer is `size` or more.

**BEHAVIOR**

At most `size` - 1 bytes are copied and a NUL after them, so the
buffer holds a string whenever `size` is not 0; with a `size` of 0
nothing is written. The rest of the buffer is left as it was, where
`strncpy` would fill it.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strlcat`, `strncpy`

## strlen

Counts the bytes a string has before its NUL.

**SYNOPSIS**

```zig
fn strlen(base: *LibCBase, text: [*:0]const u8) usize
```

**SINCE**

1.0. LVO -88.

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

## strncasecmp

Compares at most `count` bytes of two strings with ASCII's capitals taken as small letters.

**SYNOPSIS**

```zig
fn strncasecmp(base: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) c_int
```

**SINCE**

1.1. LVO -168.

**INPUTS**

- `a`: the first string; it need not end in a NUL when it has `count`
  bytes.
- `b`: the second, likewise.
- `count`: the most bytes compared.

**RESULT**

0 when the first `count` bytes are the same but for the case of
ASCII's letters, or both strings end before a difference. Otherwise
the difference of the first two bytes that differ, as `strcasecmp`
answers it. 0 for a `count` of 0.

**BEHAVIOR**

As `strcasecmp`, and no byte past `count` or past a NUL is read.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`strcasecmp`, `strncmp`

## strncat

Adds at most `count` bytes of a string to the end of another, and a NUL.

**SYNOPSIS**

```zig
fn strncat(base: *LibCBase, to: [*:0]u8, from: [*]const u8, count: usize) [*:0]u8
```

**SINCE**

1.0. LVO -108.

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

1.0. LVO -116.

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

1.0. LVO -100.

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

## strndup

Copies at most `most` bytes of a string onto the opener's heap.

**SYNOPSIS**

```zig
fn strndup(base: *LibCBase, text: [*]const u8, most: usize) ?[*:0]u8
```

**SINCE**

1.1. LVO -172.

**INPUTS**

- `text`: the string; it need not end in a NUL when it has `most`
  bytes.
- `most`: the most bytes copied.

**RESULT**

The copy: the string's bytes up to its NUL or `most` of them,
whichever comes first, and a NUL. Null with errno ENOMEM when there is
no memory.

**BEHAVIOR**

No byte past `most` or past the NUL is read. The block is as long as
the copy needs, not `most` + 1 bytes.

**CONTEXT**

- Waits: for the pool's lock.
- Interrupts: no: it allocates.
- Locks: the heap's own.
- Process: a Task will do.

**OWNERSHIP**

The copy is the caller's, to give back with `free`; what is left goes
with the heap when the library is closed.

**SEE ALSO**

`strdup`, `strnlen`, `free`

## strnlen

Counts the bytes a string has before its NUL, up to `most`.

**SYNOPSIS**

```zig
fn strnlen(base: *LibCBase, text: [*]const u8, most: usize) usize
```

**SINCE**

1.0. LVO -92.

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

1.0. LVO -140.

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

1.0. LVO -124.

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

## strsep

Cuts the next field off a string, empty fields among them.

**SYNOPSIS**

```zig
fn strsep(base: *LibCBase, text: *?[*:0]u8, separators: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -196.

**INPUTS**

- `text`: where the rest of the string is kept: the string at first.
  It is moved behind the field, and to null when the field was the
  last.
- `separators`: the bytes that end a field.

**RESULT**

The field: what `text` held when the call was made. Null when it held
null.

**BEHAVIOR**

The first byte of the string that is one of `separators` is made a
NUL, and `text` is told the byte behind it. When there is none, the
whole rest is the field and `text` becomes null. Two separators next
to each other have an empty field between them, which `strtok` would
pass over; the place is the caller's own, so fields of several strings
may be cut in turns.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The field is a part of the caller's own string, which is written into.

**SEE ALSO**

`strtok_r`, `strcspn`

## strspn

Counts the bytes at the start of a string that are all in `set`.

**SYNOPSIS**

```zig
fn strspn(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) usize
```

**SINCE**

1.0. LVO -132.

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

1.0. LVO -128.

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

1.0. LVO -292.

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

1.0. LVO -344.

**INPUTS**

- `text`: the string, as `strtod` reads one.
- `end`: told where the number ended, or null.

**RESULT**

The number as a float. An infinity with errno ERANGE for one too
large for a float, and 0 with errno ERANGE for one that is not 0 and
too small to be anything else.

**BEHAVIOR**

The string is read as `strtod` reads it. From 1.1 a decimal number
is rounded once, from its digits to the nearest float, a tie to the
even one; 1.0 rounded the double `strtod` answers.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

A hexadecimal number is still rounded twice, to a double and then to
a float. For one of more than 53 bits that lies almost exactly
between two floats that can give the neighbour of the nearest float.

**SEE ALSO**

`strtod`, `strtold`, `atof`

## strtok

Cuts the next token off a string, the place kept for the opener.

**SYNOPSIS**

```zig
fn strtok(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8) ?[*:0]u8
```

**SINCE**

1.0. LVO -156.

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

1.0. LVO -144.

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

1.0. LVO -284.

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

1.0. LVO -348.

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

1.0. LVO -288.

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

1.0. LVO -160.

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

## symlink

Makes a soft link: a name that leads to `target`.

**SYNOPSIS**

```zig
fn symlink(base: *LibCBase, target: [*:0]const u8, path: [*:0]const u8) c_int
```

**SINCE**

1.2. LVO -1608.

**INPUTS**

- `target`: the path the link holds. It need not lead anywhere.
- `path`: the link's name.

**RESULT**

0. -1 with errno EEXIST when `path` is taken, ENOENT for an empty
target, ENAMETOOLONG, EPERM when the file system has no soft links
(the RAM disk, FAT).

**BEHAVIOR**

dos's `MakeLink`. dos follows the link whenever the name is locked
or opened, from the link's directory for a target without a device.
The target is kept as dos reads paths: with POSIX's paths on it is
translated first (`../x` is kept as `/x`), and without a look at
whether its device is there.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`readlink`, `link`, `unlink`

## sysconf

One of the system's limits or sizes.

**SYNOPSIS**

```zig
fn sysconf(base: *LibCBase, name: c_int) c_long
```

**SINCE**

1.2. LVO -1696.

**INPUTS**

- `name`: one of the _SC_* names below.

**RESULT**

The number. -1, errno as it was, for a name that has no limit here;
-1 with errno EINVAL for a name the library does not know.

**BEHAVIOR**

- _SC_PAGESIZE: 4096. No call here maps memory by pages; it is the
  size programs round their buffers to.
- _SC_OPEN_MAX: 1024, the descriptors an opener can have.
- _SC_CLK_TCK: 50, dos's ticks in a second.
- _SC_NPROCESSORS_CONF, _SC_NPROCESSORS_ONLN: the cores exec runs
  tasks on (`CoreCount`).
- _SC_PHYS_PAGES, _SC_AVPHYS_PAGES: exec's memory, all of it and
  what is free now, in units of 4096 bytes.
- _SC_HOST_NAME_MAX: 255. _SC_LINE_MAX: 2048.
  _SC_GETPW_R_SIZE_MAX: 1024. _SC_NGROUPS_MAX: 0.
- _SC_ARG_MAX, _SC_CHILD_MAX: -1, no limit of the system's own.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: exec's memory lock, for the two that count memory.
- Process: a Task will do.

**SEE ALSO**

`getpid`

## system

Runs a command line in a shell and waits for it.

**SYNOPSIS**

```zig
fn system(base: *LibCBase, command: ?[*:0]const u8) c_int
```

**SINCE**

1.1. LVO -352.

**INPUTS**

- `command`: the line, as it would be typed at the shell: a command
  with its arguments, redirections and all. Null to ask whether a
  shell is there.

**RESULT**

For null: 1, a shell is always there. Otherwise the return code of the
last command the line ran - 0, or dos's 5 (a warning), 10 (an error)
and 20 (a failure), or whatever the command answered; a command the
shell does not find answers the shell's own code for that. -1 with
errno when no shell could be started at all: ENOMEM, or what dos
failed with.

**BEHAVIOR**

Everything the opener's streams hold is written out first, so that
what the program wrote stands before what the command writes. Then
dos's `SystemTagList` runs the line in a shell of its own, on a
process of its own, and the call waits for it. The shell is handed
copies of the calling process's local variables - what `setenv` set
among them -, its current directory and its path, and it reads and
writes the opener's standard input and output: the process's own, or
the file `freopen` put in their place.

**CONTEXT**

- Waits: yes: for the command to end.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Process.

**NOTES**

The answer is the command's return code itself, not a status to be
taken apart: there are no `WEXITSTATUS` and its like here. What the
command changes of its own variables or directory is gone with its
shell.

**SEE ALSO**

`getenv`, `setenv`

## tan

Answers the tangent of an angle in radians.

**SYNOPSIS**

```zig
fn tan(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -584.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The tangent: any number.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

No number of the type is an odd multiple of pi/2 exactly, so the
tangent is large near one and never infinite.

The answer is within 1 unit in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sin`, `cos`, `atan`

## tanf

Answers the tangent of an angle in radians, for a float.

**SYNOPSIS**

```zig
fn tanf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -588.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The tangent: any number.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

No number of the type is an odd multiple of pi/2 exactly, so the
tangent is large near one and never infinite.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`tan`, `sin`, `cos`, `atan`

## tanh

Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x).

**SYNOPSIS**

```zig
fn tanh(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -656.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic tangent, from -1 to 1, with the sign of `x`.

**BEHAVIOR**

A zero answers itself, and an infinity 1 with its sign. A NaN answers a
NaN. There is no error.

The answer is within 3 units in the last place of the true one, as
measured against a reference of 113 bits; that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`sinh`, `cosh`, `atanh`

## tanhf

Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x), for a float.

**SYNOPSIS**

```zig
fn tanhf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -660.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic tangent, from -1 to 1, with the sign of `x`.

**BEHAVIOR**

A zero answers itself, and an infinity 1 with its sign. A NaN answers a
NaN. There is no error.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`tanh`, `sinh`, `cosh`, `atanh`

## tanhl

Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x), for a long double.

**SYNOPSIS**

```zig
fn tanhl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -664.

**INPUTS**

- `x`: any number.

**RESULT**

The hyperbolic tangent, from -1 to 1, with the sign of `x`.

**BEHAVIOR**

A zero answers itself, and an infinity 1 with its sign. A NaN answers a
NaN. There is no error.

At the precision of a double the answer is within 3 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`tanh`, `sinh`, `cosh`, `atanh`

## tanl

Answers the tangent of an angle in radians, for a long double.

**SYNOPSIS**

```zig
fn tanl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -592.

**INPUTS**

- `x`: the angle, in radians.

**RESULT**

The tangent: any number.

**BEHAVIOR**

A zero answers itself, its sign kept. An infinity is a domain error: a
NaN, and errno EDOM. A NaN answers a NaN.

No number of the type is an odd multiple of pi/2 exactly, so the
tangent is large near one and never infinite.

At the precision of a double the answer is within 1 unit in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`tan`, `sin`, `cos`, `atan`

## tgamma

Gamma(x).

## tgammaf

Answers the gamma function of `x`, for a float.

**SYNOPSIS**

```zig
fn tgammaf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -924.

**INPUTS**

- `x`: any number that is not 0 or a negative whole number.

**RESULT**

gamma(x): (x - 1)! for a whole `x` above 0.

**BEHAVIOR**

The whole numbers from 1 to 23 answer their factorial exactly. A
negative whole number, and minus infinity, is a domain error: a NaN,
and errno EDOM. 0 is a pole: an infinity with its sign, and errno
ERANGE. tgamma(+inf) is +inf. An answer too large for the type is +inf,
and one too small to be anything but 0 - far below 0, between the poles
- is a 0 with the answer's sign, each with errno ERANGE. A NaN answers
a NaN.

What is too large or too small is told by a float's range, though the
arithmetic is a double's: the double answer is rounded to a float, and
errno set to ERANGE when that makes an infinity of a finite number or a
0 of one that is not.

The arithmetic is done in double precision and the answer rounded to a
float once: it is within 1 unit in the last place of the true one, and
the float nearest it but for the rare tie.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`tgamma`, `lgamma`, `exp`, `pow`

## tgammal

Answers the gamma function of `x`, for a long double.

**SYNOPSIS**

```zig
fn tgammal(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -928.

**INPUTS**

- `x`: any number that is not 0 or a negative whole number.

**RESULT**

gamma(x): (x - 1)! for a whole `x` above 0.

**BEHAVIOR**

The whole numbers from 1 to 23 answer their factorial exactly. A
negative whole number, and minus infinity, is a domain error: a NaN,
and errno EDOM. 0 is a pole: an infinity with its sign, and errno
ERANGE. tgamma(+inf) is +inf. An answer too large for the type is +inf,
and one too small to be anything but 0 - far below 0, between the poles
- is a 0 with the answer's sign, each with errno ERANGE. A NaN answers
a NaN.

A double overflows for an `x` from 171.63 on, and is 0 from -184 down.

At the precision of a double the answer is within 10 units in the last
place of the true one, as measured against a reference of 113 bits;
that is not proven.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`tgamma`, `lgamma`, `exp`, `pow`

## time

Answers the time now: seconds since 1 January 1970, 00:00 UTC.

**SYNOPSIS**

```zig
fn time(base: *LibCBase, result: ?*libc.time_t) libc.time_t
```

**SINCE**

1.1. LVO -1144.

**INPUTS**

- `result`: told the same number, unless it is null.

**RESULT**

The seconds. There is no failure.

**BEHAVIOR**

The system's clock is read (timer.device's `GetSysTime`). It keeps
the local time of the system's zone, counted from 1978, and
utility.library takes the zone off (`DateToUtc`): what is answered is
UTC, whatever zone the clock is set to, and does not jump when summer
time starts. It does jump when the clock is set. Days have 86400
seconds: there are no leap seconds in the count.

**CONTEXT**

- Waits: at an opener's first call for the time, which opens
  timer.device and utility.library; no after that.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**NOTES**

A `time_t` is 64 bits wide: the count does not end in 2038. The
system's clock counts in 32 bits from 1978 and ends in 2114.

**SEE ALSO**

`gettimeofday`, `clock_gettime`, `localtime`, `difftime`

## timegm

Answers the time a date and time of day in UTC name, and puts the `tm` right: `gmtime`'s way back.

**SYNOPSIS**

```zig
fn timegm(base: *LibCBase, fields: *libc.tm) libc.time_t
```

**SINCE**

1.1. LVO -1196.

**INPUTS**

- `fields`: `tm_year`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min` and
  `tm_sec` say when; the others are not read. All of it is rewritten
  as `gmtime_r` would fill it for the answer.

**RESULT**

The seconds since 1 January 1970, 00:00 UTC. -1, errno EOVERFLOW and
`fields` as it was, when the year is beyond what a `tm` holds.

**BEHAVIOR**

A field outside its range is carried into the next, as `mktime`
carries it. No zone is looked at.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**NOTES**

Not C's and not POSIX's, but what every system has beside `mktime`.

**SEE ALSO**

`gmtime_r`, `mktime`

## timespec_get

Tells the time now in seconds since 1 January 1970, 00:00 UTC, and the nanoseconds of the second begun.

**SYNOPSIS**

```zig
fn timespec_get(base: *LibCBase, now: *libc.timespec, time_base: c_int) c_int
```

**SINCE**

1.1. LVO -1204.

**INPUTS**

- `now`: told the time.
- `time_base`: TIME_UTC (1), the one there is.

**RESULT**

`time_base`. 0, and `now` as it was, for another base.

**BEHAVIOR**

The clock is `clock_gettime`'s CLOCK_REALTIME: it counts
microseconds, so the nanoseconds told are whole thousands. errno is
not set.

**CONTEXT**

- Waits: at an opener's first call for the time, which opens
  timer.device and utility.library; no after that.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`clock_gettime`, `time`

## tmpfile

Opens a new file in `T:` that is deleted when its stream is closed.

**SYNOPSIS**

```zig
fn tmpfile(base: *LibCBase) ?*libc.FILE
```

**SINCE**

1.1. LVO -472.

**RESULT**

The stream, opened as by "w+b": empty, to be written and read. Null
with errno ENOMEM when there is no memory, EEXIST when no free name
was found, and otherwise what `fopen` fails with - ENODEV when there
is no `T:`.

**BEHAVIOR**

The file is `T:tmp`, the opener's task and a count in hexadecimal, a
name no file has. It is the stream's alone while it is open. `fclose`
deletes it once it is closed; so does `freopen`, and closing the
library, for a program that left the stream open or ended by `exit`.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do.

**OWNERSHIP**

The stream is the opener's, as one of `fopen`.

**BUGS**

The file has a name while it is open, where POSIX's has none: `Dir T:`
shows it. A program that is ended from outside, not through the
library's close, leaves it behind; `T:` is in RAM on most machines and
goes with the next start.

**SEE ALSO**

`tmpnam`, `fopen`, `fclose`

## tmpnam

Makes a name in `T:` that no file has.

**SYNOPSIS**

```zig
fn tmpnam(base: *LibCBase, buffer: ?[*]u8) ?[*:0]u8
```

**SINCE**

1.1. LVO -476.

**INPUTS**

- `buffer`: where the name goes: `L_tmpnam` (40) bytes at least. Null
  to have it in a buffer of the opener's base.

**RESULT**

The name, a string: `buffer`, or the base's own buffer when `buffer`
is null. Null when no free name was found.

**BEHAVIOR**

The name is `T:tmp`, the opener's task and a count in hexadecimal: no
file had it when the call looked (dos's `Lock`), and no other call of
this opener will make it again. Nothing is created.

**CONTEXT**

- Waits: yes: for `T:`'s handler.
- Interrupts: no.
- Locks: none taken; none may be held around it.
- Process: a Task will do.

**OWNERSHIP**

The base's own buffer is written anew by the next call with a null
`buffer`; it is there until the library is closed.

**BUGS**

Between the call and the `fopen` that uses the name another program
may make a file of that name. `tmpfile` makes and opens its file in
one step of the library's, and `fopen` with "wx" refuses a name that
is there.

**SEE ALSO**

`tmpfile`, `fopen`

## tolower

Answers a capital letter of ASCII as its small one.

**SYNOPSIS**

```zig
fn tolower(base: *LibCBase, character: c_int) c_int
```

**SINCE**

1.0. LVO -276.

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

1.0. LVO -280.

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

## towctrans

Maps a wide character by a mapping `wctrans` answered.

**SYNOPSIS**

```zig
fn towctrans(base: *LibCBase, character: libc.wint_t, mapping: libc.wctrans_t) libc.wint_t
```

**SINCE**

1.1. LVO -1500.

**INPUTS**

- `character`: a wide character, or `WEOF`.
- `mapping`: what `wctrans` answered.

**RESULT**

The character mapped; the character itself for a mapping of 0 and for
any number `wctrans` does not answer.

**BEHAVIOR**

`towctrans(c, wctrans("toupper"))` is `towupper(c)`, and likewise for
"tolower".

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wctrans`, `towlower`, `towupper`

## towlower

Answers a wide character's small letter.

**SYNOPSIS**

```zig
fn towlower(base: *LibCBase, character: libc.wint_t) libc.wint_t
```

**SINCE**

1.1. LVO -1480.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

The small letter of a capital; every other character, `WEOF` and every
number that is no character as it is.

**BEHAVIOR**

ASCII's letters by ASCII; a character above it by unicode.library's
simple case, which makes one character of one: `ß` has no capital, and
the capital of `ǆ` is `Ǆ`, not the title-case `ǅ`.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`towupper`, `towctrans`, `twlower`

## towupper

Answers a wide character's capital.

**SYNOPSIS**

```zig
fn towupper(base: *LibCBase, character: libc.wint_t) libc.wint_t
```

**SINCE**

1.1. LVO -1484.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

The capital of a small letter; every other character, `WEOF` and every
number that is no character as it is.

**BEHAVIOR**

ASCII's letters by ASCII; a character above it by unicode.library's
simple case, which makes one character of one: `ß` has no capital, and
the capital of `ǆ` is `Ǆ`, not the title-case `ǅ`.

**CONTEXT**

- Waits: no.
- Interrupts: safe for a character of ASCII; any other opens
  unicode.library when it is the opener's first, which no interrupt
  may.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`towlower`, `towctrans`, `twupper`

## trunc

Cuts a number to a whole number, towards zero.

**SYNOPSIS**

```zig
fn trunc(base: *LibCBase, x: f64) f64
```

**SINCE**

1.1. LVO -956.

**INPUTS**

- `x`: the number.

**RESULT**

`x` without its fraction, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`floor`, `ceil`, `round`, `modf`

## truncate

Makes a file `length` bytes long.

**SYNOPSIS**

```zig
fn truncate(base: *LibCBase, path: [*:0]const u8, length: libc.off_t) c_int
```

**SINCE**

1.2. LVO -1564.

**INPUTS**

- `path`: the file.
- `length`: the bytes it is to have.

**RESULT**

0. -1 with errno EINVAL for a negative length, ENOENT for no such
file, EISDIR for a directory, EBUSY for a file somebody has for
itself alone, EACCES for one protected from writing, ENOSPC.

**BEHAVIOR**

The file is opened (dos's MODE_OLDFILE), sized with `SetFileSize`
and closed. A file made longer gains zeros.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`ftruncate`

## truncf

Cuts a number to a whole number, towards zero, for a float.

**SYNOPSIS**

```zig
fn truncf(base: *LibCBase, x: f32) f32
```

**SINCE**

1.1. LVO -960.

**INPUTS**

- `x`: the number.

**RESULT**

`x` without its fraction, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

The answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`trunc`, `floor`, `ceil`, `round`, `modf`

## truncl

Cuts a number to a whole number, towards zero, for a long double.

**SYNOPSIS**

```zig
fn truncl(base: *LibCBase, x: c_longdouble) c_longdouble
```

**SINCE**

1.1. LVO -964.

**INPUTS**

- `x`: the number.

**RESULT**

`x` without its fraction, in the type of `x`.

**BEHAVIOR**

A whole number, a zero, an infinity and a NaN answer themselves. A
number between -1 and 0 answers -0. There is no error.

For arguments a double holds the answer is exact.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**BUGS**

Computed at the precision of a double: the argument is rounded to the
nearest double first - one beyond a double's range is an infinity to
this call - and the answer is a double widened. For a number no double
holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
what the type could carry.

**SEE ALSO**

`trunc`, `floor`, `ceil`, `round`, `modf`

## tzset

Reads the opener's zone: what `localtime`, `mktime` and `strftime` go by, and what `tzname`, `timezone` and `daylight` say.

**SYNOPSIS**

```zig
fn tzset(base: *LibCBase) void
```

**SINCE**

1.1. LVO -1200.

**BEHAVIOR**

The zone is looked for in three places, and the first that has one
is taken:
- the variable `TZ` - the process's own, which the shell's `Set`
  makes, or ENV:'s - when it holds a POSIX rule: the zone's name and
  its hours west of UTC, then the summer zone and when it starts and
  ends, as in `CET-1CEST,M3.5.0,M10.5.0/3`. A colon in front is
  skipped. A value that is no such rule - a zone's name like
  `Europe/Berlin` among them, for there is no table of zones - is as
  good as none;
- the system's rule: the first line of `ENV:Sys/timezone` that is
  not empty and no `#` comment, which is what Prefs writes;
- what utility.library says the system clock's zone is. That has
  offsets and no names: the two zones are named by their hours east,
  `+01` and `+02`, and the one that is 0, `UTC`. Summer time is told
  from this year's January and July.

`tzname[0]` is the standard zone's name and `tzname[1]` the summer
zone's, or the standard one's again when there is no summer time;
each is cut to 11 characters. `timezone` is the seconds the standard
zone is west of UTC, and `daylight` not 0 when the zone has a summer
time.

A call that needs the zone reads it by itself the first time. After
that it is read again here and nowhere else: a program that changes
`TZ` calls `tzset`.

**CONTEXT**

- Waits: yes, for the variable and the file (the file system's
  packets).
- Interrupts: no.
- Locks: none.
- Process: a Process, for the variable and the file; to a Task the
  zone is utility.library's.

**NOTES**

The names move: `tzname`'s two texts are rewritten in place, and a
`tm_zone` that `localtime` handed out before says the new name
after.

**SEE ALSO**

`localtime_r`, `mktime`, `libc_timezone`, `getenv`

## umask

Sets the bits `open` and `mkdir` take out of a new file's mode; what they were.

**SYNOPSIS**

```zig
fn umask(base: *LibCBase, mask: libc.mode_t) libc.mode_t
```

**SINCE**

1.2. LVO -1632.

**INPUTS**

- `mask`: the bits; its low nine are kept.

**RESULT**

The mask before the call. An opener starts with 022.

**BEHAVIOR**

The mask is the opener's own, kept in its base. Of a mode, dos
keeps the user's three bits alone, so a mask matters only where it
takes one of those: 0200 makes every new file one that cannot be
written.

**CONTEXT**

- Waits: no.
- Interrupts: no: the mask is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`libc_open`, `mkdir`, `chmod`

## ungetc

A byte pushed back to be read next; the byte, or EOF when it cannot be.

**SYNOPSIS**

```zig
fn ungetc(base: *LibCBase, byte: c_int, stream: *libc.FILE) c_int
```

**SINCE**

1.0. LVO -404.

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

## ungetwc

Pushes a wide character back onto a stream.

**SYNOPSIS**

```zig
fn ungetwc(base: *LibCBase, character: libc.wint_t, stream: *libc.FILE) libc.wint_t
```

**SINCE**

1.1. LVO -1424.

**INPUTS**

- `character`: the character; `WEOF` pushes nothing back and is
  answered.
- `stream`: the stream, opened for reading.

**RESULT**

The character. `WEOF` when it is `WEOF`; with errno EBADF for a stream
that may not be read; with errno EILSEQ for a number that is no
character; and when there is no room for its bytes.

**BEHAVIOR**

The character's UTF-8 is pushed back, where `ungetc` pushes its bytes:
the stream has room for eight, so one wide character always goes back
after a read, two of any kind do, and eight of ASCII. The end mark is
cleared. A call that moves the stream - `fseek`, `rewind`, `fsetpos` -
drops what was pushed back.

**CONTEXT**

- Waits: no.
- Interrupts: safe on a stream no other task uses.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`fgetwc`, `ungetc`

## unlink

Deletes a file.

**SYNOPSIS**

```zig
fn unlink(base: *LibCBase, path: [*:0]const u8) c_int
```

**SINCE**

1.2. LVO -1580.

**INPUTS**

- `path`: the file, or a link.

**RESULT**

0. -1 with errno ENOENT for no such file, EISDIR for a directory,
EACCES for a file protected from deleting, EBUSY for one another
program has open, EROFS for a disk that cannot be written.

**BEHAVIOR**

dos's `DeleteFile`, which a directory is kept from: `rmdir` deletes
those. A soft link is deleted itself, not what it leads to.

dos deletes no file that is open. POSIX does, and programs count on
it - a file made, opened and unlinked at once is the temporary file
nobody else can find. So a file one of the opener's own descriptors
has open is marked, the call answers 0, and the file is deleted
when the last of those descriptors is closed, or with the library.
Until then it is still to be seen under its name.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: the heap's; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**BUGS**

- A file a stream has open (`fopen`) is not marked: EBUSY, as
  `remove` answers. Close the stream first.
- A file marked and still open keeps its name: `stat` finds it and
  `open` with O_EXCL is refused.

**SEE ALSO**

`remove`, `rmdir`, `close`

## unsetenv

Takes a variable out of the program's environment.

**SYNOPSIS**

```zig
fn unsetenv(base: *LibCBase, name: [*:0]const u8) c_int
```

**SINCE**

1.1. LVO -360.

**INPUTS**

- `name`: the variable's name: not empty, and without a `=`.

**RESULT**

0, also when there was no such variable. -1 with errno EINVAL for a
name that is empty or holds a `=`, ENOMEM when there is no memory to
note the change.

**BEHAVIOR**

The calling process's local variable of that name is deleted (dos's
`DeleteVar`), and the name is marked for the opener: `getenv` answers
null for it from then on, also when ENV: has a file of that name -
which stays, since ENV: is every process's. `setenv` brings the name
back.

What the process's variable held before the opener first changed it is
put back when the library is closed, as `setenv` has it.

**CONTEXT**

- Waits: for the pool's lock.
- Interrupts: no: it allocates.
- Locks: the heap's own.
- Process: a Process; from a Task that is none the name is marked all
  the same.

**NOTES**

A command started with `system` is handed the process's local
variables and looks into ENV: itself: a variable of ENV: taken away
here is still there for it.

**SEE ALSO**

`setenv`, `getenv`, `putenv`

## usleep

Waits at least `microseconds` millionths of a second.

**SYNOPSIS**

```zig
fn usleep(base: *LibCBase, microseconds: libc.useconds_t) c_int
```

**SINCE**

1.2. LVO -1692.

**INPUTS**

- `microseconds`: how long; a second and more is taken as well.

**RESULT**

0.

**BEHAVIOR**

dos's `Delay`, which counts fiftieths of a second: the time is
rounded up to the next tick, so the shortest wait that is one is 20
milliseconds. 0 does not wait.

**CONTEXT**

- Waits: yes.
- Interrupts: no.
- Locks: none may be held around it.
- Process: a Task will do.

**BUGS**

No wait is shorter than a tick of 20 ms.

**SEE ALSO**

`sleep`

## utime

Sets the date a file was last changed.

**SYNOPSIS**

```zig
fn utime(base: *LibCBase, path: [*:0]const u8, times: ?*const libc.utimbuf) c_int
```

**SINCE**

1.2. LVO -1636.

**INPUTS**

- `path`: the file or directory.
- `times`: `modtime` is the date, in seconds from 1.1.1970 UTC; null
  for now.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, EROFS, ENOSYS for
a file system that keeps no dates.

**BEHAVIOR**

dos's `SetFileDate`, with the date made local time by the system's
zone. dos keeps one date for a file: `actime` is not looked at, and
`stat` answers the date set here for all three of its times. A date
before 1978 is 1.1.1978, dos's first day.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`utimes`, `stat`

## utimes

Sets the date a file was last changed.

**SYNOPSIS**

```zig
fn utimes(base: *LibCBase, path: [*:0]const u8, times: ?[*]const libc.timeval) c_int
```

**SINCE**

1.2. LVO -1640.

**INPUTS**

- `path`: the file or directory.
- `times`: two times, when it was last read and when it was last
  changed, in seconds and microseconds from 1.1.1970 UTC; null for
  now.

**RESULT**

0. -1 with errno ENOENT for nothing of that name, EINVAL for
microseconds that are no part of a second, EROFS, ENOSYS for a file
system that keeps no dates.

**BEHAVIOR**

As `utime`: the second of the two times is set (dos's
`SetFileDate`), to the fiftieth of a second dos keeps; the first is
not looked at beyond its microseconds being in range.

**CONTEXT**

- Waits: yes: for the file's handler.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**SEE ALSO**

`utime`, `stat`

## wcrtomb

Writes a wide character as a multibyte one, with a state.

**SYNOPSIS**

```zig
fn wcrtomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t, state: ?*libc.mbstate_t) usize
```

**SINCE**

1.1. LVO -1288.

**INPUTS**

- `to`: where the bytes go: room for `MB_CUR_MAX` (4). Null to end a
  string nowhere, which answers 1.
- `character`: the character: a Unicode code point. Not looked at when
  `to` is null.
- `state`: a conversion state, or null; it is set to the state between
  two characters.

**RESULT**

The bytes written, 1 to 4 - 1 for the NUL character. `(size_t)-1` with
errno EILSEQ for a number that is no character; nothing is written
then. 1 for a null `to`.

**BEHAVIOR**

The character's UTF-8, as `wctomb` writes it. Writing UTF-8 needs no
state: the one handed in is only put back between two characters, as C
has the NUL character do.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wctomb`, `mbrtowc`, `wcsrtombs`

## wcscat

Adds a wide string to the end of another.

**SYNOPSIS**

```zig
fn wcscat(base: *LibCBase, to: [*:0]libc.wchar_t, from: [*:0]const libc.wchar_t) [*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1312.

**INPUTS**

- `to`: a wide string, with room behind it for `from` and a NUL.
- `from`: the wide string to add.

**RESULT**

`to`.

**BEHAVIOR**

`strcat` for wide strings. The two must not overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcsncat`, `wcscpy`

## wcschr

Finds the first `character` in a wide string.

**SYNOPSIS**

```zig
fn wcschr(base: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1332.

**INPUTS**

- `text`: the wide string.
- `character`: the character looked for; the NUL one finds the
  string's end.

**RESULT**

The address of the first such character in `text`; null when there is
none.

**BEHAVIOR**

`strchr` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcsrchr`, `wmemchr`, `wcsstr`

## wcscmp

Compares two wide strings by their code points.

**SYNOPSIS**

```zig
fn wcscmp(base: *LibCBase, a: [*:0]const libc.wchar_t, b: [*:0]const libc.wchar_t) c_int
```

**SINCE**

1.1. LVO -1320.

**INPUTS**

- `a`: the first wide string.
- `b`: the second.

**RESULT**

0 when the strings are the same, -1 when `a` stands first and 1 when
`b` does: by the first two characters that differ, each as the number
of its code point.

**BEHAVIOR**

`strcmp` for wide strings. The order is that of Unicode's code points,
which is also the order of the strings' UTF-8 bytes. `wcscoll` is this
call under a second name: the only locale is "C".

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcsncmp`, `wmemcmp`, `wcsxfrm`

## wcscpy

Copies a wide string with its NUL.

**SYNOPSIS**

```zig
fn wcscpy(base: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t) [*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1304.

**INPUTS**

- `to`: where the copy goes: room for the string and its NUL.
- `from`: the wide string.

**RESULT**

`to`.

**BEHAVIOR**

`strcpy` for wide strings. The two must not overlap.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcsncpy`, `wcscat`, `wmemcpy`

## wcscspn

Counts the wide characters at the start of a wide string that are none of `set`.

**SYNOPSIS**

```zig
fn wcscspn(base: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) usize
```

**SINCE**

1.1. LVO -1348.

**INPUTS**

- `text`: the wide string.
- `set`: the characters that end the count.

**RESULT**

The length of the longest beginning of `text` that holds no character
of `set`: the string's length when it holds none.

**BEHAVIOR**

`strcspn` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The set is looked through for each character of the text: the time
grows with the product of the two lengths.

**SEE ALSO**

`wcsspn`, `wcspbrk`

## wcslen

Counts the wide characters of a wide string.

**SYNOPSIS**

```zig
fn wcslen(base: *LibCBase, text: [*:0]const libc.wchar_t) usize
```

**SINCE**

1.1. LVO -1300.

**INPUTS**

- `text`: the wide string.

**RESULT**

How many wide characters stand before the NUL one: characters, not
bytes - each is four bytes wide.

**BEHAVIOR**

`strlen` for a string of `wchar_t`.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcscpy`, `wmemchr`

## wcsncat

Adds at most `count` wide characters of a wide string to the end of another.

**SYNOPSIS**

```zig
fn wcsncat(base: *LibCBase, to: [*:0]libc.wchar_t, from: [*]const libc.wchar_t, count: usize) [*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1316.

**INPUTS**

- `to`: a wide string, with room behind it for `count` characters and
  a NUL.
- `from`: the wide string to add; it need not end in a NUL when it has
  `count` characters.
- `count`: the most characters added.

**RESULT**

`to`.

**BEHAVIOR**

`strncat` for wide strings: a NUL is always written, so up to `count`
+ 1 characters are.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcscat`, `wcsncpy`

## wcsncmp

Compares at most `count` wide characters of two wide strings.

**SYNOPSIS**

```zig
fn wcsncmp(base: *LibCBase, a: [*]const libc.wchar_t, b: [*]const libc.wchar_t, count: usize) c_int
```

**SINCE**

1.1. LVO -1324.

**INPUTS**

- `a`: the first wide string; it need not end in a NUL when it has
  `count` characters.
- `b`: the second, likewise.
- `count`: the most characters compared.

**RESULT**

0 when the first `count` characters are the same or both strings end
before a difference; else -1 or 1, as `wcscmp`.

**BEHAVIOR**

`strncmp` for wide strings: nothing past `count` or past a NUL is
read.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcscmp`, `wmemcmp`

## wcsncpy

Copies at most `count` wide characters of a wide string and fills up with NULs.

**SYNOPSIS**

```zig
fn wcsncpy(base: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) [*]libc.wchar_t
```

**SINCE**

1.1. LVO -1308.

**INPUTS**

- `to`: where the copy goes: `count` wide characters.
- `from`: the wide string.
- `count`: how many wide characters are written, no more and no fewer.

**RESULT**

`to`.

**BEHAVIOR**

`strncpy` for wide strings: a string of `count` characters or more
leaves `to` without a NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcscpy`, `wcsncat`

## wcspbrk

Finds the first wide character of a wide string that is in `set`.

**SYNOPSIS**

```zig
fn wcspbrk(base: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1352.

**INPUTS**

- `text`: the wide string.
- `set`: the characters looked for.

**RESULT**

The address of the first character of `text` that is one of `set`;
null when there is none.

**BEHAVIOR**

`strpbrk` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The set is looked through for each character of the text: the time
grows with the product of the two lengths.

**SEE ALSO**

`wcscspn`, `wcschr`

## wcsrchr

Finds the last `character` in a wide string.

**SYNOPSIS**

```zig
fn wcsrchr(base: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1336.

**INPUTS**

- `text`: the wide string.
- `character`: the character looked for; the NUL one finds the
  string's end.

**RESULT**

The address of the last such character in `text`; null when there is
none.

**BEHAVIOR**

`strrchr` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcschr`

## wcsrtombs

Makes a wide string a multibyte one, and says where it stopped.

**SYNOPSIS**

```zig
fn wcsrtombs(base: *LibCBase, to: ?[*]u8, from: *?[*:0]const libc.wchar_t, count: usize, state: ?*libc.mbstate_t) usize
```

**SINCE**

1.1. LVO -1296.

**INPUTS**

- `to`: where the bytes go: room for `count`. Null to have them
  counted only; `from` is then left as it is.
- `from`: where the wide string is, and - when `to` is not null - told
  where the conversion stopped: null after the NUL, which was stored;
  else the first character not stored.
- `count`: the most bytes stored; not looked at when `to` is null.
- `state`: a conversion state, or null: UTF-8 is written without one,
  and it is not looked at.

**RESULT**

How many bytes were stored, the NUL not counted; with a null `to`, the
bytes the string takes. `(size_t)-1` with errno EILSEQ for a number
that is no character.

**BEHAVIOR**

`wcstombs` that can be gone on with. A character is written whole or
not at all: one that `count` would cut ends the call before it, and
`from` points at it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstombs`, `mbsrtowcs`, `wcrtomb`

## wcsspn

Counts the wide characters at the start of a wide string that are all in `set`.

**SYNOPSIS**

```zig
fn wcsspn(base: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) usize
```

**SINCE**

1.1. LVO -1344.

**INPUTS**

- `text`: the wide string.
- `set`: the characters that count.

**RESULT**

The length of the longest beginning of `text` made of characters of
`set` alone; 0 for an empty set.

**BEHAVIOR**

`strspn` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The set is looked through for each character of the text: the time
grows with the product of the two lengths.

**SEE ALSO**

`wcscspn`, `wcspbrk`

## wcsstr

Finds the first place `part` stands in a wide string.

**SYNOPSIS**

```zig
fn wcsstr(base: *LibCBase, text: [*:0]const libc.wchar_t, part: [*:0]const libc.wchar_t) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1340.

**INPUTS**

- `text`: the wide string searched.
- `part`: the wide string looked for.

**RESULT**

The address in `text` where the first run equal to `part` begins;
`text` for an empty part; null when there is none.

**BEHAVIOR**

`strstr` for wide strings.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**NOTES**

The part is tried at each place in turn: a part of many equal
characters in a text of many more costs the product of the two
lengths, which `strstr`'s search does not.

**SEE ALSO**

`wcschr`, `strstr`

## wcstod

Reads a number from a wide string to the double nearest it.

**SYNOPSIS**

```zig
fn wcstod(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) f64
```

**SINCE**

1.1. LVO -1388.

**INPUTS**

- `text`: the wide string.
- `end`: told where the number stopped: the first wide character that
  is not part of it, or `text` when there is no number. Null when that
  is not wanted.

**RESULT**

The number, correctly rounded. An infinity with errno ERANGE when it
is too large, 0 or the smallest numbers with ERANGE when too small; 0
when there is none.

**BEHAVIOR**

`strtod` for a wide string: white space as `iswspace` has it is passed
over, then a decimal or hexadecimal number, `inf`, `infinity` or `nan`
is read as that call reads it, and rounded as that call rounds it. A
number is written in ASCII: a digit of another script is no digit and
ends it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's; a number of
  80 characters or more takes a block of the opener's heap for the
  time of the call.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstof`, `wcstold`, `strtod`

## wcstof

Reads a number from a wide string to the float nearest it.

**SYNOPSIS**

```zig
fn wcstof(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) f32
```

**SINCE**

1.1. LVO -1392.

**INPUTS**

- `text`: the wide string.
- `end`: told where the number stopped: the first wide character that
  is not part of it, or `text` when there is no number. Null when that
  is not wanted.

**RESULT**

The number, as `strtof` answers it: rounded once, from the digits to
the float. An infinity or 0 with errno ERANGE when it is out of a
float's range; 0 when there is none.

**BEHAVIOR**

`strtof` for a wide string: white space as `iswspace` has it is passed
over, then a decimal or hexadecimal number, `inf`, `infinity` or `nan`
is read as that call reads it, and rounded as that call rounds it. A
number is written in ASCII: a digit of another script is no digit and
ends it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's; a number of
  80 characters or more takes a block of the opener's heap for the
  time of the call.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstod`, `strtof`

## wcstok

Cuts the next token off a wide string, the place kept by the caller.

**SYNOPSIS**

```zig
fn wcstok(base: *LibCBase, text: ?[*:0]libc.wchar_t, separators: [*:0]const libc.wchar_t, state: *?[*:0]libc.wchar_t) ?[*:0]libc.wchar_t
```

**SINCE**

1.1. LVO -1356.

**INPUTS**

- `text`: the wide string to cut, for its first token; null to go on
  with the string of the call before.
- `separators`: the characters that stand between tokens. They may
  differ from call to call.
- `state`: where the place is kept between calls: the caller's own.

**RESULT**

The token, a wide string; null when the string has no more.

**BEHAVIOR**

`strtok_r` for wide strings - C's `wcstok` has had the third argument
from the start. Separators in front of a token are passed over, the
token ends at the next separator, which is made a NUL, and `state` is
told where to go on. A string of separators alone has no token.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The token is a part of the caller's own string, which is written into.

**NOTES**

The set is looked through for each character of the text: the time
grows with the product of the two lengths.

**SEE ALSO**

`wcsspn`, `wcscspn`, `strtok_r`

## wcstol

Reads a whole number from a wide string.

**SYNOPSIS**

```zig
fn wcstol(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t, radix: c_int) c_long
```

**SINCE**

1.1. LVO -1380.

**INPUTS**

- `text`: the wide string.
- `end`: told where the number stopped: the first wide character that
  is not part of it, or `text` when there is no number. Null when that
  is not wanted.
- `radix`: the base, 2 to 36, or 0 to take it from the number's
  prefix.

**RESULT**

The number. `LONG_MAX` or `LONG_MIN` with errno ERANGE when it does
not fit; 0 when there is none, and 0 with errno EINVAL for a base that
is none.

**BEHAVIOR**

`strtol` for a wide string: white space as `iswspace` has it is passed
over, then the sign, the prefix and the digits are read as that call
reads them. A number is written in ASCII: a digit of another script,
or a full-width one, is no digit and ends it. `wcstoll` and
`wcstoimax` are this call under second names.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's; a number of
  80 characters or more takes a block of the opener's heap for the
  time of the call.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstoul`, `wcstod`, `strtol`

## wcstold

Reads a number from a wide string, answered as a long double.

**SYNOPSIS**

```zig
fn wcstold(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) c_longdouble
```

**SINCE**

1.1. LVO -1396.

**INPUTS**

- `text`: the wide string.
- `end`: told where the number stopped: the first wide character that
  is not part of it, or `text` when there is no number. Null when that
  is not wanted.

**RESULT**

The number `wcstod` reads, widened; its errors are that call's.

**BEHAVIOR**

`strtold` for a wide string: white space as `iswspace` has it is
passed over, then a decimal or hexadecimal number, `inf`, `infinity`
or `nan` is read as that call reads it, and rounded as that call
rounds it. A number is written in ASCII: a digit of another script is
no digit and ends it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's; a number of
  80 characters or more takes a block of the opener's heap for the
  time of the call.
- Locks: none.
- Process: a Task will do.

**BUGS**

The number is computed as a double, as `strtold`'s is: digits past a
double's precision are lost, and a number beyond a double's range is
an infinity or 0 though a long double could hold it.

**SEE ALSO**

`wcstod`, `strtold`

## wcstombs

Makes a wide string a multibyte one.

**SYNOPSIS**

```zig
fn wcstombs(base: *LibCBase, to: ?[*]u8, from: [*:0]const libc.wchar_t, count: usize) usize
```

**SINCE**

1.1. LVO -1264.

**INPUTS**

- `to`: where the bytes go: room for `count`. Null to have them
  counted only.
- `from`: the wide string.
- `count`: the most bytes stored, the NUL among them; not looked at
  when `to` is null.

**RESULT**

How many bytes were stored, the NUL not counted. The string was cut
when the answer is `count`, or so near it that the next character did
not fit; `to` then ends in no NUL. With a null `to`, the bytes the
whole string takes. `(size_t)-1` with errno EILSEQ when the string
holds a number that is no character; what was stored before it stays.

**BEHAVIOR**

Each character is written as its UTF-8, whole or not at all: a
character that would be cut by `count` ends the conversion before it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbstowcs`, `wcsrtombs`, `wctomb`

## wcstoul

Reads an unsigned whole number from a wide string.

**SYNOPSIS**

```zig
fn wcstoul(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t, radix: c_int) c_ulong
```

**SINCE**

1.1. LVO -1384.

**INPUTS**

- `text`: the wide string.
- `end`: told where the number stopped: the first wide character that
  is not part of it, or `text` when there is no number. Null when that
  is not wanted.
- `radix`: the base, 2 to 36, or 0 to take it from the number's
  prefix.

**RESULT**

The number; one with a `-` in front is negated as an unsigned one, as
`strtoul` has it. `ULONG_MAX` with errno ERANGE when it does not fit;
0 when there is none, and 0 with errno EINVAL for a base that is none.

**BEHAVIOR**

`strtoul` for a wide string: white space as `iswspace` has it is
passed over, then the sign, the prefix and the digits are read as that
call reads them. A number is written in ASCII: a digit of another
script, or a full-width one, is no digit and ends it. `wcstoull` and
`wcstoumax` are this call under second names.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's; a number of
  80 characters or more takes a block of the opener's heap for the
  time of the call.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcstol`, `strtoul`

## wcsxfrm

Makes a wide string into one that `wcscmp` orders as `wcscoll` orders the first.

**SYNOPSIS**

```zig
fn wcsxfrm(base: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) usize
```

**SINCE**

1.1. LVO -1328.

**INPUTS**

- `to`: where the result goes; it may be null when `count` is 0.
- `from`: the wide string.
- `count`: how many wide characters `to` has room for, the NUL
  counted.

**RESULT**

The length of the whole result, the NUL not counted: it was cut when
the answer is `count` or more, and `to` is then not to be used.

**BEHAVIOR**

In the "C" locale, the only one, `wcscoll` is `wcscmp`, so the result
is the string itself: at most `count` - 1 characters of it and a NUL.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcscmp`, `strxfrm`

## wctob

Makes a wide character a single byte, when it is one.

**SYNOPSIS**

```zig
fn wctob(base: *LibCBase, character: libc.wint_t) c_int
```

**SINCE**

1.1. LVO -1272.

**INPUTS**

- `character`: a wide character, or `WEOF`.

**RESULT**

The byte, for U+0000 to U+007F. `EOF` for every other character, which
takes two bytes or more, and for `WEOF`.

**BEHAVIOR**

A character of ASCII is one byte of UTF-8, with its own value.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`btowc`, `wcrtomb`

## wctomb

Writes a wide character as a multibyte one.

**SYNOPSIS**

```zig
fn wctomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t) c_int
```

**SINCE**

1.1. LVO -1256.

**INPUTS**

- `to`: where the bytes go: room for `MB_CUR_MAX` (4) of them. Null to
  ask whether the encoding has shift states.
- `character`: the character: a Unicode code point.

**RESULT**

The bytes written, 1 to 4 - 1 for the NUL character, whose byte is
written. -1 with errno EILSEQ for a number that is no character: half
of a UTF-16 pair (U+D800 to U+DFFF) or above U+10FFFF; nothing is
written then. For a null `to`: 0.

**BEHAVIOR**

The character's UTF-8, in its shortest form. No NUL is added behind
it.

**CONTEXT**

- Waits: no.
- Interrupts: safe, but for errno, which is the opener's.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`mbtowc`, `wcrtomb`, `wcstombs`

## wctrans

Answers the number of a mapping of wide characters, by the mapping's name.

**SYNOPSIS**

```zig
fn wctrans(base: *LibCBase, name: [*:0]const u8) libc.wctrans_t
```

**SINCE**

1.1. LVO -1496.

**INPUTS**

- `name`: the name: "tolower" or "toupper".

**RESULT**

A number for `towctrans`, not 0; 0 for any other name.

**BEHAVIOR**

The two mappings are `towlower`'s and `towupper`'s, and there are no
others.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`towctrans`, `wctype`

## wctype

Answers the number of a class of wide characters, by the class's name.

**SYNOPSIS**

```zig
fn wctype(base: *LibCBase, name: [*:0]const u8) libc.wctype_t
```

**SINCE**

1.1. LVO -1488.

**INPUTS**

- `name`: the name: "alnum", "alpha", "blank", "cntrl", "digit",
  "graph", "lower", "print", "punct", "space", "upper" or "xdigit".

**RESULT**

A number for `iswctype`, not 0; 0 for any other name.

**BEHAVIOR**

The twelve classes are the ones of the `isw...` calls, and there are
no others.

**CONTEXT**

- Waits: no.
- Interrupts: safe.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`iswctype`, `wctrans`

## wmemchr

Finds the first `character` among `count` wide characters.

**SYNOPSIS**

```zig
fn wmemchr(base: *LibCBase, block: ?[*]const libc.wchar_t, character: libc.wchar_t, count: usize) ?[*]libc.wchar_t
```

**SINCE**

1.1. LVO -1360.

**INPUTS**

- `block`: the wide characters; it may be null when `count` is 0.
- `character`: the character looked for.
- `count`: how many wide characters are looked at.

**RESULT**

The address of the first such character; null when none of the `count`
is it.

**BEHAVIOR**

`memchr` for wide characters: a NUL ends nothing.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcschr`, `wmemcmp`

## wmemcmp

Compares `count` wide characters of two blocks.

**SYNOPSIS**

```zig
fn wmemcmp(base: *LibCBase, a: ?[*]const libc.wchar_t, b: ?[*]const libc.wchar_t, count: usize) c_int
```

**SINCE**

1.1. LVO -1364.

**INPUTS**

- `a`: the first block; it may be null when `count` is 0.
- `b`: the second; likewise.
- `count`: how many wide characters are compared.

**RESULT**

0 when they are the same, and for a `count` of 0; -1 when `a` stands
first, 1 when `b` does, by the first two that differ.

**BEHAVIOR**

`memcmp` for wide characters: a NUL ends nothing.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wcsncmp`, `wmemchr`

## wmemcpy

Copies `count` wide characters.

**SYNOPSIS**

```zig
fn wmemcpy(base: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) ?[*]libc.wchar_t
```

**SINCE**

1.1. LVO -1368.

**INPUTS**

- `to`: where they go; it may be null when `count` is 0.
- `from`: the wide characters; likewise.
- `count`: how many.

**RESULT**

`to`.

**BEHAVIOR**

`memcpy` counted in wide characters. The two blocks must not overlap;
`wmemmove` copies ones that do.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wmemmove`, `wcscpy`

## wmemmove

Copies `count` wide characters that may overlap.

**SYNOPSIS**

```zig
fn wmemmove(base: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) ?[*]libc.wchar_t
```

**SINCE**

1.1. LVO -1372.

**INPUTS**

- `to`: where they go; it may be null when `count` is 0.
- `from`: the wide characters; likewise.
- `count`: how many.

**RESULT**

`to`.

**BEHAVIOR**

`memmove` counted in wide characters: the copy is right whichever of
the two blocks begins first.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wmemcpy`

## wmemset

Sets `count` wide characters to `character`.

**SYNOPSIS**

```zig
fn wmemset(base: *LibCBase, block: ?[*]libc.wchar_t, character: libc.wchar_t, count: usize) ?[*]libc.wchar_t
```

**SINCE**

1.1. LVO -1376.

**INPUTS**

- `block`: the wide characters; it may be null when `count` is 0.
- `character`: what each is set to.
- `count`: how many.

**RESULT**

`block`.

**BEHAVIOR**

`memset` counted in wide characters, each set to the whole 32 bits of
`character`.

**CONTEXT**

- Waits: no.
- Interrupts: safe. It reads and writes only what it is handed.
- Locks: none.
- Process: a Task will do.

**SEE ALSO**

`wmemcpy`

## write

Writes `count` bytes to a descriptor.

**SYNOPSIS**

```zig
fn write(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize) libc.ssize_t
```

**SINCE**

1.2. LVO -1524.

**INPUTS**

- `fd`: the descriptor.
- `buffer`: the bytes. Null will do when `count` is 0; with bytes to
  write it is -1 and EFAULT.
- `count`: how many. 0 writes nothing and answers 0.

**RESULT**

How many bytes were written: `count`, or fewer when the disk
filled after some, or a socket took a part. -1 with errno EBADF for
no descriptor or one opened for reading alone, EISDIR for a
directory, ENOSPC for a disk with no room, EACCES for a file
protected from writing, EPIPE for a pipe nobody reads, or what dos
or bsdsocket.library failed with.

**BEHAVIOR**

A file is written where the descriptor stands, and the descriptor
moves on (dos's `Write`): at the file's end when it was opened with
O_APPEND, and after the file was grown with zeros when `lseek` put
the descriptor past the end. The bytes are with the file's handler
when the call is back: a descriptor holds nothing back. A socket is
written as `send` writes it, without flags.

A stream on the same handle shares the place: what it holds to be
written is written out first, so `printf` and then `write(1, ...)`
come out in that order.

**CONTEXT**

- Waits: yes: for the file's handler, or a socket's room.
- Interrupts: no.
- Locks: none taken; none may be held around it, since it waits.
- Process: a Task will do; errno is EIO for whatever fails from one
  that is no process.

**BUGS**

O_APPEND looks for the file's end and then writes: what another
program adds between the two is written over.

**SEE ALSO**

`read`, `pwrite`, `lseek`, `fsync`
