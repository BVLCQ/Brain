# Someone in the owner's work, known by a slug (`marina-demo`). Exactly one person is the owner, for good: the flag
# is set when the owner's record is created and never moves (spec/02 §4).
class Person < ApplicationRecord
  include Resolvable

  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

  belongs_to :merged_into, class_name: "Person", optional: true
  has_many :aliases, class_name: "PersonAlias", dependent: :destroy

  has_search index: :searchable, async: false, serializer: :search_document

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
