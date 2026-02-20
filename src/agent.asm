; agent.asm - Agent loop: message history, tool dispatch, iteration

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

DEFAULT REL

section .bss
    agent_arena:     resq 1           ; ptr to arena
    agent_config:    resq 1           ; ptr to config
    agent_messages:  resb MESSAGE_SIZE * MAX_MESSAGES
    agent_msg_count: resq 1
    agent_tool_buf:  resb TOOL_CALL_SIZE * MAX_TOOL_CALLS
    agent_cb_buf:    resb 4096        ; buffer for serializing content blocks
    agent_cb_jw:     resb JW_STATE_SIZE

section .text

; ── agent_init(arena_ptr, config_ptr) ────────────────────────────
; rdi = arena ptr, rsi = config ptr
global agent_init
agent_init:
    mov [agent_arena], rdi
    mov [agent_config], rsi
    mov qword [agent_msg_count], 0

    ; Initialize provider
    call provider_init
    ret

; ── agent_reset() ────────────────────────────────────────────────
; Clears conversation history
global agent_reset
agent_reset:
    mov qword [agent_msg_count], 0

    ; Reset arena
    mov rdi, [agent_arena]
    call arena_reset
    ret

; ── agent_send_message(text, text_len) ───────────────────────────
; rdi = user message text, rsi = text length
; Sends message through agent loop (with tool execution)
global agent_send_message
agent_send_message:
    save_regs rbx, r12, r13, r14, r15
    proc_enter 64

    mov r12, rdi             ; text
    mov r13, rsi             ; text_len

    ; ── Add user message to history ──────────────────────────────
    mov rax, [agent_msg_count]
    cmp rax, MAX_MESSAGES - 2   ; leave room for assistant + tool
    jge .compact_history

.add_user:
    mov rax, [agent_msg_count]
    imul rcx, rax, MESSAGE_SIZE
    lea rbx, [agent_messages + rcx]

    ; Zero out the message
    mov rdi, rbx
    xor rsi, rsi
    mov rdx, MESSAGE_SIZE
    call str_memset

    mov qword [rbx + message.role], ROLE_USER
    mov [rbx + message.content], r12
    mov [rbx + message.content_len], r13
    inc qword [agent_msg_count]

    ; ── Agent loop (tool iterations) ─────────────────────────────
    xor r14, r14             ; iteration count

.agent_loop:
    cmp r14, MAX_TOOL_ITERATIONS
    jge .max_iterations

    ; Print thinking indicator
    extern str_thinking, str_thinking_len
    mov rdi, str_thinking
    mov rsi, str_thinking_len
    call io_write_stderr

    ; Send to provider
    extern str_system_prompt, str_system_prompt_len
    mov rdi, agent_messages
    mov rsi, [agent_msg_count]
    mov rdx, str_system_prompt
    mov rcx, str_system_prompt_len
    call provider_send

    ; Check response
    test rax, rax
    jz .api_error
    mov r15, rax             ; response json_node

    ; ── Check for error in response ──────────────────────────────
    extern str_j_error, str_j_error_len
    mov rdi, r15
    mov rsi, str_j_error
    call json_get
    test rax, rax
    jnz .api_error_resp

    ; ── Extract stop_reason ──────────────────────────────────────
    extern str_j_stop_reason, str_j_stop_reason_len
    mov rdi, r15
    mov rsi, str_j_stop_reason
    call json_get
    test rax, rax
    jz .api_error

    mov rdi, rax
    call json_string_ptr
    mov [rbp - 8], rax       ; stop_reason ptr
    mov [rbp - 16], rdx      ; stop_reason len

    ; ── Extract content blocks ───────────────────────────────────
    extern str_j_content, str_j_content_len
    mov rdi, r15
    mov rsi, str_j_content
    call json_get
    test rax, rax
    jz .api_error
    mov rbx, rax             ; content array node

    ; ── Serialize content blocks for assistant message replay ────
    mov rdi, agent_cb_jw
    mov rsi, agent_cb_buf
    mov rdx, 4095
    call jw_init
    mov rdi, agent_cb_jw
    mov rsi, rbx
    call jw_node
    mov rdi, agent_cb_jw
    call jw_get_result
    mov [rbp - 48], rax      ; serialized content blocks ptr
    mov [rbp - 56], rdx      ; serialized content blocks len

    ; ── Process content blocks ───────────────────────────────────
    mov rdi, rbx
    call json_array_count
    mov r13, rax             ; block count

    xor r12, r12             ; block index
    xor r8, r8               ; tool_call count for this response

.block_loop:
    cmp r12, r13
    jge .blocks_done

    ; Get content[i]
    mov rdi, rbx
    mov rsi, r12
    call json_array_get
    test rax, rax
    jz .next_block
    push rax                 ; save block node

    ; Get type
    extern str_j_type, str_j_type_len
    mov rdi, rax
    mov rsi, str_j_type
    call json_get
    test rax, rax
    jz .skip_block

    mov rdi, rax
    call json_string_ptr
    ; rax = type string ptr, rdx = type len

    ; Re-fetch type string (clobbered by calls above)
    pop rcx                  ; restore block node
    push rcx
    mov rdi, rcx             ; block node
    mov rsi, str_j_type
    call json_get
    mov rdi, rax
    call json_string_ptr

    ; Is it "text"?
    extern str_j_text, str_j_text_len
    cmp rdx, 4
    jne .check_tool_use
    mov rdi, rax
    mov rsi, str_j_text
    mov rdx, 4
    call str_memcmp
    test eax, eax
    jnz .check_tool_use2

    ; ── Text block: print it ─────────────────────────────────────
    pop rax                  ; block node
    push rax
    mov rdi, rax
    mov rsi, str_j_text
    call json_get
    test rax, rax
    jz .skip_block

    mov rdi, rax
    call json_string_ptr
    ; rax = text ptr, rdx = text len
    mov rdi, rax
    mov rsi, rdx
    call io_write_stdout

    ; Print newline
    extern str_newline, str_newline_len
    mov rdi, str_newline
    mov rsi, str_newline_len
    call io_write_stdout

    jmp .skip_block

.check_tool_use:
.check_tool_use2:
    ; Is it "tool_use"?
    pop rax                  ; block node
    push rax
    mov rdi, rax
    mov rsi, str_j_type
    call json_get
    mov rdi, rax
    call json_string_ptr

    extern str_j_tool_use, str_j_tool_use_len
    cmp rdx, str_j_tool_use_len
    jne .skip_block
    mov rdi, rax
    mov rsi, str_j_tool_use
    mov rdx, str_j_tool_use_len
    call str_memcmp
    test eax, eax
    jnz .skip_block

    ; ── Tool use block ───────────────────────────────────────────
    pop rax                  ; block node
    push rax
    mov [rbp - 24], rax      ; save tool_use block

    ; Extract tool id
    extern str_j_id
    mov rdi, rax
    mov rsi, str_j_id
    call json_get
    test rax, rax
    jz .skip_block
    mov rdi, rax
    call json_string_ptr
    mov [rbp - 32], rax      ; tool_use_id ptr

    ; Extract tool name
    extern str_j_name
    mov rdi, [rbp - 24]
    mov rsi, str_j_name
    call json_get
    test rax, rax
    jz .skip_block
    mov rdi, rax
    call json_string_ptr
    ; rax = name ptr

    ; Check if it's "shell"
    extern str_tool_shell, str_tool_shell_len
    mov rdi, rax
    mov rsi, str_tool_shell
    call str_strcmp
    test eax, eax
    jnz .skip_block          ; unknown tool

    ; Extract command from input
    extern str_j_input
    mov rdi, [rbp - 24]
    mov rsi, str_j_input
    call json_get
    test rax, rax
    jz .skip_block

    ; input is an object, get "command" field
    extern str_j_command
    mov rdi, rax
    mov rsi, str_j_command
    call json_get
    test rax, rax
    jz .skip_block

    mov rdi, rax
    call json_string_ptr
    ; rax = command string, rdx = command len

    ; Execute shell command
    push rdx
    push rax
    ; Null-terminate command (it should already be from arena_dup)
    mov rdi, rax
    mov rsi, rdx
    xor rdx, rdx
    xor rcx, rcx
    call tool_shell_exec
    mov [rbp - 40], rax      ; exit code
    pop rax
    pop rdx

    ; Get shell output
    call tool_shell_get_output
    ; rax = output ptr, rdx = output len

    ; ── Add assistant message + tool result to history ────────────
    push rax
    push rdx
    mov rcx, [agent_msg_count]
    cmp rcx, MAX_MESSAGES - 2
    jge .skip_tool_add

    ; Assistant message
    imul rcx, rcx, MESSAGE_SIZE
    lea rdi, [agent_messages + rcx]
    push rdi
    mov rsi, rdi
    mov rdi, rsi
    xor esi, esi
    mov rdx, MESSAGE_SIZE
    call str_memset
    pop rdi
    mov qword [rdi + message.role], ROLE_ASSISTANT

    ; Store serialized content blocks (includes tool_use blocks)
    mov rax, [rbp - 48]
    mov [rdi + message.content_blocks], rax
    mov rax, [rbp - 56]
    mov [rdi + message.content_blocks_len], rax

    inc qword [agent_msg_count]

    ; Tool result message
    pop rdx                  ; output len
    pop rax                  ; output ptr

    mov rcx, [agent_msg_count]
    imul rcx, rcx, MESSAGE_SIZE
    lea rdi, [agent_messages + rcx]
    push rdi
    push rax
    push rdx
    mov rsi, rdi
    mov rdi, rsi
    xor esi, esi
    mov rdx, MESSAGE_SIZE
    call str_memset
    pop rdx
    pop rax
    pop rdi

    mov qword [rdi + message.role], ROLE_TOOL
    mov [rdi + message.content], rax
    mov [rdi + message.content_len], rdx
    mov rax, [rbp - 32]
    mov [rdi + message.tool_call_id], rax

    inc qword [agent_msg_count]

    ; Continue agent loop
    pop rax                  ; clean stack (block node)
    inc r14
    jmp .agent_loop

.skip_tool_add:
    pop rdx
    pop rax

.skip_block:
    pop rax                  ; clean stack (block node)
.next_block:
    inc r12
    jmp .block_loop

.blocks_done:
    ; ── Check if we need to continue (tool_use stop reason) ──────
    mov rax, [rbp - 8]       ; stop_reason ptr
    mov rdx, [rbp - 16]      ; stop_reason len
    test rax, rax
    jz .done

    ; Check if stop_reason is "tool_use"
    extern str_j_tool_use_sr, str_j_tool_use_sr_len
    cmp rdx, str_j_tool_use_sr_len
    jne .done
    mov rdi, rax
    mov rsi, str_j_tool_use_sr
    mov rdx, str_j_tool_use_sr_len
    call str_memcmp
    test eax, eax
    jnz .done

    ; Tool use detected but blocks_done reached without executing
    ; This means all tool results are already queued
    ; The loop continues from .agent_loop above

.done:
    mov rsp, rbp
    pop rbp
    restore_regs rbx, r12, r13, r14, r15
    ret

.max_iterations:
    extern str_err_max_iter, str_err_max_iter_len
    mov rdi, str_err_max_iter
    mov rsi, str_err_max_iter_len
    call io_write_stderr
    jmp .done

.api_error:
    extern str_err_api, str_err_api_len
    mov rdi, str_err_api
    mov rsi, str_err_api_len
    call io_write_stderr
    jmp .done

.api_error_resp:
    jmp .api_error

.compact_history:
    ; Drop oldest messages, keep last 4
    mov rdi, agent_messages
    lea rsi, [agent_messages + (MAX_MESSAGES - 4) * MESSAGE_SIZE]
    mov rdx, 4 * MESSAGE_SIZE
    call str_memcpy
    mov qword [agent_msg_count], 4
    jmp .add_user

; ── External dependencies ────────────────────────────────────────
extern provider_init, provider_send
extern arena_reset
extern tool_shell_exec, tool_shell_get_output
extern json_get, json_string_ptr, json_array_get, json_array_count
extern io_write_stdout, io_write_stderr
extern str_memset, str_memcpy, str_memcmp, str_strlen, str_strcmp, str_itoa
extern jw_init, jw_node, jw_get_result
