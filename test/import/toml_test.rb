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

  test "refuses what it does not read, naming the line" do
    [ "a = \"\"\"\nvárias\nlinhas\"\"\"", "a = 1979-05-27", "a = 1\na = 2", "[a\nb = 1", "a = \"aberta" ].each do |text|
      assert_raises(Brain2Import::Toml::Unreadable, text) { Brain2Import::Toml.parse(text) }
    end
    assert_match "line 2", assert_raises(Brain2Import::Toml::Unreadable) { Brain2Import::Toml.parse("a = 1\nb = ?") }.message
  end
end
