// SPDX-License-Identifier: MIT
//! `setjmp` and `longjmp` for the three 64-bit architectures: the place
//! a function is at kept in a `jmp_buf`, and gone back to from any depth
//! of calls below it.
//!
//! **What is kept** is what the C calling convention has a function
//! preserve for its caller, since everything else the compiler expects to
//! be lost over a call anyway: the callee-saved integer registers, the
//! stack pointer, where the call returns to, and the callee-saved
//! floating point registers.
//!
//! | | integer | floating point | words |
//! |---|---|---|---|
//! | RISC-V 64 (LP64D) | ra, sp, s0-s11 | fs0-fs11 | 26 |
//! | AArch64 (AAPCS64) | x19-x28, x29, x30, sp | d8-d15 (the low halves of v8-v15) | 21 |
//! | x86-64 (System V) | rbx, rbp, r12-r15, rsp, the return address | none | 8 |
//!
//! `jmp_buf` is 32 words on all three (`setjmp.h`'s `long[32]`), so a
//! structure with one in it is laid out the same everywhere. Not kept:
//! the floating point control words (rounding mode, exception flags),
//! which `longjmp` leaves as they are when it is called, as most systems
//! do; and no signal mask, there being none.
//!
//! **They are assembly, and have no frame**: `setjmp` returns twice into
//! its caller, so it must record its caller's stack pointer and return
//! address, not its own. In C the header declares it `returns_twice`,
//! which tells the compiler to keep nothing in registers across the call
//! that a second return would find stale.
//!
//! **Zig code calls neither.** Zig has no mark for a function that
//! returns twice. And a function without a frame takes its arguments
//! from the registers the calling convention puts them in, which holds
//! only for a real call: the compiler, seeing a body that names no
//! parameter, may put that body in place of a call from the same
//! compilation without loading them - `longjmp` then reads its `env`
//! from whatever the register held. So the start has its `setjmp` and
//! its `longjmp` in C (`start.c`), which reaches these as symbols of
//! another object file.
//!
//! The x86-64 code counts on nothing below the stack pointer: the system
//! is built without the red zone.

const builtin = @import("builtin");

/// `setjmp.h`'s `jmp_buf`: 32 words.
pub const JmpBuf = [32]usize;

/// Keeps the caller's place in `env` and answers 0; answers again, with
/// `longjmp`'s value, each time `longjmp` is called with the same `env`
/// while the caller has not returned.
fn setjmp(env: *JmpBuf) callconv(.naked) c_int {
    _ = env;
    switch (builtin.cpu.arch) {
        .riscv64 => asm volatile (
            \\ sd ra, 0(a0)
            \\ sd sp, 8(a0)
            \\ sd s0, 16(a0)
            \\ sd s1, 24(a0)
            \\ sd s2, 32(a0)
            \\ sd s3, 40(a0)
            \\ sd s4, 48(a0)
            \\ sd s5, 56(a0)
            \\ sd s6, 64(a0)
            \\ sd s7, 72(a0)
            \\ sd s8, 80(a0)
            \\ sd s9, 88(a0)
            \\ sd s10, 96(a0)
            \\ sd s11, 104(a0)
            \\ fsd fs0, 112(a0)
            \\ fsd fs1, 120(a0)
            \\ fsd fs2, 128(a0)
            \\ fsd fs3, 136(a0)
            \\ fsd fs4, 144(a0)
            \\ fsd fs5, 152(a0)
            \\ fsd fs6, 160(a0)
            \\ fsd fs7, 168(a0)
            \\ fsd fs8, 176(a0)
            \\ fsd fs9, 184(a0)
            \\ fsd fs10, 192(a0)
            \\ fsd fs11, 200(a0)
            \\ li a0, 0
            \\ ret
        ),
        .aarch64 => asm volatile (
            \\ stp x19, x20, [x0, #0]
            \\ stp x21, x22, [x0, #16]
            \\ stp x23, x24, [x0, #32]
            \\ stp x25, x26, [x0, #48]
            \\ stp x27, x28, [x0, #64]
            \\ stp x29, x30, [x0, #80]
            \\ mov x2, sp
            \\ str x2, [x0, #96]
            \\ stp d8, d9, [x0, #104]
            \\ stp d10, d11, [x0, #120]
            \\ stp d12, d13, [x0, #136]
            \\ stp d14, d15, [x0, #152]
            \\ mov w0, #0
            \\ ret
        ),
        // The return address is on the stack, and the caller's stack
        // pointer is the one it has once that is popped.
        .x86_64 => asm volatile (
            \\ movq %rbx, 0(%rdi)
            \\ movq %rbp, 8(%rdi)
            \\ movq %r12, 16(%rdi)
            \\ movq %r13, 24(%rdi)
            \\ movq %r14, 32(%rdi)
            \\ movq %r15, 40(%rdi)
            \\ leaq 8(%rsp), %rdx
            \\ movq %rdx, 48(%rdi)
            \\ movq (%rsp), %rdx
            \\ movq %rdx, 56(%rdi)
            \\ xorl %eax, %eax
            \\ retq
        ),
        else => @compileError("setjmp is written for RISC-V 64, AArch64 and x86-64"),
    }
}

/// Goes back to where `setjmp` kept `env`, which answers `value` there -
/// 1 for a `value` of 0, since 0 is `setjmp`'s first answer. The function
/// that called `setjmp` must not have returned.
fn longjmp(env: *JmpBuf, value: c_int) callconv(.naked) noreturn {
    _ = env;
    _ = value;
    switch (builtin.cpu.arch) {
        .riscv64 => asm volatile (
            \\ ld ra, 0(a0)
            \\ ld sp, 8(a0)
            \\ ld s0, 16(a0)
            \\ ld s1, 24(a0)
            \\ ld s2, 32(a0)
            \\ ld s3, 40(a0)
            \\ ld s4, 48(a0)
            \\ ld s5, 56(a0)
            \\ ld s6, 64(a0)
            \\ ld s7, 72(a0)
            \\ ld s8, 80(a0)
            \\ ld s9, 88(a0)
            \\ ld s10, 96(a0)
            \\ ld s11, 104(a0)
            \\ fld fs0, 112(a0)
            \\ fld fs1, 120(a0)
            \\ fld fs2, 128(a0)
            \\ fld fs3, 136(a0)
            \\ fld fs4, 144(a0)
            \\ fld fs5, 152(a0)
            \\ fld fs6, 160(a0)
            \\ fld fs7, 168(a0)
            \\ fld fs8, 176(a0)
            \\ fld fs9, 184(a0)
            \\ fld fs10, 192(a0)
            \\ fld fs11, 200(a0)
            \\ seqz a0, a1
            \\ addw a0, a0, a1
            \\ ret
        ),
        .aarch64 => asm volatile (
            \\ ldp x19, x20, [x0, #0]
            \\ ldp x21, x22, [x0, #16]
            \\ ldp x23, x24, [x0, #32]
            \\ ldp x25, x26, [x0, #48]
            \\ ldp x27, x28, [x0, #64]
            \\ ldp x29, x30, [x0, #80]
            \\ ldr x2, [x0, #96]
            \\ mov sp, x2
            \\ ldp d8, d9, [x0, #104]
            \\ ldp d10, d11, [x0, #120]
            \\ ldp d12, d13, [x0, #136]
            \\ ldp d14, d15, [x0, #152]
            \\ cmp w1, #0
            \\ csinc w0, w1, wzr, ne
            \\ ret
        ),
        .x86_64 => asm volatile (
            \\ movl %esi, %eax
            \\ testl %eax, %eax
            \\ jnz 1f
            \\ incl %eax
            \\1:
            \\ movq 0(%rdi), %rbx
            \\ movq 8(%rdi), %rbp
            \\ movq 16(%rdi), %r12
            \\ movq 24(%rdi), %r13
            \\ movq 32(%rdi), %r14
            \\ movq 40(%rdi), %r15
            \\ movq 48(%rdi), %rsp
            \\ jmpq *56(%rdi)
        ),
        else => @compileError("longjmp is written for RISC-V 64, AArch64 and x86-64"),
    }
}

comptime {
    @export(&setjmp, .{ .name = "setjmp" });
    @export(&longjmp, .{ .name = "longjmp" });
}
