# What Brain says of itself for a record of a package that is a reading (P7-02, ADR-0030 item 36; Declarative::Snapshot): Brain 2's
# `share` of a period, a project and the status, and its page of a person. Every number is the model's, worked out here from the
# Core's own readings, so no package and no agent has a way to write one. It is of the day it is taken, and the record keeps it whole.
#
# It holds facts only, as an export does (Goal::Report): no proposal, and nothing of what he only watches.
class Extension::Snapshot
  # How much one keeps: a table of so many rows says how many are left, and no cell is a page of text.
  ROWS = 100
  CELL = 300
  # And of a text an agent wrote, which its own row has whole.
  TEXT = 20_000

  class << self
    # The reading by its name, of what the record says; refused when that is not there.
    def take(name, *subject) = const_get(name.camelize).new(*subject)

    # What the form offers for the field that says of what, as pairs of words and value; nil for one he types.
    def offered(name) = const_get(name.camelize).offered

    # The kinds of an agent's text (Narrative) that the readings of the extensions that are on take: who shows them.
    def texts
      Extension.turned_on.filter_map { Brain::Extensions.registry.package(it) }.flat_map(&:types).filter_map(&:snapshot).flat_map(&:texts).uniq
    end
  end

  # What it is of, in the one form a record keeps: two askings of the same thing are the same report. Nil for one of everything.
  attr_reader :subject

  def initialize = @sources = {}

  # What the record keeps of it, as plain data: it is read with no package and with none of the code that made it. With `text`, a kind of
  # Narrative, also what was written of the same days, apart from what is Brain's.
  def to_h(text: nil)
    sections = self.sections.map { |name, *blocks| { "heading" => t("sections.#{name}"), "blocks" => blocks.flatten.compact } }
    { "day" => Current.today.iso8601, "text" => (written(text) if text), "sections" => sections, "sources" => @sources.to_a }.compact
  end

  def title = t(self.class.name.demodulize.underscore, **named_after)

  # Whether what it is of has not begun.
  def future? = false

  private
    # What its title says of what it is of.
    def named_after = {}

    # A record the text names, once each among the sources, and its title in the text.
    def named(record, title = record.title)
      @sources[record.code] ||= cell(title)
      title
    end

    # A row for each record, as the block says it.
    def table(columns, records, &cells)
      return { "paragraph" => t("nothing") } if records.empty?

      left = records.size - ROWS
      [ { "table" => { "columns" => columns.map { t("columns.#{it}") }, "rows" => records.first(ROWS).map { |record| cells.call(record).map { cell(it) } } } },
        ({ "paragraph" => t("more", count: left) } if left.positive?) ]
    end

    def list(facts) = { "list" => facts.map { |name, value| "#{t("columns.#{name}")}: #{value}" } }

    def cell(value) = value.is_a?(Date) ? day(value) : value.to_s.squish.truncate(CELL, omission: "…")
    def day(date) = date.strftime("%d/%m/%Y")
    def due(date) = date ? day(date) : I18n.t("exports.goal.no_due")
    def status(value) = I18n.t(value, scope: "agent_text.statuses")

    def tasks(tasks) = table(%i[ task who due ], tasks) { [ named(it), it.owner.name, it.due_suggested ? t("suggested", day: day(it.due_on)) : due(it.due_on) ] }
    def decisions(decisions) = table(%i[ day decision state why ], decisions) { [ it.decided_on, named(it), status(it.status), it.rationale ] }
    def wins(wins) = table(%i[ day win result impact ], wins) { [ it.delivered_on, named(it), it.result, it.impact ] }

    # Under what his page of the same shows and this leaves out (`told`, the open tasks). It is there with something left out or with nothing,
    # so whoever gets the file learns of no task he watches.
    def unwatched = { "paragraph" => t("unwatched") }

    # A win of a task he only watches is left out, as the task is.
    def told(wins)
      watched = Task.where(list: "watching", id: wins.select { it.ref_type == "Task" }.map(&:ref_id)).pluck(:id)
      wins.reject { it.ref_type == "Task" && it.ref_id.in?(watched) }
    end

    def t(key, **) = I18n.t(key, scope: "extension_snapshots", **)
end
