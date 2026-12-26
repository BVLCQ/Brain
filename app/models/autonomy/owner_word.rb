# The owner's last word on a matter of a record, which an agent alone or an unattended run never takes back (his ruling of
# 2026-12-22, D-11). It is about the same matter, never any event of his: his edit of a title stops nobody from closing the
# task. What the matter is, the verb's declaration says (`opposite:`, Eventable.acts):
#
# - A pair of acts that undo each other (`involved` and `uninvolved`), about the one thing both name (`about: "person"`):
#   what he last did of the two, about that person, stands. The verb's own inverse records the other of the pair, so his
#   Desfazer speaks here as his direct act does.
# - An act that is its own opposite (an edit, whose inverse is the edit back): each field is a matter. Putting back a value
#   he replaced takes his word back, however long ago it was, and so does emptying a field he filled; another value is a
#   change of the agent's own, which he sees and undoes.
#
#   A list is judged name by name: one he took off does not come back, nor does one he put on leave. And a value he gave
#   that ends the matter (`keeps:`, a deliverable he marked done or cancelled) is changed by nobody else at all.
#
# Every inverse records its verb too, so this holds for the undo of anybody's event: an agent that undoes an older step of its
# own never leaves the record as he had refused it.
#
# What a record was opened with is no decision on each of its fields: his word starts at what he then changed.
class Autonomy::OwnerWord
  # One thing an event of his decided: the verb whose command says the same, and what that command would record.
  Word = Data.define(:event, :verb, :particulars)

  # What an act would take back: his event, and the one matter of it (a field, or the one thing a pair of acts names), with
  # what the act gives it, a name of a list alone.
  Matter = Data.define(:event, :verb, :field, :value)

  def initialize(record, verb, act, particulars)
    @record, @verb, @act, @particulars = record, verb.to_s, act, particulars.as_json
  end

  # The word of his that this act would take back (a Matter), or nil.
  def against
    @act.opposite == [ @verb ] ? replaced : last_of_the_pair
  end

  private
    def last_of_the_pair
      his = words(@verb, *@act.opposite).find { matter(it.particulars) == matter(@particulars) }
      Matter.new(event: his.event, verb: @verb, field: (@act.about if @act.about.is_a?(String)), value: matter(@particulars)) if his && his.verb != @verb
    end

    def matter(particulars)
      @act.about.respond_to?(:call) ? @act.about.call(particulars) : (particulars[@act.about] if @act.about)
    end

    def replaced
      edits = words(@verb).map { [ it.event, *sides(it.particulars) ] }
      before, after = sides(@particulars)

      after.reject { |field, value| before[field] == value }.filter_map { |field, value|
        # Only the edits that changed the field: some events keep the whole state, and what he left as it was is no word.
        mine = edits.map { |event, *his| [ event, *his.map { it[field] } ] }.select { |_, was, left| was != left }
        event = ended(mine)
        event, value = relisted(mine, before[field], value) if event.nil? && value.is_a?(Array)
        event ||= empty?(value) ? emptied(mine) : put_back(mine, value) unless after[field].is_a?(Array)
        Matter.new(event:, verb: @verb, field:, value:) if event
      }.first
    end

    # An edit keeps its fields by name; an act about one value (a rename) keeps the value alone.
    def sides(particulars)
      particulars.values_at("before", "after").map { it.is_a?(Hash) ? it : { "title" => it } }
    end

    def ended(edits)
      event, _, value = edits.first
      event if value.in?(@act.keeps)
    end

    def emptied(edits)
      event, _, value = edits.first
      event unless empty?(value)
    end

    # His last word on the field, however long ago: the value he replaced does not come back, and a field he left empty is
    # not filled over him. A yes or a no has one other value, which is the one he decided against.
    def put_back(edits, value)
      latest, _, left = edits.first
      return latest if latest && (empty?(left) || (left != value && [ left, value ].all? { it.in?([ true, false ]) }))

      event, before, his = edits.find { |_, *sides| sides.any? { same?(it, value) } }
      event if event && (!same?(his, value) || (before == value && his != value))
    end

    # A no is an answer, not an empty field.
    def empty?(value) = value.blank? && value != false

    # However it is written: a title he replaced does not come back in lower case or with a full stop.
    def same?(one, other)
      one.is_a?(String) && other.is_a?(String) ? Folding.same_words?(one, other) : one == other
    end

    # Of several names, the newest word of his is the one the refusal cites.
    def relisted(edits, before, after)
      written = [ *before, *after ].index_by { Folding.fold(it) }
      before, after = [ before, after ].map { folded(it) }

      ((after - before) | (before - after)).filter_map { |name|
        event, _, his = edits.find { |_, *sides| sides.map { |side| folded(side).include?(name) }.uniq.many? }
        [ event, written[name] ] if event && folded(his).include?(name) != after.include?(name)
      }.max_by { |event, _| event.id }
    end

    def folded(names) = Array(names).map { Folding.fold(it) }

    # His on these verbs, the newest first.
    def words(*verbs)
      (@words ||= @record.owner_words).select { it.verb.in?(verbs) }
    end
end
