# What "liberar sempre" lets an agent do from then on, in the owner's words, beside the rule itself (D-09, spec/07 §4). The
# rule is wider than what was denied (`git status --short` is answered by every `git` command), so every place where he can
# grant it or take it back says how wide: the dialogs, the option on the page and in Revisão, and the queue an agent reads.
Question::Grant = Data.define(:rule, :kind) do
  # A command of the program he may not expect a yes to cover. They name what is allowed, never what to type (L-07). A
  # script of his own (`./gh`) is not the program it is named after.
  def self.examples = { "git" => "git push", "gh" => "gh pr merge", "npm" => "npm publish", "docker" => "docker rm" }

  # Of an answer that lets the agent do nothing any more, or whose rule Brain cannot tell.
  def self.none(kind, standing)
    key = { gone: "questions.answers.gate.rule_gone", unread: "questions.answers.gate.rule_unread" }.fetch(standing)
    Gate::Line.say(key, agent: Gate::Line.say("harnesses.agents.#{kind}"))
  end

  def given = words(:rule, agent:, allows:, rule: Gate::Line.id(rule))
  def taken = words(:rule_taken, agent:, allows:, rule: Gate::Line.id(rule))
  def kept = words(:rule_kept, agent:, allows:, rule: Gate::Line.id(rule))

  # What it lets him do, alone: on Agentes, where the agent and the act are said around it.
  def held = words(:rule_held, allows:, rule: Gate::Line.id(rule))

  private
    # The agent, by Brain's own name for it.
    def agent = Gate::Line.say("harnesses.agents.#{kind}")

    # A program with every argument it takes, one tool of one server, or a reading tool on any file: the shapes a rule may
    # have (Harness::AllowRule).
    def allows
      if (program = rule[/\ABash\((.+):\*\)\z/, 1])
        example = self.class.examples[File.basename(program)] unless program.start_with?("./")
        example ? words(:program_such_as, program: Gate::Line.id(program), example: Gate::Line.new(parts: [ example ]), scope: "grant") : words(:program, program: Gate::Line.id(program), scope: "grant")
      elsif (match = Harness::AllowRule::MCP.match(rule))
        words(:tool, tool: Gate::Line.id(match[2]), server: Gate::Line.id(match[1]), scope: "grant")
      else
        words(:reading, tool: Gate::Line.id(rule), scope: "grant")
      end
    end

    def words(key, scope: "gate", **values) = Gate::Line.say("questions.answers.#{scope}.#{key}", **values)
end
