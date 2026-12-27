require "test_helper"

# Which registered page an address is (spec/11 §3, P2-12): a page's own path, or one of its records at `<path>/<code>`.
# A page may sit under another one's address (Portfólio's Processos, `/portfolio/processos`, under `/portfolio`), and
# the longest root that holds the path wins, whatever order the extensions registered in.
class ExtensionPageTest < ActiveSupport::TestCase
  setup do
    @official = Brain::Extensions.registry
  end

  teardown { Brain::Extensions.registry = @official }

  test "finds a page by its path and a record by its code under it" do
    use_pages "/portfolio" => "opportunities", "/portfolio/processos" => "processes"

    assert_equal [ "opportunities", nil ], found("/portfolio")
    assert_equal [ "opportunities", "OPP-0012" ], found("/portfolio/OPP-0012")
    assert_nil ExtensionPage.find("/portfolio/OPP-0012/extra")
    assert_nil ExtensionPage.find("/portfoliox")
  end

  test "gives a page under another page's address its own path and records, whichever registered first" do
    [ { "/portfolio" => "opportunities", "/portfolio/processos" => "processes" },
      { "/portfolio/processos" => "processes", "/portfolio" => "opportunities" } ].each do |pages|
      use_pages pages

      assert_equal [ "processes", nil ], found("/portfolio/processos")
      assert_equal [ "processes", "PROC-0091" ], found("/portfolio/processos/PROC-0091")
      assert_equal [ "opportunities", "processo" ], found("/portfolio/processo")
    end
  end

  test "routes the official Portfólio pages to their own extensions" do
    assert_equal [ "opportunities", "OPP-0091" ], found("/portfolio/OPP-0091")
    assert_equal [ "processes", "PROC-0091" ], found("/portfolio/processos/PROC-0091")
  end

  test "says where a record of an extension lives, by its code" do
    assert_equal "/foco/FOCUS-0901", ExtensionPage.record_path("FOCUS-0901")
    assert_nil ExtensionPage.record_path("TASK-0901")
    assert_nil ExtensionPage.record_path("marina-demo")
  end

  private
    def use_pages(pages)
      Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
        pages.each do |path, extension|
          registry.register(:page, extension:, key: extension, path:, title: "#{extension}.title", template: "#{extension}/pages/show", with: nil)
        end
      end
    end

    def found(path)
      ExtensionPage.find(path)&.then { [ it.entry.extension, it.id ] }
    end
end
