; arena.asm - mmap-based bump allocator with chunk chaining

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

section .text

; ── arena_init(arena_ptr, chunk_size) ────────────────────────────
; rdi = ptr to arena struct, rsi = default chunk size
; Initializes arena and allocates first chunk via mmap
global arena_init
arena_init:
    save_regs rbx, r12
    mov rbx, rdi             ; arena ptr
    mov r12, rsi             ; chunk size

    mov [rbx + arena.chunk_size], r12

    ; mmap a chunk: size = chunk_size + ARENA_CHUNK_HDR
    lea rsi, [r12 + ARENA_CHUNK_HDR]
    xor edi, edi             ; addr = NULL
    mov rdx, PROT_READ | PROT_WRITE
    mov r10, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1               ; fd = -1
    xor r9d, r9d             ; offset = 0
    mov rax, SYS_mmap
    syscall

    test rax, rax
    js .fail                 ; negative = syscall error (-errno)

    ; Initialize chunk header
    mov qword [rax + arena_chunk.next], 0
    mov [rax + arena_chunk.cap], r12
    mov qword [rax + arena_chunk.pos], 0

    ; Set as head
    mov [rbx + arena.head], rax

    restore_regs rbx, r12
    ret

.fail:
    mov qword [rbx + arena.head], 0
    restore_regs rbx, r12
    ret

; ── arena_alloc(arena_ptr, size) ─────────────────────────────────
; rdi = arena ptr, rsi = allocation size (8-byte aligned automatically)
; returns: pointer to allocated memory, or 0 on failure
global arena_alloc
arena_alloc:
    save_regs rbx, r12, r13
    mov rbx, rdi             ; arena ptr
    mov r12, rsi             ; requested size

    ; Align size to 8 bytes
    add r12, 7
    and r12, ~7

    ; Get current chunk
    mov r13, [rbx + arena.head]
    test r13, r13
    jz .need_chunk

    ; Check if it fits
    mov rax, [r13 + arena_chunk.pos]
    add rax, r12
    cmp rax, [r13 + arena_chunk.cap]
    ja .need_chunk

    ; Bump allocate
    mov rax, [r13 + arena_chunk.pos]
    lea rcx, [r13 + ARENA_CHUNK_HDR]
    add rax, rcx            ; data_start + pos
    add [r13 + arena_chunk.pos], r12

    restore_regs rbx, r12, r13
    ret

.need_chunk:
    ; Allocate new chunk: max(chunk_size, requested_size)
    mov rsi, [rbx + arena.chunk_size]
    cmp r12, rsi
    jbe .size_ok
    mov rsi, r12             ; use requested size if larger
.size_ok:
    push rsi                 ; save data capacity
    lea rsi, [rsi + ARENA_CHUNK_HDR]
    xor edi, edi
    mov rdx, PROT_READ | PROT_WRITE
    mov r10, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    mov rax, SYS_mmap
    syscall
    pop rcx                  ; data capacity

    test rax, rax
    js .alloc_fail           ; negative = syscall error (-errno)

    ; Initialize new chunk
    mov [rax + arena_chunk.next], r13  ; link to old head
    mov [rax + arena_chunk.cap], rcx
    mov [rax + arena_chunk.pos], r12   ; already used by this alloc

    ; Make it the new head
    mov [rbx + arena.head], rax

    ; Return pointer to data start
    lea rax, [rax + ARENA_CHUNK_HDR]

    restore_regs rbx, r12, r13
    ret

.alloc_fail:
    xor eax, eax
    restore_regs rbx, r12, r13
    ret

; ── arena_dup(arena_ptr, src, len) ───────────────────────────────
; rdi = arena ptr, rsi = source data, rdx = length
; returns: pointer to arena-allocated copy, null-terminated
global arena_dup
arena_dup:
    save_regs rbx, r12, r13
    mov r12, rsi             ; src
    mov r13, rdx             ; len
    mov rbx, rdi             ; arena

    ; Allocate len + 1 (for null terminator)
    lea rsi, [r13 + 1]
    mov rdi, rbx
    call arena_alloc
    test rax, rax
    jz .dup_fail

    ; Copy data
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    push rax                 ; save alloc ptr
    call str_memcpy
    pop rax

    ; Null-terminate
    mov byte [rax + r13], 0

    restore_regs rbx, r12, r13
    ret

.dup_fail:
    xor eax, eax
    restore_regs rbx, r12, r13
    ret

; ── arena_reset(arena_ptr) ───────────────────────────────────────
; rdi = arena ptr
; Resets all chunks (frees all but the first, resets pos on first)
global arena_reset
arena_reset:
    save_regs rbx, r12
    mov rbx, rdi

    mov r12, [rbx + arena.head]
    test r12, r12
    jz .reset_done

    ; Free all chunks after head, reset head position
    mov rdi, [r12 + arena_chunk.next]
.free_chain:
    test rdi, rdi
    jz .reset_head

    mov rsi, [rdi + arena_chunk.cap]
    add rsi, ARENA_CHUNK_HDR
    push qword [rdi + arena_chunk.next]
    mov rax, SYS_munmap
    syscall
    pop rdi
    jmp .free_chain

.reset_head:
    ; Reset head chunk position
    mov qword [r12 + arena_chunk.pos], 0
    mov qword [r12 + arena_chunk.next], 0

.reset_done:
    restore_regs rbx, r12
    ret

; ── arena_free(arena_ptr) ────────────────────────────────────────
; rdi = arena ptr
; Frees all chunks
global arena_free
arena_free:
    push rbx
    mov rbx, rdi

    mov rdi, [rbx + arena.head]
.free_all:
    test rdi, rdi
    jz .free_done

    mov rsi, [rdi + arena_chunk.cap]
    add rsi, ARENA_CHUNK_HDR
    push qword [rdi + arena_chunk.next]
    mov rax, SYS_munmap
    syscall
    pop rdi
    jmp .free_all

.free_done:
    mov qword [rbx + arena.head], 0
    pop rbx
    ret

; ── External dependencies ────────────────────────────────────────
extern str_memcpy
