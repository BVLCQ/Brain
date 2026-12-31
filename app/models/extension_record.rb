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

  # Where the document keeps what Brain read for it: no field of a package has this name.
  READ = Brain::Extensions::Declarative::Snapshot::KEY

  # How much a record says, as the database measures it, without what Brain read for it, which no page or list of many shows.
  BYTES = Arel.sql("length(CAST(json_remove(document, '$.#{READ}') AS BLOB))")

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

      transaction { write_first(type, document, prov:, source:, occurred_on:) }
    end

    # A reading of Brain's (Declarative::Snapshot), of what the asking names and nothing else of it. There is one for each kind and
    # subject: the same asked again is that one made again, and an undo brings back what it said. Answers it, and what changed.
    def generate(type, asked, **provenance)
      document = Brain::Extensions::Declarative::Asking.new(type, asked).document
      transaction do
        if (record = same_reading(type, document))
          [ record, record.read_again(document, **provenance) ]
        else
          [ write_first(type, document, **provenance), document.keys ]
        end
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
        raise refusal(verb, key, field:, name: type.field_label(field), **words)
      end

      type.people.select { document.key?(it.name) && only.include?(it.name) }.each do |field|
        raise refusal(verb, :person_missing, field: field.name, name: type.field_label(field.name), value: document[field.name]) unless Person.exists?(slug: document[field.name])
      end
      links = type.links.select { document.key?(it.name) }
      links.each { |link| raise refusal(verb, :field_link, field: link.name, name: type.field_label(link.name), **link.bounds) unless Codes.split(document[link.name])&.first == link.to }
      fresh = links.select { only.include?(it.name) }
      there = Brain::Extensions::Declarative::Links.standing(fresh.map { document[it.name] })
      fresh.each { |link| raise refusal(verb, :link_missing, field: link.name, name: type.field_label(link.name), value: document[link.name]) unless there.include?(document[link.name]) }
    end

    # What each of these records says, with what the links are to asked once for all of them.
    def readings(records)
      there = standing(records)
      records.map { it.reading(there:) }
    end

    # What these records name and is there, asked once for all of them: the codes, and the people by slug, with their names.
    def standing(records)
      links = Brain::Extensions::Declarative::Links
      links.standing(records.flat_map { it.linked.values }).index_with(nil).merge(links.people(records.flat_map { it.people.values }))
    end

    private
      def write_first(type, document, prov: nil, source: nil, occurred_on: nil)
        create!(extension: type.extension, record_type: type.name, code: IdSequence.next_code(type.prefix), schema_version: type.schema_version, document:, state: type.moves&.start)
          .tap { |record| record.track_event :created, prov:, source:, occurred_on:, particulars: record.kept(:after) }
      end

      def same_reading(type, document)
        type.snapshot.asked.reduce(of(type)) { |records, field| records.where(field_of(field).eq(document[field])) }.order(:id).last
      end

      def field_of(name) = Arel::Nodes::NamedFunction.new("json_extract", [ arel_table[:document], Arel::Nodes.build_quoted("$.#{name}") ])
  end

  # Its type as the package that is loaded declares it; nil when the package, or the type, is not there.
  def type
    Brain::Extensions.registry.package(extension)&.types&.find { it.name == record_type }
  end

  # Whether a newer version of the package wrote it: it is read, and nothing changes it until that version is back.
  def newer? = type.present? && schema_version > type.schema_version

  # Its fields as they are read now: today's, where one it lacks is absent. With no package, every one it was written with.
  def fields = type ? document.slice(*type.fields.keys) : document.except(READ)

  # What Brain read for it (Extension::Snapshot::Kept), whatever became of its package; nil when it is no reading.
  def snapshot = document[READ]

  # The links among them, by field.
  def linked = type ? fields.slice(*type.links.map(&:name)) : {}

  # And the people, by field.
  def people = type ? fields.slice(*type.people.map(&:name)) : {}

  # Its state: one written before its type had states is where a record starts. A state the package has no more is still
  # the record's, and no move leaves it.
  def current_state = state || type&.moves&.start

  # The commands of its package that move it from here. A move with none is nobody's to make.
  def open_moves
    return [] if type&.moves.nil? || newer?

    Brain::Extensions.registry.package(extension).commands.select { it.type == type && it.move&.from&.include?(current_state) }.map(&:key)
  end

  # To undo a move takes back what a command of the package did, and may go back by what another does: those of the two that are his. So an
  # undo of an undo finds the move it goes back to. None, with no package there to say.
  def commands_to_undo(event)
    return [] if type&.moves.nil?

    before, after = event.particulars.values_at("before", "after").map { it&.dig("state") }
    ways = [ type.moves.between(before, after), type.moves.between(after, before) ].compact
    (ways.select(&:his?).presence || ways).flat_map { commands_of(it).presence || [ nil ] }
  end

  # What a command answers: `gone` are the fields whose record is not there any more, `computed` what Brain works out of it now,
  # and `failed` why one of those has no answer.
  def reading(there: self.class.standing([ self ]))
    computed, failed = type ? type.compute(document, current_state) : [ {}, {} ]

    { "code" => code, "title" => title, "fields" => fields, "gone" => linked.reject { |_, code| there.include?(code) }.keys,
      "state" => current_state, "moves" => open_moves, "computed" => computed, "failed" => failed,
      "schema_version" => schema_version, "read_only" => type.nil? || newer?, **{ "snapshot" => snapshot }.compact }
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

  # Takes the reading that was made now in the place of the one it has, and answers the names of what changed. Nothing of it is a word of
  # anybody's; the rest of the record stays as it is.
  def read_again(document, **provenance)
    lock!
    refuse_unwritable :revised
    changed = [ *type.snapshot.brains, READ ].reject { self.document[it] == document[it] }
    write(changed, document, type.schema_version, **provenance) if changed.any?
    changed
  end

  # What its command would be asked for the same reading again; nil when what it is of is not there (`there`) any more.
  def asked_again(there)
    snapshot = type&.snapshot
    reading = snapshot&.readings&.[](document[snapshot.by]) or return
    subject = document.slice(*reading.asked).compact
    { snapshot.by => document[snapshot.by], **subject } if subject.size == reading.asked.size && linked.slice(*reading.asked).values.all? { there.include?(it) }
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
  def fields_now = { **document.except(READ), "state" => current_state }

  # What Brain read is held to his word by what it says: the day of it is another one each day (`words_of` too).
  def owner_word_against(verb, particulars) = super(verb, undated(particulars.as_json))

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
    { **(document_before_last_save || document).except(READ), "state" => saved_change_to_state? ? state_before_last_save : current_state }
  end

  def change_problem(field, value, taken: nil)
    field == "state" ? move_to(value) : judged({ field => value }, taken:)
    nil
  rescue Brain::Error::Validation => error
    error.message
  end

  # Whether its package has a page that shows it.
  def page? = type.present? && Brain::Extensions.registry.package(extension).screens&.type == type

  # What names it, as its package says; nil when it is not there to say.
  def title = (document[type.title] if type)

  private
    def commands_of(move)
      Brain::Extensions.registry.package(extension).commands.select { it.type == type && it.move == move }.map(&:key)
    end

    def in_the_callers_voice(&) = Brain::Extensions.speaking_for(self.class, owner: extension, &)

    def require_owner_gate(...) = in_the_callers_voice { super }

    # What each says of his word on the state is the same, whoever could make the move. What Brain read is nobody's word, though he asked for
    # it: only his Desfazer is, of the reading it took back, and not of the title or the day that came with it.
    def words_of(event)
      super.filter_map do |verb, particulars|
        if verb == "revised" && particulars["after"].key?(READ)
          [ verb, undated(particulars).slice("before", "after").transform_values { it.slice(READ) } ] if event.undoes_event_id
        else
          [ verb == "settled" ? "moved" : verb, particulars ]
        end
      end
    end

    def undated(particulars)
      particulars.to_h { |side, kept| [ side, side.in?(%w[ before after ]) && kept.is_a?(Hash) && kept[READ] ? kept.merge(READ => kept[READ].except("day")) : kept ] }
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
      given = values.stringify_keys
      after = fields.except(*given.keys).merge(type.tidy(given))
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
