require "application_system_test_case"

# Conectores e fontes in a real browser (spec/08 §4, P8-04d): what he types survives leaving, another's write and a refusal, the
# keys, Sondar live and in place, and the page on a phone.
module SourceSteps
  extend ActiveSupport::Concern

  included do
    include ConnectedAgent

    setup do
      reduce_motion
      AccessToken.delete_all
      Harness.delete_all
      Extension.update_all(enabled: false)
      turn_on "google", "slack", "git_repos"
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def write_a_shift(day) = acting_as(:owner) { Shift.add(days: day, start_time: "08:00", end_time: "12:00") }
end

class SetupSourcesTest < ApplicationSystemTestCase
  include SourceSteps

  test "keeps what he typed and ticked through leaving, another's write and a refusal, until it is listed" do
    visit "/configuracao/conectores"
    assert_no_axe_violations
    assert_selector "[data-requires-target=count]", text: "0"
    until_answered { find("main footer .btn-primary").click }
    assert_selector "#sources-missing:focus", text: "Marque o que pode ser lido"
    check "source_gmail_read"
    fill_in "source_gmail_name", with: "Caixa Principal!"
    fill_in "source_gmail_target", with: "a caixa “principal”"
    fill_in "source_slack_name", with: "canal-expansao-demo"
    assert_selector "[data-requires-target=count]", text: "1"
    kept = lambda do
      assert_field "source_gmail_name", with: "Caixa Principal!"
      assert_field "source_gmail_target", with: "a caixa “principal”"
      assert_field "source_slack_name", with: "canal-expansao-demo"
      assert_checked_field "source_gmail_read"
      assert_unchecked_field "source_slack_read"
      assert_selector "[data-requires-target=count]", text: "1"
    end

    find("main h1").click
    press "v"
    assert_selector "h1", text: "O que você quer usar"
    visit "/configuracao/conectores"
    kept.call
    until_refreshed { write_a_shift "6" }
    kept.call

    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "#source_gmail_error", text: "sem espaço nem acento"
    assert_selector "#source_gmail_name:focus"
    assert_selector "#source_slack_error", text: "não marcou"
    kept.call
    assert_no_axe_violations
    until_refreshed { write_a_shift "7" }
    kept.call
    assert_empty Source.all

    fill_in "source_gmail_name", with: "caixa-principal"
    fill_in "source_slack_name", with: ""
    until_answered { press :control, :enter }
    assert_selector "#toasts", text: "Na lista: caixa-principal."
    visit "/configuracao/conectores"
    assert_selector "[data-source-choice=gmail] [data-listed]", text: /a caixa .*principal.* · caixa-principal/
    assert_field "source_gmail_target", with: ""
    assert_field "source_gmail_name", with: ""
    assert_unchecked_field "source_gmail_read"
    assert_selector "[data-requires-target=count]", text: "1"
  end

  test "refuses what to read when it is too long, with all of it still there, as a paste brings it" do
    long = "project = FORNO #{"AND key != FORNO-1 " * 34}AND project != FINANCEIRO"
    visit "/configuracao/conectores"
    check "source_slack_read"
    fill_in "source_slack_name", with: "socios"
    find_field("source_slack_target").click
    execute_script("document.execCommand('insertText', false, arguments[0])", long)
    until_answered { find("main footer .btn-primary").click }
    assert_selector "#source_slack_error", text: "no máximo 500 caracteres"
    assert_selector "#source_slack_target:focus"
    assert_field "source_slack_target", with: long
    assert_empty Source.all
  end

  test "asks his agent by the key, and shows what it found in place, with what he was typing left alone" do
    @harness_machine.install_program("claude-code")
    connect_agent
    visit "/configuracao/conectores"
    fill_in "source_gmail_name", with: "caixa-principal"
    find("main h1").click
    until_answered { press "s" }
    assert_selector "[data-command=connection-probe][disabled]"
    assert_selector "#connector:focus"
    assert_no_axe_violations

    tools = Source::Kind.find("gmail").tools_for("claude-code").map { { "name" => it, "inputs" => [] } }
    @harness_machine.answer = lambda do |_call|
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate("type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d",
        "is_error" => false, "permission_denials" => [], "result" => JSON.generate("tools" => tools)), code: 0, timed_out: false)
    end
    page.execute_script("window.livePage = 'the same page'")
    perform_enqueued_jobs

    assert_selector "[data-finding=gmail][data-found=true]"
    assert_selector "[data-finding=gcal][data-found=false]"
    assert_no_selector "[id^=run_]"
    assert_field "source_gmail_name", with: "caixa-principal"
    assert_equal "the same page", page.evaluate_script("window.livePage")
    assert_no_axe_violations
  end

  test "turns one on by its dialog, and comes back with what he typed" do
    visit "/configuracao/conectores"
    fill_in "source_gmail_name", with: "caixa-principal"
    find("[data-extension-off=jira] a").click
    assert_selector "dialog[open]", text: "Jira"
    press :escape
    assert_no_selector "dialog[open]"
    find("[data-extension-off=jira] a").click
    assert_selector "dialog[open]", text: "Jira"
    until_read
    until_answered { press :control, :enter }
    assert_selector "[data-source-choice=jira]"
    assert_field "source_gmail_name", with: "caixa-principal"

    fill_in "source_jira_name", with: "projeto-forno"
    until_refreshed { acting_as(:owner) { Extension.find_by!(name: "jira").turn_off } }
    assert_no_selector "[data-source-choice=jira]"
    fill_in "source_gmail_name", with: "caixa-demo"
    until_refreshed { acting_as(:owner) { Extension.turn_on("jira") } }
    assert_field "source_jira_name", with: "projeto-forno"
    assert_field "source_gmail_name", with: "caixa-demo"
  end
end

class SetupSourcesMobileTest < MobileSystemTestCase
  include SourceSteps

  test "fits a phone, wide letters too, with sources listed, a refusal and a check that failed" do
    acting_as(:owner) { %w[ gmail slack ].each { |kind| Source.add(kind:, key: "nome-curto-tao-comprido-quanto-o-brain-aceita-num-nome-de-#{kind}", target: "canal-#{"comprido" * 20}") } }
    connect_agent
    Connections::Probe.create!(connection: "google", status: "ok", tools: [ { "name" => "mcp__google__search", "inputs" => [] } ])
    acting_as(:owner) { Connections::Kinds.start_probe }
    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    perform_enqueued_jobs
    visit "/configuracao/conectores"
    assert_selector "[data-command=run-retry]"
    fits
    check "source_github_read"
    fill_in "source_github_name", with: "/pasta/que/nao/existe-demo"
    until_answered { find("main footer .btn-primary").click }
    assert_selector "#source_github_error"
    fits
  end

  private
    def fits
      page.execute_script("window.letters ??= new CSSStyleSheet()")
      [ "", "* { letter-spacing: 0.12em !important; transition: none !important }" ].each do |style|
        wide, window = page.evaluate_script(<<~JS, style)
          ((style) => {
            window.letters.replaceSync(style)
            document.adoptedStyleSheets = [ window.letters ]
            return [ document.documentElement.scrollWidth, document.documentElement.clientWidth ]
          })(arguments[0])
        JS
        assert_operator wide, :<=, window, style
      end
      page.execute_script("document.adoptedStyleSheets = []")
      assert_no_axe_violations
    end
end
