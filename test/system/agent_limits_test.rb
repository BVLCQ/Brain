require "application_system_test_case"

# Limites dos agentes in a real browser (P4-16, P4-16b): the keys, the focus after a press, the subjects that stay open, the search, what he
# changed, what was refused, and no fault of axe's.
module AgentLimitsWorld
  private
    def limit(choices) = acting_as(:owner) { Preference.current.change_agent_limits(choices, name: "x") }

    def refuse(key, command, words, code: nil)
      acting_as(:relay) { Preference.current.keep_refused_yes(limit: Autonomy::Limits.find(key), command:, words:, code:) }
    end
end

class AgentLimitsSystemTest < ApplicationSystemTestCase
  include AgentLimitsWorld

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit settings_agent_limits_path
    assert_selector "h1", text: "Limites dos agentes"
  end

  test "the keys walk the switches in view and press the one reached, and the focus stays there" do
    execute_script "document.getElementById('limits-tasks-switch').focus()"
    send_keys "j"
    assert_focus "limit-task_close-switch"
    send_keys :space
    assert_selector "#toasts", text: "Desligada: Concluir uma tarefa."
    assert_selector "#limit-task_close-switch[aria-checked=false]"
    assert_focus "limit-task_close-switch"

    send_keys "j", :enter
    assert_selector "#limit-task_due-switch[aria-checked=false]"
    assert_focus "limit-task_due-switch"
    send_keys "k", "k", :space
    assert_selector "#limits-tasks-switch[aria-checked=true]"
    assert_focus "limits-tasks-switch"
  end

  test "a subject opens from the keyboard and is open still after a switch of it turns" do
    find("#limits-plan summary").send_keys :enter
    click_on_label "Criar um objetivo ou projeto"
    assert_selector "#limit-plan_add-switch[aria-checked=true]"
    assert_selector "#limits-plan details[open]"
    assert_selector "#limits-plan-switch[aria-checked=mixed]"
  end

  test "/ goes to the search, which finds a switch and what has none by what they say, and Esc brings the page back" do
    leave_the_list
    send_keys "/"
    assert_focus "limits-search"
    send_keys "REABRIR  uma tarefa"
    assert_equal %w[ task_reopen ], limits_shown
    assert_selector "[data-limits-subject]", count: 1

    fill_in "limits-search", with: "CÓPIA do backup"
    assert_empty limits_shown
    assert_selector "[data-limits-block=yours] li", text: "Voltar para uma cópia do backup"
    assert_selector "[data-limits-block=yours]", text: "Nenhum agente faz isto, nem com o seu sim."
    assert_no_selector "[data-limits-block=alone]"

    send_keys :escape
    assert_field "limits-search", with: ""
    assert_current_path settings_agent_limits_path
    assert_selector "[data-limits-subject]", count: Autonomy::Limits::GROUPS.size
    assert_equal [ "limits-tasks" ], all("main details[open]").map { it.find(:xpath, "..")["id"] }
  end

  test "a search that finds nothing says so, with what was typed as text, and Ver todas ends it" do
    fill_in "limits-search", with: "pão $& <b>de queijo</b>"
    assert_selector "[role=status]", text: "Nada com “pão $& <b>de queijo</b>”. Tente o nome da tela, como Tarefas ou Drive."
    assert_no_selector "[data-limits-subject]"
    assert_no_selector "main details"

    click_button "Ver todas"
    assert_selector "[data-limits-subject]", count: Autonomy::Limits::GROUPS.size
    assert_no_text "Nada com"
    assert_focus "limits-search"
  end

  test "a switch pressed under a search leaves the search as it was" do
    fill_in "limits-search", with: "reabrir"
    until_answered { find("#limit-task_reopen-switch").click }

    assert_selector "#limit-task_reopen-switch[aria-checked=false]"
    assert_field "limits-search", with: "reabrir"
    assert_includes limits_shown, "task_reopen"
    assert_no_selector "[data-limit=task_close]"
  end

  test "the switch of a subject waits while a search or Mudadas hides one of its rows, says why, and acts again with all in view" do
    limit "task_close" => false
    visit settings_agent_limits_path
    why = "A chave de um assunto inteiro só funciona com todas as chaves dele à vista."
    assert_no_text why

    fill_in "limits-search", with: "reabrir uma tarefa"
    assert_text why
    whole = find("#limits-tasks-switch[aria-disabled=true]")
    assert_equal [ why, "limits-whole-waits" ], [ whole["title"], whole["aria-describedby"] ]
    whole.click
    whole.send_keys :space
    whole.send_keys :enter

    fill_in "limits-search", with: ""
    assert_no_text why
    click_button "Mudadas por você · 1"
    assert_equal({ "task_close" => false }, Preference.current.reload.agent_limits)
    assert_selector "#limits-tasks-switch[aria-disabled=true]"
    click_button "Mudadas por você · 1"
    assert_selector "#limits-tasks-switch:not([aria-disabled], [title], [aria-describedby])"
    until_answered { find("#limits-tasks-switch").click }
    assert_selector "#limits-tasks-switch[aria-checked=true]"
    assert_selector "#limit-task_close-switch[aria-checked=true]"
  end

  test "p pressed twice permits one, and the next only once it could be read" do
    refuse "plan_add", "plan.add_goal", "pode criar esse"
    refuse "calendar_send", "focus.apply", "ok, põe na agenda"
    visit settings_agent_limits_path
    leave_the_list
    assert_selector "[data-refusal=calendar_send] [data-read]"
    until_answered { send_keys "p" }
    assert_selector "[data-refusal=plan_add] [aria-keyshortcuts=p]"
    send_keys "p"
    assert_selector "[data-refusal=plan_add] [data-read]"
    assert_equal({ "calendar_send" => true }, Preference.current.reload.agent_limits)

    until_answered { send_keys "p" }
    assert_equal({ "calendar_send" => true, "plan_add" => true }, Preference.current.reload.agent_limits)
  end

  test "back on the page with a search typed, clearing it closes what he had closed" do
    fill_in "limits-search", with: "reabrir uma tarefa"
    assert_equal %w[ task_reopen ], limits_shown
    until_visited(settings_agents_path) { click_link "Agentes", exact: true, match: :first }
    until_visited(settings_agent_limits_path) { page.go_back }
    assert_field "limits-search", with: "reabrir uma tarefa"
    assert_equal %w[ task_reopen ], limits_shown

    fill_in "limits-search", with: ""
    assert_selector "[data-limits-subject]", count: Autonomy::Limits::GROUPS.size
    assert_equal [ "limits-tasks" ], all("main details[open]").map { it.find(:xpath, "..")["id"] }
  end

  test "Mudadas por você leaves the ones he changed, Voltar puts one back, and r puts back the rest" do
    limit "task_close" => false, "plan_add" => true, "door_open" => true
    visit settings_agent_limits_path
    click_button "Mudadas por você · 3"
    assert_equal %w[ door_open plan_add task_close ], limits_shown.sort
    assert_no_selector "[data-limits-block]"
    click_button "Mudadas por você · 3"
    assert_selector "[data-limits-block=yours]"

    find("[data-limit=task_close] [data-command=agent-limit-reset]").send_keys :enter
    assert_selector "#limit-task_close-switch[aria-checked=true]"
    assert_focus "limit-task_close-switch"
    click_button "Mudadas por você · 2"
    leave_the_list
    until_answered { send_keys "r" }
    assert_selector "#toasts", text: "Tudo de volta ao começo."
    assert_empty Preference.current.reload.agent_limits
    assert_selector "[data-limits-subject]", count: Autonomy::Limits::GROUPS.size
    assert_selector "#limits-changed[disabled][aria-pressed=false]", text: "Mudadas por você · 0"
    leave_the_list
    assert_no_difference("Event.count") { send_keys "r" }
  end

  test "what is refused arrives on the open page, p permits the last one, and the list opens with all of them" do
    fill_in "limits-search", with: "plano"
    until_refreshed { refuse "plan_add", "plan.add_goal", "pode criar esse" }
    assert_selector "#limits-refusals", text: "1 pedido ouviu não"
    assert_field "limits-search", with: "plano"
    until_refreshed { refuse "calendar_send", "focus.apply", "ok, põe na agenda" }
    assert_selector "[data-refusal]", count: 1
    find("#limits-refusals summary").send_keys :enter
    assert_selector "[data-refusal]", count: 2

    leave_the_list
    assert_selector "[data-refusal=calendar_send] [data-read]"
    until_answered { send_keys "p" }
    assert_selector "#toasts", text: "Permitido: Pôr ou tirar blocos da sua agenda. O que ele quis não foi feito: agora peça de novo ao agente."
    assert_selector "[data-refusal=calendar_send]", text: "permitido: peça de novo"
    assert_selector "[data-refusal]", count: 2
    assert_equal({ "calendar_send" => true }, Preference.current.reload.agent_limits)

    find("[data-refusal=plan_add] [data-command=agent-limit-permit][data-read]").send_keys :enter
    assert_selector "#limits-refusals", text: "Nada barrado agora"
    assert_selector "[data-refusal=plan_add] a:focus", text: "Fazer no Brain"
    send_keys :enter
    assert_current_path planning_path
  end

  test "Shift and the cheat sheet show the three keys, each on its control" do
    limit "task_close" => false
    refuse "plan_add", "plan.add_goal", "pode criar esse"
    visit settings_agent_limits_path
    click_button "Atalhos desta página"
    within("dialog#cheatsheet") do
      { "/" => "Procurar uma chave", "p" => "Permitir: Criar um objetivo ou projeto", "r" => "Voltar ao começo" }.each do |key, name|
        assert_selector "li[data-keyshortcuts='#{key}']", text: name
      end
    end
  end

  %w[ light dark ].each do |scheme|
    test "has no fault of access with every subject open, in the #{scheme} theme" do
      limit "task_close" => false
      refuse "plan_add", "plan.add_goal", "pode criar esse"
      visit settings_agent_limits_path
      emulate_color_scheme(scheme)
      all("main details:not([open]) > summary").each(&:click)
      assert_selector "main details[open]", count: Autonomy::Limits::GROUPS.size + 2
      assert_no_axe_violations
    end
  end

  private
    def assert_focus(id) = assert_selector("##{id}:focus")
    def click_on_label(name) = find("label", text: name, exact_text: true).click
    def limits_shown = all("[data-limit]").map { it["data-limit"] }
    # The page's own keys come from no field and no item of the list.
    def leave_the_list = find("main h1").click
end

# On a phone's width: every subject open, and nothing past the edge, with the longest words an agent may send.
class AgentLimitsMobileTest < MobileSystemTestCase
  include AgentLimitsWorld

  test "fits, with every subject open, and a switch turns by touch" do
    limit "plan_add" => true
    refuse "task_reopen", "actions.reopen", "m" * 300, code: "TASK-0906"
    refuse "plan_close", "plan.close_goal", "pode fechar", code: "GOAL-91"
    reduce_motion
    visit dev_session_path
    visit settings_agent_limits_path
    all("main details:not([open]) > summary").each(&:click)
    assert_selector "main details[open]", count: Autonomy::Limits::GROUPS.size + 3
    assert_selector "[data-refusal]", count: 2
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390

    find("#limit-task_close-switch").click
    assert_selector "#limit-task_close-switch[aria-checked=false]"

    within("#toasts") { click_button "Fechar" }
    fill_in "limits-search", with: "w" * 80
    assert_text "Nada com “w"
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    click_button "Ver todas"
    find("[data-refusal=plan_close] [data-command^=agent-limit-permit]").click
    assert_selector "[data-refusal=plan_close]", text: "permitido: peça de novo"
  end
end
