; http.asm - HTTP/1.1 POST builder + response parser (chunked + content-length)

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

DEFAULT REL

section .bss
    http_req_buf:  resb HTTP_REQ_BUF_SIZE  ; headers only
    http_resp_buf: resb HTTP_RESP_BUF_SIZE ; response buffer

section .text

; ── http_post(conn, host, path, api_key, api_key_len, body, body_len, resp_buf, resp_cap) ──
; Builds and sends HTTP POST, reads response
; rdi = tls_conn ptr
; rsi = host (null-term)
; rdx = path (null-term)
; rcx = api_key (null-term)
; r8  = api_key_len
; r9  = body ptr
; [rbp+16] = body_len
; [rbp+24] = resp_buf ptr
; [rbp+32] = resp_cap
; returns: HTTP status code in rax (e.g., 200), body in resp_buf
;          rdx = response body length
; Simplified: use global buffers instead of so many params.
;
; ── REVISED: http_request(tls_conn, body, body_len) ──────────────
; Uses globals from data.asm for host/path/api_key
; rdi = tls_conn ptr
; rsi = request body (JSON)
; rdx = body length
; returns: rax = HTTP status code (200, 400, etc.), -1 on error
;          response body available via http_get_response_body()
global http_request
http_request:
    save_regs rbx, r12, r13, r14, r15
    proc_enter 64            ; local: [rbp-24]=itoa buf(24b), [rbp-32]=saved len

    mov rbx, rdi             ; tls_conn
    mov r12, rsi             ; body
    mov r13, rdx             ; body_len

    ; ── Build HTTP request into http_req_buf ─────────────────────
    mov r14, http_req_buf    ; write cursor
    mov r15, http_req_buf
    add r15, HTTP_REQ_BUF_SIZE ; end of buffer

    ; "POST /v1/messages HTTP/1.1\r\n"
    extern str_http_post, str_http_post_len
    extern str_api_path, str_api_path_len
    mov rdi, r14
    mov rsi, str_http_post
    mov rdx, str_http_post_len
    call str_memcpy
    add r14, str_http_post_len

    mov rdi, r14
    mov rsi, str_api_path
    mov rdx, str_api_path_len
    call str_memcpy
    add r14, str_api_path_len

    ; " HTTP/1.1\r\n"
    mov byte [r14], ' '
    inc r14
    mov dword [r14], 'HTTP'
    add r14, 4
    mov dword [r14], '/1.1'
    add r14, 4
    mov byte [r14], 13
    inc r14
    mov byte [r14], 10
    inc r14

    ; "Host: api.anthropic.com\r\n"
    extern str_http_host, str_http_host_len
    extern str_api_host, str_api_host_len
    mov rdi, r14
    mov rsi, str_http_host
    mov rdx, str_http_host_len
    call str_memcpy
    add r14, str_http_host_len

    mov rdi, r14
    mov rsi, str_api_host
    mov rdx, str_api_host_len
    call str_memcpy
    add r14, str_api_host_len
    mov byte [r14], 13
    inc r14
    mov byte [r14], 10
    inc r14

    ; "Content-Type: application/json\r\n"
    extern str_http_ct, str_http_ct_len
    mov rdi, r14
    mov rsi, str_http_ct
    mov rdx, str_http_ct_len
    call str_memcpy
    add r14, str_http_ct_len

    ; "x-api-key: <key>\r\n"
    extern str_http_xapi, str_http_xapi_len
    mov rdi, r14
    mov rsi, str_http_xapi
    mov rdx, str_http_xapi_len
    call str_memcpy
    add r14, str_http_xapi_len

    ; Copy API key from config (set by provider_init)
    mov rdi, r14
    mov rsi, [g_api_key_ptr]
    mov rdx, [g_api_key_len]
    call str_memcpy
    add r14, [g_api_key_len]
    mov byte [r14], 13
    inc r14
    mov byte [r14], 10
    inc r14

    ; "anthropic-version: 2023-06-01\r\n"
    extern str_http_aver, str_http_aver_len
    mov rdi, r14
    mov rsi, str_http_aver
    mov rdx, str_http_aver_len
    call str_memcpy
    add r14, str_http_aver_len

    ; "Content-Length: <len>\r\n"
    extern str_http_clen, str_http_clen_len
    mov rdi, r14
    mov rsi, str_http_clen
    mov rdx, str_http_clen_len
    call str_memcpy
    add r14, str_http_clen_len

    ; Convert body_len to string
    mov rdi, r13             ; body_len value
    lea rsi, [rbp - 24]     ; temp buffer
    call str_itoa
    mov [rbp - 32], rax      ; save length of number string

    mov rdi, r14
    lea rsi, [rbp - 24]
    mov rdx, rax
    call str_memcpy
    add r14, [rbp - 32]
    mov byte [r14], 13
    inc r14
    mov byte [r14], 10
    inc r14

    ; "Connection: close\r\n"
    extern str_http_conn, str_http_conn_len
    mov rdi, r14
    mov rsi, str_http_conn
    mov rdx, str_http_conn_len
    call str_memcpy
    add r14, str_http_conn_len

    ; "\r\n" (end of headers)
    mov byte [r14], 13
    inc r14
    mov byte [r14], 10
    inc r14

    ; ── Send headers ─────────────────────────────────────────────
    mov rdi, rbx
    mov rsi, http_req_buf
    mov rdx, r14
    sub rdx, http_req_buf    ; header length
    call tls_write

    ; ── Send body ────────────────────────────────────────────────
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call tls_write

    ; ── Read response ────────────────────────────────────────────
    xor r14, r14             ; total bytes received
.read_resp:
    mov rdi, rbx
    lea rsi, [http_resp_buf + r14]
    mov rdx, HTTP_RESP_BUF_SIZE
    sub rdx, r14
    sub rdx, 1              ; leave room for null
    jle .read_done
    call tls_read
    test rax, rax
    jle .read_done
    add r14, rax
    jmp .read_resp

.read_done:
    ; Null-terminate response
    mov byte [http_resp_buf + r14], 0
    mov [http_total_len], r14

    ; ── Parse status code ────────────────────────────────────────
    ; Find "HTTP/1.1 " then parse 3-digit status
    mov rdi, http_resp_buf
    ; Skip to first space
.find_space:
    cmp byte [rdi], ' '
    je .got_space
    cmp byte [rdi], 0
    je .parse_err
    inc rdi
    jmp .find_space
.got_space:
    inc rdi                  ; skip space
    ; Parse 3-digit status
    movzx eax, byte [rdi]
    sub al, '0'
    imul eax, 100
    mov r12d, eax
    movzx eax, byte [rdi + 1]
    sub al, '0'
    imul eax, 10
    add r12d, eax
    movzx eax, byte [rdi + 2]
    sub al, '0'
    add r12d, eax

    ; ── Find body (after \r\n\r\n) ───────────────────────────────
    mov rdi, http_resp_buf
    mov rsi, r14             ; total len
    mov rdx, .hdr_end
    mov rcx, 4
    call str_find
    cmp rax, -1
    je .no_body

    lea r13, [http_resp_buf + rax + 4]   ; body start
    mov rcx, r13
    sub rcx, http_resp_buf               ; header + separator length
    mov rax, r14
    sub rax, rcx                         ; body length
    mov [http_body_len], rax
    mov [http_body_ptr], r13

    mov eax, r12d            ; return status code
    jmp .http_ret

.no_body:
    mov qword [http_body_len], 0
    mov qword [http_body_ptr], 0
    mov eax, r12d
    jmp .http_ret

.parse_err:
    mov rax, -1

.http_ret:
    mov rsp, rbp
    pop rbp
    restore_regs rbx, r12, r13, r14, r15
    ret

section .rodata
.hdr_end: db 13, 10, 13, 10

section .bss
    http_total_len:     resq 1
    http_body_ptr:      resq 1
    http_body_len:      resq 1

section .text

; ── http_get_response_body() ─────────────────────────────────────
; returns: rax = body ptr, rdx = body length
global http_get_response_body
http_get_response_body:
    mov rax, [http_body_ptr]
    mov rdx, [http_body_len]
    ret

; ── Global API key storage (set by provider before request) ──────
section .bss
    global g_api_key_ptr, g_api_key_len
    g_api_key_ptr: resq 1
    g_api_key_len: resq 1

section .text

; ── External dependencies ────────────────────────────────────────
extern str_memcpy, str_itoa, str_find, str_strlen
extern tls_write, tls_read
