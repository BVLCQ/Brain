# frozen_string_literal: true

require "json"
require "pathname"

module Brain
  module Launcher
    # The Brain already open in a browser on macOS (spec/08 §3 step 3; Brain 2 2.65.1, `brainlib/util.py`). Every running
    # instance of every scriptable browser is asked by its process ID, through JavaScript for Automation and
    # `SBApplication.applicationWithProcessIdentifier`: asking by name (`tell application "Google Chrome"`) reaches
    # whichever instance macOS picks, often an agent's automation Chrome, and opened a new tab on every click. Headless
    # instances have no window to show and are skipped. The default browser is asked first. Nothing here launches a
    # browser that is not running: a script only ever talks to a process that already exists.
    #
    # Every script reaches osascript on stdin, with its values inside it, so no command line carries the session link.
    class MacBrowsers
      # Default browser's bundle ID → its process name and its scripting family (Brain 2's _SCRIPTABLE).
      SCRIPTABLE = {
        "com.apple.safari" => [ "Safari", "safari" ],
        "com.google.chrome" => [ "Google Chrome", "chromium" ],
        "com.microsoft.edgemac" => [ "Microsoft Edge", "chromium" ],
        "com.brave.browser" => [ "Brave Browser", "chromium" ],
        "company.thebrowser.browser" => [ "Arc", "chromium" ],
        "org.chromium.chromium" => [ "Chromium", "chromium" ],
        "com.vivaldi.vivaldi" => [ "Vivaldi", "chromium" ],
        "com.operasoftware.opera" => [ "Opera", "chromium" ]
      }.freeze

      # Per family: how a tab's title is read, how a tab is made the window's current one, and the minimised flag.
      FAMILIES = {
        "safari" => { title: "name", select: 'w.setValueForKey(t, "currentTab");', minimized: "miniaturized" },
        "chromium" => { title: "title", select: 'w.setValueForKey(j + 1, "activeTabIndex");', minimized: "minimized" }
      }.freeze

      # The installed app's window (Q-12): Chrome and Edge keep their web apps here, with the start URL in the shim's
      # Info.plist; Safari's "Adicionar ao Dock" makes an app in ~/Applications with a Safari web-app bundle ID.
      CHROMIUM_APP_FOLDERS = [ "Chrome Apps.localized", "Edge Apps.localized" ].freeze
      SAFARI_WEB_APP = "com.apple.Safari.WebApp."

      def initialize(runner:, home:)
        @runner = runner
        @home = Pathname(home)
      end

      # Focuses the open Brain. :focused; [:signed_out, family, pid] when its tab shows the sign-in page, so the caller can
      # send that same tab to a session link; nil when no running browser has a Brain tab.
      def focus(prefix:, signed_out_title: nil)
        browsers.each do |app, family|
          gui_pids(app).each do |pid|
            case find_tab(family, pid, mode: "focus", prefix:, signed_out_title:)
            when "focused" then return :focused
            when "signed-out" then return [ :signed_out, family, pid ]
            end
          end
        end
        nil
      end

      # Points the Brain tab of that browser instance at `url` and brings it forward.
      def navigate(family, pid, prefix:, url:)
        find_tab(family, pid, mode: "set", prefix:, target: url) == "focused"
      end

      # Opens `url` in the default browser through Launch Services, which brings it forward.
      def open_url(url)
        osascript(<<~JS) == "ok"
          ObjC.import("AppKit");
          function run() {
            var url = $.NSURL.URLWithString(#{JSON.generate(url)});
            return url.isNil() ? "" : ($.NSWorkspace.sharedWorkspace.openURL(url) ? "ok" : "");
          }
        JS
      end

      # The installed Brain app for this origin, if the owner installed one (Chrome, Edge or Safari). Safari does not say the address in its app and never
      # changes its name, so one made before the switch is found by the first of `names`, which is nobody else's, and one made after it by the other.
      def installed_app(origin:, names:)
        chromium_app(origin) || names.lazy.filter_map { safari_app(it) }.first
      end

      # Opens `url` in that app's own window, through Launch Services.
      def open_in_app(app, url)
        osascript(<<~JS) == "ok"
          ObjC.import("AppKit");
          function run() {
            var done = false, ok = false;
            var urls = $.NSArray.arrayWithObject($.NSURL.URLWithString(#{JSON.generate(url)}));
            var app = $.NSURL.fileURLWithPath(#{JSON.generate(app.to_s)});
            $.NSWorkspace.sharedWorkspace.openURLsWithApplicationAtURLConfigurationCompletionHandler(
              urls, app, $.NSWorkspaceOpenConfiguration.configuration, function (running, error) { ok = !error || error.isNil(); done = true; });
            var until = $.NSDate.dateWithTimeIntervalSinceNow(10);
            while (!done && $.NSDate.date.compare(until) < 0) {
              $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.1));
            }
            return ok ? "ok" : "";
          }
        JS
      end

      # The script that finds the Brain tab in one browser process (Brain 2's _JXA_FIND_TAB, by pid). Modes: "focus"
      # brings the tab forward as it is; "set" also points it at the target. It answers "signed-out" instead of focusing
      # when the tab shows the sign-in page, and "" when it found nothing or was not allowed to look.
      def self.find_tab_script(family, pid:, mode:, prefix:, target: nil, signed_out_title: nil)
        family = FAMILIES.fetch(family)
        args = JSON.generate({ pid: Integer(pid), mode:, prefix:, target:, signedOutTitle: signed_out_title })

        <<~JS
          ObjC.import("ScriptingBridge");
          function run() {
            var a = #{args};
            try {
              var app = $.SBApplication.applicationWithProcessIdentifier(a.pid);
              if (!app || app.isNil()) return "";
              var wins = app.valueForKey("windows");
              for (var i = 0; i < wins.count; i++) {
                var w = wins.objectAtIndex(i), tabs = w.valueForKey("tabs");
                for (var j = 0; j < tabs.count; j++) {
                  try {
                    var t = tabs.objectAtIndex(j), url = ObjC.unwrap(t.valueForKey("URL"));
                    if (typeof url !== "string" || url.indexOf(a.prefix) !== 0) continue;
                    if (a.mode === "focus" && a.signedOutTitle && ObjC.unwrap(t.valueForKey("#{family[:title]}")) === a.signedOutTitle) return "signed-out";
                    if (a.mode === "set" && a.target) t.setValueForKey($(a.target), "URL");
                    #{family[:select]}
                    try { w.setValueForKey(false, "#{family[:minimized]}"); } catch (e) {}
                    w.setValueForKey(1, "index");
                    app.activate;
                    return "focused";
                  } catch (e) {}
                }
              }
            } catch (e) {}
            return "";
          }
        JS
      end

      private
        def browsers
          default = default_browser
          ([ default ].compact + SCRIPTABLE.values).uniq
        end

        # The default browser, from Launch Services' handlers; nil when it is unknown or not scriptable.
        def default_browser
          plist = @home.join("Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist")
          result = @runner.run("plutil", "-extract", "LSHandlers", "json", "-o", "-", plist)
          if result.ok?
            handler = JSON.parse(result.out).find { it.is_a?(Hash) && %w[ http https ].include?(it["LSHandlerURLScheme"]) && it["LSHandlerRoleAll"] }
            SCRIPTABLE[handler["LSHandlerRoleAll"].to_s.downcase] if handler
          end
        rescue JSON::ParserError
          nil
        end

        # The running instances of `app` that have a window: pgrep by exact name, without the --headless ones.
        def gui_pids(app)
          found = @runner.run("pgrep", "-x", app, timeout: 3)
          pids = found.ok? ? found.out.split.grep(/\A\d+\z/) : []
          if pids.any?
            listing = @runner.run("ps", "-ww", "-o", "pid=,args=", "-p", pids.join(","), timeout: 3)
            headless = listing.out.lines.filter_map { |line| line.split(nil, 2).first if line.include?("--headless") }
            pids - headless
          else
            []
          end
        end

        def find_tab(family, pid, **options)
          osascript(self.class.find_tab_script(family, pid:, **options))
        end

        def osascript(script)
          result = @runner.run("osascript", "-l", "JavaScript", stdin: script, timeout: 15)
          result.ok? ? result.out.strip : ""
        end

        def chromium_app(origin)
          CHROMIUM_APP_FOLDERS.flat_map { @home.join("Applications", it).glob("*.app") }.find do |app|
            plist_value(app, "CrAppModeShortcutURL").to_s.start_with?("#{origin}/")
          end
        end

        def safari_app(name)
          @home.join("Applications").glob("*.app").find do |app|
            plist_value(app, "CFBundleIdentifier").to_s.start_with?(SAFARI_WEB_APP) && plist_value(app, "CFBundleName") == name
          end
        end

        def plist_value(app, key)
          result = @runner.run("plutil", "-extract", key, "raw", "-o", "-", app.join("Contents/Info.plist"), timeout: 3)
          result.out.strip if result.ok?
        end
    end
  end
end
