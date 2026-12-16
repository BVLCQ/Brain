# Undo (E-11, D-07; ADR-0001 §5): an event is undone by the inverse its model declared (Eventable.acts). The inverse
# records its own events, each pointing back with `undoes_event_id`, so "undone" is derived and never stored. It
# answers to the autonomy policy like any change, for whoever undoes: the owner undoes an agent's close with one click
# (D-03), and an agent alone cannot reopen what it closed.
module Event::Undoable
  extend ActiveSupport::Concern

  included do
    has_many :undone_by, class_name: "Event", foreign_key: :undoes_event_id, inverse_of: :undoes_event
  end

  # Runs the inverse on the record as it stands now (on its class, when the record is gone or the event names none, as a
  # Saúde fix's does), with this event and the undoer's provenance, and returns the events it recorded.
  def undo(reason: nil, **provenance)
    act = eventable_type&.safe_constantize.try(:act_of, action)
    refuse_undo(act)

    @undo_reason = reason
    transaction do
      Current.set(undoing: self) { ((reload_eventable if eventable_id) || eventable_type.constantize).instance_exec(self, **provenance, &act.undo) }
    end
    undone_by.order(:id).to_a
  end

  # The reason an inverse that asks for one (reopen, drop, reinstate…) records.
  def undo_reason
    @undo_reason.presence || I18n.t("events.undo.reason", action:)
  end

  def undone?
    undone_by.exists?
  end

  private
    def refuse_undo(act)
      if act&.irreversible
        refuse_undo_with :irreversible, why: act.irreversible
      elsif act&.undo.nil?
        refuse_undo_with :not_undoable
      elsif undone?
        refuse_undo_with :already_undone
      end
    end

    def refuse_undo_with(key, **interpolations)
      raise Brain::Error::Validation, I18n.t(key, scope: "events.undo.refusals", action:, **interpolations)
    end
end
