# What the owner's Brain 2 events decided about a record, in the words of the record's own verbs (D-11, #70). Brain 2 keeps only
# what an edit gave, so both sides are worked out from every event of the record there, the oldest first. Which event says
# what is the type's to declare (`brain2_words`, Eventable). A task has a reader of its own (Task::Decisions).
class Autonomy::Brain2Words
  def initialize(record)
    @record = record
    @actions, @fields = record.class.brain2_reading.to_h.values_at(:actions, :fields)
  end

  # [ verb, particulars ], as Eventable#words_of answers.
  def of(event)
    verb = @actions.to_h[event.action]
    return [] unless verb.is_a?(Symbol)
    return [ [ verb, {} ] ] unless @record.class.declared_acts.fetch(verb.to_s).opposite == [ verb.to_s ]

    before, after = states.fetch(event.id)
    changed = @fields.values.reject { before[it] == after[it] }
    title = [ [ :renamed, { "before" => before["title"], "after" => after["title"] } ] ] if renames? && changed.delete("title")
    [ *title, *([ [ verb, { "before" => before.slice(*changed), "after" => after.slice(*changed) } ] ] if changed.any?) ]
  end

  # The fields as the ledger had them just before one of its own events, or at its ledger's end: what a merge carried to the
  # survivor is worked out from (Person::Mergeable carries it, D-11, #70).
  def state_before(event)
    replay_until(event.id)
  end

  def final_state
    replay_until(nil)
  end

  private
    # What the record was before each of its Brain 2 events and after it ({ event id => [ before, after ] }).
    def states
      @states ||= begin
        state = base_state
        own_events.to_h { |event| [ event.id, [ state, state = given(state, event.particulars.dig("v2", "data").to_h) ] ] }
      end
    end

    def base_state = @record.class.column_defaults.slice(*@fields.values)

    # The ledger played up to an event of its own (nil: to the end).
    def replay_until(id)
      own_events.select { id.nil? || it.id < id }.inject(base_state) { |state, event| given(state, event.particulars.dig("v2", "data").to_h) }
    end

    def own_events = @record.events.where("action LIKE 'v2!_%' ESCAPE '!'").order(:id)

    def given(state, data)
      @fields.each_with_object(state.dup) do |(theirs, ours), after|
        value = data[theirs]
        value = Brain2::Fold.code(value) if value.is_a?(String) && Brain2::Fold::REF_FIELDS.include?(theirs)
        after[ours] = value unless value.nil? || value == ""
        after[ours] = Array(after[ours]) | Array(data["#{theirs}_add"]) if data.key?("#{theirs}_add")
      end
    end

    # A type that renames by a verb of its own (an opportunity).
    def renames? = @record.class.declared_acts.key?("renamed")
end
