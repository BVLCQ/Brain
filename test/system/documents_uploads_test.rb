require "application_system_test_case"

# Bringing a file with the mouse (P3-12d, Q-151 B), in a real browser: the button and the system's window, files dropped on the box
# and beside it (Chromium's own drag, with real files and a real folder), and what the page says before anything is sent.
class DocumentsUploadsSystemTest < ApplicationSystemTestCase
  include DropFixtures

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    @tree = drop_folder
    @contract = drop_file(@tree.join("contrato.txt"), "Contrato da reforma da padaria")
    @note = drop_file(@tree.join("ata da obra.md"), "# Ata da obra")
    @folder = @tree.join("fotos").tap(&:mkpath)
    drop_file(@folder.join("forno.txt"), "o forno")
    File.utime(Time.utc(2026, 11, 3, 12), Time.utc(2026, 11, 3, 12), @contract)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    open_documents
  end

  test "has the place of its status in the page before there is anything to say" do
    assert_selector "[data-drop] [role=status]", exact_text: "", visible: :all
    assert page.evaluate_script("document.querySelector('[data-drop] [role=status]').checkVisibility()"), "a screen reader follows only what is there"
  end

  test "chooses files by the button and by its key, copies them at once, and Desfazer takes them back" do
    choose "Mover para o Brain"
    attach_file([ @contract, @note ]) { click_button "Escolher arquivos" }

    assert_selector "#toasts", text: "2 originais na caixa de entrada."
    assert_selector "[data-inbox] [data-document]", count: 4
    assert @contract.exist?, "a file chosen here stays, whatever the choice for the paths is"
    assert_equal [ "enviado", Time.utc(2026, 11, 3, 12) ], came("contrato.txt").then { [ it.origin, it.captured_at ] }
    assert_checked_field "Mover para o Brain"
    click_button "Desfazer"
    assert_selector "#toasts", text: /Desfeito/, wait: 10

    find("main h1").click
    attach_file(drop_file(@tree.join("outra.md"), "outra")) { send_keys "e" }
    assert_selector "#toasts", text: "1 original na caixa de entrada."
  end

  test "takes the files dropped on the box, and says of a folder to write its path" do
    drag @contract, @note, @folder, over: "[data-drop] textarea"
    assert_selector "[data-drop].outline-primary"
    let_go @contract, @note, @folder, over: "[data-drop] textarea"

    assert_selector "#toasts", text: "2 originais na caixa de entrada."
    assert_no_selector "[data-drop].outline-primary"
    assert_selector "[data-drop] [role=alert]", text: "Pasta não entra assim, porque o navegador não entrega o que há dentro dela: fotos."
    assert came("ata da obra.md")
    assert_no_axe_violations

    let_go @folder, over: "[data-drop]"
    assert_selector "[data-drop] [role=alert]", text: "fotos"
    assert_silent
    let_go drop_file(@tree.join("outra.md"), "outra"), over: "[data-drop]"
    assert_selector "#toasts", text: "1 original na caixa de entrada."
    assert_no_selector "[data-drop] [role=alert]"
  end

  # A headless browser opens no dropped file by itself, so what is asked is what keeps a real one from it: the page takes the drag as
  # its own and says that nothing may be let go there.
  test "lets no file go beside the box, on either tab" do
    [ documents_path, documents_path(aba: "todos") ].each do |address|
      open_documents address
      page.execute_script("window.heard = []; addEventListener('dragover', (event) => heard.push([ event.defaultPrevented, event.dataTransfer.dropEffect ]))")

      assert_no_difference -> { Original.count } do
        drag @contract, over: "main h1"
        assert_equal [ [ true, "none" ] ], page.evaluate_async_script("const told = arguments[0], ask = () => heard.length ? told(heard) : setTimeout(ask, 20); ask()").uniq
        let_go @contract, over: "main h1"
      end
      assert_current_path address
    end
  end

  test "says what is too many or too much before it sends any of it" do
    { "max-files" => "são mais de 50 arquivos de uma vez", "max-bytes" => "os arquivos passam de 1 GB de uma vez" }.each do |limit, words|
      page.execute_script("document.getElementById('drop-zone').setAttribute('data-drop-zone-#{limit}-value', 1)")
      assert_no_difference -> { Original.count } do
        let_go @contract, @note, over: "[data-drop]"
        assert_selector "[data-drop] [role=alert]", text: words
        assert_silent
      end
      page.execute_script("document.getElementById('drop-zone').setAttribute('data-drop-zone-#{limit}-value', 1e9)")
    end
  end

  test "says that no file came, of a drag that has none to give" do
    let_go @folder, over: "[data-drop]"
    assert_selector "[data-drop] [role=alert]", text: "fotos"
    page.execute_script("document.getElementById('drop-zone').dispatchEvent(Object.assign(new Event('drop', { cancelable: true }), { dataTransfer: { types: [ 'Files' ], items: [] } }))")

    assert_selector "[data-drop] [role=alert]", exact_text: "escolha ao menos um arquivo"
    assert_silent
  end

  test "forgets what it refused when he leaves the page and comes back" do
    let_go @folder, over: "[data-drop]"
    assert_selector "[data-drop] [role=alert]", text: "fotos"
    click_link "Pessoas", match: :first
    assert_selector "h1", text: "Pessoas"
    page.go_back

    assert_selector "h1", text: "Documentos"
    assert_selector "[data-drop]"
    assert_no_selector "[data-drop] [role=alert]"
  end

  test "holds the next send, by either way, while the files are on theirs" do
    held, go = Queue.new, Queue.new
    just_before(Original, :receive) { |*, **| held.push(true) && go.pop(timeout: 30) }
    let_go @contract, over: "[data-drop]"
    assert held.pop(timeout: 10), "the files never came"
    assert_selector "[data-drop] [role=status]", text: "Trazendo os arquivos. Fique nesta página até terminar."

    let_go @note, over: "[data-drop]"
    assert_selector "[data-drop] [role=alert]", text: "Ainda há um envio a caminho."
    fill_in "drop-paths", with: @note.to_s
    click_button "Enviar"
    assert_selector "[data-drop] [role=alert]", text: "Ainda há um envio a caminho."

    go.push(true)
    assert_selector "#toasts", text: "1 original na caixa de entrada."
    assert_silent
    assert_not came("ata da obra.md")
  ensure
    go&.push(true)
  end

  test "says that it does not know, when no answer comes" do
    page.execute_script("addEventListener('turbo:before-fetch-request', ({ detail }) => { detail.url.port = 9 })")
    let_go @contract, over: "[data-drop]"

    assert_selector "[data-drop] [role=alert]", text: "O envio não chegou ao fim."
    assert_silent
  end

  private
    # A file let go before the page's controllers are there is nobody's.
    def open_documents(address = documents_path)
      visit address
      page.document.synchronize(errors: [ Capybara::ExpectationNotMet ]) do
        here = page.evaluate_script("(window.Stimulus?.controllers ?? []).map(({ identifier }) => identifier)")
        waited = [ "stray-files", *("drop-zone" if has_selector?("[data-drop]", wait: 0)) ] - here
        raise Capybara::ExpectationNotMet, "#{address} has no #{waited.to_sentence} yet" if waited.any?
      end
    end

    def assert_silent = assert_selector("[data-drop] [role=status]", exact_text: "", visible: :all)

    def came(name) = Original.order(:id).last(3).find { it.file.filename.to_s == name }

    def drag(*paths, over:) = tell_the_drag(%w[ dragEnter dragOver ], paths, over)

    def let_go(*paths, over:) = tell_the_drag(%w[ dragEnter dragOver drop ], paths, over)

    # As the system tells the browser of files that the pointer brings from another window.
    def tell_the_drag(steps, paths, selector)
      x, y = find(selector).evaluate_script("(() => { this.scrollIntoView({ block: 'center' }); const at = this.getBoundingClientRect(); return [ at.x + 20, at.y + 10 ] })()")
      data = { items: [], files: paths.map(&:to_s), dragOperationsMask: 1 }
      steps.each { |type| page.driver.browser.execute_cdp("Input.dispatchDragEvent", type:, x:, y:, data:) }
    end
end
