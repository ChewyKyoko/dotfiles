{ pkgs, ... }:

{
	imports = [
		../../modules/home/default.nix
	];

	home.file.".config/pipewire/pipewire.conf.d/99-denoised-mic.conf".text = ''
		context.modules = [
		{   name = libpipewire-module-filter-chain
		    args = {
		        node.description = "Denoised Mic"
		        media.name = "Denoised Mic"
		        filter.graph = {
		            nodes = [
		                {
		                    type = ladspa
		                    name = "RNNoise VAD"
		                    plugin = "${pkgs.rnnoise-plugin}/lib/ladspa/librnnoise_ladspa.so"
		                    label = noise_suppressor_mono
		                    control = {
		                        "VAD Threshold (%)" = 50.0
		                        "VAD Grace Period (ms)" = 200
		                        "Retroactive VAD Grace (ms)" = 0
		                    }
		                }
		            ]
		        }
		        audio.rate = 48000
		        audio.position = [ FL ]
		        capture.props = {
		            node.name = "capture.denoised_mic"
		            node.passive = true
		            audio.rate = 48000
		            target.object = "alsa_input.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Mic1__source"
		        }
		        playback.props = {
		            node.name = "denoised_mic"
		            media.class = "Audio/Source"
		            audio.rate = 48000
		        }
		    }
		}
		]
	'';
}
