require "test_helper"

# Which name Brain's MCP server has on this computer now, as the disk says it (P9-03b): the newest journal of the switch, and `brain3` whenever that does not say
# that his agents have the other.
class Brain::ServerNameTest < ActiveSupport::TestCase
  setup { @dir = Pathname(Dir.mktmpdir("brain-name-")) }
  teardown { FileUtils.rm_rf(@dir) }

  test "is brain from the moment the switch went through his agents until the way back began, by the newest journal" do
    assert_equal "brain3", now
    { {} => "brain3", { "switched_at" => "x" } => "brain3", { "agents_at" => "x" } => "brain", { "agents_at" => "x", "returned_at" => "y" } => "brain3" }.each do |data, expected|
      journal 1, JSON.generate(data)
      assert_equal expected, now, data
    end
    journal 9, JSON.generate("agents_at" => "x")
    journal 10, JSON.generate({})
    assert_equal "brain3", now, "10 comes after 9"
    journal 11, JSON.generate("agents_at" => "x")
    assert_equal "brain", now
  end

  test "the app's name follows its own moment of the journal, and not the agents'" do
    assert_equal "Brain 3", app
    { { "agents_at" => "x" } => "Brain 3", { "names_at" => "x" } => "Brain", { "names_at" => "x", "returned_at" => "y" } => "Brain 3" }.each do |data, expected|
      journal 1, JSON.generate(data)
      assert_equal expected, app, data
    end
  end

  test "a journal that does not read says nothing" do
    [ "{", "[]", "null", "\"x\"", "\xFF" ].each do |text|
      journal 1, text
      assert_equal [ "brain3", "Brain 3" ], [ now, app ], text
    end
  end

  private
    def now = Brain::ServerName.at(@dir)
    def app = Brain::AppName.at(@dir)
    def journal(number, text) = @dir.join("brain2-switch", number.to_s.rjust(4, "0")).tap(&:mkpath).join("journal.json").binwrite(text)
end
