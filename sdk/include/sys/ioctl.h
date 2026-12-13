/* SPDX-License-Identifier: MIT */
/*
 * sys/ioctl.h: the few things ioctl() knows.
 *
 * FIONBIO sets or clears O_NONBLOCK on any descriptor, as fcntl() with
 * F_SETFL does. FIONREAD answers how many bytes a read would get
 * without waiting: a socket's as the stack counts them, a file's from
 * where the descriptor stands to its end, and for a console 1 when a
 * line waits and 0 when none does. A socket also takes what
 * bsdsocket.library's IoctlSocket knows. There are no terminal
 * requests. Every request takes one pointer after it.
 * libc.library 1.3's.
 */
#ifndef _SYS_IOCTL_H
#define _SYS_IOCTL_H

#ifdef __cplusplus
extern "C" {
#endif

/* An int out: the bytes waiting. */
#define FIONREAD   0x4004667FUL
/* An int in: not 0 for a descriptor that does not wait. */
#define FIONBIO    0x8004667EUL
/* An int out: 1 when a stream socket's next byte is the one after its
 * urgent byte. */
#define SIOCATMARK 0x40047307UL

int ioctl(int fd, unsigned long request, ...);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_IOCTL_H */
