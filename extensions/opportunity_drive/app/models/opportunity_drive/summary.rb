module OpportunityDrive
  # The Resumo of an opportunity's one-pager (spec/06 §7), from what Brain has of it now: the rows of its two tables, each `[key, label, text]`.
  # Whoever reads it has no Brain: what is unknown is said, a suggested score is said to be one, and a file is known by its name.
  class Summary
    # The links that are no file of his to name: the folder, the one-pager itself and the sources (P6-06e).
    UNNAMED = %w[ pasta one-pager fontes fonte ].freeze

    def initialize(opportunity) = @opportunity = opportunity

    def head = [ row("area", area), row("tipo", word("kinds", "kind")), row("status", word("stages", "status")) ]
    def body = [ row("problema", @opportunity["problem"]), row("sugestao", @opportunity["suggestion"]), row("ganho", gain), row("prioridade", priority), row("relacionado", related), row("arquivos", files) ]

    private
      def row(key, text) = [ key, say(key, scope: "opportunity_drive.one_pager.labels"), text.to_s ]
      def say(key, scope: "opportunity_drive.one_pager", **values) = I18n.t(key, scope:, **values)
      def word(list, field) = I18n.t(@opportunity[field], scope: "opportunities.#{list}")
      def area = Brain::Extensions::Areas.all.find { it.slug == @opportunity["area_slug"] }&.name || @opportunity["area_slug"]

      def gain
        hours = @opportunity["hours_saved"]
        [ @opportunity["gain"], (say("hours", hours: ActiveSupport::NumberHelper.number_to_rounded(hours, precision: 1, strip_insignificant_zeros: true, separator: ",", delimiter: ".")) if hours) ].compact_blank.join("\n")
      end

      def priority
        return if @opportunity["score"].nil?

        say(@opportunity["ice_suggested"] ? "ice_suggested" : "ice", score: @opportunity["score"], **@opportunity.slice("impact", "confidence", "ease").symbolize_keys)
      end

      # Each code once: what it became in the plan, or the goal it aims at, and the process it would improve.
      def related
        nodes = Brain::Extensions::Planning.nodes(@opportunity.values_at("goal_code", "project_code", "deliverable_code")).transform_values { "#{it.code}: #{it.title}" }
        process = Brain::Extensions.find_record(@opportunity["process_code"]) if @opportunity["process_code"]
        goal, project, deliverable = nodes.values_at(*@opportunity.values_at("goal_code", "project_code", "deliverable_code"))

        plan = if deliverable then project ? say("deliverable_in", deliverable:, project:) : say("deliverable", deliverable:)
        elsif project then say("project", project:)
        elsif goal then say("goal", goal:)
        end
        [ plan, (say("process", process: "#{process["code"]}: #{process["title"]}") if process) ].compact.join("\n")
      end

      def files = Brain::Extensions::Docs.of(@opportunity["code"]).reject { it.kind.in?(UNNAMED) }.map { "#{it.kind_label}: #{it.label}" }.join("\n")
  end
end
