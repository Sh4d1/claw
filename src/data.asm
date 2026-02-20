; data.asm - All static strings and constants (.rodata)

%include "syscalls.inc"
%include "macros.inc"
%include "structs.inc"

; ── Version / Branding ───────────────────────────────────────────
section .rodata

global str_version, str_version_len
global str_app_name, str_app_name_len
global str_prompt, str_prompt_len
global str_newline, str_newline_len
global str_crlf, str_crlf_len
global str_error_prefix, str_error_prefix_len
global str_usage, str_usage_len

; Version
str_version:     db "claw 0.1.0", 0
str_version_len  equ $ - str_version - 1

str_app_name:    db "claw", 0
str_app_name_len equ $ - str_app_name - 1

; ── CLI ──────────────────────────────────────────────────────────

str_prompt:      db "claw> ", 0
str_prompt_len   equ $ - str_prompt - 1

str_newline:     db 10, 0
str_newline_len  equ 1

str_crlf:        db 13, 10, 0
str_crlf_len     equ 2

str_error_prefix: db "error: ", 0
str_error_prefix_len equ $ - str_error_prefix - 1

; ── Usage / Help ─────────────────────────────────────────────────

str_usage:
    db "Usage: claw [options]", 10
    db "  claw                 Interactive mode", 10
    db "  claw -m <message>    Single message mode", 10
    db "  claw --help          Show this help", 10
    db "  claw --version       Show version", 10
    db 10
    db "Interactive commands:", 10
    db "  /quit                Exit", 10
    db "  /new                 New conversation", 10
    db 10
    db "Environment:", 10
    db "  CLAW_API_KEY         Anthropic API key", 10
    db "  ANTHROPIC_API_KEY    Anthropic API key (fallback)", 10
    db 10
    db "Config file: ~/.claw/config (key=value format)", 10
    db 0
str_usage_len   equ $ - str_usage - 1

; ── Arg parsing ──────────────────────────────────────────────────

global str_flag_help, str_flag_help_len
global str_flag_version, str_flag_version_len
global str_flag_m, str_flag_m_len
global str_flag_help2, str_flag_help2_len

str_flag_help:    db "--help", 0
str_flag_help_len equ $ - str_flag_help - 1

str_flag_help2:   db "-h", 0
str_flag_help2_len equ $ - str_flag_help2 - 1

str_flag_version: db "--version", 0
str_flag_version_len equ $ - str_flag_version - 1

str_flag_m:       db "-m", 0
str_flag_m_len    equ $ - str_flag_m - 1

; ── Interactive commands ─────────────────────────────────────────

global str_cmd_quit, str_cmd_quit_len
global str_cmd_new, str_cmd_new_len
global str_msg_new_conv, str_msg_new_conv_len
global str_msg_goodbye, str_msg_goodbye_len

str_cmd_quit:     db "/quit", 0
str_cmd_quit_len  equ $ - str_cmd_quit - 1

str_cmd_new:      db "/new", 0
str_cmd_new_len   equ $ - str_cmd_new - 1

str_msg_new_conv: db "Starting new conversation.", 10, 0
str_msg_new_conv_len equ $ - str_msg_new_conv - 1

str_msg_goodbye:  db "Goodbye!", 10, 0
str_msg_goodbye_len equ $ - str_msg_goodbye - 1

; ── Error messages ───────────────────────────────────────────────

global str_err_no_key, str_err_no_key_len
global str_err_api, str_err_api_len
global str_err_json, str_err_json_len
global str_err_tls, str_err_tls_len
global str_err_fork, str_err_fork_len
global str_err_alloc, str_err_alloc_len
global str_err_no_msg, str_err_no_msg_len
global str_err_tool_fail, str_err_tool_fail_len
global str_err_max_iter, str_err_max_iter_len

str_err_no_key:   db "No API key found. Set CLAW_API_KEY or ANTHROPIC_API_KEY.", 10, 0
str_err_no_key_len equ $ - str_err_no_key - 1

str_err_api:      db "API request failed.", 10, 0
str_err_api_len   equ $ - str_err_api - 1

str_err_json:     db "JSON parse error.", 10, 0
str_err_json_len  equ $ - str_err_json - 1

str_err_tls:      db "TLS connection failed.", 10, 0
str_err_tls_len   equ $ - str_err_tls - 1

str_err_fork:     db "fork() failed.", 10, 0
str_err_fork_len  equ $ - str_err_fork - 1

str_err_alloc:    db "Memory allocation failed.", 10, 0
str_err_alloc_len equ $ - str_err_alloc - 1

str_err_no_msg:   db "No message provided. Use: claw -m <message>", 10, 0
str_err_no_msg_len equ $ - str_err_no_msg - 1

str_err_tool_fail: db "Tool execution failed.", 10, 0
str_err_tool_fail_len equ $ - str_err_tool_fail - 1

str_err_max_iter: db "Maximum tool iterations reached.", 10, 0
str_err_max_iter_len equ $ - str_err_max_iter - 1

; ── API constants ────────────────────────────────────────────────

global str_api_host, str_api_host_len
global str_api_port, str_api_port_len
global str_api_path, str_api_path_len
global str_api_version, str_api_version_len
global str_model, str_model_len
global str_content_type, str_content_type_len
global str_temperature, str_temperature_len

str_api_host:     db "api.anthropic.com", 0
str_api_host_len  equ $ - str_api_host - 1

str_api_port:     db "443", 0
str_api_port_len  equ $ - str_api_port - 1

str_api_path:     db "/v1/messages", 0
str_api_path_len  equ $ - str_api_path - 1

str_api_version:  db "2023-06-01", 0
str_api_version_len equ $ - str_api_version - 1

str_model:        db "claude-sonnet-4-20250514", 0
str_model_len     equ $ - str_model - 1

str_content_type: db "application/json", 0
str_content_type_len equ $ - str_content_type - 1

str_temperature:  db "0.7", 0
str_temperature_len equ $ - str_temperature - 1

; ── HTTP headers/templates ───────────────────────────────────────

global str_http_post, str_http_post_len
global str_http_host, str_http_host_len
global str_http_ct, str_http_ct_len
global str_http_xapi, str_http_xapi_len
global str_http_aver, str_http_aver_len
global str_http_clen, str_http_clen_len
global str_http_conn, str_http_conn_len
global str_http_end, str_http_end_len

str_http_post:    db "POST ", 0
str_http_post_len equ $ - str_http_post - 1

str_http_host:    db "Host: ", 0
str_http_host_len equ $ - str_http_host - 1

str_http_ct:      db "Content-Type: application/json", 13, 10, 0
str_http_ct_len   equ $ - str_http_ct - 1

str_http_xapi:    db "x-api-key: ", 0
str_http_xapi_len equ $ - str_http_xapi - 1

str_http_aver:    db "anthropic-version: 2023-06-01", 13, 10, 0
str_http_aver_len equ $ - str_http_aver - 1

str_http_clen:    db "Content-Length: ", 0
str_http_clen_len equ $ - str_http_clen - 1

str_http_conn:    db "Connection: close", 13, 10, 0
str_http_conn_len equ $ - str_http_conn - 1

str_http_end:     db 13, 10, 0
str_http_end_len  equ $ - str_http_end - 1

; ── HTTP response parsing ────────────────────────────────────────

global str_http_11, str_http_11_len
global str_hdr_content_length, str_hdr_content_length_len
global str_hdr_transfer_enc, str_hdr_transfer_enc_len
global str_chunked, str_chunked_len

str_http_11:      db "HTTP/1.1 ", 0
str_http_11_len   equ $ - str_http_11 - 1

str_hdr_content_length: db "content-length:", 0
str_hdr_content_length_len equ $ - str_hdr_content_length - 1

str_hdr_transfer_enc: db "transfer-encoding:", 0
str_hdr_transfer_enc_len equ $ - str_hdr_transfer_enc - 1

str_chunked:      db "chunked", 0
str_chunked_len   equ $ - str_chunked - 1

; ── JSON field names ─────────────────────────────────────────────

global str_j_model, str_j_model_len
global str_j_messages, str_j_messages_len
global str_j_max_tokens, str_j_max_tokens_len
global str_j_system, str_j_system_len
global str_j_tools, str_j_tools_len
global str_j_temperature, str_j_temperature_len
global str_j_role, str_j_role_len
global str_j_content, str_j_content_len
global str_j_type, str_j_type_len
global str_j_text, str_j_text_len
global str_j_id, str_j_id_len
global str_j_name, str_j_name_len
global str_j_input, str_j_input_len
global str_j_tool_use, str_j_tool_use_len
global str_j_tool_result, str_j_tool_result_len
global str_j_tool_use_id, str_j_tool_use_id_len
global str_j_stop_reason, str_j_stop_reason_len
global str_j_end_turn, str_j_end_turn_len
global str_j_tool_use_sr, str_j_tool_use_sr_len
global str_j_error, str_j_error_len
global str_j_message_val, str_j_message_val_len
global str_j_user, str_j_user_len
global str_j_assistant, str_j_assistant_len
global str_j_command, str_j_command_len

str_j_model:      db "model", 0
str_j_model_len   equ $ - str_j_model - 1

str_j_messages:   db "messages", 0
str_j_messages_len equ $ - str_j_messages - 1

str_j_max_tokens: db "max_tokens", 0
str_j_max_tokens_len equ $ - str_j_max_tokens - 1

str_j_system:     db "system", 0
str_j_system_len  equ $ - str_j_system - 1

str_j_tools:      db "tools", 0
str_j_tools_len   equ $ - str_j_tools - 1

str_j_temperature: db "temperature", 0
str_j_temperature_len equ $ - str_j_temperature - 1

str_j_role:       db "role", 0
str_j_role_len    equ $ - str_j_role - 1

str_j_content:    db "content", 0
str_j_content_len equ $ - str_j_content - 1

str_j_type:       db "type", 0
str_j_type_len    equ $ - str_j_type - 1

str_j_text:       db "text", 0
str_j_text_len    equ $ - str_j_text - 1

str_j_id:         db "id", 0
str_j_id_len      equ $ - str_j_id - 1

str_j_name:       db "name", 0
str_j_name_len    equ $ - str_j_name - 1

str_j_input:      db "input", 0
str_j_input_len   equ $ - str_j_input - 1

str_j_tool_use:   db "tool_use", 0
str_j_tool_use_len equ $ - str_j_tool_use - 1

str_j_tool_result: db "tool_result", 0
str_j_tool_result_len equ $ - str_j_tool_result - 1

str_j_tool_use_id: db "tool_use_id", 0
str_j_tool_use_id_len equ $ - str_j_tool_use_id - 1

str_j_stop_reason: db "stop_reason", 0
str_j_stop_reason_len equ $ - str_j_stop_reason - 1

str_j_end_turn:   db "end_turn", 0
str_j_end_turn_len equ $ - str_j_end_turn - 1

str_j_tool_use_sr: db "tool_use", 0
str_j_tool_use_sr_len equ $ - str_j_tool_use_sr - 1

str_j_error:      db "error", 0
str_j_error_len   equ $ - str_j_error - 1

str_j_message_val: db "message", 0
str_j_message_val_len equ $ - str_j_message_val - 1

str_j_user:       db "user", 0
str_j_user_len    equ $ - str_j_user - 1

str_j_assistant:  db "assistant", 0
str_j_assistant_len equ $ - str_j_assistant - 1

str_j_command:    db "command", 0
str_j_command_len equ $ - str_j_command - 1

; ── Config env var names ─────────────────────────────────────────

global str_env_claw_key, str_env_claw_key_len
global str_env_anthro_key, str_env_anthro_key_len
global str_env_home, str_env_home_len
global str_config_dir, str_config_dir_len
global str_config_file, str_config_file_len
global str_cfg_api_key, str_cfg_api_key_len

str_env_claw_key:  db "CLAW_API_KEY", 0
str_env_claw_key_len equ $ - str_env_claw_key - 1

str_env_anthro_key: db "ANTHROPIC_API_KEY", 0
str_env_anthro_key_len equ $ - str_env_anthro_key - 1

str_env_home:      db "HOME", 0
str_env_home_len   equ $ - str_env_home - 1

str_config_dir:    db "/.claw/", 0
str_config_dir_len equ $ - str_config_dir - 1

str_config_file:   db "/.claw/config", 0
str_config_file_len equ $ - str_config_file - 1

str_cfg_api_key:   db "api_key", 0
str_cfg_api_key_len equ $ - str_cfg_api_key - 1

; ── System prompt ────────────────────────────────────────────────

global str_system_prompt, str_system_prompt_len

str_system_prompt:
    db "You are claw, a helpful AI assistant running in a terminal. "
    db "You have access to a shell tool that can execute commands on the user's system. "
    db "Use it when asked to perform tasks that require system interaction. "
    db "Be concise and direct in your responses.", 0
str_system_prompt_len equ $ - str_system_prompt - 1

; ── Tool definition (static JSON) ────────────────────────────────

global str_tool_def, str_tool_def_len

str_tool_def:
    db '{"name":"shell","description":"Execute a shell command and return its output.",'
    db '"input_schema":{"type":"object","properties":{"command":{"type":"string",'
    db '"description":"The shell command to execute"}},"required":["command"]}}', 0
str_tool_def_len equ $ - str_tool_def - 1

; ── Shell tool ───────────────────────────────────────────────────

global str_bin_sh, str_bin_sh_len
global str_sh_flag, str_sh_flag_len
global str_tool_shell, str_tool_shell_len
global str_tool_running, str_tool_running_len
global str_tool_exit_code, str_tool_exit_code_len

str_bin_sh:       db "/bin/sh", 0
str_bin_sh_len    equ $ - str_bin_sh - 1

str_sh_flag:      db "-c", 0
str_sh_flag_len   equ $ - str_sh_flag - 1

str_tool_shell:   db "shell", 0
str_tool_shell_len equ $ - str_tool_shell - 1

str_tool_running: db "Running: ", 0
str_tool_running_len equ $ - str_tool_running - 1

str_tool_exit_code: db 10, "[exit code: ", 0
str_tool_exit_code_len equ $ - str_tool_exit_code - 1

; ── TLS / openssl ────────────────────────────────────────────────

global str_openssl, str_openssl_len
global str_openssl_sclient, str_openssl_sclient_len
global str_openssl_connect, str_openssl_connect_len
global str_openssl_quiet, str_openssl_quiet_len

str_openssl:      db "/usr/bin/openssl", 0
str_openssl_len   equ $ - str_openssl - 1

str_openssl_sclient: db "s_client", 0
str_openssl_sclient_len equ $ - str_openssl_sclient - 1

str_openssl_connect: db "-connect", 0
str_openssl_connect_len equ $ - str_openssl_connect - 1

str_openssl_quiet: db "-quiet", 0
str_openssl_quiet_len equ $ - str_openssl_quiet - 1

; ── Misc ─────────────────────────────────────────────────────────

global str_colon_port, str_colon_port_len
global str_thinking, str_thinking_len

str_colon_port:   db ":443", 0
str_colon_port_len equ $ - str_colon_port - 1

str_thinking:     db "Thinking...", 10, 0
str_thinking_len  equ $ - str_thinking - 1

section .text
; data.asm has no code, only .rodata
