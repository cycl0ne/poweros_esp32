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
#define ESRCH           3   /* no such process */
#define EINTR           4   /* interrupted (Ctrl-C) */
#define EIO             5   /* input or output failed */
#define ENXIO           6   /* no such device or address */
#define E2BIG           7   /* argument list too long */
#define ENOEXEC         8   /* not a program */
#define EBADF           9   /* bad file */
#define ECHILD          10  /* no child process */
#define EAGAIN          11  /* try again */
#define ENOMEM          12  /* out of memory */
#define EACCES          13  /* access denied */
#define EFAULT          14  /* bad address */
#define ENOTBLK         15  /* not a block device */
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
#define ETXTBSY         26  /* program file in use */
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
#define ENOLCK          37  /* no locks left */
#define ENOSYS          38  /* not implemented */
#define ENOTEMPTY       39  /* directory not empty */
#define ELOOP           40  /* too many links followed */
#define EPROTO          71  /* protocol error */
#define EBADMSG         74  /* bad message */
#define EOVERFLOW       75  /* value too large for its type */
#define EILSEQ          84  /* invalid byte sequence */
#define ENOTSOCK        88  /* not a socket */
#define EDESTADDRREQ    89  /* no address to send to */
#define EMSGSIZE        90  /* message too long */
#define EPROTOTYPE      91  /* wrong protocol for the socket */
#define ENOPROTOOPT     92  /* no such option */
#define EPROTONOSUPPORT 93  /* no such protocol */
#define ESOCKTNOSUPPORT 94  /* no such kind of socket */
#define EOPNOTSUPP      95  /* not supported here */
#define EPFNOSUPPORT    96  /* no such protocol family */
#define EAFNOSUPPORT    97  /* no such address family */
#define EADDRINUSE      98  /* address in use */
#define EADDRNOTAVAIL   99  /* address not to be had */
#define ENETDOWN        100 /* network down */
#define ENETUNREACH     101 /* network out of reach */
#define ENETRESET       102 /* connection lost with the network */
#define ECONNABORTED    103 /* connection given up */
#define ECONNRESET      104 /* connection reset by the other end */
#define ENOBUFS         105 /* no buffer space */
#define EISCONN         106 /* connected already */
#define ENOTCONN        107 /* not connected */
#define ESHUTDOWN       108 /* shut down */
#define ETIMEDOUT       110 /* timed out */
#define ECONNREFUSED    111 /* connection refused */
#define EHOSTDOWN       112 /* host down */
#define EHOSTUNREACH    113 /* host out of reach */
#define EALREADY        114 /* under way already */
#define EINPROGRESS     115 /* under way now */
#define ESTALE          116 /* stale handle */
#define EDQUOT          122 /* quota used up */
#define ECANCELED       125 /* cancelled */

#define EWOULDBLOCK     EAGAIN
#define ENOTSUP         EOPNOTSUPP

#endif /* _ERRNO_H */
