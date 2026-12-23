module GitRepos
  # The local `git` of one repository, for reading and fetching only (G-04; Brain 2's repos.py:14-59): never pull, merge,
  # checkout or push. Every call runs `git` itself, never a shell, with stdin closed, no prompt, no pager, no optional
  # locks, no hooks and no file-system monitor, so a read never asks, waits or writes the work tree; and each call has a
  # deadline, past which its whole process group is killed. Output is bytes: a caller decodes what it shows.
  class Git
    class Failed < StandardError; end

    # Brain 2's repos.py: 30 s per call, 120 s for a fetch and a long log.
    TIMEOUT = 30
    LONG_TIMEOUT = 120
    # Past this much output a call is cut short and fails: no read Brain makes needs more.
    OUTPUT_LIMIT = 16 * 1024 * 1024
    # How long the pipes may stay open once git exited (a child it left behind holding them).
    DRAIN = 5

    # Settings for every call: none of them writes, runs a repository's own code or waits on anyone.
    SETTINGS = { "core.fsmonitor" => "false", "core.hooksPath" => File::NULL, "fetch.recurseSubmodules" => "false",
      "gc.auto" => "0", "maintenance.auto" => "false", "credential.interactive" => "false", "color.ui" => "false" }.freeze
    # The environment git keeps: where it runs and whose settings and keys it uses (the owner's remotes and agent).
    KEPT = %w[ PATH HOME USER LOGNAME USERNAME USERPROFILE HOMEDRIVE HOMEPATH SYSTEMROOT APPDATA LOCALAPPDATA TMPDIR TEMP TMP SSH_AUTH_SOCK ].freeze
    QUIET = { "GIT_TERMINAL_PROMPT" => "0", "GIT_OPTIONAL_LOCKS" => "0", "GIT_PAGER" => "cat", "PAGER" => "cat", "LC_ALL" => "C",
      "GCM_INTERACTIVE" => "never" }.freeze

    def initialize(folder)
      @folder = folder.to_s
    end

    # Runs `git <args>` in the folder and answers its output, or raises Failed with git's last line of error, cleaned of
    # any credential in an address.
    def call(*args, timeout: TIMEOUT)
      run(args.map(&:to_s), timeout)
    end

    # Whether the call succeeds, for the questions git answers by its exit (`cat-file -e`).
    def succeeds?(*args)
      call(*args)
      true
    rescue Failed
      false
    end

    private
      def run(args, timeout)
        out_reader, out_writer = IO.pipe
        err_reader, err_writer = IO.pipe
        [ out_reader, err_reader ].each(&:binmode)

        pid = Process.spawn(environment, "git", *settings, "-C", @folder, *args, in: File::NULL, out: out_writer, err: err_writer,
          unsetenv_others: true, close_others: true, **group)
        [ out_writer, err_writer ].each(&:close)
        readers = [ out_reader, err_reader ].map { |io| Thread.new { read(io) } }
        waiter = Process.detach(pid)

        unless waiter.join(timeout)
          kill(pid)
          raise Failed, I18n.t("git_repos.errors.timeout", command: args.first, seconds: timeout)
        end

        out, err = readers.map { it.join(DRAIN)&.value }
        raise Failed, I18n.t("git_repos.errors.timeout", command: args.first, seconds: timeout) if out.nil?
        raise Failed, I18n.t("git_repos.errors.too_long", command: args.first) if out == :too_long

        waiter.value.success? ? out : raise(Failed, failure(args.first, err))
      rescue Errno::ENOENT
        raise Failed, I18n.t("git_repos.errors.missing")
      ensure
        kill(pid) if pid
        readers&.each { it.kill if it.alive? }
        [ out_reader, err_reader, out_writer, err_writer ].each { it&.close unless it&.closed? }
      end

      # The bytes until the pipe closes, or :too_long once past the limit (it keeps draining so git never blocks).
      def read(io)
        buffer = +"".b
        begin
          loop do
            chunk = io.readpartial(64 * 1024)
            buffer << chunk if buffer.bytesize <= OUTPUT_LIMIT
          end
        rescue EOFError, IOError
          nil
        end
        buffer.bytesize > OUTPUT_LIMIT ? :too_long : buffer
      end

      def failure(command, err)
        line = err.is_a?(String) ? err.force_encoding(Encoding::UTF_8).scrub("?").lines.map(&:strip).reject(&:empty?).last : nil
        detail = Text.secretless(Text.line(line.to_s)).truncate(300)
        I18n.t("git_repos.errors.failed", command:, detail: detail.presence || I18n.t("git_repos.errors.no_detail"))
      end

      # Read name by name: Windows' environment ignores the case of a name (`Path`), and ENV[] does too.
      def environment
        KEPT.filter_map { |name| [ name, ENV[name] ] if ENV[name] }.to_h.merge(QUIET)
      end

      def settings
        SETTINGS.flat_map { |name, value| [ "-c", "#{name}=#{value}" ] }
      end

      # Its own process group, so a deadline kills git and whatever it started (ssh, a credential helper).
      def group
        Gem.win_platform? ? { new_pgroup: true } : { pgroup: true }
      end

      def kill(pid)
        Process.kill("KILL", Gem.win_platform? ? pid : -pid)
      rescue Errno::ESRCH, Errno::EPERM
        nil
      end
  end
end
