# Notes on a task, signed by the kind of actor who wrote them. Removing a note records what it said.
module Task::Notable
  extend ActiveSupport::Concern

  included do
    acts :noted, as: :fact, opposite: :note_removed, about: "note", undo: ->(event, **provenance) { remove_note(notes.where(body: event.particulars["note"]).order(id: :desc).first!, **provenance) }
    acts :note_removed, as: :fact, opposite: :noted, about: "note", undo: ->(event, **provenance) { add_note(event.particulars["note"], **provenance) }

    has_many :notes, class_name: "TaskNote", dependent: :destroy
  end

  def add_note(body, prov: nil, source: nil, occurred_on: nil)
    transaction do
      notes.create!(body:, author: Current.actor_kind).tap do
        track_event :noted, particulars: { note: body }, prov:, source:, occurred_on:
      end
    end
  end

  def remove_note(note, prov: nil, source: nil, occurred_on: nil)
    note = notes.find(note.id)

    transaction do
      note.destroy!
      track_event :note_removed, particulars: { note: note.body }, prov:, source:, occurred_on:
    end
  end
end
