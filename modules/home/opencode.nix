{ pkgs, ... }:
let
	agentSkills = pkgs.fetchFromGitHub {
		owner = "addyosmani";
		repo = "agent-skills";
		rev = "6d9652ef3c1d10676d2bd61284e66c86cd3c6b41";
		hash = "sha256-Gkz+AD6DP/zfLLoQlRKj0peoWZK1qmxDOypAinYpAKg=";
	};
in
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
			- HARD RULE (forced, no exceptions): never output em dashes (U+2014) or en dashes (U+2013) in replies or in any text you write, in every session. Use commas, colons, parentheses, periods, or hyphens instead.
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

			# MCP servers
			- **context7** (MCP, local, fetches remote docs): up-to-date library docs. Use its tools before guessing any API.
			- **github** (MCP, remote): GitHub API via Copilot. Needs `GITHUB_PERSONAL_ACCESS_TOKEN` env var.

			# Installed plugins/skills
			- **nixos-best-practices** (skill): NixOS best practices reference. Use when writing or reviewing NixOS config.
			- **agent-skills** (26 skills): Addy Osmani's production-grade engineering skills (spec-driven dev, TDD, code review, security, performance, etc.). Start with `using-agent-skills` to pick the right one.
		'';

		settings = {
			mcp = {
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
		};

		# Herdr TUI integration (herdr integration install opencode).
		# tui.json is HM-managed (store symlink) so the installer can't
		# edit it. Register declaratively instead. Plugin JS vendored
		# from the installer; re-vendor on herdr updates.
	tui = {
		plugin = [ "./herdr-tui-session.js" ];
	};

		skills = {
			"accessibility-engineering" = "${agentSkills}/skills/accessibility-engineering";
			"api-and-interface-design" = "${agentSkills}/skills/api-and-interface-design";
			"browser-testing-with-devtools" = "${agentSkills}/skills/browser-testing-with-devtools";
			"ci-cd-and-automation" = "${agentSkills}/skills/ci-cd-and-automation";
			"code-review-and-quality" = "${agentSkills}/skills/code-review-and-quality";
			"code-simplification" = "${agentSkills}/skills/code-simplification";
			"constraint-driven-development" = "${agentSkills}/skills/constraint-driven-development";
			"context-engineering" = "${agentSkills}/skills/context-engineering";
			"debugging-and-error-recovery" = "${agentSkills}/skills/debugging-and-error-recovery";
			"deprecation-and-migration" = "${agentSkills}/skills/deprecation-and-migration";
			"documentation-and-adrs" = "${agentSkills}/skills/documentation-and-adrs";
			"doubt-driven-development" = "${agentSkills}/skills/doubt-driven-development";
			"frontend-ui-engineering" = "${agentSkills}/skills/frontend-ui-engineering";
			"git-workflow-and-versioning" = "${agentSkills}/skills/git-workflow-and-versioning";
			"idea-refine" = "${agentSkills}/skills/idea-refine";
			"incremental-implementation" = "${agentSkills}/skills/incremental-implementation";
			"interview-me" = "${agentSkills}/skills/interview-me";
			"observability-and-instrumentation" = "${agentSkills}/skills/observability-and-instrumentation";
			"performance-optimization" = "${agentSkills}/skills/performance-optimization";
			"planning-and-task-breakdown" = "${agentSkills}/skills/planning-and-task-breakdown";
			"security-and-hardening" = "${agentSkills}/skills/security-and-hardening";
			"shipping-and-launch" = "${agentSkills}/skills/shipping-and-launch";
			"source-driven-development" = "${agentSkills}/skills/source-driven-development";
			"spec-driven-development" = "${agentSkills}/skills/spec-driven-development";
			"test-driven-development" = "${agentSkills}/skills/test-driven-development";
			"using-agent-skills" = "${agentSkills}/skills/using-agent-skills";
			"nixos-best-practices" = "${(pkgs.fetchFromGitHub {
				owner = "lihaoze123";
				repo = "my-claude-code";
				rev = "03a65e39a21137a5091738b79d3731ee83bda13a";
				hash = "sha256-jKdSnasUZcX1LBYBXu2bM3Cv6F/McgkByxvzwVire8w=";
			})}/skills/nixos-best-practices";
		};
	};

	# Herdr plugin JS (installer output vendored; re-vendor on updates).
	xdg.configFile = {
		"opencode/plugins/herdr-agent-state.js".source = ./opencode-plugins/herdr-agent-state.js;
		"opencode/herdr-tui-session.js".source = ./opencode-plugins/herdr-tui-session.js;
		"opencode/herdr-opencode/tui.js".source = ./opencode-plugins/herdr-opencode/tui.js;
	};

	}
