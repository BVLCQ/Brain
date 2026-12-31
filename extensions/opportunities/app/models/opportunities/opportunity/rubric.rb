module Opportunities
  # The ICE rubric, its single source (Brain 2's ice_rubric.py): what each score means on each axis, the discount rules
  # and the success measures it reflects. The text is PT-BR, in this extension's locale file; this module is the one
  # reader, so the screens, the agents' tool and any guide show the same rubric (L-06). It guides, and only the owner
  # confirms a score; the range it defines is the one the model validates.
  module Opportunity::Rubric
    AXES = %w[ impact confidence ease ].freeze
    RANGE = (1..5)

    # Brain 2's hint_from_hours: declared hours a month → a suggested impact, the floor of each band inclusive.
    HOURS_BANDS = { 40 => 5, 20 => 4, 10 => 3, 5 => 2 }.freeze

    extend self

    # The scores from 5 to 1, the order of the tables and the dropdowns.
    def levels
      RANGE.to_a.reverse
    end

    def axis(name)
      rubric = text.fetch(:axes).fetch(name.to_s.to_sym) { raise KeyError, "unknown ICE axis: #{name.inspect} (use #{AXES.join(", ")})" }

      { name: rubric[:name], question: rubric[:question], extra_column: rubric[:extra_column], links_column: rubric[:links_column],
        rules: rubric[:rules], levels: levels.map { |n| { n:, **rubric[:levels].fetch(n.to_s.to_sym).slice(:label, :criterion, :anchor, :link) } } }
    end

    # A level's label on the page: the rubric's own, but where it says "goal", which is "objetivo" to the owner.
    def shown_label(name, level)
      I18n.t("opportunities.matrix.levels.#{name}.#{level[:n]}", default: level[:label])
    end

    # Value and label pairs for a dropdown: the empty choice first, then 5 to 1.
    def options(name)
      [ [ "", text[:choose] ] ] + axis(name)[:levels].map { [ it[:n].to_s, it[:label] ] }
    end

    # A score's full criterion and its anchor (hours, provenance or time); empty for a number outside the scale.
    def describe(name, score)
      levels = axis(name)[:levels]
      number = score_of(score)

      if (level = levels.find { it[:n] == number })
        [ level[:criterion], level[:anchor] ].compact_blank.join(" · ")
      else
        ""
      end
    end

    # Only a hint, never written: >40 → 5 · 20–40 → 4 · 10–20 → 3 · 5–10 → 2 · <5 → 1.
    def hint_from_hours(hours)
      if hours
        HOURS_BANDS.find { |floor, _| floor == 40 ? hours > floor : hours >= floor }&.last || 1
      end
    end

    def success_measures
      text[:success_measures].to_h { |key, measure| [ key.to_s, measure ] }
    end

    def to_h
      { formula: text[:formula], success_measures: success_measures.to_a, principles: text[:principles], axes: AXES.index_with { axis(it) } }
    end

    def as_markdown
      lines = [ text[:formula], "",
        "**#{text[:success_measures_label]}:** #{success_measures.map { |key, measure| "(#{key}) #{measure}" }.join(" · ")}.",
        "**#{text[:principles_label]}:** #{text[:principles].join(" · ")}.", "" ]

      AXES.each do |name|
        rubric = axis(name)
        lines << "### #{rubric[:name]} — #{rubric[:question]}" << ""
        lines << "| #{text[:score_column]} | #{text[:criterion_column]} | #{rubric[:extra_column]} | #{rubric[:links_column]} |" << "|---|---|---|---|"
        rubric[:levels].each { lines << "| #{it[:n]} | #{it[:criterion]} | #{it[:anchor]} | #{it[:link]} |" }
        lines << "" << "#{text[:rules_label]}: #{rubric[:rules].join(" · ")}." << ""
      end

      lines.join("\n").rstrip + "\n"
    end

    private
      def text
        I18n.t("opportunities.rubric")
      end

      def score_of(score)
        case score
        when Integer then score
        when /\A\s*[+-]?[0-9]+\s*\z/ then Integer(score.strip, 10)
        else raise ArgumentError, "invalid ICE score: #{score.inspect} (use a whole number from 1 to 5)"
        end
      end
  end
end
