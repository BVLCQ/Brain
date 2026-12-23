require "test_helper"

# Every domain method of a task × every presence (AGENTS.md, Testing). The owner acts as himself; an agent relaying
# his words speaks for him; an agent alone states its provenance, and a source for a fact; an unattended run never
# does what needs the owner (D-10); the system's own steps declare `sistema`. On top of it, the autonomy policy
# (ADR-0003): an agent alone or an unattended run closes only on a hard signal, and drops or reopens never.
class Task::PresenceTest < ActiveSupport::TestCase
  include TaskTestHelper

  ALL = %i[ owner agent relay unattended system ].freeze

  # method => [ fixture, the call, who may make it ]
  METHODS = {
    open: [ nil, ->(_, p) { Task.open(title: "Assar o pão de teste", **p) }, ALL ],
    edit: [ :forno, ->(task, p) { task.edit(title: "Conferir o forno", **p) }, ALL ],
    close: [ :forno, ->(task, p) { task.close(how: "feito", evidence: evidences(:forno_conferido), **p) }, ALL ],
    close_without_evidence: [ :forno, ->(task, p) { task.close(how: "feito", **p) }, %i[ owner relay system ] ],
    drop: [ :forno, ->(task, p) { task.drop(reason: "não precisa", **p) }, %i[ owner relay system ] ],
    reopen: [ :farinha, ->(task, p) { task.reopen(reason: "faltou", **p) }, %i[ owner relay system ] ],
    park: [ :forno, ->(task, p) { task.park(**p) }, %i[ owner relay ] ],
    unpark: [ :centeio, ->(task, p) { task.unpark(**p) }, %i[ owner relay ] ],
    set_due: [ :forno, ->(task, p) { task.set_due("2026-12-21", **p) }, %i[ owner relay system ] ],
    suggest_due: [ :orcamento_forno, ->(task, p) { task.suggest_due("2026-12-21", reason: "a lenha chega no dia 20", **p) }, %i[ agent unattended ] ],
    confirm_due: [ :orcamento_forno, ->(task, p) { task.confirm_due(**p) }, %i[ owner relay ] ],
    clear_due: [ :forno, ->(task, p) { task.clear_due(**p) }, %i[ owner relay system ] ],
    clear_suggested_due: [ :orcamento_forno, ->(task, p) { task.clear_due(**p) }, ALL ],
    add_blocker: [ :forno, ->(task, p) { task.add_blocker(tasks(:das), **p) }, ALL ],
    remove_blocker: [ :forno_novo, ->(task, p) { task.remove_blocker(tasks(:orcamento_forno), **p) }, ALL ],
    involve: [ :forno, ->(task, p) { task.involve("heitor-demo", **p) }, ALL ],
    uninvolve: [ :cardapio, ->(task, p) { task.uninvolve("marina-demo", **p) }, ALL ],
    add_note: [ :forno, ->(task, p) { task.add_note("Pedir lenha.", **p) }, ALL ],
    remove_note: [ :forno, ->(task, p) { task.remove_note(task_notes(:forno_rachadura), **p) }, ALL ]
  }.freeze

  # What an agent alone is refused with where it needs the owner or a hard signal (ADR-0003); everywhere else, an
  # unattended run gets `forbidden_presence` and an agent a `validation`.
  GATED = %i[ close_without_evidence drop reopen set_due clear_due ].product([ :agent ]) + [ [ :close_without_evidence, :unattended ] ]

  METHODS.each do |method, (fixture, call, allowed)|
    ALL.each do |who|
      if allowed.include?(who)
        test "lets #{who} #{method}" do
          result = acting_as(who) { instance_exec(fixture && tasks(fixture), provenance_of(who), &call) }
          event = (fixture ? tasks(fixture) : result).events.order(:id).last

          assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote] ], [ event.presence, event.quote ]
          assert_equal (provenance_of(who)[:prov] || (who == :system ? "sistema" : "declarado")), event.prov
        end
      else
        test "refuses #{method} from #{who}" do
          before = fixture && tasks(fixture).attributes

          error = assert_raises(Brain::Error) { acting_as(who) { instance_exec(fixture && tasks(fixture), provenance_of(who), &call) } }

          assert_kind_of refusal_for(method, who), error
          assert_equal before, tasks(fixture).reload.attributes if fixture
          assert_empty Event.all
        end
      end
    end
  end

  test "refuses an agent's fact without a source and its change without a provenance" do
    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { tasks(:forno).close(prov: "observado") }
      assert_raises(Brain::Error::Validation) { tasks(:forno).edit(title: "Conferir o forno") }
      tasks(:forno).reload.edit(title: "Conferir o forno", prov: "observado")
    end

    assert_equal %w[ task_updated ], Event.pluck(:action)
  end

  private
    def refusal_for(method, who)
      if GATED.include?([ method, who ])
        Brain::Error::GateRequired
      elsif who == :unattended
        Brain::Error::ForbiddenPresence
      else
        Brain::Error::Validation
      end
    end
end
