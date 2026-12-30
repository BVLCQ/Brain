require "application_system_test_case"

# A dialog longer than a phone's screen scrolls under its presses, which stay at its foot (application/_dialog_actions):
# nothing it scrolled past is read under them (#396). One of each kind that shares the row, on a phone's screen and on
# what its keyboard leaves of it, on a tall phone and on a short one (a gate is short: only there do its fields pass the row).
class LongDialogsMobileTest < MobileSystemTestCase
  SCREENS = [ { 390 => 844 }, { 390 => 420 }, { 390 => 330 } ].freeze

  # What shows under the row of presses though it comes before it, at each place the dialog scrolls to; and what
  # stands after the row and is covered at its top edge, scrolled to the end.
  UNDER = <<~JS
    (() => {
      const box = document.querySelector("dialog[open] .modal-box"), row = box.querySelector(".modal-action"), under = new Set()
      const last = box.scrollHeight - box.clientHeight
      const before = (it) => !row.contains(it) && !it.contains(row) && row.compareDocumentPosition(it) & Node.DOCUMENT_POSITION_PRECEDING
      for (let at = 0; at < last + 6; at += 6) {
        box.scrollTop = at
        const foot = box.getBoundingClientRect()
        for (let y = Math.ceil(row.getBoundingClientRect().bottom) + 1; y < foot.bottom - 1; y += 2)
          for (let x = foot.left + 4; x < foot.right; x += 20) {
            const it = document.elementFromPoint(x, y)
            if (it && before(it)) under.add(it.outerHTML.slice(0, 80))
          }
      }
      const hidden = [...box.querySelectorAll("[data-declared-now], [data-declared-now] button")].filter((it) => {
        const { left, top } = it.getBoundingClientRect()
        return !it.contains(document.elementFromPoint(left + 12, top + 0.5))
      }).map((it) => it.outerHTML.slice(0, 80))
      const presses = [...row.querySelectorAll("a, button")].map((it) => it.getBoundingClientRect())
      return { last, under: [...under], hidden, seen: presses.every((it) => it.top >= 0 && it.bottom <= innerHeight) }
    })()
  JS

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows nothing under the presses of a command's long form" do
    { new_settings_source_entry_path => "Pôr na lista", new_task_path => "Criar", edit_task_path("TASK-0901") => "Salvar" }.each do |path, press|
      visit path
      assert_selector "dialog#form-dialog[open] .modal-action", text: press
      assert_nothing_under_the_presses path
    end
  end

  test "shows nothing under the presses of a form with something after them, and that whole at the end" do
    visit new_progress_declaration_path("GOAL-91")
    assert_selector "dialog#form-dialog[open] [data-declared-now] [data-command=progress-retract]"
    assert_nothing_under_the_presses "Declarar progresso"
  end

  test "shows nothing under the presses of a gate" do
    acting_as(:agent) { Proposal.propose(kind: "descartar-acao", summary: "o contador pediu#{" muito" * 200} FIM", target: "TASK-0905", into: "TASK-0908", prov: "observado", source: "SRC-0901") }
    visit reviews_path(item: Proposal.pending.order(:id).last.code)
    find("[data-command=review-reject]").click
    assert_selector "dialog#gate-dialog[open] .modal-action"
    assert_nothing_under_the_presses "the gate"
  end

  test "shows nothing under the presses of an extension's dialog" do
    Current.set(presence: "owner", via: "ui") { extensions(:google).turn_off }
    visit new_settings_extension_activation_path("google")
    assert_selector "dialog#extension-activation[open] .modal-action"
    assert_nothing_under_the_presses "Ligar"
  end

  private
    def assert_nothing_under_the_presses(name)
      SCREENS.each do |screen|
        at_phone_widths(screen) do
          assert_nothing_under("#{name}, #{screen}", long: screen[390] < 844)
          with_wide_letters(TextFit::SPACED_LETTERS) { assert_nothing_under("#{name}, #{screen}, letters 0.12em wider", long: screen[390] < 844) }
        end
      end
    end

    def assert_nothing_under(where, long:)
      found = page.evaluate_script(UNDER)
      assert_operator found["last"], :>, 24, "#{where}: it scrolls" if long
      assert_empty found["under"], where
      assert_empty found["hidden"], "#{where}: what comes after them is read whole at the end"
      assert found["seen"], "#{where}: the presses are on the screen"
    end
end
