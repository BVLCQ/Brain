# What Brain knows of the copies in the `Fontes` of one opportunity's folder, worked out from the runs of the door, the oldest first (Doors::Copy), as of the
# folder itself (Doors::Folder::Standing): only a look says what is there. An opportunity whose folder is another now has another `Fontes`.
class Doors::Copy::Standing
  # One document's copy: `state` is Doors::Copy::Place's; `id` the file Brain knows; `seen_at` when an agent last looked; `known_at` when one last saw it, or
  # made it. `places` and `left` are where Brain created each file, with its name, and the digest of what it left in it. `found` are the files that were
  # there after one was asked for and that no answer says the agent created, with the digest of the text he had approved.
  Copy = Struct.new(:state, :id, :seal, :asked, :seen_at, :known_at, :places, :approved, :left, :unlooked, :found, keyword_init: true) do
    def initialize(**) = super(state: "none", places: {}, approved: {}, left: {}, unlooked: {}, found: {}, **)

    def there? = state == "there"
    # Whether the one that is there is one Brain created: any other is not Brain's to undo.
    def mine? = there? && places.key?(id)
    def place = places[id]
    # The digest of what Brain left in it: what the look right after the writing read, or, with no such look, the text he approved.
    def left_seal = left[id]
    # Whether the last look read there what Brain left; nil when nobody could read it.
    def as_left? = (seal == left_seal if mine? && seal)
    # Whether the agent wrote there another text than the one he approved, as the look right after found it.
    def differs? = mine? && left_seal != approved[id]
    # Of a file that is there and that nobody confirmed the agent made: whether its text is the one he approved, by the last look. nil for any other.
    def unconfirmed
      return if !there? || mine? || !found.key?(id)

      if seal.nil? then "unconfirmed_unread"
      else seal == found[id] ? "unconfirmed_same" : "unconfirmed_differs"
      end
    end
    # Whether one was asked for and nothing read since says whether it was created.
    def unsure? = asked.present?
  end

  # The id of the `Fontes` Brain knows, and where it is by the last look, when it cannot be told (`many_shelves`, `shelf_moved`).
  attr_reader :shelf, :shelf_state

  class << self
    # Each folder's, by its id: of the ones the door ever copied to.
    def all(door, runs: Doors::Copy::Sending.runs(door))
      payloads = runs.order(:id).map { it.arguments["payload"] }.index_by { Approval.digest(it) }
      return {} if payloads.empty?

      rows = EgressEntry.door_runs.where(door:, payload_digest: payloads.keys).includes(:attempt).order(:id)
      rows.group_by { payloads[it.payload_digest]["folder"] }.transform_values { |runs| new(runs.map { [ it, payloads[it.payload_digest] ] }) }
    end

    def of(door, code, folder) = all(door, runs: Doors::Copy::Sending.runs(door, code)).fetch(folder) { new([]) }
  end

  def initialize(runs)
    @copies = {}
    runs.each do |run, payload|
      copy = @copies[payload["original"]] ||= Copy.new
      case run.kind
      when Doors::Copy::LOOK then look(run, payload, copy)
      when Doors::Copy::SHELF then ask_shelf(run)
      else ask(run, payload, copy) if payload["act"] == Doors::Copy::COPY
      end
    end
  end

  def copy(original) = @copies[original] || Copy.new
  def originals = @copies.keys
  def shelf_unsure? = @shelf_asked.present?

  private
    def look(run, payload, copy)
      return unless run.attempt&.ok?

      place = Doors::Copy.place(run.attempt.report, shelf:, file: copy.id)
      copy.seen_at = run.attempt.created_at
      # The look of the yes that asked for them, which does not find them, does not say that they are not there: Drive's search may be late.
      unless place.shelf.nil? && place.state == "none" && @shelf_asked == run.approval_id
        @shelf_state = place.state.presence_in(%w[ many_shelves shelf_moved ])
        @shelf, @shelf_asked = place.shelf || (@shelf if @shelf_state), nil
      end
      return if @shelf_state || (place.state == "none" && copy.asked == run.approval_id)

      # One that turns up after it was asked for is not one that was there before.
      copy.found[place.id] = Doors::Copy.seal(payload["text"]) if place.there? && payload["text"] && (copy.asked || payload["unsure"])
      copy.state, copy.id, copy.seal, copy.asked = place.state, place.id, place.seal, nil
      copy.known_at = copy.seen_at unless place.state == "none"
      # An agent may have written half of it: what is there right after is what Brain left.
      copy.left[place.id] = place.seal if copy.unlooked.delete(place.id) == run.approval_id && place.seal
    end

    def ask_shelf(run)
      @shelf_asked = run.approval_id
      made(run)&.then { @shelf = it }
    end

    def ask(run, payload, copy)
      copy.asked = run.approval_id
      made(run)&.then do |file|
        copy.id, copy.known_at = file, run.attempt.created_at
        copy.places[file] = { **payload.slice("root", "folder", "title", "name"), "shelf" => shelf }
        copy.approved[file] = copy.left[file] = Doors::Copy.seal(payload["text"])
        copy.unlooked[file] = run.approval_id
      end
    end

    def made(run) = run.attempt&.report.to_h["written"]&.first
end
