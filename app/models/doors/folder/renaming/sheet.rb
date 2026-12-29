# A change of names as he reads it before he presses (Doors::Folder::Renaming): each thing, the name it has now and the new one; whose the one of now is; and what may keep it from changing.
class Doors::Folder::Renaming::Sheet
  def initialize(payload)
    @payload = payload
  end

  def lines
    said = if Doors::Folder::Renaming.reading?(@payload) then [ *things, say(:read_only), say(:read_kept) ]
    else [ *things, *(say(:unrecorded) if unrecorded?), say(@payload["done"].any? ? :only_names_done : :only_names), say(:looks_first), say(@payload["back"] ? :back_again : :way_back) ]
    end
    [ *said, *%i[ never knows ].map { Gate::Line.say("doors.folder.closing.sheet.#{it}") } ]
  end

  # The names alone, for the page to say beside a button of its own.
  def changes = things
  def destination = Doors::Folder::Sheet.new(@payload).destination

  private
    def things
      @payload["things"].flat_map { |thing| [ line_of(thing), *(say(:not_given).under if thing.key?("was") && !thing["id"].in?(@payload["given"])) ] }
    end

    def line_of(thing)
      folder = thing["id"] == @payload["folder"]
      values = { code: Gate::Line.id(@payload["code"]), id: thing["id"] }
      return say(folder ? :read_folder : :read_page, **values) unless thing.key?("was")

      values.merge!(was: thing["was"], name: thing["name"])
      if @payload["back"] then say(folder ? :back_folder : :back_page, **values)
      else say(folder ? :rename_folder : :rename_page, **values)
      end
    end

    def unrecorded? = (@payload["things"].pluck("id") - @payload["made"]).any?
    def say(key, **) = Gate::Line.say("doors.folder.renaming.sheet.#{key}", **)
end
