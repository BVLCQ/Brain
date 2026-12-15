module Brain2Import
  # Brain 2's plan, `vault/PLANNING/goals.md` (planning.parse, the oracle): `## GOAL-1 — título`, its meta lines,
  # `### PROJ-1 — título`, and deliverable lines `- [ ] PROJ-1.1 título · prazo: … · peso: …`, with `[x]` done and `[-]`
  # cancelled. Legacy codes (`G1`, `P1`, `P1.1`) are read as the current ones (C-04). Comments and fenced blocks are
  # skipped, keeping line numbers; the `<!-- removidos: … -->` tombstone names retired codes, which are never reused.
  # Lines split on "\n" only (planning._lines). The result is plain data, for Brain::Extensions::CoreImport.
  class GoalsFile
    PATH = "vault/PLANNING/goals.md"

    GOAL = /\A##\s+(GOAL-\d+|G\d+)\s*[—–-]\s*(.+?)\s*\z/
    PROJECT = /\A###\s+(PROJ-\d+|P\d+)\s*[—–-]\s*(.+?)\s*\z/
    DELIVERABLE = /\A(\s*-\s+\[)( |x|X|-)(\]\s+)(PROJ-\d+\.\d+|P\d+\.\d+)\s+(.+?)\s*\z/
    RETIRED = /^[ \t]*<!--\s*removidos[^:>]*:\s*([^>]*?)\s*-->[ \t]*$/
    META = /\A\s*-\s+([^\[\]:]{2,24}):\s*(.+?)\s*\z/
    H2 = /\A##\s+/
    STATUS_ALIASES = { "fechado" => "finalizado", "fechada" => "finalizado", "ativa" => "ativo", "congelada" => "congelado" }.freeze
    DATE = /\A\d{4}-\d{2}-\d{2}\z/

    attr_reader :goals, :retired, :warnings

    def self.read(path)
      new(File.file?(path) ? File.read(path, encoding: "UTF-8") : "")
    end

    def initialize(text)
      @goals, @warnings = [], []
      @retired = text.scan(RETIRED).flat_map { it.first.split(/\s*·\s*/) }.compact_blank.map { code(it) }.uniq
      parse(text)
    end

    # Goals with their projects and deliverables, as frozen hashes.
    def to_h
      { goals:, retired:, warnings: }.deep_dup.then { JSON.parse(it.to_json, freeze: true) }
    end

    private
      def parse(text)
        goal = project = nil
        in_deliverable = false

        lines(text).each.with_index(1) do |line, number|
          in_deliverable = false if line.start_with?("#")

          if (match = GOAL.match(line))
            goal = { "code" => code(match[1]), "title" => match[2], "meta" => {}, "projects" => [] }
            @goals << goal
            project = nil
          elsif H2.match?(line)
            goal = project = nil
          elsif (match = PROJECT.match(line))
            project = add_project(goal, code(match[1]), match[2], number)
          elsif (match = DELIVERABLE.match(line))
            in_deliverable = add_deliverable(project, match, number)
          elsif in_deliverable && line[0]&.match?(/[[:space:]]/)
            next
          elsif (match = META.match(line)) && (target = project || goal)
            target["meta"][fold(match[1])] = match[2]
          end
        end
        finish
      end

      def add_project(goal, code, title, number)
        if goal
          { "code" => code, "title" => title, "meta" => {}, "deliverables" => [] }.tap { goal["projects"] << it }
        else
          @warnings << "linha #{number}: projeto #{code} fora de um goal — ignorado"
          nil
        end
      end

      def add_deliverable(project, match, number)
        box, code, rest = match[2], code(match[4]), match[5]
        unless project
          @warnings << "linha #{number}: entregável #{code} fora de um projeto — ignorado"
          return false
        end

        title, segments = segments_of(rest)
        project["deliverables"] << {
          "code" => code, "title" => title, "state" => state_of(box, segments), "due_on" => date(segments["prazo"]),
          "done_on" => date(segments["feito"]), "weight" => weight(segments["peso"])
        }
        true
      end

      def state_of(box, segments)
        case box
        when "x", "X" then "feito"
        when "-" then "cancelado"
        else fold(segments["estado"].to_s).in?([ "em-andamento", "em andamento" ]) ? "em-andamento" : "nao-iniciado"
        end
      end

      def segments_of(rest)
        title, *parts = rest.split("·").map(&:strip)
        segments = parts.each_with_object({}) do |part, seen|
          if part.include?(":")
            key, value = part.split(":", 2)
            seen[fold(key)] = value.strip
          elsif part.present?
            seen[fold(part)] = "sim"
          end
        end
        [ title, segments ]
      end

      # Meta lines become the plan's fields: status (in today's words), horizon, why, owner.
      def finish
        @goals.each do |goal|
          meta = goal.delete("meta")
          goal.merge!("status" => status(meta["status"]), "horizon_on" => date(meta["horizonte"]), "why" => meta["por que"] || meta["porque"])
          goal["projects"].each do |project|
            meta = project.delete("meta")
            project.merge!("status" => status(meta["status"]), "owner" => meta["dono"])
          end
        end
      end

      def status(value)
        folded = fold(value.presence || "ativo")
        STATUS_ALIASES.fetch(folded, folded)
      end

      # util.parse_date: the first ten characters, as an ISO date; anything else is no date (planning warns).
      def date(value)
        Date.iso8601(value.to_s.strip[0, 10]).iso8601 if value.to_s.strip[0, 10].match?(DATE)
      rescue Date::Error
        nil
      end

      def weight(value)
        value.to_s.strip.match?(/\A-?\d+\z/) ? [ value.to_i, 1 ].max : 1
      end

      # planning._lines: only "\n" ends a line; the trailing empty one goes.
      def lines(text)
        strip_comments(text.split("\n", -1).tap { it.pop if it.last == "" })
      end

      # Lines inside <!-- --> or ``` become empty, so the numbering holds (planning._strip_comments).
      def strip_comments(lines)
        in_html = in_fence = false
        lines.map do |line|
          if in_fence
            in_fence = false if line.strip.start_with?("```")
            ""
          elsif in_html
            in_html = false if line.include?("-->")
            ""
          elsif line.strip.start_with?("```")
            in_fence = true
            ""
          else
            line = line.gsub(/<!--.*?-->/, "")
            if line.include?("<!--")
              in_html = true
              line.split("<!--", 2).first
            else
              line
            end
          end
        end
      end

      def code(value)
        value = value.to_s.strip
        if (match = /\AG(\d+)\z/i.match(value))
          "GOAL-#{match[1].to_i}"
        elsif (match = /\AP(\d+)(?:\.(\d+))?\z/i.match(value))
          "PROJ-#{match[1].to_i}#{".#{match[2].to_i}" if match[2]}"
        elsif (match = /\A(GOAL|PROJ)-(\d+)(?:\.(\d+))?\z/i.match(value))
          "#{match[1].upcase}-#{match[2].to_i}#{".#{match[3].to_i}" if match[3]}"
        else
          value
        end
      end

      # util.fold: lowercase without accents, spaces collapsed, so `Por quê` reads as `por que`.
      def fold(value)
        value.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub(/[[:space:]]+/, " ").strip.downcase
      end
  end
end
