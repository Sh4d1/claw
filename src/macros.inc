; macros.inc - Syscall macros, function prologue/epilogue, string literals

; ── Syscall wrappers (1-6 arguments) ────────────────────────────
; Linux x86-64: rdi, rsi, rdx, r10, r8, r9 (note: r10 not rcx for syscalls)
; Return in rax (-errno on error)

%macro syscall1 2
    mov rax, %1
    mov rdi, %2
    syscall
%endmacro

%macro syscall2 3
    mov rax, %1
    mov rdi, %2
    mov rsi, %3
    syscall
%endmacro

%macro syscall3 4
    mov rax, %1
    mov rdi, %2
    mov rsi, %3
    mov rdx, %4
    syscall
%endmacro

%macro syscall4 5
    mov rax, %1
    mov rdi, %2
    mov rsi, %3
    mov rdx, %4
    mov r10, %5
    syscall
%endmacro

%macro syscall5 6
    mov rax, %1
    mov rdi, %2
    mov rsi, %3
    mov rdx, %4
    mov r10, %5
    mov r8, %6
    syscall
%endmacro

%macro syscall6 7
    mov rax, %1
    mov rdi, %2
    mov rsi, %3
    mov rdx, %4
    mov r10, %5
    mov r8, %6
    mov r9, %7
    syscall
%endmacro

; ── Function prologue/epilogue ───────────────────────────────────
; proc_enter N - allocate N bytes of stack space (16-byte aligned)
%macro proc_enter 1
    push rbp
    mov rbp, rsp
    sub rsp, %1
%endmacro

%macro proc_leave 0
    mov rsp, rbp
    pop rbp
    ret
%endmacro

; ── Callee-saved register save/restore ───────────────────────────
%macro save_regs 1-*
    %rep %0
        push %1
        %rotate 1
    %endrep
%endmacro

%macro restore_regs 1-*
    ; Restore in reverse order
    %rep %0
        %rotate -1
        pop %1
    %endrep
%endmacro

; ── String literal in .rodata ────────────────────────────────────
; defstr name, "string content"
; Defines name and name_len in .rodata, then returns to .text
%macro defstr 2+
section .rodata
  align 1
  %1: db %2, 0
  %1_len equ $ - %1 - 1
section .text
%endmacro

; ── Write string to fd ───────────────────────────────────────────
; write_str fd, addr, len
%macro write_str 3
    mov rax, SYS_write
    mov rdi, %1
    mov rsi, %2
    mov rdx, %3
    syscall
%endmacro
