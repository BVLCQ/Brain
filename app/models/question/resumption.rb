# What "Responder e retomar" does, worked out before anything is written (Question#resumption): the question, the answer the
# agent resumes with (the one given to an open question, or the one it already has), the rule that answer grants
# (Question::Grant), or that the one it granted is gone (`standing`), and the agent and session it resumes. `lines` is what the gate shows, `to_h` what the owner's ticket
# binds, and `resume` acts on these values (ADR-0003, #102).
Question::Resumption = Data.define(:text, :answer, :stored, :standing, :grant, :kind, :harness, :session) do
  def lines = [ words(:question, text:), words(stored ? :stored : :answer, answer:), grant&.given, (Question::Grant.none(kind, standing) if standing), words(:resumes, agent:) ].compact

  private
    # One of the agents Brain knows, by Brain's own name for it.
    def agent = Gate::Line.say("harnesses.agents.#{kind}")
    def words(key, **values) = Gate::Line.say("questions.answers.gate.#{key}", **values)
end
