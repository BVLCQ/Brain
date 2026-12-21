# A permission rule the owner grants a connected agent (D-09; spec/07 §4; Brain 2's `config.check_allow_rule`): what
# "liberar sempre" on a `permissao` question writes, and what a restricted run (Harness::Restriction) puts in the agent's
# allow-list. A rule is born only from a recorded denial (`from_denial`), and it is judged again before anything grants it
# or runs with it: an agent's text never becomes a permission unjudged.
#
# Accepted shapes (Brain 2's):
#
# - `Bash(<program>:*)` or `Bash(./<program> <word>:*)`: one program by a literal prefix, never a wildcard alone;
# - `mcp__server__tool`: one tool of one MCP server, by name;
# - a reading tool by name: `Read`, `Glob`, `Grep`.
#
# Refused: an empty rule, one with a line break or a control character, one over MAX_LENGTH or not UTF-8; `Bash(*)` and
# any broad wildcard; shells and interpreters; the file tools `Write`, `Edit` and `NotebookEdit`; the network tools
# `WebFetch` and `WebSearch`; the network programs reached through `Bash`; and an `mcp__` rule that writes to the outside
# world: a whole server, a wildcard tool, or a tool whose name carries a write verb.
module Harness::AllowRule
  MAX_LENGTH = 300

  # Control characters, the line and paragraph separators, and the bidirectional marks.
  UNPRINTABLE = /[[:cntrl:]\u0085\u2028\u2029\u200e\u200f\u202a-\u202e\u2066-\u2069]/

  # A denial's tool and what it was asked to do, as the agent's output names them.
  Denial = Data.define(:tool, :detail)

  BASH = /\ABash\(([^()]*)\)\z/
  # One word of a program's name, `./` or `/` included: no spaces, no wildcards, nothing a shell would read.
  WORD = /\A(?:\.\/|\/)?[A-Za-z0-9_][A-Za-z0-9_@.%+,:\/-]*\z/
  # The body of a `Bash` rule: a program (`./program` or an absolute one), with one more word at most, then `:*`.
  PREFIX = /\A(?:\.\/|\/)?[A-Za-z0-9_][A-Za-z0-9_.\/-]*(?: [A-Za-z0-9_.\/-]+)?:\*\z/
  # `mcp__server__tool`: the server's name without underscores, so the tool is what follows the double one.
  MCP = /\Amcp__([a-z0-9-]+)(?:__([A-Za-z0-9_*-]+))?\z/
  READ_TOOLS = %w[ Read Glob Grep ].freeze

  # A program that is a shell, an interpreter, or runs whatever it is given.
  SHELLS = %w[ sh bash zsh fish dash ksh csh tcsh cmd powershell pwsh python python3 ruby node perl php irb osascript
    eval exec env xargs source command ].freeze
  # A program that reaches the network.
  NETWORK = %w[ curl wget ssh scp sftp nc netcat telnet ftp rsync nmap ping http https ].freeze
  # The tools that write files or fetch the web, and the subagents: never granted by a question.
  REFUSED_TOOLS = %w[ Write Edit NotebookEdit WebFetch WebSearch Task ].freeze
  # What a tool name is split on, and the verbs that say it writes to the outside world (Brain 2's WRITE_VERBS).
  WORDS = /(?<=[a-z0-9])(?=[A-Z])|[_\-. *]+/
  WRITE_VERBS = %w[ send post create update delete remove move schedule add upload share transition edit reply forward trash
    untrash publish write patch put respond invite archive label unlabel complete reopen resolve save append copy insert
    assign merge approve reject cancel import submit ].freeze

  class << self
    # The rule, as it is granted and run with, or a refusal (Harness::Refused) naming why.
    def judge(rule)
      rule = rule.to_s.dup.force_encoding(Encoding::UTF_8)
      refuse :rule_invalid unless rule.valid_encoding? && rule.length <= MAX_LENGTH && rule.present? && !rule.match?(UNPRINTABLE)

      case rule
      when /\A(?:#{SHELLS.join("|")}|#{NETWORK.join("|")})\z/ then refuse reason_for(rule)
      when BASH then judge_bash($1, rule)
      when MCP then judge_mcp($2, rule)
      when /\A[A-Z][A-Za-z0-9]*\z/
        refuse reason_for(rule) if REFUSED_TOOLS.include?(rule)
        refuse :rule_tool_unknown unless READ_TOOLS.include?(rule)

        rule
      else
        refuse :rule_invalid
      end
    end

    # The rule a denial suggests (Brain 2's derivation): a `Bash` command by its first word, or the first two when it
    # starts with `./`; any other tool by its name. Nil when the denial names no tool or nothing a rule could be: the
    # question then has no `allow:` context and grants nothing.
    def from_denial(tool, command: nil)
      tool = tool.to_s.strip
      return nil if tool.empty? || tool.length > MAX_LENGTH || tool.match?(UNPRINTABLE)

      if tool == "Bash"
        words = command.to_s.strip.split(/\s+/)
        words = words.first(words.first&.start_with?("./") ? 2 : 1)
        "Bash(#{words.join(' ')}:*)" if words.present? && words.all? { WORD.match?(it) }
      elsif tool.start_with?("mcp__")
        tool if (match = MCP.match(tool)) && match[2]
      elsif tool.match?(/\A[A-Z][A-Za-z0-9]*\z/)
        tool unless REFUSED_TOOLS.include?(tool)
      end
    end

    private
      # A program by a literal prefix; a shell, an interpreter or a network program is refused by its name, whatever
      # folder it was named in (`Bash(./sh:*)`, `Bash(/usr/bin/python3 -c:*)`) and whatever casing (`Bash(/BIN/BASH:*)`):
      # the owner's Mac judges file names case-insensitively, so the refusal judges the name downcased.
      def judge_bash(body, rule)
        refuse :rule_invalid unless PREFIX.match?(body)

        program = File.basename(body.delete_suffix(":*").split(" ").first).downcase
        refuse reason_for(program) if SHELLS.include?(program) || NETWORK.include?(program)

        rule
      end

      # One tool of one server: a whole server or a wildcard tool cannot be proven to read, and a tool whose name writes
      # is an external write, which goes through a door, never through a question.
      def judge_mcp(tool, rule)
        refuse :rule_external_write if tool.nil? || tool.include?("*")
        refuse :rule_external_write if tool.split(WORDS).map(&:downcase).any? { WRITE_VERBS.include?(it) }

        rule
      end

      def reason_for(word)
        if SHELLS.include?(word) then :rule_shell
        elsif NETWORK.include?(word) || %w[ WebFetch WebSearch ].include?(word) then :rule_network
        else :rule_tool_refused
        end
      end

      def refuse(reason)
        raise Harness::Refused.new(reason)
      end
  end
end
