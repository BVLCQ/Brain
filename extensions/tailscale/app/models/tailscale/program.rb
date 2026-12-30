module Tailscale
  # The owner's own Tailscale program, run with fixed words and never through a shell. Each call has a time limit, past which its whole
  # process group is ended, and what it answers is data. What it prints names people and devices of his network, so nothing of it is ever
  # part of an error, of the log or of a page.
  #
  # Only an installed Brain knows where to look. A checkout and the suite have no place of their own, so neither can run the program
  # of the computer they are on (P8-17), and neither can the demo: a test gives its own places, and test_helper.rb closes the servers it starts in production too.
  class Program
    # Why a call came to nothing: :missing, :unusable (it is there and does not run), :silent (past its time), :closed (Tailscale is not
    # running), :refused (no permission) or :unread (it answered what Brain does not know).
    class Failed < StandardError
      attr_reader :why

      def initialize(why)
        @why = why
        super("tailscale: #{why}")
      end
    end

    # Under WSL2 it is Windows' program: Tailscale says to run it there and never inside WSL2.
    MAC = %w[ /Applications/Tailscale.app/Contents/MacOS/Tailscale /usr/local/bin/tailscale /opt/homebrew/bin/tailscale ].freeze
    PLACES = {
      "apple_silicon" => MAC, "intel_mac" => MAC,
      "linux" => %w[ /usr/bin/tailscale /usr/local/bin/tailscale /usr/sbin/tailscale /snap/bin/tailscale ].freeze,
      "wsl2" => [ "/mnt/c/Program Files/Tailscale/tailscale.exe" ].freeze
    }.freeze
    class_attribute :places, default: Rails.env.local? || ENV["BRAIN_DEMO"] == "1" || ENV["BRAIN_TAILSCALE"] == "none" ? {} : PLACES, instance_accessor: false

    # The most seconds a question and a change may take when he turns the address on or off, on a computer that is busy. `look` is for all that
    # is asked together for a page, starts included: the Core waits five for the whole answer (Phone::Look::Asked).
    class_attribute :patience, default: { look: 4.5, read: 10, write: 15 }.freeze, instance_accessor: false

    # How long a pipe may stay open once the program ended.
    DRAIN = 1
    OUTPUT_LIMIT = 1024 * 1024
    KEPT = %w[ HOME USER LOGNAME TMPDIR XDG_RUNTIME_DIR WSL_INTEROP WSL_DISTRO_NAME ].freeze
    # On macOS the program inside the app opens the app's window without the first.
    ALWAYS = { "TAILSCALE_BE_CLI" => "1", "LC_ALL" => "C" }.freeze

    # Opens a window of his, and waits for nothing.
    class_attribute :opener, instance_accessor: false, default: ->(command, environment) {
      Process.detach(Process.spawn(environment, *command, in: File::NULL, out: File::NULL, err: File::NULL, unsetenv_others: true, close_others: true, pgroup: true))
    }

    # Where Windows' own opener is under WSL2: the login service's PATH has no folder of Windows.
    WINDOWS = "/mnt/c/Windows".freeze
    NOT_RUN = [ 126, 127 ].freeze
    CLOSED = /failed to connect|is tailscale running|not running/i
    REFUSED = /access denied|permission denied|--operator|must be root/i

    attr_reader :path

    # The first of this system's places that has it. `within` is how long, in seconds, all that is asked of this one may take together.
    def self.find(within: nil)
      there = places.fetch(Brain::Extensions.platform, []).select { File.file?(it) }
      new(there.find { File.executable?(it) } || raise(Failed.new(there.any? ? :unusable : :missing)), within:)
    end

    def initialize(path, within: nil)
      @path = path
      @ends = now + within if within
    end

    # Whether it has a window to open: Linux's and the open source one of macOS have none.
    def window? = window.present?

    def show
      raise Failed.new(:unusable) unless window?

      self.class.opener.call(window, ENV.to_h.slice(*KEPT).merge("PATH" => [ ENV["PATH"], WINDOWS ].compact.join(":")))
    end

    # What it says in JSON. The parser's own error quotes the text, so it goes no further.
    def json(*words)
      JSON.parse(call(*words).force_encoding(Encoding::UTF_8).scrub)
    rescue JSON::ParserError
      raise Failed.new(:unread), cause: nil
    end

    # Runs it with these words and answers the bytes it printed.
    def call(*words, seconds: self.class.patience[:read])
      ends = [ now + seconds, @ends ].compact.min
      raise Failed.new(:silent) if ends <= now

      out_reader, out_writer = IO.pipe
      err_reader, err_writer = IO.pipe
      pid = Process.spawn(environment, [ path, path ], *words, in: File::NULL, out: out_writer, err: err_writer, chdir: File.dirname(path),
        unsetenv_others: true, close_others: true, pgroup: true)
      [ out_writer, err_writer ].each(&:close)
      readers = [ out_reader, err_reader ].map { |io| Thread.new { read(io) } }
      waiter = Process.detach(pid)
      raise Failed.new(:silent) unless waiter.join([ ends - now, 0 ].max)

      kill(pid)
      out, err = readers.map { it.join(@ends ? (@ends - now).clamp(0, DRAIN) : DRAIN)&.value }
      raise Failed.new(why(waiter.value.exitstatus, err)) unless waiter.value.success?
      raise Failed.new(:unread) if out.nil? || out.bytesize > OUTPUT_LIMIT

      out
    rescue Errno::ENOENT
      raise Failed.new(:missing), cause: nil
    rescue SystemCallError
      raise Failed.new(:unusable), cause: nil
    ensure
      kill(pid) if pid
      readers&.each(&:kill)
      [ out_reader, out_writer, err_reader, err_writer ].each { it.close unless it.nil? || it.closed? }
    end

    private
      # The system's own opener with Tailscale's window as its one argument: the app the program is inside of, or, on Windows, the one beside it.
      def window
        if (app = path[%r{\A/.+?\.app(?=/)}])
          [ "open", app ]
        elsif (drive, folder = path.match(%r{\A/mnt/([a-z])/(.+)/[^/]+\.exe\z})&.captures)
          [ "explorer.exe", "#{drive.upcase}:\\#{folder.tr("/", "\\")}\\tailscale-ipn.exe" ]
        end
      end

      # A little past the limit is enough to know that it is past it; the rest is read and dropped, so the program never waits.
      def read(io)
        said = +"".b
        loop do
          chunk = io.readpartial(64 * 1024)
          said << chunk if said.bytesize <= OUTPUT_LIMIT
        end
      rescue IOError
        said
      end

      # A file that is no program at all ends as a shell says that it cannot run it.
      def why(code, err)
        return :unusable if NOT_RUN.include?(code)

        said = err.to_s.dup.force_encoding(Encoding::UTF_8).scrub
        said.match?(REFUSED) ? :refused : said.match?(CLOSED) ? :closed : :unread
      end

      def environment = ENV.to_h.slice(*KEPT).merge(ALWAYS)

      def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      def kill(pid)
        Process.kill("KILL", -pid)
      rescue Errno::ESRCH, Errno::EPERM
        nil
      end
  end
end
