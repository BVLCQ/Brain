require "application_system_test_case"

# The waits of the system test case itself (#104): on the page's events, so a page that is only late never fails a test, and
# one that never comes always does. Capybara's own wait is cut short here, so that late takes no time to show.
class PageWaitsTest < ApplicationSystemTestCase
  SHORT = 0.3
  LATE = 1

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit new_task_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    fill_in "Título", with: "Fornada de sábado"
  end

  test "waits for the page a save leads to, and for the form a refusal brings back, however late" do
    answering_late(:create) do
      fill_in "Prazo", with: "31/02"
      until_answered { click_button "Criar tarefa" }
      assert_selector "[data-field=due] [data-field-error]"

      fill_in "Prazo", with: "sex"
      until_answered { click_button "Criar tarefa" }
      assert_selector "h1", text: "Fornada de sábado"
      assert_selector "#toasts .alert", text: "criada."
    end
  end

  test "waits from inside a scope, whose element the new page takes away" do
    answering_late(:create) do
      within("dialog[open]") { until_answered { click_button "Criar tarefa" } }
      assert_selector "h1", text: "Fornada de sábado"
    end
  end

  test "waits for another's write to be drawn, however late" do
    answering_late(:new) do
      task = nil
      until_refreshed { task = Current.set(presence: "agent", actor_name: "claude-code") { Task.open(title: "Encomendar caixas", prov: "observado", source: "SRC-0007") } }
      assert_selector "[data-card=#{task.code}]", visible: :all
    end
  end

  # Each would pass for drawn if the wait were on a time, or on any page: a refresh is not the answer, nor is a press that
  # sends nothing.
  test "fails when the answer never comes, whatever else is drawn meanwhile" do
    page.execute_script("const send = window.fetch; window.fetch = (url, options = {}) => options.method?.toUpperCase() === 'POST' ? Promise.reject(new TypeError('cut')) : send(url, options)")

    error = assert_raises(Minitest::Assertion) do
      with_ceiling(2) { until_answered { click_button "Criar tarefa"; Event.broadcast_refresh } }
    end
    assert_match(/html\[data-awaited\]/, error.message)
    assert_raises(Minitest::Assertion) { with_ceiling(0.5) { until_answered { find_field("Título").click } } }
    assert_raises(Minitest::Assertion) { with_ceiling(0.5) { until_refreshed { } } }
  end

  private
    def answering_late(action)
      answer = TasksController.instance_method(action)
      TasksController.define_method(action) { sleep LATE; answer.bind_call(self) }
      using_wait_time(SHORT) { yield }
    ensure
      TasksController.define_method(action, answer)
    end

    def with_ceiling(seconds)
      ceiling = AxeAssertions::SETTLE_WAIT
      silence_warnings { AxeAssertions.const_set(:SETTLE_WAIT, seconds) }
      yield
    ensure
      silence_warnings { AxeAssertions.const_set(:SETTLE_WAIT, ceiling) }
    end
end
