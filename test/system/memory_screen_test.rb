require "application_system_test_case"

# A press on a job is answered twice, the act and then the page it leads to. With the CI at work they took 8 s and 4 s, more than one wait
# holds: the job in the database says that the press was heard, and the page is waited for from there.
module JobPresses
  private
    def until_done(kind, status)
      until_answered do
        yield
        job = Run.where(kind:, status: Run::STATUSES.fetch(status))
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + ApplicationSystemTestCase::SETTLE_WAIT
        sleep 0.05 until (heard = Run.uncached { job.exists? }) || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        assert heard, "the press left no #{kind} #{status}"
      end
    end
end

# The Memória screen in a browser (P5-10a, the owner's pick C of `cfg-memoria`): the four tiles — every number the
# model's, a tile with nothing to show in words —, the mode choice applying as a live job, the Trocar dialog saying the
# key it clears never comes back (H-06), a slot's test as a visible job, and the recall test answering as the /ask
# panel does, "Não consta" included. On the fake Hindsight: the capture environment has no memory server, so the
# evidence scenarios take the states these tests do not measure.
class MemoryScreenTest < ApplicationSystemTestCase
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  # Atualizar's world (P5-10h) is the sweeps' (`an_update_to_make`): on the refusing machine, so a press that would
  # ask it fails here.
  include SweepMemoryRuns, JobPresses

  setup do
    reduce_motion
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows the four tiles: the mode, the banks' documents, the month's cost and the server as it answers" do
    Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "a", state: "stored")
    Memory::Document.create!(bank: "knowledge", document_id: "SRC-0905", signature: "b", state: "stored")
    Memory::Document.create!(bank: "memory", document_id: "SRC-0902", signature: "c", state: "queued")

    visit settings_memory_path

    within "[data-memory-tiles]" do
      assert_selector "[data-memory-tile=mode] .stat-value", text: "embed", exact_text: true
      assert_selector "[data-memory-tile=documents] .stat-value", text: "2", exact_text: true
      assert_selector "[data-memory-tile=documents] .stat-desc", text: "1 na memória · 1 no conhecimento"
      assert_selector "turbo-frame#memory_status_tiles[src]"
    end
    assert_selector "turbo-frame#memory_status_tiles [data-memory-tile=cost] .stat-value", text: /US\$ /
    assert_selector "[data-memory-tile=server] .stat-value", text: "no ar"
    assert_no_text "Content missing"
  end

  test "says in words what a tile has nothing of: no documents yet, memory off, no provider" do
    MemorySetup.create!(mode: "none")
    extensions(:hindsight).update!(enabled: false)
    visit settings_memory_path

    assert_selector "[data-memory-tile=mode] .stat-value", text: "nenhuma"
    assert_selector "[data-memory-tile=documents] .stat-value", text: "nenhum"
    assert_selector "[data-memory-tile=server] .stat-value", text: "desligada"
    assert_selector "[data-recall-banner=off]", text: "A memória está desligada: o teste percorre só os registros"
  end

  test "keeps every word of the tiles inside its box in a window of 1200" do
    MemorySetup.create!(mode: "none")
    extensions(:hindsight).update!(enabled: false)
    current_window.resize_to(1200, 900)
    visit settings_memory_path
    assert_selector "[data-memory-tile=server] .stat-value", text: "desligada"

    spilled = evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-memory-tiles] .stat")].filter((tile) => {
        const words = document.createRange(), value = tile.querySelector(".stat-value")
        words.selectNodeContents(value)
        return words.getBoundingClientRect().right > tile.getBoundingClientRect().right
      }).map((tile) => tile.dataset.memoryTile)
    JS
    assert_empty spilled
  ensure
    current_window.resize_to(*self.class::DESKTOP)
  end

  test "applies a mode choice at once, and the server's side as a live job beside the card" do
    visit settings_memory_path

    click_button "Usar nenhuma"

    assert_selector "[data-memory-mode=none] .badge", text: "atual"
    assert_selector "[data-memory-tile=mode] .stat-value", text: "nenhuma"
    assert_text "Memória no modo nenhuma"
    assert_selector "[data-memory-slot-change=embeddings]", text: "Trocar", visible: :all
    # nothing to apply when memory is off: no job card of the screen's kinds
    assert_no_text "Aplicar a memória"
  end

  test "turns full mode on through the provider form, with the choice as the consent (P-10) and the apply as a job" do
    visit settings_memory_path
    assert_selector "[data-memory-mode=full]", text: "o texto dos seus registros vai ao modelo de IA escolhido, com a sua chave"

    find("[data-memory-full] summary").click
    assert_text "Escolher um provedor na nuvem já é o seu de acordo com o envio; fica registrado em Privacidade."
    select "anthropic", from: "Provedor do modelo de IA"
    fill_in "Chave do provedor", with: "chave-sistema-teste-0007"
    click_button "Ligar o modo completo"

    assert_selector "[data-memory-mode=full] .badge", text: "atual"
    assert_text "Modo completo ligado com anthropic"
    assert_text "Aplicar a memória"
    assert_selector "tr[data-slot=llm] [data-secret=set]", text: "definida"
    # a pasted key is never shown back
    assert_no_text "chave-sistema-teste-0007"
  end

  # P5-13b: the switch by its key and by its press, and the way out of full mode, which turns it off.
  test "turns the mental models on by the key and off by the press, and they go with full mode" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: "chave-sistema-teste-0010" } }) } # secret-scan: allow
    visit settings_memory_path
    assert_selector "[data-mental-models=off]", text: "Ligar não gasta nada"

    page.send_keys("m")
    assert_selector "[data-mental-models=on] [role=switch][aria-checked=true]"
    assert_text "Modelos mentais ligados"

    find("[data-mental-models] [role=switch]").click
    assert_selector "[data-mental-models=off] [role=switch][aria-checked=false]"

    find("[data-mental-models] [role=switch]").click
    assert_selector "[data-mental-models=on]"
    click_button "Usar embed"
    assert_text "Os modelos mentais foram desligados"
    assert_no_selector "[data-mental-models]"
  end

  test "says, before a slot's provider is changed, that the previous key never comes back (H-06)" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { llm: { provider: "anthropic", key: "chave-anthropic-antes-0008" } }) }
    visit settings_memory_path

    find("[data-memory-slot-change=llm] summary").click
    within "form[data-memory-provider-form=llm]" do
      assert_text "Trocar o provedor apaga a chave anterior, e ela não volta."
      assert_text "Com um provedor fora desta máquina, sai para ele o texto dos seus documentos"
      assert_text "Escolher é o seu de acordo"
      select "openai", from: "Provedor do modelo de IA"
      fill_in "Nova chave do modelo de IA", with: "chave-openai-0009"
      click_button "Trocar", class: "btn-primary"
    end

    assert_selector "tr[data-slot=llm]", text: /openai/
    assert_text "Modelo de IA: provedor openai"
    assert_text "Aplicar a memória"
    assert_no_text "chave-openai-0009"
    assert_no_text "chave-anthropic-antes-0008"
  end

  test "tests a slot as a visible job, with its steps" do
    visit settings_memory_path

    within "tr[data-slot=embeddings]" do
      click_button "Testar"
    end

    assert_text "Testando os vetores"
    assert_selector "section[aria-labelledby]", text: "Testar uma parte da memória"
    assert_text "Chamar o servidor de memória"
    assert_text "Testar a parte"
  end

  test "answers the recall test as the /ask panel does, and says Não consta when nothing grounds one" do
    visit settings_memory_path

    within "turbo-frame#memory_recall_test" do
      fill_in "Pergunta", with: "qual a cor preferida do gato do vizinho?"
      click_button "Testar a recuperação"
    end

    assert_selector "turbo-frame#memory_recall_test [data-recall-none]"
    assert_text "Não consta."
    assert_text "Os documentos de referência não foram consultados"

    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory",
      title: "SRC-0901", content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    within "turbo-frame#memory_recall_test" do
      fill_in "Pergunta", with: "o forno a lenha conferido às 5h e o que dizer do forno a lenha?"
      click_button "Testar a recuperação"
    end

    assert_selector "turbo-frame#memory_recall_test [data-recall-parts] [data-leg=memory] [data-part=SRC-0901]"
    assert_selector "turbo-frame#memory_recall_test a[data-turbo-frame=_top]"
    assert_no_text "Content missing"
  end

  test "keeps the egress card on the page and the cost card reading on its own" do
    visit settings_memory_path

    assert_selector "#memory-egress", text: "O que sai da máquina"
    assert_selector "turbo-frame#memory_cost[src]"
    within "turbo-frame#memory_cost" do
      assert_selector "[data-cost-state]"
    end
  end

  test "shows the banks' rows in their frame, syncs on a job, and opens the rebuild's preview" do
    Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "a", state: "stored", stored_at: Time.current)

    visit settings_memory_path

    within "section[aria-labelledby=memory-bancos]" do
      assert_selector "[data-memory-bank=memory]", text: "1 documento"
      assert_selector "[data-memory-bank=memory]", text: /sincronização: \d/
      assert_selector "[data-memory-bank=knowledge]", text: "nunca"
      assert_selector "button[data-command=memory-sync]", text: "Sincronizar agora"
      assert_selector "[data-memory-rebuild] summary", text: "Reconstruir…"

      click_button "Sincronizar agora"
    end
    assert_text "Sincronizando os bancos"
    assert_selector "section[aria-labelledby] h2", text: "Sincronizar os bancos"

    click_button "Cancelar o trabalho"
    within "dialog[open]" do
      until_done("memory_sync", :canceled) { find("[data-command=gate-submit]").click }
    end
    assert_text "cancelado"

    find("[data-memory-rebuild] summary").click
    within "turbo-frame#memory_rebuild_preview" do
      assert_text "Reconstruir os dois bancos?", wait: 10
      assert_text "Custo do modelo de IA:"
      assert_selector "input[name=digest][value='#{Memory::Corpus.new.digest}']", visible: :hidden
      click_button "Cancelar"
    end
    assert_no_selector "turbo-frame#memory_rebuild_preview", text: "Reconstruir os dois bancos?"
  end

  test "shows the server's card with its state and version, Reparar beside it, and the cost card under it" do
    visit settings_memory_path

    within "section[aria-labelledby=memory-servidor]" do
      assert_selector "turbo-frame#memory_servidor", text: "no ar"
      assert_selector "turbo-frame#memory_servidor", text: /Hindsight 1\.3\.0/
      assert_selector "button[data-command=memory-repair]", text: "Reparar"
      assert_selector "#memory-cost"
    end
    assert_text "roda neste computador"
  end

  # Atualizar (P5-10h) beside Reparar with its key: the Servidor card names the two versions, `u` opens the gate's
  # dialog with the plan the owner reads and why there is no way back, Escape writes nothing, and the press on the
  # button starts the job as a card, which the one-job rule then guards, and which is cancelled after. On the refusing
  # machine, which raises if anything is asked of it: nothing is pulled, exported or recreated.
  test "shows Atualizar beside Reparar with its key, opens the gate's dialog by the key with its plan, and starts the job as a card" do
    an_update_to_make
    older = Memory::Runtime.short_image(SweepMemoryRuns::OLDER_IMAGE)
    pin = Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE)
    visit settings_memory_path

    within "section[aria-labelledby=memory-servidor]" do
      assert_selector "button[data-command=memory-update][aria-keyshortcuts=u]", text: "Atualizar"
      assert_selector "button[data-command=memory-repair][aria-keyshortcuts=p]", text: "Reparar"
      assert_selector "turbo-frame#memory_servidor [data-memory-servidor-versions]", text: "agora #{older} · fixada nesta versão do Brain #{pin}", wait: 10
    end

    find("main h1").click
    page.send_keys("u")
    assert_selector "dialog#gate-dialog[open][data-gate-command='memory.update']" do
      assert_selector "[data-gate-act]", text: "Atualizar o servidor de memória para a versão fixada desta versão do Brain"
      assert_selector "[data-gate-preview] li", text: "Servidor de memória agora: #{older}"
      assert_selector "[data-gate-preview] li", text: "Versão fixada desta versão do Brain: #{pin}"
      assert_selector "[data-gate-preview] li", text: "O servidor reinicia"
      assert_selector "[data-gate-preview] li", text: "Se a atualização falhar"
      assert_selector "[data-gate-warning]", text: /não um desfazer/
      assert_selector "[data-command=gate-submit][aria-keyshortcuts=a]", text: "Aceitar"
    end
    assert_empty Run.where(kind: "memory_update")

    page.send_keys(:escape)
    assert_no_selector "dialog#gate-dialog[open]"
    assert_empty Run.where(kind: "memory_update"), "Escape writes nothing"

    # Escape brings the page again, and each frame that fills pushes the button down: a press aimed before lands beside it.
    assert_page_settled
    assert_no_selector "turbo-frame[src]:not([complete])", wait: SETTLE_WAIT
    click_button "Atualizar"
    assert_selector "dialog#gate-dialog[open]"
    until_done("memory_update", :queued) { find("dialog#gate-dialog [data-command=gate-submit]").click }
    assert_text "Atualizando o servidor de memória: o banco de memória é exportado antes."
    assert_selector "section[aria-labelledby] h2", text: "Atualizar o servidor de memória"
    assert_text "Guardar o arquivo do banco de memória e a lista da base de conhecimento nesta máquina"
    assert_text "Conferir o banco de memória e a base de conhecimento, documento por documento"
    assert_equal Run::STATUSES[:queued], Run.where(kind: "memory_update").sole.status

    # While the job runs the button stays, and a second press is refused in words before any dialog.
    click_button "Atualizar"
    assert_text "Um trabalho da memória já está rodando"
    assert_no_selector "dialog#gate-dialog[open]"
    assert_equal 1, Run.where(kind: "memory_update").count

    click_button "Cancelar o trabalho"
    within "dialog[open]" do
      until_done("memory_update", :canceled) { find("[data-command=gate-submit]").click }
    end
    assert_text "cancelado"
  end

  # A gate never accepts on the key that opened it (keyboard.md §1; the review of #203): the page's keys are inert while
  # a dialog is open, so when Atualizar was `a` and the gate's Aceitar is `a` too, a double-tap 120 ms apart started the
  # update before the owner read the plan. The opener's own key, read from the page, pressed twice: the second press,
  # 120 ms after the dialog is up, lands on nothing — the dialog stays, no run starts and no toast says one did. And `a`,
  # with no dialog open, presses no control on the page.
  test "keeps Atualizar's gate open on a double-tap of its key, with no control behind a" do
    an_update_to_make
    started = I18n.t("configurations.memory_updates.create.started")
    visit settings_memory_path
    find("main h1").click
    opener = find("button[data-command=memory-update]")["aria-keyshortcuts"]

    page.send_keys(opener)
    assert_selector "dialog#gate-dialog[open][data-gate-command='memory.update']"
    sleep 0.12
    page.send_keys(opener)

    assert_selector "dialog#gate-dialog[open][data-gate-command='memory.update']"
    assert_no_selector "#toasts .alert", text: started
    assert_empty Run.where(kind: "memory_update"), "a double-tap of Atualizar's key started the update"

    page.send_keys(:escape)
    assert_no_selector "dialog#gate-dialog[open]"
    assert_page_settled
    find("main h1").click
    page.send_keys("a")

    assert_no_selector "dialog#gate-dialog[open]"
    assert_no_selector "#toasts .alert", text: started
    assert_empty Run.where(kind: "memory_update"), "a press of a acted with no dialog open"
    assert_equal settings_memory_path, current_path
  end

  # Where there is nothing to update, the press is refused in words on the page and no dialog opens (P5-10h).
  test "refuses Atualizar in words where there is nothing to update, with no dialog" do
    an_update_to_make
    Memory::Runtime.new.state.update(image: Memory::Runtime::Compose::PINNED_IMAGE)
    visit settings_memory_path

    within "section[aria-labelledby=memory-servidor]" do
      assert_selector "button[data-command=memory-update]", text: "Atualizar"
      assert_selector "turbo-frame#memory_servidor [data-memory-servidor-state]", wait: 10
      assert_no_selector "[data-memory-servidor-versions]", wait: 10
    end

    click_button "Atualizar"
    assert_text "Nada a atualizar"
    assert_no_selector "dialog#gate-dialog[open]"
    assert_empty Run.where(kind: "memory_update")
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA in the #{scheme} theme, at a desktop and a phone's width" do
      MemorySetup.create!(mode: "embed")
      emulate_color_scheme(scheme)
      visit settings_memory_path
      assert_selector "h1", text: "Memória"
      assert_page_settled
      assert_no_axe_violations
    end
  end
end

# The same screen at a phone's width (E-21): the tiles stack, the table scrolls in its region, nothing is cut.
class MemoryScreenMobileTest < MobileSystemTestCase
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  include SweepMemoryRuns, JobPresses

  setup do
    reduce_motion
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
    MemorySetup.create!(mode: "embed")
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  # Testar was past the right edge (#396): a slot's columns stand one under the other, with its actions beside its name.
  test "keeps every control of the providers inside the screen, an open Trocar's too" do
    MemorySetup.sole.update!(mode: "full", providers: MemorySetup.sole.providers.merge("llm" => "openai"), consents: { "llm" => "2026-12-14T10:00:00-03:00" })
    visit settings_memory_path

    assert_selector "tr[data-slot] button[data-command=memory-slot-test]", text: "Testar", minimum: 2
    assert_controls_in_reach "section[aria-labelledby=memory-slots]"
    assert_rows_fit "section[aria-labelledby=memory-slots]"
    assert_no_axe_violations

    all("[data-memory-slot-change] summary").last.click
    assert_selector "form[data-memory-provider-form] button[data-command=memory-provider]"
    assert_controls_in_reach "section[aria-labelledby=memory-slots]"
  end

  test "stacks the tiles and keeps every control reachable" do
    visit settings_memory_path

    assert_selector "[data-memory-tile=mode]"
    assert_selector "[data-memory-tile=documents]"
    assert_selector "[data-memory-tile=server]", text: "no ar"
    within "tr[data-slot=embeddings]" do
      assert_selector "[data-memory-slot-change] summary", text: "Trocar"
      assert_selector "button[data-command=memory-slot-test]", text: "Testar"
    end
    within "turbo-frame#memory_recall_test" do
      assert_selector "input[name=pergunta]"
      assert_selector "button[data-command=memory-recall-test]"
    end
    within "section[aria-labelledby=memory-bancos]" do
      assert_selector "button[data-command=memory-sync]", text: "Sincronizar agora"
      assert_selector "[data-memory-rebuild] summary", text: "Reconstruir…"
      assert_selector "[data-memory-bank=memory]"
    end
    within "section[aria-labelledby=memory-servidor]" do
      assert_selector "button[data-command=memory-repair]", text: "Reparar"
      assert_selector "turbo-frame#memory_servidor"
      assert_selector "#memory-cost"
    end
  end

  # The numbers sentence of each bank wraps inside its card (the evidence found "pendentes" cut off at 390), and
  # while a job runs its status has a place of its own — the run card above, in flow — never over a row: measured
  # with Range, every text box of the Bancos and the Servidor cards inside its card, no two intersecting, at 390 and
  # again at 360. The toast is the shell's fixed overlay (E-11), not a text of either card.
  test "keeps every line of the banks and the server inside their cards, with a sync queued" do
    visit settings_memory_path
    assert_selector "[data-memory-bank=knowledge]"
    click_button "Sincronizar agora"
    assert_selector "#toasts .alert", text: "Sincronizando os bancos."
    assert_selector "[data-memory-bank-numbers]", count: 2 # the page came back: the frame's rows are read again

    # The sentence's shape, whichever font the phone has: allowed to wrap, and on a line of its own under the bank.
    # The geometry is the proof where the fonts are wide — CI's Linux Chrome measured the page at 409 against the
    # phone's 390 — and the value is pinned here only because this Mac's fonts let the sentence fit.
    # Read in one script with the page at rest: the sync's own refreshes draw the frame empty again until its answer.
    shape = page.document.synchronize do
      page.evaluate_script(<<~JS) or raise Capybara::ExpectationNotMet, "the page is still being drawn"
        (() => {
          const n = document.querySelector("[data-memory-bank-numbers]");
          if (!n || document.querySelector("html[aria-busy], turbo-frame[busy]")) return null;
          const d = n.previousElementSibling;
          return { wrap: getComputedStyle(n).whiteSpace, own: n.getBoundingClientRect().top >= d.getBoundingClientRect().bottom - 0.5 };
        })()
      JS
    end
    assert_equal "normal", shape["wrap"], "the numbers sentence must be allowed to wrap"
    assert shape["own"], "the numbers sentence takes its own line under the bank and its description"

    assert_text_fits "section[aria-labelledby=memory-bancos]", "section"
    assert_text_fits "section[aria-labelledby=memory-servidor]", "section"
    assert page.evaluate_script(<<~JS), "the run card's label is not in its own place above the Bancos card"
      (() => { const h = [...document.querySelectorAll("section[aria-labelledby] h2")].find(it => it.textContent.trim() === "Sincronizar os bancos").getBoundingClientRect();
        const c = document.querySelector("section[aria-labelledby=memory-bancos]").getBoundingClientRect();
        return h.bottom <= c.top + 0.5; })()
    JS
  end

  # The preview must hold inside the window on a phone: the dropdown-end menu hung off the summary's right edge
  # (x ≈ 283) and a 320 px box started at x = −37, cutting every line's first characters and "Cancelar" (the
  # evidence at 390 and 360). On a phone the preview is a block inside the card; on a wide screen the dropdown-end
  # stays. Measured with the box itself and TextFit's lines, at 390 and 360.
  test "keeps the rebuild's preview inside the window, at both phone widths" do
    visit settings_memory_path
    assert_selector "[data-memory-rebuild] summary", text: "Reconstruir…"
    find("[data-memory-rebuild] summary").click
    assert_selector "turbo-frame#memory_rebuild_preview p", text: "Reconstruir os dois bancos?", wait: 10, visible: :all

    { 390 => 844, 360 => 780 }.each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
      boxes = page.evaluate_script(%q{(() => { const f = document.querySelector("turbo-frame#memory_rebuild_preview").getBoundingClientRect();
        const c = [...document.querySelectorAll("#memory_rebuild_preview button")].find(it => it.textContent.trim() === "Cancelar")?.getBoundingClientRect();
        return { preview: [f.left, f.right], cancelar: c ? [c.left, c.right] : null, inner: window.innerWidth }; })()})
      assert boxes["cancelar"], "Cancelar is not rendered with the preview open"
      assert boxes["preview"][0] >= 0 && boxes["preview"][1] <= boxes["inner"],
        "at #{width} px the preview's box runs past the window: #{boxes['preview'].inspect} against #{boxes['inner']}"
      assert boxes["cancelar"][0] >= 0 && boxes["cancelar"][1] <= boxes["inner"],
        "at #{width} px Cancelar runs past the window: #{boxes['cancelar'].inspect} against #{boxes['inner']}"
      assert_text_fits "turbo-frame#memory_rebuild_preview", "turbo-frame", widths: { width => height }
    end
  end

  # With an update under way (P5-10h): the Servidor card names the two versions beside its two buttons, and every line
  # of the card stays inside it at both phone widths, the run card above the Bancos card as the sync's is.
  test "keeps the server card's lines inside it at both phone widths, with an update under way" do
    an_update_to_make
    acting_as(:owner) { Memory::SetupJobs.update }
    visit settings_memory_path

    assert_selector "section[aria-labelledby] h2", text: "Atualizar o servidor de memória"
    within "section[aria-labelledby=memory-servidor]" do
      assert_selector "turbo-frame#memory_servidor [data-memory-servidor-versions]", wait: 10
      assert_selector "button[data-command=memory-update]", text: "Atualizar"
    end
    assert_text_fits "section[aria-labelledby=memory-servidor]", "section"
    assert page.evaluate_script(<<~JS), "the run card's label is not in its own place above the Bancos card"
      (() => { const h = [...document.querySelectorAll("section[aria-labelledby] h2")].find(it => it.textContent.trim() === "Atualizar o servidor de memória").getBoundingClientRect();
        const c = document.querySelector("section[aria-labelledby=memory-bancos]").getBoundingClientRect();
        return h.bottom <= c.top + 0.5; })()
    JS

    click_button "Cancelar o trabalho"
    within "dialog[open]" do
      until_done("memory_update", :canceled) { find("[data-command=gate-submit]").click }
    end
    assert_text "cancelado"
  end
end
