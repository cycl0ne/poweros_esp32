/* SPDX-License-Identifier: MIT */
/*
 * sys/socket.h: sockets.
 *
 * A socket is one of bsdsocket.library's under a descriptor of the
 * program's table: socket() answers the lowest free number, among the
 * files, and read(), write(), close(), dup(), fcntl() and fstat() take
 * it as select() and poll() do. libc.library opens bsdsocket.library
 * for the program with its first socket call; a machine without it
 * answers ENETDOWN. There are IPv4 and IPv6, streams (TCP), datagrams
 * (UDP) and raw sockets; no AF_UNIX and no socketpair().
 *
 * The addresses, options and numbers are the stack's own: an address
 * begins with its length and its family, a byte each, as BSD has it.
 * A program sets the family by name and may leave the length 0. The
 * stack's error numbers arrive in errno as errno.h names them. Nothing
 * ends the program when it writes to a connection that is gone: there
 * is no SIGPIPE, the call fails with EPIPE.
 *
 * libc.library 1.3's; the layouts are sdk/libs/libc/libc.zig's.
 */
#ifndef _SYS_SOCKET_H
#define _SYS_SOCKET_H

#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef unsigned int socklen_t;
typedef unsigned char sa_family_t;

/* Any family's address: the calls take a pointer to one and its
 * length, and read it as the family says. */
struct sockaddr {
    unsigned char sa_len;
    sa_family_t sa_family;
    char sa_data[14];
};

/* Room for any address. */
struct sockaddr_storage {
    unsigned char ss_len;
    sa_family_t ss_family;
    char __ss_pad[126];
};

/* SO_LINGER's value. */
struct linger {
    int l_onoff;
    int l_linger;
};

#define AF_UNSPEC   0
#define AF_INET     2
#define AF_INET6    28
#define PF_UNSPEC   AF_UNSPEC
#define PF_INET     AF_INET
#define PF_INET6    AF_INET6

#define SOCK_STREAM 1
#define SOCK_DGRAM  2
#define SOCK_RAW    3
/* Or'ed into socket()'s type: O_NONBLOCK and FD_CLOEXEC from the start. */
#define SOCK_NONBLOCK 0x800
#define SOCK_CLOEXEC  0x80000

/* setsockopt()'s level for the socket's own options, and those. */
#define SOL_SOCKET  0xFFFF
#define SO_REUSEADDR 0x0004
#define SO_KEEPALIVE 0x0008
#define SO_BROADCAST 0x0020
#define SO_LINGER    0x0080
#define SO_SNDBUF    0x1001
#define SO_RCVBUF    0x1002
/* A struct timeval; zero waits for ever. */
#define SO_SNDTIMEO  0x1005
#define SO_RCVTIMEO  0x1006
/* Read only: the error that waits on the socket, and its type. */
#define SO_ERROR     0x1007
#define SO_TYPE      0x1008

#define MSG_OOB      0x01
#define MSG_PEEK     0x02
#define MSG_DONTWAIT 0x80

#define SHUT_RD   0
#define SHUT_WR   1
#define SHUT_RDWR 2

/* The longest queue listen() gives a listener. */
#define SOMAXCONN 8

int socket(int domain, int type, int protocol);
int connect(int fd, const struct sockaddr *address, socklen_t length);
int bind(int fd, const struct sockaddr *address, socklen_t length);
int listen(int fd, int backlog);
int accept(int fd, struct sockaddr *address, socklen_t *length);
ssize_t send(int fd, const void *buffer, size_t length, int flags);
ssize_t recv(int fd, void *buffer, size_t length, int flags);
ssize_t sendto(int fd, const void *buffer, size_t length, int flags, const struct sockaddr *to, socklen_t to_length);
ssize_t recvfrom(int fd, void *buffer, size_t length, int flags, struct sockaddr *from, socklen_t *from_length);
int shutdown(int fd, int how);
int getsockopt(int fd, int level, int option, void *value, socklen_t *length);
int setsockopt(int fd, int level, int option, const void *value, socklen_t length);
int getsockname(int fd, struct sockaddr *address, socklen_t *length);
int getpeername(int fd, struct sockaddr *address, socklen_t *length);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_SOCKET_H */
