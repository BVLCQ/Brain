require "application_system_test_case"

# Seu agente and O que você quer usar in a real browser (spec/08 §4, P8-04c): the stages with their keys, a key that never
# presses a control folded away, the switches that follow each other with their count, one Desfazer, and both on a phone.
module ConnectionSteps
  extend ActiveSupport::Concern

  included do
    include ActiveJob::TestHelper, TestExtension

    setup do
      reduce_motion
      AccessToken.delete_all
      Harness.delete_all
      Extension.delete_all
      @harness_machine.install_cli.install("codex")
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def ticked = all("[data-requires-target=choice]").select(&:checked?).map(&:value).sort
end

class SetupConnectionsTest < ApplicationSystemTestCase
  include ConnectionSteps

  test "picks and connects the agent by the keyboard, and no key presses what is folded away" do
    visit "/configuracao/agente"
    assert_selector "details[data-agent-stage=choose][open]"
    assert_no_axe_violations
    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "[role=alert]", text: "Escolha um agente e conecte"
    find("main h1").click
    press "a"
    assert_selector "details[data-agent-stage=connect][open] [data-agent-detail=codex]"
    assert_no_selector "details[data-agent-stage=choose][open]"
    assert_no_axe_violations

    find("details[data-agent-stage=choose] summary").click
    assert_no_selector "details[data-agent-stage=connect][open]"
    find("main h1").click
    assert_no_difference(-> { Run.count }) do
      press "o"
      find("details[data-agent-stage=connect] summary").click
      assert_selector "[data-agent-detail=codex][data-state=detected]"
    end

    find("main h1").click
    page.execute_script("document.querySelector('[data-command=agent-connect]').focus()")
    until_answered { press :enter }
    assert_selector "[data-agent-detail=codex][data-state=running]"
    assert_selector "#agent-picked:focus", text: "Codex"
    perform_enqueued_jobs
    visit "/configuracao/agente"
    assert_selector "[data-agent-answered]", text: "A conexão do Codex passou no teste."
    assert_no_axe_violations
    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "h1", text: "O que você quer usar"
  end

  test "says the token is created as soon as it is, with no reload" do
    visit "/configuracao/agente?agente=outro"
    assert_selector "[data-agent-stage=connect] summary", text: "falta criar o token"
    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "[role=alert]", text: "Crie um token para o seu agente"
    within("#other_agent_form") do
      fill_in "access_token[name]", with: "Agente do notebook"
      click_button
    end
    assert_selector "[data-issued-token]"
    assert_selector "[data-agent-stage=connect] summary", text: "token criado"
    assert_no_selector "[role=alert]", text: "Crie um token para o seu agente"

    token = find("[data-issued-token] input").value
    until_refreshed { acting_as(:owner) { Shift.add(days: "7", start_time: "08:00", end_time: "12:00") } }
    assert_equal token, find("[data-issued-token] input").value, "another's write takes away no token he has not copied (#385)"
    2.times do
      within("[data-agent-detail]") do
        fill_in "access_token[name]", with: "   "
        find("#other_agent_form [type=submit]").click
        assert_selector "[role=alert]", count: 1
      end
      assert_equal token, find("[data-issued-token] input").value, "a refused one takes it away neither"
    end
    visit "/configuracao/agente?agente=outro"
    assert_no_selector "[data-issued-token]"
  end

  test "ticks what a choice needs, unticks what needs it, keeps both through another's write, and undoes in one press" do
    visit "/configuracao/extensoes"
    assert_equal %w[ google granola hindsight jira slack ], ticked
    assert_no_axe_violations
    check "choice_encomendas"
    assert_equal %w[ batches encomendas google granola hindsight jira slack ], ticked
    assert_selector "[data-requires-target=count]", text: "7"
    until_refreshed { acting_as(:owner) { Shift.add(days: "7", start_time: "08:00", end_time: "12:00") } }
    assert_equal %w[ batches encomendas google granola hindsight jira slack ], ticked
    assert_selector "[data-requires-target=count]", text: "7"
    uncheck "choice_batches"
    assert_equal %w[ google granola hindsight jira slack ], ticked
    assert_selector "[data-requires-target=count]", text: "5"

    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "#toasts", text: "Ligadas:"
    assert_equal %w[ google granola hindsight jira slack ], Extension.on.pluck(:name).sort
    until_answered { within("#toasts") { click_button "Desfazer" } }
    assert_empty Extension.on
  end

  test "turns one off by its dialog, and Cancelar and Desligar both come back to the step" do
    acting_as(:owner) { Extension.turn_on("processes") }
    visit "/configuracao/extensoes"
    find("[data-extension-choice=processes] a[role=switch]").click
    assert_selector "dialog[open]", text: "Desligar"
    press :escape
    assert_selector "h1", text: "O que você quer usar"
    find("[data-extension-choice=processes] a[role=switch]").click
    assert_selector "dialog[open]", text: "Desligar"
    until_read
    until_answered { press :control, :enter }
    assert_selector "h1", text: "O que você quer usar"
    assert_empty Extension.on
  end
end

class SetupConnectionsMobileTest < MobileSystemTestCase
  include ConnectionSteps

  test "fits a phone, with an agent picked, another of his own, and the switches" do
    [ "agente", "agente?agente=codex", "agente?agente=outro", "extensoes" ].each do |path|
      visit "/configuracao/#{path}"
      assert_text(/Passo \d+ de #{Setup.new.steps.size}/)
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
      assert_no_axe_violations
    end
  end
end
