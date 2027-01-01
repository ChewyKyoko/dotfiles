{ pkgs, lib, firefox-addons, ... }:
let
	ffAddons = firefox-addons.packages.${pkgs.stdenv.hostPlatform.system};

	pwnboxStyles = pkgs.runCommand "pwnbox-styles" {
		nativeBuildInputs = [ pkgs.zip ];
	} ''
		mkdir -p "$out/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}"
		cd ${../../dotfiles/zen/extension}
		zip -qr "$out/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}/kern@skuntir.com.xpi" .
	'';

	zenPolicies = {
		DisableAppUpdate = true;
		DisableTelemetry = true;
		DisablePocket = true;
		DisableFirefoxStudies = true;
		DisableFirefoxAccounts = true;
		DisableFirefoxScreenshots = true;
		OfferToSaveLogins = false;
	};

in
{
	programs.zen-browser = {
		enable = true;
		setAsDefaultBrowser = true;
		profiles."default" = {
			id = 0;
			isDefault = true;
			userChrome = lib.mkForce ''@import url("file://${../../dotfiles/zen/zen-userChrome.css}");'';
			userContent = lib.mkForce ''@import url("file://${../../dotfiles/zen/zen-userContent.css}");'';
			settings."extensions.autoDisableScopes" = 0;
			search = {
			force = true;
			default = "ddg";
			engines = {
				"ddg" = {
				  urls = [{ template = "https://duckduckgo.com/?q={searchTerms}"; }];
				};
			};
			};
			extensions = {
			packages = with ffAddons; [
				ublock-origin
				proton-pass
				pwnboxStyles
			];
			};
		};
		policies = zenPolicies;
		extraPrefs = ''
			lockPref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
			lockPref("zen.view.window.scheme", 0);
			lockPref("ui.systemUsesDarkTheme", 1);
			lockPref("layout.css.prefers-color-scheme.content-override", 0);
			lockPref("font.name.sans-serif.x-western", "Mononoki Nerd Font");
			lockPref("font.name.monospace.x-western", "Mononoki Nerd Font");
			lockPref("font.size.variable.x-western", 19);
			lockPref("browser.contentblocking.category", "strict");
			lockPref("browser.uitour.enabled", false);
			lockPref("browser.download.start_downloads_in_tmp_dir", false);
			lockPref("browser.startup.homepage", "about:blank");
			lockPref("browser.newtabpage.enabled", false);
			lockPref("dom.private-attribution.submission.enabled", false);

			// xe GPU job timeouts (GT resets freeze the desktop) in WebRender
			// hardware acceleration; force software rendering.
			lockPref("gfx.webrender.software", true);
			lockPref("layers.acceleration.disabled", true);

			lockPref("app.normandy.enabled", false);
			lockPref("app.normandy.api_url", "");
			lockPref("app.shield.optoutstudies.enabled", false);
			lockPref("beacon.enabled", false);
			lockPref("breakpad.reportURL", "");
			lockPref("devtools.theme", "dark");
			lockPref("devtools.onboarding.telemetry.logged", false);
			lockPref("browser.cache.disk.enable", false);
			lockPref("browser.cache.memory.enable", true);
			lockPref("browser.cache.offline.enable", false);
			lockPref("browser.crashReports.unsubmittedCheck.enabled", false);
			lockPref("browser.download.manager.addToRecentDocs", false);
			lockPref("browser.formfill.enable", false);
			lockPref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
			lockPref("browser.newtabpage.activity-stream.feeds.telemetry", false);
			lockPref("browser.newtabpage.activity-stream.telemetry", false);
			lockPref("browser.newtabpage.activity-stream.showSponsored", false);
			lockPref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
			lockPref("browser.ping-centre.telemetry", false);
			lockPref("browser.region.network.url", "");
			lockPref("browser.region.update.enabled", false);
			lockPref("browser.safebrowsing.downloads.remote.enabled", false);
			// Deliberate exception to the telemetry-off block: Safe Browsing
			// sends URL hashes to Google. Set both to false for full privacy.
			lockPref("browser.safebrowsing.malware.enabled", true);
			lockPref("browser.safebrowsing.phishing.enabled", true);
			lockPref("browser.search.suggest.enabled", false);
			lockPref("browser.send_pings", false);
			lockPref("browser.shell.checkDefaultBrowser", false);
			lockPref("browser.tabs.crashReporting.sendReport", false);
			lockPref("browser.urlbar.quicksuggest.enabled", false);
			lockPref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
			lockPref("browser.urlbar.suggest.quicksuggest.sponsored", false);
			lockPref("browser.urlbar.suggest.searches", false);
			lockPref("browser.urlbar.suggest.trending", false);
			lockPref("browser.urlbar.trending.featureGate", false);
			lockPref("browser.zoom.siteSpecific", false);
			lockPref("datareporting.healthreport.uploadEnabled", false);
			lockPref("datareporting.policy.dataSubmissionEnabled", false);
			lockPref("dom.event.clipboardevents.enabled", false);
			lockPref("geo.enabled", false);
			lockPref("permissions.default.geo", 2);
			lockPref("intl.accept_languages", "en-US, en");
			lockPref("javascript.use_us_english_locale", true);
			lockPref("media.autoplay.default", 5);
			lockPref("media.eme.enabled", false);
			lockPref("media.peerconnection.ice.default_address_only", true);
			lockPref("network.captive-portal-service.enabled", false);
			lockPref("network.connectivity-service.enabled", false);
			lockPref("network.cookie.cookieBehavior", 1);
			lockPref("network.cookie.lifetimePolicy", 0);
			lockPref("network.dns.disablePrefetch", true);
			lockPref("network.http.referer.XOriginPolicy", 2);
			lockPref("network.http.referer.XOriginTrimmingPolicy", 2);
			lockPref("network.http.speculative-parallel-limit", 0);
			lockPref("network.IDN_show_punycode", true);
			lockPref("network.predictor.enabled", false);
			lockPref("network.prefetch-next", false);
			lockPref("privacy.clearOnShutdown.cache", false);
			lockPref("privacy.clearOnShutdown.cookies", false);
			lockPref("privacy.clearOnShutdown.downloads", false);
			lockPref("privacy.clearOnShutdown.formdata", false);
			lockPref("privacy.clearOnShutdown.history", false);
			lockPref("privacy.clearOnShutdown.offlineApps", false);
			lockPref("privacy.clearOnShutdown.sessions", false);
			lockPref("privacy.sanitize.sanitizeOnShutdown", false);
			lockPref("privacy.sanitize.pending", "'[{\"id\":\"shutdown\",\"itemsToClear\":[],\"options\":{}}]'");
			lockPref("privacy.firstparty.isolate", true);
			lockPref("privacy.fingerprintingProtection", false);
			lockPref("privacy.fingerprintingProtection.overrides", "");
			lockPref("privacy.globalprivacycontrol.enabled", true);
			lockPref("privacy.query_stripping.enabled", true);
			lockPref("privacy.resistFingerprinting", false);
			lockPref("privacy.resistFingerprinting.letterboxing", false);
			lockPref("privacy.trackingprotection.enabled", true);
			lockPref("security.mixed_content.block_display_content", true);
			lockPref("security.ssl.require_safe_negotiation", true);
			// Required for the unsigned local pwnbox-styles XPI. This also
			// permits any other sideloaded unsigned extension.
			lockPref("xpinstall.signatures.required", false);
			lockPref("toolkit.telemetry.archive.enabled", false);
			lockPref("toolkit.telemetry.bhrPing.enabled", false);
			lockPref("toolkit.telemetry.enabled", false);
			lockPref("toolkit.telemetry.firstShutdownPing.enabled", false);
			lockPref("toolkit.telemetry.newProfilePing.enabled", false);
			lockPref("toolkit.telemetry.reportingpolicy.firstRun", false);
			lockPref("toolkit.telemetry.shutdownPingSender.enabled", false);
			lockPref("toolkit.telemetry.unified", false);
			lockPref("toolkit.telemetry.updatePing.enabled", false);
			lockPref("network.trr.mode", 3);
			lockPref("network.trr.uri", "https://dns.quad9.net/dns-query");
			lockPref("media.hardware-video-decoding.force-enabled", true);
			lockPref("media.ffmpeg.vaapi.enabled", true);
			lockPref("widget.dmabuf.force-enabled", true);

			# Measured: 20+ content/RDD/utility processes, ~3.0G cgroup, 1.2G swap peak.
			lockPref("dom.ipc.processCount", 6);
			lockPref("dom.ipc.processPebblingEnabled", false);
			lockPref("browser.tabs.unloadOnLowMemory", true);
			lockPref("browser.low_commit_space_threshold_mb", 10);
			lockPref("browser.tabs.min_inactive_duration_before_unload", 30000);
			lockPref("browser.sessionstore.max_backups", 1);
			lockPref("browser.cache.memory.capacity", 32768);
		'';
	};

	stylix.targets.zen-browser.enable = false;

	systemd.user.services.pwnbox-styles = {
		Unit = {
			Description = "pwnbox userstyle server for Zen site themes";
		};
		Install.WantedBy = [ "default.target" ];
		Service = {
			ExecStart =
				let
					styles = pkgs.runCommand "pwnbox-userstyles" { } ''
						mkdir -p $out
						cat ${../../dotfiles/zen/userstyles}/*.css > $out/pwnbox-all.user.css
						echo "$(sha256sum $out/pwnbox-all.user.css | cut -c1-16)" > $out/version.txt
						printf '%s\n' '{"border":"#5f5f5f","outline":"#5f5f5f","font":"Mononoki Nerd Font"}' > $out/theme.json
					'';
					cfg = pkgs.writeText "caddy-pwnbox.conf" ''
						http://localhost:8311 {
							root * ${styles}
							encode gzip
							file_server
						}
					'';
				in "${pkgs.caddy}/bin/caddy run --config ${cfg} --adapter caddyfile";
			Restart = "on-failure";
		};
	};
}
