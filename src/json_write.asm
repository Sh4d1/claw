; json_write.asm - Buffer-based JSON builder with escaping

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .text

; ══════════════════════════════════════════════════════════════════
; JSON Writer - builds JSON into a pre-allocated buffer
; All functions take rdi = ptr to jw_state
; ══════════════════════════════════════════════════════════════════

; ── jw_init(state, buf, cap) ─────────────────────────────────────
; rdi = jw_state ptr, rsi = buffer, rdx = capacity
global jw_init
jw_init:
    mov [rdi + jw_state.buf], rsi
    mov [rdi + jw_state.cap], rdx
    mov qword [rdi + jw_state.pos], 0
    mov qword [rdi + jw_state.err], 0
    ret

; ── Internal: append byte ────────────────────────────────────────
; rdi = jw_state, sil = byte
jw_byte:
    cmp qword [rdi + jw_state.err], 0
    jnz .skip
    mov rax, [rdi + jw_state.pos]
    cmp rax, [rdi + jw_state.cap]
    jge .overflow
    mov rcx, [rdi + jw_state.buf]
    mov [rcx + rax], sil
    inc qword [rdi + jw_state.pos]
.skip:
    ret
.overflow:
    mov qword [rdi + jw_state.err], 1
    ret

; ── Internal: append bytes ───────────────────────────────────────
; rdi = jw_state, rsi = data, rdx = len
jw_bytes:
    save_regs rbx, r12, r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    cmp qword [rbx + jw_state.err], 0
    jnz .done

    mov rax, [rbx + jw_state.pos]
    add rax, r13
    cmp rax, [rbx + jw_state.cap]
    ja .overflow

    ; memcpy
    mov rdi, [rbx + jw_state.buf]
    add rdi, [rbx + jw_state.pos]
    mov rsi, r12
    mov rdx, r13
    call str_memcpy

    add [rbx + jw_state.pos], r13

.done:
    restore_regs rbx, r12, r13
    ret
.overflow:
    mov qword [rbx + jw_state.err], 1
    restore_regs rbx, r12, r13
    ret

; ── jw_obj_open(state) ───────────────────────────────────────────
global jw_obj_open
jw_obj_open:
    mov sil, '{'
    jmp jw_byte

; ── jw_obj_close(state) ──────────────────────────────────────────
global jw_obj_close
jw_obj_close:
    mov sil, '}'
    jmp jw_byte

; ── jw_arr_open(state) ───────────────────────────────────────────
global jw_arr_open
jw_arr_open:
    mov sil, '['
    jmp jw_byte

; ── jw_arr_close(state) ──────────────────────────────────────────
global jw_arr_close
jw_arr_close:
    mov sil, ']'
    jmp jw_byte

; ── jw_comma(state) ──────────────────────────────────────────────
global jw_comma
jw_comma:
    mov sil, ','
    jmp jw_byte

; ── jw_colon(state) ──────────────────────────────────────────────
global jw_colon
jw_colon:
    mov sil, ':'
    jmp jw_byte

; ── jw_key(state, key, key_len) ──────────────────────────────────
; Writes "key": (quoted key followed by colon)
global jw_key
jw_key:
    save_regs rbx, r12, r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call jw_str

    mov rdi, rbx
    call jw_colon

    restore_regs rbx, r12, r13
    ret

; ── jw_str(state, str, len) ──────────────────────────────────────
; Writes a JSON-escaped string with quotes
global jw_str
jw_str:
    save_regs rbx, r12, r13, r14
    mov rbx, rdi             ; state
    mov r12, rsi             ; str
    mov r13, rdx             ; len

    ; Opening quote
    mov rdi, rbx
    mov sil, '"'
    call jw_byte

    ; Write characters with escaping
    xor r14, r14             ; index
.str_loop:
    cmp r14, r13
    jge .str_end

    movzx eax, byte [r12 + r14]

    cmp al, '"'
    je .esc_quote
    cmp al, '\'
    je .esc_backslash
    cmp al, 10              ; \n
    je .esc_n
    cmp al, 13              ; \r
    je .esc_r
    cmp al, 9               ; \t
    je .esc_t
    cmp al, 8               ; \b
    je .esc_b
    cmp al, 12              ; \f
    je .esc_f
    cmp al, 32              ; control chars
    jb .esc_unicode

    ; Normal character
    mov rdi, rbx
    mov sil, al
    call jw_byte
    inc r14
    jmp .str_loop

.esc_quote:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, '"'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_backslash:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_n:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, 'n'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_r:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, 'r'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_t:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, 't'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_b:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, 'b'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_f:
    mov rdi, rbx
    mov sil, '\'
    call jw_byte
    mov rdi, rbx
    mov sil, 'f'
    call jw_byte
    inc r14
    jmp .str_loop

.esc_unicode:
    ; Skip control chars below 0x20 with \u00XX
    ; For simplicity, just skip them
    inc r14
    jmp .str_loop

.str_end:
    ; Closing quote
    mov rdi, rbx
    mov sil, '"'
    call jw_byte

    restore_regs rbx, r12, r13, r14
    ret

; ── jw_int(state, value) ─────────────────────────────────────────
; rdi = state, rsi = signed 64-bit integer
global jw_int
jw_int:
    save_regs rbx
    mov rbx, rdi
    sub rsp, 32              ; itoa buffer

    mov rdi, rsi
    mov rsi, rsp
    call str_itoa
    mov rdx, rax             ; length

    mov rdi, rbx
    mov rsi, rsp
    call jw_bytes

    add rsp, 32
    restore_regs rbx
    ret

; ── jw_bool(state, value) ────────────────────────────────────────
; rdi = state, rsi = 0 (false) or 1 (true)
global jw_bool
jw_bool:
    test rsi, rsi
    jz .false
    ; true
    push rdi
    sub rsp, 8
    mov rsi, .s_true
    mov rdx, 4
    call jw_bytes
    add rsp, 8
    pop rdi
    ret
.false:
    push rdi
    sub rsp, 8
    mov rsi, .s_false
    mov rdx, 5
    call jw_bytes
    add rsp, 8
    pop rdi
    ret

section .rodata
.s_true:  db "true"
.s_false: db "false"
section .text

; ── jw_null(state) ───────────────────────────────────────────────
global jw_null
jw_null:
    mov rsi, .s_null
    mov rdx, 4
    jmp jw_bytes

section .rodata
.s_null: db "null"
section .text

; ── jw_raw(state, data, len) ─────────────────────────────────────
; Writes raw bytes without any escaping
global jw_raw
jw_raw:
    jmp jw_bytes

; ── jw_get_result(state) ─────────────────────────────────────────
; rdi = state
; returns: rax = buffer ptr, rdx = length, or rax=0 if error
global jw_get_result
jw_get_result:
    cmp qword [rdi + jw_state.err], 0
    jnz .err
    mov rax, [rdi + jw_state.buf]
    mov rdx, [rdi + jw_state.pos]
    ; Null-terminate if space
    mov rcx, [rdi + jw_state.pos]
    cmp rcx, [rdi + jw_state.cap]
    jge .no_null
    mov rsi, [rdi + jw_state.buf]
    mov byte [rsi + rcx], 0
.no_null:
    ret
.err:
    xor eax, eax
    xor edx, edx
    ret

; ── jw_node(state, node) ────────────────────────────────────────
; Recursively serializes a json_node tree
; rdi = jw_state, rsi = ptr to json_node
global jw_node
jw_node:
    save_regs rbx, r12, r13, r14
    mov rbx, rdi             ; state
    mov r12, rsi             ; node

    mov rax, [r12 + json_node.type]

    cmp rax, JSON_NULL
    je .node_null
    cmp rax, JSON_BOOL
    je .node_bool
    cmp rax, JSON_NUMBER
    je .node_number
    cmp rax, JSON_STRING
    je .node_string
    cmp rax, JSON_ARRAY
    je .node_array
    cmp rax, JSON_OBJECT
    je .node_object

    ; Unknown type - write null
    jmp .node_null

.node_null:
    mov rdi, rbx
    call jw_null
    jmp .node_done

.node_bool:
    mov rdi, rbx
    mov rsi, [r12 + json_node.val_a]
    call jw_bool
    jmp .node_done

.node_number:
    mov rdi, rbx
    mov rsi, [r12 + json_node.val_a]
    call jw_int
    jmp .node_done

.node_string:
    mov rdi, rbx
    mov rsi, [r12 + json_node.val_a]
    mov rdx, [r12 + json_node.val_b]
    call jw_str
    jmp .node_done

.node_array:
    mov rdi, rbx
    call jw_arr_open

    mov r13, [r12 + json_node.val_a]   ; items ptr
    mov r14, [r12 + json_node.val_b]   ; count
    xor rcx, rcx
.arr_ser_loop:
    cmp rcx, r14
    jge .arr_ser_done
    push rcx

    ; Comma between elements
    test rcx, rcx
    jz .arr_ser_no_comma
    mov rdi, rbx
    call jw_comma
.arr_ser_no_comma:

    ; Serialize element
    pop rcx
    push rcx
    imul rax, rcx, JSON_NODE_SIZE
    lea rsi, [r13 + rax]
    mov rdi, rbx
    call jw_node

    pop rcx
    inc rcx
    jmp .arr_ser_loop
.arr_ser_done:
    mov rdi, rbx
    call jw_arr_close
    jmp .node_done

.node_object:
    mov rdi, rbx
    call jw_obj_open

    mov r13, [r12 + json_node.val_a]   ; keys (char**)
    mov r14, [r12 + json_node.val_b]   ; vals (json_node*)
    mov rax, [r12 + json_node.val_c]   ; count
    push rax
    xor rcx, rcx
.obj_ser_loop:
    cmp rcx, [rsp]
    jge .obj_ser_done
    push rcx

    ; Comma between entries
    test rcx, rcx
    jz .obj_ser_no_comma
    mov rdi, rbx
    call jw_comma
.obj_ser_no_comma:

    ; Write key
    pop rcx
    push rcx
    mov rdi, [r13 + rcx * 8]    ; key string ptr
    call str_strlen
    pop rcx
    push rcx
    mov rdi, rbx
    mov rsi, [r13 + rcx * 8]
    mov rdx, rax
    call jw_key

    ; Write value
    pop rcx
    push rcx
    imul rax, rcx, JSON_NODE_SIZE
    lea rsi, [r14 + rax]
    mov rdi, rbx
    call jw_node

    pop rcx
    inc rcx
    jmp .obj_ser_loop
.obj_ser_done:
    add rsp, 8              ; pop count
    mov rdi, rbx
    call jw_obj_close

.node_done:
    restore_regs rbx, r12, r13, r14
    ret

; ── External dependencies ────────────────────────────────────────
extern str_memcpy, str_itoa, str_strlen
