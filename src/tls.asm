; tls.asm - TLS via fork/exec openssl s_client, pipe I/O

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .bss
    ; Temp buffer for building connect string "host:port"
    tls_connect_str: resb 256

section .text

; ── tls_connect(conn, host, port) ────────────────────────────────
; rdi = ptr to tls_conn struct
; rsi = host string (null-terminated)
; rdx = port string (null-terminated)
; returns: 0 on success, -1 on error
global tls_connect
tls_connect:
    save_regs rbx, r12, r13, r14, r15
    mov rbx, rdi             ; tls_conn ptr
    mov r12, rsi             ; host
    mov r13, rdx             ; port

    ; Build "host:port" string
    mov rdi, tls_connect_str
    mov rsi, r12
    call str_copy
    mov r14, rax             ; host length
    mov byte [tls_connect_str + r14], ':'
    lea rdi, [tls_connect_str + r14 + 1]
    mov rsi, r13
    call str_copy

    ; Create two pipes: parent->child (write) and child->parent (read)
    ; pipe() writes two 32-bit ints: [read_fd, write_fd]
    sub rsp, 16              ; [0-3]=stdin_r, [4-7]=stdin_w, [8-11]=stdout_r, [12-15]=stdout_w

    ; Pipe for child's stdin (parent writes, child reads)
    mov rdi, rsp
    mov rax, SYS_pipe
    syscall
    test rax, rax
    js .tls_err

    ; Pipe for child's stdout (child writes, parent reads)
    lea rdi, [rsp + 8]
    mov rax, SYS_pipe
    syscall
    test rax, rax
    js .tls_err

    mov r15, rsp             ; save pipe fds base

    ; Fork
    mov rax, SYS_fork
    syscall
    test rax, rax
    js .tls_err
    jz .tls_child

    ; ── Parent ───────────────────────────────────────────────────
    mov [rbx + tls_conn.pid], rax

    ; Close child ends of pipes (32-bit fd values from pipe())
    mov edi, [r15]            ; stdin read end (child's)
    mov rax, SYS_close
    syscall
    mov edi, [r15 + 12]      ; stdout write end (child's)
    mov rax, SYS_close
    syscall

    ; Save our fds (mov eax zero-extends to rax in 64-bit mode)
    mov eax, [r15 + 4]
    mov [rbx + tls_conn.write_fd], rax   ; we write to child's stdin
    mov eax, [r15 + 8]
    mov [rbx + tls_conn.read_fd], rax    ; we read from child's stdout

    add rsp, 16
    xor eax, eax            ; success
    restore_regs rbx, r12, r13, r14, r15
    ret

    ; ── Child ────────────────────────────────────────────────────
.tls_child:
    ; dup2 pipe read end (stdin_r) to stdin
    mov edi, [r15]            ; stdin_r
    mov rsi, STDIN_FD
    mov rax, SYS_dup2
    syscall

    ; dup2 pipe write end (stdout_w) to stdout
    mov edi, [r15 + 12]      ; stdout_w
    mov rsi, STDOUT_FD
    mov rax, SYS_dup2
    syscall

    ; Redirect stderr to /dev/null
    mov rdi, .devnull
    mov rsi, O_WRONLY
    xor rdx, rdx
    mov rax, SYS_open
    syscall
    test rax, rax
    js .skip_stderr_redirect
    mov rdi, rax
    mov rsi, STDERR_FD
    mov rax, SYS_dup2
    syscall
.skip_stderr_redirect:

    ; Close all pipe fds (4 fds at 4 bytes each)
    mov edi, [r15]
    mov rax, SYS_close
    syscall
    mov edi, [r15 + 4]
    mov rax, SYS_close
    syscall
    mov edi, [r15 + 8]
    mov rax, SYS_close
    syscall
    mov edi, [r15 + 12]
    mov rax, SYS_close
    syscall

    ; execve("/usr/bin/openssl", ["openssl", "s_client", "-connect", "host:port", "-quiet", "-ign_eof", NULL], NULL)
    extern str_openssl, str_openssl_sclient, str_openssl_connect, str_openssl_quiet
    sub rsp, 56
    mov qword [rsp],      str_openssl
    mov qword [rsp + 8],  str_openssl_sclient
    mov qword [rsp + 16], str_openssl_connect
    mov qword [rsp + 24], tls_connect_str
    mov qword [rsp + 32], str_openssl_quiet
    mov qword [rsp + 40], .ign_eof
    mov qword [rsp + 48], 0

    mov rdi, str_openssl
    mov rsi, rsp
    xor rdx, rdx            ; envp = NULL
    mov rax, SYS_execve
    syscall

    ; execve failed
    mov rdi, 127
    mov rax, SYS_exit
    syscall

section .rodata
.devnull: db "/dev/null", 0
.ign_eof: db "-ign_eof", 0
section .text

.tls_err:
    add rsp, 16
    mov rax, -1
    restore_regs rbx, r12, r13, r14, r15
    ret

; ── tls_write(conn, buf, len) ────────────────────────────────────
; rdi = tls_conn ptr, rsi = buffer, rdx = length
; returns: bytes written in rax
global tls_write
tls_write:
    save_regs rbx, r12, r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    xor r8, r8               ; total written
.write_loop:
    cmp r8, r13
    jge .write_done
    mov rdi, [rbx + tls_conn.write_fd]
    lea rsi, [r12 + r8]
    mov rdx, r13
    sub rdx, r8
    mov rax, SYS_write
    syscall
    test rax, rax
    jle .write_done
    add r8, rax
    jmp .write_loop
.write_done:
    mov rax, r8
    restore_regs rbx, r12, r13
    ret

; ── tls_read(conn, buf, max_len) ─────────────────────────────────
; rdi = tls_conn ptr, rsi = buffer, rdx = max length
; returns: bytes read in rax
global tls_read
tls_read:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + tls_conn.read_fd]
    ; rsi and rdx already set
    mov rax, SYS_read
    syscall
    pop rbx
    ret

; ── tls_close(conn) ──────────────────────────────────────────────
; rdi = tls_conn ptr
global tls_close
tls_close:
    save_regs rbx
    mov rbx, rdi

    ; Close write fd (if not already closed)
    mov rdi, [rbx + tls_conn.write_fd]
    cmp rdi, -1
    je .write_already_closed
    mov rax, SYS_close
    syscall
.write_already_closed:

    ; Close read fd
    mov rdi, [rbx + tls_conn.read_fd]
    cmp rdi, -1
    je .read_already_closed
    mov rax, SYS_close
    syscall
.read_already_closed:

    ; Kill openssl process
    mov rdi, [rbx + tls_conn.pid]
    mov rsi, SIGTERM
    mov rax, SYS_kill
    syscall

    ; Wait for it
    mov rdi, [rbx + tls_conn.pid]
    xor rsi, rsi
    xor rdx, rdx
    xor r10, r10
    mov rax, SYS_wait4
    syscall

    restore_regs rbx
    ret

; ── External dependencies ────────────────────────────────────────
extern str_copy, str_strlen
