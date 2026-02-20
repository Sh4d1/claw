; syscalls.inc - Linux x86-64 syscall numbers and constants
; No libc - direct syscall interface only

; ── Syscall numbers ──────────────────────────────────────────────
SYS_read        equ 0
SYS_write       equ 1
SYS_open        equ 2
SYS_close       equ 3
SYS_stat        equ 4
SYS_fstat       equ 5
SYS_lseek       equ 8
SYS_mmap        equ 9
SYS_munmap      equ 11
SYS_brk         equ 12
SYS_pipe        equ 22
SYS_dup2        equ 33
SYS_nanosleep   equ 35
SYS_fork        equ 57
SYS_execve      equ 59
SYS_exit        equ 60
SYS_wait4       equ 61
SYS_kill        equ 62
SYS_getcwd      equ 79
SYS_chdir       equ 80
SYS_getuid      equ 102
SYS_clock_gettime equ 228
SYS_pipe2       equ 293
SYS_getrandom   equ 318

; ── File descriptors ─────────────────────────────────────────────
STDIN_FD        equ 0
STDOUT_FD       equ 1
STDERR_FD       equ 2

; ── open() flags ─────────────────────────────────────────────────
O_RDONLY        equ 0
O_WRONLY        equ 1
O_RDWR          equ 2
O_CREAT         equ 0x40
O_TRUNC         equ 0x200
O_APPEND        equ 0x400

; ── mmap() constants ─────────────────────────────────────────────
PROT_READ       equ 0x1
PROT_WRITE      equ 0x2
PROT_EXEC       equ 0x4
MAP_PRIVATE     equ 0x02
MAP_ANONYMOUS   equ 0x20
MAP_FAILED      equ -1

; ── wait4 options ────────────────────────────────────────────────
WNOHANG         equ 1

; ── signal numbers ───────────────────────────────────────────────
SIGTERM         equ 15
SIGKILL         equ 9
SIGPIPE         equ 13

; ── pipe2 flags ──────────────────────────────────────────────────
O_CLOEXEC       equ 0x80000

; ── Sizes ────────────────────────────────────────────────────────
ARENA_DEFAULT_CHUNK equ 16384       ; 16KB default arena chunk
PAGE_SIZE           equ 4096
MAX_PATH            equ 4096
INPUT_BUF_SIZE      equ 4096
HTTP_REQ_BUF_SIZE   equ 2048        ; 2KB  - headers only, body sent separately
HTTP_RESP_BUF_SIZE  equ 32768       ; 32KB - API response buffer
JSON_BUF_SIZE       equ 16384       ; 16KB - JSON request builder
SHELL_BUF_SIZE      equ 16384       ; 16KB - shell output capture
