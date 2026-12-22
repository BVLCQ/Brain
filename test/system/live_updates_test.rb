require "application_system_test_case"

# Live updates (E-13, spec/04 §7): a write from another session, here an agent's (its command runs the same model method
# a CLI or MCP call will, P3), reaches the owner's open page without a reload. The page refreshes in place, morphed, so
# its counts and cards follow, and the activity drawer gains the entry; what the owner opened on the page stays open.
class LiveUpdatesTest < ApplicationSystemTestCase
  AGENT = { presence: "agent", actor_name: "claude-code" }.freeze
  SOURCE = { prov: "observado", source: "SRC-0007" }.freeze

  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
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
    within("#activity tbody tr", text: "Abriu #{task.code}") { assert_selector "[data-activity-who]", text: %(Agente <img src=x onerror="window.pwned=1">) }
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

    Current.set(**AGENT) { Question.ask(text: "A farinha de centeio chega na sexta?", **SOURCE) }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s }
    assert_equal "Encomendar farinha de centeio", find_field("command_probe[title]").value
    assert_equal "um campo já mudado", find_field("command_probe[note]").value
    assert_same_page

    click_button "Registrar item"
    assert_selector "[data-testid=probe-list] li", text: "Encomendar farinha de centeio"
    assert_equal "", find_field("command_probe[title]").value, "the form the owner sent takes its fresh render"
    assert_equal "", find_field("command_probe[note]").value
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

  private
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
