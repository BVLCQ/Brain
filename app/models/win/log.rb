# Every win as Brain 2's model.delivery (its view model's `deliveries[]`), the newest first, for the reads that answer
# wins whole (`brain_wins`): its ref, the project that ref sits in, the result (said, or Brain 2's words for none), the
# evidence, the impact, the source with its label, and the documents the source names. Keys are Brain 2's.
class Win::Log
  Row = Data.define(:id, :title, :date, :ref, :project, :project_title, :result, :evidence, :impact, :prov, :source, :source_label, :files)

  def rows
    wins.map { |win| row(win) }
  end

  private
    # By date and code, the newest first, the undated last (Brain 2's sort).
    def wins
      @wins ||= Win.with_projects.sort_by { |win| [ win.delivered_on.to_s, win.code ] }.reverse
    end

    def row(win)
      project = win.project

      Row.new(id: win.code, title: win.title, date: win.delivered_on, ref: win.ref&.code, project: project&.code, project_title: project&.title,
        result: win.result.presence || I18n.t("wins.no_result"), evidence: win.evidence, impact: win.impact, prov: win.prov, source: win.source,
        source_label: Artifact.label_for(win.source, documents: documents), files: Array(documents[win.source]))
    end

    # The documents each source names, by the source as the wins keep it (LinkedFiles, the source's own originals).
    def documents
      @documents ||= begin
        sources = wins.map(&:source).compact.uniq
        held = Original.includes(:artifact, file_attachment: :blob).where(code: sources).index_by(&:code)

        sources.to_h { |source| [ source, (held[source] ? LinkedFiles.file_of(held[source]) : nil) ] }
      end
    end
end
