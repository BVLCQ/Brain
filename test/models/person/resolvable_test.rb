require "test_helper"

# Brain 2's people.resolve and the CLI's _resolve_people (test_brain.py: PeopleTests, MineIsAlwaysTheBrainOwnerTests,
# LedgerTests::test_merge_duplicate_person).
class Person::ResolvableTest < ActiveSupport::TestCase
  test "resolves \"eu\" in any letter case to the owner" do
    [ "eu", "Eu", "EU", " éu ", "eu\u2028", "\u0085EU" ].each do |text|
      assert_equal people(:voce), Person.resolve(text), text.inspect
    end
  end

  test "passes a person through, as the one a merged person lives in" do
    merged = Person.create!(slug: "sonia-demo-2", name: "Sônia-demo Duplicada", merged_into: people(:sonia_demo))

    assert_equal people(:marina_demo), Person.resolve(people(:marina_demo))
    assert_equal people(:sonia_demo), Person.resolve(merged)
  end

  test "resolves an exact name, slug, alias or e-mail" do
    {
      "Marina-demo" => :marina_demo, "marina-demo" => :marina_demo, "Mari-demo" => :marina_demo,
      "marina-demo@example.com" => :marina_demo, "MARINA-DEMO@EXAMPLE.COM" => :marina_demo, "heitor-demo" => :heitor_demo
    }.each do |text, person|
      assert_equal people(person), Person.resolve(text), text
    end
  end

  test "folds accents, case and whitespace" do
    assert_equal people(:sonia_demo), Person.resolve("  SONIA-DEMO\u2029 contadora ")
  end

  test "drops a leading @" do
    assert_equal people(:marina_demo), Person.resolve("@marina-demo")
  end

  test "resolves when every word starts a word of one name" do
    assert_equal people(:marina_demo), Person.resolve("Marin")
    assert_equal people(:sonia_demo), Person.resolve("Sôn C.")
    assert_equal people(:heitor_demo), Person.resolve("heitor-d.")
  end

  test "refuses an ambiguous identity with the candidates" do
    error = assert_raises(Brain::Error::Ambiguous) { Person.resolve("Chef-demo") }

    assert_equal %w[ heitor-demo marina-demo ], error.details[:candidates].sort
    assert_includes error.message, "Chef-demo"
    assert_equal "ambiguous", error.to_h[:code]
  end

  test "refuses an ambiguous prefix with the candidates" do
    error = assert_raises(Brain::Error::Ambiguous) { Person.resolve("ch") }

    assert_equal %w[ heitor-demo marina-demo ], error.details[:candidates].sort
  end

  test "lists the candidates without guessing" do
    assert_equal [ people(:marina_demo) ], Person.candidates_for("marina-demo@example.com")
    assert_equal [ people(:heitor_demo), people(:marina_demo) ].sort_by(&:slug), Person.candidates_for("Chef-demo").sort_by(&:slug)
    assert_empty Person.candidates_for("ninguém")
  end

  test "refuses someone unknown as not found" do
    [ "ninguém", "", "   ", "@", "...", "marina-demo zzz" ].each do |text|
      error = assert_raises(Brain::Error::NotFound, text.inspect) { Person.resolve(text) }
      assert_equal "not_found", error.code
    end
  end

  test "prefers an exact slug over another person's alias" do
    people(:caio_demo).aliases.create!(name: "heitor-demo")

    assert_equal people(:heitor_demo), Person.resolve("heitor-demo")
  end

  test "resolves a merged person to the one who absorbed them" do
    Person.create!(slug: "marina-demo-2", name: "Marina-demo Duplicada", merged_into: people(:marina_demo))

    assert_equal people(:marina_demo), Person.resolve("Marina-demo Duplicada")
    assert_equal people(:marina_demo), Person.resolve("marina-demo-2")
    assert_equal [ people(:marina_demo) ], Person.candidates_for("marina-demo")
  end
end
