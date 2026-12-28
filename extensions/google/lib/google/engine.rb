module Google
  # The `google` extension (J-01, ADR-0007): its doors come from its manifest alone, and the Core's loader registers them.
  # What it registers here are the kinds of source it reads (G-03, spec/07 §7), always through the agent's own connector:
  # Brain never calls Google. The probe of that connector, the doors' availability and the door runs are the Core's (P6-01a,
  # N-07); the export kinds this extension owns land with P6-03.
  class Engine < ::Rails::Engine
    isolate_namespace Google

    # Claude Code's names, the one agent with proven connectors (P0-07); any other starts with none, and the owner names them.
    CONNECTOR = "mcp__claude_ai_"
    DRIVE = %w[ Google_Drive__search_files Google_Drive__get_file_metadata Google_Drive__download_file_content ].freeze

    # What these connectors are known to write with (Q-70 B): the names P0-07 saw for Agenda, Drive and Documentos, Google's list for
    # Gmail, and those a Claude session listed on 2026-12-28, none of them called.
    GMAIL_WRITES = %w[ send_message reply forward create_draft update_draft delete_draft create_filter create_label update_label delete_label
      label_message unlabel_message label_thread unlabel_thread update_message_labels apply_sensitive_message_label apply_sensitive_thread_label
      mark_message_spam unmark_message_spam mark_thread_spam unmark_thread_spam trash_message untrash_message trash_thread untrash_thread ].freeze
    AGENDA_WRITES = %w[ create_event update_event delete_event respond_to_event ].freeze
    DRIVE_WRITES = %w[ create_file update_file copy_file trash_file share_file request_access ].freeze

    def self.register_points(ext)
      ext.source_kind "gmail", label: "google.sources.gmail.label", target_hint: "google.sources.gmail.target_hint",
        sample: "google.sources.gmail.sample", read_tools: reading(%w[ Gmail__search_threads Gmail__get_thread ]), write_tools: GMAIL_WRITES
      ext.source_kind "gcal", label: "google.sources.gcal.label", target_hint: "google.sources.gcal.target_hint",
        sample: "google.sources.gcal.sample", read_tools: reading(%w[ Google_Calendar__list_events ]), write_tools: AGENDA_WRITES, signal: "meeting_happened"
      ext.source_kind "drive", label: "google.sources.drive.label", target_hint: "google.sources.drive.target_hint",
        sample: "google.sources.drive.sample", read_tools: reading(DRIVE), write_tools: DRIVE_WRITES, quiet: true
      ext.source_kind "drive-doc", label: "google.sources.drive_doc.label", target_hint: "google.sources.drive_doc.target_hint",
        sample: "google.sources.drive_doc.sample", read_tools: reading([ *DRIVE, "Google_Docs__read_doc" ]), write_tools: [ *DRIVE_WRITES, "update_doc" ], on_change: true, quiet: true
      ext.skill :gmail
      ext.skill :drive
      ext.skill :calendar
    end

    def self.reading(tools) = { "claude-code" => tools.map { "#{CONNECTOR}#{it}" } }
  end
end
