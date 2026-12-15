require "test_helper"

# Every domain method of proposals and questions × every presence (AGENTS.md, Testing). Owner acts (accept, reject,
# reopen a proposal; answer and retract an answer) take the owner in person or relayed, send an agent alone or the
# system to the gate, and refuse Auto-sync (D-10). Only an agent asks and applies; Auto-sync never drops (Brain 2's
# `ask drop` needs someone present).
class ReviewPresenceTest < ActiveSupport::TestCase
  include TaskTestHelper

  ALL = %i[ owner agent relay unattended system ].freeze
  OWNER = %i[ owner relay ].freeze
  AGENT = %i[ agent unattended system ].freeze

  # method => [the call, the presences it lets through, the refusal for the others]
  METHODS = {
    propose: [ ->(p) { Proposal.propose(kind: "outro", summary: "Trocar o fornecedor", **p) }, ALL ],
    accept: [ ->(p) { proposals(:vitrine_no_plano).accept(**p) }, OWNER, :gate ],
    reject: [ ->(p) { proposals(:vitrine_no_plano).reject(reason: "não", **p) }, OWNER, :gate ],
    expire: [ ->(p) { proposals(:vitrine_no_plano).expire(reason: "adiada", **p) }, ALL ],
    reopen_proposal: [ ->(p) { proposals(:fechar_forno_rejeitada).reopen(reason: "voltou", **p) }, OWNER, :gate ],
    ask: [ ->(p) { Question.ask(text: "Quem entrega a manteiga?", **p) }, AGENT, Brain::Error::Validation ],
    respond: [ ->(p) { questions(:empreiteiro).respond(answer: "caio-demo", **p) }, OWNER, :gate ],
    retract_answer: [ ->(p) { questions(:farinha_centeio).retract_answer(reason: "errei", **p) }, OWNER, :gate ],
    apply: [ ->(p) { questions(:farinha_centeio).apply(how: "anotado", **p) }, AGENT, Brain::Error::Validation ],
    drop: [ ->(p) { questions(:empreiteiro).drop(reason: "resolvido", **p) }, ALL - [ :unattended ], Brain::Error::ForbiddenPresence ],
    reopen_question: [ ->(p) { questions(:domingo_natal).reopen(reason: "voltou", **p) }, ALL - [ :unattended ], Brain::Error::ForbiddenPresence ],
    reply: [ ->(p) { questions(:empreiteiro).reply("Qual reunião?", **p) }, ALL ]
  }.freeze

  METHODS.each do |method, (call, allowed, refusal)|
    ALL.each do |who|
      if who.in?(allowed)
        test "lets #{who} #{method}" do
          acting_as(who) { instance_exec(provenance_of(who), &call) }
          event = Event.order(:id).last

          assert_includes %w[ Proposal Question ], event.eventable_type
          assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote] ], [ event.presence, event.quote ]
        end
      else
        test "refuses #{method} to #{who}, recording nothing" do
          expected = if refusal == :gate
            who == :unattended ? Brain::Error::ForbiddenPresence : Brain::Error::GateRequired
          else
            refusal
          end

          assert_raises(expected) { acting_as(who) { instance_exec(provenance_of(who), &call) } }
          assert_empty Event.all
        end
      end
    end
  end

  test "declares Brain 2's fact and night-forbidden types" do
    assert_equal [ %w[ opened ], %w[ asked ] ], [ Proposal.fact_verbs, Question.fact_verbs ]
    assert_equal %w[ accepted rejected reopened ], Proposal.owner_act_verbs.sort
    assert_equal %w[ answer_retracted answered dropped reopened ], Question.owner_act_verbs.sort
  end
end
