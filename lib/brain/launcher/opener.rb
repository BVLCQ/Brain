# frozen_string_literal: true

require "rbconfig"
require "yaml"

module Brain
  module Launcher
    # `brain open`, what the icon runs (spec/08 §3; B-03, Q-12), in order:
    #
    # 0. while an update is switching versions, starts nothing (it stops and starts the service itself, and a Brain started
    #    then would open databases that are being migrated): says so, waits for the update to end and Brain to answer, and
    #    opens Atualização, where its outcome is told;
    # 1. starts the service when it is not answering;
    # 2. asks for an update check in the background, which never holds the opening up (§5; the check is P8-05's);
    # 3. focuses the Brain already open: on macOS the browser tab, found by process (MacBrowsers), or the installed
    #    app's window; otherwise opens the session link, with a one-time code handed over out of sight (Handoff);
    # 4. returns.
    #
    # What it cannot do it says in plain words on stderr, which the icon shows: macOS's dialog carries the last line (Icon),
    # and on a Linux desktop it goes to a notification (`notify-send`, else a `zenity` dialog; with neither, the log alone).
    class Opener
      # The release's update check, run in the background when the release has one (P8-05 adds it).
      UPDATE_CHECK_TASK = "lib/tasks/update.rake"

      # An updater that holds its lock and has gone quiet keeps Brain closed (#270): only its end, or a restart of the
      # machine (which drops the lock, and the next start settles the update by renames), opens it again. The text is the
      # locale's `update.wedged`; this one stands in when the locale cannot be read.
      WEDGED = "Uma atualização está segurando o Brain fechado e parou de dar notícias. Ele abre quando ela terminar; se nada mudar, " \
        "reinicie o computador e clique no ícone de novo: o Brain termina de arrumar a atualização ao ligar, sem apagar nada."

      # The release this code runs from, whose locale names the sign-in page.
      LOCALE = File.expand_path("../../../config/locales/pt-BR.yml", __dir__)
      RESTORE_LOCALE = File.expand_path("../../../config/locales/pt-BR/restore.yml", __dir__)

      RESTORE_WEDGED = "Uma restauração está segurando o Brain fechado e parou de dar notícias. Ele abre quando ela terminar; se nada mudar, " \
        "reinicie o computador e clique no ícone de novo: o Brain fica inteiro, o de antes ou o restaurado, sem apagar nada."
      BUSY = {
        update: "O %{app} está sendo atualizado agora. Não vou ligá-lo no meio da atualização; abro a tela Atualização assim que ele responder.",
        restore: "O %{app} está sendo restaurado agora. Não vou ligá-lo no meio da troca; abro assim que ele responder."
      }.freeze
      UNFINISHED = {
        update: "A atualização ainda não terminou. Clique no ícone de novo daqui a pouco.",
        restore: "A restauração ainda não terminou. Clique no ícone de novo daqui a pouco."
      }.freeze
      # Where each one's words are, the folders it leaves, and what to say when the words cannot be read.
      REFUSED = {
        update: [ "update.refused", %w[ previous failed backup ],
          "O Brain não abriu porque a última atualização não terminou. Seus dados estão em %{storage} e em %{update}; nada foi apagado." ],
        restore: [ "restores.refused", %w[ kept staging failed ],
          "O Brain não abriu porque a última restauração não terminou. Seus dados estão em %{data} e em %{update}; nada foi apagado." ]
      }.freeze

      def initialize(instance, runner:, service:, browsers: nil, out: $stdout, err: $stderr, update_check: true, focus: true, up_timeout: 120, code_wait: 120, update_wait: 900,
                     sleeper: ->(seconds) { sleep(seconds) })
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
        @update_wait = update_wait
        @sleeper = sleeper
        @landing = nil
      end

      def call
        return 1 unless wait_for_update

        if @service.ensure_running(timeout: @up_timeout)
          check_for_update if @update_check
          if show
            0
          else
            tell "Não consegui abrir o navegador; abra #{@instance.base_url} nele."
            tell "Para abrir o navegador do Windows, instale o pacote wslu (ele traz o comando wslview)." if @instance.wsl?
            1
          end
        elsif (what, job = @service.refusal)
          tell refused_text(what, job)
          1
        elsif (what = @service.wedged)
          tell wedged_text(what)
          1
        else
          tell "O #{@instance.name} não respondeu em #{@instance.base_url}. O registro dele está em #{@instance.log_file}."
          1
        end
      end

      private
        # true when no update or restore is running (any more) or Brain answers anyway; false when the owner has to come back
        # later.
        def wait_for_update
          return true unless (what = @service.switching)

          @landing = :update if what == :update
          return true if @service.up?

          if (stuck = @service.wedged)
            tell wedged_text(stuck)
            return false
          end

          @err.puts format(BUSY.fetch(what), app: @instance.name)
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + @update_wait
          while @service.updating? && !@service.up?
            if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
              stuck = @service.wedged
              tell stuck ? wedged_text(stuck) : UNFINISHED.fetch(what)
              return false
            end
            @sleeper.call(2)
          end
          true
        end

        # A line for the owner: on stderr, whose last line macOS's icon shows in its dialog, and on a Linux desktop as a
        # notification too, since a .desktop entry shows nothing of what its program says. A missing tool is no failure.
        def tell(text)
          @err.puts text
          notify(text) if desktop_linux?
        end

        def desktop_linux?
          !@instance.macos? && !@instance.wsl? && (@instance.env["DISPLAY"].to_s != "" || @instance.env["WAYLAND_DISPLAY"].to_s != "")
        end

        # notify-send exits at once; zenity's dialog waits for a click, so it runs detached. Neither one goes through a shell,
        # and a missing one is a failed result, never an error.
        def notify(text)
          return if @runner.run("notify-send", "--app-name=#{@instance.name}", "--", @instance.name, text, timeout: 5, output: false).ok?

          @runner.spawn_detached("zenity", "--error", "--no-markup", "--title=#{@instance.name}", "--text=#{text}")
        end

        # Why Brain stayed closed after an update or a restore it could not settle, with the folders that hold the data
        # (config/locales/pt-BR.yml). One text per shape the renames could not settle (`refused`: no_storage, occupied,
        # mismatch; #270), the general one for a job that names none, and a fallback of its own when the locale cannot be read.
        def refused_text(what, job)
          scope, folders, unread = REFUSED.fetch(what)
          shape = job["refused"].to_s.match?(/\A[a-z_]+\z/) ? job["refused"] : "unknown"
          text = [ locale_text("#{scope}.#{shape}"), locale_text("#{scope}.unknown") ].find { it.is_a?(String) } || unread
          text.gsub("%{storage}", @instance.data_dir.join("storage").to_s).gsub("%{update}", @instance.data_dir.join(what.to_s).to_s)
            .gsub("%{data}", @instance.data_dir.to_s).gsub("%{folders}", folders.map { "#{it}-#{job["id"]}" }.join(", "))
        end

        def wedged_text(what)
          key, stand_in = { update: [ "update.wedged", WEDGED ], restore: [ "restores.wedged", RESTORE_WEDGED ] }.fetch(what)
          locale_text(key).then { it.is_a?(String) ? it : stand_in }
        end

        def locale_text(key)
          [ LOCALE, RESTORE_LOCALE ].each do |file|
            found = YAML.safe_load_file(file).dig("pt-BR", *key.split(".")) if File.file?(file)
            return found if found
          end
          nil
        rescue Psych::Exception, SystemCallError
          nil
        end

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
            app = @browsers.installed_app(origin: @instance.base_url, names: [ AppName::FIRST, @instance.name ].uniq)
            hand_over { |link| (app && @browsers.open_in_app(app, link)) || @browsers.open_url(link) }
          end
        end

        # WSL2: wslview and the Windows browser take what they open on their command line, so they get a page in the data
        # folder that only the owner can read, and the page holds the link.
        def show_on_windows
          code = @handoff.mint
          page = @handoff.page(code, to: @landing)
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
          if yield(@handoff.link(code, to: @landing))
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
