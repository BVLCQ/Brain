# Every component of the design system in one catalogue, for the people who build Brain (P2-01, ui-style.md). Its
# route exists only in development and test; test/static/dev_routes_test.rb proves production has none.
class StyleguidesController < ApplicationController
  SECTIONS = %w[ cores tipografia botoes chips campos tabela lista abas dialogo portoes alertas cartoes numeros progresso
    teclas icones avisos vazio job ].freeze

  # The five gates as the owner's pick D of `portoes` shows them (P3-04): a table, and each gate's dialog with the
  # bakery's words. Each is the real dialog (gates/_dialog), bound to a command of the catalogue's own that no route serves.
  GATES = {
    confirm: { kind: :owner_act, params: {}, payload: {}, destination: "POST /tarefas/TASK-0003/prazo" },
    exact_payload: { kind: :door, params: { blocos: :strings }, payload: { "blocos" => [ "seg 15/12 08:00–09:30 · TASK-0901 Conferir o forno a lenha",
      "ter 16/12 14:00–15:00 · TASK-0902 Encomendar o forno novo" ] }, destination: "Google Agenda, pelo seu agente" },
    structural: { kind: :owner_act, params: { reason: :string }, payload: {}, destination: "PATCH /planejamento/PROJ-1.2" },
    reason: { kind: :owner_act, params: { reason: :string }, payload: {}, destination: "POST /portfolio/OPP-0004/estagio" },
    typed_consent: { kind: :owner_act, params: {}, payload: {}, destination: "POST /configuracoes/extensoes/modo-desenvolvedor" }
  }.freeze

  layout "styleguide"
  skip_before_action :set_shell

  def show
    @sections = SECTIONS
    @gate_dialogs = GATES.map { |kind, example| gate_dialog(kind, **example) }
  end

  private
    def gate_dialog(kind, params:, payload:, destination:, **options)
      declaration = Brain::Commands::Declaration.build("styleguide.#{kind}", controller_path: "styleguides", action: :show,
        kind: options.fetch(:kind), gate: kind, irreversible: true, ui: false, example: {}, params:)
      gate = Gate.new(declaration, payload:, destination:)
      words = "styleguides.sections.portoes.examples.#{kind}"

      Gate::Dialog.new(gate, ticket: "", params: {}, scope: nil, url: styleguide_path, method: "GET", back: "#portoes",
        preview: (I18n.t("#{words}.preview").map { Gate::Line.new(parts: [ it ]) } if I18n.exists?("#{words}.preview")), id: "portao-#{kind.to_s.dasherize}", act: I18n.t("#{words}.act"))
    end
end
