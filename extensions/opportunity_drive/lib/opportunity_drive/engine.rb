module OpportunityDrive
  # The `opportunity_drive` extension (J-05, N-02): its page and its commands, through the public extension API only (spec/11 §4). The
  # door is the Core's to run, and what goes to Drive is worked out by the Core from the opportunity's code and title.
  class Engine < ::Rails::Engine
    isolate_namespace OpportunityDrive

    # An opportunity, and the digest of what an agent that relays him showed him.
    CODE = { code: { type: :string, code: true, max: 20, required: true, input: :hidden } }.freeze
    ASKED = { **CODE, digest: { type: :string, code: true, max: 64, input: :none } }.freeze
    # The same, with one of its documents.
    COPY = { **ASKED, original: { type: :string, code: true, max: 20, required: true, input: :hidden } }.freeze
    # An opportunity with a line of the Resumo of its one-pager.
    LINE = { **CODE, line: { type: :string, max: 20, required: true, input: :hidden } }.freeze

    def self.register_points(ext)
      ext.command "opportunity_drive.show", summary: "opportunity_drive.commands.show", kind: "read", with: "OpportunityDrive::ShowFolders", path: "/opportunity_drive/show",
        params: { code: { type: :string, code: true, max: 20 } }, example: { code: "OPP-0091" }, ui: "opportunity_drive.commands.show_no_ui"
      ext.command "opportunity_drive.make", summary: "opportunity_drive.commands.make", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.remove",
        with: "OpportunityDrive::MakeFolder", path: "/opportunity_drive/make", params: ASKED, example: { code: "OPP-0092" }, ui: true
      ext.command "opportunity_drive.remove", summary: "opportunity_drive.commands.remove", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.make",
        with: "OpportunityDrive::RemoveFolder", path: "/opportunity_drive/remove", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.page_make", summary: "opportunity_drive.commands.page_make", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.page_remove",
        with: "OpportunityDrive::MakePage", path: "/opportunity_drive/page_make", params: { **ASKED, detail: { type: :string, max: 10_000, input: :textarea, cut: false } },
        example: { code: "OPP-0091", detail: "## Proposta\nUm caderno de encomendas no balcão." }, ui: true
      ext.command "opportunity_drive.page_sync", summary: "opportunity_drive.commands.page_sync", kind: "door", gate: "exact_payload", irreversible: "opportunity_drive.irreversible.page_sync",
        with: "OpportunityDrive::SyncPage", path: "/opportunity_drive/page_sync", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.page_add_rows", summary: "opportunity_drive.commands.page_add_rows", kind: "door", gate: "exact_payload", irreversible: "opportunity_drive.irreversible.page_add_rows",
        with: "OpportunityDrive::AddPageRows", path: "/opportunity_drive/page_add_rows", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.page_suggest", summary: "opportunity_drive.commands.page_suggest", kind: "door", gate: "exact_payload", irreversible: "opportunity_drive.irreversible.page_suggest",
        with: "OpportunityDrive::SuggestPage", path: "/opportunity_drive/page_suggest", params: { **ASKED, detail: { type: :string, max: 2_000, input: :textarea, cut: false } },
        example: { code: "OPP-0091", detail: "Reservar o forno às sextas. Fonte: reunião de 12/12 com a cozinha." }, ui: true
      ext.command "opportunity_drive.page_remove", summary: "opportunity_drive.commands.page_remove", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.page_make",
        with: "OpportunityDrive::RemovePage", path: "/opportunity_drive/page_remove", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.copy_make", summary: "opportunity_drive.commands.copy_make", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.copy_remove",
        with: "OpportunityDrive::MakeCopy", path: "/opportunity_drive/copy_make", params: COPY, example: { code: "OPP-0091", original: "SRC-0902" }, ui: true
      ext.command "opportunity_drive.copy_remove", summary: "opportunity_drive.commands.copy_remove", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.copy_make",
        with: "OpportunityDrive::RemoveCopy", path: "/opportunity_drive/copy_remove", params: COPY, example: { code: "OPP-0091", original: "SRC-0902" }, ui: true
      ext.command "opportunity_drive.close", summary: "opportunity_drive.commands.close", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.reopen",
        with: "OpportunityDrive::CloseFolder", path: "/opportunity_drive/close", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.reopen", summary: "opportunity_drive.commands.reopen", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.close",
        with: "OpportunityDrive::ReopenFolder", path: "/opportunity_drive/reopen", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.later", summary: "opportunity_drive.commands.later", kind: "owner_act", inverse: "opportunity_drive.bring_back",
        with: "OpportunityDrive::LeaveClosing", path: "/opportunity_drive/later", params: CODE, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.bring_back", summary: "opportunity_drive.commands.bring_back", kind: "owner_act", inverse: "opportunity_drive.later",
        with: "OpportunityDrive::BringClosingBack", path: "/opportunity_drive/bring_back", params: CODE, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.rename", summary: "opportunity_drive.commands.rename", kind: "door", inverse: "opportunity_drive.rename_back",
        with: "OpportunityDrive::RenameFolder", path: "/opportunity_drive/rename", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.rename_over", summary: "opportunity_drive.commands.rename_over", kind: "door", gate: "exact_payload", inverse: "opportunity_drive.rename_back",
        with: "OpportunityDrive::RenameFolderOver", path: "/opportunity_drive/rename_over", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.rename_back", summary: "opportunity_drive.commands.rename_back", kind: "door", inverse: "opportunity_drive.rename",
        with: "OpportunityDrive::RenameFolderBack", path: "/opportunity_drive/rename_back", params: ASKED, example: { code: "OPP-0091" }, ui: true
      ext.command "opportunity_drive.leave_line", summary: "opportunity_drive.commands.leave_line", kind: "owner_act", inverse: "opportunity_drive.bring_line_back",
        with: "OpportunityDrive::LeaveLine", path: "/opportunity_drive/leave_line", params: { **LINE, digest: { type: :string, code: true, max: 64, required: true, input: :hidden } }, example: { code: "OPP-0091", line: "ganho", digest: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08" }, ui: true
      ext.command "opportunity_drive.bring_line_back", summary: "opportunity_drive.commands.bring_line_back", kind: "owner_act", inverse: "opportunity_drive.leave_line",
        with: "OpportunityDrive::BringLineBack", path: "/opportunity_drive/bring_line_back", params: LINE, example: { code: "OPP-0091", line: "ganho" }, ui: true
      ext.command "opportunity_drive.root", summary: "opportunity_drive.commands.root", kind: "owner_act", in_person: true, inverse: "events.undo",
        with: "OpportunityDrive::ChooseRoot", path: "/opportunity_drive/root", params: { folder: { type: :string, max: 500, required: true } },
        example: { folder: "https://drive.google.com/drive/folders/pasta-da-padaria-demo" }, ui: true
      ext.command "opportunity_drive.sync", summary: "opportunity_drive.commands.sync", kind: "door", gate: "exact_payload", in_person: true, inverse: "opportunity_drive.sync_stop",
        with: "OpportunityDrive::LetSync", path: "/opportunity_drive/sync", params: {}, example: {}, ui: true
      ext.command "opportunity_drive.sync_stop", summary: "opportunity_drive.commands.sync_stop", kind: "owner_act", inverse: "opportunity_drive.sync",
        with: "OpportunityDrive::StopSync", path: "/opportunity_drive/sync_stop", params: {}, example: {}, ui: true
      ext.command "opportunity_drive.make_missing", summary: "opportunity_drive.commands.make_missing", kind: "fact", inverse: "opportunity_drive.remove"
      ext.routine :sync, with: "OpportunityDrive::MakeMissing", command: "opportunity_drive.make_missing"

      ext.review_item_kind :folder_closing, label: "opportunity_drive.review.label", filter: "pastas", items: "OpportunityDrive::WaitingClosings"

      ext.nav_item :pastas, label: "opportunity_drive.page.title", path: "/portfolio/pastas"
      ext.page :pastas, path: "/portfolio/pastas", title: "opportunity_drive.page.title", template: "opportunity_drive/pages/folders", with: "OpportunityDrive::FoldersPage"
    end
  end
end
