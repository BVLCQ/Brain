require "application_system_test_case"

# Memória in a real browser (spec/08 §4, P8-04e): from the mode to a memory that answers by the keyboard, the page following the
# job by itself, the failure's card and its diagnosis, and every state on a phone. The computer and its memory server are fakes.
class SetupMemoryTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper, SetupMemory

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "goes from the mode to a memory that answers, following the job with no reload" do
    visit PATH
    assert_no_axe_violations
    until_answered { find("[data-memory-mode=embed] [data-command=memory-mode]").click }
    assert_selector "[data-memory-install=waiting]"
    assert_no_axe_violations

    until_answered { press "i" }
    assert_selector "[data-memory-install=under_way] [data-run-state=na-fila]"
    assert_selector "#memory-install:focus"
    assert_no_axe_violations
    perform_enqueued_jobs
    assert_selector "[data-memory-install=working]", text: "A memória está pronta"
    assert_selector "[data-memory-standing=working]"
    assert_no_axe_violations
    until_answered { press :control, :enter }
    assert_no_selector "h1", text: "Memória"
  end

  test "cancels from here, by the gate, and says so" do
    choose "embed"
    acting_as(:owner) { Setup::MemoryChoice.new.install }
    visit PATH
    press "x"
    assert_selector "dialog[open]"
    until_answered { press :control, :enter }
    assert_selector "h1", text: "Memória"
    assert_selector "[data-memory-install=canceled] [data-command=setup-memory-install]"
  end

  test "copies the diagnosis, opens it when the browser refuses, and tries again" do
    choose "embed"
    run = memory_run(:failed)
    visit PATH
    assert_no_axe_violations
    page.execute_script("Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async (text) => { window.copied = text } } })")
    press "d"
    assert_button "Copiado"
    assert_equal Setup::Diagnosis.new(run).to_s, page.evaluate_script("window.copied")
    assert_no_selector "#setup-diagnosis[open]"

    visit PATH
    page.execute_script("Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async () => { throw new Error('no') } } })")
    press "d"
    assert_selector "#setup-diagnosis[open] textarea:focus"
    assert_no_button "Copiado"

    find("main h1").click
    until_answered { press "t" }
    assert_selector "[data-memory-install=under_way]"
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end
end

class SetupMemoryMobileTest < MobileSystemTestCase
  include ActiveJob::TestHelper, SetupMemory

  test "fits a phone in every state, the diagnosis open too" do
    reduce_motion
    visit dev_session_path
    fits "unchosen"
    choose "none"
    fits "off"
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0042" } }) } # secret-scan: allow
    fits "waiting"
    run = memory_run(:failed, message: "sem espaço: #{"x" * 90}")
    fits("failed") { find("#setup-diagnosis summary").click }
    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "openai", "key" => "chave-demo-0043" } }) } # secret-scan: allow
    fits("failed") { assert_no_button "Tentar de novo" }
    run.update_columns(status: Run::STATUSES[:running])
    fits "interrupted"
    run.update_columns(status: Run::STATUSES[:canceled])
    fits "canceled"
    Memory::Runtime.new.state.update(port: 8890, image: SweepMemoryRuns::OLDER_IMAGE)
    memory_run(:queued, kind: :memory_sync)
    fits("canceled") { assert_selector "[data-memory-outdated]" }
    run.update_columns(status: Run::STATUSES[:succeeded])
    server_started
    fits "working"
    @hindsight_up = false
    fits "down"
  end

  private
    def fits(standing)
      visit PATH
      assert_selector standing == "unchosen" ? "[data-memory-unchosen]" : "[data-memory-install=#{standing}]"
      yield if block_given?
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), standing
      assert_no_axe_violations
    end
end
