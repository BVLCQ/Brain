require "application_system_test_case"
require "support/draft_fixtures"

# Criar com seu agente at a draft (P7-06d, P7-06f; the owner's pick A of `ext-criar`) in a real browser: each control by its key and by the mouse, what
# he is at while his agent writes, in both themes and on a phone. The preview is a stand-in: no program is started.
module DraftsInBrowser
  extend ActiveSupport::Concern
  include DraftFixtures, PackageFixtures::InBrowser, TextFit

  included do
    setup do
      @loaded_before = loaded_now
      read_packages
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end

    teardown do
      put_back(@loaded_before)
      FileUtils.rm_rf([ arriving, offered, drafts ])
    end

    test "reads well in each state, and with each dialog open, in both themes" do
      draft("encomendas_demo") { write_package("encomendas_demo", manifest: { "title" => "P" * 60 }) }
      draft
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit page_of
        assert_selector "[data-draft-reading=ok]"
        assert_sound("ok")
        visit new_settings_extension_draft_publication_path("pedidos_demo")
        assert_selector "dialog#draft-publication[open]"
        assert_sound("publication")
        visit new_settings_extension_draft_removal_path("pedidos_demo")
        assert_selector "dialog#draft-removal[open]"
        assert_sound("removal")
      end
      visit page_of
      find("[data-command=draft-preview]").click
      assert_selector "[data-draft-preview=preparing]"
      demo_ready
      edit_draft { it.sub("1.0.0", "1.1.0") }
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit page_of
        assert_selector "[data-draft-preview=ready] [data-draft-preview-before]"
        with_wide_letters { assert_sound("ready") }
      end
      find("#draft-preview-close").click
      assert_selector "[data-draft-preview=closing]"
      let_go
      assert_selector "[data-draft-preview=none]"
      demo_ready
      edit_draft { "nada" }
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit page_of
        assert_selector "[data-draft-reading=refused]"
        assert_selector "[data-draft-preview=another]"
        assert_sound("refused")
      end
    end
  end

  private
    def page_of(name = "pedidos_demo") = settings_extension_request_path(rascunho: name)

    def assert_sound(what)
      assert_no_axe_violations
      assert_operator evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, what
    end
end

class ExtensionDraftsSystemTest < ApplicationSystemTestCase
  include DraftsInBrowser

  test "follows the agent: the draft appears, and each change is drawn, with the text he writes and the focus where they were" do
    visit settings_extension_request_path(pedir: "outra")
    fill_in "extension-request", with: "Quero uma extensão das fornadas"
    draft
    assert_selector "[data-drafts] a", text: "pedidos_demo"
    assert_field "extension-request", with: "Quero uma extensão das fornadas", focused: true

    find("#extension-draft-pedidos_demo").click
    assert_selector "[data-draft-reading=ok]", text: "v1.0.0"
    find("#extension-request").click
    %w[ 1.1.0 1.2.0 ].each do |version|
      edit_draft { it.sub(/^version: .*/, "version: #{version}") }
      assert_selector "[data-draft-reading=ok]", text: "v#{version}"
      assert_equal "extension-request", evaluate_script("document.activeElement.id")
    end
    edit_draft { "nada" }
    assert_selector "[data-draft-refusal]"
    assert_no_selector "[data-command=offer-read]"
  end

  test "leaves the dialog he has open alone when the draft changes, and the press refuses what it did not show" do
    draft
    visit page_of
    press("d")
    assert_selector "dialog#draft-removal[open]"
    edit_draft { it.sub("1.0.0", "1.1.0") }
    assert_selector "[data-draft-reading]", text: "v1.1.0", visible: :all
    assert_selector "dialog#draft-removal[open]"
    until_read
    press(:control, :enter)
    assert_selector "#toasts", text: "mudou depois que você abriu a tela"
    assert_predicate drafts.join("pedidos_demo"), :directory?

    press("d")
    assert_selector "dialog#draft-removal[open]"
    until_read
    press(:control, :enter)
    assert_selector "#toasts", text: "Rascunho pedidos_demo apagado."
    assert_empty drafts.children
  end

  test "asks once at a time: no other look while one is on its way, and again after it, answered or not" do
    draft
    visit page_of
    execute_script(<<~JS)
      window.looks = []
      const real = window.fetch
      window.fetch = (address, options) => {
        if (!String(address).includes("criar.json")) return real(address, options)
        return new Promise((answer, fail) => window.looks.push({ fail, patience: Boolean(options.signal) }))
      }
      document.querySelector("[data-controller~=update-job]").setAttribute("data-update-job-interval-value", 50)
    JS
    asked = -> { evaluate_script("window.looks.length") }
    wait_until("a look") { asked.call == 1 }
    sleep 0.5
    assert_equal 1, asked.call
    assert evaluate_script("window.looks[0].patience"), "one that never comes is given up"
    execute_script("window.looks[0].fail(new Error('Brain stopped'))")
    wait_until("another look") { asked.call == 2 }
  end

  test "all by keyboard: opens the preview, closes it, installs, explains publishing and asks for another" do
    draft("encomendas_demo") { write_package("encomendas_demo") }
    draft
    visit page_of
    press("p")
    assert_selector "[data-draft-preview=preparing]"
    demo_ready
    assert_selector "[data-draft-preview=ready] [data-command=demo-enter]"
    press("x")
    assert_selector "[data-draft-preview=closing]"
    let_go
    assert_selector "[data-draft-preview=none]"

    press("i")
    assert_selector "dialog#extension-offer[open]"
    press(:escape)
    assert_no_selector "dialog[open]"
    assert_selector "[data-draft-reading=ok]"
    assert_not Extension.exists?(name: "pedidos_demo")
    press("i")
    assert_selector "dialog#extension-offer[open]"
    until_read
    press(:control, :enter)
    assert_selector "[data-step=install][aria-current=step] [data-draft-installed]"
    assert_current_path page_of
    press("u")
    assert_selector "dialog#draft-publication[open]", text: "O Brain não publica nada"
    execute_script("navigator.clipboard.writeText = async (text) => { window.copied = text }")
    press("c")
    assert_selector "dialog#draft-publication button", text: "Copiado"
    assert_match(/a extensão pedidos_demo/, evaluate_script("window.copied"))
    press(:escape)
    assert_no_selector "dialog[open]"

    press("n")
    assert_selector "[data-step=ask][aria-current=step]"
    execute_script("document.querySelector('[data-drafts] a').focus()")
    press("j")
    press(:enter)
    assert_selector "[data-drafts] a[aria-current=page]", text: "encomendas_demo"
  end

  private
    def press(*keys)
      keyboard = page.driver.browser.action
      keyboard.key_down(:control) if keys.include?(:control)
      keyboard.send_keys(*keys.without(:control))
      keyboard.key_up(:control) if keys.include?(:control)
      keyboard.perform
    end
end

class ExtensionDraftsMobileSystemTest < MobileSystemTestCase
  include DraftsInBrowser
end
