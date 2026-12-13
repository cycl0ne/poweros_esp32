/* SPDX-License-Identifier: MIT */
/*
 * poll.h: waiting for descriptors, told as a list.
 *
 * poll() takes sockets, files and consoles in one list, and "ready"
 * means for each what it means to select() (sys/select.h). POLLNVAL
 * marks a number that names nothing. POLLHUP and POLLERR are never
 * answered: a connection that ended or failed is told as POLLIN, and
 * the recv() after it answers 0 or says why. libc.library 1.3's; the
 * layout is sdk/libs/libc/libc.zig's.
 */
#ifndef _POLL_H
#define _POLL_H

#ifdef __cplusplus
extern "C" {
#endif

struct pollfd {
    /* The descriptor; negative for an entry to skip. */
    int fd;
    short events;
    short revents;
};

typedef unsigned long nfds_t;

#define POLLIN     0x001
#define POLLPRI    0x002
#define POLLOUT    0x004
#define POLLERR    0x008
#define POLLHUP    0x010
#define POLLNVAL   0x020
#define POLLRDNORM 0x040
#define POLLWRNORM 0x100

/* `timeout` in thousandths of a second; negative waits for ever. */
int poll(struct pollfd *fds, nfds_t count, int timeout);

#ifdef __cplusplus
}
#endif

#endif /* _POLL_H */
