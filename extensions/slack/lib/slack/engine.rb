module Slack
  # The official `slack` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Slack

    # No agent starts with read tools: nobody has seen this connector's names (ADR-0019 item 26), so the owner names them.
    def self.register_points(ext)
      ext.source_kind "slack", label: "slack.sources.slack.label", target_hint: "slack.sources.slack.target_hint",
        sample: "slack.sources.slack.sample"
      ext.skill :slack
    end
  end
end
