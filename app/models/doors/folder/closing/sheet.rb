# The closing of a folder as he reads it before his yes (Doors::Folder::Closing): what happens to it, all that is inside, what Brain has no record of
# having made first, and what the way back is.
class Doors::Folder::Closing::Sheet
  # Of a change of names: the folder's line, its one-pager's, and what is said after them.
  NAMES = { Doors::Folder::DONE => %i[ done_folder done_page done_only done_back ], Doors::Folder::REOPEN => %i[ reopen_folder reopen_page reopen_only reopen_back ] }.freeze

  def initialize(payload)
    @payload = payload
  end

  def lines
    said = case @payload["act"]
    when Doors::Folder::LIST then [ say(:list, code:, id: folder), say(:list_then), say(:list_names) ]
    when Doors::Folder::CLOSE then [ say(:close, name: name_of(@payload), code:, id: folder), say(made?(folder) ? :own : :unrecorded), *inside, say(:close_same), say(:for_30_days), say(:sources) ]
    else
      whole, page, *after = NAMES.fetch(@payload["act"])
      [ *@payload["things"].map { say(it == folder ? whole : page, code:, id: it) }, *after.map { say(it) } ]
    end
    [ *said, say(:never), say(:knows) ]
  end

  def destination = Doors::Folder::Sheet.new(@payload).destination

  private
    def folder = @payload["folder"]
    def code = Gate::Line.id(@payload["code"])
    def made?(id) = @payload["made"].include?(id)

    def inside
      return [ say(:empty) ] if @payload["items"].empty?

      brains, others = @payload["items"].partition { made?(it["id"]) }
      [ *(others.any? ? [ say(:others, count: others.size), *others.map { item(it) } ] : [ say(:no_others) ]), *([ say(:brains, count: brains.size), *brains.map { item(it) } ] if brains.any?) ]
    end

    # One thing, by its name, and in which subfolder it is. A subfolder with nothing in it is said to be so.
    def item(item)
      parent = @payload["items"].find { it["id"] == item["parent"] }
      alone, within = if !item["folder"] then %i[ item item_in ]
      elsif @payload["items"].any? { it["parent"] == item["id"] } then %i[ item_folder item_folder_in ]
      else %i[ item_folder_empty item_folder_empty_in ]
      end
      parent ? say(within, name: name_of(item), parent: name_of(parent)).under : say(alone, name: name_of(item)).under
    end

    def name_of(item) = item["name"].presence || say(:nameless)

    def say(key, **) = Gate::Line.say("doors.folder.closing.sheet.#{key}", **)
end
