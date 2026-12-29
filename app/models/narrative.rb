# The agent's texts (Brain 2's derived notes in FRESH/notes): the daily brief, the week and the recap. The body is
# minimal Markdown written by an agent, so it is untrusted (E-22): stored exactly as written, and escaped by the view
# that shows it. Writing one is not a fact: an agent states its provenance, and needs no source. A newer text of a
# kind replaces the older one where it is read; the history keeps both. The brief is the Core's; the week and the recap
# are on the reports of their days (`reports`, K-03), so one is written only while an extension that is on shows it. What
# was written stays, whatever becomes of the extension.
class Narrative < ApplicationRecord
  include Eventable

  KINDS = %w[ brief week recap ].freeze

  acts :written, as: :fact

  validates :kind, inclusion: { in: KINDS }
  validates :body, :written_on, presence: true

  class << self
    def write(kind:, body:, prov: nil, source: nil, occurred_on: nil)
      refuse_unshown(kind)

      transaction do
        narrative = create!(kind:, body:, written_on: occurred_on || Current.today)
        narrative.track_event :written, prov:, source:, occurred_on:,
          particulars: { kind:, written_on: narrative.written_on.iso8601 }
        narrative
      end
    end

    # The newest of a kind. Of those dated `on` some days it is the last written, whichever of the days it is dated: a correction may well be
    # dated the first of them.
    def latest(kind, on: nil)
      if on
        where(kind:, written_on: on).order(id: :desc).first
      else
        where(kind:).order(written_on: :desc, id: :desc).first
      end
    end

    private
      def refuse_unshown(kind)
        return if kind == "brief" || KINDS.exclude?(kind) || Extension::Snapshot.texts.include?(kind)

        raise Brain::Error::Validation.new(I18n.t("narratives.refusals.unshown", action: "narrative_written", kind: I18n.t(kind, scope: "narratives.kinds")), field: "kind")
      end
  end
end
