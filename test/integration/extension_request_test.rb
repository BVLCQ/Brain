require "test_helper"

# Criar com seu agente (spec/11 §10, P7-04; the owner's pick A of `ext-criar`): the four steps in their order, the request he hands his
# agent, and no command on screen (L-07).
class ExtensionRequestTest < ActionDispatch::IntegrationTest
  setup { get dev_session_path }

  test "opens from Extensões, by its button and its key" do
    get settings_extensions_path

    assert_select "a[href=?][aria-keyshortcuts=n]", settings_extension_request_path, text: "Criar com seu agente"
  end

  test "shows the four steps in order, the first the one he is at, with the request ready to change and to copy" do
    get settings_extension_request_path

    assert_response :success
    assert_equal [ "1. Peça ao seu agente", "2. Validação", "3. Prévia", "4. Instalar ou publicar" ], css_select("ol > li h2").map { it.text.strip }
    assert_select "li[aria-current=step]", count: 1
    assert_select "li[aria-current=step] textarea:not([readonly])[data-clipboard-target=source]", text: /skill brain-extension.*fornadas da padaria/m
    assert_select "button[data-action~='clipboard#copy'][aria-keyshortcuts=c]", text: "Copiar o pedido"
    assert_select "[data-step=validate] li", count: 5
    assert_select "main form", count: 0
    assert_no_match(/brain3? extensions|--\w/, css_select("main").text)
  end

  test "says how he installs the folder himself, by the name the page has, on the page, in the skill and in the guide" do
    get settings_extensions_path
    form = css_select("#install-from h2").text
    get settings_extension_request_path

    [ css_select("main").text, Brain::SkillPack.find("brain-extension").body, Rails.root.join("app/mcp/resources/guides/extensions.md").read ].each do |text|
      assert_includes text.squish, "“#{form}”"
      assert_no_match(/próxima versão/, text)
    end
  end

  test "names a skill that Brain serves, and gives the same request as JSON" do
    get settings_extension_request_path(format: :json)

    request = response.parsed_body.dig("data", "request")
    assert Brain::SkillPack.find(request[/skill ([a-z-]+)/, 1])
  end
end
