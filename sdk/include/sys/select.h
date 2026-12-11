/* SPDX-License-Identifier: MIT */
/*
 * sys/select.h: waiting for descriptors, told as sets.
 *
 * select() takes sockets, files and consoles in the same sets, and
 * what "ready" means depends on which a descriptor is. A socket is
 * ready when the network stack says so. A file is always ready to read
 * and to write, whether or not anything is left in it. A console is
 * always ready to write, and ready to read once a line was typed; among
 * sockets it is asked every 50 ms, so a line is noticed up to that
 * much late. Only a socket is ever exceptional. The timeout is left as
 * it was. libc.library 1.3's.
 */
#ifndef _SYS_SELECT_H
#define _SYS_SELECT_H

#include <bits/time.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The descriptors a set holds: every number the table gives out. */
#define FD_SETSIZE 1024

typedef struct {
    unsigned long fds_bits[FD_SETSIZE / (8 * sizeof(unsigned long))];
} fd_set;

#define __FD_WORD(fd) ((unsigned)(fd) / (8 * sizeof(unsigned long)))
#define __FD_BIT(fd)  (1UL << ((unsigned)(fd) % (8 * sizeof(unsigned long))))
#define FD_ZERO(set)      __builtin_memset((set), 0, sizeof(fd_set))
#define FD_SET(fd, set)   ((void)((set)->fds_bits[__FD_WORD(fd)] |= __FD_BIT(fd)))
#define FD_CLR(fd, set)   ((void)((set)->fds_bits[__FD_WORD(fd)] &= ~__FD_BIT(fd)))
#define FD_ISSET(fd, set) (((set)->fds_bits[__FD_WORD(fd)] & __FD_BIT(fd)) != 0)

int select(int count, fd_set *read, fd_set *write, fd_set *except, struct timeval *timeout);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_SELECT_H */
