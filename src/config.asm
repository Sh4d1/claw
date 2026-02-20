; config.asm - Config: env vars, ~/.claw/config (key=value format)

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .bss
    config_file_buf: resb 4096
    config_path_buf: resb MAX_PATH

section .text

; ── config_load(config_ptr, envp) ────────────────────────────────
; rdi = ptr to config struct
; rsi = envp
; Loads API key from env vars, then falls back to config file
global config_load
config_load:
    save_regs rbx, r12, r13
    mov rbx, rdi             ; config ptr
    mov r12, rsi             ; envp

    ; Zero out config
    mov rdi, rbx
    xor rsi, rsi
    mov rdx, CONFIG_SIZE
    call str_memset

    ; Set defaults
    extern str_model, str_model_len
    mov qword [rbx + config.model], str_model
    mov qword [rbx + config.model_len], str_model_len
    mov qword [rbx + config.max_tokens], 4096

    ; ── Try CLAW_API_KEY env var ─────────────────────────────────
    extern str_env_claw_key
    mov rdi, r12
    mov rsi, str_env_claw_key
    call env_get
    test rax, rax
    jz .try_anthro
    cmp byte [rax], 0           ; skip if empty
    jne .got_key

.try_anthro:
    ; ── Try ANTHROPIC_API_KEY env var ────────────────────────────
    extern str_env_anthro_key
    mov rdi, r12
    mov rsi, str_env_anthro_key
    call env_get
    test rax, rax
    jz .try_config_file
    cmp byte [rax], 0           ; skip if empty
    jne .got_key

.try_config_file:

    ; ── Try config file ──────────────────────────────────────────
    ; Build path: $HOME/.claw/config
    extern str_env_home
    mov rdi, r12
    mov rsi, str_env_home
    call env_get
    test rax, rax
    jz .no_config

    ; Copy HOME to path buf
    mov rdi, config_path_buf
    mov rsi, rax
    call str_copy
    mov r13, rax             ; home len

    ; Append /.claw/config
    extern str_config_file, str_config_file_len
    lea rdi, [config_path_buf + r13]
    mov rsi, str_config_file
    call str_copy

    ; Try to read the file
    mov rdi, config_path_buf
    mov rsi, config_file_buf
    mov rdx, 4095
    call io_read_file
    test rax, rax
    jle .no_config

    ; Null-terminate
    mov byte [config_file_buf + rax], 0

    ; Parse key=value lines
    mov rdi, config_file_buf
    call .parse_config

    restore_regs rbx, r12, r13
    ret

.got_key:
    ; rax = pointer to env value
    mov [rbx + config.api_key], rax
    mov rdi, rax
    call str_strlen
    mov [rbx + config.api_key_len], rax

    ; Still try config file for other settings
    restore_regs rbx, r12, r13
    ret

.no_config:
    restore_regs rbx, r12, r13
    ret

; ── Internal: parse config file ──────────────────────────────────
; rdi = null-terminated config content
; rbx = config ptr (from caller)
.parse_config:
    save_regs r12, r13
    mov r12, rdi             ; current position

.parse_loop:
    ; Skip whitespace/blank lines
    movzx eax, byte [r12]
    test al, al
    jz .parse_done
    cmp al, 10
    je .skip_line
    cmp al, 13
    je .skip_line
    cmp al, '#'              ; comment
    je .skip_line

    ; Find '='
    mov rdi, r12
    mov rsi, '='
    call str_strchr
    test rax, rax
    jz .skip_line

    mov r13, rax             ; ptr to '='

    ; Check if key is "api_key"
    extern str_cfg_api_key, str_cfg_api_key_len
    mov rdi, r12
    mov rsi, str_cfg_api_key
    mov rdx, r13
    sub rdx, r12             ; key length
    cmp rdx, str_cfg_api_key_len
    jne .skip_line

    ; Compare key bytes
    push rdx
    mov rdx, str_cfg_api_key_len
    call str_memcmp
    pop rdx
    test eax, eax
    jnz .skip_line

    ; Got api_key - value starts after '='
    lea rax, [r13 + 1]

    ; Only set if not already set (env vars take priority)
    cmp qword [rbx + config.api_key], 0
    jne .skip_line

    mov [rbx + config.api_key], rax

    ; Find length (until newline or null)
    mov rdi, rax
    xor rcx, rcx
.val_len:
    movzx edx, byte [rdi + rcx]
    test dl, dl
    jz .val_done
    cmp dl, 10
    je .val_done
    cmp dl, 13
    je .val_done
    inc rcx
    jmp .val_len
.val_done:
    mov [rbx + config.api_key_len], rcx
    ; Null-terminate the value in-place
    mov byte [rdi + rcx], 0

.skip_line:
    ; Advance to next line
    movzx eax, byte [r12]
    test al, al
    jz .parse_done
    inc r12
    cmp al, 10
    jne .skip_line
    jmp .parse_loop

.parse_done:
    restore_regs r12, r13
    ret

; ── External dependencies ────────────────────────────────────────
extern env_get, str_strlen, str_copy, str_memset, str_memcmp, str_strchr
extern io_read_file
