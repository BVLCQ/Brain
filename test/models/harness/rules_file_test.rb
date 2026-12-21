require "test_helper"

# The harness's rules file (D-09, spec/07 §4): one rule a line, 0600 in the 0700 `agents` folder beside the token, read back
# judged (a line changed by hand grants nothing it should not), written whole, capped, and never through a link or a folder
# that leads out of the home. In a fake home of its own (FakeHarnessMachine).
class Harness::RulesFileTest < ActiveSupport::TestCase
  setup do
    @machine = @harness_machine
    @home = @machine.home
    @harness = harnesses(:claude_code)
    @file = @harness.rules_file
  end

  test "reads nothing before there is a file, and the rules written, each judged" do
    assert_equal [], @file.read
    assert_not File.exist?(@file.path)

    assert_equal %w[ mcp__github__get_issue Read ], @file.write(%w[ mcp__github__get_issue Read ])
    assert_equal %w[ mcp__github__get_issue Read ], @file.read
    assert_equal "mcp__github__get_issue\nRead\n", File.read(@file.path)
    assert_equal 0o600, File.stat(@file.path).mode & 0o777
    assert_equal 0o700, File.stat(File.dirname(@file.path)).mode & 0o777
    assert_equal [ ".config/brain/agents/claude-code.rules" ], @machine.tree.keys.grep(/rules/)
  end

  test "adds and removes a rule, judging it on the way in, and empties to an empty file" do
    @file.add("Bash(git:*)")
    assert_equal %w[ Bash(git:*) ], @file.read
    @file.add("mcp__github__get_issue")
    @file.add("Bash(git:*)")
    assert_equal %w[ Bash(git:*) mcp__github__get_issue ], @file.read, "a rule twice is once"

    assert_raises(Harness::Refused) { @file.add("Bash(sh:*)") }
    assert_equal %w[ Bash(git:*) mcp__github__get_issue ], @file.read, "a refused rule writes nothing"

    @file.remove("Bash(git:*)")
    assert_equal %w[ mcp__github__get_issue ], @file.read
    @file.remove("Bash(git:*)")
    assert_equal %w[ mcp__github__get_issue ], @file.read, "removing what is not there changes nothing"
  end

  test "leaves out a line changed by hand, and refuses a list too long" do
    @file.write(%w[ Read ])
    File.write(@file.path, "Read\nBash(sh:*)\nnot a rule\n")
    assert_equal %w[ Read ], @file.read
    File.write(@file.path, "\xff\xfe")
    assert_equal [], @file.read, "a file that is not text holds no rule"

    assert_raises(Harness::Refused) { @file.write(Array.new(201) { |i| "mcp__srv__tool_#{i}" }) }
    assert_equal [], @file.read, "nothing written"
  end

  test "refuses a slug that is not one, a link in the way and a folder that leads out of the home" do
    assert_raises(Harness::Refused) { Harness::RulesFile.new(slug: "../x", home: @home) }
    assert_raises(Harness::Refused) { Harness::RulesFile.new(slug: "x" * 41, home: @home) }

    @file.write(%w[ Read ])
    File.rename(@file.path, "#{@file.path}.real")
    File.symlink("#{@file.path}.real", @file.path)
    assert_raises(Harness::Refused) { @file.read }
    assert_raises(Harness::Refused) { @file.write(%w[ Glob ]) }

    File.unlink(@file.path)
    File.rename("#{@file.path}.real", @file.path)
    outside = Dir.mktmpdir("brain-rules-outside-")
    FileUtils.rm_rf(File.dirname(@file.path))
    File.symlink(outside, File.dirname(@file.path))
    assert_raises(Harness::Refused) { @file.read }
  ensure
    FileUtils.rm_rf(outside) if outside
  end
end
