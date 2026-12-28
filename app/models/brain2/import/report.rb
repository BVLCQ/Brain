# The check report of an import (C-07, spec/09 §3; the owner's pick D of `imp-relatorio`): what Brain 2 had beside what came, counted
# once, as the import ended. It is kept on the import's run, never leaves this computer, and is no command's answer.
class Brain2::Import::Report
  # Paths and records kept by name; past them, their folders and how many are in each.
  LISTED = 1_000

  # What stays out and is nothing of his to go and look at: what the system or Brain 2 made, and the keys the page tells him of.
  QUIET = %w[ hidden derived secrets ].freeze
  # The same of the events: what Brain 2 did by itself, and a deliverable's, whose state is the plan's. Named, and not counted.
  QUIET_RULES = %w[ history_connector history_run history_onboarding history_ids history_deliverable ].freeze

  class << self
    # What the import counted (Brain2Import::Arrival) and what Brain holds now, as plain data.
    def of(result, folder:)
      numbers, core = Brain::Extensions::CoreImport.numbers, result[:core]
      left_out = result[:skipped_files].group_by { it["reason"] }.transform_values { |files| listed(files.map { it["path"] }) }

      { "folder" => folder.to_s.scrub, "version" => result[:version], "events" => side_by_side(result[:events], numbers["events"]),
        **result[:compared].slice("records", "open"), "goals" => numbers["goals"], "day" => Current.today.iso8601, "codes" => numbers["codes"],
        "legacy_codes" => result[:legacy_codes], "conflicts" => listed(result[:conflicts]), "extensions" => result[:extensions].keys,
        "earlier_progress" => numbers["earlier_progress"],
        "files" => { "found" => result[:files], "copied" => numbers["originals"], "repeated" => listed(core["repeated"]), "left_out" => left_out,
          "missing" => listed(core["missing"].map { it["raw"].presence || it["artifact"] }) },
        "adjusted" => core["adjusted"].group_by { it["rule"] }.transform_values { |records| listed(records.map { it["record"] }) } }
    end

    def listed(names)
      { "count" => names.size, "names" => names.first(LISTED), "rest" => names.drop(LISTED).map { it.to_s.split("/").first(2).join("/") }.tally }
    end

    private
      def side_by_side(before, here) = (before.keys | here.keys).sort.to_h { [ it, [ before[it].to_i, here[it].to_i ] ] }
  end

  attr_reader :at

  # `ended` is false while the import's job is not over.
  def initialize(data, at:, ended: true)
    @data, @at, @ended = data, at, ended
  end

  %w[ folder version events records open goals codes legacy_codes conflicts extensions files adjusted earlier_progress copy ].each { |key| define_method(key) { @data[key] } }

  def events_read = events.values.sum(&:first)
  def events_here = events.values.sum(&:last)

  # What the first sentence says. His folder changed while Brain 2's program ran (`altered`) comes before anything else.
  def verdict = altered? ? "altered" : outcome

  # `match` is all of it as it was; with anything left out or changed, `left` says that what was compared matches, and how much is not
  # here; `uncompared` that every record is as it was, and that the goals' numbers were not put beside Brain 2's.
  def outcome
    if !match? || goals_that_differ.positive? then "differs"
    elsif warnings.positive? then "left"
    elsif uncompared then "uncompared"
    else "match"
    end
  end

  def warnings = file_warnings + record_warnings

  # Whether every event and record of Brain 2 is here, one for one, and every file was told apart.
  def match? = [ events, records, open ].all? { same?(it) } && conflicts["count"].zero? && files_add_up?
  def same?(table) = table.values.all? { |read, here| read == here }

  # Whether his folder was another after Brain 2's program ran, and whether it was looked at and is the same. Neither with no run.
  def altered? = @data.dig("brain2", "altered") == true
  def untouched? = @data.dig("brain2", "altered") == false

  # Whether Brain 2's own numbers for the goals are still to come.
  def comparing? = !@ended && !@data.key?("brain2")

  # Each goal's numbers, `[ progress, health ]`, in Brain 2 and here, nil on the side that has not the goal; nil with no numbers of Brain 2.
  def goals_compared
    theirs = @data.dig("brain2", "goals") or return

    ours, theirs = [ goals, theirs ].map { |side| side.to_h { [ it["code"], it.values_at("progress", "health") ] } }
    (ours.keys | theirs.keys).to_h { [ it, [ theirs[it], ours[it] ] ] }
  end

  # Why there are none: what stopped them, or that this import never asked.
  def uncompared = goals_compared ? nil : @data.dig("brain2", "why") || "never"

  def goals_that_differ = goals_compared.to_h.count { |_, (theirs, ours)| theirs != ours }

  # The files that stayed out or are gone, each a thing to look at in Brain 2.
  def file_warnings = files["left_out"].except(*QUIET).values.sum { it["count"] } + files["missing"]["count"]
  def record_warnings = adjusted.except(*QUIET_RULES).values.sum { it["count"] }

  # Every file found is copied, the same as another, or left out for a reason.
  def files_add_up? = files["found"] == files["copied"] + files["repeated"]["count"] + files["left_out"].values.sum { it["count"] }
end
