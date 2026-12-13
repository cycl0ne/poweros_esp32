/* SPDX-License-Identifier: MIT */
/*
 * netdb.h: names turned into addresses, and back.
 *
 * getaddrinfo() is the call: a host's name or an address as text, and
 * a port, into a list of addresses ready for connect() or bind(),
 * which freeaddrinfo() gives back. A name is looked for in the hosts
 * file (ENVARC:Sys/net/hosts), then asked of the name servers.
 * gethostbyname() is the old call, for IPv4 alone; it answers in a
 * block of the library's and says why not in h_errno.
 *
 * struct addrinfo has its fields in BSD's order, ai_canonname before
 * ai_addr: a program that names them never notices.
 *
 * libc.library 1.3's; the layouts and numbers are bsdsocket.library's.
 */
#ifndef _NETDB_H
#define _NETDB_H

#include <netinet/in.h>

#ifdef __cplusplus
extern "C" {
#endif

struct addrinfo {
    int ai_flags;
    int ai_family;
    int ai_socktype;
    int ai_protocol;
    socklen_t ai_addrlen;
    char *ai_canonname;
    struct sockaddr *ai_addr;
    struct addrinfo *ai_next;
};

struct hostent {
    char *h_name;
    char **h_aliases;
    int h_addrtype;
    int h_length;
    char **h_addr_list;
};
#define h_addr h_addr_list[0]

/* ai_flags. */
#define AI_PASSIVE     0x0001
#define AI_CANONNAME   0x0002
#define AI_NUMERICHOST 0x0004
#define AI_NUMERICSERV 0x0008
#define AI_ALL         0x0100
#define AI_ADDRCONFIG  0x0400
#define AI_V4MAPPED    0x0800

/* What getaddrinfo() and getnameinfo() fail with; gai_strerror() has
 * the words. EAI_SYSTEM: errno says what failed. */
#define EAI_AGAIN    2
#define EAI_BADFLAGS 3
#define EAI_FAIL     4
#define EAI_FAMILY   5
#define EAI_MEMORY   6
#define EAI_NONAME   8
#define EAI_SERVICE  9
#define EAI_SOCKTYPE 10
#define EAI_SYSTEM   11
#define EAI_OVERFLOW 14

/* getnameinfo()'s flags, and the room that holds any answer. */
#define NI_NUMERICHOST 0x01
#define NI_NUMERICSERV 0x02
#define NI_NOFQDN      0x04
#define NI_NAMEREQD    0x08
#define NI_DGRAM       0x10
#define NI_MAXHOST     1025
#define NI_MAXSERV     32

/* h_errno: why gethostbyname() found nothing. The program's own, as
 * errno is. */
#define HOST_NOT_FOUND 1
#define TRY_AGAIN      2
#define NO_RECOVERY    3
#define NO_DATA        4
int *__libc_h_errno(void);
#define h_errno (*__libc_h_errno())

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints, struct addrinfo **result);
void freeaddrinfo(struct addrinfo *list);
const char *gai_strerror(int code);
int getnameinfo(const struct sockaddr *address, socklen_t length, char *host, socklen_t host_size, char *service,
                socklen_t service_size, int flags);
struct hostent *gethostbyname(const char *name);

#ifdef __cplusplus
}
#endif

#endif /* _NETDB_H */
