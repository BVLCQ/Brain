# What "Responder e retomar" does, worked out before anything is written (Question#resumption): the question, the answer the
# agent resumes with (the one given to an open question, or the one it already has), the rule that answer grants, and the
# agent and session it resumes. `lines` is what the gate shows, `to_h` what the owner's ticket binds, and `resume` acts on
# these values (ADR-0003, #102).
Question::Resumption = Data.define(:text, :answer, :stored, :rule, :agent, :harness, :session) do
  def lines = [ words(:question, text:), words(stored ? :stored : :answer, answer:), rule_line, agent_line ].compact
  def rule_line = (words(:rule, rule:, agent:) if rule)
  def agent_line = words(:resumes, agent:)

  private
    def words(key, **values) = I18n.t(key, scope: "questions.answers.gate", **values)
end
