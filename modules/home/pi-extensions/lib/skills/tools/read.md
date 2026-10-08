## `read` Tool
Read a file with line numbers. Takes an absolute path.

- Always absolute paths. Use limit+offset for big files, 100-200 lines at a time.
- Read before editing. Re-read after someone else may have changed it.
- Binary files, huge logs: use `bash` with head/tail instead.
