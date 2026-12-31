require "application_system_test_case"

# Limites dos agentes in a real browser (P4-16): the keys, the focus after a press, the subjects that stay open, and no fault of axe's.
class AgentLimitsSystemTest < ApplicationSystemTestCase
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

  %w[ light dark ].each do |scheme|
    test "has no fault of access with every subject open, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      all("main details:not([open]) > summary").each(&:click)
      assert_selector "main details[open]", count: Autonomy::Limits::GROUPS.size + 2
      assert_no_axe_violations
    end
  end

  private
    def assert_focus(id) = assert_selector("##{id}:focus")
    def click_on_label(name) = find("label", text: name, exact_text: true).click
end

# On a phone's width: every subject open, and nothing past the edge.
class AgentLimitsMobileTest < MobileSystemTestCase
  test "fits, with every subject open, and a switch turns by touch" do
    reduce_motion
    visit dev_session_path
    visit settings_agent_limits_path
    all("main details:not([open]) > summary").each(&:click)
    assert_selector "main details[open]", count: Autonomy::Limits::GROUPS.size + 2
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390

    find("#limit-task_close-switch").click
    assert_selector "#limit-task_close-switch[aria-checked=false]"
  end
end
