require "application_system_test_case"

# Pastas no Drive in a real browser (P6-06a, the owner's pick B of `drive-pastas`): the root chosen with r, a card for each folder that waits
# for his yes, the yes by its button or by p and t on the opportunity's own page, and what stands there after. Axe in both themes. The agent and
# the Drive are fake.
module DriveFolders
  extend ActiveSupport::Concern
  include FakeOnePagers

  included do
    setup do
      acting_as(:owner) { extensions(:opportunities).turn_on }
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    # A folder he made, one Brain made, one it does not know if it made, and two of another opportunity's.
    def every_state
      codes = Opportunities::Opportunity.where.not(status: %w[ entregue descartada ]).order(:code).pluck(:code)
      send_folder codes.first
      if codes.second
        self.dies = :after
        self.late = true
        send_folder codes.second
        self.dies, self.late = nil, false
      end
      codes
    end

    def send_folder(code)
      acting_as(:owner) { Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.make" }.call("code" => code) } }
      run_the_send
    end

    def run_the_send = Run.where(kind: %w[ folder_send page_send ]).last.execute_now

    # The one-pager of OPP-0091 with every line of its body edited by somebody, and its title out of place.
    def lines_of_his
      open_the_drive
      send_folder "OPP-0091"
      send_page "page_make", "detail" => "Um caderno de encomendas no balcão."
      body = docs.values.sole["body"]
      %w[ problema sugestao ganho prioridade ].each { body.type_in("brain:#{it}", "MEU ") }
      body.displace "brain:titulo"
      send_page "page_sync"
    end

    # A one-pager of a Brain that did not have the row.
    def lacks_a_row
      open_the_drive
      send_folder "OPP-0091" if folders.empty?
      without_the_rows("evolucao") { send_page "page_make", "detail" => "Um caderno de encomendas no balcão." }
    end

    def send_page(act, **body)
      acting_as(:owner) { Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.#{act}" }.call("code" => "OPP-0091", **body) } }
      run_the_send
    end
end

class OpportunityDriveTest < ApplicationSystemTestCase
  include DriveFolders

  test "chooses the root with r, makes a folder with his yes to it, and Desfazer puts it in the trash with another" do
    open_the_drive root: nil
    visit "/portfolio/pastas"
    assert_selector "[data-empty]", text: "Escolha a pasta de oportunidades"
    each_theme { assert_selector "[data-empty]" }

    find("main h1").click
    press "r"
    assert_selector "dialog[open] h2", text: "Pasta de oportunidades no Drive"
    assert_no_axe_violations
    fill_in "Endereço da pasta", with: "https://drive.google.com/drive/folders/#{FakeDrive::ROOT}"
    click_button "Usar esta pasta"
    assert_selector "[data-folder-root]", text: FakeDrive::ROOT
    assert_selector "[data-folder='OPP-0091'] [data-folder-payload]", text: "OPP-0091: Encomendas de Natal por mensagem"
    each_theme { assert_selector "[data-folder='OPP-0091']" }

    click_button "Criar a pasta de OPP-0091"
    approve "Criar a pasta", text: "a pasta #{FakeDrive::ROOT} do seu Drive, pelo agente Claude Code"
    assert_selector "[data-folder-sending]", text: "O seu agente está com um pedido seu no Drive."
    run_the_send
    assert_selector "[data-folder='OPP-0091'][data-folder-state=there]", text: "Criada pelo Brain."
    assert_equal 1, folders.size
    each_theme { assert_selector "[data-folder-state=there]" }

    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "p"
    approve "Criar a pasta", text: "OPP-0091"
    run_the_send
    assert_selector "[data-folder-last]", text: "O seu agente diz que a pasta está lá."
    assert_equal 1, folders.size

    find("main h1").click
    press "t"
    approve "Pôr na lixeira", text: "Põe na lixeira do Drive a pasta"
    run_the_send
    assert_selector "[data-folder='OPP-0091'][data-folder-state=none]"
    assert_empty folders
  end

  test "leaves a suggestion with s, whose text he reads before his yes, and looks at the ones that wait with c" do
    open_the_drive
    send_folder "OPP-0091"
    send_page "page_make", "detail" => "Um caderno de encomendas no balcão."
    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "s"
    assert_selector "dialog[open] h2", text: "Sugestão para o one-pager de OPP-0091"
    assert_no_axe_violations
    fill_in "Sugestão para o Detalhamento", with: "Reservar o forno às sextas"
    click_button "Ver o que vai"
    approve "Aprovar", text: "como sugestão" do
      assert_selector "[data-gate-payload] li", text: "Reservar o forno às sextas"
      assert_selector "[data-document-notes]", text: "É só uma sugestão"
    end
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_selector "[data-suggestion=waiting]", text: "Espera você no documento"
    each_theme { assert_selector "[data-suggestion=waiting]" }

    docs.values.sole["body"].refuse("Reservar o forno")
    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "c"
    approve "Aprovar", text: "o que foi feito das sugestões"
    run_the_send
    assert_selector "[data-one-pager-suggestions] [data-suggestion=missing]", text: "a última conferida não a achou"

    find("main h1").click
    press "c"
    approve "Aprovar", text: "o que foi feito das sugestões"
    run_the_send
    find("[data-one-pager-answered] summary", text: "1 sugestão já respondida").click
    assert_selector "[data-suggestion=refused]", text: "para o Brain, foi recusada"
  end

  test "writes a one-pager with o, whose whole text he reads before his yes, and Desfazer puts it in the trash with z" do
    open_the_drive
    send_folder "OPP-0091"
    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-one-pager=none]", text: "Nenhum ainda."
    find("main h1").click
    press "o"
    assert_selector "dialog[open] h2", text: "One-pager de OPP-0091"
    assert_no_axe_violations
    fill_in "Detalhamento", with: "## Proposta\nUm caderno de encomendas no balcão.\n- anotar na hora"
    click_button "Ver o que vai"
    approve "Criar o one-pager", text: "Problema: as encomendas de Natal chegam por telefone" do
      assert_selector "[data-gate-payload] li", text: "Um caderno de encomendas no balcão."
      assert_selector "[data-document-notes]", text: "One-pager — OPP-0091: Encomendas de Natal por mensagem"
    end
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_selector "[data-one-pager=there]", text: "Criado pelo Brain, com o texto que você aprovou."
    assert_match "anotar na hora", docs.values.sole["body"].text
    each_theme { assert_selector "[data-one-pager=there]" }

    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "z"
    approve "Pôr na lixeira", text: "Põe na lixeira do Drive o one-pager"
    run_the_send
    assert_selector "[data-one-pager=none]"
    assert_empty docs
  end

  test "puts with l the row a one-pager made before does not have, which he reads before his yes, and says why where it may not" do
    lacks_a_row
    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-one-pager-lacking]", text: "Falta no Resumo, que uma versão nova do Brain trouxe: Evolução da solução."
    each_theme { assert_selector "[data-one-pager-lacking]" }

    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "l"
    approve "Acrescentar as linhas", text: "Evolução da solução" do
      assert_selector "[data-gate-payload] li", text: "Abaixo de: Sugestão"
      assert_no_axe_violations
    end
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_no_selector "[data-one-pager-lacking]"
    assert_includes docs.values.sole["body"].ranges, "brain:evolucao"

    drive.delete docs.keys.sole
    lacks_a_row
    docs.values.sole["body"].type_at_end "Minha linha."
    send_page "page_add_rows"
    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-one-pager-lacking]", text: "escreva você a linha no documento"
    assert_no_button "Acrescentar ao Resumo do one-pager de OPP-0091 as linhas que faltam"
    assert_no_axe_violations
  end

  test "gives the folder the new name with n at one press, puts the one of before back with v, and over a name somebody gave n asks first" do
    open_the_drive
    send_folder "OPP-0091"
    was, now = "OPP-0091: Encomendas de Natal por mensagem", "OPP-0091: Encomendas de Páscoa"
    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: "OPP-0091").rename("Encomendas de Páscoa") }
    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-rename=brain] [data-rename-payload]", text: "de “#{was}” para “#{now}”"
    find("main h1").click
    press "n"
    assert_selector "[data-folder-sending]"
    assert_no_selector "dialog[open]"
    run_the_send
    assert_selector "[data-folder-last]", text: "O nome no Drive é o que você pediu."
    assert_equal now, folders.values.sole["name"]
    each_theme { assert_selector "[data-rename-back]" }

    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "v"
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_selector "[data-rename=brain]"
    assert_equal was, folders.values.sole["name"]

    # The page he has open is of another title by the time he presses.
    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: "OPP-0091").rename("Pães de Páscoa") }
    find("main h1").click
    press "n"
    assert_text "mudou desde que esta página foi mostrada"
    assert_selector "[data-rename-payload]", text: "Pães de Páscoa"
    assert_equal was, folders.values.sole["name"]

    named_by_somebody "OPP-0091: Natal da Marina-demo", "OPP-0091"
    find("main h1").click
    press "n"
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_selector "[data-rename=his]", text: "Natal da Marina-demo"
    each_theme { assert_selector "[data-rename=his]" }
    visit "/portfolio/pastas/OPP-0091"
    find("main h1").click
    press "n"
    approve "Trocar o nome", text: "de “OPP-0091: Natal da Marina-demo” para “OPP-0091: Pães de Páscoa”"
    run_the_send
    assert_selector "[data-folder-last]", text: "O nome no Drive é o que você pediu."
    assert_equal "OPP-0091: Pães de Páscoa", folders.values.sole["name"]
  end

  test "leaves a line that is his as it is by its button, from the keyboard, and asks about it again by another" do
    lines_of_his
    visit "/portfolio/pastas/OPP-0091"
    find_button("Deixar como está a linha Problema do Resumo de OPP-0091").send_keys :enter
    assert_selector "[data-one-pager-left] li", text: "Problema"
    assert_selector "[data-refocus-target=landing]:focus", text: "One-pager"
    assert_no_selector "[data-one-pager-apart] li", text: "Problema:"
    assert_selector "[data-one-pager-apart] li", text: "Sugestão:"
    each_theme { assert_selector "[data-one-pager-left] li", text: "Problema" }

    visit "/portfolio/pastas"
    find_button("Voltar a perguntar da linha Problema do Resumo de OPP-0091").send_keys :enter
    assert_selector "[data-one-pager-apart] li", text: "Problema:"
    assert_selector "[data-refocus-target=landing]:focus", text: "One-pager"
    assert_no_selector "[data-one-pager-left]"
  end

  test "says what nobody knows, and passes axe with every state on the page" do
    open_the_drive
    every_state
    each_theme do
      assert_selector "[data-folder-state=there]"
      assert_selector "[data-folder-state=unsure] [data-folder-note]", text: "não sabe se ela foi criada"
    end
  end

  test "lets Auto-sync make those that are missing with a, on a sheet that says what goes, and takes it back with x" do
    open_the_drive
    visit "/portfolio/pastas"
    find("main h1").click
    press "a"
    approve "Deixar criar", text: "sem perguntar a você"
    assert_selector "[data-folders-sync=on] [data-folders-sync-not-yet]", text: "ainda não libera o conector"
    assert_no_selector "[data-folder-next]"
    each_theme { assert_selector "[data-folders-sync=on]" }

    assert_equal "done", round.first
    visit "/portfolio/pastas"
    assert_selector "[data-folder='OPP-0091'][data-folder-state=there]", text: "Criada pelo Brain."

    find("main h1").click
    press "x"
    assert_selector "[data-folders-sync=ended] [data-folders-sync-ended=withdrawn]", text: "Você o retirou."
    each_theme { assert_selector "[data-folders-sync=ended] [data-command=drive-sync]" }
  end

  test "has its place in the menu only while the extension is on" do
    visit root_path
    assert_no_selector "a[href='/portfolio/pastas']", visible: :all
    open_the_drive
    visit "/portfolio/pastas"
    assert_selector "h1", text: "Pastas no Drive"
    assert_selector "a[href='/portfolio/pastas'][aria-current=page]", visible: :all
  end

  private
    def approve(submit, text:)
      within("dialog#gate-dialog[open][data-gate=exact_payload]") do
        assert_text text
        yield if block_given?
        assert_no_axe_violations
        click_on submit
      end
      assert_no_selector "dialog#gate-dialog[open]"
    end

    def each_theme
      %w[ dark light ].each do |scheme|
        emulate_color_scheme(scheme)
        visit "/portfolio/pastas"
        yield
        assert_no_axe_violations
      end
    end

    def press(*keys) = page.driver.browser.action.send_keys(*keys).perform
end

class OpportunityDriveMobileTest < MobileSystemTestCase
  include DriveFolders

  test "keeps every card, its words and its buttons inside the screen, at 390 and at 360 px, with the widest letters" do
    Opportunities::Opportunity.find_by!(code: "OPP-0091").update_columns(title: "Encomendas #{"antecipadas" * 5} de Natal pela administradora do condomínio")
    open_the_drive
    every_state
    acting_as(:owner) { Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.sync" }.call({}) } }
    visit "/portfolio/pastas"
    assert_selector "[data-folder-state=there]"
    assert_selector "[data-folder-payload]"
    assert_selector "[data-folders-sync=on]"
    assert_controls_in_reach "main"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    assert_no_axe_violations

    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-folder='OPP-0091']"
    assert_no_selector "main .b-keycap"
    click_button "Desfazer a pasta de OPP-0091"
    assert_selector "dialog#gate-dialog[open]"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    assert_no_axe_violations

    visit "/portfolio/pastas/OPP-0091"
    click_link "Escrever o one-pager de OPP-0091"
    fill_in "Detalhamento", with: "Encomendas #{"antecipadas" * 9}\n#{"Uma linha do Detalhamento. " * 30}"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    click_button "Ver o que vai"
    assert_selector "dialog#gate-dialog[open] [data-gate-payload]", text: "Uma linha do Detalhamento."
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    assert_no_axe_violations
  end

  test "keeps a suggestion, its form and what became of it inside the screen, at 390 and at 360 px, with the widest letters" do
    lines_of_his
    visit "/portfolio/pastas/OPP-0091"
    click_link "Deixar uma sugestão no one-pager de OPP-0091"
    fill_in "Sugestão para o Detalhamento", with: "Reservar o forno às sextas #{"antecipadas" * 9}"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    click_button "Ver o que vai"
    assert_selector "dialog#gate-dialog[open] [data-gate-payload]", text: "Reservar o forno"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    within("dialog#gate-dialog[open]") { click_on "Aprovar" }
    assert_selector "[data-folder-sending]"
    run_the_send
    assert_selector "[data-suggestion=waiting]"
    assert_controls_in_reach "main"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    assert_no_axe_violations
  end

  test "keeps the row that is lacking, its gate and why it may not go in inside the screen, at 390 and at 360 px, with the widest letters" do
    lacks_a_row
    visit "/portfolio/pastas/OPP-0091"
    assert_controls_in_reach "main"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    click_button "Acrescentar ao Resumo do one-pager de OPP-0091 as linhas que faltam"
    assert_selector "dialog#gate-dialog[open] [data-gate-payload]", text: "Abaixo de: Sugestão"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }

    docs.values.sole["body"].type_at_end "Minha linha."
    send_page "page_add_rows"
    visit "/portfolio/pastas/OPP-0091"
    assert_selector "[data-one-pager-lacking]", text: "não é mais o que o Brain deixou"
    at_phone_widths { |width| with_wide_letters { assert_inside width } }
    assert_no_axe_violations
  end

  test "keeps the lines that are his, and the ones he left, inside the screen, at 390 and at 360 px, with the widest letters" do
    Opportunities::Opportunity.find_by!(code: "OPP-0091").update_columns(problem: "Encomendas #{"antecipadas" * 9} que se perdem")
    lines_of_his
    visit "/portfolio/pastas/OPP-0091"
    click_button "Deixar como está a linha Sugestão do Resumo de OPP-0091"
    assert_selector "[data-one-pager-left] li", text: "Sugestão"
    assert_selector "[data-one-pager-apart] li", text: "Problema:"
    assert_controls_in_reach "main"
    at_phone_widths do |width|
      with_wide_letters do
        assert_inside width
        assert_operator page.evaluate_script("Math.max(...[ ...document.querySelectorAll('[data-one-pager] li, [data-one-pager] li button') ].map((it) => it.getBoundingClientRect().right)) - innerWidth"), :<=, 0
      end
    end
    assert_no_axe_violations
  end

  private
    def assert_inside(width)
      wide = page.evaluate_script(<<~JS)
        Math.max(document.documentElement.scrollWidth, ...[ ...document.querySelectorAll("main .card, dialog[open] .modal-box") ].map((box) => innerWidth + box.scrollWidth - box.clientWidth))
      JS
      assert_operator wide, :<=, width
    end
end
