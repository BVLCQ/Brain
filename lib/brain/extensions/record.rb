module Brain
  module Extensions
    # The base of an extension's record type (spec/11 §3). It inherits the Core's rules: a code from the prefix its
    # extension registered, never reused (C-04); every change recorded as an event, with presence and provenance from
    # Current (ADR-0001); refusals worded from the extension's own locale scope (`opportunities.refusals`), and the
    # owner's gate for its owner acts (ADR-0003 class 3).
    class Record < ApplicationRecord
      self.abstract_class = true

      include Codeable, Eventable, Refusable

      # An extension acting for itself writes these rows only inside a command of the record type's own extension (R5),
      # events or not.
      before_save { Brain::Extensions.authorize_write(self.class) }
      before_destroy { Brain::Extensions.authorize_write(self.class) }

      class << self
        # The registry is the one place a record type's prefix is declared (R13).
        def code_prefix
          Brain::Extensions.registry.record_type_of(name)&.attributes&.fetch(:prefix)
        end

        # The extension's own locale scope: `opportunities.refusals` for Opportunities::Opportunity (R10).
        def refusal_scope
          "#{module_parent_name.underscore}.refusals"
        end

        # Who speaks comes from Current, which authentication sets, never from an argument (D-10, F-04): an agent or an
        # unattended run speaking for itself. Inside its own served command the record's checks see the caller's voice, as
        # its events do (Brain::Extensions.speaking_for), so a relay's retirement passes the gate the handler's command
        # declared (P3-11a).
        def agent_voice?
          Brain::Extensions.speaking_for(self) { ::Current.agent_voice? }
        end

        def owner_voice?
          Brain::Extensions.speaking_for(self) { ::Current.owner_voice? }
        end

        # The owner's gate of an owner act (Refusable), asked with the caller's voice inside the record's own command.
        def require_owner_gate(verb, key, code: nil)
          Brain::Extensions.speaking_for(self) { super }
        end

        # What the owner decided, asked with the same voice (Refusable).
        def refuse_over_owner(...)
          Brain::Extensions.speaking_for(self) { super }
        end

        # An event Brain 2 recorded of such a record (`v2_…`), as the events Brain would have recorded, each `[action, particulars]`, for whoever reads the record's history
        # (Brain::Extensions.histories). None, for a type that does not say.
        def retell(_event) = []

        # Whether the owner accepted, after that event, the proposal that says this and nothing else (D-11).
        def owner_agreed?(sentence, since:)
          ::Proposal.agreement(sentence)&.id.to_i > since
        end
      end

      # The command's caller speaks for the command's own records (Brain::Extensions.speaking_for); the Core's are the extension's.
      def track_event(verb, **options)
        Brain::Extensions.speaking_for(self.class) { super(verb, **options) }
      end

      delegate :agent_voice?, :owner_voice?, to: :class
    end
  end
end
