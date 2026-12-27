module Brain
  module Extensions
    # The owner's calendar as an extension reaches it (J-01, spec/06 §3): only by its own door, run by the Core (Doors::Calendar), and
    # only with his yes to those very events. Nothing here opens a door or gives a yes.
    module Calendar
      # A run of the door, as far as it got: the payload's digest, whether the agent only looked, whether it answered and when, the
      # events it read back (`{ "id", "mark", "seal" }`, and of a marked one that is not in the payload its `"start"`, its `"end"` and its
      # `"title"` while it is the one in the mark), and the ids of those that are gone.
      Turn = Data.define(:digest, :look, :answered, :at, :events, :gone)
      # The last send: its state (Run#state), what it ended with, in words, and its page. One this computer cut (`cut?`) ended with none:
      # nobody knows what got there until the agent looks again.
      Sending = Data.define(:state, :words, :path) do
        def cut? = state == ::Run::INTERRUPTED
      end

      class << self
        # The events as the door hands them over. `create` and `delete` are `{ "title", "start", "end", "description" }`, each with its
        # `mark` in the description, and one to delete with its `"id"`. One of `create` that a
        # run said is there has its `"id"` too: it is written again only when the look finds it gone. One whose mark is among `unsure` has
        # `"unsure" => true`, and he reads that before his yes. `from` and `to` are the days looked at. It names the agent that would run it now.
        def payload(create:, delete:, from:, to:)
          { "kind" => ::Doors::Calendar::KIND, "agent" => ::Doors::AgentRun.agent&.slug, "calendar" => "primary", "timeZone" => ::Current.zone.tzinfo.identifier, "visibility" => "private",
            "from" => from.iso8601, "to" => to.iso8601, "create" => create, "delete" => delete }.compact
        end

        def mark(...) = ::Doors::Calendar.mark(...)
        def own?(...) = ::Doors::Calendar.own?(...)
        # Whether an event of a snapshot, as his agent's connector writes it, has something he put in it: guests, a place, a repetition…
        def touched?(fields) = ::Doors::Calendar.touched_raw?(fields)
        # The marks of the events an earlier send asked for, when nothing says whether they went in.
        def unsure(door) = ::Doors::Calendar::Sending.unsure(door)
        # Of these ids, those the door recorded as it wrote the event, whenever it was: these alone may be taken out.
        def recorded(door, ids) = ::Doors::Attempt.written_there(door, ids)
        def seal(...) = ::Doors::Calendar.seal(...)
        def digest(payload) = ::Approval.digest(payload)

        # The payload in words, a line for each event and what else is handed over, for a page of the extension's. The gate's are the
        # Core's own, written from the payload (ExtensionCommand).
        def lines(payload) = ::Doors::Calendar::Sheet.new(payload).lines

        # Why it could not leave now, in words, or nil. Said before he is asked for a yes.
        def trouble(door, payload)
          ::Doors::Calendar::Sending.refuse_unready(setting_of(door), payload)
          nil
        rescue ::Brain::Error => refused
          refused.message
        end

        # Whether a send is on its way: nothing that would change what was approved happens meanwhile.
        def at_work? = ::Run.at_work(::Doors::Calendar::Sending::RUN).present?

        # The last send of the door.
        def last(door)
          run = ::Run.where(kind: ::Doors::Calendar::Sending::RUN).where("json_extract(arguments, '$.door') = ?", door).order(:id).last
          step = run&.steps&.first
          Sending.new(state: run.state, words: step.message.presence, path: ::Rails.application.routes.url_helpers.run_path(run)) if run
        end

        # His yes to the payload and the run that takes it there, for the extension's own command (`exact_payload`): the voice is of
        # whoever called it, and an agent's `quote` is his literal words. `params` are that command's, which the Core asks again,
        # by its `plan`, whether what he approved still stands. That plan is also what he was shown, so nothing else goes out. An agent
        # that relays him names the `digest` of what it showed him, a param of the command: a yes to an older one is no yes to this.
        def send_out(door, payload:, params:)
          setting, command, caller = setting_of(door), ::Current.command, ::Brain::Extensions.command_caller
          ::Autonomy::Policy.authorize("door", action: command) if caller && !caller.fetch(:voice).in?(%w[ owner relay ])
          served = ::ExtensionCommand.served.find { it.name == command } if caller
          unless served && served.declaration.kind == "door" && served.plan(params)&.rests_on == payload.as_json
            raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: command.to_s)
          end

          if caller.fetch(:voice) == "relay" && params["digest"] != digest(payload)
            raise ::Brain::Error::Validation.new(::Doors::Calendar::Sending.words(:unseen), field: "digest")
          end

          run = ::Current.set(actor_kind: nil, actor_name: caller.fetch(:actor_name), quote: caller.fetch(:quote), caller_voice: nil, command: nil) do
            ::Doors::Calendar::Sending.start(setting, payload:, command:, params:, **provenance_of(caller))
          end
          run.id
        end

        # What the door's runs of these payloads found and did, the oldest first.
        def turns(door, digests)
          ::EgressEntry.door_runs.where(door:, payload_digest: digests).includes(:attempt).map do |run|
            report = run.attempt&.report.to_h
            Turn.new(digest: run.payload_digest, look: run.kind == ::Doors::Calendar::LOOK, answered: report.key?("events"), at: run.attempt&.created_at, events: report["events"].to_a, gone: report["gone"].to_a)
          end
        end

        private
          # The door's setting, for the extension that declares it alone.
          def setting_of(door)
            setting = ::DoorSetting.of([ door ]).first
            actor = ::Current.acting_extension
            raise Refused.new(:door_not_its_own, field: "door", extension: actor.to_s, door:) if setting.extension.nil? || (actor && setting.extension != actor)

            setting
          end

          def provenance_of(caller)
            caller.fetch(:voice) == "owner" ? {} : { prov: "declarado", source: "chat" }
          end
      end
    end
  end
end
