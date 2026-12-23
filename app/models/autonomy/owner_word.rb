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
# Every inverse records its verb too, so this holds for the undo of anybody's event: an agent that undoes an older step of its
# own never leaves the record as he had refused it.
#
# What a record was opened with is no decision on each of its fields: his word starts at what he then changed.
class Autonomy::OwnerWord
  # One thing an event of his decided: the verb whose command says the same, and what that command would record.
  Word = Data.define(:event, :verb, :particulars)

  def initialize(record, verb, act, particulars)
    @record, @verb, @act, @particulars = record, verb.to_s, act, particulars.as_json
  end

  # The event of his that this act would take back, or nil.
  def against
    @act.opposite == @verb ? replaced : last_of_the_pair
  end

  private
    def last_of_the_pair
      his = words(@verb, @act.opposite).find { matter(it.particulars) == matter(@particulars) }
      his.event if his&.verb == @act.opposite
    end

    def matter(particulars)
      particulars[@act.about] if @act.about
    end

    def replaced
      mine = words(@verb).select { it.particulars["after"].is_a?(Hash) }

      Hash(@particulars["after"]).filter_map { |field, value|
        edits = mine.select { it.particulars["after"].key?(field) }
        value.blank? ? emptied(edits, field) : put_back(edits, field, value)
      }.first&.event
    end

    def emptied(edits, field)
      edits.first if edits.first&.particulars&.dig("after", field).present?
    end

    # His last word on the field, however long ago: the value he replaced does not come back, and a field he emptied is not
    # filled over him.
    def put_back(edits, field, value)
      latest = edits.first
      return unless latest

      # A field he left empty is not filled over him; one he gave a value keeps only that value from coming back.
      sides(latest, field).last.blank? ? latest : replaced_value(edits, field, value)
    end

    def replaced_value(edits, field, value)
      his = edits.find { sides(it, field).any? { |side| same?(side, value) } }
      return unless his

      before, after = sides(his, field)
      his if !same?(after, value) || (before == value && after != value)
    end

    def sides(word, field)
      word.particulars.values_at("before", "after").map { it.to_h[field] }
    end

    # However it is written: a title he replaced does not come back in lower case or with a full stop.
    def same?(one, other)
      one.is_a?(String) && other.is_a?(String) ? Folding.same_words?(one, other) : one == other
    end

    # His on these verbs, the newest first.
    def words(*verbs)
      (@words ||= @record.owner_words).select { it.verb.in?(verbs) }
    end
end
