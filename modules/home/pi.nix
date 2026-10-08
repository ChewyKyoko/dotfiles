{ pi-flake, pkgs, ... }:

{
	imports = [ pi-flake.homeManagerModules.default ];

	programs.pi-coding-agent = {
		enable = true;
		package = pkgs.pi-coding-agent;

		agentFiles = {
			settings = {
				value = {
					defaultProvider = "llama-cpp";
					defaultModel = "minicpm";
					defaultThinkingLevel = "low";
					compaction = {
						enabled = true;
						reserveTokens = 4096;
						keepRecentTokens = 12000;
					};
					retry = { maxRetries = 1; };
				};
			};

			models = {
				value = {
					providers = {
						"llama-cpp" = {
							baseUrl = "http://127.0.0.1:8080/v1";
							api = "openai-completions";
							apiKey = "none";
						models = [
							{
								id = "minicpm";
								name = "openbmb/MiniCPM5-2B-GGUF MiniCPM5-2B-Q4_K_M";
								input = [ "text" ];
								reasoning = true;
								contextWindow = 32768;
								maxTokens = 4096;
								samplingParams = { temperature = 0.3; top_p = 0.95; min_p = 0.0; };
							}
						];
						};
					};
				};
			};
		};

		extensions = [
			"git:github.com/alisorcorp/pi-small-model-addons"
		];
	};

	# Local model scaffold, vendored from ~/.pi/agent/extensions.
	# One recursive link keeps relative imports (./lib/shared.ts) working.
	# herdr-agent-state.ts is installer output; re-vendor on herdr updates.
	home.file.".pi/agent/extensions" = {
		source = ./pi-extensions;
		recursive = true;
	};
}
