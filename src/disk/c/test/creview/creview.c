/* SPDX-License-Identifier: MIT */
/*
 * creview: what a review of libc.library 1.1 to 1.3 found, on a
 * machine - one group of checks for each defect, written against the
 * answers the library is to give. The host tests of the same name
 * (src/disk/libs/libc/tests/review.zig) watch dos for the calls that
 * went wrong; here it is the answers, and that the program lives.
 * One line for each check that fails, a summary, and the number of
 * failed checks as the return code.
 *
 *     creview             the checks
 *     creview close       ends with stdout and stderr on one file that
 *                         freopen opened: the library's close has to
 *                         close it once. It says nothing: both streams
 *                         are in the file.
 *     creview closed      what "creview close" left in the file
 */
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

#include "../ccheck/check.h"

#define NAME    "T:creview.tmp"
#define SHARED  "T:creview.both"

/* A null buffer is no bytes: none read or written is fine, and bytes of
 * it are refused - of a file and of a socket. */
static void null_buffers(void)
{
    char byte;
    int fd = open(NAME, O_RDWR | O_CREAT | O_TRUNC, 0644);

    CHECK(fd >= 0);
    CHECK(write(fd, "abc", 3) == 3);
    CHECK(write(fd, NULL, 0) == 0);
    CHECK(pwrite(fd, NULL, 0, 0) == 0);
    CHECK(lseek(fd, 0, SEEK_SET) == 0);
    CHECK(read(fd, NULL, 0) == 0);
    CHECK(pread(fd, NULL, 0, 0) == 0);
    errno = 0;
    CHECK(read(fd, NULL, 1) == -1 && errno == EFAULT);
    errno = 0;
    CHECK(pread(fd, NULL, 1, 0) == -1 && errno == EFAULT);
    errno = 0;
    CHECK(write(fd, NULL, 1) == -1 && errno == EFAULT);
    errno = 0;
    CHECK(pwrite(fd, NULL, 1, 0) == -1 && errno == EFAULT);
    /* The file is as it was, and the descriptor where it was. */
    CHECK(read(fd, &byte, 1) == 1 && byte == 'a');
    CHECK(lseek(fd, 0, SEEK_END) == 3);
    CHECK(close(fd) == 0);
}

static void null_buffers_of_sockets(void)
{
    struct sockaddr_in here;
    char buffer[16];
    int server = socket(AF_INET, SOCK_DGRAM, 0);
    int client = socket(AF_INET, SOCK_DGRAM, 0);

    /* A machine without a network has no sockets, and nothing to see. */
    if (server < 0 || client < 0) {
        if (server >= 0) close(server);
        if (client >= 0) close(client);
        return;
    }
    memset(&here, 0, sizeof here);
    here.sin_family = AF_INET;
    here.sin_port = htons(7311);
    here.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    CHECK(bind(server, (struct sockaddr *)&here, sizeof here) == 0);
    errno = 0;
    CHECK(sendto(client, NULL, 5, 0, (struct sockaddr *)&here, sizeof here) == -1 && errno == EFAULT);
    CHECK(connect(client, (struct sockaddr *)&here, sizeof here) == 0);
    errno = 0;
    CHECK(send(client, NULL, 5, 0) == -1 && errno == EFAULT);
    errno = 0;
    CHECK(write(client, NULL, 5) == -1 && errno == EFAULT);
    errno = 0;
    CHECK(read(server, NULL, 5) == -1 && errno == EFAULT);
    /* Nothing went out. */
    errno = 0;
    CHECK(recv(server, buffer, sizeof buffer, MSG_DONTWAIT) == -1 && errno == EAGAIN);
    /* No bytes of no buffer is an empty datagram. */
    CHECK(send(client, NULL, 0, 0) == 0);
    CHECK(recv(server, buffer, sizeof buffer, 0) == 0);
    CHECK(close(client) == 0);
    CHECK(close(server) == 0);

    /* A struct by value through the table: in_addr goes as its number
     * (sdk/libc/variadic.c), div's answer comes back whole. */
    {
        struct in_addr four;

        four.s_addr = htonl(0xC0A80102);
        CHECK_TEXT(inet_ntoa(four), "192.168.1.2");
    }
}

static void structs_by_value(void)
{
    div_t small = div(-7, 2);
    ldiv_t large = ldiv((1L << 40) + 5, 1L << 20);

    CHECK(small.quot == -3 && small.rem == -1);
    CHECK(large.quot == 1L << 20 && large.rem == 5);
    small = div(2147483647, 65536);
    CHECK(small.quot == 32767 && small.rem == 65535);
    large = ldiv(-9223372036854775807L, 10);
    CHECK(large.quot == -922337203685477580L && large.rem == -7);
}

/* A stream closes its handle: every number and every stream that
 * borrowed the handle is closed with it. */
static void borrowed_handles(void)
{
    struct stat info;
    FILE *file, *other;
    DIR *dir;
    int fd, second;

    /* A stream fdopen made on a stream's own descriptor. */
    file = fopen(NAME, "r+");
    CHECK(file != NULL);
    if (file == NULL) return;
    fd = fileno(file);
    second = dup(fd);
    CHECK(fd >= 3 && second > fd);
    other = fdopen(second, "r+");
    CHECK(other != NULL);
    CHECK(fclose(file) == 0);
    errno = 0;
    CHECK(write(fd, "x", 1) == -1 && errno == EBADF);
    errno = 0;
    CHECK(write(second, "x", 1) == -1 && errno == EBADF);
    if (other != NULL) {
        errno = 0;
        CHECK((fputs("late", other) == EOF || fflush(other) == EOF) && errno == EBADF);
        fclose(other);
    }

    /* A second number of a DIR's descriptor. */
    dir = opendir("T:");
    CHECK(dir != NULL);
    if (dir == NULL) return;
    fd = dirfd(dir);
    second = fcntl(fd, F_DUPFD, 10);
    CHECK(fd >= 3 && second >= 10);
    CHECK(fstat(second, &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(closedir(dir) == 0);
    errno = 0;
    CHECK(fstat(fd, &info) == -1 && errno == EBADF);
    errno = 0;
    CHECK(fstat(second, &info) == -1 && errno == EBADF);
    errno = 0;
    CHECK(fchdir(second) == -1 && errno == EBADF);

    /* A second number of a standard stream's file, which freopen put
     * there: stderr, which the checks do not write to. */
    CHECK(freopen(NAME, "w", stderr) == stderr);
    second = fcntl(2, F_DUPFD, 10);
    CHECK(second >= 10);
    CHECK(write(second, "by the second\n", 14) == 14);
    CHECK(fclose(stderr) == 0);
    errno = 0;
    CHECK(write(second, "x", 1) == -1 && errno == EBADF);
    errno = 0;
    CHECK(write(2, "x", 1) == -1 && errno == EBADF);
    CHECK(stat(NAME, &info) == 0 && info.st_size == 14);
    CHECK(unlink(NAME) == 0);
}

/* Both standard streams on one file of freopen's, and the end. */
static int close_shared(void)
{
    if (freopen(SHARED, "w", stdout) == NULL) return 20;
    if (dup2(1, 2) != 2) return 21;
    if (fputs("out ", stdout) < 0 || fflush(stdout) != 0) return 22;
    if (fputs("err ", stderr) < 0) return 23;
    if (setvbuf(stderr, NULL, _IOFBF, 256) != 0) return 24;
    if (fputs("more", stderr) < 0) return 25;
    return 0;
}

static void closed_shared(void)
{
    char text[32];
    FILE *file = fopen(SHARED, "r");
    size_t length;

    CHECK(file != NULL);
    if (file == NULL) return;
    length = fread(text, 1, sizeof text - 1, file);
    text[length] = 0;
    CHECK_TEXT(text, "out err more");
    CHECK(fclose(file) == 0);
    CHECK(unlink(SHARED) == 0);
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "close") == 0) return close_shared();
    if (argc > 1 && strcmp(argv[1], "closed") == 0) {
        closed_shared();
        return check_summary("creview");
    }
    null_buffers();
    null_buffers_of_sockets();
    structs_by_value();
    borrowed_handles();
    return check_summary("creview");
}
