# A record of a declarative extension that was taken out, as its event keeps it: it left its table, so a title the owner ended
# with it is read from there (Autonomy::TitleWord, D-11), as a win's is.
ExtensionRecord::Removed = Data.define(:event, :field) do
  # His word on a title of this type, when it stands against an agent giving it to the record `id`; or nil.
  def self.word_on(title, type:, id:)
    column = Arel::Nodes::NamedFunction.new("json_extract", [ ExtensionRecord.arel_table[:document], Arel::Nodes.build_quoted("$.#{type.title}") ])
    ending = Autonomy::TitleWord::Ending.new(ended: -> { none }, ends: %w[ extension_record_removed ], backs: %w[ extension_record_created ], title: type.title, column:)
    gone = Event.where(eventable_type: ExtensionRecord.polymorphic_name, action: ending.ends).order(:id)
      .select { it.particulars.values_at("extension", "record_type") == [ type.extension, type.name ] }.map { new(event: it, field: type.title) }

    Autonomy::TitleWord.new(ExtensionRecord, title, ending:, among: ExtensionRecord.none, within: ExtensionRecord.of(type).where.not(id:), gone:).then { it if it.event }
  end

  delegate :code, to: :event

  def id = event.eventable_id
  def title = event.particulars.dig("before", field)
  def ended_by_owner(_ending) = (event if event.by_owner?)
end
