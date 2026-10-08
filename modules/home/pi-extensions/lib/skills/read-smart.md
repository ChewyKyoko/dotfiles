## read-smart

Read only what the task needs: list directories first, then read target files with offset/limit instead of whole files. For big files, grep for the relevant symbol first. Never re-read a file you already read unless it changed.
