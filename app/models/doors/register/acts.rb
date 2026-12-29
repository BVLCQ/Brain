# What the runs of a page of the register were turns of, and how each of those acts ended, for the kinds whose yes goes in turns
# (Doors::Attempt::IN_TURNS). The look that follows decides, not the agent that writes (spec/06 §3), so an ending is never an attempt's:
#
# - a send's is its step's, as its page says it (Doors::Sending), with the hour of it: what a later send finds is that one's to say. It is on one
#   line alone, the last that wrote, or the last look where none did;
# - what Auto-sync took out has no send. Each turn's is what the looks since found of the blocks that very turn was asked for, to this day
#   (Doors::Calendar::Removal).
class Doors::Register::Acts
  # How many sends, or rounds, are looked through, at most.
  LIMIT = 200
  SENDS = [ *Doors::Folder::Sending::TOGETHER, Doors::Calendar::Sending::RUN ].freeze

  # `at` is a send's: until when it is known to be so. With no words, nothing has settled it yet.
  Ending = Data.define(:state, :words, :at)

  def initialize(door, entries)
    @door, @entries = door, entries
  end

  # The run that asked for it, by its payload and its yes: one yes that stays is of many sends, and what he asks for at one press has none.
  def send_of(entry)
    sends.fetch(entry.payload_digest, []).find do |run|
      run.arguments["approval"] == entry.approval_id && run.arguments["after"].to_i < entry.id && run.created_at <= entry.created_at
    end
  end

  # nil where this line has none to say: another line of the act has it, or nothing tells which act it was.
  def ending_of(entry)
    if entry.kind == Doors::Calendar::REMOVAL then ending_of_removal(entry)
    elsif (run = send_of(entry)) && last_turn(run) == entry.id then ending_of_send(run)
    end
  end

  # Whether another line of the same act has its ending.
  def part?(entry) = (run = send_of(entry)) ? last_turn(run) != entry.id : false

  private
    def ending_of_send(run)
      step = run.steps.last
      if step&.done? then Ending.new("done", step.message, step.finished_at)
      elsif step&.warned? then Ending.new("warned", step.message, step.finished_at)
      elsif step&.failed? then Ending.new("unconfirmed", step.message, step.finished_at)
      else Ending.new("unchecked", nil, nil)
      end
    end

    def ending_of_removal(entry)
      asks = removals[entry.id] or return
      there, out = asks.reject(&:open?).partition { !it.out? }.map(&:size)
      unknown = asks.count(&:open?)
      say = ->(key, **values) { I18n.t(key, scope: "configurations.doors.register.removal", **values) }
      found = { there:, out: }.filter_map { |key, count| say.(key, count:) if count.positive? }
      words = [ (say.("found", what: found.to_sentence) if found.any?), (say.("unknown", count: unknown) if unknown.positive?) ].compact.join(" ")

      Ending.new(unknown.positive? ? "unknown" : (there.positive? ? "failed" : "done"), words, nil)
    end

    def sends
      @sends ||= in_turns.empty? ? {} : begin
        approval = "json_extract(arguments, '$.approval')"
        Run.where(kind: SENDS, created_at: ..in_turns.first.created_at).where("json_extract(arguments, '$.door') = ?", @door)
          .where("#{approval} IN (?) OR #{approval} IS NULL", in_turns.filter_map(&:approval_id)).includes(:steps).order(id: :desc).limit(LIMIT)
          .group_by { Approval.digest(it.arguments["payload"]) }
      end
    end

    def in_turns = @in_turns ||= @entries.select { Doors::Attempt.in_turns(it.kind) }

    # The last turn that wrote, or the last one, on whatever page it is.
    def last_turn(run) = last_turns[run.id]

    def last_turns
      @last_turns ||= EgressEntry.where(door: @door, payload_digest: in_turns.select { send_of(it) }.map(&:payload_digest).uniq).order(:id)
        .select(:id, :kind, :payload_digest, :approval_id, :created_at).group_by { send_of(it)&.id }.transform_values { |turns| (turns.reject { Doors::Register.look?(it.kind) }.last || turns.last).id }
    end

    # What became of what each turn that takes out was asked for, by its row. The ask is written right before the turn, with the last run of a door
    # until then, so it is the newest one from before this turn's answer or, when it gave none, before the next answer of the door.
    def removals
      @removals ||= begin
        entries = @entries.select { it.kind == Doors::Calendar::REMOVAL }
        rounds = entries.empty? ? [] : Run.where(kind: AutoSync::KIND, created_at: ..entries.first.created_at).where("json_array_length(arguments, '$.asked_out') > 0").order(id: :desc).limit(LIMIT).to_a
        asks = rounds.flat_map(&:asked_out).select { it["door"] == @door }.group_by { it["after"] }

        asked = entries.to_h { |entry| [ entry.id, asks[asks.keys.select { |after| after < answered_by(entry) }.max] ] }.compact
        became = Doors::Calendar::Removal.became(asked.values.flatten, @door, by: rounds.first&.created_at&.+(Doors::Calendar::Removal::SINCE)).each
        asked.transform_values { |of| of.map { became.next } }
      end
    end

    def answered_by(entry) = entry.attempt&.id || next_answers.find { |row, _| row > entry.id }&.last || Float::INFINITY

    def next_answers
      @next_answers ||= @entries.reject(&:attempt).map(&:id).min.then { |first| Doors::Attempt.where(door: @door, egress_entry_id: first..).order(:egress_entry_id).limit(LIMIT).pluck(:egress_entry_id, :id) }
    end
end
