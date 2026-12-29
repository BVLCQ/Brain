module Batches
  # A test-only extension (P1-05, P1-07, P2-12): it registers a record type, three commands (served), an event subscription and an
  # import entry, and a mark on every point of the interface (a nav item and its page, a goal tab, an Início block, a ⌘K
  # action, a Revisão kind, a settings panel, a health check and a wizard step), through the public extension API only.
  class Engine < ::Rails::Engine
    isolate_namespace Batches

    def self.register_points(ext)
      ext.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
      ext.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard",
        with: "Batches::Bake", path: "/batches/bake", params: { title: { type: :string, required: true, max: 80 }, prov: { type: :string, enum: %w[ doc observado declarado sem-fonte ] }, source: :string },
        example: { title: "Pão de queijo" }, ui: "batches.commands.no_ui.bake"
      ext.command "batches.discard", summary: "batches.commands.discard", kind: "owner_act", inverse: "batches.bake",
        with: "Batches::Discard", path: "/batches/discard", params: { code: { type: :string, required: true }, prov: { type: :string, enum: %w[ doc observado declarado sem-fonte ] }, source: :string },
        example: { code: "BATCH-0001" }, ui: "batches.commands.no_ui.discard"
      ext.command "batches.list", summary: "batches.commands.list", kind: "read",
        with: "Batches::Listing", path: "/batches/list", params: { limit: :integer }, example: { limit: 2 },
        ui: "batches.commands.no_ui.list"
      ext.command "batches.count", summary: "batches.commands.count", kind: "read"
      ext.routine :count_batches, with: "Batches::Count", command: "batches.count"
      ext.source_kind :balcao, label: "batches.sources.balcao.label", target_hint: "batches.sources.balcao.target_hint",
        sample: "batches.sources.balcao.sample", read_tools: { "claude-code" => %w[ mcp__balcao__read_notes ] }, signal: "owner_said"
      ext.export_kind :prateleira, label: "batches.exports.prateleira", build: "Batches::ShelfExport"
      ext.resource :notas, uri: "brain://batches/notas", description: "batches.resources.notas", read: "Batches::Notes"
      ext.skill :oven
      ext.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
      ext.page :batches, path: "/fornadas", title: "batches.nav.label", template: "batches/pages/shelf", with: "Batches::Shelf"
      ext.record_tab :fornadas, on: "GOAL", label: "batches.tab.label", template: "batches/tabs/goal", with: "Batches::Shelf"
      ext.home_block :oven, label: "batches.home.label", template: "batches/home/oven", with: "Batches::Oven"
      ext.jump_action :today, label: "batches.jump.today", path: "/fornadas/BATCH-0002"
      ext.review_item_kind :batch, label: "batches.review.label", filter: "fornadas", items: "Batches::Waiting"
      ext.settings_panel :batches, label: "batches.settings.label", path: "/configuracoes/fornadas",
        template: "batches/settings/panel", with: "Batches::Oven"
      ext.health_check :oven, label: "batches.health.label", with: "Batches::OvenCheck"
      ext.wizard_step :batches, label: "batches.wizard.label", template: "batches/wizard/step"
      ext.phone_way :balcao, with: "Batches::PhoneWay"
      ext.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
      ext.import_entry :batches, to: "Batches::Importer", types: %w[ batch.baked ]
    end
  end
end
