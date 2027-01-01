# Build check (hard rule)

- Before reporting any config change as done, ALWAYS run the build first: `nix flake check --no-build --no-write-lock-file` AND a toplevel build (`nix build .#nixosConfigurations.Sakura.config.system.build.toplevel`, or `nh os build`).
- Never stage-then-unstage to make eval pass, and never leave Nix-referenced files untracked: flakes only see git-tracked files, so every path a module references must be `git add`ed (and committed with the change that uses it) before the final build.
- If a build fails, fix and rebuild. Do not hand off a failing tree.

# Git remote policy (hard rule)

- NEVER `git push`, `git pull`, `git fetch`, or update flake inputs without explicit permission in the current request.
- Commits stay local. Only push when the user says "push" in that exchange.
- This overrides any "clean up" or "finish the job" instruction - those cover local work only.

# Style

- HARD RULE (forced, no exceptions): never output em dashes (U+2014) or en dashes (U+2013) in replies or in any text you write, in every session. Use commas, colons, parentheses, periods, or hyphens instead.
