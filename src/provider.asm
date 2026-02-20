; provider.asm - Anthropic API: request serialization, response parsing

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

DEFAULT REL

section .bss
    prov_json_buf:  resb JSON_BUF_SIZE   ; JSON request buffer
    prov_jw:        resb JW_STATE_SIZE   ; JSON writer state
    prov_tls:       resb TLS_CONN_SIZE   ; TLS connection
    prov_arena:     resq 1               ; pointer to arena (set during init)
    prov_config:    resq 1               ; pointer to config

section .text

; ── provider_init(arena_ptr, config_ptr) ─────────────────────────
; rdi = arena ptr, rsi = config ptr
global provider_init
provider_init:
    mov [prov_arena], rdi
    mov [prov_config], rsi

    ; Set up global API key for http module
    extern g_api_key_ptr, g_api_key_len
    mov rax, [rsi + config.api_key]
    mov [g_api_key_ptr], rax
    mov rax, [rsi + config.api_key_len]
    mov [g_api_key_len], rax
    ret

; ── provider_send(messages, msg_count, system_prompt, system_len) ─
; rdi = ptr to messages array
; rsi = message count
; rdx = system prompt string
; rcx = system prompt length
; returns: rax = ptr to parsed response json_node, or 0 on error
global provider_send
provider_send:
    save_regs rbx, r12, r13, r14, r15
    proc_enter 64

    mov [rbp - 8], rdi       ; messages
    mov [rbp - 16], rsi      ; msg_count
    mov [rbp - 24], rdx      ; system_prompt
    mov [rbp - 32], rcx      ; system_len
    mov r12, rdi             ; messages
    mov r13, rsi             ; msg_count

    ; ── Build JSON request body ──────────────────────────────────
    mov rdi, prov_jw
    mov rsi, prov_json_buf
    mov rdx, JSON_BUF_SIZE - 1
    call jw_init

    mov rdi, prov_jw
    call jw_obj_open

    ; "model": "claude-sonnet-4-20250514"
    extern str_j_model, str_j_model_len
    extern str_model, str_model_len
    mov rdi, prov_jw
    mov rsi, str_j_model
    mov rdx, str_j_model_len
    call jw_key
    mov rdi, prov_jw
    mov rsi, str_model
    mov rdx, str_model_len
    call jw_str

    ; "max_tokens": 4096
    mov rdi, prov_jw
    call jw_comma
    extern str_j_max_tokens, str_j_max_tokens_len
    mov rdi, prov_jw
    mov rsi, str_j_max_tokens
    mov rdx, str_j_max_tokens_len
    call jw_key
    mov rdi, prov_jw
    mov rsi, 4096
    call jw_int

    ; "system": "<prompt>"
    mov rax, [rbp - 24]
    test rax, rax
    jz .no_system
    mov rdi, prov_jw
    call jw_comma
    extern str_j_system, str_j_system_len
    mov rdi, prov_jw
    mov rsi, str_j_system
    mov rdx, str_j_system_len
    call jw_key
    mov rdi, prov_jw
    mov rsi, [rbp - 24]
    mov rdx, [rbp - 32]
    call jw_str
.no_system:

    ; "tools": [<tool_def>]
    mov rdi, prov_jw
    call jw_comma
    extern str_j_tools, str_j_tools_len
    mov rdi, prov_jw
    mov rsi, str_j_tools
    mov rdx, str_j_tools_len
    call jw_key
    mov rdi, prov_jw
    call jw_arr_open
    extern str_tool_def, str_tool_def_len
    mov rdi, prov_jw
    mov rsi, str_tool_def
    mov rdx, str_tool_def_len
    call jw_raw
    mov rdi, prov_jw
    call jw_arr_close

    ; "messages": [...]
    mov rdi, prov_jw
    call jw_comma
    extern str_j_messages, str_j_messages_len
    mov rdi, prov_jw
    mov rsi, str_j_messages
    mov rdx, str_j_messages_len
    call jw_key
    mov rdi, prov_jw
    call jw_arr_open

    ; Serialize each message
    xor r14, r14             ; message index
.msg_loop:
    cmp r14, r13
    jge .msg_done

    ; Add comma between messages
    test r14, r14
    jz .no_msg_comma
    mov rdi, prov_jw
    call jw_comma
.no_msg_comma:

    ; Get message pointer
    imul rax, r14, MESSAGE_SIZE
    lea r15, [r12 + rax]

    ; Serialize message
    mov rdi, prov_jw
    mov rsi, r15
    call prov_serialize_message

    inc r14
    jmp .msg_loop

.msg_done:
    mov rdi, prov_jw
    call jw_arr_close

    ; Close top-level object
    mov rdi, prov_jw
    call jw_obj_close

    ; Get result
    mov rdi, prov_jw
    call jw_get_result
    test rax, rax
    jz .send_err

    mov r12, rax             ; body ptr
    mov r13, rdx             ; body len

    ; ── Connect TLS ──────────────────────────────────────────────
    extern str_api_host, str_api_port
    mov rdi, prov_tls
    mov rsi, str_api_host
    mov rdx, str_api_port
    call tls_connect
    test rax, rax
    js .send_err

    ; ── Send HTTP request ────────────────────────────────────────
    mov rdi, prov_tls
    mov rsi, r12
    mov rdx, r13
    call http_request

    ; Save status code
    mov r14, rax

    ; ── Close TLS ────────────────────────────────────────────────
    mov rdi, prov_tls
    call tls_close

    ; Check status
    cmp r14, 200
    jne .api_err

    ; ── Parse response JSON ──────────────────────────────────────
    call http_get_response_body
    test rax, rax
    jz .send_err

    mov rdi, [prov_arena]
    mov rsi, rax             ; body
    ; rdx already has body len
    call json_parse

    ; rax = parsed json_node or 0

    mov rsp, rbp
    pop rbp
    restore_regs rbx, r12, r13, r14, r15
    ret

.api_err:
    ; Print error with status code
    extern str_err_api, str_err_api_len
    mov rdi, str_err_api
    mov rsi, str_err_api_len
    call io_write_stderr

    ; Print raw error body to stderr
    call http_get_response_body
    test rax, rax
    jz .send_err
    mov rdi, rax
    mov rsi, rdx
    call io_write_stderr
    ; Print newline
    extern str_newline, str_newline_len
    mov rdi, str_newline
    mov rsi, str_newline_len
    call io_write_stderr

    ; Return NULL (error)
    xor eax, eax
    mov rsp, rbp
    pop rbp
    restore_regs rbx, r12, r13, r14, r15
    ret

.send_err:
    xor eax, eax
    mov rsp, rbp
    pop rbp
    restore_regs rbx, r12, r13, r14, r15
    ret

; ── prov_serialize_message(jw_state, message_ptr) ────────────────
; rdi = jw_state ptr, rsi = message ptr
; Internal helper to serialize one message to JSON
prov_serialize_message:
    save_regs rbx, r12
    mov rbx, rdi             ; jw_state
    mov r12, rsi             ; message

    mov rdi, rbx
    call jw_obj_open

    ; "role": "user"/"assistant"/"tool"
    extern str_j_role, str_j_role_len
    mov rdi, rbx
    mov rsi, str_j_role
    mov rdx, str_j_role_len
    call jw_key

    mov rax, [r12 + message.role]
    cmp rax, ROLE_USER
    je .role_user
    cmp rax, ROLE_ASSISTANT
    je .role_assistant
    cmp rax, ROLE_TOOL
    je .role_tool
    jmp .role_user           ; fallback

.role_user:
    extern str_j_user, str_j_user_len
    mov rdi, rbx
    mov rsi, str_j_user
    mov rdx, str_j_user_len
    call jw_str
    jmp .role_done

.role_assistant:
    extern str_j_assistant, str_j_assistant_len
    mov rdi, rbx
    mov rsi, str_j_assistant
    mov rdx, str_j_assistant_len
    call jw_str
    jmp .role_done

.role_tool:
    ; For tool results, role is "user"
    mov rdi, rbx
    mov rsi, str_j_user
    mov rdx, str_j_user_len
    call jw_str
    jmp .role_done

.role_done:
    ; "content": ...
    mov rdi, rbx
    call jw_comma

    ; Check if this message has raw content blocks (assistant with tool_use)
    cmp qword [r12 + message.content_blocks], 0
    jne .raw_content_blocks

    ; Check if this is a tool result
    cmp qword [r12 + message.role], ROLE_TOOL
    je .tool_result_content

    ; Simple text content
    extern str_j_content, str_j_content_len
    mov rdi, rbx
    mov rsi, str_j_content
    mov rdx, str_j_content_len
    call jw_key

    mov rdi, rbx
    mov rsi, [r12 + message.content]
    mov rdx, [r12 + message.content_len]
    call jw_str

    jmp .msg_close

.raw_content_blocks:
    ; Write raw content blocks JSON
    extern str_j_content, str_j_content_len
    mov rdi, rbx
    mov rsi, str_j_content
    mov rdx, str_j_content_len
    call jw_key

    mov rdi, rbx
    mov rsi, [r12 + message.content_blocks]
    mov rdx, [r12 + message.content_blocks_len]
    call jw_raw

    jmp .msg_close

.tool_result_content:
    ; Tool results use content array format:
    ; "content": [{"type":"tool_result","tool_use_id":"...","content":"..."}]
    extern str_j_content, str_j_content_len
    mov rdi, rbx
    mov rsi, str_j_content
    mov rdx, str_j_content_len
    call jw_key

    mov rdi, rbx
    call jw_arr_open

    mov rdi, rbx
    call jw_obj_open

    ; "type": "tool_result"
    extern str_j_type, str_j_type_len
    mov rdi, rbx
    mov rsi, str_j_type
    mov rdx, str_j_type_len
    call jw_key
    extern str_j_tool_result, str_j_tool_result_len
    mov rdi, rbx
    mov rsi, str_j_tool_result
    mov rdx, str_j_tool_result_len
    call jw_str

    ; "tool_use_id": "..."
    mov rdi, rbx
    call jw_comma
    extern str_j_tool_use_id, str_j_tool_use_id_len
    mov rdi, rbx
    mov rsi, str_j_tool_use_id
    mov rdx, str_j_tool_use_id_len
    call jw_key
    mov rdi, rbx
    mov rsi, [r12 + message.tool_call_id]
    mov rdi, rsi
    push rbx
    call str_strlen
    pop rbx
    mov rdx, rax
    mov rsi, [r12 + message.tool_call_id]
    mov rdi, rbx
    call jw_str

    ; "content": "output..."
    mov rdi, rbx
    call jw_comma
    mov rdi, rbx
    mov rsi, str_j_content
    mov rdx, str_j_content_len
    call jw_key
    mov rdi, rbx
    mov rsi, [r12 + message.content]
    mov rdx, [r12 + message.content_len]
    call jw_str

    mov rdi, rbx
    call jw_obj_close

    mov rdi, rbx
    call jw_arr_close

.msg_close:
    mov rdi, rbx
    call jw_obj_close

    restore_regs rbx, r12
    ret

; ── External dependencies ────────────────────────────────────────
extern jw_init, jw_obj_open, jw_obj_close, jw_arr_open, jw_arr_close
extern jw_key, jw_str, jw_int, jw_bool, jw_raw, jw_comma, jw_colon
extern jw_get_result
extern tls_connect, tls_close
extern http_request, http_get_response_body
extern json_parse, json_get, json_string_ptr, json_array_get, json_array_count
extern io_write_stderr, io_write_stdout
extern str_strlen, str_strcmp, str_memcpy
