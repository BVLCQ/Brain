# What merging a duplicate person into the one who stays writes, worked out before anything is written
# (Person::Mergeable#merge_plan), frozen: the two, the survivor's blanks it fills and with what, the names that become
# aliases, and every record that moves. `lines` is what the gate shows, `to_h` what the owner's ticket binds, and `merge`
# writes these values and no others (ADR-0003, #102). What the survivor already has is no part of it.
class Person::Merge < Data.define(:from, :into, :filled, :aliases_moved, :aliases_added, :tasks, :projects, :joins, :codes, :why)
  # The most codes a line names of one kind of record; the count is always the whole.
  SHOWN = 20

  class << self
    def plan(duplicate, survivor, why:)
      filled = filled(duplicate, survivor)
      moved, added = aliases(duplicate, survivor, taken: filled["email"])

      joins = Person::Mergeable::JOINS.to_h { |table, (model, record)| [ table, seats(model, record, duplicate, survivor) ] }

      new(from: name(duplicate), into: name(survivor), filled:, aliases_moved: moved, aliases_added: added,
        tasks: records(Task.where(owner_id: duplicate.id)), projects: records(Project.where(owner_id: duplicate.id)),
        joins:, codes: seat_codes(joins.transform_values { it.values.flatten }), why:)
    end

    private
      def name(person) = { slug: person.slug, name: person.name }
      def records(scope) = scope.order(:id).pluck(:id, :code).to_h

      # The survivor's blank fields the duplicate has a value for; none of the owner's, whose profile is his (C-10).
      def filled(duplicate, survivor)
        return {} if survivor.owner?

        Person::Mergeable::FILLED_FIELDS.to_h { [ it, duplicate[it] ] }.select { |field, value| value.present? && survivor[field].blank? }
      end

      # The duplicate's aliases move to the survivor, but one the survivor already answers to, which stays behind with the
      # merged row; then its name, slug and e-mail become aliases of the survivor, unless the survivor answers to them or
      # they are longer than an alias may be (an e-mail can be): the merged row, which resolves to the survivor, keeps
      # those. An e-mail that fills the survivor's blank e-mail is not an alias too: Apelidos would drop it as the
      # person's own.
      def aliases(duplicate, survivor, taken:)
        known = survivor.names.map { Folding.fold(it) }.to_set
        moved = duplicate.aliases.sort_by(&:id).reject { known.include?(it.folded_name) }
        known.merge(moved.map(&:folded_name))
        added = [ duplicate.name, duplicate.slug, (duplicate.email unless taken) ].compact_blank.uniq { Folding.fold(it) }
          .reject { known.include?(Folding.fold(it)) || it.length > Person::NAME_LIMIT }

        [ moved.to_h { [ it.id, it.name ] }, added ]
      end

      # The records the duplicate sits on: those the survivor takes the seat of, and those where he sits already.
      def seats(model, record, duplicate, survivor)
        ids = model.where(person_id: duplicate.id).order(:id).pluck(record)
        taken = model.where(person_id: survivor.id, record => ids).pluck(record).to_set
        dropped, moved = ids.partition { taken.include?(it) }

        { "moved" => moved, "dropped" => dropped }.compact_blank
      end

      # The records it sits on, as the owner knows them: a document by its original's code.
      def seat_codes(ids)
        { involved: Task.where(id: ids["involvements"]).order(:id).pluck(:code), decisions: Decision.where(id: ids["deciders"]).order(:id).pluck(:code),
          documents: Original.where(id: Artifact.where(id: ids["artifact_people"]).select(:original_id)).order(:id).pluck(:code) }
      end
  end

  def lines
    [ words(:from, **from), words(:into, **into), filled_line, aliases_line, words(:moves, tasks: tasks.size + codes[:involved].size,
      decisions: codes[:decisions].size, documents: codes[:documents].size, projects: projects.size), *record_lines, (words(:why, why:) if why) ].compact
  end

  # What the event keeps of it, beside the ids of the aliases it added: the records by id, for the undo.
  def particulars
    { aliases_moved: aliases_moved.keys, filled:, tasks: tasks.keys, projects: projects.keys, **joins }
  end

  private
    def filled_line
      words(:filled, fields: filled.map { |field, value| "#{words(field, scope: "forms.people.merge.preview.fields")} “#{value}”" }.join(", ")) if filled.any?
    end

    def aliases_line
      names = aliases_added + aliases_moved.values
      words(:aliases, names: names.join(", ")) if names.any?
    end

    def record_lines
      { tasks: tasks.values, **codes, projects: projects.values }.filter_map do |kind, codes|
        words(:records, kind: words(kind, scope: "forms.people.merge.preview.kinds"), codes: named(codes)) if codes.any?
      end
    end

    def named(codes)
      codes = codes.sort_by { Codes.split(it).last }
      rest = codes.size - SHOWN
      rest.positive? ? words(:more, codes: codes.first(SHOWN).join(", "), count: rest) : codes.join(", ")
    end

    def words(key, scope: "forms.people.merge.preview", **values) = I18n.t(key, scope:, **values)
end
