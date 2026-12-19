{ }:
final: prev:
{
	intel-lpmd = final.callPackage ../pkgs/intel-lpmd.nix { };

	swaywardlock = final.callPackage ../pkgs/swaywardlock.nix { };

	game-performance = final.callPackage ../pkgs/game-performance.nix { };

	gpu-screen-recorder = prev.gpu-screen-recorder.overrideAttrs (old: {
		postFixup = (old.postFixup or "") + ''
			patchelf --add-rpath ${prev.libglvnd}/lib $out/bin/.wrapped/gpu-screen-recorder
		'';
	});

	# nixpkgs' gn 2026-03-05 breaks rusty-v8 (deno's build dep); yt-dlp only
	# needs a JS runtime, so use prebuilt nodejs instead of building deno.
	# yt-dlp reaches the system through mpv-with-scripts, not PATH directly.
	yt-dlp = prev.yt-dlp.override { jsRuntime = prev.nodejs; };
}
