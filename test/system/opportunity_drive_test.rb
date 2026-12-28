require "application_system_test_case"

# Pastas no Drive in a real browser (P6-06a, the owner's pick B of `drive-pastas`): the root chosen with r, a card for each folder that waits
# for his yes, the yes by its button or by p and t on the opportunity's own page, and what stands there after. Axe in both themes. The agent and
# the Drive are fake.
module DriveFolders
  extend ActiveSupport::Concern
  include FakeDrive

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

    def run_the_send = Run.where(kind: "folder_send").last.execute_now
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
    assert_selector "[data-folder-sending]", text: "O seu agente está com um pedido de pasta."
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
    assert_selector "[data-folders-sync=on] [data-folders-sync-next]", text: "Faltam"
    assert_selector "[data-folder='OPP-0091'] [data-folder-next]"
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
  end

  private
    def assert_inside(width)
      wide = page.evaluate_script(<<~JS)
        Math.max(document.documentElement.scrollWidth, ...[ ...document.querySelectorAll("main .card, dialog[open] .modal-box") ].map((box) => innerWidth + box.scrollWidth - box.clientWidth))
      JS
      assert_operator wide, :<=, width
    end
end
