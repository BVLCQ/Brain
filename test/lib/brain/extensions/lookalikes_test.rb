require "test_helper"

# The records of an extension too like one about to be made (P4-19): what `opportunities` refuses by, and any extension may.
class Brain::Extensions::LookalikesTest < ActiveSupport::TestCase
  OPEN = [
    { code: "OPP-0001", title: "Encomendas de bolo pelo site", status: "ideia" }, { code: "OPP-0002", title: "Forno a lenha no salão", status: "em-espera" },
    { code: "OPP-0003", title: "Encomendas pelo site", status: "triagem" }
  ].freeze
  TITLES = [ *OPEN.pluck(:title), "Balança ligada ao caderno", "Totem na calçada", "Etiquetas na vitrine" ].freeze
  WORDS = "opportunities.duplicates"

  test "refuses a title too like others, the best first, each with its score and why" do
    error = assert_raises(Brain::Error::DuplicateSuspected) { refuse("encomenda pelo SITE", as: :agent) }

    assert_equal %w[ OPP-0003 OPP-0001 ], error.details[:candidates].pluck(:code)
    assert_equal %i[ code title status score why ], error.details[:candidates].first.keys
    assert_equal [ 1.0, 0.67 ], error.details[:candidates].pluck(:score)
    assert_match(/OPP-0003 \(triagem\) · Encomendas pelo site · 1\.00 \| OPP-0001/, error.message)
  end

  test "lets by a title like none, one of no telling word, and any when nothing is open" do
    assert_equal [], refuse("Massa madre na câmara fria", as: :agent)
    assert_equal [], refuse("de para com", as: :agent)
    assert_equal [], acting_as(:agent) { Brain::Extensions::Lookalikes.refuse("Encomendas pelo site", among: [], titles: TITLES, words: WORDS) }
  end

  test "answers those judged that are alike, and refuses by the rest" do
    assert_equal %w[ OPP-0003 OPP-0001 ], refuse("Encomendas pelo site", as: :agent, judged: %w[ OPP-0001 OPP-0002 OPP-0003 ])

    error = assert_raises(Brain::Error::DuplicateSuspected) { refuse("Encomendas pelo site", as: :agent, judged: %w[ OPP-0002 OPP-0003 ]) }
    assert_equal %w[ OPP-0001 ], error.details[:candidates].pluck(:code)
  end

  test "names five at most, by code when they tie" do
    many = Array.new(8) { { code: "OPP-001#{7 - it}", title: "Encomendas pelo site", status: "ideia" } }
    error = assert_raises(Brain::Error::DuplicateSuspected) do
      acting_as(:agent) { Brain::Extensions::Lookalikes.refuse("Encomendas pelo site", among: many, titles: TITLES + many.pluck(:title), words: WORDS) }
    end

    assert_equal many.pluck(:code).sort.first(5), error.details[:candidates].pluck(:code)
  end

  test "tells the owner by code and title alone, and an agent relaying him of the param" do
    himself = assert_raises(Brain::Error::DuplicateSuspected) { refuse("Encomendas pelo site", as: :owner) }
    relayed = assert_raises(Brain::Error::DuplicateSuspected) { refuse("Encomendas pelo site", as: :relay) }

    assert_match(/OPP-0003 · Encomendas pelo site \| OPP-0001 · Encomendas de bolo pelo site\./, himself.message)
    assert_no_match(/not_duplicate_of|\d\.\d\d/, himself.message)
    assert_match(/not_duplicate_of/, relayed.message)
  end

  private
    def refuse(title, as:, **judged)
      acting_as(as) { Brain::Extensions::Lookalikes.refuse(title, among: OPEN, titles: TITLES, words: WORDS, **judged) }
    end
end
