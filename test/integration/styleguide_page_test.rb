require "test_helper"

# The development-only styleguide (P2-01, ui-style.md): every component in one catalogue with an index, the owner's
# pick C. Production has no route to it (test/static/dev_routes_test.rb).
class StyleguidePageTest < ActionDispatch::IntegrationTest
  SECTIONS = %w[cores tipografia botoes chips campos tabela lista abas dialogo portoes alertas cartoes numeros progresso teclas
    icones avisos vazio job].freeze

  test "asks for the owner's session" do
    get styleguide_path

    assert_response :unauthorized
  end

  test "lists every section in the index and renders each in its own card" do
    sign_in_as_owner
    get styleguide_path

    assert_response :success
    assert_select "h1", count: 1, text: "Estilos"
    assert_select "nav[aria-label=?] a", "Índice dos componentes", count: SECTIONS.size do |links|
      assert_equal SECTIONS.map { "##{it}" }, links.map { it["href"] }
    end
    SECTIONS.each { assert_select ".card section##{it} > h2", count: 1 }
    assert_select ".card section", count: SECTIONS.size
  end

  test "follows the system's colour scheme, one theme at a time" do
    sign_in_as_owner
    get styleguide_path

    assert_select "html[data-theme]", count: 0
    assert_select "[data-theme]", count: 0
  end

  test "shows every pt-BR section title from the locale" do
    sign_in_as_owner
    get styleguide_path

    I18n.t("styleguides.show.sections").each_value { assert_select "section > h2", text: it }
    assert_select "#avisos button[popovertarget]:not([popovertargetaction=hide])", count: 2
    assert_select "#dialogo button[commandfor][command=show-modal]", count: 1
    assert_select "#portoes tr[data-gate-row] button[commandfor][command=show-modal]", count: 5
    Gate::KINDS.each { assert_select "dialog#portao-#{it.dasherize}[data-gate=#{it}]:not([data-controller])", count: 1 }
  end

  test "renders the code chip and the vendored icons" do
    sign_in_as_owner
    get styleguide_path

    assert_select "#chips a.b-code", text: "DEC-0012"
    assert_select "#icones svg[aria-hidden=true]", count: 4
  end

  test "runs no script the CSP has not allowed" do
    sign_in_as_owner
    get styleguide_path

    assert_select "script:not([src]):not([type=importmap])" do |scripts|
      scripts.each { assert it["nonce"].present?, "inline script without the CSP nonce: #{it}" }
    end
    assert_no_match(/\son[a-z]+=/i, response.body)
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
