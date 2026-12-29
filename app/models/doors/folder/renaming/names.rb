# What an opportunity's folder and its one-pager are called on his Drive, by their ids, as far as the runs of the door tell (Doors::Folder::Standing), the oldest first. A name is
# Brain's (`given?`) when it is the one Brain made the thing with, or one it was asked to give; any other is somebody's, though it be the very one the title gives.
class Doors::Folder::Renaming::Names
  class << self
    # The name Brain last left on each thing it renamed, by its id: for a one-pager, whose own runs do not know it (Doors::OnePager::Standing).
    def left(door, code = nil)
      sends = Doors::Folder::Sending.runs(door, code).where("json_extract(arguments, '$.payload.act') = ?", Doors::Folder::RENAME)
      payloads = sends.map { it.arguments["payload"] }.index_by { Approval.digest(it) }
      return {} if payloads.empty?

      EgressEntry.door_runs.where(door:, payload_digest: payloads.keys).includes(:attempt).order(:id).each_with_object(new) do |run, names|
        payload = payloads[run.payload_digest]
        if run.kind != Doors::Folder::LOOK then names.ask(payload)
        elsif run.attempt&.ok? then names.look(payload, run.attempt.report, run.attempt.created_at)
        end
      end.left
    end
  end

  attr_reader :left

  def initialize
    @called, @given, @left, @before, @asked, @away, @unshown = {}, Hash.new { |all, id| all[id] = Set.new }, {}, {}, {}, {}, Set.new
  end

  def made(id, name)
    @called[id] = @left[id] = Doors::Folder::Renaming.bare(name)
    @given[id] << @called[id]
  end

  def ask(payload) = payload["things"].each { @asked[it["id"]] = { **it, "back" => payload["back"], "by" => payload } }

  def look(payload, report, at)
    report["names"].to_h.each { |id, found| found["here"] ? @away.delete(id) : @away[id] = at }

    case payload["act"]
    when Doors::Folder::RENAME then report["names"].to_h.each { |id, found| read(id, found, payload["things"].find { it["id"] == id }, id.in?(payload["given"])) if found["here"] }
    when Doors::Folder::MAKE, Doors::Folder::TRASH then report["folders"].each { compare(it, Doors::Folder::Renaming.bare(payload["name"])) }
    end
  end

  # What it is called, as last known; nil for a name somebody gave and nobody read. The block answers for one no run of the folder's says anything of.
  def called(id, &) = @called.fetch(id, &)
  def given?(id) = @given[id].include?(@called[id])
  # Whether its name has something nobody sees, or is too long to be shown whole: he changes it himself.
  def unshown?(id) = @unshown.include?(id)
  # Whether a look found it out of its place, and none saw it there since: `seen_at` is when another kind of look last did.
  def away?(id, seen_at) = @away.key?(id) && (seen_at.nil? || seen_at <= @away[id])
  # The name it had before the last change Brain asked for, if that one changed it, while it has the name Brain gave it then.
  def before(id) = (@before[id] if @called[id] == @left[id])

  private
    def read(id, found, thing, given)
      # The name a one-pager was made with, which only its own runs know, is said to be Brain's by the payload.
      @given[id] << thing["was"] if given
      now = found["is"] == Doors::Folder::Renaming::OTHER ? found["name"] : thing[found["is"]]
      now ? @unshown.delete(id) : @unshown.add(id)
      told(id, now)
    end

    # Any other look says only whether the folder has the name the title gave then. One with the mark is not compared: it has it before that name.
    def compare(folder, name)
      return if !folder["here"] || !folder["coded"] || folder["trashed"] || folder["done"]

      if folder["same"]
        @unshown.delete(folder["id"])
        told(folder["id"], name)
      elsif @called.fetch(folder["id"], name) == name then told(folder["id"], nil)
      end
    end

    # What was asked for under a yes, and is there now, is Brain's doing, whatever the agent answered.
    def told(id, now)
      @called[id] = now
      asked = @asked.delete(id)
      return unless asked && asked["name"] == now

      @left[id] = now
      @given[id] << now unless asked["back"]
      asked["back"] ? @before.delete(id) : keep(id, asked)
    end

    # What a change left as it was has no way back of its own any more: that way would undo two at once.
    def keep(id, asked)
      @before = {} unless @last.equal?(asked["by"])
      @last = asked["by"]
      @before[id] = asked["was"]
    end
end
