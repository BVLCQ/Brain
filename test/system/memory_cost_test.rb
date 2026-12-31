require "application_system_test_case"

# The "Custo do mês" card of Memória in the browser (P5-09, pick C of cfg-memoria), on the fake Hindsight in full mode:
# the figure, a row per operation with the price each was computed at, a row without a measured price saying so, and
# the honest states, the server down and all-local zero. The measured states are these tests'; the capture environment
# has no memory server, so the evidence scenarios take the zero and the unavailable ones.
class MemoryCostTest < ApplicationSystemTestCase
  include MachineZone

  ANTHROPIC = "https://platform.claude.com/docs/en/about-claude/pricing"
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  setup do
    reduce_motion
    travel_to Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, SERVER).to_rack(@fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    @fake.record_llm_requests("brain", [
      { operation: "retain", scope: nil, model: "claude-haiku-5-5", status: "success", started_at: "2026-12-14T10:00:00+00:00", input_tokens: 1_250_000, output_tokens: 340_000 },
      { operation: "retain", scope: "embedding_document", model: "text-embedding-bge-m3", status: "success", started_at: "2026-12-14T10:00:00+00:00", input_tokens: 48_000, output_tokens: 0 },
      { operation: "retain", scope: nil, model: "modelo-novo", status: "success", started_at: "2026-12-15T10:00:00+00:00", input_tokens: 10, output_tokens: 10 }
    ])
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows the month's cost on Memória, by operation, with the price each row was computed at" do
    visit "/configuracoes/memoria"

    assert_selector "h1", text: "Memória"
    within "turbo-frame#memory_cost [data-cost-state=measured][data-cost-complete=false]" do
      assert_selector "[data-cost-total]", text: "US$ 0,30"
      assert_text "dezembro de 2026 · 3 chamadas"
      assert_selector "tr[data-cost-row=llm][data-cost-priced=yes]", text: /extração\s+modelo de IA[\s\S]*claude-haiku-5-5[\s\S]*lido em 21\/12\/2026[\s\S]*1\.250\.000 de entrada, 340\.000 de saída[\s\S]*US\$ 0,30/
      assert_selector "tr[data-cost-row=embedding][data-cost-priced=yes]", text: /vetores[\s\S]*nesta máquina, sem custo[\s\S]*US\$ 0,00/
      assert_selector "tr[data-cost-priced=no]", text: /modelo-novo[\s\S]*sem preço medido para este modelo[\s\S]*custo não estimado/
      assert_text "Custo não estimado em 1 linha, sem preço medido: o total não é o custo inteiro do mês."
      assert_text "Sem teto: é só informação. Sai para o modelo de IA (anthropic)."
      assert_no_axe_violations
    end
    assert_selector "turbo-frame#memory_cost a[target=_blank][href='#{ANTHROPIC}']", text: "a página do provedor"
    assert_no_text "Content missing"
  end

  test "says the server did not answer, then all-local zero, each in the card and never as the other" do
    visit "/configuracoes/memoria"
    assert_selector "turbo-frame#memory_cost [data-cost-state=measured] [data-cost-total]", text: "US$ 0,30"

    stub_request(:any, SERVER).to_raise(Errno::ECONNREFUSED)
    visit "/configuracoes/memoria"
    within "turbo-frame#memory_cost [data-cost-state=unavailable]" do
      assert_selector "[data-cost-total]", text: "—"
      assert_text "O servidor de memória não respondeu: o custo do mês não foi lido."
      assert_no_selector "table"
      assert_no_axe_violations
    end

    MemorySetup.current.update!(mode: "embed")
    visit "/configuracoes/memoria"
    within "turbo-frame#memory_cost [data-cost-state=local]" do
      assert_selector "[data-cost-total]", text: "US$ 0,00"
      assert_text "Tudo o que a memória usa roda nesta máquina: o custo fica em zero."
      assert_text "Nada sai desta máquina: o custo fica em zero."
      assert_no_axe_violations
    end
  end

  test "keeps the figure to the machine's zone at the month's edge" do
    travel_to Time.new(2026, 12, 31, 23, 59, 0, "-03:00")
    visit "/configuracoes/memoria"
    assert_selector "turbo-frame#memory_cost [data-cost-state=measured] [data-cost-total]", text: "US$ 0,30"

    travel_to Time.new(2027, 1, 1, 0, 1, 0, "-03:00")
    visit "/configuracoes/memoria"
    assert_selector "turbo-frame#memory_cost [data-cost-state=measured]" do
      assert_text "janeiro de 2027 · 0 chamadas"
      assert_text "Nenhuma chamada registrada neste mês."
    end
  end
end

# The card at a phone's width (E-21): the rows scroll inside their own region, nothing runs off the side.
class MemoryCostMobileTest < MobileSystemTestCase
  include MachineZone

  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  setup do
    reduce_motion
    travel_to Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
    extensions(:hindsight).update!(enabled: true)
    fake = FakeHindsight.new
    fake.record_llm_requests("brain", [
      { operation: "retain", scope: nil, model: "claude-haiku-5-5", status: "success", started_at: "2026-12-14T10:00:00+00:00", input_tokens: 1_250_000, output_tokens: 340_000 }
    ])
    stub_request(:any, SERVER).to_rack(fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows the card whole, the table scrolling inside its own region" do
    visit "/configuracoes/memoria"

    assert_selector "turbo-frame#memory_cost [data-cost-state=measured] tr[data-cost-row=llm]", text: "claude-haiku-5-5"
    assert_selector "turbo-frame#memory_cost [data-cost-total]", text: "US$ 0,30"
    assert_operator find("turbo-frame#memory_cost [role=region]").rect.width, :<=, 390, "the table's region fits the phone"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations
  end
end
