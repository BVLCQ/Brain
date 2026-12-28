module Granola
  # The official `granola` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Granola

    # What this connector is known to write with (Q-70 B), by its page among Claude's connectors.
    WRITES = %w[ create_meeting_note_from_transcript generate_summary create_folder update_folder add_note_to_folder remove_note_from_folder
      update_private_notes update_meeting_title update_summary give_feedback sign_out switch_workspace ].freeze

    # No agent starts with read tools: nobody has seen this connector's names (ADR-0019 item 26), so the owner names them. A
    # window with no meeting in it leaves no trace, so a round never names it as unread.
    def self.register_points(ext)
      ext.source_kind "granola", label: "granola.sources.granola.label", target_hint: "granola.sources.granola.target_hint",
        sample: "granola.sources.granola.sample", write_tools: WRITES, signal: "meeting_happened", quiet: true
      ext.skill :granola
    end
  end
end
