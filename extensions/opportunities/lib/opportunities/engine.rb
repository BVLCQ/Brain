module Opportunities
  # The `opportunities` extension (K-02, N-02, N-07): the OPP- record type and its commands, through the public extension
  # API only (spec/11 §4). It enhances `processes`, whose records it reads only through their exported fields.
  class Engine < ::Rails::Engine
    isolate_namespace Opportunities

    def self.register_points(ext)
      ext.record_type :opportunity, model: "Opportunities::Opportunity", prefix: "OPP"
      ext.command "opportunities.add", summary: "opportunities.commands.add", kind: "fact", inverse: "opportunities.status"
      ext.command "opportunities.update", summary: "opportunities.commands.update", kind: "fact", inverse: "opportunities.update"
      ext.command "opportunities.rename", summary: "opportunities.commands.rename", kind: "fact", inverse: "opportunities.rename"
      ext.command "opportunities.status", summary: "opportunities.commands.status", kind: "owner_act", gate: "reason",
        inverse: "opportunities.status"
      ext.command "opportunities.score", summary: "opportunities.commands.score", kind: "fact", inverse: "opportunities.score"
      ext.command "opportunities.evidence", summary: "opportunities.commands.evidence", kind: "fact",
        irreversible: "opportunities.irreversible.evidence"
      ext.command "opportunities.promote", summary: "opportunities.commands.promote", kind: "owner_act", gate: "structural",
        irreversible: "opportunities.irreversible.promote"
      ext.command "opportunities.rubric", summary: "opportunities.commands.rubric", kind: "read"

      # The resource the extension serves itself (P4-12, spec/11 §3): `brain://rubric/ice`, what an agent reads to score
      # (P4-05), at its own registered point — listed and served only while the extension is on (O-05).
      ext.resource :rubric_ice, uri: "brain://rubric/ice", description: "opportunities.resources.rubric_ice", read: "Opportunities::Rubric"

      # Portfólio (spec/04 §4, P2-13): area 5 of the sidebar, its tabs at `/portfolio?aba=`, an opportunity at
      # `/portfolio/OPP-0012`, and the opportunities a goal aims at as a tab of the goal's page.
      ext.nav_item :portfolio, label: "opportunities.portfolio.title", path: "/portfolio", section: "main"
      ext.page :portfolio, path: "/portfolio", title: "opportunities.portfolio.title", template: "opportunities/pages/portfolio",
        with: "Opportunities::PortfolioPage"
      ext.record_tab :portfolio, on: "GOAL", label: "opportunities.goal_tab.label", template: "opportunities/tabs/goal",
        with: "Opportunities::GoalTab"

      ext.import_entry :opportunities, to: "Opportunities::Importer",
        types: %w[ opportunity.added opportunity.updated opportunity.status opportunity.scored opportunity.evidence opportunity.promoted ]
    end
  end
end
