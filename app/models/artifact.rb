# The agent's extraction of an original (spec/02 §4; Brain 2's `artifact`): its kind, title and summary (untrusted
# Markdown, E-22), the people and plan nodes it concerns, and the deliverable it supports. With its original it is one
# document, read under the Original and Resumo tabs (E-17), and a deliverable lists only the artifacts linked to it,
# never its project's whole list (L-05; Brain 2's linked.py, fixed in 2.62.0).
#
# Plan nodes are held by code, and must exist in the plan when the artifact is written (Brain 2's `_plan_node`).
class Artifact < ApplicationRecord
  include Eventable, Memorable, Refusable

  KINDS = %w[ reuniao documento nota conector ].freeze
  # Brain 2's `--kind` took the accented spelling too (rawsort.KIND_FOLDER).
  KIND_SPELLINGS = { "reunião" => "reuniao" }.freeze

  facts :written
  brain2_words({ v2_artifact_added: "an artifact is the agent's work, and Brain 2 removes none" })
  acts :written, as: :fact, undo: ->(_event, **provenance) { remove(**provenance) }
  acts :removed, as: :fact, brings_back: true, undo: ->(event, **provenance) { Artifact.put_back(event, **provenance) }

  belongs_to :original
  has_many :artifact_people, dependent: :destroy
  has_many :people, through: :artifact_people

  include Searchable
  self.search_reads = %i[ original ]

  validates :kind, inclusion: { in: KINDS }
  validates :title, presence: true
  validates :original_id, uniqueness: true
  validate :deliverable_within_projects

  # A plan node by any form of its code; a value that is no code lists nothing.
  scope :of_deliverable, ->(code) { (code = Codes.parse(code)) ? where(deliverable_code: code) : none }
  scope :of_project, ->(code) {
    if (code = Codes.parse(code))
      where("EXISTS (SELECT 1 FROM json_each(artifacts.project_codes) WHERE json_each.value = ?)", code)
    else
      none
    end
  }

  class << self
    # Brain 2's `artifact`: one per original (an original that has one is skipped), sourced to its original. The
    # deliverable's project comes along with it. An agent states its provenance, as for every fact.
    def write(original:, kind:, title:, summary: nil, people: [], projects: [], deliverable: nil, occurred_on: nil, prov: nil,
      source: nil, row: nil)
      original = original.is_a?(Original) ? original : Original.find_by_code!(original)
      kind = KIND_SPELLINGS.fetch(kind.to_s, kind.to_s)
      refuse_unwritable(original, kind)

      deliverable = deliverable.presence && deliverable_code(deliverable)
      projects = Array(projects).map { project_code(it) }
      projects |= [ Codes.split(deliverable).first ] if deliverable
      refuse_unplanned(projects, deliverable)
      people = Array(people).map { Person.resolve(it) }

      transaction do
        artifact = create!(id: row, original:, kind:, title:, summary:, project_codes: projects, deliverable_code: deliverable,
          occurred_on: occurred_on || original.captured_at.in_time_zone(Current.zone).to_date)
        people.each { artifact.artifact_people.create!(person: it) }

        event = artifact.track_event :written, prov:, source: source || original.code, occurred_on:, particulars: artifact.state
        artifact.tap { it.update!(prov: event.prov, source: event.source) }
      end
    end

    # The artifact a removal took, as it was: on its own row (ids are never reused, AUTOINCREMENT), so its earlier events still
    # reach it (issue 391), and with the provenance it had, not the undoer's, which its event keeps.
    def put_back(event, **provenance)
      kept = event.particulars.symbolize_keys

      transaction do
        write(**kept.slice(:original, :kind, :title, :summary, :people, :projects, :deliverable, :occurred_on), row: event.eventable_id, **provenance)
          .tap { it.update!(kept.slice(:prov, :source)) }
      end
    end

    # How a source reads (Brain 2's model.source_label): nothing registered, said in chat, the document's title and
    # day when the source is an original Brain holds, or else the file's name. Never the path whole. `documents` is a
    # caller's own `{source => LinkedFiles::File}` of the sources it already loaded, so a list of rows asks once.
    def label_for(source, documents: nil)
      if source.blank?
        I18n.t("records.source_labels.none")
      elsif source == "chat"
        I18n.t("records.source_labels.chat")
      elsif (document = documents ? documents[source] : document_of(source))
        if document.kind == "artefato"
          I18n.t("records.source_labels.document", title: document.name, date: document.date.strftime("%d/%m"))
        else
          document.filename
        end
      else
        source.to_s.split("#").first.to_s.split("/").last
      end
    end

    private
      def document_of(source)
        if (original = Original.includes(:artifact, file_attachment: :blob).find_by(code: Codes.parse(source.to_s.split("#").first)))
          LinkedFiles.file_of(original)
        end
      end

      def refuse_unwritable(original, kind)
        if KINDS.exclude?(kind)
          raise refusal(:written, :kind_invalid, field: :kind, value: kind, kinds: KINDS.sort.map { "'#{it}'" }.join(", "))
        elsif exists?(original:)
          raise refusal(:written, :already_written, original: original.code)
        elsif Current.agent_voice? && removed_by_owner?(original)
          refuse_over_owner(:written, :removed_by_owner, code: original.code)
        end
      end

      # The owner took this original's artifact back, and since then has brought none (D-11).
      def removed_by_owner?(original)
        last = Event.where(eventable_type: name, action: %w[ artifact_written artifact_removed ])
          .where("json_extract(particulars, '$.original') = ?", original.code).order(:id).select(&:by_owner?).last
        last&.action == "artifact_removed"
      end

      def refuse_unplanned(projects, deliverable)
        if deliverable && !Deliverable.exists?(code: deliverable)
          raise refusal(:written, :deliverable_unknown, field: :deliverable, value: deliverable)
        elsif (missing = projects.find { !Project.exists?(code: it) })
          raise refusal(:written, :project_unknown, field: :projects, value: missing)
        end
      end

      def deliverable_code(value)
        code = Codes.parse(value)
        sequence, = Codes.split(code)

        if code && Codes::DELIVERABLE_SEQUENCE.match?(sequence)
          code
        else
          raise refusal(:written, :deliverable_invalid, field: :deliverable, value:)
        end
      end

      def project_code(value)
        code = Codes.parse(value)

        if code && Codes.split(code).first == "PROJ"
          code
        else
          raise refusal(:written, :project_invalid, field: :projects, value:)
        end
      end
  end

  # Its inverse puts it back, from what the event records; a processed original keeps its artifact until it
  # returns to the inbox.
  def remove(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:removed, :original_processed, original: original.code) if original.processed?

    transaction do
      track_event(:removed, particulars: { **state, prov: self.prov, source: self.source }.compact, prov:, source:, occurred_on:)
      destroy!
    end
  end

  # What the events record of the artifact.
  def state
    { original: original.code, kind:, title:, summary:, people: people.map(&:slug), projects: project_codes,
      deliverable: deliverable_code, occurred_on: occurred_on&.iso8601 }.compact_blank
  end

  # What search finds it by (Brain 2's index.py): its original's code, which it is one document with (E-17), its title
  # and its summary.
  def search_document
    { code: original.code, title:, content: summary }
  end

  private
    def deliverable_within_projects
      if deliverable_code && (project = Codes.split(deliverable_code)&.first) && Array(project_codes).exclude?(project)
        errors.add(:deliverable_code, :outside_projects, project:)
      end
    end
end
