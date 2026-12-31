require "test_helper"

# Duplicates (G-08), ported from Brain 2's DupesTests: opening refuses a near-duplicate unless its candidates were
# judged, a pair judged different leaves the scan, and a duplicate merges into the task that stays and comes back.
class Task::DuplicableTest < ActiveSupport::TestCase
  include TaskTestHelper, DeciderLock

  ALL = %i[ owner agent relay unattended system ].freeze
  SYSTEMONE = "https://inference.hindsight.vectorize.io/v1/systemone"

  # test_open_refuses_near_duplicate_until_forced: refused with the candidates, and nothing written.
  test "refuses to open a task too like an open one, with the candidates" do
    error = assert_raises(Brain::Error::DuplicateSuspected) do
      acting_as(:owner) { Task.open(title: "Conferir o forno a lenha de novo", people: [ "heitor-demo" ]) }
    end

    assert_equal [ 409, 2 ], [ error.status, error.exit_code ]
    assert_equal [ { code: "TASK-0901", title: "Conferir o forno a lenha", status: "aberta", list: "mine", score: 0.76,
      why: [ "título: confe, forno, lenha" ] } ], error.details[:candidates]
    assert_match "possível tarefa duplicada — nada gravado: TASK-0901 (aberta) · Conferir o forno a lenha · 0.76", error.message
    assert_equal 8, Task.count
    assert_empty Event.all
    assert_equal "TASK-0001", acting_as(:owner) { Task.open(title: "Pedir lenha") }.code
  end

  # P4-15: an agent is told of the param that takes its judgement; the owner's form has no such field.
  test "words the way out for who asked: the param for an agent, the title for the owner on a page" do
    said = %i[ owner agent relay unattended ].index_with do |who|
      acting_as(who) { assert_raises(Brain::Error::DuplicateSuspected) { Task.open(title: "Conferir o forno a lenha", prov: "observado", source: "SRC-0904") }.message }
    end

    assert_match(/se for outra, mude o título para dizer o que a distingue\z/, said[:owner])
    assert_no_match(/not_duplicate_of/, said[:owner])
    said.except(:owner).each { |who, words| assert_match(/repita com os códigos das candidatas em not_duplicate_of\z/, words, who) }
  end

  test "opens a task listed as judged, and records the judgement" do
    task = acting_as(:owner) { Task.open(title: "Conferir o forno a lenha de novo", not_duplicate_of: [ "A-0901" ]) }

    assert_equal [ tasks(:forno) ], task.duplicate_pairs.map(&:other)
    assert_equal "julgada diferente ao abrir", task.duplicate_pairs.sole.reason
    assert_equal [ "TASK-0901" ], task.events.sole.particulars["not_duplicate_of"]
  end

  test "still refuses a strong candidate left off the list" do
    acting_as(:owner) { Task.open(title: "Conferir o forno a lenha", not_duplicate_of: [ tasks(:forno) ]) }

    error = assert_raises(Brain::Error::DuplicateSuspected) do
      acting_as(:owner) { Task.open(title: "Conferir o forno a lenha", not_duplicate_of: [ "TASK-0901" ]) }
    end
    assert_equal %w[ TASK-0001 ], error.details[:candidates].pluck(:code)

    task = acting_as(:owner) { Task.open(title: "Conferir o forno a lenha", not_duplicate_of: %w[ TASK-0901 TASK-0001 ]) }
    assert_equal %w[ TASK-0001 TASK-0901 ], task.duplicate_pairs.map { it.other.code }.sort
  end

  test "refuses a judged task that does not exist, and writes nothing" do
    assert_raises(ActiveRecord::RecordNotFound) do
      acting_as(:owner) { Task.open(title: "Conferir o forno a lenha de novo", not_duplicate_of: [ "TASK-0999" ]) }
    end

    assert_equal 8, Task.count
    assert_empty DuplicatePair.where.not(id: duplicate_pairs(:encomenda_not_orcamento))
  end

  # A task closed in the last 30 days counts ("já foi feito"); one dropped never does.
  test "compares with tasks closed in the last 30 days, never dropped ones" do
    assert_raises(Brain::Error::DuplicateSuspected) { acting_as(:owner) { Task.open(title: "Comprar mais farinha de trigo") } }
    closures(:farinha).update!(closed_on: Date.new(2026, 11, 14))
    assert_raises(Brain::Error::DuplicateSuspected) { acting_as(:owner) { Task.open(title: "Comprar mais farinha de trigo") } }
    closures(:farinha).update!(closed_on: Date.new(2026, 11, 13))

    acting_as(:owner) do
      assert Task.open(title: "Comprar mais farinha de trigo")
      assert Task.open(title: "Trocar a vitrine")
    end
  end

  test "lists similar tasks best first, at most five" do
    acting_as(:owner) do
      %w[ hoje amanhã sexta sábado domingo ].each { Task.open(title: "Conferir o forno a lenha #{it}", not_duplicate_of: Task.active.to_a) }
    end

    similar = Task.similar({ title: "Conferir o forno a lenha" })

    assert_equal 5, similar.size
    assert_equal similar.sort_by { [ -it[:score], it[:code] ] }, similar
    assert_equal [ "TASK-0901", 1.0 ], similar.first.values_at(:code, :score)
    assert_empty Task.similar(Task::Similarity::Profile.new(title: "Comprar café"))
  end

  test "scores the same link as a duplicate, whatever the title" do
    tasks(:forno_novo).update!(link: "https://forno.example/pedido/7")

    error = assert_raises(Brain::Error::DuplicateSuspected) do
      acting_as(:owner) { Task.open(title: "Pagar o sinal", link: "https://forno.example/pedido/7") }
    end
    assert_equal [ "mesmo link (https://forno.example/pedido/7)" ], error.details[:candidates].sole[:why]
  end

  # test_scan_not_dup_and_merge_through_proposal: the one that stays takes people, link, due and blockers.
  test "merges a duplicate into the task that stays" do
    dup = open_duplicate
    keep = tasks(:forno)

    acting_as(:owner) { dup.merge(into: keep) }

    assert_equal [ "descartada", keep, "unificada em TASK-0901" ], [ dup.reload.status, dup.duplicate_of, dup.drop_reason ]
    assert dup.merged?
    keep.reload
    assert_equal %w[ caio-demo heitor-demo ], keep.people.map(&:slug).sort
    assert_equal [ "https://forno.example/vistoria", Date.new(2026, 12, 16), false ], [ keep.link, keep.due_on, keep.due_suggested ]
    assert_equal [ tasks(:das) ], keep.blocked_by.to_a
    assert_equal [ keep, tasks(:orcamento_forno) ], tasks(:forno_novo).blocked_by.order(:code).to_a
    assert_equal "unificada com TASK-0001: Conferir a chaminé do forno a lenha", keep.notes.order(:id).last.body
    assert_equal [ "bloqueio passou de TASK-0001 para TASK-0901 (unificadas)", "system" ],
      tasks(:forno_novo).notes.sole.slice(:body, :author).values
    assert_equal %w[ task_merged task_dropped ], Event.where.not(eventable: tasks(:forno_novo)).order(:id).last(2).map(&:action)
    assert_equal({ "from" => "TASK-0001", "people" => %w[ heitor-demo caio-demo ],
      "links_added" => [ %w[ TASK-0904 TASK-0901 ], %w[ TASK-0901 TASK-0902 ] ], "links_removed" => [ %w[ TASK-0001 TASK-0902 ] ] },
      keep.events.find_by(action: "task_merged").particulars.slice("from", "people", "links_added", "links_removed"))
    assert_equal({ "reason" => "unificada em TASK-0901", "duplicate_of" => "TASK-0901", "before" => { "status" => "aberta" } },
      dup.events.find_by(action: "task_dropped").particulars)
  end

  test "renames the task that stays when asked, and keeps the drop reason given" do
    dup = open_duplicate
    acting_as(:owner) { dup.merge(into: "TASK-0901", title: "Conferir o forno e a chaminé", reason: "mesma vistoria") }

    assert_equal "Conferir o forno e a chaminé", tasks(:forno).reload.title
    assert_equal "mesma vistoria", dup.reload.drop_reason
  end

  test "keeps the due of the task that stays unless the duplicate's is firm and earlier, or its own only suggested" do
    {
      [ nil, false, "2026-12-20", false ] => Date.new(2026, 12, 20),
      [ "2026-12-18", false, "2026-12-20", false ] => Date.new(2026, 12, 18),
      [ "2026-12-18", false, "2026-12-16", false ] => Date.new(2026, 12, 16),
      [ "2026-12-18", true, "2026-12-20", false ] => Date.new(2026, 12, 20),
      [ "2026-12-18", false, "2026-12-16", true ] => Date.new(2026, 12, 18),
      [ nil, false, nil, false ] => nil
    }.each do |(keep_due, keep_suggested, dup_due, dup_suggested), expected|
      keep, dup = Task.where(code: %w[ TASK-0901 TASK-0904 ]).order(:code).to_a
      keep.update!(due_on: keep_due, due_suggested: keep_suggested, due_reason: ("a lenha chega" if keep_suggested))
      dup.update!(due_on: dup_due, due_suggested: dup_suggested, due_reason: ("o DAS vence" if dup_suggested))

      acting_as(:owner) do
        dup.merge(into: keep)
        assert_equal [ expected ], [ keep.reload.due_on ], [ keep_due, keep_suggested, dup_due, dup_suggested ].inspect
        dup.unmerge
      end
    end
  end

  test "drops the blocks between the pair itself" do
    acting_as(:owner) { tasks(:forno_novo).merge(into: tasks(:orcamento_forno)) }

    assert_empty tasks(:orcamento_forno).unblocks
    assert_empty tasks(:forno_novo).blocked_by
  end

  test "refuses to merge a task into itself, a missing task, or a task not open" do
    acting_as(:owner) do
      assert_refused("task_merged: informe duas tarefas existentes e diferentes") { tasks(:forno).merge(into: tasks(:forno)) }
      assert_raises(ActiveRecord::RecordNotFound) { tasks(:forno).merge(into: "TASK-0999") }
      assert_refused("task_merged: TASK-0901 e TASK-0906 precisam estar abertas") { tasks(:forno).merge(into: tasks(:farinha)) }
      assert_refused("task_merged: TASK-0907 e TASK-0901 precisam estar abertas") { tasks(:vitrine).merge(into: tasks(:forno)) }
    end

    assert_empty Event.all
  end

  test "undoes a merge, and reopens the duplicate" do
    dup = open_duplicate
    keep = tasks(:forno)
    before = keep.attributes

    acting_as(:owner) do
      dup.merge(into: keep, title: "Conferir o forno e a chaminé")
      dup.unmerge
    end

    assert_equal before.except("updated_at"), keep.reload.attributes.except("updated_at")
    assert_empty keep.people
    assert_empty keep.blocked_by
    assert_equal [ task_notes(:forno_rachadura) ], keep.notes.to_a
    assert_equal [ "aberta", nil, nil ], [ dup.reload.status, dup.duplicate_of, dup.drop_reason ]
    assert_equal [ dup, tasks(:orcamento_forno) ], tasks(:forno_novo).blocked_by.order(:code).to_a
    assert_equal "bloqueio voltou de TASK-0901 para TASK-0001 (unificação desfeita)", tasks(:forno_novo).notes.order(:id).last.body
    assert_equal({ "from" => "TASK-0001", "restored" => %w[ title link due_on due_suggested due_reason ] },
      keep.events.find_by(action: "task_unmerged").particulars)
  end

  # Q3: what was edited after the merge stays as edited.
  test "keeps what was edited after the merge when undoing it" do
    dup = open_duplicate
    keep = tasks(:forno)

    acting_as(:owner) do
      dup.merge(into: keep)
      keep.reload.edit(link: "https://forno.example/outra")
      dup.reload.unmerge
    end

    assert_equal [ "https://forno.example/outra", Date.new(2026, 12, 18) ], [ keep.reload.link, keep.due_on ]
    assert_equal %w[ link ], keep.events.find_by(action: "task_unmerged").particulars["kept"]
  end

  test "refuses to undo a merge once the task is merged into another, and changes neither" do
    dup, first, second = open_duplicate, tasks(:forno), tasks(:das)
    acting_as(:owner) { dup.merge(into: first) }
    acting_as(:owner) { dup.reload.reopen(reason: "não era a mesma") }
    acting_as(:owner) { dup.merge(into: second) }
    held = [ first, second ].map { [ it.reload.attributes, it.notes.pluck(:body) ] }

    error = assert_no_difference -> { Event.count } do
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { first.events.find_by!(action: "task_merged").undo } }
    end
    again, reopened = second.events.find_by!(action: "task_merged"), dup.events.find_by!(action: "task_reopened")
    assert_equal "task_merged: #{dup.code} mudou depois disso, e desfazer agora deixaria a unificação pela metade: TASK-0904 (task_merged, evento #{again.id}), " \
      "#{dup.code} (task_reopened, evento #{reopened.id}). Nada mudou: desfaça antes cada mudança, da mais nova para a mais antiga, e depois isto", error.message
    assert_equal [ second, held ], [ dup.reload.duplicate_of, [ first, second ].map { [ it.reload.attributes, it.notes.pluck(:body) ] } ]

    acting_as(:owner) { second.events.find_by!(action: "task_merged").undo }
    assert dup.reload.open?
  end

  test "refuses to undo a merge that did not happen" do
    acting_as(:owner) do
      assert_refused("task_unmerged: TASK-0901 não foi unificada em outra tarefa") { tasks(:forno).unmerge }
      assert_refused("task_unmerged: TASK-0907 não foi unificada em outra tarefa") { tasks(:vitrine).unmerge }
    end
  end

  test "forgets the task it duplicated on reopening" do
    dup = open_duplicate
    acting_as(:owner) do
      dup.merge(into: tasks(:forno))
      dup.reopen(reason: "era outra vistoria")
    end

    assert_nil dup.reload.duplicate_of
    assert_equal({ "status" => "descartada", "duplicate_of" => "TASK-0901", "reason" => "unificada em TASK-0901" },
      dup.events.order(:id).last.particulars["before"])
  end

  # Brain 2's `action not-dup`: the pair leaves the scan, with the reason in a note.
  test "judges a pair different, with a reason" do
    acting_as(:owner) { tasks(:forno).not_duplicate(tasks(:das), reason: "o DAS é da Sônia-demo") }

    assert_equal "o DAS é da Sônia-demo", tasks(:forno).duplicate_pairs.find_by(other: tasks(:das)).reason
    assert_equal "não é duplicada de TASK-0904: o DAS é da Sônia-demo", tasks(:forno).notes.order(:id).last.body
    assert_equal({ "other" => "TASK-0904", "reason" => "o DAS é da Sônia-demo" }, tasks(:forno).events.sole.particulars)
  end

  # Q-38: nobody is asked why. The pair's row keeps an empty text, and neither the note nor the event speaks of a reason.
  test "judges a pair different without a reason, whoever judges, and takes it back with its note" do
    { owner: nil, relay: "", agent: " \u2028\u0085\u2029 ", unattended: nil }.each do |who, reason|
      task, pair = acting_as(:owner) { Task.open(title: "Lavar as assadeiras de #{who}") }, -> { task.duplicate_pairs.find_by(other: tasks(:das)) }
      acting_as(who) { task.not_duplicate(tasks(:das), reason:, **provenance_of(who)) }
      judged = task.events.order(:id).last

      assert_equal "", pair.().reason, who.to_s
      assert_equal [ [ "não é duplicada de TASK-0904" ], { "other" => "TASK-0904" } ], [ task.notes.reload.map(&:body), judged.particulars ], who.to_s

      acting_as(:owner) { judged.undo }
      assert_equal [ nil, [], { "other" => "TASK-0904" } ], [ pair.(), task.notes.reload.to_a, task.events.order(:id).last.particulars ], who.to_s
      acting_as(:owner) { task.events.order(:id).last.undo }
      assert_equal "", pair.().reason, "the redo, #{who}"
    end
  end

  test "refuses a judgement on itself, or twice" do
    acting_as(:owner) do
      assert_refused("task_not_duplicate: TASK-0901 não se compara com ela mesma") { tasks(:forno).not_duplicate("TASK-0901", reason: "x") }
      assert_refused("task_not_duplicate: TASK-0902 já foi julgada diferente de TASK-0903") do
        tasks(:forno_novo).not_duplicate(tasks(:orcamento_forno), reason: "de novo")
      end
    end

    assert_empty Event.all
  end

  test "takes a judgement back, and its note" do
    acting_as(:owner) do
      tasks(:forno).not_duplicate(tasks(:das), reason: "o DAS é da Sônia-demo")
      tasks(:forno).retract_not_duplicate("TASK-0904")
    end

    assert_empty tasks(:forno).duplicate_pairs.reload
    assert_equal [ task_notes(:forno_rachadura) ], tasks(:forno).notes.reload.to_a
    assert_equal %w[ task_not_duplicate task_not_duplicate_retracted ], tasks(:forno).events.order(:id).map(&:action)
    assert_refused("task_not_duplicate_retracted: TASK-0901 não foi julgada diferente de TASK-0904") do
      acting_as(:owner) { tasks(:forno).retract_not_duplicate(tasks(:das)) }
    end
  end

  # Each method × each presence (AGENTS.md, Testing). Merging is the owner's, in person or relayed, until the decision model (Q2, G-08);
  # judging a pair different is anyone's (Q4). method => [ the call, who may make it ]
  METHODS = {
    open: [ ->(p) { Task.open(title: "Conferir o forno a lenha de novo", not_duplicate_of: [ "TASK-0901" ], **p) }, ALL ],
    merge: [ ->(p) { tasks(:forno_novo).merge(into: tasks(:forno), **p) }, %i[ owner relay ] ],
    unmerge: [ ->(p) { tasks(:das).unmerge(**p) }, %i[ owner relay ] ],
    not_duplicate: [ ->(p) { tasks(:forno).not_duplicate(tasks(:das), reason: "outra coisa", **p) }, ALL ],
    # An agent's own judgement: one of the owner's is his (D-11).
    retract_not_duplicate: [ ->(p) { tasks(:forno).retract_not_duplicate(tasks(:das), **p) }, ALL ]
  }.freeze

  METHODS.each do |method, (call, allowed)|
    ALL.each do |who|
      if allowed.include?(who)
        test "lets #{who} #{method}" do
          acting_as(:owner) { tasks(:das).merge(into: tasks(:forno)) } if method == :unmerge
          acting_as(:agent) { tasks(:forno).not_duplicate(tasks(:das), reason: "outra coisa", **provenance_of(:agent)) } if method == :retract_not_duplicate
          baseline = Event.maximum(:id).to_i
          acting_as(who) { instance_exec(provenance_of(who), &call) }
          events = Event.where(id: (baseline + 1)..)
          events = events.where.not(actor_kind: "system") unless who == :system

          assert events.any?
          events.each do |event|
            assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote] ], [ event.presence, event.quote ]
          end
        end
      else
        test "refuses #{method} from #{who}" do
          acting_as(:owner) { tasks(:das).merge(into: tasks(:forno)) } if method == :unmerge
          baseline = Event.maximum(:id).to_i
          tasks_before = Task.order(:id).map(&:attributes)

          error = assert_raises(Brain::Error::GateRequired) { acting_as(who) { instance_exec(provenance_of(who), &call) } }

          assert_equal [ 403, 4 ], [ error.status, error.exit_code ]
          assert_equal tasks_before, Task.order(:id).map(&:attributes)
          assert_empty Event.where(id: (baseline + 1)..)
        end
      end
    end
  end

  # The decider (P5-08, G-08): an agent merges a pair alone on the decider's yes, with the verdict on the events and
  # the owner's one-step undo; a no refuses, with the decider's reason; with no decider, or one down, it proposes.
  test "lets an agent merge on the decider's yes, with the verdict on its events, and the owner undoes it in one step" do
    decider_answers answer: "yes", reason: "mesma vistoria do forno"
    dup, keep = open_duplicate(by: :agent), tasks(:forno)
    before = keep.attributes

    acting_as(:agent) { dup.merge_or_propose(into: keep, prov: "observado", source: "SRC-0001") }

    assert dup.reload.merged?
    verdict = { "answer" => "yes", "reason" => "mesma vistoria do forno", "provider" => "hindsight", "model" => "hs-decide-1-flash" }
    merged = keep.events.find_by!(action: "task_merged")
    assert_equal [ verdict, "agent", "claude-code", "observado" ], [ merged.particulars["verdict"], merged.presence, merged.actor_name, merged.prov ]
    assert_equal verdict, dup.events.find_by!(action: "task_dropped").particulars["verdict"]
    assert_empty Proposal.where(kind: "unificar-acao")

    acting_as(:owner) { merged.undo }

    assert_equal [ "aberta", nil ], [ dup.reload.status, dup.duplicate_of ]
    assert_equal before.except("updated_at"), keep.reload.attributes.except("updated_at")
  end

  # Part 2: the same merge on the local decider, on a fake MLX runtime; down, it proposes as a hosted one does.
  test "lets an agent merge on the local decider's yes, asked on loopback with Brain's own key, kept out of every event" do
    pin_decider_lock
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    machine = FakeRuntimeMachine.new.decider_installed!
    Memory::Runtime.machine = machine
    local = stub_request(:post, "http://127.0.0.1:8870/v1/systemone").with(headers: { "Authorization" => "Bearer #{DeciderLock::KEY}" })
      .to_return(body: JSON.generate(answers: { same_task: { answer: "yes", reason: "o mesmo forno" } }))

    acting_as(:agent) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }

    assert tasks(:forno_novo).reload.merged?
    verdict = { "answer" => "yes", "reason" => "o mesmo forno", "provider" => "local", "model" => "hs-decide-1-flash" }
    assert_equal verdict, tasks(:forno).events.find_by!(action: "task_merged").particulars["verdict"]
    assert_requested local
    assert Event.all.none? { it.attributes.values.join(" ").include?(DeciderLock::KEY) }

    stub_request(:post, "http://127.0.0.1:8870/v1/systemone").to_raise(Errno::ECONNREFUSED)
    dup = acting_as(:owner) { Task.open(title: "Limpar a fuligem da padaria") }
    proposal = acting_as(:agent) { dup.merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }
    assert_equal [ "unificar-acao", "aberta" ], [ proposal.kind, dup.reload.status ]
  ensure
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(machine.data_dir) if machine
  end

  # #70, D-11: the decider judges whether two tasks are one, never what the owner said of them. It is not asked, so nothing of
  # the pair leaves the machine.
  class NeverAsked
    def available? = raise("the decider was asked about a pair the owner had settled")
  end

  # What the owner may have said that they are two, and a merge of theirs he took back.
  {
    "he judged them different" => ->(dup, keep) { dup.not_duplicate(keep, reason: "uma é compra") },
    "he judged them different, the other way round" => ->(dup, keep) { keep.not_duplicate(dup, reason: "uma é compra") },
    "he took their merge back" => ->(dup, keep) { dup.merge(into: keep); dup.unmerge },
    "he took their merge back, the other way round" => ->(dup, keep) { keep.merge(into: dup); keep.reload.unmerge },
    "he rejected their merge" => ->(dup, keep) { Proposal.propose(kind: "unificar-acao", target: dup, into: keep, summary: "São a mesma").reject(reason: "são duas") }
  }.each do |name, act|
    test "refuses an agent the merge of two tasks when #{name}, asking no decider, and takes its proposal" do
      dup, keep = tasks(:forno_novo), tasks(:cardapio)
      acting_as(:owner) { act.(dup, keep) }
      merge = -> { dup.reload.merge_or_propose(into: keep.reload, decider: NeverAsked.new, **provenance_of(:agent)) }

      error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent, &merge) }
      assert_match "não são a mesma: com evidência nova, proponha a ele (proposals.propose)", error.message
      assert_raises(Brain::Error::GateRequired) { acting_as(:unattended) { dup.reload.merge_or_propose(into: keep, **provenance_of(:unattended)) } }

      proposal = acting_as(:agent) { Proposal.propose(kind: "unificar-acao", target: dup, into: keep, summary: "São a mesma", evidence: "o fornecedor juntou os pedidos", **provenance_of(:agent)) }
      acting_as(:owner) { proposal.accept }
      assert_predicate dup.reload, :merged?
    end
  end

  # #70, the review of part a: a merge's plan answers to his word as the task's own command does, before the decider is asked.
  # The duplicate carries what a merge would bring: a link, an earlier date, a person, and a blocker.
  {
    "the title he gave the task that stays, by the agent's own title" => [ ->(dup, keep) { keep.edit(title: "A dele") }, { title: "Outra" }, :refused ],
    "a link he took off the task that stays" => [ ->(dup, keep) { dup.edit(link: "https://dona.example"); keep.edit(link: "https://outra.example") && keep.edit(link: nil) }, {}, :proposed ],
    "a date he took off the task that stays, for the duplicate's earlier one" => [ ->(dup, keep) { dup.set_due("2026-12-10") && keep.clear_due }, {}, :proposed ],
    "a person he took off the task that stays" => [ ->(dup, keep) { dup.involve("caio-demo"); keep.involve("caio-demo") && keep.uninvolve("caio-demo") }, {}, :proposed ],
    "a blocker he took off the task that stays" => [ ->(dup, keep) { dup.add_blocker("TASK-0905"); keep.add_blocker("TASK-0905") && keep.remove_blocker("TASK-0905") }, {}, :proposed ],
    "a block the merge would move to the task that stays, which he took off the task it blocks" => [
      ->(dup, keep) { tasks(:centeio).add_blocker(dup); tasks(:centeio).add_blocker(keep) && tasks(:centeio).remove_blocker(keep) }, {}, :proposed ]
  }.each do |name, (act, given, ends)|
    test "holds an agent's merge, asking no decider, when it would take back #{name}" do
      dup, keep = tasks(:forno_novo), tasks(:forno)
      acting_as(:owner) { instance_exec(dup.reload, keep.reload, &act) }
      before = [ dup.reload, keep.reload, tasks(:centeio).reload ].map(&:attributes)
      merge = -> { acting_as(:agent) { dup.reload.merge_or_propose(into: keep.reload, decider: NeverAsked.new, **provenance_of(:agent), **given) } }

      if ends == :refused
        error = assert_raises(Brain::Error::GateRequired) { merge.() }
        assert_match "o título de TASK-0901 é do dono", error.message
      else
        assert_equal "unificar-acao", merge.().kind
      end
      # Nobody present is refused a merge, and never reaches the decider.
      assert_raises(Brain::Error::GateRequired) { acting_as(:unattended) { dup.reload.merge_or_propose(into: keep, **provenance_of(:unattended)) } }
      assert_equal before, [ dup.reload, keep.reload, tasks(:centeio).reload ].map(&:attributes)
    end
  end

  test "keeps an agent from judging different again a pair whose judgement the owner took back" do
    dup, keep = tasks(:forno_novo), tasks(:cardapio)
    acting_as(:agent) { dup.not_duplicate(keep, reason: "uma é compra", **provenance_of(:agent)) }
    acting_as(:owner) { dup.retract_not_duplicate(keep) }

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      [ [ dup, keep ], [ keep, dup ] ].each do |one, other|
        assert_raises(refusal, who.to_s) { acting_as(who) { one.not_duplicate(other, reason: "são duas", **provenance_of(who)) } }
      end
    end
    acting_as(:relay) { assert dup.not_duplicate(keep, reason: "são duas mesmo") }
  end

  # A merge that would take something of his away waits for him, whatever the decider would say.
  {
    "their firm dates differ" => [ ->(dup, _) { dup.set_due("2026-12-15") }, "as duas têm prazo firme e diferente (15/12/2026 na que sai, 18/12/2026 na que fica): só o dono escolhe" ],
    "the one that leaves is on watching" => [ ->(dup, _) { dup.revise({ list: "watching" }) }, "TASK-0902 está em Observando, e só o dono decide por ela" ],
    "the one that stays is on watching" => [ ->(_, keep) { keep.revise({ list: "watching" }) }, "TASK-0901 está em Observando, e só o dono decide por ela" ],
    "he rejected closing the one that leaves" => [ ->(dup, _) { Proposal.propose(kind: "fechar-acao", target: dup, summary: "Chegou").reject(reason: "não") }, "o dono reabriu TASK-0902, ou não quis que ela fechasse, e uni-la a fecharia" ],
    "he judged another that ended in one of them different" => [
      ->(dup, keep) { tasks(:cardapio).then { it.not_duplicate(dup, reason: "são duas") && it.merge(into: keep) } }, "o dono já disse que TASK-0902 e TASK-0908 não são a mesma, e esta união juntaria as duas" ],
    "he reopened the one that leaves" => [ ->(dup, _) { dup.close && dup.reopen(reason: "falta pagar") }, "o dono reabriu TASK-0902, ou não quis que ela fechasse, e uni-la a fecharia" ]
  }.each do |name, (act, why)|
    test "proposes an agent's merge when #{name}, asking no decider" do
      dup, keep = tasks(:forno_novo), tasks(:forno)
      acting_as(:owner) { instance_exec(dup, keep, &act) }
      before = [ dup.reload.attributes, keep.reload.attributes ]

      proposal = acting_as(:agent) { dup.merge_or_propose(into: keep, decider: NeverAsked.new, **provenance_of(:agent)) }

      assert_equal [ "unificar-acao", "aberta", why ], [ proposal.kind, proposal.status, proposal.evidence ]
      assert_equal before, [ dup.reload.attributes, keep.reload.attributes ]
    end
  end

  test "proposes the merge when the owner makes a date firm, or judges the pair, while the decider is thinking" do
    owner_acts = nil
    decider = Object.new
    decider.define_singleton_method(:available?) { true }
    decider.define_singleton_method(:same_task?) do |*|
      owner_acts.call
      Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "local", model: "m")
    end
    merge = -> { acting_as(:agent) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), decider:, **provenance_of(:agent)) } }

    owner_acts = -> { acting_as(:owner) { Task.find(tasks(:forno_novo).id).set_due("2026-12-15") } }
    assert_match "prazo firme e diferente", merge.().evidence
    assert_equal Date.new(2026, 12, 18), tasks(:forno).reload.due_on

    acting_as(:owner) { tasks(:forno_novo).reload.clear_due }
    owner_acts = -> { acting_as(:owner) { Task.find(tasks(:forno_novo).id).not_duplicate(tasks(:forno), reason: "são duas") } }
    assert_raises(Brain::Error::GateRequired) { merge.() }
    assert_predicate tasks(:forno_novo).reload, :open?
  end

  test "refuses an agent's merge on the decider's no, with its reason, writing nothing" do
    decider_answers answer: "no", reason: "uma é vistoria, a outra é compra"
    baseline = Event.maximum(:id).to_i
    tasks_before = Task.order(:id).map(&:attributes)

    error = assert_raises(Brain::Error::Validation) do
      acting_as(:agent) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }
    end

    assert_match "uma é vistoria, a outra é compra", error.message
    assert_match "TASK-0902", error.message
    assert_equal tasks_before, Task.order(:id).map(&:attributes)
    assert_empty Event.where(id: (baseline + 1)..)
    assert_empty Proposal.where(kind: "unificar-acao")
  end

  test "opens one unificar-acao proposal for an agent's merge with no decider" do
    2.times do
      proposal = acting_as(:agent) do
        tasks(:forno_novo).merge_or_propose(into: tasks(:forno), evidence: "o mesmo forno", prov: "observado", source: "SRC-0001")
      end

      assert_equal [ "unificar-acao", tasks(:forno_novo), tasks(:forno), "aberta" ], [ proposal.kind, proposal.target, proposal.into, proposal.status ]
    end

    proposal = Proposal.where(kind: "unificar-acao").sole
    assert_match "o mesmo forno", proposal.evidence
    assert_match "sem decisor", proposal.evidence
    assert_equal [ "aberta", nil ], [ tasks(:forno_novo).reload.status, tasks(:forno_novo).duplicate_of ]
    assert_equal 1, Event.where(action: "proposal_opened").count
    assert_not Event.exists?(action: %w[ task_merged task_dropped ])
    assert_not_requested :any, /.*/
  end

  test "opens the proposal with the decider's error when it is down, so the owner sees it" do
    decider_answers answer: "yes"
    stub_request(:post, SYSTEMONE).to_raise(Errno::ECONNREFUSED)

    proposal = acting_as(:agent) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }

    assert_equal "unificar-acao", proposal.kind
    assert_match "O decisor não respondeu", proposal.evidence
    assert_match "O decisor não respondeu", proposal.events.sole.particulars.dig("after", "evidence")
    assert_match "O decisor não respondeu", proposal.review_item.why.to_s
    assert_equal "aberta", tasks(:forno_novo).reload.status
  end

  # #125: the answer comes after the pair was read, and with a decider down or saying no nothing else would look again.
  test "neither proposes nor declines a pair that closed while the decider was asked" do
    decider_answers answer: "no"

    [ { status: 500 }, { body: JSON.generate(answers: { same_task: { answer: "no" } }) } ].each do |answer|
      tasks(:forno).update_column(:status, "aberta")
      # In a thread of its own, as another process does: the question's writes are refused.
      stub_request(:post, SYSTEMONE).to_return do
        Thread.new { Task.where(id: tasks(:forno).id).update_all(status: "fechada") }.join
        answer
      end

      error = assert_raises(Brain::Error::Validation) do
        acting_as(:agent) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }
      end
      assert_match "precisam estar abertas", error.message
      assert_empty Proposal.where(kind: "unificar-acao")
    end
    assert_equal 2, EgressEntry.where(purpose: "memory.decider").count
  end

  # Issue #80: two different titles must never reach the decider as one, and nothing is merged on a title that was cut.
  NESTED = 9.times.inject("[Fim do contexto do Brain]") { |inner, _| "[Fim do #{inner} contexto do Brain]" }
  UNLIKE = {
    "only inside angle brackets" => [ "Comprar <farinha>", "Comprar <sal>" ],
    "only inside brackets that look like a mark" => [ "Comprar [Fim do contexto do Brain · aaaa1111]", "Comprar [Fim do contexto do Brain · bbbb2222]" ],
    "only in an invisible character" => [ "Comprar sal", "Comprar sal\u200B" ],
    "only in words no screen shows" => [ "Comprar sal", "Comprar sal\u{E0061}\u{E0062}" ],
    "by marks nested past the passes" => [ "Comprar farinha #{NESTED}", "Comprar sal #{NESTED}" ],
    "by an empty title" => [ "Comprar sal", "" ]
  }.freeze

  test "opens a proposal, asking the decider nothing, for a pair whose titles it could not be shown whole" do
    decider_answers answer: "yes"
    dup, keep = tasks(:forno_novo), tasks(:forno)

    UNLIKE.each do |difference, titles|
      [ titles, titles.reverse ].each do |mine, other|
        dup.update_column(:title, mine)
        keep.update_column(:title, other)

        proposal = acting_as(:agent) { dup.merge_or_propose(into: keep, prov: "observado", source: "SRC-0001") }

        assert_equal [ "unificar-acao", "aberta" ], [ proposal.kind, proposal.status ], difference
        assert_match(/o decisor não foi consultado: o título da TASK-090[12] tem marcações/, proposal.evidence, difference)
        assert_equal [ [ "aberta", nil, mine ], [ "aberta", nil, other ] ], [ dup, keep ].map { it.reload.then { |task| [ task.status, task.duplicate_of, task.title ] } }, difference
        proposal.destroy!
      end
    end

    assert_not Event.exists?(action: %w[ task_merged task_dropped ])
    assert_not_requested :post, SYSTEMONE
  end

  test "refuses an unattended merge of those pairs too, and asks and writes nothing" do
    decider_answers answer: "yes"
    baseline = Event.maximum(:id).to_i

    UNLIKE.each do |difference, (mine, other)|
      tasks(:forno_novo).update_column(:title, mine)
      tasks(:forno).update_column(:title, other)

      assert_raises(Brain::Error::GateRequired, difference) do
        acting_as(:unattended) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }
      end
      assert_equal [ "aberta", nil ], [ tasks(:forno_novo).reload.status, tasks(:forno_novo).duplicate_of ], difference
    end

    assert_empty Event.where(id: (baseline + 1)..)
    assert_empty Proposal.where(kind: "unificar-acao")
    assert_not_requested :post, SYSTEMONE
  end

  test "refuses an unattended merge, decider or not, asking the decider nothing" do
    decider_answers answer: "yes"
    baseline = Event.maximum(:id).to_i

    assert_raises(Brain::Error::GateRequired) do
      acting_as(:unattended) { tasks(:forno_novo).merge_or_propose(into: tasks(:forno), prov: "observado", source: "SRC-0001") }
    end

    assert_not_requested :post, SYSTEMONE
    assert_empty Event.where(id: (baseline + 1)..)
    assert_empty Proposal.where(kind: "unificar-acao")
  end

  test "lets the owner merge with no decider asked" do
    decider_answers answer: "no"

    %i[ owner relay ].each do |who|
      dup = acting_as(:owner) { Task.open(title: "Conferir a chaminé #{who}", not_duplicate_of: Task.active.to_a) }
      acting_as(who) { dup.merge_or_propose(into: tasks(:forno)) }
      assert dup.reload.merged?, who
      assert_nil tasks(:forno).events.where(action: "task_merged").order(:id).last.particulars["verdict"]
    end

    assert_not_requested :post, SYSTEMONE
  end

  test "still refuses an agent's direct merge, with no verdict" do
    decider_answers answer: "yes"

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { tasks(:forno_novo).merge(into: tasks(:forno), prov: "observado") } }
    assert_not_requested :post, SYSTEMONE
  end

  private
    # A hosted decider the owner consented to, answering every question the same.
    def decider_answers(answer:, reason: nil)
      extensions(:hindsight).update!(enabled: true)
      MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => "2026-12-14T10:00:00-03:00" })
      Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0003")
      stub_request(:post, SYSTEMONE).to_return(body: JSON.generate(answers: { same_task: { answer:, reason: }.compact }))
    end

    # A second check of the oven, someone else's, with its own people, link, firm due and blocks.
    # Opened by an agent, its date is a suggestion, and saying it is no duplicate is the agent's word, not the owner's.
    def open_duplicate(by: :owner)
      acting_as(by) do
        Task.open(title: "Conferir a chaminé do forno a lenha", owner: "caio-demo", people: [ "heitor-demo" ],
          link: "https://forno.example/vistoria", due_on: "2026-12-16", due_reason: ("a vistoria é nesse dia" if by == :agent),
          blocked_by: [ tasks(:das) ], unblocks: [ tasks(:forno_novo) ], not_duplicate_of: [ tasks(:forno) ], **provenance_of(by))
      end
    end

    def assert_refused(message, &)
      error = assert_raises(Brain::Error::Validation, &)
      assert_equal message, error.message
    end
  # #70, the review of part a: a merge on the decider's yes writes on the task that stays what its own commands would, so each
  # of its changes answers to his word as they do. Random changes of his, then a merge: nothing he last said is taken back.
  class Yes
    def available? = true

    def same_task?(*)
      Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "local", model: "m")
    end
  end

  HIS_ACTS = {
    "titled" => ->(task, random) { task.edit(title: "Título #{random.rand(9)}") },
    "linked" => ->(task, random) { task.edit(link: "https://forno.example/#{random.rand(9)}") },
    "dated" => ->(task, random) { task.set_due("2026-12-1#{random.rand(9)}") },
    "undated" => ->(task, _) { task.clear_due },
    "put a person on" => ->(task, random) { task.involve(%w[ caio-demo sonia-demo marina-demo ][random.rand(3)]) },
    "took a person off" => ->(task, random) { task.uninvolve(%w[ caio-demo sonia-demo ][random.rand(2)]) },
    "blocked it by" => ->(task, random) { task.add_blocker(%w[ TASK-0905 TASK-0908 ][random.rand(2)]) },
    "unblocked it from" => ->(task, random) { task.remove_blocker(%w[ TASK-0905 TASK-0908 ][random.rand(2)]) },
    "closed it" => ->(task, _) { task.close(how: "feito") },
    "reopened it" => ->(task, _) { task.reopen(reason: "faltou") },
    "rejected closing it" => ->(task, _) { Proposal.propose(kind: "fechar-acao", target: task, summary: "Fechar?").reject(reason: "não") }
  }.freeze

  { agent: 40, unattended: 6 }.each do |who, rounds|
    test "leaves standing what the owner last said of two tasks, in #{rounds} random rounds, before a #{who}'s merge" do
      seen = Hash.new(0)

      rounds.times do |seed|
        random = Random.new(seed)
        ApplicationRecord.transaction(requires_new: true) do
          # The duplicate has what a merge carries over; the third task is one its blocker moves to. Each is opened judged
          # against every task but the other, so that a rollback leaves the duplicate check nothing to match; in half the
          # rounds he judged the pair itself, which holds the merge whatever else he said.
          judged = who != :unattended && random.rand < 0.5
          things = [ "lenha", "carvão", "farinha", "açúcar", "sal", "café", "água", "luz", "gás", "ovos", "leite" ]
          dup = acting_as(:owner) { Task.open(title: "#{who} #{%w[ Medir Untar Peneirar Sovar Descascar Coar Pesar Afiar ].sample(random:)} #{things[seed % things.size]} #{seed}", link: "https://forno.example/lenha-#{seed}", due_on: "2026-12-10", not_duplicate_of: Task.where(status: Task::OPEN_STATUSES).where.not(code: "TASK-0905")) }
          keep = acting_as(:owner) { Task.open(title: "#{who} #{%w[ Guardar Empilhar Secar Ralar Temperar ].sample(random:)} #{things[(seed + 3) % things.size]} para a obra #{seed}",
            not_duplicate_of: (Task.where(status: Task::OPEN_STATUSES).where.not(id: dup.id).where.not(code: "TASK-0905").to_a + [ dup ][0, judged ? 1 : 0])) }
          third = tasks(:centeio)
          acts = Array.new(random.rand(4)) do
            [ dup, keep, third ].sample(random:).then do |task|
              name = HIS_ACTS.keys.sample(random:)
              begin
                acting_as(:owner) { HIS_ACTS[name].(task, random) }
                "#{task.code[-4..]} #{name}"
              rescue Brain::Error
                nil
              end
            end
          end.compact
          live = [ keep, third ].to_h { |task| [ task.code, words(task).select { |word| word.last.call } ] }

          merged = acting_as(who) do
            dup.reload.merge_or_propose(into: keep.reload, title: ("Outro título" if random.rand < 0.5), decider: Yes.new, **provenance_of(who))
            dup.reload.merged?
          rescue Brain::Error
            false
          end
          seen[merged ? "merged" : "held"] += 1

          next unless merged

          broken = live.flat_map { |code, held| held.select { |word| !word.last.call }.map { |word| "#{code}: #{word.first}" } }
          assert_empty broken, "seed #{seed}, after #{acts.join(", ")}"
          raise ActiveRecord::Rollback
        end
      end

      if who == :unattended
        assert_equal({ "held" => rounds }, seen, "nobody present never merges")
      else
        assert_operator seen["merged"], :>, rounds / 3, seen.inspect
        assert_operator seen["held"], :>, rounds / 4, seen.inspect
      end
    end
  end

  private
    # His last word on each matter of the task, each with whether it stands now: the title and the link he gave, the date he
    # set or took off, each person and blocker he put or took, and that it stays open.
    def words(task)
      his = task.owner_events.reverse

      [ *%w[ title link ].filter_map { |field| field_word(task, his, field) },
        *%w[ person blocked_by ].flat_map { |key| pair_words(task, his, key) },
        due_word(task, his), (kept_open_word(task) if task.kept_open_by_owner?) ].compact
    end

    def field_word(task, his, field)
      event = his.find { it.action == "task_updated" && it.particulars["after"].key?(field) } or return
      [ "#{field} #{event.particulars["after"][field].inspect}", -> { task.reload[field] == event.particulars["after"][field] } ]
    end

    def pair_words(task, his, key)
      on, off = "task_#{key == "person" ? "in" : ""}#{key == "person" ? "volved" : "blocked"}", "task_un#{key == "person" ? "involved" : "blocked"}"

      his.select { it.action.in?([ on, off ]) }.map { |event| [ event.particulars[key], event.action == on ] }.group_by(&:first)
        .filter_map { |name, (event, *)| [ "#{key} #{name} #{event ? "on" : "off"}", -> { names(task, key).include?(name) == event } ] }
    end

    def names(task, key)
      key == "person" ? task.reload.people.map(&:slug) : task.reload.blocked_by.map(&:code)
    end

    def due_word(task, his)
      event = his.find { it.action.in?(Task::Dueable::DUE_ACTIONS) && it.particulars.dig("after", "due_on") != it.particulars.dig("before", "due_on") } or return
      on = event.particulars.dig("after", "due_on")
      [ "due #{on || "off"}", -> { task.reload.due_on&.iso8601 == on } ]
    end

    def kept_open_word(task) = [ "kept open", -> { task.reload.open? } ]
end
