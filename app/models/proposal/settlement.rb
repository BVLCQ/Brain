# An open proposal that an act about to run will settle, and how it ends, as the sweep will (Proposal::Sweepable), for the
# act's gate to show and bind (#102): `:made` when the act does what it asked, `:accepted` when it ends `aceita` with its
# change not made, `:rejected`. A task the act is on is named by its code: the act's own lines give its title, and a long list
# must stay readable on a phone. Every gated act on a task that sweeps lists its own (Task::Proposable).
Proposal::Settlement = Data.define(:code, :effect, :summary, :ends) do
  # Those the act settles among the proposals about `tasks`. `into` is the task a dropped one is a duplicate of, and
  # `merging` says that what it had goes there; the rest is Proposal.settled_by's.
  def self.of(tasks, into: nil, merging: false, dues: {}, **act)
    Proposal.settled_by(tasks, dues:, **act).map do |proposal, outcome|
      made = case proposal.kind
      when "fechar-acao" then true
      when "mudar-prazo" then dues.key?(proposal.target)
      when "descartar-acao" then into && proposal.into == into
      when "unificar-acao" then merging && proposal.into == into
      end

      new(code: proposal.code, effect: proposal.effect_line(titled: !proposal.target.in?(tasks)), summary: proposal.summary, ends: outcome == "rejeitada" ? :rejected : (made ? :made : :accepted))
    end
  end

  # The effect of an update holds its summary already.
  def line
    what = effect.plain.include?(summary) ? effect : Gate::Line.join([ effect, summary ], ": ")
    Gate::Line.say("proposals.settlement.line", code: Gate::Line.id(code), what:, ends: Gate::Line.say("proposals.settlement.ends.#{ends}"))
  end
end
