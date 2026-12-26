module Brain2Import
  # The check report's text (spec/09 §3), in Markdown, worded from the extension's locale (B-11): counts and codes, and
  # the paths of the files the owner has to look at. It stays on his machine; only counts and pass or fail ever go
  # further (A-07, spec/09 §6).
  class Report
    def initialize(check)
      @check = check
    end

    def to_s
      lines = [ "# #{t("title")}", "", t("folder", folder: File.basename(@check.folder)), "" ]
      lines += @check.ok? ? sections : [ t("failed", error: @check.error.message), "" ]
      lines.join("\n")
    end

    private
      def sections
        [ *events, *open_items, *goals, *codes, *files ]
      end

      def events
        brain2, imported = @check.result[:events], @check.numbers["events"]
        rows = (brain2.keys | imported.keys).sort.map do |type|
          "| #{type} | #{brain2[type].to_i} | #{imported[type].to_i} | #{brain2[type].to_i == imported[type].to_i ? "✓" : "✗"} |"
        end
        section("events", "| #{t("columns.type")} | Brain 2 | Brain 3 | |", "|---|---:|---:|---|", *rows)
      end

      def open_items
        numbers = @check.numbers
        rows = numbers["tasks"].map { |key, count| "- #{t("tasks", list: key)}: #{count}" }
        section("open_items", *rows, "- #{t("late_tasks")}: #{numbers["late_tasks"]}", "- #{t("open_proposals")}: #{numbers["open_proposals"]}",
          "- #{t("open_questions")}: #{numbers["open_questions"]}")
      end

      def goals
        rows = @check.numbers["goals"].map do |goal|
          "| #{goal["code"]} | #{goal["progress"] ? "#{goal["progress"]}%" : "—"} | #{goal["health"]} | #{goal["from"] || "—"} |"
        end
        section("goals", "| #{t("columns.goal")} | #{t("columns.progress")} | #{t("columns.health")} | #{t("columns.from")} |",
          "|---|---:|---|---|", *rows, "", t("brain2_numbers"))
      end

      def codes
        rows = @check.numbers["codes"].map { |prefix, last| "- #{prefix}: #{last}" }
        legacy = @check.result[:legacy_codes].to_i
        section("codes", *rows, "- #{t("legacy_codes")}: #{legacy}", "- #{t("conflicts")}: #{@check.result[:conflicts].to_a.size}")
      end

      def files
        skipped = @check.result[:skipped_files]
        missing = @check.result.dig(:core, "missing").to_a
        adjusted = @check.result.dig(:core, "adjusted").to_a
        section("files", "- #{t("originals")}: #{@check.numbers["originals"]}",
          "- #{t("skipped", limit: Instance::MAX_FILE_BYTES / (1024 * 1024))}: #{skipped.size}",
          *skipped.map { "  - #{it["path"]} (#{t("skip_reasons.#{it["reason"]}")})" },
          "- #{t("missing")}: #{missing.size}", *missing.map { "  - #{it["raw"].presence || it["artifact"]}" },
          "- #{t("adjusted")}: #{adjusted.size}", *adjusted.map { "  - #{it["record"]} (#{[ it["rule"], *it["fields"] ].join(" · ")})" })
      end

      def section(key, *rows)
        [ "## #{t("sections.#{key}")}", "", *rows, "" ]
      end

      def t(key, **values)
        I18n.t(key, scope: "brain2_import.report", **values)
      end
  end
end
