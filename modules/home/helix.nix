{ pkgs, ... }:
{
	programs.helix = {
		enable = true;
		defaultEditor = true;

		extraPackages = with pkgs; [
			nil
			go
			gopls
			bash-language-server
			shellcheck
			ruff
			ty
			vscode-langservers-extracted
			taplo
			yaml-language-server
			marksman
			lua-language-server
			nixfmt
		];

		settings = {
			editor = {
				line-number = "relative";
				lsp.display-messages = true;
			};
		};
	};
}
