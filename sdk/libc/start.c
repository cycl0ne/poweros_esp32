/* SPDX-License-Identifier: MIT */
/*
 * The things of a C program's start that only a C compiler can say.
 * The rest is start.zig.
 *
 * The stack: a program that wants another stack than the SDK's default
 * says so by defining
 *
 *     unsigned long __stack_size = 1024 * 1024;
 *
 * in any of its files. That definition takes the place of the weak one
 * here, whose 0 stands for the default (sdk.libc.stack_default).
 *
 * The way back: exit() leaves the program by longjmp, and the setjmp it
 * goes back to must be in a function the compiler knows returns twice -
 * which the header's `returns_twice` tells it here, and which nothing
 * could tell it in Zig. __libc_catch runs `code` and answers 0 when it
 * returned, and 1 when it was left through __libc_leave. It is called on
 * the stack main runs on, so the jump never crosses the call that made
 * that stack. The jump itself is made here too: setjmp and longjmp have
 * no frame, and are safe to call only as symbols of another object file
 * (sdk/libc/setjmp.zig says why).
 */
#include <setjmp.h>

__attribute__((__weak__)) unsigned long __stack_size = 0;

/* POSIX's paths: a program that wants "/Work/dir/file", "/tmp" and
 * "/dev/null" instead of PowerOS's own paths defines
 *
 *     int __posix_paths = 1;
 *
 * in any of its files (unistd.h says what that changes). */
__attribute__((__weak__)) int __posix_paths = 0;

int __libc_catch(jmp_buf leave, void (*code)(void))
{
    if (setjmp(leave) != 0) return 1;
    code();
    return 0;
}

__attribute__((__noreturn__))
void __libc_leave(jmp_buf leave)
{
    longjmp(leave, 1);
}
