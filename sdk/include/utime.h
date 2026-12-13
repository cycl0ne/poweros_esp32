/* SPDX-License-Identifier: MIT */
/*
 * utime.h: a file's date set.
 *
 * dos keeps one date for a file, when it was last changed: utime sets
 * it from modtime, and actime is not looked at. libc.library 1.2's.
 */
#ifndef _UTIME_H
#define _UTIME_H

#include <bits/time.h>

#ifdef __cplusplus
extern "C" {
#endif

struct utimbuf {
    time_t actime;      /* when it was last read: not kept */
    time_t modtime;     /* when it was last changed */
};

int utime(const char *path, const struct utimbuf *times);

#ifdef __cplusplus
}
#endif

#endif /* _UTIME_H */
