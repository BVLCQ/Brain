require "application_system_test_case"
require "support/phone_browser"

# What his phone shows and keeps (P8-18; the pick A of `celular`), in a browser at the way's own `https` address: how it comes in, what only
# the computer does, a computer that does not answer, and an access that is over.
class PhoneTest < ApplicationSystemTestCase
  include PhoneBrowser

  CACHED = <<~JS
    (async () => {
      const kept = {}
      for (const name of await caches.keys()) kept[name] = (await (await caches.open(name)).keys()).map(({ url }) => new URL(url).pathname)
      return kept
    })()
  JS

  RELEASE = Brain::Constants::VERSION

  setup { reduce_motion }

  test "the code of the computer's screen brings the number, and the page opens by itself once he authorises" do
    device = in_person { Device.start_pairing }
    at_the_phone "/celular##{device.pairing_code}"

    assert_text "Confira o número"
    assert_selector "#number", text: device.reload.number
    assert_text "aperte “É este, autorizar” lá"
    assert_accessible_in_both_themes
    let_in(device)

    assert_selector "h1", text: "Início", wait: 10
    at_the_phone "/celular"
    assert_selector "h1", text: "Início"
    assert_equal "/", current_path
  end

  test "the camera's address in a tab that is on the page already does the same" do
    at_the_phone "/celular"
    assert_field "Código do computador"
    at_the_phone "/celular##{in_person { Device.start_pairing }.pairing_code}"
    assert_selector "#number"
    assert_equal "", evaluate_script("location.hash")
  end

  test "typed by hand it does the same, a wrong one says so, and one he refused or that ended goes back to the field" do
    at_the_phone "/"
    assert_equal [ "Este celular ainda não entrou no Brain", "/celular" ], [ find("h1").text, current_path ]
    assert_accessible_in_both_themes
    assert_field_edge_in_both_themes
    fill_in "Código do computador", with: "ZZZZZZZZ"
    click_on "Continuar"
    assert_selector "[role=alert]", text: "Este código não vale"

    over = I18n.t("phones.show.over")
    2.times do |time|
      code = in_person { Device.start_pairing }.pairing_code
      fill_in "Código do computador", with: "#{code.downcase.first(4)} #{code.downcase.last(4)}"
      click_on "Continuar"
      assert_selector "#number"
      time.zero? ? in_person { Device.forget_pairing(Device.waiting.id) } : Device.waiting.update_columns(code_ends_at: 1.second.ago)
      assert_selector "[role=alert]", text: over, wait: 10
    end
  end

  test "a link that leads to what is the computer's says so, inside Brain, and the way back is a press" do
    let_this_phone_in
    at_the_phone "/"
    # As a link in a note of his would.
    execute_script("document.querySelector('main').insertAdjacentHTML('afterbegin', '<a href=\"/configuracoes/privacidade\">Privacidade</a>')")
    click_on "Privacidade"

    assert_selector "main h1", text: "Faça no computador"
    assert_text I18n.t("phones.refused.about")
    assert_accessible_in_both_themes
    click_on "← Início"
    assert_selector "h1", text: "Início"
  end

  test "a computer that is off, or asleep, leaves one page that says what to look at, and it goes by itself" do
    device = let_this_phone_in
    at_the_phone "/tarefas"
    wait_for_the_worker
    door = Brain::PhonePort.number

    front.lead_to nil
    at_the_phone "/tarefas"
    assert_selector "h1", text: "O seu computador não respondeu"
    assert_equal [ "O computador está ligado e acordado?", "Depois de ligar o computador, você entrou na sua conta nele?", I18n.t("offline.phone.some_program") ], all("ol li").map(&:text)
    assert_accessible_in_both_themes
    front.lead_to door
    assert_selector "main h1", text: "Tarefas", wait: 15

    front.lead_to door
    front.silent = true
    asked = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    click_on "TASK-0901", match: :first
    assert_selector "h1", text: "O seu computador não respondeu", wait: 60
    # Turbo's request and then the browser's, eight seconds each. Left alone, Chrome waits half a minute for either.
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - asked, :<, 25
    front.lead_to door
    assert_selector "[data-task-page], main h1", text: "Conferir o forno a lenha", wait: 20
    assert device.reload.let_in?
  end

  test "a page that comes in drops is shown whole, and one that stops in the middle is a computer that did not answer" do
    let_this_phone_in
    in_person { 40.times { |number| Task.create!(Task.first.attributes.except("id", "code", "created_at", "updated_at").merge("title" => "Assar a fornada #{number}")) } }
    at_the_phone "/tarefas"
    wait_for_the_worker
    whole = "document.querySelectorAll('main a').length"
    links, bytes = evaluate_script(whole), evaluate_async("fetch('/tarefas').then((it) => it.arrayBuffer()).then((it) => it.byteLength)")

    # Longer than the worker waits for a computer that says nothing. By a press, and by its address.
    [ -> { execute_script("Turbo.visit('/tarefas?filtro=')") }, -> { at_the_phone "/tarefas?filtro=" } ].each do |way|
      at_the_phone "/decisoes"
      front.drop
      front.slow = 10.0 / (bytes / 2048)
      took = seconds do
        way.call
        assert_selector "main h1", text: "Tarefas", wait: 40
      end
      assert_operator took, :>, 9
      assert_equal links, evaluate_script(whole)
      front.slow = nil
    end

    [ -> { execute_script("Turbo.visit('/tarefas')") }, -> { at_the_phone "/tarefas" } ].each do |way|
      at_the_phone "/decisoes"
      front.drop
      front.stuck = true
      way.call
      assert_selector "h1", text: "O seu computador não respondeu", wait: 30
      front.lead_to Brain::PhonePort.number
      assert_selector "main h1", text: "Tarefas", wait: 20
      assert_equal links, evaluate_script(whole)
    end
  end

  test "a proxy with nobody behind it, and a computer that sleeps, are no answer to a press" do
    let_this_phone_in
    write = lambda do
      at_the_phone "/tarefas/nova"
      wait_for_the_worker
      fill_in "Título", with: "Ligar para o moinho"
      front.drop
    end

    write.call
    front.nobody = true
    find("dialog[open] button[type=submit]").click
    assert_selector "[data-phone-unanswered]"
    assert_field "Título", with: "Ligar para o moinho"
    execute_script("Turbo.visit('/decisoes')")
    assert_selector "h1", text: "O seu computador não respondeu"
    front.lead_to Brain::PhonePort.number

    write.call
    front.silent = true
    find("dialog[open] button[type=submit]").click
    took = seconds { assert_selector "[data-phone-unanswered]", wait: 40 }
    assert_includes 15..26, took
  end

  test "a way that is merely off takes no page away: the access is not over" do
    let_this_phone_in
    at_the_phone "/tarefas"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    in_person { Phone::Way.turn_off }
    asked = "performance.getEntriesByType('resource').filter((it) => it.name.endsWith('#{Phone::Door::ENDED}')).length"
    assert_comes_true("whether it is over, asked twice") { evaluate_script(asked) >= 2 }
    assert_selector "main h1", text: "Tarefas"
  end

  # The worker asks by the address, so the request is Brain's own page's, whoever led here: SameSite=Strict holds the cookie back no more. It is
  # a page to read, which the other site never sees. What writes says where it came from, and the door refuses it.
  test "a link from another site opens his page, and a form of another site writes nothing" do
    let_this_phone_in
    from_another_site = ->(markup) { page.driver.browser.navigate.to("data:text/html,#{ERB::Util.url_encode(markup)}") }
    link = "<a href='#{PhoneDoor::ORIGIN}/'>Brain</a>"
    from_another_site.(link)
    click_on "Brain"
    assert_selector "h1", text: "Este celular ainda não entrou no Brain"

    at_the_phone "/tarefas"
    wait_for_the_worker
    from_another_site.(link)
    click_on "Brain"
    assert_selector "main h1", text: "Início"

    from_another_site.("<form method=post action='#{PhoneDoor::ORIGIN}/tarefas/TASK-0901/descarte'><input name='task[reason]' value='x'><button>Enviar</button></form>")
    assert_no_difference(-> { Event.uncached { Event.count } }) do
      click_on "Enviar"
      assert_no_button "Enviar"
    end
  end

  test "an access that is over takes the open page away, and Voltar, the caches and the tab have nothing of his" do
    device = let_this_phone_in
    at_the_phone "/tarefas"
    wait_for_the_worker
    click_on "TASK-0901", match: :first
    assert_selector "h1", text: "Conferir o forno a lenha"
    execute_script("sessionStorage.setItem('brain-form-x', 'Conferir o forno'); localStorage.setItem('x', '1')")

    in_person { device.take_away }

    assert_selector "h1", text: "Este celular não entra mais", wait: 10
    assert_no_text "forno"
    assert_accessible_in_both_themes
    assert_equal [ {}, 0, 0 ], [ evaluate_async(CACHED), evaluate_script("sessionStorage.length"), evaluate_script("localStorage.length") ]
    # The same page at every address of the history, and no address of a task is left in the bar.
    [ -> { page.go_back }, -> { at_the_phone "/tarefas/TASK-0901" }, -> { at_the_phone "/" } ].each do |way|
      way.call
      assert_current_path "/celular/acesso"
      assert_selector "h1", text: "Este celular não entra mais"
      assert_no_text(/forno/i)
    end
    click_on "Tenho um código"
    assert_field "Código do computador"
    at_the_phone "/"
    assert_selector "h1", text: "Este celular ainda não entrou no Brain"
  end

  test "an access that ended while the phone had no network takes the page away once it has one" do
    device = let_this_phone_in
    at_the_phone "/tarefas"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    front.lead_to nil
    assert_no_selector "turbo-cable-stream-source[connected]", visible: :all, wait: 10
    in_person { device.take_away }
    assert_selector "main h1", text: "Tarefas"
    front.lead_to Brain::PhonePort.number
    assert_selector "h1", text: "Este celular não entra mais", wait: 15
  end

  test "with the page closed when the access ended, the next one says so" do
    device = let_this_phone_in
    in_person { device.take_away }
    at_the_phone "/tarefas"

    assert_equal [ "Este celular não entra mais", "/celular/acesso" ], [ find("h1").text, current_path ]
    click_on "Tenho um código"
    assert_field "Código do computador"
  end

  test "a visit leaves /parado and nothing else in the browser, and an update of Brain takes the old one's place" do
    let_this_phone_in
    at_the_phone "/"
    wait_for_the_worker
    execute_script("caches.open('brain-offline-3.0.0-antigo').then((cache) => cache.put('/parado', new Response('velho')))")
    %w[ /tarefas /tarefas/TASK-0901 /documentos/SRC-0901 /revisao ].each { at_the_phone it }
    assert_equal [ "/parado" ], evaluate_async(CACHED).fetch("brain-offline-#{RELEASE}")
    # Where Brain leads elsewhere the browser goes, and not the worker, whose answer it would refuse.
    at_the_phone "/celular"
    assert_equal [ "/", "Início" ], [ current_path, find("main h1").text ]

    # The browser asks for the worker again with each page, and the new one takes over.
    release "9.9.9"
    assert_comes_true("the new worker's cache alone") do
      evaluate_async("navigator.serviceWorker.getRegistration().then((it) => it.update()).then(() => 1)")
      # By name alone: to open one that the worker takes away at that moment makes it again, empty.
      evaluate_async("caches.keys()") == [ "brain-offline-9.9.9" ]
    end
    assert_equal({ "brain-offline-9.9.9" => [ "/parado" ] }, evaluate_async(CACHED))
    at_the_phone "/tarefas"
    assert_selector "main h1", text: "Tarefas"
  ensure
    release RELEASE
  end

  test "the page catches up after the phone slept, and Voltar never brings one back as it was" do
    let_this_phone_in
    at_the_phone "/tarefas/TASK-0901"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    while_it_sleeps do
      front.lead_to nil
      in_person { Task.find_by!(code: "TASK-0901").revise({ title: "Conferir o forno novo" }) }
      front.lead_to Brain::PhonePort.number
    end
    assert_selector "h1", text: "Conferir o forno novo", wait: 30

    # What the browser says of a page that it had kept whole.
    execute_script("window.old = true; dispatchEvent(new PageTransitionEvent('pagehide', { persisted: true }))")
    assert evaluate_script("document.documentElement.hidden")
    execute_script("dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))")
    assert_selector "h1", text: "Conferir o forno novo"
    assert_nil evaluate_script("window.old"), "asked for again"
  end

  test "an act whose answer was lost is said, and pressed again it is done once" do
    let_this_phone_in
    at_the_phone "/tarefas/nova"
    fill_in "Título", with: "Ligar para o moinho"
    front.mute = true
    find("dialog[open] button[type=submit]").click
    assert_comes_true("the task") { Task.uncached { Task.exists?(title: "Ligar para o moinho") } }
    front.lead_to nil
    assert_selector "[data-phone-unanswered]", text: "Aperte de novo"
    front.lead_to Brain::PhonePort.number

    find("dialog[open] button[type=submit]").click
    assert_selector "main h1", text: "Ligar para o moinho"
    assert_equal 1, Task.where(title: "Ligar para o moinho").count
  end

  test "says how Brain gets to the home screen, for the phone he is on, and not in the window it opens" do
    let_this_phone_in
    at_the_phone "/"
    click_on "Mostrar como"
    assert_selector "[data-icon-steps=android] li", text: "Abra o Brain no Chrome"
    assert_accessible_in_both_themes
    click_on "iPhone"
    assert_selector "[data-icon-steps=iphone] li", text: "Toque em Compartilhar"
    assert_no_selector "[data-icon-steps=android]"
    assert_text "Se ela pedir um código, mostre outro no computador e digite"

    at_the_phone "/"
    # Chrome emulates no window of its own, so the rule for one is made to hold here.
    assert_equal 1, evaluate_script(<<~JS)
      (() => {
        const rules = (list) => [ ...list ].flatMap((it) => [ it, ...(it.cssRules ? rules(it.cssRules) : []) ])
        const own = rules([ ...document.styleSheets ].flatMap((it) => [ ...it.cssRules ])).filter((it) => it.media?.mediaText.includes("display-mode: standalone"))
        own.forEach((it) => { it.media.mediaText = "all" })
        return own.length
      })()
    JS
    assert_no_link "Mostrar como"
  end

  private
    def seconds
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    end

    # A deadline looked at between the browser's answers: a timeout that cuts one in the middle leaves each later answer to the wrong question.
    def assert_comes_true(what, within: 30)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + within
      sleep 0.1 until (come = yield) || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      assert come, what
    end

    def release(version) = silence_warnings { Brain::Constants.const_set(:VERSION, version) }

    def assert_accessible_in_both_themes
      %i[ light dark ].each do |scheme|
        emulate_color_scheme scheme
        assert_no_axe_violations
      end
    end

    # The page has its own `<style>`, so it draws the token by itself (P-22); ThemesTest holds the token at 3:1 on what is around it.
    def assert_field_edge_in_both_themes
      edges = PhonesHelper.colours.map { it[/--brain-field-edge: #(\h{6});/, 1].scan(/../).map(&:hex) }
      %i[ light dark ].zip(edges).each do |scheme, edge|
        emulate_color_scheme scheme
        assert_equal "rgb(#{edge.join(", ")})", evaluate_script("getComputedStyle(document.querySelector('input:not([type=hidden])')).borderTopColor"), scheme
      end
    end

    # The page out of sight and frozen, as a phone in the pocket has it. Chrome shows it again only when it comes back to its tab.
    def while_it_sleeps
      browser = page.driver.browser
      browser.execute_cdp("Page.setWebLifecycleState", state: "frozen")
      yield
      browser.execute_cdp("Page.setWebLifecycleState", state: "active")
      tab = browser.window_handle
      browser.switch_to.new_window(:tab)
      browser.close
      browser.switch_to.window(tab)
      assert_equal "visible", evaluate_script("document.visibilityState")
    end

    def wait_for_the_worker
      evaluate_async("navigator.serviceWorker.ready.then(() => new Promise((done) => { const look = () => navigator.serviceWorker.controller ? done(1) : setTimeout(look, 50); look() }))")
    end

    def evaluate_async(script) = page.evaluate_async_script("const done = arguments[arguments.length - 1]; (#{script.strip.chomp(";")}).then(done, (error) => done(String(error)))")
end
