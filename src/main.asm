; main.asm - Entry point, argv/envp parsing, interactive loop, -m mode

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

DEFAULT REL

; ── External functions ───────────────────────────────────────────
extern io_write_stdout, io_write_stderr, io_read_stdin
extern io_print_str, io_eprint_str
extern str_strcmp, str_strlen, str_memset, str_copy
extern arena_init, arena_free
extern config_load
extern agent_init, agent_reset, agent_send_message
extern env_get

; ── External data ────────────────────────────────────────────────
extern str_version, str_version_len
extern str_usage, str_usage_len
extern str_prompt, str_prompt_len
extern str_newline, str_newline_len
extern str_flag_help, str_flag_version, str_flag_m, str_flag_help2
extern str_cmd_quit, str_cmd_new
extern str_msg_new_conv, str_msg_new_conv_len
extern str_msg_goodbye, str_msg_goodbye_len
extern str_err_no_key, str_err_no_key_len
extern str_err_no_msg, str_err_no_msg_len

section .bss
    envp_ptr:       resq 1      ; saved envp pointer
    input_buf:      resb INPUT_BUF_SIZE
    g_arena:        resb 16     ; arena struct (head + chunk_size)
    g_config:       resb CONFIG_SIZE

section .text

global _start
_start:
    ; Stack at entry: [argc] [argv0] [argv1] ... [NULL] [envp0] [envp1] ... [NULL]
    mov rbp, rsp

    ; Get argc
    mov r12, [rbp]           ; argc
    lea r13, [rbp + 8]       ; argv

    ; Find envp: skip past argv + null terminator
    lea rax, [r12 + 1]      ; argc + 1 (including null terminator)
    lea r14, [r13 + rax * 8] ; envp
    mov [envp_ptr], r14

    ; Align stack to 16 bytes
    and rsp, -16

    ; ── Parse arguments ──────────────────────────────────────────
    cmp r12, 1
    je .interactive_mode     ; no args -> interactive

    ; Check first arg
    mov rdi, [r13 + 8]      ; argv[1]

    ; --help / -h
    mov rsi, str_flag_help
    call str_strcmp
    test eax, eax
    jz .show_help

    mov rdi, [r13 + 8]
    mov rsi, str_flag_help2
    call str_strcmp
    test eax, eax
    jz .show_help

    ; --version
    mov rdi, [r13 + 8]
    mov rsi, str_flag_version
    call str_strcmp
    test eax, eax
    jz .show_version

    ; -m <message>
    mov rdi, [r13 + 8]
    mov rsi, str_flag_m
    call str_strcmp
    test eax, eax
    jz .message_mode

    ; Unknown flag - show help
    jmp .show_help

; ── --help ───────────────────────────────────────────────────────
.show_help:
    mov rdi, str_usage
    mov rsi, str_usage_len
    call io_write_stdout
    xor edi, edi
    jmp .exit

; ── --version ────────────────────────────────────────────────────
.show_version:
    mov rdi, str_version
    mov rsi, str_version_len
    call io_write_stdout
    mov rdi, str_newline
    mov rsi, str_newline_len
    call io_write_stdout
    xor edi, edi
    jmp .exit

; ── -m <message> mode ────────────────────────────────────────────
.message_mode:
    cmp r12, 3
    jl .no_message

    mov r15, [r13 + 16]     ; argv[2] = message text

    ; Initialize arena
    mov rdi, g_arena
    mov rsi, ARENA_DEFAULT_CHUNK
    call arena_init

    ; Load config
    mov rdi, g_config
    mov rsi, [envp_ptr]
    call config_load

    ; Check API key
    mov rax, [g_config + config.api_key]
    test rax, rax
    jz .no_api_key

    ; Init agent
    mov rdi, g_arena
    mov rsi, g_config
    call agent_init

    ; Send message
    mov rdi, r15
    call str_strlen
    mov rsi, rax             ; len
    mov rdi, r15             ; message
    call agent_send_message

    ; Clean up
    mov rdi, g_arena
    call arena_free

    xor edi, edi
    jmp .exit

.no_message:
    mov rdi, str_err_no_msg
    mov rsi, str_err_no_msg_len
    call io_write_stderr
    mov edi, 1
    jmp .exit

.no_api_key:
    mov rdi, str_err_no_key
    mov rsi, str_err_no_key_len
    call io_write_stderr
    mov edi, 1
    jmp .exit

; ── Interactive mode ─────────────────────────────────────────────
.interactive_mode:
    ; Initialize arena
    mov rdi, g_arena
    mov rsi, ARENA_DEFAULT_CHUNK
    call arena_init

    ; Load config
    mov rdi, g_config
    mov rsi, [envp_ptr]
    call config_load

    ; Check API key
    mov rax, [g_config + config.api_key]
    test rax, rax
    jz .no_api_key

    ; Init agent
    mov rdi, g_arena
    mov rsi, g_config
    call agent_init

.prompt_loop:
    ; Print prompt
    mov rdi, str_prompt
    mov rsi, str_prompt_len
    call io_write_stdout

    ; Read input
    mov rdi, input_buf
    mov rsi, INPUT_BUF_SIZE - 1
    call io_read_stdin

    ; Check EOF
    test rax, rax
    jle .quit

    ; Null-terminate and strip trailing newline
    mov rcx, rax
    mov byte [input_buf + rcx], 0
    dec rcx
    cmp byte [input_buf + rcx], 10
    jne .no_strip
    mov byte [input_buf + rcx], 0
    dec rcx
.no_strip:
    ; Skip empty input
    cmp byte [input_buf], 0
    je .prompt_loop

    ; Check for /quit
    mov rdi, input_buf
    mov rsi, str_cmd_quit
    call str_strcmp
    test eax, eax
    jz .quit

    ; Check for /new
    mov rdi, input_buf
    mov rsi, str_cmd_new
    call str_strcmp
    test eax, eax
    jz .new_conversation

    ; Send message to agent
    mov rdi, input_buf
    call str_strlen
    mov rsi, rax
    mov rdi, input_buf
    call agent_send_message

    jmp .prompt_loop

.new_conversation:
    call agent_reset
    mov rdi, str_msg_new_conv
    mov rsi, str_msg_new_conv_len
    call io_write_stdout
    jmp .prompt_loop

.quit:
    mov rdi, str_msg_goodbye
    mov rsi, str_msg_goodbye_len
    call io_write_stdout

    mov rdi, g_arena
    call arena_free

    xor edi, edi
    ; fall through to exit

; ── Exit ─────────────────────────────────────────────────────────
.exit:
    mov eax, SYS_exit
    syscall

