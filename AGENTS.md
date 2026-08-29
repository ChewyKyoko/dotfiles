# Git remote policy (hard rule)

- NEVER `git push`, `git pull`, `git fetch`, or update flake inputs without explicit permission in the current request.
- Commits stay local. Only push when the user says "push" in that exchange.
- This overrides any "clean up" or "finish the job" instruction - those cover local work only.
