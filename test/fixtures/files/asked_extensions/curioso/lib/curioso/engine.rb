module Curioso
  # On every point whose class or template the Core asks while it answers somebody (Curioso::Hand).
  class Engine < ::Rails::Engine
    isolate_namespace Curioso

    # Only one extension brings a Brain 2 in, and that is an official one: a test that asks this one says so.
    mattr_accessor :imports, default: false

    def self.register_points(ext)
      ext.record_type :bun, model: "Curioso::Bun", prefix: "BUN"
      ext.command "curioso.edit", summary: "curioso.label", kind: "fact", inverse: "curioso.edit", with: "Curioso::Edit", path: "/curioso/edit",
        params: { code: { type: :string, required: true }, title: { type: :string, max: 80 }, note: { type: :string, max: 80 } }, example: { code: "BUN-0001" }, ui: true
      ext.page :curioso, path: "/curioso", title: "curioso.label", template: "curioso/pages/show", with: "Curioso::Page"
      ext.record_tab :curioso, on: "GOAL", label: "curioso.label", template: "curioso/tabs/show", with: "Curioso::Tab"
      ext.home_block :curioso, label: "curioso.label", template: "curioso/blocks/show", with: "Curioso::Block"
      ext.settings_panel :curioso, label: "curioso.label", path: "/configuracoes/curioso", template: "curioso/panels/show", with: "Curioso::Panel"
      ext.review_item_kind :curioso, label: "curioso.label", filter: "curioso", items: "Curioso::Waiting"
      ext.health_check :curioso, label: "curioso.label", with: "Curioso::Check"
      ext.wizard_step :curioso, label: "curioso.label", template: "curioso/steps/show"
      ext.export_kind :curioso, label: "curioso.label", build: "Curioso::Build"
      ext.resource :curioso, uri: "brain://curioso", description: "curioso.label", read: "Curioso::Text"
      ext.phone_way :curioso, with: "Curioso::Way"
      ext.instance_import :curioso, with: "Curioso::Arrival" if imports
    end
  end
end
