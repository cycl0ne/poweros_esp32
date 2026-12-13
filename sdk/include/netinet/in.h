/* SPDX-License-Identifier: MIT */
/*
 * netinet/in.h: the Internet's addresses.
 *
 * An IPv4 address and port (sockaddr_in) and an IPv6 one
 * (sockaddr_in6), both in network order - the most significant byte
 * first, which htons() and htonl() turn a number into. Each begins
 * with its length and its family, a byte each, as BSD has it; a
 * program names its fields and may leave the length 0.
 *
 * libc.library 1.3's; the layouts and numbers are bsdsocket.library's.
 */
#ifndef _NETINET_IN_H
#define _NETINET_IN_H

#include <sys/socket.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef unsigned short in_port_t;
typedef unsigned int in_addr_t;

struct in_addr {
    in_addr_t s_addr;
};

struct sockaddr_in {
    unsigned char sin_len;
    sa_family_t sin_family;
    in_port_t sin_port;
    struct in_addr sin_addr;
    char sin_zero[8];
};

struct in6_addr {
    unsigned char s6_addr[16];
};

struct sockaddr_in6 {
    unsigned char sin6_len;
    sa_family_t sin6_family;
    in_port_t sin6_port;
    unsigned int sin6_flowinfo;
    struct in6_addr sin6_addr;
    /* Which interface a link-local address is on; 0 for any other. */
    unsigned int sin6_scope_id;
};

/* A group joined or left on an interface (IP_ADD_MEMBERSHIP,
 * IPV6_JOIN_GROUP and their opposites). */
struct ip_mreq {
    struct in_addr imr_multiaddr;
    struct in_addr imr_interface;
};

struct ipv6_mreq {
    struct in6_addr ipv6mr_multiaddr;
    unsigned int ipv6mr_interface;
};

#define IPPROTO_IP     0
#define IPPROTO_ICMP   1
#define IPPROTO_TCP    6
#define IPPROTO_UDP    17
#define IPPROTO_IPV6   41
#define IPPROTO_ICMPV6 58

/* Addresses in the machine's order: htonl() before they go into an
 * in_addr. */
#define INADDR_ANY       ((in_addr_t)0x00000000)
#define INADDR_LOOPBACK  ((in_addr_t)0x7F000001)
#define INADDR_BROADCAST ((in_addr_t)0xFFFFFFFF)
#define INADDR_NONE      ((in_addr_t)0xFFFFFFFF)

#define IN6ADDR_ANY_INIT      { { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }
#define IN6ADDR_LOOPBACK_INIT { { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 } }

/* The room an address takes as text, its NUL counted. */
#define INET_ADDRSTRLEN  16
#define INET6_ADDRSTRLEN 46

/* IPPROTO_IP's options. */
#define IP_MULTICAST_IF    9
#define IP_MULTICAST_TTL   10
#define IP_MULTICAST_LOOP  11
#define IP_ADD_MEMBERSHIP  12
#define IP_DROP_MEMBERSHIP 13

/* IPPROTO_IPV6's options. */
#define IPV6_UNICAST_HOPS   4
#define IPV6_MULTICAST_IF   9
#define IPV6_MULTICAST_HOPS 10
#define IPV6_MULTICAST_LOOP 11
#define IPV6_JOIN_GROUP     12
#define IPV6_LEAVE_GROUP    13
#define IPV6_V6ONLY         27

/* A number between the machine's byte order and the network's. Going
 * back is the same turn. */
unsigned int htonl(unsigned int value);
unsigned short htons(unsigned short value);
unsigned int ntohl(unsigned int value);
unsigned short ntohs(unsigned short value);

#ifdef __cplusplus
}
#endif

#endif /* _NETINET_IN_H */
