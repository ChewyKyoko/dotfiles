# pwnbox userstyles — provenance

Vendored snapshot of the pwnbox site styles (see credits in `README.md`:
pwnbox by Kernelstub / Prepakis Georgios and Walless Al Essa,
https://pwnbox.skuntir.com).

- 130 `*.css` files, each starting with a `==UserStyle==` header naming
  the style (e.g. `pwnbox-github`).
- `SHA256SUMS` pins the exact contents of this snapshot. Verify with
  `sha256sum -c SHA256SUMS` from this directory.
- At build time `modules/home/zen-browser.nix` concatenates all `*.css`
  files into `pwnbox-all.user.css` and serves it (plus `version.txt`
  and `theme.json`) from Caddy on `127.0.0.1:8311`. Editing a file here
  takes effect only after a rebuild.
- To update: replace the `*.css` files with a fresh pwnbox snapshot,
  re-run the checksum command above, and commit the diff. Review the
  diff by file; `sha256sum -c` failing names the changed files.
