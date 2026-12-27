require "application_system_test_case"
require_relative "../support/demo_stand_in"

# Ver a demo in a real browser (P-17, P8-04l): a real demo opened, entered and closed by the keys and the mouse; its card, which
# follows the demo by itself; and the band, which is on the demo's pages and over none of them.
module DemoPages
  extend ActiveSupport::Concern
  include DemoStandIn

  included do
    setup do
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    def on_the_card
      visit "/configuracao/inicio"
      assert_selector "h1", text: "Bem-vindo ao Brain"
      assert_page_settled
    end

    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    # Whether the band is what he would press there.
    def band_at?(x, y) = page.evaluate_script("!!document.elementFromPoint(#{x}, #{y})?.closest('[data-demo-band]')")

    # Another computer's letters are wider than this one's: a row that just fits here has to wrap there.
    def assert_wraps_on_a_narrower_screen(what)
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 300, height: 780, deviceScaleFactor: 1, mobile: true)
      assert_no_sideways_scroll("#{what}, at 300 px")
    ensure
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
    end

    def assert_no_sideways_scroll(what)
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), what
    end

    # The band stays at the top of the window, over nothing the page begins with, and what he jumps to stops below it. The page
    # learns a band that grew in the next frame (demo_band_controller.js), so the measure waits for that, and fails without it.
    def assert_band_covers_nothing(what)
      told = using_wait_time(10) do
        page.evaluate_async_script(<<~JS)
          const done = arguments[0], band = document.querySelector("[data-demo-band]"), until = performance.now() + 5000
          const look = () => {
            const told = getComputedStyle(document.documentElement).getPropertyValue("--demo-band") === `${band.offsetHeight}px`
            told || performance.now() > until ? done(told) : requestAnimationFrame(look)
          }
          look()
        JS
      end
      assert told, "the page knows how tall the band is, #{what}"
      covered = page.evaluate_script(<<~JS)
        (() => {
          const band = document.querySelector("[data-demo-band]"), box = () => band.getBoundingClientRect()
          const next = band.nextElementSibling, visible = (element) => element.getBoundingClientRect().height > 0
          const under = [ next, next.nextElementSibling ].filter(Boolean).find(visible).getBoundingClientRect().top < box().bottom - 1
          scrollTo(0, 400)
          const lost = Math.abs(box().top) > 0.5
          const jumps = [ ...document.querySelectorAll("main a, main button, main h2") ].filter(visible)
          const hidden = jumps.filter((element) => { element.scrollIntoView({ block: "start" }); return element.getBoundingClientRect().top < box().bottom - 1 })
          scrollTo(0, 0)
          return under ? "what the page begins with" : lost ? "the band left the window" : hidden.map((element) => element.textContent.trim()).join(", ")
        })()
      JS
      assert_empty covered, what
    end
end

class SetupDemoSystemTest < ApplicationSystemTestCase
  include DemoPages

  test "opens a real demo in a tab of its own, signed in, and closes it from there, and he is still in his Brain" do
    Demo.spawner = @said_before.second
    on_the_card
    find("main h1").click
    press "c"
    assert_selector "[data-beginning=ver-a-demo] a[aria-current=true]", text: "Escolhido"
    assert_page_settled
    find("main h1").click
    until_answered { press :control, :enter }
    assert_selector "[data-demo=preparing] #demo-standing", text: /Preparando a demonstração|Começando/
    # The card follows it by itself: nobody touches the page until it is ready.
    assert_selector "[data-demo=ready]", wait: 500
    folder = demo_folders.sole

    find("main h1").click
    demo = window_opened_by { press "c" }
    within_window(demo) do
      assert_selector "h1", text: "Início", wait: 60
      assert_equal folder.status["port"], URI(current_url).port
      assert_no_match(/code=/, current_url)
      assert page.evaluate_script("window.opener === null && document.referrer === ''"), "the demo knows nothing of the tab it came from"
      assert_selector "[data-demo-band]", text: "Esta é a demonstração. Nada aqui é seu."
      click_link "Pessoas"
      assert_text "Marina-demo"
      assert_selector "[data-demo-band]"
      assert_title "Demonstração · Pessoas"
      find("[data-demo-band] summary", text: "Fechar e apagar").click
      click_button "Apagar agora"
      assert_selector "h1", text: "A demonstração fechou"
    end
    demo.close

    assert_selector "[data-beginning=ver-a-demo] a", text: "Escolher", wait: 60
    assert_not folder.path.exist?
    visit "/tarefas"
    assert_selector "h1", text: "Tarefas"
    assert_no_selector "[data-demo-band]"
  end

  test "follows the demo by itself, keeps the focus where he left it, and tells one that died" do
    demo_says(state: "preparing", step: "database")
    on_the_card
    assert_selector "[data-demo=preparing]", text: "criando o banco de dados dela (2 de 4)"
    page.execute_script("document.querySelector('#demo-close').focus()")

    demo_says(state: "preparing", step: "content")
    assert_selector "#demo-standing", text: "colocando os dados da padaria (3 de 4)", wait: 15
    demo_ready
    assert_selector "[data-demo=ready] #demo-close:focus", text: "Fechar e apagar", wait: 15
    %w[ light dark ].each do |scheme|
      emulate_color_scheme(scheme)
      on_the_card
      assert_selector "[data-demo=ready]"
      assert_no_axe_violations
    end

    let_go
    assert_selector "[data-demo=ended]", text: "Abrir outra", wait: 30
    find("main h1").click
    until_answered { press "x" }
    assert_includes @spawned, "sweep"
    # The sweep's process is stood in for: what it deletes goes here.
    demo_folders.each(&:delete)
    assert_selector "[data-beginning=ver-a-demo] a", text: "Escolher", wait: 15
  end

  test "asks where the demo stands as often as each state needs, on the card the page keeps" do
    demo_says(state: "preparing", step: "content")
    on_the_card
    # Turbo's progress bar has a timer of its own, of 300 ms, on a page that is slow to come: it is not the card's.
    page.execute_script("window.asked = []; const set = setInterval; window.setInterval = (look, every) => { if (every !== 300) asked.push(every); return set(look, every) }")
    folder = demo_ready
    assert_selector "[data-demo=ready]", wait: 15
    assert_equal [ 10_000 ], page.evaluate_script("asked"), "seldom through the hours it is ready"

    folder.ask_to_close
    page.execute_script("Turbo.visit(location.href, { action: 'replace' })")
    assert_selector "[data-demo=closing]"
    assert_equal [ 10_000, 2_000 ], page.evaluate_script("asked")
    let_go
    folder.delete
    assert_selector "[data-beginning=ver-a-demo] a", text: "Escolher", wait: 7
  end

  test "names the tab as the demo's, by a full load, a visit and a refresh in place" do
    inside_the_demo
    visit "/"
    assert_title "Demonstração · Início"
    click_link "Pessoas"
    assert_selector "h1", text: "Pessoas"
    assert_title "Demonstração · Pessoas"
    page.execute_script("document.title = 'outra'; Turbo.visit(location.href, { action: 'replace' })")
    assert_title "Demonstração · Pessoas"
  end

  test "asks once before it deletes the demo, and Tab and Enter alone never do" do
    folder = inside_the_demo
    visit "/"
    assert_page_settled
    press :tab
    assert_selector "[data-demo-band] summary:focus"
    press :enter
    assert_selector "[data-demo-band] details[open]", text: "Não dá para desfazer."
    assert_not folder.asked_to_close?
    assert_band_covers_nothing("with its question open")
    assert_no_axe_violations

    click_button "Apagar agora"
    assert_selector "h1", text: "A demonstração fechou"
    assert folder.asked_to_close?
    box = page.evaluate_script("(({ top, height }) => [ top, height - innerHeight ])(document.body.getBoundingClientRect())")
    assert_equal 0, box.first, "the page's colour begins at the top of the window"
    assert_operator box.last, :>=, 0, "and fills it"
  end

  test "keeps no service worker of the demo's, which would outlive it" do
    page.evaluate_async_script("const done = arguments[0]; navigator.serviceWorker.ready.then((worker) => worker.unregister()).then(done)")
    inside_the_demo
    visit "/"
    assert_page_settled
    worker = using_wait_time(10) do
      page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        navigator.serviceWorker.ready.then(() => done("registered"))
        setTimeout(() => done("none"), 2000)
      JS
    end
    assert_equal "none", worker
  end

  test "lets the drawer, a dialog and the panels beside a list keep their place, with the band in sight" do
    inside_the_demo
    visit "/configuracoes/aparencia"
    assert_page_settled
    beside = page.evaluate_script(<<~JS)
      (() => {
        document.querySelector("main ul.menu").closest("nav").parentElement.style.minHeight = "3000px"
        scrollTo(0, 900)
        const top = document.querySelector("main ul.menu").getBoundingClientRect().top - document.querySelector("[data-demo-band]").getBoundingClientRect().bottom
        scrollTo(0, 0)
        return top
      })()
    JS
    assert_operator beside, :>=, 0, "Configurações' menu stops below the band"

    find("main h1").click
    press "?"
    assert_selector "dialog#cheatsheet[open]"
    assert_not band_at?(720, 20), "a dialog is over it"
    press :escape
  end

  test "shows the band in both themes, on a page of the shell and on one of the setup" do
    inside_the_demo
    %w[ light dark ].each do |scheme|
      emulate_color_scheme(scheme)
      [ "/", "/configuracao/inicio", "/configuracao/app" ].each do |path|
        visit path
        assert_selector "[data-demo-band]", count: 1
        assert_band_covers_nothing(path)
        assert_no_axe_violations
      end
    end
  end
end

class SetupDemoMobileTest < MobileSystemTestCase
  include DemoPages

  test "fits every state's card on a phone" do
    [ -> { demo_says }, -> { demo_ready }, -> { let_go } ].each do |change|
      change.call
      on_the_card
      assert_selector "[data-demo] #demo-close"
      assert_no_sideways_scroll("the card")
      assert_no_axe_violations
      assert_wraps_on_a_narrower_screen("the card")
    end
  end

  test "keeps the band clear of every page, at 390 px" do
    inside_the_demo
    [ "/", "/tarefas", "/planejamento", "/configuracoes/aparencia", "/configuracao/voce" ].each do |path|
      visit path
      assert_selector "[data-demo-band] summary", text: "Fechar e apagar"
      assert_no_sideways_scroll(path)
      assert_band_covers_nothing(path)
      assert_no_axe_violations
    end

    find("[data-demo-band] summary").click
    assert_text_fits "[data-demo-band]", "[data-demo-band]"
    assert_wraps_on_a_narrower_screen("the band, with its question open")
    assert_band_covers_nothing("the band, as tall as its question makes it")
    visit "/"
    click_button "Abrir o menu"
    assert_selector "#shell-sidebar", visible: true
    assert_not band_at?(40, 20), "the drawer is over it"
    apart = page.evaluate_script("document.querySelector('#toasts').getBoundingClientRect().top - document.querySelector('[data-demo-band]').getBoundingClientRect().bottom")
    assert_operator apart, :>=, 0, "a toast is far from it"
  end
end
