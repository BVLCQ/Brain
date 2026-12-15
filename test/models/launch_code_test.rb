require "test_helper"

# The launcher's one-time code (spec/01 §8): minted into a 0600 file in the data directory, good for one sign-in.
class LaunchCodeTest < ActiveSupport::TestCase
  setup do
    @data_dir = Dir.mktmpdir
    @previous_data_dir = ENV["BRAIN_DATA_DIR"]
    ENV["BRAIN_DATA_DIR"] = @data_dir
  end

  teardown do
    @previous_data_dir ? ENV["BRAIN_DATA_DIR"] = @previous_data_dir : ENV.delete("BRAIN_DATA_DIR")
    FileUtils.remove_entry(@data_dir)
  end

  test "mints a code into a file in the data directory that only the owner can read" do
    code = LaunchCode.mint

    assert_equal Pathname(@data_dir), LaunchCode.path.dirname
    assert_equal code, LaunchCode.path.read
    assert_equal 0o600, LaunchCode.path.stat.mode & 0o777
    assert_operator code.length, :>=, 32
  end

  test "mints a fresh code each time, replacing the last" do
    first = LaunchCode.mint
    second = LaunchCode.mint

    refute_equal first, second
    refute LaunchCode.redeem(first)
    refute LaunchCode.redeem(second)
  end

  test "redeems a code once, then forgets it" do
    code = LaunchCode.mint

    assert LaunchCode.redeem(code)
    refute LaunchCode.path.exist?
    refute LaunchCode.redeem(code)
  end

  test "accepts the code the launcher wrote with a trailing newline" do
    code = LaunchCode.mint
    LaunchCode.path.write("#{code}\n")

    assert LaunchCode.redeem(code)
  end

  test "burns the code on a wrong guess" do
    [ "errado", "#{LaunchCode.mint}x", "#{LaunchCode.mint}\u2028", "\u0085#{LaunchCode.mint}" ].each do |guess|
      refute LaunchCode.redeem(guess), guess.inspect
      refute LaunchCode.path.exist?, guess.inspect
    end
  end

  test "keeps the code when none is offered" do
    code = LaunchCode.mint

    [ nil, "", "  " ].each { refute LaunchCode.redeem(it) }
    assert LaunchCode.redeem(code)
  end

  test "refuses every code when none was minted" do
    refute LaunchCode.redeem("qualquer")
  end

  test "refuses a code file others can read, and burns it" do
    code = LaunchCode.mint
    LaunchCode.path.chmod(0o644)

    refute LaunchCode.redeem(code)
    refute LaunchCode.path.exist?
  end
end
