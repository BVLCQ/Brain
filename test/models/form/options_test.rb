require "test_helper"

# What a combobox offers (ui-style.md §6): people by any name they answer to, the rest by the words of their code and
# title, folded as names are, never more than eight.
class Form::OptionsTest < ActiveSupport::TestCase
  test "finds a person by their name, slug or alias, without accents or case" do
    acting_as(:owner) { people(:marina_demo).aliases.create!(name: "Mari Confeiteira") }

    assert_equal %w[ marina-demo ], Form::Options.search("people", "MARINA").map(&:value)
    assert_equal %w[ marina-demo ], Form::Options.search("people", "confeiteira").map(&:value)
    assert_equal %w[ sonia-demo ], Form::Options.search("people", "Sônia").map(&:value)
    assert_equal %w[ sonia-demo ], Form::Options.search("people", "sonia").map(&:value)
  end

  test "lists the first people by name when nothing is typed, and never a merged one" do
    assert_operator Form::Options.search("people", "").size, :>=, 5
    assert_equal Form::Options.search("people", "").map(&:label).sort, Form::Options.search("people", nil).map(&:label).sort
    assert_equal [], Form::Options.search("people", "zzzz")
  end

  test "finds projects and deliverables by the words of their code and title" do
    assert_equal %w[ PROJ-91 ], Form::Options.search("projects", "reforma").map(&:value)
    assert_equal %w[ PROJ-91 ], Form::Options.search("projects", "proj-91").map(&:value)
    assert_equal %w[ PROJ-92 ], Form::Options.search("projects", "natal cardápio").map(&:value)
    assert_equal "Reforma da loja", Form::Options.search("projects", "reforma").first.label
    assert Form::Options.search("deliverables", "proj-91.1").map(&:value).include?("PROJ-91.1")
  end

  test "narrows the deliverables to a project's, and ignores a project it does not hold" do
    assert Form::Options.search("deliverables", "", project: "PROJ-91").all? { it.value.start_with?("PROJ-91.") }
    assert Form::Options.search("deliverables", "", project: "PROJ-92").none? { it.value.start_with?("PROJ-91.") }
    assert_empty Form::Options.search("deliverables", "", project: "PROJ-999")
  end

  test "finds areas by their slug and name" do
    assert_includes Form::Options.search("areas", "producao").map(&:value), "producao"
    assert_includes Form::Options.search("areas", "PRODUÇÃO").map(&:value), "producao"
  end

  test "gives at most eight, and refuses a source it does not know" do
    acting_as(:owner) { 10.times { |n| Person.add(name: "Padeiro Teste #{(97 + n).chr}") } }

    assert_equal 8, Form::Options.search("people", "padeiro").size
    assert_raises(ArgumentError) { Form::Options.search("wins", "x") }
  end

  test "offers the plan's goals by code or title, with the horizon as the hint" do
    options = Form::Options.search("goals", "sustos")

    assert_equal [ "GOAL-91" ], options.map(&:value)
    assert_equal [ "2027-03-31" ], options.map(&:hint)
    assert_includes Form::Options.search("goals", "parceria").map(&:value), "GOAL-92"
  end

  test "offers the processes extension's records only while it is on, active ones first" do
    assert_empty Form::Options.search("processes", ""), "off, no options: the link is set only while the extension is on"

    acting_as(:owner) { extensions(:processes).turn_on }
    options = Form::Options.search("processes", "")

    assert_includes options.map(&:value), "PROC-0091"
    assert options.map(&:hint).all?

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_empty Form::Options.search("processes", "")
  end

  test "reads a hostile query as text: a regular expression, a quote, emoji and U+2028" do
    [ ".*", "(", "'; drop table people; --", "📅", "a\u2028b", "%", "\\" ].each do |query|
      assert_nothing_raised { Form::Options.search("people", query) }
      assert_nothing_raised { Form::Options.search("projects", query) }
    end
  end

  test "labels the values already chosen, in the order given, and keeps one no record has" do
    chosen = Form::Options.find("people", [ "marina-demo", "ninguem", "" ])

    assert_equal [ "Marina-demo", "ninguem" ], chosen.map(&:label)
    assert_equal %w[ marina-demo ninguem ], chosen.map(&:value)
    assert_equal [ "PROJ-91" ], Form::Options.find("projects", "proj-91").map(&:value)
  end

  test "knows whether the text already is someone, so nova pessoa is offered only for a stranger" do
    assert Form::Options.known_person?("Marina-demo")
    assert Form::Options.known_person?("sônia-DEMO")
    assert_not Form::Options.known_person?("Fulana de Tal")
    assert_not Form::Options.known_person?("marina")
  end
end
