; tool_shell.asm - Shell tool: fork/exec /bin/sh -c, capture stdout+stderr via pipe

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .bss
    shell_output_buf: resb SHELL_BUF_SIZE

section .text

; ── tool_shell_exec(command, command_len) ───────────────────────
; rdi = command string (null-terminated)
; rsi = command length
; returns: exit code in rax (0 = success), -1 = fork/exec error
; Output available via tool_shell_get_output()
global tool_shell_exec
tool_shell_exec:
    save_regs rbx, r12, r13, r14, r15
    mov r12, rdi             ; command
    mov r13, rdx             ; out_ptr ptr
    mov r14, rcx             ; out_len ptr

    ; Print "Running: <command>"
    push r12
    push r13
    push r14
    extern str_tool_running, str_tool_running_len
    mov rdi, str_tool_running
    mov rsi, str_tool_running_len
    extern io_write_stderr
    call io_write_stderr

    mov rdi, r12
    extern str_strlen
    call str_strlen
    mov rdx, rax
    mov rsi, r12
    mov rdi, STDERR_FD
    mov rax, SYS_write
    syscall

    ; Newline
    extern str_newline, str_newline_len
    mov rdi, str_newline
    mov rsi, str_newline_len
    call io_write_stderr
    pop r14
    pop r13
    pop r12

    ; Create pipe for stdout capture
    sub rsp, 16              ; pipe fds [read_fd, write_fd]
    mov rdi, rsp
    mov rax, SYS_pipe
    syscall
    test rax, rax
    js .fork_err

    mov r15, rsp             ; save pipe fds location

    ; Fork
    mov rax, SYS_fork
    syscall
    test rax, rax
    js .fork_err
    jz .child

    ; ── Parent process ───────────────────────────────────────────
    mov rbx, rax             ; child PID

    ; Close write end of pipe (32-bit fd from pipe())
    mov edi, [r15 + 4]
    mov rax, SYS_close
    syscall

    ; Read from pipe into buffer
    xor r13d, r13d           ; total bytes read
.read_loop:
    mov edi, [r15]   ; read fd
    lea rsi, [shell_output_buf + r13]
    mov rdx, SHELL_BUF_SIZE
    sub rdx, r13
    jle .read_done           ; buffer full
    mov rax, SYS_read
    syscall
    test rax, rax
    jle .read_done
    add r13, rax
    jmp .read_loop

.read_done:
    ; Close read end
    mov edi, [r15]
    mov rax, SYS_close
    syscall

    ; Wait for child
    sub rsp, 16              ; wstatus
    mov rdi, rbx             ; pid
    mov rsi, rsp             ; &wstatus
    xor rdx, rdx             ; options
    xor r10, r10             ; rusage
    mov rax, SYS_wait4
    syscall

    ; Extract exit code: WEXITSTATUS = (wstatus >> 8) & 0xff
    mov eax, [rsp]
    shr eax, 8
    and eax, 0xff
    mov rbx, rax             ; exit code

    add rsp, 16              ; pop wstatus

    ; Null-terminate output
    mov byte [shell_output_buf + r13], 0

    add rsp, 16              ; pop pipe fds

    mov rax, rbx             ; return exit code
    restore_regs rbx, r12, r13, r14, r15
    ret

    ; ── Child process ────────────────────────────────────────────
.child:
    ; Close read end of pipe (32-bit fd)
    mov edi, [r15]
    mov rax, SYS_close
    syscall

    ; dup2 write end to stdout and stderr
    mov edi, [r15 + 4]
    mov rsi, STDOUT_FD
    mov rax, SYS_dup2
    syscall

    mov edi, [r15 + 4]
    mov rsi, STDERR_FD
    mov rax, SYS_dup2
    syscall

    ; Close original write fd
    mov edi, [r15 + 4]
    mov rax, SYS_close
    syscall

    ; execve("/bin/sh", ["/bin/sh", "-c", command, NULL], envp=NULL)
    extern str_bin_sh, str_sh_flag
    sub rsp, 32              ; argv array on stack
    mov qword [rsp], str_bin_sh
    mov qword [rsp + 8], str_sh_flag
    mov qword [rsp + 16], r12
    mov qword [rsp + 24], 0

    mov rdi, str_bin_sh
    mov rsi, rsp             ; argv
    xor rdx, rdx             ; envp = NULL (inherit)
    mov rax, SYS_execve
    syscall

    ; If execve returns, exit with error
    mov rdi, 127
    mov rax, SYS_exit
    syscall

.fork_err:
    add rsp, 16              ; pop pipe fds
    mov rax, -1
    restore_regs rbx, r12, r13, r14, r15
    ret

; ── tool_shell_get_output() ──────────────────────────────────────
; returns: rax = ptr to output buffer, rdx = length
global tool_shell_get_output
tool_shell_get_output:
    mov rax, shell_output_buf
    mov rdi, rax
    call str_strlen
    mov rdx, rax
    mov rax, shell_output_buf
    ret
