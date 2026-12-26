module Opportunities
  # The map as a file for who has no Brain (K-05, spec/06 §4): the numbers, the opportunities by area with their process, stage,
  # goal, ICE and hours, and the processes with theirs, every number computed by Map. What is decided against or not
  # confirmed is left out, and the file says so, with how many. The texts of an opportunity, its people and its sources never are in it.
  class MapExport
    API = Brain::Extensions::Exports

    def self.call = new(Map.new).document

    def initialize(map)
      @map, @areas = map, map.areas
    end

    def document
      API.document(title: t("title"), sections: [ summary, opportunities, (processes if @map.processes_on?), left_out ].compact, sources:)
    end

    private
      def summary
        API.section t("sections.summary"), API.list([
          t("facts.areas", count: @areas.size),
          t("facts.opportunities", count: shown.size, hours: hours(shown.sum(0.0) { it.hours_saved || 0.0 })),
          (t("facts.processes", count: active.size, hours: hours(active.sum(0.0) { |_, process| process.hours_per_month || 0.0 })) if @map.processes_on?)
        ].compact)
      end

      def opportunities
        columns = [ "area", ("process" if @map.processes_on?), *%w[ opportunity stage goal ice hours_saved ] ].compact
        rows = shown.map do |item|
          [ item.area, (item.process_title || t("none.process") if @map.processes_on?), item.title, I18n.t("opportunities.stages.#{item.status}"), item.goal_title || t("none.goal"),
            ice(item), item.hours_saved ? hours(item.hours_saved) : t("none.hours") ].compact
        end

        API.section t("sections.opportunities"), table(columns, rows, empty: "opportunities")
      end

      def processes
        rows = active.map { |area, process| [ area.name, process.title, process.hours_per_month ? hours(process.hours_per_month) : t("none.hours"), process.opportunities.count { !@map.opportunity(it).discarded? } ] }

        API.section t("sections.processes"), table(%w[ area process hours_per_month opportunities ], rows, empty: "processes")
      end

      def left_out
        API.section t("sections.left_out"), API.list([
          t("left_out.discarded", count: discarded),
          t("left_out.unconfirmed", count: shown.count { unconfirmed?(it) }),
          (t("left_out.retired", count: @map.retired_processes) if @map.processes_on?),
          t("left_out.texts")
        ].compact)
      end

      def table(columns, rows, empty:)
        rows.any? ? API.table(columns.map { t("columns.#{it}") }, rows, filter: 0) : API.paragraph(t("none.#{empty}"))
      end

      # Each opportunity on the map, those of one area and process together.
      def shown
        @shown ||= begin
          order = active.map { |_, process| process.id }
          @areas.flat_map { |area| area.opportunities.reject(&:discarded?).sort_by { [ order.index(it.process) || order.size, it.id ] } }
        end
      end

      def active = @active ||= @areas.flat_map { |area| area.processes.map { [ area, it ] } }
      def discarded = @areas.sum { |area| area.opportunities.count(&:discarded?) }
      def unconfirmed?(item) = item.score && item.ice_suggested

      def ice(item)
        if item.score.nil? then t("none.score")
        elsif unconfirmed?(item) then t("none.confirmed")
        else item.score
        end
      end

      # Every record the tables name, once.
      def sources
        goals = shown.filter_map { [ it.goal, it.goal_title ] if it.goal }
        [ *shown, *active.map(&:last) ].map { [ it.id, it.title ] }.concat(goals).uniq.map { |code, title| API.source(code, title) }
      end

      def hours(value) = Format.hours(value)
      def t(key, **values) = I18n.t(key, scope: "opportunities.map_export", **values)
  end
end
