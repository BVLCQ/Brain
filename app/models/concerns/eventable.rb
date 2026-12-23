# Records a domain change as an Event, in the caller's transaction (the Fizzy pattern, ADR-0001). Presence, actor
# and quote come from Current, which authentication sets; a caller cannot pass them.
#
# A model declares the verbs Brain 2 treated specially:
# - `facts`: an agent must name the source (core.FACT_TYPES);
# - `owner_acts`: refused while nobody is present (core.NIGHT_FORBIDDEN, D-10).
#
# And, with `acts`, each verb's class and undo (ADR-0003, the undo registry):
#
#   acts :closed, as: :autonomous, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
#   acts :revoked, as: :owner_act, irreversible: "a revoked token stays revoked"
#
# The class is one of Autonomy::Policy::KINDS, and the policy reads it on every event of the verb. An autonomous
# change, an owner act or a door names its inverse, or why it has none; a fact may name its inverse. Event#undo runs
# the inverse on the record (on its class, when the record is gone) with the event and the undoer's provenance.
#
# An owner act may also declare `decided: true`: an agent alone may then do it with a decider's yes attached (G-08,
# P5-08), as a duplicate's merge does, and the event keeps the verdict. A verb that does not declare it takes none.
module Eventable
  extend ActiveSupport::Concern

  # What the presence says when the caller does not (core.py `_normalize`): the owner declares, in the panel or in
  # the chat an agent relays; the system's own steps are `sistema`. An agent always states its provenance.
  DEFAULT_PROVENANCE = { "owner" => [ "declarado", "painel" ], "relay" => [ "declarado", "chat" ], "system" => [ "sistema", nil ] }.freeze

  # A verb's class, and its undo: the inverse, or why there is none.
  Act = Data.define(:kind, :undo, :irreversible, :decided)

  included do
    # Spelled from the top: an extension's record type lives in Brain::Extensions, beside the events it hands out.
    has_many :events, as: :eventable, class_name: "::Event"

    class_attribute :fact_verbs, :owner_act_verbs, instance_accessor: false, default: [].freeze
    class_attribute :declared_acts, instance_accessor: false, default: {}.freeze

    # Whether its events keep the owner's words an agent relayed (`quote`). A record whose text must not outlive it
    # (an /ask conversation, P-14) keeps none: the relay still decides the voice, and its events say only `via`.
    class_attribute :keeps_quotes, instance_accessor: false, default: true
  end

  class_methods do
    def facts(*verbs)
      self.fact_verbs = (fact_verbs + verbs.map(&:to_s)).freeze
    end

    def owner_acts(*verbs)
      self.owner_act_verbs = (owner_act_verbs + verbs.map(&:to_s)).freeze
    end

    def acts(*verbs, as:, undo: nil, irreversible: nil, decided: false)
      kind = as.to_s
      unless Autonomy::Policy::KINDS.include?(kind) && (undo.nil? || undo.lambda?) && (undo.nil? || irreversible.blank?) &&
          (kind == "fact" || undo || irreversible.present?)
        raise ArgumentError, "#{name}: #{verbs.join(", ")} (#{kind}) declares its inverse or why it is irreversible (ADR-0003)"
      end
      raise ArgumentError, "#{name}: only an undoable owner act is decided by the decider (G-08)" if decided && !(kind == "owner_act" && undo)

      owner_acts(*verbs) if kind == "owner_act"
      self.declared_acts = declared_acts.merge(verbs.to_h { [ it.to_s, Act.new(kind:, undo:, irreversible: irreversible.presence, decided:) ] }).freeze
    end

    # The declaration of an event's action (`task_closed`), or nil when the verb was not declared.
    def act_of(action)
      declared_acts[action.to_s.delete_prefix("#{event_prefix}_")]
    end

    def event_prefix
      name.demodulize.underscore
    end
  end

  # `evidence` is the hard signal an autonomous change rests on (an Evidence, D-01); the event keeps its id. `verdict`
  # is the decider's (a MemoryProvider::Verdict) for a verb declared `decided`; the event keeps it.
  def track_event(verb, particulars: {}, prov: nil, source: nil, occurred_on: nil, evidence: nil, verdict: nil)
    action = "#{self.class.event_prefix}_#{verb}"
    default_prov, default_source = DEFAULT_PROVENANCE[Current.voice]
    prov ||= default_prov
    source ||= default_source

    Brain::Extensions.authorize_write(self.class)
    refuse_without_owner(verb, action)
    refuse_unsourced(verb, action, prov, source)
    authorize(verb, action, evidence, verdict)

    # A relayed act records how the owner's words came in (ADR-0003's `approved_via`, D-06): the CLI or MCP.
    particulars = particulars.merge(via: Current.via) if Current.voice == "relay" && Current.via
    particulars = particulars.merge(evidence_id: evidence.id) if evidence
    # The verdict's word rides the event; its tokens do not (P5-09b): they are the usage record's, and events
    # are immutable and go into every backup.
    particulars = particulars.merge(verdict: verdict.to_h.except(:input_tokens, :output_tokens)) if verdict
    events.create! action:, code: (code if respond_to?(:code)), particulars:, prov:, source:,
      occurred_on: occurred_on || Current.today, undoes_event: Current.undoing,
      presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, quote: (Current.quote if self.class.keeps_quotes)
  end

  # What the owner did to this record, the oldest first: in person or through an agent with his words (Event#by_owner?),
  # of these actions, or of any. The one place a rule asks what his word on a record was (his ruling of 2026-12-22, #69).
  def owner_events(*actions, since: 0)
    scope = events.where(id: since.succ..)
    scope = scope.where(action: actions) if actions.any?
    scope.order(:id).select(&:by_owner?)
  end

  private
    def refuse_without_owner(verb, action)
      if Current.presence == "unattended" && (Current.actor_kind == "owner" || self.class.owner_act_verbs.include?(verb.to_s))
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action:)
      end
    end

    def refuse_unsourced(verb, action, prov, source)
      if prov && Event::PROVENANCES.exclude?(prov)
        refuse :prov, I18n.t("events.refusals.prov_invalid", action:, value: prov)
      elsif agent_speaking? && prov.blank?
        refuse :prov, I18n.t("events.refusals.prov_required", action:)
      elsif agent_speaking? && source.blank? && self.class.fact_verbs.include?(verb.to_s)
        refuse :source, I18n.t("events.refusals.source_required", action:)
      end
    end

    # ADR-0003: the verb's class × who speaks × the evidence. A verb no model declared answers to the checks above only.
    def authorize(verb, action, evidence, verdict)
      raise ArgumentError, "#{action}: the evidence is an Evidence, not a #{evidence.class}" unless evidence.nil? || evidence.is_a?(Evidence)
      act = self.class.declared_acts[verb.to_s]
      refuse_undecided(action, act, verdict) if verdict

      if act
        Autonomy::Policy.authorize(act.kind, action:, evidence: evidence&.kind, verdict: verdict&.yes? == true)
      end
    end

    def refuse_undecided(action, act, verdict)
      raise ArgumentError, "#{action}: the verdict is a Verdict, not a #{verdict.class}" unless verdict.is_a?(Brain::Extensions::MemoryProvider::Verdict)
      raise ArgumentError, "#{action}: only a verb that declares it takes a decider's verdict" unless act&.decided
    end

    def refuse(field, message)
      raise Brain::Error::Validation.new(message, field: field.to_s)
    end

    # An agent, an unattended run or an extension: each states its provenance (an extension has no default, P1-17).
    def agent_speaking?
      Current.presence.in?(%w[ agent unattended ]) || Current.acting_extension.present?
    end
end
