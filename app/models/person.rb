# Someone in the owner's work, known by a slug (`marina-demo`). Exactly one person is the owner, for good: the flag
# is set when the owner's record is created and never moves (spec/02 §4).
class Person < ApplicationRecord
  include Eventable, Refusable, Resolvable
  include Mergeable, Revisable

  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  SLUG_LIMIT = 48
  # The slug of a page of its own under /pessoas: no person has it.
  RESERVED_SLUGS = %w[ nova ].freeze
  # The owner's slug when his name makes none of its own (no Latin letters in it).
  OWNER_SLUG = "voce"

  facts :added
  brain2_words({ v2_person_updated: :revised, v2_person_added: "what someone was added with is no decision on each field (ADR-0003)",
    v2_person_merged: "it keeps the two names alone, on the one who went: what it filled is not known" },
    fields: { name: "name", role: "role", relation: "relation", email: "email", aliases: "aliases" })
  acts :added, as: :fact, irreversible: "a person's slug is the code others keep; a duplicate merges into another, the owner's act"
  # The owner's own record, and how he is called: his first run writes it once (`introduce`), and later he only renames it.
  acts :introduced, as: :owner_act, irreversible: "a Brain that knows its owner is never left without him"
  acts :renamed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { be_called(event.particulars["before"]["name"], prov:, source:) }

  belongs_to :merged_into, class_name: "Person", optional: true
  has_many :aliases, class_name: "PersonAlias", dependent: :destroy

  include Searchable
  self.search_reads = %i[ aliases ]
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

  # The owner says who he is, in the setup's Você e sua rotina: his record is created once, by him in person and nobody
  # else, with his full name as an alias. Once he has a record, the same words only change how he is called, so a second
  # tab never makes a second owner: that is asked inside the transaction, which SQLite gives to one writer at a time, and
  # past the query cache, since the shell asked the same before the action ran.
  def self.introduce(called:, full_name:)
    raise Brain::Error::ForbiddenPresence, I18n.t("people.refusals.introduced_in_person", action: "person_introduced") unless Current.voice == "owner"

    transaction do
      if (owner = uncached { find_by(owner: true) })
        owner.be_called(called)
      else
        called = clean_owner_name(:introduced, called)
        owner = create!(slug: owner_slug(called), name: called, owner: true)
        aliases = [ full_name ].reject { Folding.fold(it) == OWNER_WORD }
        clean_aliases(:introduced, aliases, names: owner.names).each { owner.aliases.create!(name: it) }
        owner.track_event :introduced, particulars: { after: owner.state }
      end
      owner
    end
  end

  # The name the owner gives himself, on one line, or its refusal.
  def self.clean_owner_name(verb, name)
    name = name.to_s.squish
    raise refusal(verb, :name_blank, field: :name) if name.blank?
    raise refusal(verb, :name_too_long, field: :name, limit: NAME_LIMIT) if name.length > NAME_LIMIT
    name
  end

  # Nobody he added first takes the owner's name from him: his slug takes the next free number.
  def self.owner_slug(name)
    slug = slug_from(name)
    slug = OWNER_SLUG if slug.empty? || RESERVED_SLUGS.include?(slug)
    return slug unless exists?(slug:)

    (2..).lazy.map { "#{slug.first(SLUG_LIMIT - 5).delete_suffix("-")}-#{it}" }.find { !exists?(slug: it) }
  end
  private_class_method :owner_slug

  # The name without accents, spaces or punctuation, as a slug ("Ana Lúcia" is `ana-lucia`).
  def self.slug_from(name)
    Folding.fold(name).gsub(/[^a-z0-9]+/, "-").delete_prefix("-").first(SLUG_LIMIT).delete_suffix("-")
  end

  # What the events record: who they are, and the names they answer to.
  def state
    { slug:, name:, role:, relation:, email: email.presence, aliases: aliases.map(&:name) }.compact_blank
  end

  # How the owner is called from now on. His full name, role and e-mail are his profile's (C-10).
  def be_called(name, prov: nil, source: nil)
    name = self.class.clean_owner_name(:renamed, name)

    if name != self.name
      transaction do
        before = self.name
        update!(name:)
        track_event :renamed, prov:, source:, particulars: { before: { name: before }, after: { name: } }
      end
    end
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
