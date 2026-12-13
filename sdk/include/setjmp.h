/* SPDX-License-Identifier: MIT */
/*
 * setjmp.h: a place kept, and gone back to from any depth of calls.
 *
 * setjmp and longjmp are assembly in the program itself
 * (sdk/libc/setjmp.zig), for RISC-V 64, AArch64 and x86-64: they work on
 * their caller's frame, which no library could. A jmp_buf holds the
 * registers a function must preserve for its caller - integer and
 * floating point -, the stack pointer and where to return to: 26 words at
 * most, in 32 on every architecture, so a structure with a jmp_buf in it
 * has one layout everywhere. The floating point rounding mode and flags
 * are not kept.
 *
 * As everywhere: after a longjmp, a local variable of the function that
 * called setjmp has the value it had at the longjmp only if it is
 * volatile or was not changed in between; and the function that called
 * setjmp must not have returned.
 */
#ifndef _SETJMP_H
#define _SETJMP_H

#ifdef __cplusplus
extern "C" {
#endif

typedef long jmp_buf[32];

/* 0 when the place is kept; longjmp's value when it is come back to. */
__attribute__((__returns_twice__))
int setjmp(jmp_buf env);

/* Back to where setjmp kept `env`, which answers `value` there, 1 for 0. */
__attribute__((__noreturn__))
void longjmp(jmp_buf env, int value);

#ifdef __cplusplus
}
#endif

/* C has setjmp a macro. */
#define setjmp(env) setjmp(env)

#endif /* _SETJMP_H */
