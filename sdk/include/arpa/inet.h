/* SPDX-License-Identifier: MIT */
/*
 * arpa/inet.h: addresses as text.
 *
 * inet_pton() and inet_ntop() read and write IPv4 and IPv6 addresses;
 * inet_addr() and inet_ntoa() are the old calls for IPv4 alone, the
 * second answering in a buffer of the library's that the next call
 * writes over. inet_addr() reads the four-part decimal form only. The
 * text is read and written by bsdsocket.library, so the calls need the
 * library on the disk, though not a network. libc.library 1.3's.
 */
#ifndef _ARPA_INET_H
#define _ARPA_INET_H

#include <netinet/in.h>

#ifdef __cplusplus
extern "C" {
#endif

int inet_pton(int family, const char *text, void *address);
const char *inet_ntop(int family, const void *address, char *text, socklen_t size);
in_addr_t inet_addr(const char *text);
char *inet_ntoa(struct in_addr address);

#ifdef __cplusplus
}
#endif

#endif /* _ARPA_INET_H */
