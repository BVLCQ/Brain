require "application_system_test_case"

# "Leitura atual" and "Da memória" in the browser (P5-07c; the picks pessoa D, planejamento F, goal B), on the fake
# Hindsight in full mode: the written page after "Onde estamos" ([memória], its day, the note), "Da memória" last with
# each excerpt's code and provenance, and the honest states — not written, a failed refresh, the server down, memory
# off, which draws no block at all. The answered states are these tests'; the capture env has no memory server, so the
# evidence scenarios take the honest unavailable one.
class MemoryReadingTest < ApplicationSystemTestCase
  include MachineZone, FullMemory

  setup do
    reduce_motion
    full_memory(synced: true)
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  def write_all
    acting_as(:owner) { Memory::MentalModels.new.refresh }
  end

  def store_marina_excerpt
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory",
      title: "encomenda", content: "marina-demo acertou o prazo da encomenda de Natal") ], bank: "memory")
  end

  test "shows a person's leitura atual after Onde estamos and Da memória last, and opens an excerpt's source" do
    write_all
    store_marina_excerpt
    visit person_path("marina-demo")

    where, reading = find("[data-where]").rect, find("[data-reading]").rect
    assert_operator where.y + where.height, :<=, reading.y, "the reading after Onde estamos"
    assert_operator find("[data-documents]").rect.y + find("[data-documents]").rect.height, :<=,
      find("[data-memory]").rect.y, "Da memória last"

    within "[data-reading][data-state=written]" do
      assert_selector ".badge", text: "[memória]"
      assert_text "escrita em 14/12"
      assert_text "Onde estamos com Marina-demo"
      assert_text "Confirme no documento antes de afirmar"
      assert_no_axe_violations
    end
    within "[data-memory]" do
      assert_text "pessoa:marina-demo"
      assert_selector "li[data-excerpt=SRC-0901]", text: "marina-demo acertou o prazo"
      assert_selector "li[data-excerpt=SRC-0901] .badge", text: "[memória]"
      assert_selector "li[data-excerpt=SRC-0901] [data-hint]"
      click_on "SRC-0901"
    end

    assert_current_path "/documentos/SRC-0901"
    assert_selector "main h1"
    assert_no_text "Content missing"
  end

  test "prints the page as untrusted agent text, its record codes opening their records" do
    write_all
    @full_memory_server.banks["brain"][:mental_models]["mm-pessoa-marina-demo"]["content"] =
      "Pelo que a memória guarda: <script>alert(1)</script>\n\n- TASK-0908 está atrasada"
    visit person_path("marina-demo")

    within("[data-reading][data-state=written] [data-agent-text]") do
      assert_no_selector "script"
      assert_text "<script>alert(1)</script>"
      assert_selector "li a.b-code[href='/tarefas/TASK-0908']", text: "TASK-0908"
      click_on "TASK-0908"
    end

    assert_current_path "/tarefas/TASK-0908"
    assert_selector "main h1", text: "Fechar o cardápio de Natal"
    assert_no_text "Content missing"
  end

  test "says not written yet, then a failed refresh beside the page it kept" do
    visit person_path("marina-demo")
    assert_selector "[data-reading][data-state=unwritten]", text: "ainda não foi escrita"

    @full_memory_server.banks["brain"][:mental_models]["mm-pessoa-marina-demo"]["last_refresh_failed_at"] =
      "2026-12-14T11:00:00+00:00"
    write_all
    visit person_path("marina-demo")

    within "[data-reading][data-state=written]" do
      assert_text "A última atualização falhou"
      # the page it kept stays
      assert_text "Onde estamos com Marina-demo"
    end
  end

  test "says the server is down on both cards, and never raises" do
    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models/mm-pessoa-marina-demo").to_raise(Errno::ECONNREFUSED)
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories/recall").to_raise(Errno::ECONNREFUSED)
    visit person_path("marina-demo")

    assert_selector "[data-reading][data-state=unavailable]", text: "O servidor de memória não respondeu."
    assert_selector "[data-memory][data-state=unavailable]"
    assert_no_axe_violations
  end

  test "shows the goal's own leitura atual on Visão, after the why, and Da memória last" do
    write_all
    visit goal_path("GOAL-91")

    why, reading = find("[data-goal-why]").rect, find("[data-reading]").rect
    assert_operator why.y + why.height, :<=, reading.y
    assert_operator find("[data-plan-history]").rect.y + find("[data-plan-history]").rect.height, :<=,
      find("[data-memory]").rect.y

    within "[data-reading][data-state=written]" do
      assert_selector ".badge", text: "[memória]"
      assert_text "Primeiro ponto sem sustos"
    end
    within "[data-memory]" do
      assert_text "goal:GOAL-91"
      # nothing in the bank names the goal yet
      assert_text "Não consta nada na memória"
    end
    assert_no_axe_violations
  end

  test "shows the chosen project's leitura atual on Planejamento" do
    write_all
    visit planning_path

    assert_selector "[data-project-reading] [data-reading][data-state=written]" do
      assert_text "Reforma da loja"
    end
    within "[data-project-reading] [data-memory]" do
      assert_text "proj:PROJ-91"
    end

    visit project_path("PROJ-92")
    within "[data-project-reading] [data-reading]" do
      assert_text "Cardápio de Natal"
    end
    assert_no_axe_violations
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the cards in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      write_all
      store_marina_excerpt
      visit person_path("marina-demo")

      assert_selector "[data-reading][data-state=written]"
      assert_selector "[data-memory]"
      assert_no_axe_violations
    end
  end
end

# Memory off (no provider on): neither card is drawn, and the records' footnote stands alone.
class MemoryOffReadingTest < ApplicationSystemTestCase
  include MachineZone

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "draws no reading and no memory on a person's page" do
    visit person_path("marina-demo")

    assert_selector "[data-where]", text: "Montado dos registros."
    assert_no_selector "[data-reading]"
    assert_no_selector "[data-memory]"
    assert_no_axe_violations
  end
end

# The three picked pages at a phone's width (E-21): the cards stack in one column, nothing runs off the side, no keys.
class MemoryReadingMobileTest < MobileSystemTestCase
  include MachineZone, FullMemory

  setup do
    reduce_motion
    full_memory(synced: true)
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks a person's reading and memory below the rest" do
    acting_as(:owner) { Memory::MentalModels.new.refresh }
    visit person_path("marina-demo")

    assert_selector "[data-reading][data-state=written]", text: "Onde estamos com Marina-demo"
    assert_selector "[data-memory]"
    assert_operator find("[data-where]").rect.y, :<=, find("[data-reading]").rect.y
    assert_operator find("[data-reading]").rect.y, :<=, find("[data-memory]").rect.y
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations
  end

  test "shows the goal's reading on Visão and the chosen project's on Planejamento" do
    acting_as(:owner) { Memory::MentalModels.new.refresh }
    visit goal_path("GOAL-91")

    assert_selector "[data-reading][data-state=written]", text: "Primeiro ponto sem sustos"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"

    visit planning_path
    assert_selector "[data-reading][data-state=written]", text: "Reforma da loja"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations
  end
end
