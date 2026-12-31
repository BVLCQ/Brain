# What an agent may bring in the owner's name (Autonomy::Limits, D-14): what he changed of how each switch starts, and the yeses that one
# refused. Only he changes one, in his session at the computer: no agent, relaying him or not, no phone and no round of Auto-sync.
module Preference::AgentLimits
  extend ActiveSupport::Concern

  # Where `export_defaults` has them: { switch => on }, only those he has another way than they start.
  KEY = "agent_limits"
  # What is kept of the words an agent said were his: enough to know them by, and no text of its own choosing.
  WORDS_MAX = 200
  # The most refusals kept in a day, and the same one again is none.
  REFUSED_MAX = 100

  # Preference::AgentLimits.valid?
  def self.valid?(choices)
    choices.nil? || choices.is_a?(Hash) && choices.all? { |key, on| key.is_a?(String) && on.in?([ true, false ]) }
  end

  # The choices in a bag of settings; what nobody can read lets nothing by.
  def self.read(bag)
    choices = bag[KEY] if bag.is_a?(Hash)
    valid?(choices) ? choices.to_h : Autonomy::Limits.closed
  end

  included do
    acts :agent_limits_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { change_agent_limits(event.particulars.fetch("before"), name: event.particulars["name"], prov:, source:) }
    # Nothing of his: it stands alone, so it never keeps him from undoing what he changed before it.
    acts :agent_yes_refused, as: :fact, apart: true
  end

  def agent_limits = Preference::AgentLimits.read(export_defaults)

  # Turns these switches on or off ({ key => on }); `name` is what he pressed, one switch or a subject, as the activity says it. A
  # change that changes nothing records nothing; the activity says which way it went (activities.variants,
  # preference_agent_limits_changed by `on`) where all went the same way, or that they went back to how they start (`start`).
  def change_agent_limits(changes, name:, prov: nil, source: nil)
    refuse_unless_in_person(:agent_limits_changed, :agent_limits_in_person)
    write_agent_limits(changes, name:, prov:, source:)
  end

  # Puts these back the way each starts, which is one act, however many they are ("Voltar", "Voltar ao começo"). One kept for a switch that
  # is not here now, of an extension that is off or gone, goes too: else it would come back on with the extension.
  def reset_agent_limits(keys, name:, prov: nil, source: nil)
    refuse_unless_in_person(:agent_limits_changed, :agent_limits_in_person)
    write_agent_limits(starts(keys), name:, prov:, source:, start: true)
  end

  # As a restore is to leave them, all of them: the system's own step (Backup::Restore::Closing), nobody else's.
  def keep_agent_limits(choices, source:)
    refuse_unless_in_person(:agent_limits_changed, :agent_limits_in_person) unless Current.voice == "system"
    write_agent_limits(starts(agent_limits.keys).merge(choices), name: I18n.t("agent_limits.all"), prov: nil, source:)
  end

  # Keeps a yes that was refused, as the agent's own doing and never as the owner's word. The words are the agent's: on one line, with nothing
  # hidden in them, and cut.
  def keep_refused_yes(limit:, command:, words:, code: nil)
    said = AgentText::Cleaning.line(words).truncate(WORDS_MAX, omission: "…")
    code = code.to_s[/\A[\w.-]{1,60}\z/]
    particulars = { limit: limit&.key, name: limit&.name || I18n.t("agent_limits.his_alone"), command:, code:, said: }.compact

    transaction do
      today = Event.where(action: "preference_agent_yes_refused", created_at: Current.time.all_day)
      next if today.count >= REFUSED_MAX || today.where(actor_name: Current.actor_name).any? { it.particulars == particulars.stringify_keys }

      save! if new_record?
      Current.set(quote: nil) { track_event :agent_yes_refused, prov: "sistema", source: command, particulars: }
    end
  end

  private
    def write_agent_limits(changes, name:, prov:, source:, start: nil)
      transaction do
        # Two presses at once each change their own switch.
        reload if persisted?
        now = starts(changes.keys).merge(agent_limits.slice(*changes.keys))
        after = changes.reject { |key, on| now[key] == on }

        if after.any?
          kept = agent_limits.merge(after).reject { |key, on| starts([ key ])[key] == on }
          save! if new_record?
          update!(export_defaults: export_defaults.except(KEY).merge({ KEY => kept }.compact_blank))
          on = after.values.first if after.values.uniq.size == 1
          track_event :agent_limits_changed, prov:, source:, particulars: { name:, start:, on:, before: now.slice(*after.keys), after: }.compact
        end
      end
    end

    # How these start. One that is there no more starts off.
    def starts(keys) = keys.index_with { |key| Autonomy::Limits::SWITCHES.any? { it.key == key && it.starts_on? } }
end
