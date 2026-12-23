# Someone in the owner's work, known by a slug (`marina-demo`). Exactly one person is the owner, for good: the flag
# is set when the owner's record is created and never moves (spec/02 §4).
class Person < ApplicationRecord
  include Eventable, Refusable, Resolvable
  include Mergeable, Revisable

  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  SLUG_LIMIT = 48
  # The slug of a page of its own under /pessoas: no person has it.
  RESERVED_SLUGS = %w[ nova ].freeze

  facts :added
  brain2_words({ v2_person_updated: :revised, v2_person_added: "what someone was added with is no decision on each field (ADR-0003)",
    v2_person_merged: "it keeps the two names alone, on the one who went: what it filled is not known" },
    fields: { name: "name", role: "role", relation: "relation", email: "email", aliases: "aliases" })
  acts :added, as: :fact, irreversible: "a person's slug is the code others keep; a duplicate merges into another, the owner's act"

  belongs_to :merged_into, class_name: "Person", optional: true
  has_many :aliases, class_name: "PersonAlias", dependent: :destroy

  include Searchable
  after_update -> { Search::NamesJob.perform_later(id) }, if: :saved_change_to_name?

  attr_readonly :owner

  normalizes :email, with: -> { it.strip }

  validates :slug, presence: true, uniqueness: true, length: { maximum: 48 }, format: { with: SLUG, allow_blank: true }
  validates :slug, exclusion: { in: [ OWNER_WORD ] }, unless: :owner?
  validates :name, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :owner, uniqueness: true, if: :owner?

  before_destroy :keep_the_owner

  def self.owner
    find_by!(owner: true)
  end

  # Brain 2's `person add` (and the form's "nova pessoa"): the slug is the name without accents or spaces unless one is
  # given. A name someone already answers to is refused with who has it, never given a number and never merged
  # silently; a true homonym is added by giving them a slug of their own, which says the caller knows it is someone else.
  # A slug someone has is always refused. The event is recorded in the same transaction.
  def self.add(name:, slug: nil, aliases: [], role: nil, relation: nil, email: nil, prov: nil, source: nil, occurred_on: nil)
    name = name.to_s.squish
    own_slug = slug.present?
    slug = own_slug ? slug.to_s.strip : slug_from(name)
    raise refusal(:added, :name_blank, field: :name) if name.blank?
    raise refusal(:added, :slug_invalid, field: :slug, slug:) unless slug.match?(SLUG) && slug.length <= SLUG_LIMIT && slug != OWNER_WORD && RESERVED_SLUGS.exclude?(slug)
    if !own_slug && (same = candidates_for(name).find { |person| person.names.any? { Folding.fold(it) == Folding.fold(name) } })
      raise refusal(:added, :name_taken, field: :name, name:, slug: same.slug)
    end
    raise refusal(:added, :name_too_long, field: :name, limit: NAME_LIMIT) if name.length > NAME_LIMIT
    raise refusal(:added, :slug_taken, field: :slug, slug:) if exists?(slug:)
    aliases = clean_aliases(:added, aliases, names: [ name, slug, email ].compact_blank)

    transaction do
      person = create!(slug:, name:, role: role.presence&.squish, relation: relation.presence&.squish, email: email.to_s)
      aliases.each { person.aliases.create!(name: it) }
      person.track_event :added, prov:, source:, occurred_on:, particulars: { after: person.state }
      person
    end
  end

  # The name without accents, spaces or punctuation, as a slug ("Ana Lúcia" is `ana-lucia`).
  def self.slug_from(name)
    Folding.fold(name).gsub(/[^a-z0-9]+/, "-").delete_prefix("-").first(SLUG_LIMIT).delete_suffix("-")
  end

  # What the events record: who they are, and the names they answer to.
  def state
    { slug:, name:, role:, relation:, email: email.presence, aliases: aliases.map(&:name) }.compact_blank
  end

  def to_param
    slug
  end

  # Every name the person answers to (state.Person.names): the name, the slug, the aliases and the e-mail.
  def names
    [ name, slug, *aliases.map(&:name), email ].compact_blank
  end

  # What search finds them by (Brain 2's index.py): the slug as their code, the name, and the aliases, role, relation
  # and e-mail.
  def search_document
    { code: slug, title: name, content: [ *aliases.map(&:name), role, relation, email ].compact_blank.join("\n") }
  end

  # The person a merged one now lives in.
  def survivor
    merged_into&.survivor || self
  end

  private
    def keep_the_owner
      if owner?
        errors.add(:base, :owner_kept)
        throw :abort
      end
    end
end
