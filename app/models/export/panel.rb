# The Exportar panel of a kind that is of no record (the owner's pick a of `mapa`; exports/_panel): where it goes, as he last
# chose, and the export that stands, with its Desfazer.
class Export::Panel
  FOLDER_LINK = "https://drive.google.com/drive/folders/"

  # The page's kind is the one its builder makes, read from the registry; nil while its extension is off.
  def self.for(builder)
    kind = Export::Kind.on.find { it.build == builder.to_s }
    new(kind) if kind
  end

  attr_reader :kind

  def initialize(kind)
    @kind = kind
  end

  # Drive is offered only while its door could be used.
  def drive_open? = Export::Drive.open?

  # Whether its switch starts on: he last asked for it, or has just been refused the link he typed.
  def drive_asked?(refused = nil) = drive_open? && (refused || Export::Defaults.current.drive(kind.key)).present?

  # The last folder's, though the last export did not go there.
  def drive_link
    folder = Export::Defaults.current.drive_folder(kind.key)
    "#{FOLDER_LINK}#{folder}" if folder
  end

  def last
    @last ||= Export.where(kind: kind.key, subject_code: nil).standing
  end

  # The change that put it where it is, while it can still be taken back.
  def undoable
    events = last.events.where(action: %w[ export_exported export_redone ]).order(:id).to_a
    states = Event.undo_states(events)
    events.reverse.find { states[it.id] == :undoable }
  end
end
