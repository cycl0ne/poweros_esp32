/* SPDX-License-Identifier: MIT */
/*
 * signal.h: C's signals, on a system that sends a program none.
 *
 * signal and raise are libc.library's (since 1.1).
 *
 * When a signal happens: when the program raises it (raise, and abort
 * for SIGABRT), and - SIGINT alone - when Ctrl-C was pressed at the
 * console. Ctrl-C is exec's break signal, and the library looks for it
 * before a stream is read or written (fgets, printf, fwrite ...) and
 * while nanosleep waits. Nothing interrupts the program: a handler is
 * called by the library from where it looked, on the program's own
 * stack, between two steps of the program. So a handler may call
 * anything and may leave by longjmp, and a program that neither reads,
 * writes nor sleeps does not see Ctrl-C until it does - nor one that
 * waits at the console for a line, until the line is there. A bad pointer is no SIGSEGV and a
 * division by 0 no SIGFPE: those are exec's to answer.
 *
 * What a signal does: the default action (SIG_DFL) ends the program -
 * SIGINT as dos's own commands end at Ctrl-C, with the line "***Break"
 * and the return code 5; the others with a line on stderr and the code
 * 20 (EXIT_FAILURE), "aborted" for SIGABRT as abort() says it. atexit's
 * handlers are not called; the streams are written out. SIG_IGN makes
 * it do nothing. A handler stays the signal's handler when it is
 * called: it is not put back to the default.
 *
 * The numbers are sdk/libs/libc/libc.zig's, as most systems number
 * them. Not here: sigaction, the signal sets and masks (sigprocmask
 * ...), kill, and the other signals of POSIX.
 */
#ifndef _SIGNAL_H
#define _SIGNAL_H

#ifdef __cplusplus
extern "C" {
#endif

/* What a handler may read and write: nothing interrupts, so an int. */
typedef int sig_atomic_t;

#define SIGINT          2   /* Ctrl-C */
#define SIGILL          4   /* an instruction that is none */
#define SIGABRT         6   /* abort() */
#define SIGFPE          8   /* arithmetic that has no answer */
#define SIGSEGV         11  /* memory that is not the program's */
#define SIGTERM         15  /* asked to end */

/* What signal takes in place of a handler, and answers when it fails. */
#define SIG_DFL         ((void (*)(int))0)
#define SIG_IGN         ((void (*)(int))1)
#define SIG_ERR         ((void (*)(int))-1)

void (*signal(int number, void (*handler)(int)))(int);
int raise(int number);

#ifdef __cplusplus
}
#endif

#endif /* _SIGNAL_H */
