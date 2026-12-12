/* SPDX-License-Identifier: MIT */
/*
 * time.h: the time of day, the calendar, and waiting.
 *
 * Every call is libc.library's (since 1.1).
 *
 * What time is: a time_t counts seconds from 1 January 1970, 00:00 UTC,
 * in 64 bits, without leap seconds. PowerOS's own clock keeps the local
 * time of the system's zone; the library takes the zone off, so time()
 * is UTC whatever the clock is set to. clock() counts microseconds
 * (CLOCKS_PER_SEC is 1000000) since the program started - the time that
 * passed, not the processor's, which PowerOS does not count per task.
 * clock_gettime has two clocks: CLOCK_REALTIME, which is time()'s, and
 * CLOCK_MONOTONIC, which nothing sets. Both step in microseconds.
 *
 * The local zone is read when a call first needs it and again at each
 * tzset(), and nowhere else: the variable TZ when it holds a POSIX rule
 * (CET-1CEST,M3.5.0,M10.5.0/3), else the system's rule in
 * ENV:Sys/timezone, else what the system clock's zone is. There is no
 * table of zones: TZ=Europe/Berlin is as good as no TZ.
 *
 * tzname, timezone and daylight are the program's own, kept in its base
 * of the library: each is a macro that asks the library where they are
 * (__libc_timezone), as errno is. So none of the three can be the name
 * of anything else in a file that includes this one - a struct timezone
 * among them, which sys/time.h therefore does not have.
 *
 * struct tm has C's nine fields, then tm_gmtoff (seconds east of UTC)
 * and tm_zone (the zone's name), which localtime and gmtime fill in and
 * strftime's %z reads. gmtime and localtime share one struct tm, asctime
 * and ctime one text; the _r calls use the caller's.
 *
 * strftime knows every conversion of C99 and writes the "C" locale's
 * English names; %Y has four digits at least. nanosleep waits on
 * timer.device and is broken off by Ctrl-C (EINTR). The layouts and
 * numbers are sdk/libs/libc/libc.zig's.
 *
 * Not here: strptime, getdate, the timers (timer_create ...),
 * clock_nanosleep, clock_settime, and the _l calls that take a locale.
 * sleep and usleep are unistd.h's.
 */
#ifndef _TIME_H
#define _TIME_H

#define __need_size_t
#define __need_NULL
#include <stddef.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

/* How many of clock()'s counts make a second. */
#define CLOCKS_PER_SEC  1000000L

/* The one time base timespec_get knows. */
#define TIME_UTC        1

/* clock_gettime's clocks: the time of day, and the time since the
 * machine came up. */
#define CLOCK_REALTIME  0
#define CLOCK_MONOTONIC 1

/* A moment as the calendar has it. */
struct tm {
    int tm_sec;             /* seconds after the minute: 0 to 60 */
    int tm_min;             /* minutes after the hour: 0 to 59 */
    int tm_hour;            /* hours since midnight: 0 to 23 */
    int tm_mday;            /* the day of the month: 1 to 31 */
    int tm_mon;             /* months since January: 0 to 11 */
    int tm_year;            /* years since 1900 */
    int tm_wday;            /* days since Sunday: 0 to 6 */
    int tm_yday;            /* days since 1 January: 0 to 365 */
    int tm_isdst;           /* above 0 in summer time, 0 in standard time, below 0 when not known */
    long tm_gmtoff;         /* seconds east of UTC */
    const char *tm_zone;    /* the zone's name */
};

/* What tzname, timezone and daylight are, and where: the program's own,
 * in its base of the library. */
struct __libc_timezone {
    char *__tzname[2];      /* the zone's name in standard time and in summer time */
    long __timezone;        /* seconds west of UTC in standard time */
    int __daylight;         /* not 0 when the zone has a summer time */
};
struct __libc_timezone *__libc_timezone(void);

#define tzname      (__libc_timezone()->__tzname)
#define timezone    (__libc_timezone()->__timezone)
#define daylight    (__libc_timezone()->__daylight)

time_t time(time_t *result);
clock_t clock(void);
double difftime(time_t later, time_t earlier);

struct tm *gmtime(const time_t *when);
struct tm *localtime(const time_t *when);
struct tm *gmtime_r(const time_t *__restrict when, struct tm *__restrict result);
struct tm *localtime_r(const time_t *__restrict when, struct tm *__restrict result);
time_t mktime(struct tm *fields);
time_t timegm(struct tm *fields);
void tzset(void);

char *asctime(const struct tm *fields);
char *ctime(const time_t *when);
char *asctime_r(const struct tm *__restrict fields, char *__restrict text);
char *ctime_r(const time_t *when, char *text);
size_t strftime(char *__restrict text, size_t size, const char *__restrict format, const struct tm *__restrict fields);

int timespec_get(struct timespec *now, int time_base);
int clock_gettime(clockid_t which, struct timespec *now);
int clock_getres(clockid_t which, struct timespec *step);
int nanosleep(const struct timespec *wanted, struct timespec *left);

#ifdef __cplusplus
}
#endif

#endif /* _TIME_H */
