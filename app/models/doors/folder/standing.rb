# What Brain knows of one opportunity's folder in a root, worked out from the runs of the door, the oldest first (Doors::Folder): each
# run's row stands from before its agent starts, so nothing here is kept apart from them. Only a look says what is there: what the turn
# that writes says of itself is kept as the folder Brain made, and the look after it as whether it is there.
class Doors::Folder::Standing
  # `state` is Doors::Folder::Place's; `id` the folder Brain knows; `seen_at` when an agent last looked; `known_at` when one last saw a folder, or
  # made one.
  attr_reader :state, :id, :seen_at, :known_at
  # Of its closing (Doors::Folder::Closing): what the last look for it found inside, and the folder's name then, when, and the folder that went to the trash.
  attr_reader :inside, :inside_name, :inside_at, :trashed
  # What it and its one-pager are called there (Doors::Folder::Renaming::Names).
  attr_reader :names

  # A folder that is out since Brain asked for it on `at`; `confirmed` when the agent said that it was the one who did it, and `gone` when it is not in the trash either.
  Trashed = Data.define(:id, :at, :confirmed, :gone)

  class << self
    # Each opportunity's, by its code: of the ones the door ever had to do with in this root.
    def all(door, root, runs: Doors::Folder::Sending.runs(door, root:))
      payloads = runs.order(:id).map { it.arguments["payload"] }.index_by { Approval.digest(it) }
      return {} if payloads.empty?

      rows = EgressEntry.door_runs.where(door:, payload_digest: payloads.keys).includes(:attempt).order(:id)

      rows.group_by { payloads[it.payload_digest]["code"] }.transform_values { |runs| new(runs.map { [ it, payloads[it.payload_digest] ] }) }
    end

    def of(door, root, code) = all(door, root, runs: Doors::Folder::Sending.runs(door, code, root:)).fetch(code) { new([]) }

    # The folder of this record that Brain made in a root he chose before this one, and last saw there: its id, or nil.
    def elsewhere(door, root, code) = (roots(door, code) - [ root ]).lazy.map { of(door, it, code) }.find(&:mine?)&.id

    # Whether this folder is one Brain made for this record, in any root: it cannot be the root of its own.
    def made?(door, code, id) = roots(door, code).any? { of(door, it, code).made?(id) }

    private
      # Those it was asked for in, the last one first.
      def roots(door, code) = Doors::Folder::Sending.runs(door, code).order(id: :desc).pluck(Arel.sql("json_extract(arguments, '$.payload.root')")).uniq
  end

  def initialize(runs)
    @state, @made, @rounds, @seen, @gone = "none", Set.new, {}, [], []
    @marks, @put, @marking, @names = {}, {}, {}, Doors::Folder::Renaming::Names.new
    runs.each { |run, payload| run.kind == Doors::Folder::LOOK ? look(run, payload) : ask(run, payload) }
  end

  def there? = state == "there"
  # What Brain last called the folder that is there, once it made it; nil for one it found there, which is not Brain's to undo.
  def name = (names.left[id] if there? && made?(id))
  def mine? = name.present?
  def made?(id) = @made.include?(id)
  # Whether a folder was asked for and nothing read since says whether it was made.
  def unsure? = @asked.present?
  # The rounds of Auto-sync that made a folder for it which a look then saw there, whatever became of it since.
  def made_in_rounds = @rounds.slice(*@seen).values
  # What is left to undo of the folder that round made: `:elsewhere`, by the page's Desfazer, while it is there as Brain left it; `:undone`
  # since a look did not find it; and nil when it is his, or in a root of before.
  def left_of(round)
    made = @rounds.key(round)
    if made.in?(@gone) then :undone
    elsif made && made == id && mine? && !marked?(id) then :elsewhere
    end
  end

  # Whether the last look saw [Done] before the name of this one, the folder or its one-pager; and whether nothing is left to mark in it: it has the mark, or is not in
  # the folder any more.
  def marked?(id) = @marks[id] == true
  def settled?(id) = @marks.key?(id) && @marks[id] != false
  # Those that have the mark since Brain asked for it, by their ids, each with whether the agent confirmed that it put it there.
  def put = there? ? @put : {}

  # Whether the door ever asked for one, or an agent ever saw one: a round leaves it to him (Doors::Folder::Round).
  def touched? = @touched == true || known_at.present?

  private
    # Only of the folder it was asked for by its id, if any, does a look say that it is nowhere.
    def look(run, payload)
      return unless run.attempt&.ok?

      place = Doors::Folder.place(run.attempt.report, id || trashed&.id)
      @seen_at = run.attempt.created_at
      # The look of the yes that asked for it, which does not find it, does not say that it is not there: Drive's search may be late. Under
      # his standing yes no look of a round says so, and his own press does (Doors::Folder::Round).
      return if place.state == "none" && @asked && @asked == run.approval_id

      closed(run.attempt, place, payload["folder"])
      names.look(payload, run.attempt.report, @seen_at)
      place.state == "none" ? @gone |= [ id ].compact : @gone -= [ place.id ]
      @state, @id, @asked = place.state, place.id, nil
      @known_at = @seen_at unless place.state == "none"
      @seen << place.id
    end

    # What this look says of the marks, of what is inside, and of the folder that was to go to the trash.
    def closed(attempt, place, asked)
      report = attempt.report
      @inside, @inside_name, @inside_at = nil if place.id != id
      @inside, @inside_name, @inside_at = *report.values_at("inside", "name"), attempt.created_at if report.key?("inside") && place.id == asked

      @marks.merge!(report["folders"].select { it.key?("done") }.to_h { [ it["id"], it["done"] ] }, Doors::Folder::Closing.marks(report))
      @put.merge!(@marking.select { |thing, _| marked?(thing) }).select! { |thing, _| marked?(thing) }
      @marking = {}

      @trashed = @binned || @trashed
      @binned = nil
      out = Doors::Folder::Closing.out(report, trashed.id) if trashed
      @trashed = (trashed.with(gone: out == "gone") if out) unless out == "gone" && asked != trashed.id
    end

    def ask(run, payload)
      case payload["act"]
      when Doors::Folder::CLOSE then @binned = Trashed.new(id: payload["folder"], at: run.created_at, confirmed: run.attempt&.ok? == true, gone: false)
      when Doors::Folder::RENAME then names.ask(payload)
      when Doors::Folder::DONE then @marking = payload["things"].reject { marked?(it) }.index_with { it.in?(run.attempt&.report.to_h["renamed"].to_a) }
      end
      return unless payload["act"] == Doors::Folder::MAKE

      @touched, @asked = true, run.approval_id
      if (made = run.attempt&.report.to_h["written"]&.first)
        @made << made
        names.made(made, payload["name"])
        @rounds[made] = payload["round"] if payload["round"]
        @id, @known_at = made, run.attempt.created_at
      end
    end
end
