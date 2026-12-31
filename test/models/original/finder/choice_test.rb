require "test_helper"

# What he chose, as the address says it (P3-17): the same address gives the same choice, whatever it says.
class Original::Finder::ChoiceTest < ActiveSupport::TestCase
  test "says in the address all that was chosen, and reads it back" do
    params = { aba: "todos", q: "forno a lenha", tipo: "meetings,slack", pessoa: "marina-demo", periodo: "2026-12", abre: "tipo", mostrar: 150 }
    choice = of(params.merge(mostrar: "150"))

    assert_equal params, choice.to_params
    assert_equal params, of(choice.to_params.transform_values(&:to_s)).to_params
    assert_equal({ aba: "todos" }, of({}).to_params)
  end

  test "adds and takes out a value of a filter, and keeps one period at a time" do
    choice = of(tipo: "meetings", periodo: "2026", mostrar: "150")

    assert_equal "meetings,slack", choice.toggle(:kind, "slack").to_params[:tipo]
    assert_nil choice.toggle(:kind, "meetings").to_params[:tipo]
    assert_equal "2026-12", choice.toggle(:period, "2026-12").to_params[:periodo]
    assert_nil choice.toggle(:kind, "slack").to_params[:mostrar], "another list starts from its first rows"
    assert_equal %w[ 2026 ], of(periodo: "2026,2025")[:period]
  end

  test "opens one filter at a time, closes the one that is open, and leaves the list as it is" do
    choice = of(q: "forno", mostrar: "100")

    assert_equal({ aba: "todos", q: "forno", abre: "pessoa", mostrar: 100 }, choice.opening(:person).to_params)
    assert_nil choice.opening(:person).opening(:person).open
    assert_equal 150, choice.showing_more.rows
  end

  test "counts as nothing said what is no text or no number" do
    [ { q: [ "a" ], tipo: { "0" => "slack" }, abre: [ "tipo" ], mostrar: [ "9" ] }, { q: " \u0000\u2028 ", tipo: ",,", abre: "id", mostrar: "muitos" } ].each do |params|
      assert_equal({ aba: "todos" }, of(params).to_params, params.inspect)
      assert_not of(params).any?
    end

    assert_equal Original::Finder::Choice::MOST_ROWS, of(mostrar: "9" * 400).rows
    assert_equal 50, of(mostrar: "-50").rows
    assert_equal 200, of(q: "é" * 900).query.length
    assert_equal 100, of(pessoa: (1..900).map { "p#{it}" }.join(","))[:person].size
  end

  private
    def of(params) = Original::Finder::Choice.of(params)
end
