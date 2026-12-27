# The live job that takes an approved payload to his calendar (Doors::Calendar), for an extension's door. The run keeps the payload,
# and its approval binds it. It looks at the calendar first, always, and writes only what is not there: neither a run taken up again, nor a
# file he imported before, makes a second copy. What does not fit in one turn of the agent goes in several, under the same yes, and each
# has only events he read.
#
# What he approved leaves while it stands: the command that asked for the yes is asked again (`ExtensionCommand#plan`), and refuses
# a record he changed since. Nor does a send leave once he gave the door a later yes: taking up again one that stopped before it would put
# back what the later one took out.
#
# One yes asks the agent to write an event once. One it was asked for that no look finds may have gone in and been changed since, so it is
# not asked for again: he is told, and the next yes shows it to him as such (`unsure`). Brain knows of his calendar only what his agent
# says, so it compares the agent's own count after the write with what should be there.
class Doors::Calendar::Sending
  RUN = "calendar_send"
  # The file a send holds while its agent is at work, which a restore looks for before it switches (Original::MoveLock). The agent holds
  # it too, so it stays taken while one goes on by itself after the Brain that started it died.
  LOCK = "envio-a-agenda"

  class << self
    def define
      Run.define RUN.to_sym, as: :door, alone: ->(_arguments, but) { busy(but:) } do
        step(:send, idempotent: true) { |run| Doors::Calendar::Sending.new(run).deliver }
      end
    end

    # What a send may not work beside, in words, or nil: another one, a restore, an update, an import, or an agent that outlived its Brain.
    def busy(but: nil)
      reason = Run.at_work(RUN, but:) ? :at_work : Doors::Apart.trouble
      reason ||= Doors::Calendar::Removal.at_work? ? :removing : :left_working if Original::MoveLock.held?(LOCK)
      words(reason) if reason
    end

    # The approvals of the sends that ended: nothing more leaves under them.
    def ended_approvals = Run.where(kind: RUN, status: Run::STATUSES[:succeeded]).select("json_extract(runs.arguments, '$.approval')")

    # The marks of the events still to come that a send of this door asked for and nothing read back since: they may be there or not.
    def unsure(door)
      sends = Run.where(kind: RUN).where("json_extract(arguments, '$.door') = ? AND julianday(json_extract(arguments, '$.payload.to')) > julianday(?)", door, Current.time.utc.iso8601).order(:id).select { it.asked.any? }
      return [] if sends.empty?

      # Since, by the order of his yeses, which two in the same instant keep.
      approved = sends.map { it.arguments["approval"] }
      reports = Doors::Attempt.where(door:, approval_id: approved.min..).pluck(:approval_id, :report)
      sends.zip(approved).flat_map do |run, yes|
        read = reports.flat_map { |approval, report| approval < yes ? [] : report["events"].to_a.pluck("mark") }
        run.arguments["payload"]["create"].select { Doors::Calendar.seal(it).in?(run.asked) }.map { Doors::Calendar.mark_of(it) } - read
      end.uniq
    end

    def words(key, **) = I18n.t(key, scope: "doors.calendar.sending", **)

    # His yes to the payload, and the run it starts once this commits. `command` and `params` say whether it still stands; without a
    # command (his undo of what a round took out), it does while the door is open.
    def start(setting, payload:, command: nil, params: nil, prov: nil, source: nil)
      refuse_unready(setting, payload)

      ApplicationRecord.transaction do
        approval = Approval.grant(setting, payload:, prov:, source:)
        Run.start(RUN, arguments: { door: setting.door, approval: approval.id, command:, params:, payload: }, prov:, source:)
      end
    end

    # What would keep it from leaving now, before he is asked for a yes.
    def refuse_unready(setting, payload)
      refuse busy if busy
      Doors::AgentRun.refuse_unready(setting, Doors::Calendar::KIND)
      refuse words(:too_long) unless fits?(payload)
      refuse_unrecorded(setting.door, payload)
      refuse words(:unsure_unshown) if (payload["create"].reject { it.key?("id") || it.key?("unsure") }.map { Doors::Calendar.mark_of(it) } & unsure(setting.door)).any?
    end

    # Only an event whose id Brain recorded as it wrote it is taken out by Brain (Doors::Calendar).
    def refuse_unrecorded(door, payload)
      ids = payload["delete"].pluck("id")
      refuse words(:unrecorded) if (ids - Doors::Attempt.written_there(door, ids)).any?
    end

    private
      # Every turn does: the look at all of it, and the one of its longest event alone.
      def fits?(payload)
        longest = %w[ create delete ].filter_map { |list| payload[list].max_by { it.to_json.length }&.then { |event| payload.merge("create" => [], "delete" => [], list => [ event ]) } }
        Doors::AgentRun.fits?(payload, kind: Doors::Calendar::LOOK) && longest.all? { Doors::AgentRun.fits?(it) }
      end

      def refuse(message) = raise(Brain::Error::Validation.new(message, field: "door"))
  end

  def initialize(run)
    @run = run
    @door, @command, @params, @payload = run.arguments.values_at("door", "command", "params", "payload")
    @approval = Approval.find(run.arguments.fetch("approval"))
    @kept = @late = @unsure = 0
  end

  def deliver
    refuse_what_changed
    Doors::Apart.hold(LOCK) do |lock|
      @lock = lock
      act(look)
    end
  rescue Doors::Apart::Held
    raise Run::Failure, self.class.busy(but: @run) || words(:at_work)
  rescue Original::MoveLock::Restoring
    fail_with :restoring
  rescue Brain::Error => refused
    raise Run::Failure, began? ? words(:cut_short) : refused.message
  end

  private
    def refuse_what_changed
      fail_with :later if Approval.where(approvable: @approval.approvable, id: @approval.id.succ..).exists?
      command = ExtensionCommand.served.find { it.name == @command } || fail_with(:extension_off) if @command
      self.class.refuse_unrecorded(@door, @payload)
      command&.plan(@params)
    end

    def look = look_again.tap { raise Run::Failure, it.message unless it.ok? }

    # The agent looks for each event by the id an earlier turn of this yes read it under, too.
    def look_again
      @located = Doors::Calendar.located(@payload, turns.pluck(:report))
      run(look: true, rest: @located)
    end

    # The turns of this yes, the oldest first.
    def turns = Doors::Attempt.where(approval: @approval).order(:id)

    # Whether an agent was already sent to write under this yes: from then on nobody may say that nothing went.
    def began? = EgressEntry.door_runs.exists?(approval: @approval, kind: Doors::Calendar::KIND)

    # What is left to ask for. An event asked for once under this yes is not asked for twice.
    def rest_after(seen)
      @kept = Doors::Calendar.changed(@located, seen)
      rest = Doors::Calendar.rest(@located, seen)
      asked = rest["create"].select { Doors::Calendar.seal(it).in?(@run.asked) }
      @unsure = asked.size
      rest.merge("create" => rest["create"] - asked)
    end

    # Turn by turn. What he approved is asked again before each one, since a turn takes minutes.
    def act(seen)
      rest, expected = rest_after(seen), seen.report["marked"]

      until Doors::Calendar.nothing?(rest = ahead(rest))
        refuse_what_changed
        turn = Doors::Calendar.turn(rest) { Doors::AgentRun.fits?(it) }
        rest = Doors::Calendar.without(rest, turn)
        @run.record_asked(turn["create"].map { Doors::Calendar.seal(it) })
        attempt = run(rest: turn, more: !Doors::Calendar.nothing?(rest))
        return stopped(attempt) unless attempt.ok?

        # Those he changed between the look and the write.
        @kept += attempt.read_back["kept"]
        expected += attempt.read_back["there"] - attempt.read_back["gone"]
        counted = attempt.report["marked"]
      end
      told(counted:, expected:)
    end

    # An event whose time has come stays as it is, there or not, and he is told.
    def ahead(rest)
      now = Current.time
      late = %w[ create delete ].index_with { |list| rest[list].reject { Time.iso8601(it["start"]) > now } }
      @late += late.values.sum(&:size)
      Doors::Calendar.without(rest, late)
    end

    def run(**) = Doors::AgentRun.call(@door, payload: @payload, approval: @approval, lock: @lock.to_io, **)

    # How it ended, in words. What he should look at himself is a warning: an event that may be there or not, or a count that is not
    # the one that should be.
    def told(counted: nil, expected: nil)
      doubts = [ (words(:unsure, count: @unsure) if @unsure.positive?), (words(:miscounted, counted:, expected:) if counted && counted != expected) ].compact
      told = [ (words(:kept, count: @kept) if @kept.positive?), (words(:late, count: @late) if @late.positive?), *doubts ].compact.join(" ")

      doubts.any? ? raise(Run::Warning, told) : told.presence || words(:done)
    end

    # Whatever the agent said, another look tells what is there. When that one says nothing either, nobody knows, and he is told so. An
    # agent that did what nobody asked is no matter of a look: he is told which event it was.
    def stopped(attempt)
      raise Run::Failure, attempt.message if attempt.read_back["beyond"]

      seen = look_again
      raise Run::Failure, attempt.message unless seen.ok?
      return told if Doors::Calendar.nothing?(rest_after(seen)) && @unsure.zero?

      fail_with :stopped, **Doors::Calendar.done(@located, seen), create: @payload["create"].size, delete: @payload["delete"].size
    end

    def words(...) = self.class.words(...)
    def fail_with(...) = raise(Run::Failure, words(...))
end
