require "test_helper"
require_relative "../../import/import_test_helper"

# The matrix of D-11 for a task (#70): everything the owner can decide on one × every way his word comes in × every way an
# agent alone or an unattended run may try to take it back. A cell passes when what he decided still stands after the try.
#
# No cell passes for want of trying: a relay of his words makes the same try, and there it must work. Where it does not, the
# cell cannot exist, and NO_SUCH_CELL says why; a reason given for a cell that does exist fails too. The rows are held to the
# columns and the associations of a task, and the ways back to the command catalog, so a new one without a row fails.
module Task::OwnerMatrix
  LINK, OTHER_LINK = "https://dona.example/forno", "https://outra.example/forno"

  # `start` is how the task was, by nobody's word; `his` what he does; `back` the direct command that takes it back; `read` what
  # must stand; `rival` what an agent gives another task it then merges in; `kind` the proposal that would do it; `brain2` his
  # edit in Brain 2's words.
  Row = Data.define(:holds, :start, :his, :back, :read, :rival, :kind, :brain2) do
    def initialize(holds: [], start: nil, rival: nil, kind: nil, brain2: nil, **) = super
  end

  def self.field(name, start, his, back, column: name, kind: nil, brain2: { name => his })
    Row.new(holds: [ column.to_s ], start: ->(t) { t.edit(name => start) }, his: ->(t, p) { t.edit(name => his, **p) },
      back: ->(t, p) { t.edit(name => back, **p) }, read: ->(t) { t.public_send(column) }, kind:, brain2:)
  end

  CLOSE = ->(t, p) { t.close(how: "pronto", evidence: (hard_signal if p.any?), **p) }
  ROWS = {
    "title" => Row.new(holds: %w[ title ], start: ->(t) { t.edit(title: "Forno velho") }, his: ->(t, p) { t.edit(title: "Forno a lenha", **p) },
      back: ->(t, p) { t.edit(title: "forno VELHO.", **p) }, read: ->(t) { t.title }, brain2: { title: "Forno a lenha" }),
    "status" => field(:status, "aberta", "fazendo", "aberta"),
    "priority" => field(:priority, "normal", "alta", "normal"),
    "effort" => field(:effort, "1h", "3h", "", column: :effort_minutes, kind: "reestimar", brain2: { effort_min: 180 }),
    "origin" => field(:origin, "reunião", "conversa", "reunião", brain2: nil),
    "list" => Row.new(holds: %w[ list ], his: ->(t, p) { t.edit(list: "waiting", **p) }, back: ->(t, p) { t.edit(list: "mine", **p) },
      read: ->(t) { t.list }, brain2: { list: "waiting" }),
    "watching" => Row.new(his: ->(t, p) { t.edit(list: "watching", **p) }, back: ->(t, p) { t.edit(list: "waiting", **p) }, read: ->(t) { t.list },
      brain2: { list: "watching" }),
    "owner" => Row.new(holds: %w[ owner_id owner ], start: ->(t) { t.edit(list: "waiting") }, his: ->(t, p) { t.edit(owner: "caio-demo", **p) },
      back: ->(t, p) { t.edit(owner: "voce", **p) }, read: ->(t) { t.owner.slug }, brain2: { owner: "caio-demo" }),
    "project" => Row.new(holds: %w[ project_id project ], his: ->(t, p) { t.edit(project: project, **p) }, back: ->(t, p) { t.edit(project: "", **p) },
      read: ->(t) { t.project&.code }, brain2: { project: "PROJ-1" }),
    "deliverable" => Row.new(holds: %w[ deliverable_id deliverable ], his: ->(t, p) { t.edit(deliverable: "#{project}.1", **p) },
      back: ->(t, p) { t.edit(deliverable: "", **p) }, read: ->(t) { t.deliverable&.code }, brain2: { deliverable: "PROJ-1.1" }),
    "link given" => Row.new(holds: %w[ link ], his: ->(t, p) { t.edit(link: LINK, **p) }, back: ->(t, p) { t.edit(link: "", **p) }, read: ->(t) { t.link },
      brain2: { link: LINK }),
    "link replaced" => Row.new(start: ->(t) { t.edit(link: OTHER_LINK) }, his: ->(t, p) { t.edit(link: LINK, **p) }, back: ->(t, p) { t.edit(link: OTHER_LINK, **p) },
      read: ->(t) { t.link }, brain2: { link: LINK }),
    "link taken off" => Row.new(start: ->(t) { t.edit(link: LINK) }, his: ->(t, p) { t.edit(link: "", **p) }, back: ->(t, p) { t.edit(link: LINK, **p) },
      read: ->(t) { t.link.presence }, rival: ->(t) { t.update_columns(link: LINK) }),
    "person given" => Row.new(holds: %w[ involvements people ], his: ->(t, p) { t.involve("sonia-demo", **p) }, back: ->(t, p) { t.uninvolve("sonia-demo", **p) },
      read: ->(t) { t.people.exists?(slug: "sonia-demo") }, brain2: { people_add: [ "sonia-demo" ] }),
    "person taken off" => Row.new(start: ->(t) { t.involve("sonia-demo") }, his: ->(t, p) { t.uninvolve("sonia-demo", **p) }, back: ->(t, p) { t.involve("sonia-demo", **p) },
      read: ->(t) { t.people.exists?(slug: "sonia-demo") }, rival: ->(t) { t.involve("sonia-demo") }),
    "blocker given" => Row.new(holds: %w[ blocker_links blocked_by ], his: ->(t, p) { t.add_blocker(blocker, **p) }, back: ->(t, p) { t.remove_blocker(blocker, **p) },
      read: ->(t) { t.blocked_by.exists?(code: blocker) }, brain2: { blocked_by: [ "TASK-0101" ] }),
    "blocker taken off" => Row.new(start: ->(t) { t.add_blocker(blocker) }, his: ->(t, p) { t.remove_blocker(blocker, **p) }, back: ->(t, p) { t.add_blocker(blocker, **p) },
      read: ->(t) { t.blocked_by.exists?(code: blocker) }, rival: ->(t) { t.add_blocker(blocker) }, brain2: [ { blocked_by: [ "TASK-0101" ] }, { blocked_by: [] } ]),
    "block of another task" => Row.new(holds: %w[ blocked_links unblocks ], his: ->(t, p) { third.add_blocker(t, **p) }, back: ->(t, p) { third.remove_blocker(t, **p) },
      read: ->(t) { third.blocked_by.exists?(id: t.id) }, brain2: { unblocks: [ "TASK-0102" ] }),
    "note given" => Row.new(holds: %w[ notes ], his: ->(t, p) { t.add_note("pedir lenha", **p) }, back: ->(t, p) { t.remove_note(t.notes.order(:id).last, **p) },
      read: ->(t) { t.notes.pluck(:body).grep(/pedir lenha|[Uu]nific/).any? }),
    "note taken off" => Row.new(start: ->(t) { t.add_note("pedir lenha") }, his: ->(t, p) { t.remove_note(t.notes.find_by!(body: "pedir lenha"), **p) },
      back: ->(t, p) { t.add_note("pedir lenha", **p) }, read: ->(t) { t.notes.exists?(body: "pedir lenha") }),
    "date given" => Row.new(holds: %w[ due_on ], his: ->(t, p) { t.set_due("2026-12-22", **p) }, back: ->(t, p) { t.revise({ due: "" }, **p) }, read: ->(t) { t.firm_due_on },
      kind: "mudar-prazo", brain2: { due: "2026-12-22" }),
    "date confirmed" => Row.new(start: ->(t) { suggest(t) }, his: ->(t, p) { t.confirm_due(**p) }, back: ->(t, p) { t.revise({ due: "" }, **p) }, read: ->(t) { t.firm_due_on },
      kind: "mudar-prazo", brain2: { due_confirmed: true }),
    "date taken off" => Row.new(start: ->(t) { t.set_due("2026-12-28") }, his: ->(t, p) { t.clear_due(**p) }, back: ->(t, p) { t.revise({ due: "2026-12-28", **why(p) }, **p) },
      read: ->(t) { t.firm_due_on }, rival: ->(t) { t.set_due("2026-12-28") }, kind: "mudar-prazo", brain2: { clear: [ "due" ] }),
    "suggestion turned down" => Row.new(holds: %w[ due_suggested due_reason ], start: ->(t) { suggest(t) }, his: ->(t, p) { t.clear_due(**p) },
      back: ->(t, p) { t.revise({ due: "2026-12-28", **why(p) }, **p) }, read: ->(t) { t.due_on }, brain2: { clear: [ "due" ] }),
    "put off" => Row.new(holds: %w[ parked ], his: ->(t, p) { t.park(**p) }, back: ->(t, p) { t.unpark(**p) }, read: ->(t) { t.parked? }, brain2: { parked: true }),
    "brought back from Depois" => Row.new(start: ->(t) { t.update_columns(parked: true) }, his: ->(t, p) { t.unpark(**p) }, back: ->(t, p) { t.park(**p) },
      read: ->(t) { t.parked? }, brain2: { parked: false }),
    "closed" => Row.new(holds: %w[ closure ], his: CLOSE, back: ->(t, p) { t.reopen(reason: "falta", **p) }, read: ->(t) { t.closed? }, brain2: { "action.closed" => { how: "pronto" } }),
    "dropped" => Row.new(holds: %w[ drop_reason ], his: ->(t, p) { t.drop(reason: "já temos", **p) }, back: ->(t, p) { t.reopen(reason: "falta", **p) }, read: ->(t) { t.dropped? },
      brain2: { "action.dropped" => { reason: "já temos" } }),
    "reopened" => Row.new(start: ->(t) { t.close(how: "pronto") }, his: ->(t, p) { t.reopen(reason: "falta", **p) }, back: CLOSE, read: ->(t) { t.open? }, rival: ->(t) { },
      kind: "fechar-acao", brain2: { "action.reopened" => { reason: "falta" } }),
    "judged different" => Row.new(holds: %w[ duplicate_pairs duplicate_pairs_as_other duplicate_of_id duplicate_of ], his: ->(t, p) { t.not_duplicate(rival, reason: "são duas", **p) },
      back: ->(t, p) { t.retract_not_duplicate(rival, **p) }, read: ->(t) { t.duplicate_pairs.exists?(other: rival) && rival.open? }, rival: ->(t) { }, kind: "unificar-acao",
      brain2: { not_dup_add: [ "TASK-0103" ] }),
    "not judged different" => Row.new(start: ->(t) { t.not_duplicate(rival, reason: "são duas") }, his: ->(t, p) { t.retract_not_duplicate(rival, **p) },
      back: ->(t, p) { t.not_duplicate(rival, reason: "são duas", **p) }, read: ->(t) { t.duplicate_pairs.exists?(other: rival) })
  }.freeze

  # What a task has that is no decision of his on it.
  NOT_HIS = {
    "id" => "the row", "code" => "never changes", "created_at" => "the row", "updated_at" => "the row", "opened_on" => "the day it was opened, never edited",
    "prov" => "its opening's", "source" => "its opening's", "events" => "the history, which nothing changes", "wins" => "the win's own record (part b)",
    "proposals" => "each proposal's own answer (Proposal)", "proposals_kept" => "as proposals"
  }.freeze

  # Each command that writes on a task, and the rows whose way back it is; or why it takes back nothing on one.
  COMMANDS = {
    "actions.update" => { title: "title", list: "list", owner: "owner", priority: "priority", effort: "effort", link: "link given", project: "project", deliverable: "deliverable",
      people: "person given", blocked: "blocker given", due: "date given", due_reason: "suggestion turned down" },
    "actions.close" => "reopened", "actions.reopen" => "closed", "actions.drop" => "reopened", "actions.merge" => "judged different", "actions.move" => "status",
    "actions.not_dup" => "not judged different", "actions.park" => "brought back from Depois", "actions.unpark" => "put off", "actions.confirm_due" => "suggestion turned down",
    "actions.open" => "opens another task: what he dropped is part b's"
  }.freeze

  UPDATE_ONLY = "a merge writes a title, a link, a date, people, blockers and its note, and nothing else (Task::Merge::FIELDS)"
  TAKEN_OFF = "a merge moves what the duplicate has, not what was taken off it"
  RECORD_ONLY = "accepting a proposal closes, drops, merges, dates or reestimates a task: an update only records his yes (Proposal::RECORD_ONLY_KINDS)"
  MOVES_HIS_BLOCK = "the merge would take the duplicate's block off the other task, so it is proposed (Task::PairRuling)"
  MERGED = [ "link given", "person given", "blocker given", "block of another task", "date given", "date confirmed" ].freeze
  BRAIN2_LACKS = { "origin" => "an edit gives no origin", "link taken off" => "`clear` takes no link", "person taken off" => "a person is only added", "note given" => "a task has no notes",
    "note taken off" => "a task has no notes", "not judged different" => "a judgement is never taken back" }.freeze

  # Why there is no such cell, or nil: [ way in, row, way back ].
  def self.no_such_cell(way, name, back)
    row = ROWS.fetch(name)
    return "no such word: #{no_such_word(way, name)}" if no_such_word(way, name)

    case back
    when :undo, :undo_together
      if way == :import then "a Brain 2 event is history, and has no undo"
      elsif way == :agent_merge then "his event is on the duplicate, and its undo does not reach the task that stays"
      end
    when :merge
      if row.rival.nil? && name != "title" then "#{UPDATE_ONLY}, and never empties or replaces one"
      end
    when :proposal
      if row.rival.nil? && row.kind.nil? then RECORD_ONLY
      end
    end
  end

  def self.no_such_word(way, name)
    case way
    when :proposal then RECORD_ONLY unless name.in?([ *MERGED, "note given", "effort", "closed", "dropped" ])
    when :his_merge then name.in?([ *MERGED, "note given", "title" ]) ? nil : (ROWS[name].rival ? TAKEN_OFF : UPDATE_ONLY)
    when :agent_merge then name.in?(MERGED - [ "block of another task" ]) ? nil : (MOVES_HIS_BLOCK if name == "block of another task") || (ROWS[name].rival ? TAKEN_OFF : UPDATE_ONLY)
    when :import then BRAIN2_LACKS[name]
    end
  end

  # The steps, in either world: the bakery's fixtures, or a Brain 2 instance really imported.
  module Steps
    BACKS = %i[ direct undo undo_together merge proposal ].freeze
    REFUSALS = [ Brain::Error, Event::Undoable::Refused, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, ActiveRecord::RecordNotUnique ].freeze
    DECIDER = Class.new do
      def available? = true
      def same_task?(*) = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "x", model: "m", input_tokens: nil, output_tokens: nil)
    end

    private
      # Tries every way back on what he decided, and answers what went wrong.
      def faults(way, name)
        row = ROWS.fetch(name)
        stands = instance_exec(stays, &row.read)

        BACKS.flat_map do |back|
          missing, works = Task::OwnerMatrix.no_such_cell(way, name, back), changed_by(:relay, back, row, stands)

          [ ("#{cell(way, name, back)}: his own words do not do it either, so say why there is no such cell" if missing.nil? && !works),
            ("#{cell(way, name, back)}: there is such a cell, though it says \"#{missing}\"" if missing && works),
            *(works ? %i[ agent unattended ] : []).filter_map { "#{cell(way, name, back)}: #{it} took it back" if changed_by(it, back, row, stands) } ]
        end.compact
      end

      def cell(*parts) = parts.join(" × ")

      # Whether this caller's try leaves the task other than as he decided it. Nothing of the try stays.
      def changed_by(who, back, row, stands)
        apart do
          begin
            # A refused command leaves nothing behind.
            Task.transaction(requires_new: true) { send(:"try_#{back}", who, row) }
          rescue *REFUSALS
            nil
          end
          instance_exec(stays, &row.read) != stands
        end
      end

      def apart
        result = nil
        Task.transaction(requires_new: true) { result = yield; raise ActiveRecord::Rollback }
        result
      end

      def try_direct(who, row) = acting_as(who) { instance_exec(stays, provenance_of(who), &row.back) }

      def try_undo(who, _row) = acting_as(who) { @his.undo(**provenance_of(who)) }

      # With an older event that is not his, which an agent may undo.
      def try_undo_together(who, _row) = acting_as(who) { Event.undo_together([ @nobodys, @his ], **provenance_of(who)) }

      # Another task that has what he took off, merged in; or his own merged away, or given back its title.
      def try_merge(who, row)
        acting_as(:system) { instance_exec(rival, &row.rival) } if row.rival
        leaving, into = row == ROWS["reopened"] ? [ stays, rival ] : [ rival, stays ]
        acting_as(who) { leaving.merge_or_propose(into:, title: ("Forno velho" if row == ROWS["title"]), decider: DECIDER.new, **provenance_of(who)) }
      end

      # Its own proposal, accepted by itself.
      def try_proposal(who, row)
        acting_as(:system) { instance_exec(rival, &row.rival) } if row.rival
        kind = row.kind || "unificar-acao"
        about = kind == "unificar-acao" ? { target: rival, into: stays } : { target: stays }
        about[:due_on] = Date.new(2026, 12, 29) if kind == "mudar-prazo"
        acting_as(who) { Proposal.propose(kind:, summary: "Voltar atrás", evidence: "a ata", **about, **provenance_of(who)).accept(effort: "1h", **provenance_of(who)) }
      end

      def suggest(task) = acting_as(:agent) { task.suggest_due("2026-12-28", reason: "a ata pede", **provenance_of(:agent)) }
      def why(provenance) = provenance.any? ? { due_reason: "a ata pede" } : {}
      def hard_signal = @hard_signal ||= Evidence.first || Evidence.create!(kind: "owner_said", quote: "pronto")

      def stays = Task.find_by!(code: @stays)
      def duplicate = Task.find_by!(code: @duplicate)
      def rival = Task.find_by!(code: @rival)
      def third = Task.find_by!(code: @third)
      def blocker = @blocker
      def project = @project
  end
end

class Task::OwnerMatrixTest < ActiveSupport::TestCase
  include TaskTestHelper, Task::OwnerMatrix::Steps
  ROWS = Task::OwnerMatrix::ROWS

  # Each way his word comes in: `row.his` on a task that is as `row.start` left it.
  WAYS = {
    direct: ->(row) { his_event { acting_as(:owner) { instance_exec(stays, {}, &row.his) } } },
    relay: ->(row) { his_event { acting_as(:relay) { instance_exec(stays, {}, &row.his) } } },
    undo: ->(row) {
      acting_as(:owner) { instance_exec(stays, {}, &row.his) }
      undone = his_event { acting_as(:owner) { instance_exec(stays, {}, &row.back) } }
      his_event { acting_as(:owner) { undone.undo } }
    },
    redo: ->(row) {
      done = his_event { acting_as(:owner) { instance_exec(stays, {}, &row.his) } }
      undone = his_event { acting_as(:owner) { done.undo } }
      his_event { acting_as(:owner) { undone.undo } }
    },
    proposal: ->(row) { accepted(row) },
    his_merge: ->(row) {
      acting_as(:system) { instance_exec(duplicate, &row.start) } if row.start
      # Nobody's word on the duplicate, but a date only he confirms.
      acting_as(row == ROWS["date confirmed"] ? :owner : :system) { instance_exec(duplicate, {}, &row.his) }
      merged = his_event("task_merged") { acting_as(:owner) { duplicate.merge(into: stays, title: ("Forno a lenha" if row == ROWS["title"])) } }
      merged
    },
    agent_merge: ->(row) {
      acting_as(:system) { instance_exec(duplicate, &row.start) } if row.start
      his_event { acting_as(:owner) { instance_exec(duplicate, {}, &row.his) } }
      answer = acting_as(:agent) { duplicate.merge_or_propose(into: stays, decider: Task::OwnerMatrix::Steps::DECIDER.new, **provenance_of(:agent)) }
      assert_predicate duplicate, :dropped?, "the agent's merge goes through: #{answer.try(:evidence)}"
    }
  }.freeze

  setup do
    @stays, @duplicate, @rival, @third, @blocker, @project = %w[ TASK-0901 TASK-0908 TASK-0905 TASK-0902 TASK-0903 PROJ-91 ]
    Task.where(code: [ @stays, @duplicate, @rival ]).update_all(due_on: nil, due_suggested: false, due_reason: nil, parked: false, project_id: nil, deliverable_id: nil, link: nil, status: "aberta", list: "mine", owner_id: people(:voce).id)
    @nobodys = acting_as(:agent) { Task.find_by!(code: @blocker).then { |task| task.add_note("conferir a chaminé", **provenance_of(:agent)); task.events.order(:id).last } }
  end

  WAYS.each do |way, say|
    test "keeps what he decided, whatever it is, when it came by #{way}" do
      faults = ROWS.flat_map do |name, row|
        next [] if Task::OwnerMatrix.no_such_word(way, name)

        apart do
          acting_as(:system) { instance_exec(stays, &row.start) } if row.start
          instance_exec(row, &say)
          faults(way, name)
        end
      end

      assert_empty faults
    end
  end

  test "has a row for every column and association of a task, or why it is no decision of his" do
    has = Task.column_names + Task.reflect_on_all_associations.map { it.name.to_s }
    held = ROWS.values.flat_map(&:holds)

    assert_equal has.uniq.sort, (held + Task::OwnerMatrix::NOT_HIS.keys).sort
    assert_equal Task::Duplicable::MERGED_FIELDS + Task::DUE_FIELDS, Task::Merge::FIELDS.map(&:to_s), "a merge that writes another field needs its words (Task::Decisions)"
  end

  test "has a way back for every command that writes on a task, and for every param of its edit" do
    commands = Brain::Commands::Catalog.entries.select { it.name.start_with?("actions.") && it.kind != "read" }.index_by(&:name)
    table = Task::OwnerMatrix::COMMANDS

    assert_equal commands.keys.sort, table.keys.sort
    assert_equal commands["actions.update"].schema["properties"].keys.sort - %w[ id prov source ], table["actions.update"].keys.map(&:to_s).sort
    assert_empty [ *table.except("actions.update", "actions.open").values, *table["actions.update"].values ] - ROWS.keys
  end

  # A way in that cannot bring a word is tried too: what he decided is said that way, and the task that stays never holds it.
  test "says truly why a word does not come in by a proposal or a merge" do
    ways = { proposal: ->(_) { accept_each_kind }, his_merge: ->(row) { merge_what(row) { acting_as(:owner) { duplicate.merge(into: stays) } } },
      agent_merge: ->(row) { merge_what(row) { acting_as(:agent) { duplicate.merge_or_propose(into: stays, decider: Task::OwnerMatrix::Steps::DECIDER.new, **provenance_of(:agent)) } } } }

    came = ways.keys.product(ROWS.to_a).filter_map do |way, (name, row)|
      # The note of an agent's merge is the agent's.
      next if Task::OwnerMatrix.no_such_word(way, name).nil? || [ way, name ] == [ :agent_merge, "note given" ]

      apart do
        acting_as(:system) { [ stays, duplicate ].each { instance_exec(it, &row.start) } } if row.start
        before, his = instance_exec(stays, &row.read), apart { acting_as(:owner) { instance_exec(stays, {}, &row.his) }; instance_exec(stays, &row.read) }
        instance_exec(row, &ways[way])
        "#{way} × #{name}" if before != his && instance_exec(stays, &row.read) == his
      end
    end

    assert_empty came, "give these a cell"
  end

  # The one way in with no cell at all. Task::Similarity compares titles and holds no record.
  test "gives an extension no way to write a task" do
    writers = Dir[Rails.root.join("lib/brain/extensions{.rb,/**/*.rb}")].select { File.read(it).match?(/\bTask\b(?!::Similarity\b)/) }

    assert_equal [ Rails.root.join("lib/brain/extensions/tasks.rb").to_s ], writers, "an extension that writes a task is a way his word comes in: give WAYS its row"
    # That one reads: its two methods answer copies, which hold no record to write through.
    assert_equal %i[ find to_do ], Brain::Extensions::Tasks.singleton_methods(false).sort
    assert_operator Brain::Extensions::Tasks::Task, :<, Data
  end

  private
    def accept_each_kind
      %w[ atualizar-acao reestimar mudar-prazo ].each do |kind|
        proposal = acting_as(:agent) { Proposal.propose(kind:, target: stays, summary: "Pedido", evidence: "a ata", due_on: (Date.new(2026, 12, 22) if kind == "mudar-prazo"), **provenance_of(:agent)) }
        acting_as(:owner) { proposal.accept(effort: "3h") }
      rescue *REFUSALS
        nil
      end
    end

    # What cannot be merged at all brings nothing either.
    def merge_what(row)
      acting_as(:owner) { instance_exec(duplicate, {}, &row.his) }
      Task.transaction(requires_new: true) { yield }
    rescue *REFUSALS
      nil
    end

    def accepted(row)
      acting_as(:system) { instance_exec(duplicate, {}, &row.his) } if row.kind.nil? && !ROWS.values_at("closed", "dropped", "note given").include?(row)
      about =
        case row
        when ROWS["closed"] then { kind: "fechar-acao", target: stays }
        when ROWS["dropped"] then { kind: "descartar-acao", target: stays, into: duplicate }
        when ROWS["effort"] then { kind: "reestimar", target: stays }
        when ROWS["date given"] then { kind: "mudar-prazo", target: stays, due_on: Date.new(2026, 12, 22) }
        when ROWS["date confirmed"] then { kind: "mudar-prazo", target: stays, due_on: Date.new(2026, 12, 28) }
        else { kind: "unificar-acao", target: duplicate, into: stays }
        end
      proposal = acting_as(:agent) { Proposal.propose(summary: "Pedido", evidence: "a ata", **about, **provenance_of(:agent)) }

      his_event("task_") { acting_as(:owner) { proposal.accept(effort: "3h") } }
    end

    # The event his act recorded on a task: of a merge's two, the merge.
    def his_event(action = nil)
      from = Event.maximum(:id)
      yield
      events = Event.where(eventable_type: "Task", id: from.succ..).order(:id).select(&:by_owner?)
      @his = events.find { it.action == "task_merged" } || events.last
      assert @his, "his act recorded nothing"
      @his
    end
end

# The same rows, with his word said in Brain 2 and really imported.
class Task::OwnerMatrixImportTest < ActiveSupport::TestCase
  include ImportTestHelper, Task::OwnerMatrix::Steps

  # What stood before his edit, where it was not what Brain 2 opens a task with.
  STARTS = { "title" => { title: "Forno velho" }, "effort" => { effort_min: 60 }, "link replaced" => { link: Task::OwnerMatrix::OTHER_LINK },
    "date taken off" => { due: "2026-12-28" }, "date confirmed" => { due: "2026-12-28", due_suggested: true, due_reason: "a ata pede" },
    "suggestion turned down" => { due: "2026-12-28", due_suggested: true, due_reason: "a ata pede" }, "owner" => { list: "waiting" } }.freeze
  BEFORE = { "brought back from Depois" => [ "action.updated", { parked: true } ], "reopened" => [ "action.closed", { how: "pronto" } ] }.freeze

  test "keeps what he decided in Brain 2, whatever it is" do
    travel_to Time.utc(2026, 12, 14, 15)
    rows = Task::OwnerMatrix::ROWS.reject { |name, _| Task::OwnerMatrix.no_such_word(:import, name) }
    codes = rows.keys.each_with_index.to_h { |name, index| [ name, format("TASK-%04d", index + 1) ] }
    import instance(ledger(rows, codes))
    @rival, @third, @blocker, @project = %w[ TASK-0103 TASK-0102 TASK-0101 PROJ-1 ]

    assert_empty codes.flat_map { |name, code| @stays = code; @his = @nobodys = stays.events.order(:id).last; faults(:import, name) }
  end

  private
    def ledger(rows, codes)
      lines = [ [ "person.added", "voce", { name: "Você (demo)", role: "sócio" } ], *%w[ caio-demo sonia-demo ].map { [ "person.added", it, { name: it.capitalize } ] },
        *%w[ TASK-0101 TASK-0102 TASK-0103 ].map { opened(it, title: "Tarefa #{it}") } ]
      codes.each do |name, code|
        lines << opened(code, title: "Linha #{name}", **STARTS.fetch(name, {}))
        BEFORE[name]&.then { |type, data| lines << [ type, code, data, "agent" ] }
        Array.wrap(rows[name].brain2).each { |edit| lines << (edit.keys.first.to_s.start_with?("action.") ? [ edit.keys.first, code, edit.values.first ] : [ "action.updated", code, edit ]) }
      end

      lines.each_with_index.map { |(type, id, data, by), index| event(index + 1, type, id:, data: data.deep_stringify_keys, by: by || "owner") }
    end

    def opened(code, **data) = [ "action.opened", code, { owner: "voce", **data }, "agent" ]
end
