module Processes
  # The `processes` extension (K-02, N-02): the PROC- record type and its commands, through the public extension API
  # only (spec/11 §4).
  class Engine < ::Rails::Engine
    isolate_namespace Processes

    def self.register_points(ext)
      ext.record_type :process, model: "Processes::Process", prefix: "PROC"

      ext.command "processes.add", summary: "processes.commands.add", kind: "fact", inverse: "processes.retire"
      ext.command "processes.update", summary: "processes.commands.update", kind: "fact", inverse: "processes.update"
      ext.command "processes.retire", summary: "processes.commands.retire", kind: "owner_act", gate: "reason", inverse: "processes.reinstate"
      ext.command "processes.reinstate", summary: "processes.commands.reinstate", kind: "owner_act", inverse: "processes.retire"

      # Portfólio › Processos (spec/04 §4, P2-13): where the hours go, under Portfólio's address, and a process at
      # `/portfolio/processos/PROC-0091`. Portfólio's nav entry is the `opportunities` extension's.
      ext.page :processes, path: "/portfolio/processos", title: "processes.page.title", template: "processes/pages/processes",
        with: "Processes::ProcessesPage"

      ext.import_entry :processes, to: "Processes::Importer", types: %w[ process.added process.updated process.retired ]
    end
  end
end
