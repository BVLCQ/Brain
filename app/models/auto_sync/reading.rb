# What the agent step read (spec/07 §5, Brain 2 2.66.2): an agent that exits cleanly has not necessarily read anything
# (no connector, a report that failed), so the step judges the run's own pulls against the sources it had to read. The
# sources it had to read are those on Fontes that are on, of an extension that is on — the same list
# `brain_sources.list` hands the agent — and the pulls it counts are the good reads (`brain_sources.report`) recorded
# during this run. A source whose kind leaves no trace when nothing changed stays out of the count: `github` is read by
# Brain itself (the repositories' fetch), and `drive-doc`, `drive` and `granola` only ever have something when there is
# something. The count is per key: the same key listed under two kinds is one source to the owner, and counts once.
class AutoSync::Reading
  OUT_OF_THE_COUNT = %w[ github drive-doc drive granola ].freeze

  attr_reader :sources, :pulled, :missed

  # `run` is the round under way: a pull counts for it when its read happened after the run began, so last round's
  # pulls never cover this one, and a retry's new session is judged with the whole run's pulls behind it. The pull is
  # per source row; the names the step lists are the missed rows' keys, each once, so a key listed under two kinds is
  # named once when it was missed.
  def self.of(run)
    on_extensions = Extension.on.pluck(:name)
    sources = Source.where(enabled: true).where.not(kind: OUT_OF_THE_COUNT).select { it.extension.in?(on_extensions) }
    read = sources.empty? ? [] : Event.where(eventable_type: "Source", action: "source_read", eventable_id: sources.map(&:id))
      .where(created_at: run.created_at..).distinct.pluck(:eventable_id)

    pulled = sources.select { read.include?(it.id) }
    new(sources:, pulled: pulled.map(&:key).uniq.sort, missed: (sources - pulled).map(&:key).uniq.sort)
  end

  def initialize(sources:, pulled:, missed:)
    @sources, @pulled, @missed = sources, pulled, missed
  end

  # Whether there was anything to read at all: none when Fontes is empty, or holds only the kinds out of the count,
  # or only sources of extensions that are off.
  def anything? = sources.any?

  def complete? = anything? && missed.empty?
end
