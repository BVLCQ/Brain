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
    until_read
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

  # P5-12: the control that is off is reached by Tab and says why; the cloud is chosen by the keyboard, and the install follows.
  test "on an Intel Mac, reads why the local vectors are off and turns embed on with a cloud's, by the keyboard" do
    intel_mac do
      visit PATH
      assert_no_axe_violations
      page.execute_script("document.querySelector('[data-memory-mode=none] [data-command=memory-mode]').focus()")
      press :tab
      off = page.evaluate_script("document.activeElement.dataset.memoryLocal")
      assert_equal "off", off
      assert_equal I18n.t("memory.runtime.problems.embeddings_unsupported"), page.driver.browser.switch_to.active_element.then { page.evaluate_script("document.getElementById(document.activeElement.getAttribute('aria-describedby')).textContent") }
      press :enter
      assert_selector "[data-memory-unchosen]"

      press :tab
      press :enter
      assert_selector "[data-memory-embed][open]"
      assert_no_axe_violations
      press :tab
      assert_equal "embeddings_provider", page.evaluate_script("document.activeElement.name")
      press "o"
      press :tab
      press "chave-vetores-demo-0091"
      until_answered { press :enter }
      assert_selector "[data-memory-install=waiting] [aria-keyshortcuts=i]"
      assert_no_axe_violations
    end
    assert_equal [ "embed", "openai" ], MemorySetup.current.then { [ it.mode, it.provider_of("embeddings") ] }
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end
end

class SetupMemoryMobileTest < MobileSystemTestCase
  include ActiveJob::TestHelper, SetupMemory

  test "fits a phone on an Intel Mac, with each form open and with a restored choice, on both screens" do
    reduce_motion
    intel_mac do
      visit dev_session_path
      [ nil, "embed" ].each do |restored|
        MemorySetup.create!(mode: restored) if restored
        [ PATH, settings_memory_path ].each do |path|
          visit path
          assert_selector "[data-memory-unsupported]", count: restored ? 1 : 0
          assert_selector "#memory_status_tiles[complete]" unless path == PATH
          %w[ embed full ].each do |mode|
            find("[data-memory-mode=#{mode}] summary").click
            assert_selector "[data-memory-mode=#{mode}] details[open]"
          end
          assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
          assert_no_axe_violations
        end
      end
    end
  end

  # The tiles that ask the server come when it answers, seconds later when it is slow, and under his finger: what is below them stays where it was.
  test "moves nothing on Memória when the server's tiles arrive" do
    visit dev_session_path
    [ -> { choose "none" }, -> { choose "embed" } ].each do |choice|
      choice.call
      visit settings_memory_path
      assert_selector "#memory_status_tiles[complete]"
      assert_equal [ 0, 2 ], page.evaluate_async_script(<<~JS)
        const done = arguments[0], modes = document.querySelector("[data-memory-modes]"), frame = document.getElementById("memory_status_tiles")
        const arrived = modes.getBoundingClientRect().top
        fetch(location.href).then((page) => page.text()).then((html) => {
          const waiting = new DOMParser().parseFromString(html, "text/html").getElementById("memory_status_tiles")
          frame.replaceChildren(...waiting.children)
          done([ Math.round(modes.getBoundingClientRect().top - arrived), frame.children.length ])
        })
      JS
    end
  end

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
