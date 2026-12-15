# The agent's texts (Brain 2's derived notes in FRESH/notes): the daily brief, the week and the recap. The body is
# minimal Markdown written by an agent, so it is untrusted (E-22): stored exactly as written, and escaped by the view
# that shows it. Writing one is not a fact: an agent states its provenance, and needs no source. A newer text of a
# kind replaces the older one where it is read; the history keeps both. The `week` and `recap` kinds move to the
# `reports` extension when it lands (spec/02 §7, P7-02).
class Narrative < ApplicationRecord
  include Eventable

  KINDS = %w[ brief week recap ].freeze

  acts :written, as: :fact

  validates :kind, inclusion: { in: KINDS }
  validates :body, :written_on, presence: true

  class << self
    def write(kind:, body:, prov: nil, source: nil, occurred_on: nil)
      transaction do
        narrative = create!(kind:, body:, written_on: occurred_on || Current.today)
        narrative.track_event :written, prov:, source:, occurred_on:,
          particulars: { kind:, written_on: narrative.written_on.iso8601 }
        narrative
      end
    end

    def latest(kind)
      where(kind:).order(written_on: :desc, id: :desc).first
    end
  end
end
