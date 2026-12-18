require "test_helper"

# The config folder a registration may name (spec/07 §6, Brain 2 2.68.0): typed by the owner, so judged before any run,
# probe or registration uses it.
class Harness::ConfigFolderTest < ActiveSupport::TestCase
  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-config-home"))
    @outside = File.realpath(Dir.mktmpdir("brain-config-outside"))
    @home = Harness::Home.new(@dir)
    FileUtils.mkdir_p(File.join(@dir, "contas/claude-trabalho"))
  end

  teardown { FileUtils.rm_rf([ @dir, @outside ]) }

  test "requires Brain's data folder, so the check against it is never skipped" do
    assert_raises(ArgumentError) { Harness::ConfigFolder.judge("~/contas/claude-trabalho", home: @home) }
    assert_raises(ArgumentError) { Harness::ConfigFolder.judge("~/contas/claude-trabalho", home: @home, data_dir: nil) }
  end

  test "takes nothing as the agent's default account" do
    [ "", "   ", nil ].each { assert_equal "", judge(it) }
  end

  test "takes a folder in the home, written from the home or in full, as its real path" do
    expected = File.join(@dir, "contas/claude-trabalho")

    assert_equal expected, judge("~/contas/claude-trabalho")
    assert_equal expected, judge("  #{expected}/ ")
    assert_equal expected, judge("#{@dir}/contas/../contas/claude-trabalho")

    File.symlink(File.join(@dir, "contas"), File.join(@dir, "atalho"))
    assert_equal expected, judge("~/atalho/claude-trabalho"), "a link that stays in the home is followed"
  end

  test "takes a folder whose name is not ASCII" do
    FileUtils.mkdir_p(File.join(@dir, "Você/padaria"))

    assert_equal File.join(@dir, "Você/padaria"), judge("~/Você/padaria")
  end

  test "refuses a folder that is not there, a file, a relative path or another user's home" do
    File.write(File.join(@dir, "arquivo"), "")

    assert_refused(:config_folder_missing) { judge("~/nao-existe") }
    assert_refused(:config_folder_missing) { judge("~/arquivo") }
    assert_refused(:config_folder_invalid) { judge("contas/claude-trabalho") }
    assert_refused(:config_folder_invalid) { judge("~marina-demo/.claude") }
  end

  test "refuses the home itself, and any folder out of it, a link that leads out included" do
    File.symlink(@outside, File.join(@dir, "fora"))

    assert_refused(:config_folder_outside_home) { judge("~") }
    assert_refused(:config_folder_outside_home) { judge(@outside) }
    assert_refused(:config_folder_outside_home) { judge("~/fora") }
    assert_refused(:config_folder_outside_home) { judge("/") }
  end

  test "refuses Brain's data folder and its tokens' folder, inside them or around them" do
    data = File.join(@dir, "brain-dados")
    FileUtils.mkdir_p(File.join(data, "storage"))
    FileUtils.mkdir_p(File.join(@dir, ".config/brain/agents"))

    assert_refused(:config_folder_brain) { judge("~/brain-dados", data_dir: data) }
    assert_refused(:config_folder_brain) { judge("~/brain-dados/storage", data_dir: data) }
    assert_refused(:config_folder_brain) { judge("~/.config/brain") }
    assert_refused(:config_folder_brain) { judge("~/.config") }
    assert_equal File.join(@dir, "contas/claude-trabalho"), judge("~/contas/claude-trabalho", data_dir: data)
  end

  test "refuses the folder Brain will keep tokens in before it exists" do
    FileUtils.mkdir_p(File.join(@dir, ".config"))

    assert_refused(:config_folder_brain) { judge("~/.config") }
  end

  test "refuses a name with control characters, separators or bidirectional marks, or longer than a path" do
    [ "\n", " ", " ", "\u0085", "\e[31m", "‮", "\u0000" ].each do |character|
      assert_refused(:config_folder_invalid) { judge("~/contas/claude#{character}trabalho") }
    end
    assert_refused(:config_folder_invalid) { judge("~/#{"a" * Harness::ConfigFolder::MAX_LENGTH}") }
    assert_refused(:config_folder_invalid) { judge("~/\xFF".dup.force_encoding("UTF-8")) }
  end

  private
    def judge(text, data_dir: File.join(@outside, "dados"))
      Harness::ConfigFolder.judge(text, home: @home, data_dir:)
    end

    def assert_refused(reason, &block)
      assert_equal reason, assert_raises(Harness::Refused, &block).reason
    end
end
