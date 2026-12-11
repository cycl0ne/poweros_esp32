/* SPDX-License-Identifier: MIT */
/*
 * errno.h: why a call failed.
 *
 * errno is a number of the program's own, kept in its base of
 * libc.library: the program's start (sdk/libc/start.zig) asks the library
 * once where it is (libc_errno) and keeps the address in
 * __libc_errno_pointer. A call of the library sets it when it fails and
 * leaves it alone when it does not; nothing sets it back to 0. dos's
 * error codes arrive here as these values.
 *
 * The values are sdk/libs/libc/libc.zig's, numbered as most systems
 * number them. C itself asks for EDOM, EILSEQ and ERANGE alone.
 */
#ifndef _ERRNO_H
#define _ERRNO_H

#ifdef __cplusplus
extern "C" {
#endif

extern int *__libc_errno_pointer;

#ifdef __cplusplus
}
#endif

#define errno (*__libc_errno_pointer)

#define EPERM           1   /* not permitted */
#define ENOENT          2   /* no such file or directory */
#define EINTR           4   /* interrupted (Ctrl-C) */
#define EIO             5   /* input or output failed */
#define ENXIO           6   /* no such device or address */
#define E2BIG           7   /* argument list too long */
#define ENOEXEC         8   /* not a program */
#define EBADF           9   /* bad file */
#define EAGAIN          11  /* try again */
#define ENOMEM          12  /* out of memory */
#define EACCES          13  /* access denied */
#define EFAULT          14  /* bad address */
#define EBUSY           16  /* in use */
#define EEXIST          17  /* exists already */
#define EXDEV           18  /* across two devices */
#define ENODEV          19  /* no such device */
#define ENOTDIR         20  /* not a directory */
#define EISDIR          21  /* is a directory */
#define EINVAL          22  /* invalid argument */
#define ENFILE          23  /* too many files open in the system */
#define EMFILE          24  /* too many files open */
#define ENOTTY          25  /* not a terminal */
#define EFBIG           27  /* file too large */
#define ENOSPC          28  /* disk full */
#define ESPIPE          29  /* cannot seek */
#define EROFS           30  /* write protected */
#define EMLINK          31  /* too many links */
#define EPIPE           32  /* nobody reads the other end */
#define EDOM            33  /* argument outside a function's domain */
#define ERANGE          34  /* result does not fit */
#define EDEADLK         35  /* would deadlock */
#define ENAMETOOLONG    36  /* name too long */
#define ENOSYS          38  /* not implemented */
#define ENOTEMPTY       39  /* directory not empty */
#define ELOOP           40  /* too many links followed */
#define EOVERFLOW       75  /* value too large for its type */
#define EILSEQ          84  /* invalid byte sequence */
#define ETIMEDOUT       110 /* timed out */

#endif /* _ERRNO_H */
