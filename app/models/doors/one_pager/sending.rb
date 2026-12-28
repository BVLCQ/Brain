# The live job that makes an opportunity's one-pager in its folder on his Drive, or puts it in the trash (Doors::OnePager), for an extension's door. It
# goes as a folder's does (Doors::Folder::Sending), one at a time with them: the look before, always, and the look after, which decides.
#
# One yes asks for the Doc once, and for its text once. One that was created and is still empty is finished by the same run taken up again, when
# nobody was asked to write in it yet, or by his next yes. Once a look saw a text in it, an empty one was emptied by him, and Brain writes nothing back.
#
# The Resumo of one that is there changes by a yes of its own (Doors::OnePager::SYNC), once under it, and all its lines or none.
class Doors::OnePager::Sending
  RUN = "page_send"
  # A folder's: neither goes while the other's agent is on his Drive.
  LOCK = Doors::Folder::Sending::LOCK

  class << self
    def define
      Run.define RUN.to_sym, as: :door, alone: ->(_arguments, but) { busy(but:) } do
        step(:send, idempotent: true) { |run| Doors::OnePager::Sending.new(run).deliver }
      end
    end

    def busy(but: nil) = Doors::Folder::Sending.busy(but:)

    # The sends of a door, for one record's one-pager when its code is given.
    def runs(door, code = nil)
      sends = Run.where(kind: RUN).where("json_extract(arguments, '$.door') = ?", door)
      code ? sends.where("json_extract(arguments, '$.payload.code') = ?", code) : sends
    end

    # The approvals of the sends that ended: nothing more leaves under them.
    def ended_approvals = Run.where(kind: RUN, status: Run::STATUSES[:succeeded]).select("json_extract(runs.arguments, '$.approval')")

    # Whether this Doc is one the door recorded as it created it: only in that one it writes, and only that one goes to the trash.
    def created?(door, doc) = Doors::Attempt.where(kind: Doors::OnePager::KIND).written_there(door, [ doc ]).any?

    def words(key, **) = I18n.t(key, scope: "doors.one_pager.sending", **)

    # His yes to the payload, and the run it starts once this commits. `command` and `params` say whether it still stands.
    def start(setting, payload:, command:, params:, prov: nil, source: nil)
      refuse_unready(setting, payload)

      ApplicationRecord.transaction do
        # The act's own event comes first: his yes in the gate is to it (Gateable).
        setting.record_page_asked(payload["code"], act: payload["act"], prov:, source:)
        approval = Approval.grant(setting, payload:, prov:, source:)
        Run.start(RUN, arguments: { door: setting.door, approval: approval.id, command:, params:, payload: }, prov:, source:)
      end
    end

    # What would keep it from leaving now, before he is asked for a yes.
    def refuse_unready(setting, payload)
      known = Doors::OnePager::Standing.of(setting.door, payload["code"])
      refuse busy if busy
      Doors::AgentRun.refuse_unready(setting, Doors::OnePager::KIND)
      case payload["act"]
      when Doors::OnePager::TRASH
        refuse words(:unrecorded) unless created?(setting.door, payload["doc"])
        refuse words(:rows_first) if known.in_doubt?
      when Doors::OnePager::SYNC
        refuse words(:rows_unrecorded) unless created?(setting.door, payload["doc"])
        refuse words(:rows_too_long) unless Doors::AgentRun.fits?(payload.merge("revision" => "x" * 200), kind: Doors::OnePager::ROWS)
      else
        # The longest of its turns, with an id as long as any.
        refuse words(:too_long) unless Doors::AgentRun.fits?(payload.merge("doc" => "x" * 64), kind: Doors::OnePager::TEXT)
        refuse words(:unsure_unshown) if !payload["unsure"] && known.unsure?
      end
      refuse words(:unsettled_unshown) if !payload["unsettled"] && known.unsettled?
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
    Doors::Apart.hold(LOCK) do |lock|
      @lock = lock
      case @payload["act"]
      when Doors::OnePager::MAKE then make(look)
      when Doors::OnePager::SYNC then sync(look)
      else trash(look)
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
    # What he approved leaves while it stands: the command that asked for the yes is asked again. Once an agent was sent to write, the texts of the
    # Resumo may have moved on: what goes is what he approved.
    def refuse_what_changed
      fail_with :later if self.class.runs(@door, @payload["code"]).exists?(id: @run.id.succ..)
      command = ExtensionCommand.served.find { it.name == @command } || stop(:extension_off)
      now = command.plan(@params).rests_on
      stop :changed unless now.slice(*what_stands) == @payload.slice(*what_stands) && (began? || (untold(now).empty? && said(now) == said(@payload)))
    end

    def what_stands
      return %w[ act root folder code name doc ] if syncing?
      return %w[ act root folder code name doc seal ] unless making?

      began? ? %w[ act root folder code ] : [ *%w[ act root folder code name ], *Doors::OnePager::CONTENT ]
    end

    # What each line of the Resumo is to say: which of Brain's own texts is there now, the look tells.
    def said(payload) = payload["rows"]&.map { it.values_at(0, 1, 3) }

    # What Brain knows now that he did not read before this yes, and that would have been said to him.
    def untold(now) = now.slice(*Doors::OnePager::WARNINGS).to_a - @payload.to_a

    def making? = @payload["act"] == Doors::OnePager::MAKE
    def syncing? = @payload["act"] == Doors::OnePager::SYNC
    # Whether this send's agent was already sent to write: from then on nobody may say that nothing went.
    def began? = [ Doors::OnePager::KIND, Doors::OnePager::TEXT, Doors::OnePager::ROWS ].any? { asked?(it) }
    def asked?(kind) = EgressEntry.door_runs.exists?(approval: @approval, kind:)
    def in_doubt = making? ? :cut_short : (syncing? ? :rows_unknown : :trash_unknown)
    def stop(reason) = fail_with(began? ? in_doubt : reason)

    def look = look_again.tap { raise Run::Failure, it.message unless it.ok? }

    # By the id it was created under too: Drive's search may not have it yet.
    def look_again
      created = Doors::Attempt.where(approval: @approval, kind: Doors::OnePager::KIND).filter_map { it.report["written"]&.sole }.last
      run(look: true, rest: created ? @payload.merge("doc" => created) : @payload)
    end

    def make(seen)
      place = place_in(seen)
      return finish(place) if place.there?

      fail_with place.state unless place.state.in?(%w[ none empty ])
      return write(create) if place.state == "none"

      reason = closed(place)
      fail_with reason if reason
      write(place.id)
    end

    # Why Brain does not write in the empty one that is there, or nil.
    def closed(place)
      if !self.class.created?(@door, place.id) then :empty_unknown
      elsif known.texted?(place.id) then :emptied
      elsif place.remarks.nil? then :uncounted
      elsif place.remarks then :remarked
      end
    end

    # What is said of the empty one Brain was sent to write in: that the text did not go in, or that nobody knows.
    def left_empty(doc) = known.unsettled?(doc) ? :unsettled : :unwritten
    def known = Doors::OnePager::Standing.of(@door, @payload["code"])

    # The one creation under this yes: the id of the Doc, empty.
    def create
      fail_with :unknown if asked?(Doors::OnePager::KIND)

      refuse_what_changed
      created = run(more: true)
      return created.report["written"].sole if created.ok?

      # Whatever the agent said, a look tells what is there.
      seen = look_again
      place = place_in(seen) if seen.ok?
      raise Run::Failure, "#{created.message} #{words(:unknown)}" if place.nil? || place.state == "none"
      fail_with place.state unless place.state == "empty"
      place.id
    end

    def write(doc)
      fail_with :empty_unknown unless self.class.created?(@door, doc)
      fail_with left_empty(doc) if asked?(Doors::OnePager::TEXT)

      refuse_what_changed
      written = run(turn: Doors::OnePager::TEXT, rest: @payload.merge("doc" => doc), more: true)
      seen = look_again
      fail_with :unknown_text unless seen.ok?

      place = place_in(seen)
      return finish(place) if place.there?
      fail_with place.state unless place.state == "empty"
      raise Run::Failure, [ (written.message unless written.ok?), words(closed(place) || left_empty(place.id)) ].compact.join(" ")
    end

    # What is there: the one Brain made, which goes on Fontes, or one that was there. Right after Brain wrote, its text is what he approved, or he is told.
    def finish(place)
      return words(:already) unless self.class.created?(@door, place.id)
      fail_with :differs if asked?(Doors::OnePager::TEXT) && !place.same

      list_sources(place.id)
      words(place.same ? :made : :still_there)
    end

    # The door's own two sources (spec/06 §7): the folder he gave, and this one-pager. They are only listed: one he turned off stays off, and one he took
    # off Fontes does not come back.
    def list_sources(doc)
      extension = DoorSetting.find_by!(door: @door).extension
      { "drive" => @payload["root"], "drive-doc" => doc }.each do |kind, key|
        Source.list_for_door(@door, kind:, key:, extension:) unless Source.taken_off?(kind, key)
      end
    end

    # Every line he said yes to is still as Brain left it, or nothing is written: his yes was to all of them. One that reads what he approved already is not
    # written again: what somebody commented on it stays.
    def sync(seen)
      lines = lines_in(seen)
      return told(lines) if in_step?(lines)
      # It was asked for once under this yes: what the look says is what became of it.
      raise Run::Failure, part_way(lines) if began?

      kept = lines.slice(*writing).reject { |_, found| found.is_a?(Integer) }
      raise Run::Failure, [ words(:rows_kept), *not_as_left(kept) ].join(" ") if kept.any?
      revision = seen.report["docs"].find { it["id"] == @payload["doc"] }["revision"] || fail_with(:rows_no_revision)

      refuse_what_changed
      written = run(turn: Doors::OnePager::ROWS, rest: @payload.merge("revision" => revision, "watched" => @payload["watched"] + writing.select { now?(it, lines) }), more: true)
      seen = look_again
      fail_with :rows_unknown unless seen.ok?

      lines = lines_in(seen)
      return told(lines) if in_step?(lines)
      raise Run::Failure, [ (written.message unless written.ok?), part_way(lines) ].compact.join(" ")
    end

    # What a look says of each line, once the one-pager is the very one, where it was, and has a text.
    def lines_in(seen)
      place = place_in(seen)
      out_of_reach place.state == "none" ? :rows_gone : place.state unless place.state.in?(%w[ there empty ])
      out_of_reach :rows_another unless place.id == @payload["doc"]
      out_of_reach :emptied if place.state == "empty"

      seen.report["docs"].find { it["id"] == @payload["doc"] }["rows"]
    end

    def out_of_reach(reason) = raise(Run::Failure, [ words(reason), (words(:rows_asked) if began?) ].compact.join(" "))

    def writing = @writing ||= Doors::OnePager.written(@payload).map(&:first)
    def now?(key, lines) = lines[key] == @payload["rows"].assoc(key)[2].size
    def in_step?(lines) = writing.all? { now?(it, lines) }

    # That it is as he approved, or was only looked at, and the lines he was not asked about that are his now, or that nobody could read.
    def told(lines)
      fail_with :rows_unread, rows: named(lines) if lines.values.all?(Doors::OnePager::UNREAD)

      [ words(writing.empty? ? :rows_checked : :rows_synced), *not_as_left(lines) ].join(" ")
    end

    # What became of each line, once an agent was sent to write: nothing here denies a writing the look does not deny.
    def part_way(lines)
      read = lines.slice(*writing).select { |_, found| found.is_a?(Integer) }
      into, out = read.partition { |key, _| now?(key, lines) }.map(&:to_h)
      return words(:rows_unwritten) if out.size == writing.size

      [ *(words(:rows_in, rows: labels(into)) if into.any?), *(words(:rows_out, rows: labels(out)) if out.any?), *not_as_left(lines) ].join(" ")
    end

    # Of these lines, those that are his now, and those nobody could read, each with why.
    def not_as_left(lines)
      his, unread = lines.select { |_, found| found.in?(Doors::OnePager::APART) }, lines.select { |_, found| found == Doors::OnePager::UNREAD }
      [ *(words(:rows_apart, rows: named(his)) if his.any?), *(words(:rows_unread, rows: named(unread)) if unread.any?) ]
    end

    def labels(lines) = lines.keys.map { label_of(it) }.to_sentence
    def named(lines) = lines.map { |key, why| "#{label_of(key)} (#{I18n.t(why, scope: "doors.one_pager.apart")})" }.to_sentence
    def label_of(key) = @payload["rows"].assoc(key)[1]

    def trash(seen)
      reason = staying(seen)
      return words(:out) if reason == :gone
      fail_with reason if reason
      # It went once under this yes: one that is there now, he put back.
      fail_with :trash_unknown if began?

      refuse_what_changed
      # The agent takes out the very text that was looked at: one typed since keeps it there.
      written = run(more: true, rest: @payload.merge("revision" => seen.report["docs"].find { it["id"] == @payload["doc"] }["revision"]))
      seen = look_again
      fail_with :trash_unknown unless seen.ok?

      staying(seen) == :gone ? words(:out) : raise(Run::Failure, [ (written.message unless written.ok?), words(:still) ].compact.join(" "))
    end

    def place_in(seen) = Doors::OnePager.place(seen.report, @payload["doc"])
    def staying(seen) = Doors::OnePager.staying(seen.report, @payload["doc"])
    def run(**) = Doors::AgentRun.call(@door, payload: @payload, approval: @approval, lock: @lock.to_io, **)
    def words(...) = self.class.words(...)
    def fail_with(...) = raise(Run::Failure, words(...))
end
