# Records a domain change as an Event, in the caller's transaction (the Fizzy pattern, ADR-0001). Presence, actor
# and quote come from Current, which authentication sets; a caller cannot pass them.
#
# A model declares the verbs Brain 2 treated specially:
# - `facts`: an agent must name the source (core.FACT_TYPES);
# - `owner_acts`: refused while nobody is present (core.NIGHT_FORBIDDEN, D-10).
module Eventable
  extend ActiveSupport::Concern

  # What the presence says when the caller does not (core.py `_normalize`): the owner declares, in the panel or in
  # the chat an agent relays; the system's own steps are `sistema`. An agent always states its provenance.
  DEFAULT_PROVENANCE = { "owner" => [ "declarado", "painel" ], "relay" => [ "declarado", "chat" ], "system" => [ "sistema", nil ] }.freeze

  included do
    # Spelled from the top: an extension's record type lives in Brain::Extensions, beside the events it hands out.
    has_many :events, as: :eventable, class_name: "::Event"

    class_attribute :fact_verbs, :owner_act_verbs, instance_accessor: false, default: [].freeze
  end

  class_methods do
    def facts(*verbs)
      self.fact_verbs = (fact_verbs + verbs.map(&:to_s)).freeze
    end

    def owner_acts(*verbs)
      self.owner_act_verbs = (owner_act_verbs + verbs.map(&:to_s)).freeze
    end
  end

  def track_event(verb, particulars: {}, prov: nil, source: nil, occurred_on: nil)
    action = "#{eventable_prefix}_#{verb}"
    default_prov, default_source = DEFAULT_PROVENANCE[provenance_voice]
    prov ||= default_prov
    source ||= default_source

    refuse_without_owner(verb, action)
    refuse_unsourced(verb, action, prov, source)

    events.create! action:, code: (code if respond_to?(:code)), particulars:, prov:, source:,
      occurred_on: occurred_on || Current.today,
      presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, quote: Current.quote
  end

  private
    def eventable_prefix
      self.class.name.demodulize.underscore
    end

    def provenance_voice
      Current.relaying? ? "relay" : Current.presence
    end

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

    def refuse(field, message)
      raise Brain::Error::Validation.new(message, field: field.to_s)
    end

    def agent_speaking?
      Current.presence.in?(%w[ agent unattended ])
    end
end
