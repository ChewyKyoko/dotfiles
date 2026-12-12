{ pkgs, ... }:
{
	programs.opencode = {
		enable = true;

		extraPackages = with pkgs; [
			nodejs
			context7-mcp
		];

		context = ''
			# System context (NixOS 26.05, flakes + home-manager)
			Host Sakura (laptop, Intel) and RoundBox (desktop, AMD).
			WM: MangoWM (Wayland, nightly). Shell: Quickshell for desktop UI.
			Colors: Monochrome (static palette in dotfiles/). Font: Mononoki Nerd Font.

			# Behavioral rules
			- Be concise and direct. No fluff or filler words.
			- Prefer editing existing code over rewriting from scratch.
			- Always explain what you changed and why, briefly.
			- If unsure, ask before making large changes.
			- Always prefer declarative NixOS/Home Manager config over imperative shell commands.
			- Never suggest `nix-env -i`. Use `environment.systemPackages` or `home.packages`.
			- When writing Nix expressions, use `let ... in` for clarity.
			- Prefer flakes over channels when possible.
			- Use the existing code style of the file being edited.
			- No unnecessary comments.
			- Keep functions small and focused.

			# Godot AI development
			Godot 4 + godot-mcp (Coding-Solo/godot-mcp) for AI-assisted game dev.
			MCP server runs on stdio, managed by OpenCode automatically.
			Helper scripts: `gdev` (editor), `grun` (run), `gclean` (clean), `gmcp` (MCP server).
			Default project: ~/godot-ai/test_project.

			# MCP servers
			- **context7** (MCP, local, fetches remote docs): up-to-date library docs. Use its tools before guessing any API.
			- **github** (MCP, remote): GitHub API via Copilot. Needs `GITHUB_PERSONAL_ACCESS_TOKEN` env var.
			- **godot** (MCP, local): Godot 4 scene/script operations.

			# Installed plugins/skills
			- **ponytail** (plugin): lazy senior dev mode. Write only what the task needs - YAGNI, stdlib, native platform first. Use `/ponytail` to set level.
			- **improve** (skill): codebase auditor by shadcn. Use `/improve` to audit and produce implementation plans. Read-only - never modifies source.
			- **nixos-best-practices** (skill): NixOS best practices reference. Use when writing or reviewing NixOS config.
			- **project-architect** (skill): Converts ideas into structured, documented, AI-ready project repositories. Use when starting a new project.
			- **pr-readiness** (skill): Validate changes from diff through merge readiness. Runs improve audit, local gates, and checks CI/review state before merge.
			- **unslop** (skill): Cut AI tells from writing. Must always apply, including chat replies, PR text, and generated docs. No em dashes, no puffery, plain words, active voice.
		'';

		settings = {
			mcp = {
				godot = {
					command = [ "godot-mcp" ];
					enabled = true;
					type = "local";
				};
				context7 = {
					type = "local";
					command = [ "context7-mcp" ];
					enabled = true;
				};
				github = {
					type = "remote";
					url = "https://api.githubcopilot.com/mcp/";
					enabled = true;
					oauth = false;
					headers = {
						"Authorization" = "Bearer {env:GITHUB_PERSONAL_ACCESS_TOKEN}";
					};
				};
			};
			plugin = [
				"@dietrichgebert/ponytail@5.3.3"
			];
		};

		# Herdr TUI integration (herdr integration install opencode).
		# tui.json is HM-managed (store symlink) so the installer can't
		# edit it. Register declaratively instead. Plugin JS vendored
		# from the installer; re-vendor on herdr updates.
	tui = {
		plugin = [ "./herdr-tui-session.js" ];
	};

		skills = {
			"project-architect" = "${../../skills/project-architect}";
			"pr-readiness" = "${../../skills/pr-readiness}";
			improve = "${(pkgs.fetchFromGitHub {
				owner = "shadcn";
				repo = "improve";
				rev = "03369ee6d7cafbfcecc4346539b05b3dc0a603bb";
				hash = "sha256-m0a1n8xguDI2nooJ856sWPofh+tZI5VvIrVZrQH6XgY=";
			})}/skills/improve";
			"nixos-best-practices" = "${(pkgs.fetchFromGitHub {
				owner = "lihaoze123";
				repo = "my-claude-code";
				rev = "03a65e39a21137a5091738b79d3731ee83bda13a";
				hash = "sha256-jKdSnasUZcX1LBYBXu2bM3Cv6F/McgkByxvzwVire8w=";
			})}/skills/nixos-best-practices";
			unslop = "${(pkgs.fetchFromGitHub {
				owner = "backnotprop";
				repo = "pstack";
				rev = "18e0e908a13553b0e58d065ab26dbc9a972ec8ba";
				hash = "sha256-NRg2kDFSV1O6v9YgHkYx2Yv8dZDs7pdQXPuyqXaGSNo=";
			})}/skills/unslop";
		};
	};

	# Herdr plugin JS (installer output vendored; re-vendor on updates).
	xdg.configFile = {
		"opencode/plugins/herdr-agent-state.js".source = ./opencode-plugins/herdr-agent-state.js;
		"opencode/herdr-tui-session.js".source = ./opencode-plugins/herdr-tui-session.js;
		"opencode/herdr-opencode/tui.js".source = ./opencode-plugins/herdr-opencode/tui.js;
	};

	}
