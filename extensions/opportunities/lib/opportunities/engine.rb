module Opportunities
  # The `opportunities` extension (K-02, N-02, N-07): the OPP- record type and its commands, through the public extension
  # API only (spec/11 §4). It enhances `processes`, whose records it reads only through their exported fields.
  class Engine < ::Rails::Engine
    isolate_namespace Opportunities

    def self.register_points(ext)
      ext.record_type :opportunity, model: "Opportunities::Opportunity", prefix: "OPP"

      # Served on both faces (P3-11b), as P3-11a served the processes': the JSON face for agents, and the owner's page,
      # whose GET at the address opens the form over the extension's page (ADR-0002's amendment). The rubric stays a
      # resource (`brain://rubric/ice`): the agents' read of what each note means.
      ext.command "opportunities.add", summary: "opportunities.commands.add", kind: "fact", owner_word: :guarded, inverse: "opportunities.status",
        with: "Opportunities::Add", path: "/opportunities/add", params: Fields::ADD.merge(Fields::PROVENANCE), ui: true,
        example: { title: "Encomendas de Natal pelo site", area: "atendimento", kind: "novo-processo", problem: "os pedidos chegam por telefone e se perdem" }
      ext.command "opportunities.update", summary: "opportunities.commands.update", kind: "fact", owner_word: :guarded, inverse: "opportunities.update",
        with: "Opportunities::Edit", path: "/opportunities/update", verb: :patch, params: Fields::UPDATE.merge(Fields::PROVENANCE), ui: true,
        example: { code: "OPP-0091", hours_saved: 12.5 }
      ext.command "opportunities.rename", summary: "opportunities.commands.rename", kind: "fact", owner_word: :guarded, inverse: "opportunities.rename",
        with: "Opportunities::Rename", path: "/opportunities/rename", verb: :patch, params: Fields::RENAME.merge(Fields::PROVENANCE), ui: true,
        example: { code: "OPP-0091", title: "Encomendas de Natal pelo site" }
      # The laterals' reason is the model's own (schema._validate_portfolio), a field of the mover's form and a param
      # of this face: a gate here would ask it of every move, stricter than the model (P3-11b, open point 1). And the
      # kind is a fact, for the same reason: the move's voice is the model's per target — an agent may only move one
      # back to ideia; any other move is the owner's, and the model says `gate_required` (spec/02 §Portfolio).
      ext.command "opportunities.status", summary: "opportunities.commands.status", kind: "fact", owner_word: :guarded, inverse: "opportunities.status",
        with: "Opportunities::Status", path: "/opportunities/status", params: Fields::STATUS.merge(Fields::PROVENANCE), ui: true,
        example: { code: "OPP-0091", status: "em-espera", reason: "depois do Natal" }
      ext.command "opportunities.score", summary: "opportunities.commands.score", kind: "fact", owner_word: :guarded, inverse: "opportunities.score",
        with: "Opportunities::Score", path: "/opportunities/score", params: Fields::SCORE, ui: true,
        example: { code: "OPP-0091", impact: 4, confidence: 3, ease: 4 }
      ext.command "opportunities.evidence", summary: "opportunities.commands.evidence", kind: "fact", owner_word: "adds a source seen, and moves no stage",
        irreversible: "opportunities.irreversible.evidence",
        with: "Opportunities::AddEvidence", path: "/opportunities/evidence", params: Fields::EVIDENCE, ui: true,
        example: { code: "OPP-0091", source: "SRC-0002" }
      ext.command "opportunities.promote", summary: "opportunities.commands.promote", kind: "owner_act", gate: "structural",
        irreversible: "opportunities.irreversible.promote",
        with: "Opportunities::Promote", path: "/opportunities/promote", params: Fields::PROMOTE, ui: true,
        example: { code: "OPP-0091", level: "project", goal: "GOAL-91", reason: "vale um projeto no plano" }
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

      # The map as a file to share (K-05), asked for on the map's own tab.
      ext.export_kind :map, label: "opportunities.map_export.title", build: "Opportunities::MapExport"

      ext.import_entry :opportunities, to: "Opportunities::Importer",
        types: %w[ opportunity.added opportunity.updated opportunity.status opportunity.scored opportunity.evidence opportunity.promoted ]
    end
  end
end
