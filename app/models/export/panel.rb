# Exportar beside what is exported (exports/_panel and _form): a kind that is of no record (the owner's pick a of `mapa`), or one
# goal (his pick b of `goal`): where it goes, as he last chose, and the export that stands, with its Desfazer.
class Export::Panel
  FOLDER_LINK = "https://drive.google.com/drive/folders/"

  # The page's kind is the one its builder makes, read from the registry; nil while its extension is off.
  def self.for(builder)
    kind = Export::Kind.on.find { it.build == builder.to_s }
    new(kind) if kind
  end

  def self.of_goal(goal) = new(Export::Kind.find("goal"), goal.code)

  attr_reader :kind, :subject

  def initialize(kind, subject = nil)
    @kind, @subject = kind, subject
  end

  def place = @place ||= Export::Place.of(kind, subject)
  def file_names = Export::Shelf::EXTENSIONS.map { "#{place.name}.#{it}" }

  # Drive is offered only while its door could be used.
  def drive_open? = Export::Drive.open?

  # Whether its switch starts on: he last asked for it, or has just been refused the link he typed.
  def drive_asked?(refused = nil) = drive_open? && (refused || Export.last_asked(kind.key, subject)).present?

  # The last folder's, though the last export did not go there.
  def drive_link
    folder = Export.last_folder(kind.key, subject)
    "#{FOLDER_LINK}#{folder}" if folder
  end

  def last
    @last ||= Export.of(kind.key, subject).standing
  end

  # Whether the last one is where the next one goes, or in the folder of before.
  def last_here? = last.place == place

  # The change that put it where it is, while it can still be taken back.
  def undoable
    events = last.events.where(action: [ *Export::MADE, "export_redone" ]).order(:id).to_a
    states = Event.undo_states(events)
    events.reverse.find { states[it.id] == :undoable }
  end
end
