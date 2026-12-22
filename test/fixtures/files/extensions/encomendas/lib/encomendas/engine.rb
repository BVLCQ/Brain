module Encomendas
  # A test-only extension (P4-12): it depends on `batches`, registers the routine that packs the day's orders after
  # `batches`' own routine ran, and declares its door in the manifest for the Core to run — through the public extension
  # API only. Its routine's command is a fact (a write, R11), so the round does not re-run it after a crash: the
  # step's idempotence is the command's kind, and a write is not idempotent.
  class Engine < ::Rails::Engine
    isolate_namespace Encomendas

    def self.register_points(ext)
      ext.command "encomendas.pack", summary: "encomendas.commands.pack", kind: "fact", inverse: "encomendas.unpack"
      ext.routine :pack, with: "Encomendas::Pack", command: "encomendas.pack"
    end
  end
end
