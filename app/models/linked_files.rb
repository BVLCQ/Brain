# The files of a plan node (L-05; Brain 2's linked.collect, as fixed in 2.62.0): one row per document, its original
# and the agent's summary together, read under the Resumo and Original tabs (E-17). A deliverable lists only the
# documents linked to it, never its project's whole list; a project lists all of its own; a goal, those of its
# projects. The originals a record cites as its source join them, once each.
class LinkedFiles
  File = Data.define(:id, :name, :kind, :date, :filename, :ext, :deliverable, :projects, :tabs)

  attr_reader :code, :sources

  def initialize(node, sources: [])
    @code = Codes.parse(node)
    @sources = Array(sources).filter_map { Codes.parse(it) }.select { it.start_with?("SRC-") }
  end

  class << self
    # One document's row, from its original with its artifact loaded.
    def file_of(original)
      artifact, filename = original.artifact, original.file.filename.to_s

      File.new(id: original.code, name: artifact&.title || filename, kind: artifact ? "artefato" : "documento",
        date: artifact&.occurred_on || original.captured_at.in_time_zone(Current.zone).to_date, filename:,
        ext: ::File.extname(filename).delete_prefix(".").downcase, deliverable: artifact&.deliverable_code, projects: artifact&.project_codes || [],
        tabs: artifact ? %w[ resumo original ] : %w[ original ])
    end
  end

  def files
    originals.map { self.class.file_of(it) }
  end

  private
    def originals
      linked = Original.joins(:artifact).merge(artifacts).includes(:artifact, file_attachment: :blob).order(:code).to_a
      cited = Original.where(code: sources).where.not(id: linked.map(&:id)).includes(:artifact, file_attachment: :blob).order(:code).to_a
      linked + cited
    end

    def artifacts
      sequence, number = Codes.split(code)

      if code.nil?
        Artifact.none
      elsif sequence == "GOAL" && (goal = Goal.find_by(code:))
        Artifact.where("EXISTS (SELECT 1 FROM json_each(artifacts.project_codes) WHERE json_each.value IN (?))", goal.projects.map(&:code))
      elsif sequence == "PROJ"
        Artifact.of_project(code)
      elsif sequence.match?(Codes::DELIVERABLE_SEQUENCE) && number
        Artifact.of_deliverable(code)
      else
        Artifact.none
      end
    end
end
