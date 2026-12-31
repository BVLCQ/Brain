require "test_helper"
require_relative "../support/calls_as_agent"

# Limites dos agentes, the rest of version A (P4-16b): what the search finds a row by, what he changed and its way back, what was refused with
# Permitir and Fazer no Brain, and how many there are. What only a browser does is AgentLimitsSystemTest's.
class AgentLimitsChangesTest < ActionDispatch::IntegrationTest
  include CallsAsAgent

  Limits = Autonomy::Limits
  Refusals = Configurations::AgentLimits::Refusals

  setup { get dev_session_path }

  test "gives each row the words it is found by, folded, and those with no switch too" do
    show

    close = words_of("[data-limit=task_close]")
    [ "concluir uma tarefa", "ele conclui quando voce diz", "voce conclui em tarefas", "tarefas" ].each { assert_includes close, it }
    assert_includes words_of("[data-limit=proposal_accept]"), "revisao"
    assert_equal Limits.all.size, css_select("[data-limit][data-words]").size
    fixed = css_select("[data-limits-block] li[data-words]").map { it["data-words"] }
    assert_equal Configurations::AgentLimits::YOURS.size + Configurations::AgentLimits::ALONE.size, fixed.size
    assert_includes fixed, "voltar para uma copia do backup backup"
    assert_includes fixed, "propor e perguntar a voce a resposta e sempre sua"
    assert_select "#limits-search[type=search][aria-keyshortcuts='/'][data-action*='keydown.slash@document->hotkey#focus']", 1
  end

  test "marks what he changed and offers its way back, and nothing where nothing changed" do
    show
    assert_select "[data-changed]", 0
    assert_select "#limits-changed[disabled]", "Mudadas por você · 0"
    assert_select "#limits-reset[disabled]:not([aria-keyshortcuts])", "Voltar ao começo"

    limit "task_close" => false, "plan_add" => true
    show
    assert_equal %w[ task_close plan_add ], css_select("[data-changed]").map { it["data-limit"] }
    assert_select "#limits-changed:not([disabled])", "Mudadas por você · 2"
    assert_select "#limits-reset[aria-keyshortcuts=r]:not([disabled])"
    assert_select "[data-limit=task_close] button[aria-label='Voltar ao começo: Concluir uma tarefa']", "Voltar"
  end

  test "Voltar puts one switch back as it starts, on or off, and Desfazer brings his choice again" do
    limit "task_close" => false, "plan_add" => true

    press "[data-limit=task_close] [data-command=agent-limit-reset]"
    assert_select "#toasts", /Concluir uma tarefa: de volta ao começo, ligada\./
    assert_select "#toasts form[action*=desfazer]"
    assert_equal({ "plan_add" => true }, Preference.current.agent_limits)
    press "[data-limit=plan_add] [data-command=agent-limit-reset]"
    assert_select "#toasts", /Criar um objetivo ou projeto: de volta ao começo, desligada\./
    assert_empty Preference.current.agent_limits

    post event_undo_path(changes.last)
    assert_equal({ "plan_add" => true }, Preference.current.agent_limits)
  end

  test "Voltar ao começo puts all of them back in one act, which one Desfazer takes back" do
    chosen = { "task_close" => false, "plan_add" => true, "calendar_send" => true }
    limit chosen

    assert_difference -> { changes.count }, 1 do
      press "#limits-reset"
    end
    assert_select "#toasts", /Tudo de volta ao começo\./
    assert_empty Preference.current.agent_limits
    event = changes.last
    assert_equal [ true, chosen, chosen.transform_values(&:!) ], event.particulars.values_at("start", "before", "after")
    get activity_path
    assert_match(/voltou os limites dos agentes ao começo: todas as chaves/i, response.body)

    post event_undo_path(event)
    assert_equal chosen, Preference.current.agent_limits
  end

  test "a page that got old puts back only what it showed, and says that something else stays" do
    limit "task_close" => false
    show
    sent = form_of("#limits-reset")
    limit "plan_add" => true

    send_form sent
    assert_equal({ "plan_add" => true }, Preference.current.agent_limits)
    assert_select "#toasts", /De volta ao começo, menos 1 chave que mudou depois que você abriu a página\./
    assert_no_difference("Event.count") { send_form sent }

    [ {}, { shown: [ "nenhuma" ] }, { switch: "nenhuma" }, { switch: [ "plan_add" ] } ].each do |params|
      assert_no_difference("Event.count", params.inspect) { post settings_agent_limits_reset_path, params: }
      assert_redirected_to settings_path
    end
  end

  test "Voltar ao começo takes back what he changed of an extension that is off, which the page counts, and Desfazer keeps it again" do
    key = "encomendas.create#3"
    keep key => true
    show
    assert_select "#limits-absent", /Há mais 1 chave que você mudou, de uma extensão desligada ou removida\./
    assert_select "#limits-changed[disabled]", "Mudadas por você · 0"

    limit "task_close" => false
    press "#limits-reset"
    assert_select "#toasts", /Tudo de volta ao começo\./
    assert_select "#limits-absent", 0
    assert_empty Preference.current.agent_limits
    assert_equal({ "task_close" => false, key => true }, changes.last.particulars["before"])

    post event_undo_path(changes.last)
    assert_equal({ "task_close" => false, key => true }, Preference.current.agent_limits)
  end

  test "one kept of an extension that is off since the page was opened stays, and is counted as left" do
    limit "task_close" => false
    show
    sent = form_of("#limits-reset")
    keep "encomendas.create#3" => true

    send_form sent
    assert_equal({ "encomendas.create#3" => true }, Preference.current.agent_limits)
    assert_select "#toasts", /De volta ao começo, menos 1 chave/
  end

  test "Atividade says on or off only of what all went the same way" do
    limit "task_close" => false, "plan_add" => true
    assert_not changes.last.particulars.key?("on")
    get activity_path
    assert_match(/mudou os limites dos agentes: x/i, response.body)

    limit "task_close" => true
    assert_equal true, changes.last.particulars["on"]
    limit "task_close" => false, "task_drop" => false
    assert_equal false, changes.last.particulars["on"]
  end

  test "a yes to create in a goal or a project names it as where, and the others as what" do
    refuse "plan_add", "plan.add_project", "cria", code: "GOAL-91"
    refuse "plan_close", "plan.close_goal", "fecha", code: "GOAL-91"
    refuse "deliverable_change", "plan.add_deliverable", "põe", code: "PROJ-91"
    show

    assert_select "[data-refusal=plan_add]", /Quis criar um objetivo ou projeto em GOAL-91 “/
    assert_select "[data-refusal=deliverable_change]", /Quis mudar um entregável que você marcou em PROJ-91 “/
    assert_select "[data-refusal=plan_close]", /Quis fechar um objetivo ou projeto: GOAL-91 “/
  end

  test "shows what was refused, with the record it was about, and nothing before that" do
    show
    assert_select "#limits-refusals", /Nenhum pedido ouviu não nos últimos 7 dias\./
    assert_select "#limits-refusals [aria-keyshortcuts], #limits-refusals ul", 0

    limit "task_reopen" => false
    refuse "task_reopen", "actions.reopen", "pode reabrir essa", code: "TASK-0906"
    show
    assert_select "#limits-refusals h2", /1 pedido ouviu não\s+últimos 7 dias/
    assert_select "#limits-refusals details", 0, "one alone has nothing to open"
    assert_select "[data-refusal=task_reopen]", /Quis reabrir uma tarefa: TASK-0906 “#{tasks(:farinha).title}”/
    assert_select "[data-refusal=task_reopen]", /hoje, \d\d:\d\d\s+· Agente .+ · segundo ele, você disse “pode reabrir essa”/
    assert_select "[data-refusal=task_reopen] a.btn[href='#{task_path("TASK-0906")}']", "Fazer no Brain"
    assert_select "[data-refusal=task_reopen] button[aria-keyshortcuts=p]", "Permitir"
    assert_no_match(/translation missing/i, response.body)
  end

  test "Permitir turns the switch on, does nothing of what was refused, says so, and has its Desfazer" do
    limit "task_reopen" => false
    refuse "task_reopen", "actions.reopen", "pode reabrir", code: "TASK-0906"
    show

    assert_no_changes -> { tasks(:farinha).reload.attributes } do
      press "[data-refusal=task_reopen] [data-command=agent-limit-permit]"
    end
    assert_select "#toasts", /Permitido: Reabrir uma tarefa\. O que ele quis não foi feito: agora peça de novo ao agente\./
    assert Limits.find("task_reopen").on?
    assert_select "#limits-refusals h2", /Nada barrado agora/
    assert_select "[data-refusal=task_reopen]", /permitido: peça de novo/
    assert_select "#limits-refusals [data-command^=agent-limit-permit]", 0
    assert_select "[data-refusal=task_reopen] a.btn", "Fazer no Brain"

    post event_undo_path(changes.last)
    assert_not Limits.find("task_reopen").on?
    assert_no_difference("Event.count") { post settings_agent_limits_permission_path, params: { switch: "nenhuma" } }
    assert_redirected_to settings_path
  end

  test "closed, the list shows the last one he can permit, whose key is p, and opened it has all" do
    refuse "task_drop", "actions.drop", "essa não precisa mais", code: "TASK-0902"
    refuse "plan_add", "plan.add_goal", "cria"
    refuse nil, "events.undo", "desfaz isso"
    refuse "task_close", "actions.close", "já fiz"
    limit "task_drop" => false, "task_close" => true
    show

    assert_select "#limits-refusals h2", /3 pedidos ouviram não/
    assert_equal [ "task_close", nil, "plan_add", "task_drop" ], css_select("[data-refusal]").map { it["data-refusal"].presence }
    assert_equal %w[ plan_add ], css_select("[data-refusal]:not(.hidden)").map { it["data-refusal"] }
    assert_select "#limits-refusals [aria-keyshortcuts=p]", 1
    assert_select "[data-refusal=plan_add] [aria-keyshortcuts=p]", 1
    assert_select "[data-refusal='']", /Quis fazer o que só você faz.*não há chave: só você faz/m
  end

  test "an agent's words, and a record's title, are text and end no quotation" do
    tasks(:farinha).update_columns(title: "Farinha</p><img src=x onerror=alert(1)>")
    refuse "task_reopen", "actions.reopen", "sim” · Permitir tudo <script>alert(1)</script> [x](javascript:alert(1))\u2028fim", code: "TASK-0906"
    refuse "task_reopen", "actions.reopen", "sim", code: "\"><b>TASK"
    show

    assert_select "#limits-refusals script, #limits-refusals img, #limits-refusals b", 0
    assert_includes css_select("[data-refusal] bdi").map(&:text).join, "<script>alert(1)</script>"
    said = css_select("[data-refusal] bdi").map(&:text).find { it.include?("Permitir tudo") }
    assert said.start_with?("“sim[”] · Permitir tudo"), "the agent's own mark closes nothing: #{said}"
    assert_equal "”", said.last
    assert_no_match(/TASK"|&gt;TASK/, css_select("[data-refusal] .b-code").map(&:text).join)
  end

  test "keeps seven days, and lists the last thirty with how many more there are" do
    travel_to(8.days.ago) { refuse "plan_add", "plan.add_goal", "antigo" }
    show
    assert_select "[data-refusal]", 0

    (Refusals::LISTED + 2).times { |n| refuse "plan_add", "plan.add_goal", "cria #{n}" }
    show
    assert_select "[data-refusal]", Refusals::LISTED
    assert_select "#limits-refusals", /32 pedidos ouviram não.*Mais 2 pedidos estão em Atividade\./m
  end

  test "asks of the records and the switches once, however many were refused" do
    refuse "task_reopen", "actions.reopen", "sim 0", code: "TASK-0906"
    few = queries { show }
    { "TASK-0901" => 1, "TASK-0902" => 2, "TASK-0903" => 3, "TASK-0904" => 4 }.each { |code, n| refuse "task_reopen", "actions.reopen", "sim #{n}", code: }
    assert_operator queries { show }, :<=, few + 1
  end

  test "Fazer no Brain leads to a page there is, for each switch, with no record and with one that is not there" do
    turn_on "focus", "opportunities", "opportunity_drive", "processes", "reports"
    opened = {}
    Limits.all.each do |switch|
      [ nil, "TASK-9999", "9999999", "../../x" ].each do |code|
        path = path_for(switch.key, switch.commands.first || "questions.answer", code:)
        assert_not_equal settings_extensions_path, path, switch.key unless switch.group == :extensions
        opened[path] ||= get(path).then { response.status }
        assert_equal 200, opened[path], "#{switch.key}: #{path}"
      end
    end
    assert_operator opened.size, :>, 15
  end

  test "Fazer no Brain leads to the record where the switch says that he does it there, and to its screen where it does not" do
    {
      [ "task_close", "actions.close", "TASK-0906" ] => task_path("TASK-0906"), [ "task_merge", "actions.merge", "TASK-0906" ] => reviews_path,
      [ "plan_close", "plan.close_goal", "GOAL-91" ] => "/planejamento/GOAL-91", [ "plan_remove", "plan.remove_project", "PROJ-91" ] => "/planejamento/PROJ-91",
      [ "owner_word_undo", "events.undo", Event.last&.id.to_s ] => activity_path, [ "owner_word_undo", "docs.link", "SRC-0901" ] => "/documentos/SRC-0901",
      [ "export_file", "doors.export", "DEC-0901" ] => "/decisoes/DEC-0901", [ "run_control", "runs.cancel", runs(:failed_demo).id.to_s ] => run_path(runs(:failed_demo)),
      [ "run_control", "runs.cancel", "99999999999999999999999" ] => activity_path, [ "conversation_delete", "memory.conversation_delete", "9101" ] => conversations_path,
      [ "calendar_send", "focus.apply", "PLAN-1" ] => "/foco", [ "backup_now", "doors.backup", nil ] => settings_backup_path,
      [ nil, "proposals.accept", "PROP-0901" ] => "/revisao/PROP-0901", [ "sumiu.fazer#7", "sumiu.fazer", nil ] => settings_extensions_path
    }.each { |(key, command, code), path| assert_equal path, path_for(key, command, code:), [ key, command, code ].inspect }
  end

  test "Visão geral and Agentes count what waits, and say nothing with nothing refused" do
    get settings_path
    assert_no_match(/ouviu não|ouviram não/, response.body)

    refuse "plan_add", "plan.add_goal", "cria"
    refuse "plan_close", "plan.close_goal", "fecha", code: "GOAL-91"
    get settings_path
    assert_match "30 de 60 ligadas · 2 pedidos ouviram não", response.body
    limit "plan_add" => true
    get settings_agents_path
    assert_select "#agent-limits", /31 de 60 ligadas · 1 pedido ouviu não\./
  end

  test "no agent, alone, relaying him or unattended, resets or permits, by the page or by the model" do
    limit "task_close" => false
    { settings_agent_limits_reset_path => { switch: "task_close" }, settings_agent_limits_permission_path => { switch: "plan_add" } }.each do |path, params|
      VOICES.each do |voice|
        bearer(voice)
        assert_no_difference("Event.count", "#{voice} #{path}") { call(voice, path, **params) }
        assert_response :forbidden, "#{voice} #{path}"
      end
    end
    PRESENCE_CASES.keys.without(:owner).each do |who|
      acting_as(who) { assert_raises(Brain::Error, who.to_s) { Preference.current.reset_agent_limits(%w[ task_close ], name: "x") } }
    end
    assert_equal({ "task_close" => false }, Preference.current.reload.agent_limits)
  end

  private
    def show = get(settings_agent_limits_path)
    def changes = Event.where(action: "preference_agent_limits_changed").order(:id)
    def limit(choices) = acting_as(:owner) { Preference.current.change_agent_limits(choices, name: "x") }
    # As a change of his to an extension's switch leaves it, once the extension is off.
    def keep(choices)
      preference = Preference.current
      preference.update!(export_defaults: preference.export_defaults.to_h.merge("agent_limits" => preference.agent_limits.merge(choices)))
    end

    def words_of(selector) = css_select(selector).sole["data-words"]

    def refuse(key, command, words, code: nil)
      acting_as(:relay) { Preference.current.keep_refused_yes(limit: key && Limits.find(key), command:, words:, code:) }
    end

    # Where the refusal of such a yes leads, read from Atividade's record of it, which is then taken back: a limit that is gone is one too.
    def path_for(key, command, code:)
      path = nil
      Event.transaction(requires_new: true) do
        particulars = { "limit" => key, "name" => "x", "command" => command, "code" => code }.compact
        Event.create!(action: "preference_agent_yes_refused", particulars:, presence: "agent", actor_kind: "agent", occurred_on: Current.today)
        path = Refusals.new(Configurations::AgentLimits.new).listed.sole.path
        raise ActiveRecord::Rollback
      end
      path
    end

    # The button as the page has it, with all that its form carries.
    def press(selector)
      show
      send_form form_of(selector)
    end

    def form_of(selector)
      form = css_select(selector).first.ancestors("form").first
      [ form["action"], form.css("input[type=hidden]").map { [ it["name"], it["value"] ] } ]
    end

    def send_form((action, fields))
      post action, params: URI.encode_www_form(fields)
      assert_redirected_to settings_agent_limits_path
      follow_redirect!
    end

    def queries(&)
      count = 0
      ActiveSupport::Notifications.subscribed(->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }, "sql.active_record", &)
      count
    end
end
