# What keeps each of these notes as it is (Original::NoteEditable), asked of the database once however many they are: Atividade asks for
# every edit it lists.
#
# A quick note is one its `captured` event says was typed in Brain. A file he uploaded in the setup has the same kind and origin, and
# nothing says how a note Brain 2 kept was made, nor one written before the event said it: none of them is one.
#
# An agent has read it once anything in Brain rests on it: its artifact, a signal read from it, a draft of the setup it was handed to,
# or a fact of any kind that names it as its source, in any form of its code, one undone since included. The events say that of every
# record there is (C-02), so no list of records is kept here. `events.source` has no index: the scan starts at the note's own capture,
# before which nothing can have read it, and what it costs is what was recorded since (30 ms for 100,000 events).
class Original::NoteLocks
  CODE = /(?<![[:alnum:]])SRC-0*([0-9]+)/i
  # What he does to the note himself names it too, and is no reading of it.
  HIS = %w[ original_captured original_note_edited ].freeze

  def initialize(notes)
    @notes = notes
  end

  # The key of the refusal, or nil.
  def [](note)
    if !quick?(note) then :not_a_note
    elsif !note.inbox? then :note_not_in_inbox
    elsif read.include?(note.id) then :note_read
    elsif being_read? then :note_being_read
    elsif note.note_text.nil? then :note_file_changed
    end
  end

  def quick?(note) = note.kind == "notes" && typed.key?(note.id)

  private
    # The event each note was typed in by ({ note's id => event's id }).
    def typed
      @typed ||= Event.where(eventable_type: "Original", action: "original_captured", eventable_id: @notes.map(&:id))
        .where("json_extract(particulars, '$.typed')").pluck(:eventable_id, :id).to_h
    end

    def read
      @read ||= waiting.any? ? [ Artifact, Evidence ].flat_map { it.where(original_id: waiting.values).pluck(:original_id) }.to_set | named : Set.new
    end

    # The notes that may still change, by the number of their code.
    def waiting
      @waiting ||= @notes.select { quick?(it) && it.inbox? }.to_h { [ Codes.split(it.code).last, it.id ] }
    end

    def named
      sources = Event.where(id: typed.values_at(*waiting.values).min..).where("source LIKE '%SRC-%'")
        .where.not(eventable_type: "Original", eventable_id: waiting.values, action: HIS).distinct.pluck(:source)
      handed = Run.where(kind: Setup::Draft::KIND).pluck(Arel.sql("json_extract(arguments, '$.originals')"))

      (sources + handed).compact.flat_map { it.to_s.scan(CODE).flatten }.filter_map { waiting[it.to_i] }.to_set
    end

    # Any run Brain started whose agent may have the note before it (Run::Kind#reads_originals?).
    def being_read?
      return @being_read if defined?(@being_read)

      @being_read = Run.at_work(Run.kinds.values.select(&:reads_originals?).map(&:name)).present?
    end
end
