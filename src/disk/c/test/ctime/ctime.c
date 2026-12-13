/* SPDX-License-Identifier: MIT */
/*
 * ctime: time.h, sys/time.h and locale.h as a C program sees them, on a
 * machine whose clocks move - the time of day and the time since the
 * machine came up, a wait, the calendar there and back, the zone, and
 * the "C" locale. One line for each check that fails, a summary, and
 * the number of failed checks as the return code.
 *
 * The zone is whatever the machine has. With the shell's
 *
 *     Set TZ CET-1CEST,M3.5.0,M10.5.0/3
 *
 * before it, the program also checks Central Europe's hours and names,
 * and says so in a line of its own.
 */
#include <errno.h>
#include <limits.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>

#include "../ccheck/check.h"

#define CENTRAL_EUROPE "CET-1CEST,M3.5.0,M10.5.0/3"

/* The nine fields of C, compared at once. */
static int fields_are(const struct tm *tm, int year, int month, int day, int hour, int minute, int second, int weekday, int year_day)
{
    return tm->tm_year == year - 1900 && tm->tm_mon == month - 1 && tm->tm_mday == day && tm->tm_hour == hour
        && tm->tm_min == minute && tm->tm_sec == second && tm->tm_wday == weekday && tm->tm_yday == year_day;
}

static long long nanoseconds(const struct timespec *ts)
{
    return (long long)ts->tv_sec * 1000000000LL + ts->tv_nsec;
}

static void clocks(void)
{
    time_t now, told = -5;
    struct timeval tv = { -1, -1 };
    struct timespec ts = { -1, -1 }, before, after, wait, left = { 7, 7 };
    clock_t ticks;

    /* The time of day, three ways: one clock. It is past 1978, where
     * the system's clock starts counting - less a day, for a clock
     * nobody set in a zone east of Greenwich. */
    now = time(&told);
    CHECK(now == told);
    CHECK(now >= 252460800L - 86400L);
    fputs("ctime: the clock says ", stdout);
    fputs(asctime(gmtime(&now)), stdout);
    CHECK(time(NULL) >= now && time(NULL) <= now + 2);
    CHECK(gettimeofday(&tv, NULL) == 0);
    CHECK(tv.tv_sec >= now && tv.tv_sec <= now + 2 && tv.tv_usec >= 0 && tv.tv_usec < 1000000);
    CHECK(clock_gettime(CLOCK_REALTIME, &ts) == 0);
    CHECK(ts.tv_sec >= now && ts.tv_sec <= now + 2 && ts.tv_nsec >= 0 && ts.tv_nsec < 1000000000L);
    ts.tv_sec = -1;
    CHECK(timespec_get(&ts, TIME_UTC) == TIME_UTC && ts.tv_sec >= now && ts.tv_sec <= now + 2);
    CHECK(timespec_get(&ts, 0) == 0);

    errno = 0;
    CHECK(clock_gettime(77, &ts) == -1 && errno == EINVAL);
    CHECK(clock_getres(CLOCK_MONOTONIC, &ts) == 0 && ts.tv_sec == 0 && ts.tv_nsec == 1000);
    CHECK(clock_getres(CLOCK_REALTIME, &ts) == 0 && ts.tv_sec == 0 && ts.tv_nsec == 1000);
    CHECK(CLOCKS_PER_SEC == 1000000L);

    /* A wait of 50 ms: the clock nothing sets moves by that much at
     * least, clock() with it, and the time of day too. */
    ticks = clock();
    CHECK(ticks >= 0);
    CHECK(clock_gettime(CLOCK_MONOTONIC, &before) == 0);
    CHECK(gettimeofday(&tv, NULL) == 0);
    wait.tv_sec = 0;
    wait.tv_nsec = 50 * 1000000L;
    errno = 0;
    CHECK(nanosleep(&wait, &left) == 0 && errno == 0);
    CHECK(left.tv_sec == 7 && left.tv_nsec == 7);
    CHECK(clock_gettime(CLOCK_MONOTONIC, &after) == 0);
    CHECK(nanoseconds(&after) - nanoseconds(&before) >= 50 * 1000000LL);
    CHECK(nanoseconds(&after) - nanoseconds(&before) < 5000 * 1000000LL);
    CHECK(clock() - ticks >= 50000 && clock() - ticks < 5000000);
    {
        struct timeval later;

        CHECK(gettimeofday(&later, NULL) == 0);
        CHECK((later.tv_sec - tv.tv_sec) * 1000000L + (later.tv_usec - tv.tv_usec) >= 45000);
    }
    /* No wait, and a wait that is no time. */
    wait.tv_nsec = 0;
    CHECK(nanosleep(&wait, NULL) == 0);
    wait.tv_nsec = 1000000000L;
    errno = 0;
    CHECK(nanosleep(&wait, NULL) == -1 && errno == EINVAL);
    wait.tv_sec = -1;
    wait.tv_nsec = 0;
    errno = 0;
    CHECK(nanosleep(&wait, NULL) == -1 && errno == EINVAL);

    CHECK(difftime(160, 100) == 60.0 && difftime(100, 160) == -60.0);
    errno = 0;
}

static void calendar(void)
{
    struct tm tm, *shared;
    time_t when;
    char text[64];

    when = 0;
    shared = gmtime(&when);
    CHECK(shared != NULL && fields_are(shared, 1970, 1, 1, 0, 0, 0, 4, 0));
    CHECK(shared->tm_isdst == 0 && shared->tm_gmtoff == 0 && strcmp(shared->tm_zone, "UTC") == 0);
    when = 1700000000;
    CHECK(gmtime_r(&when, &tm) == &tm && fields_are(&tm, 2023, 11, 14, 22, 13, 20, 2, 317));
    CHECK(timegm(&tm) == 1700000000);
    when = 951782400;
    CHECK(gmtime_r(&when, &tm) == &tm && fields_are(&tm, 2000, 2, 29, 0, 0, 0, 2, 59));
    when = -1;
    CHECK(gmtime_r(&when, &tm) == &tm && fields_are(&tm, 1969, 12, 31, 23, 59, 59, 3, 364));
    /* Past 2038: a time_t is 64 bits wide. */
    when = 4102444800L;
    CHECK(gmtime_r(&when, &tm) == &tm && fields_are(&tm, 2100, 1, 1, 0, 0, 0, 5, 0));
    CHECK(sizeof(time_t) == 8);

    /* A field outside its range is carried: 32 January, 25:61:61. */
    memset(&tm, 0, sizeof tm);
    tm.tm_year = 123;
    tm.tm_mday = 32;
    tm.tm_hour = 25;
    tm.tm_min = 61;
    tm.tm_sec = 61;
    CHECK(timegm(&tm) == 1675303321L && fields_are(&tm, 2023, 2, 2, 2, 2, 1, 4, 32));

    /* A year no int holds. */
    when = LONG_MAX;
    errno = 0;
    CHECK(gmtime(&when) == NULL && errno == EOVERFLOW);
    errno = 0;
    CHECK(localtime(&when) == NULL && errno == EOVERFLOW);
    errno = 0;

    when = 1700000000;
    gmtime_r(&when, &tm);
    CHECK_TEXT(asctime(&tm), "Tue Nov 14 22:13:20 2023\n");
    CHECK(asctime_r(&tm, text) == text);
    CHECK_TEXT(text, "Tue Nov 14 22:13:20 2023\n");

    CHECK(strftime(text, sizeof text, "%Y-%m-%d %H:%M:%S", &tm) == 19);
    CHECK_TEXT(text, "2023-11-14 22:13:20");
    CHECK(strftime(text, sizeof text, "%a %A %b %B %c", &tm) == 49);
    CHECK_TEXT(text, "Tue Tuesday Nov November Tue Nov 14 22:13:20 2023");
    CHECK(strftime(text, sizeof text, "%C %d %D %e %F %g %G %h", &tm) != 0);
    CHECK_TEXT(text, "20 14 11/14/23 14 2023-11-14 23 2023 Nov");
    CHECK(strftime(text, sizeof text, "%H %I %j %m %M %p %r %R %S %T", &tm) != 0);
    CHECK_TEXT(text, "22 10 318 11 13 PM 10:13:20 PM 22:13 20 22:13:20");
    CHECK(strftime(text, sizeof text, "%u %U %V %w %W %x %X %y %z %Z %%", &tm) != 0);
    CHECK_TEXT(text, "2 46 46 2 46 11/14/23 22:13:20 23 +0000 UTC %");
    CHECK(strftime(text, sizeof text, "a%tb%nc %Ec %Oy", &tm) != 0);
    CHECK_TEXT(text, "a\tb\nc Tue Nov 14 22:13:20 2023 23");
    /* The text and its NUL fit, or 0. */
    CHECK(strftime(text, 11, "%F", &tm) == 10);
    CHECK(strftime(text, 10, "%F", &tm) == 0);
    CHECK(strftime(text, 0, "%F", &tm) == 0);
}

static void zone(void)
{
    struct tm tm, utc;
    time_t when, back;
    char text[64], wanted[16];
    long minutes;
    const char *rule = getenv("TZ");

    /* Whatever the zone is: its names are there, and local time is UTC
     * and the offset it tells, there and back. */
    tzset();
    CHECK(tzname[0] != NULL && tzname[0][0] != 0 && tzname[1] != NULL && tzname[1][0] != 0);
    CHECK(daylight == 0 || daylight == 1);
    CHECK(timezone > -24 * 3600L && timezone < 24 * 3600L);
    for (when = 1688212800; when <= 1700000000; when += 1700000000 - 1688212800) {
        CHECK(localtime_r(&when, &tm) == &tm);
        CHECK(tm.tm_isdst == 0 || (tm.tm_isdst == 1 && daylight == 1));
        CHECK(tm.tm_zone != NULL && strcmp(tm.tm_zone, tzname[tm.tm_isdst]) == 0);
        if (tm.tm_isdst == 0) CHECK(tm.tm_gmtoff == -timezone);
        /* The same fields read as UTC are the offset later. */
        utc = tm;
        CHECK(timegm(&utc) == when + tm.tm_gmtoff);
        back = mktime(&tm);
        CHECK(back == when);
        minutes = (tm.tm_gmtoff < 0 ? -tm.tm_gmtoff : tm.tm_gmtoff) / 60;
        snprintf(wanted, sizeof wanted, "%c%02ld%02ld %s", tm.tm_gmtoff < 0 ? '-' : '+', minutes / 60, minutes % 60, tm.tm_zone);
        CHECK(strftime(text, sizeof text, "%z %Z", &tm) != 0);
        CHECK_TEXT(text, wanted);
        CHECK(localtime(&when) != NULL && localtime(&when)->tm_hour == tm.tm_hour);
        CHECK(ctime(&when) != NULL && strlen(ctime(&when)) == 25);
        CHECK(ctime_r(&when, text) == text && strcmp(text, ctime(&when)) == 0);
    }

    if (rule == NULL || strcmp(rule, CENTRAL_EUROPE) != 0) return;
    fputs("ctime: TZ is Central Europe's rule\n", stdout);
    CHECK_TEXT(tzname[0], "CET");
    CHECK_TEXT(tzname[1], "CEST");
    CHECK(timezone == -3600 && daylight == 1);
    when = 1700000000;
    CHECK(localtime_r(&when, &tm) == &tm && fields_are(&tm, 2023, 11, 14, 23, 13, 20, 2, 317));
    CHECK(tm.tm_isdst == 0 && tm.tm_gmtoff == 3600);
    CHECK_TEXT(ctime(&when), "Tue Nov 14 23:13:20 2023\n");
    when = 1688212800;
    CHECK(localtime_r(&when, &tm) == &tm && fields_are(&tm, 2023, 7, 1, 14, 0, 0, 6, 181));
    CHECK(tm.tm_isdst == 1 && tm.tm_gmtoff == 7200);
    CHECK(strftime(text, sizeof text, "%F %T %z %Z", &tm) != 0);
    CHECK_TEXT(text, "2023-07-01 14:00:00 +0200 CEST");
    /* The second before the clocks go forward, and the one they do. */
    when = 1679792399;
    CHECK(localtime_r(&when, &tm) == &tm && tm.tm_hour == 1 && tm.tm_min == 59 && tm.tm_isdst == 0);
    when = 1679792400;
    CHECK(localtime_r(&when, &tm) == &tm && tm.tm_hour == 3 && tm.tm_min == 0 && tm.tm_isdst == 1);
    /* 02:30 that night is no time: mktime counts on to 03:30. */
    memset(&tm, 0, sizeof tm);
    tm.tm_year = 123;
    tm.tm_mon = 2;
    tm.tm_mday = 26;
    tm.tm_hour = 2;
    tm.tm_min = 30;
    tm.tm_isdst = -1;
    CHECK(mktime(&tm) == 1679794200L && tm.tm_hour == 3 && tm.tm_isdst == 1);
    /* 02:30 on the night they go back is two times. */
    memset(&tm, 0, sizeof tm);
    tm.tm_year = 123;
    tm.tm_mon = 9;
    tm.tm_mday = 29;
    tm.tm_hour = 2;
    tm.tm_min = 30;
    tm.tm_isdst = 1;
    CHECK(mktime(&tm) == 1698539400L && tm.tm_isdst == 1);
    tm.tm_isdst = 0;
    CHECK(mktime(&tm) == 1698543000L && tm.tm_isdst == 0);
}

static void locale(void)
{
    struct lconv *conv;

    CHECK_TEXT(setlocale(LC_ALL, NULL), "C");
    CHECK_TEXT(setlocale(LC_ALL, ""), "C");
    CHECK_TEXT(setlocale(LC_NUMERIC, "C"), "C");
    CHECK_TEXT(setlocale(LC_TIME, "POSIX"), "C");
    CHECK(setlocale(LC_ALL, "de_DE.UTF-8") == NULL);
    CHECK(setlocale(99, "C") == NULL);
    CHECK_TEXT(setlocale(LC_CTYPE, NULL), "C");
    CHECK(LC_CTYPE != LC_NUMERIC && LC_TIME != LC_COLLATE && LC_MONETARY != LC_MESSAGES && LC_ALL != LC_CTYPE);

    conv = localeconv();
    CHECK(conv != NULL && conv == localeconv());
    CHECK_TEXT(conv->decimal_point, ".");
    CHECK_TEXT(conv->thousands_sep, "");
    CHECK_TEXT(conv->grouping, "");
    CHECK_TEXT(conv->currency_symbol, "");
    CHECK_TEXT(conv->int_curr_symbol, "");
    CHECK_TEXT(conv->mon_decimal_point, "");
    CHECK_TEXT(conv->positive_sign, "");
    CHECK_TEXT(conv->negative_sign, "");
    CHECK(conv->frac_digits == CHAR_MAX && conv->int_frac_digits == CHAR_MAX && conv->p_cs_precedes == CHAR_MAX);
    CHECK(conv->n_sign_posn == CHAR_MAX && conv->int_n_sign_posn == CHAR_MAX && conv->int_p_sep_by_space == CHAR_MAX);
}

int main(void)
{
    clocks();
    calendar();
    zone();
    locale();
    return check_summary("ctime");
}
