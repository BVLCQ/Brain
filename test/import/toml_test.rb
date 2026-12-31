require "test_helper"

# The TOML of Brain 2's config files, read without a gem (P1-20, spec/09 §1): the subset brain.toml and watch.toml use,
# and a refusal for anything else, so a config is never read wrong.
class Brain2Import::TomlTest < ActiveSupport::TestCase
  test "reads tables, arrays of tables, strings, numbers, booleans and arrays over several lines" do
    toml = <<~TOML
      # comentário
      [owner]
      id = "voce" # o dono
      name = "Você \\u0028demo\\u0029"

      [work]
      days = [
        1, 2, # seg, ter
        6,
      ]
      lunch = 'sem\\escape'
      block = 1.5
      enabled = false

      [[source]]
      key = "gcal-agenda"
      "kind" = "gcal"

      [[source]]
      key = "slack-padaria"
      exclude = ["U0001", "U0002"]
      opts = { window = "1d", on = true }
    TOML

    assert_equal({ "owner" => { "id" => "voce", "name" => "Você (demo)" },
      "work" => { "days" => [ 1, 2, 6 ], "lunch" => "sem\\escape", "block" => 1.5, "enabled" => false },
      "source" => [ { "key" => "gcal-agenda", "kind" => "gcal" },
        { "key" => "slack-padaria", "exclude" => [ "U0001", "U0002" ], "opts" => { "window" => "1d", "on" => true } } ] }, Brain2Import::Toml.parse(toml))
  end

  test "keeps escaped line separators inside a string" do
    assert_equal "Fornada\u2028de pão\u2029às 5h\u0085", Brain2Import::Toml.parse('note = "Fornada\u2028de pão\u2029às 5h\u0085"')["note"]
  end

  test "refuses what is nested without end, in lists, tables and keys, and reads what a person nests" do
    [ "a = #{"[" * 50_000}", "a = #{"{ b = " * 50_000}", "#{"a." * 50_000}a = 1", "[#{"a." * 50_000}a]", "a = #{"[ { b.c = " * 20}" ].each do |text|
      assert_match "line 1", assert_raises(Brain2Import::Toml::Unreadable, text.first(12)) { Brain2Import::Toml.parse(text) }.message
    end
    assert_equal({ "a" => [ [ [ 1 ], [ 2 ] ], [ { "b" => { "c" => 3 } } ] ] }, Brain2Import::Toml.parse("a = [[[1], [2]], [{ b.c = 3 }]]"))
    assert_equal [ [ 1 ] ] * 100, Brain2Import::Toml.parse("a = [#{"[1]," * 100}]")["a"]
  end

  test "reads a long file with accents in a moment" do
    started = Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID)
    read = Brain2Import::Toml.parse((1..4_000).map { "k#{it} = \"pão de queijo da manhã\"\n" }.join)

    assert_equal [ 4_000, "pão de queijo da manhã" ], [ read.size, read["k4000"] ]
    assert_operator Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID) - started, :<, 1.5
  end

  test "refuses what it does not read, naming the line" do
    [ "a = \"\"\"\nvárias\nlinhas\"\"\"", "a = 1979-05-27", "a = 1\na = 2", "[a\nb = 1", "a = \"aberta" ].each do |text|
      assert_raises(Brain2Import::Toml::Unreadable, text) { Brain2Import::Toml.parse(text) }
    end
    assert_match "line 2", assert_raises(Brain2Import::Toml::Unreadable) { Brain2Import::Toml.parse("a = 1\nb = ?") }.message
  end

  test "refuses a character that is none, and a number past all counting, and reads accents whole" do
    [ "a = \"\\uD800\"", "a = \"\\UFFFFFFFF\"", "a = 1e999" ].each do |text|
      assert_raises(Brain2Import::Toml::Unreadable, text) { Brain2Import::Toml.parse(text) }
    end
    read = Brain2Import::Toml.parse("nome = \"Pão \\u00e9 \\U0001F35E\"\n'maçã' = 'ç'")

    assert_equal({ "nome" => "Pão é 🍞", "maçã" => "ç" }, read)
    assert read.flatten.all? { it.encoding == Encoding::UTF_8 }
  end
end
