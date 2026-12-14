module Batches
  # A test-only extension (P1-05): it registers a record type, two commands, a nav item and an event subscription,
  # through the public extension API only.
  class Engine < ::Rails::Engine
    isolate_namespace Batches

    def self.register_points(ext)
      ext.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
      ext.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard"
      ext.command "batches.discard", summary: "batches.commands.discard", kind: "owner_act", inverse: "batches.bake"
      ext.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
      ext.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
    end
  end
end
