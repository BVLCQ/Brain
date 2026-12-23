# An area of the owner's work (`producao`): a slug, a name and the aliases people call it by (K-02, Brain 2's `area`
# commands). Processes and opportunities each sit in one, so the Core keeps areas (N-01), and the owner edits them in
# one place, Configurações › Perfil › Áreas (O-01). An area is never removed: its slug is the code others keep.
class Area < ApplicationRecord
  include Eventable, Refusable

  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  SLUG_LIMIT = 64
  EDITABLE = %i[ name aliases note ].freeze

  acts :added, as: :fact, irreversible: "an area is never removed: its slug is the code others keep"
  acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { revise(**event.particulars["before"].symbolize_keys, **provenance) }
  brain2_words({ v2_area_updated: :revised, v2_area_added: "what an area was added with is no decision on each field (ADR-0003)" },
    fields: { name: "name", aliases: "aliases", note: "note" })

  attr_readonly :slug

  validates :slug, presence: true, uniqueness: true, format: { with: SLUG, allow_blank: true }
  validates :name, presence: true
  validate :aliases_are_names

  class << self
    # Brain 2's `area add`: named after its slug unless a name is given, and, from Perfil › Áreas, its slug taken from
    # the name unless one is given ("Pós-venda" is `pos-venda`). A name or alias another area already answers to is
    # refused with which area it is, so finding an area by its name never turns ambiguous.
    def add(slug: nil, name: nil, aliases: [], note: nil, prov: nil, source: nil, occurred_on: nil)
      name = name.to_s.squish
      slug = slug.to_s.squish.presence || slug_from(name)
      raise refusal(:added, name.present? ? :slug_needed : :name_blank, field: name.present? ? :slug : :name) if slug.blank?
      raise refusal(:added, :slug_invalid, field: :slug, value: slug.first(80)) unless SLUG.match?(slug) && slug.length <= SLUG_LIMIT
      raise refusal(:added, :slug_taken, field: :slug, slug:) if exists?(slug:)
      aliases = clean_aliases(aliases)
      refuse_names_taken(:added, [ name.presence || slug, *aliases ])

      transaction do
        area = create!(slug:, name: name.presence || slug, aliases:, note: clean_note(note))
        area.track_event :added, prov:, source:, occurred_on:, particulars: { after: area.state }
        area
      end
    end

    # Brain 2's cli_portfolio._area: the slug as it is, or one area whose slug, name or alias folds to the same text.
    # It never guesses: several matches are `ambiguous`, none is `not_found`.
    def resolve(value)
      if value.is_a?(Area)
        value
      elsif (area = find_by(slug: value.to_s))
        area
      else
        resolve_one(value, candidates_for(value))
      end
    end

    def clean_aliases(aliases)
      Array(aliases).map { it.to_s.squish }.compact_blank.uniq { Folding.fold(it) }
    end

    # A note keeps its lines, trimmed of every kind of space at its ends (U+0085, U+2028 and U+2029 included).
    def clean_note(note)
      note.to_s.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "").presence
    end

    # The name without accents, spaces or punctuation, as a slug ("Pós-venda" is `pos-venda`).
    def slug_from(name)
      Folding.fold(name).gsub(/[^a-z0-9]+/, "-").delete_prefix("-").first(SLUG_LIMIT).delete_suffix("-")
    end

    # Refuses a name another area answers to (`except`, the area being revised, never counts).
    def refuse_names_taken(verb, names, except: nil)
      names.each do |name|
        key = Folding.fold(name)
        if (other = where.not(id: except&.id).order(:slug).find { |area| area.names.any? { Folding.fold(it) == key } })
          raise refusal(verb, :name_taken, field: name.equal?(names.first) ? :name : :aliases, value: name, slug: other.slug)
        end
      end
    end

    private
      def candidates_for(value)
        key = Folding.fold(value)
        key.empty? ? [] : order(:slug).select { |area| area.names.any? { Folding.fold(it) == key } }
      end

      def resolve_one(value, candidates)
        case candidates.size
        when 1
          candidates.first
        when 0
          raise Brain::Error::NotFound, I18n.t("areas.resolve.not_found", value:, known: pluck(:slug).sort.join(", ").presence || I18n.t("areas.resolve.none"))
        else
          slugs = candidates.map(&:slug)
          raise Brain::Error::Ambiguous.new(I18n.t("areas.resolve.ambiguous", value:, candidates: slugs.join(", ")), candidates: slugs)
        end
      end
  end

  # Every name the area answers to.
  def names
    [ slug, name, *aliases ]
  end

  # Brain 2's `area update`, from the one editor (O-01): a new name, the whole list of aliases, a note. A revision that
  # changes nothing records nothing. Its inverse is the revision back to the `before` it records.
  def revise(prov: nil, source: nil, occurred_on: nil, **changes)
    changes.assert_valid_keys(*EDITABLE)

    transaction do
      before = state
      self.name = changes[:name].to_s.squish.presence || refuse_to(:revised, :name_blank, field: :name) if changes.key?(:name)
      self.aliases = self.class.clean_aliases(changes[:aliases]) if changes.key?(:aliases)
      self.note = self.class.clean_note(changes[:note]) if changes.key?(:note)
      self.class.refuse_names_taken(:revised, [ name, *aliases ], except: self) if name_changed? || aliases_changed?

      if changed?
        save!
        after = state
        changed = before.keys.reject { before[it] == after[it] }
        track_event :revised, prov:, source:, occurred_on:, particulars: { slug:, before: before.slice(*changed), after: after.slice(*changed) }
      end
    end
  end

  # What the events record as its state.
  def state
    { slug:, name:, aliases:, note: }
  end

  private
    def aliases_are_names
      errors.add(:aliases, :invalid) unless aliases.is_a?(Array) && aliases.all?(String)
    end
end
