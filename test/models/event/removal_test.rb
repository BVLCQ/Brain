require "test_helper"
require "support/package_fixtures"

# Every record whose removal can be undone, walked by the same steps (issue 391): what comes back is the same record, on its own
# row, so its earlier entries still reach it, and an entry whose record is gone is neither offered nor run on nothing. The list
# is checked against the declarations (`brings_back:`, Eventable.acts), so a new one that is not walked fails here.
class Event::RemovalTest < ActiveSupport::TestCase
  include GitFixtures, PackageFixtures

  # How each is made, and the method that takes it out. Each is added by its own command, so its first entry is a real one.
  WALKED = {
    "artifact_removed" => [ -> { Artifact.write(original: originals(:slack_forno), kind: "conector", title: "Conversa do forno", summary: "O forno esfria",
      people: [ "heitor-demo" ], projects: [ "PROJ-92" ], deliverable: "PROJ-91.1", occurred_on: Date.new(2026, 11, 3), prov: "observado", source: "SRC-0901") }, :remove ],
    "doc_unlinked" => [ -> { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://docs.google.com/document/d/ficha-demo/edit", title: "Ficha", prov: "observado", source: "SRC-0901") }, :unlink ],
    # Written by a command of its package alone, and brought back with no package there (P7-01c).
    "extension_record_removed" => [ -> { with_orders { add_order({ "paes" => 3 }) } }, ->(record) { with_orders { Brain::Extensions.run("pedidos_demo.create") { record.remove } } } ],
    "goal_removed" => [ -> { Goal.add(title: "Vender em feiras", horizon: "2027-06-30") }, :remove ],
    "project_removed" => [ -> { Goal.add(title: "Vender em feiras").add_project(title: "Barraca", owner: "caio-demo") }, :remove ],
    "repository_removed" => [ -> { Repository.add(path: clone_folder) }, :remove ],
    "shift_removed" => [ -> { Shift.add(days: "7", start_time: "05:00", end_time: "06:00").sole }, :remove ],
    "source_removed" => [ -> { Source.add(kind: "slack", key: "canal-da-padaria", window: "3d") }, :remove ],
    "win_withdrawn" => [ -> { Win.record(title: "Primeira feira", result: "Vendeu tudo", prov: "observado", source: "SRC-0901") }, :withdraw ]
  }.freeze

  # The facts an agent takes back too; the rest of the removals are the owner's.
  AGENTS = %w[ artifact_removed doc_unlinked ].freeze

  setup do
    acting_as(:owner) { %w[ processes slack ].each { Extension.turn_on(it) } }
    @clones = Pathname(Dir.mktmpdir("clones-demo"))
    Shift.where(weekday: 7).delete_all
  end

  teardown { FileUtils.rm_rf(@clones) }

  test "walks every record whose removal can be undone" do
    Rails.application.eager_load!
    models = ApplicationRecord.descendants.select { it.include?(Eventable) && it.name }
    declared = models.flat_map { |model| model.declared_acts.filter_map { |verb, act| "#{model.event_prefix}_#{verb}" if act.brings_back } }

    assert_equal WALKED.keys.sort, declared.uniq.sort
  end

  WALKED.each do |action, (made, out)|
    test "brings back the same record, and its earlier entries still reach it: #{action}" do
      record = acting_as(:owner) { instance_exec(&made) }
      earlier = entries_of(record)
      before = whole(record)

      2.times do
        acting_as(:owner) { take_out(record, out) }
        assert_nil fresh(record)
        earlier.each { |event| assert_not_offered event }

        acting_as(:owner) { removal(action).undo }
        assert_equal before, whole(fresh(record)), "not the same record"
        assert_equal :undone, removal(action).undo_state
      end

      # The first entry takes it out again, and that is undone like any other.
      first = earlier.first
      assert_equal :undoable, first.undo_state
      acting_as(:owner) { first.reload.undo }
      assert_nil fresh(record)
      assert_equal :undone, first.undo_state
      acting_as(:owner) { removal(action).undo }
      assert_equal before, whole(fresh(record))
    end

    # One request that made it and took it out, or changed it before: the removal's undo runs first, and brings it back.
    test "undoes with its removal what was done to it before: #{action}" do
      record = acting_as(:owner) { instance_exec(&made) }
      acting_as(:owner) { take_out(record, out) }
      request = entries_of(record)
      ids = request.map(&:id)

      assert_equal [ :undoable ], Event.undo_states(request, ignoring: ids).values.uniq
      acting_as(:owner) { Event.undo_together(request) }
      assert_nil fresh(record), "it was made in that request, so nothing is left of it"
    end

    test "offers no entry of a record that is gone, and says so when asked: #{action}" do
      record = acting_as(:owner) { instance_exec(&made) }
      # As an older version left it: the row away, and no standing removal among its events.
      ActiveRecord::Base.connection.disable_referential_integrity { record.class.where(id: record.id).delete_all }

      entries_of(record).each { |event| assert_not_offered event }
    end

    test "is brought back by whoever may: #{action}" do
      record = acting_as(:owner) { instance_exec(&made) }
      acting_as(:owner) { take_out(record, out) }

      %i[ agent unattended ].each do |presence|
        assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence) do
          acting_as(presence) { removal(action).undo(prov: "observado", source: "SRC-0901") }
        end
        assert_nil fresh(record), presence
      end
      acting_as(:relay) { removal(action).undo }
      assert fresh(record)
    end
  end

  test "takes no removal that came before an entry for the one that brings its record back" do
    artifact = acting_as(:owner) { instance_exec(&WALKED.fetch("artifact_removed").first) }
    acting_as(:owner) { fresh(artifact).remove }
    acting_as(:owner) { removal("artifact_removed").undo }
    removed, back = entries_of(artifact).last(2)
    assert_equal %w[ artifact_removed artifact_written ], [ removed.action, back.action ]
    ActiveRecord::Base.connection.disable_referential_integrity { Artifact.where(id: artifact.id).delete_all }

    assert_nil Event.undo_states([ back ], ignoring: [ removed.id, back.id ]).fetch(back.id)
    assert_equal :record_gone, back.undo_refusal(ignoring: [ removed.id, back.id ])
  end

  AGENTS.each do |action|
    %i[ agent unattended ].each do |presence|
      test "is brought back by the #{presence} that took it out: #{action}" do
        provenance = { prov: "observado", source: "SRC-0901" }
        made, out = WALKED.fetch(action)
        record = acting_as(presence) { instance_exec(&made) }
        before = whole(record)

        acting_as(presence) { fresh(record).public_send(out, **provenance) }
        acting_as(presence) { removal(action).undo(**provenance) }
        assert_equal before, whole(fresh(record))
      end
    end
  end

  # A method that destroys its own record says what its undo is: the record again, or nothing (irreversible).
  test "reads from the source every method that takes a record out" do
    never = %w[ conversation.rb extension/removable.rb ]
    models = Rails.root.join("app/models")
    destroying = [ models, *Rails.root.glob("extensions/*/app/models") ].flat_map { it.glob("**/*.rb") }.select { it.read.match?(/^\s+(self\.)?(destroy!?|delete)$/) }

    assert_operator destroying.size, :>, never.size
    silent = destroying.reject { it.read.include?("brings_back: true") }.map { it.relative_path_from(models).to_s }
    assert_equal never, silent.sort
  end

  private
    def clone_folder = @clones.join("site").tap { |folder| remote_with_clone(folder) unless folder.exist? }.to_s

    def take_out(record, out) = out.is_a?(Proc) ? instance_exec(fresh(record), &out) : fresh(record).public_send(out)

    def with_orders(&)
      write_records
      with_packages { turn_on("pedidos_demo") && yield }
    end

    def fresh(record) = record.class.find_by(id: record.id)

    def entries_of(record) = Event.where(eventable_type: record.class.name, eventable_id: record.id).order(:id).to_a

    def removal(action) = Event.where(action:).order(:id).last

    # The record as he knows it: its row, but the times, and the people on it.
    def whole(record)
      record.reload.attributes.except("created_at", "updated_at").merge("people" => record.try(:people)&.pluck(:slug))
    end

    def assert_not_offered(event)
      assert_not_equal :undoable, event.undo_state, event.action
      assert_raises(Event::Undoable::Refused, event.action) { acting_as(:owner) { Event.find(event.id).undo } }
    end
end
