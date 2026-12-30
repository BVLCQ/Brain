module Brain2Import
  # What of this computer is this Brain 2's (P9-03a): the services that start it by themselves, its lines of the crontab and the
  # processes of its screen, told apart from another Brain 2's and from what he wrote himself. The Core reads the computer and hands it over;
  # nothing is read or run here but whether two addresses are one folder. The names are docs/reference/v2's, and a service is known by
  # them and by the folder written inside it, never by the ending of its name.
  class Running
    PREFIX = "com.segundo-cerebro."
    MARK = /#\s*segundo-cerebro nightly\s*\z/
    # `brain` run by itself or by Python, by its whole address or by a short one, which does not say whose it is.
    COMMAND = %r{\A(?:\S*python[\d.]*(?: -\S+)* )?(?<program>(?:/.*?/|\./)?brain) (?<verb>serve|nightly)(?: |\z)}i

    def initialize(folder)
      @root = Folder.new(folder).root
    end

    # `services` are `{ "name", "text" }` (no text: a file that does not read), `crontab` its text, `processes` are `{ "pid", "command" }`.
    # `unread`, `unsure` and `at_work` are why it cannot be stopped now; `others` and `mentions` stay as they are.
    def sort(services:, crontab:, processes:)
      kinds = services.group_by { kind_of(it) }
      ours, others = crontab.lines.select { it.scrub.match?(MARK) && !it.scrub.match?(/\A\s*#/) }.partition { here?(it.scrub[/\bcd (.+?) && /, 1]) }
      screens, routines = told(processes, "serve"), told(processes, "nightly")

      { "services" => names(kinds[:ours]), "unread" => names(kinds[:unread]), "mentions" => names(kinds[:mentions]),
        "lines" => ours, "others" => names(kinds[:others]).size + others.size,
        "screens" => screens.fetch(:ours, []), "unsure" => screens.key?(:unsure), "at_work" => routines.except(:others).any? }
    end

    private
      def names(services) = services.to_a.map { it["name"] }

      def kind_of(service)
        paths = service["text"].to_s.scrub.scan(%r{<string>(.*?)</string>}m).flatten.map { CGI.unescapeHTML(it) }.select { it.start_with?("/") }

        if service["name"].start_with?(PREFIX)
          if paths.any? { inside?(it) } then :ours
          else paths.any? { it.end_with?("/brain") } ? :others : :unread
          end
        elsif service["text"].to_s.scrub.match?(%r{#{Regexp.escape(@root.to_s)}(?=[/\s"'<]|\z)}) then :mentions
        end
      end

      # The processes of a verb, by whose they are. One whose address leads nowhere, or that has none, is nobody's for sure.
      def told(processes, verb)
        processes.group_by { |process| COMMAND.match(process["command"].to_s.scrub)&.then { whose(it[:program]) if it[:verb] == verb } }
          .except(nil).transform_values { |ones| ones.map { it["pid"] } }
      end

      def whose(program)
        folder = File.dirname(program)
        if !program.start_with?("/") then :unsure
        elsif here?(folder) then :ours
        else File.directory?(folder) ? :others : :unsure
        end
      end

      def inside?(path) = Pathname(path).ascend.any? { here?(it) }
      def here?(path) = path.present? && File.identical?(path.to_s, @root)
  end
end
