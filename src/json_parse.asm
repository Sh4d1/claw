; json_parse.asm - Recursive-descent JSON parser (arena-allocated nodes)

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

DEFAULT REL

section .bss
    jp_arena:  resq 1       ; pointer to arena for allocations
    jp_input:  resq 1       ; pointer to input string
    jp_pos:    resq 1       ; current parse position
    jp_len:    resq 1       ; input length

section .text

; ── json_parse(arena_ptr, input, len) ────────────────────────────
; rdi = arena ptr, rsi = input string, rdx = length
; returns: ptr to root json_node, or 0 on error
global json_parse
json_parse:
    save_regs rbx, r12
    mov [jp_arena], rdi
    mov [jp_input], rsi
    mov qword [jp_pos], 0
    mov [jp_len], rdx

    call jp_skip_ws
    call jp_parse_value

    restore_regs rbx, r12
    ret

; ── json_get(obj_node, key_str) ──────────────────────────────────
; rdi = ptr to json_node (must be JSON_OBJECT), rsi = null-terminated key
; returns: ptr to value json_node, or 0 if not found
global json_get
json_get:
    save_regs rbx, r12, r13, r14
    mov rbx, rdi             ; obj node
    mov r12, rsi             ; key

    ; Verify it's an object
    cmp qword [rbx + json_node.type], JSON_OBJECT
    jne .get_fail

    mov r13, [rbx + json_node.val_a]  ; keys array (char**)
    mov r14, [rbx + json_node.val_b]  ; vals array (json_node*)
    mov rcx, [rbx + json_node.val_c]  ; count

    xor r8, r8               ; index
.get_loop:
    cmp r8, rcx
    jge .get_fail

    ; Compare key
    push rcx
    push r8
    mov rdi, [r13 + r8 * 8]  ; keys[i]
    mov rsi, r12
    call str_strcmp
    pop r8
    pop rcx
    test eax, eax
    jz .get_found
    inc r8
    jmp .get_loop

.get_found:
    ; Return &vals[i]
    imul rax, r8, JSON_NODE_SIZE
    add rax, r14
    restore_regs rbx, r12, r13, r14
    ret

.get_fail:
    xor eax, eax
    restore_regs rbx, r12, r13, r14
    ret

; ── json_array_get(arr_node, index) ──────────────────────────────
; rdi = ptr to json_node (JSON_ARRAY), rsi = index
; returns: ptr to element json_node, or 0 if out of bounds
global json_array_get
json_array_get:
    cmp qword [rdi + json_node.type], JSON_ARRAY
    jne .aget_fail
    cmp rsi, [rdi + json_node.val_b]  ; count
    jge .aget_fail

    imul rax, rsi, JSON_NODE_SIZE
    add rax, [rdi + json_node.val_a]  ; items
    ret
.aget_fail:
    xor eax, eax
    ret

; ── json_array_count(arr_node) ───────────────────────────────────
; rdi = ptr to json_node (JSON_ARRAY)
; returns: count, or 0 if not array
global json_array_count
json_array_count:
    cmp qword [rdi + json_node.type], JSON_ARRAY
    jne .cnt_zero
    mov rax, [rdi + json_node.val_b]
    ret
.cnt_zero:
    xor eax, eax
    ret

; ── json_string_ptr(node) ────────────────────────────────────────
; rdi = ptr to json_node (JSON_STRING)
; returns: ptr to string data in rax, length in rdx
global json_string_ptr
json_string_ptr:
    cmp qword [rdi + json_node.type], JSON_STRING
    jne .sptr_fail
    mov rax, [rdi + json_node.val_a]
    mov rdx, [rdi + json_node.val_b]
    ret
.sptr_fail:
    xor eax, eax
    xor edx, edx
    ret

; ══════════════════════════════════════════════════════════════════
; Internal parser functions
; ══════════════════════════════════════════════════════════════════

; ── Allocate a json_node from arena ──────────────────────────────
jp_alloc_node:
    mov rdi, [jp_arena]
    mov rsi, JSON_NODE_SIZE
    call arena_alloc
    ret

; ── Current char (or 0 if past end) ─────────────────────────────
jp_peek:
    mov rax, [jp_pos]
    cmp rax, [jp_len]
    jge .peek_eof
    mov rcx, [jp_input]
    movzx eax, byte [rcx + rax]
    ret
.peek_eof:
    xor eax, eax
    ret

; ── Advance position by 1 ───────────────────────────────────────
jp_advance:
    inc qword [jp_pos]
    ret

; ── Skip whitespace ──────────────────────────────────────────────
jp_skip_ws:
.loop:
    call jp_peek
    cmp al, ' '
    je .skip
    cmp al, 9          ; tab
    je .skip
    cmp al, 10         ; newline
    je .skip
    cmp al, 13         ; CR
    je .skip
    ret
.skip:
    call jp_advance
    jmp .loop

; ── Parse value (dispatches by first char) ───────────────────────
jp_parse_value:
    call jp_skip_ws
    call jp_peek

    cmp al, '"'
    je jp_parse_string
    cmp al, '{'
    je jp_parse_object
    cmp al, '['
    je jp_parse_array
    cmp al, 't'
    je jp_parse_true
    cmp al, 'f'
    je jp_parse_false
    cmp al, 'n'
    je jp_parse_null
    ; Must be a number (digit or -)
    cmp al, '-'
    je jp_parse_number
    cmp al, '0'
    jb .parse_err
    cmp al, '9'
    ja .parse_err
    jmp jp_parse_number

.parse_err:
    xor eax, eax
    ret

; ── Parse string (with escape decoding) ──────────────────────────
jp_parse_string:
    save_regs rbx, r12, r13, r14, r15
    call jp_advance          ; skip opening '"'

    ; Record start of string content
    mov r12, [jp_pos]        ; start pos

    ; ── Pass 1: scan for closing quote to find raw length ───────
.str_scan:
    call jp_peek
    test al, al
    jz .str_err
    cmp al, '"'
    je .str_scan_done
    cmp al, '\'
    jne .str_scan_normal
    ; Backslash: skip it and the next char
    call jp_advance
    call jp_advance
    jmp .str_scan
.str_scan_normal:
    call jp_advance
    jmp .str_scan

.str_scan_done:
    ; jp_pos is at closing quote
    mov r13, [jp_pos]
    sub r13, r12             ; raw length

    ; Allocate node
    call jp_alloc_node
    test rax, rax
    jz .str_err
    mov rbx, rax

    ; Allocate buffer (raw_len + 1 is always >= decoded length + null)
    mov rdi, [jp_arena]
    lea rsi, [r13 + 1]
    call arena_alloc
    test rax, rax
    jz .str_err
    mov r14, rax             ; decoded buffer

    ; ── Pass 2: decode escapes from input into buffer ───────────
    mov rsi, [jp_input]
    add rsi, r12             ; source = start of string data
    lea rcx, [rsi + r13]     ; source end
    xor r15, r15             ; decoded length

.str_dec:
    cmp rsi, rcx
    jge .str_dec_done
    movzx eax, byte [rsi]
    inc rsi
    cmp al, '\'
    je .str_dec_esc
    ; Normal character
    mov [r14 + r15], al
    inc r15
    jmp .str_dec

.str_dec_esc:
    ; Read escaped char
    cmp rsi, rcx
    jge .str_dec_done
    movzx eax, byte [rsi]
    inc rsi
    cmp al, 'n'
    je .str_dec_n
    cmp al, 'r'
    je .str_dec_r
    cmp al, 't'
    je .str_dec_t
    cmp al, 'b'
    je .str_dec_b
    cmp al, 'f'
    je .str_dec_f
    cmp al, 'u'
    je .str_dec_u
    ; For \", \\, \/ and anything else: emit the char after backslash
    mov [r14 + r15], al
    inc r15
    jmp .str_dec

.str_dec_n:
    mov byte [r14 + r15], 10
    inc r15
    jmp .str_dec
.str_dec_r:
    mov byte [r14 + r15], 13
    inc r15
    jmp .str_dec
.str_dec_t:
    mov byte [r14 + r15], 9
    inc r15
    jmp .str_dec
.str_dec_b:
    mov byte [r14 + r15], 8
    inc r15
    jmp .str_dec
.str_dec_f:
    mov byte [r14 + r15], 12
    inc r15
    jmp .str_dec
.str_dec_u:
    ; \uXXXX - emit '?' placeholder, skip 4 hex digits
    mov byte [r14 + r15], '?'
    inc r15
    add rsi, 4
    jmp .str_dec

.str_dec_done:
    ; Null-terminate
    mov byte [r14 + r15], 0

    ; Fill in node
    mov qword [rbx + json_node.type], JSON_STRING
    mov [rbx + json_node.val_a], r14      ; decoded string ptr
    mov [rbx + json_node.val_b], r15      ; decoded length

    call jp_advance          ; skip closing '"'

    mov rax, rbx
    restore_regs rbx, r12, r13, r14, r15
    ret

.str_err:
    xor eax, eax
    restore_regs rbx, r12, r13, r14, r15
    ret

; ── Parse number (integer only) ──────────────────────────────────
jp_parse_number:
    save_regs rbx, r12
    mov r12, [jp_pos]        ; start pos (callee-saved)

    ; Check for negative
    call jp_peek
    cmp al, '-'
    jne .num_digits
    call jp_advance

.num_digits:
    ; Consume digits
.num_loop:
    call jp_peek
    cmp al, '0'
    jb .num_end
    cmp al, '9'
    ja .num_check_frac
    call jp_advance
    jmp .num_loop

.num_check_frac:
    ; Skip fractional part and exponent (don't parse, just skip)
    cmp al, '.'
    jne .num_end
    call jp_advance
.frac_loop:
    call jp_peek
    cmp al, '0'
    jb .num_check_exp
    cmp al, '9'
    ja .num_check_exp
    call jp_advance
    jmp .frac_loop
.num_check_exp:
    cmp al, 'e'
    je .skip_exp
    cmp al, 'E'
    jne .num_end
.skip_exp:
    call jp_advance
    call jp_peek
    cmp al, '+'
    je .exp_sign
    cmp al, '-'
    jne .exp_digits
.exp_sign:
    call jp_advance
.exp_digits:
    call jp_peek
    cmp al, '0'
    jb .num_end
    cmp al, '9'
    ja .num_end
    call jp_advance
    jmp .exp_digits

.num_end:
    ; Parse integer value from start to current pos
    ; Create temp null-terminated copy on stack
    mov rcx, [jp_pos]
    sub rcx, r12             ; length
    cmp rcx, 20
    ja .num_err              ; too long

    ; Copy to stack buffer
    sub rsp, 32
    mov rdi, rsp
    mov rsi, [jp_input]
    add rsi, r12
    mov rdx, rcx
    push rcx
    call str_memcpy
    pop rcx
    mov byte [rsp + rcx], 0

    ; Parse with atoi
    mov rdi, rsp
    call str_atoi
    mov rbx, rax             ; save value (callee-saved)
    add rsp, 32

    ; Allocate node
    call jp_alloc_node
    test rax, rax
    jz .num_err
    mov qword [rax + json_node.type], JSON_NUMBER
    mov [rax + json_node.val_a], rbx

    restore_regs rbx, r12
    ret

.num_err:
    xor eax, eax
    restore_regs rbx, r12
    ret

; ── Parse true ───────────────────────────────────────────────────
jp_parse_true:
    ; Expect "true"
    mov rcx, 4
.t_skip:
    call jp_advance
    dec rcx
    jnz .t_skip

    call jp_alloc_node
    test rax, rax
    jz .err
    mov qword [rax + json_node.type], JSON_BOOL
    mov qword [rax + json_node.val_a], 1
    ret
.err:
    xor eax, eax
    ret

; ── Parse false ──────────────────────────────────────────────────
jp_parse_false:
    mov rcx, 5
.f_skip:
    call jp_advance
    dec rcx
    jnz .f_skip

    call jp_alloc_node
    test rax, rax
    jz .err
    mov qword [rax + json_node.type], JSON_BOOL
    mov qword [rax + json_node.val_a], 0
    ret
.err:
    xor eax, eax
    ret

; ── Parse null ───────────────────────────────────────────────────
jp_parse_null:
    mov rcx, 4
.n_skip:
    call jp_advance
    dec rcx
    jnz .n_skip

    call jp_alloc_node
    test rax, rax
    jz .null_err
    mov qword [rax + json_node.type], JSON_NULL
    ret
.null_err:
    xor eax, eax
    ret

; ── Parse array ──────────────────────────────────────────────────
jp_parse_array:
    save_regs rbx, r12, r13, r14
    call jp_advance          ; skip '['
    call jp_skip_ws

    ; Allocate temp storage for items (max 256)
    mov rdi, [jp_arena]
    mov rsi, 256 * JSON_NODE_SIZE
    call arena_alloc
    test rax, rax
    jz .arr_err
    mov r12, rax             ; items buffer
    xor r13, r13             ; count

    ; Check for empty array
    call jp_peek
    cmp al, ']'
    je .arr_close

.arr_loop:
    cmp r13, 256
    jge .arr_err

    ; Parse element
    call jp_parse_value
    test rax, rax
    jz .arr_err

    ; Copy node into items array (JSON_NODE_SIZE bytes per element)
    push rax
    imul rdi, r13, JSON_NODE_SIZE
    add rdi, r12
    mov rsi, rax
    mov rdx, JSON_NODE_SIZE
    call str_memcpy
    pop rax
    inc r13

    call jp_skip_ws
    call jp_peek
    cmp al, ','
    jne .arr_check_close
    call jp_advance          ; skip comma
    call jp_skip_ws
    jmp .arr_loop

.arr_check_close:
    cmp al, ']'
    jne .arr_err

.arr_close:
    call jp_advance          ; skip ']'

    ; Allocate the array node
    call jp_alloc_node
    test rax, rax
    jz .arr_err

    mov qword [rax + json_node.type], JSON_ARRAY
    mov [rax + json_node.val_a], r12       ; items ptr
    mov [rax + json_node.val_b], r13       ; count

    restore_regs rbx, r12, r13, r14
    ret

.arr_err:
    xor eax, eax
    restore_regs rbx, r12, r13, r14
    ret

; ── Parse object ─────────────────────────────────────────────────
jp_parse_object:
    save_regs rbx, r12, r13, r14, r15
    call jp_advance          ; skip '{'
    call jp_skip_ws

    ; Allocate temp storage for keys (max 128 pointers)
    mov rdi, [jp_arena]
    mov rsi, 128 * 8
    call arena_alloc
    test rax, rax
    jz .obj_err
    mov r12, rax             ; keys array (char**)

    ; Allocate temp storage for values (max 128 nodes)
    mov rdi, [jp_arena]
    mov rsi, 128 * JSON_NODE_SIZE
    call arena_alloc
    test rax, rax
    jz .obj_err
    mov r13, rax             ; vals array (json_node*)

    xor r14, r14             ; count

    ; Check for empty object
    call jp_peek
    cmp al, '}'
    je .obj_close

.obj_loop:
    cmp r14, 128
    jge .obj_err

    call jp_skip_ws

    ; Parse key (must be string)
    call jp_peek
    cmp al, '"'
    jne .obj_err

    call jp_parse_string
    test rax, rax
    jz .obj_err

    ; Store key string pointer
    mov rcx, [rax + json_node.val_a]
    mov [r12 + r14 * 8], rcx

    ; Expect ':'
    call jp_skip_ws
    call jp_peek
    cmp al, ':'
    jne .obj_err
    call jp_advance
    call jp_skip_ws

    ; Parse value
    call jp_parse_value
    test rax, rax
    jz .obj_err

    ; Copy value node into vals array
    imul rdi, r14, JSON_NODE_SIZE
    add rdi, r13
    mov rsi, rax
    mov rdx, JSON_NODE_SIZE
    push rax
    call str_memcpy
    pop rax
    inc r14

    call jp_skip_ws
    call jp_peek
    cmp al, ','
    jne .obj_check_close
    call jp_advance
    call jp_skip_ws
    jmp .obj_loop

.obj_check_close:
    cmp al, '}'
    jne .obj_err

.obj_close:
    call jp_advance          ; skip '}'

    ; Allocate the object node
    call jp_alloc_node
    test rax, rax
    jz .obj_err

    mov qword [rax + json_node.type], JSON_OBJECT
    mov [rax + json_node.val_a], r12       ; keys
    mov [rax + json_node.val_b], r13       ; vals
    mov [rax + json_node.val_c], r14       ; count

    restore_regs rbx, r12, r13, r14, r15
    ret

.obj_err:
    xor eax, eax
    restore_regs rbx, r12, r13, r14, r15
    ret

; ── External dependencies ────────────────────────────────────────
extern arena_alloc, arena_dup
extern str_strcmp, str_memcpy, str_atoi
