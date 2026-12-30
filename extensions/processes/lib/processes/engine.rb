module Processes
  # The `processes` extension (K-02, N-02): the PROC- record type and its commands, through the public extension API
  # only (spec/11 §4). Its forms' fields are `Processes::Fields` (autoloaded, as the engine loads before boot).
  class Engine < ::Rails::Engine
    isolate_namespace Processes

    def self.register_points(ext)
      ext.record_type :process, model: "Processes::Process", prefix: "PROC"

      # Served on both faces (P3-11a): the JSON face for agents, and the owner's page for the four, whose GET opens the
      # form over the extension's page (ADR-0002's amendment).
      ext.command "processes.add", summary: "processes.commands.add", kind: "fact", owner_word: :guarded, inverse: "processes.retire",
        with: "Processes::Add", path: "/processes/add", params: Fields::ADD.merge(Fields::PROVENANCE), ui: true,
        example: { title: "Recebimento de insumos", area: "producao", owner: "heitor-demo", recurrence: "semanal", duration: "1h" }
      ext.command "processes.update", summary: "processes.commands.update", kind: "fact", owner_word: :guarded, inverse: "processes.update",
        with: "Processes::Edit", path: "/processes/update", verb: :patch, params: Fields::UPDATE.merge(Fields::PROVENANCE), ui: true,
        example: { code: "PROC-0092", recurrence: "mensal" }
      ext.command "processes.retire", summary: "processes.commands.retire", kind: "owner_act", gate: "reason", inverse: "processes.reinstate",
        with: "Processes::Retire", path: "/processes/retire", params: { code: { type: :string, code: true, required: true }, reason: { type: :string, max: 500 } },
        example: { code: "PROC-0091", reason: "o forno novo chega antes" }, ui: true
      ext.command "processes.reinstate", summary: "processes.commands.reinstate", kind: "owner_act", inverse: "processes.retire",
        with: "Processes::Reinstate", path: "/processes/reinstate", params: { code: { type: :string, code: true, required: true } },
        example: { code: "PROC-0092" }, ui: true

      # Portfólio › Processos (spec/04 §4, P2-13): where the hours go, under Portfólio's address, and a process at
      # `/portfolio/processos/PROC-0091`. Portfólio's nav entry is the `opportunities` extension's.
      ext.page :processes, path: "/portfolio/processos", title: "processes.page.title", template: "processes/pages/processes",
        with: "Processes::ProcessesPage"

      ext.import_entry :processes, to: "Processes::Importer", types: %w[ process.added process.updated process.retired ]
    end
  end
end
