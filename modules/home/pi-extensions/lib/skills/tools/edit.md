## `edit` Tool
Exact string replacement in an existing file. Fails when oldString is missing or matches twice.

- Read the file first, copy oldString exactly including indentation.
- Keep the changed span small. One idea per edit.
- Never use shell sed/awk to edit. Never edit blind.
