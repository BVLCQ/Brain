# A record of a declarative extension (N-03, spec/02 §7, ADR-0030): the one table every package shares. It says whose it is
# (`extension`, `record_type`), its code, its document (the fields the package declares, by name) and the version of those
# fields it was written with. A package has no code, so what may be written is judged here, by the type as it is loaded now.
#
# It is the owner's, and outlives its package: off, updated, broken or gone, the record is still there with every field it
# was written with. What needs the package is a new write; to read one, to take it back and to bring it back do not.
class ExtensionRecord < ApplicationRecord
  include Eventable, Refusable

  facts :created, :revised, :moved
  acts :created, as: :fact, undo: ->(_event, **provenance) { remove(**provenance) }
  acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { take_back(event, **provenance) }
  # A move of its state (P7-01d): `settled` is one that is the owner's, `moved` any other. The two decide the same matter, the state
  # (`words_of`), and either is undone by going back.
  acts :moved, as: :fact, opposite: :moved, undo: ->(event, **provenance) { go_back(event, **provenance) }
  acts :settled, as: :owner_act, undo: ->(event, **provenance) { go_back(event, **provenance) }
  acts :removed, as: :fact, brings_back: true, undo: ->(event, **provenance) { ExtensionRecord.put_back(event, **provenance) }
  brain2_words(none: "Brain 2 had no declarative extensions")

  attr_readonly :extension, :record_type, :code

  validates :extension, :record_type, :code, :schema_version, presence: true

  # Whoever writes one, by whatever way.
  before_save :refuse_a_foreign_writer
  before_destroy :refuse_a_foreign_writer

  # How much a record says, as the database measures it.
  BYTES = Arel.sql("length(CAST(document AS BLOB))")

  # Those of a package's type (RecordType), and no other package's, even of one that had its prefix before.
  scope :of, ->(type) { where(extension: type.extension, record_type: type.name) }

  class << self
    # The first of them, in their order, whose documents fit in `bytes`, one at least. Measured in the database, so what is not
    # shown is not read either.
    def within(bytes)
      size = 0
      fitting = pluck(:id, BYTES).take_while.with_index { |(_, own), index| (size += own) <= bytes || index.zero? }
      where(id: fitting.map(&:first))
    end

    # The code is Brain's to give, in the type's own sequence: numbers go on from there whoever has the prefix later (C-04).
    def add(type, values, prov: nil, source: nil, occurred_on: nil)
      document = type.tidy(values)
      refuse_unfit(:created, type, document)

      transaction do
        create!(extension: type.extension, record_type: type.name, code: IdSequence.next_code(type.prefix), schema_version: type.schema_version, document:, state: type.moves&.start)
          .tap { |record| record.track_event :created, prov:, source:, occurred_on:, particulars: record.kept(:after) }
      end
    end

    # The record a removal took, as it was: on its own row, with its code and the fields it had, whatever became of the package.
    def put_back(event, prov: nil, source: nil, occurred_on: nil)
      transaction do
        create!(id: event.eventable_id, document: event.particulars["before"], **event.particulars.slice("extension", "record_type", "code", "schema_version", "state"))
          .tap { |record| record.track_event :created, prov:, source:, occurred_on:, particulars: record.kept(:after) }
      end
    end

    # Refuses a document its type does not take, naming the field. `only` are the fields whose link is new: a record that
    # went away later is no reason to refuse another change.
    def refuse_unfit(verb, type, document, only: type.fields.keys)
      if (key, field, words = type.problem_in(document))
        raise refusal(verb, key, field:, name: field, **words)
      end

      links = type.links.select { document.key?(it.name) }
      links.each { |link| raise refusal(verb, :field_link, field: link.name, name: link.name, **link.bounds) unless Codes.split(document[link.name])&.first == link.to }
      fresh = links.select { only.include?(it.name) }
      there = Brain::Extensions::Declarative::Links.standing(fresh.map { document[it.name] })
      fresh.each { |link| raise refusal(verb, :link_missing, field: link.name, name: link.name, value: document[link.name]) unless there.include?(document[link.name]) }
    end

    # What each of these records says, with what the links are to asked once for all of them.
    def readings(records)
      there = Brain::Extensions::Declarative::Links.standing(records.flat_map { it.linked.values })
      records.map { it.reading(there:) }
    end
  end

  # Its type as the package that is loaded declares it; nil when the package, or the type, is not there.
  def type
    Brain::Extensions.registry.packages[extension]&.types&.find { it.name == record_type }
  end

  # Whether a newer version of the package wrote it: it is read, and nothing changes it until that version is back.
  def newer? = type.present? && schema_version > type.schema_version

  # Its fields as they are read now: today's, where one it lacks is absent. With no package, every one it was written with.
  def fields = type ? document.slice(*type.fields.keys) : document

  # The links among them, by field.
  def linked = type ? fields.slice(*type.links.map(&:name)) : {}

  # Its state: one written before its type had states is where a record starts. A state the package has no more is still
  # the record's, and no move leaves it.
  def current_state = state || type&.moves&.start

  # The commands of its package that move it from here. A move with none is nobody's to make.
  def open_moves
    return [] if type&.moves.nil? || newer?

    Brain::Extensions.registry.packages[extension].commands.select { it.type == type && it.move&.from&.include?(current_state) }.map(&:key)
  end

  # What a command answers: `gone` are the fields whose record is not there any more, `computed` what Brain works out of it now,
  # and `failed` why one of those has no answer.
  def reading(there: Brain::Extensions::Declarative::Links.standing(linked.values))
    computed, failed = type ? type.compute(document, current_state) : [ {}, {} ]

    { "code" => code, "title" => title, "fields" => fields, "gone" => linked.reject { |_, code| there.include?(code) }.keys,
      "state" => current_state, "moves" => open_moves, "computed" => computed, "failed" => failed,
      "schema_version" => schema_version, "read_only" => type.nil? || newer? }
  end

  # Changes fields, `nil` empties one, and answers the names of those that changed. What is written is today's: the whole
  # document has to fit, and takes today's version; a field the package does not have any more stays where it is, unseen.
  # `taken` are the fields the writer reaches, all unless it says: an optional one it does not have is no reason to refuse it.
  def revise(values, taken: nil, prov: nil, source: nil, occurred_on: nil)
    transaction do
      # As it stands now, not as the caller read it.
      lock!
      after, changed = judged(values, taken:)
      write(changed, after, type.schema_version, prov:, source:, occurred_on:) if changed.any?
      changed
    end
  end

  # Goes from one state to another by a move the package declares, and by nothing else. It is judged on the state as it is now, so
  # of two at once the second finds the record already moved.
  def move(name, reason: nil, prov: nil, source: nil, occurred_on: nil)
    transaction do
      lock!
      refuse_unwritable :moved
      step = type.moves&.[](name)
      refuse_to :moved, :move_closed, state: type.state_label(current_state) unless step&.from&.include?(current_state)
      reason = reason.to_s.squish.presence
      require_owner_gate :settled, :move_gate if step.his?
      refuse_to :settled, :reason_required, field: :reason if step.reasoned? && reason.nil?

      write_state step.to, his: step.his?, words: { move: name, reason: (reason if step.reasoned?) }.compact, prov:, source:, occurred_on:
    end
  end

  # Takes it out: the undo of a create. The event keeps the whole of it, and its inverse puts it back.
  def remove(prov: nil, source: nil, occurred_on: nil)
    transaction do
      track_event :removed, prov:, source:, occurred_on:, particulars: kept(:before)
      destroy!
    end
  end

  # All of it, as an event keeps it: the document is what there was `:before` a removal, or `:after` a create.
  def kept(side) = attributes.slice("extension", "record_type", "code", "schema_version", "state").compact.merge(side.to_s => document)

  # Its events speak in the voice of its own command's caller, as those of any extension's record do, and so does its gate.
  def track_event(verb, **options)
    in_the_callers_voice { super(verb, **options) }
  end

  # The owner's word on it is by field, and on its state, which no field is called.
  def fields_now = { **document, "state" => current_state }

  # Named by the package's label, while the package is there: his yes to a change is a new write, which it judges.
  def change_words(field)
    if field == "state"
      Gate::Line.say("extension_records.state") if type&.moves
    elsif type&.fields&.key?(field)
      Gate::Line.say("extension_records.field", label: type.texts.dig("fields", field))
    end
  end

  # A state is said by the package's label.
  def change_value(field, value) = field == "state" && type ? type.state_label(value) : value

  # The fields move in one column, the document, which is compared field by field.
  def fields_before
    { **(document_before_last_save || document), "state" => saved_change_to_state? ? state_before_last_save : current_state }
  end

  def change_problem(field, value, taken: nil)
    field == "state" ? move_to(value) : judged({ field => value }, taken:)
    nil
  rescue Brain::Error::Validation => error
    error.message
  end

  # Whether its package has a page that shows it.
  def page? = type.present? && Brain::Extensions.registry.packages[extension].screens&.type == type

  # What names it, as its package says; nil when it is not there to say.
  def title = (document[type.title] if type)

  private
    def in_the_callers_voice(&) = Brain::Extensions.speaking_for(self.class, owner: extension, &)

    def require_owner_gate(...) = in_the_callers_voice { super }

    # What each says of his word on the state is the same, whoever could make the move.
    def words_of(event)
      super.map { |verb, particulars| [ verb == "settled" ? "moved" : verb, particulars ] }
    end

    def refuse_unwritable(verb)
      refuse_to verb, :package_gone if type.nil?
      refuse_to verb, :newer, version: schema_version, known: type.schema_version if newer?
    end

    # The move his yes to another state makes (Proposal::Change): one an agent could make, for one that is his asks for more.
    def move_to(state)
      refuse_unwritable :moved
      step = type.moves&.between(current_state, state)
      refuse_to :settled, :move_gate if step&.his?
      step || refuse_to(:moved, :move_closed, state: type.state_label(current_state))
    end

    # The undo and the redo of a move: the state as it was, with no package needed for it. It never goes around a gate: it is his
    # when the move was, when the package keeps for him the way from here to there, and when no package is there to say.
    # His yes to another state comes by here too, with only where to.
    def go_back(event, **provenance)
      before, after = event.particulars.values_at("before", "after")
      return agreed { move(move_to(before["state"]).name, **provenance) } if after.nil?

      his = event.action == "extension_record_settled" || type&.moves.nil? || type.moves.between(current_state, before["state"])&.his?
      require_owner_gate :settled, :undo_gate if his
      write_state before["state"], his:, **provenance
    end

    def write_state(to, his:, words: {}, **provenance)
      particulars = { extension:, record_type:, before: { state: current_state }, after: { state: to }, **words }
      update!(state: to)
      his ? track_event(:settled, particulars:, **provenance) : track_event(:moved, particulars:, **provenance)
    end

    # The fields as a change would leave them, and the names of those it changes; refused when they do not fit today's.
    def judged(values, taken: nil)
      refuse_unwritable :revised
      after = type.tidy(fields.merge(values.stringify_keys))
      changed = (fields.keys | after.keys).reject { fields[it] == after[it] }
      unreached = taken ? after.keys - taken - changed - type.required : []
      self.class.refuse_unfit(:revised, type, after.except(*unreached), only: changed)
      [ after, changed ]
    end

    # The undo and the redo of a change: the fields as they were, with the version they were written with, asked of no schema.
    # His yes to one change (Proposal::Change) comes by here too, with no version: it is written as any change is today.
    def take_back(event, **provenance)
      before, version = event.particulars.values_at("before", "from_version")
      return agreed { revise(before, **provenance) } if version.nil?

      write(before.keys, before.compact, version, **provenance)
    end

    # The Core makes the change he said yes to, and no command of the package runs.
    def agreed
      @agreed = true
      yield
    ensure
      @agreed = false
    end

    # A title he ended, of this type and no other (Autonomy::TitleWord). The package says which field it is.
    def title_word_against(verb, particulars, **)
      title = Autonomy::TitleWord.given(verb, particulars, type.title) if type
      Removed.word_on(title, type:, id:) if title
    end

    # The fields named are written, and the rest of the document is not touched.
    def write(names, values, version, **provenance)
      before, from_version = names.index_with { document[it] }, schema_version
      update!(document: document.except(*names).merge(values.slice(*names)), schema_version: version)
      track_event :revised, **provenance, particulars: { extension:, record_type:, before:, after: names.index_with { document[it] }, from_version:, to_version: version }
    end

    # A record is written by a command of its own extension, while an event of one is undone, or by his yes to a change, and
    # never while nobody is there: a round reads.
    def refuse_a_foreign_writer
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("extension_records.refusals.unattended", code:)
      elsif !@agreed && Current.undoing&.eventable_type != self.class.name
        command = Brain::Extensions.registry.command(Current.command) if Current.command
        raise Brain::Extensions::Refused.new(:write_outside_command, field: "command", extension:) if command.nil?
        raise Brain::Extensions::Refused.new(:record_not_owned, field: "command", extension: command.extension, owner: extension, command: command.key) if command.extension != extension
      end
    end
end
