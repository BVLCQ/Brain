# What an undo that takes the owner's voice must hold, whoever asks (#55): an agent alone and an unattended run are refused
# with nothing written, and the owner, in person or relayed, undoes and redoes it.
module UndoVoice
  REFUSED = { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.freeze

  # The record's last event, undone and undone again (the redo) by the owner and by his relay, the refusals before each.
  def assert_owner_undoes_alone(record)
    %i[ owner relay ].each do |who|
      before = undo_row(record)

      2.times do |turn|
        assert_refuses_undo record, last_event_of(record), owner_only_words(last_event_of(record))
        acting_as(who) { last_event_of(record).undo }
        assert_equal turn.odd?, undo_row(record) == before, "#{who}: #{turn.zero? ? "the undo changed nothing" : "the redo is not what it was"}"
      end
    end
  end

  def assert_refuses_undo(record, event, message = nil)
    REFUSED.each do |who, refusal|
      before = [ undo_row(record), Event.count, event.reload.undo_state ]
      assert_equal :undoable, before.last

      error = assert_raises(refusal, who.to_s) { acting_as(who) { event.undo(**provenance_of(who)) } }

      assert_equal before, [ undo_row(record), Event.count, event.reload.undo_state ], "#{who} was refused, and something was written"
      assert_equal message, error.message if message && who == :agent
      assert_no_match(/_|translation missing/i, error.message.split(": ", 2).last, "the words after the action name no key")
    end
  end

  # What Event.keep_what_the_owner_did answers for one event of his.
  def owner_only_words(event)
    "#{event.action}: o que o dono fez só ele desfaz, e nada foi desfeito: #{event.code} (evento #{event.id}). Para mudar isso, " \
      "proponha a ele (proposals.propose), pergunte (questions.ask), ou repasse a fala literal dele (quote)"
  end

  private
    def undo_row(record)
      record.class.find_by(id: record.id)&.attributes&.except("updated_at")
    end

    def last_event_of(record)
      Event.where(eventable_type: record.class.polymorphic_name, eventable_id: record.id).order(:id).last
    end
end
