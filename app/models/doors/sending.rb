# What the live jobs of an extension's door on his Drive have in common (Doors::OnePager::Sending, Doors::Copy::Sending): each goes one at a time with
# the others, a folder's too (Doors::Folder::Sending), under the yes of his it was started by, and ends in words. The run keeps the payload, and its
# approval binds it. A kind says its `RUN`, its words (`WORDS`), what stands of the payload (`stands?`), what it does (`act`) and what is said once
# nobody knows (`in_doubt`).
class Doors::Sending
  class << self
    def define
      sending = self
      Run.define self::RUN.to_sym, as: :door, alone: ->(_arguments, but) { sending.busy(but:) } do
        step(:send, idempotent: true) { |run| sending.new(run).deliver }
      end
    end

    def busy(but: nil) = Doors::Folder::Sending.busy(but:)

    # The sends of a door, for one record when its code is given.
    def runs(door, code = nil)
      sends = Run.where(kind: self::RUN).where("json_extract(arguments, '$.door') = ?", door)
      code ? sends.where("json_extract(arguments, '$.payload.code') = ?", code) : sends
    end

    # The approvals of the sends that ended: nothing more leaves under them.
    def ended_approvals = Run.where(kind: self::RUN, status: Run::STATUSES[:succeeded]).select("json_extract(runs.arguments, '$.approval')")

    def words(key, **) = I18n.t(key, scope: self::WORDS, **)

    # His yes to the payload, and the run it starts once this commits. `command` and `params` say whether it still stands.
    def start(setting, payload:, command:, params:, prov: nil, source: nil)
      refuse_unready(setting, payload)

      ApplicationRecord.transaction do
        # The act's own event comes first: his yes in the gate is to it (Gateable).
        record_asked(setting, payload, prov:, source:)
        approval = Approval.grant(setting, payload:, prov:, source:)
        Run.start(self::RUN, arguments: { door: setting.door, approval: approval.id, command:, params:, payload: }, prov:, source:)
      end
    end

    private
      def refuse(message) = raise(Brain::Error::Validation.new(message, field: "door"))
  end

  def initialize(run)
    @run = run
    @door, @command, @params, @payload = run.arguments.values_at("door", "command", "params", "payload")
    @approval = Approval.find(run.arguments.fetch("approval"))
  end

  def deliver
    refuse_what_changed
    Doors::Apart.hold(Doors::Folder::Sending::LOCK) do |lock|
      @lock = lock
      act
    end
  rescue Doors::Apart::Held
    raise Run::Failure, self.class.busy(but: @run) || words(:at_work)
  rescue Original::MoveLock::Restoring
    fail_with :restoring
  rescue Brain::Error => refused
    raise Run::Failure, began? ? words(in_doubt) : refused.message
  end

  private
    # What he approved leaves while it stands: the command that asked for the yes is asked again.
    def refuse_what_changed
      fail_with :later if later?
      command = ExtensionCommand.served.find { it.name == @command } || stop(:extension_off)
      stop :changed unless stands?(command.plan(@params).rests_on)
    end

    # A later send of the same thing: this one taken up again would undo what that one did.
    def later? = same_sends.exists?(id: @run.id.succ..)
    def same_sends = self.class.runs(@door, @payload["code"])

    # Whether this send's agent was already sent to write: from then on nobody may say that nothing went.
    def began? = Doors::Attempt.in_turns(@payload["kind"]).then { it::KINDS.keys - [ it::LOOK ] }.any? { asked?(it) }
    def asked?(kind) = EgressEntry.door_runs.exists?(approval: @approval, kind:)
    def stop(reason) = fail_with(began? ? in_doubt : reason)

    def look = look_again.tap { raise Run::Failure, it.message unless it.ok? }
    def run(**) = Doors::AgentRun.call(@door, payload: @payload, approval: @approval, lock: @lock.to_io, **)
    def words(...) = self.class.words(...)
    def fail_with(...) = raise(Run::Failure, words(...))
end
