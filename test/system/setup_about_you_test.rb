require "application_system_test_case"

# Sobre você in a real browser (spec/08 §4, P8-04b): what he types stays through another's write, `p` keeps it and asks the
# agent, `a` applies the proposal without leaving the step, `u` skips; and the same page on a phone.
module AboutYouSteps
  extend ActiveSupport::Concern

  included do
    setup do
      reduce_motion
      acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit "/configuracao/sobre"
      assert_selector "h1", text: "Sobre você"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end
end

class SetupAboutYouTest < ApplicationSystemTestCase
  include AboutYouSteps

  test "asks for the proposal and applies it by the keyboard, and what he types stays meanwhile" do
    fill_in "O que você faz?", with: "Cuido da padaria"
    until_refreshed { acting_as(:owner) { Shift.add(days: "7", start_time: "08:00", end_time: "12:00") } }
    assert_field "O que você faz?", with: "Cuido da padaria"
    attach_file "answers[files][]", file_fixture("manual-do-forno.md")

    find("main h1").click
    until_answered { press "p" }
    assert_selector "h2", text: "Leitura do que você escreveu na configuração"
    assert_field "O que você faz?", with: ""
    assert_equal "", find("#answers input[type=file]").value, "what was sent is not sent again"
    assert_selector "[data-kept]"
    assert_no_axe_violations

    fill_in "O que importa agora?", with: "Abrir o segundo ponto"
    until_refreshed { acting_as(:agent) { Profile.current.propose(about: "Padeiro", prov: "doc", source: "SRC-0901") } }
    assert_selector "[data-proposed=about]", text: "Padeiro"
    find("main h1").click
    until_answered { press "a" }
    assert_no_selector "[data-profile-proposal]"
    assert_selector "h1", text: "Sobre você"
    assert_field "O que importa agora?", with: "Abrir o segundo ponto"
    assert_equal "Padeiro", Profile.current.about

    page.execute_script("document.querySelector('#answers input[type=file]').focus()")
    until_answered { press :control, :enter }
    assert_selector "h1", text: onward
  end

  test "skips the step by its key, says so on Visão geral, and closes the task by answering" do
    find("main h1").click
    until_answered { press "u" }
    assert_selector "h1", text: onward
    visit "/configuracoes"
    assert_no_axe_violations
    within("[data-settings-setup]") { click_link "Sobre você" }
    assert_selector "[data-skipped]", text: "Completar seu perfil"
    assert_no_axe_violations

    fill_in "O que você faz?", with: "Cuido da padaria"
    until_answered { press :control, :enter }
    assert_selector "h1", text: onward
    assert_equal "fechada", Task.find_by!(link: "/configuracao/sobre").status
  end

  private
    # The step that follows, whichever is built.
    def onward = Setup.new.then { it.after(it.find("sobre")) }&.title || "Início"
end

class SetupAboutYouMobileTest < MobileSystemTestCase
  include AboutYouSteps

  test "fits a phone, skipped or with a proposal, and Início with its banner" do
    acting_as(:owner) { Setup::Skip.new(Setup::Answers.step).open }
    acting_as(:agent) { Profile.current.propose(about: "Padeiro " * 40, prov: "doc", source: "SRC-0901") }
    assert_fits "/configuracao/sobre", "[data-profile-proposal]"
    assert_fits "/configuracoes", "[data-settings-setup]"
    Person.where(owner: true).update_all(owner: false)
    assert_fits "/", "[data-setup-banner]"
  end

  private
    def assert_fits(path, part)
      visit path
      assert_selector part
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
      assert_no_axe_violations
    end
end
