require "application_system_test_case"

# "Todos os originais" in a real browser (P3-17; P-26, P-31, the owner's pick B of `documentos-navegar`): a document found by a word, by its
# person, project or month, with the mouse and with the keys; the address that follows, and the way back and forward over it.
class DocumentsFindingTest < ApplicationSystemTestCase
  # Answers of the list that the server holds until the test lets them go, or that fail; the page's own go through.
  module Held
    mattr_accessor :what
    CAME, GO = Queue.new, Queue.new

    def self.hold = self.what = :held
    def self.fail = self.what = :failed
    def self.came! = CAME.pop(timeout: 20) || raise("no search came to be held")
    def self.go = GO << true

    def process_action(*)
      how, Held.what = Held.what, nil if request.headers["Turbo-Frame"].present?
      CAME << true if how
      GO.pop(timeout: 30) if how == :held
      how == :failed ? render(html: "<h1>quebrou</h1>".html_safe, status: :internal_server_error) : super
    end
  end
  DocumentsController.prepend(Held)

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  teardown do
    Held.what = nil
    Held::GO << true while Held::GO.num_waiting.positive?
    [ Held::CAME, Held::GO ].each(&:clear)
  end

  test "finds with the mouse: a word, a person, a month, and each one taken out" do
    visit documents_path(aba: "todos")
    fill_in "q", with: "reuniao"
    assert_codes "SRC-0901"
    assert_address q: "reuniao"
    assert_focus "#originals-search"

    click_link "Limpar a busca"
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_field "q", with: ""

    open_filter "Pessoa"
    find("[data-option=marina-demo]").click
    assert_codes "SRC-0901", "SRC-0903"
    assert_selector "[data-options=person]", text: /Marina-demo\s+2/
    open_filter "Período"
    find("[data-option='2026']").click
    find("[data-option='2026-12']").click
    assert_selector "[data-picked='2026-12']"
    open_filter "Projeto"
    find("[data-option=PROJ-92]").click
    assert_codes "SRC-0903"
    assert_address pessoa: "marina-demo", projeto: "PROJ-92", periodo: "2026-12", abre: "projeto"

    click_link "Tirar Marina-demo"
    assert_no_selector "[data-picked=marina-demo]"
    click_link "Limpar filtros"
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
  end

  test "goes back and forward over what he chose, and one search is one step" do
    visit documents_path(aba: "todos")
    field = find("#originals-search")
    field.send_keys "obra"
    assert_codes "SRC-0901"
    field.send_keys :backspace, :backspace, :backspace, :backspace, "natal"
    assert_codes "SRC-0903"
    open_filter "Tipo"
    find("[data-option=documents]").click
    assert_selector "[data-picked=documents]"

    page.go_back
    assert_no_selector "[data-picked=documents]"
    assert_codes "SRC-0903"
    assert_field "q", with: "natal"
    page.go_back
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_field "q", with: ""
    page.go_forward
    assert_codes "SRC-0903"
    assert_field "q", with: "natal"
    page.go_forward
    assert_selector "[data-picked=documents]"

    address = current_url
    visit root_path
    visit address
    assert_codes "SRC-0903"
    assert_field "q", with: "natal"
  end

  # The address is the new one already and the list is not drawn yet: Turbo's own visit for the step comes after, and drops the one of Voltar.
  %w[ before-frame-render frame-load ].each do |moment|
    test "draws the list of the address when Voltar is pressed while a step is being drawn, at #{moment}" do
      visit documents_path(aba: "todos", abre: "tipo")
      assert_selector "[data-option=documents]"
      execute_script(%(document.querySelector("#originals").addEventListener("turbo:#{moment}", () => history.back(), { once: true })))
      find("[data-option=documents]").click

      assert_no_selector "[data-picked=documents]"
      assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
      assert_address abre: "tipo"
    end
  end

  # Turbo reads the answer once more after the list is drawn, and tells the page of the step after that. Voltar comes in between here.
  test "goes back when Voltar is pressed after a search is drawn and before the page knows of it" do
    visit documents_path(aba: "todos", q: "obra")
    assert_codes "SRC-0901"
    execute_script(<<~JS)
      document.querySelector("#originals").addEventListener("turbo:frame-render", ({ detail: { fetchResponse } }) => {
        const html = fetchResponse.responseHTML
        const back = async () => {
          history.back()
          await new Promise((gone) => addEventListener("popstate", () => setTimeout(gone), { once: true }))
          return html
        }
        Object.defineProperty(fetchResponse, "responseHTML", { get: back })
      }, { once: true })
    JS
    fill_in "q", with: "natal"

    assert_field "q", with: "obra"
    assert_codes "SRC-0901"
    assert_address q: "obra"
  end

  test "comes back from a document to the same list, on the document he left" do
    visit documents_path(aba: "todos", tipo: "documents")
    assert_focus "[data-document=SRC-0905]"
    press "j"
    assert_focus "[data-document=SRC-0903]"
    press :enter
    assert_selector "h1", text: "SRC-0903"

    page.go_back
    assert_codes "SRC-0905", "SRC-0903", "SRC-0902"
    assert_selector "[data-document=SRC-0903][data-selected]"
  end

  test "finds with the keys alone, from the field to the document" do
    visit documents_path(aba: "todos")
    assert_selector "[data-document=SRC-0904][data-selected]"
    press "/"
    assert_focus "#originals-search"
    find("#originals-search").send_keys "marina-demo"
    assert_codes "SRC-0901", "SRC-0903"
    assert_focus "#originals-search"
    press :down
    assert_focus "[data-document=SRC-0901]"
    press "j"
    assert_focus "[data-document=SRC-0903]"
    press "k"
    assert_focus "[data-document=SRC-0901]"

    press "p"
    assert_focus "[data-options=project] a[data-option=PROJ-91]"
    press :tab
    assert_focus "[data-option=PROJ-92]"
    press :enter
    assert_codes "SRC-0903"
    assert_focus "[data-option=PROJ-92][aria-current=true]"
    press :escape
    assert_no_selector "[data-options]"
    assert_focus "#originals-filter-project"
    press "j"
    press :enter
    assert_selector "h1", text: "SRC-0903"
  end

  test "opens each filter by its key, one at a time, and clears it all by l" do
    visit documents_path(aba: "todos", tipo: "slack")
    { "t" => "kind", "e" => "person", "p" => "project", "i" => "period" }.each do |key, filter|
      press key
      assert_selector "[data-options]", count: 1
      assert_selector "[data-options=#{filter}]"
    end
    press "i"
    assert_no_selector "[data-options]"
    press "l"
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_no_selector "#originals-clear"
  end

  test "clears the words by Esc in the field, and stays on the page" do
    visit documents_path(aba: "todos", q: "obra")
    press "/"
    press :escape
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_focus "#originals-search"
  end

  test "keeps the words he has just typed when he presses a filter at once" do
    visit documents_path(aba: "todos", abre: "tipo")
    assert_selector "[data-option=documents]"
    execute_script(<<~JS)
      const field = document.querySelector("#originals-search")
      field.focus()
      field.value = "natal"
      field.dispatchEvent(new InputEvent("input", { bubbles: true }))
      document.querySelector("[data-option=documents]").click()
    JS
    assert_selector "[data-picked=documents]"
    assert_codes "SRC-0903"
    assert_address q: "natal", tipo: "documents", abre: "tipo"
  end

  test "shows fifty more by m, and goes on from the first of them" do
    120.times { |number| acting_as(:owner) { Original.capture(io: StringIO.new("nota #{number}"), filename: "nota-#{number}.md") } }
    visit documents_path(aba: "todos", q: "nota-")
    assert_selector "[data-originals] [data-document]", count: 50
    press "m"
    assert_selector "[data-originals] [data-document]", count: 100
    row = all("[data-originals] [data-document]")[50]
    assert_focus "##{row[:id]}"
    assert row.evaluate_script("(() => { const { top, bottom } = this.getBoundingClientRect(); return top >= 0 && bottom <= innerHeight })()"), "and it is in sight"
    click_link "Mostrar mais 20"
    assert_selector "[data-originals] [data-document]", count: 120
    assert_no_selector "#originals-more"

    fill_in "q", with: "nota-1"
    assert_selector "[data-originals] [data-document]", count: 31
    assert_address q: "nota-1"
  end

  test "keeps the choice and what he is typing when a change elsewhere draws the page again" do
    visit documents_path(aba: "todos", tipo: "documents")
    assert_no_selector "turbo-cable-stream-source#owner_pages:not([connected])", visible: :all
    find("#originals-search").send_keys "receitas"
    assert_codes "SRC-0903"
    until_refreshed { acting_as(:owner) { tasks(:orcamento_forno).edit(title: "Orçamento do forno novo") } }

    assert_codes "SRC-0903"
    assert_field "q", with: "receitas"
    assert_focus "#originals-search"
  end

  # The refresh is the page of the address, which has no such words yet: its morph took the frame's answer away with it.
  test "draws the search that was on its way when a live refresh came first, as one step" do
    open_live
    Held.hold
    find("#originals-search").send_keys "natal"
    Held.came!
    refresh_here
    assert_field "q", with: "natal"
    Held.go

    assert_codes "SRC-0903"
    assert_address q: "natal"
    assert_focus "#originals-search"
    page.go_back
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_field "q", with: ""
  end

  test "draws the filter that was on its way when a live refresh came first, and the words he typed after it" do
    open_live abre: "tipo"
    Held.hold
    find("[data-option=documents]").click
    Held.came!
    refresh_here
    Held.go
    assert_codes "SRC-0905", "SRC-0903", "SRC-0902"
    assert_address tipo: "documents", abre: "tipo"

    Held.hold
    find("[data-option=meetings]").click
    Held.came!
    find("#originals-search").send_keys "obra"
    assert_codes "SRC-0901"
    Held.go
    assert_address tipo: "documents,meetings", abre: "tipo", q: "obra"
  end

  test "goes on from the first of the fifty more when a live refresh came before them" do
    60.times { |number| acting_as(:owner) { Original.capture(io: StringIO.new("nota #{number}"), filename: "nota-#{number}.md") } }
    open_live q: "nota-"
    Held.hold
    press "m"
    Held.came!
    refresh_here
    Held.go

    assert_selector "[data-originals] [data-document]", count: 60
    assert_focus "##{all("[data-originals] [data-document]")[50][:id]}"
  end

  # Nothing is asked between the letters here: the pause after a letter is made longer than the refresh.
  test "keeps the letters, and carries them in the links, when a live refresh comes between two of them" do
    open_live abre: "tipo"
    execute_script("const wait = window.setTimeout; window.setTimeout = (does, time, ...rest) => wait(does, time === 250 ? 60000 : time, ...rest)")
    find("#originals-search").send_keys "nat"
    refresh_here
    assert_field "q", with: "nat"
    assert_includes find("[data-option=documents]")[:href], "q=nat"
    find("#originals-search").send_keys "al", :enter

    assert_codes "SRC-0903"
    assert_address q: "natal", abre: "tipo"
  end

  test "keeps the list when Brain does not answer a search, says so, and finds it at the next live refresh" do
    open_live
    Held.fail
    find("#originals-search").send_keys "natal"
    Held.came!
    assert_selector "#toasts [data-unanswered]", text: "O Brain não respondeu. A lista ficou como estava; tente de novo."
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_field "q", with: "natal"
    refresh_here

    assert_codes "SRC-0903"
    assert_address q: "natal"
  end

  test "leaves the search he took back before its answer came" do
    open_live
    Held.hold
    find("#originals-search").send_keys "natal"
    Held.came!
    find("#originals-search").send_keys :escape
    Held.go

    assert_no_selector "turbo-frame[busy]"
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    assert_field "q", with: ""
  end

  # By the keys: Turbo asks for a link that the pointer is over before it is pressed. The document's page comes last here, after the answer of
  # the search, whose step would have taken its place.
  test "opens the document he presses while a search is on its way" do
    visit documents_path(aba: "todos")
    Held.hold
    find("#originals-search").send_keys "natal"
    Held.came!
    execute_script(<<~JS)
      addEventListener("turbo:before-fetch-request", (event) => {
        if (event.target.id === "originals") return
        event.preventDefault()
        addEventListener("resume", event.detail.resume, { once: true })
        document.documentElement.dataset.waits = ""
      })
    JS
    press :down
    assert_focus "[data-document=SRC-0904]"
    press :enter
    assert_selector "html[data-waits]", visible: :all
    Held.go
    assert_no_selector "turbo-frame[busy]"
    execute_script("dispatchEvent(new Event('resume'))")

    assert_selector "h1", text: "SRC-0904"
    assert_equal "/documentos/SRC-0904", URI(current_url).path
  end

  test "goes back while a search is on its way, and the search does not come after it" do
    visit documents_path(aba: "todos", tipo: "meetings")
    click_link "Limpar filtros"
    assert_codes "SRC-0904", "SRC-0905", "SRC-0901", "SRC-0903", "SRC-0902"
    Held.hold
    find("#originals-search").send_keys "natal"
    Held.came!
    page.go_back
    Held.go

    assert_codes "SRC-0901"
    assert_field "q", with: ""
    assert_address tipo: "meetings"
  end

  # As a Mac writes it: the accent first, then the letter, and no event of the field after them.
  test "finds the word whose last letter has an accent" do
    visit documents_path(aba: "todos")
    acting_as(:owner) { Original.capture(io: StringIO.new("a"), filename: "pão.md") }
    find("#originals-search").send_keys "forno novo caf"
    assert_selector "[data-originals-empty]", text: "forno novo caf"
    execute_cdp "Input.imeSetComposition", text: "´", selectionStart: 1, selectionEnd: 1
    execute_cdp "Input.insertText", text: "é"

    assert_field "q", with: "forno novo café"
    assert_selector "[data-originals-empty]", text: "forno novo café"
  end

  test "says the total to a screen reader after a live refresh only when it is another" do
    open_live
    assert_selector "[data-originals-search-target=said]", text: "5 documentos", visible: :all
    execute_script(<<~JS)
      window.said = []
      const said = document.querySelector("[data-originals-search-target=said]")
      new MutationObserver(() => window.said.push(said.textContent)).observe(said, { childList: true, characterData: true, subtree: true })
    JS
    refresh_here
    assert_equal [], evaluate_script("window.said")

    until_refreshed { acting_as(:owner) { Original.capture(io: StringIO.new("nova"), filename: "nova.md") } }
    assert_selector "[data-originals-search-target=said]", text: "6 documentos", visible: :all
    assert_equal [ "6 documentos" ], evaluate_script("window.said")
  end

  test "comes back to the list by the link of the reader, on the document he opened by mouse" do
    visit documents_path(aba: "todos", tipo: "documents", q: "a")
    assert_codes "SRC-0905", "SRC-0903", "SRC-0902"
    find("[data-document=SRC-0903] a", text: "Receitas de Natal").click
    assert_selector "h1", text: "SRC-0903"
    click_link "← Documentos"

    assert_codes "SRC-0905", "SRC-0903", "SRC-0902"
    assert_address tipo: "documents", q: "a"
    assert_focus "[data-document=SRC-0903][data-selected]"
    find("[data-document=SRC-0902] a", text: "SRC-0902").click
    assert_selector "h1", text: "SRC-0902"
    page.go_back
    assert_focus "[data-document=SRC-0902][data-selected]"
  end

  test "opens from the reader each list that has the document" do
    visit document_path("SRC-0903")
    within("[data-places]") { click_link "Marina-demo" }

    assert_codes "SRC-0901", "SRC-0903"
    assert_selector "[data-picked=marina-demo]"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA with a filter open and with nothing found, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit documents_path(aba: "todos", tipo: "documents,images", pessoa: "marina-demo", abre: "tipo", q: "natal")
      assert_codes "SRC-0903"
      assert_no_axe_violations
      visit documents_path(aba: "todos", q: "zepelim")
      assert_selector "[data-originals-empty]"
      assert_no_axe_violations
    end
  end

  private
    def open_filter(name)
      find("a[aria-expanded]", text: name).click
      assert_selector "[data-options][aria-label='#{name}']"
    end

    def open_live(**chosen)
      visit documents_path(aba: "todos", **chosen)
      assert_no_selector "turbo-cable-stream-source#owner_pages:not([connected])", visible: :all
    end

    # A change elsewhere that leaves the documents as they are.
    def refresh_here
      until_refreshed { acting_as(:owner) { tasks(:orcamento_forno).edit(title: "Orçamento do forno #{SecureRandom.hex(3)}") } }
    end

    def execute_cdp(command, **options) = page.driver.browser.execute_cdp(command, **options)

    def press(key) = page.driver.browser.action.send_keys(key).perform

    def assert_codes(*codes)
      assert_selector "[data-originals] [data-document]", count: codes.size
      codes.each_with_index { |code, index| assert_selector "[data-originals] [data-document]:nth-child(#{index + 1} of [data-document])[data-document='#{code}']" }
    end

    def assert_address(**chosen)
      expected = { "aba" => "todos", **chosen.transform_keys(&:to_s) }
      assert_equal expected, Rack::Utils.parse_query(URI(current_url).query)
    end

    def assert_focus(selector) = assert_selector("#{selector}:focus")
end

# The same at a phone's width, with a finger: the filters in two rows, and nothing past the side.
class DocumentsFindingMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "finds by a word and by a filter, and nothing runs off the side" do
    people(:marina_demo).update!(name: "Marina-demo#{"comprida" * 12}")
    visit documents_path(aba: "todos")
    tops = all("a[aria-expanded]").map { it.rect.y }
    assert_equal 2, tops.uniq.size, "the filters in two rows"

    find("#originals-search").send_keys "natal"
    assert_selector "[data-originals] [data-document]", count: 1
    find("a[aria-expanded]", text: "Pessoa").click
    find("[data-option=marina-demo]").click
    assert_selector "[data-picked=marina-demo]"
    assert_selector "[data-document=SRC-0903]"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end
end
