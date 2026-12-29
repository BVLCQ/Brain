module Brain
  module Extensions
    # What the doors an extension reaches have in common (Calendar, Drive): only the extension that declares a door reaches it, and
    # nothing goes out but what its own command showed the owner and he said yes to. Each says what its live job is (`sending`).
    module OwnDoor
      def digest(payload) = ::Approval.digest(payload)

      # Why it could not leave now, in words, or nil. Said before he is asked for a yes.
      def trouble(door, payload)
        sending.refuse_unready(setting_of(door), payload)
        nil
      rescue ::Brain::Error => refused
        refused.message
      end

      # His yes to the payload and the run that carries it out, for the extension's own command (`exact_payload`): the voice is of
      # whoever called it, and an agent's `quote` is his literal words. `params` are that command's, which the Core asks again,
      # by its `plan`, whether what he approved still stands. That plan is also what he was shown, so nothing else goes out. An agent
      # that relays him names the `digest` of what it showed him, a param of the command: a yes to an older one is no yes to this. With no gate (`free?`), his own press names it too.
      def send_out(door, payload:, params:)
        setting, command = setting_of(door), ::Current.command
        caller = refuse_unshown(setting, payload, params)
        refuse_unseen(caller, payload, params)

        as_the_caller(caller) { sending.start(setting, payload:, command:, params:, **provenance_of(caller)) }.id
      end

      private
        # Whether this goes with no yes to it apart, as a ruling lets it (Renames): none of the others does.
        def free?(_payload) = false

        def refuse_unseen(caller, payload, params)
          return if params["digest"] == digest(payload)

          if caller.fetch(:voice) == "relay"
            raise ::Brain::Error::Validation.new(sending.words(:unseen), field: "digest", **unseen(payload))
          elsif free?(payload)
            raise ::Brain::Error::Validation.new(sending.words(:stale), field: "digest")
          end
        end

        # What the refusal of an unseen payload carries, for a door whose reads do not show it (OnePagers).
        def unseen(_payload) = {}

        # What may make a record's folder, or its one-pager, a second one: this Brain came back from a copy, or from Brain 2, after it last knew of any, so it
        # may not know one that is there. A record made here since has none that it does not know.
        def came_back(code, known_at)
          since = known_at || born_at(code)
          { "restored" => ::Backup::Restore.came_back_from(since:), "imported" => ::Brain2::Import.came_since(since) }
        end

        def born_at(code) = ::Brain::Extensions.registry.record_type_with_prefix(::Codes.split(code).first)&.attributes&.fetch(:model)&.constantize&.find_by(code:)&.created_at

        # Whoever called the extension's own command running now, once it is a door's and what goes is what its plan shows him.
        def refuse_unshown(setting, payload, params)
          command, caller = ::Current.command, ::Brain::Extensions.command_caller
          ::Autonomy::Policy.authorize("door", action: command) if caller && !caller.fetch(:voice).in?(%w[ owner relay ])
          served = ::ExtensionCommand.served.find { it.name == command } if caller
          unless served && served.declaration.kind == "door" && served.plan(params)&.rests_on == payload.as_json
            raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: command.to_s)
          end
          raise Refused.new(:door_gate, field: "gate", extension: setting.extension, command:) if served.declaration.gate == "none" && !free?(payload)

          caller
        end

        # The door's setting, for the extension that declares it alone.
        def setting_of(door)
          setting = ::DoorSetting.of([ door ]).first
          actor = ::Current.acting_extension
          raise Refused.new(:door_not_its_own, field: "door", extension: actor.to_s, door:) if setting.extension.nil? || (actor && setting.extension != actor)

          setting
        end

        # What he says about the door that sends nothing by it, for the extension's own command: the block gets the setting, and the provenance of whoever called it.
        def as_told(door)
          setting, caller = setting_of(door), ::Brain::Extensions.command_caller
          raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: ::Current.command.to_s) unless caller

          as_the_caller(caller) { yield setting, provenance_of(caller) }
        end

        def as_the_caller(caller, &)
          ::Current.set(actor_kind: nil, actor_name: caller.fetch(:actor_name), quote: caller.fetch(:quote), caller_voice: nil, command: nil, &)
        end

        def provenance_of(caller)
          caller.fetch(:voice) == "owner" ? {} : { prov: "declarado", source: "chat" }
        end
    end
  end
end
