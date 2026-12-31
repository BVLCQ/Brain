require "application_system_test_case"

# What both the desktop and the phone tests wait on before they act.
module LiveJobFollowing
  private
    # The owner's stream and the run's, both open, and the page the card asked for once its stream confirmed come back:
    # a broadcast from now on reaches the page, and no click races that refresh.
    def assert_following(run)
      assert_selector "turbo-cable-stream-source[connected]", count: 2, visible: :all
      assert_selector "#run_#{run.id}[data-controller=live-job]"
      assert_no_selector "html[aria-busy]", visible: :all
    end
end

# Live jobs (E-12, U3, P3-06), the task's Done-when: the fake three-step job stops on one failure, Tentar de novo takes
# it to ✓, live on the open page without a reload, in both themes with axe; never a dialog, so the owner leaves while it
# runs and finds it where it is when he comes back. The jobs run when the test performs them, never on a clock.
class RunsTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper, LiveJobFollowing

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  %w[ light dark ].each do |scheme|
    test "follows the fake three-step job through its failure and a retry to ✓ in the #{scheme} theme" do
      emulate_color_scheme scheme
      run = start_the_demo
      visit run_path(run)
      assert_following run
      assert_state run, "na fila"
      assert_no_axe_violations
      mark_the_page

      perform_enqueued_jobs

      within "#run_#{run.id}" do
        assert_state run, "parado num erro"
        assert_selector "li.step-success[data-step=request][data-content='✓']", text: "Ler o pedido"
        assert_selector "li.step-error[data-step=source][data-content='✗'] [data-step-message]", text: "A fonte de demonstração não respondeu."
        assert_selector "li[data-step=record][data-state=a-fazer]", text: "Registrar o resultado"
      end
      assert_no_selector "dialog[open]"
      assert_same_page
      assert_no_axe_violations

      click_button "Tentar de novo"
      assert_state run, "na fila"
      perform_enqueued_jobs

      within "#run_#{run.id}" do
        assert_state run, "concluído"
        assert_selector "li.step-success[data-content='✓']", count: 3
        assert_no_selector "[data-step-message]"
        assert_no_button "Tentar de novo"
      end
      assert_text "Concluído. Está em Atividade."
      assert_no_axe_violations
      assert_equal 2, run.reload.attempts
    end
  end

  test "presses Tentar de novo with its key, as a click does" do
    run = start_the_demo
    visit run_path(run)
    assert_following run
    perform_enqueued_jobs
    assert_state run, "parado num erro"

    send_keys "t"
    assert_state run, "na fila"
    perform_enqueued_jobs

    assert_state run, "concluído"
    assert_equal %w[ run_launched run_step_started run_step_done run_step_started run_failed run_retried run_step_started run_step_done run_step_started run_succeeded ],
      run.events.order(:id).pluck(:action)
  end

  test "lets the owner leave while it runs, and shows where it is when he comes back" do
    run = start_the_demo
    visit run_path(run)
    assert_following run
    assert_state run, "na fila"

    within("aside") { click_link "Tarefas" }
    assert_selector "h1", text: "Tarefas"
    perform_enqueued_jobs

    page.go_back
    assert_current_path run_path(run)
    assert_following run
    assert_state run, "parado num erro"
    assert_selector "li.step-error[data-step=source]"

    click_button "Tentar de novo"
    assert_state run, "na fila"
    within("aside") { click_link "Início" }
    assert_selector "h1", text: "Início"
    perform_enqueued_jobs

    page.go_back
    assert_state run, "concluído"
    assert_selector "li.step-success", count: 3
  end

  test "tells the open drawer that the job started, stopped on an error and ended, and leaves its steps out" do
    run = start_the_demo
    visit run_path(run)
    assert_following run
    click_button "Atividade"
    within("#activity tbody tr", text: "Iniciou «Trabalho de demonstração»") { assert_selector "[data-activity-who]", text: "Você" }

    perform_enqueued_jobs

    within "#activity" do
      assert_selector "tbody tr:first-child [data-activity-who]", text: "Sistema"
      assert_selector "tbody tr:first-child [data-activity-what]", text: "Parou num erro em «Trabalho de demonstração»"
      assert_no_text "passo"
    end
    assert_state run, "parado num erro"
  end

  test "shows a running step while its process holds the run, and Continuar once nobody does" do
    run = runs(:interrupted_demo)

    Run::Lock.hold(run) do
      %w[ light dark ].each do |scheme|
        emulate_color_scheme scheme
        visit run_path(run)
        assert_state run, "rodando"
        assert_selector "li.step-primary[data-step=source][data-content='●']"
        assert_no_button "Continuar"
        assert_no_axe_violations
      end
    end

    visit run_path(run)
    assert_following run
    assert_state run, "interrompido"
    click_button "Continuar"
    assert_state run, "na fila"
    perform_enqueued_jobs
    assert_state run, "parado num erro"
  end

  test "asks for the page once its stream first confirms, for a run that moved before it did" do
    run = start_the_demo
    visit run_path(run)
    assert_following run
    mark_the_page

    # The card as it is before its stream first confirms: out of the page while the steps end, their broadcasts lost.
    page.execute_script("window.liveCard = document.getElementById('run_#{run.id}'); window.liveCard.remove()")
    Event.suppressing_turbo_broadcasts { Run.suppressing_turbo_broadcasts { perform_enqueued_jobs } }
    page.execute_script("document.querySelector('main').append(window.liveCard)")

    assert_state run, "parado num erro"
    assert_selector "li.step-error[data-step=source]"
    assert_same_page
  end

  test "asks for the page again after a visit that was under way when a step ended" do
    run = start_the_demo
    visit run_path(run)
    assert_following run
    mark_the_page

    # A visit of the page fetched before the steps end, held before it renders: Turbo drops a refresh asked meanwhile.
    page.execute_script(<<~JS)
      const session = Turbo.session, refresh = session.debouncedRefresh
      session.debouncedRefresh = function (...args) { refresh.apply(this, args); document.documentElement.dataset.refreshAsked = "" }
      session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
      addEventListener("turbo:before-render", (event) => {
        event.preventDefault()
        window.renderHeld = event.detail.resume
        document.documentElement.dataset.renderHeld = ""
      }, { once: true })
      Turbo.visit(location.href, { action: "replace" })
    JS
    assert_selector "html[data-render-held]", visible: :all

    # The steps end with their broadcasts held back, then the run's stream sends the last step's one refresh.
    Event.suppressing_turbo_broadcasts { Run.suppressing_turbo_broadcasts { perform_enqueued_jobs } }
    run.broadcast_refresh_to run
    assert_selector "html[data-refresh-asked]", visible: :all

    page.execute_script("window.renderHeld()")

    assert_state run, "parado num erro"
    assert_selector "li.step-error[data-step=source]"
    assert_same_page
  end

  # Under load, the refresh the card asks for when its stream first confirms can still be under way when axe looks, and
  # axe then reads Turbo's aria-busy on <html> (#292). The page renders that refresh in its own time, as a slow one does.
  test "checks axe only once the page's refresh under way has rendered" do
    run = runs(:failed_demo)
    visit run_path(run)
    assert_following run

    page.execute_script(<<~JS)
      addEventListener("turbo:before-render", (event) => {
        event.preventDefault()
        setTimeout(event.detail.resume, 300)
      }, { once: true })
      Turbo.visit(location.href, { action: "replace" })
    JS
    assert_selector "html[aria-busy]", visible: :all

    assert_no_axe_violations
  end

  # A visit that starts stops the form submission on its way (Navigator#startVisit), so a refresh while the owner's press
  # travels would lose it: the run stayed parado num erro under load (#292). Neither another writer's refresh nor the
  # card's own catch-up starts one then.
  {
    "another writer's refresh lands" => -> { Turbo::StreamsChannel.broadcast_refresh_to Event::Broadcastable::STREAM },
    "the tab is shown again" => -> { page.execute_script("document.dispatchEvent(new Event('visibilitychange'))") }
  }.each do |moment, refresh|
    test "keeps the owner's Tentar de novo when #{moment} while it is on its way" do
      run = runs(:failed_demo)
      visit run_path(run)
      assert_following run

      # The press, held before it leaves.
      page.execute_script(<<~JS)
        addEventListener("turbo:before-fetch-request", (event) => {
          if (event.detail.fetchOptions.method?.toUpperCase() !== "POST") return
          event.preventDefault()
          window.sendHeld = event.detail.resume
          document.documentElement.dataset.sendHeld = ""
        }, { once: true })
      JS
      click_button "Tentar de novo"
      assert_selector "html[data-send-held]", visible: :all
      mark_refresh_asked
      instance_exec(&refresh)
      assert_selector "html[data-refresh-asked]", visible: :all
      page.execute_script("window.sendHeld()")

      assert_state run, "na fila"
      assert_equal 2, run.reload.attempts
    end
  end

  test "follows a failed run too, and keeps its streams connected through the page it asked for" do
    run = runs(:failed_demo)
    visit run_path(run)
    assert_following run

    assert_selector "turbo-cable-stream-source[connected]", count: 2, visible: :all
    assert_selector "#run_#{run.id}[data-live-job-following-value=true]"
  end

  test "opens Atividade from a job that ended" do
    run = runs(:succeeded_demo)
    visit run_path(run)
    assert_no_selector "#activity h2", visible: true

    click_button "Ver em Atividade"

    assert_selector "#activity h2", text: "Atividade", visible: true
    assert_equal "true", find("#run_#{run.id} button[aria-controls=activity]")["aria-expanded"]
  end

  test "asks before Cancelar o trabalho: x opens the confirm gate, Esc keeps the job, a cancels it" do
    run = runs(:queued_demo)
    visit run_path(run)
    assert_following run

    send_keys "x"
    within("dialog#gate-dialog[open][data-gate=confirm]") do
      assert_selector "h2", text: "Confirmar"
      assert_selector "[data-gate-act]", text: "Cancelar o trabalho"
    end
    send_keys :escape
    assert_no_selector "dialog#gate-dialog[open]"
    assert_state run, "na fila"

    send_keys "x"
    assert_selector "dialog#gate-dialog[open]"
    until_read
    send_keys "a"

    assert_state run, "cancelado"
    assert run.reload.canceled?
  end

  private
    def start_the_demo
      Current.set(presence: "owner") { Run.start(:demo) }
    end

    def assert_state(run, words)
      assert_selector "#run_#{run.id} [role=status]", text: words
    end

    # Marks the page once a refresh was asked for: Turbo's debounced one (Session#refresh), or a visit live_job starts.
    def mark_refresh_asked
      page.execute_script(<<~JS)
        const session = Turbo.session, refresh = session.debouncedRefresh
        const mark = () => { document.documentElement.dataset.refreshAsked = "" }
        session.debouncedRefresh = function (...args) { mark(); return refresh.apply(this, args) }
        session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
        document.addEventListener("visibilitychange", mark)
      JS
    end

    # A reload would wipe this; a morph keeps it.
    def mark_the_page
      page.execute_script("window.livePage = 'the same page'")
    end

    def assert_same_page
      assert_equal "the same page", page.evaluate_script("window.livePage"), "the page was not reloaded"
    end
end

# On a phone (E-21): the same card, its controls without keys, the retry by touch.
class RunsMobileTest < MobileSystemTestCase
  include ActiveJob::TestHelper, LiveJobFollowing

  setup do
    reduce_motion
    visit dev_session_path
  end

  test "retries the failed step by touch, to ✓, with no keys on the card" do
    run = runs(:failed_demo)
    visit run_path(run)
    assert_following run
    assert_selector "#run_#{run.id} li.step-error"
    assert_no_selector "kbd", visible: true
    assert_no_axe_violations

    click_button "Tentar de novo"
    assert_selector "#run_#{run.id} [role=status]", text: "na fila"
    perform_enqueued_jobs

    assert_selector "#run_#{run.id} [role=status]", text: "concluído"
    assert_selector "#run_#{run.id} li.step-success", count: 3
  end
end
