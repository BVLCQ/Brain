module Granola
  # The official `granola` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Granola

    # No agent starts with read tools: nobody has seen this connector's names (ADR-0019 item 26), so the owner names them. A
    # window with no meeting in it leaves no trace, so a round never names it as unread.
    def self.register_points(ext)
      ext.source_kind "granola", label: "granola.sources.granola.label", target_hint: "granola.sources.granola.target_hint",
        sample: "granola.sources.granola.sample", signal: "meeting_happened", quiet: true
      ext.skill :granola
    end
  end
end
