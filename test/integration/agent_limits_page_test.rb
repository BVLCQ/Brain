require "test_helper"

# Configurações › Limites dos agentes (P4-16, the owner's pick A of `cfg-limites`): the page of the switches, his alone, and what the rest of
# Brain says of them.
class AgentLimitsPageTest < ActionDispatch::IntegrationTest
  Limits = Autonomy::Limits

  setup { get dev_session_path }

  test "shows every switch once, by subject, as it stands, with its label and what each way means" do
    get settings_agent_limits_path

    assert_select "h1", "Limites dos agentes"
    assert_select "#limits-count", "30 de 60 ligadas"
    assert_select "[data-limits-subject]", Limits::SWITCHES.map(&:group).uniq.size
    assert_select "[data-limits-subject] details[open]", 1
    Limits::SWITCHES.each do |switch|
      id = "limit-#{switch.key}"
      assert_select "##{id}-switch[role=switch][aria-checked=#{switch.starts_on?}][aria-labelledby=#{id}-name][aria-describedby=#{id}-means]", 1
      assert_select "label[for=#{id}-switch]", switch.name
      assert_select "##{id}-means", /Ligada: .+\. Desligada: .+\./m
    end
    assert_select "#limits-review-switch[aria-checked=mixed][aria-label='Revisão, o grupo todo: 3 de 6 ligadas']"
    assert_select "#limits-tasks-switch[aria-checked=true]"
    assert_select "[data-limits-block=yours] a[href='#{settings_agents_path}']"
    assert_no_match(/translation missing/i, response.body)
  end

  test "turns one off and back, says so with Desfazer, and records the change" do
    change switch: "task_close", on: "false"

    assert_select "#toasts", /Desligada: Concluir uma tarefa\./
    assert_select "#toasts form[action*=desfazer]"
    assert_select "#limit-task_close-switch[aria-checked=false]"
    assert_select "#limits-count", "29 de 60 ligadas"
    event = changes.sole
    assert_equal({ "name" => "Concluir uma tarefa", "on" => false, "before" => { "task_close" => true }, "after" => { "task_close" => false } }, event.particulars)
    assert_equal({ "task_close" => false }, Preference.current.agent_limits)

    post event_undo_path(event)
    assert_empty Preference.current.agent_limits, "as it starts, so nothing is kept"
    get activity_path
    assert_match(/não deixa mais os agentes trazerem o seu sim: Concluir uma tarefa/, response.body)
  end

  test "turns a whole subject on from a mixed one, then off, and one Desfazer brings each switch back as it was" do
    press_whole "review"
    assert_select "#toasts", /Revisão: 6 chaves ligadas\./
    assert_select "#limits-review-switch[aria-checked=true]"
    press_whole "review"
    assert_select "#limits-review-switch[aria-checked=false]"

    changes.order(id: :desc).each { |event| post event_undo_path(event) }
    assert_empty Preference.current.agent_limits
  end

  test "a page that got old turns nothing the other way, and a switch there is not changes nothing" do
    2.times { change switch: "task_close", on: "false" }
    assert_equal 1, changes.count
    assert_equal false, Preference.current.agent_limits["task_close"]

    [ { switch: "nenhuma", on: "true" }, { subject: "nenhum", on: "true", shown: [ "task_close" ] }, { subject: "review", on: "true" }, { subject: "review", on: "true", shown: [ "task_close" ] }, { switch: "task_close", on: "talvez" }, { switch: "task_close" } ].each do |params|
      assert_no_difference("Event.count") { patch settings_agent_limits_path, params: }
      assert_redirected_to settings_path
    end
  end

  test "a press on a whole subject changes only the switches the page showed" do
    change subject: "extensions", on: "true", shown: %w[ extension_on ]

    assert_select "#toasts", /Ligada: Extensões\./
    assert_equal({ "extension_on" => true }, Preference.current.agent_limits)
    assert_select "#limit-developer_mode-switch[aria-checked=false]"
  end

  test "keeps what he chose about the letters and the copies, and the other way round" do
    acting_as(:owner) { Preference.current.set_letter_keys(false) }
    change switch: "task_close", on: "false"
    acting_as(:owner) { Preference.current.set_letter_keys(true) }

    assert Preference.current.letter_keys?
    assert_equal false, Preference.current.agent_limits["task_close"]
  end

  test "a refused yes keeps him from undoing nothing" do
    change switch: "task_reopen", on: "false"
    acting_as(:relay) { Preference.current.keep_refused_yes(limit: Limits.find("task_reopen"), command: "actions.reopen", words: "sim") }

    post event_undo_path(changes.sole)
    assert_empty Preference.current.agent_limits
  end

  test "Visão geral and Agentes say how many are on" do
    change switch: "task_close", on: "false"

    get settings_path
    assert_select "a[href='#{settings_agent_limits_path}']"
    assert_match "29 de 60 ligadas", response.body
    get settings_agents_path
    assert_select "#agent-limits", /29 de 60 ligadas\./
    assert_select "#agent-limits a[href='#{settings_agent_limits_path}']", "Abrir Limites dos agentes"
  end

  private
    def change(**params)
      patch settings_agent_limits_path, params: params
      assert_redirected_to settings_agent_limits_path
      follow_redirect!
    end

    # The switch of a subject as the page has it, with what its form carries.
    def press_whole(subject)
      get settings_agent_limits_path
      form = css_select("#limits-#{subject}-switch").first.ancestors("form").first
      change **form.css("input[type=hidden]").reject { it["name"] == "_method" }.group_by { it["name"].delete_suffix("[]").to_sym }
        .to_h { |name, inputs| [ name, name == :shown ? inputs.map { it["value"] } : inputs.sole["value"] ] }
    end

    def changes = Event.where(action: "preference_agent_limits_changed")
end
