module Brain2Import
  # What of this computer is this Brain 2's (P9-03a): the services that start it by themselves, its lines of the crontab and the
  # processes of its screen, told apart from another Brain 2's and from what he wrote himself. The Core reads the computer and hands it over, and
  # its block says where the address of a program leads; nothing is read or run here but whether an address is a folder, and this one. The names are docs/reference/v2's, and a service is known by
  # them and by the folder written inside it, never by the ending of its name.
  class Running
    PREFIX = "com.segundo-cerebro."
    MARK = /#\s*segundo-cerebro nightly\s*\z/
    LINE = /\bcd (.+?) && /
    # `brain` run by itself or by Python, by its whole address or by a short one, which does not say whose it is.
    COMMAND = %r{\A(?:\S*python[\d.]*(?: -\S+)* )?(?<program>(?:/.*?/|[^\s/]\S*?/)?brain) (?<verb>serve|nightly)(?: |\z)}i

    # How Brain 2's launcher marks an icon as its own, and the folder it opens: in a Mac's Info.plist, and in a .desktop entry.
    ICON_MARKS = { "<string>app.segundo-cerebro.painel</string>" => %r{<key>SegundoCerebroHome</key>\s*<string>(.*?)</string>}m,
      "X-segundo-cerebro-launcher=true" => /^X-SegundoCerebroHome=(.*)$/ }.freeze

    def initialize(folder)
      @root = Folder.new(folder).root
      @cited = %r{#{Regexp.escape(@root.to_s)}(?=[/\s"'<;]|\z)}
    end

    # `services` are `{ "name", "text" }` (no text: a file that does not read), `crontab` its text, `processes` are `{ "pid", "command" }`.
    # `unread`, `untold`, `unsure` and `at_work` are why it cannot be stopped now; `others`, `mentions` and `cites` stay as they are.
    def sort(services:, crontab:, processes:, &real)
      @real = real
      kinds = services.group_by { kind_of(it) }
      lines = crontab.lines.group_by { line_of(it.scrub) }
      screens, routines = told(processes, "serve"), told(processes, "nightly")

      { "services" => names(kinds[:ours]), "unread" => names(kinds[:unread]), "mentions" => names(kinds[:mentions]),
        "lines" => lines[:ours].to_a, "untold" => lines[:untold].to_a, "cites" => lines[:cites].to_a.map { it.scrub.strip },
        "others" => names(kinds[:others]).size + lines[:others].to_a.size,
        "screens" => screens.fetch(:ours, []), "unsure" => screens.key?(:unsure), "at_work" => routines.except(:others).any? }
    end

    # Whether an agent's server is this Brain 2's: its `brain`, asked for `mcp` and nothing else, on this folder, which the entry's own `home`
    # says when it has one, since one program may serve many folders; else where the program is (P9-03b).
    def registered?(command, args, home, &real)
      @real = real
      return false unless command.is_a?(String) && File.basename(command) == "brain" && args == [ "mcp" ]

      home.nil? ? whose(command) == :ours : here?(home.to_s)
    end

    def icon?(text)
      home = ICON_MARKS.find { |mark, _| text.include?(mark) }&.then { |_, place| text[place, 1] }
      home.present? && here?(CGI.unescapeHTML(home.strip))
    end

    def program?(path, &real)
      @real = real
      whose(path) == :ours
    end

    private
      def names(services) = services.to_a.map { it["name"] }

      def kind_of(service)
        paths = service["text"].to_s.scrub.scan(%r{<string>(.*?)</string>}m).flatten.map { CGI.unescapeHTML(it) }.select { it.start_with?("/") }

        if service["name"].start_with?(PREFIX)
          if paths.any? { inside?(it) } then :ours
          else paths.any? { it.end_with?("/brain") || another?(it) } ? :others : :unread
          end
        elsif service["text"].to_s.scrub.match?(@cited) then :mentions
        end
      end

      # Whose a line of the crontab is: Brain 2's, by its mark, or his own that cites the folder. A marked one whose folder is not plainly there
      # (a quote, `~`, no folder at all) is nobody's for sure.
      def line_of(line)
        place = line[LINE, 1] if line.match?(MARK)
        if line.match?(/\A\s*#/) then nil
        elsif !line.match?(MARK) then :cites if line.match?(@cited)
        elsif !place&.start_with?("/") || !File.directory?(place) then :untold
        else here?(place) ? :ours : :others
        end
      end

      # The processes of a verb, by whose they are. One whose address leads to no Brain 2, or that has a short one, is nobody's for sure.
      def told(processes, verb)
        processes.group_by { |process| COMMAND.match(process["command"].to_s.scrub)&.then { whose(it[:program]) if it[:verb] == verb } }
          .except(nil).transform_values { |ones| ones.map { it["pid"] } }
      end

      def whose(program)
        real = @real.call(program) if program.start_with?("/")
        if real.nil? then :unsure
        elsif here?(File.dirname(program)) || here?(File.dirname(real)) then :ours
        else brain2?(File.dirname(real)) ? :others : :unsure
        end
      end

      def another?(path) = Pathname(path).ascend.any? { brain2?(it) }
      def brain2?(folder) = File.directory?(File.join(folder, Folder::PROGRAM))

      def inside?(path) = Pathname(path).ascend.any? { here?(it) }
      def here?(path) = path.present? && File.identical?(path.to_s, @root)
  end
end
