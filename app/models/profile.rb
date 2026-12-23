# The owner's curated "sobre você", with the name, role and e-mail (C-10). It stays curated: the owner edits it, in
# person or through an agent relaying his words, and an agent alone only proposes a change (`propose`), which waits on
# Perfil until the owner applies or discards it. One row; `current` is it, or a new one before the first save.
class Profile < ApplicationRecord
  include Eventable, Refusable

  FIELDS = %w[ name role email about ].freeze
  # The fields that are one line: every run of whitespace in them (U+0085, U+2028 and U+2029 included) is one space.
  LINES = %w[ name role email ].freeze

  # The owner's first edit writes the profile: no profile came before it to go back to, and a profile always has a name,
  # so it is irreversible; every later edit is `revised`, whose undo edits back.
  acts :created, as: :owner_act, irreversible: "the profile's first edit writes it, and a profile is never left without a name"
  acts :revised, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { revise(prov:, source:, **event.particulars["before"].symbolize_keys) }
  facts :proposed
  acts :proposed, as: :fact
  acts :proposal_applied, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { unapply(event, prov:, source:) }
  # An applied proposal, undone: the fields went back and the proposal waits again; its own undo applies it once more.
  acts :proposal_unapplied, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { apply_proposal(prov:, source:) }
  acts :proposal_discarded, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { restore_proposal(event.particulars["proposal"], prov:, source:) }
  acts :proposal_restored, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { discard_proposal(prov:, source:) }

  validates :name, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true

  def self.current
    order(:id).first || new
  end

  # The text as Brain keeps it: one line for the name, role and e-mail; the about text trimmed, its lines kept.
  def self.clean(field, value)
    text = value.to_s
    LINES.include?(field.to_s) ? text.squish : text.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")
  end

  # The owner's edit (Perfil › Editar): the fields given change, a blank one clears it (the name never clears). An edit
  # that changes nothing records nothing. Its inverse is the edit back to the `before` it records.
  def revise(prov: nil, source: nil, **changes)
    require_owner_gate(:revised, :owner_only)
    changes = cleaned(changes)

    transaction do
      before = state
      creating = new_record?
      assign_attributes(changes.transform_values(&:presence))
      refuse_to(creating ? :created : :revised, :name_blank, field: :name) if name.blank?

      if changed?
        save!

        if creating
          track_event :created, prov:, source:, particulars: changes_from(before)
        else
          track_event :revised, prov:, source:, particulars: changes_from(before)
        end
      end
    end

    self
  end

  # An agent's proposal (C-10): the fields it would change, with where it read them. It replaces one still waiting; a
  # proposal that changes nothing is refused, and so is one before the owner has written his profile.
  def propose(prov: nil, source: nil, **changes)
    changes = cleaned(changes).select { |field, value| value.presence != self[field].presence }
    refuse_to(:proposed, :no_profile) if new_record?
    refuse_to(:proposed, :nothing_proposed) if changes.empty?
    refuse_to(:proposed, :name_blank, field: :name) if changes.key?("name") && changes["name"].blank?
    refuse_over_owner(:proposed, :discarded_before) if Current.agent_voice? && discarded?(changes)

    transaction do
      event = track_event(:proposed, prov:, source:, particulars: { changes:, replaced: proposal }.compact)
      update!(proposal: { "changes" => changes, "prov" => event.prov, "source" => event.source, "by" => event.actor_name, "on" => event.occurred_on.iso8601 })
    end

    self
  end

  # The owner applies the proposal waiting: its fields change, and it no longer waits.
  def apply_proposal(prov: nil, source: nil)
    require_owner_gate(:proposal_applied, :owner_only)
    refuse_to(:proposal_applied, :no_proposal) unless proposal

    transaction do
      waiting = proposal
      before = state
      assign_attributes(cleaned(waiting["changes"]).transform_values(&:presence))
      self.proposal = nil
      refuse_to(:proposal_applied, :name_blank, field: :name) if name.blank?
      save!
      track_event :proposal_applied, prov:, source:, particulars: changes_from(before).merge(proposal: waiting)
    end

    self
  end

  # The owner discards the proposal waiting, and the profile stays as it is.
  def discard_proposal(prov: nil, source: nil)
    require_owner_gate(:proposal_discarded, :owner_only)
    refuse_to(:proposal_discarded, :no_proposal) unless proposal

    transaction do
      waiting = proposal
      update!(proposal: nil)
      track_event :proposal_discarded, prov:, source:, particulars: { proposal: waiting }
    end

    self
  end

  # The fields a proposal waiting would change, each with the value it has now and the one proposed.
  def proposed_changes
    proposal.to_h.fetch("changes", {}).to_h { |field, value| [ field, [ self[field], value ] ] }
  end

  # What the events record as its state.
  def state
    FIELDS.index_with { self[it] }
  end

  private
    # The owner discarded one of these values for its field, however it is written and whatever comes with it now, and brought
    # it back no more: another value may still be put to him (D-11).
    def discarded?(changes)
      words = owner_events("profile_proposal_discarded", "profile_proposal_restored").reverse

      changes.any? do |field, value|
        words.find { Folding.same_words?(it.particulars.dig("proposal", "changes", field).to_s, value.to_s) && it.particulars.dig("proposal", "changes").key?(field) }
          &.action == "profile_proposal_discarded"
      end
    end

    def cleaned(changes)
      changes = changes.to_h.stringify_keys
      changes.assert_valid_keys(*FIELDS)
      changes.to_h { |field, value| [ field, self.class.clean(field, value) ] }
    end

    def changes_from(before)
      after = state
      changed = FIELDS.reject { before[it] == after[it] }
      { before: before.slice(*changed), after: after.slice(*changed) }
    end

    # An applied proposal, undone: the fields go back and the proposal waits again.
    def unapply(event, prov: nil, source: nil)
      require_owner_gate(:proposal_unapplied, :owner_only)

      transaction do
        before = state
        update!(event.particulars["before"].merge("proposal" => event.particulars["proposal"]))
        track_event :proposal_unapplied, prov:, source:, particulars: changes_from(before).merge(proposal: event.particulars["proposal"])
      end
    end

    # A discarded proposal, undone: it waits again.
    def restore_proposal(waiting, prov: nil, source: nil)
      require_owner_gate(:proposal_restored, :owner_only)

      transaction do
        update!(proposal: waiting)
        track_event :proposal_restored, prov:, source:, particulars: { proposal: waiting }
      end
    end
end
