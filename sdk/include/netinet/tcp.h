/* SPDX-License-Identifier: MIT */
/*
 * netinet/tcp.h: TCP's own option, for setsockopt() at the level
 * IPPROTO_TCP. libc.library 1.3's; the number is bsdsocket.library's.
 */
#ifndef _NETINET_TCP_H
#define _NETINET_TCP_H

/* An int, not 0: a small segment is sent at once, not held back for
 * what is in flight. */
#define TCP_NODELAY 0x01

#endif /* _NETINET_TCP_H */
