# frozen_string_literal: true

require "rbconfig"
require "yaml"

module Brain
  module Launcher
    # `brain open`, what the icon runs (spec/08 §3; B-03, Q-12), in order:
    #
    # 1. starts the service when it is not answering;
    # 2. asks for an update check in the background, which never holds the opening up (§5; the check is P8-05's);
    # 3. focuses the Brain already open: on macOS the browser tab, found by process (MacBrowsers), or the installed
    #    app's window; otherwise opens the session link, with a one-time code handed over out of sight (Handoff);
    # 4. returns.
    class Opener
      # The release's update check, run in the background when the release has one (P8-05 adds it).
      UPDATE_CHECK_TASK = "lib/tasks/update.rake"

      # The release this code runs from, whose locale names the sign-in page.
      LOCALE = File.expand_path("../../../config/locales/pt-BR.yml", __dir__)

      def initialize(instance, runner:, service:, browsers: nil, out: $stdout, err: $stderr, update_check: true, focus: true, up_timeout: 120, code_wait: 120)
        @instance = instance
        @runner = runner
        @service = service
        @browsers = browsers || (MacBrowsers.new(runner:, home: instance.home) if instance.macos?)
        @handoff = Handoff.new(instance)
        @out = out
        @err = err
        @update_check = update_check
        @focus = focus
        @up_timeout = up_timeout
        @code_wait = code_wait
      end

      def call
        if @service.ensure_running(timeout: @up_timeout)
          check_for_update if @update_check
          if show
            0
          else
            @err.puts "Não consegui abrir o navegador; abra #{@instance.base_url} nele."
            @err.puts "Para abrir o navegador do Windows, instale o pacote wslu (ele traz o comando wslview)." if @instance.wsl?
            1
          end
        else
          @err.puts "O #{Instance::NAME} não respondeu em #{@instance.base_url}. O registro dele está em #{@instance.log_file}."
          1
        end
      end

      private
        def check_for_update
          if @instance.current_dir.join(UPDATE_CHECK_TASK).file? && (environment = @service.environment)
            @runner.spawn_detached(RbConfig.ruby, "bin/rails", "brain:update:check", env: environment.merge("HOME" => @instance.home.to_s),
              unsetenv_others: true, chdir: @instance.current_dir, log: @instance.log_file)
          end
        end

        def show
          if @instance.macos? then show_on_macos
          elsif @instance.wsl? then show_on_windows
          else show_on_linux
          end
        end

        # Asking a browser for its tabs takes macOS's Automation consent, once per browser. The installer's own opening
        # skips it (`focus: false`, `--no-focus`), so installing shows no prompt that is not the system's own (spec/08 §1);
        # the icon asks, as Brain 2's did.
        def show_on_macos
          case (found = @focus ? @browsers.focus(prefix: "#{@instance.base_url}/", signed_out_title:) : nil)
          when :focused
            @out.puts "Brain em primeiro plano."
            true
          when Array
            _, family, pid = found
            hand_over { |link| @browsers.navigate(family, pid, prefix: "#{@instance.base_url}/", url: link) || @browsers.open_url(link) }
          else
            app = @browsers.installed_app(origin: @instance.base_url, name: Instance::NAME)
            hand_over { |link| (app && @browsers.open_in_app(app, link)) || @browsers.open_url(link) }
          end
        end

        # WSL2: wslview and the Windows browser take what they open on their command line, so they get a page in the data
        # folder that only the owner can read, and the page holds the link.
        def show_on_windows
          code = @handoff.mint
          page = @handoff.page(code)
          if @runner.run("wslview", page, timeout: 30, output: false).ok?
            @handoff.reap_later(code, page:, wait: @code_wait)
            @out.puts "Abri o Brain no navegador."
            true
          else
            @handoff.void(code, page:)
            false
          end
        end

        # Linux: the link goes on xdg-open's command line, as the installer's did (P8-02). A page would keep it off, but
        # the browsers Ubuntu ships are snaps, and a snap reads no hidden folder of the home (snapd's `home` interface),
        # so it could not open a page in `~/.local/share/brain`; and there is no other place both owner-only and visible
        # to a confined browser. The code still lives for one redemption, 0600, never logged, and voided when unused.
        def show_on_linux
          if @instance.env["DISPLAY"].to_s != "" || @instance.env["WAYLAND_DISPLAY"].to_s != ""
            hand_over { |link| @runner.run("xdg-open", link, timeout: 30, output: false).ok? }
          else
            false
          end
        end

        def hand_over
          code = @handoff.mint
          if yield(@handoff.link(code))
            @handoff.reap_later(code, wait: @code_wait)
            @out.puts "Abri o Brain no navegador."
            true
          else
            @handoff.void(code)
            false
          end
        end

        # The sign-in page's title, so a Brain tab whose session is gone gets a new code instead of only coming forward.
        def signed_out_title
          YAML.safe_load_file(LOCALE).dig("pt-BR", "sessions", "required", "title") if File.file?(LOCALE)
        rescue Psych::Exception, SystemCallError
          nil
        end
    end
  end
end
