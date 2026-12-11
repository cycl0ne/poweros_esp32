/* SPDX-License-Identifier: MIT */
/*
 * bits/time.h: the types time is counted in, for the headers that need
 * them (time.h, sys/time.h, sys/types.h, sys/stat.h, sys/select.h). A
 * program includes one of those and not this file.
 *
 * time_t counts seconds from 1.1.1970, 00:00 UTC, in 64 bits. clock_t
 * counts microseconds. The layouts are sdk/libs/libc/libc.zig's.
 */
#ifndef _BITS_TIME_H
#define _BITS_TIME_H

typedef long time_t;
typedef long clock_t;
typedef long suseconds_t;

/* Seconds and the billionths of the one begun. */
struct timespec {
    time_t tv_sec;
    long tv_nsec;
};

/* Seconds and the millionths of the one begun. */
struct timeval {
    time_t tv_sec;
    suseconds_t tv_usec;
};

#endif /* _BITS_TIME_H */
