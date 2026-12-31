require "test_helper"

# The structural gate × presence (D-04, D-06, D-10; ADR-0003 class 3). Adding, revising, closing and removing a goal or
# a project, and declaring its progress, are the owner's: in his session, or relayed by an agent with his words. An
# agent alone, or the system, is sent to the gate; nobody present is refused. Deliverables are not structural: anyone
# present adds and revises them, an agent stating its provenance, and their state is a fact anyone records.
class PlanningPresenceTest < ActiveSupport::TestCase
  include TaskTestHelper

  ALL = %i[ owner agent relay unattended system ].freeze
  OWNER = %i[ owner relay ].freeze

  # method => [ the call, who may make it ]
  METHODS = {
    add_goal: [ ->(_) { Goal.add(title: "Vender para cafés") }, OWNER ],
    add_project: [ ->(_) { goals(:produtores).add_project(title: "Feira de produtores") }, OWNER ],
    revise_goal: [ ->(_) { goals(:produtores).revise(title: "Produtores da região") }, OWNER ],
    close_project: [ ->(_) { projects(:acordos).revise(status: "finalizado") }, OWNER ],
    remove_project: [ ->(_) { projects(:ponto_novo).remove(reason: "fica para o ano que vem") }, OWNER ],
    declare_progress: [ ->(_) { goals(:produtores).declare_progress(20) }, OWNER ],
    retract_progress: [ ->(_) { goals(:sem_sustos).retract_progress }, OWNER ],
    add_deliverable: [ ->(p) { projects(:acordos).add_deliverable(title: "Feira de janeiro", **p) }, %i[ owner agent relay system ] ],
    revise_deliverable: [ ->(p) { deliverables(:contratos).revise(weight: 4, **p) }, %i[ owner agent relay system ] ],
    mark_deliverable: [ ->(p) { deliverables(:contratos).mark("em-andamento", **p) }, ALL ]
  }.freeze

  METHODS.each do |method, (call, allowed)|
    ALL.each do |who|
      if allowed.include?(who)
        test "lets #{who} #{method}" do
          acting_as(who) { instance_exec(provenance_of(who), &call) }
          event = Event.order(:id).last

          assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote] ], [ event.presence, event.quote ]
          assert_equal (provenance_of(who)[:prov] || (who == :system ? "sistema" : "declarado")), event.prov
        end
      else
        test "refuses #{method} from #{who}" do
          before = [ Goal, Project, Deliverable, ProgressDeclaration ].to_h { [ it, it.order(:id).map(&:attributes) ] }

          error = assert_raises(Brain::Error) { acting_as(who) { instance_exec(provenance_of(who), &call) } }

          assert_kind_of (who == :unattended ? Brain::Error::ForbiddenPresence : Brain::Error::GateRequired), error
          assert_equal before, before.keys.to_h { [ it, it.order(:id).map(&:attributes) ] }
          assert_empty PlanChange.all
          assert_empty Event.all
        end
      end
    end
  end

  # The approval each change keeps: the owner's session, or the relaying agent with the owner's words.
  test "keeps the owner's approval, and the quote when an agent relays it" do
    acting_as(:owner) { goals(:produtores).revise(title: "Produtores da região") }
    acting_as(:relay) { goals(:produtores).revise(status: "congelado", reason: "o dono pediu uma pausa") }

    in_session, relayed = PlanChange.chronologically.to_a
    assert_equal [ "owner", nil, false ], [ in_session.approval_presence, in_session.approval_quote, in_session.relayed? ]
    assert_equal [ "agent", "pode registrar", "claude-code", true ],
      [ relayed.approval_presence, relayed.approval_quote, relayed.approval_actor, relayed.relayed? ]
    assert_equal({ "presence" => "agent", "quote" => "pode registrar", "actor" => "claude-code" },
      goals(:produtores).events.order(:id).last.particulars["approval"])
  end

  test "words the gate's refusal for the agent" do
    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { projects(:acordos).revise(status: "finalizado") } }

    assert_equal "project_revised: mudar a estrutura do plano (objetivo ou projeto) exige a aprovação do dono, na sessão dele ou repassada com a fala dele",
      error.message
    assert_equal [ "gate_required", 403, 4 ], [ error.code, error.status, error.exit_code ]
  end

  # test_brain.py::PlanAddTests::test_edit_nightly_refuses: not even a deliverable at night.
  test "refuses a deliverable's change at night, and records its state" do
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { deliverables(:contratos).revise(title: "x", prov: "observado") } }

    acting_as(:unattended) { deliverables(:contratos).mark("feito", prov: "observado", source: "SRC-0001") }
    assert deliverables(:contratos).reload.done?
  end

  test "refuses a structural change even when it is recorded on its own" do
    assert_raises(Brain::Error::GateRequired) do
      acting_as(:agent) { goals(:produtores).record_structure(:revised, diff: "GOAL-92 editado", reason: "forjado") }
    end
    assert_empty PlanChange.all
  end
end
