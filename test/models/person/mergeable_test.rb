require "test_helper"

# Merging two records of one person (Brain 2's state._merge_person, fold.rb:100-116), the owner's act with its undo
# (spec/02 §4, ADR-0003). The fixtures: Marina-demo and Heitor-demo are both on TASK-0908, both answer to Chef-demo,
# and Marina-demo decided DEC-0901, is cited by two documents and leads PROJ-92. Here Marina-demo merges into Heitor-demo.
class Person::MergeableTest < ActiveSupport::TestCase
  setup do
    @marina_demo, @heitor_demo = people(:marina_demo), people(:heitor_demo)
    @task = acting_as(:owner) { Task.open(title: "Provar o panetone da vitrine", owner: "marina-demo") }
  end

  test "moves every reference to the survivor, turns the duplicate's names into aliases and fills the survivor's blanks" do
    acting_as(:owner) { @marina_demo.merge(into: "heitor-demo", reason: "mesma pessoa") }

    assert_equal @heitor_demo, @marina_demo.reload.merged_into
    assert_equal @heitor_demo, @task.reload.owner
    assert_equal @heitor_demo, projects(:cardapio_natal).reload.owner
    assert_equal [ @heitor_demo.id ], Involvement.where(task: tasks(:cardapio)).pluck(:person_id), "the survivor already sat on TASK-0908: the duplicate's row goes"
    assert_includes decisions(:forno_lenha).reload.decided_by, @heitor_demo
    assert_equal 2, ArtifactPerson.where(person: @heitor_demo).count
    assert_equal 0, [ Involvement, Decider, ArtifactPerson ].sum { it.where(person: @marina_demo).count }

    assert_equal %w[ Chef-demo Marina-demo marina-demo@example.com Mari-demo ].sort, @heitor_demo.reload.aliases.map(&:name).sort
    assert_equal [ "Chef-demo" ], @marina_demo.reload.aliases.map(&:name), "an alias the survivor already had stays behind with the merged row"
    assert_equal "marina-demo@example.com", @heitor_demo.email
    assert_equal "equipe", @heitor_demo.relation, "a field the survivor has is kept"
  end

  test "keeps a name past the alias limit off the survivor's aliases, still resolving it, so Apelidos keeps working" do
    email = "#{"a" * 240}@example.com"
    duplicate = acting_as(:owner) { Person.add(name: "Heitor-demo Padeiro", slug: "heitor-demo-2", email:) }
    acting_as(:owner) { duplicate.merge(into: @heitor_demo) }

    assert_not_includes @heitor_demo.reload.aliases.map(&:name), email
    assert_equal @heitor_demo, Person.resolve(email), "the merged row still answers for its e-mail"
    acting_as(:owner) { @heitor_demo.revise(aliases: @heitor_demo.aliases.map(&:name) + [ "Mestre-demo" ]) }
    assert_includes @heitor_demo.reload.aliases.map(&:name), "Mestre-demo"
  end

  test "resolves the duplicate's slug, names and aliases to the survivor" do
    acting_as(:owner) { @marina_demo.merge(into: @heitor_demo) }

    [ "marina-demo", "Marina-demo", "Mari-demo", "@marina-demo", "marina-demo@example.com" ].each do |name|
      assert_equal @heitor_demo, Person.resolve(name), name
    end
    assert_equal @heitor_demo, Person.resolve("Chef-demo"), "the ambiguous alias now names one person"
  end

  test "records one owner act on the survivor with exactly what moved" do
    event = acting_as(:owner) { @marina_demo.merge(into: @heitor_demo, reason: "mesma pessoa") }.events.sole

    assert_equal "person_merged", event.action
    assert_equal [ "marina-demo", "heitor-demo", "mesma pessoa" ], event.particulars.values_at("from", "into", "reason")
    assert_equal [ @task.id ], event.particulars["tasks"]
    assert_equal({ "dropped" => [ tasks(:cardapio).id ] }, event.particulars["involvements"])
    assert_equal({ "email" => "marina-demo@example.com" }, event.particulars["filled"])
  end

  test "takes the merge back to equality: every reference, alias, field and name the resolver knows" do
    before = world

    merged = acting_as(:owner) { @marina_demo.merge(into: @heitor_demo) }
    assert_not_equal before, world
    acting_as(:owner) { Event.find(merged.events.sole.id).undo }

    assert_equal before, world
    assert_nil @marina_demo.reload.merged_into
    assert_equal %w[ person_merged person_unmerged ], @heitor_demo.events.order(:id).map(&:action)
  end

  test "merges again when the unmerge is undone, and takes it back again" do
    before = world
    acting_as(:owner) { @marina_demo.merge(into: @heitor_demo) }
    merged = world

    unmerge = acting_as(:owner) { @heitor_demo.events.sole.undo }.sole
    assert_equal before, world
    acting_as(:owner) { unmerge.undo }
    assert_equal merged.except(:aliases), world.except(:aliases), "the redo moves everything again (re-added aliases are new rows)"
    assert_equal @heitor_demo, @marina_demo.reload.merged_into
  end

  test "leaves what moved again since where it went" do
    acting_as(:owner) { @marina_demo.merge(into: @heitor_demo) }
    @task.update_columns(owner_id: people(:sonia_demo).id) # another change of the task, outside the merge

    acting_as(:owner) { @heitor_demo.events.sole.undo }

    assert_equal people(:sonia_demo), @task.reload.owner
    assert_equal @marina_demo, projects(:cardapio_natal).reload.owner
  end

  test "refuses to undo the merge once the survivor changed after it (the stack rule)" do
    acting_as(:owner) do
      @marina_demo.merge(into: @heitor_demo)
      @heitor_demo.revise(role: "padeiro-chefe e confeiteiro")
    end

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { @heitor_demo.events.where(action: "person_merged").sole.undo } }
    assert_equal @heitor_demo, @marina_demo.reload.merged_into
  end

  test "keeps the owner's profile fields when a duplicate of the owner merges into him, and his tasks his" do
    duplicate = acting_as(:owner) { Person.add(name: "Você (demo)", slug: "voce-2", role: "padeiro", email: "voce-demo@example.com") }

    acting_as(:owner) { duplicate.merge(into: "eu") }

    owner = people(:voce).reload
    assert_equal [ "sócio-padeiro", nil ], [ owner.role, owner.email.presence ]
    assert_includes owner.aliases.map(&:name), "voce-demo@example.com"
  end

  test "refuses the owner as the duplicate, a person with themselves, and one already merged" do
    acting_as(:owner) do
      assert_refused(/não se unifica em ninguém/) { people(:voce).merge(into: @heitor_demo) }
      assert_refused(/ela mesma/) { @marina_demo.merge(into: "marina-demo") }
      @marina_demo.merge(into: @heitor_demo)
      assert_refused(/já foi unificada em heitor-demo/) { @marina_demo.reload.merge(into: people(:caio_demo)) }
      # A merged slug resolves to its survivor.
      assert_refused(/ela mesma/) { @heitor_demo.merge(into: "marina-demo") }
    end
  end

  test "refuses a name that is nobody, or more than one person" do
    acting_as(:owner) do
      assert_raises(Brain::Error::NotFound) { @marina_demo.merge(into: "ninguém-demo") }
      assert_raises(Brain::Error::Ambiguous) { people(:caio_demo).merge(into: "Chef-demo") }
    end
    assert_nil @marina_demo.reload.merged_into
  end

  test "lets the owner and an agent relaying his words merge, and refuses an agent alone and an unattended run" do
    assert acting_as(:relay) { @marina_demo.merge(into: @heitor_demo) }
    acting_as(:owner) { @heitor_demo.events.sole.undo }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { @marina_demo.reload.merge(into: @heitor_demo, **provenance_of(:agent)) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { @marina_demo.merge(into: @heitor_demo, **provenance_of(:unattended)) } }
    assert_nil @marina_demo.reload.merged_into
  end

  test "refuses an agent alone undoing a merge, since unmerging is the owner's act too" do
    acting_as(:owner) { @marina_demo.merge(into: @heitor_demo) }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { @heitor_demo.events.sole.undo(prov: "observado") } }
    assert_equal @heitor_demo, @marina_demo.reload.merged_into
  end

  test "counts what a merge would move, for the owner's dialog" do
    preview = @marina_demo.merge_preview("heitor-demo")

    assert_equal [ 1, 1, 1, 2, 1 ], preview.values_at(:tasks, :involvements, :decisions, :documents, :projects)
    assert_equal [ "Marina-demo", "Mari-demo", "marina-demo@example.com" ], preview[:aliases]
  end

  private
    def world
      { people: Person.order(:id).map { [ it.slug, it.name, it.role, it.relation, it.email.presence, it.merged_into_id ] },
        aliases: PersonAlias.order(:id).pluck(:id, :person_id, :name),
        tasks: Task.order(:id).pluck(:id, :owner_id, :list), projects: Project.order(:id).pluck(:id, :owner_id),
        involvements: Involvement.pluck(:task_id, :person_id).sort, deciders: Decider.pluck(:decision_id, :person_id).sort,
        artifact_people: ArtifactPerson.pluck(:artifact_id, :person_id).sort,
        resolved: [ "Mari-demo", "marina-demo@example.com", "Heitor-demo" ].map { Person.candidates_for(it).map(&:slug) } }
    end

    def assert_refused(message, &block)
      error = assert_raises(Brain::Error::Validation, &block)
      assert_match message, error.message
    end
end
