module Slack
  # The official `slack` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Slack

    # What this connector is known to write with (Q-70 B): Slack's documentation, its page among Claude's connectors, and the names
    # a Claude session listed on 2026-12-28, none of them called.
    WRITES = %w[ slack_send_message slack_send_message_draft slack_schedule_message slack_create_canvas slack_update_canvas slack_add_reaction
      slack_create_conversation slack_get_file_upload_url slack_complete_file_upload slack_create_list slack_update_list slack_add_list_record
      slack_update_list_record slack_add_list_comment slack_update_list_comment ].freeze

    # No agent starts with read tools: none of this connector's was seen working in a run (ADR-0019 item 26), so the owner names them.
    def self.register_points(ext)
      ext.source_kind "slack", label: "slack.sources.slack.label", target_hint: "slack.sources.slack.target_hint",
        sample: "slack.sources.slack.sample", write_tools: WRITES
      ext.skill :slack
    end
  end
end
