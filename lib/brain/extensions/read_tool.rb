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

      # What says that a tool reads any address it is given, and not what is in its connector (`fetch_url`, `web_fetch`).
      ADDRESSES = %w[ browser html http https internet uri url urls web webpage website ].freeze
      # The verbs that, alone, say no more than that (`fetch`).
      TAKES = %w[ download fetch get read show view ].freeze

      # A tool's own name, with no server before it, as an extension lists the ones of its connector that write.
      OWN_NAME = /\A(?!brain_|mcp__)[A-Za-z][A-Za-z0-9_-]{0,63}\z/i

      # Why the name is refused, or nil when it reads.
      def self.refusal(name)
        if !name.is_a?(String) || !Manifest::TOOL.match?(name) then :read_tool_invalid
        elsif Manifest::BRAIN_TOOL.match?(name) then :read_tool_brain
        elsif !(form = FORM.match(name)) then :read_tool_invalid
        elsif !reads?(form[:tool]) then :read_tool_writes
        end
      end

      # Whether a round may be handed it, with nobody there: it reads, and reads what is in its connector.
      def self.for_round?(name) = refusal(name).nil? && !anywhere?(name)

      # Whether the name says that it reads any address, by which what the agent knows could go to anyone.
      def self.anywhere?(name)
        words = words_of(name[FORM, :tool])
        words.intersect?(ADDRESSES) || (words - TAKES).empty?
      end

      # Whether it may stand on the list of tools that write, which a round is refused on any server: a name that reads there is a
      # slip, and one of Brain's own would take Brain's tool from every such round (`process`).
      def self.writes?(name)
        name.is_a?(String) && OWN_NAME.match?(name) && !reads?(name) && BrainMcp::Group::READ_TOOLS.exclude?(name.downcase)
      end

      # Every word of the tool is judged, however they are joined; its server's name is not (`mcp__post_office__get_letter`).
      def self.reads?(tool)
        words = words_of(tool)
        words.intersect?(READS) && words.none? { ACTS.include?(it) }
      end

      def self.words_of(tool) = tool.underscore.split("_")
    end
  end
end
