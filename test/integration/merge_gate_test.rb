require "test_helper"

# What the owner approves is what a merge writes (#102, ADR-0003), through each of its three commands: Unir
# (`actions.merge`), Aceitar an `unificar-acao` proposal (`proposals.accept`) and the batch (`review.accept_batch`). The
# gate shows each field of the two tasks as it stands and what the one that stays ends up with, the ticket binds exactly
# that, and the act writes it. Whatever of it changes while the dialog, or Revisão's open item, is on screen brings the
# gate back with nothing written; whatever is no part of a merge lets the ticket through.
class MergeGateTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/revisao" }.freeze
  COMMANDS = %w[ actions.merge proposals.accept review.accept_batch ].freeze

  # TASK-0904 is the duplicate: a link, a firm due earlier than the other's, Heitor-demo, a blocker and a task it blocks.
  setup do
    @from, @into = tasks(:das), tasks(:forno)
    owner do
      @from.revise({ link: "https://forno.example/vistoria", due: "16/12/2026", people: [ "heitor-demo" ], blocked: [ "TASK-0903" ] })
      tasks(:forno_novo).add_blocker(@from)
    end
    @proposal = agent { Proposal.propose(kind: "unificar-acao", summary: "A mesma vistoria", target: @from, into: @into, **PROV) }
  end

  SHOWN = [ "TASK-0904 entra em TASK-0901, que fica.",
    "título: TASK-0901 “Conferir o forno a lenha” · TASK-0904 “Conferir o DAS de novembro” → fica com “Conferir o forno a lenha”",
    "link: TASK-0901 (vazio) · TASK-0904 “https://forno.example/vistoria” → fica com “https://forno.example/vistoria”",
    "prazo: TASK-0901 18/12/2026 · TASK-0904 16/12/2026 → fica com 16/12/2026",
    "pessoas: TASK-0901 Você (demo) (responsável) · TASK-0904 Sônia-demo (responsável), Heitor-demo → fica com Você (demo) (responsável), Heitor-demo, Sônia-demo",
    "bloqueada por: TASK-0901 (vazio) · TASK-0904 TASK-0903 “Receber o orçamento do forno novo” → fica com TASK-0903 “Receber o orçamento do forno novo”",
    "bloqueia: TASK-0901 (vazio) · TASK-0904 TASK-0902 “Encomendar o forno novo” → fica com TASK-0902 “Encomendar o forno novo”" ].freeze
  REASONS = { "actions.merge" => "unificada em TASK-0901", "proposals.accept" => "A mesma vistoria", "review.accept_batch" => "A mesma vistoria" }.freeze

  COMMANDS.each do |command|
    test "shows what #{command} writes of the two tasks, records as before and after what it showed, and Desfazer takes it back" do
      before = [ @into, @from ].map { it.reload.attributes.except("updated_at") }
      open_gate command

      # Unir settles the pair's own open proposal; accepting it is the act itself.
      own = "encerra também a proposta #{@proposal.code} (Unificar TASK-0904 (Conferir o DAS de novembro) em TASK-0901: “A mesma vistoria”) como aceita: é o que este ato faz"
      assert_equal [ *SHOWN, "TASK-0904 é descartada (estava aberta), motivo: #{REASONS[command]}", *(own if command == "actions.merge") ], merge_lines
      confirm command
      assert_response :see_other

      merged = @into.reload.events.find_by!(action: "task_merged")
      assert_equal({ "title" => "Conferir o forno a lenha", "link" => nil, "due_on" => "2026-12-18", "due_suggested" => false, "due_reason" => nil }, merged.particulars["before"])
      assert_equal @into.merge_state, merged.particulars["after"]
      assert_equal [ "https://forno.example/vistoria", Date.new(2026, 12, 16) ], [ @into.link, @into.due_on ]
      assert_equal [ %w[ heitor-demo sonia-demo ], %w[ TASK-0903 ], %w[ TASK-0902 ] ],
        [ @into.people.pluck(:slug).sort, @into.blocked_by.pluck(:code), @into.unblocks.pluck(:code) ]
      assert_equal REASONS[command], @from.reload.drop_reason

      owner { merged.undo }
      assert_equal before, [ @into, @from ].map { it.reload.attributes.except("updated_at") }
      assert_equal [ [], [], [] ], [ @into.people.to_a, @into.blocked_by.to_a, @into.unblocks.to_a ]
      assert_equal %w[ TASK-0902 ], @from.unblocks.pluck(:code)
    end
  end

  # [ what happens while the gate is on screen, a line of the gate that comes back ]
  CHANGES = {
    "an agent renamed the duplicate" => [ -> { agent { @from.revise({ title: "Título do agente" }, **PROV) } }, /TASK-0904 “Título do agente”/ ],
    "an agent renamed the task that stays" => [ -> { agent { @into.revise({ title: "Título do agente" }, **PROV) } }, /→ fica com “Título do agente”/ ],
    "an agent changed the duplicate's link" => [ -> { agent { @from.edit(link: "https://agente.example", **PROV) } }, /→ fica com “https:\/\/agente.example”/ ],
    "an agent gave the task that stays a link" => [ -> { agent { @into.edit(link: "https://agente.example", **PROV) } }, /TASK-0901 “https:\/\/agente.example” · TASK-0904 “https:\/\/forno/ ],
    "the duplicate's due changed" => [ -> { owner { @from.set_due(Date.new(2026, 12, 15)) } }, /→ fica com 15\/12\/2026/ ],
    "the due of the task that stays changed" => [ -> { owner { @into.set_due(Date.new(2026, 12, 15)) } }, /prazo: TASK-0901 15\/12\/2026/ ],
    "an agent proposed another due for the duplicate" => [ -> { agent { @from.suggest_due(Date.new(2026, 12, 15), reason: "a festa", **PROV) } },
      /\Aencerra também a proposta PROP-\d+ \(Mudar o prazo de TASK-0904 para 15\/12\/2026, no lugar de 16\/12\/2026 · TASK-0904 \([^)]+\)\) como rejeitada\z/ ],
    "an agent proposed the due this merge gives" => [ -> { agent { @into.suggest_due(Date.new(2026, 12, 16), reason: "a festa", **PROV) } },
      /\(Mudar o prazo de TASK-0901 para 16\/12\/2026, no lugar de 18\/12\/2026 · TASK-0901 \([^)]+\)\) como aceita: é o que este ato faz\z/ ],
    "an agent proposed a due this merge does not give" => [ -> { agent { @into.suggest_due(Date.new(2026, 12, 21), reason: "a festa", **PROV) } }, /para 21\/12\/2026, .* como rejeitada\z/ ],
    "he took the due off and an agent suggested one" => [ -> { owner { @from.clear_due } && agent { @from.suggest_due(Date.new(2026, 12, 15), reason: "a festa", **PROV) } }, /TASK-0904 15\/12\/2026, sugerido: “a festa” → fica com 18\/12\/2026/ ],
    "the duplicate got another person" => [ -> { agent { @from.involve("marina-demo", **PROV) } }, /TASK-0904 Sônia-demo \(responsável\), Marina-demo/ ],
    "the task that stays got a person the duplicate has too" => [ -> { agent { @into.involve("heitor-demo", **PROV) } }, /TASK-0901 Você \(demo\) \(responsável\), Heitor-demo ·/ ],
    "the duplicate got another owner" => [ -> { agent { @from.edit(owner: "caio-demo", **PROV) } }, /TASK-0904 Caio-demo \(responsável\)/ ],
    "the duplicate got another blocker" => [ -> { agent { @from.add_blocker("TASK-0905", **PROV) } }, /→ fica com TASK-0903 “[^”]+”, TASK-0905/ ],
    "the task that stays got a blocker" => [ -> { agent { @into.add_blocker("TASK-0905", **PROV) } }, /bloqueada por: TASK-0901 TASK-0905/ ],
    "the duplicate blocks another task" => [ -> { agent { tasks(:centeio).add_blocker(@from, **PROV) } }, /bloqueia: .* → fica com TASK-0902 “[^”]+”, TASK-0905/ ],
    "a task the duplicate blocks was closed" => [ -> { owner { tasks(:forno_novo).close(how: "chegou") } }, /TASK-0902 “[^”]+” \(feita\)/ ],
    "the two came to block each other" => [ -> { agent { @into.add_blocker(@from, **PROV) } }, /bloqueada por: TASK-0901 TASK-0904 .* → fica com TASK-0903/ ],
    "an agent proposed a change to the task that stays" => [ -> { about("atualizar-acao", @into, "Mudar o prazo para março") },
      /\Aencerra também a proposta PROP-\d+ \(Atualizar TASK-0901 \(Conferir o forno a lenha\): Mudar o prazo para março\) como aceita, mas sem aplicar o que ela propõe\z/ ],
    "an agent proposed closing the duplicate" => [ -> { about("fechar-acao", @from, "Já pago") }, /\(Fechar TASK-0904 \([^)]+\): “Já pago”\) como rejeitada\z/ ],
    "the duplicate was started" => [ -> { agent { @from.edit(status: "fazendo", **PROV) } }, /estava fazendo/ ]
  }.freeze

  COMMANDS.each do |command|
    CHANGES.each do |name, (change, line)|
      test "opens the gate of #{command} again, and writes nothing, when #{name} after it opened" do
        open_gate command
        instance_exec(&change)

        assert_nothing_merged { confirm_json command }
        assert_response :forbidden
        assert_equal "gate_required", response.parsed_body.dig("error", "code")
        assert_match(/mudou depois que o portão abriu/, response.parsed_body.dig("error", "message"))

        assert_nothing_merged { confirm command }
        assert_response :unprocessable_content
        assert_select "[data-gate-error]", text: /mudou depois que o portão abriu/
        assert merge_lines.any? { line === it }, merge_lines.inspect

        # The new dialog approves what it shows now.
        @answer = answer_in
        assert_difference(-> { Approval.count }, 1) { confirm command }
        assert @from.reload.merged?
      end
    end
  end

  UNRELATED = {
    "nothing changed" => -> { },
    "the other fields of the two tasks, their notes and another task's title changed" => -> {
      agent do
        @from.edit(effort: "2h", priority: "alta", **PROV)
        @into.edit(effort: "3h", status: "fazendo", **PROV)
        @into.add_note("Pedir lenha.", **PROV)
        tasks(:centeio).revise({ title: "Testar centeio" }, **PROV)
      end
    },
    "proposals a merge does not settle were opened" => -> {
      about("reestimar", @into, "Leva 3h")
      about("mudar-plano", @from, "Entrar no projeto da reforma")
      about("fechar-acao", tasks(:centeio), "Já testado")
      propose("TASK-0905", "TASK-0901")
    }
  }.freeze

  COMMANDS.each do |command|
    UNRELATED.each do |name, change|
      test "takes the ticket of #{command}, once, when #{name} after the gate opened" do
        open_gate command
        instance_exec(&change)

        assert_difference(-> { Approval.count }, 1) { confirm command }
        assert_response :see_other
        assert @from.reload.merged?
      end
    end

    test "takes the ticket of #{command} on the owner's JSON face too when nothing changed" do
      open_gate command

      assert_difference(-> { Approval.count }, 1) { confirm_json command }
      assert_response :success
      assert @from.reload.merged?
    end

    test "gives an agent alone nothing for the owner's ticket of #{command} over MCP, and binds a relayed yes to the plan" do
      write, relay = mcp_token(:write), mcp_token(:relay)
      open_gate command
      tool, action, params = mcp_of(command)
      plan = command == "actions.merge" ? @from.merge_plan(into: @into) : @proposal.acceptance_plan

      # With no decider, an agent's own merge proposes: this pair's proposal is open already, so nothing is written.
      assert_nothing_merged { mcp_call(tool, { action:, params: params.merge(@answer) }, token: write) }

      body, error = mcp_call(tool, { action:, params:, quote: "ok" }, token: relay)
      assert_not error, body.inspect
      assert @from.reload.merged?
      bound = case command
      when "actions.merge" then { into: "TASK-0901", plan: }
      when "proposals.accept" then { plan: }
      else { code: @proposal.code, plan: }
      end
      assert Approval.last.binds?({ command:, destination: "POST #{path_of(command)}", payload: bound.merge(plan: plan.to_h) })
    end
  end

  COMMANDS.each do |command|
    test "says each proposal #{command} settles and how it ends, settles those alone, and asks again when one of them changes" do
      update, close = about("atualizar-acao", @into, "Mudar o prazo para março"), about("fechar-acao", @into, "Já conferido")
      other = agent { Proposal.propose(kind: "descartar-acao", summary: "Repetida", target: @from, into: tasks(:centeio), **PROV) }
      kept = [ about("reestimar", @into, "Leva 3h"), about("fechar-acao", tasks(:forno_novo), "Já chegou") ]
      open_gate command

      assert_equal [ "encerra também a proposta #{update.code} (Atualizar TASK-0901 (Conferir o forno a lenha): Mudar o prazo para março) como aceita, mas sem aplicar o que ela propõe",
        "encerra também a proposta #{close.code} (Fechar TASK-0901 (Conferir o forno a lenha): “Já conferido”) como rejeitada",
        "encerra também a proposta #{other.code} (Descartar TASK-0904 (Conferir o DAS de novembro) como duplicada de TASK-0905: “Repetida”) como aceita, mas sem aplicar o que ela propõe" ], merge_lines.last(3)

      # Closed by its author in between, and then one whose words changed: each asks again.
      agent { close.expire(reason: "me enganei", **PROV) }
      assert_nothing_merged { confirm command }
      assert_response :unprocessable_content
      assert merge_lines.none?(/#{close.code}/)
      @answer = answer_in
      update.update_column(:summary, "Mudar o prazo para abril")
      assert_nothing_merged { confirm command }
      assert merge_lines.any?(/#{update.code} .*Mudar o prazo para abril/)

      @answer = answer_in
      confirm command
      assert @from.reload.merged?
      assert_equal %w[ aceita obsoleta aceita ], [ update, close, other ].map { it.reload.status }
      assert kept.all? { it.reload.pending? }
    end
  end

  test "opens the gate again when what Revisão's open item showed changed, for a proposal and for a duplicate pair" do
    get dev_session_path
    keep = owner { Task.open(title: "Limpar o forno a lenha") }

    [ [ @proposal.code, path_of("proposals.accept"), {}, @from ], [ "DUPE:#{keep.code}:TASK-0901", task_merge_path("TASK-0901"), { into: keep.code }, @into ] ].each do |item, path, params, task|
      get reviews_path(item:)
      assert_select "[data-merge-effect] li", text: /título: .*“#{task.reload.title}”/
      ticket = css_select("form[action='#{path}'] input[name='gate[ticket]']").sole["value"]
      agent { task.revise({ title: "Título do agente #{task.code}" }, **PROV) }

      assert_nothing_merged { post path, params: params.merge(gate: { ticket: }), headers: PAGE }
      assert_response :unprocessable_content
      assert merge_lines.any?(/Título do agente #{task.code}/)
    end
  end

  test "keeps a hostile title on its own line, escaped, with every invisible character shown by its code" do
    agent { @from.revise({ title: "Forno\n\u2028\u2029\u0085link: nada\u202e<b>ok</b>\u200b" }, **PROV) }

    COMMANDS.each do |command|
      open_gate command
      assert_includes merge_lines[1], "“Forno[U+000A][U+2028][U+2029][U+0085]link: nada[U+202E]<b>ok</b>[U+200B]”"
      assert_not_includes response.body, "<b>ok</b>"
    end
    get reviews_path(item: @proposal.code)
    assert_select "[data-merge-effect] li", text: /nada\[U\+202E\]<b>ok<\/b>\[U\+200B\]/
  end

  test "carries the new title and the reason through the dialog, shows both and writes them" do
    get dev_session_path
    post path_of("actions.merge"), params: { into: "TASK-0901", title: "Vistoria do forno", reason: "é a mesma visita" }, headers: PAGE
    assert_includes merge_lines[1], "→ fica com “Vistoria do forno”"
    assert_includes merge_lines, "TASK-0904 é descartada (estava aberta), motivo: é a mesma visita"

    fields = css_select("input[type=hidden]").filter_map { [ it["name"], it["value"] ] if it["name"] }.to_h
    post path_of("actions.merge"), params: URI.encode_www_form(fields), headers: PAGE
    assert_equal [ "Vistoria do forno", "é a mesma visita" ], [ @into.reload.title, @from.reload.drop_reason ]
  end

  test "refuses a merge whose task closed meanwhile as it is, with no dialog and nothing written, and says so in the batch's" do
    %w[ actions.merge proposals.accept ].each do |command|
      open_gate command
      @into.update_column(:status, "fechada")
      assert_nothing_merged { confirm command }
      assert_response :see_other
      assert_match(/TASK-0904 e TASK-0901 precisam estar abertas/, flash[:alert])
      @into.update_column(:status, "aberta")
    end

    open_gate "review.accept_batch"
    @into.update_column(:status, "fechada")
    assert_nothing_merged { confirm "review.accept_batch" }
    assert_response :unprocessable_content
    assert_equal [ "#{@proposal.code} · TASK-0904 e TASK-0901 precisam estar abertas" ], shown
    get reviews_path(item: @proposal.code)
    assert_select "form[action='#{path_of("proposals.accept")}'] input[name='gate[ticket]']", count: 0
  end

  test "opens the gate again for a proposal that merges nothing when the effect it showed changed" do
    close = agent { Proposal.propose(kind: "fechar-acao", summary: "Feito", target: tasks(:centeio), **PROV) }
    get dev_session_path
    post "/revisao/#{close.code}/aceite", headers: PAGE
    assert_equal [ "Se aceitar: Fechar TASK-0905 (Testar fermentação natural de centeio)", "Como foi: Feito" ], shown
    answer = answer_in
    agent { tasks(:centeio).revise({ title: "Título do agente" }, **PROV) }

    assert_no_difference(-> { Approval.count }) { post "/revisao/#{close.code}/aceite", params: answer, headers: PAGE }
    assert_equal [ "Se aceitar: Fechar TASK-0905 (Título do agente)", "Como foi: Feito" ], shown
    assert close.reload.pending?
  end

  # -- the batch -------------------------------------------------------------------------------------------------------------

  test "asks the whole batch again, naming the item that changed, and accepts none of it" do
    other = propose("TASK-0905", "TASK-0908")
    codes = [ @proposal.code, other.code ]
    open_batch codes
    agent { tasks(:centeio).revise({ title: "Título do agente" }, **PROV) }

    assert_nothing_merged { post_batch codes }
    assert_response :unprocessable_content
    assert_select "[data-gate-error]", text: /\Amudou depois que o portão abriu: #{other.code}\. Nada foi aceito/
    assert shown.any?(/Título do agente/)

    @answer = answer_in
    assert_difference(-> { Approval.count }, 2) { post_batch codes }
    assert [ @from, tasks(:centeio) ].all? { it.reload.merged? }
  end

  test "says which item of the batch settles another, and leaves that one out as settled, with nothing to approve again" do
    close = about("fechar-acao", @into, "Já conferido")
    codes = [ @proposal.code, close.code ]
    open_batch codes
    assert_includes shown, "  encerra também a proposta #{close.code} (Fechar TASK-0901 (Conferir o forno a lenha): “Já conferido”) como rejeitada"
    assert_equal "#{close.code} · #{@proposal.code}, deste mesmo lote, a encerra antes: fica de fora", shown.last

    assert_difference(-> { Approval.count }, 1) { post_batch codes }
    assert @from.reload.merged?
    assert_equal "Ficou de fora 1 item: #{close.code} (#{@proposal.code}, deste mesmo lote, já a encerrou como rejeitada).", flash[:alert]
  end

  test "says the same to a relaying agent, and of a merge that an item before it made impossible" do
    close = about("fechar-acao", @into, "Já conferido")
    body, = mcp_call("brain_review", { action: "accept_batch", params: { codes: [ close.code, @proposal.code ] }, quote: "ok" }, token: mcp_token(:relay))

    assert_equal [ close.code ], body.dig("data", "accepted"), body.inspect
    assert_equal "#{close.code}, deste mesmo lote, já a encerrou como rejeitada", body.dig("data", "failed").sole["error"]
    assert_not @from.reload.merged?
  end

  test "accepts in one batch a proposal and, after it, the merge that would have settled it" do
    update = about("atualizar-acao", @into, "Mudar o prazo para março")
    codes = [ update.code, @proposal.code ]
    open_batch codes
    assert shown.none?(/encerra também/), "it is decided before the merge's turn"

    assert_difference(-> { Approval.count }, 2) { post_batch codes }
    assert_nil flash[:alert]
    assert @from.reload.merged?
  end

  test "names the first item of the batch that settles another, and accepts the later merge that would have settled it too" do
    both = agent { Proposal.propose(kind: "descartar-acao", summary: "Repetida", target: @from, into: tasks(:centeio), **PROV) }
    codes = [ @proposal.code, propose("TASK-0905", "TASK-0908").code, both.code ]
    open_batch codes
    assert_equal 1, shown.count { it.include?("encerra também a proposta #{both.code}") }
    assert_equal "#{both.code} · #{@proposal.code}, deste mesmo lote, a encerra antes: fica de fora", shown.last

    assert_difference(-> { Approval.count }, 2) { post_batch codes }
    assert [ @from, tasks(:centeio) ].all? { it.reload.merged? }
    assert_equal "Ficou de fora 1 item: #{both.code} (#{@proposal.code}, deste mesmo lote, já a encerrou como aceita).", flash[:alert]
  end

  test "leaves the merge out when the item before it, which it left unsaid, was not accepted after all" do
    update = about("atualizar-acao", @into, "Mudar o prazo para março")
    codes = [ update.code, @proposal.code ]
    open_batch codes
    @answer[:gate][:tickets][update.code] = "vencido"

    assert_nothing_merged { post_batch codes }
    assert [ update, @proposal ].all? { it.reload.pending? }
    assert_match(/#{@proposal.code} \(o conteúdo mudou/, flash[:alert])
  end

  test "leaves out an item that another of the same batch changed under it, and says so" do
    other = propose("TASK-0905", "TASK-0901")
    codes = [ @proposal.code, other.code ]
    open_batch codes

    assert_difference(-> { Approval.count }, 1) { post_batch codes }
    assert @from.reload.merged?
    assert_not tasks(:centeio).reload.merged?, "the merge he read was into the task as it stood before the first one"
    assert other.reload.pending?
    assert_match(/#{other.code} \(o conteúdo mudou/, flash[:alert])
  end

  private
    def agent(&) = acting_as(:agent, &)
    def owner(&) = acting_as(:owner, &)
    def about(kind, target, summary) = agent { Proposal.propose(kind:, summary:, target:, **PROV) }
    def propose(target, into) = agent { Proposal.propose(kind: "unificar-acao", summary: "A mesma tarefa", target:, into:, **PROV) }

    def path_of(command)
      { "actions.merge" => "/tarefas/TASK-0904/unificacao", "proposals.accept" => "/revisao/#{@proposal.code}/aceite",
        "review.accept_batch" => "/revisao/aceite-em-lote" }.fetch(command)
    end

    def params_of(command)
      { "actions.merge" => { into: "TASK-0901" }, "proposals.accept" => {}, "review.accept_batch" => { codes: [ @proposal.code ] } }.fetch(command)
    end

    def mcp_of(command)
      { "actions.merge" => [ "brain_tasks", "merge", { task_id: "TASK-0904", into: "TASK-0901" } ], "proposals.accept" => [ "brain_review", "accept", { proposal_id: @proposal.code } ],
        "review.accept_batch" => [ "brain_review", "accept_batch", { codes: [ @proposal.code ] } ] }.fetch(command)
    end

    def open_gate(command)
      get dev_session_path
      post path_of(command), params: params_of(command), headers: PAGE
      assert_response :unprocessable_content
      @answer = answer_in
    end

    def confirm(command) = post(path_of(command), params: params_of(command).merge(@answer), headers: PAGE)

    def confirm_json(command)
      post "#{path_of(command)}.json", params: params_of(command).merge(@answer).to_json, headers: { "Content-Type" => "application/json" }
    end

    def open_batch(codes)
      get dev_session_path
      post "/revisao/aceite-em-lote", params: { codes: }, headers: PAGE
      @answer = answer_in
    end

    def post_batch(codes) = post("/revisao/aceite-em-lote", params: { codes: }.merge(@answer), headers: PAGE)

    # The dialog's ticket, or a batch's, one per item.
    def answer_in
      tickets = response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h
      { gate: tickets.any? ? { tickets: } : { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }
    end

    def shown
      CGI.unescapeHTML(response.body[%r{<pre[^>]*data-gate-preview[^>]*>(.*?)</pre>}m, 1].to_s).split("\n")
    end

    # The merge's own lines, whatever the command says before them.
    def merge_lines
      lines = shown.map(&:strip)
      lines.drop(lines.index { it.include?("entra em") } || 0)
    end

    def assert_nothing_merged(&)
      assert_no_difference([ Approval, Event, Involvement, TaskBlock, TaskNote ].map { |model| -> { model.count } }, &)
      assert_not @from.reload.merged?
    end
end
