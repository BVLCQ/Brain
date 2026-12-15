module Batches
  # A test-only extension (P1-05, P1-07): it registers a record type, two commands, a nav item, an event subscription
  # and an import entry, through the public extension API only.
  class Engine < ::Rails::Engine
    isolate_namespace Batches

    def self.register_points(ext)
      ext.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
      ext.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard"
      ext.command "batches.discard", summary: "batches.commands.discard", kind: "owner_act", inverse: "batches.bake"
      ext.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
      ext.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
      ext.import_entry :batches, to: "Batches::Importer", types: %w[ batch.baked ]
    end
  end
end
