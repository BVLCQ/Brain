require "test_helper"
require "support/store_fixtures"
require "support/reading_package"

# That a package puts a button on his pages is told to him before it does (P7-02c, ADR-0030 item 70; R3): in the dialog of an install, on its
# own page, and in the one of an update that starts to, or that takes the button to another page.
class PageActsToldTest < ActionDispatch::IntegrationTest
  include StoreFixtures, DiskFixtures, ReadingPackage

  LIST_PAGE = "/configuracoes/extensoes"
  OFFERS = "#{LIST_PAGE}/de-fora"
  PERSON = "na página de cada pessoa"
  PROJECT = "na página de cada projeto"

  setup { get dev_session_path }

  test "the dialog of an install names the pages, and so does what it may do on its own page" do
    in_store do
      look his(%w[ person project ])
      assert_select "[data-store-box=runs] li[data-store-buttons]", text: "Põe um botão #{PERSON} e #{PROJECT}, que só age quando você aperta."
      press
      turn_it_on
      get "/fichas_demo"
      assert_select "[data-permissions] li", text: "Põe um botão #{PERSON} e #{PROJECT}"
    end
  end

  test "one that puts none says nothing of it" do
    in_store do
      look his([])
      assert_select "[data-store-box]", 4
      assert_select "[data-store-buttons]", 0
      press
      get LIST_PAGE
      assert_no_match "Põe um botão", response.body
    end
  end

  test "an update says when it starts to put one, puts one on another page, or puts one no more, and nothing of it waits for his yes" do
    in_store do
      look his([])
      press
      turn_it_on
      get "/pessoas/caio-demo"
      assert_select "[data-command=page-act]", 0

      update his(%w[ person ], version: "1.1.0")
      assert_select "[data-update-nothing-more]", 0
      assert_equal [ "pôr um botão #{PERSON}, que só age quando você aperta" ], css_select("[data-update-more] li").map { it.text.squish }
      press
      assert_redirected_to LIST_PAGE
      assert_equal "“Demo fichas_demo” atualizada. Ela continua ligada.", flash[:notice], "nothing is left to accept"
      get "/pessoas/caio-demo"
      assert_select "[data-command=page-act]", 1

      update his(%w[ project ], version: "1.2.0")
      assert_equal [ "pôr um botão #{PROJECT}, que só age quando você aperta" ], css_select("[data-update-more] li").map { it.text.squish }
      assert_equal [ "pôr um botão #{PERSON}" ], css_select("[data-update-less] li").map { it.text.squish }
      press

      update his(%w[ project ], version: "1.3.0")
      assert_select "[data-update-nothing-more]", 1
      assert_select "[data-update-more], [data-update-less]", 0
    end
  end

  test "an offer read by a Brain that did not ask of buttons yet still opens" do
    in_store do
      look his(%w[ person ])
      press
      facts = Extension::Offer.facts_of(Brain::Extensions.registry.packages["fichas_demo"])
      older = facts.merge("asks" => facts["asks"].except("pages"))
      difference = Extension::Difference.new(Extension.find_by!(name: "fichas_demo"), facts, older)
      assert_equal [ %w[ person ], false ], [ difference.less["pages"], difference.asks_more? ]
    end
  end

  test "one of the catalog is told by its entry, and is not installed when the entry does not say it" do
    in_store do
      entry = admit("fichas_demo") { package(%w[ person ]) }
      index(entry)
      confirm
      assert_select "[data-store-buttons]", 0
      press
      assert_equal I18n.t("extensions.refusals.install_differs"), flash[:alert]
      assert_not Extension.exists?(name: "fichas_demo")

      index(entry.merge("asks" => { **entry["asks"], "pages" => %w[ person ] }))
      confirm
      assert_select "[data-store-buttons]", text: "Põe um botão #{PERSON}, que só age quando você aperta."
      press
      assert Extension.exists?(name: "fichas_demo")
      get "#{LIST_PAGE}/loja"
      assert_select "[data-store-card=fichas_demo] [data-store-asks]", text: /um botão #{PERSON}/
    end
  end

  private
    def package(pages, version: "1.0.0")
      screens = pages.any? ? { **SCREENS, "pages" => pages.index_with("gerar") } : SCREENS
      write_reading(screens:, manifest: { "version" => version })
    end

    # The folder of his the package is in, as it is now.
    def his(...)
      here, @packages = @packages, @repositories.join("do dono").tap(&:mkpath)
      FileUtils.rm_rf(@packages.join("fichas_demo"))
      package(...)
    ensure
      @packages = here
    end

    def look(folder)
      post OFFERS, params: { extension_source: folder.to_s }
      follow_redirect!
      assert_response :success
    end

    def update(_folder)
      post OFFERS, params: { newer: "fichas_demo" }
      follow_redirect!
      assert_response :success
    end

    def index(entry)
      catalog_answers(entries: [ entry ])
      acting_as(:owner) { Extension::Catalog.read_now }
    end

    def confirm = get("#{LIST_PAGE}/fichas_demo/instalar/confirmar").then { assert_response :success }

    def press
      form = css_select("dialog form[method=post]").first
      post form["action"], params: form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }
    end

    def turn_it_on = acting_as(:owner) { Extension.turn_on("fichas_demo", reads: Extension::Activation.new("fichas_demo").reads) }
end
