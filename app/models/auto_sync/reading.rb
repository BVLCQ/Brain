# What the agent step read (spec/07 §5, Brain 2 2.66.2): an agent that exits cleanly has not necessarily read anything
# (no connector, a report that failed), so the step judges the run's own pulls against the sources it had to read. The
# sources it had to read are those on Fontes that are on, of an extension that is on — the same list
# `brain_sources.list` hands the agent, less those nobody named the tools for, which no round can read — and the pulls
# it counts are the good reads (`brain_sources.report`) recorded during this run. A source whose kind leaves no trace
# when nothing changed stays out of the count, and the kind says so itself (Source::Kind#quiet): `github` is read by
# Brain (the repositories' fetch), and a Drive folder or a recorded meeting only ever has something when there is
# something. The count is per key: the same key listed under two kinds is one source to the owner, and counts once.
class AutoSync::Reading
  attr_reader :sources, :pulled, :missed

  # `run` is the round under way: a pull counts for it when its read happened after the run began, so last round's
  # pulls never cover this one, and a retry's new session is judged with the whole run's pulls behind it. The pull is
  # per source row; the names the step lists are the missed rows' keys, each once, so a key listed under two kinds is
  # named once when it was missed.
  def self.of(run)
    sources = Source.where(enabled: true).select { it.read? && !it.registered_kind.quiet }
    read = sources.empty? ? [] : Event.where(eventable_type: "Source", action: "source_read", eventable_id: sources.map(&:id))
      .where(created_at: run.created_at..).distinct.pluck(:eventable_id)

    pulled = sources.select { read.include?(it.id) }
    new(sources:, pulled: pulled.map(&:key).uniq.sort, missed: (sources - pulled).map(&:key).uniq.sort)
  end

  def initialize(sources:, pulled:, missed:)
    @sources, @pulled, @missed = sources, pulled, missed
  end

  # Whether there was anything to read at all: none when Fontes is empty, or holds only the kinds out of the count,
  # or only sources of extensions that are off or that wait for their tools.
  def anything? = sources.any?

  def complete? = anything? && missed.empty?
end
