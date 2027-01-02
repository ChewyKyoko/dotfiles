{ pkgs, lib, firefox-addons, ... }:
let
	ffAddons = firefox-addons.packages.${pkgs.stdenv.hostPlatform.system};

	zenPolicies = {
		DisableAppUpdate = true;
		DisableTelemetry = true;
		DisablePocket = true;
		DisableFirefoxStudies = true;
		DisableFirefoxAccounts = true;
		DisableFirefoxScreenshots = true;
		OfferToSaveLogins = false;
		Preferences."layout.css.devPixelsPerPx" = {
			Value = 1.2;
			Status = "default";
		};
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
			settings = {
				"extensions.autoDisableScopes" = 0;
				"toolkit.legacyUserProfileCustomizations.stylesheets" = true;
				"zen.view.window.scheme" = 0;
				"ui.systemUsesDarkTheme" = 1;
				"layout.css.prefers-color-scheme.content-override" = 0;
				"font.name.sans-serif.x-western" = "Roboto";
				"font.name.monospace.x-western" = "Mononoki Nerd Font";
				"font.size.variable.x-western" = 22;
				"font.size.fixed.x-western" = 20;
				"browser.contentblocking.category" = "strict";
				"browser.uitour.enabled" = false;
				"browser.download.start_downloads_in_tmp_dir" = false;
				"browser.startup.homepage" = "about:blank";
				"browser.newtabpage.enabled" = false;
				"dom.private-attribution.submission.enabled" = false;
				# xe GPU job timeouts (GT resets freeze the desktop) in WebRender
				# hardware acceleration; force software rendering.
				"gfx.webrender.software" = false;
				"layers.acceleration.disabled" = false;
				"app.normandy.enabled" = false;
				"app.normandy.api_url" = "";
				"app.shield.optoutstudies.enabled" = false;
				"beacon.enabled" = false;
				"breakpad.reportURL" = "";
				"devtools.theme" = "dark";
				"devtools.onboarding.telemetry.logged" = false;
				"browser.cache.disk.enable" = true;
				"browser.cache.memory.enable" = true;
				"browser.cache.offline.enable" = false;
				"browser.crashReports.unsubmittedCheck.enabled" = false;
				"browser.download.manager.addToRecentDocs" = false;
				"browser.formfill.enable" = false;
				"browser.newtabpage.activity-stream.feeds.section.topstories" = false;
				"browser.newtabpage.activity-stream.feeds.telemetry" = false;
				"browser.newtabpage.activity-stream.telemetry" = false;
				"browser.newtabpage.activity-stream.showSponsored" = false;
				"browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
				"browser.ping-centre.telemetry" = false;
				"browser.region.network.url" = "";
				"browser.region.update.enabled" = false;
				"browser.safebrowsing.downloads.remote.enabled" = false;
				# Deliberate exception to the telemetry-off block: Safe Browsing
				# sends URL hashes to Google. Set both to false for full privacy.
				"browser.safebrowsing.malware.enabled" = true;
				"browser.safebrowsing.phishing.enabled" = true;
				"browser.search.suggest.enabled" = false;
				"browser.send_pings" = false;
				"browser.shell.checkDefaultBrowser" = false;
				"browser.tabs.crashReporting.sendReport" = false;
				"browser.urlbar.quicksuggest.enabled" = false;
				"browser.urlbar.suggest.quicksuggest.nonsponsored" = false;
				"browser.urlbar.suggest.quicksuggest.sponsored" = false;
				"browser.urlbar.suggest.searches" = false;
				"browser.urlbar.suggest.trending" = false;
				"browser.urlbar.trending.featureGate" = false;
				"browser.zoom.siteSpecific" = true;
				"datareporting.healthreport.uploadEnabled" = false;
				"datareporting.policy.dataSubmissionEnabled" = false;
				"dom.event.clipboardevents.enabled" = false;
				"geo.enabled" = false;
				"permissions.default.geo" = 2;
				"intl.accept_languages" = "en-US, en";
				"javascript.use_us_english_locale" = true;
				"media.autoplay.default" = 5;
				"media.eme.enabled" = false;
				"media.peerconnection.ice.default_address_only" = true;
				"network.captive-portal-service.enabled" = false;
				"network.connectivity-service.enabled" = false;
				"network.cookie.cookieBehavior" = 1;
				"network.cookie.lifetimePolicy" = 0;
				"network.dns.disablePrefetch" = true;
				"network.http.referer.XOriginPolicy" = 2;
				"network.http.referer.XOriginTrimmingPolicy" = 2;
				"network.http.speculative-parallel-limit" = 0;
				"network.IDN_show_punycode" = true;
				"network.predictor.enabled" = false;
				"network.prefetch-next" = false;
				"privacy.clearOnShutdown.cache" = false;
				"privacy.clearOnShutdown.cookies" = false;
				"privacy.clearOnShutdown.downloads" = false;
				"privacy.clearOnShutdown.formdata" = false;
				"privacy.clearOnShutdown.history" = false;
				"privacy.clearOnShutdown.offlineApps" = false;
				"privacy.clearOnShutdown.sessions" = false;
				"privacy.sanitize.sanitizeOnShutdown" = false;
				"privacy.sanitize.pending" = "'[{\"id\":\"shutdown\",\"itemsToClear\":[],\"options\":{}}]'";
				"privacy.firstparty.isolate" = true;
				"privacy.fingerprintingProtection" = false;
				"privacy.fingerprintingProtection.overrides" = "";
				"privacy.globalprivacycontrol.enabled" = true;
				"privacy.query_stripping.enabled" = true;
				"privacy.resistFingerprinting" = false;
				"privacy.resistFingerprinting.letterboxing" = false;
				"privacy.trackingprotection.enabled" = true;
				"security.mixed_content.block_display_content" = true;
				"security.ssl.require_safe_negotiation" = true;
				"toolkit.telemetry.archive.enabled" = false;
				"toolkit.telemetry.bhrPing.enabled" = false;
				"toolkit.telemetry.enabled" = false;
				"toolkit.telemetry.firstShutdownPing.enabled" = false;
				"toolkit.telemetry.newProfilePing.enabled" = false;
				"toolkit.telemetry.reportingpolicy.firstRun" = false;
				"toolkit.telemetry.shutdownPingSender.enabled" = false;
				"toolkit.telemetry.unified" = false;
				"toolkit.telemetry.updatePing.enabled" = false;
				"network.trr.mode" = 3;
				"network.trr.uri" = "https://dns.quad9.net/dns-query";
				"media.hardware-video-decoding.force-enabled" = true;
				"media.ffmpeg.vaapi.enabled" = true;
				"widget.dmabuf.force-enabled" = true;
				# Measured: 20+ content/RDD/utility processes, ~3.0G cgroup, 1.2G swap peak.
				"dom.ipc.processCount" = 6;
				"dom.ipc.processPebblingEnabled" = false;
				"browser.tabs.unloadOnLowMemory" = true;
				"browser.low_commit_space_threshold_mb" = 10;
				"browser.tabs.min_inactive_duration_before_unload" = 30000;
				"browser.sessionstore.max_backups" = 1;
				"browser.cache.memory.capacity" = 262144;
			};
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
			];
			};
		};
		policies = zenPolicies;
	};

	stylix.targets.zen-browser.enable = false;
}
