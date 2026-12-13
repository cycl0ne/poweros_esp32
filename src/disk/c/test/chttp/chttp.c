/* SPDX-License-Identifier: MIT */
/*
 * chttp: libc.library's sockets (1.3), as a C program has them. First
 * what needs nobody else: addresses as text, a datagram and a whole
 * connection over the loopback interface - listener, a connection begun
 * without waiting, accept, both directions, the end of the stream, a
 * port nobody listens on - with select() and poll() telling when. Then,
 * when a server is named, a small HTTP/1.0 client: the name resolved or
 * the address taken, connected, the request sent, the answer read with
 * select() and poll() in turn under a timeout, and checked.
 *
 *     chttp                           the loopback checks alone
 *     chttp host port path [status]   and GET path from host:port, which
 *                                     must answer with the status (200)
 *
 * In QEMU the host is 10.0.2.2: "python3 -m http.server 8089" in a
 * folder with a file, then "chttp 10.0.2.2 8089 /file". One line for
 * each check that fails, a summary, and the number of failed checks as
 * the return code.
 */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

#include "../ccheck/check.h"

/* How long any wait here may take, in seconds. */
#define PATIENCE 10

/* Whether `fd` is ready to read (or, with `writing`, to write) within
 * PATIENCE seconds, asked of select(). */
static int ready_select(int fd, int writing)
{
    struct timeval time;
    fd_set set;

    FD_ZERO(&set);
    FD_SET(fd, &set);
    time.tv_sec = PATIENCE;
    time.tv_usec = 0;
    if (select(fd + 1, writing ? NULL : &set, writing ? &set : NULL, NULL, &time) != 1) return 0;
    return FD_ISSET(fd, &set);
}

/* The same, asked of poll(). */
static int ready_poll(int fd, int writing)
{
    struct pollfd one;

    one.fd = fd;
    one.events = writing ? POLLOUT : POLLIN;
    one.revents = 0;
    if (poll(&one, 1, PATIENCE * 1000) != 1) return 0;
    return (one.revents & one.events) != 0;
}

/* Addresses and numbers as text, and what needs no peer. */
static void texts(void)
{
    struct in_addr four;
    struct in6_addr six;
    char text[INET6_ADDRSTRLEN];
    char name[256];
    struct timeval time;

    CHECK(htons(80) == 0x5000 && ntohs(0x5000) == 80);
    CHECK(htonl(0x7F000001) == 0x0100007F && ntohl(htonl(0x12345678)) == 0x12345678);
    CHECK(inet_pton(AF_INET, "10.0.2.2", &four) == 1 && four.s_addr == htonl(0x0A000202));
    CHECK(inet_pton(AF_INET, "10.0.2", &four) == 0);
    CHECK(inet_ntop(AF_INET, &four, text, sizeof text) == text);
    CHECK_TEXT(text, "10.0.2.2");
    CHECK(inet_pton(AF_INET6, "::1", &six) == 1 && six.s6_addr[15] == 1);
    CHECK(inet_ntop(AF_INET6, &six, text, sizeof text) == text);
    CHECK_TEXT(text, "::1");
    CHECK(inet_addr("127.0.0.1") == htonl(INADDR_LOOPBACK));
    CHECK(inet_addr("nothing") == INADDR_NONE);
    four.s_addr = htonl(INADDR_LOOPBACK);
    CHECK_TEXT(inet_ntoa(four), "127.0.0.1");
    CHECK(strlen(gai_strerror(EAI_NONAME)) > 0);
    CHECK(gethostname(name, sizeof name) == 0 && strlen(name) > 0);

    /* Nothing to wait for but the time. */
    time.tv_sec = 0;
    time.tv_usec = 100000;
    CHECK(select(0, NULL, NULL, NULL, &time) == 0);
    CHECK(poll(NULL, 0, 100) == 0);
}

/* A file, the console and a socket in the same sets. */
static void together(void)
{
    struct pollfd list[3];
    struct timeval time;
    fd_set readers, writers;
    int file, quiet, top, count;

    file = open("T:chttp.tmp", O_RDWR | O_CREAT | O_TRUNC, 0644);
    quiet = socket(AF_INET, SOCK_DGRAM, 0);
    CHECK(file >= 3 && quiet > file);
    top = quiet + 1;

    /* The file is ready both ways and standard output can be written;
     * the socket has nothing to read. Standard input may or may not
     * have a line. */
    FD_ZERO(&readers);
    FD_ZERO(&writers);
    FD_SET(file, &readers);
    FD_SET(quiet, &readers);
    FD_SET(STDIN_FILENO, &readers);
    FD_SET(file, &writers);
    FD_SET(STDOUT_FILENO, &writers);
    FD_SET(quiet, &writers);
    time.tv_sec = 0;
    time.tv_usec = 0;
    count = select(top, &readers, &writers, NULL, &time);
    CHECK(count >= 4 && count <= 5);
    CHECK(FD_ISSET(file, &readers) && !FD_ISSET(quiet, &readers));
    CHECK(FD_ISSET(file, &writers) && FD_ISSET(STDOUT_FILENO, &writers) && FD_ISSET(quiet, &writers));

    /* The socket alone, with nothing to read: the time passes. */
    list[0].fd = quiet;
    list[0].events = POLLIN;
    list[1].fd = -1;
    list[1].events = POLLIN;
    list[2].fd = 900;
    list[2].events = POLLIN;
    CHECK(poll(list, 2, 200) == 0 && list[0].revents == 0 && list[1].revents == 0);
    CHECK(poll(list, 3, 0) == 1 && list[2].revents == POLLNVAL);
    /* With the console in the list the wait is in turns, and still
     * ends: nobody types within a fifth of a second, or somebody did. */
    list[1].fd = STDIN_FILENO;
    count = poll(list, 2, 200);
    CHECK(count == 0 || (count == 1 && list[1].revents == POLLIN));

    CHECK(close(quiet) == 0);
    CHECK(close(file) == 0);
    CHECK(unlink("T:chttp.tmp") == 0);
}

/* A datagram to this machine and its answer. */
static void datagrams(void)
{
    struct sockaddr_in here, from;
    socklen_t length;
    char buffer[32];
    int server, client;

    server = socket(AF_INET, SOCK_DGRAM, 0);
    client = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    CHECK(server >= 3 && client >= 3);
    memset(&here, 0, sizeof here);
    here.sin_family = AF_INET;
    here.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    CHECK(bind(server, (struct sockaddr *)&here, sizeof here) == 0);
    length = sizeof here;
    CHECK(getsockname(server, (struct sockaddr *)&here, &length) == 0 && here.sin_port != 0);

    CHECK(sendto(client, "ping", 4, 0, (struct sockaddr *)&here, sizeof here) == 4);
    CHECK(ready_select(server, 0));
    length = sizeof from;
    CHECK(recvfrom(server, buffer, sizeof buffer, 0, (struct sockaddr *)&from, &length) == 4);
    CHECK(memcmp(buffer, "ping", 4) == 0 && from.sin_family == AF_INET);
    CHECK(sendto(server, "pong", 4, 0, (struct sockaddr *)&from, length) == 4);
    CHECK(ready_poll(client, 0));
    CHECK(recv(client, buffer, sizeof buffer, 0) == 4 && memcmp(buffer, "pong", 4) == 0);
    errno = 0;
    CHECK(recv(client, buffer, sizeof buffer, MSG_DONTWAIT) == -1 && errno == EAGAIN);
    CHECK(close(client) == 0);
    CHECK(close(server) == 0);
}

/* A connection from this program to itself: one side begun without
 * waiting, the other accepted, bytes both ways by the socket calls and
 * by read() and write(), and the end of the stream. */
static void connection(void)
{
    struct sockaddr_in here, peer;
    struct stat info;
    socklen_t length;
    char buffer[64];
    int listener, client, server, twin, value, flags;

    listener = socket(AF_INET, SOCK_STREAM, 0);
    CHECK(listener >= 3);
    value = 1;
    CHECK(setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &value, sizeof value) == 0);
    memset(&here, 0, sizeof here);
    here.sin_family = AF_INET;
    here.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    CHECK(bind(listener, (struct sockaddr *)&here, sizeof here) == 0);
    CHECK(listen(listener, 2) == 0);
    length = sizeof here;
    CHECK(getsockname(listener, (struct sockaddr *)&here, &length) == 0 && here.sin_port != 0);

    /* Nobody has come yet: a listener told not to wait says so. */
    flags = fcntl(listener, F_GETFL);
    CHECK(fcntl(listener, F_SETFL, flags | O_NONBLOCK) == 0);
    errno = 0;
    CHECK(accept(listener, NULL, NULL) == -1 && errno == EAGAIN);
    CHECK(fcntl(listener, F_SETFL, flags) == 0);

    /* Begun without waiting: at once, or on its way. */
    client = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK, 0);
    CHECK(client >= 3 && (fcntl(client, F_GETFL) & O_NONBLOCK) != 0);
    errno = 0;
    value = connect(client, (struct sockaddr *)&here, sizeof here);
    CHECK(value == 0 || errno == EINPROGRESS);

    CHECK(ready_select(listener, 0));
    length = sizeof peer;
    server = accept(listener, (struct sockaddr *)&peer, &length);
    CHECK(server >= 3 && peer.sin_family == AF_INET && peer.sin_addr.s_addr == htonl(INADDR_LOOPBACK));
    CHECK(ready_poll(client, 1));
    value = -1;
    length = sizeof value;
    CHECK(getsockopt(client, SOL_SOCKET, SO_ERROR, &value, &length) == 0 && value == 0);
    value = 0;
    CHECK(ioctl(client, FIONBIO, &value) == 0 && (fcntl(client, F_GETFL) & O_NONBLOCK) == 0);
    length = sizeof peer;
    CHECK(getpeername(client, (struct sockaddr *)&peer, &length) == 0 && peer.sin_port == here.sin_port);
    value = 1;
    CHECK(setsockopt(client, IPPROTO_TCP, TCP_NODELAY, &value, sizeof value) == 0);
    CHECK(fstat(client, &info) == 0 && S_ISSOCK(info.st_mode));
    CHECK(!isatty(client));

    /* Both ways, by either pair of calls. */
    CHECK(send(client, "question", 8, 0) == 8);
    CHECK(ready_poll(server, 0));
    value = 0;
    CHECK(ioctl(server, FIONREAD, &value) == 0 && value == 8);
    CHECK(recv(server, buffer, sizeof buffer, MSG_PEEK) == 8);
    CHECK(read(server, buffer, sizeof buffer) == 8 && memcmp(buffer, "question", 8) == 0);
    CHECK(write(server, "answer", 6) == 6);
    CHECK(ready_select(client, 0));
    CHECK(recv(client, buffer, sizeof buffer, 0) == 6 && memcmp(buffer, "answer", 6) == 0);

    /* A second number for the connection outlives the first. */
    twin = dup(server);
    CHECK(twin >= 3 && close(server) == 0);
    CHECK(send(client, "again", 5, 0) == 5);
    CHECK(ready_select(twin, 0));
    CHECK(read(twin, buffer, sizeof buffer) == 5 && memcmp(buffer, "again", 5) == 0);

    /* The end of the stream is 0 bytes, and readable. */
    CHECK(shutdown(client, SHUT_WR) == 0);
    CHECK(ready_poll(twin, 0));
    CHECK(read(twin, buffer, sizeof buffer) == 0);
    CHECK(write(twin, "bye", 3) == 3);
    CHECK(ready_select(client, 0));
    CHECK(read(client, buffer, sizeof buffer) == 3 && memcmp(buffer, "bye", 3) == 0);
    CHECK(close(twin) == 0);
    CHECK(ready_poll(client, 0));
    CHECK(read(client, buffer, sizeof buffer) == 0);
    CHECK(close(client) == 0);
    CHECK(close(listener) == 0);

    /* Nobody listens there any more. */
    client = socket(AF_INET, SOCK_STREAM, 0);
    errno = 0;
    CHECK(connect(client, (struct sockaddr *)&here, sizeof here) == -1 && errno == ECONNREFUSED);
    CHECK(close(client) == 0);
    errno = 0;
    CHECK(send(client, "x", 1, 0) == -1 && errno == EBADF);
}

/* Names for this machine, which nobody outside is asked for. */
static void names(void)
{
    struct addrinfo hints, *list = NULL;
    struct hostent *entry;
    char host[NI_MAXHOST], service[NI_MAXSERV];
    int result;

    memset(&hints, 0, sizeof hints);
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_STREAM;
    result = getaddrinfo("localhost", "80", &hints, &list);
    CHECK(result == 0 && list != NULL);
    if (result == 0 && list != NULL) {
        struct sockaddr_in *found = (struct sockaddr_in *)list->ai_addr;

        CHECK(list->ai_family == AF_INET && list->ai_addrlen == sizeof *found);
        CHECK(found->sin_port == htons(80) && found->sin_addr.s_addr == htonl(INADDR_LOOPBACK));
        CHECK(getnameinfo(list->ai_addr, list->ai_addrlen, host, sizeof host, service, sizeof service,
                          NI_NUMERICHOST | NI_NUMERICSERV) == 0);
        CHECK_TEXT(host, "127.0.0.1");
        CHECK_TEXT(service, "80");
        freeaddrinfo(list);
    }
    hints.ai_flags = AI_NUMERICHOST;
    CHECK(getaddrinfo("not.an.address", "80", &hints, &list) == EAI_NONAME);
    entry = gethostbyname("localhost");
    CHECK(entry != NULL && entry->h_length == 4 && memcmp(entry->h_addr, "\177\0\0\1", 4) == 0);
    /* The program's own, and set only by a lookup that found nothing. */
    CHECK(h_errno == 0);
}

/* GET `path` from the server: the answer's status, or -1. What came is
 * in `answer`, ended by a NUL; `*size` says how much. */
static int get(const char *host, const char *port, const char *path, char *answer, size_t room, size_t *size)
{
    struct addrinfo hints, *list = NULL, *one;
    char request[512], text[INET6_ADDRSTRLEN];
    int fd = -1, result, length, sent, turn = 0;

    *size = 0;
    answer[0] = 0;
    memset(&hints, 0, sizeof hints);
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    result = getaddrinfo(host, port, &hints, &list);
    CHECK(result == 0);
    if (result != 0) {
        printf("chttp: %s: %s\n", host, gai_strerror(result));
        return -1;
    }
    for (one = list; one != NULL; one = one->ai_next) {
        fd = socket(one->ai_family, one->ai_socktype, one->ai_protocol);
        if (fd < 0) continue;
        if (connect(fd, one->ai_addr, one->ai_addrlen) == 0) {
            if (getnameinfo(one->ai_addr, one->ai_addrlen, text, sizeof text, NULL, 0, NI_NUMERICHOST) == 0)
                printf("chttp: connected to %s, port %s\n", text, port);
            break;
        }
        printf("chttp: connect: %s\n", strerror(errno));
        close(fd);
        fd = -1;
    }
    freeaddrinfo(list);
    CHECK(fd >= 0);
    if (fd < 0) return -1;

    length = snprintf(request, sizeof request, "GET %s HTTP/1.0\r\nHost: %s\r\nUser-Agent: chttp\r\n\r\n", path, host);
    CHECK(ready_select(fd, 1));
    for (sent = 0; sent < length;) {
        ssize_t took = write(fd, request + sent, (size_t)(length - sent));

        if (took <= 0) break;
        sent += (int)took;
    }
    CHECK(sent == length);

    /* The answer, to the end of the stream: select() and poll() in
     * turn say when there is something, recv() and read() take it. */
    for (;;) {
        ssize_t got;

        turn++;
        if (!(turn % 2 != 0 ? ready_select(fd, 0) : ready_poll(fd, 0))) {
            puts("chttp: the server did not answer in time");
            check_failed++;
            break;
        }
        if (*size + 1 >= room) break;
        got = turn % 2 != 0 ? recv(fd, answer + *size, room - 1 - *size, 0) : read(fd, answer + *size, room - 1 - *size);
        if (got < 0) {
            printf("chttp: read: %s\n", strerror(errno));
            check_failed++;
            break;
        }
        if (got == 0) break;
        *size += (size_t)got;
    }
    answer[*size] = 0;
    CHECK(close(fd) == 0);
    if (strncmp(answer, "HTTP/1.", 7) != 0 || *size < 12) return -1;
    return (int)strtol(answer + 9, NULL, 10);
}

/* The request the program was asked to make, and one for a file that
 * is not there. */
static void requests(const char *host, const char *port, const char *path, int wanted)
{
    static char answer[16384];
    const char *body, *header;
    size_t size;
    int status;

    status = get(host, port, path, answer, sizeof answer, &size);
    printf("chttp: %s answered %d, %lu bytes\n", path, status, (unsigned long)size);
    CHECK(status == wanted);
    body = strstr(answer, "\r\n\r\n");
    CHECK(body != NULL);
    if (body != NULL) {
        body += 4;
        /* What the server said it would send is what came. */
        header = strstr(answer, "Content-Length: ");
        if (header == NULL) header = strstr(answer, "Content-length: ");
        if (header != NULL && header < body) {
            CHECK((size_t)strtol(header + 16, NULL, 10) == size - (size_t)(body - answer));
        }
        if (wanted == 200 && strstr(path, "chttp") != NULL) CHECK(strstr(body, "chttp: served") != NULL);
    }

    status = get(host, port, "/chttp-no-such-file", answer, sizeof answer, &size);
    CHECK(status == 404);
}

int main(int argc, char **argv)
{
    texts();
    together();
    datagrams();
    connection();
    names();
    if (argc >= 4) {
        requests(argv[1], argv[2], argv[3], argc >= 5 ? atoi(argv[4]) : 200);
    } else {
        puts("chttp: no server named, the request was left out");
    }
    return check_summary("chttp");
}
