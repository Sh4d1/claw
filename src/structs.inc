; structs.inc - Data structure definitions

; ── JSON node types ──────────────────────────────────────────────
JSON_NULL       equ 0
JSON_BOOL       equ 1
JSON_NUMBER     equ 2
JSON_STRING     equ 3
JSON_ARRAY      equ 4
JSON_OBJECT     equ 5

; ── JSON node (48 bytes) ─────────────────────────────────────────
; Type-dependent field usage:
;   NULL:   (no data)
;   BOOL:   val_a = 0/1
;   NUMBER: val_a = integer value (signed)
;   STRING: val_a = ptr to string data, val_b = string length
;   ARRAY:  val_a = ptr to json_node items, val_b = count
;   OBJECT: val_a = ptr to keys (char** array), val_b = ptr to vals (json_node*), val_c = count
struc json_node
    .type:   resq 1      ; 0
    .val_a:  resq 1      ; 8
    .val_b:  resq 1      ; 16
    .val_c:  resq 1      ; 24
    .val_d:  resq 1      ; 32   (reserved)
    .val_e:  resq 1      ; 40   (reserved)
endstruc
JSON_NODE_SIZE  equ 48

; ── Arena chunk ──────────────────────────────────────────────────
struc arena_chunk
    .next:   resq 1      ; pointer to next chunk (or 0)
    .cap:    resq 1      ; total capacity of data area
    .pos:    resq 1      ; current allocation offset in data area
    .data:               ; data starts here (flexible array)
endstruc
ARENA_CHUNK_HDR equ 24   ; size of header before data

; ── Arena ────────────────────────────────────────────────────────
struc arena
    .head:   resq 1      ; pointer to first (current) chunk
    .chunk_size: resq 1  ; default chunk size for new allocations
endstruc

; ── Message roles ────────────────────────────────────────────────
ROLE_SYSTEM     equ 0
ROLE_USER       equ 1
ROLE_ASSISTANT  equ 2
ROLE_TOOL       equ 3

; ── Message ──────────────────────────────────────────────────────
struc message
    .role:            resq 1     ; ROLE_*
    .content:         resq 1     ; ptr to content string (text)
    .content_len:     resq 1     ; length of content
    .tool_call_id:    resq 1     ; ptr to tool call ID (for tool results)
    .tool_calls:      resq 1     ; ptr to array of tool_call structs
    .tool_call_count: resq 1     ; number of tool calls
    .content_blocks:  resq 1     ; ptr to raw content blocks JSON (for multi-block assistant msgs)
    .content_blocks_len: resq 1  ; length of content blocks
endstruc
MESSAGE_SIZE    equ 64

; ── Tool call ────────────────────────────────────────────────────
struc tool_call
    .id:         resb 128    ; "toolu_xxx..." (null-terminated)
    .name:       resb 64     ; tool name (null-terminated)
    .arg_ptr:    resq 1      ; ptr to arguments JSON string
    .arg_len:    resq 1      ; length of arguments JSON
endstruc
TOOL_CALL_SIZE  equ 208

; ── Config ───────────────────────────────────────────────────────
struc config
    .api_key:       resq 1   ; ptr to API key string
    .api_key_len:   resq 1   ; length of API key
    .model:         resq 1   ; ptr to model name string
    .model_len:     resq 1   ; length of model name
    .max_tokens:    resq 1   ; max tokens (integer)
endstruc
CONFIG_SIZE     equ 40

; ── Agent state ──────────────────────────────────────────────────
MAX_MESSAGES        equ 32
MAX_TOOL_ITERATIONS equ 10
MAX_TOOL_CALLS      equ 8

; ── JSON writer ──────────────────────────────────────────────────
struc jw_state
    .buf:    resq 1       ; ptr to output buffer
    .cap:    resq 1       ; buffer capacity
    .pos:    resq 1       ; current write position
    .err:    resq 1       ; error flag (0=ok, 1=overflow)
endstruc
JW_STATE_SIZE   equ 32

; ── TLS connection ───────────────────────────────────────────────
struc tls_conn
    .pid:       resq 1    ; openssl process PID
    .write_fd:  resq 1    ; fd we write to (openssl's stdin)
    .read_fd:   resq 1    ; fd we read from (openssl's stdout)
endstruc
TLS_CONN_SIZE   equ 24
