# What ties the records an import wrote to each other, beside what Brain 2 had (Brain2::Tally): the names a person answers to, who
# and what a record cites, which task waits for which, how each was closed and what was noted on it. By their codes, `[ read, here ]`
# for each kind. One that cites what Brain 2 does not have is no link, and the writer names it (`refs_unknown`, `refs_itself`).
class Brain2::Tally::Links
  MODELS = -> { { "aliases" => [ PersonAlias ], "cited" => [ Involvement, Decider, ArtifactPerson ], "blocks" => [ TaskBlock ], "duplicates" => [ DuplicatePair ], "closures" => [ Closure ], "notes" => [ TaskNote ] } }

  def initialize(fold)
    @fold = fold
  end

  def to_h
    here = self.here
    read.to_h { |kind, keys| [ kind, [ keys.uniq.size, (keys.uniq & here[kind]).size ] ] }
  end

  private
    def read
      { "aliases" => @fold.people.values.flat_map { |person| person["aliases"].compact_blank.map { [ person["id"], Folding.fold(it) ] } }, "cited" => cited,
        "blocks" => tasks.flat_map { |task| known(task, "blocked_by").map { [ it, task["id"] ] } + known(task, "unblocks").map { [ task["id"], it ] } },
        "duplicates" => tasks.flat_map { |task| known(task, "not_dup").map { [ task["id"], it ] } }, "closures" => tasks.select { it["status"] == "fechada" }.pluck("id"),
        "notes" => each_told(@fold.notes.map { it.values_at("task", "author", "body") }) }
    end

    def here
      codes, slugs = Task.pluck(:id, :code).to_h, Person.pluck(:id, :slug).to_h

      { "aliases" => PersonAlias.pluck(:person_id, :folded_name).map { |id, name| [ slugs[id], name ] },
        "cited" => Involvement.pluck(:task_id, :person_id).map { |id, person| [ codes[id], slugs[person] ] } +
          Decider.joins(:decision).pluck("decisions.code", :person_id).map { |code, person| [ code, slugs[person] ] } +
          ArtifactPerson.joins(artifact: :original).pluck("originals.code", :person_id).map { |code, person| [ code, slugs[person] ] },
        "blocks" => TaskBlock.pluck(:blocker_id, :blocked_id).map { codes.values_at(*it) }, "duplicates" => DuplicatePair.pluck(:task_id, :other_id).map { codes.values_at(*it) },
        "closures" => Closure.pluck(:task_id).map { codes[it] }, "notes" => each_told(TaskNote.pluck(:task_id, :author, :body).map { |id, *note| [ codes[id], *note ] }) }
    end

    # Two that say the same are two.
    def each_told(notes) = notes.group_by(&:itself).flat_map { |note, alike| alike.each_index.map { [ *note, it ] } }

    def tasks = @fold.actions.values

    def known(task, field)
      Array.wrap(task[field]).uniq.select { @fold.actions.key?(it) } - [ task["id"] ]
    end

    # The people a task, a decision or a document names, each as the person who answers for them today.
    def cited
      all = tasks.map { it.values_at("id", "people") } + @fold.decisions.values.map { it.values_at("id", "decided_by") } +
        @fold.artifacts.values.filter_map { |artifact| [ Brain2::Writer.source_of(artifact["id"]), artifact["people"] ] }

      all.flat_map { |code, people| people.filter_map { |slug| [ code, survivor(slug) ] if survivor(slug) } }
    end

    def survivor(slug)
      slug = @fold.merged[slug]["into"] while @fold.merged.key?(slug)
      slug if @fold.people.key?(slug)
    end
end
