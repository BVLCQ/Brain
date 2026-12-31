require "application_system_test_case"

# Foco in a real browser (P6-02b; P-12, the owner's pick A of `foco`): r plans, a block is dragged to another day or pulled by
# its edge, the place the plan refuses comes back as the form with the reason and the block where it was, and the keys do the
# same with Ajustar and Tirar. Axe in both themes. Read on Monday 14 December 2026.
module FocusWeek
  extend ActiveSupport::Concern
  include MachineZone, FakeCalendar

  included do
    setup do
      Current.zone = ActiveSupport::TimeZone[MachineZone::ZONE]
      travel_to Time.utc(2026, 12, 14, 15)
      acting_as(:owner) { extensions(:focus).turn_on }
      Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
      acting_as(:agent) { Original.snapshot(key: "gcal-semana", source: "gcal-semana", content: { events: [ { summary: "Entrega de farinha", start: "2026-12-15T10:30", end: "2026-12-15T11:00" } ] }.to_json) }
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    def planned
      acting_as(:owner) { Focus::Plan.make }
      visit "/foco"
      assert_selector "[data-focus-block]", count: 3
    end

    def times(number)
      block = Focus::Plan.proposed.blocks.find { it.number == number }
      [ block.starts_at, block.ends_at ].map { it.in_time_zone(MachineZone::ZONE).strftime("%d %H:%M") }
    end
end

class FocusTest < ApplicationSystemTestCase
  include FocusWeek

  test "e and x act on no block but the picked one, however far the keys have walked" do
    planned
    assert_selector "[data-focus-block='1']:focus"
    press "j"
    assert_selector "[data-focus-block='2']:focus"
    execute_script("addEventListener('click', () => window.pressed = true)")
    press "x"
    press "e"
    assert_not evaluate_script("window.pressed")

    press "k"
    press "e"
    assert_selector "dialog[open]"
  end

  test "plans with r, walks the blocks with j and opens one with Enter, moves it with e and takes it out with x" do
    visit "/foco"
    find("main h1").click
    until_answered { press "r" }
    assert_selector "[data-focus-block]", count: 3
    assert_selector "[data-focus-selected='1']"

    press "j", "j", :enter
    assert_selector "[data-focus-selected='3']"
    find("main h1").click
    press "e"
    assert_selector "dialog[open] h2", text: "Ajustar bloco"
    fill_in "Começa", with: "11:15"
    fill_in "Termina", with: "12:00"
    until_answered { click_button "Ajustar" }
    assert_selector "[data-focus-block='3'] [data-clock]", text: "11:15–12:00"
    assert_equal [ "15 11:15", "15 12:00" ], times(3)

    visit "/foco?bloco=3"
    find("main h1").click
    until_answered { press "x" }
    assert_selector "[data-focus-block]", count: 2
    within("#toasts") { click_button "Desfazer" }
    assert_selector "[data-focus-block]", count: 3
  end

  test "drags a block to another time by quarters of an hour, and Desfazer puts it back" do
    planned
    before = times(3)

    until_answered { drag "[data-focus-block='3']", rows: 1 }
    assert_equal [ "15 09:00", "15 10:30" ], times(3)
    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_equal before, times(3)
  end

  test "makes a block shorter by its bottom edge and picks a block with a click, which moves nothing" do
    planned
    from, to = times(1)

    until_answered { drag "[data-focus-block='1'] [data-edge=end]", rows: -2 }
    assert_equal [ from, (Time.zone.parse("2026-12-#{to}") - 30.minutes).strftime("%d %H:%M") ], times(1)

    assert_no_difference -> { Event.count } do
      find("[data-focus-block='3']").click
      assert_selector "[data-focus-selected='3']"
      assert_no_selector "dialog[open]"
    end
  end

  test "puts the block back and gives the reason beside the form when the plan refuses the place" do
    planned
    before, clock = times(3), find("[data-focus-block='3'] [data-clock]").text

    until_answered { drag "[data-focus-block='3']", rows: 0, columns: 1 }

    assert_selector "dialog[open] [data-field-error]", text: "esse horário está fora dos seus turnos"
    assert_equal before, times(3)
    assert_equal clock, find("[data-focus-block='3'] [data-clock]", visible: :all).text(:all)
  end

  # An agent works another plan out while his finger is still on the mouse, and the page draws it under the block he holds.
  { "moves" => "", "makes longer by its bottom edge" => " [data-edge=end]", "makes longer by its top edge" => " [data-edge=start]" }.each do |gesture, edge|
    test "refuses a block he #{gesture} while an agent replans, and moves nothing of the new plan" do
      planned
      assert_selector "turbo-cable-stream-source[connected]", visible: :all
      hold "[data-focus-block='3']#{edge}"
      second = replan
      until_answered { let_go rows: -1 }

      assert_selector "dialog[open] [data-form-error]", text: "não é mais o plano de agora"
      assert_equal [ second.digest, false ], second.reload.then { [ it.digest, it.changed_by_owner? ] }
      click_link "Ver como está agora"
      assert_no_selector "dialog[open]"
      assert_selector "[data-focus-plan='#{second.code}']"
    end
  end

  test "leaves a block he lets go of where he took it as the new plan draws it" do
    planned
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    hold "[data-focus-block='3']"
    replan

    assert_no_difference(-> { Event.count }) { let_go rows: 0 }
    assert_no_selector "[data-dragging]"
    assert_selector "[data-focus-block='3'] [data-clock]", text: "08:45–09:15"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the week, its form and what is missing in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector "[data-empty]"
      assert_no_axe_violations

      planned
      assert_no_axe_violations
      click_link "Ajustar"
      assert_selector "dialog[open] h2", text: "Ajustar bloco"
      assert_no_axe_violations

      tasks(:forno).update!(effort_minutes: 600)
      acting_as(:owner) { Focus::Plan.make }
      travel 2.days
      visit "/foco/FOCUS-0001"
      assert_selector "[data-focus-old]"
      assert_no_axe_violations
      visit "/foco"
      assert_selector "[data-focus-missing]"
      assert_selector "[data-focus-agenda=old]"
      assert_no_axe_violations
    end
  end

  test "puts the plan on his calendar with p and his yes to each event, says how much is there after a move, and takes it out with t" do
    open_the_calendar
    planned
    assert_selector "[data-focus-calendar=none]", text: "O Brain não tem nenhum bloco deste plano na sua agenda."
    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector "[data-focus-there]"
      assert_no_axe_violations
    end

    approve "p", "Pôr na agenda", text: "Entra em 14/12/2026, das 22:00 às 23:30"
    assert_selector "[data-focus-sending]", text: "O seu agente está com a sua agenda agora."
    assert_no_selector "[data-command=focus-apply], [data-command=focus-remove]"
    run_the_send
    assert_selector "[data-focus-calendar=all]", text: "O seu agente diz que todos os blocos que ainda vêm estão na sua agenda."
    assert_equal 3, events.size
    assert_no_axe_violations

    events.delete(events.keys.first)
    approve "p", "Pôr na agenda", text: "Se não estiver mais lá, entra de novo"
    run_the_send
    assert_selector "[data-command=focus-apply]", text: "Conferir e repor"
    assert_equal 3, events.size

    acting_as(:owner) { Focus::Plan.proposed.then { it.take_out(3, seal: it.digest) } }
    assert_selector "[data-focus-there]", text: "Antes, ele pôs lá 1 bloco que não é deste plano."
    assert_selector "[data-command=focus-apply]", text: "Atualizar a agenda"
    assert_no_axe_violations

    approve "t", "Tirar da agenda", text: "Sai de 14/12/2026"
    run_the_send
    assert_selector "[data-focus-calendar=none]"
    assert_empty events

    put Focus::Entry.ahead(Focus::Plan.proposed, Current.time).last.to_h.merge("id" => "copia1")
    2.times { put events.values.first.dup, id: "copia#{events.size + 1}" }
    self.dies = 0
    approve "p", "Pôr na agenda", text: "Entra em 14/12/2026"
    assert_raises(Interrupt) { run_the_send }
    self.dies = nil
    visit "/foco"
    assert_selector "[data-focus-unsure]", text: "O Brain pediu 1 bloco ao agente e não sabe se ele entrou"
    assert_selector "[data-focus-unsure] li", count: 1
    assert_selector "[data-focus-found] li", count: 1
    assert_selector "[data-focus-strays] li", count: 2
    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector "[data-focus-there]"
      assert_no_axe_violations
    end
  end

  test "Sincronização turns off with s, says what a round took out by itself, and Desfazer puts a block back" do
    open_the_calendar
    planned
    approve "p", "Pôr na agenda", text: "Entra em 14/12/2026"
    run_the_send
    assert_selector "[data-focus-sync=on]", text: "Nenhum bloco de tarefa fechada na sua agenda."
    tasks = Focus::Plan.proposed.blocks.group_by(&:task)
    count = tasks.values.first.size
    acting_as(:owner) { Task.find_by!(code: tasks.keys.first).close }
    visit "/foco"
    assert_selector "[data-focus-sync-waiting]", text: "use Atualizar a agenda"

    find("main h1").click
    press "s"
    assert_selector "#toasts", text: "O Auto-sync não mexe mais na sua agenda"
    assert_selector "[data-focus-sync=off] [role=switch][aria-checked=false]"
    assert_no_axe_violations
    find("main h1").click
    press "s"
    assert_selector "[data-focus-sync=on]"

    round
    visit "/foco"
    assert_selector("[data-focus-out=out]", count:)
    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector("[data-focus-out=out]", count:)
      assert_no_axe_violations
    end
    within("[data-focus-sync-removed]") { click_button "Desfazer", match: :first }
    assert_selector "#toasts", text: "O seu agente está fazendo isso agora"
    assert_selector "[data-focus-out=returning]", text: "voltando para a agenda"
    assert_no_axe_violations
    run_the_send
    visit "/foco"
    assert_selector "[data-focus-out=back]", text: "voltou para a agenda"
    assert_equal 3 - count + 1, events.size
  end

  test "the plan waits in Revisão with every event, and opens on its page" do
    open_the_calendar
    planned
    visit "/revisao?tipo=foco"
    assert_selector "[data-review-item='FOCUS-0001'] [data-payload]", text: "Entra em 14/12/2026"
    assert_selector "[data-gate-rule]", text: "você decide na página dela"
    assert_no_axe_violations
    click_link "Abrir", exact: true, match: :first
    assert_selector "[data-command=focus-apply]"
    assert_current_path "/foco/FOCUS-0001"
  end

  private
    # Opens the gate by its key, reads it and says yes.
    def approve(key, submit, text:)
      find("main h1").click
      press key
      within("dialog#gate-dialog[open][data-gate=exact_payload]") do
        assert_text text
        assert_no_axe_violations
        click_on submit
      end
      assert_no_selector "dialog#gate-dialog[open]"
    end

    def run_the_send = Run.where(kind: "calendar_send").last.execute_now

    def press(*keys) = page.driver.browser.action.send_keys(*keys).perform

    # An agent works out a plan whose block 3 is another task's, and the page he has open draws it.
    def replan
      acting_as(:owner) { Task.open(title: "Conferir a massa da vitrine", due_on: "2026-12-15", effort: 30) }
      acting_as(:agent) { Focus::Plan.make }.tap do |plan|
        assert_selector "[data-focus-plan='#{plan.code}']"
        assert_selector "#focus-drag input[name=seal][value='#{plan.digest}']", visible: :all
      end
    end

    # Holds the middle of the element and lets go some rows (a quarter of an hour each) and columns away.
    def drag(selector, rows:, columns: 0)
      hold selector
      let_go rows:, columns:
    end

    def hold(selector)
      element = find(selector)
      page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", element)
      page.driver.browser.action.move_to(element.native).click_and_hold.move_by(0, 6).perform
    end

    def let_go(rows:, columns: 0)
      row, column = page.evaluate_script(<<~JS)
        (() => {
          const [ day, next ] = document.querySelectorAll("[data-week-grid-target=column]"), box = day.getBoundingClientRect()
          return [ box.height / (JSON.parse(document.querySelector("[data-week-grid-hours-value]").dataset.weekGridHoursValue).length * 4), next.getBoundingClientRect().left - box.left ]
        })()
      JS
      page.driver.browser.action.move_by((columns * column).round, (rows * row).round - 6).release.perform
    end
end

# On a phone the week scrolls in its own box and Ajustar is the way to move a block (E-21).
class FocusMobileTest < MobileSystemTestCase
  include FocusWeek

  test "keeps the page inside the screen with wide letters, and moves a block by touch with Ajustar" do
    open_the_calendar
    planned
    assert_selector "[data-command=focus-apply]", text: "Pôr na agenda"
    assert_text "Toque num bloco e use Ajustar"
    assert_no_selector "main .b-keycap"
    assert_fits
    assert_no_axe_violations

    click_link "Ajustar"
    assert_selector "dialog[open] h2", text: "Ajustar bloco"
    assert_fits
    fill_in "Termina", with: "23:00"
    until_answered { click_button "Ajustar" }
    assert_equal [ "14 22:00", "14 23:00" ], times(1)

    visit root_path
    assert_selector "[data-home-block='focus.week']"
    assert_fits
  end

  test "names what only he can settle in his calendar inside the screen, at 390 and at 360 px, in both themes" do
    open_the_calendar
    tasks(:forno).update!(title: "Revisar o contrato da reforma com o empreiteiro, a contadora e a administradora do condomínio")
    planned
    entries = Focus::Entry.ahead(Focus::Plan.proposed, Current.time).map(&:to_h)
    entries.each { put it }
    3.times { put entries.last.dup }
    put entries.first.merge("start" => "2026-12-17", "end" => "2026-12-18")
    put event("Foco: #{"Conferência" * 6}", "2026-12-16 09:00", "2026-12-16 10:00", code: "FOCUS-0009")
    click_button "Pôr na agenda"
    within("dialog#gate-dialog[open]") { click_button "Pôr na agenda" }
    assert_selector "[data-focus-sending]"
    Run.where(kind: "calendar_send").last.execute_now
    visit "/foco"
    assert_selector "[data-focus-found] li", count: entries.size
    assert_selector "[data-focus-strays] li", count: 5

    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector "[data-focus-strays] li", count: 5
      assert_no_axe_violations
      at_phone_widths { assert_fits }
    end
  end

  test "Sincronização fits the screen at 390 and at 360 px with what left, what came back and what nobody knows" do
    open_the_calendar
    planned
    click_button "Pôr na agenda"
    within("dialog#gate-dialog[open]") { click_button "Pôr na agenda" }
    assert_selector "[data-focus-sending]"
    Run.where(kind: "calendar_send").last.execute_now
    codes = Focus::Plan.proposed.blocks.map(&:task).uniq
    acting_as(:owner) { Task.find_by!(code: codes.first).close }
    round
    acting_as(:owner) { Task.find_by!(code: codes.second).close }
    self.dies = 0
    assert_raises(Interrupt) { round }
    self.dies = nil

    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit "/foco"
      assert_selector "[data-focus-out=out]"
      assert_selector "[data-focus-sync-unknown] li"
      assert_no_axe_violations
      at_phone_widths { assert_fits }
    end
  end

  private
    # Other systems' fonts are wider: this Mac's let a row pass that CI's Linux does not.
    def assert_fits
      wide, window = page.evaluate_script(<<~JS)
        (() => {
          const letters = new CSSStyleSheet(), page = document.documentElement
          letters.replaceSync("* { letter-spacing: 0.12em !important; transition: none !important }")
          document.adoptedStyleSheets.push(letters)
          const inner = [...document.querySelectorAll("main .card, dialog[open] .modal-box")].map(it => it.scrollWidth - it.clientWidth)
          const widths = [ page.scrollWidth + Math.max(0, ...inner), page.clientWidth ]
          document.adoptedStyleSheets.pop()
          return widths
        })()
      JS
      assert_operator wide, :<=, window
    end
end
