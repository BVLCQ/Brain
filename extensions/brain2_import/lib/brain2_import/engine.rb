module Brain2Import
  # The official `brain2_import` extension (C-07, N-02, spec/09): Import::V2 reads a Brain 2 instance and writes it
  # through the public extension API only — Brain::Extensions::CoreImport for the Core's records, and
  # Brain::Extensions.import for each extension's. `bin/rails import:check <folder>` (lib/tasks) runs it into a fresh
  # database outside the repository and writes the check report.
  class Engine < ::Rails::Engine
    isolate_namespace Brain2Import

    def self.register_points(ext)
      ext.instance_import :brain2, with: "Brain2Import::Arrival"
      ext.wizard_step :brain2, label: "brain2_import.step.label", template: "brain2_import/steps/begin", at: :inicio
    end
  end
end
