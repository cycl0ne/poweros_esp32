/* SPDX-License-Identifier: MIT */
/*
 * The printf family: everything of stdio.h that takes `...` or a va_list.
 * Compiled into every program and library that has C sources.
 *
 * libc.library does the formatting, and knows nothing of a va_list: its
 * shape is the compiler's business, different on each architecture. So
 * the library is handed a function instead (struct __libc_arguments,
 * which is sdk.libc.Arguments), and calls it once for each argument the
 * format names, saying what kind it wants (ARG_*). That function is
 * `next` here, and it is the one place a va_arg is done.
 *
 * A function that is handed a va_list copies it first: as a parameter it
 * may be a pointer to the caller's list and no list of its own (x86-64,
 * AArch64), so its address would not be a `va_list *`; the copy is one.
 * As C has it, the caller's list is not to be used again after the call
 * other than by va_end.
 *
 * These numbers and the two layouts are sdk/libs/libc/libc.zig's, held
 * equal by hand.
 */
#include <stdarg.h>
#include <stdio.h>

#define ARG_INT         0   /* int, and the narrower types promoted to it */
#define ARG_UINT        1   /* unsigned int */
#define ARG_LONG        2   /* long, long long, intmax_t, ptrdiff_t */
#define ARG_ULONG       3   /* unsigned long, unsigned long long, uintmax_t, size_t */
#define ARG_DOUBLE      4   /* double, and float promoted to it */
#define ARG_LONG_DOUBLE 5   /* long double, handed over as a double */
#define ARG_POINTER     6   /* any pointer */

/* sdk.libc.Value */
union __libc_value {
    long integer;
    unsigned long unsigned_integer;
    double number;
    void *pointer;
};

/* sdk.libc.Arguments */
struct __libc_arguments {
    void (*next)(struct __libc_arguments *arguments, int kind, union __libc_value *value);
    void *list;
};

int __libc_print_stream(FILE *stream, const char *format, struct __libc_arguments *arguments);
int __libc_print_buffer(char *buffer, size_t size, const char *format, struct __libc_arguments *arguments);

/* The next argument of the list, taken as the type its kind says and
 * widened to 64 bits. */
static void next(struct __libc_arguments *arguments, int kind, union __libc_value *value)
{
    va_list *list = arguments->list;

    switch (kind) {
    case ARG_INT:         value->integer = va_arg(*list, int); break;
    case ARG_UINT:        value->unsigned_integer = va_arg(*list, unsigned int); break;
    case ARG_LONG:        value->integer = va_arg(*list, long); break;
    case ARG_ULONG:       value->unsigned_integer = va_arg(*list, unsigned long); break;
    case ARG_DOUBLE:      value->number = va_arg(*list, double); break;
    case ARG_LONG_DOUBLE: value->number = (double)va_arg(*list, long double); break;
    case ARG_POINTER:     value->pointer = va_arg(*list, void *); break;
    /* A kind this file does not know: nothing is taken from the list,
     * and the library gets a 0. */
    default:              value->unsigned_integer = 0; break;
    }
}

/* `list` is a list of this file's own: a local of the caller. */
static int print_stream(FILE *stream, const char *format, va_list *list)
{
    struct __libc_arguments arguments = { next, list };

    return __libc_print_stream(stream, format, &arguments);
}

static int print_buffer(char *buffer, size_t size, const char *format, va_list *list)
{
    struct __libc_arguments arguments = { next, list };

    return __libc_print_buffer(buffer, size, format, &arguments);
}

/* The size sprintf writes within: all there is. */
#define UNBOUNDED ((size_t)-1 >> 1)

int printf(const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = print_stream(stdout, format, &list);
    va_end(list);
    return count;
}

int fprintf(FILE *restrict stream, const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = print_stream(stream, format, &list);
    va_end(list);
    return count;
}

int sprintf(char *restrict buffer, const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = print_buffer(buffer, UNBOUNDED, format, &list);
    va_end(list);
    return count;
}

int snprintf(char *restrict buffer, size_t size, const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = print_buffer(buffer, size, format, &list);
    va_end(list);
    return count;
}

int vprintf(const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = print_stream(stdout, format, &list);
    va_end(list);
    return count;
}

int vfprintf(FILE *restrict stream, const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = print_stream(stream, format, &list);
    va_end(list);
    return count;
}

int vsprintf(char *restrict buffer, const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = print_buffer(buffer, UNBOUNDED, format, &list);
    va_end(list);
    return count;
}

int vsnprintf(char *restrict buffer, size_t size, const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = print_buffer(buffer, size, format, &list);
    va_end(list);
    return count;
}

/*
 * The scanf family (libc.library 1.1), by the same means: the library
 * reads, and asks for each directive's argument - a pointer, always -
 * through `next`.
 */
int __libc_scan_stream(FILE *stream, const char *format, struct __libc_arguments *arguments);
int __libc_scan_buffer(const char *text, const char *format, struct __libc_arguments *arguments);

static int scan_stream(FILE *stream, const char *format, va_list *list)
{
    struct __libc_arguments arguments = { next, list };

    return __libc_scan_stream(stream, format, &arguments);
}

static int scan_buffer(const char *text, const char *format, va_list *list)
{
    struct __libc_arguments arguments = { next, list };

    return __libc_scan_buffer(text, format, &arguments);
}

int scanf(const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = scan_stream(stdin, format, &list);
    va_end(list);
    return count;
}

int fscanf(FILE *restrict stream, const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = scan_stream(stream, format, &list);
    va_end(list);
    return count;
}

int sscanf(const char *restrict text, const char *restrict format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = scan_buffer(text, format, &list);
    va_end(list);
    return count;
}

int vscanf(const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = scan_stream(stdin, format, &list);
    va_end(list);
    return count;
}

int vfscanf(FILE *restrict stream, const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = scan_stream(stream, format, &list);
    va_end(list);
    return count;
}

int vsscanf(const char *restrict text, const char *restrict format, va_list arguments)
{
    va_list list;
    int count;

    va_copy(list, arguments);
    count = scan_buffer(text, format, &list);
    va_end(list);
    return count;
}

/*
 * open and fcntl (fcntl.h): the two of POSIX's file calls that take
 * `...`. libc.library's libc_open and libc_fcntl take what was behind it
 * as one argument.
 */
#include <fcntl.h>

int __libc_open(const char *path, int flags, mode_t mode);
int __libc_fcntl(int fd, int command, unsigned long argument);

/* The mode is there when O_CREAT asks for a file to be made. */
int open(const char *path, int flags, ...)
{
    mode_t mode = 0;

    if (flags & O_CREAT) {
        va_list list;

        va_start(list, flags);
        mode = va_arg(list, mode_t);
        va_end(list);
    }
    return __libc_open(path, flags, mode);
}

/* A struct flock's address for the lock commands, an int for the ones
 * that set something, nothing for the rest. */
int fcntl(int fd, int command, ...)
{
    unsigned long argument = 0;
    va_list list;

    va_start(list, command);
    switch (command) {
    case F_GETLK:
    case F_SETLK:
    case F_SETLKW:
        argument = (unsigned long)va_arg(list, void *);
        break;
    case F_DUPFD:
    case F_DUPFD_CLOEXEC:
    case F_SETFD:
    case F_SETFL:
        argument = (unsigned long)(long)va_arg(list, int);
        break;
    default:
        break;
    }
    va_end(list);
    return __libc_fcntl(fd, command, argument);
}

/* sys/ioctl.h: every request this library knows takes one pointer. */
#include <sys/ioctl.h>

int __libc_ioctl(int fd, unsigned long request, void *argument);

int ioctl(int fd, unsigned long request, ...)
{
    void *argument;
    va_list list;

    va_start(list, request);
    argument = va_arg(list, void *);
    va_end(list);
    return __libc_ioctl(fd, request, argument);
}

/* arpa/inet.h: inet_ntoa() takes a struct by value, and how a struct
 * travels in a call is the C compiler's to know. The library takes the
 * number in it. */
#include <arpa/inet.h>

char *__libc_inet_ntoa(in_addr_t address);

char *inet_ntoa(struct in_addr address)
{
    return __libc_inet_ntoa(address.s_addr);
}
