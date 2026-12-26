module Brain
  module Extensions
    # What a kind of source may name as a read tool (G-03, F-08): one tool of one of the agent's connectors, which reads. The
    # name is all Brain has to judge by, so what it cannot tell is refused: the whole form (`mcp__<server>__<tool>`), since a
    # bare name is the agent's own tool (`Bash`, `Read`, `web_search`) and a server alone is every tool it has; a word that
    # reads; and no word that does anything else, wherever it stands (`get_and_label`). Never one of Brain's own
    # (Manifest::BRAIN_TOOL). Every agent is held to the form, which the agents matrix proved for Claude Code and Hermes.
    module ReadTool
      FORM = /\Amcp__[A-Za-z0-9](?:[A-Za-z0-9-]|_(?!_))*__(?<tool>[A-Za-z0-9][A-Za-z0-9_-]*)\z/

      READS = %w[ describe download fetch find get list lookup read search show view ].freeze
      # A noun these also are (`draft`, `label`, `comment`) is refused with them: the owner can still name that tool himself.
      ACTS = %w[ accept add and append apply approve archive assign ban block bulk buy call cancel change
        checkout clear click close comment commit complete connect convert copy create deactivate decline delete
        deploy destroy disable disconnect dismiss draft drop duplicate edit empty enable erase eval exec execute
        export follow forward grant import insert install invite invoke join kick kill label leave lock log mark
        merge modify move mute new open or overwrite patch pause pay pin post publish purge push put react
        rebase record register reject release remove rename reopen reorder replace reply request reset resolve
        respond restart restore resume revert revoke rotate run save schedule send set share shell sign snooze
        spam sql star start stop submit subscribe swap sync tag then transfer transition trash trigger truncate
        unarchive unblock undo unfollow uninstall unlabel unlock unmark unmute unpin unshare unstar unsubscribe
        untrash update upload upsert vote watch wipe write ].to_set.freeze

      # Why the name is refused, or nil when it reads.
      def self.refusal(name)
        if !name.is_a?(String) || !Manifest::TOOL.match?(name) then :read_tool_invalid
        elsif Manifest::BRAIN_TOOL.match?(name) then :read_tool_brain
        elsif !(form = FORM.match(name)) then :read_tool_invalid
        elsif !reads?(form[:tool]) then :read_tool_writes
        end
      end

      # Every word of the tool is judged, however they are joined; its server's name is not (`mcp__post_office__get_letter`).
      def self.reads?(tool)
        words = tool.underscore.split("_")
        words.intersect?(READS) && words.none? { ACTS.include?(it) }
      end
    end
  end
end
