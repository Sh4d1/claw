; io.asm - I/O wrappers: stdout/stderr/stdin, file read, fd read/write

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .text

; ── io_write_stdout(buf, len) ────────────────────────────────────
; rdi = buffer ptr, rsi = length
; returns: bytes written (rax)
global io_write_stdout
io_write_stdout:
    mov rdx, rsi        ; len
    mov rsi, rdi        ; buf
    mov rdi, STDOUT_FD
    mov rax, SYS_write
    syscall
    ret

; ── io_write_stderr(buf, len) ────────────────────────────────────
; rdi = buffer ptr, rsi = length
; returns: bytes written (rax)
global io_write_stderr
io_write_stderr:
    mov rdx, rsi
    mov rsi, rdi
    mov rdi, STDERR_FD
    mov rax, SYS_write
    syscall
    ret

; ── io_write_fd(fd, buf, len) ────────────────────────────────────
; rdi = fd, rsi = buffer ptr, rdx = length
; returns: bytes written (rax)
global io_write_fd
io_write_fd:
    mov rax, SYS_write
    syscall
    ret

; ── io_read_stdin(buf, max_len) ──────────────────────────────────
; rdi = buffer ptr, rsi = max length
; returns: bytes read (rax), 0 = EOF, negative = error
global io_read_stdin
io_read_stdin:
    mov rdx, rsi        ; max_len
    mov rsi, rdi        ; buf
    mov rdi, STDIN_FD
    mov rax, SYS_read
    syscall
    ret

; ── io_read_fd(fd, buf, max_len) ─────────────────────────────────
; rdi = fd, rsi = buffer ptr, rdx = max length
; returns: bytes read (rax)
global io_read_fd
io_read_fd:
    mov rax, SYS_read
    syscall
    ret

; ── io_read_file(path, buf, max_len) ─────────────────────────────
; rdi = path (null-terminated), rsi = buffer, rdx = max_len
; returns: bytes read (rax), negative = error
global io_read_file
io_read_file:
    save_regs rbx, r12, r13
    mov r12, rsi         ; save buf
    mov r13, rdx         ; save max_len

    ; open file
    mov rax, SYS_open
    ; rdi already has path
    mov rsi, O_RDONLY
    xor rdx, rdx
    syscall
    test rax, rax
    js .err
    mov rbx, rax         ; fd

    ; read
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rax, SYS_read
    syscall
    mov r12, rax         ; save read result

    ; close
    mov rdi, rbx
    mov rax, SYS_close
    syscall

    mov rax, r12         ; return read result
    restore_regs rbx, r12, r13
    ret

.err:
    restore_regs rbx, r12, r13
    ret                  ; rax already has error code

; ── io_print_str(str) ────────────────────────────────────────────
; rdi = null-terminated string
; Prints to stdout. Returns bytes written.
global io_print_str
io_print_str:
    push rbx
    mov rbx, rdi         ; save str ptr
    ; find length
    call str_strlen       ; rax = length
    mov rdx, rax         ; len
    mov rsi, rbx         ; buf
    mov rdi, STDOUT_FD
    mov rax, SYS_write
    syscall
    pop rbx
    ret

; ── io_eprint_str(str) ───────────────────────────────────────────
; rdi = null-terminated string
; Prints to stderr. Returns bytes written.
global io_eprint_str
io_eprint_str:
    push rbx
    mov rbx, rdi
    call str_strlen
    mov rdx, rax
    mov rsi, rbx
    mov rdi, STDERR_FD
    mov rax, SYS_write
    syscall
    pop rbx
    ret

; ── io_close(fd) ─────────────────────────────────────────────────
; rdi = fd
global io_close
io_close:
    mov rax, SYS_close
    syscall
    ret

; ── External dependencies ────────────────────────────────────────
extern str_strlen
