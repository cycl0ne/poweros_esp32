/* SPDX-License-Identifier: MIT */
/*
 * cposix: POSIX's files as a C program sees them (libc.library 1.2) -
 * descriptors opened, read, written, moved and doubled, the standard
 * three beside their streams, fileno and fdopen, stat and what changes
 * it, directories made, listed and deleted, links, record locks, the
 * current directory, and POSIX's paths switched on and off again.
 *
 * It does its work twice, in T: (the RAM disk) and in Work: (the disk's
 * file system), since the two handlers do not answer everything alike:
 * the RAM disk has no links. Its files are cposix.a, cposix.b and
 * cposix.d there, gone again when it ends. One line for each check that
 * fails, a summary, and the number of failed checks as the return code.
 *
 *     cposix              both places
 *     cposix <place>      one place of the caller's: "RAM:", "Work:dir/"
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>
#include <utime.h>

#include "../ccheck/check.h"

/* The names the checks work on, in the place they are run for. */
static char file_a[160];
static char file_b[160];
static char directory[160];
static char inside[200];

static void names_in(const char *place)
{
    snprintf(file_a, sizeof file_a, "%scposix.a", place);
    snprintf(file_b, sizeof file_b, "%scposix.b", place);
    snprintf(directory, sizeof directory, "%scposix.d", place);
    snprintf(inside, sizeof inside, "%scposix.d/inside", place);
}

/* A file made anew with `text` in it. */
static int put(const char *path, const char *text)
{
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    size_t length = strlen(text);
    int written;

    if (fd < 0) return 0;
    written = write(fd, text, length) == (ssize_t)length;
    return close(fd) == 0 && written;
}

/* What a file holds, as a string; at most `size` - 1 bytes of it. */
static const char *get(const char *path, char *buffer, size_t size)
{
    int fd = open(path, O_RDONLY);
    ssize_t length = 0;

    if (fd >= 0) {
        length = read(fd, buffer, size - 1);
        close(fd);
    }
    buffer[length > 0 ? length : 0] = 0;
    return buffer;
}

static int ends_with(const char *text, const char *end)
{
    size_t length = strlen(text), tail = strlen(end);

    return length >= tail && strcmp(text + length - tail, end) == 0;
}

static void descriptors(void)
{
    char buffer[64];
    struct stat info;
    int fd, other;

    unlink(file_a);
    errno = 0;
    CHECK(open(file_a, O_RDONLY) == -1 && errno == ENOENT);
    fd = open(file_a, O_WRONLY | O_CREAT | O_EXCL, 0644);
    CHECK(fd >= 3);
    if (fd < 0) return;
    CHECK(write(fd, "hello", 5) == 5);
    errno = 0;
    CHECK(read(fd, buffer, 1) == -1 && errno == EBADF);
    /* The file is shared: a second descriptor reads what the first wrote. */
    other = open(file_a, O_RDONLY);
    CHECK(other == fd + 1);
    CHECK(read(other, buffer, sizeof buffer) == 5 && memcmp(buffer, "hello", 5) == 0);
    CHECK(read(other, buffer, sizeof buffer) == 0);
    errno = 0;
    CHECK(write(other, "x", 1) == -1 && errno == EBADF);
    CHECK(close(other) == 0);
    CHECK(close(fd) == 0);
    errno = 0;
    CHECK(close(fd) == -1 && errno == EBADF);
    errno = 0;
    CHECK(open(file_a, O_RDWR | O_CREAT | O_EXCL, 0644) == -1 && errno == EEXIST);

    /* O_APPEND writes at the end, wherever the descriptor stands. */
    fd = open(file_a, O_RDWR | O_APPEND);
    CHECK(fd >= 3);
    CHECK(lseek(fd, 0, SEEK_SET) == 0);
    CHECK(write(fd, ", world", 7) == 7);
    CHECK(lseek(fd, 0, SEEK_CUR) == 12);
    CHECK(fcntl(fd, F_GETFL) == (O_RDWR | O_APPEND));
    CHECK(fcntl(fd, F_SETFL, 0) == 0);
    CHECK(fcntl(fd, F_GETFL) == O_RDWR);
    CHECK(lseek(fd, -5, SEEK_END) == 7);
    CHECK(read(fd, buffer, 16) == 5 && memcmp(buffer, "world", 5) == 0);
    errno = 0;
    CHECK(lseek(fd, -1, SEEK_SET) == -1 && errno == EINVAL);

    /* Past the end: nothing to read, and a write fills the gap. */
    CHECK(lseek(fd, 4, SEEK_END) == 16);
    CHECK(read(fd, buffer, 4) == 0);
    CHECK(fstat(fd, &info) == 0 && info.st_size == 12);
    CHECK(write(fd, "!", 1) == 1);
    CHECK(fstat(fd, &info) == 0 && info.st_size == 17);
    CHECK(pread(fd, buffer, 6, 11) == 6 && memcmp(buffer, "d\0\0\0\0!", 6) == 0);
    CHECK(pwrite(fd, "HE", 2, 0) == 2);
    CHECK(lseek(fd, 0, SEEK_CUR) == 17);
    CHECK(ftruncate(fd, 5) == 0);
    CHECK(fsync(fd) == 0);
    CHECK(fdatasync(fd) == 0);
    CHECK(close(fd) == 0);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "HEllo");
    CHECK(truncate(file_a, 2) == 0);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "HE");
    CHECK(truncate(file_a, 4) == 0);
    CHECK(stat(file_a, &info) == 0 && info.st_size == 4);

    fd = creat(file_a, 0644);
    CHECK(fd >= 3);
    CHECK(write(fd, "new", 3) == 3);
    CHECK(close(fd) == 0);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "new");
    fd = open(file_a, O_WRONLY | O_TRUNC);
    CHECK(close(fd) == 0);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "");
}

static void doubles(void)
{
    char buffer[16];
    int fd, twin;

    CHECK(put(file_a, "abcdefgh"));
    fd = open(file_a, O_RDWR);
    CHECK(fd >= 3);
    twin = dup(fd);
    CHECK(twin == fd + 1);
    /* One place in the file for both. */
    CHECK(read(fd, buffer, 2) == 2);
    CHECK(read(twin, buffer, 2) == 2 && memcmp(buffer, "cd", 2) == 0);
    CHECK(dup2(fd, 40) == 40);
    CHECK(dup2(fd, fd) == fd);
    CHECK(fcntl(fd, F_DUPFD, 20) == 20);
    CHECK(fcntl(20, F_GETFD) == 0);
    CHECK(fcntl(20, F_SETFD, FD_CLOEXEC) == 0 && fcntl(20, F_GETFD) == FD_CLOEXEC);
    CHECK(fcntl(fd, F_GETFD) == 0);
    CHECK(fcntl(fd, F_DUPFD_CLOEXEC, 20) == 21 && fcntl(21, F_GETFD) == FD_CLOEXEC);
    CHECK(close(fd) == 0 && close(twin) == 0 && close(20) == 0 && close(21) == 0);
    /* The file is open until its last number is closed. */
    CHECK(read(40, buffer, 2) == 2 && memcmp(buffer, "ef", 2) == 0);
    CHECK(close(40) == 0);
    errno = 0;
    CHECK(dup(40) == -1 && errno == EBADF);
    errno = 0;
    CHECK(fcntl(40, F_GETFL) == -1 && errno == EBADF);
}

static void standard(void)
{
    char buffer[64];
    struct stat info;
    int console, kept, fd, put_there, flushed, back;

    CHECK(fileno(stdin) == STDIN_FILENO);
    CHECK(fileno(stdout) == STDOUT_FILENO);
    CHECK(fileno(stderr) == STDERR_FILENO);
    errno = 0;
    console = isatty(STDOUT_FILENO);
    CHECK(console == 1 || errno == ENOTTY);
    CHECK(fstat(STDOUT_FILENO, &info) == 0);
    if (console) CHECK(S_ISCHR(info.st_mode));
    errno = 0;
    CHECK(isatty(77) == 0 && errno == EBADF);

    /* What the stream holds goes out before its descriptor writes. */
    fputs("cposix: a stream, ", stdout);
    CHECK(write(STDOUT_FILENO, "then its descriptor\n", 20) == 20);

    /* printf sent to a file and back. Nothing is checked while it is
     * there: a failed check would say so into the file. */
    kept = dup(STDOUT_FILENO);
    fd = open(file_a, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    put_there = dup2(fd, STDOUT_FILENO);
    close(fd);
    printf("into %s\n", "the file");
    flushed = fflush(stdout);
    fputs("held", stdout);
    back = dup2(kept, STDOUT_FILENO);
    close(kept);
    CHECK(kept >= 3 && fd >= 3);
    CHECK(put_there == STDOUT_FILENO && flushed == 0 && back == STDOUT_FILENO);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "into the file\nheld");
    CHECK(isatty(STDOUT_FILENO) == console);
    CHECK(fileno(stdout) == STDOUT_FILENO);
}

static void streams(void)
{
    char buffer[64];
    struct stat info;
    FILE *file;
    int fd;

    /* A stream of fopen's: a descriptor at the first asking. */
    file = fopen(file_a, "w+");
    CHECK(file != NULL);
    if (file == NULL) return;
    fd = fileno(file);
    CHECK(fd >= 3 && fileno(file) == fd);
    CHECK(fputs("buffered", file) >= 0);
    CHECK(fstat(fd, &info) == 0 && info.st_size == 8);
    CHECK(write(fd, "!", 1) == 1);
    CHECK(ftell(file) == 9);
    CHECK(fclose(file) == 0);
    errno = 0;
    CHECK(close(fd) == -1 && errno == EBADF);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "buffered!");

    /* A stream on a descriptor: fclose closes both. */
    fd = open(file_a, O_RDWR);
    file = fdopen(fd, "r+");
    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fileno(file) == fd);
    CHECK(fgets(buffer, sizeof buffer, file) != NULL);
    CHECK_TEXT(buffer, "buffered!");
    CHECK(fseek(file, 0, SEEK_END) == 0);
    CHECK(fputs(" more", file) >= 0);
    CHECK(fclose(file) == 0);
    errno = 0;
    CHECK(close(fd) == -1 && errno == EBADF);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "buffered! more");
    errno = 0;
    CHECK(fdopen(99, "r") == NULL && errno == EBADF);
    fd = open(file_a, O_RDONLY);
    errno = 0;
    CHECK(fdopen(fd, "w") == NULL && errno == EINVAL);
    CHECK(close(fd) == 0);
}

static void names(void)
{
    char buffer[32];
    struct stat info, other;
    struct utimbuf times;
    struct timeval pair[2];
    mode_t mask;
    int fd;

    /* A file made with 0644 has no x; one dos made has all it gives. */
    unlink(file_a);
    CHECK(put(file_a, "twelve bytes"));
    CHECK(stat(file_a, &info) == 0);
    CHECK(S_ISREG(info.st_mode) && info.st_size == 12 && info.st_nlink == 1);
    CHECK((info.st_mode & 0777) == 0644);
    CHECK(chmod(file_a, 0755) == 0);
    CHECK(stat(file_a, &info) == 0 && (info.st_mode & 0777) == 0755);
    CHECK(info.st_mtime == info.st_atime && info.st_mtime == info.st_ctime);
    CHECK(info.st_ino != 0 && info.st_dev != 0);
    CHECK(lstat(file_a, &other) == 0 && other.st_ino == info.st_ino && other.st_dev == info.st_dev);
    CHECK(put(file_b, "b"));
    CHECK(stat(file_b, &other) == 0 && other.st_ino != info.st_ino && other.st_dev == info.st_dev);
    fd = open(file_a, O_RDONLY);
    CHECK(fstat(fd, &other) == 0 && other.st_ino == info.st_ino && other.st_dev == info.st_dev);
    CHECK(other.st_size == 12 && other.st_mode == info.st_mode);
    CHECK(close(fd) == 0);
    errno = 0;
    CHECK(stat("T:cposix.none", &other) == -1 && errno == ENOENT);

    CHECK(access(file_a, F_OK) == 0 && access(file_a, R_OK | W_OK) == 0);
    CHECK(chmod(file_a, 0444) == 0);
    CHECK(stat(file_a, &info) == 0 && (info.st_mode & 0777) == 0444);
    errno = 0;
    CHECK(access(file_a, W_OK) == -1 && errno == EACCES);
    CHECK(access(file_a, R_OK) == 0);
    /* A file protected from writing is not opened to be written. */
    errno = 0;
    CHECK(open(file_a, O_WRONLY) == -1 && errno == EACCES);
    errno = 0;
    CHECK(open(file_a, O_RDWR | O_CREAT, 0644) == -1 && errno == EACCES);
    CHECK_TEXT(get(file_a, buffer, sizeof buffer), "twelve bytes");
    errno = 0;
    CHECK(unlink(file_a) == -1 && errno == EACCES);
    fd = open(file_a, O_RDONLY);
    CHECK(fchmod(fd, 0644) == 0);
    CHECK(close(fd) == 0);
    CHECK(stat(file_a, &info) == 0 && (info.st_mode & 0777) == 0644);

    /* The owner is two numbers the file system keeps, and no more. */
    CHECK(chown(file_a, 3, 4) == 0);
    CHECK(stat(file_a, &info) == 0 && info.st_uid == 3 && info.st_gid == 4);
    fd = open(file_a, O_RDONLY);
    CHECK(fchown(fd, (uid_t)-1, 0) == 0);
    CHECK(fstat(fd, &info) == 0 && info.st_uid == 3 && info.st_gid == 0);
    CHECK(close(fd) == 0);
    CHECK(lchown(file_a, 0, 0) == 0);
    CHECK(fchown(STDOUT_FILENO, getuid(), getgid()) == 0);

    /* The one date dos keeps. */
    times.actime = 0;
    times.modtime = 1000000000;
    CHECK(utime(file_a, &times) == 0);
    CHECK(stat(file_a, &info) == 0 && info.st_mtime == 1000000000);
    pair[0].tv_sec = 0;
    pair[0].tv_usec = 0;
    pair[1].tv_sec = 1000000060;
    pair[1].tv_usec = 0;
    CHECK(utimes(file_a, pair) == 0);
    CHECK(stat(file_a, &info) == 0 && info.st_mtime == 1000000060 && info.st_atime == 1000000060);
    CHECK(utime(file_a, NULL) == 0);
    CHECK(stat(file_a, &info) == 0 && info.st_mtime != 1000000060);

    /* umask takes bits out of what open makes. */
    mask = umask(0277);
    CHECK(mask == 022);
    unlink(file_b);
    fd = open(file_b, O_WRONLY | O_CREAT, 0666);
    CHECK(fstat(fd, &info) == 0 && (info.st_mode & 0777) == 0444);
    CHECK(close(fd) == 0);
    CHECK(umask(mask) == 0277);
    CHECK(chmod(file_b, 0644) == 0);
    CHECK(unlink(file_b) == 0);

    /* Directories, and a file deleted while it is open. */
    CHECK(mkdir(directory, 0755) == 0);
    errno = 0;
    CHECK(mkdir(directory, 0755) == -1 && errno == EEXIST);
    CHECK(stat(directory, &info) == 0 && S_ISDIR(info.st_mode) && (info.st_mode & 0777) == 0755);
    CHECK(rename(file_a, inside) == 0);
    errno = 0;
    CHECK(rmdir(directory) == -1 && errno == ENOTEMPTY);
    errno = 0;
    CHECK(unlink(directory) == -1 && errno == EISDIR);
    errno = 0;
    CHECK(rmdir(inside) == -1 && errno == ENOTDIR);
    fd = open(inside, O_RDWR);
    CHECK(fd >= 3);
    CHECK(unlink(inside) == 0);
    CHECK(write(fd, "still", 5) == 5);
    CHECK(pread(fd, buffer, 5, 0) == 5 && memcmp(buffer, "still", 5) == 0);
    CHECK(close(fd) == 0);
    errno = 0;
    CHECK(stat(inside, &info) == -1 && errno == ENOENT);
    CHECK(rmdir(directory) == 0);
    errno = 0;
    CHECK(rmdir(directory) == -1 && errno == ENOENT);
}

static void temporary(const char *place)
{
    char name[160], buffer[8];
    int fd;

    snprintf(name, sizeof name, "%scposix-XXXXXX", place);
    fd = mkstemp(name);
    CHECK(fd >= 3);
    if (fd < 0) return;
    CHECK(strstr(name, "XXXXXX") == NULL);
    CHECK(access(name, F_OK) == 0);
    /* The idiom: made, opened, unlinked, used, gone with its close. */
    CHECK(unlink(name) == 0);
    CHECK(write(fd, "t", 1) == 1);
    CHECK(lseek(fd, 0, SEEK_SET) == 0);
    CHECK(read(fd, buffer, 4) == 1 && buffer[0] == 't');
    CHECK(close(fd) == 0);
    errno = 0;
    CHECK(access(name, F_OK) == -1 && errno == ENOENT);
    strcpy(name, "T:cposix-XXXXX");
    errno = 0;
    CHECK(mkstemp(name) == -1 && errno == EINVAL);
}

static void directories(void)
{
    char path[240];
    struct stat info;
    struct dirent *entry;
    DIR *dir;
    int files = 0, dirs = 0, others = 0, fd;

    CHECK(mkdir(directory, 0755) == 0);
    snprintf(path, sizeof path, "%s/one", directory);
    CHECK(put(path, "1"));
    snprintf(path, sizeof path, "%s/two", directory);
    CHECK(put(path, "22"));
    snprintf(path, sizeof path, "%s/sub", directory);
    CHECK(mkdir(path, 0755) == 0);

    errno = 0;
    CHECK(opendir("T:cposix.none") == NULL && errno == ENOENT);
    dir = opendir(directory);
    CHECK(dir != NULL);
    if (dir == NULL) return;
    errno = 0;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, "one") == 0 || strcmp(entry->d_name, "two") == 0) {
            files += entry->d_type == DT_REG;
            /* Deleting what was just named is allowed. */
            snprintf(path, sizeof path, "%s/%s", directory, entry->d_name);
            CHECK(unlink(path) == 0);
        } else if (strcmp(entry->d_name, "sub") == 0) {
            dirs += entry->d_type == DT_DIR;
        } else {
            others++;
        }
    }
    CHECK(errno == 0);
    CHECK(files == 2 && dirs == 1 && others == 0);
    rewinddir(dir);
    files = 0;
    while ((entry = readdir(dir)) != NULL) files++;
    CHECK(files == 1);
    fd = dirfd(dir);
    CHECK(fd >= 3 && dirfd(dir) == fd);
    CHECK(fstat(fd, &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(closedir(dir) == 0);
    errno = 0;
    CHECK(close(fd) == -1 && errno == EBADF);
    snprintf(path, sizeof path, "%s/sub", directory);
    CHECK(rmdir(path) == 0);
    CHECK(rmdir(directory) == 0);
}

static void current_directory(void)
{
    char start[PATH_MAX], now[PATH_MAX];
    char *made;
    int home;

    CHECK(getcwd(start, sizeof start) == start);
    home = open("", O_RDONLY | O_DIRECTORY);
    CHECK(home >= 3);
    if (home < 0) return;
    CHECK(mkdir(directory, 0755) == 0);
    CHECK(chdir(directory) == 0);
    CHECK(getcwd(now, sizeof now) == now && ends_with(now, "cposix.d"));
    /* A name without a device is in there now. */
    CHECK(put("inside", "in"));
    CHECK(access(inside, F_OK) == 0);
    made = realpath("inside", NULL);
    CHECK(made != NULL && ends_with(made, "cposix.d/inside"));
    free(made);
    errno = 0;
    CHECK(getcwd(now, 4) == NULL && errno == ERANGE);
    errno = 0;
    CHECK(chdir("inside") == -1 && errno == ENOTDIR);
    CHECK(unlink("inside") == 0);
    CHECK(fchdir(home) == 0);
    CHECK(close(home) == 0);
    made = getcwd(NULL, 0);
    CHECK_TEXT(made, start);
    free(made);
    CHECK(rmdir(directory) == 0);
    errno = 0;
    CHECK(chdir(directory) == -1 && errno == ENOENT);
}

/* Links, where the file system has them: `have` says whether it is
 * known to. */
static void links(int have)
{
    char buffer[200];
    struct stat info;
    ssize_t length;
    int made;

    CHECK(put(file_a, "target"));
    unlink(file_b);
    errno = 0;
    made = symlink(file_a, file_b);
    CHECK(made == 0 || errno == EPERM);
    CHECK((made == 0) == have);
    if (made == 0) {
        length = readlink(file_b, buffer, sizeof buffer - 1);
        CHECK(length > 0);
        buffer[length > 0 ? length : 0] = 0;
        CHECK_TEXT(buffer, file_a);
        CHECK_TEXT(get(file_b, buffer, sizeof buffer), "target");
        CHECK(stat(file_b, &info) == 0 && S_ISREG(info.st_mode) && info.st_size == 6);
        /* The link goes, and what it led to stays. */
        CHECK(unlink(file_b) == 0);
        CHECK(access(file_a, F_OK) == 0);
    }
    errno = 0;
    CHECK(readlink(file_a, buffer, sizeof buffer) == -1 && errno == EINVAL);

    errno = 0;
    made = link(file_a, file_b);
    CHECK(made == 0 || errno == EPERM);
    CHECK((made == 0) == have);
    if (made == 0) {
        CHECK_TEXT(get(file_b, buffer, sizeof buffer), "target");
        CHECK(unlink(file_a) == 0);
        CHECK_TEXT(get(file_b, buffer, sizeof buffer), "target");
        CHECK(unlink(file_b) == 0);
    } else {
        CHECK(unlink(file_a) == 0);
    }
}

static int lock(int fd, int command, short kind, off_t start, off_t length)
{
    struct flock range;

    range.l_type = kind;
    range.l_whence = SEEK_SET;
    range.l_start = start;
    range.l_len = length;
    range.l_pid = 0;
    if (fcntl(fd, command, &range) != 0) return -1;
    return command == F_GETLK ? range.l_type : 0;
}

/* Record locks as one program has them: its own are never in its own
 * way, through whichever descriptor. (Two programs kept from each other
 * is the host tests' business.) */
static void locks(void)
{
    int fd, other;

    CHECK(put(file_a, "0123456789012345678901234567890123456789"));
    fd = open(file_a, O_RDWR);
    other = open(file_a, O_RDWR);
    CHECK(fd >= 3 && other >= 3);
    CHECK(lock(fd, F_GETLK, F_WRLCK, 0, 0) == F_UNLCK);
    CHECK(lock(fd, F_SETLK, F_WRLCK, 10, 10) == 0);
    CHECK(lock(other, F_GETLK, F_WRLCK, 0, 0) == F_UNLCK);
    CHECK(lock(other, F_SETLK, F_RDLCK, 12, 4) == 0);
    CHECK(lock(fd, F_SETLK, F_UNLCK, 14, 2) == 0);
    CHECK(lock(fd, F_SETLKW, F_WRLCK, 0, 0) == 0);
    CHECK(lock(fd, F_SETLK, F_RDLCK, 5, 5) == 0);
    CHECK(lock(other, F_GETLK, F_RDLCK, 0, 40) == F_UNLCK);
    CHECK(lock(fd, F_SETLK, F_UNLCK, 0, 0) == 0);
    errno = 0;
    CHECK(lock(fd, F_SETLK, 9, 0, 1) == -1 && errno == EINVAL);
    CHECK(lock(fd, F_SETLK, F_WRLCK, 100, 1) == 0);
    /* Far past the file's end, where a database keeps its locks: a byte,
     * a range shared, the range made exclusive, and given back. */
    CHECK(lock(fd, F_SETLK, F_RDLCK, 0x40000000, 1) == 0);
    CHECK(lock(fd, F_SETLK, F_RDLCK, 0x40000002, 510) == 0);
    CHECK(lock(fd, F_SETLK, F_UNLCK, 0x40000000, 1) == 0);
    CHECK(lock(fd, F_SETLK, F_WRLCK, 0x40000002, 510) == 0);
    CHECK(lock(other, F_GETLK, F_WRLCK, 0x40000000, 512) == F_UNLCK);
    CHECK(lock(fd, F_SETLK, F_UNLCK, 0x40000000, 512) == 0);
    /* Left locked: closing gives it back. */
    CHECK(close(fd) == 0);
    CHECK(close(other) == 0);
    CHECK(unlink(file_a) == 0);
}

/* POSIX's paths, switched on for the length of this function. */
static void posix_paths(void)
{
    char buffer[PATH_MAX];
    struct stat info;
    struct dirent *entry;
    DIR *dir;
    FILE *file;
    int fd, found = 0;

    CHECK(__libc_posix_paths(1) == 0);
    fd = open("/tmp/cposix.p", O_RDWR | O_CREAT | O_TRUNC, 0600);
    CHECK(fd >= 3);
    CHECK(write(fd, "posix", 5) == 5);
    CHECK(close(fd) == 0);
    CHECK(__libc_posix_paths(0) == 1);
    CHECK_TEXT(get("T:cposix.p", buffer, sizeof buffer), "posix");
    errno = 0;
    CHECK(open("/tmp/cposix.p", O_RDONLY) == -1 && errno != 0);
    CHECK(__libc_posix_paths(1) == 0);

    CHECK(stat("/tmp/../tmp/./cposix.p", &info) == 0 && info.st_size == 5);
    CHECK(stat("//tmp//cposix.p", &info) == 0 && info.st_size == 5);
    /* A path of dos's own still goes through. */
    CHECK(stat("T:cposix.p", &info) == 0 && info.st_size == 5);
    CHECK(realpath("/tmp/cposix.p", buffer) == buffer);
    CHECK(buffer[0] == '/' && strchr(buffer, ':') == NULL && ends_with(buffer, "/cposix.p"));
    CHECK(stat(buffer, &info) == 0 && info.st_size == 5);
    CHECK(getcwd(buffer, sizeof buffer) == buffer && buffer[0] == '/' && strchr(buffer, ':') == NULL);
    CHECK(stat(buffer, &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(stat(".", &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(stat("/", &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(stat("/Work", &info) == 0 && S_ISDIR(info.st_mode));
    CHECK(stat("/tmp", &info) == 0 && S_ISDIR(info.st_mode));
    /* A first name nothing answers to: no such file, and nobody is asked
     * to insert a volume of that name. */
    errno = 0;
    CHECK(stat("/usr/lib/cposix", &info) == -1 && errno == ENOENT);
    errno = 0;
    CHECK(open("/etc/passwd", O_RDONLY) == -1 && errno == ENOENT);
    errno = 0;
    CHECK(stat("/dev/sda", &info) == -1 && errno == ENOENT);

    fd = open("/dev/null", O_RDWR);
    CHECK(fd >= 3);
    CHECK(write(fd, "gone", 4) == 4);
    CHECK(read(fd, buffer, 4) == 0);
    CHECK(fstat(fd, &info) == 0 && S_ISCHR(info.st_mode));
    CHECK(isatty(fd) == 0);
    CHECK(close(fd) == 0);
    if (isatty(STDOUT_FILENO)) {
        fd = open("/dev/tty", O_WRONLY);
        CHECK(fd >= 3 && isatty(fd) == 1);
        CHECK(write(fd, "cposix: this line is written to /dev/tty\n", 41) == 41);
        CHECK(close(fd) == 0);
    }

    dir = opendir("/tmp");
    CHECK(dir != NULL);
    if (dir != NULL) {
        while ((entry = readdir(dir)) != NULL) found += strcmp(entry->d_name, "cposix.p") == 0;
        CHECK(closedir(dir) == 0);
    }
    CHECK(found == 1);
    /* 1.0's calls that take a path go the same way. */
    file = fopen("/tmp/cposix.p", "r");
    CHECK(file != NULL);
    if (file != NULL) CHECK(fclose(file) == 0);
    CHECK(rename("/tmp/cposix.p", "/tmp/cposix.q") == 0);
    CHECK(access("/tmp/cposix.q", R_OK) == 0);
    CHECK(remove("/tmp/cposix.q") == 0);
    errno = 0;
    CHECK(fopen("/nowhere/cposix", "r") == NULL && errno == ENOENT);
    CHECK(__libc_posix_paths(0) == 1);
    CHECK(getcwd(buffer, sizeof buffer) == buffer && strchr(buffer, ':') != NULL);
}

static void user_and_system(void)
{
    struct passwd *user;

    CHECK(getuid() == 0 && geteuid() == 0 && getgid() == 0 && getegid() == 0);
    user = getpwuid(getuid());
    CHECK(user != NULL);
    if (user != NULL) {
        CHECK(user->pw_name[0] != 0 && user->pw_dir[0] != 0 && user->pw_shell[0] == 0);
        CHECK(user->pw_uid == 0 && user->pw_gid == 0);
        CHECK(access(user->pw_dir, F_OK) == 0);
        CHECK(getpwnam(user->pw_name) == user);
    }
    CHECK(getpwnam("nobody-at-all") == NULL);
    CHECK(getpwuid(12345) == NULL);
    CHECK(getpid() > 0 && getpid() == getpid());
    CHECK(sysconf(_SC_PAGESIZE) == 4096);
    CHECK(sysconf(_SC_OPEN_MAX) == OPEN_MAX);
    CHECK(sysconf(_SC_NPROCESSORS_ONLN) >= 1);
    CHECK(sysconf(_SC_PHYS_PAGES) > 0 && sysconf(_SC_AVPHYS_PAGES) > 0);
    errno = 0;
    CHECK(sysconf(-5) == -1 && errno == EINVAL);
    CHECK(usleep(40000) == 0);
    CHECK(sleep(1) == 0);
}

static void place(const char *where, int has_links)
{
    names_in(where);
    descriptors();
    doubles();
    standard();
    streams();
    names();
    temporary(where);
    directories();
    current_directory();
    links(has_links);
    locks();
}

int main(int argc, char **argv)
{
    int fd;

    if (argc >= 2) {
        /* A place of the caller's: whether it has links is found out. */
        names_in(argv[1]);
        put(file_a, "x");
        fd = symlink(file_a, file_b);
        unlink(file_b);
        unlink(file_a);
        place(argv[1], fd == 0);
        return check_summary("cposix");
    }
    place("T:", 0);
    place("Work:", 1);
    posix_paths();
    user_and_system();
    /* Left open and unlinked: the library closes and deletes it when
     * the program ends. `List T:cposix.left` finds nothing afterwards. */
    fd = open("T:cposix.left", O_RDWR | O_CREAT, 0600);
    CHECK(fd >= 3 && unlink("T:cposix.left") == 0);
    return check_summary("cposix");
}
