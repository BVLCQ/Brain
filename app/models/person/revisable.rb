# Editing someone (Brain 2's `person update` and `person alias`): their name, role, relation and e-mail, and the other
# names they answer to. A revision that changes nothing records nothing; its inverse is the revision back to the
# `before` it records.
#
# Aliases follow Brain 2's `aliases_add` (fold.rb `person.updated`): each is squished, a blank one is dropped, and one
# that folds to a name the person already answers to is not added twice. An alias another person also answers to is
# kept, as Brain 2 kept it: resolving it is then ambiguous and the resolver asks (`ambiguous`), and Pessoas lists it
# among the identities in doubt (People#in_doubt). `eu` is the owner's word and is no one's alias.
#
# The owner's name, role and e-mail are his profile's (C-10, Configurações › Perfil), so they are not edited here.
module Person::Revisable
  extend ActiveSupport::Concern

  EDITABLE = %i[ name role relation email aliases ].freeze
  PROFILE_FIELDS = %i[ name role relation email ].freeze
  NAME_LIMIT = 200

  included do
    acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { revise(**event.particulars["before"].symbolize_keys.slice(*EDITABLE), **provenance) }
  end

  class_methods do
    # The aliases as they are kept: squished, without blanks, one per folded form, none that folds to one of `names`.
    def clean_aliases(verb, aliases, names: [])
      taken = names.map { Folding.fold(it) }.to_set

      Array(aliases).filter_map { it.to_s.squish.presence }.uniq { Folding.fold(it) }.each do |name|
        raise refusal(verb, :alias_too_long, field: :aliases, name: name.first(40), limit: NAME_LIMIT) if name.length > NAME_LIMIT
        raise refusal(verb, :alias_owner_word, field: :aliases) if Folding.fold(name) == Person::Resolvable::OWNER_WORD
      end.reject { taken.include?(Folding.fold(it)) }
    end
  end

  # Changes what the person says of themselves; `aliases` is the whole list they answer to besides their name.
  def revise(prov: nil, source: nil, occurred_on: nil, **changes)
    changes.assert_valid_keys(*EDITABLE)
    refuse_to(:revised, :merged_person, into: survivor.slug) if merged_into
    refuse_to(:revised, :owner_in_profile) if owner? && changes.keys.intersect?(PROFILE_FIELDS)

    transaction do
      before = revision_state
      assign_revision(changes)
      after = revision_state.merge(aliases: aliases_after(changes))
      changed = before.keys.reject { same?(it, before[it], after[it]) }

      if changed.any?
        save!
        replace_aliases(after[:aliases]) if changed.include?(:aliases)
        track_event :revised, prov:, source:, occurred_on:, particulars: { before: before.slice(*changed), after: after.slice(*changed) }
      end
    end
  end

  # What a revision records as before and after: every field, nil included, so the way back clears what was blank.
  def revision_state
    { name:, role:, relation:, email: email.presence, aliases: aliases.map(&:name) }
  end

  def fields_now = revision_state.as_json

  # The aliases another person already answers to ({ alias => [ slugs ] }), for the warning an edit returns.
  def shared_aliases
    others = Person.where(merged_into_id: nil).where.not(id:).includes(:aliases).to_a

    aliases.map(&:name).filter_map do |name|
      folded = Folding.fold(name)
      slugs = others.select { |person| person.names.any? { Folding.fold(it) == folded } }.map(&:slug)
      [ name, slugs ] if slugs.any?
    end.to_h
  end

  # The other people who answer to this person's name ([ slugs ]), for the warning a rename returns: the name is kept, as
  # a shared alias is, and resolving it then asks which one.
  def name_shared_with
    self.class.candidates_for(name).excluding(self).map(&:slug)
  end

  private
    def assign_revision(changes)
      if changes.key?(:name)
        name = changes[:name].to_s.squish
        refuse_to(:revised, :name_blank, field: :name) if name.blank?
        refuse_to(:revised, :name_too_long, field: :name, limit: NAME_LIMIT) if name.length > NAME_LIMIT
        self.name = name
      end
      self.role = changes[:role].to_s.squish.presence if changes.key?(:role)
      self.relation = changes[:relation].to_s.squish.presence if changes.key?(:relation)
      self.email = changes[:email].to_s if changes.key?(:email)
    end

    def aliases_after(changes)
      if changes.key?(:aliases)
        self.class.clean_aliases(:revised, changes[:aliases], names: [ name, slug, email ].compact_blank)
      else
        aliases.map(&:name)
      end
    end

    # The same list of aliases in another order is no change.
    def same?(field, before, after)
      field == :aliases ? before.sort_by { Folding.fold(it) } == after.sort_by { Folding.fold(it) } : before == after
    end

    # The aliases become the list given: the ones it no longer names leave, the new ones come, one written another way
    # takes the new writing, and the rest stay as they are.
    def replace_aliases(names)
      wanted = names.index_by { Folding.fold(it) }
      aliases.each do |kept|
        if (name = wanted.delete(kept.folded_name))
          kept.update!(name:) if kept.name != name
        else
          kept.destroy!
        end
      end
      wanted.each_value { aliases.create!(name: it) }
      aliases.reload
    end
end
