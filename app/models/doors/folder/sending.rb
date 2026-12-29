# The live job that makes an opportunity's folder on his Drive, or puts it in the trash (Doors::Folder), for an extension's door. The run keeps
# the payload, and its approval binds it; what gives another name to what Brain named has none (Doors::Folder::Renaming.free?). It looks first, always, and what the look after it finds is what counts, not what the agent
# that wrote says.
#
# One yes asks for a folder once. When nothing says whether it was made, he is told, and the next yes shows it to him (`unsure`).
class Doors::Folder::Sending
  include Doors::Folder::Closing::Steps, Doors::Folder::Renaming::Steps

  RUN = "folder_send"
  # The file a send holds while its agent is at work, and the agent too, which a restore looks for before it switches (Original::MoveLock).
  LOCK = "envio-de-pasta"
  # Every send of an extension on his Drive: they go one at a time.
  TOGETHER = [ RUN, "page_send", "copy_send" ].freeze

  class << self
    def define
      Run.define RUN.to_sym, as: :door, alone: ->(_arguments, but) { busy(but:) } do
        step(:send, idempotent: true) { |run| Doors::Folder::Sending.new(run).deliver }
      end
    end

    # What a send may not work beside, in words, or nil: another one, a one-pager's or a copy's too, a restore, an update, an import, or an agent that outlived its Brain.
    def busy(but: nil)
      reason = Run.at_work(TOGETHER, but:) ? :at_work : Doors::Apart.trouble
      reason ||= :left_working if Original::MoveLock.held?(LOCK)
      words(reason) if reason
    end

    # The sends of a door, in one root or for one record's folder when they are given.
    def runs(door, code = nil, root: nil)
      sends = Run.where(kind: RUN).where("json_extract(arguments, '$.door') = ?", door)
      sends = sends.where("json_extract(arguments, '$.payload.code') = ?", code) if code
      root ? sends.where("json_extract(arguments, '$.payload.root') = ?", root) : sends
    end

    # The last send of each record's folder, by its code, in any root.
    def last_ids(door) = runs(door).group(Arel.sql("json_extract(arguments, '$.payload.code')")).maximum(:id)

    # Whether an agent was already sent to write this under that yes. The row stands from before the agent starts, and a run that was refused
    # leaves none. His standing yes is of many sends, so the row is one send's by its payload.
    def began?(approval, payload) = EgressEntry.door_runs.exists?(approval:, kind: Doors::Folder::KIND, payload_digest: Approval.digest(payload))

    # The approvals of the sends that ended: nothing more leaves under them.
    def ended_approvals = Run.where(kind: RUN, status: Run::STATUSES[:succeeded]).select("json_extract(runs.arguments, '$.approval')")

    def words(key, **) = I18n.t(key, scope: "doors.folder.sending", **)

    # His yes to the payload, and the run it starts once this commits. `command` and `params` say whether it still stands.
    def start(setting, payload:, command:, params:, prov: nil, source: nil)
      refuse_unready(setting, payload)

      ApplicationRecord.transaction do
        # The act's own event comes first: his yes in the gate is to it (Gateable).
        if Doors::Folder::Closing.act?(payload["act"]) then setting.record_closing_asked(payload["code"], act: payload["act"], prov:, source:)
        elsif Doors::Folder::Renaming.act?(payload["act"]) then setting.record_rename_asked(payload["code"], back: payload["back"] == true, prov:, source:)
        else setting.record_folder_asked(payload["code"], trash: payload["act"] == Doors::Folder::TRASH, prov:, source:)
        end
        # What has no yes of its own is known by the runs of the door since then.
        under = Doors::Folder::Renaming.free?(payload) ? { after: EgressEntry.maximum(:id).to_i } : { approval: Approval.grant(setting, payload:, prov:, source:).id }
        Run.start(RUN, arguments: { door: setting.door, **under, command:, params:, payload: }, prov:, source:)
      end
    end

    # What would keep it from leaving now, before he is asked for a yes.
    def refuse_unready(setting, payload)
      refuse busy if busy
      Doors::AgentRun.refuse_unready(setting, Doors::Folder::KIND)
      refuse_unrecorded(setting.door, payload)
      refuse words(:unsure_unshown) if payload["act"] == Doors::Folder::MAKE && !payload["unsure"] && Doors::Folder::Standing.of(setting.door, *payload.values_at("root", "code")).unsure?
    end

    # Only a folder whose id Brain recorded as it made it goes to the trash.
    def refuse_unrecorded(door, payload)
      refuse words(:unrecorded) if payload["act"] == Doors::Folder::TRASH && Doors::Attempt.written_there(door, [ payload["folder"] ]).empty?
    end

    private
      def refuse(message) = raise(Brain::Error::Validation.new(message, field: "door"))
  end

  def initialize(run)
    @run = run
    @door, @command, @params, @payload = run.arguments.values_at("door", "command", "params", "payload")
    @approval, @after = (Approval.find(run.arguments.fetch("approval")) unless free?), run.arguments["after"]
  end

  def deliver
    # A closing, or a rename, that was already asked for is only looked at: what he approved may be done, and then it is no longer there to ask for.
    refuse_what_changed unless (closing? || renaming?) && began?
    Doors::Apart.hold(LOCK) do |lock|
      @lock = lock
      if closing? then close(look)
      elsif renaming? then follow(look)
      else @payload["act"] == Doors::Folder::MAKE ? make(look) : trash(look)
      end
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
      stop :round_over if of_a_round? && !began? && Current.run&.code != @payload["round"]
      command = ExtensionCommand.served.find { it.name == @command } || stop(:extension_off)
      self.class.refuse_unrecorded(@door, @payload)
      now = command.plan(@params).rests_on
      stop(free? ? :names_moved_on : :changed) unless now.slice(*what_stands) == @payload.slice(*what_stands) && (began? || untold(now).empty?)
    end

    # What Brain knows now that he did not read before this yes, and that would have been said to him.
    def untold(now) = now.slice(*Doors::Folder::WARNINGS).to_a - @payload.to_a

    # Whether this send's agent was already sent to write: from then on nobody may say that nothing went.
    def began?
      free? ? EgressEntry.door_runs.exists?(kind: Doors::Folder::NAME, payload_digest: Approval.digest(@payload), id: @after.succ..) : self.class.began?(@approval, @payload)
    end

    # One that a round of Auto-sync makes, under his standing yes: it writes in that round or not at all, and taken up later it only looks.
    def of_a_round? = @payload.key?("round")
    def in_doubt
      if closing? then doubt
      elsif renaming? then :names_unknown
      else @payload["act"] == Doors::Folder::MAKE ? :cut_short : :trash_unknown
      end
    end
    def stop(reason) = fail_with(began? ? in_doubt : reason)

    # A later send of the same folder: this one taken up again would undo what that one did.
    def later? = self.class.runs(@door, @payload["code"], root: @payload["root"]).exists?(id: @run.id.succ..)

    def what_stands
      if closing? then Doors::Folder::Closing::STANDS.fetch(@payload["act"])
      elsif renaming? then Doors::Folder::Renaming::STANDS
      else [ "act", "root", "code", "name", *("folder" if @payload["act"] == Doors::Folder::TRASH) ]
      end
    end

    def look = look_again.tap { raise Run::Failure, (hidden? ? Doors::Folder::Round.words(:hidden) : it.message) unless it.ok? }

    def hidden? = of_a_round? && Doors::AgentRun.hidden?(DoorSetting.find_by!(door: @door))

    # By the id it was made under too: Drive's search may not have it yet.
    def look_again
      made = Doors::Attempt.where(approval: @approval, kind: Doors::Folder::KIND, payload_digest: Approval.digest(@payload)).filter_map { it.report["written"]&.sole }.last
      run(look: true, rest: made ? @payload.merge("folder" => made) : @payload)
    end

    def make(seen)
      place = place_in(seen)
      return words(began? || place.id == @payload["folder"] ? :made : :already) if place.state == "there"

      fail_with place.state unless place.state == "none"
      fail_with :unknown if began?

      refuse_what_changed
      written = run(more: true)
      seen = look_again
      fail_with :unknown unless seen.ok?

      place = place_in(seen)
      case place.state
      when "there" then words(:made)
      when "none" then written.ok? ? fail_with(:untrue) : raise(Run::Failure, "#{written.message} #{words(:unknown)}")
      else fail_with place.state
      end
    end

    def trash(seen)
      reason = staying(seen)
      return words(:out) if reason == :gone
      fail_with reason if reason
      # It went once under this yes: one that is there now, he put back.
      fail_with :trash_unknown if began?

      refuse_what_changed
      written = run(more: true)
      seen = look_again
      fail_with :trash_unknown unless seen.ok?

      staying(seen) == :gone ? words(:out) : raise(Run::Failure, [ (written.message unless written.ok?), words(:still) ].compact.join(" "))
    end

    def place_in(seen) = Doors::Folder.place(seen.report, @payload["folder"])
    def staying(seen) = Doors::Folder.staying(seen.report, @payload["folder"])
    def run(**)
      return Doors::AgentRun.interactive(@door, action: @command.split(".").last, payload: @payload, lock: @lock.to_io, **) if free?

      Doors::AgentRun.public_send(of_a_round? ? :standing : :call, @door, payload: @payload, approval: @approval, lock: @lock.to_io, **)
    end
    def words(...) = self.class.words(...)
    def fail_with(...) = raise(Run::Failure, words(...))
end
