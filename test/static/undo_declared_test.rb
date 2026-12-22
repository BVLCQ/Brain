require "test_helper"

# The undo registry (ADR-0003, E-11, D-07): every verb a Core model records is declared with its class, and every
# autonomous change, owner act and door declares its inverse or why it is irreversible. The verbs are read from the
# source, so a new `track_event` without its declaration fails here. Extensions declare theirs in the command catalog,
# where the loader refuses a writing command without its undo (spec/11 R11).
class UndoDeclaredTest < ActiveSupport::TestCase
  # Undo is the one command that is its own inverse: the undo of an undo is the same command on the event the undo
  # recorded (a redo), so the history reads both ways (spec/03 §1, E-11). No other command may name itself.
  SELF_INVERSE = %w[ events.undo ].freeze

  MODELS = Rails.root.join("app/models")

  test "declares the class of every verb the Core records" do
    undeclared = recorded.reject { |model, verb| model.declared_acts.key?(verb) }

    assert_empty undeclared.map { "#{it.first.event_prefix}_#{it.last}" }, "Declare each verb with `acts` (Eventable)"
  end

  test "declares the inverse, or why there is none, of every autonomous change, owner act and door" do
    missing = recorded.filter_map do |model, verb|
      act = model.declared_acts.fetch(verb)
      "#{model.event_prefix}_#{verb}" if act.kind != "fact" && act.undo.nil? && act.irreversible.blank?
    end

    assert_empty missing
  end

  test "declares only verbs the model records" do
    stale = recorded.map(&:first).uniq.flat_map { |model| (model.declared_acts.keys - recorded.filter_map { |m, verb| verb if m == model }).map { "#{model}##{it}" } }

    assert_empty stale
  end

  # The same rule for the commands (spec/03 §1, R11, D-07): a command that writes names its inverse, a command of the
  # catalog, or says why it has none. Declaration refuses one that does neither; this reads the catalog as served. P3-05
  # adds the link to the model's `acts`, and P3-16 the round trip through `Event#undo` for every inverse.
  test "declares, for every command that writes, an inverse that is a command that writes, or why it has none" do
    entries = Brain::Commands::Catalog.entries.reject { it.kind == "read" }
    names = entries.map(&:name)
    assert_equal SELF_INVERSE, entries.select { it.inverse == it.name }.map(&:name), "only undo is its own inverse"

    assert_not_empty entries
    entries.each do |entry|
      assert_equal 1, [ entry.inverse, entry.irreversible ].count(&:present?), "#{entry.name}: an inverse, or why not, and not both"
      assert_includes names, entry.inverse, "#{entry.name}: its inverse is not a command that writes" if entry.inverse
      assert_not_equal entry.name, entry.inverse, entry.name unless entry.name.in?(SELF_INVERSE)
    end
  end

  test "declares no inverse for a command that only reads" do
    Brain::Commands::Catalog.entries.select { it.kind == "read" }.each do |entry|
      assert_nil entry.inverse, entry.name
      assert_nil entry.irreversible, entry.name
    end
  end

  test "reads the verbs from the source, those recorded through a helper included" do
    assert_includes recorded, [ Task, "closed" ]
    assert_includes recorded, [ Task, "due_confirmed" ]
    assert_includes recorded, [ Task, "merged" ]
    assert_includes recorded, [ Original, "captured" ]
    assert_includes recorded, [ Approval, "granted" ]
    assert_includes recorded, [ Extension, "removed" ]
    # A namespaced model's verbs are its own, not its namespace's (`doors/attempt.rb` → Doors::Attempt).
    assert_includes recorded, [ Doors::Attempt, "succeeded" ]
    assert_includes recorded, [ Doors::Attempt, "failed" ]
    assert_includes recorded, [ Goal, "added" ]
    assert_includes recorded, [ Project, "added" ]
    %w[ revised removed progress_declared progress_retracted ].each do |verb|
      assert_includes recorded, [ Goal, verb ]
      assert_includes recorded, [ Project, verb ]
    end
    assert_operator recorded.size, :>, 40
  end

  test "refuses a declaration without its undo, with two, or of an unknown class" do
    model = Class.new(ApplicationRecord) { self.table_name = "tasks"; include Eventable }

    assert_raises(ArgumentError) { model.acts :sold, as: :owner_act }
    assert_raises(ArgumentError) { model.acts :sold, as: :door, undo: ->(_event) { }, irreversible: "vendido" }
    assert_raises(ArgumentError) { model.acts :sold, as: :autonomous, undo: proc { } }
    assert_raises(ArgumentError) { model.acts :sold, as: :read }
    assert_empty model.declared_acts

    model.acts :sold, as: :owner_act, irreversible: "o pão já foi comido"
    model.acts :baked, as: :fact
    assert_equal %w[ baked sold ], model.declared_acts.keys.sort
    assert_equal %w[ sold ], model.owner_act_verbs
  end

  private
    # [model, verb] for each `track_event :verb`, and for each `helper :verb` where `def helper(verb, …)` passes its
    # verb on to track_event (Task::Dueable#change_due, PlanNode#record_structure), wherever the helper is defined.
    # The model is the file's, every model that includes it for a concern (PlanNode: Goal and Project), unless the
    # call names a record of another (`deliverable.track_event` in Project, `project.record_structure` in Goal).
    def recorded
      @recorded ||= sources.flat_map do |path, source|
        models = models_of(path)
        calls = source.scan(/(?:\b(\w+)\.)?(?:#{[ "track_event", *helpers ].join("|")})[ (]:(\w+)/)

        calls.flat_map { |receiver, verb| (eventable(receiver)&.then { [ it ] } || models).map { [ it, verb ] } }
      end.uniq
    end

    def sources
      @sources ||= MODELS.glob("**/*.rb").to_h { [ it, it.read ] }
    end

    # The methods that take a verb and pass it on to track_event.
    def helpers
      @helpers ||= sources.values.flat_map do |source|
        source.scan(/def (\w+)\(verb\b(.*?)(?=^\s*def |\z)/m).filter_map { |name, body| name if body.match?(/\btrack_event[ (]verb\b/) }
      end.uniq
    end

    def models_of(path)
      constant = constant_of(path)
      if constant.is_a?(Class)
        [ constant ]
      else
        # A concern, under concerns/ or beside its model (Extension::Switchable): every Core model that includes it.
        core_models.select { it.include?(constant) }
      end
    end

    # The Core's models with events, each the constant its file defines.
    def core_models
      @core_models ||= sources.keys.filter_map { constant_of(it) }.uniq.select { it.is_a?(Class) && it.include?(Eventable) }
    end

    # The constant a model file defines (Zeitwerk's rule: the path is the name), a top-level model's
    # (`task.rb` → Task) or a namespaced one's (`doors/attempt.rb` → Doors::Attempt); a concern under concerns/ is
    # named without that folder (`concerns/eventable.rb` → Eventable).
    def constant_of(path)
      path.relative_path_from(MODELS).to_s.delete_prefix("concerns/").delete_suffix(".rb").camelize.constantize
    end

    def eventable(receiver)
      receiver&.camelize&.safe_constantize.then { it if it.is_a?(Class) && it.include?(Eventable) }
    end
end
