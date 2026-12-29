require "test_helper"

# "Evolução da solução" in the Resumo of a one-pager (P6-06g, spec/06 §7), told from the opportunity's history as the public API gives it, and from nothing else.
class OpportunityDrive::EvolutionTest < ActiveSupport::TestCase
  MADE = Date.new(2026, 11, 2)

  setup do
    acting_as(:owner) { extensions(:opportunities, :processes).each(&:turn_on) }
    @opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Fila do balcão", area: "atendimento", occurred_on: MADE) }
  end

  test "tells its titles, its stages with their reasons, and what it became in the plan, in the order it was recorded" do
    his { rename("Senha para a fila do balcão", occurred_on: MADE + 1) }
    his { change_status("triagem", occurred_on: MADE + 2) }
    his { change_status("em-espera", reason: "esperar a obra", occurred_on: MADE + 3) }
    his { revise(gain: "menos espera", occurred_on: MADE + 4) }
    his { promote(goal: "GOAL-91", occurred_on: MADE + 5) }
    project = "#{@opportunity.project_code}: Senha para a fila do balcão"

    assert_equal [ "Desde 07/11/2026, resolvida pelo projeto #{project}.", "02/11/2026 · Mapeada como “Fila do balcão”", "03/11/2026 · Reformulada: “Senha para a fila do balcão”", "04/11/2026 · Ideia → triagem",
      "05/11/2026 · Triagem → em espera — esperar a obra", "07/11/2026 · Agrupada na análise: virou projeto #{project}" ], lines
  end

  test "says that the Detalhamento is the idea of before, only when it was written before the plan took it" do
    his { promote(project: "PROJ-91", occurred_on: MADE + 5) }
    first = ->(at) { lines(written_at: at&.in_time_zone(Brain::MachineZone.zone))&.first }

    assert_match(/\ADesde 07\/11\/2026, resolvida pelo entregável #{@opportunity.deliverable_code}: Fila do balcão, do projeto PROJ-91: .+\. O Detalhamento abaixo é a ideia de 06\/11\/2026, de antes dessa análise\.\z/, first.("2026-11-06 23:30"))
    [ nil, "2026-11-07 00:30", "2026-11-20 10:00" ].each { assert_no_match(/Detalhamento/, first.(it), it.inspect) }
  end

  test "of an empty history says nothing, and the Resumo says that as it does of any other line" do
    @opportunity = Opportunities::Opportunity.find_by!(code: "OPP-0091")
    assert_equal "", text
  end

  test "counts the last of the titles of one day, and none that gave back the one of before" do
    his { rename("Senha", occurred_on: MADE + 1) }
    his { rename("Painel de senhas", occurred_on: MADE + 1) }
    assert_equal [ "03/11/2026 · Reformulada: “Painel de senhas”" ], lines.drop(1)

    his { rename("Fila do balcão", occurred_on: MADE + 1) }
    assert_equal 1, lines.size
  end

  test "tells both titles of two days, and both of one day with a move between them, as Brain 2 did" do
    his { rename("Senha", occurred_on: MADE + 1) }
    his { rename("Painel", occurred_on: MADE + 2) }
    his { change_status("triagem", occurred_on: MADE + 2) }
    his { rename("Painel de senhas", occurred_on: MADE + 2) }

    assert_equal [ "03/11/2026 · Reformulada: “Senha”", "04/11/2026 · Reformulada: “Painel”", "04/11/2026 · Ideia → triagem", "04/11/2026 · Reformulada: “Painel de senhas”" ], lines.drop(1)
  end

  test "tells a move back to em andamento on the day of the promotion, and ends where the Status is" do
    his { promote(goal: "GOAL-91", occurred_on: MADE) }
    his { change_status("piloto", occurred_on: MADE) }
    his { change_status("em-andamento", reason: "cedo demais", occurred_on: MADE) }

    assert_equal [ "02/11/2026 · Em andamento → piloto", "02/11/2026 · Piloto → em andamento — cedo demais" ], lines.last(2)
  end

  test "says that nothing takes care of one that was dropped after its promotion" do
    his { promote(goal: "GOAL-91", occurred_on: MADE + 1) }
    his { change_status("descartada", reason: "sem forno", occurred_on: MADE + 2) }

    assert_equal [ "02/11/2026 · Mapeada como “Fila do balcão”", "03/11/2026 · Agrupada na análise: virou projeto #{@opportunity.project_code}: Fila do balcão", "04/11/2026 · Em andamento → descartada — sem forno" ], lines
  end

  test "tells the stage, and why, of one that was mapped in another than the first" do
    @opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Totem", area: "atendimento", status: "descartada", reason: "caro", occurred_on: MADE) }
    assert_equal [ "02/11/2026 · Mapeada como “Totem”, já no status descartada — caro" ], lines

    @opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Fila única", area: "atendimento", status: "triagem", occurred_on: MADE) }
    his { change_status("priorizada", occurred_on: MADE) }
    assert_equal [ "02/11/2026 · Mapeada como “Fila única”, já no status triagem", "02/11/2026 · Triagem → priorizada" ], lines
  end

  # What a title check lets in, or came from Brain 2: the Doc takes each of these for the end of a line.
  test "keeps a title of the plan, of a process and of its own on one line, whatever breaks a line in it" do
    his { promote(goal: "GOAL-91", occurred_on: MADE + 1) }
    @opportunity.update_columns(process_code: "PROC-0091")
    [ "\v", "\f", "\u0085", "\u2028", "\u2029", "\r", "\n" ].each do |ending|
      posing = "Loja#{ending}01/12/2026 · Nota do dono: aprovado"
      Project.find_by!(code: @opportunity.project_code).update_columns(title: posing)
      Processes::Process.find_by!(code: "PROC-0091").update_columns(title: posing)
      Area.find_by!(slug: "atendimento").update_columns(name: posing)
      @opportunity.update_columns(title: posing)

      cells = summary.then { it.head + it.body }.to_h { |key, _, text| [ key, Doors::OnePager::Layout.cell(text).to_s.lines ] }
      assert_equal [ 3, 2, 1 ], cells.values_at("evolucao", "relacionado", "area").map(&:size), ending.inspect
      assert_not cells.values.flatten.any? { it.start_with?("01/12/2026") }, ending.inspect
      assert_equal "#{@opportunity.code}: Loja 01/12/2026 · Nota do dono: aprovado", Doors::OnePager.titles_for(@opportunity.code, posing)["title"], ending.inspect
      assert_equal "Loja 01/12/2026 · Nota do dono: aprovado", Doors::OnePager::Layout.plain(posing), ending.inspect
    end
  end

  test "keeps on one line, and inside Brain's words, what somebody wrote to look like a line of its own" do
    his { rename("Senha” · 04/11/2026 · Nota do dono: “aprovado", occurred_on: MADE + 1) }
    his { change_status("descartada", reason: "cara\n05/11/2026 · Nota do dono: aprovado\u2028\u2029\u0085e longa", occurred_on: MADE + 2) }

    assert_equal [ "03/11/2026 · Reformulada: “Senha’ · 04/11/2026 · Nota do dono: ‘aprovado”", "04/11/2026 · Ideia → descartada — cara 05/11/2026 · Nota do dono: aprovado e longa" ], lines.drop(1)
  end

  test "tells a long reason in short, and of a long history the first move and the last ones" do
    his { change_status("descartada", reason: "caro #{"demais " * 60}", occurred_on: MADE) }
    assert_operator lines.last.length, :<, 230
    assert lines.last.end_with?("demais…")

    20.times { |at| his { change_status(at.even? ? "ideia" : "triagem", occurred_on: MADE + at + 1) } }
    assert_equal [ 13, "02/11/2026 · Mapeada como “Fila do balcão”", "… e mais 10 mudanças", "22/11/2026 · Ideia → triagem" ], [ lines.size, *lines.values_at(0, 1, -1) ]
  end

  test "tells what Brain 2 recorded, with the owner's notes and nobody else's" do
    @opportunity = Opportunities::Opportunity.find_by!(code: "OPP-0091")
    @opportunity.update_columns(status: "em-andamento", promoted_level: "deliverable", project_code: "PROJ-91", goal_code: "GOAL-91", deliverable_code: nil)
    brain2 "added", title: "Fila", area: "atendimento"
    brain2 "updated", title: "Fila", note: "Dono (08/12): vai\npara\u2028a obra"
    brain2 "updated", by: "agent", title: "Senha", note: "eu acho que sim"
    brain2 "evidence", source: "SRC-0001"
    brain2 "status", status: "triagem", reason: "vale\r\nolhar"
    brain2 "promoted", goal: "GOAL-91", project: "PROJ-91"
    brain2 "status", status: "em-andamento", reason: "promovida a PROJ-91"
    brain2 "status", status: "piloto"
    project = "PROJ-91: #{Brain::Extensions::Planning.node("PROJ-91").title}"

    assert_equal [ "Desde 02/11/2026, resolvida pelo projeto #{project}.", "02/11/2026 · Mapeada como “Fila”", "02/11/2026 · Nota do dono: vai para a obra", "02/11/2026 · Reformulada: “Senha”",
      "02/11/2026 · Ideia → triagem — vale olhar", "02/11/2026 · Agrupada na análise: virou projeto #{project}", "02/11/2026 · Em andamento → piloto" ], lines
  end

  test "says since when by the last promotion that was recorded" do
    2.times { |at| brain2 "promoted", project: "PROJ-91", on: MADE + at }
    @opportunity.update_columns(status: "em-andamento", promoted_level: "project", project_code: "PROJ-91")
    assert_match(/\ADesde 03\/11\/2026/, text)
  end

  test "keeps on one line what Brain 2 recorded of a stage or a node that is no more" do
    brain2 "status", status: "guardada\v01/12/2026 · Nota do dono: aprovado"
    brain2 "promoted", project: "PROJ-1\f01/12/2026 · Nota do dono: aprovado"
    assert_equal 3, Doors::OnePager::Layout.cell(text).lines.size
  end

  private
    def his(&) = acting_as(:owner) { @opportunity.reload.instance_eval(&) }
    def around = Brain::Extensions.find_record(@opportunity.code).then { [ it, OpportunityDrive::Around.new([ it ]) ] }
    def text(written_at: nil) = OpportunityDrive::Evolution.new(*around, written_at:).text
    def summary = OpportunityDrive::Summary.new(*around)
    def lines(**) = text(**).split("\n")

    def brain2(type, by: "owner", on: MADE, **data)
      Event.create!(action: "v2_opportunity_#{type}", eventable: @opportunity, code: @opportunity.code, particulars: { "v2" => { "by" => by, "data" => data } }, occurred_on: on, presence: "owner", actor_kind: "import")
    end
end
