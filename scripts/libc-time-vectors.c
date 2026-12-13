// SPDX-License-Identifier: MPL-2.0
/*
 * libc-time-vectors.c: what the host's C library says of some moments in
 * some zones - the calendar's fields and every conversion of strftime in
 * the "C" locale - written as src/disk/libs/libc/tests/time_vectors.zig,
 * which libc.library's host tests hold its localtime_r and strftime to.
 *
 *     gcc -O1 -o vectors scripts/libc-time-vectors.c
 *     LC_ALL=C ./vectors > src/disk/libs/libc/tests/time_vectors.zig
 *     ./zig fmt src/disk/libs/libc/tests/time_vectors.zig
 *
 * Made with glibc. The years are of four digits and the zones have
 * names, since that is where C libraries agree; where libc.library goes
 * its own way (a year below 1000, a zone without a name), its tests say
 * what it does.
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static const char *formats[] = {
    "%a", "%A", "%b", "%B", "%c", "%C", "%d", "%D", "%e", "%F", "%g", "%G", "%h", "%H", "%I", "%j", "%m", "%M",
    "%p", "%r", "%R", "%S", "%T", "%u", "%U", "%V", "%w", "%W", "%x", "%X", "%y", "%Y", "%z", "%Z", "%%",
};
#define FORMATS (sizeof formats / sizeof formats[0])

static void show(const char *zone, time_t t)
{
    struct tm tm;
    char text[128];
    unsigned i;

    setenv("TZ", zone, 1);
    tzset();
    localtime_r(&t, &tm);
    printf("    .{\n        .zone = \"%s\",\n        .at = %lld,\n", zone, (long long)t);
    printf("        .fields = .{ %d, %d, %d, %d, %d, %d, %d, %d, %d },\n        .offset = %ld,\n        .texts = &.{",
        tm.tm_sec, tm.tm_min, tm.tm_hour, tm.tm_mday, tm.tm_mon, tm.tm_year, tm.tm_wday, tm.tm_yday, tm.tm_isdst, tm.tm_gmtoff);
    for (i = 0; i < FORMATS; i++) {
        strftime(text, sizeof text, formats[i], &tm);
        printf(" \"%s\",", text);
    }
    printf(" },\n    },\n");
}

int main(void)
{
    const char *cet = "CET-1CEST,M3.5.0,M10.5.0/3";
    const char *est = "EST5EDT,M3.2.0,M11.1.0";
    const char *aus = "AEST-10AEDT,M10.1.0,M4.1.0/3";
    const char *ist = "IST-5:30";
    const char *nst = "NST3:30NDT,M3.2.0,M11.1.0";
    /* The new years are where the week numbers differ: each kind of
     * year's start and end is among these. */
    static const time_t times[] = {
        0, 1700000000, 1688212800, 951782400, 1104537599, 1230768000, 1609200000, 1262476800, 2145916799,
        10000000000, -1, -86400 * 365, 1072915200, 1072915200 - 1, 1451606400, 1483228800 - 1, 1546300800 - 86400,
        1420070400 - 86400 * 3, 1325376000, 915148800, 978307200 - 1, 4102444800, -2208988800, 253402300799,
    };
    unsigned i;

    printf("// SPDX-License-Identifier: MIT\n");
    printf("//! Moments in zones, as the calendar has them and as every conversion of\n");
    printf("//! `strftime` writes them in the \"C\" locale: what `tests/time.zig` holds\n");
    printf("//! `localtime_r` and `strftime` to. Made by scripts/libc-time-vectors.c\n");
    printf("//! from the host's C library; not written by hand.\n\n");
    printf("/// The conversions, in the order of each moment's `texts`.\n");
    printf("pub const formats = [_][:0]const u8{");
    for (i = 0; i < FORMATS; i++) printf(" \"%s\",", formats[i]);
    printf(" };\n\n");
    printf("pub const Moment = struct {\n    /// The rule `TZ` holds.\n    zone: [:0]const u8,\n");
    printf("    /// Seconds since 1.1.1970 UTC.\n    at: i64,\n");
    printf("    /// tm_sec, tm_min, tm_hour, tm_mday, tm_mon, tm_year, tm_wday, tm_yday, tm_isdst.\n    fields: [9]c_int,\n");
    printf("    /// tm_gmtoff.\n    offset: c_long,\n    texts: []const []const u8,\n};\n\n");
    printf("pub const moments = [_]Moment{\n");
    for (i = 0; i < sizeof times / sizeof times[0]; i++) show("UTC0", times[i]);
    show(cet, 1700000000);
    show(cet, 1688212800);
    /* The second before the clocks change, and the one they change at. */
    show(cet, 1679792399);
    show(cet, 1679792400);
    show(cet, 1698541199);
    show(cet, 1698541200);
    show(cet, 0);
    show(cet, -1);
    show(est, 1700000000);
    show(est, 1688212800);
    show(est, 1678604399);
    show(est, 1678604400);
    show(est, 1699163999);
    show(est, 1699164000);
    show(aus, 1700000000);
    show(aus, 1688212800);
    show(aus, 1696089599);
    show(aus, 1696089600);
    show(ist, 1700000000);
    show(nst, 1700000000);
    show(nst, 1688212800);
    printf("};\n");
    return 0;
}
