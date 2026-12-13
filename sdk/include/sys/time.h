/* SPDX-License-Identifier: MIT */
/*
 * sys/time.h: the time of day in seconds and microseconds, and a file's
 * date set.
 *
 * gettimeofday is libc.library's (since 1.1): time()'s clock - seconds
 * since 1 January 1970, 00:00 UTC - with the microseconds of the second
 * begun. Its second argument is not looked at: pass a null. There is no
 * struct timezone here: `timezone` is time.h's name for the seconds west
 * of UTC, and the zone is localtime's to tell.
 *
 * utimes (since 1.2) sets a file's date from the second of two times;
 * the first, when the file was last read, dos does not keep.
 *
 * struct timeval is bits/time.h's. Not here: the interval timers
 * (getitimer, setitimer) and the timeradd family of macros.
 */
#ifndef _SYS_TIME_H
#define _SYS_TIME_H

#include <bits/time.h>

#ifdef __cplusplus
extern "C" {
#endif

int gettimeofday(struct timeval *__restrict now, void *__restrict zone);
int utimes(const char *path, const struct timeval times[2]);

#ifdef __cplusplus
}
#endif

#endif /* _SYS_TIME_H */
