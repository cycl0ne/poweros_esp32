/* SPDX-License-Identifier: MIT */
/*
 * limits.h: the limits of C's types, which are the compiler's own
 * header's, and after them what the library and the system have to say.
 *
 * The ranges of the integer types are the compiler's: its limits.h is
 * included as it is. It says MB_LEN_MAX is 1, which is right where
 * there is no library; with libc.library a multibyte character is
 * UTF-8, and takes up to 4 bytes. The limits POSIX names follow.
 *
 * The numbers are sdk/libs/libc/libc.zig's.
 */
#ifndef _POWEROS_LIMITS_H
#define _POWEROS_LIMITS_H

/* #include_next is an extension of the compiler's: a program built with
 * -pedantic is not to be told so for a header that is not its own. */
#pragma GCC system_header
#include_next <limits.h>

#undef MB_LEN_MAX
#define MB_LEN_MAX      4

#define PATH_MAX        1024    /* a path's bytes, with its NUL */
#define NAME_MAX        255     /* one name's bytes, without it */
#define OPEN_MAX        1024    /* the descriptors a program can have */
#define PIPE_BUF        4096
#define HOST_NAME_MAX   255
#define LINE_MAX        2048
#define IOV_MAX         1024
#define SSIZE_MAX       LONG_MAX

#endif /* _POWEROS_LIMITS_H */
