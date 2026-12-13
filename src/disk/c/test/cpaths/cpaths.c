/* SPDX-License-Identifier: MIT */
/*
 * cpaths: a program that asks for POSIX's paths the way a ported one
 * does - by defining __posix_paths, which the SDK's start reads before
 * main (libc.library 1.2). It checks that the switch is on when main
 * begins, and that a ported program's usual paths lead somewhere. Its
 * one file is /tmp/cpaths.tmp, gone again when it ends. One line for
 * each check that fails, a summary, and the number of failed checks as
 * the return code.
 *
 *     cpaths [file]       a file named as an argument is looked for as
 *                         it was typed: "cpaths S:Startup-Sequence"
 */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "../ccheck/check.h"

int __posix_paths = 1;

int main(int argc, char **argv)
{
    char buffer[PATH_MAX];
    struct stat info;
    FILE *file;
    int fd;

    /* On already: the start did it. */
    CHECK(__libc_posix_paths(1) == 1);
    CHECK(getcwd(buffer, sizeof buffer) == buffer && buffer[0] == '/');

    file = fopen("/tmp/cpaths.tmp", "w");
    CHECK(file != NULL);
    if (file != NULL) {
        CHECK(fputs("ported\n", file) >= 0);
        CHECK(fclose(file) == 0);
    }
    CHECK(stat("/tmp/cpaths.tmp", &info) == 0 && S_ISREG(info.st_mode) && info.st_size == 7);
    CHECK(stat("/T/cpaths.tmp", &info) == 0 && info.st_size == 7);
    CHECK(realpath("/tmp/./cpaths.tmp", buffer) == buffer && buffer[0] == '/');
    CHECK(unlink("/tmp/cpaths.tmp") == 0);

    fd = open("/dev/null", O_WRONLY);
    CHECK(fd >= 3 && write(fd, "x", 1) == 1 && close(fd) == 0);
    errno = 0;
    CHECK(stat("/usr/share/cpaths", &info) == -1 && errno == ENOENT);
    CHECK(chdir("/tmp") == 0);
    CHECK(chdir("..") == 0);
    CHECK(access(".", R_OK) == 0);

    /* What a user types is dos's own, and still found - also after a
     * program made it "absolute" the way it knows. */
    CHECK(access("SYS:", F_OK) == 0);
    CHECK(getcwd(buffer, sizeof buffer - 8) == buffer);
    strcat(buffer, "/SYS:");
    CHECK(access(buffer, F_OK) == 0);
    if (argc >= 2) CHECK(access(argv[1], F_OK) == 0);
    return check_summary("cpaths");
}
