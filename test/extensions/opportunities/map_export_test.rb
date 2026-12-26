require "test_helper"

# The map as a file (K-05, P6-03e): what it says, what it leaves out and says so, and that nothing in a name can break it.
class Opportunities::MapExportTest < ActiveSupport::TestCase
  include DiskFixtures, MapExportFixtures

  setup do
    turn_on_the_portfolio
    @encomendas, @levain = opportunities_opportunities(:encomendas), opportunities_opportunities(:levain_automatico)
  end

  test "writes every number computed, with the day, and the codes in the sources alone" do
    acting_as(:owner) do
      @encomendas.revise(goal: "GOAL-91", hours_saved: 4.5)
      @encomendas.rate(impact: 5, confidence: 4, ease: 2)
    end
    export = export_map
    text = text_of(export)

    assert_includes text, "# Mapa de oportunidades\n\nExportado em #{export.exported_on.strftime("%d/%m/%Y")}. Mostra como estava nesse dia."
    assert_includes text, "- Oportunidades: 2, com ganho declarado de 4,5 horas por mês\n- Processos ativos: 2, que tomam 27 horas por mês"
    assert_includes rows(text), [ "Atendimento", "sem processo ativo", "Encomendas de Natal por mensagem", "Triagem", "Primeiro ponto sem sustos", "40", "4,5" ]
    assert_includes rows(text), [ "Produção", "Alimentar o levain", "Lembrete automático do levain", "Priorizada", "sem objetivo", "não confirmado", "não informado" ]
    assert_includes rows(text), [ "Produção", "Alimentar o levain", "21", "1" ]
    said, sources = text.split("## Fontes")
    assert_no_match(/(?:OPP|PROC|GOAL)-\d/, said)
    assert_equal %w[ GOAL-91 OPP-0091 OPP-0092 PROC-0091 PROC-0092 ], sources.scan(/^- ([A-Z]+-\d+):/).flatten.sort
    assert_equal text, map_place("md").read
    assert_includes map_place("html").read, "Lembrete automático do levain"
  end

  test "leaves out what was discarded, unconfirmed, retired or only his to read, and says how many" do
    acting_as(:owner) do
      @encomendas.change_status("descartada", reason: "o balcão resolveu com um caderno")
      processes_processes(:levain).retire(reason: "o forno novo lembra sozinho")
    end
    text = text_of(export_map)

    assert_no_match(/Encomendas de Natal|OPP-0091|Alimentar o levain|PROC-0091|caderno|passa do ponto|marina/i, text)
    [ "Oportunidades descartadas: 1", "Notas de ICE sugeridas e ainda não confirmadas: 1", "Processos aposentados: 1" ].each { assert_includes text, "- #{it}\n" }
    assert_includes text, "O que ficou de fora"
    assert_includes rows(text).map(&:second), "sem processo ativo"
  end

  test "names the active process of another area, and counts it there with its own" do
    across
    text = text_of(export_map)

    assert_includes rows(text).map { it.first(3) }, [ "Atendimento", "Alimentar o levain", "Encomendas de Natal por mensagem" ]
    assert_includes rows(text), [ "Produção", "Alimentar o levain", "21", "2" ]
    assert_no_match "sem processo ativo", text
  end

  test "groups an opportunity once, under its active process wherever it is, and with no process once that one is retired" do
    across
    grouped = -> { Opportunities::Map.new.areas.to_h { |area| [ area.slug, [ area.processes.flat_map(&:opportunities), area.loose.map(&:id), area.elsewhere.map(&:id) ] ] } }
    assert_equal({ "producao" => [ %w[ OPP-0091 OPP-0092 ], [], [] ], "atendimento" => [ [], [], %w[ OPP-0091 ] ], "financeiro" => [ [], [], [] ] }, grouped.call)

    acting_as(:owner) { processes_processes(:levain).retire(reason: "o forno novo lembra sozinho") }
    assert_equal({ "producao" => [ [], %w[ OPP-0092 ], [] ], "atendimento" => [ [], %w[ OPP-0091 ], [] ], "financeiro" => [ [], [], [] ] }, grouped.call)
  end

  test "tells an opportunity never rated from one whose score waits for him, and counts the second alone" do
    text = text_of(export_map)

    assert_equal({ "Encomendas de Natal por mensagem" => "sem ICE", "Lembrete automático do levain" => "não confirmado" }, rows(text).select { it.size == 7 }.drop(2).to_h { [ it[2], it[5] ] })
    assert_includes text, "- Notas de ICE sugeridas e ainda não confirmadas: 1\n"
  end

  test "says nothing of processes while their extension is off" do
    acting_as(:owner) { extensions(:processes).turn_off }

    assert_no_match(/processo|PROC-/i, text_of(export_map))
  end

  test "writes a map with nothing, with one and with hundreds, in as many reads" do
    Opportunities::Opportunity.delete_all
    assert_includes text_of(export_map), "Nenhuma oportunidade a mostrar."

    add 1
    one = queries_in { Opportunities::MapExport.call }
    add 400
    text = nil
    assert_equal one, queries_in { text = Export::Markdown.new(Opportunities::MapExport.call).to_s }
    assert_includes text, "- Oportunidades: 401,"
    assert_equal 401, rows(text).count { it[2].to_s.start_with?("Fornada") }
    assert_equal 401, export_map.kept_text("md").force_encoding("UTF-8").scan(/^- OPP-/).size
  end

  test "keeps a name with markup, pipes, quotes and odd line breaks one cell of text" do
    @levain.update_columns(title: %(<script>alert(1)</script> a|b "c" [d](https://x.example) OPP-0091 e\u2028f\u2029g\u0085h\u202Ei))
    text = text_of(export_map)

    row = text.lines.find { it.include?("a\\|b") }
    assert_equal 7, row.gsub("\\|", "").count("|") - 1
    assert_includes row, "e f g h"
    assert_includes row, "Encomendas de Natal por mensagem"
    assert_no_match(/[\u2028\u2029\u0085\u202E]|<script>|OPP-0091/, row)
    page = Nokogiri::HTML5(map_place("html").read)
    assert_equal 2, page.css("script").size
    assert page.css("td").any? { it.text.include?(%(a|b "c")) }
  end

  test "writes the same for the owner and a relay, and never for an agent alone or unattended" do
    texts = %i[ owner relay ].map { text_of(export_map(as: it)) }
    assert_equal 1, texts.uniq.size

    %i[ agent unattended ].each { |who| assert_raises(Brain::Error) { export_map(as: who) } }
    assert_equal 2, Export.count
  end

  test "stays his and readable with the extension off, and is refused anew" do
    export = export_map(drive: FakeDocs::LINK)
    was = text_of(export)
    assert_equal false, fresh(export).changed?
    acting_as(:owner) { @levain.revise(hours_saved: 2) }
    assert_equal true, fresh(export).changed?

    acting_as(:owner) { extensions(:opportunities).turn_off }
    assert_nil fresh(export).changed?, "off is not a change of the record"
    assert_equal [ was, "Mapa de oportunidades", "Enviar ao Drive: Mapa de oportunidades" ], [ text_of(export), export.kind_title, export.review_item.title.plain ]
    assert_refused(:extension_off) { export_map }
    assert_no_match kind, assert_refused(:kind_unknown) { acting_as(:owner) { Export.write(kind: "bolo") } }.message[/Os que há agora.*/]
    undo(exported(export))
    assert_not map_place("md").exist?
  end

  private
    # The opportunity of Atendimento would improve a process of Produção.
    def across = acting_as(:owner) { @encomendas.revise(process: "PROC-0091") }

    def rows(text) = text.lines.grep(/\A\| /).map { |line| line.strip.delete_prefix("| ").delete_suffix(" |").split(" | ") }

    def add(count)
      last = Opportunities::Opportunity.maximum(:id).to_i
      Opportunities::Opportunity.insert_all!(Array.new(count) { |n| { code: "OPP-#{2000 + last + n}", title: "Fornada #{last + n}", area_slug: "producao", process_code: "PROC-0091", goal_code: "GOAL-91" } })
    end

    def queries_in(&)
      count = 0
      ActiveSupport::Notifications.subscribed(->(*, payload) { count += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }, "sql.active_record") { ActiveRecord::Base.uncached(&) }
      count
    end
end
