## `bash` Tool
Run one shell command, returns stdout+stderr. Stateless, each call starts fresh.

- Chain with `&&`. Quote paths with spaces.
- Prefer dedicated tools: `read`/`edit`/`write` for files, never shell redirects (`>`, `>>`, `tee`) to write files.
- NixOS here: `nix flake check --no-build` to verify, `journalctl` to read logs. Never `nix-env -i`.
- Long builds need a bigger timeout. One command per call when learning; chain only when trivial.
