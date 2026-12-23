# The people a task involves besides its owner, given by any name they answer to.
module Task::Involving
  extend ActiveSupport::Concern

  included do
    acts :involved, as: :fact, opposite: :uninvolved, about: "person", undo: ->(event, **provenance) { uninvolve(event.particulars["person"], **provenance) }
    acts :uninvolved, as: :fact, opposite: :involved, about: "person", undo: ->(event, **provenance) { involve(event.particulars["person"], **provenance) }

    has_many :involvements, dependent: :destroy
    has_many :people, through: :involvements
  end

  def involve(person, prov: nil, source: nil, occurred_on: nil)
    person = Person.resolve(person)

    transaction do
      involvements.create!(person:)
      track_event :involved, particulars: { person: person.slug }, prov:, source:, occurred_on:
    end
  end

  def uninvolve(person, prov: nil, source: nil, occurred_on: nil)
    person = Person.resolve(person)
    involvement = involvements.find_by(person:) || refuse_to(:uninvolved, :not_involved, person: person.slug)

    transaction do
      involvement.destroy!
      track_event :uninvolved, particulars: { person: person.slug }, prov:, source:, occurred_on:
    end
  end
end
