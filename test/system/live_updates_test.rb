require "application_system_test_case"
require "support/served_fields"

# Live updates (E-13, spec/04 §7): a write from another session, here an agent's (its command runs the same model method
# a CLI or MCP call will, P3), reaches the owner's open page without a reload. The page refreshes in place, morphed, so
# its counts and cards follow, and the activity drawer gains the entry; what the owner opened on the page stays open.
class LiveUpdatesTest < ApplicationSystemTestCase
  include ServedFields

  AGENT = { presence: "agent", actor_name: "claude-code" }.freeze
  SOURCE = { prov: "observado", source: "SRC-0007" }.freeze

  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "a task an agent opens lands under the chosen KPIs, which stay chosen" do
    visit "/tarefas?filtro=abertas,feitas"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    mark_the_page

    task = Current.set(**AGENT) { Task.open(title: "Renovar o alvará da vigilância sanitária", **SOURCE) }

    assert_selector "[data-column=aberta] [data-card=#{task.code}]"
    assert_equal %w[ abertas feitas ], all("[data-kpi][data-chosen]").map { it["data-kpi"] }
    assert_current_path "/tarefas?filtro=abertas,feitas"
    assert_same_page
  end

  test "a task an agent opens lands on Tarefas, its count and the open drawer without a reload" do
    visit tasks_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    open_count = kpi("abertas")
    click_button "Atividade"
    within("#activity") { assert_text "Nada aconteceu ainda" }
    mark_the_page

    task = Current.set(**AGENT) { Task.open(title: "Renovar o alvará da vigilância sanitária", **SOURCE) }

    assert_selector "[data-column=aberta] [data-card=#{task.code}]", text: "Renovar o alvará da vigilância sanitária"
    assert_selector "[data-kpi=abertas]", text: (open_count + 1).to_s
    within "#activity" do
      assert_selector "tbody tr:first-child [data-activity-who]", text: "Agente claude-code"
      assert_selector "tbody tr:first-child [data-activity-what]", text: "Abriu #{task.code}"
      assert_no_text "Nada aconteceu ainda"
    end
    assert_selector "#activity h2", text: "Atividade", visible: true
    assert_equal "true", find("button[aria-controls=activity]")["aria-expanded"]
    assert_same_page
  end

  test "Início's numbers and Revisão's badge follow an agent's writes" do
    badge = ReviewQueue.new.total
    mine_open = find("[data-number=mine_open] .stat-value").text.to_i
    mark_the_page

    Current.set(**AGENT) do
      Task.open(title: "Encomendar caixas para os panetones", **SOURCE)
      Question.ask(text: "A Marina-demo confirma a encomenda de Natal?", **SOURCE)
    end

    assert_selector "[data-number=mine_open] .stat-value", text: (mine_open + 1).to_s
    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s }
    assert_same_page
  end

  test "an agent's markup arrives as text, on the card and in the drawer" do
    visit tasks_path
    click_button "Atividade"
    within("#activity") { assert_text "Nada aconteceu ainda" }

    task = Current.set(presence: "agent", actor_name: %(<img src=x onerror="window.pwned=1">)) do
      Task.open(title: %(<script>window.pwned=2</script> Calibrar as balanças), **SOURCE)
    end

    assert_selector "[data-card=#{task.code}] [data-card-title]", text: "<script>window.pwned=2</script> Calibrar as balanças"
    within("#activity tbody tr", text: "Abriu #{task.code}") { assert_selector "[data-activity-who]", text: %(Agente “<img src=x onerror=["]window.pwned=1["]>”) }
    assert_no_selector "#activity img, [data-board] script", visible: :all
    assert_nil page.evaluate_script("window.pwned")
  end

  test "keeps the jump menu open with what the owner typed" do
    visit tasks_path
    click_button "Ir para…"
    fill_in "jump-query", with: "forno"
    mark_the_page

    task = Current.set(**AGENT) { Task.open(title: "Limpar a coifa da cozinha", **SOURCE) }

    assert_selector "[data-card=#{task.code}]", visible: :all
    assert_selector "dialog#jump[open]"
    assert_equal "forno", find_field("jump-query").value
    assert_same_page
  end

  test "keeps the person j selected while their row follows a new task they owe" do
    visit people_path
    send_keys "j"
    assert_selector "[data-person=heitor-demo][data-selected]"
    mark_the_page

    task = Current.set(**AGENT) { Task.open(title: "Heitor-demo envia a escala de dezembro", owner: "heitor-demo", **SOURCE) }

    assert_selector "[data-person=heitor-demo]", text: task.code
    assert_selector "[data-person=heitor-demo][data-selected]"
    assert_selector "[data-selected]", count: 1
    assert_same_page
  end

  # Linha do tempo lists the newest first, so a win recorded now lands above the one recorded before it, in the same
  # day's list: the selection stays on its record, not on its position, and ↵ still opens that record.
  test "keeps the j selection on its record when a new row arrives above it in the same list" do
    earlier = Current.set(**AGENT) { Win.record(title: "Forno novo conferido pelo técnico", **SOURCE) }
    visit timeline_path
    send_keys "j", "k"
    assert_selector "[data-item=#{earlier.code}][data-selected]"
    mark_the_page

    win = Current.set(**AGENT) { Win.record(title: "Fornada de Natal entregue ao mercado", **SOURCE) }

    assert_selector "[data-day] li:first-child[data-item=#{win.code}] + li[data-item=#{earlier.code}]"
    assert_selector "[data-item=#{earlier.code}][data-selected]"
    assert_selector "[data-selected]", count: 1
    assert_same_page

    send_keys :enter
    assert_current_path Nav.record_path(earlier.code)
  end

  # A refresh can take the selected row away (an item of Revisão resolved from another session): the row now in its
  # place, or the last one, takes the selection and the focus, so j/k and ↵ go on working without a click.
  test "moves the j selection to the next row when a refresh takes the selected one away" do
    visit reviews_path
    8.times { has_selector?("[data-review=ASK-0901][data-selected]", wait: 0) ? break : send_keys("j") }
    assert_selector "[data-review=ASK-0901][data-selected]"
    following = page.evaluate_script(<<~JS)
      (row => (row.nextElementSibling || row.previousElementSibling).dataset.review)(document.querySelector("[data-review=ASK-0901]"))
    JS
    mark_the_page

    Current.set(presence: "owner") { questions(:empreiteiro).drop(reason: "resolvido por telefone") }

    assert_no_selector "[data-review=ASK-0901]"
    assert_selector "[data-review=#{following}][data-selected]"
    assert_selector "[data-selected]", count: 1
    assert_same_page

    send_keys :enter
    assert_current_path %r{/revisao}
    assert_selector "li[aria-current=true][data-review=#{following}]"
  end

  test "keeps what the owner is typing through a refresh" do
    visit command_probes_path
    fill_in "command_probe[note]", with: "um campo já mudado"
    fill_in "command_probe[title]", with: "Encomendar farinha de centeio"
    badge = ReviewQueue.new.total
    mark_the_page

    until_refreshed { Current.set(**AGENT) { Question.ask(text: "A farinha de centeio chega na sexta?", **SOURCE) } }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s }
    assert_equal "Encomendar farinha de centeio", find_field("command_probe[title]").value
    assert_equal "um campo já mudado", find_field("command_probe[note]").value
    assert_same_page

    until_answered { click_button "Registrar item" }
    assert_selector "[data-testid=probe-list] li", text: "Encomendar farinha de centeio"
    assert_equal "", find_field("command_probe[title]").value, "the form the owner sent takes its fresh render"
    assert_equal "", find_field("command_probe[note]").value
  end

  # A list is judged whole, whichever of its options the morph is at (P7-01f). On three of the Core's forms, since none has the four kinds.
  test "keeps a form half filled through a refresh, whatever its fields are, and gives a list he left alone its fresh choice" do
    weekday = "[name='backup[weekday]']"
    { settings_backup_path => { "[name='backup[folder]']" => "/Volumes/Forno", weekday => :other }, settings_agents_path => { "#access_token_name" => "Codex", "#access_token_write" => true },
      question_path("ASK-0901") => { "#question-reply" => "meio escrito" } }.each do |path, fields|
      visit path
      execute_script("document.querySelectorAll('main details').forEach((it) => { it.open = true })")
      mark_the_page
      left = fields.to_h do |css, value|
        control = find(css)
        value == :other ? control.find("option:not([selected])", match: :first).select_option : control.set(value)
        [ css, value == :other ? control.value : value ]
      end
      find("main h1").click
      refresh_from_an_agent
      left.each { |css, value| assert_equal value, page.evaluate_script("(it => it.type === 'checkbox' ? it.checked : it.value)(document.querySelector(arguments[0]))", css), css }
      assert_same_page
    end

    # As if the page had been drawn before the day changed: with another day marked, and with none, where the first shows.
    [ "list.options[list.options[0].value === arguments[1] ? 1 : 0].defaultSelected = true", "list.selectedIndex = 0" ].each do |drawn|
      visit settings_backup_path
      execute_script("document.querySelectorAll('main details').forEach((it) => { it.open = true })")
      mark_the_page
      saved = find(weekday).value
      execute_script("const list = document.querySelector(arguments[0]); list.selectedOptions[0].defaultSelected = false; #{drawn}", weekday, saved)
      assert_not_equal saved, find(weekday).value
      refresh_from_an_agent
      assert_equal saved, find(weekday).value, drawn
      assert_same_page
    end
  end

  # What he did not touch follows every change, not the first alone: saving another field would write an old one over it.
  test "follows a setting saved twice elsewhere in a form he left alone, and saves over none of it" do
    weekday, time = "[name='backup[weekday]']", "[name='backup[time]']"
    visit settings_backup_path
    open_every_part
    mark_the_page
    [ [ 5, "04:00" ], [ 2, "05:00" ], [ 6, "02:00" ], [ 1, "06:00" ] ].each do |day, hour|
      until_refreshed { save_backup("weekday" => day, "time" => hour) }
      assert_equal [ day.to_s, hour ], [ find(weekday).value, find(time).value ]
    end

    find("[name='backup[keep]']").find("option[value='12']").select_option
    find("main h1").click
    [ 7, 3 ].each { |day| until_refreshed { save_backup("weekday" => day) } }
    assert_equal %w[ 3 12 ], [ find(weekday).value, find("[name='backup[keep]']").value ]
    assert_same_page
    find("[data-backup-form] button[data-command=backup-settings]").click
    assert_selector "#toasts .alert"
    assert_equal [ 3, "06:00", 12 ], Backup::Settings.current.then { [ it.weekday, it.time, it.keep ] }
  end

  # The page that refuses a save draws what he sent as if it were the server's: it is still his, and what he did not touch is not.
  test "keeps what he sent and was refused through every change made elsewhere, and what he left alone follows" do
    weekday, time, keep, folder = %w[ weekday time keep folder ].map { "[name='backup[#{it}]']" }
    visit settings_backup_path
    open_every_part
    find(folder).set("Documentos/cópias")
    find(weekday).find("option[value='4']").select_option
    2.times do
      find("[data-backup-form] button[data-command=backup-settings]").click
      assert_selector "[data-backup-refusal]"
      assert_page_settled
      open_every_part
      find("main h1").click
      [ [ 5, "04:00", 4 ], [ 2, "05:00", 12 ], [ 4, "02:00", 8 ], [ 1, "06:00", 4 ] ].each do |day, hour, copies|
        until_refreshed { save_backup("weekday" => day, "time" => hour, "keep" => copies) }
        assert_equal [ "Documentos/cópias", "4", hour, copies.to_s ], [ folder, weekday, time, keep ].map { find(it).value }
      end
    end

    find(folder).set("")
    find("[data-backup-form] button[data-command=backup-settings]").click
    assert_no_selector "[data-backup-refusal]"
    assert_page_settled
    open_every_part
    find("main h1").click
    [ 6, 3 ].each do |day|
      until_refreshed { save_backup("weekday" => day) }
      assert_equal day.to_s, find(weekday).value, "saved, it is his no more"
    end
  end

  test "says a refusal over a form with a control that hides the form's own list of them" do
    visit new_task_path
    assert_selector "dialog[open] form"
    execute_script("document.querySelector('dialog[open] form').insertAdjacentHTML('beforeend', '<input type=hidden name=elements disabled>')")
    find("dialog[open] [data-form-field=title]").set("Trocar a borracha da porta")
    find("dialog[open] [data-form-field=due]").set("nunca mais")
    find("dialog[open] form [type=submit]").click
    assert_selector "dialog[open] [data-field-error], dialog[open] [data-form-error]"
  end

  test "judges a list, a text and a tick as they stood before the refresh, in every order the server changes them" do
    visit settings_backup_path
    open_every_part
    find("main h1").click
    assert_a_list_is_his_or_the_servers "[name='backup[weekday]']"

    # Typed in and put back as it was: his no more.
    find("[name='backup[folder]']").then { |field| field.value.then { |before| field.set("/Volumes/Zero"); field.set(before) } }
    find("main h1").click
    %w[ /Volumes/Um /Volumes/Dois /Volumes/Um ].each do |folder|
      refresh_with "[name='backup[folder]']", "it.setAttribute('value', args[0])", folder
      assert_equal folder, find("[name='backup[folder]']").value
    end

    assert_a_group_is_his_or_the_servers

    visit settings_agents_path
    open_every_part
    2.times { find("#access_token_write").click }
    find("main h1").click
    [ true, false, true, true, false ].each do |ticked|
      refresh_with "#access_token_write", "it.toggleAttribute('checked', args[0])", ticked
      assert_equal ticked, evaluate_script("document.querySelector('#access_token_write').checked")
    end
  end

  test "keeps a toast the owner has not dismissed through a refresh" do
    launcher = Original::InFolder.launcher
    Original::InFolder.launcher = ->(_command) { }
    visit document_path("SRC-0901")
    click_button "Mostrar na pasta"
    assert_selector "#toasts .alert", count: 1, text: "A pasta abriu com SRC-0901."
    badge = ReviewQueue.new.total
    mark_the_page

    Current.set(**AGENT) { Question.ask(text: "A ata da reunião da obra pode ser arquivada?", **SOURCE) }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s }
    assert_selector "#toasts .alert", count: 1, text: "A pasta abriu com SRC-0901."
    assert_same_page
    within("#toasts") { click_button "Fechar" }
    assert_no_selector "#toasts .alert"
  ensure
    Original::InFolder.launcher = launcher
  end

  # A visit that replaces the page unsubscribes the owner's stream and subscribes it again. Under load the socket ran the
  # two side by side, the subscribe while the unsubscribe was still under way, and left the stream unsubscribed: a change
  # that landed next never reached the page (#303). Here the unsubscribe is held until the subscribe has arrived.
  test "a task an agent opens right after a visit lands, though the visit's unsubscribe was slow" do
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    socket = hold_the_next_unsubscribe

    within("aside") { click_on "Tarefas" }
    assert socket[:received].pop(timeout: 10), "the page subscribed again"
    socket[:release] << true
    assert_equal %i[ subscribed unsubscribed ], Array.new(2) { socket[:ran].pop(timeout: 10) }.sort
    # The subscribe command runs first, but Rails posts the stream's pubsub registration to the event loop
    # (Channel::Streams#stream_from), and sends its confirmation from that posted task. A write that races the
    # registration is dropped in silence by SubscriberMap#broadcast, and the page, though subscribed, never hears
    # of it — the flake of #1, which had no round-trip to the browser between the two. The write waits for the
    # registration's confirmation instead.
    assert socket[:confirmed].pop(timeout: 10), "the stream is registered for broadcasts"

    task = Current.set(**AGENT) { Task.open(title: "Trocar a borracha da porta da câmara fria", **SOURCE) }

    # The morph rides the stream: under a loaded runner the stock 2s budget is below the bound it guards (#40), the
    # socket queues above already wait 10. A stream that never delivers still fails this — the card never comes.
    assert_selector "[data-column=aberta] [data-card=#{task.code}]", text: "Trocar a borracha da porta da câmara fria", wait: 10
  end

  # The save and the preview of what he had just typed travel together, and the preview's answer lands between the save's
  # 303 and the page it leads to (#104). The page is busy meanwhile, as in a morph under load, so it follows the 303 late.
  test "keeps the toast and its Desfazer when a field's preview is answered around the save" do
    read, saved = Form::Preview.method(:read), Queue.new
    visit edit_task_path("TASK-0901")
    done = ActiveSupport::Notifications.subscribe("process_action.action_controller") { |event| saved << true if event.payload[:method] == "PATCH" }
    page.execute_script(<<~JS)
      addEventListener("turbo:submit-start", () => setTimeout(() => {
        const until = performance.now() + 1000
        while (performance.now() < until) {}
      }, 50), { once: true })
    JS

    Form::Preview.define_singleton_method(:read) { |*args| saved.pop(timeout: 5); sleep 0.3; read.call(*args) }
    asked = page.evaluate_async_script(<<~JS)
      const answer = arguments[0], ask = window.fetch
      window.fetch = (url, ...rest) => { if (String(url).includes("previa")) { window.fetch = ask; answer(true) } return ask(url, ...rest) }
      const field = document.querySelector("[data-form-field=effort]")
      field.value = "2h"
      field.dispatchEvent(new Event("input", { bubbles: true }))
    JS
    assert asked, "the preview left before the save"
    click_button "Salvar"

    assert_selector "h1", text: "TASK-0901"
    within("#toasts") { assert_button "Desfazer" }
    assert_selector "#toasts", text: "Tarefa TASK-0901 atualizada."
  ensure
    Form::Preview.define_singleton_method(:read, read)
    ActiveSupport::Notifications.unsubscribe(done)
  end

  # Turbo calls a submit over once its answer's headers are here, before it reads the page they bring (#104).
  test "keeps a refusal and everything he typed when a refresh lands while the answer is being read" do
    submit_and_hold_the_answer title: "Fornada de sábado", due: "31/02"

    ask_for_a_refresh_and_let_it_draw
    page.execute_script("window.readAnswer()")

    assert_selector "dialog[open] [data-field=due] [data-field-error]", text: "data inexistente: '31/02' não existe no calendário de 2027"
    assert_field "Título", with: "Fornada de sábado"
    assert_field "Prazo", with: "31/02"

    # The answer is on the page: from here on the page follows others' writes again.
    task = Current.set(**AGENT) { Task.open(title: "Encomendar caixas para os panetones", **SOURCE) }
    assert_selector "[data-card=#{task.code}]", visible: :all
    assert_field "Título", with: "Fornada de sábado"
  end

  test "lands on the new task, with its toast, when a refresh lands while the answer is being read" do
    submit_and_hold_the_answer title: "Fornada de sábado", due: "sex"

    ask_for_a_refresh_and_let_it_draw
    assert_selector "dialog[open] h2", text: "Nova tarefa"
    assert_field "Título", with: "Fornada de sábado"
    page.execute_script("window.readAnswer()")

    assert_selector "h1", text: /TASK-\d+ · Fornada de sábado/
    within("#toasts") { assert_button "Desfazer" }
    assert_equal 1, Task.where(title: "Fornada de sábado").count

    assert_follows_an_agents_question
    assert_selector "#toasts", text: "criada."
  end

  # Turbo puts the focus back, a frame after each stream, on the field that had it when it came. He had moved on meanwhile,
  # and what he typed next went to the field before (#104). A write sends one message or more.
  [ 1, 2 ].each do |messages|
    test "leaves the owner in the field he moved to when #{messages} of another's messages arrive as he moves" do
      visit new_task_path
      fill_in "Título", with: "Fornada de sábado"
      page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        for (let n = 0; n < #{messages}; n++) Turbo.renderStreamMessage(`<turbo-stream action="append" target="toasts"><template></template></turbo-stream>`)
        document.querySelector("[data-form-field=due]").focus()
        requestAnimationFrame(() => setTimeout(done, 50))
      JS
      page.driver.browser.action.send_keys("sex").perform

      assert_field "Prazo", with: "sex"
      assert_field "Título", with: "Fornada de sábado"
      find_field("Título").click
      page.driver.browser.action.send_keys(:end, "!").perform
      assert_field "Título", with: "Fornada de sábado!"
      assert_equal false, page.evaluate_script("Object.hasOwn(document.querySelector('[data-form-field=title]'), 'focus')"), "the field he left takes the focus again"
    end
  end

  test "gives the focus back to the field a stream drew again" do
    visit new_task_path
    fill_in "Título", with: "Fornada"
    page.evaluate_async_script(<<~JS)
      const done = arguments[0], field = document.querySelector("[data-form-field=title]")
      Turbo.renderStreamMessage(`<turbo-stream action="replace" target="${field.id}"><template>${field.outerHTML}</template></turbo-stream>`)
      requestAnimationFrame(() => setTimeout(done, 50))
    JS
    assert_equal "title", page.evaluate_script("document.activeElement.dataset.formField")
  end

  # A gate's dialog comes as a stream, which draws no page (#104).
  test "follows others' writes under the dialog of a gate the owner opened" do
    visit settings_developer_mode_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    send_keys "m"
    within("dialog#gate-dialog[open]") { fill_in "Digite ok para confirmar", with: "o" }

    # Revisão's badge is not on screen inside Configurações (P-28), so the page itself says how far it has seen.
    ask_as_an_agent
    assert_selector "body[data-live-seen-value='#{Event.last_heard}']"
    assert_field "Digite ok para confirmar", with: "o"
  end

  # An answer with nothing to draw, or cut in the middle, never leaves the page deaf to others' writes.
  { "an empty answer" => "''", "an answer cut in the middle" => "Promise.reject(new TypeError('cut'))", "no answer" => nil }.each do |answer, body|
    test "follows others' writes again after #{answer}" do
      visit new_task_path
      page.execute_script(<<~JS)
        const send = window.fetch
        window.fetch = async (url, options = {}) => {
          if ((options.method || "GET").toUpperCase() === "GET") return send(url, options)

          window.fetch = send
          if (#{body.nil?}) throw new TypeError("Failed to fetch")
          const response = new Response("", { status: 422, headers: { "Content-Type": "text/html" } })
          response.clone = () => ({ text: async () => #{body || "''"} })
          return response
        }
        addEventListener("turbo:submit-end", () => setTimeout(() => { document.documentElement.dataset.submitOver = "" }))
      JS
      fill_in "Título", with: "Fornada de sábado"
      click_button "Criar tarefa"
      assert_selector "html[data-submit-over]", visible: :all

      assert_follows_an_agents_question
      assert_field "Título", with: "Fornada de sábado"
    end
  end

  private
    # Revisão's badge, which every page outside Configurações shows, counts a question an agent asks now.
    def assert_follows_an_agents_question
      ask_as_an_agent
      assert_selector "aside a[href='/revisao'] .badge", text: ReviewQueue.new.total.to_s, visible: :all
    end

    def ask_as_an_agent
      assert_selector "turbo-cable-stream-source[connected]", visible: :all
      Current.set(**AGENT) { Question.ask(text: "A Marina-demo confirma a encomenda de Natal?", **SOURCE) }
    end

    # Nova tarefa sent, its answer's headers here and its page not yet read.
    def submit_and_hold_the_answer(title:, due:)
      visit new_task_path
      assert_selector "turbo-cable-stream-source[connected]", visible: :all
      fill_in "Título", with: title
      fill_in "Prazo", with: due
      page.execute_script(<<~JS)
        const send = window.fetch
        window.fetch = async (url, options = {}) => {
          const response = await send(url, options)
          if ((options.method || "GET").toUpperCase() === "GET") return response

          const clone = response.clone.bind(response), read = new Promise((resolve) => { window.readAnswer = resolve })
          response.clone = () => {
            const copy = clone(), text = copy.text.bind(copy)
            copy.text = async () => { const html = await text(); document.documentElement.dataset.answerHeld = ""; await read; return html }
            return copy
          }
          return response
        }
      JS
      click_button "Criar tarefa"
      assert_selector "html[data-answer-held]", visible: :all
    end

    # Another writer's refresh, past Turbo's wait, and drawn if anything lets it.
    def ask_for_a_refresh_and_let_it_draw
      page.execute_script(<<~JS)
        const session = Turbo.session, refresh = session.debouncedRefresh
        session.debouncedRefresh = function (...args) {
          refresh.apply(this, args)
          const drawn = () => { document.documentElement.dataset.refreshOver = "" }
          this.navigator.currentVisit ? addEventListener("turbo:load", drawn, { once: true }) : drawn()
        }
        session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
      JS
      Event.broadcast_refresh
      assert_selector "html[data-refresh-over]", visible: :all
    end

    # The owner's socket on the server, its next unsubscribe held until the test releases it. The queues say when the
    # page's subscribe has arrived, when each command has run, and when the fresh stream's registration has landed.
    def hold_the_next_unsubscribe
      connection = ActionCable.server.connections.select { it.send(:websocket).alive? }.last
      queues = { received: Thread::Queue.new, release: Thread::Queue.new, ran: Thread::Queue.new, confirmed: Thread::Queue.new }
      held = false

      connection.send(:subscriptions).singleton_class.prepend(Module.new do
        define_method(:remove) do |data|
          first, held = !held, true
          queues[:release].pop(timeout: 10) if first
          super(data).tap { queues[:ran] << :unsubscribed }
        end

        define_method(:add) { |data| super(data).tap { queues[:ran] << :subscribed } }
      end)
      connection.singleton_class.prepend(Module.new do
        define_method(:receive) { |message| super(message).tap { queues[:received] << true if message.include?('"subscribe"') } }

        # The registration's own confirmation, which the event loop sends once the subscriber is in the pubsub's map.
        # Action Cable runs the subscription's `connected` callback on this same frame: it is what sets the source's
        # `connected` attribute, so the browser's wait and this one wait the same fact.
        define_method(:transmit) do |cable_message|
          super(cable_message).tap { queues[:confirmed] << true if cable_message[:type] == "confirm_subscription" }
        end
      end)

      queues
    end

    def kpi(key)
      find("[data-kpi=#{key}] .text-2xl").text.to_i
    end

    # A reload would wipe this; a morph keeps it.
    def refresh_from_an_agent
      until_refreshed { Current.set(**AGENT) { Question.ask(text: "A farinha do dia #{Question.count} chegou?", **SOURCE) } }
    end

    def open_every_part = execute_script("document.querySelectorAll('main details').forEach((it) => { it.open = true })")

    def save_backup(changes)
      Current.set(presence: "owner") { Preference.current.arrange_backup(Backup::Settings.current.state.merge(changes)) }
    end

    def mark_the_page
      page.execute_script("window.livePage = 'the same page'")
    end

    def assert_same_page
      assert_equal "the same page", page.evaluate_script("window.livePage"), "the page was not reloaded"
    end
end

# On a phone the menu is an off-canvas drawer; a live refresh leaves it open, with its badge current.
class LiveUpdatesMobileTest < MobileSystemTestCase
  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps the menu open while Revisão's badge follows an agent's question" do
    badge = ReviewQueue.new.total
    click_button "Abrir o menu"
    within("aside") { assert_selector "a[href='/revisao'] .badge", text: badge.to_s, visible: true }

    Current.set(presence: "agent", actor_name: "claude-code") { Question.ask(text: "O forno novo chega antes do Natal?", prov: "observado", source: "SRC-0007") }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s, visible: true }
    assert_equal "true", find_button("Abrir o menu", visible: :all)["aria-expanded"]
  end
end
