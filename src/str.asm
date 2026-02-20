; str.asm - String utilities: strlen, memcpy, memcmp, strcmp, itoa, atoi, env_get

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .text

; ── str_strlen(s) ────────────────────────────────────────────────
; rdi = null-terminated string
; returns: length in rax (not counting null)
global str_strlen
str_strlen:
    xor rax, rax
.loop:
    cmp byte [rdi + rax], 0
    je .done
    inc rax
    jmp .loop
.done:
    ret

; ── str_memcpy(dst, src, len) ────────────────────────────────────
; rdi = dst, rsi = src, rdx = len
; returns: dst in rax
global str_memcpy
str_memcpy:
    mov rax, rdi         ; return dst
    mov rcx, rdx         ; count
    rep movsb
    ret

; ── str_memcmp(a, b, len) ────────────────────────────────────────
; rdi = a, rsi = b, rdx = len
; returns: 0 if equal, <0 if a<b, >0 if a>b
global str_memcmp
str_memcmp:
    mov rcx, rdx
    test rcx, rcx
    jz .equal
.loop:
    movzx eax, byte [rdi]
    movzx edx, byte [rsi]
    sub eax, edx
    jnz .done
    inc rdi
    inc rsi
    dec rcx
    jnz .loop
.equal:
    xor eax, eax
.done:
    ret

; ── str_strcmp(a, b) ─────────────────────────────────────────────
; rdi = null-terminated string a, rsi = null-terminated string b
; returns: 0 if equal, <0 if a<b, >0 if a>b
global str_strcmp
str_strcmp:
.loop:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    sub eax, ecx
    jnz .done
    test cl, cl
    jz .done
    inc rdi
    inc rsi
    jmp .loop
.done:
    ret

; ── str_strncmp(a, b, n) ────────────────────────────────────────
; rdi = a, rsi = b, rdx = max length
; returns: 0 if equal up to n chars or null
global str_strncmp
str_strncmp:
    mov rcx, rdx
    test rcx, rcx
    jz .equal
.loop:
    movzx eax, byte [rdi]
    movzx edx, byte [rsi]
    sub eax, edx
    jnz .done
    test dl, dl
    jz .equal
    inc rdi
    inc rsi
    dec rcx
    jnz .loop
.equal:
    xor eax, eax
.done:
    ret

; ── str_strchr(s, c) ────────────────────────────────────────────
; rdi = string, rsi = character to find
; returns: pointer to char in rax, or 0 if not found
global str_strchr
str_strchr:
.loop:
    movzx eax, byte [rdi]
    cmp al, sil
    je .found
    test al, al
    jz .notfound
    inc rdi
    jmp .loop
.found:
    mov rax, rdi
    ret
.notfound:
    xor eax, eax
    ret

; ── str_itoa(value, buf) ────────────────────────────────────────
; rdi = signed 64-bit integer, rsi = output buffer (at least 21 bytes)
; returns: length of string in rax
; Writes decimal representation (with '-' for negative) to buf, null-terminated
global str_itoa
str_itoa:
    push rbx
    push r12
    mov r12, rsi         ; save buf start
    mov rax, rdi         ; value

    ; Handle negative
    test rax, rax
    jns .positive
    neg rax
    mov byte [rsi], '-'
    inc rsi
.positive:
    ; Convert digits to stack (reversed)
    mov rbx, rsi         ; save digit start
    mov rcx, 10
    push 0               ; sentinel
.digit_loop:
    xor rdx, rdx
    div rcx              ; rax = quotient, rdx = remainder
    add dl, '0'
    push rdx
    test rax, rax
    jnz .digit_loop

    ; Pop digits into buffer
.pop_loop:
    pop rax
    test rax, rax
    jz .itoa_done
    mov [rsi], al
    inc rsi
    jmp .pop_loop
.itoa_done:
    mov byte [rsi], 0    ; null terminate
    mov rax, rsi
    sub rax, r12         ; return length
    pop r12
    pop rbx
    ret

; ── str_atoi(s) ─────────────────────────────────────────────────
; rdi = null-terminated decimal string
; returns: signed 64-bit integer in rax
global str_atoi
str_atoi:
    xor rax, rax
    xor rcx, rcx         ; negative flag
    movzx rdx, byte [rdi]

    ; Check for negative sign
    cmp dl, '-'
    jne .check_plus
    mov rcx, 1
    inc rdi
    jmp .atoi_loop
.check_plus:
    cmp dl, '+'
    jne .atoi_loop
    inc rdi
.atoi_loop:
    movzx rdx, byte [rdi]
    sub dl, '0'
    cmp dl, 9
    ja .atoi_done
    imul rax, 10
    movzx rdx, byte [rdi]
    sub dl, '0'
    add rax, rdx
    inc rdi
    jmp .atoi_loop
.atoi_done:
    test rcx, rcx
    jz .atoi_ret
    neg rax
.atoi_ret:
    ret

; ── str_memset(dst, byte, len) ───────────────────────────────────
; rdi = dst, rsi = byte value, rdx = len
; returns: original dst in rax
global str_memset
str_memset:
    push rdi             ; save original dst
    mov rcx, rdx         ; count
    mov rax, rsi         ; byte value into al (via rax)
    rep stosb
    pop rax              ; return original dst
    ret

; ── env_get(envp, name) ─────────────────────────────────────────
; rdi = envp (null-terminated array of char*), rsi = name (null-terminated)
; returns: pointer to value (after '=') in rax, or 0 if not found
global env_get
env_get:
    push rbx
    push r12
    push r13
    mov r12, rdi         ; envp
    mov r13, rsi         ; name

    ; Get name length
    mov rdi, r13
    call str_strlen
    mov rbx, rax         ; name_len

.env_loop:
    mov rdi, [r12]       ; envp[i]
    test rdi, rdi
    jz .env_notfound

    ; Compare name_len bytes
    mov rsi, r13
    mov rdx, rbx
    call str_memcmp
    test eax, eax
    jnz .env_next

    ; Check if '=' follows
    mov rdi, [r12]
    cmp byte [rdi + rbx], '='
    jne .env_next

    ; Found it - return pointer to value
    mov rax, [r12]
    add rax, rbx
    inc rax              ; skip '='
    pop r13
    pop r12
    pop rbx
    ret

.env_next:
    add r12, 8
    jmp .env_loop

.env_notfound:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ── str_copy(dst, src) ──────────────────────────────────────────
; rdi = dst, rsi = src (null-terminated)
; Copies src to dst including null terminator
; returns: number of bytes copied (excluding null) in rax
global str_copy
str_copy:
    xor rax, rax
.loop:
    movzx ecx, byte [rsi + rax]
    mov [rdi + rax], cl
    test cl, cl
    jz .done
    inc rax
    jmp .loop
.done:
    ret

; ── str_starts_with(s, prefix) ──────────────────────────────────
; rdi = string, rsi = prefix (null-terminated)
; returns: 1 if s starts with prefix, 0 otherwise
global str_starts_with
str_starts_with:
.loop:
    movzx eax, byte [rsi]
    test al, al
    jz .yes               ; prefix exhausted = match
    movzx ecx, byte [rdi]
    cmp al, cl
    jne .no
    inc rdi
    inc rsi
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ── str_find(haystack, haystack_len, needle, needle_len) ────────
; rdi = haystack, rsi = haystack_len, rdx = needle, rcx = needle_len
; returns: offset in rax, or -1 if not found
global str_find
str_find:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi         ; haystack
    mov r13, rsi         ; haystack_len
    mov r14, rdx         ; needle
    mov rbx, rcx         ; needle_len

    ; If needle is empty, return 0
    test rbx, rbx
    jz .find_zero

    ; If needle_len > haystack_len, not found
    cmp rbx, r13
    ja .find_notfound

    mov rcx, r13
    sub rcx, rbx
    inc rcx              ; number of positions to try
    xor r8, r8           ; current position

.find_loop:
    cmp r8, rcx
    jge .find_notfound

    ; Compare needle_len bytes at haystack+r8
    lea rdi, [r12 + r8]
    mov rsi, r14
    mov rdx, rbx
    push rcx
    push r8
    call str_memcmp
    pop r8
    pop rcx
    test eax, eax
    jz .find_found
    inc r8
    jmp .find_loop

.find_found:
    mov rax, r8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.find_zero:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.find_notfound:
    mov rax, -1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ── str_to_lower_char(c) ────────────────────────────────────────
; dil = char
; returns: lowered char in al
global str_to_lower_char
str_to_lower_char:
    movzx eax, dil
    cmp al, 'A'
    jb .done
    cmp al, 'Z'
    ja .done
    add al, 32
.done:
    ret
