module Jira
  # The official `jira` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Jira

    # No agent starts with read tools: nobody has seen this connector's names (ADR-0019 item 26), so the owner names them.
    def self.register_points(ext)
      ext.source_kind "jira", label: "jira.sources.jira.label", target_hint: "jira.sources.jira.target_hint",
        sample: "jira.sources.jira.sample", signal: "tracker_done"
      ext.skill :jira
    end
  end
end
