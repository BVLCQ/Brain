# The door run through the agent (spec/06 §2, N-07; P4-12, P6-01b): the Core starts the restricted agent with only that door's
# tools allowed (ADR-0007 §3), never Brain's own list beside them. The payload is already approved on its exact content
# (ADR-0003): the approval is verified on it here, and the prompt is built from the payload alone, so what leaves is
# exactly what the owner saw. What the agent reports back is stored as data, never trusted: a `Doors::Attempt`, one
# immutable row per run (Doors::Attempt.read), `ok` only when the agent exited cleanly and the read-back compared with
# the payload (P0-07 rule 1). The run reaches no Brain: no server, no token, no hook of his (Harness::Restriction). The door is open only with the owner's consent and its extension on (O-07); a door whose
# declaration registered no tools is refused before anything starts, and so is a door of an extension that is off, one
# whose last ok probe lacks a declared tool (P6-01a), and one whose tools cannot read its write back. Which agent runs it
# is `agent`'s to say.
class Doors::AgentRun
  # What the autonomy policy's refusal names: the run of an attempt, as its events do (`attempt_succeeded`).
  ACTION = "attempt_run"
  # Whether a run with nobody present loads his connectors, as one he approved does. Off until P4-13i has shown him what holds such a run
  # (Q-70 B): only a commit changes it, and until then the strict flag of before probably hides from it the connector it needs.
  CONNECTORS_ALONE = false
  # For how long the rounds believe that their agent does not see his connector, before one asks again.
  HIDDEN_FOR = 7.days
  # What a turn may add to the payload he approved, by its act: only what the turns before it learned.
  LEARNED = {
    Doors::OnePager => { Doors::OnePager::MAKE => %w[ doc ], Doors::OnePager::SYNC => %w[ revision watched ], Doors::OnePager::UPGRADE => %w[ revision table ], Doors::OnePager::SUGGEST => %w[ revision ], Doors::OnePager::TRASH => %w[ revision ] },
    Doors::Copy => { Doors::Copy::COPY => %w[ shelf file ], Doors::Copy::TRASH => %w[ size ] }
  }.freeze

  class << self
    # The agent that runs the doors: the first connected one Brain can hold to a door's tools alone, or nil. The check of the
    # connector (Connections::Kinds) asks this same one, and its answer says nothing of another's (#400).
    def agent = Harness::AgentStep.agent(tools: Harness::Restriction::NO_TOOLS)

    def connectors_alone? = CONNECTORS_ALONE

    # Whether the agent does not see his connector with nobody present: it answered a look of the last days, and none of them ended well.
    # One that timed out or stopped gave no session, and says nothing of it.
    def hidden?(setting)
      return false if connectors_alone?

      looks = Doors::Attempt.looks.where(door: setting.door, harness: agent, presence: "unattended", created_at: HIDDEN_FOR.ago..)
      looks.where.not(session: nil).exists? && !looks.ok.exists?
    end

    # Runs the approved `payload` through `door`'s agent with exactly the door's declared tools, and answers the
    # attempt it stores. `payload` is the exact content the owner approved (a mapping with a `kind` Doors::Attempt
    # knows): `Approval.verify` refuses a run without the owner's yes on it, or with one for another content, and the
    # attempt carries the approval's digest. `approval` is the yes this run was started by, for a run that goes out after it was
    # given (a live job): that very one must be in force, and no other counts. A retry's is its attempt's own. `retry_of` is a failed attempt whose file the new run replaces before writing
    # (Doors::Attempt#retry); the payload must be the one it ran under. `prov` and `source` are the attempt's event's,
    # for a voice that must state them.
    #
    # A calendar's payload, and a folder's, take turns under their one yes (Doors::Attempt::IN_TURNS): `look` only reads, and `rest` is the part of what he
    # approved that this turn does, with `more` when others follow: only the last one spends the yes. Each turn is handed the tools it needs and no other of the door's.
    # `turn` is the kind of the turn, where a yes has more than one that writes (Doors::OnePager::TEXT).
    # `lock` is the caller's own, an open file the agent holds too for as long as it lives (Harness::Session.run).
    def call(door, payload:, approval: nil, harness: nil, session: nil, retry_of: nil, look: false, turn: nil, rest: nil, more: false, lock: nil, prov: nil, source: nil)
      setting = setting_of(door)

      # Who runs a door (spec/06 §2 step 2, D-10): ADR-0003's door row, held here and never left to the caller — the
      # owner, or an agent relaying him; an agent alone is `gate_required`, nobody present and the system's own steps
      # `forbidden_presence`. The relay carries the owner's literal yes, as it does to approve the payload at all
      # (spec/06 §2, the approval row; Approval.refuse_unless_literal, the rule the gate's relay answer goes by too): a
      # door run is an owner-approved write, and an approval in force is no voice — the retry needs it as much as the
      # first run. Refused before anything is read of the payload, and before any run or row.
      Autonomy::Policy.authorize("door", action: ACTION)
      Approval.refuse_unless_literal(action: ACTION) if Current.voice == "relay"

      start(setting, payload, with_connectors: true, look:, kind: turn, harness:, session:, retry_of:, rest:, more:, lock:, prov:, source:) { |tools, payload| approval_for(setting, tools, payload, retry_of, approval) }
    end

    # The one run that has no approval (P-11, ADR-0003 Amendment): Auto-sync's, of an action the door's manifest declares it does by itself, which
    # only takes out of the calendar what Brain recorded as it wrote it (Doors::Calendar::Removal). All the rest of the rules are a run's. `wary` is
    # the look's (Doors::Calendar.judge), and `by_id` are the ids of the events that are asked for on whatever day they are.
    def unattended(door, action:, payload:, by_id: [], look: false, wary: false, rest: nil, more: false, lock: nil)
      setting = setting_of(door)
      Autonomy::Policy.authorize_unattended(setting, action)
      raise ArgumentError, "a run with nobody present only takes out" unless payload["kind"] == Doors::Calendar::KIND && payload["create"] == []

      Doors::Calendar::Sending.refuse_unrecorded(setting.door, payload)
      start(setting, payload, with_connectors: connectors_alone?, look:, kind: (Doors::Calendar::REMOVAL unless look), by_id:, wary:, rest:, more:, lock:, prov: "sistema") { nil }
    end

    # A run under the yes of his that stays (J-05): a round's, of one folder that is missing (Doors::Folder::Round). `approval` is that yes, and
    # it is asked again, with whether this folder is within it, before each time the agent starts, but for the look at what it already wrote. All
    # the rest of the rules are a run's.
    def standing(door, payload:, approval:, look: false, rest: nil, more: false, lock: nil)
      setting = setting_of(door)
      Autonomy::Policy.authorize_standing(setting, Doors::Folder::StandingYes::ACTION)
      start(setting, payload, with_connectors: connectors_alone?, look:, rest:, more:, lock:, prov: "sistema") { |_tools, payload| Doors::Folder::StandingYes.verify(setting, payload, only: approval, look:) }
    end

    # A run the owner asked for at one press, or by his words, with no yes to it apart (J-08): of an action the door's manifest declares so, which only gives another name to
    # what Brain named, or reads one (Doors::Folder::Renaming). His words need not be the literal yes, for there is no approval for them to give. All the rest of the rules are a run's.
    def interactive(door, action:, payload:, look: false, rest: nil, more: false, lock: nil)
      setting = setting_of(door)
      Autonomy::Policy.authorize_interactive(setting, action)
      raise ArgumentError, "a run with no yes only renames what Brain named" unless Doors::Folder::Renaming.free?(payload) && (look || !Doors::Folder::Renaming.reading?(payload))

      start(setting, payload, with_connectors: true, look:, kind: (Doors::Folder::NAME unless look), rest:, more:, lock:) { nil }
    end

    # Whether the agent can be handed this payload whole: its prompt is within what Brain sends, and a command line takes it (Harness::Restriction).
    def fits?(payload, kind: payload["kind"])
      prompt = prompt_for(payload, kind:, retry_of: nil)
      prompt.length <= room(kind) && Harness::Restriction.line_takes?(prompt)
    end

    # The name a payload is held by while an agent is at it, which tells whether one still is (Doors::Register).
    def claim_on(door, digest) = "door-#{door}-#{digest}"

    # How long a prompt of this kind may be.
    def room(kind) = kind.in?([ Doors::OnePager::TEXT, Doors::OnePager::ROWS, Doors::Copy::KIND ]) ? Harness::Restriction::DOOR_PROMPT_MAX : Harness::Restriction::PROMPT_MAX

    # What would refuse a run of this kind now, whatever its payload, for whoever asks for the owner's yes: he is not to give
    # it to a run that cannot start.
    def refuse_unready(setting, kind)
      refuse_unreadable_write(setting, tools_of(setting), kind)
      agent_for_doors
    end

    private
      def setting_of(door)
        # The register's row must outlive a run that dies (P6-01c): inside a caller's transaction it would roll back with it,
        # and the database's write lock would be held for as long as the agent takes.
        raise ArgumentError, "a door run never starts inside a transaction: its egress row must outlive it" if ActiveRecord::Base.current_transaction.open?

        setting = DoorSetting.find_by(door: door.to_s)
        setting&.extension ? setting : raise(Brain::Error::NotFound, I18n.t("configurations.doors.refusals.unknown"))
      end

      # The run itself, once whoever speaks may make it. The block answers the approval it goes under.
      def start(setting, payload, with_connectors:, look: false, kind: nil, by_id: [], harness: nil, session: nil, retry_of: nil, rest: nil, more: false, wary: false, lock: nil, prov: nil, source: nil)
        # The consent is of the declaration in force (P6-01c, the P4-12 hand-off): a declaration that changed since the
        # owner said yes voids it, and a null fingerprint is no consent — refused with Brain's words asking for consent
        # again, before anything is read of the payload, started or written. A door neither consented nor on is closed.
        tools = tools_of(setting)

        payload = payload.deep_stringify_keys if payload.is_a?(Hash)
        unless Doors::Attempt.payload?(payload, by_id:)
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.payload_kind"), field: "payload")
        end
        refuse_unreadable_write(setting, tools, payload["kind"])
        digest = Approval.digest(payload)
        in_turns = Doors::Attempt.in_turns(payload["kind"])
        part = part_of(payload, rest, look:, in_turns:)
        kind = in_turns::LOOK if look
        kind ||= payload["kind"]
        handed_tools = in_turns ? in_turns.tools(tools, part, kind:) : Doors::Attempt.tools(tools, payload, again: retry_of.present?)

        # Before anything is held or started, and again under the claim.
        yield(tools, payload)
        harness ||= agent_for_doors
        refuse_another_agent(payload, harness)

        # The run's claim (spec/06 §2, J-09): the check of its approval, and for a retry that nobody took the attempt up, and
        # the run itself hold the payload's lock together (Run::Lock), so two presses racing cannot both pass the check and
        # write twice. A press that finds it held is refused and never waits: the run under way may end having written with
        # nothing to confirm it, and the owner sees that before he sends again (Approval#unsettled_run). The unique
        # `retry_of_id` stands behind it still; the row and its event are written together when the agent has answered, as
        # before. A withdrawal needs no claim: it stops what has not started, and a run under way ends as it would.
        with_claim_on(setting, payload) do
          approval = ApplicationRecord.uncached { yield(tools, payload) }
          # The run is declared in the egress register before the agent starts (P6-01c, ADR-0007), as every `Outbound`
          # call's row goes before its request: what left (the payload's digest and kind, never its content), when,
          # through which door, on which agent, with which tools, under which approval and whose yes. The prompt's size
          # is the size of what was handed over. It is written once the session refuses nothing more, so a row with no
          # attempt always means an agent that started and never answered. The attempt names the row.
          prompt = prompt_for(part, kind:, retry_of:)
          egress = nil
          result = run_the_agent(harness, prompt, room: room(kind), session:, tools: handed_tools, with_connectors:, lock:) do
            egress = EgressEntry.record_door_run(door: setting.door, kind:, payload_digest: digest,
              harness:, tools: handed_tools, approval:, bytes_out: prompt.bytesize)
          end
          Doors::Attempt.read(result, door: setting, payload: part, kind:, approval:, harness:, tools: handed_tools, retry_of:, more:, wary:, prov:, source:, egress_entry: egress, payload_digest: digest)
        end
      end

      def tools_of(setting)
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.consent_changed", door: setting.title), field: "door") if setting.consent_changed?
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.consent_missing", door: setting.title), field: "door") if setting.consent_void?
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.closed", door: setting.title), field: "door") unless setting.open?

        tools = setting.tools
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.no_tools", door: setting.title), field: "door") if tools.blank?

        # The probe's verdict stands in the run (P6-01a, spec/06 §2): a connection whose last ok probe no longer lists
        # a declared tool refuses the run, with the tools named — they cannot vanish between probe and run unnoticed.
        # A connection never probed, or whose probe failed, is not judged here; the exact-payload approval still is.
        if (missing = Connections::Probe.missing_for(setting))
          raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.missing_tools", door: setting.title, tools: missing.join(", ")), field: "door")
        end
        tools
      end

      def agent_for_doors
        agent || raise(Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.#{Harness.connected.any? ? "no_door_agent" : "no_agent"}"), field: "door"))
      end

      # A payload that names its agent was approved for that one's account: another has a connector of its own.
      def refuse_another_agent(payload, harness)
        if (named = payload["agent"]) && named != harness.slug
          approved = Harness.find_by(slug: named)&.name || named
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.another_agent", approved:, agent: harness.name), field: "door")
        end
      end

      # The approval this run starts under, or the refusal: a retry's own reasons come before the approval's.
      def approval_for(setting, tools, payload, retry_of, approval)
        if retry_of
          refuse_retry(setting, tools, payload, retry_of)
          refuse_retried(retry_of)
        end

        Approval.verify(setting, payload:, only: approval || retry_of&.approval)
      rescue Brain::Error::GateRequired
        # The other press's retry may have ended well since the check above, spending the approval: he is told that, never asked
        # to approve again what was just written.
        refuse_retried(retry_of) if retry_of
        raise
      end

      # Where the tools allow the read-back (spec/06 §2 step 4): a write whose kind is compared with its payload needs
      # the tools that read it back, by operation, in the door's list — without them the agent cannot confirm what the
      # connector stored, and the run refuses before anything starts.
      def refuse_unreadable_write(setting, tools, kind)
        missing = Doors::Attempt::KINDS.fetch(kind).reject { |operation| tools.any? { it.end_with?("__#{operation}") } }
        if missing.any?
          raise Brain::Error::Validation.new(I18n.t(Doors::Attempt.in_turns(kind)&.then { "#{it.name.underscore.tr("/", ".")}.refusals.no_tools" } || "doors.agent_run.refusals.no_read_back_tools", door: setting.title, tools: missing.join(", ")), field: "door")
        end
      end

      # The retry is a NEW run with the same payload, never a silent second write (spec/06 §2): of an attempt that
      # failed, with the payload it ran under (its digest says so), on the same door; the failed attempt named the file
      # it left, for a Drive create is not idempotent and the prompt asks the agent to trash that file before writing
      # again (J-09); and the door lists the tool that trashes.
      def refuse_retry(setting, tools, payload, retry_of)
        if retry_of.kind == Doors::Attempt::DRIVE_DOC
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.retry_doc"), field: "door")
        end

        unless retry_of.falhou?
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.retry_succeeded"), field: "door")
        end

        unless retry_of.payload_digest == Approval.digest(payload) && retry_of.door == setting.door
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.retry_changed"), field: "payload")
        end

        unless retry_of.file_id
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.retry_unnamed"), field: "door")
        end

        unless tools.any? { it.end_with?("__#{Doors::Attempt::RETRY_TOOL}") }
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.no_trash_tool", door: setting.title), field: "door")
        end
      end

      # No run took this attempt up yet, which only the check under the claim settles: the unique `retry_of_id` is the
      # database's word on it.
      def refuse_retried(retry_of)
        if Doors::Attempt.exists?(retry_of_id: retry_of.id)
          raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.retried"), field: "door")
        end
      end

      # One run at a time of a payload through a door, a first one and each retry alike, across the claim and the run. The
      # key names the payload, so the file is never a run's (`Run::Lock.ids` reads run ids alone). The empty file stays:
      # another process may have just opened it, and would then lock a file that is gone while a third locks a new one.
      def with_claim_on(setting, payload, &)
        Run::Lock.hold_kind(claim_on(setting.door, Approval.digest(payload)), wait: false, &)
      rescue Run::Lock::Busy
        raise Brain::Error::Validation.new(I18n.t("doors.agent_run.refusals.under_way", door: setting.title), field: "door")
      end

      # The part of the approved payload this turn is about: all of it, or what is left to do, which adds nothing to it but the id an event
      # was read under since.
      def part_of(payload, rest, look:, in_turns:)
        return payload unless look || rest
        raise ArgumentError, "only a payload that goes in turns is looked at, or done in part" unless in_turns
        return payload unless rest
        return looked_for(payload, rest, look:) if in_turns == Doors::Folder
        return with_what_was_seen(payload, rest, LEARNED.fetch(in_turns)) if in_turns.in?(LEARNED.keys)

        written = [ rest, payload ].map { |asked| asked["create"].map { it.except("id", "unsure") } }
        same = payload.except("create", "delete") == rest.except("create", "delete") && written.reduce(:-).empty? && (rest["delete"] - payload["delete"]).empty?
        same ? rest : raise(ArgumentError, "a part of what he approved adds nothing to it")
      end

      # A folder's payload is one act, never done in part: only a look may also ask for the folder made since, by its id.
      def looked_for(payload, rest, look:)
        look && rest.except("folder") == payload.except("folder") ? rest : raise(ArgumentError, "a folder is made or taken out whole, as he approved it")
      end

      # A one-pager's payload is one act too, and a copy's: a turn only learns the ids of what was created since, or, to change it or put it in the trash, the revision or the size just looked at.
      # A line the look found as he approved it is only watched: he may write fewer lines, never one more.
      def with_what_was_seen(payload, rest, learned)
        learned = learned.fetch(payload["act"])
        same = rest.except(*learned) == payload.except(*learned) && (payload["watched"].to_a - rest["watched"].to_a).empty?
        same ? rest : raise(ArgumentError, "it is what he approved, whole")
      end

      # The prompt, built from the payload alone: the kind's instructions, the payload's JSON verbatim, and before
      # them, for a retry, what the failed attempt left.
      def prompt_for(payload, kind:, retry_of:)
        in_turns = Doors::Attempt.in_turns(kind)
        prompt = in_turns.in?([ Doors::Folder, *LEARNED.keys ]) ? in_turns.prompt(payload, kind:) : kind
        also = kind == Doors::Folder::LOOK ? Doors::Folder.also(payload) : ""
        payload = in_turns&.handed(payload, kind:) || payload
        # The requests of a one-pager are many and small: on one line they take a third of the room.
        json = room(kind) == Harness::Restriction::DOOR_PROMPT_MAX ? JSON.generate(payload) : JSON.pretty_generate(payload)
        instructions = I18n.t("doors.agent_run.prompts.#{prompt}", payload: json, fields: I18n.t("doors.calendar.fields"), also:)
        retry_of ? "#{I18n.t("doors.agent_run.prompts.retry", attempt: retry_of.id, id: retry_of.file_id, reason: retry_of.message)}\n\n#{instructions}" : instructions
      end

      def run_the_agent(harness, prompt, room:, session:, tools:, with_connectors:, lock:, &starting)
        raise Harness::Refused.new(:prompt_invalid) if prompt.length > room
        Harness::Session.run(harness, prompt:, url: Harness.machine.base_url, session:, tools:, with_connectors:, lock:, &starting)
      rescue Harness::Refused => refused
        raise Brain::Error::Validation.new(Harness::Kinds.message_for(refused), field: "door")
      end
  end
end
