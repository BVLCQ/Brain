require "application_system_test_case"

# What a page missed (E-13, spec/04 §7): a change committed while its stream could not bring it, or while Turbo would not
# draw it, reaches the page all the same, with no polling and no second request on a page that missed nothing. Each test
# holds the piece itself while an agent's write commits, so none depends on a time.
class LiveCatchUpTest < ApplicationSystemTestCase
  AGENT = { presence: "agent", actor_name: "claude-code" }.freeze
  SOURCE = { prov: "observado", source: "SRC-0007" }.freeze
  # The socket's own bound (#40): a page that never catches up still fails.
  CAUGHT_UP = { wait: 10 }.freeze

  setup do
    Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    assert_stream_open
  end

  test "draws what was committed before its stream first confirmed" do
    release = hold_the_next_subscribe
    within("aside") { click_on "Tarefas" }
    assert_selector "h1", text: "Tarefas"
    assert release[:held].pop(timeout: 10), "the page asked for its stream"

    task = open_a_task
    assert_no_selector "[data-card=#{task.code}]"
    release[:go] << true

    assert_selector "[data-card=#{task.code}]", **CAUGHT_UP
  end

  test "draws what was committed on a step of the setup before its stream first confirmed" do
    release = hold_the_next_subscribe
    visit_in_place setup_step_path("voce")
    assert release[:held].pop(timeout: 10), "the step asked for its stream"
    mark_the_page

    refreshed = await("turbo:load") do
      open_a_task
      release[:go] << true
    end

    assert refreshed, "the step was drawn again"
    assert_same_page
  end

  test "draws what a refresh dropped by a visit under way had to say, again and again" do
    visit tasks_path
    assert_stream_open
    mark_the_page

    [ "Renovar o alvará da vigilância sanitária", "Encomendar caixas para os panetones" ].each do |title|
      hold_a_visit_before_it_renders
      task = open_a_task(title)
      assert_selector "html[data-refresh-asked]", visible: :all
      page.execute_script("window.renderHeld()")

      assert_selector "[data-card=#{task.code}]", **CAUGHT_UP
      assert_page_settled
    end
    assert_same_page
  end

  test "draws what was committed while the socket was down, once it is back" do
    visit tasks_path
    assert_stream_open
    mark_the_page
    page.execute_script("#{STREAM_SOURCE}.subscription.consumer.connection.close()")
    assert_no_selector "turbo-cable-stream-source[connected]", visible: :all

    task = open_a_task
    assert_no_selector "[data-card=#{task.code}]"
    # Action Cable opens a closed socket again when the tab is shown, sooner than on its own clock.
    show_the_tab

    assert_selector "[data-card=#{task.code}]", **CAUGHT_UP
    assert_same_page
  end

  # A slow first load: the stream confirmed and `turbo:load` went by before the page's controller was there to hear them.
  test "draws what was committed before its controller was there" do
    visit tasks_path
    assert_stream_open
    page.execute_script("document.body.dataset.controller = document.body.dataset.controller.replace(/ ?\\blive\\b/, '')")
    task = unheard { open_a_task }
    assert_page_settled
    assert_no_selector "[data-card=#{task.code}]"

    page.execute_script("document.body.dataset.controller += ' live'")

    assert_selector "[data-card=#{task.code}]", **CAUGHT_UP
  end

  test "draws what it did not hear when the tab is shown, and leaves what he is typing and what he opened" do
    visit new_task_path
    assert_stream_open
    mark_the_page
    fill_in "Título", with: "Fornada de sábado"
    unheard { open_a_question }
    assert_not_equal ReviewQueue.new.total.to_s, badge

    show_the_tab

    assert_selector "aside a[href='/revisao'] .badge", text: ReviewQueue.new.total.to_s, visible: :all, **CAUGHT_UP
    assert_selector "dialog[open] h2", text: "Nova tarefa"
    assert_field "Título", with: "Fornada de sábado"
    assert_same_page
  end

  # The answer of a gate is a stream, which draws no page, so nothing else would bring what was left out meanwhile.
  test "never stops his press, and draws what was left out while it travelled once its answer is here" do
    visit settings_developer_mode_path
    assert_stream_open
    hold_the_next_post
    mark_refreshes
    send_keys "m"
    assert_selector "html[data-send-held]", visible: :all

    open_a_question
    assert_selector "html[data-refresh-asked]", visible: :all
    page.execute_script("window.sendHeld()")

    assert_selector "dialog#gate-dialog[open]"
    assert_selector "aside a[href='/revisao'] .badge", text: ReviewQueue.new.total.to_s, visible: :all, **CAUGHT_UP
    assert_selector "dialog#gate-dialog[open]"
  end

  test "asks the server for no page but his own on a visit that missed nothing" do
    looks = looks_of_the_page
    visits = requests_during do
      within("aside") { click_on "Tarefas" }
      assert_selector "h1", text: "Tarefas"
      assert looks.pop(timeout: 10), "the page asked whether it missed anything"
      assert_page_settled
      past_the_refresh_wait
    end

    assert_equal [ "GET /tarefas" ], visits
  end

  # Turbo's wait is made longer than the save's page takes, so a refresh asked for before that page came would still be drawn.
  test "asks the server for no page but the one his save leads to" do
    visit new_task_path
    assert_stream_open
    page.execute_script("Turbo.session.pageRefreshDebouncePeriod = 600")
    fill_in "Título", with: "Fornada de sábado"
    looks = looks_of_the_page

    visits = requests_during do
      click_button "Criar tarefa"
      assert_selector "h1", text: /TASK-\d+ · Fornada de sábado/
      assert looks.pop(timeout: 10), "the page asked whether it missed anything"
      find("h1").hover
      past_the_refresh_wait
    end

    assert_equal [ "POST /tarefas", "GET /tarefas/#{Task.last.code}" ], visits
  end

  test "draws a page kept for the back button again once, and stops there" do
    visit tasks_path
    assert_stream_open
    within("aside") { click_on "Pessoas" }
    assert_selector "h1", text: "Pessoas"
    assert_stream_open
    # A link's hover asks for its page (#101), and the pointer is still where he pressed Pessoas.
    find("h1").hover
    task = unheard { open_a_task }
    looks = looks_of_the_page

    visits = requests_during do
      page.go_back
      assert_selector "[data-card=#{task.code}]", **CAUGHT_UP
      2.times { assert looks.pop(timeout: 10), "the page asked before and after it was drawn again" }
      assert_page_settled
      past_the_refresh_wait
    end

    assert_equal [ "GET /tarefas" ], visits
  end

  private
    STREAM_SOURCE = "document.querySelector('turbo-cable-stream-source')".freeze

    def open_a_task(title = "Renovar o alvará da vigilância sanitária") = Current.set(**AGENT) { Task.open(title:, **SOURCE) }
    def open_a_question = Current.set(**AGENT) { Question.ask(text: "A Marina-demo confirma a encomenda de Natal?", **SOURCE) }

    def unheard(&) = Event.suppressing_turbo_broadcasts(&)

    def badge = find("aside a[href='/revisao'] .badge", visible: :all).text(:all).strip

    def assert_stream_open = assert_selector("turbo-cable-stream-source[connected]", visible: :all)

    # As the browser says it: it reaches the window too, where Action Cable listens.
    def show_the_tab = page.execute_script("document.dispatchEvent(new Event('visibilitychange', { bubbles: true }))")

    def visit_in_place(path) = page.execute_script("Turbo.visit(arguments[0])", path)

    # The page's next subscribe waits on the server until the test lets it go: until then nothing sent reaches the page.
    def hold_the_next_subscribe
      queues = { held: Thread::Queue.new, go: Thread::Queue.new }
      waiting = true
      live_connection.send(:subscriptions).singleton_class.prepend(Module.new do
        define_method(:add) do |data|
          if waiting
            waiting = false
            queues[:held] << true
            queues[:go].pop(timeout: 20)
          end
          super(data)
        end
      end)
      queues
    end

    def live_connection = ActionCable.server.connections.select { it.send(:websocket).alive? }.last

    # A visit of the page fetched before the change, held before it renders.
    def hold_a_visit_before_it_renders
      mark_refreshes
      page.execute_script(<<~JS)
        addEventListener("turbo:before-render", (event) => {
          event.preventDefault()
          window.renderHeld = event.detail.resume
          document.documentElement.dataset.renderHeld = ""
        }, { once: true })
        delete document.documentElement.dataset.renderHeld
        Turbo.visit(location.href, { action: "replace" })
      JS
      assert_selector "html[data-render-held]", visible: :all
    end

    def hold_the_next_post
      page.execute_script(<<~JS)
        addEventListener("turbo:before-fetch-request", function hold(event) {
          if (event.detail.fetchOptions.method?.toUpperCase() !== "POST") return
          removeEventListener("turbo:before-fetch-request", hold)
          event.preventDefault()
          window.sendHeld = event.detail.resume
          document.documentElement.dataset.sendHeld = ""
        })
      JS
    end

    # Marks the page once Turbo has decided on a refresh, drawn or left out.
    def mark_refreshes
      page.execute_script(<<~JS)
        delete document.documentElement.dataset.refreshAsked
        if (!window.marksRefreshes) {
          const session = Turbo.session, refresh = session.debouncedRefresh
          session.debouncedRefresh = function (...args) {
            const answer = refresh.apply(this, args)
            document.documentElement.dataset.refreshAsked = ""
            return answer
          }
          session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
          window.marksRefreshes = true
        }
      JS
    end

    # Whether the page heard this event of its own, after the block.
    def await(event)
      page.execute_script("addEventListener(arguments[0], () => { window.heardIt = true }, { once: true })", event)
      yield
      page.document.synchronize(10) { page.evaluate_script("window.heardIt") || raise(Capybara::ElementNotFound) }
    end

    # Each time a page has been told whether it missed anything.
    def looks_of_the_page
      looks = Thread::Queue.new
      (@subscribers ||= []) << ActiveSupport::Notifications.subscribe("perform_action.action_cable") { looks << true }
      looks
    end

    # Turbo gathers refreshes for this long before it asks for a page: one asked for by now would have left.
    def past_the_refresh_wait
      page.evaluate_async_script("const done = arguments[0]; setTimeout(done, Turbo.session.pageRefreshDebouncePeriod * 2)")
      assert_page_settled
    end

    # The pages asked for meanwhile. The jump menu's frame is left out, and what the worker asks for as it installs itself, whenever that is:
    # its own file and the page it keeps for when Brain is stopped.
    def requests_during
      asked = Thread::Queue.new
      (@subscribers ||= []) << ActiveSupport::Notifications.subscribe("start_processing.action_controller") do |event|
        asked << "#{event.payload[:method]} #{event.payload[:path]}" unless event.payload[:headers]["Turbo-Frame"] || event.payload[:path].start_with?("/service-worker", offline_path)
      end
      yield
      Array.new(asked.size) { asked.pop }
    end

    teardown { @subscribers&.each { ActiveSupport::Notifications.unsubscribe(it) } }

    def mark_the_page = page.execute_script("window.livePage = 'the same page'")
    def assert_same_page = assert_equal("the same page", page.evaluate_script("window.livePage"), "the page was not reloaded")
end
