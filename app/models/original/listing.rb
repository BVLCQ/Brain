# Documentos (spec/04 §4, E-16, E-17; the owner's pick B of `documentos`): the inbox, what arrived and still waits for
# the agent, and every original, the newest first, of one kind or all. A row is one document, its original and the
# agent's summary together (L-05): its kind, code, title, date, people, projects and how many facts came out of it, and
# why its file cannot be shown in its folder, if it cannot (gone from it, or a file that runs). Each list is read in the
# same number of queries however many originals there are, and every original stops at the newest LIMIT, as the activity
# drawer does, with the total beside it.
class Original::Listing
  Row = Data.define(:code, :title, :kind, :date, :status, :state, :people, :projects, :facts, :refusal, :origin, :unseen) do
    def missing?
      refusal == :missing
    end

    def unseen? = unseen
  end

  # The records an original's facts are (decisions, tasks, questions), by the original each names as its source.
  FACT_MODELS = [ Decision, Task, Question ].freeze

  LIMIT = 200

  attr_reader :kind, :limit

  def initialize(kind: nil, limit: LIMIT)
    @kind = kind.presence_in(Original::Classifiable::KINDS)
    @limit = limit
  end

  # How many originals wait in the inbox, and how many there are in all.
  def counts
    by_status = Original.group(:status).count
    { inbox: by_status.fetch("inbox", 0), all: by_status.values.sum }
  end

  # The kinds there are originals of, in the kinds' own order.
  def kinds
    present = Original.distinct.pluck(:kind)
    Original::Classifiable::KINDS.select { present.include?(it) }
  end

  # The news (P2-09's "Novos, ainda não vistos"), newest first, of every kind: what the block lists and what
  # Marcar todos como vistos marks, as uncapped as the inbox itself.
  def unseen
    rows(Original.unseen)
  end

  def inbox
    rows(Original.inbox)
  end

  # The newest originals of the kind, or of every kind, up to the limit.
  def all
    rows(Original.where(id: newest_first.first(limit)))
  end

  # How many originals of the kind there are, shown or not.
  def total
    newest_first.size
  end

  private
    def rows(scope)
      originals = scope.includes(file_attachment: :blob, artifact: :people).to_a
      facts = facts_by_source(originals.map(&:code))
      news = Original.unseen.select(:id).to_set

      originals.map { row_of(it, facts.fetch(it.code, 0), news.member?(it.id)) }.sort_by { newest(it.date, it.code) }
    end

    # The ids of the originals of the kind in the rows' own order, from the few columns that order needs, so the limit
    # keeps the newest rows by the date the page shows.
    def newest_first
      @newest_first ||= (kind ? Original.where(kind:) : Original.all).left_joins(:artifact)
        .pluck(:id, :code, "artifacts.occurred_on", :captured_at)
        .sort_by { |_id, code, occurred_on, captured_at| newest(date_of(occurred_on, captured_at), code) }.map(&:first)
    end

    def newest(date, code)
      [ -date.jd, -Codes.split(code).last ]
    end

    # The day an original is about: the one its summary names, or the day it arrived, in the owner's zone.
    def date_of(occurred_on, captured_at)
      occurred_on || captured_at.in_time_zone(Current.zone).to_date
    end

    def row_of(original, facts, unseen)
      artifact = original.artifact

      Row.new(code: original.code, title: artifact&.title || original.file.filename.to_s, kind: original.kind,
        date: date_of(artifact&.occurred_on, original.captured_at), status: original.status,
        state: state_of(original), people: artifact ? artifact.people.size : 0, projects: artifact&.project_codes || [],
        facts:, refusal: Original::InFolder.new(original).refusal, origin: original.origin, unseen:)
    end

    # Where an original in the inbox stands: waiting for the agent's transcription (audio and video), for the agent with
    # its text already extracted, for the agent, or summarised and not yet marked processed.
    def state_of(original)
      if !original.inbox?
        nil
      elsif original.artifact
        :summarized
      elsif original.extracted_text.present?
        :extracted
      elsif original.kind == "videos"
        :transcription
      else
        :awaiting
      end
    end

    def facts_by_source(codes)
      FACT_MODELS.map { it.where(source: codes).group(:source).count }.reduce { |all, counts| all.merge(counts) { _2 + _3 } }
    end
end
