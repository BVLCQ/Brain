require "test_helper"

# The allow rules the owner grants a connected agent (D-09, spec/07 §4; Brain 2's config.check_allow_rule): the shapes
# accepted, everything refused (shells, interpreters, file and network tools, broad wildcards, external writes), the
# boundaries and the unicode a rule may hide, and the rule a recorded denial suggests.
class Harness::AllowRuleTest < ActiveSupport::TestCase
  test "accepts a program by a literal prefix, an MCP tool by name, and the reading tools" do
    assert_equal "Bash(git:*)", Harness::AllowRule.judge("Bash(git:*)")
    assert_equal "Bash(./brain:*)", Harness::AllowRule.judge("Bash(./brain:*)")
    assert_equal "Bash(./brain note:*)", Harness::AllowRule.judge("Bash(./brain note:*)")
    assert_equal "Bash(/usr/local/bin/ffmpeg:*)", Harness::AllowRule.judge("Bash(/usr/local/bin/ffmpeg:*)")
    assert_equal "mcp__brain3__brain_tasks", Harness::AllowRule.judge("mcp__brain3__brain_tasks")
    assert_equal "mcp__github__get_issue", Harness::AllowRule.judge("mcp__github__get_issue")
    assert_equal "Read", Harness::AllowRule.judge("Read")
    assert_equal "Glob", Harness::AllowRule.judge("Glob")
    assert_equal "Grep", Harness::AllowRule.judge("Grep")
  end

  test "refuses an empty rule, one with a line break or a control character, one too long or not UTF-8" do
    [ "", " ", "\n", "Bash(git", "Bash(git:*)\nBash(sh:*)", "Bash(git:\t*)", "x" * 301, "Bash(#{'a' * 295}:*)" ].each do |rule|
      refused = assert_raises(Harness::Refused, rule.inspect) { Harness::AllowRule.judge(rule) }
      assert_equal :rule_invalid, refused.reason, rule.inspect
    end
    [ "\u2028", "\u2029", "\u0085", "\u200e", "\u202e" ].each do |mark|
      refused = assert_raises(Harness::Refused, "U+#{mark.ord.to_s(16)}") { Harness::AllowRule.judge("Bash(git#{mark}:*)") }
      assert_equal :rule_invalid, refused.reason
    end
    refused = assert_raises(Harness::Refused) { Harness::AllowRule.judge("Bash(git:\xff:*)".dup.force_encoding(Encoding::UTF_8)) }
    assert_equal :rule_invalid, refused.reason
    assert_equal "Bash(#{"a" * 289}:*)", Harness::AllowRule.judge("Bash(#{"a" * 289}:*)"), "a rule of 297 characters is taken"
  end

  test "refuses a broad wildcard, a rule that is not a shape it knows, and a tool Brain does not grant" do
    [ "Bash(*)", "Bash(**)", "Bash(git * status)", "Bash(git status)", "git", "git:*", "Bash(git:*) extra", "mcp__", "mcp__*", "Bashx(git:*)" ].each do |rule|
      refused = assert_raises(Harness::Refused, rule) { Harness::AllowRule.judge(rule) }
      assert_equal :rule_invalid, refused.reason, rule
    end
    [ "Agent", "TodoWrite", "KillShell", "BashTool" ].each do |tool|
      refused = assert_raises(Harness::Refused, tool) { Harness::AllowRule.judge(tool) }
      assert_equal :rule_tool_unknown, refused.reason, tool
    end
  end

  test "refuses shells, interpreters and the programs that run whatever they are given, alone and as a prefix" do
    %w[ sh bash zsh fish cmd powershell pwsh python python3 ruby node perl php irb osascript eval exec env xargs ].each do |program|
      [ program, "Bash(#{program}:*)", "Bash(#{program} -c:*)", "Bash(./#{program}:*)" ].each do |rule|
        refused = assert_raises(Harness::Refused, rule) { Harness::AllowRule.judge(rule) }
        assert_equal :rule_shell, refused.reason, rule
      end
    end
  end

  test "refuses the network programs and the web tools" do
    %w[ curl wget ssh scp sftp nc telnet ftp rsync nmap ping ].each do |program|
      refused = assert_raises(Harness::Refused, program) { Harness::AllowRule.judge("Bash(#{program}:*)") }
      assert_equal :rule_network, refused.reason, program
    end
    %w[ WebFetch WebSearch ].each do |tool|
      refused = assert_raises(Harness::Refused, tool) { Harness::AllowRule.judge(tool) }
      assert_equal :rule_network, refused.reason, tool
    end
  end

  # The owner's Mac judges file names case-insensitively (APFS), so the refusal judges the name downcased: what the
  # agent printed in any casing grants nothing its lowercase spelling would not.
  test "refuses a shell, an interpreter or a network program whatever the casing of its rule" do
    [ [ "Bash(/BIN/BASH:*)", :rule_shell ], [ "Bash(/usr/bin/Python3:*)", :rule_shell ],
      [ "Bash(/usr/bin/Python3 -c:*)", :rule_shell ], [ "Bash(./ZSH:*)", :rule_shell ],
      [ "Bash(/usr/bin/CURL:*)", :rule_network ] ].each do |rule, reason|
      refused = assert_raises(Harness::Refused, rule) { Harness::AllowRule.judge(rule) }
      assert_equal reason, refused.reason, rule
    end
  end

  test "a denial of a shell in any casing suggests a rule the judge still refuses" do
    suggested = Harness::AllowRule.from_denial("Bash", command: "/BIN/BASH -c x")
    assert_equal "Bash(/BIN/BASH:*)", suggested
    refused = assert_raises(Harness::Refused) { Harness::AllowRule.judge(suggested) }
    assert_equal :rule_shell, refused.reason, "the casing does not carry a shell rule past the judge"
  end

  test "refuses the tools that write files and spawn agents" do
    %w[ Write Edit NotebookEdit Task ].each do |tool|
      refused = assert_raises(Harness::Refused, tool) { Harness::AllowRule.judge(tool) }
      assert_equal :rule_tool_refused, refused.reason, tool
    end
  end

  test "refuses an MCP rule that writes to the outside world, and takes a reading one" do
    [ "mcp__slack", "mcp__slack__*", "mcp__slack__slack_send_message", "mcp__github__create_issue", "mcp__drive__files_update",
      "mcp__calendar__events_patch", "mcp__gmail__messages_trash", "mcp__asana__moveTask" ].each do |rule|
      refused = assert_raises(Harness::Refused, rule) { Harness::AllowRule.judge(rule) }
      assert_equal :rule_external_write, refused.reason, rule
    end
    assert_equal "mcp__drive__files_get", Harness::AllowRule.judge("mcp__drive__files_get")
    assert_equal "mcp__slack__conversations_history", Harness::AllowRule.judge("mcp__slack__conversations_history")
  end

  test "derives the rule a denial suggests: a command by its first word, two after ./, any other tool by its name" do
    assert_equal "Bash(git:*)", Harness::AllowRule.from_denial("Bash", command: "git status --short")
    assert_equal "Bash(./brain note:*)", Harness::AllowRule.from_denial("Bash", command: "./brain note add --title x")
    assert_equal "Bash(./brain:*)", Harness::AllowRule.from_denial("Bash", command: "./brain")
    assert_equal "mcp__github__get_issue", Harness::AllowRule.from_denial("mcp__github__get_issue", command: nil)
    assert_equal "Read", Harness::AllowRule.from_denial("Read")
    assert_nil Harness::AllowRule.from_denial("Bash", command: nil), "a Bash denial with no command names no program"
    assert_equal "Bash(sh:*)", Harness::AllowRule.from_denial("Bash", command: "sh -c 'x'"), "the suggestion is a rule; judge refuses it"
    assert_nil Harness::AllowRule.from_denial("Bash", command: "'* *'"), "no word of the command is a program's name"
    assert_nil Harness::AllowRule.from_denial("WebFetch"), "a tool never granted suggests nothing"
    assert_nil Harness::AllowRule.from_denial("mcp__slack"), "a whole server suggests nothing"
    assert_nil Harness::AllowRule.from_denial(""), "no tool"
    assert_nil Harness::AllowRule.from_denial("Bash\u2028x"), "a control character in the tool's name"
    assert_nil Harness::AllowRule.from_denial("Bash", command: "\u2028"), "a control character in the command"
    assert_nil Harness::AllowRule.from_denial("x" * 301)
  end
end
