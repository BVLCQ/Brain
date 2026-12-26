# One change to what the owner decided, which an agent asks him to make (`mudar-decisao`, D-11, #70): one field, or one name of
# a list, of one record, against one event of his. Brain writes the sentence he reads, so it says the whole of it, and his
# Aceitar makes the change itself, by the inverse the verb already declares: no yes is left for anybody to use later.
#
# It stands only while that event is his last word on that matter, which is asked again when he accepts
# (Autonomy::OwnerWord): what he decided since is never written over.
class Proposal::Change
  # The one thing of a pair of acts, by the act that takes it off.
  TAKES_OFF = %w[ uninvolved unblocked note_removed ].freeze
  # What the agent's `value` may hold.
  LIMIT = 2_000

  # What the verb's inverse reads of an event.
  Inverse = Data.define(:particulars) do
    def undo_reason = nil
  end

  class << self
    # The params that ask him for this, or nil where his yes makes no change by itself (a question, an extension, a document's
    # place): there he is asked, and presses it himself. Also nil when the change would move more than its field
    # (`extras`, D-11, #70): his yes is to one field, so there is nothing for his yes to make.
    def to_ask(matter)
      return unless (record = askable(matter))

      change = new(record:, event: matter.event, verb: matter.verb.to_s, field: matter.field.to_s, value: matter.value.to_s)
      change.extras.blank? ? { kind: "mudar-decisao", event: matter.event.id, field: matter.field, value: matter.value.to_s } : nil
    end

    # The change an agent asks for, or nil when that event of his is not what stands against it.
    def asked(event:, field:, value:)
      his = Event.find_by(id: event)
      record = his&.eventable

      if record.respond_to?(:owner_words)
        verbs = record.owner_words.select { it.event == his }.flat_map { [ it.verb, *record.class.declared_acts[it.verb]&.opposite ] }.uniq
        verbs.lazy.map { new(record:, event: his, verb: it, field: field.to_s, value: value.to_s) }.find(&:stands?)
      end
    end

    # The fields it would move besides its own, worded for him (D-11, #70): the refusal that offers no change says why.
    def moved_fields(matter)
      return [] unless (record = askable(matter))

      new(record:, event: matter.event, verb: matter.verb.to_s, field: matter.field.to_s, value: matter.value.to_s).extras_names
    end

    # As the proposal's opening event keeps it; nil when the record no longer loads (an extension that left, D-11, #70)
    # or is gone: the proposal shows as out of use, with its reason, and can be rejected where it is.
    def kept(particulars)
      his = Event.find_by(id: particulars["event"])
      return unless his&.eventable

      new(record: his.eventable, event: his, **particulars.slice("verb", "field", "value").symbolize_keys)
    rescue NameError
      nil
    end

    private
      # The record his yes could change, or nil. Whether it still stands is asked when it is proposed: the refused act has
      # already written on the record, to be rolled back.
      def askable(matter)
        record = matter.event.eventable if matter.field && matter.value.to_s.length <= LIMIT
        record if record.respond_to?(:change_words) && record.change_words(matter.field)
      end
  end

  attr_reader :record, :event, :verb, :field, :value

  def initialize(record:, event:, verb:, field:, value:)
    @record, @event, @verb, @field, @value = record, event, verb, field, value
  end

  def to_h = { event: event.id, verb:, field:, value: }

  # The record by its code, or by its slug where it has none (a person, an area).
  def about = record.try(:code) || record.slug

  def ==(other)
    other.is_a?(self.class) && [ event, verb, field ] == [ other.event, other.verb, other.field ] && value == other.value
  end

  # Whether that event is still what stands against this very change, and nothing else is.
  def stands?
    (matter = record.owner_word_against(verb, particulars)).present? && matter.event == event && matter.field == field
  end

  # Made as whoever accepts: the inverse of the verb, given this one field.
  def make(**provenance)
    undone = edit? ? act : record.class.declared_acts.fetch(act.opposite.first)
    record.instance_exec(Inverse.new(particulars: inverse), **provenance, &undone.undo)
  end

  # What the change would move besides its field, worked out in a save that is rolled back (D-11, #70): the verbs'
  # inverses were made for whole acts, and his yes is to one field. The rehearsal speaks as he does — the gates judge
  # the real act — and what it writes comes back, on the record too. The act being refused already wrote itself on the
  # record, so the measure starts from before it. [] when it moves only its own, or cannot be said.
  def extras
    moved = Current.set(presence: "owner", quote: nil) do
      fields = []
      record.class.transaction(requires_new: true) do
        before = record.fields_before.except(field.to_s)
        make
        after = record.reload.fields_now.except(field.to_s)
        fields = (before.keys | after.keys).select { |key| before[key] != after[key] }.sort
        raise ActiveRecord::Rollback
      end
      record.reload
      fields
    end
    moved || []
  rescue Brain::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound
    []
  end

  # The fields it would move besides its own, worded for him (D-11, #70).
  def extras_names = extras.map { record.change_words(it)&.to_s || it }

  # Why his Aceitar could not make it, whatever he decides: the record does not take the value.
  def problem = record.change_problem(field, given)

  # What it would do, whole, for him to read before he accepts.
  def line
    Gate::Line.say("proposals.change.#{edit? ? edit_words : pair_words}", what: record.change_words(field) || Gate::Line.theirs(field),
      record: named, from: shown(now), to: shown(given), name: value, his: shown(decided), day: event.occurred_on, event: Gate::Line.id(event.id.to_s))
  end

  private
    def act = record.class.declared_acts.fetch(verb)
    def edit? = act.opposite == [ verb ]
    def now = record.fields_now[field]
    def list? = [ now, *sides ].any?(Array)

    # The change as the verb's own command would record it.
    def particulars
      return { act.about.to_s => value } unless edit?

      whole({ "before" => now, "after" => given })
    end

    # An edit is undone to its `before`; the other act of a pair is undone by the thing they name.
    def inverse
      edit? ? whole({ "before" => given }) : { act.about.to_s => value }
    end

    # A rename keeps its title alone, an edit each field by its name.
    def whole(sides)
      renames? ? sides : sides.transform_values { { field => it } }
    end

    def renames? = verb == "renamed"

    # What the field holds after it, of the type it has. What is no number for a number, or neither yes nor no, stays as it
    # was written, and so stands against nothing of his: never read as an empty field.
    def given
      if list?
        listed? ? now.reject { same_name?(it) } : [ *now, value ]
      elsif value.present?
        case [ now, *sides ].compact.first
        when Integer then Integer(value, 10, exception: false) || value
        when Float then Float(value, exception: false) || value
        when true, false then { "true" => true, "false" => false }.fetch(value, value)
        else value
        end
      end
    end

    def listed? = Array(now).any? { same_name?(it) }
    def same_name?(name) = Folding.fold(name) == Folding.fold(value)

    # What he changed the field from and to in that event.
    def sides
      @sides ||= begin
        word = record.owner_words.find { it.event == event && it.verb == verb }
        word ? word.particulars.as_json.values_at("before", "after").map { it.is_a?(Hash) ? it[field] : it } : []
      end
    end

    def decided = sides.last

    def edit_words
      if list? then listed? ? "take_off" : "put_on"
      elsif empty?(given) then "empty"
      elsif empty?(now) then "fill"
      else now == decided || empty?(decided) ? "set" : "set_over"
      end
    end

    # A no is an answer, not an empty field.
    def empty?(value) = value.blank? && value != false

    # The verb is the one he is asked to do.
    def pair_words = verb.in?(TAKES_OFF) ? "take_off" : "put_on"

    # By its code and its title, unless the title is what changes, or nothing says it any more.
    def named
      code, title = Gate::Line.id(about), record.try(:title) || record.try(:name)
      field.in?(%w[ title name ]) || title.blank? ? code : Gate::Line.say("proposals.change.record", code:, title:)
    end

    def shown(value)
      case value
      when true, false then Gate::Line.say("proposals.change.#{value}")
      when Array then nil
      else field == "list" && record.is_a?(Task) ? I18n.t(value, scope: "tasks.lists", default: value) : record.change_value(field, value)
      end
    end
end
