require "test_helper"

# O que você quer usar on its page (spec/08 §4, P8-04c): the cards, what Continuar turned on in one toast with one Desfazer, and
# the dialogs of Extensões, which come back here.
class Setup::ExtensionChoicesPageTest < ActionDispatch::IntegrationTest
  include TestExtension

  PATH = "/configuracao/extensoes"

  setup do
    Extension.delete_all
    get dev_session_path
  end

  test "shows a card per extension, the suggested ones ticked, and nothing on before he continues" do
    get PATH

    assert_select "[data-extension-choice]", count: 12
    assert_equal %w[ hindsight google granola jira slack ], css_select("input[type=checkbox][checked]").map { it["value"] }
    assert_select "[data-requires-target=count]", text: "5"
    assert_select "[data-extension-choice=encomendas]", text: /Precisa de Fornadas \(marca junto\)/ do
      assert_select "input[data-requires-names=batches]"
    end
    assert_select "[data-extension-choice=batches]", text: /Liga com a porta .+ fechada/
    assert_select "main", text: /Memória some|Importar do Brain 2/, count: 0
    assert_empty Extension.on
    assert_no_broken_text
  end

  test "turns the choice on in one press, goes on to what comes next with it on, and one Desfazer takes it all back" do
    choose "encomendas", "processes"

    assert_redirected_to "/configuracao/conectores"
    assert_equal "batches", Setup.new.then { it.after(it.find("conectores")) }.key, "the step of one that just came on"
    assert_match(/\ALigadas: /, flash[:notice])
    assert_equal %w[ batches encomendas processes ], Extension.on.pluck(:name).sort
    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert_empty Extension.on

    get PATH
    assert_select "input[type=checkbox][checked]", count: 0
  end

  test "goes on with nothing chosen, says nothing, and never ticks for him again" do
    choose
    assert_redirected_to Setup.new.then { it.after(it.find("extensoes")) }&.path || "/"
    assert_nil flash[:notice]
    get PATH
    assert_select "input[type=checkbox][checked]", count: 0
    get activity_path
    assert_match(/scolheu na Configuração: nenhuma extensão/, response.body)
  end

  test "records what he ticked, though another tab turned it on first, and its undo leaves that one on" do
    acting_as(:owner) { Extension.turn_on("processes") }
    choose "processes"
    event = Event.where(action: "setup_extensions_chosen").sole
    assert_equal({ "ticked" => %w[ processes ], "titles" => %w[ Processos ] }, event.particulars)
    get activity_path
    assert_match(/scolheu na Configuração: Processos/, response.body)
    assert_no_match(/nenhuma extensão/, response.body)

    acting_as(:owner) { event.undo }
    assert Brain::Extensions.on?("processes")
    assert_empty Event.where(action: "setup_extensions_taken_back").sole.particulars, "it turned nothing off"
  end

  test "refuses what was not offered, with his other ticks kept" do
    choose "processes", "brain2_import"
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /não está nesta lista/
    assert_equal %w[ processes ], css_select("input[type=checkbox][checked]").map { it["value"] }
    assert_empty Extension.on
  end

  test "turns one off by the dialog alone, which comes back to the step and to nowhere else" do
    choose "processes"
    get PATH
    dialog = css_select("[data-extension-choice=processes] a[role=switch][aria-checked=true]").sole["href"]
    assert_equal new_settings_extension_deactivation_path("processes", return_to: PATH), dialog
    get dialog
    assert_select "dialog input[name=return_to][value='#{PATH}']"
    assert_select "dialog a[aria-keyshortcuts=Escape][href='#{PATH}']"

    post settings_extension_deactivation_path("processes"), params: { return_to: PATH }
    assert_redirected_to PATH
    [ "//evil.example.com#{PATH}", "/tarefas", "" ].each do |other|
      post settings_extension_deactivation_path("processes"), params: { return_to: other }
      assert_redirected_to settings_extensions_path, other
    end
  end

  test "sends to its own dialog the one that would take another's place" do
    choose "caderno"
    get PATH
    assert_select "[data-extension-choice=hindsight]", text: /pede uma confirmação/ do
      assert_select "a[role=switch][aria-checked=false][href=?]", new_settings_extension_activation_path("hindsight", return_to: PATH)
      assert_select "input", count: 0
    end
  end

  private
    def choose(*names)
      post PATH, params: { choices: { extensions: [ "", *names ] } }
    end
end
