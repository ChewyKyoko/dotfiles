{ pkgs, ... }:
{
	services = {
		upower.enable = true;
		gvfs.enable = true;
		gnome.gnome-keyring.enable = true;
		pipewire = {
			alsa.support32Bit = true;
			extraConfig.pipewire."92-low-latency" = {
				"context.properties" = {
					"default.clock.rate" = 48000;
					"default.clock.quantum" = 512;
					"default.clock.min-quantum" = 256;
					"default.clock.max-quantum" = 2048;
				};
			};
		};
		fwupd.enable = true;
		libinput.enable = true;

		# Local LLM server (wiki: Llama-cpp). Pinned llama-cpp (b9190)
		# lags upstream; keep the newer build until main channel suffices.
		# No MTP flags: speculative decoding caused Vulkan DeviceLost crashes.
		llama-cpp = {
			enable = true;
			package = pkgs.llama-cpp-vulkan-next;
		modelsPreset = {
			"minicpm" = {
				hf-repo = "openbmb/MiniCPM5-2B-GGUF";
				hf-file = "MiniCPM5-2B-Q4_K_M.gguf";
				alias = "minicpm";
			};
		};
		extraFlags = [
			"-c" "32768"
			"-ngl" "99"
			"-fa" "off"
			"-t" "8"
			"--no-mmproj"
			"--parallel" "1"
			"--models-max" "1"
			"--sleep-idle-seconds" "60"
		];
	};
	};

	# Vulkan shader cache: the service runs as DynamicUser without HOME
	# (wiki troubleshooting: Failed to create //.cache for shader cache).
	systemd.services.llama-cpp.environment = {
		XDG_CACHE_HOME = "/var/cache/llama-cpp";
		MESA_SHADER_CACHE_DIR = "/var/cache/llama-cpp";
	};
}
