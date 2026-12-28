# The read tools of the owner's own connectors a round's agent is handed (F-08 as Q-70's answer B amended it; ADR-0019 items 40 to
# 45): those of the sources on Fontes that are on, of an extension that is on, that only read. What else holds the run is
# Harness::Restriction's.
#
# It is off, and nothing that runs turns it on: no setting, column, command, page or variable holds it, so no agent, round, import or
# restore can. `ON` changes in a commit, and that commit is P4-13g's, after a round read with the owner watching
# (docs/plan/checklists/P4-13.md, part e, says what he has to see and what changes with it).
module AutoSync::Connectors
  ON = false

  class << self
    def on? = ON

    # What this agent is handed now, or nothing: worked out at each start, and never kept.
    def tools_for(harness)
      if on? && harness
        Source.where(enabled: true).select(&:read?).flat_map { tools_of(it, harness.agent_kind) }.uniq.sort
      else
        []
      end
    end

    # The tools of one source a round may have: the owner types a source's own list, so each is judged by its name again, and one
    # that Brain cannot tell only reads, or that reads any address, stays for when he is there. Only an agent whose command line can refuse a tool has any.
    def tools_of(source, agent_kind)
      return [] unless Harness::Agent[agent_kind]&.toolless?

      source.tools_for(agent_kind).select { Brain::Extensions::ReadTool.for_round?(it) }
    end
  end
end
