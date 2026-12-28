module OpportunityDrive
  # The `opportunity_drive` extension (J-05, N-02): its page and its commands, through the public extension API only (spec/11 §4). The
  # door is the Core's to run, and what goes to Drive is worked out by the Core from the opportunity's code and title.
  class Engine < ::Rails::Engine
    isolate_namespace OpportunityDrive

    # An opportunity, and the digest of what an agent that relays him showed him.
    ASKED = { code: { type: :string, max: 20, required: true, input: :hidden }, digest: { type: :string, max: 64, input: :none } }.freeze

    def self.register_points(ext)
      ext.command "opportunity_drive.show", summary: "opportunity_drive.commands.show", kind: "read", with: "OpportunityDrive::ShowFolders", path: "/opportunity_drive/show",
        params: { code: { type: :string, max: 20 } }, example: { code: "OPP-0091" }, ui: "opportunity_drive.commands.show_no_ui"
      ext.command "opportunity_drive.make", summary: "opportunity_drive.commands.make", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.remove",
        with: "OpportunityDrive::MakeFolder", path: "/opportunity_drive/make", params: ASKED, example: { code: "OPP-0092" }, ui: true
      ext.command "opportunity_drive.remove", summary: "opportunity_drive.commands.remove", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.make",
        with: "OpportunityDrive::RemoveFolder", path: "/opportunity_drive/remove", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.root", summary: "opportunity_drive.commands.root", kind: "owner_act", in_person: true, inverse: "events.undo",
        with: "OpportunityDrive::ChooseRoot", path: "/opportunity_drive/root", params: { folder: { type: :string, max: 500, required: true } },
        example: { folder: "https://drive.google.com/drive/folders/pasta-da-padaria-demo" }, ui: true

      ext.nav_item :pastas, label: "opportunity_drive.page.title", path: "/portfolio/pastas"
      ext.page :pastas, path: "/portfolio/pastas", title: "opportunity_drive.page.title", template: "opportunity_drive/pages/folders", with: "OpportunityDrive::FoldersPage"
    end
  end
end
